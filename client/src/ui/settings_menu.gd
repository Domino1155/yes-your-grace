extends "res://src/ui/screen_base.gd"

## Settings screen: master / music / SFX volume, fullscreen toggle, camera
## zoom, controller enable + deadzone and keyboard/mouse rebinding with
## swap-on-conflict and reset-to-defaults. Everything saves immediately
## through the Settings autoload. Dressed in the main-menu style: storm-castle
## backdrop, gold title, plain-text RESET / BACK menu items with the animated
## gold highlight and the main-menu footer strip.

const COL1_X := 292.0
const COL2_X := 456.0
const ROW_Y0 := 94.0
const ROW_PITCH := 21.0
const BIND_BTN_W := 72.0
const BIND_BTN_H := 18.0
const SLIDER_W := 232.0
const SLIDER_H := 18.0

const IGNORED_CAPTURE_KEYS := [
	KEY_SHIFT, KEY_CTRL, KEY_ALT, KEY_META, KEY_CAPSLOCK, KEY_NUMLOCK,
	KEY_SCROLLLOCK, KEY_UNKNOWN,
]

var _vol_sliders := {}
var _zoom_slider: HSlider
var _deadzone_slider: HSlider
var _fullscreen_button: Button
var _gamepad_button: Button
var _binding_buttons := {}
var _reset_button: Button
var _back_button: Button
var _quality_button: Button
var _quality_back_button: Button
var _quality_buttons := {}
## The settings screen has two pages: "main" (audio, display, controller,
## bindings) and "quality" (render resolution, particles, screen shake, FPS
## counter). Keeping QUALITY as a page of this screen means the in-game
## settings overlay still works while a mission is running.
var _page := "main"
var _main_controls: Array = []
var _quality_controls: Array = []
var _chrome: Control
var _capture_action := ""
var _status_line1 := "KEYBOARD + MOUSE BINDINGS. CLICK ONE TO CHANGE IT."
var _status_line2 := "X ATTACK  Y ABILITY  A JUMP  LB POTION  RB INTERACT"
var _status_color := UiKit.COLOR_TEXT
var _pad_count := -1
var _syncing := false
var _focus_layer: Control = null
var _time := 0.0
## Where BACK / ESC goes. The main menu by default; an in-game settings
## overlay (opened from the pause menu or the HUD) returns to the game.
var _return_screen := "main_menu"


func setup(payload: Dictionary) -> void:
	_return_screen = str(payload.get("returnScreen", "main_menu"))


func _go_back() -> void:
	go(_return_screen, {})


func _ready() -> void:
	_add_backdrop(0.62)
	_chrome = _add_chrome(_draw_chrome)

	# --- Left panel: audio, display, controller ---
	var audio_rows := [["master", 88.0], ["music", 119.0], ["sfx", 150.0]]
	for row in audio_rows:
		var kind: String = row[0]
		var slider := HSlider.new()
		slider.min_value = 0.0
		slider.max_value = 100.0
		slider.step = 1.0
		slider.allow_greater = false
		slider.allow_lesser = false
		UiKit.style_slider(slider)
		slider.position = Vector2(28, row[1])
		slider.size = Vector2(SLIDER_W, SLIDER_H)
		add_child(slider)
		slider.value_changed.connect(_on_volume_changed.bind(kind))
		_vol_sliders[kind] = slider

	_zoom_slider = HSlider.new()
	_zoom_slider.min_value = Settings.ZOOM_MIN
	_zoom_slider.max_value = Settings.ZOOM_MAX
	_zoom_slider.step = 0.05
	UiKit.style_slider(_zoom_slider)
	_place(_zoom_slider, 28, 231, SLIDER_W, SLIDER_H)
	add_child(_zoom_slider)
	_zoom_slider.value_changed.connect(_on_zoom_changed)

	_deadzone_slider = HSlider.new()
	_deadzone_slider.min_value = Settings.DEADZONE_MIN
	_deadzone_slider.max_value = Settings.DEADZONE_MAX
	_deadzone_slider.step = 0.01
	UiKit.style_slider(_deadzone_slider)
	_place(_deadzone_slider, 28, 312, SLIDER_W, SLIDER_H)
	add_child(_deadzone_slider)
	_deadzone_slider.value_changed.connect(_on_deadzone_changed)

	_fullscreen_button = UiKit.make_button("", "secondary", 8, 18, 58)
	_place(_fullscreen_button, 202, 198, 58, 18)
	add_child(_fullscreen_button)
	_wire_hover_focus(_fullscreen_button)
	_fullscreen_button.pressed.connect(_on_fullscreen_pressed)

	_gamepad_button = UiKit.make_button("", "primary", 8, 18, 58)
	_place(_gamepad_button, 202, 279, 58, 18)
	add_child(_gamepad_button)
	_wire_hover_focus(_gamepad_button)
	_gamepad_button.pressed.connect(_on_gamepad_pressed)

	# --- Right panel: keyboard / mouse bindings (two columns; the 7-row height
	# fits all 13 actions above the status panel at y 246) ---
	for i in Settings.ACTIONS.size():
		var spec: Dictionary = Settings.ACTIONS[i]
		var action_id: String = spec["id"]
		var col := 0 if i < 6 else 1
		var row := i if i < 6 else i - 6
		var bx := (COL1_X if col == 0 else COL2_X) + 82.0
		var by := ROW_Y0 + row * ROW_PITCH
		var button := UiKit.make_button("", "secondary", 8, BIND_BTN_H, BIND_BTN_W)
		_place(button, bx, by, BIND_BTN_W, BIND_BTN_H)
		add_child(button)
		_wire_hover_focus(button)
		button.pressed.connect(_begin_capture.bind(action_id))
		_binding_buttons[action_id] = button

	_reset_button = MenuStyle.make_menu_button("RESET", 16, true, 96)
	_place(_reset_button, 292, 302, 96, 24)
	add_child(_reset_button)
	_wire_hover_focus(_reset_button)
	_reset_button.pressed.connect(_on_reset_pressed)

	_back_button = MenuStyle.make_menu_button("BACK", 16, true, 92)
	_place(_back_button, 524, 302, 92, 24)
	add_child(_back_button)
	_wire_hover_focus(_back_button)
	_back_button.pressed.connect(_go_back)

	_quality_button = MenuStyle.make_menu_button("QUALITY", 16, true, 124)
	_place(_quality_button, 390, 302, 124, 24)
	add_child(_quality_button)
	_wire_hover_focus(_quality_button)
	_quality_button.pressed.connect(_show_page.bind("quality"))

	# --- Quality page: toggle buttons (hidden until the page is opened) ---
	var quality_handlers := [["low_res", _on_low_res_pressed], ["particles", _on_particles_pressed], ["shake", _on_shake_pressed], ["fps", _on_fps_pressed]]
	for i in quality_handlers.size():
		var spec: Array = quality_handlers[i]
		var qbutton := UiKit.make_button("", "primary", 8, 18, 58)
		_place(qbutton, 470, QUALITY_ROW_Y0 + i * QUALITY_ROW_PITCH + 2.0, 58, 18)
		add_child(qbutton)
		_wire_hover_focus(qbutton)
		qbutton.pressed.connect(spec[1])
		qbutton.visible = false
		_quality_buttons[spec[0]] = qbutton
	_quality_back_button = MenuStyle.make_menu_button("BACK", 16, true, 92)
	_place(_quality_back_button, 274, 300, 92, 24)
	add_child(_quality_back_button)
	_wire_hover_focus(_quality_back_button)
	_quality_back_button.pressed.connect(_show_page.bind("main"))
	_quality_back_button.visible = false

	_main_controls = [_fullscreen_button, _gamepad_button, _reset_button, _back_button, _quality_button, _zoom_slider, _deadzone_slider]
	for kind in _vol_sliders:
		_main_controls.append(_vol_sliders[kind])
	for action_id in _binding_buttons:
		_main_controls.append(_binding_buttons[action_id])
	_quality_controls = [_quality_buttons["low_res"], _quality_buttons["particles"], _quality_buttons["shake"], _quality_buttons["fps"], _quality_back_button]
	_focus_layer = _add_chrome(_draw_focus_layer)

	Settings.settings_changed.connect(_on_settings_changed)
	_refresh_controls()
	_pad_count = Input.get_connected_joypads().size()
	_vol_sliders["master"].grab_focus()
	set_process(true)


func _process(delta: float) -> void:
	_time += delta
	var count := Input.get_connected_joypads().size()
	if count != _pad_count:
		_pad_count = count
		if _chrome != null:
			_chrome.queue_redraw()
	if _focus_layer != null and is_instance_valid(_focus_layer):
		_focus_layer.queue_redraw()


# ---------------------------------------------------------------------------
# Control handlers
# ---------------------------------------------------------------------------

func _on_volume_changed(value: float, kind: String) -> void:
	if _syncing:
		return
	Settings.set_volume(kind, value / 100.0)


func _on_zoom_changed(value: float) -> void:
	if _syncing:
		return
	Settings.set_camera_zoom(value)


func _on_deadzone_changed(value: float) -> void:
	if _syncing:
		return
	Settings.set_controller_deadzone(value)


func _on_fullscreen_pressed() -> void:
	if _capture_action != "":
		return
	Settings.set_fullscreen(not Settings.fullscreen)
	_refresh_controls()
	if _chrome != null:
		_chrome.queue_redraw()


func _on_gamepad_pressed() -> void:
	if _capture_action != "":
		return
	Settings.set_controller_enabled(not Settings.controller_enabled)
	_set_status(
		"GAMEPAD INPUT %s." % ("ENABLED" if Settings.controller_enabled else "DISABLED"),
		"CONTROLLER DEFAULTS ARE FIXED; KEYBOARD BINDINGS ARE REMAPPABLE.",
		UiKit.COLOR_GREEN if Settings.controller_enabled else UiKit.COLOR_AMBER
	)
	_refresh_controls()
	if _chrome != null:
		_chrome.queue_redraw()


func _on_reset_pressed() -> void:
	if _capture_action != "":
		return
	Settings.reset_bindings()
	_set_status("DEFAULT BINDINGS RESTORED.", "CHANGES SAVE AUTOMATICALLY.", UiKit.COLOR_GREEN)
	_refresh_controls()
	if _chrome != null:
		_chrome.queue_redraw()


# ---------------------------------------------------------------------------
# Quality page
# ---------------------------------------------------------------------------

func _show_page(page: String) -> void:
	if _capture_action != "":
		_cancel_capture()
	_page = "quality" if page == "quality" else "main"
	var quality := _page == "quality"
	for ctrl in _main_controls:
		(ctrl as CanvasItem).visible = not quality
	for ctrl in _quality_controls:
		(ctrl as CanvasItem).visible = quality
	_refresh_controls()
	if _chrome != null:
		_chrome.queue_redraw()
	if _focus_layer != null and is_instance_valid(_focus_layer):
		_focus_layer.queue_redraw()
	if quality:
		(_quality_buttons["low_res"] as Button).grab_focus()
	else:
		_vol_sliders["master"].grab_focus()


func _on_low_res_pressed() -> void:
	if _capture_action != "":
		return
	Settings.set_low_res_render(not Settings.low_res_render)


func _on_particles_pressed() -> void:
	if _capture_action != "":
		return
	Settings.cycle_particles()


func _on_shake_pressed() -> void:
	if _capture_action != "":
		return
	Settings.set_screen_shake(not Settings.screen_shake)


func _on_fps_pressed() -> void:
	if _capture_action != "":
		return
	Settings.set_fps_counter(not Settings.fps_counter)


func _on_settings_changed() -> void:
	if not is_inside_tree():
		return
	_refresh_controls()
	if _chrome != null:
		_chrome.queue_redraw()
	if _focus_layer != null and is_instance_valid(_focus_layer):
		_focus_layer.queue_redraw()


func _refresh_controls() -> void:
	_syncing = true
	_vol_sliders["master"].set_value_no_signal(Settings.master_volume * 100.0)
	_vol_sliders["music"].set_value_no_signal(Settings.music_volume * 100.0)
	_vol_sliders["sfx"].set_value_no_signal(Settings.sfx_volume * 100.0)
	_zoom_slider.set_value_no_signal(Settings.camera_zoom)
	_deadzone_slider.set_value_no_signal(Settings.controller_deadzone)
	_fullscreen_button.text = "ON" if Settings.fullscreen else "OFF"
	UiKit.style_button(_fullscreen_button, "primary" if Settings.fullscreen else "secondary")
	_gamepad_button.text = "ON" if Settings.controller_enabled else "OFF"
	UiKit.style_button(_gamepad_button, "primary" if Settings.controller_enabled else "secondary")
	if not _quality_buttons.is_empty():
		var low_res_button: Button = _quality_buttons["low_res"]
		low_res_button.text = "ON" if Settings.low_res_render else "OFF"
		UiKit.style_button(low_res_button, "primary" if Settings.low_res_render else "secondary")
		var particles_button: Button = _quality_buttons["particles"]
		particles_button.text = Settings.particles.to_upper()
		UiKit.style_button(particles_button, "primary" if Settings.particles != "off" else "secondary")
		var shake_button: Button = _quality_buttons["shake"]
		shake_button.text = "ON" if Settings.screen_shake else "OFF"
		UiKit.style_button(shake_button, "primary" if Settings.screen_shake else "secondary")
		var fps_button: Button = _quality_buttons["fps"]
		fps_button.text = "ON" if Settings.fps_counter else "OFF"
		UiKit.style_button(fps_button, "primary" if Settings.fps_counter else "secondary")
	for action_id in _binding_buttons:
		var button: Button = _binding_buttons[action_id]
		if action_id == _capture_action:
			button.text = "PRESS..."
			UiKit.style_button(button, "capture")
		else:
			button.text = Settings.binding_label(action_id)
			UiKit.style_button(button, "secondary")
	_syncing = false


func _set_status(line1: String, line2: String, color: Color) -> void:
	_status_line1 = line1
	_status_line2 = line2
	_status_color = color


# ---------------------------------------------------------------------------
# Rebind capture
# ---------------------------------------------------------------------------

func _begin_capture(action_id: String) -> void:
	if _capture_action == action_id:
		_cancel_capture()
		return
	_capture_action = action_id
	var spec := Settings.action_spec(action_id)
	_set_status(
		"PRESS A KEY OR MOUSE BUTTON FOR: %s" % str(spec.get("label", action_id)),
		"ESC CANCELS. AN EXISTING BINDING IS SWAPPED.",
		UiKit.COLOR_GOLD_LIGHT
	)
	_refresh_controls()
	if _chrome != null:
		_chrome.queue_redraw()


func _cancel_capture() -> void:
	_capture_action = ""
	_set_status("REBIND CANCELLED.", "NO BINDING WAS CHANGED.", UiKit.COLOR_AMBER)
	_refresh_controls()
	if _chrome != null:
		_chrome.queue_redraw()


func _input(event: InputEvent) -> void:
	if _capture_action == "":
		return
	if event is InputEventKey:
		var key_event: InputEventKey = event
		if not key_event.pressed:
			get_viewport().set_input_as_handled()
			return
		if key_event.echo:
			get_viewport().set_input_as_handled()
			return
		var code: int = key_event.physical_keycode
		if code == 0:
			code = key_event.keycode
		if code == KEY_ESCAPE:
			_cancel_capture()
			get_viewport().set_input_as_handled()
			return
		if code in IGNORED_CAPTURE_KEYS:
			get_viewport().set_input_as_handled()
			return
		_finish_capture("key:%d" % code)
		get_viewport().set_input_as_handled()
	elif event is InputEventMouseButton:
		var mouse_event: InputEventMouseButton = event
		if mouse_event.pressed:
			_finish_capture("mouse:%d" % mouse_event.button_index)
		get_viewport().set_input_as_handled()
	elif event is InputEventJoypadButton:
		# Controller defaults are fixed in Phase 1; do not capture pad buttons
		# as keyboard/mouse bindings while a capture is active.
		get_viewport().set_input_as_handled()


func _finish_capture(new_binding: String) -> void:
	var action_id := _capture_action
	_capture_action = ""
	var spec := Settings.action_spec(action_id)
	var label := str(spec.get("label", action_id))
	var old_binding := str(Settings.bindings.get(action_id, Settings.default_binding(action_id)))
	if old_binding == new_binding:
		_set_status("%s STAYS %s." % [label, Settings.binding_text(new_binding)], "NO BINDING WAS CHANGED.", UiKit.COLOR_AMBER)
		_refresh_controls()
		if _chrome != null:
			_chrome.queue_redraw()
		return
	var conflict_label := ""
	for other in Settings.ACTIONS:
		var other_id: String = other["id"]
		if other_id == action_id:
			continue
		var other_binding := str(Settings.bindings.get(other_id, Settings.default_binding(other_id)))
		if other_binding == new_binding:
			conflict_label = str(other.get("label", other_id))
			break
	Settings.set_binding(action_id, new_binding)
	_set_status(
		"%s BOUND TO %s." % [label, Settings.binding_text(new_binding)],
		("SWAPPED: %s NOW USES %s." % [conflict_label, Settings.binding_text(old_binding)]) if conflict_label != "" else "KEYBOARD + MOUSE BINDINGS - CHANGES SAVE AUTOMATICALLY.",
		UiKit.COLOR_GREEN
	)
	_refresh_controls()
	if _chrome != null:
		_chrome.queue_redraw()


func _unhandled_input(event: InputEvent) -> void:
	if _capture_action != "":
		return
	if event.is_action_pressed("ui_cancel"):
		if _page == "quality":
			_show_page("main")
		else:
			_go_back()


# ---------------------------------------------------------------------------
# Drawing
# ---------------------------------------------------------------------------

func _percent(v: float) -> String:
	return "%d%%" % int(round(v * 100.0))


const QUALITY_ROWS := [
	["low_res", "LOW-RES RENDER", "RENDER THE GAME AT 640 X 360 AND SCALE IT UP TO THE WINDOW. FASTEST."],
	["particles", "PARTICLES", "HIT SPARKS AND BURST EFFECTS: FULL, LOW (HALF COUNT) OR OFF."],
	["shake", "SCREEN SHAKE", "CAMERA SHAKE WHEN YOU TAKE A HIT OR A BOSS FALLS."],
	["fps", "FPS COUNTER", "SHOW THE FRAME RATE IN THE CORNER OF THE GAME SCREEN."],
]
const QUALITY_ROW_Y0 := 90.0
const QUALITY_ROW_PITCH := 46.0


func _draw_quality_chrome(ci: CanvasItem) -> void:
	MenuStyle.draw_title(ci, "SETTINGS", "QUALITY")
	UiKit.draw_text_right(ci, "CHANGES SAVE AUTOMATICALLY", 624, 16, 8, UiKit.COLOR_GOLD_LIGHT, false, true)
	UiKit.draw_panel(ci, Rect2(96, 58, 448, 226), UiKit.COLOR_PANEL, UiKit.COLOR_PANEL_BORDER, true, true)
	for i in QUALITY_ROWS.size():
		var row: Array = QUALITY_ROWS[i]
		var y := QUALITY_ROW_Y0 + i * QUALITY_ROW_PITCH
		UiKit.draw_text(ci, str(row[1]), Vector2(112, y + 3), 8, UiKit.COLOR_GOLD_LIGHT, true)
		UiKit.draw_text(ci, str(row[2]), Vector2(112, y + 15), 8, UiKit.COLOR_MUTED)
		if i < QUALITY_ROWS.size() - 1:
			UiKit.draw_divider(ci, 112, 528, y + 31)
	MenuStyle.draw_footer(ci, "ESC: BACK   F11: FULLSCREEN")


func _draw_chrome(ci: CanvasItem) -> void:
	if _page == "quality":
		_draw_quality_chrome(ci)
		return
	MenuStyle.draw_title(ci, "SETTINGS")
	UiKit.draw_text_right(ci, "CHANGES SAVE AUTOMATICALLY", 624, 16, 8, UiKit.COLOR_GOLD_LIGHT, false, true)

	# ---------------- Left panel ----------------
	UiKit.draw_panel(ci, Rect2(16, 48, 256, 292), UiKit.COLOR_PANEL, UiKit.COLOR_PANEL_BORDER, true, true)
	UiKit.draw_text(ci, "AUDIO", Vector2(28, 54), 16, UiKit.COLOR_GOLD, true)
	var audio_labels := [["master", "MASTER VOLUME", 77.0, Settings.master_volume], ["music", "MUSIC VOLUME", 108.0, Settings.music_volume], ["sfx", "SFX VOLUME", 139.0, Settings.sfx_volume]]
	for row in audio_labels:
		UiKit.draw_text(ci, row[1], Vector2(28, row[2]), 8, UiKit.COLOR_TEXT)
		UiKit.draw_text_right(ci, _percent(row[3]), 260, row[2], 8, UiKit.COLOR_GOLD_LIGHT, true)

	UiKit.draw_divider(ci, 28, 260, 172)
	UiKit.draw_text(ci, "DISPLAY", Vector2(28, 176), 16, UiKit.COLOR_GOLD, true)
	UiKit.draw_text(ci, "FULLSCREEN", Vector2(28, 202), 8, UiKit.COLOR_TEXT)
	UiKit.draw_text(ci, "CAMERA ZOOM", Vector2(28, 219), 8, UiKit.COLOR_TEXT)
	UiKit.draw_text_right(ci, "%.2fX" % Settings.camera_zoom, 260, 219, 8, UiKit.COLOR_GOLD_LIGHT, true)

	UiKit.draw_divider(ci, 28, 260, 254)
	UiKit.draw_text(ci, "CONTROLLER", Vector2(28, 258), 16, UiKit.COLOR_GOLD, true)
	var pad_text := "PAD: NONE"
	var pad_color := UiKit.COLOR_MUTED
	if _pad_count > 0:
		pad_text = "PAD: %d" % _pad_count
		pad_color = UiKit.COLOR_GREEN
	UiKit.draw_text_right(ci, pad_text, 260, 265, 8, pad_color, false)
	UiKit.draw_text(ci, "GAMEPAD INPUT", Vector2(28, 284), 8, UiKit.COLOR_TEXT)
	UiKit.draw_text(ci, "STICK DEADZONE", Vector2(28, 301), 8, UiKit.COLOR_TEXT)
	UiKit.draw_text_right(ci, "%.2f" % Settings.controller_deadzone, 260, 301, 8, UiKit.COLOR_GOLD_LIGHT, true)

	# ---------------- Right panel ----------------
	UiKit.draw_panel(ci, Rect2(280, 48, 344, 292), UiKit.COLOR_PANEL, UiKit.COLOR_PANEL_BORDER, true, true)
	UiKit.draw_text(ci, "KEYBOARD & MOUSE", Vector2(292, 54), 16, UiKit.COLOR_GOLD, true)
	UiKit.draw_text(ci, "CLICK A BINDING, THEN PRESS KEY OR MOUSE - ESC CANCELS", Vector2(292, 79), 8, UiKit.COLOR_MUTED)

	for i in Settings.ACTIONS.size():
		var spec: Dictionary = Settings.ACTIONS[i]
		var col := 0 if i < 6 else 1
		var row := i if i < 6 else i - 6
		var lx := COL1_X if col == 0 else COL2_X
		var ly := ROW_Y0 + row * ROW_PITCH + 5.0
		var label_color := UiKit.COLOR_GOLD_LIGHT if spec["id"] == _capture_action else UiKit.COLOR_TEXT
		UiKit.draw_text(ci, str(spec["label"]), Vector2(lx, ly), 8, label_color)

	# Status panel.
	UiKit.draw_panel(ci, Rect2(292, 246, 320, 42), Color("0a1526"), UiKit.COLOR_PANEL_BORDER, false, false, false)
	UiKit.draw_text(ci, _status_line1, Vector2(302, 255), 8, _status_color)
	UiKit.draw_text(ci, _status_line2, Vector2(302, 269), 8, UiKit.COLOR_MUTED)

	# Footer strip: version left, hints right (same as the main menu).
	MenuStyle.draw_footer(ci, "ESC: BACK   F11: FULLSCREEN")


func _draw_focus_layer(ci: CanvasItem) -> void:
	if _page == "quality":
		MenuStyle.draw_focus_for(ci, [_quality_back_button], _time)
		return
	MenuStyle.draw_focus_for(ci, [_reset_button, _back_button, _quality_button], _time)


func get_debug_state() -> Dictionary:
	var controls := {
		"master_slider": _vol_sliders["master"],
		"music_slider": _vol_sliders["music"],
		"sfx_slider": _vol_sliders["sfx"],
		"zoom_slider": _zoom_slider,
		"deadzone_slider": _deadzone_slider,
		"fullscreen": _fullscreen_button,
		"gamepad": _gamepad_button,
		"reset": _reset_button,
		"back": _back_button,
		"quality": _quality_button,
		"q_low_res": _quality_buttons["low_res"],
		"q_particles": _quality_buttons["particles"],
		"q_shake": _quality_buttons["shake"],
		"q_fps": _quality_buttons["fps"],
		"q_back": _quality_back_button,
	}
	for action_id in _binding_buttons:
		controls["bind_" + action_id] = _binding_buttons[action_id]
	var binding_labels := {}
	for action_id in _binding_buttons:
		binding_labels[action_id] = (_binding_buttons[action_id] as Button).text
	return {
		"settings": Settings.debug_state(),
		"page": _page,
		"qualityLabels": {
			"lowRes": (_quality_buttons["low_res"] as Button).text,
			"particles": (_quality_buttons["particles"] as Button).text,
			"screenShake": (_quality_buttons["shake"] as Button).text,
			"fpsCounter": (_quality_buttons["fps"] as Button).text,
		},
		"controls": _button_rects(controls),
		"captureAction": _capture_action,
		"statusLine1": _status_line1,
		"statusLine2": _status_line2,
		"sliderValues": {
			"master": _vol_sliders["master"].value,
			"music": _vol_sliders["music"].value,
			"sfx": _vol_sliders["sfx"].value,
			"zoom": _zoom_slider.value,
			"deadzone": _deadzone_slider.value,
		},
		"fullscreenLabel": _fullscreen_button.text,
		"gamepadLabel": _gamepad_button.text,
		"bindingLabels": binding_labels,
	}
