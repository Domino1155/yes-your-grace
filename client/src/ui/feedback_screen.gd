extends "res://src/ui/screen_base.gd"

## Send Feedback screen (2026-12-23): bug / idea / other category, a message
## box, an optional name-or-email line, and SEND. The message goes to
## POST /feedback together with the screen, browser, device and recent errors
## so problems on other browsers or slow machines do not stay invisible.
##
## Opens from the main menu (full screen) and from the pause / in-game menu of
## a mission, the combat arena or an online mission as an overlay on top of the
## frozen game (payload {overlay: true}). BACK / ESC closes the overlay, or
## returns to the main menu when the screen is not an overlay.

var _overlay := false
var _from := "main_menu"
var _category := "bug"
var _chrome: Control = null
var _focus_layer: Control = null
var _time := 0.0
var _category_buttons: Dictionary = {}
var _message_edit: LineEdit = null
var _contact_edit: LineEdit = null
var _send_button: Button = null
var _back_button: Button = null
var _http: HTTPRequest = null
var _sending := false
var _sent := 0
var _failed := 0
var _status_kind := "info"
var _status_line := ""
var _base_url := ""


func setup(payload: Dictionary) -> void:
	_overlay = bool(payload.get("overlay", false))
	_from = str(payload.get("from", "main_menu"))


func _ready() -> void:
	_add_backdrop(0.62)
	_chrome = _add_chrome(_draw_chrome)

	var category_labels := {"bug": "BUG", "idea": "IDEA", "other": "OTHER"}
	var category_order: Array = ["bug", "idea", "other"]
	var category_x := 108.0
	for key in category_order:
		var button := UiKit.make_button(str(category_labels[key]), "secondary", 8, 26, 96)
		_place(button, category_x, 78, 96, 26)
		add_child(button)
		_wire_hover_focus(button, "ui_confirm")
		var category_key := str(key)
		button.pressed.connect(func() -> void: _select_category(category_key))
		_category_buttons[category_key] = button
		category_x += 106.0

	_message_edit = LineEdit.new()
	_message_edit.name = "MessageEdit"
	_message_edit.placeholder_text = "TYPE WHAT HAPPENED"
	_message_edit.max_length = FeedbackClient.MAX_FEEDBACK_CHARS
	_message_edit.select_all_on_focus = false
	UiKit.style_line_edit(_message_edit)
	_place(_message_edit, 108, 128, 424, 30)
	add_child(_message_edit)
	_message_edit.text_submitted.connect(func(_text: String) -> void: _on_send_pressed())
	_message_edit.text_changed.connect(func(_text: String) -> void: _refresh_buttons())

	_contact_edit = LineEdit.new()
	_contact_edit.name = "ContactEdit"
	_contact_edit.placeholder_text = "SO WE CAN REPLY - NOT REQUIRED"
	_contact_edit.max_length = FeedbackClient.MAX_CONTACT_CHARS
	UiKit.style_line_edit(_contact_edit)
	_add_theme_size_override(_contact_edit, 8)
	_place(_contact_edit, 108, 182, 424, 26)
	add_child(_contact_edit)
	_contact_edit.text_submitted.connect(func(_text: String) -> void: _on_send_pressed())

	_send_button = UiKit.make_button("SEND", "primary", 16, 30, 130)
	_place(_send_button, 108, 254, 130, 30)
	add_child(_send_button)
	_wire_hover_focus(_send_button, "ui_confirm")
	_send_button.pressed.connect(_on_send_pressed)

	_back_button = UiKit.make_button("BACK", "secondary", 16, 30, 80)
	_place(_back_button, 452, 254, 80, 30)
	add_child(_back_button)
	_wire_hover_focus(_back_button, "ui_back")
	_back_button.pressed.connect(_go_back)

	_wire_focus_neighbors()

	_http = HTTPRequest.new()
	_http.name = "FeedbackHttp"
	_http.timeout = 8.0
	add_child(_http)
	_http.request_completed.connect(_on_http_completed)

	_base_url = FeedbackClient.server_base_url()
	if _base_url == "":
		_set_status("offline", "OFFLINE - CONNECT TO THE GAME SERVER TO SEND FEEDBACK.")
	else:
		_status_line = ""
	_refresh_buttons()
	_focus_layer = _add_chrome(_draw_focus_layer)
	set_process(true)
	_message_edit.grab_focus()


## Small text overrides so the 8 px labels and the contact box match the
## rest of the menu style.
func _add_theme_size_override(edit: LineEdit, size: int) -> void:
	edit.add_theme_font_size_override("font_size", size)
	edit.custom_minimum_size = Vector2(0, 24)


func _wire_focus_neighbors() -> void:
	var categories: Array = [_category_buttons["bug"], _category_buttons["idea"], _category_buttons["other"]]
	UiKit.link_horizontal_focus(categories, true)
	for button in categories:
		var ctrl: Control = button as Control
		ctrl.focus_neighbor_bottom = ctrl.get_path_to(_message_edit)
	_message_edit.focus_neighbor_top = _message_edit.get_path_to(_category_buttons["bug"])
	_message_edit.focus_neighbor_bottom = _message_edit.get_path_to(_contact_edit)
	_contact_edit.focus_neighbor_top = _contact_edit.get_path_to(_message_edit)
	_contact_edit.focus_neighbor_bottom = _contact_edit.get_path_to(_send_button)
	UiKit.link_horizontal_focus([_send_button, _back_button], true)
	_send_button.focus_neighbor_top = _send_button.get_path_to(_contact_edit)
	_back_button.focus_neighbor_top = _back_button.get_path_to(_contact_edit)


func _process(delta: float) -> void:
	_time += delta
	if _focus_layer != null and is_instance_valid(_focus_layer):
		_focus_layer.queue_redraw()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		_go_back()


func _go_back() -> void:
	if _sending:
		return
	if _overlay:
		go("__close_overlay", {})
	elif _from == "settings":
		go("settings", {"from": "main_menu"})
	else:
		go("main_menu", {})


func _select_category(category: String) -> void:
	_category = FeedbackClient.normalize_category(category)
	_refresh_buttons()
	if _chrome != null and is_instance_valid(_chrome):
		_chrome.queue_redraw()


func _refresh_buttons() -> void:
	for key in _category_buttons:
		var button: Button = _category_buttons[key]
		if button != null and is_instance_valid(button):
			UiKit.style_button(button, "primary" if str(key) == _category else "secondary")
	if _send_button != null and is_instance_valid(_send_button):
		_send_button.disabled = _sending
		_send_button.text = "SENDING..." if _sending else "SEND"
	if _message_edit != null and is_instance_valid(_message_edit):
		_message_edit.editable = not _sending
	if _contact_edit != null and is_instance_valid(_contact_edit):
		_contact_edit.editable = not _sending
	if _back_button != null and is_instance_valid(_back_button):
		_back_button.disabled = _sending


func _set_status(kind: String, line: String) -> void:
	_status_kind = kind
	_status_line = line
	if _chrome != null and is_instance_valid(_chrome):
		_chrome.queue_redraw()


func _on_send_pressed() -> void:
	if _sending:
		return
	var message := _message_edit.text if _message_edit != null and is_instance_valid(_message_edit) else ""
	var contact := _contact_edit.text if _contact_edit != null and is_instance_valid(_contact_edit) else ""
	var payload := FeedbackClient.build_feedback_payload(message, _category, contact, FeedbackClient.collect_context(), Profile.profile_key())
	if payload.is_empty():
		_set_status("error", "PLEASE TYPE A MESSAGE FIRST.")
		if _message_edit != null and is_instance_valid(_message_edit):
			_message_edit.grab_focus()
		return
	if _base_url == "":
		_set_status("offline", "OFFLINE - CONNECT TO THE GAME SERVER TO SEND FEEDBACK.")
		return
	if _http == null or not is_instance_valid(_http):
		_set_status("error", "COULD NOT SEND. CLOSE THE FORM AND TRY AGAIN.")
		return
	_sending = true
	_refresh_buttons()
	_set_status("sending", "SENDING...")
	var err := _http.request(_base_url + "/feedback", ["Content-Type: application/json"], HTTPClient.METHOD_POST, JSON.stringify(payload))
	if err != OK:
		_sending = false
		_failed += 1
		_refresh_buttons()
		_set_status("error", "COULD NOT SEND. CHECK YOUR CONNECTION AND TRY AGAIN.")


func _on_http_completed(result: int, response_code: int, _headers: PackedStringArray, _body: PackedByteArray) -> void:
	_sending = false
	if result == HTTPRequest.RESULT_SUCCESS and response_code == 200:
		_sent += 1
		if _message_edit != null and is_instance_valid(_message_edit):
			_message_edit.text = ""
		if _contact_edit != null and is_instance_valid(_contact_edit):
			_contact_edit.text = ""
		_set_status("sent", "THANK YOU! YOUR FEEDBACK WAS SENT.")
		_refresh_buttons()
		if _back_button != null and is_instance_valid(_back_button):
			_back_button.grab_focus()
		return
	_failed += 1
	_refresh_buttons()
	if result == HTTPRequest.RESULT_SUCCESS and response_code == 429:
		_set_status("error", "TOO MANY REPORTS JUST NOW. WAIT A MINUTE AND TRY AGAIN.")
	elif result == HTTPRequest.RESULT_SUCCESS and response_code == 400:
		_set_status("error", "THE MESSAGE WAS NOT ACCEPTED. CHECK THE TEXT AND TRY AGAIN.")
	elif result == HTTPRequest.RESULT_SUCCESS and response_code == 413:
		_set_status("error", "THE MESSAGE IS TOO BIG. MAKE IT SHORTER AND TRY AGAIN.")
	else:
		_set_status("error", "COULD NOT SEND. CHECK YOUR CONNECTION AND TRY AGAIN.")


func _status_color() -> Color:
	match _status_kind:
		"sent":
			return UiKit.COLOR_GREEN
		"error":
			return UiKit.COLOR_RED
		"offline":
			return UiKit.COLOR_AMBER
		"sending":
			return UiKit.COLOR_CYAN
		_:
			return UiKit.COLOR_MUTED


func _draw_chrome(ci: CanvasItem) -> void:
	MenuStyle.draw_title(ci, "SEND FEEDBACK", "TELL US WHAT HAPPENED - BUGS, IDEAS, ANYTHING")
	UiKit.draw_panel(ci, Rect2(92, 54, 456, 242), UiKit.COLOR_PANEL, UiKit.COLOR_PANEL_BORDER, true, true)
	UiKit.draw_text(ci, "1 - WHAT KIND OF MESSAGE IS IT?", Vector2(108, 62), 8, UiKit.COLOR_GOLD_LIGHT, true)
	UiKit.draw_text(ci, "2 - YOUR MESSAGE", Vector2(108, 112), 8, UiKit.COLOR_GOLD_LIGHT, true)
	UiKit.draw_text(ci, "3 - NAME OR EMAIL (OPTIONAL)", Vector2(108, 166), 8, UiKit.COLOR_GOLD_LIGHT, true)
	UiKit.draw_text(ci, "NO ACCOUNT NEEDED. WE ALSO SEND THE SCREEN, BROWSER, DEVICE AND RECENT ERRORS.", Vector2(108, 218), 8, UiKit.COLOR_MUTED)
	if _status_line != "":
		UiKit.draw_text(ci, _status_line, Vector2(108, 232), 8, _status_color(), true)
	MenuStyle.draw_footer(ci, "ENTER: SEND   ESC: BACK   F11: FULLSCREEN")


func _draw_focus_layer(ci: CanvasItem) -> void:
	var buttons: Array = [_category_buttons.get("bug"), _category_buttons.get("idea"), _category_buttons.get("other"), _send_button, _back_button]
	MenuStyle.draw_focus_for(ci, buttons, _time)


func get_debug_state() -> Dictionary:
	var buttons := _button_rects({
		"bug": _category_buttons.get("bug"),
		"idea": _category_buttons.get("idea"),
		"other": _category_buttons.get("other"),
		"send": _send_button,
		"back": _back_button,
	})
	return {
		"screen": "feedback",
		"overlay": _overlay,
		"from": _from,
		"categories": FeedbackClient.FEEDBACK_CATEGORIES.duplicate(),
		"category": _category,
		"message": _message_edit.text if _message_edit != null and is_instance_valid(_message_edit) else "",
		"contact": _contact_edit.text if _contact_edit != null and is_instance_valid(_contact_edit) else "",
		"maxMessage": FeedbackClient.MAX_FEEDBACK_CHARS,
		"maxContact": FeedbackClient.MAX_CONTACT_CHARS,
		"status": _status_kind,
		"statusLine": _status_line,
		"sending": _sending,
		"sent": _sent,
		"failed": _failed,
		"offline": _base_url == "",
		"buttons": buttons,
		"messageEditRect": _rect_info(_message_edit) if _message_edit != null and is_instance_valid(_message_edit) else {},
		"contactEditRect": _rect_info(_contact_edit) if _contact_edit != null and is_instance_valid(_contact_edit) else {},
	}
