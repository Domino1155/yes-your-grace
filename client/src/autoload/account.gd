extends Node

## Accounts and cloud saves (autoload `Account`, 2026-12-23).
##
## The player can stay a guest (the solo profile lives in the browser or in
## `user://profile.json`) or sign in with a player name and password:
##   - sign-in / sign-up call POST /auth/login or /auth/register; the server
##     answers with a session token (kept in localStorage "realmbreakers.account.v1"
##     on the web, `user://account.json` on desktop)
##   - after sign-in the local profile is sent to POST /profile/sync, the server
##     merges it into the account's cloud save and the merged profile replaces
##     the local one (Profile.adopt_profile)
##   - every profile change while signed in is saved to the cloud after a short
##     pause (2 s); a failed save is retried (15 s, then with the next change)
##   - sign-out (POST /auth/logout) puts the guest profile from before sign-in
##     back, so a shared computer never keeps showing the account's save
##
## The token travels in the `Authorization: Bearer <token>` header. Plain HTTP
## requests only (HTTPRequest); no cookies.

signal changed
signal auth_finished(result: Dictionary)
signal sync_finished(result: Dictionary)

const SAVE_DEBOUNCE_SECONDS := 2.0
const RETRY_SECONDS := 15.0
const CONNECT_TIMEOUT := 8.0

var _loaded := false
var _token := ""
var _account: Dictionary = {}
var _guest_backup := ""
var _storage_source := "memory"
var _last_error := ""
var _session_epoch := 0

var _applying := false
var _dirty := false
var _save_delay := 0.0
var _retry_delay := 0.0
var _base_url := ""
var _base_checked := false
var _syncing := false
var _sync_pending := false
var _synced := 0
var _failed := 0
var _last_sync_at := 0
var _sync_error := ""
var _sync_snapshot := ""

var _http: HTTPRequest = null
var _job: Dictionary = {}
var _queue: Array = []


func _ready() -> void:
	_ensure_loaded()
	_ensure_http()
	if not Profile.changed.is_connected(_on_profile_changed):
		Profile.changed.connect(_on_profile_changed)
	set_process(true)
	if signed_in() and _server_base() != "":
		refresh_me()


func _ensure_loaded() -> void:
	if _loaded:
		return
	_loaded = true
	_storage_source = "localStorage" if OS.has_feature("web") else AccountClient.SESSION_FILE
	var raw := _read_store(AccountClient.SESSION_STORAGE_KEY, AccountClient.SESSION_FILE)
	var parsed: Variant = JSON.parse_string(raw) if raw != "" else null
	if parsed is Dictionary:
		var data: Dictionary = parsed
		var token := str(data.get("token", ""))
		var account: Variant = data.get("account", {})
		if token != "" and account is Dictionary and str((account as Dictionary).get("username", "")) != "":
			_token = token
			_account = {
				"id": str((account as Dictionary).get("id", "")),
				"username": str((account as Dictionary).get("username", "")),
				"createdAt": int((account as Dictionary).get("createdAt", 0)),
			}
	_guest_backup = _read_store(AccountClient.GUEST_STORAGE_KEY, AccountClient.GUEST_FILE)


func _ensure_http() -> void:
	if _http != null and is_instance_valid(_http):
		return
	_http = HTTPRequest.new()
	_http.name = "AccountHttp"
	_http.timeout = CONNECT_TIMEOUT
	add_child(_http)
	_http.request_completed.connect(_on_http_completed)


func _now_ms() -> int:
	return int(Time.get_unix_time_from_system() * 1000.0)


# ---------------------------------------------------------------------------
# Storage (localStorage on the web, user:// files on desktop)
# ---------------------------------------------------------------------------

func _web_get(key: String) -> String:
	var raw: Variant = JavaScriptBridge.eval(
		"(function(){try{return window.localStorage.getItem(%s)||'';}catch(e){return '';}})()" % JSON.stringify(key),
		true
	)
	if raw is String:
		return raw
	return ""


func _web_set(key: String, payload: String) -> bool:
	JavaScriptBridge.eval(
		"(function(){try{window.localStorage.setItem(%s,%s);}catch(e){}})()" % [JSON.stringify(key), JSON.stringify(payload)],
		true
	)
	return _web_get(key) == payload


func _web_remove(key: String) -> void:
	JavaScriptBridge.eval(
		"(function(){try{window.localStorage.removeItem(%s);}catch(e){}})()" % JSON.stringify(key),
		true
	)


func _read_store(key: String, desktop_path: String) -> String:
	if OS.has_feature("web"):
		return _web_get(key)
	if FileAccess.file_exists(desktop_path):
		return FileAccess.get_file_as_string(desktop_path)
	return ""


func _write_store(key: String, desktop_path: String, payload: String) -> bool:
	if OS.has_feature("web"):
		var ok := _web_set(key, payload)
		if not ok:
			_last_error = "Browser storage is blocked; the sign-in lasts for this tab only."
		return ok
	var file := FileAccess.open(desktop_path, FileAccess.WRITE)
	if file == null:
		_last_error = "Could not write %s (error %d)." % [desktop_path, FileAccess.get_open_error()]
		return false
	file.store_string(payload)
	file.close()
	return true


func _clear_store(key: String, desktop_path: String) -> void:
	if OS.has_feature("web"):
		_web_remove(key)
	elif FileAccess.file_exists(desktop_path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(desktop_path))


func _save_session() -> void:
	_write_store(
		AccountClient.SESSION_STORAGE_KEY,
		AccountClient.SESSION_FILE,
		JSON.stringify({"version": 1, "token": _token, "account": _account})
	)


func _clear_session_storage() -> void:
	_clear_store(AccountClient.SESSION_STORAGE_KEY, AccountClient.SESSION_FILE)


func _save_guest_backup(raw: String) -> void:
	_guest_backup = raw
	_write_store(AccountClient.GUEST_STORAGE_KEY, AccountClient.GUEST_FILE, raw)


func _clear_guest_backup() -> void:
	_guest_backup = ""
	_clear_store(AccountClient.GUEST_STORAGE_KEY, AccountClient.GUEST_FILE)


# ---------------------------------------------------------------------------
# Session state
# ---------------------------------------------------------------------------

func signed_in() -> bool:
	_ensure_loaded()
	return _token != "" and str(_account.get("username", "")) != ""


func account() -> Dictionary:
	_ensure_loaded()
	return _account.duplicate(true)


func username() -> String:
	_ensure_loaded()
	return str(_account.get("username", ""))


## Label for the main-menu button: "SIGN IN" or "ACCOUNT: NAME".
func menu_label() -> String:
	_ensure_loaded()
	return AccountClient.menu_label(_account) if signed_in() else "SIGN IN"


func last_error() -> String:
	_ensure_loaded()
	return _last_error


## Server base URL (cached: the page URL or command line does not change).
func _server_base() -> String:
	if not _base_checked:
		_base_checked = true
		_base_url = FeedbackClient.server_base_url()
	return _base_url


# ---------------------------------------------------------------------------
# Sign in, sign up, sign out
# ---------------------------------------------------------------------------

## Signs in with an existing player name. Returns {ok, error}; the final answer
## also arrives through `auth_finished` (and a cloud sync starts on success).
func sign_in(name: String, password: String) -> Dictionary:
	_ensure_loaded()
	_ensure_http()
	var clean := AccountClient.clean_username(name)
	if not AccountClient.valid_username(clean):
		return _reject_auth("login", "bad_username")
	if not AccountClient.valid_password(password):
		return _reject_auth("login", "bad_password")
	return _start_auth("login", AccountClient.build_login_payload(clean, password))


## Creates a new account. Same rules and answers as sign_in.
func register(name: String, password: String) -> Dictionary:
	_ensure_loaded()
	_ensure_http()
	var clean := AccountClient.clean_username(name)
	if not AccountClient.valid_username(clean):
		return _reject_auth("register", "bad_username")
	if not AccountClient.valid_password(password):
		return _reject_auth("register", "bad_password")
	return _start_auth("register", AccountClient.build_register_payload(clean, password))


func _reject_auth(action: String, code: String) -> Dictionary:
	_last_error = AccountClient.error_line(code)
	auth_finished.emit({"ok": false, "action": action, "error": code, "line": _last_error})
	return {"ok": false, "error": code}


func _start_auth(action: String, payload: Dictionary) -> Dictionary:
	var base := _server_base()
	if base == "":
		return _reject_auth(action, "offline")
	if not _job.is_empty() and str(_job.get("kind", "")) == "auth":
		_last_error = "PLEASE WAIT..."
		return {"ok": false, "error": "busy"}
	var path := "/auth/register" if action == "register" else "/auth/login"
	_enqueue({
		"kind": "auth",
		"action": action,
		"epoch": _session_epoch,
		"url": base + path,
		"headers": AccountClient.auth_headers(""),
		"body": JSON.stringify(payload),
	})
	return {"ok": true, "error": ""}


## Signs out: ends the session on the server (best effort), forgets the token on
## this device and puts the guest profile from before sign-in back.
func sign_out() -> void:
	_ensure_loaded()
	if not signed_in():
		return
	var token := _token
	var base := _server_base()
	_session_epoch += 1
	_token = ""
	_account = {}
	_last_error = ""
	_clear_session_storage()
	_dirty = false
	_sync_pending = false
	_retry_delay = 0.0
	_syncing = false
	_sync_error = ""
	_sync_snapshot = ""
	if base != "" and token != "":
		_enqueue({
			"kind": "logout",
			"epoch": _session_epoch,
			"url": base + "/auth/logout",
			"headers": AccountClient.auth_headers(token),
			"body": "{}",
		})
	_restore_guest_profile()
	changed.emit()


## Puts the guest profile that was kept at sign-in back and deletes the backup.
func _restore_guest_profile() -> void:
	var backup := _guest_backup
	_clear_guest_backup()
	if backup == "":
		return
	_applying = true
	Profile.replace_from_json(backup)
	_applying = false


## Asks the server who the saved session belongs to and forgets it when the
## server says it has ended (401 no_session).
func refresh_me() -> void:
	_ensure_loaded()
	if not signed_in():
		return
	var base := _server_base()
	if base == "":
		return
	if not _job.is_empty() and str(_job.get("kind", "")) in ["auth", "me"]:
		return
	_enqueue({
		"kind": "me",
		"epoch": _session_epoch,
		"url": base + "/auth/me",
		"headers": AccountClient.auth_headers(_token),
		"body": "",
	})


func _expire_session() -> void:
	_session_epoch += 1
	_token = ""
	_account = {}
	_dirty = false
	_sync_pending = false
	_retry_delay = 0.0
	_syncing = false
	_sync_snapshot = ""
	_sync_error = ""
	_last_error = AccountClient.error_line("no_session")
	_clear_session_storage()
	_restore_guest_profile()
	changed.emit()


# ---------------------------------------------------------------------------
# Cloud save
# ---------------------------------------------------------------------------

func _on_profile_changed() -> void:
	if _applying or not signed_in():
		return
	_dirty = true
	_save_delay = SAVE_DEBOUNCE_SECONDS


## The profile without its timestamp. Two profiles with the same signature
## hold the same progress, so a cloud answer that only brings a new
## `updatedAt` never starts another save.
func _profile_signature() -> String:
	var data: Dictionary = Profile.profile()
	data.erase("updatedAt")
	return JSON.stringify(data)


## Sends the local profile to the cloud now. The server merges it with the
## account's save and the merged profile becomes the local profile.
func sync_now() -> void:
	_ensure_loaded()
	if not signed_in():
		return
	if _syncing:
		_sync_pending = true
		return
	var base := _server_base()
	if base == "":
		_failed += 1
		_sync_error = "offline"
		_dirty = false
		_retry_delay = RETRY_SECONDS
		return
	_syncing = true
	_dirty = false
	_sync_pending = false
	_retry_delay = 0.0
	_sync_snapshot = _profile_signature()
	_enqueue({
		"kind": "sync",
		"epoch": _session_epoch,
		"url": base + "/profile/sync",
		"headers": AccountClient.auth_headers(_token),
		"body": JSON.stringify(AccountClient.build_sync_payload(Profile.profile())),
	})


func _process(delta: float) -> void:
	if _syncing or not signed_in():
		return
	if _dirty:
		_save_delay -= delta
		if _save_delay <= 0.0:
			sync_now()
	elif _retry_delay > 0.0:
		_retry_delay -= delta
		if _retry_delay <= 0.0:
			sync_now()
	elif _sync_pending:
		sync_now()


# ---------------------------------------------------------------------------
# HTTP plumbing: one request at a time, small queue
# ---------------------------------------------------------------------------

func _enqueue(job: Dictionary) -> void:
	_queue.append(job)
	_pump()


func _pump() -> void:
	if not _job.is_empty() or _queue.is_empty():
		return
	_ensure_http()
	if _http == null or not is_instance_valid(_http):
		_queue.clear()
		return
	_job = _queue.pop_front()
	var method := HTTPClient.METHOD_GET if str(_job.get("body", "")) == "" else HTTPClient.METHOD_POST
	var err := _http.request(str(_job.get("url", "")), _job.get("headers", PackedStringArray()), method, str(_job.get("body", "")))
	if err != OK:
		var failed_job := _job
		_job = {}
		_complete_job(failed_job, HTTPRequest.RESULT_CANT_CONNECT, 0, "")
		_pump()


func _on_http_completed(result: int, response_code: int, _headers: PackedStringArray, body: PackedByteArray) -> void:
	if _job.is_empty():
		return
	var job := _job
	_job = {}
	_complete_job(job, result, response_code, body.get_string_from_utf8())
	_pump()


func _complete_job(job: Dictionary, result: int, response_code: int, body: String) -> void:
	var kind := str(job.get("kind", ""))
	match kind:
		"auth":
			var action := str(job.get("action", "login"))
			var parsed := AccountClient.parse_auth_response(result, response_code, body)
			if bool(parsed.get("ok", false)):
				_accept_session(str(parsed.get("token", "")), parsed.get("account", {}))
				auth_finished.emit({"ok": true, "action": action, "error": "", "line": ""})
			else:
				var code := str(parsed.get("error", "server_error"))
				_last_error = AccountClient.error_line(code)
				auth_finished.emit({"ok": false, "action": action, "error": code, "line": _last_error})
		"me":
			if int(job.get("epoch", -1)) != _session_epoch:
				return
			var parsed_me := AccountClient.parse_me_response(result, response_code, body)
			if bool(parsed_me.get("ok", false)):
				var fresh: Dictionary = parsed_me.get("account", {})
				if str(fresh.get("username", "")) != "" and str(fresh.get("username", "")) != str(_account.get("username", "")):
					_account = fresh
					_save_session()
					changed.emit()
			elif str(parsed_me.get("error", "")) == "no_session":
				_expire_session()
		"sync":
			if int(job.get("epoch", -1)) != _session_epoch:
				return
			_complete_sync(result, response_code, body)
		"logout":
			# Best effort: the token is already gone from this device.
			pass


func _accept_session(token: String, account_data: Dictionary) -> void:
	# First sign-in on this device: keep the guest profile so sign-out can put it back.
	if _token == "" and _account.is_empty():
		_save_guest_backup(Profile.raw_json())
	_session_epoch += 1
	_token = token
	_account = {
		"id": str(account_data.get("id", "")),
		"username": str(account_data.get("username", "")),
		"createdAt": int(account_data.get("createdAt", 0)),
	}
	_last_error = ""
	_dirty = false
	_sync_pending = false
	_retry_delay = 0.0
	_synced = 0
	_failed = 0
	_last_sync_at = 0
	_sync_error = ""
	_save_session()
	changed.emit()
	sync_now()


func _complete_sync(result: int, response_code: int, body: String) -> void:
	_syncing = false
	var parsed := AccountClient.parse_sync_response(result, response_code, body)
	if bool(parsed.get("ok", false)):
		_synced += 1
		_last_sync_at = _now_ms()
		_sync_error = ""
		if _profile_signature() != _sync_snapshot:
			# The local profile changed while the request was on its way (for
			# example a mission ended). Keep the local progress and send it in
			# the next request; the server merges again.
			_dirty = true
			_save_delay = SAVE_DEBOUNCE_SECONDS
			sync_finished.emit({"ok": true, "error": "", "key": str(parsed.get("key", "")), "merged": bool(parsed.get("merged", false)), "deferred": true})
			return
		_applying = true
		Profile.adopt_profile(parsed.get("profile", {}))
		_applying = false
		sync_finished.emit({"ok": true, "error": "", "key": str(parsed.get("key", "")), "merged": bool(parsed.get("merged", false))})
		return
	var code := str(parsed.get("error", "server_error"))
	if code == "no_session":
		_expire_session()
		sync_finished.emit({"ok": false, "error": code, "line": AccountClient.error_line(code)})
		return
	_failed += 1
	_sync_error = code
	_dirty = false
	_retry_delay = RETRY_SECONDS
	sync_finished.emit({"ok": false, "error": code, "line": AccountClient.error_line(code)})


# ---------------------------------------------------------------------------
# Debug and test helpers
# ---------------------------------------------------------------------------

func has_guest_backup() -> bool:
	_ensure_loaded()
	return _guest_backup != ""


func to_debug() -> Dictionary:
	_ensure_loaded()
	var base := _server_base()
	return {
		"signedIn": signed_in(),
		"username": username(),
		"accountId": str(_account.get("id", "")),
		"hasToken": _token != "",
		"guestBackup": has_guest_backup(),
		"syncing": _syncing,
		"dirty": _dirty,
		"pending": _sync_pending,
		"synced": _synced,
		"failed": _failed,
		"lastSyncAt": _last_sync_at,
		"syncError": _sync_error,
		"lastError": _last_error,
		"storageSource": _storage_source,
		"server": base,
		"menuLabel": menu_label(),
	}


## Commands for the browser test queue (`debug` op with target "account").
func debug_command(cmd: String, args: Dictionary = {}) -> Dictionary:
	_ensure_loaded()
	match cmd:
		"signIn":
			sign_in(str(args.get("username", "")), str(args.get("password", "")))
		"register":
			register(str(args.get("username", "")), str(args.get("password", "")))
		"signOut":
			sign_out()
		"sync":
			_dirty = false
			_retry_delay = 0.0
			sync_now()
		"me":
			refresh_me()
		_:
			return {"ok": false, "error": "unknown account command %s" % cmd, "account": to_debug()}
	return {"ok": true, "account": to_debug()}
