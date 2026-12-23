extends SceneTree

## Headless checks for player feedback and automatic error reports (2026-12-23):
##   - FeedbackClient: text cleaning, payloads, deduplication, URL, device facts
##   - Feedback screen: layout, empty-message error, offline status, category,
##     back navigation in main-menu, overlay and from-settings modes
##   - Main menu: SEND FEEDBACK sits in the column and opens the form
##   - HUD pause menu: SEND FEEDBACK button, signal, labels and layout
##   - Solo mission: the pause-menu feedback button pauses and asks App for the
##     feedback overlay; feedback_state() has the mission facts
## Run from the client folder:
##   godot --headless --path . -s ../tools/test_feedback.gd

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


func _wait_physics(count: int) -> void:
	for i in range(count):
		await physics_frame


func _run() -> void:
	await _run_pure_tests()
	await _run_screen_tests()
	await _run_menu_tests()
	await _run_hud_tests()
	await _run_mission_tests()
	print("")
	if not failures.is_empty():
		for line in failures:
			print("  FAILED: " + line)
	print("FEEDBACK TESTS: %d passed, %d failed" % [passed, failed])
	quit(1 if failed > 0 else 0)


# ---------------------------------------------------------------------------
# FeedbackClient: pure helpers
# ---------------------------------------------------------------------------

func _run_pure_tests() -> void:
	# sanitize_text: control characters become spaces, runs collapse, edges trim, cut.
	_eq(FeedbackClient.sanitize_text("  The\u0007boss\t\tgot  stuck  ", 100), "The boss got stuck", "sanitize_text: control characters and extra spaces go")
	_eq(FeedbackClient.sanitize_text("line one\nline two\r\nthree", 100), "line one line two three", "sanitize_text: line breaks become spaces")
	_eq(FeedbackClient.sanitize_text("abcdef", 3), "abc", "sanitize_text: cuts to the limit")
	_eq(FeedbackClient.sanitize_text("abc def", 4), "abc", "sanitize_text: trims after the cut")
	_eq(FeedbackClient.sanitize_text("", 10), "", "sanitize_text: empty stays empty")

	# clean_multiline: line breaks stay, blank runs shrink, at most 6 lines.
	_eq(FeedbackClient.clean_multiline("  first\r\n\r\n\r\n\r\nsecond  ", 200), "first\n\nsecond", "clean_multiline: keeps one blank line between paragraphs")
	_eq(FeedbackClient.clean_multiline("\n\n  hello  \n\n", 200), "hello", "clean_multiline: trims blank lines at the edges")
	_eq(FeedbackClient.clean_multiline("1\n2\n3\n4\n5\n6\n7\n8", 200), "1\n2\n3\n4\n5\n6", "clean_multiline: keeps at most 6 lines")
	_eq(FeedbackClient.clean_multiline("abcdefghij", 4), "abcd", "clean_multiline: cuts to the limit")
	_eq(FeedbackClient.clean_multiline("   \n\t\n ", 100), "", "clean_multiline: whitespace only becomes empty")

	# Categories and error sources.
	_eq(FeedbackClient.normalize_category("BUG"), "bug", "category: BUG becomes bug")
	_eq(FeedbackClient.normalize_category(" idea "), "idea", "category: idea stays idea")
	_eq(FeedbackClient.normalize_category("compliment"), "other", "category: unknown becomes other")
	_eq(FeedbackClient.normalize_category(""), "other", "category: empty becomes other")
	_eq(FeedbackClient.FEEDBACK_CATEGORIES, ["bug", "idea", "other"] as Array[String], "categories are bug, idea, other")
	_eq(FeedbackClient.normalize_error_source("Promise"), "promise", "error source: Promise becomes promise")
	_eq(FeedbackClient.normalize_error_source("weird"), "other", "error source: unknown becomes other")

	# Server base URL normalization.
	_eq(FeedbackClient.normalize_base_url("wss://grace.fly.dev/"), "https://grace.fly.dev", "URL: wss becomes https, trailing slash goes")
	_eq(FeedbackClient.normalize_base_url("ws://localhost:3000///"), "http://localhost:3000", "URL: ws becomes http, all trailing slashes go")
	_eq(FeedbackClient.normalize_base_url(" https://example.com/base/ "), "https://example.com/base", "URL: https stays, trimmed")
	_eq(FeedbackClient.normalize_base_url("ftp://example.com"), "", "URL: ftp is rejected")
	_eq(FeedbackClient.normalize_base_url("http:/broken"), "", "URL: malformed is rejected")
	_eq(FeedbackClient.normalize_base_url(""), "", "URL: empty stays empty")
	_eq(FeedbackClient.server_base_url(), "", "desktop without --ws= / --server= is offline (no base URL)")

	# Feedback payload.
	_eq(FeedbackClient.build_feedback_payload("   ", "bug", "", {}), {}, "feedback payload: empty message gives no payload")
	var context := {"screen": "mission", "fps": 41}
	var payload: Dictionary = FeedbackClient.build_feedback_payload("  " + "word ".repeat(120) + "end  ", "IDEA", "  ana@example.com  ", context, "pk_abc")
	_eq(str(payload.get("category", "")), "idea", "feedback payload: category normalized")
	_check(str(payload.get("message", "")).length() <= FeedbackClient.MAX_FEEDBACK_CHARS and str(payload.get("message", "")).length() >= 395, "feedback payload: message cut to 400 characters")
	_eq(str(payload.get("message", "")).ends_with("end"), false, "feedback payload: cut at the limit")
	_eq(FeedbackClient.build_feedback_payload("word ".repeat(200), "bug", "", {}).get("message", ""), ("word ".repeat(80)).strip_edges(), "feedback payload: exact cut after 400 characters is trimmed")
	_eq(str(payload.get("contact", "")), "ana@example.com", "feedback payload: contact trimmed")
	_eq(str(payload.get("profileKey", "")), "pk_abc", "feedback payload: profile key attached")
	_eq((payload.get("context", {}) as Dictionary).get("screen", ""), "mission", "feedback payload: context attached")
	(payload.get("context", {}) as Dictionary)["screen"] = "changed"
	_eq(str(context.get("screen", "")), "mission", "feedback payload: context is a copy")
	var short_payload: Dictionary = FeedbackClient.build_feedback_payload("Nice game", "bug", "", {})
	_eq(short_payload.has("profileKey"), false, "feedback payload: no profile key when empty")
	var empty_contact: Dictionary = FeedbackClient.build_feedback_payload("Nice game", "unknown", "x".repeat(200), {})
	_eq(str(empty_contact.get("category", "")), "other", "feedback payload: unknown category becomes other")
	_eq(str(empty_contact.get("contact", "")).length(), FeedbackClient.MAX_CONTACT_CHARS, "feedback payload: contact cut to 80 characters")

	# Error payload.
	_eq(FeedbackClient.build_error_payload({"message": "  "}, {}), {}, "error payload: empty message gives no payload")
	var error: Dictionary = {
		"kind": "console",
		"message": "SCRIPT ERROR: Invalid call. Nonexistent function 'foo'.",
		"source": "https://game/index.js",
		"line": 42,
		"col": 7,
		"stack": "Error: boom\n    at foo (index.js:42)" + "\n" + "x".repeat(3000),
	}
	var error_payload: Dictionary = FeedbackClient.build_error_payload(error, {"screen": "mp_mission", "fps": 30}, "pk_abc")
	_eq(str(error_payload.get("source", "")), "console", "error payload: source console")
	_eq(str(error_payload.get("message", "")), "SCRIPT ERROR: Invalid call. Nonexistent function 'foo'.", "error payload: message kept")
	_check(str(error_payload.get("message", "")).length() <= FeedbackClient.MAX_ERROR_CHARS, "error payload: message within 500 characters")
	_check(str(error_payload.get("stack", "")).length() <= FeedbackClient.MAX_STACK_CHARS, "error payload: stack within 1500 characters")
	_check(str(error_payload.get("stack", "")).begins_with("Error: boom"), "error payload: stack starts with the error")
	var error_context: Dictionary = error_payload.get("context", {})
	_eq(error_context.get("screen", ""), "mp_mission", "error payload: app context kept")
	_eq(error_context.get("errorLine", 0), 42, "error payload: line added to context")
	_eq(error_context.get("errorCol", 0), 7, "error payload: column added to context")
	_eq(str(error_context.get("errorFile", "")), "https://game/index.js", "error payload: file added to context")
	_eq(str(error_payload.get("profileKey", "")), "pk_abc", "error payload: profile key attached")
	var promise_payload: Dictionary = FeedbackClient.build_error_payload({"kind": "promise", "message": "Uncaught (in promise) TypeError: x"}, {})
	_eq(str(promise_payload.get("source", "")), "promise", "error payload: source promise")
	_eq(promise_payload.has("stack"), false, "error payload: no empty stack sent")
	_eq((promise_payload.get("context", {}) as Dictionary).has("errorLine"), false, "error payload: no line added when zero")
	var other_payload: Dictionary = FeedbackClient.build_error_payload({"kind": "weird", "message": "boom", "stack": "  at x  "}, {})
	_eq(str(other_payload.get("source", "")), "other", "error payload: unknown source becomes other")
	_eq(str(other_payload.get("stack", "")), "at x", "error payload: stack cleaned")

	# Error signatures and per-session deduplication.
	var e1 := {"kind": "script", "message": "Uncaught TypeError: x is not a function", "source": "https://game/index.js", "line": 10}
	var e1_dup := {"kind": "script", "message": "uncaught   typeerror: X is NOT a function", "source": "https://game/index.js", "line": 99}
	var e2 := {"kind": "promise", "message": "Uncaught TypeError: x is not a function", "source": "https://game/index.js"}
	var e3 := {"kind": "console", "message": "SCRIPT ERROR: boom", "source": ""}
	var e4 := {"kind": "script", "message": "SCRIPT ERROR: boom", "source": ""}
	_eq(FeedbackClient.error_signature(e1), FeedbackClient.error_signature(e1_dup), "signature: same kind, file and message match")
	_check(FeedbackClient.error_signature(e1) != FeedbackClient.error_signature(e2), "signature: different kind differs")
	_check(FeedbackClient.error_signature(e3) != FeedbackClient.error_signature(e4), "signature: different source differs")
	var seen := {}
	var fresh: Array = FeedbackClient.new_errors([e1, e2, e1_dup, e3, {"kind": "script", "message": "  "}, "junk"], seen, 5)
	_eq(fresh.size(), 3, "new_errors: duplicates, empty and junk entries are dropped")
	_eq(fresh[0], e1, "new_errors: keeps the first copy of an error")
	_eq(fresh[1], e2, "new_errors: keeps different errors")
	_eq(fresh[2], e3, "new_errors: keeps the third unique error")
	_eq(seen.size(), 3, "new_errors: marks each returned error as seen")
	_eq(FeedbackClient.new_errors([e1, e2, e3], seen, 5).size(), 0, "new_errors: nothing new on the second pass")
	var seen_budget := {}
	var budgeted: Array = FeedbackClient.new_errors([e1, e2, e3, e4], seen_budget, 2)
	_eq(budgeted.size(), 2, "new_errors: respects the remaining budget")
	_eq(seen_budget.size(), 2, "new_errors: errors over the budget are not marked seen")
	_eq(FeedbackClient.new_errors([e1, e2, e3, e4], seen_budget, 0).size(), 0, "new_errors: zero budget accepts nothing")
	_eq(FeedbackClient.MAX_REPORTED_ERRORS, 5, "session budget is 5 automatic error reports")

	# Device facts (desktop fallback in headless) and context without App.
	var device: Dictionary = FeedbackClient.device_info()
	_eq(str(device.get("platform", "")), OS.get_name(), "device info: platform is the OS name on desktop")
	_eq(str(device.get("os", "")), OS.get_name(), "device info: os name present")
	_check(str(device.get("osVersion", "")) != "", "device info: os version present")
	_check(int(device.get("cores", 0)) >= 1, "device info: processor count present")
	_check(device.has("screenWidth") and device.has("screenHeight"), "device info: screen size present")
	var ctx: Dictionary = FeedbackClient.collect_context()
	_check(ctx.get("device", {}) is Dictionary, "collect_context: device facts included")
	_eq(str((ctx.get("device", {}) as Dictionary).get("platform", "")), OS.get_name(), "collect_context: device platform matches")
	await process_frame


# ---------------------------------------------------------------------------
# Feedback screen
# ---------------------------------------------------------------------------

func _run_screen_tests() -> void:
	var screen: Control = load("res://src/ui/feedback_screen.gd").new()
	var nav: Array = []
	screen.connect("navigate", func(target: String, payload: Dictionary) -> void: nav.append([target, payload]))
	root.add_child(screen)
	await _wait_frames(4)

	var dbg: Dictionary = screen.get_debug_state()
	_eq(str(dbg.get("screen", "")), "feedback", "screen: reports itself as feedback")
	_eq(bool(dbg.get("overlay", true)), false, "screen: main-menu mode is not an overlay")
	_eq(str(dbg.get("category", "")), "bug", "screen: BUG is the default category")
	_eq(str(dbg.get("categories", [])), str(["bug", "idea", "other"]), "screen: offers bug, idea and other")
	_eq(int(dbg.get("maxMessage", 0)), 400, "screen: message limit is 400 characters")
	_eq(screen._message_edit.placeholder_text, "TYPE WHAT HAPPENED", "screen: message placeholder fits the box")
	_check(screen._contact_edit.placeholder_text.length() <= 31, "screen: contact placeholder fits the box")
	_eq(int(dbg.get("maxContact", 0)), 80, "screen: contact limit is 80 characters")
	var buttons: Dictionary = dbg.get("buttons", {})
	for key in ["bug", "idea", "other", "send", "back"]:
		_check(buttons.has(key), "screen: has the %s button" % key)
	var bug_r: Dictionary = buttons.get("bug", {})
	var idea_r: Dictionary = buttons.get("idea", {})
	var other_r: Dictionary = buttons.get("other", {})
	var send_r: Dictionary = buttons.get("send", {})
	var back_r: Dictionary = buttons.get("back", {})
	_check(float(bug_r.get("y", 0)) == 78.0 and float(idea_r.get("y", 0)) == 78.0 and float(other_r.get("y", 0)) == 78.0, "screen: category buttons share one row")
	_check(float(bug_r.get("x", 0)) < float(idea_r.get("x", 0)) and float(idea_r.get("x", 0)) < float(other_r.get("x", 0)), "screen: category buttons run left to right")
	_check(float(other_r.get("x", 0)) + float(other_r.get("w", 0)) <= 548.0, "screen: category buttons fit the panel")
	_check(float(send_r.get("y", 0)) == 254.0 and float(send_r.get("h", 0)) >= 30.0, "screen: SEND sits at the bottom of the panel")
	_check(float(send_r.get("y", 0)) + float(send_r.get("h", 0)) <= 296.0, "screen: SEND fits inside the panel")
	_check(float(back_r.get("x", 0)) + float(back_r.get("w", 0)) == 532.0, "screen: BACK is flush with the panel right edge")
	_check(float(back_r.get("y", 0)) + float(back_r.get("h", 0)) <= 296.0, "screen: BACK fits inside the panel")
	_check(float(other_r.get("y", 0)) + float(other_r.get("h", 0)) <= 112.0, "screen: category buttons end above the message label (y 112)")
	var message_r: Dictionary = dbg.get("messageEditRect", {})
	var contact_r: Dictionary = dbg.get("contactEditRect", {})
	_check(float(message_r.get("y", 0)) == 128.0 and float(message_r.get("h", 0)) >= 30.0, "screen: message box under its label")
	_check(float(contact_r.get("y", 0)) == 182.0 and float(contact_r.get("h", 0)) >= 30.0, "screen: contact box under its label")
	_check(float(message_r.get("y", 0)) + float(message_r.get("h", 0)) < float(contact_r.get("y", 0)), "screen: message box sits above the contact box")
	_check(float(contact_r.get("x", 0)) + float(contact_r.get("w", 0)) == 532.0, "screen: boxes are flush with the panel right edge")
	_eq(bool(dbg.get("offline", false)), true, "screen: desktop headless has no server and is offline")
	_eq(str(dbg.get("status", "")), "offline", "screen: offline status is shown at start")
	_check(str(dbg.get("statusLine", "")).contains("OFFLINE"), "screen: offline status line explains the state")

	# SEND with an empty message: clear error, nothing sent, focus goes back to the box.
	screen._send_button.pressed.emit()
	await _wait_frames(2)
	dbg = screen.get_debug_state()
	_eq(str(dbg.get("status", "")), "error", "screen: SEND with an empty message shows an error")
	_eq(str(dbg.get("statusLine", "")), "PLEASE TYPE A MESSAGE FIRST.", "screen: empty message error text")
	_eq(int(dbg.get("sent", -1)), 0, "screen: empty message sends nothing")
	_eq(int(dbg.get("failed", -1)), 0, "screen: empty message does not count as a failed request")
	_check(screen._message_edit.has_focus(), "screen: focus returns to the message box")

	# Category buttons change the category.
	screen._category_buttons["idea"].pressed.emit()
	await _wait_frames(1)
	_eq(str(screen.get_debug_state().get("category", "")), "idea", "screen: IDEA button selects the idea category")
	screen._category_buttons["other"].pressed.emit()
	await _wait_frames(1)
	_eq(str(screen.get_debug_state().get("category", "")), "other", "screen: OTHER button selects the other category")
	screen._category_buttons["bug"].pressed.emit()
	await _wait_frames(1)
	_eq(str(screen.get_debug_state().get("category", "")), "bug", "screen: BUG button selects the bug category")

	# Text typed into the boxes is kept (and limited by the LineEdit).
	screen._message_edit.text = "The co-op lobby froze after I reloaded the page"
	screen._contact_edit.text = "ana@example.com"
	await _wait_frames(1)
	dbg = screen.get_debug_state()
	_eq(str(dbg.get("message", "")), "The co-op lobby froze after I reloaded the page", "screen: typed message is kept")
	_eq(str(dbg.get("contact", "")), "ana@example.com", "screen: typed contact is kept")
	_eq(screen._message_edit.max_length, 400, "screen: message box stops at 400 characters")
	_eq(screen._contact_edit.max_length, 80, "screen: contact box stops at 80 characters")

	# SEND while offline: friendly offline status, nothing sent, nothing failed.
	screen._send_button.pressed.emit()
	await _wait_frames(2)
	dbg = screen.get_debug_state()
	_eq(str(dbg.get("status", "")), "offline", "screen: SEND while offline shows the offline status")
	_check(str(dbg.get("statusLine", "")).contains("OFFLINE"), "screen: offline send explains that a server is needed")
	_eq(int(dbg.get("sent", -1)), 0, "screen: offline send sends nothing")
	_eq(int(dbg.get("failed", -1)), 0, "screen: offline send does not count as a failed request")
	_eq(str(dbg.get("message", "")), "The co-op lobby froze after I reloaded the page", "screen: the message stays after an offline send")
	_eq(bool(dbg.get("sending", true)), false, "screen: offline send is not stuck in sending")

	# BACK from the main menu goes to the main menu.
	screen._back_button.pressed.emit()
	await _wait_frames(2)
	_eq(nav.size(), 1, "screen: BACK emits one navigation")
	if nav.size() == 1:
		_eq(str(nav[0][0]), "main_menu", "screen: BACK goes to the main menu from the main menu flow")
		_eq(nav[0][1], {}, "screen: main-menu BACK payload is empty")
	screen.queue_free()
	await _wait_frames(2)

	# Overlay mode (opened from the pause / in-game menu): BACK and ESC close the overlay.
	var overlay: Control = load("res://src/ui/feedback_screen.gd").new()
	overlay.setup({"overlay": true, "returnScreen": "__close_overlay"})
	var overlay_nav: Array = []
	overlay.connect("navigate", func(target: String, payload: Dictionary) -> void: overlay_nav.append([target, payload]))
	root.add_child(overlay)
	await _wait_frames(4)
	_eq(bool(overlay.get_debug_state().get("overlay", false)), true, "overlay screen: reports overlay mode")
	overlay._back_button.pressed.emit()
	await _wait_frames(2)
	_eq(overlay_nav.size(), 1, "overlay screen: BACK emits one navigation")
	if overlay_nav.size() == 1:
		_eq(str(overlay_nav[0][0]), "__close_overlay", "overlay screen: BACK asks App to close the overlay")
	var esc := InputEventAction.new()
	esc.action = "ui_cancel"
	esc.pressed = true
	overlay._unhandled_input(esc)
	await _wait_frames(2)
	_eq(overlay_nav.size(), 2, "overlay screen: ESC emits one navigation")
	if overlay_nav.size() == 2:
		_eq(str(overlay_nav[1][0]), "__close_overlay", "overlay screen: ESC asks App to close the overlay")
	overlay.queue_free()
	await _wait_frames(2)

	# Opened from the settings screen: BACK returns to the settings screen.
	var from_settings: Control = load("res://src/ui/feedback_screen.gd").new()
	from_settings.setup({"from": "settings"})
	var settings_nav: Array = []
	from_settings.connect("navigate", func(target: String, payload: Dictionary) -> void: settings_nav.append([target, payload]))
	root.add_child(from_settings)
	await _wait_frames(4)
	from_settings._back_button.pressed.emit()
	await _wait_frames(2)
	_eq(settings_nav.size(), 1, "from-settings screen: BACK emits one navigation")
	if settings_nav.size() == 1:
		_eq(str(settings_nav[0][0]), "settings", "from-settings screen: BACK returns to settings")
		_eq(settings_nav[0][1], {"from": "main_menu"}, "from-settings screen: settings payload")
	from_settings.queue_free()
	await _wait_frames(2)


# ---------------------------------------------------------------------------
# Main menu
# ---------------------------------------------------------------------------

func _run_menu_tests() -> void:
	var menu: Control = load("res://src/ui/main_menu.gd").new()
	var nav: Array = []
	menu.connect("navigate", func(target: String, payload: Dictionary) -> void: nav.append([target, payload]))
	root.add_child(menu)
	await _wait_frames(4)
	var dbg: Dictionary = menu.get_debug_state()
	var buttons: Dictionary = dbg.get("buttons", {})
	_check(buttons.has("feedback"), "menu: has the SEND FEEDBACK button")
	var feedback_r: Dictionary = buttons.get("feedback", {})
	_check(float(feedback_r.get("x", 999)) == 36.0 and float(feedback_r.get("w", 0)) == 220.0, "menu: SEND FEEDBACK sits in the left column")
	_check(float(feedback_r.get("y", 0)) == 308.0, "menu: SEND FEEDBACK is the seventh item (y 308)")
	_check(float(feedback_r.get("y", 0)) + float(feedback_r.get("h", 0)) <= 340.0, "menu: SEND FEEDBACK ends above the footer strip (y 341)")
	for key in ["play_solo", "tutorial", "combat_arena", "multiplayer", "settings", "credits"]:
		var r: Dictionary = buttons.get(key, {})
		_check(float(r.get("y", 0)) >= 146.0 and float(r.get("y", 999)) < 300.0, "menu: %s still sits in the left column below the title logo" % key)
	var credits_btn: Button = menu._buttons.get("credits", null)
	var feedback_btn: Button = menu._buttons.get("feedback", null)
	_check(credits_btn != null and feedback_btn != null, "menu: credits and feedback buttons exist")
	if credits_btn != null and feedback_btn != null:
		_eq(credits_btn.focus_neighbor_bottom, credits_btn.get_path_to(feedback_btn), "menu: DOWN from CREDITS reaches SEND FEEDBACK")
		_eq(feedback_btn.focus_neighbor_top, feedback_btn.get_path_to(credits_btn), "menu: UP from SEND FEEDBACK reaches CREDITS")
		_eq(feedback_btn.focus_neighbor_bottom, feedback_btn.get_path_to(menu._buttons.get("play_solo", null)), "menu: DOWN from SEND FEEDBACK wraps to PLAY SOLO")
	_eq(int(buttons.size()), 7, "menu: seven buttons (six old + SEND FEEDBACK)")
	if feedback_btn != null:
		feedback_btn.pressed.emit()
	await _wait_frames(2)
	_eq(nav.size(), 1, "menu: SEND FEEDBACK emits one navigation")
	if nav.size() == 1:
		_eq(str(nav[0][0]), "feedback", "menu: SEND FEEDBACK opens the feedback screen")
		_eq(nav[0][1], {"from": "main_menu"}, "menu: payload marks the main menu as the origin")
	menu.queue_free()
	await _wait_frames(2)


# ---------------------------------------------------------------------------
# HUD pause menu
# ---------------------------------------------------------------------------

func _run_hud_tests() -> void:
	var hud: CanvasLayer = load("res://src/arena/arena_hud.gd").new()
	var presses: Array = []
	hud.feedback_requested.connect(func() -> void: presses.append(true))
	root.add_child(hud)
	await _wait_frames(4)
	var dbg: Dictionary = hud.get_debug_state()
	var labels: Dictionary = dbg.get("pauseLabels", {})
	_eq(str(labels.get("resume", "")), "RESUME", "hud: RESUME label unchanged")
	_eq(str(labels.get("settings", "")), "SETTINGS", "hud: SETTINGS label unchanged")
	_eq(str(labels.get("feedback", "")), "SEND FEEDBACK", "hud: SEND FEEDBACK label")
	_eq(str(labels.get("reset", "")), "RESET ARENA", "hud: RESET ARENA label unchanged")
	_eq(str(labels.get("exit", "")), "RETURN TO MENU", "hud: RETURN TO MENU label unchanged")
	hud.show_pause(true)
	await _wait_frames(2)
	dbg = hud.get_debug_state()
	var buttons: Dictionary = dbg.get("buttons", {})
	for key in ["resume", "settings", "feedback", "reset", "exit"]:
		_check(buttons.has(key), "hud: pause menu shows the %s button" % key)
	var resume_r: Dictionary = buttons.get("resume", {})
	var settings_r: Dictionary = buttons.get("settings", {})
	var feedback_r: Dictionary = buttons.get("feedback", {})
	var reset_r: Dictionary = buttons.get("reset", {})
	var exit_r: Dictionary = buttons.get("exit", {})
	_eq(float(feedback_r.get("x", 0)), 208.0, "hud: SEND FEEDBACK x position")
	_eq(float(feedback_r.get("y", 0)), 184.0, "hud: SEND FEEDBACK y position")
	_eq(float(feedback_r.get("w", 0)), 224.0, "hud: SEND FEEDBACK width")
	_check(float(feedback_r.get("h", 0)) >= 29.0, "hud: SEND FEEDBACK height")
	for pair in [["resume", resume_r], ["settings", settings_r], ["reset", reset_r], ["exit", exit_r]]:
		_check(float((pair[1] as Dictionary).get("w", 0)) == 224.0 and float((pair[1] as Dictionary).get("x", 0)) == 208.0, "hud: %s shares the SEND FEEDBACK column" % str(pair[0]))
		_check(float((pair[1] as Dictionary).get("x", 0)) + float((pair[1] as Dictionary).get("w", 0)) == 432.0, "hud: %s is centred on the 320 line" % str(pair[0]))
	_check(float(exit_r.get("x", 0)) >= 170.0 and float(exit_r.get("x", 0)) + float(exit_r.get("w", 0)) <= 470.0, "hud: pause buttons fit inside the 300 px panel (170..470)")
	_check(float(resume_r.get("y", 0)) < float(settings_r.get("y", 0)) and float(settings_r.get("y", 0)) < float(feedback_r.get("y", 0)), "hud: buttons run RESUME, SETTINGS, SEND FEEDBACK")
	_check(float(feedback_r.get("y", 0)) < float(reset_r.get("y", 0)) and float(reset_r.get("y", 0)) < float(exit_r.get("y", 0)), "hud: SEND FEEDBACK sits above RESET and EXIT")
	_check(float(resume_r.get("y", 0)) >= 112.0, "hud: RESUME starts below the pause title and divider")
	var previous_bottom := -1.0
	var no_overlap := true
	for r in [resume_r, settings_r, feedback_r, reset_r, exit_r]:
		if float(r.get("y", 0)) < previous_bottom:
			no_overlap = false
		previous_bottom = float(r.get("y", 0)) + float(r.get("h", 0))
	_check(no_overlap, "hud: pause buttons do not overlap")
	_check(previous_bottom <= 312.0 - 16.0, "hud: pause buttons leave room for the hint inside the panel")
	_eq(str(dbg.get("focused", "")), "RESUME", "hud: RESUME starts focused when the pause opens")
	var resume_btn: Button = hud._resume_button
	var settings_btn: Button = hud._pause_settings_button
	var feedback_btn: Button = hud._pause_feedback_button
	var focus_btn: Button = hud._pause_settings_button
	_eq(settings_btn.focus_neighbor_bottom, settings_btn.get_path_to(feedback_btn), "hud: DOWN from SETTINGS reaches SEND FEEDBACK")
	_eq(feedback_btn.focus_neighbor_top, feedback_btn.get_path_to(settings_btn), "hud: UP from SEND FEEDBACK reaches SETTINGS")
	_eq(feedback_btn.focus_neighbor_bottom, feedback_btn.get_path_to(hud._reset_button), "hud: DOWN from SEND FEEDBACK reaches RESET")
	_eq(resume_btn.focus_neighbor_top, resume_btn.get_path_to(hud._exit_button), "hud: UP from RESUME wraps to EXIT")
	feedback_btn.grab_focus()
	await _wait_frames(2)
	_eq(str(hud.get_debug_state().get("focused", "")), "SEND FEEDBACK", "hud: SEND FEEDBACK takes keyboard focus")
	feedback_btn.pressed.emit()
	await _wait_frames(2)
	_eq(presses.size(), 1, "hud: SEND FEEDBACK emits feedback_requested")
	hud.show_pause(false)
	await _wait_frames(2)
	_eq(feedback_btn.has_focus(), false, "hud: closing the pause releases the SEND FEEDBACK focus")
	# Back from an overlay: RESUME takes keyboard focus again.
	hud.show_pause(true)
	await _wait_frames(2)
	focus_btn.grab_focus()
	focus_btn.release_focus()
	await _wait_frames(1)
	_eq(hud.get_debug_state().get("focused", ""), "", "hud: no pause button focused after an overlay closes")
	hud.refocus_pause()
	await _wait_frames(2)
	_eq(str(hud.get_debug_state().get("focused", "")), "RESUME", "hud: refocus_pause puts focus back on RESUME")
	hud.show_pause(false)
	await _wait_frames(2)
	hud.queue_free()
	await _wait_frames(2)


# ---------------------------------------------------------------------------
# Solo mission: pause-menu feedback -> overlay request
# ---------------------------------------------------------------------------

func _run_mission_tests() -> void:
	var hero_def: Dictionary = {}
	for entry in _read_json("res://data/heroes.json").get("heroes", []):
		if entry is Dictionary and str((entry as Dictionary).get("id", "")) == "archer":
			hero_def = entry
			break
	var hero_name := str(hero_def.get("name", "Archer"))
	var mission_node = load("res://src/mission/mission.gd").new()
	mission_node.setup({
		"mode": "solo", "heroId": "archer", "heroName": hero_name,
		"missionId": "mission_1_bandit_territory", "missionName": "Bandit Territory",
		"players": [{"slot": 0, "name": "PLAYER 1", "heroId": "archer", "heroName": hero_name}],
		"cutsceneDone": true,
	})
	var nav: Array = []
	mission_node.connect("navigate", func(target: String, payload: Dictionary) -> void: nav.append([target, payload]))
	root.add_child(mission_node)
	await _wait_frames(4)

	await _wait_physics(3)
	_eq(nav.size(), 0, "mission: no navigation at the start of play")
	_eq(bool(mission_node._paused), false, "mission: play runs from the start (cutsceneDone)")
	_eq(str(mission_node._weekly_base_url()), "", "mission: weekly/feedback base URL comes from FeedbackClient (offline without --ws=)")

	# Pause menu SEND FEEDBACK: pauses the mission and asks App for the overlay.
	mission_node._open_pause()
	await _wait_frames(2)
	_eq(bool(mission_node._paused), true, "mission: pause menu opens")
	mission_node.hud._pause_feedback_button.pressed.emit()
	await _wait_frames(2)
	_eq(nav.size(), 1, "mission: pause-menu SEND FEEDBACK emits one navigation")
	if nav.size() == 1:
		_eq(str(nav[0][0]), "feedback", "mission: asks App for the feedback screen")
		_eq(nav[0][1], {"overlay": true}, "mission: asks for the feedback overlay")
	_eq(bool(mission_node._paused), true, "mission: the mission stays paused under the feedback form")
	_eq(str(mission_node.get_debug_state().get("overlay", "")), "none", "mission: no result overlay opens with the feedback form")

	var facts: Dictionary = mission_node.feedback_state()
	_eq(str(facts.get("missionId", "")), "mission_1_bandit_territory", "mission: feedback state names the mission")
	_eq(str(facts.get("missionPhase", "")), "solo", "mission: feedback state marks solo play")
	_eq(bool(facts.get("paused", false)), true, "mission: feedback state reports paused")
	_check(facts.has("section") and facts.has("enemies") and facts.has("missionTime"), "mission: feedback state has section, enemies and time")
	var context: Dictionary = mission_node.feedback_state()
	_eq(str(context.get("inOverlay", "")), "none", "mission: feedback state names the result overlay")

	# After the overlay closes App calls on_overlay_closed: RESUME takes focus back.
	mission_node.hud._pause_feedback_button.grab_focus()
	mission_node.on_overlay_closed()
	await _wait_frames(2)
	_eq(str(mission_node.hud.get_debug_state().get("focused", "")), "RESUME", "mission: pause menu takes focus back after an overlay closes")

	# RESUMING after the overlay closed still works.
	mission_node._resume()
	await _wait_frames(2)
	_eq(bool(mission_node._paused), false, "mission: RESUME works after the feedback flow")
	mission_node.queue_free()
	await _wait_frames(2)


func _read_json(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	return parsed if parsed is Dictionary else {}
