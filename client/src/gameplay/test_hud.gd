extends CanvasLayer

## Test-level HUD and pause overlay (placeholder UI for Phase 1).
## Top-left: hero state / position / camera readout.
## Top-right: MENU button and last-action feedback.
## Bottom: live control hints built from the current bindings.

signal menu_pressed
signal resume_requested
signal respawn_requested
signal exit_to_menu_requested

const REDRAW_HZ := 20.0

var _root: Control
var _canvas: Control
var _menu_button: Button
var _pause_root: Control
var _resume_button: Button
var _respawn_button: Button
var _exit_button: Button
var _hero: PlaceholderHero
var _camera: CameraRig
var _hero_name := "KNIGHT"
var _paused := false
var _accum := 0.0
var _hint1 := ""
var _hint2 := ""


func _ready() -> void:
	layer = 5
	_root = Control.new()
	_root.name = "HudRoot"
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_root)
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	_canvas = Control.new()
	_canvas.name = "HudCanvas"
	_canvas.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_canvas.draw.connect(_draw_hud.bind(_canvas))
	_root.add_child(_canvas)
	_canvas.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	_menu_button = UiKit.make_button("MENU", "secondary", 16, 29, 80)
	_place(_menu_button, 552, 6, 80, 29)
	# The in-game MENU button must never hold keyboard focus: Space is Jump and
	# A is Jump on a controller, so a focused button would pause the game while
	# jumping. Pause stays on Esc / Start, or a mouse click on MENU.
	_menu_button.focus_mode = Control.FOCUS_NONE
	_root.add_child(_menu_button)
	_menu_button.pressed.connect(func() -> void: menu_pressed.emit())

	_build_pause()
	_refresh_hints()
	Settings.bindings_changed.connect(_refresh_hints)
	set_process(true)


func _place(ctrl: Control, x: float, y: float, w: float, h: float) -> void:
	ctrl.position = Vector2(x, y)
	ctrl.size = Vector2(w, h)


func _wire_hover_focus(button: Button) -> void:
	button.mouse_entered.connect(func() -> void:
		if is_instance_valid(button) and button.is_visible_in_tree() and button.focus_mode != Control.FOCUS_NONE:
			button.grab_focus()
	)


func _build_pause() -> void:
	_pause_root = Control.new()
	_pause_root.name = "PauseOverlay"
	_pause_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_pause_root.visible = false
	_root.add_child(_pause_root)
	_pause_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var chrome := Control.new()
	chrome.mouse_filter = Control.MOUSE_FILTER_IGNORE
	chrome.draw.connect(_draw_pause.bind(chrome))
	_pause_root.add_child(chrome)
	chrome.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	_resume_button = UiKit.make_button("RESUME", "primary", 16, 29, 180)
	_respawn_button = UiKit.make_button("RESPAWN", "secondary", 16, 29, 180)
	_exit_button = UiKit.make_button("RETURN TO MENU", "secondary", 16, 29, 180)
	_place(_resume_button, 230, 146, 180, 29)
	_place(_respawn_button, 230, 182, 180, 29)
	_place(_exit_button, 230, 218, 180, 29)
	_pause_root.add_child(_resume_button)
	_pause_root.add_child(_respawn_button)
	_pause_root.add_child(_exit_button)
	_wire_hover_focus(_resume_button)
	_wire_hover_focus(_respawn_button)
	_wire_hover_focus(_exit_button)
	_resume_button.pressed.connect(func() -> void: resume_requested.emit())
	_respawn_button.pressed.connect(func() -> void: respawn_requested.emit())
	_exit_button.pressed.connect(func() -> void: exit_to_menu_requested.emit())
	UiKit.link_vertical_focus([_resume_button, _respawn_button, _exit_button], true)


func bind(hero: PlaceholderHero, camera: CameraRig, hero_name: String) -> void:
	_hero = hero
	_camera = camera
	_hero_name = hero_name.to_upper() if not hero_name.is_empty() else "KNIGHT"


func show_pause(show: bool) -> void:
	_paused = show
	_pause_root.visible = show
	if show:
		_resume_button.grab_focus()
	else:
		for button in [_menu_button, _resume_button, _respawn_button, _exit_button]:
			button.release_focus()
	_canvas.queue_redraw()


func _refresh_hints() -> void:
	var l := func(action_id: String) -> String: return Settings.binding_label(action_id)
	_hint1 = "%s/%s MOVE  %s JUMP  %s CROUCH  %s AIM UP  %s POTION  %s REVIVE  %s INTERACT  %s MENU" % [
		l.call("move_left"), l.call("move_right"), l.call("jump"), l.call("crouch"),
		l.call("aim_up"), l.call("use_potion"), l.call("revive"), l.call("interact"), l.call("pause"),
	]
	_hint2 = "%s ATTACK  %s ABILITY  -  CROUCH + JUMP: DROP THROUGH WOOD" % [
		l.call("primary_attack"), l.call("use_ability"),
	]


func _process(delta: float) -> void:
	_accum += delta
	if _accum >= 1.0 / REDRAW_HZ:
		_accum = 0.0
		_canvas.queue_redraw()


func _draw_hud(ci: CanvasItem) -> void:
	if _hero == null or not is_instance_valid(_hero) or _camera == null or not is_instance_valid(_camera):
		return
	var hero_state := _hero.state.to_upper()
	if _hero.active == false and _paused:
		hero_state = "PAUSED"
	var facing_text := "RIGHT" if _hero.facing >= 0 else "LEFT"
	var center := _camera.get_screen_center_position()
	var speed := int(round(absf(_hero.velocity.x)))

	# --- Top-left readout ---
	UiKit.draw_panel(ci, Rect2(8, 8, 250, 86), UiKit.COLOR_PANEL, UiKit.COLOR_PANEL_BORDER, true, true)
	UiKit.draw_text(ci, "TEST LEVEL - PLACEHOLDER ART", Vector2(18, 14), 8, UiKit.COLOR_GOLD, true)
	UiKit.draw_text(ci, "HERO: %s (PLACEHOLDER KNIGHT)" % _hero_name, Vector2(18, 26), 8, UiKit.COLOR_CREAM)
	UiKit.draw_text(ci, "STATE: %s   FACING: %s" % [hero_state, facing_text], Vector2(18, 38), 8, UiKit.COLOR_TEXT)
	UiKit.draw_text(ci, "POS: %d, %d   SPEED: %d" % [int(round(_hero.global_position.x)), int(round(_hero.global_position.y)), speed], Vector2(18, 50), 8, UiKit.COLOR_TEXT)
	UiKit.draw_text(ci, "CAM: %d, %d   ZOOM: %.2f" % [int(round(center.x)), int(round(center.y)), _camera.zoom_level], Vector2(18, 62), 8, UiKit.COLOR_TEXT)
	UiKit.draw_text(ci, "JUMPS %d  FALLS %d  ACTIONS %d" % [_hero.jumps, _hero.falls, _hero.actions_used], Vector2(18, 74), 8, UiKit.COLOR_MUTED)

	# --- Action feedback panel (top-right under MENU) ---
	var action_text := "-"
	var action_color := UiKit.COLOR_MUTED
	if not _hero.last_action.is_empty() and _hero.last_action_age < 1.6:
		action_text = _hero.last_action
		action_color = UiKit.COLOR_GOLD_LIGHT if _hero.last_action_age < 0.45 else UiKit.COLOR_TEXT
	UiKit.draw_panel(ci, Rect2(362, 40, 270, 24), UiKit.COLOR_PANEL, UiKit.COLOR_PANEL_BORDER, true, false)
	var shown := action_text
	if shown.length() > 30:
		shown = shown.substr(0, 30)
	UiKit.draw_text(ci, "ACTION: %s" % shown, Vector2(372, 48), 8, action_color, _hero.last_action_age < 0.45)

	# --- Action toast above the hero area ---
	if not _paused and not _hero.last_action.is_empty() and _hero.last_action_age < 0.55:
		var w := UiKit.text_size(_hero.last_action, 16, true).x
		var alpha := clampf(1.0 - (_hero.last_action_age - 0.35) / 0.2, 0.0, 1.0) if _hero.last_action_age > 0.35 else 1.0
		ci.draw_rect(Rect2(roundf(320 - w * 0.5 - 10), 94, w + 20, 25), Color(0.03, 0.055, 0.1, 0.78 * alpha))
		ci.draw_rect(Rect2(roundf(320 - w * 0.5 - 10), 94, w + 20, 1), Color(0.89, 0.72, 0.36, alpha))
		UiKit.draw_text_centered(ci, _hero.last_action, 320, 98, 16, Color(UiKit.COLOR_GOLD_LIGHT, alpha), true)

	# --- Bottom control hints ---
	UiKit.draw_panel(ci, Rect2(8, 322, 624, 32), UiKit.COLOR_PANEL, UiKit.COLOR_PANEL_BORDER, true, false)
	UiKit.draw_text(ci, _hint1, Vector2(18, 327), 8, UiKit.COLOR_TEXT)
	UiKit.draw_text(ci, _hint2, Vector2(18, 339), 8, UiKit.COLOR_MUTED)


func _draw_pause(ci: CanvasItem) -> void:
	ci.draw_rect(Rect2(0, 0, 640, 360), Color(0.02, 0.035, 0.07, 0.72))
	UiKit.draw_panel(ci, Rect2(190, 78, 260, 208), UiKit.COLOR_PANEL, UiKit.COLOR_PANEL_BORDER, true, true)
	UiKit.draw_text_centered(ci, "PAUSED", 320, 86, 24, UiKit.COLOR_GOLD, true, true, 3, Color("2a1608"), Vector2(2, 2))
	UiKit.draw_text_centered(ci, "TEST LEVEL", 320, 120, 8, UiKit.COLOR_MUTED)
	UiKit.draw_divider(ci, 214, 426, 136, UiKit.COLOR_PANEL_BORDER)
	UiKit.draw_text_centered(ci, "ESC / START: RESUME", 320, 260, 8, UiKit.COLOR_MUTED)


func debug_state() -> Dictionary:
	return {
		"pauseVisible": _paused,
		"hint1": _hint1,
		"hint2": _hint2,
		"controls": {
			"menu": _rect_info(_menu_button),
			"resume": _rect_info(_resume_button),
			"respawn": _rect_info(_respawn_button),
			"exit": _rect_info(_exit_button),
		},
	}


func _rect_info(ctrl: Control) -> Dictionary:
	var r := ctrl.get_global_rect()
	return {"x": r.position.x, "y": r.position.y, "w": r.size.x, "h": r.size.y}
