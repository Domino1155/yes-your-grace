extends "res://src/ui/screen_base.gd"

## Account screen (2026-12-23): sign in, create an account, sign out.
##
## Signed out: a player name (3-20 letters, numbers or _) and a password (8+
## characters) with SIGN IN and CREATE ACCOUNT. Signing in keeps the local
## progress and joins it with the account's cloud save (POST /profile/sync).
## Signed in: shows the player name and the cloud save state, with SAVE NOW
## (sends the profile at once) and SIGN OUT (the guest profile from before
## sign-in comes back).
##
## The Account autoload owns the HTTP requests; this screen shows the form and
## the answers. BACK / ESC returns to the main menu.

var _from := "main_menu"
var _chrome: Control = null
var _focus_layer: Control = null
var _time := 0.0
var _poll := 0.0

# Sign-in group (signed out)
var _signin_group: Control = null
var _name_edit: LineEdit = null
var _password_edit: LineEdit = null
var _signin_button: Button = null
var _register_button: Button = null
var _back_button: Button = null

# Account group (signed in)
var _account_group: Control = null
var _save_button: Button = null
var _signout_button: Button = null
var _back_button_in: Button = null

var _signed_in := false
var _busy := false
var _pending_action := ""
var _status_kind := "info"
var _status_line := ""
var _cloud_line := ""
var _signed_in_username := ""


func setup(payload: Dictionary) -> void:
	_from = str(payload.get("from", "main_menu"))


func _ready() -> void:
	_add_backdrop(0.62)
	_chrome = _add_chrome(_draw_chrome)

	# --- Signed-out group -----------------------------------------------------
	_signin_group = Control.new()
	_signin_group.name = "SignInGroup"
	_signin_group.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_place(_signin_group, 0, 0, 640, 360)
	add_child(_signin_group)

	_name_edit = LineEdit.new()
	_name_edit.name = "NameEdit"
	_name_edit.placeholder_text = "3-20 LETTERS, NUMBERS OR _"
	_name_edit.max_length = AccountClient.USERNAME_MAX
	_name_edit.select_all_on_focus = false
	UiKit.style_line_edit(_name_edit)
	_place(_name_edit, 108, 84, 424, 30)
	_signin_group.add_child(_name_edit)
	_name_edit.text_submitted.connect(func(_text: String) -> void: _on_name_submitted())
	_name_edit.text_changed.connect(func(_text: String) -> void: _clear_status())

	_password_edit = LineEdit.new()
	_password_edit.name = "PasswordEdit"
	_password_edit.placeholder_text = "AT LEAST 8 CHARACTERS"
	_password_edit.max_length = AccountClient.PASSWORD_MAX
	_password_edit.secret = true
	_password_edit.secret_character = "*"
	UiKit.style_line_edit(_password_edit)
	_place(_password_edit, 108, 136, 424, 30)
	_signin_group.add_child(_password_edit)
	_password_edit.text_submitted.connect(func(_text: String) -> void: _on_sign_in_pressed())
	_password_edit.text_changed.connect(func(_text: String) -> void: _clear_status())

	_signin_button = UiKit.make_button("SIGN IN", "primary", 16, 30, 130)
	_place(_signin_button, 108, 250, 130, 30)
	_signin_group.add_child(_signin_button)
	_wire_hover_focus(_signin_button, "ui_confirm")
	_signin_button.pressed.connect(_on_sign_in_pressed)

	_register_button = UiKit.make_button("CREATE ACCOUNT", "secondary", 8, 30, 172)
	_place(_register_button, 248, 250, 172, 30)
	_signin_group.add_child(_register_button)
	_wire_hover_focus(_register_button, "ui_confirm")
	_register_button.pressed.connect(_on_register_pressed)

	_back_button = UiKit.make_button("BACK", "secondary", 16, 30, 80)
	_place(_back_button, 452, 250, 80, 30)
	_signin_group.add_child(_back_button)
	_wire_hover_focus(_back_button, "ui_back")
	_back_button.pressed.connect(_go_back)

	# --- Signed-in group ------------------------------------------------------
	_account_group = Control.new()
	_account_group.name = "AccountGroup"
	_account_group.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_place(_account_group, 0, 0, 640, 360)
	add_child(_account_group)

	_save_button = UiKit.make_button("SAVE NOW", "primary", 16, 30, 130)
	_place(_save_button, 108, 250, 130, 30)
	_account_group.add_child(_save_button)
	_wire_hover_focus(_save_button, "ui_confirm")
	_save_button.pressed.connect(_on_save_now_pressed)

	_signout_button = UiKit.make_button("SIGN OUT", "secondary", 16, 30, 120)
	_place(_signout_button, 248, 250, 120, 30)
	_account_group.add_child(_signout_button)
	_wire_hover_focus(_signout_button, "ui_confirm")
	_signout_button.pressed.connect(_on_sign_out_pressed)

	_back_button_in = UiKit.make_button("BACK", "secondary", 16, 30, 80)
	_place(_back_button_in, 452, 250, 80, 30)
	_account_group.add_child(_back_button_in)
	_wire_hover_focus(_back_button_in, "ui_back")
	_back_button_in.pressed.connect(_go_back)

	_wire_focus_neighbors()

	Account.auth_finished.connect(_on_auth_finished)
	Account.sync_finished.connect(_on_sync_finished)
	Account.changed.connect(_on_account_changed)

	_focus_layer = _add_chrome(_draw_focus_layer)
	set_process(true)
	_apply_mode(true)


func _wire_focus_neighbors() -> void:
	_name_edit.focus_neighbor_bottom = _name_edit.get_path_to(_password_edit)
	_password_edit.focus_neighbor_top = _password_edit.get_path_to(_name_edit)
	UiKit.link_horizontal_focus([_signin_button, _register_button, _back_button], true)
	for button in [_signin_button, _register_button, _back_button]:
		var ctrl: Control = button as Control
		ctrl.focus_neighbor_top = ctrl.get_path_to(_password_edit)
	UiKit.link_horizontal_focus([_save_button, _signout_button, _back_button_in], true)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		_go_back()


func _go_back() -> void:
	if _busy:
		return
	if _from == "settings":
		go("settings", {"from": "main_menu"})
	else:
		go("main_menu", {})


## Switches between the sign-in form and the account panel.
func _apply_mode(grab: bool = false) -> void:
	_signed_in = Account.signed_in()
	_signed_in_username = Account.username()
	_signin_group.visible = not _signed_in
	_account_group.visible = _signed_in
	if _signed_in:
		_cloud_line = AccountClient.cloud_line(Account.to_debug())
	else:
		_cloud_line = ""
	if _chrome != null and is_instance_valid(_chrome):
		_chrome.queue_redraw()
	_refresh_buttons()
	if grab:
		if _signed_in:
			_save_button.grab_focus()
		else:
			_name_edit.grab_focus()


func _clear_status() -> void:
	if _status_kind == "error" or _status_kind == "ok":
		_set_status("info", "")


func _set_status(kind: String, line: String) -> void:
	_status_kind = kind
	_status_line = line
	if _chrome != null and is_instance_valid(_chrome):
		_chrome.queue_redraw()


func _refresh_buttons() -> void:
	if _signin_button == null or _register_button == null or _save_button == null or _signout_button == null:
		return
	var login_pending := _busy and _pending_action == "login"
	var register_pending := _busy and _pending_action == "register"
	_signin_button.disabled = _busy
	_signin_button.text = "SIGNING IN..." if login_pending else "SIGN IN"
	_register_button.disabled = _busy
	_register_button.text = "CREATING..." if register_pending else "CREATE ACCOUNT"
	_back_button.disabled = _busy
	_save_button.disabled = _busy or Account.to_debug().get("syncing", false)
	_save_button.text = "SAVING..." if bool(Account.to_debug().get("syncing", false)) else "SAVE NOW"
	_signout_button.disabled = _busy
	_back_button_in.disabled = _busy
	_name_edit.editable = not _busy
	_password_edit.editable = not _busy
	if _chrome != null and is_instance_valid(_chrome):
		_chrome.queue_redraw()


func _process(delta: float) -> void:
	_time += delta
	if _focus_layer != null and is_instance_valid(_focus_layer):
		_focus_layer.queue_redraw()
	_poll += delta
	if _poll >= 0.25:
		_poll = 0.0
		var state: Dictionary = Account.to_debug()
		var next_cloud := AccountClient.cloud_line(state) if _signed_in else ""
		var changed := next_cloud != _cloud_line
		_cloud_line = next_cloud
		var want := "SAVING..." if bool(state.get("syncing", false)) else "SAVE NOW"
		if _save_button != null and is_instance_valid(_save_button):
			if _save_button.text != want:
				_save_button.text = want
			var disabled := _busy or bool(state.get("syncing", false))
			if _save_button.disabled != disabled:
				_save_button.disabled = disabled
		if changed and _chrome != null and is_instance_valid(_chrome):
			_chrome.queue_redraw()


func _on_account_changed() -> void:
	if _signed_in != Account.signed_in():
		_busy = false
		_pending_action = ""
		if _signed_in and not Account.signed_in():
			# Signing out clears both boxes: nobody finds the password in the form.
			if _name_edit != null and is_instance_valid(_name_edit):
				_name_edit.text = ""
			if _password_edit != null and is_instance_valid(_password_edit):
				_password_edit.text = ""
		_apply_mode(true)
		if _status_kind == "error":
			_set_status("info", "")
	else:
		_signed_in_username = Account.username()
		_refresh_buttons()
	if _chrome != null and is_instance_valid(_chrome):
		_chrome.queue_redraw()


func _on_name_submitted() -> void:
	if _password_edit != null and is_instance_valid(_password_edit):
		_password_edit.grab_focus()


func _on_sign_in_pressed() -> void:
	_start_auth("login")


func _on_register_pressed() -> void:
	_start_auth("register")


func _start_auth(action: String) -> void:
	if _busy:
		return
	var name := _name_edit.text if _name_edit != null and is_instance_valid(_name_edit) else ""
	var password := _password_edit.text if _password_edit != null and is_instance_valid(_password_edit) else ""
	var problem := AccountClient.username_problem(name)
	if problem == "":
		problem = AccountClient.password_problem(password)
	if problem == "":
		var result: Dictionary = {}
		if action == "register":
			result = Account.register(name, password)
		else:
			result = Account.sign_in(name, password)
		if not bool(result.get("ok", false)):
			var code := str(result.get("error", "server_error"))
			_set_status("error", "PLEASE WAIT A MOMENT." if code == "busy" else AccountClient.error_line(code))
			return
	_busy = true
	_pending_action = action
	if problem != "":
		_busy = false
		_pending_action = ""
	if problem != "":
		_set_status("error", problem)
		return
	_set_status("busy", "SIGNING IN..." if action == "login" else "CREATING THE ACCOUNT...")
	_refresh_buttons()


func _on_auth_finished(result: Dictionary) -> void:
	_busy = false
	_pending_action = ""
	if bool(result.get("ok", false)):
		_set_status("ok", "SIGNED IN AS %s. SAVING YOUR PROGRESS..." % Account.username().to_upper())
		_apply_mode(true)
	else:
		_set_status("error", str(result.get("line", AccountClient.error_line(str(result.get("error", "server_error"))))))
		_refresh_buttons()


func _on_sync_finished(result: Dictionary) -> void:
	if not Account.signed_in():
		return
	if bool(result.get("ok", false)):
		_set_status("ok", "SAVED TO THE CLOUD.")
	else:
		_set_status("error", str(result.get("line", AccountClient.error_line(str(result.get("error", "server_error"))))))
	_refresh_buttons()


func _on_save_now_pressed() -> void:
	if _busy or not Account.signed_in():
		return
	_set_status("busy", "SAVING TO THE CLOUD...")
	Account.sync_now()
	_refresh_buttons()


func _on_sign_out_pressed() -> void:
	if _busy or not Account.signed_in():
		return
	Account.sign_out()
	_set_status("info", "SIGNED OUT. YOUR GUEST PROGRESS IS BACK ON THIS DEVICE.")
	_apply_mode(true)


func _status_color() -> Color:
	match _status_kind:
		"ok":
			return UiKit.COLOR_GREEN
		"error":
			return UiKit.COLOR_RED
		"busy":
			return UiKit.COLOR_CYAN
		_:
			return UiKit.COLOR_MUTED


func _draw_chrome(ci: CanvasItem) -> void:
	if _signed_in:
		MenuStyle.draw_title(ci, "ACCOUNT", "YOUR PROGRESS IS SAVED TO YOUR ACCOUNT")
	else:
		MenuStyle.draw_title(ci, "SIGN IN", "SAVE YOUR PROGRESS AND PLAY ON ANY DEVICE")
	UiKit.draw_panel(ci, Rect2(92, 54, 456, 242), UiKit.COLOR_PANEL, UiKit.COLOR_PANEL_BORDER, true, true)
	if _signed_in:
		UiKit.draw_text(ci, "SIGNED IN AS", Vector2(108, 66), 8, UiKit.COLOR_GOLD_LIGHT, true)
		UiKit.draw_text(ci, _signed_in_username.to_upper(), Vector2(108, 80), 24, UiKit.COLOR_GOLD_LIGHT, true)
		UiKit.draw_pixel_diamond(ci, Vector2(112, 124), UiKit.COLOR_GREEN, 2)
		UiKit.draw_text(ci, "CLOUD SAVE", Vector2(122, 120), 8, UiKit.COLOR_GOLD_LIGHT, true)
		UiKit.draw_text(ci, _cloud_line if _cloud_line != "" else "CLOUD SAVE IS ON.", Vector2(108, 136), 8, UiKit.COLOR_CREAM)
		UiKit.draw_text(ci, "YOUR PROGRESS FOLLOWS YOU TO ANY DEVICE AND BROWSER.", Vector2(108, 166), 8, UiKit.COLOR_MUTED)
		UiKit.draw_text(ci, "SIGNING OUT PUTS THIS DEVICE'S GUEST PROGRESS BACK.", Vector2(108, 180), 8, UiKit.COLOR_MUTED)
		UiKit.draw_text(ci, "NO EMAIL IS NEEDED. YOUR PASSWORD KEEPS THE ACCOUNT SAFE.", Vector2(108, 194), 8, UiKit.COLOR_MUTED)
	else:
		UiKit.draw_text(ci, "1 - PLAYER NAME", Vector2(108, 66), 8, UiKit.COLOR_GOLD_LIGHT, true)
		UiKit.draw_text(ci, "2 - PASSWORD (8+ CHARACTERS)", Vector2(108, 118), 8, UiKit.COLOR_GOLD_LIGHT, true)
		UiKit.draw_text(ci, "SIGN IN KEEPS THIS DEVICE'S PROGRESS AND JOINS IT WITH YOUR CLOUD SAVE.", Vector2(108, 178), 8, UiKit.COLOR_MUTED)
		UiKit.draw_text(ci, "NEW HERE? PRESS CREATE ACCOUNT. NO EMAIL IS NEEDED.", Vector2(108, 192), 8, UiKit.COLOR_MUTED)
		UiKit.draw_text(ci, "A SHARED DEVICE KEEPS ITS GUEST PROGRESS AFTER SIGN OUT.", Vector2(108, 206), 8, UiKit.COLOR_MUTED)
	if _status_line != "":
		UiKit.draw_text(ci, _status_line, Vector2(108, 226), 8, _status_color(), true)
	MenuStyle.draw_footer(ci, "ENTER: SELECT   ESC: BACK   F11: FULLSCREEN")


func _draw_focus_layer(ci: CanvasItem) -> void:
	var buttons: Array = []
	if _signed_in:
		buttons = [_save_button, _signout_button, _back_button_in]
	else:
		buttons = [_signin_button, _register_button, _back_button]
	MenuStyle.draw_focus_for(ci, buttons, _time)


func get_debug_state() -> Dictionary:
	var buttons := {}
	if _signed_in:
		buttons = _button_rects({"save": _save_button, "signout": _signout_button, "back": _back_button_in})
	else:
		buttons = _button_rects({"signin": _signin_button, "register": _register_button, "back": _back_button})
	return {
		"screen": "account",
		"from": _from,
		"signedIn": _signed_in,
		"busy": _busy,
		"pendingAction": _pending_action,
		"status": _status_kind,
		"statusLine": _status_line,
		"cloudLine": _cloud_line,
		"account": Account.to_debug(),
		"name": _name_edit.text if _name_edit != null and is_instance_valid(_name_edit) else "",
		"passwordLength": _password_edit.text.length() if _password_edit != null and is_instance_valid(_password_edit) else 0,
		"maxUsername": AccountClient.USERNAME_MAX,
		"maxPassword": AccountClient.PASSWORD_MAX,
		"buttons": buttons,
		"nameEditRect": _rect_info(_name_edit) if _name_edit != null and is_instance_valid(_name_edit) else {},
		"passwordEditRect": _rect_info(_password_edit) if _password_edit != null and is_instance_valid(_password_edit) else {},
	}
