extends "res://src/ui/screen_base.gd"

## Phase 5 multiplayer menu: player name, Create Party, Join Party with a room
## code, Enter Room Code (the code field on the same panel) and Back to Main
## Menu. Talks to the authoritative server through the Net autoload.
## Dressed in the main-menu style: storm-castle backdrop, gold title with
## diamonds, plain-text menu items with the animated gold highlight and the
## main-menu footer strip.

const CODE_LENGTH := 6
const CODE_ALPHABET := "ABCDEFGHJKMNPQRSTUVWXYZ23456789"

var _buttons := {}
var _name_edit: LineEdit
var _code_edit: LineEdit
var _chrome: Control
var _status_text := ""
var _status_color := UiKit.COLOR_MUTED
var _pending_action := ""
var _auto_join_code := ""
var _auto_join_armed := false
var _last_join_attempt := ""
var _focus_layer: Control = null
var _time := 0.0
# Recovery when the server still has this session in an old party (for example
# after a page reload on the result screen): leave that party and run the
# pressed action once more.
var _inflight_action := ""
var _retry_after_leave := ""
var _leave_retries := 0


func _ready() -> void:
	_add_backdrop(0.58)
	_chrome = _add_chrome(_draw_chrome)
	_build_controls()
	_focus_layer = _add_chrome(_draw_focus_layer)
	set_process(true)

	Net.connection_changed.connect(_on_connection_changed)
	Net.server_error.connect(_on_server_error)
	Net.room_closed.connect(_on_room_closed)
	Net.room_state_changed.connect(_on_room_state)

	_auto_join_code = Net.invited_room_code()
	if not _auto_join_code.is_empty():
		_auto_join_armed = true
		if _code_edit != null and is_instance_valid(_code_edit):
			_code_edit.text = _auto_join_code
		_status_text = "INVITE FOR ROOM %s - JOINING..." % _auto_join_code
		_status_color = UiKit.COLOR_AMBER
	# Reuse a name typed on an earlier visit.
	if Net.display_name.strip_edges() != "" and _name_edit != null and is_instance_valid(_name_edit) and _name_edit.text.strip_edges().is_empty():
		_name_edit.text = Net.display_name

	Net.ensure_connected(_current_name())
	_refresh_status()
	if _auto_join_armed and Net.status == "connected":
		_try_auto_join()
	if _chrome != null:
		_chrome.queue_redraw()


func _process(delta: float) -> void:
	_time += delta
	if _focus_layer != null and is_instance_valid(_focus_layer):
		_focus_layer.queue_redraw()


func _build_controls() -> void:
	_name_edit = LineEdit.new()
	_name_edit.max_length = 24
	_name_edit.placeholder_text = "Hero name"
	_name_edit.alignment = HORIZONTAL_ALIGNMENT_CENTER
	_name_edit.context_menu_enabled = false
	_name_edit.virtual_keyboard_enabled = false
	UiKit.style_line_edit(_name_edit)
	_name_edit.text = Net.display_name
	_name_edit.text_changed.connect(_on_name_changed)
	_name_edit.text_submitted.connect(func(_t: String) -> void: _on_create_pressed())
	_place(_name_edit, 175, 104, 290, 24)
	add_child(_name_edit)

	var create_btn := MenuStyle.make_menu_button("CREATE PARTY", 16, true, 290)
	_place(create_btn, 175, 136, 290, 24)
	add_child(create_btn)
	_wire_hover_focus(create_btn)
	create_btn.pressed.connect(_on_create_pressed)
	_buttons["create_party"] = create_btn

	_code_edit = LineEdit.new()
	_code_edit.max_length = CODE_LENGTH
	_code_edit.placeholder_text = "CODE"
	_code_edit.alignment = HORIZONTAL_ALIGNMENT_CENTER
	_code_edit.context_menu_enabled = false
	_code_edit.virtual_keyboard_enabled = false
	UiKit.style_line_edit(_code_edit)
	_code_edit.text_changed.connect(_on_code_changed)
	_code_edit.text_submitted.connect(func(_t: String) -> void: _on_join_pressed())
	_place(_code_edit, 175, 201, 140, 24)
	add_child(_code_edit)

	var join_btn := MenuStyle.make_menu_button("JOIN PARTY", 16, true, 150)
	_place(join_btn, 330, 201, 150, 24)
	add_child(join_btn)
	_wire_hover_focus(join_btn)
	join_btn.pressed.connect(_on_join_pressed)
	_buttons["join_party"] = join_btn

	var back_btn := MenuStyle.make_menu_button("BACK TO MAIN MENU", 16, true, 290)
	_place(back_btn, 175, 270, 290, 24)
	add_child(back_btn)
	_wire_hover_focus(back_btn)
	back_btn.pressed.connect(_go_back)
	_buttons["back"] = back_btn
	UiKit.link_vertical_focus([create_btn, _code_edit, join_btn, back_btn], true)
	create_btn.grab_focus()


func _go_back() -> void:
	if _auto_join_armed and Net.status == "connected" and _pending_action.is_empty():
		# Leave the online session when backing out of the multiplayer menu.
		Net.disconnect_from_server()
	go("main_menu")


func _current_name() -> String:
	var text := ""
	if _name_edit != null and is_instance_valid(_name_edit):
		text = _name_edit.text.strip_edges()
	if text.is_empty():
		text = Net.display_name
	text = text.substr(0, 24)
	return text


func _on_name_changed(new_text: String) -> void:
	if new_text.length() > 24:
		_name_edit.text = new_text.substr(0, 24)
		_name_edit.caret_column = 24
	if not _name_edit.text.strip_edges().is_empty():
		Net.set_display_name(_name_edit.text)


func _on_code_changed(new_text: String) -> void:
	var filtered := ""
	var upper := new_text.to_upper()
	for i in upper.length():
		var ch := upper[i]
		if CODE_ALPHABET.contains(ch):
			filtered += ch
	if filtered.length() > CODE_LENGTH:
		filtered = filtered.substr(0, CODE_LENGTH)
	if filtered != new_text:
		_code_edit.text = filtered
		_code_edit.caret_column = filtered.length()
	_repaint()


func _set_status(text: String, color: Color) -> void:
	_status_text = text
	_status_color = color
	_repaint()


func _repaint() -> void:
	if _chrome != null and is_instance_valid(_chrome):
		_chrome.queue_redraw()


func _refresh_status() -> void:
	match Net.status:
		"connected":
			_set_status("ONLINE - READY TO CREATE OR JOIN A PARTY", UiKit.COLOR_GREEN)
		"connecting":
			_set_status("CONNECTING TO THE GAME SERVER...", UiKit.COLOR_AMBER)
		"reconnecting":
			_set_status("RECONNECTING...", UiKit.COLOR_AMBER)
		_:
			_set_status("OFFLINE - PRESS CREATE OR JOIN TO RETRY", UiKit.COLOR_AMBER)


func _on_connection_changed() -> void:
	if Net.status == "connected" and not _pending_action.is_empty():
		var action := _pending_action
		_pending_action = ""
		_execute(action)
		return
	if Net.status == "connected":
		_set_status("ONLINE - READY TO CREATE OR JOIN A PARTY", UiKit.COLOR_GREEN)
		if _auto_join_armed and _pending_action.is_empty() and not Net.is_in_room():
			_try_auto_join()
		return
	_refresh_status()


func _on_server_error(code: String, message: String) -> void:
	_pending_action = ""
	match code:
		"room_not_found":
			_auto_join_armed = false
			_set_status("ROOM NOT FOUND. CHECK THE 6-CHARACTER CODE.", UiKit.COLOR_RED)
		"room_full":
			_auto_join_armed = false
			_set_status("ROOM IS FULL (4 PLAYERS MAXIMUM).", UiKit.COLOR_RED)
		"already_in_room":
			if _leave_retries < 1 and _inflight_action != "":
				_leave_retries += 1
				_retry_after_leave = _inflight_action
				_set_status("LEAVING THE OLD PARTY...", UiKit.COLOR_AMBER)
				Net.leave_party()
			else:
				_retry_after_leave = ""
				_set_status("STILL IN ANOTHER PARTY. PRESS BACK AND OPEN MULTIPLAYER AGAIN.", UiKit.COLOR_RED)
		_:
			_set_status(message.to_upper(), UiKit.COLOR_RED)


func _on_room_closed(_reason: String, _message: String) -> void:
	_auto_join_armed = false
	_pending_action = ""
	if not _retry_after_leave.is_empty():
		var action := _retry_after_leave
		_retry_after_leave = ""
		_execute(action)
		return
	_set_status("YOU LEFT THE PARTY.", UiKit.COLOR_MUTED)


func _on_room_state(_room: Dictionary) -> void:
	# Navigation to the lobby is handled by App (it swaps the screen for every player).
	# The server answered with room state: any stale-party recovery is finished.
	_leave_retries = 0
	_retry_after_leave = ""


func _run_when_connected(action: String) -> void:
	if Net.status == "connected":
		_execute(action)
		return
	_pending_action = action
	if Net.status == "offline":
		Net.ensure_connected(_current_name())
	_set_status("CONNECTING TO THE GAME SERVER...", UiKit.COLOR_AMBER)


func _execute(action: String) -> void:
	if Net.status != "connected":
		_refresh_status()
		return
	match action:
		"create":
			_inflight_action = "create"
			_set_status("CREATING PARTY...", UiKit.COLOR_AMBER)
			Net.create_party()
		"join":
			var code := _code_edit.text.strip_edges().to_upper()
			_last_join_attempt = code
			if code.length() != CODE_LENGTH:
				_set_status("ENTER A 6-CHARACTER ROOM CODE.", UiKit.COLOR_AMBER)
				return
			_inflight_action = "join"
			_set_status("JOINING ROOM %s..." % code, UiKit.COLOR_AMBER)
			Net.join_party(code)


func _try_auto_join() -> void:
	if not _auto_join_armed:
		return
	_auto_join_armed = false
	if _code_edit != null and is_instance_valid(_code_edit):
		_code_edit.text = _auto_join_code
	_run_when_connected("join")


func _on_create_pressed() -> void:
	_leave_retries = 0
	var name_text := _current_name()
	Net.set_display_name(name_text)
	Net.ensure_connected(name_text)
	_auto_join_armed = false
	_run_when_connected("create")


func _on_join_pressed() -> void:
	_leave_retries = 0
	var name_text := _current_name()
	Net.set_display_name(name_text)
	Net.ensure_connected(name_text)
	_auto_join_armed = false
	_run_when_connected("join")


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		_go_back()
		get_viewport().set_input_as_handled()


func _draw_chrome(ci: CanvasItem) -> void:
	MenuStyle.draw_title(ci, "MULTIPLAYER", "PARTY PLAY - 1 TO 4 HEROES")
	UiKit.draw_panel(ci, Rect2(150, 80, 340, 250), UiKit.COLOR_PANEL, UiKit.COLOR_PANEL_BORDER, true, true)
	UiKit.draw_text_centered(ci, "YOUR NAME", 320, 90, 8, UiKit.COLOR_MUTED)
	UiKit.draw_divider(ci, 175, 465, 174)
	UiKit.draw_text_centered(ci, "ROOM CODE", 320, 184, 8, UiKit.COLOR_MUTED)
	UiKit.draw_text_centered(ci, "OR OPEN AN INVITE LINK (PAGE?ROOM=CODE) TO JOIN AUTOMATICALLY", 320, 234, 8, UiKit.COLOR_MUTED)
	UiKit.draw_text_centered(ci, "CODE USES A-Z AND 2-9 (NO 0, 1, I, L, O)", 320, 248, 8, UiKit.COLOR_MUTED)
	# Status bar.
	UiKit.draw_panel(ci, Rect2(160, 300, 320, 22), Color("0a1526"), UiKit.COLOR_PANEL_BORDER, false, false, false)
	UiKit.draw_text_centered(ci, _status_text, 320, 307, 8, _status_color)
	# Footer strip: version left, hints right (same as the main menu).
	MenuStyle.draw_footer(ci, "ESC: BACK   F11: FULLSCREEN")


func _draw_focus_layer(ci: CanvasItem) -> void:
	MenuStyle.draw_focus_for(ci, [_buttons.get("create_party", null), _buttons.get("join_party", null), _buttons.get("back", null)], _time)


func get_debug_state() -> Dictionary:
	var code_text := ""
	var name_text := ""
	if _code_edit != null and is_instance_valid(_code_edit):
		code_text = _code_edit.text
	if _name_edit != null and is_instance_valid(_name_edit):
		name_text = _name_edit.text
	return {
		"view": "menu",
		"statusText": _status_text,
		"roomCode": code_text,
		"name": name_text,
		"lastJoinAttempt": _last_join_attempt,
		"pendingAction": _pending_action,
		"invitedCode": Net.invited_room_code(),
		"buttons": _button_rects(_buttons),
		"lineEdits": {
			"name": _rect_info(_name_edit) if _name_edit != null and is_instance_valid(_name_edit) else {},
			"code": _rect_info(_code_edit) if _code_edit != null and is_instance_valid(_code_edit) else {},
		},
		"net": Net.get_debug_state(),
	}
