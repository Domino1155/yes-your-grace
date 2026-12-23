extends SceneTree

## Headless checks for accounts and cloud saves (2026-12-23):
##   - AccountClient: name/password rules, payloads, server answers, error lines
##   - Profile: adopt_profile / raw_json / replace_from_json (cloud save helpers)
##   - Account autoload: local checks, offline answers, sign-in state, menu label
##   - Account screen: layout, empty/invalid input errors, offline error, signed-in
##     panel (SAVE NOW, SIGN OUT), back navigation
##   - Main menu: SIGN IN button in the top-right corner, 7 column buttons stay,
##     button text follows the account state, opens the account screen
##   - App: "account" screen route and the openAccount debug command
##   - Live (only with `-- --server=http://127.0.0.1:3000`): register, first sync
##     claims the profile, a mission result is saved to the cloud, sign out puts
##     the guest profile back, wrong password is rejected, sign in brings the
##     cloud save back
## Run from the client folder:
##   godot --headless --path . -s ../tools/test_accounts.gd

var passed := 0
var failed := 0
var failures: Array = []


func _initialize() -> void:
	_run()


func _check(condition: bool, label: String) -> void:
	if condition:
		passed += 1
	else:
		failed += 1
		failures.append(label)


func _eq(actual: Variant, expected: Variant, label: String) -> void:
	if actual == expected:
		passed += 1
	else:
		failed += 1
		failures.append("%s (expected %s, got %s)" % [label, str(expected), str(actual)])


func _wait_frames(count: int) -> void:
	for i in range(count):
		await process_frame


## Waits until `condition` is true or the timeout (seconds) runs out.
func _wait_until(condition: Callable, timeout: float) -> bool:
	var waited := 0.0
	while waited < timeout:
		if bool(condition.call()):
			return true
		await create_timer(0.05).timeout
		waited += 0.05
	return bool(condition.call())


func _acct() -> Node:
	return root.get_node("Account")


func _prof() -> Node:
	return root.get_node("Profile")


func _run() -> void:
	await _run_pure_tests()
	await _run_profile_tests()
	await _run_offline_account_tests()
	await _run_screen_tests()
	await _run_menu_tests()
	await _run_app_tests()
	await _run_live_tests()
	print("")
	if not failures.is_empty():
		for line in failures:
			print("  FAILED: " + line)
	print("ACCOUNT TESTS: %d passed, %d failed" % [passed, failed])
	quit(1 if failed > 0 else 0)


# ---------------------------------------------------------------------------
# AccountClient: pure helpers
# ---------------------------------------------------------------------------

func _run_pure_tests() -> void:
	_check(AccountClient.valid_username("Nina_01"), "username: letters, digits and _ are fine")
	_check(AccountClient.valid_username("  abc  "), "username: spaces around the name are trimmed")
	_check(not AccountClient.valid_username("ab"), "username: 2 letters is too short")
	_check(not AccountClient.valid_username("a".repeat(21)), "username: 21 letters is too long")
	_check(not AccountClient.valid_username("bad name"), "username: space is not allowed")
	_check(not AccountClient.valid_username("bad-name"), "username: dash is not allowed")
	_check(not AccountClient.valid_username(""), "username: empty is not allowed")
	_eq(AccountClient.clean_username("  Nina_01  "), "Nina_01", "username: clean_username trims")
	_check(AccountClient.valid_password("longenough"), "password: 10 characters is fine")
	_check(AccountClient.valid_password("12345678"), "password: exactly 8 characters is fine")
	_check(not AccountClient.valid_password("1234567"), "password: 7 characters is too short")
	_check(AccountClient.valid_password("x".repeat(64)), "password: 64 characters is fine")
	_check(not AccountClient.valid_password("x".repeat(65)), "password: 65 characters is too long")
	_check(AccountClient.valid_password("has spaces in it"), "password: spaces are allowed")
	_check(AccountClient.username_problem("Nina_01") == "", "username_problem: empty when OK")
	_check(AccountClient.username_problem("x").contains("3 TO 20"), "username_problem: says the length rule")
	_check(AccountClient.password_problem("short").contains("AT LEAST 8"), "password_problem: short says the minimum")
	_eq(AccountClient.username_problem(""), "USE 3 TO 20 LETTERS, NUMBERS OR _ FOR THE NAME.", "username_problem: plain line")

	_eq(AccountClient.build_register_payload("  Ana_1  ", "pw-12345678"), {"username": "Ana_1", "password": "pw-12345678"}, "payload: register trims the name only")
	_eq(AccountClient.build_login_payload("Ana_1", " pw "), {"username": "Ana_1", "password": " pw "}, "payload: login keeps the password as typed")
	var sync_payload := AccountClient.build_sync_payload({"xp": 120, "profileKey": "rb_x"})
	_check(sync_payload.has("profile") and int((sync_payload["profile"] as Dictionary).get("xp", 0)) == 120, "payload: sync wraps the profile")
	var headers := AccountClient.auth_headers("tok123")
	_check(headers.has("Authorization: Bearer tok123") and headers.has("Content-Type: application/json"), "headers: bearer token and JSON")
	_check(AccountClient.auth_headers("").size() == 1, "headers: no Authorization line without a token")

	# parse_auth_response
	var good := AccountClient.parse_auth_response(HTTPRequest.RESULT_SUCCESS, 200, JSON.stringify({"ok": true, "token": "abc", "account": {"id": "a_1", "username": "Nina_01", "createdAt": 77}}))
	_check(bool(good["ok"]) and str(good["token"]) == "abc" and str((good["account"] as Dictionary)["username"]) == "Nina_01" and int((good["account"] as Dictionary)["createdAt"]) == 77, "auth parse: 200 gives token and account")
	var taken := AccountClient.parse_auth_response(HTTPRequest.RESULT_SUCCESS, 409, JSON.stringify({"ok": false, "error": "username_taken"}))
	_check(not bool(taken["ok"]) and str(taken["error"]) == "username_taken", "auth parse: 409 username_taken")
	var wrong := AccountClient.parse_auth_response(HTTPRequest.RESULT_SUCCESS, 401, JSON.stringify({"ok": false, "error": "wrong_login"}))
	_eq(str(wrong["error"]), "wrong_login", "auth parse: 401 wrong_login")
	var limited := AccountClient.parse_auth_response(HTTPRequest.RESULT_SUCCESS, 429, "{}")
	_eq(str(limited["error"]), "rate_limited", "auth parse: 429 without a body is rate_limited")
	var broken := AccountClient.parse_auth_response(HTTPRequest.RESULT_SUCCESS, 500, "<html>oops</html>")
	_eq(str(broken["error"]), "server_error", "auth parse: non-JSON 500 is server_error")
	var offline := AccountClient.parse_auth_response(HTTPRequest.RESULT_CANT_CONNECT, 0, "")
	_eq(str(offline["error"]), "offline", "auth parse: no connection is offline")
	var sneaky := AccountClient.parse_auth_response(HTTPRequest.RESULT_SUCCESS, 200, JSON.stringify({"ok": true, "token": ""}))
	_check(not bool(sneaky["ok"]), "auth parse: an empty token is not a session")

	# parse_me_response
	var me := AccountClient.parse_me_response(HTTPRequest.RESULT_SUCCESS, 200, JSON.stringify({"ok": true, "account": {"id": "a_1", "username": "Nina_01"}, "cloud": {"hasSave": true, "updatedAt": 1234}}))
	_check(bool(me["ok"]) and bool((me["cloud"] as Dictionary)["hasSave"]) and int((me["cloud"] as Dictionary)["updatedAt"]) == 1234, "me parse: account and cloud facts")
	var me_null := AccountClient.parse_me_response(HTTPRequest.RESULT_SUCCESS, 200, JSON.stringify({"ok": true, "account": {"id": "a_1", "username": "N"}, "cloud": {"hasSave": false, "updatedAt": null}}))
	_eq(int((me_null["cloud"] as Dictionary)["updatedAt"]), 0, "me parse: null updatedAt becomes 0")
	_eq(str(AccountClient.parse_me_response(HTTPRequest.RESULT_SUCCESS, 401, "{}")["error"]), "no_session", "me parse: 401 is no_session")

	# parse_sync_response
	var sync := AccountClient.parse_sync_response(HTTPRequest.RESULT_SUCCESS, 200, JSON.stringify({"ok": true, "key": "rb_k", "profile": {"xp": 500, "profileKey": "rb_k"}, "created": true, "merged": false, "updatedAt": 99}))
	_check(bool(sync["ok"]) and str(sync["key"]) == "rb_k" and int((sync["profile"] as Dictionary)["xp"]) == 500 and bool(sync["created"]) and not bool(sync["merged"]) and int(sync["updatedAt"]) == 99, "sync parse: key, profile and flags")
	var sync_bad := AccountClient.parse_sync_response(HTTPRequest.RESULT_SUCCESS, 200, JSON.stringify({"ok": true, "profile": "nope"}))
	_check(not bool(sync_bad["ok"]), "sync parse: a profile that is not an object is rejected")
	_eq(str(AccountClient.parse_sync_response(HTTPRequest.RESULT_SUCCESS, 401, "{}")["error"]), "no_session", "sync parse: 401 is no_session")
	_eq(str(AccountClient.parse_sync_response(HTTPRequest.RESULT_TIMEOUT, 0, "")["error"]), "offline", "sync parse: timeout is offline")
	_eq(str(AccountClient.parse_sync_response(HTTPRequest.RESULT_SUCCESS, 429, JSON.stringify({"ok": false, "error": "rate_limited"}))["error"]), "rate_limited", "sync parse: 429 is rate_limited")

	# error_line / cloud_line / menu_label
	_eq(AccountClient.error_line("username_taken"), "THAT NAME IS TAKEN. PICK ANOTHER ONE.", "error line: name taken")
	_eq(AccountClient.error_line("wrong_login"), "WRONG NAME OR PASSWORD. TRY AGAIN.", "error line: wrong login")
	_check(AccountClient.error_line("rate_limited").contains("WAIT A MINUTE"), "error line: rate limited")
	_check(AccountClient.error_line("no_session").contains("SIGN IN AGAIN"), "error line: session ended")
	_check(AccountClient.error_line("offline").contains("NO CONNECTION"), "error line: offline")
	_check(AccountClient.error_line("something_else").contains("TRY AGAIN"), "error line: unknown code has a fallback")
	_eq(AccountClient.menu_label({}), "SIGN IN", "menu label: signed out")
	_eq(AccountClient.menu_label({"username": "Nina_01"}), "ACCOUNT: NINA_01", "menu label: signed in")
	_eq(AccountClient.cloud_line({"signedIn": false}), "", "cloud line: signed out is empty")
	_check(AccountClient.cloud_line({"signedIn": true, "synced": 0}).contains("CLOUD SAVE IS ON"), "cloud line: before the first save")
	_check(AccountClient.cloud_line({"signedIn": true, "synced": 1, "lastSyncAt": 5}).contains("UP TO DATE"), "cloud line: after a save")
	_check(AccountClient.cloud_line({"signedIn": true, "syncing": true}).contains("SAVING"), "cloud line: saving")
	_check(AccountClient.cloud_line({"signedIn": true, "syncError": "offline"}).contains("NOT REACHED"), "cloud line: save failed")
	_eq(AccountClient.parse_body("{bad"), {}, "parse_body: broken JSON is empty")
	_eq(AccountClient.parse_body("[1,2]"), {}, "parse_body: an array is not an object")
	_eq(AccountClient.SESSION_STORAGE_KEY, "realmbreakers.account.v1", "storage key: session")
	_eq(AccountClient.GUEST_STORAGE_KEY, "realmbreakers.guest.v1", "storage key: guest backup")


# ---------------------------------------------------------------------------
# Profile cloud helpers
# ---------------------------------------------------------------------------

func _run_profile_tests() -> void:
	var path := "user://test_accounts_profile.json"
	_remove_user_file(path)
	_prof().set_storage_path(path)
	_prof().reset_profile()
	var guest_xp: int = _prof().xp()
	var key_before: String = _prof().profile_key()
	_check(_prof().has_profile_key(), "profile: a key exists for guests")

	# adopt_profile: server profile replaces local, including profile key.
	var adopted := {
		"version": 1,
		"potions": 1,
		"xp": 500,
		"unlockedHeroes": ["archer", "healer"],
		"completedMissions": {"mission_1_bandit_territory": {"count": 2, "bestSeconds": 640.0}},
		"records": {},
		"stats": {"missionsCompleted": 2, "banditsDefeated": 30},
		"futureUnlocks": {"relic_shard": 2},
		"updatedAt": 777,
		"profileKey": "rb_cloud_key_9999",
	}
	_check(_prof().adopt_profile(adopted), "profile: adopt_profile takes the server profile")
	_eq(_prof().xp(), 500, "profile: adopted xp")
	_eq(_prof().potions(), 1, "profile: adopted potions")
	_eq(_prof().completion_count("mission_1_bandit_territory"), 2, "profile: adopted completion count")
	_eq(_prof().future_count("relic_shard"), 2, "profile: adopted future unlock")
	_eq(_prof().profile_key(), "rb_cloud_key_9999", "profile: adopted profile key")
	_check(_prof().hero_unlocked("healer"), "profile: adopted unlocked hero")
	_check(not _prof().adopt_profile(adopted), "profile: adopting the same profile again changes nothing")
	var raw: String = _prof().raw_json()
	var parsed: Variant = JSON.parse_string(raw)
	_check(parsed is Dictionary and int((parsed as Dictionary).get("xp", 0)) == 500, "profile: raw_json is the stored profile")
	_prof().reload_from_storage()
	_eq(_prof().xp(), 500, "profile: adopted profile is saved to storage")
	_eq(_prof().profile_key(), "rb_cloud_key_9999", "profile: adopted key survives a reload")

	# replace_from_json: puts a saved copy back.
	_check(_prof().replace_from_json(raw), "profile: replace_from_json accepts a saved profile")
	_eq(_prof().xp(), 500, "profile: replace_from_json keeps the data")
	_check(not _prof().replace_from_json("{not json"), "profile: replace_from_json rejects broken text")
	_check(not _prof().replace_from_json(""), "profile: replace_from_json rejects empty text")
	_eq(_prof().xp(), 500, "profile: a rejected replace keeps the current profile")

	# A junk cloud profile is normalized, unknown things dropped.
	_prof().reset_profile()
	_check(_prof().adopt_profile({"xp": -5, "potions": 999, "unlockedHeroes": ["dragon"], "completedMissions": {"no_such": {"count": 3}}, "profileKey": "bad key!"}), "profile: adopt junk profile still changes the fresh one")
	_eq(_prof().xp(), 0, "profile: junk xp becomes 0")
	_eq(_prof().potions(), 3, "profile: potions are clamped to the cap")
	_check(not _prof().hero_unlocked("dragon"), "profile: unknown hero is dropped")
	_check(not _prof().has_profile_key(), "profile: a bad server key is dropped")
	var fresh_key: String = _prof().profile_key()
	_check(fresh_key != "bad key!" and fresh_key != "rb_cloud_key_9999", "profile: a fresh key is made when the next key is needed")
	_check(not _prof().adopt_profile({}), "profile: an empty server profile is ignored")

	_remove_user_file(path)
	_eq(guest_xp, 0, "profile: guest started at 0 xp")
	_check(key_before != "rb_cloud_key_9999", "profile: the guest key was replaced by the cloud key")


# ---------------------------------------------------------------------------
# Account autoload: offline answers
# ---------------------------------------------------------------------------

func _run_offline_account_tests() -> void:
	var results: Array = []
	var on_auth := func(result: Dictionary) -> void: results.append(result)
	_acct().auth_finished.connect(on_auth)
	var is_live: bool = _acct()._server_base() != ""
	if is_live:
		_acct().auth_finished.disconnect(on_auth)
		return

	_eq(_acct().menu_label(), "SIGN IN", "account: signed out at start")
	_check(not _acct().signed_in(), "account: not signed in at start")
	var bad_name: Dictionary = _acct().sign_in("ab", "longenough1")
	_check(not bool(bad_name["ok"]) and str(bad_name["error"]) == "bad_username", "account: short name is refused before any request")
	_eq(results.size(), 1, "account: auth_finished fired for the bad name")
	if results.size() == 1:
		_eq(str((results[0] as Dictionary).get("error", "")), "bad_username", "account: bad name result")
		_eq(str((results[0] as Dictionary).get("line", "")), "USE 3 TO 20 LETTERS, NUMBERS OR _ FOR THE NAME.", "account: bad name line")
	_eq(_acct().last_error(), "USE 3 TO 20 LETTERS, NUMBERS OR _ FOR THE NAME.", "account: last_error shows the line")
	var bad_pw: Dictionary = _acct().register("Good_Name", "short")
	_check(not bool(bad_pw["ok"]) and str(bad_pw["error"]) == "bad_password", "account: short password is refused")
	_eq(results.size(), 2, "account: auth_finished fired for the bad password")
	var offline: Dictionary = _acct().sign_in("Good_Name", "longenough1")
	_check(not bool(offline["ok"]) and str(offline["error"]) == "offline", "account: no server means offline")
	_eq(results.size(), 3, "account: auth_finished fired for the offline try")
	if results.size() == 3:
		_eq(str((results[2] as Dictionary).get("action", "")), "login", "account: offline result names the action")
		_eq(str((results[2] as Dictionary).get("line", "")), "NO CONNECTION TO THE GAME SERVER. TRY AGAIN.", "account: offline line")
	var reg: Dictionary = _acct().register("Good_Name", "longenough1")
	_check(not bool(reg["ok"]) and str(reg["error"]) == "offline", "account: register is offline too")
	_check(not _acct().signed_in(), "account: still signed out after failed tries")
	_eq(_acct().menu_label(), "SIGN IN", "account: menu label unchanged")
	var dbg: Dictionary = _acct().to_debug()
	_check(not bool(dbg["signedIn"]) and not bool(dbg["hasToken"]) and str(dbg["server"]) == "", "account: debug shows signed out and no server")
	_eq(str(dbg["menuLabel"]), "SIGN IN", "account: debug menu label")
	_acct().auth_finished.disconnect(on_auth)
	results.clear()

	# Debug commands.
	_acct().debug_command("signIn", {"username": "x", "password": "longenough1"})
	_eq(_acct().last_error(), "USE 3 TO 20 LETTERS, NUMBERS OR _ FOR THE NAME.", "account: debug signIn goes through the same checks")
	var unknown: Dictionary = _acct().debug_command("fly", {})
	_check(not bool(unknown["ok"]), "account: unknown debug command is refused")


# ---------------------------------------------------------------------------
# Account screen
# ---------------------------------------------------------------------------

func _run_screen_tests() -> void:
	var is_live: bool = _acct()._server_base() != ""
	var screen: Control = load("res://src/ui/account_screen.gd").new()
	var nav: Array = []
	screen.connect("navigate", func(target: String, payload: Dictionary) -> void: nav.append([target, payload]))
	screen.setup({"from": "main_menu"})
	root.add_child(screen)
	await _wait_frames(3)
	var dbg: Dictionary = screen.get_debug_state()
	_eq(str(dbg.get("screen", "")), "account", "screen: debug state names the screen")
	_eq(bool(dbg.get("signedIn", true)), false, "screen: starts signed out")
	var buttons: Dictionary = dbg.get("buttons", {})
	for key in ["signin", "register", "back"]:
		_check(buttons.has(key), "screen: sign-in form has the %s button" % key)
	_check(not buttons.has("save") and not buttons.has("signout"), "screen: signed-out form hides SAVE NOW and SIGN OUT")
	var signin_r: Dictionary = buttons.get("signin", {})
	_eq(float(signin_r.get("y", 0)), 250.0, "screen: SIGN IN sits on the button row")
	_check(float(signin_r.get("y", 0)) + float(signin_r.get("h", 0)) <= 296.0, "screen: buttons stay inside the panel")
	var name_r: Dictionary = dbg.get("nameEditRect", {})
	_check(float(name_r.get("x", 0)) == 108.0 and float(name_r.get("w", 0)) == 424.0, "screen: name box spans the panel")
	var name_edit: LineEdit = screen._name_edit
	var pw_edit: LineEdit = screen._password_edit
	_check(name_edit != null and pw_edit != null, "screen: both boxes exist")
	if name_edit != null and pw_edit != null:
		_eq(name_edit.max_length, 20, "screen: name box stops at 20 characters")
		_eq(pw_edit.max_length, 64, "screen: password box stops at 64 characters")
		_check(pw_edit.secret, "screen: password box hides the text")
		_eq(int(dbg.get("passwordLength", -1)), 0, "screen: debug state does not show the password")
		var focus: Control = root.gui_get_focus_owner()
		_check(focus == name_edit, "screen: the name box starts with focus")

	# Empty form.
	screen._on_sign_in_pressed()
	await _wait_frames(1)
	dbg = screen.get_debug_state()
	_eq(str(dbg.get("status", "")), "error", "screen: empty form gives an error")
	_eq(str(dbg.get("statusLine", "")), "USE 3 TO 20 LETTERS, NUMBERS OR _ FOR THE NAME.", "screen: empty name line")
	# Bad name, then bad password.
	name_edit.text = "ok_name"
	pw_edit.text = "short"
	screen._on_register_pressed()
	await _wait_frames(1)
	dbg = screen.get_debug_state()
	_eq(str(dbg.get("statusLine", "")), "THE PASSWORD NEEDS AT LEAST 8 CHARACTERS.", "screen: short password line")
	_eq(str(dbg.get("status", "")), "error", "screen: short password is an error")
	pw_edit.text = "x".repeat(65)
	_eq(pw_edit.text.length(), 64, "screen: the password box cuts text at 64 characters")
	_eq(AccountClient.password_problem("x".repeat(65)), "THE PASSWORD CAN HAVE AT MOST 64 CHARACTERS.", "screen: long password line")
	# Typing again clears the error (the text_changed signal is what typing sends).
	name_edit.text = "ok_name2"
	name_edit.text_changed.emit("ok_name2")
	dbg = screen.get_debug_state()
	_eq(str(dbg.get("status", "")), "info", "screen: typing clears the error")
	_eq(str(dbg.get("statusLine", "")), "", "screen: error line is gone")

	# Back navigation.
	nav.clear()
	screen._go_back()
	await _wait_frames(1)
	_eq(nav.size(), 1, "screen: BACK emits one navigation")
	if nav.size() == 1:
		_eq(str(nav[0][0]), "main_menu", "screen: BACK goes to the main menu")
		_eq(nav[0][1], {}, "screen: BACK payload is empty")
	var from_settings: Control = load("res://src/ui/account_screen.gd").new()
	var nav2: Array = []
	from_settings.connect("navigate", func(target: String, payload: Dictionary) -> void: nav2.append([target, payload]))
	from_settings.setup({"from": "settings"})
	root.add_child(from_settings)
	await _wait_frames(2)
	from_settings._go_back()
	await _wait_frames(1)
	if nav2.size() == 1:
		_eq(str(nav2[0][0]), "settings", "screen: BACK from settings returns to settings")
		_eq(nav2[0][1], {"from": "main_menu"}, "screen: settings payload")
	from_settings.queue_free()
	await _wait_frames(1)

	if not is_live:
		# Valid credentials with no server: offline error, form stays usable.
		name_edit.text = "Valid_Name"
		pw_edit.text = "longenough1"
		screen._on_sign_in_pressed()
		await _wait_frames(2)
		dbg = screen.get_debug_state()
		_eq(str(dbg.get("status", "")), "error", "screen: offline sign-in is an error")
		_eq(str(dbg.get("statusLine", "")), "NO CONNECTION TO THE GAME SERVER. TRY AGAIN.", "screen: offline line")
		_eq(bool(dbg.get("busy", true)), false, "screen: not busy after an offline answer")
		_check(not bool(dbg.get("signedIn", true)), "screen: still signed out")

		# Signed-in panel: simulate a session (no server, so no request goes out).
		_acct().set("_token", "test-token")
		_acct().set("_account", {"id": "a_test", "username": "Nina_01", "createdAt": 1})
		_acct().changed.emit()
		await _wait_frames(2)
		dbg = screen.get_debug_state()
		_eq(bool(dbg.get("signedIn", false)), true, "screen: signed-in panel appears")
		buttons = dbg.get("buttons", {})
		for key in ["save", "signout", "back"]:
			_check(buttons.has(key), "screen: account panel has the %s button" % key)
		_check(not buttons.has("signin") and not buttons.has("register"), "screen: account panel hides the sign-in buttons")
		_check(str(dbg.get("cloudLine", "")).contains("CLOUD SAVE"), "screen: cloud line shows the save state")
		_eq(str((dbg.get("account", {}) as Dictionary).get("username", "")), "Nina_01", "screen: account facts in debug state")
		# Back still works from the account panel.
		nav.clear()
		screen._go_back()
		await _wait_frames(1)
		_eq(nav.size(), 1, "screen: BACK from the account panel navigates")
		# Sign out: the session is cleared and the guest form returns.
		screen._on_sign_out_pressed()
		await _wait_frames(2)
		dbg = screen.get_debug_state()
		_eq(bool(dbg.get("signedIn", true)), false, "screen: sign out returns to the sign-in form")
		_check(str(dbg.get("statusLine", "")).contains("SIGNED OUT"), "screen: sign-out line")
		_eq(name_edit.text, "", "screen: sign out clears the name box")
		_eq(pw_edit.text, "", "screen: sign out clears the password box")
		_eq(str(AccountClient.cloud_line({"signedIn": true, "synced": 1, "lastSyncAt": 5})), "CLOUD SAVE IS UP TO DATE.", "cloud line after a save")
		_check(not _acct().signed_in(), "screen: account is signed out")
		_check(not bool(_acct().to_debug()["hasToken"]), "screen: token is gone after sign out")
		# SAVE NOW does nothing while signed out (no error, no crash).
		screen._on_save_now_pressed()
		await _wait_frames(1)
	_check(FileAccess.file_exists(AccountClient.SESSION_FILE) == false, "account: no session file left on disk")

	screen.queue_free()
	await _wait_frames(2)


# ---------------------------------------------------------------------------
# Main menu: SIGN IN button
# ---------------------------------------------------------------------------

func _run_menu_tests() -> void:
	var menu: Control = load("res://src/ui/main_menu.gd").new()
	var nav: Array = []
	menu.connect("navigate", func(target: String, payload: Dictionary) -> void: nav.append([target, payload]))
	root.add_child(menu)
	await _wait_frames(4)
	var dbg: Dictionary = menu.get_debug_state()
	var buttons: Dictionary = dbg.get("buttons", {})
	_eq(buttons.size(), 7, "menu: still seven column buttons")
	var account_button: Dictionary = dbg.get("accountButton", {})
	_eq(str(account_button.get("text", "")), "SIGN IN", "menu: account button says SIGN IN for a guest")
	var r: Dictionary = account_button.get("rect", {})
	_eq(float(r.get("x", 0)) + float(r.get("w", 0)), 624.0, "menu: account button sits at the right edge")
	_eq(float(r.get("y", 999)), 12.0, "menu: account button sits at the top")
	_check(float(r.get("y", 999)) + float(r.get("h", 0)) <= 146.0, "menu: account button stays above the menu column")
	_check(float(r.get("x", 0)) >= 244.0, "menu: account button is clear of the left menu column")
	var btn: Button = menu._account_button
	_check(btn != null and btn.is_visible_in_tree(), "menu: account button is visible")
	_check(not menu._buttons.values().has(btn), "menu: account button is separate from the column buttons")
	_eq(str(dbg.get("focused", "")), "PLAY SOLO", "menu: PLAY SOLO still starts focused")
	if btn != null:
		btn.pressed.emit()
		await _wait_frames(2)
	_eq(nav.size(), 1, "menu: account button emits one navigation")
	if nav.size() == 1:
		_eq(str(nav[0][0]), "account", "menu: account button opens the account screen")
		_eq(nav[0][1], {"from": "main_menu"}, "menu: account payload marks the main menu")
	var play_btn: Button = menu._buttons.get("play_solo", null)
	if play_btn != null:
		_eq(play_btn.focus_neighbor_top, play_btn.get_path_to(menu._buttons.get("feedback", null)), "menu: UP from PLAY SOLO still wraps to SEND FEEDBACK")

	# The button text follows the account state.
	var old_token: String = _acct().get("_token")
	var old_account: Dictionary = _acct().get("_account")
	_acct().set("_token", "test-token")
	_acct().set("_account", {"id": "a_test", "username": "Nina_01", "createdAt": 1})
	_acct().changed.emit()
	await _wait_frames(2)
	dbg = menu.get_debug_state()
	_eq(str((dbg.get("accountButton", {}) as Dictionary).get("text", "")), "ACCOUNT: NINA_01", "menu: account button shows the signed-in name")
	var r_in: Dictionary = (dbg.get("accountButton", {}) as Dictionary).get("rect", {})
	_eq(float(r_in.get("x", 0)) + float(r_in.get("w", 0)), 624.0, "menu: the wider signed-in button stays pinned to the right edge")
	_check(float(r_in.get("x", 0)) >= 244.0, "menu: the wider signed-in button stays clear of the menu column")
	_check(float(r_in.get("w", 0)) >= 140.0, "menu: the signed-in button is at least 140 px wide")
	_eq(str((dbg.get("account", {}) as Dictionary).get("username", "")), "Nina_01", "menu: debug state carries the account facts")
	_acct().set("_token", old_token)
	_acct().set("_account", old_account)
	_acct().changed.emit()
	await _wait_frames(2)
	dbg = menu.get_debug_state()
	_eq(str((dbg.get("accountButton", {}) as Dictionary).get("text", "")), "SIGN IN", "menu: account button goes back to SIGN IN after sign out")
	menu.queue_free()
	await _wait_frames(2)


# ---------------------------------------------------------------------------
# App: account screen route and debug command
# ---------------------------------------------------------------------------

func _run_app_tests() -> void:
	var app_script: Script = load("res://src/app.gd")
	var screens: Dictionary = app_script.get_script_constant_map().get("SCREENS", {})
	_check(screens.has("account"), "app: SCREENS has the account screen")
	_eq(str(screens.get("account", "")), "res://src/ui/account_screen.gd", "app: account screen path")
	_eq(screens.size(), 14, "app: screen count (13 old + account)")
	var app: Control = app_script.new()
	root.add_child(app)
	await _wait_frames(4)
	app.debug_command("openAccount", {})
	await _wait_frames(4)
	var current: Node = app.get("_current_screen")
	_check(current != null and current.name == "Screen_account", "app: openAccount shows the account screen")
	app.call("_publish")
	var state: Variant = JSON.parse_string(WebBridge.last_json())
	var ok_state: bool = state is Dictionary and str((state as Dictionary).get("screen", "")) == "account"
	_check(ok_state, "app: published state shows the account screen")
	if ok_state:
		var st: Dictionary = state
		_check(st.has("account") and (st["account"] as Dictionary).has("signedIn"), "app: published state includes account facts")
		_check(str((st["profile"] as Dictionary).get("storageSource", "")) != "", "app: published state still includes the profile")
	app.queue_free()
	await _wait_frames(2)


# ---------------------------------------------------------------------------
# Live server flow (only when --server=... points at a game server)
# ---------------------------------------------------------------------------

func _run_live_tests() -> void:
	var base: String = _acct()._server_base()
	if base == "":
		print("  (live account flow skipped: start godot with `-- --server=http://127.0.0.1:3000`)")
		return
	var path := "user://test_accounts_live.json"
	_remove_user_file(path)
	_prof().set_storage_path(path)
	_prof().reset_profile()
	_prof().set_potions(1)
	_eq(_prof().xp(), 0, "live: guest starts with 0 xp")
	var guest_key: String = _prof().profile_key()
	_eq(_prof().potions(), 1, "live: guest starts with 1 potion")

	# Unique name for this run: T + digits + Head.
	var suffix := str(Time.get_unix_time_from_system()).replace(".", "").right(8)
	var name := "T%sHead" % suffix
	var password := "live-pass-123"

	# Wrong password on an unknown name first.
	var results: Array = []
	var on_auth := func(result: Dictionary) -> void: results.append(result)
	_acct().auth_finished.connect(on_auth)
	_check(bool(_acct().register(name, password).get("ok", false)), "live: register request starts")
	_check(await _wait_until(func() -> bool: return results.size() >= 1, 8.0), "live: register answer arrives")
	_eq(str((results[0] as Dictionary).get("error", "")), "", "live: register succeeds")
	_check(await _wait_until(func() -> bool: return bool(_acct().to_debug().get("signedIn", false)), 3.0), "live: signed in right after register")
	_eq(_acct().username(), name, "live: account name comes back")
	_check(str(_acct().to_debug().get("menuLabel", "")) == "ACCOUNT: " + name.to_upper(), "live: menu label shows the name")
	_check(await _wait_until(func() -> bool: return int(_acct().to_debug().get("synced", 0)) >= 1 and not bool(_acct().to_debug().get("syncing", true)), 10.0), "live: first cloud save finishes")
	var s1: Dictionary = _acct().to_debug()
	_eq(int(s1.get("failed", -1)), 0, "live: no failed cloud save")
	_check(bool(s1.get("guestBackup", false)), "live: guest profile is kept for sign-out")
	_eq(_prof().profile_key(), guest_key, "live: the device key is claimed by the account")
	_eq(_prof().xp(), 0, "live: cloud merge keeps xp")
	_eq(_prof().potions(), 1, "live: cloud merge keeps the guest potions")

	# A second registration with the same name is refused.
	_acct().sign_out()
	await _wait_frames(2)
	_check(not _acct().signed_in(), "live: signed out")
	_eq(_prof().xp(), 0, "live: guest profile is back after sign out")
	_eq(_prof().potions(), 1, "live: guest potions are back after sign out")
	_check(not bool(_acct().to_debug().get("guestBackup", true)), "live: guest backup is cleared after sign out")
	results.clear()
	_acct().register(name.to_upper(), password)
	_check(await _wait_until(func() -> bool: return results.size() >= 1, 8.0), "live: second register answer arrives")
	_eq(str((results[0] as Dictionary).get("error", "")), "username_taken", "live: the same name in other case is taken")
	_eq(_acct().last_error(), "THAT NAME IS TAKEN. PICK ANOTHER ONE.", "live: name taken line")
	_check(not _acct().signed_in(), "live: still signed out after the refused register")

	# Wrong password.
	results.clear()
	_acct().sign_in(name, "wrong-password-1")
	_check(await _wait_until(func() -> bool: return results.size() >= 1, 8.0), "live: wrong password answer arrives")
	_eq(str((results[0] as Dictionary).get("error", "")), "wrong_login", "live: wrong password is refused")
	_eq(_acct().last_error(), "WRONG NAME OR PASSWORD. TRY AGAIN.", "live: wrong password line")
	_check(not _acct().signed_in(), "live: still signed out after a wrong password")

	# Sign in again: the cloud save comes back.
	results.clear()
	_acct().sign_in(name.to_lower(), password)
	_check(await _wait_until(func() -> bool: return results.size() >= 1, 8.0), "live: sign-in answer arrives")
	_eq(str((results[0] as Dictionary).get("error", "")), "", "live: sign-in with another letter case works")
	_check(await _wait_until(func() -> bool: return int(_acct().to_debug().get("synced", 0)) >= 1 and not bool(_acct().to_debug().get("syncing", true)), 10.0), "live: cloud save after sign-in finishes")
	_eq(_prof().potions(), 1, "live: cloud save brings the potions back")

	# Play a mission while signed in: the profile changes and is saved to the cloud.
	var summary: Dictionary = _prof().record_mission("mission_1_bandit_territory", {"result": "success", "banditsDefeated": 5, "civiliansRescued": 1, "containersOpened": 2, "pickupsCollected": 1}, 200.0, 1)
	_eq(int(summary.get("xpGained", 0)), 425, "live: mission result gives 425 xp (5*5 + 25 + 2*10 + 5 + 150 + 200)")
	_eq(_prof().xp(), 425, "live: local profile has the new xp")
	_check(await _wait_until(func() -> bool: return int(_acct().to_debug().get("synced", 0)) >= 2 and not bool(_acct().to_debug().get("syncing", true)), 10.0), "live: the mission result is saved to the cloud after the pause")
	_eq(int(_acct().to_debug().get("failed", -1)), 0, "live: the cloud save did not fail")

	# Sign out: guest comes back. Sign in: the cloud save with 425 xp comes back.
	_acct().sign_out()
	await _wait_frames(3)
	_eq(_prof().xp(), 0, "live: guest xp is back after sign out")
	_check(not bool(_acct().to_debug().get("hasToken", true)), "live: the token is gone after sign out")
	results.clear()
	_acct().sign_in(name, password)
	_check(await _wait_until(func() -> bool: return results.size() >= 1, 8.0), "live: second sign-in answer arrives")
	_check(await _wait_until(func() -> bool: return int(_acct().to_debug().get("synced", 0)) >= 1 and not bool(_acct().to_debug().get("syncing", true)), 10.0), "live: second sign-in sync finishes")
	_eq(_prof().xp(), 425, "live: the cloud save brings the mission xp back")
	_eq(_prof().completion_count("mission_1_bandit_territory"), 1, "live: the cloud save brings the completion back")
	_eq(_prof().profile_key(), guest_key, "live: the same device key is reused")
	# Force a save now (SAVE NOW button path).
	_acct().debug_command("sync", {})
	_check(await _wait_until(func() -> bool: return int(_acct().to_debug().get("synced", 0)) >= 2 and not bool(_acct().to_debug().get("syncing", true)), 10.0), "live: SAVE NOW finishes")
	_acct().sign_out()
	await _wait_frames(3)
	_acct().auth_finished.disconnect(on_auth)
	_remove_user_file(path)
	_remove_user_file(AccountClient.SESSION_FILE)
	_check(FileAccess.file_exists(AccountClient.SESSION_FILE) == false, "live: session file removed after the test")


func _remove_user_file(path: String) -> void:
	if FileAccess.file_exists(path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
