extends "res://src/ui/screen_base.gd"

## Phase 5 multiplayer menu: player name, Create Party, Join Party with a room
## code, Enter Room Code (the code field on the same panel) and Back to Main
## Menu. Talks to the authoritative server through the Net autoload.
## Phase 10: FIND A PARTY opens a second view that lists the open lobby
## parties with a free seat (refreshed every 2 s); press a party to join it.
## Dressed in the main-menu style: storm-castle backdrop, gold title with
## diamonds, plain-text menu items with the animated gold highlight and the
## main-menu footer strip.

const CODE_LENGTH := 6
const CODE_ALPHABET := "ABCDEFGHJKMNPQRSTUVWXYZ23456789"
const LIST_POLL_SECONDS := 2.0
const LIST_MAX_ROWS := 5
const STATUS_RECT := Rect2(160, 296, 320, 28)
const STATUS_PADDING := Vector2(6, 2)

var _buttons := {}
var _name_edit: LineEdit
var _code_edit: LineEdit
var _chrome: Control
var _status_text := ""
var _status_color := UiKit.COLOR_MUTED
# A notice from Net (connection lost during a mission, rejoin failed) stays on
# show until the player presses a menu button, even after the connection
# attempt that runs on menu entry succeeds or fails.
var _pinned_notice := ""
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
# Phase 10: "menu" is the create/join panel, "list" is the find-a-party list.
var _view := "menu"
var _list_box: Control = null
var _list_buttons := {}
var _list_refresh_btn: Button = null
var _list_back_btn: Button = null
var _list_poll_timer := 0.0
var _list_signature := ""
var _list_loading := false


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
	Net.room_list_received.connect(_on_room_list)

	# A failed mid-mission rejoin or a lost connection leaves a short notice for
	# this screen. Read it before connecting so the entry connection attempt
	# cannot replace it with the offline line.
	var had_notice := not Net.last_notice.is_empty()
	if had_notice:
		_pinned_notice = Net.last_notice.to_upper()
		Net.last_notice = ""

	_auto_join_code = Net.invited_room_code()
	if not _auto_join_code.is_empty():
		if _code_edit != null and is_instance_valid(_code_edit):
			_code_edit.text = _auto_join_code
		# An invite link joins automatically on a normal visit. After a timeout or
		# a failed rejoin the code is only filled in: the player presses JOIN
		# PARTY to come back into the running mission as a new player.
		if not had_notice:
			_auto_join_armed = true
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
	# Phase 10: keep the find-a-party list fresh while it is open.
	if _view == "list" and Net.status == "connected":
		_list_poll_timer -= delta
		if _list_poll_timer <= 0.0:
			_list_poll_timer = LIST_POLL_SECONDS
			Net.request_room_list()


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
	_place(_name_edit, 175, 92, 290, 24)
	add_child(_name_edit)

	var create_btn := MenuStyle.make_menu_button("CREATE PARTY", 16, true, 290)
	_place(create_btn, 175, 124, 290, 24)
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
	_place(_code_edit, 175, 174, 140, 24)
	add_child(_code_edit)

	var join_btn := MenuStyle.make_menu_button("JOIN PARTY", 16, true, 150)
	_place(join_btn, 330, 174, 150, 24)
	add_child(join_btn)
	_wire_hover_focus(join_btn)
	join_btn.pressed.connect(_on_join_pressed)
	_buttons["join_party"] = join_btn

	var find_btn := MenuStyle.make_menu_button("FIND A PARTY", 16, true, 290)
	_place(find_btn, 175, 208, 290, 24)
	add_child(find_btn)
	_wire_hover_focus(find_btn)
	find_btn.pressed.connect(_on_find_pressed)
	_buttons["find_party"] = find_btn

	var back_btn := MenuStyle.make_menu_button("BACK TO MAIN MENU", 16, true, 290)
	_place(back_btn, 175, 268, 290, 24)
	add_child(back_btn)
	_wire_hover_focus(back_btn)
	back_btn.pressed.connect(_go_back)
	_buttons["back"] = back_btn

	# Phase 10: find-a-party view (row buttons are built from the room.list answer).
	_list_box = Control.new()
	_list_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_place(_list_box, 0, 0, 10, 10)
	add_child(_list_box)
	_list_refresh_btn = MenuStyle.make_menu_button("REFRESH", 8, false, 140)
	_place(_list_refresh_btn, 175, 268, 140, 24)
	_list_refresh_btn.visible = false
	add_child(_list_refresh_btn)
	_wire_hover_focus(_list_refresh_btn)
	_list_refresh_btn.pressed.connect(_on_refresh_pressed)
	_list_back_btn = MenuStyle.make_menu_button("BACK", 8, false, 140)
	_place(_list_back_btn, 325, 268, 140, 24)
	_list_back_btn.visible = false
	add_child(_list_back_btn)
	_wire_hover_focus(_list_back_btn)
	_list_back_btn.pressed.connect(_close_list)

	UiKit.link_vertical_focus([create_btn, _code_edit, join_btn, find_btn, back_btn], true)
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
	if not _pinned_notice.is_empty():
		_set_status(_pinned_notice, UiKit.COLOR_AMBER)
		return
	match Net.status:
		"connected":
			if _view == "list":
				_set_status("ONLINE - CHOOSE AN OPEN PARTY", UiKit.COLOR_GREEN)
			else:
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
		if _view == "list":
			_list_poll_timer = 0.0
		_refresh_status()
		if _auto_join_armed and _pending_action.is_empty() and not Net.is_in_room():
			_try_auto_join()
		return
	_refresh_status()


func _on_server_error(code: String, message: String) -> void:
	_pending_action = ""
	_pinned_notice = ""
	if _view == "list":
		# A join from the list failed (full or closed): refresh the list soon.
		_list_poll_timer = 0.15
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


func _on_room_closed(reason: String, message: String) -> void:
	_auto_join_armed = false
	_pending_action = ""
	_pinned_notice = ""
	if not _retry_after_leave.is_empty():
		var action := _retry_after_leave
		_retry_after_leave = ""
		_execute(action)
		return
	if reason == "rejoin_failed" or reason == "session_expired" or reason == "connection_lost":
		# The running mission could not be rejoined: explain why instead of "you left".
		Net.last_notice = ""
		_set_status(message.to_upper() if message != "" else "COULD NOT REJOIN THE PARTY.", UiKit.COLOR_AMBER)
		return
	_set_status("YOU LEFT THE PARTY.", UiKit.COLOR_MUTED)


func _on_room_state(_room: Dictionary) -> void:
	# Navigation to the lobby is handled by App (it swaps the screen for every player).
	# The server answered with room state: any stale-party recovery is finished.
	_leave_retries = 0
	_retry_after_leave = ""


func _run_when_connected(action: String) -> void:
	# The player pressed a button: the entry notice has done its job.
	_pinned_notice = ""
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
		"list":
			_open_list()


# ---------------------------------------------------------------------------
# Phase 10: find a party
# ---------------------------------------------------------------------------

func _on_find_pressed() -> void:
	_leave_retries = 0
	var name_text := _current_name()
	Net.set_display_name(name_text)
	Net.ensure_connected(name_text)
	_auto_join_armed = false
	_run_when_connected("list")


func _open_list() -> void:
	_view = "list"
	_list_signature = "<none>"
	_list_loading = true
	_set_menu_controls_visible(false)
	_set_list_controls_visible(true)
	_rebuild_list_rows([])
	_set_status("SEARCHING FOR OPEN PARTIES...", UiKit.COLOR_AMBER)
	_list_poll_timer = LIST_POLL_SECONDS
	Net.request_room_list()


func _close_list() -> void:
	if _view != "list":
		return
	_view = "menu"
	_pending_action = ""
	_set_list_controls_visible(false)
	_set_menu_controls_visible(true)
	_list_loading = false
	_refresh_status()
	var find_btn: Button = _buttons.get("find_party", null)
	if find_btn != null and is_instance_valid(find_btn) and find_btn.is_visible_in_tree():
		find_btn.grab_focus()
	_repaint()


func _on_refresh_pressed() -> void:
	if Net.status != "connected":
		_list_poll_timer = 0.0
		_refresh_status()
		return
	_list_loading = true
	_list_poll_timer = LIST_POLL_SECONDS
	_set_status("REFRESHING OPEN PARTIES...", UiKit.COLOR_AMBER)
	Net.request_room_list()


func _set_menu_controls_visible(show_controls: bool) -> void:
	for key in ["create_party", "join_party", "find_party", "back"]:
		var btn: Button = _buttons.get(key, null)
		if btn != null and is_instance_valid(btn):
			btn.visible = show_controls
	if _name_edit != null and is_instance_valid(_name_edit):
		_name_edit.visible = show_controls
	if _code_edit != null and is_instance_valid(_code_edit):
		_code_edit.visible = show_controls


func _set_list_controls_visible(show_controls: bool) -> void:
	if _list_box != null and is_instance_valid(_list_box):
		_list_box.visible = show_controls
	if _list_refresh_btn != null and is_instance_valid(_list_refresh_btn):
		_list_refresh_btn.visible = show_controls
	if _list_back_btn != null and is_instance_valid(_list_back_btn):
		_list_back_btn.visible = show_controls


func _on_room_list(rooms: Array) -> void:
	if _view != "list":
		return
	_list_loading = false
	if _status_text.begins_with("SEARCHING") or _status_text.begins_with("REFRESHING"):
		# The poll answered: replace the searching line with the ready line.
		_status_text = "ONLINE - CHOOSE AN OPEN PARTY"
		_status_color = UiKit.COLOR_GREEN
	var signature := ""
	for entry in rooms:
		if entry is Dictionary:
			var r: Dictionary = entry
			signature += "%s|%s|%d|%d|%d|%d;" % [
				str(r.get("code", "")), str(r.get("hostName", "")), int(r.get("players", 0)),
				int(r.get("humans", 0)), int(r.get("cpus", 0)), int(r.get("maxPlayers", 4)),
			]
	if signature == _list_signature:
		_repaint()
		return
	_list_signature = signature
	_rebuild_list_rows(rooms)
	_repaint()


func _rebuild_list_rows(rooms: Array) -> void:
	if _list_box == null or not is_instance_valid(_list_box):
		return
	var focused_code := ""
	for code in _list_buttons:
		var old: Button = _list_buttons[code]
		if is_instance_valid(old) and old.has_focus():
			focused_code = code
	for child in _list_box.get_children():
		_list_box.remove_child(child)
		child.queue_free()
	_list_buttons = {}
	var count := mini(rooms.size(), LIST_MAX_ROWS)
	for i in count:
		var entry: Dictionary = rooms[i]
		var code := str(entry.get("code", ""))
		var host := str(entry.get("hostName", "HOST")).substr(0, 12).to_upper()
		var players := int(entry.get("players", 0))
		var max_players := int(entry.get("maxPlayers", 4))
		var cpus := int(entry.get("cpus", 0))
		var label := "%s - %s - %d/%d" % [code, host, players, max_players]
		if cpus > 0:
			label += " - %d CPU" % cpus
		var btn := MenuStyle.make_menu_button(label, 8, true, 290)
		_place(btn, 175, 100 + i * 33, 290, 24)
		_list_box.add_child(btn)
		_wire_hover_focus(btn)
		btn.pressed.connect(func() -> void: _join_listed(code))
		_list_buttons[code] = btn
	var chain: Array = _list_buttons.values()
	chain.append(_list_refresh_btn)
	chain.append(_list_back_btn)
	UiKit.link_vertical_focus(chain, true)
	var target: Button = _list_buttons.get(focused_code, null)
	if target == null and not _list_buttons.is_empty():
		target = _list_buttons.values()[0]
	if target == null:
		target = _list_refresh_btn
	if target != null and is_instance_valid(target) and target.is_visible_in_tree():
		target.grab_focus.call_deferred()


func _join_listed(code: String) -> void:
	if code.is_empty():
		return
	_leave_retries = 0
	_pinned_notice = ""
	_auto_join_armed = false
	if _code_edit != null and is_instance_valid(_code_edit):
		_code_edit.text = code
	Net.set_display_name(_current_name())
	if Net.status != "connected":
		Net.ensure_connected(_current_name())
		_pending_action = "join"
		_set_status("CONNECTING TO THE GAME SERVER...", UiKit.COLOR_AMBER)
		return
	_inflight_action = "join"
	_last_join_attempt = code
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
		if _view == "list":
			_close_list()
		else:
			_go_back()
		get_viewport().set_input_as_handled()


func _draw_chrome(ci: CanvasItem) -> void:
	MenuStyle.draw_title(ci, "MULTIPLAYER", "PARTY PLAY - 1 TO 4 HEROES")
	UiKit.draw_panel(ci, Rect2(150, 76, 340, 252), UiKit.COLOR_PANEL, UiKit.COLOR_PANEL_BORDER, true, true)
	if _view == "list":
		UiKit.draw_text(ci, "FIND A PARTY - OPEN PARTIES", Vector2(166, 86), 8, UiKit.COLOR_GOLD, true)
		if _list_loading:
			UiKit.draw_text_right(ci, "REFRESHING...", 474, 86, 8, UiKit.COLOR_AMBER, true)
		else:
			UiKit.draw_text_right(ci, "LIVE", 474, 86, 8, UiKit.COLOR_GREEN, true)
		if Net.room_list.is_empty():
			if _list_loading:
				UiKit.draw_text_centered(ci, "SEARCHING FOR OPEN PARTIES...", 320, 140, 8, UiKit.COLOR_CREAM, true)
			else:
				UiKit.draw_text_centered(ci, "NO OPEN PARTIES RIGHT NOW", 320, 140, 8, UiKit.COLOR_CREAM, true)
				UiKit.draw_text_centered(ci, "CREATE A PARTY OR PRESS REFRESH", 320, 156, 8, UiKit.COLOR_MUTED)
	else:
		UiKit.draw_text_centered(ci, "YOUR NAME", 320, 82, 8, UiKit.COLOR_MUTED)
		UiKit.draw_divider(ci, 175, 465, 160)
		UiKit.draw_text_centered(ci, "ROOM CODE", 320, 163, 8, UiKit.COLOR_MUTED)
		UiKit.draw_text_centered(ci, "OR OPEN AN INVITE LINK (PAGE?ROOM=CODE) TO JOIN AUTOMATICALLY", 320, 244, 8, UiKit.COLOR_MUTED)
		UiKit.draw_text_centered(ci, "CODE USES A-Z AND 2-9 (NO 0, 1, I, L, O)", 320, 255, 8, UiKit.COLOR_MUTED)
	# Status bar: long messages wrap onto two lines so they stay inside the panel.
	UiKit.draw_panel(ci, STATUS_RECT, Color("0a1526"), UiKit.COLOR_PANEL_BORDER, false, false, false)
	UiKit.draw_text_fitted_centered(ci, _status_text, STATUS_RECT, 8, _status_color, false, 2, STATUS_PADDING)
	# Footer strip: version left, hints right (same as the main menu).
	MenuStyle.draw_footer(ci, "ESC: BACK   F11: FULLSCREEN")


func _draw_focus_layer(ci: CanvasItem) -> void:
	if _view == "list":
		var list_buttons: Array = _list_buttons.values()
		list_buttons.append(_list_refresh_btn)
		list_buttons.append(_list_back_btn)
		MenuStyle.draw_focus_for(ci, list_buttons, _time)
		return
	MenuStyle.draw_focus_for(ci, [_buttons.get("create_party", null), _buttons.get("join_party", null), _buttons.get("find_party", null), _buttons.get("back", null)], _time)


func get_debug_state() -> Dictionary:
	var code_text := ""
	var name_text := ""
	if _code_edit != null and is_instance_valid(_code_edit):
		code_text = _code_edit.text
	if _name_edit != null and is_instance_valid(_name_edit):
		name_text = _name_edit.text
	var status_layout := UiKit.fit_text(
		_status_text,
		STATUS_RECT.size.x - STATUS_PADDING.x * 2.0,
		STATUS_RECT.size.y - STATUS_PADDING.y * 2.0,
		8,
		false,
		2
	)
	return {
		"view": _view,
		"statusText": _status_text,
		"statusFits": bool(status_layout.get("fits", false)),
		"statusLines": status_layout.get("lines", []),
		"statusLineWidth": snappedf(float(status_layout.get("max_line_width", 0.0)), 0.1),
		"statusFontSize": int(status_layout.get("font_size", 8)),
		"pinnedNotice": _pinned_notice,
		"autoJoinArmed": _auto_join_armed,
		"roomCode": code_text,
		"name": name_text,
		"lastJoinAttempt": _last_join_attempt,
		"pendingAction": _pending_action,
		"invitedCode": Net.invited_room_code(),
		"buttons": _button_rects(_buttons),
		"listedRooms": Net.room_list.duplicate(true),
		"listButtons": _button_rects(_list_buttons),
		"listRefresh": _rect_info(_list_refresh_btn) if _list_refresh_btn != null and is_instance_valid(_list_refresh_btn) else {},
		"listBack": _rect_info(_list_back_btn) if _list_back_btn != null and is_instance_valid(_list_back_btn) else {},
		"lineEdits": {
			"name": _rect_info(_name_edit) if _name_edit != null and is_instance_valid(_name_edit) else {},
			"code": _rect_info(_code_edit) if _code_edit != null and is_instance_valid(_code_edit) else {},
		},
		"net": Net.get_debug_state(),
	}
