class_name AccountClient
extends RefCounted

## Accounts and cloud saves, client side (2026-12-23).
##
## Pure helpers shared by the Account autoload and the account screen:
##   - local checks for the player name and password (the server checks again)
##   - request bodies and headers for /auth/register, /auth/login, /auth/logout,
##     /auth/me and /profile/sync
##   - parsing of server answers and plain-English error lines
##   - storage keys (session token + account, guest profile backup)
##
## No nodes live here: the Account autoload owns the HTTPRequest.

## localStorage key for the session (web). Desktop uses user://account.json.
const SESSION_STORAGE_KEY := "realmbreakers.account.v1"
## localStorage key for the guest profile kept at sign-in (web). On sign-out
## this backup comes back, so a shared computer never shows the account's save.
const GUEST_STORAGE_KEY := "realmbreakers.guest.v1"
## Desktop files for the same two records.
const SESSION_FILE := "user://account.json"
const GUEST_FILE := "user://guest_profile.json"

const USERNAME_MIN := 3
const USERNAME_MAX := 20
const PASSWORD_MIN := 8
const PASSWORD_MAX := 64
const USERNAME_CHARS := "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789_"


## True when the name is 3-20 letters, numbers or "_" (after trimming spaces).
static func valid_username(name: String) -> bool:
	var trimmed := name.strip_edges()
	if trimmed.length() < USERNAME_MIN or trimmed.length() > USERNAME_MAX:
		return false
	for i in trimmed.length():
		if USERNAME_CHARS.find(trimmed[i]) < 0:
			return false
	return true


## True when the password is 8-64 characters (spaces are allowed and kept).
static func valid_password(password: String) -> bool:
	return password.length() >= PASSWORD_MIN and password.length() <= PASSWORD_MAX


## Plain line for the player when the name is not OK ("" when it is OK).
static func username_problem(name: String) -> String:
	if valid_username(name):
		return ""
	return "USE %d TO %d LETTERS, NUMBERS OR _ FOR THE NAME." % [USERNAME_MIN, USERNAME_MAX]


## Plain line for the player when the password is not OK ("" when it is OK).
static func password_problem(password: String) -> String:
	if valid_password(password):
		return ""
	if password.length() < PASSWORD_MIN:
		return "THE PASSWORD NEEDS AT LEAST %d CHARACTERS." % PASSWORD_MIN
	return "THE PASSWORD CAN HAVE AT MOST %d CHARACTERS." % PASSWORD_MAX


## "Username" (trimmed) for the request body. The password is sent as typed.
static func clean_username(name: String) -> String:
	return name.strip_edges()


static func auth_headers(token: String) -> PackedStringArray:
	var headers: PackedStringArray = ["Content-Type: application/json"]
	if token != "":
		headers.append("Authorization: Bearer " + token)
	return headers


static func build_register_payload(username: String, password: String) -> Dictionary:
	return {"username": clean_username(username), "password": password}


static func build_login_payload(username: String, password: String) -> Dictionary:
	return {"username": clean_username(username), "password": password}


## Body for POST /profile/sync: the whole local profile (the server merges it
## and returns the joined profile; profileKey inside the profile is the key the
## device already uses).
static func build_sync_payload(profile: Dictionary) -> Dictionary:
	return {"profile": profile}


## The cloud label on the main-menu button: "SIGN IN" or "ACCOUNT: NAME".
static func menu_label(account: Dictionary) -> String:
	var name := str(account.get("username", ""))
	if name == "":
		return "SIGN IN"
	return "ACCOUNT: " + name.to_upper()


## Reads a JSON body into a Dictionary ({} when the body is not a JSON object).
static func parse_body(body: String) -> Dictionary:
	if body == "":
		return {}
	var json := JSON.new()
	if json.parse(body) != OK:
		return {}
	var parsed: Variant = json.data
	if parsed is Dictionary:
		return parsed
	return {}


## Parses an auth answer (/auth/register, /auth/login).
## Returns {ok, token, account: {id, username, createdAt}, error}. When the
## server could not be reached (result != HTTPRequest.RESULT_SUCCESS), error is
## "offline".
static func parse_auth_response(result: int, response_code: int, body: String) -> Dictionary:
	if result != HTTPRequest.RESULT_SUCCESS:
		return {"ok": false, "token": "", "account": {}, "error": "offline"}
	var data := parse_body(body)
	if response_code == 200 and bool(data.get("ok", false)) and str(data.get("token", "")) != "":
		var account: Variant = data.get("account", {})
		if account is Dictionary:
			return {
				"ok": true,
				"token": str(data.get("token", "")),
				"account": {
					"id": str((account as Dictionary).get("id", "")),
					"username": str((account as Dictionary).get("username", "")),
					"createdAt": int((account as Dictionary).get("createdAt", 0)),
				},
				"error": "",
			}
		return {"ok": false, "token": "", "account": {}, "error": "server_error"}
	var error := str(data.get("error", ""))
	if error == "":
		error = "rate_limited" if response_code == 429 else "server_error"
	return {"ok": false, "token": "", "account": {}, "error": error}


## Parses GET /auth/me. Returns {ok, account, cloud: {hasSave, updatedAt}, error}.
static func parse_me_response(result: int, response_code: int, body: String) -> Dictionary:
	if result != HTTPRequest.RESULT_SUCCESS:
		return {"ok": false, "account": {}, "cloud": {}, "error": "offline"}
	var data := parse_body(body)
	if response_code == 200 and bool(data.get("ok", false)):
		var account: Variant = data.get("account", {})
		var cloud: Variant = data.get("cloud", {})
		return {
			"ok": true,
			"account": {
				"id": str((account as Dictionary).get("id", "")) if account is Dictionary else "",
				"username": str((account as Dictionary).get("username", "")) if account is Dictionary else "",
				"createdAt": int((account as Dictionary).get("createdAt", 0)) if account is Dictionary else 0,
			},
			"cloud": {
				"hasSave": bool((cloud as Dictionary).get("hasSave", false)) if cloud is Dictionary else false,
				"updatedAt": int((cloud as Dictionary).get("updatedAt", 0)) if cloud is Dictionary and (cloud as Dictionary).get("updatedAt", null) != null else 0,
			},
			"error": "",
		}
	var error := str(data.get("error", ""))
	if error == "":
		error = "no_session" if response_code == 401 else "server_error"
	return {"ok": false, "account": {}, "cloud": {}, "error": error}


## Parses POST /profile/sync. Returns {ok, key, profile, created, merged, updatedAt, error}.
static func parse_sync_response(result: int, response_code: int, body: String) -> Dictionary:
	if result != HTTPRequest.RESULT_SUCCESS:
		return {"ok": false, "key": "", "profile": {}, "created": false, "merged": false, "updatedAt": 0, "error": "offline"}
	var data := parse_body(body)
	if response_code == 200 and bool(data.get("ok", false)):
		var profile: Variant = data.get("profile", {})
		if not (profile is Dictionary):
			return {"ok": false, "key": "", "profile": {}, "created": false, "merged": false, "updatedAt": 0, "error": "server_error"}
		return {
			"ok": true,
			"key": str(data.get("key", "")),
			"profile": profile,
			"created": bool(data.get("created", false)),
			"merged": bool(data.get("merged", false)),
			"updatedAt": int(data.get("updatedAt", 0)),
			"error": "",
		}
	var error := str(data.get("error", ""))
	if error == "":
		if response_code == 401:
			error = "no_session"
		elif response_code == 429:
			error = "rate_limited"
		else:
			error = "server_error"
	return {"ok": false, "key": "", "profile": {}, "created": false, "merged": false, "updatedAt": 0, "error": error}


## Plain line for the player for one server error code.
static func error_line(code: String) -> String:
	match code:
		"bad_username":
			return "USE %d TO %d LETTERS, NUMBERS OR _ FOR THE NAME." % [USERNAME_MIN, USERNAME_MAX]
		"bad_password":
			return "THE PASSWORD NEEDS %d TO %d CHARACTERS." % [PASSWORD_MIN, PASSWORD_MAX]
		"username_taken":
			return "THAT NAME IS TAKEN. PICK ANOTHER ONE."
		"wrong_login":
			return "WRONG NAME OR PASSWORD. TRY AGAIN."
		"no_session":
			return "YOUR SIGN-IN HAS ENDED. SIGN IN AGAIN."
		"rate_limited":
			return "TOO MANY TRIES JUST NOW. WAIT A MINUTE AND TRY AGAIN."
		"too_large":
			return "THE DATA IS TOO BIG TO SAVE."
		"bad_body":
			return "THE SERVER DID NOT UNDERSTAND THE REQUEST."
		"offline":
			return "NO CONNECTION TO THE GAME SERVER. TRY AGAIN."
		_:
			return "THE SERVER HAD A PROBLEM. TRY AGAIN IN A MOMENT."


## "LAST SAVED" line for the account screen from the sync status Dictionary.
static func cloud_line(status: Dictionary) -> String:
	if not bool(status.get("signedIn", false)):
		return ""
	if bool(status.get("syncing", false)):
		return "SAVING TO THE CLOUD..."
	if str(status.get("syncError", "")) != "":
		return "CLOUD SAVE NOT REACHED - WE WILL TRY AGAIN."
	if int(status.get("lastSyncAt", 0)) <= 0:
		return "CLOUD SAVE IS ON. YOUR PROGRESS WILL BE SAVED."
	if int(status.get("failed", 0)) == 0 and int(status.get("synced", 0)) == 0 and str(status.get("syncError", "")) == "":
		return "CLOUD SAVE IS ON. YOUR PROGRESS WILL BE SAVED."
	return "CLOUD SAVE IS UP TO DATE."
