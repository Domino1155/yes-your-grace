extends CanvasLayer

## Basic combat HUD for the arena (Phase 2): HP bar, mana bar, buff indicators,
## two ability slots with cooldown overlays, potion count placeholder, status
## and toast messages, downed overlay and the pause menu overlay.
## Optional tutorial: a guide card with the current step (SKIP TUTORIAL button
## in the top-right column) and an end panel with PLAY MISSION 1, REPLAY
## TUTORIAL and RETURN TO MENU. Both are drawn on the cached HUD canvas; the
## buttons stay real buttons above it.

signal menu_pressed
signal resume_requested
signal reset_requested
signal exit_requested
signal settings_requested
signal feedback_requested
signal tutorial_skip_requested
signal tutorial_play_requested
signal tutorial_replay_requested
signal tutorial_menu_requested

## The HUD canvas redraws at most this often, and only when something it
## shows has changed (see _hud_signature). Drawing the HUD costs several
## milliseconds on weak GPUs, so idle frames skip it completely.
const REDRAW_HZ := 20.0
## Logical size of the HUD canvas and of the off-screen viewport it is cached in.
const VIEW_W := 640.0
const VIEW_H := 360.0

var arena: Node = null
var _root: Control
var _canvas: Control
var _hud_viewport: SubViewport
var _hud_rect: TextureRect
var _pause_root: Control
var _pause_canvas: Control
var _menu_button: Button
var _mute_music_button: Button
var _mute_sfx_button: Button
var _settings_hud_button: Button
var _resume_button: Button
var _pause_settings_button: Button
var _pause_feedback_button: Button
var _reset_button: Button
var _exit_button: Button
var _paused := false
var _accum := 0.0
var _time := 0.0
var _last_sig := ""
var toast_text := ""
var toast_color: Color = UiKit.COLOR_CREAM
var toast_t := 0.0
var toast_life := 1.8
var _hint1 := ""
var _hint2 := ""
var _tutorial_mode := false
var _skip_button: Button = null
var _tut_end_root: Control = null
var _tut_end_canvas: Control = null
var _tut_play_button: Button = null
var _tut_replay_button: Button = null
var _tut_menu_button: Button = null
var _tut_end_visible := false


func _ready() -> void:
	layer = 5
	_root = Control.new()
	_root.name = "HudRoot"
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_root)
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	# The HUD is drawn into an off-screen 640 x 360 viewport and shown as one
	# cached texture (HudCache). The viewport renders again only when the HUD
	# changes, so frames where nothing changed pay for one textured quad
	# instead of replaying every HUD panel, bar and text draw call. The real
	# buttons stay in this layer above the texture, so input is unchanged.
	_hud_viewport = SubViewport.new()
	_hud_viewport.name = "HudViewport"
	_hud_viewport.size = Vector2i(int(VIEW_W), int(VIEW_H))
	_hud_viewport.transparent_bg = true
	_hud_viewport.disable_3d = true
	_hud_viewport.gui_disable_input = true
	_hud_viewport.canvas_item_default_texture_filter = Viewport.DEFAULT_CANVAS_ITEM_TEXTURE_FILTER_NEAREST
	_hud_viewport.render_target_update_mode = SubViewport.UPDATE_ONCE
	add_child(_hud_viewport)

	_hud_rect = TextureRect.new()
	_hud_rect.name = "HudCache"
	_hud_rect.texture = _hud_viewport.get_texture()
	_hud_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_hud_rect.stretch_mode = TextureRect.STRETCH_SCALE
	_hud_rect.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_hud_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_hud_rect)
	_hud_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	_canvas = Control.new()
	_canvas.name = "HudCanvas"
	_canvas.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_canvas.draw.connect(_draw_hud.bind(_canvas))
	_hud_viewport.add_child(_canvas)
	_canvas.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	_menu_button = UiKit.make_button("MENU", "secondary", 16, 29, 80)
	_place(_menu_button, 552, 6, 80, 29)
	# In-game MENU must never keep keyboard focus: Space is Jump and gamepad A
	# is Jump, so a focused button would open the pause menu during play.
	_menu_button.focus_mode = Control.FOCUS_NONE
	_root.add_child(_menu_button)
	_menu_button.pressed.connect(func() -> void: menu_pressed.emit())
	_wire_hover_focus(_menu_button)

	# Audio toggles under MENU: MUSIC ON/OFF and SFX ON/OFF. No keyboard
	# focus (Space is Jump), so a click or tap is the only way to press them.
	# Add to the tree first: a Button clamps its size to the theme minimum when
	# it is outside the tree, which would make these two buttons full size.
	_mute_music_button = _make_mute_button("music")
	_root.add_child(_mute_music_button)
	_place(_mute_music_button, 552, 39, 80, 17)
	_mute_sfx_button = _make_mute_button("sfx")
	_root.add_child(_mute_sfx_button)
	_place(_mute_sfx_button, 552, 58, 80, 17)
	# Full settings menu (audio, display, controller, key bindings) from the
	# game. No keyboard focus here either: a click or tap opens it.
	_settings_hud_button = UiKit.make_button("SETTINGS", "secondary", 8, 17, 80)
	_settings_hud_button.focus_mode = Control.FOCUS_NONE
	_root.add_child(_settings_hud_button)
	_place(_settings_hud_button, 552, 77, 80, 17)
	_settings_hud_button.pressed.connect(func() -> void: settings_requested.emit())

	# Optional tutorial: SKIP TUTORIAL sits under SETTINGS, right-aligned with
	# MENU (its 8 px label needs 91 px, so it starts at x 542 to end at 634).
	# Shown only in tutorial mode (bind() turns it on); no keyboard focus.
	_skip_button = UiKit.make_button("SKIP TUTORIAL", "secondary", 8, 17, 92)
	_skip_button.focus_mode = Control.FOCUS_NONE
	_root.add_child(_skip_button)
	_place(_skip_button, 542, 96, 92, 17)
	_skip_button.visible = false
	_skip_button.pressed.connect(func() -> void: tutorial_skip_requested.emit())

	_build_pause()
	_build_tutorial_end()
	_refresh_hints()


func _place(control: Control, x: float, y: float, w: float, h: float) -> void:
	control.position = Vector2(x, y)
	control.size = Vector2(w, h)


func _make_mute_button(kind: String) -> Button:
	var button := UiKit.make_button("", "secondary", 8, 17, 80)
	button.focus_mode = Control.FOCUS_NONE
	button.pressed.connect(_on_mute_pressed.bind(kind))
	_refresh_mute_button(button, kind)
	return button


func _refresh_mute_button(button: Button, kind: String) -> void:
	var muted: bool = Settings.is_muted(kind)
	button.text = "%s %s" % ["MUSIC" if kind == "music" else "SFX", "OFF" if muted else "ON"]
	UiKit.style_button(button, "capture" if muted else "secondary")


func _on_mute_pressed(kind: String) -> void:
	Settings.toggle_muted(kind)
	for pair in [["music", _mute_music_button], ["sfx", _mute_sfx_button]]:
		var button: Button = pair[1]
		if button != null and is_instance_valid(button):
			_refresh_mute_button(button, str(pair[0]))


func _wire_hover_focus(button: BaseButton) -> void:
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

	_pause_canvas = Control.new()
	_pause_canvas.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_pause_canvas.draw.connect(_draw_pause.bind(_pause_canvas))
	_pause_root.add_child(_pause_canvas)
	_pause_canvas.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	# Buttons are 224 wide (the widest label, ABANDON MISSION, needs 224 px) so
	# every row shares one even column centred inside the 300 px panel.
	_resume_button = UiKit.make_button("RESUME", "primary", 16, 29, 224)
	_pause_settings_button = UiKit.make_button("SETTINGS", "secondary", 16, 29, 224)
	# SEND FEEDBACK (2026-12-23): opens the feedback form over the paused game.
	_pause_feedback_button = UiKit.make_button("SEND FEEDBACK", "secondary", 16, 29, 224)
	_reset_button = UiKit.make_button("RESET ARENA", "secondary", 16, 29, 224)
	_exit_button = UiKit.make_button("RETURN TO MENU", "secondary", 16, 29, 224)
	_place(_resume_button, 208, 118, 224, 29)
	_place(_pause_settings_button, 208, 151, 224, 29)
	_place(_pause_feedback_button, 208, 184, 224, 29)
	_place(_reset_button, 208, 217, 224, 29)
	_place(_exit_button, 208, 250, 224, 29)
	_pause_root.add_child(_resume_button)
	_pause_root.add_child(_pause_settings_button)
	_pause_root.add_child(_pause_feedback_button)
	_pause_root.add_child(_reset_button)
	_pause_root.add_child(_exit_button)
	_wire_hover_focus(_resume_button)
	_wire_hover_focus(_pause_settings_button)
	_wire_hover_focus(_pause_feedback_button)
	_wire_hover_focus(_reset_button)
	_wire_hover_focus(_exit_button)
	_resume_button.pressed.connect(func() -> void: resume_requested.emit())
	_pause_settings_button.pressed.connect(func() -> void: settings_requested.emit())
	_pause_feedback_button.pressed.connect(func() -> void: feedback_requested.emit())
	_reset_button.pressed.connect(func() -> void: reset_requested.emit())
	_exit_button.pressed.connect(func() -> void: exit_requested.emit())
	UiKit.link_vertical_focus([_resume_button, _pause_settings_button, _pause_feedback_button, _reset_button, _exit_button], true)


## Tutorial end panel ("TUTORIAL COMPLETE" or "TUTORIAL SKIPPED"): shown on top
## of the dimmed HUD with three buttons. Built once and hidden outside the
## tutorial end state.
func _build_tutorial_end() -> void:
	_tut_end_root = Control.new()
	_tut_end_root.name = "TutorialEndOverlay"
	# STOP: while the end panel is open it owns the mouse, so the HUD buttons
	# behind it (MENU, audio, SETTINGS) do not react to clicks.
	_tut_end_root.mouse_filter = Control.MOUSE_FILTER_STOP
	_tut_end_root.visible = false
	_root.add_child(_tut_end_root)
	_tut_end_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	_tut_end_canvas = Control.new()
	_tut_end_canvas.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_tut_end_canvas.draw.connect(_draw_tutorial_end.bind(_tut_end_canvas))
	_tut_end_root.add_child(_tut_end_canvas)
	_tut_end_canvas.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	_tut_play_button = UiKit.make_button("PLAY MISSION 1", "primary", 16, 29, 220)
	_tut_replay_button = UiKit.make_button("REPLAY TUTORIAL", "secondary", 16, 29, 220)
	_tut_menu_button = UiKit.make_button("RETURN TO MENU", "secondary", 16, 29, 220)
	_place(_tut_play_button, 210, 168, 220, 29)
	_place(_tut_replay_button, 210, 202, 220, 29)
	_place(_tut_menu_button, 210, 236, 220, 29)
	_tut_end_root.add_child(_tut_play_button)
	_tut_end_root.add_child(_tut_replay_button)
	_tut_end_root.add_child(_tut_menu_button)
	_wire_hover_focus(_tut_play_button)
	_wire_hover_focus(_tut_replay_button)
	_wire_hover_focus(_tut_menu_button)
	_tut_play_button.pressed.connect(func() -> void: tutorial_play_requested.emit())
	_tut_replay_button.pressed.connect(func() -> void: tutorial_replay_requested.emit())
	_tut_menu_button.pressed.connect(func() -> void: tutorial_menu_requested.emit())
	UiKit.link_vertical_focus([_tut_play_button, _tut_replay_button, _tut_menu_button], true)


func bind(arena_node: Node) -> void:
	arena = arena_node
	_tutorial_mode = arena != null and arena.has_method("is_tutorial") and bool(arena.call("is_tutorial"))
	if _skip_button != null:
		_skip_button.visible = _tutorial_mode and not _tut_end_visible
	if not _tutorial_mode:
		show_tutorial_end(false)
	if arena != null and arena.has_method("hud_reset_label") and _reset_button != null:
		_reset_button.text = str(arena.call("hud_reset_label"))
	# Phase 9: the solo mission labels its exit button ABANDON MISSION
	# (it opens the Mission Failed screen); the arena keeps EXIT TO MENU.
	if arena != null and arena.has_method("hud_exit_label") and _exit_button != null:
		_exit_button.text = str(arena.call("hud_exit_label"))
	_refresh_hints()
	if _canvas != null:
		_last_sig = ""
		_request_redraw()


## Queues one HUD canvas redraw and one off-screen render of it.
func _request_redraw() -> void:
	if _canvas != null:
		_canvas.queue_redraw()
	if _hud_viewport != null and is_instance_valid(_hud_viewport):
		_hud_viewport.render_target_update_mode = SubViewport.UPDATE_ONCE


func _refresh_hints() -> void:
	var l := func(action_id: String) -> String: return Settings.binding_label(action_id)
	# Phase 9: the controls hint must fit the free strip between the status
	# panel (ends at x 232) and the MENU button (starts at x 552). Items are
	# added left to right and dropped from the end when the bound labels are
	# too wide (the pause key is still shown on the pause screen).
	var items: Array = [
		"%s ATTACK" % l.call("primary_attack"), "%s ABILITY" % l.call("use_ability"),
		"%s BLOCK" % l.call("block"), "%s DASH" % l.call("dash"),
		"%s INTERACT" % l.call("interact"), "%s PAUSE" % l.call("pause"),
	]
	var kept: Array = []
	for it in items:
		var trial: Array = kept.duplicate()
		trial.append(it)
		if not kept.is_empty() and UiKit.text_size("  ".join(PackedStringArray(trial)), 8, false).x > 306.0:
			break
		kept = trial
	_hint1 = "  ".join(PackedStringArray(kept))
	_hint2 = "AIM WITH THE CURSOR   %s: TAKE PEDESTAL BUFF" % l.call("interact")
	if arena != null and arena.has_method("hud_hint2"):
		_hint2 = str(arena.call("hud_hint2"))
	if Touch.controls_active:
		# Phone / tablet: name the touch controls instead of keys and the cursor.
		_hint1 = "STICK: MOVE   RIGHT BUTTONS: ATTACK  JUMP  ABILITY"
		if _hint2 == "" or _hint2.begins_with("AIM WITH THE CURSOR"):
			_hint2 = "AIM IS AUTOMATIC   USE: TAKE PEDESTAL BUFF"


## Subtitle under the status flags / controls hint (stage-specific when the
## arena node provides one: the mission stage shows its mission name).
func _subtitle_text() -> String:
	if arena != null and arena.has_method("hud_subtitle"):
		return str(arena.call("hud_subtitle"))
	return "ARENA FLOOR 1"


## Pause overlay subtitle (stage-specific when available). An empty hud_title()
## means the stage has no own title, so the default arena label is used.
func _pause_title() -> String:
	if arena != null and arena.has_method("hud_title"):
		var title := str(arena.call("hud_title"))
		if title != "":
			return title
	return "COMBAT ARENA"


func show_toast(text: String, color: Color = UiKit.COLOR_CREAM, seconds: float = 1.8) -> void:
	toast_text = text
	toast_color = color
	toast_t = seconds
	toast_life = maxf(0.1, seconds)


func show_pause(show: bool) -> void:
	_paused = show
	_pause_root.visible = show
	if show:
		_resume_button.grab_focus()
	else:
		for button in [_menu_button, _resume_button, _pause_settings_button, _pause_feedback_button, _reset_button, _exit_button]:
			button.release_focus()
	if _canvas != null:
		_request_redraw()


## Puts keyboard focus back on RESUME after an overlay (settings / feedback)
## closes over the open pause menu.
func refocus_pause() -> void:
	if _paused and _resume_button != null and is_instance_valid(_resume_button) and _resume_button.is_visible_in_tree():
		_resume_button.grab_focus()


## Shows or hides the tutorial end panel. While shown, SKIP TUTORIAL hides and
## the first end button (PLAY MISSION 1) takes keyboard focus.
func show_tutorial_end(show: bool) -> void:
	_tut_end_visible = show
	if _tut_end_root != null:
		_tut_end_root.visible = show
	if _skip_button != null:
		_skip_button.visible = _tutorial_mode and not show
	if show:
		if _tut_play_button != null:
			_tut_play_button.grab_focus()
	else:
		for button in [_tut_play_button, _tut_replay_button, _tut_menu_button]:
			if button != null:
				button.release_focus()
	_request_redraw()


func _process(delta: float) -> void:
	_time += delta
	if toast_t > 0.0:
		toast_t = maxf(0.0, toast_t - delta)
	_accum += delta
	if _accum >= 1.0 / REDRAW_HZ:
		_accum = 0.0
		if _canvas != null and not _paused:
			var sig := _hud_signature()
			if sig != _last_sig:
				_last_sig = sig
				_request_redraw()


## Everything the HUD canvas shows, rounded to what is visible. The canvas is
## only redrawn when this text changes.
func _hud_signature() -> String:
	if arena == null or arena.hero == null:
		return ""
	var h: Combatant = arena.hero
	var parts: PackedStringArray = PackedStringArray()
	parts.append("%d,%d,%d,%d,%d,%d,%d,%d,%d" % [
		int(ceil(h.stats.hp)), int(roundf(h.stats.max_hp())), int(roundf(h.stats.bonus_hp())),
		int(roundf(h.status.shield_pool)), int(h.stats.mana), int(roundf(h.stats.max_mana())),
		int(floor(h.stats.stamina)), int(roundf(h.stats.max_stamina())), int(h.potions),
	])
	parts.append("%s,%s,%s,%s,%d,%d,%d,%d" % [
		str(h.downed), str(h.is_frozen()), str(h.is_stunned()), str(h.is_blocking()),
		int(roundf(h.status.strongest_slow_percent() * 10.0)),
		int(roundf(h.status.freeze_remaining * 10.0)) if h.is_frozen() else 0,
		int(roundf(h.status.stun_remaining * 10.0)) if h.is_stunned() else 0,
		int(roundf(float(arena.get("downed_timer")) * 10.0)) if h.downed else 0,
	])
	parts.append("armed=%s|h1=%s|h2=%s|title=%s" % [str(bool(arena.get("ability_armed"))), _hint1, _hint2, _top_title()])
	if arena.has_method("get_slot_info"):
		var slots: Dictionary = arena.call("get_slot_info")
		for slot in slots:
			var s: Dictionary = slots[slot]
			parts.append("%s:%s:%d:%s:%d" % [str(s.get("id", "")), str(s.get("ready", true)), int(roundf(float(s.get("cooldown", 0.0)) * 10.0)), str(s.get("manaOk", false)), int(roundf(float(s.get("ratio", 0.0)) * 40.0))])
	parts.append(str(h.buffs_debug()))
	if arena.has_method("hud_objective_state"):
		parts.append(str(arena.call("hud_objective_state")))
	if arena.has_method("hud_boss_state"):
		parts.append(str(arena.call("hud_boss_state")))
	if arena.has_method("hud_cinematic_state"):
		parts.append(str(arena.call("hud_cinematic_state")))
	parts.append("toast=%s|%d|%s|%d" % [toast_text, int(roundf(toast_t * 30.0)), str(toast_color), int(roundf(toast_life * 10.0))])
	if arena.has_method("hud_tutorial_state"):
		parts.append("tut=%s|end=%s" % [str(arena.call("hud_tutorial_state")), str(_tut_end_visible)])
	parts.append("pause=%s|mm=%s|ms=%s|fps=%d" % [str(_paused), str(Settings.is_muted("music")), str(Settings.is_muted("sfx")), int(round(Engine.get_frames_per_second())) if Settings.fps_counter else 0])
	return "|".join(parts)


# ---------------------------------------------------------------------------
# HUD drawing
# ---------------------------------------------------------------------------

func _draw_hud(ci: CanvasItem) -> void:
	if arena == null or arena.hero == null:
		return
	var hero: Combatant = arena.hero
	var slots: Dictionary = arena.get_slot_info()

	_draw_status_panel(ci, hero)
	_draw_buff_panel(ci, hero)
	_draw_top_line(ci, hero)
	_draw_objective(ci)
	_draw_toast(ci)
	_draw_boss_bar(ci)
	_draw_ability_bar(ci, slots)
	_draw_cinematic(ci)

	if hero.downed and not _paused:
		_draw_downed(ci)
	if _tut_end_visible:
		_draw_tutorial_end(ci)
	elif _tutorial_mode:
		_draw_tutorial_card(ci)
	UiKit.draw_fps(ci)


func _draw_status_panel(ci: CanvasItem, hero: Combatant) -> void:
	var rect := Rect2(6, 6, 226, 60)
	UiKit.draw_panel(ci, rect, Color(0.05, 0.086, 0.156, 0.90), UiKit.COLOR_PANEL_BORDER, true, true)
	var hp := hero.stats.hp
	var max_hp := hero.stats.max_hp()
	var hp_ratio := clampf(hp / maxf(1.0, max_hp), 0.0, 1.0)
	var hp_col := Color("62d47c")
	if hp_ratio <= 0.25:
		hp_col = Color("e05a5a")
	elif hp_ratio <= 0.5:
		hp_col = Color("e6b64e")

	# Hero name and shield readout.
	UiKit.draw_text(ci, arena.hero_name.to_upper(), Vector2(14, 10), 8, UiKit.COLOR_GOLD, true, false)
	if hero.status.shield_pool > 0.0:
		UiKit.draw_text_right(ci, "+%d SHIELD" % int(roundf(hero.status.shield_pool)), 226, 10, 8, Color("ffe28a"), true, true)
	elif hero.stats.bonus_hp() > 0.0:
		UiKit.draw_text_right(ci, "+%d BONUS HP" % int(roundf(hero.stats.bonus_hp())), 226, 10, 8, Color("e6a0d0"), true, true)

	# HP bar.
	var bar := Rect2(14, 23, 144, 9)
	draw_bar(ci, bar, hp_ratio, hp_col, hero.stats.base_max_hp / maxf(1.0, max_hp), Color("ffe28a"))
	UiKit.draw_text_right(ci, "%d/%d" % [int(ceil(hp)), int(roundf(max_hp))], 227, 23, 8, UiKit.COLOR_CREAM, true, true)

	# Mana bar.
	var mana := hero.stats.mana
	var max_mana := hero.stats.max_mana()
	var mana_ratio := 0.0 if max_mana <= 0.0 else clampf(mana / max_mana, 0.0, 1.0)
	var mana_bar := Rect2(14, 36, 144, 6)
	draw_bar(ci, mana_bar, mana_ratio, Color("5aa7ff"), -1.0, Color.TRANSPARENT)
	UiKit.draw_text_right(ci, "%d/%d" % [int(mana), int(roundf(max_mana))], 227, 34, 8, Color("9cc8ff"), true, true)

	# Stamina bar (block and dash spend it; it regenerates after a short delay).
	var stamina := hero.stats.stamina
	var max_stamina := hero.stats.max_stamina()
	var stamina_ratio := 0.0 if max_stamina <= 0.0 else clampf(stamina / max_stamina, 0.0, 1.0)
	var stamina_col := Color("f2c14e") if stamina_ratio > 0.2 else Color("e05a5a")
	var stamina_bar := Rect2(14, 47, 144, 5)
	draw_bar(ci, stamina_bar, stamina_ratio, stamina_col, -1.0, Color.TRANSPARENT)
	UiKit.draw_text_right(ci, "%d/%d" % [int(floor(stamina)), int(roundf(max_stamina))], 227, 45, 8, Color("ffe28a"), true, true)


func draw_bar(ci: CanvasItem, rect: Rect2, ratio: float, fill: Color, bonus_marker: float = -1.0, marker_col: Color = Color.TRANSPARENT) -> void:
	ci.draw_rect(Rect2(rect.position.x - 1, rect.position.y - 1, rect.size.x + 2, rect.size.y + 2), Color("070d18"))
	ci.draw_rect(rect, Color("1c2233"))
	var w := roundf(rect.size.x * clampf(ratio, 0.0, 1.0))
	if w > 0.0:
		ci.draw_rect(Rect2(rect.position.x, rect.position.y, w, rect.size.y), fill)
		ci.draw_rect(Rect2(rect.position.x, rect.position.y, w, 1), fill.lightened(0.35))
		ci.draw_rect(Rect2(rect.position.x, rect.position.y + rect.size.y - 1, w, 1), fill.darkened(0.3))
	if bonus_marker >= 0.0 and bonus_marker < 0.999:
		var mx := roundf(rect.position.x + rect.size.x * clampf(bonus_marker, 0.0, 1.0))
		ci.draw_rect(Rect2(mx, rect.position.y - 1, 1, rect.size.y + 2), Color("2a1608"))
		ci.draw_rect(Rect2(mx + 1, rect.position.y, 1, rect.size.y), marker_col)
		ci.draw_rect(Rect2(mx, rect.position.y - 2, 2, 2), marker_col)


func _draw_buff_panel(ci: CanvasItem, hero: Combatant) -> void:
	var buffs: Array = hero.buffs_debug()
	if buffs.is_empty():
		return
	var row_h := 11.0
	var h := 6.0 + row_h * float(buffs.size())
	UiKit.draw_panel(ci, Rect2(6, 70, 226, h), Color(0.05, 0.086, 0.156, 0.86), UiKit.COLOR_PANEL_BORDER, true, false)
	for i in range(buffs.size()):
		var b: Dictionary = buffs[i]
		var col: Color = Color(str(b.get("color", "#e2b85b")))
		var y := 75.0 + row_h * float(i)
		UiKit.draw_pixel_diamond(ci, Vector2(16, y + 4.0), col, 3)
		var label := str(b.get("name", b.get("id", ""))).to_upper()
		UiKit.draw_text(ci, label, Vector2(25, y), 8, Color("fff6dc"), true, true)
		UiKit.draw_text_right(ci, "%.1fs" % float(b.get("remaining", 0.0)), 226, y, 8, col.lightened(0.25), true, true)
		if int(b.get("stacks", 1)) > 1:
			UiKit.draw_text(ci, "x%d" % int(b.get("stacks", 1)), Vector2(128, y), 8, UiKit.COLOR_MUTED, false, true)
		# Phase 7: buff strength text from the buff's modifiers (e.g. "+25% DMG").
		var strength := buff_strength_text(b.get("modifiers", {}))
		if strength != "":
			UiKit.draw_text_right(ci, strength, 185, y, 8, col, true, true)


## Phase 7: short strength label for a buff from its modifier values.
static func buff_strength_text(modifiers: Variant) -> String:
	if not (modifiers is Dictionary):
		return ""
	var mods: Dictionary = modifiers
	if mods.has("damagePercent"):
		return "+%d%% DMG" % int(roundf(float(mods["damagePercent"])))
	if mods.has("attackSpeedPercent"):
		return "+%d%% ATK SPD" % int(roundf(float(mods["attackSpeedPercent"])))
	if mods.has("moveSpeedPercent"):
		return "+%d%% MOVE" % int(roundf(float(mods["moveSpeedPercent"])))
	if mods.has("bonusMaxHpPercent"):
		return "+%d%% MAX HP" % int(roundf(float(mods["bonusMaxHpPercent"])))
	if mods.has("damageReduction"):
		return "-%d%% TAKEN" % int(roundf(float(mods["damageReduction"])))
	if mods.has("manaRegenPercent"):
		return "+%d%% MANA" % int(roundf(float(mods["manaRegenPercent"])))
	return ""


func _draw_top_line(ci: CanvasItem, hero: Combatant) -> void:
	# Top centre (between the status panel and the MENU button): status flags
	# take priority; otherwise the compact controls hint is shown.
	var parts: Array = []
	if hero.is_frozen():
		parts.append("FROZEN %.1f" % hero.status.freeze_remaining)
	if hero.is_stunned():
		parts.append("STUNNED %.1f" % hero.status.stun_remaining)
	if hero.status.strongest_slow_percent() > 0.0:
		parts.append("SLOWED -%d%%" % int(roundf(hero.status.strongest_slow_percent())))
	if hero.is_blocking():
		parts.append("BLOCKING")
	var armed := bool(arena.get("ability_armed"))
	var aiming := armed and not hero.is_blocking()
	var cast_line := "LEFT CLICK: CAST   %s: CANCEL" % Settings.binding_label("use_ability")
	# Phase 9 layout: y 8 and y 19 are the two status lines (the full mission
	# subtitle no longer fits the strip and used to run under the status panel
	# and the MENU button). The mission title sits on line 2; section, bandit
	# and civilian counters live in the objective strip below.
	if not parts.is_empty():
		var col := Color("9fe2ff") if hero.is_frozen() else Color("ffe28a")
		UiKit.draw_text_centered(ci, "  ".join(parts), 392, 8, 8, col, true, true, 2, Color("070d18"))
		if aiming:
			UiKit.draw_text_centered(ci, cast_line, 392, 19, 8, UiKit.COLOR_GOLD_LIGHT, true, true)
		else:
			UiKit.draw_text_centered(ci, _hint1, 392, 19, 8, UiKit.COLOR_MUTED, false, true)
	elif aiming:
		UiKit.draw_text_centered(ci, cast_line, 392, 8, 8, UiKit.COLOR_GOLD_LIGHT, true, true, 2, Color("070d18"))
		UiKit.draw_text_centered(ci, _hint1, 392, 19, 8, UiKit.COLOR_MUTED, false, true)
	else:
		UiKit.draw_text_centered(ci, _hint1, 392, 8, 8, UiKit.COLOR_MUTED, false, true)
		UiKit.draw_text_centered(ci, _top_title(), 392, 19, 8, Color("8ea6c8"), true, true)


## Phase 9: short title on the second status line (mission chapter + name
## when the stage provides hud_title(); else the arena floor label).
func _top_title() -> String:
	if arena != null and arena.has_method("hud_title"):
		var title := str(arena.call("hud_title"))
		if title != "":
			return title
	return _subtitle_text()


## Phase 9: mission objective strip under the hint line. The stage provides
## `hud_objective_state()` -> {visible, title, goal}; drawn centred so it
## reads between the status panel and the boss bar.
func _draw_objective(ci: CanvasItem) -> void:
	if arena == null or not arena.has_method("hud_objective_state"):
		return
	var o: Variant = arena.call("hud_objective_state")
	if not (o is Dictionary):
		return
	var state: Dictionary = o
	if not bool(state.get("visible", false)):
		return
	var title := str(state.get("title", "OBJECTIVE"))
	var goal := str(state.get("goal", ""))
	var pulse := 0.6 + 0.4 * sin(_time * 3.2)
	var gap := 8.0
	var title_w: float = UiKit.text_size(title, 8, true).x
	var goal_w: float = UiKit.text_size(goal, 8, false).x
	var total := title_w + (gap + goal_w if goal != "" else 0.0)
	var x0 := roundf(392.0 - total * 0.5)
	UiKit.draw_pixel_diamond(ci, Vector2(x0 - 9.0, 43.0), Color(1.0, 0.86, 0.45, pulse), 2)
	UiKit.draw_text(ci, title, Vector2(x0, 38), 8, Color(1.0, 0.9, 0.66, 0.95), true, true, 2, Color("070d18"))
	if goal != "":
		UiKit.draw_text(ci, goal, Vector2(x0 + title_w + gap, 38), 8, Color("d7e4f6"), false, true, 2, Color("070d18"))
	var extra := str(state.get("counters", ""))
	if extra != "":
		UiKit.draw_pixel_diamond(ci, Vector2(x0 + total + 9.0, 43.0), Color(1.0, 0.86, 0.45, pulse), 2)
		UiKit.draw_text_centered(ci, extra, 392.0, 49, 8, Color("8fa6c8"), false, true, 2, Color("070d18"))


func _draw_toast(ci: CanvasItem) -> void:
	if toast_t <= 0.0 or toast_text.is_empty():
		return
	var alpha := clampf(toast_t / minf(0.35, toast_life), 0.0, 1.0)
	var col := Color(toast_color.r, toast_color.g, toast_color.b, alpha)
	# Phase 9: toasts sit at the bottom centre, just above the ability bar, so
	# they never collide with the objective strip, the boss bar or the MENU
	# button at the top of the HUD.
	UiKit.draw_text_centered(ci, toast_text, 320.0, 304, 8, col, true, true, 2, Color("070d18"))


## Phase 6: named boss health bar with phase thresholds and a poise bar.
## Everything comes from arena.hud_boss_state(); nothing is drawn when the
## state is not visible (no boss fight active).
func _draw_boss_bar(ci: CanvasItem) -> void:
	if arena == null or not arena.has_method("hud_boss_state"):
		return
	var b: Dictionary = arena.call("hud_boss_state")
	if not bool(b.get("visible", false)):
		return
	var ratio := clampf(float(b.get("hpRatio", 0.0)), 0.0, 1.0)
	var x := 240.0
	var w := 300.0
	var y := 76.0
	var name := str(b.get("name", "BOSS")).to_upper()
	UiKit.draw_text_centered(ci, name, 390.0, 62.0, 8, Color("ffe2a8"), true, true, 2, Color("070d18"))
	ci.draw_rect(Rect2(x - 2.0, y - 2.0, w + 4.0, 15.0), Color(0.02, 0.03, 0.06, 0.92))
	ci.draw_rect(Rect2(x, y, w, 11.0), Color("1c2233"))
	var fill := Color("b03440") if not bool(b.get("enraged", false)) else Color("e2462e")
	var fw := roundf(w * ratio)
	if fw > 0.0:
		ci.draw_rect(Rect2(x, y, fw, 11.0), fill)
		ci.draw_rect(Rect2(x, y, fw, 3.0), fill.lightened(0.3))
		ci.draw_rect(Rect2(x, y + 9.0, fw, 2.0), fill.darkened(0.35))
	# Phase thresholds (phase 2 at or below 50% HP).
	for tick in b.get("thresholds", []):
		var tx := roundf(x + w * clampf(float(tick), 0.0, 1.0))
		ci.draw_rect(Rect2(tx - 1.0, y - 1.0, 2.0, 13.0), Color("ffd76a"))
	ci.draw_rect(Rect2(x - 2.0, y - 2.0, w + 4.0, 15.0), UiKit.COLOR_GOLD_DEEP, false, 1.0)
	# Poise bar under the health bar.
	var pr := clampf(float(b.get("poiseRatio", 0.0)), 0.0, 1.0)
	ci.draw_rect(Rect2(x, y + 13.0, w, 3.0), Color("0b111c"))
	ci.draw_rect(Rect2(x, y + 13.0, roundf(w * pr), 3.0), Color("ffd76a") if pr < 0.85 else Color("fff2c0"))
	var state_label := str(b.get("stateLabel", ""))
	if state_label != "":
		UiKit.draw_text_centered(ci, state_label, 390.0, y + 19.0, 8, Color("ffe28a"), true, true, 2, Color("070d18"))


## Phase 6: cinematic letterbox bars and the boss name banner.
func _draw_cinematic(ci: CanvasItem) -> void:
	if arena == null or not arena.has_method("hud_cinematic_state"):
		return
	var c: Dictionary = arena.call("hud_cinematic_state")
	var bars := clampf(float(c.get("bars", 0.0)), 0.0, 1.0)
	if bars > 0.01:
		var h := roundf(40.0 * bars)
		ci.draw_rect(Rect2(0, 0, 640, h), Color(0.01, 0.015, 0.03, 0.94))
		ci.draw_rect(Rect2(0, 360 - h, 640, h), Color(0.01, 0.015, 0.03, 0.94))
		ci.draw_rect(Rect2(0, h, 640, 1), Color(1.0, 0.85, 0.45, 0.35))
		ci.draw_rect(Rect2(0, 359 - h, 640, 1), Color(1.0, 0.85, 0.45, 0.35))
	var alpha := clampf(float(c.get("nameAlpha", 0.0)), 0.0, 1.0)
	if alpha > 0.01:
		var title_name := str(c.get("name", "")).to_upper()
		var title_sub := str(c.get("title", "")).to_upper()
		ci.draw_rect(Rect2(0, 138, 640, 62), Color(0.02, 0.02, 0.04, 0.62 * alpha))
		UiKit.draw_text_centered(ci, title_name, 320.0, 146.0, 24, Color(1.0, 0.86, 0.5, alpha), true, true, 3, Color(0.12, 0.05, 0.02, alpha), Vector2(2, 2))
		UiKit.draw_text_centered(ci, title_sub, 320.0, 176.0, 8, Color(0.95, 0.9, 0.8, alpha), false, true)
		ci.draw_rect(Rect2(220, 188, 200, 1), Color(1.0, 0.8, 0.4, 0.6 * alpha))
		var skip := str(c.get("skipLabel", ""))
		if skip != "":
			UiKit.draw_text_centered(ci, skip, 320.0, 194.0, 8, Color(0.7, 0.76, 0.86, 0.8 * alpha), false, true)


func _draw_ability_bar(ci: CanvasItem, slots: Dictionary) -> void:
	# Thin bottom strip that sits below the characters' feet (feet y = 320).
	ci.draw_rect(Rect2(0, 322, 640, 38), Color(0.027, 0.047, 0.09, 0.72))
	ci.draw_rect(Rect2(0, 322, 640, 1), UiKit.COLOR_PANEL_BORDER)
	var y := 325.0
	_draw_slot(ci, Rect2(8, y, 144, 32), slots.get("primary", {}), Settings.binding_label("primary_attack"))
	_draw_slot(ci, Rect2(156, y, 144, 32), slots.get("ability1", {}), Settings.binding_label("use_ability"), bool(arena.get("ability_armed")))
	_draw_potion_slot(ci, Rect2(304, y, 80, 32))
	UiKit.draw_text_centered(ci, _hint2, 514, y + 9, 8, UiKit.COLOR_MUTED, false, true)


func _draw_slot(ci: CanvasItem, rect: Rect2, info: Dictionary, key_label: String, armed: bool = false) -> void:
	if info.is_empty() or str(info.get("id", "")) == "":
		UiKit.draw_panel(ci, rect, Color(0.05, 0.08, 0.14, 0.90), UiKit.COLOR_PANEL_BORDER, false, true)
		UiKit.draw_text(ci, "NO ABILITY", Vector2(rect.position.x + 8, rect.position.y + 10), 8, UiKit.COLOR_MUTED)
		return
	var col: Color = info.get("color", Color("ffe6a8"))
	var remaining := float(info.get("cooldown", 0.0))
	var total := float(info.get("cooldownMax", 0.0))
	var ratio := 0.0 if total <= 0.0 else clampf(remaining / total, 0.0, 1.0)
	var ready := remaining <= 0.0
	var mana_ok: bool = info.get("manaOk", true)
	var border := UiKit.COLOR_PANEL_BORDER
	if ready and mana_ok:
		border = UiKit.COLOR_GOLD
	elif not ready:
		border = Color("2b3d5a")
	if armed:
		border = Color("ffe28a")
		ci.draw_rect(Rect2(rect.position.x - 2, rect.position.y - 2, rect.size.x + 4, rect.size.y + 4), Color(1.0, 0.86, 0.45, 0.85), false, 2.0)
	UiKit.draw_panel(ci, rect, Color(0.05, 0.086, 0.156, 0.94), border, false, true)

	# Icon box with a simple glyph per ability kind.
	var icon_rect := Rect2(rect.position.x + 4, rect.position.y + 4, 24, 24)
	ci.draw_rect(icon_rect, Color("0a111f"))
	ci.draw_rect(Rect2(icon_rect.position.x, icon_rect.position.y, icon_rect.size.x, 1), Color("2b4264"))
	ci.draw_rect(Rect2(icon_rect.position.x, icon_rect.end.y - 1, icon_rect.size.x, 1), Color("2b4264"))
	var glyph_col := col if mana_ok else Color("4e6078")
	if ready and mana_ok:
		ci.draw_circle(icon_rect.get_center(), 14.0, Color(col.r, col.g, col.b, 0.12))
	_draw_glyph(ci, icon_rect, str(info.get("kind", "")), glyph_col)

	# Name and key / cost line.
	var text_x := rect.position.x + 32
	UiKit.draw_text(ci, str(info.get("name", "")).to_upper(), Vector2(text_x, rect.position.y + 3), 8, Color("fff6dc") if mana_ok else Color("9aa9c2"), true, true)
	var cost := float(info.get("manaCost", 0.0))
	var key_col := UiKit.COLOR_GOLD_LIGHT if ready and mana_ok else UiKit.COLOR_MUTED
	UiKit.draw_text(ci, key_label, Vector2(text_x, rect.position.y + 16), 8, key_col, true, true)
	if cost > 0.0:
		var cost_text := "%d MANA" % int(roundf(cost))
		var cost_col := Color("9cc8ff") if mana_ok else Color("ff7c78")
		if not mana_ok:
			cost_text = "NEED %d" % int(roundf(cost))
		UiKit.draw_text(ci, cost_text, Vector2(text_x + 32, rect.position.y + 16), 8, cost_col, false, true)
	else:
		UiKit.draw_text(ci, "FREE", Vector2(text_x + 32, rect.position.y + 16), 8, UiKit.COLOR_MUTED, false, true)

	# Cooldown overlay: darken the box, show seconds and a recovering bar.
	if not ready:
		ci.draw_rect(Rect2(rect.position.x + 1, rect.position.y + 1, rect.size.x - 2, rect.size.y - 2), Color(0.02, 0.035, 0.07, 0.58))
		var cd_text := ("%.1f" % remaining) if remaining < 10.0 else str(int(ceil(remaining)))
		UiKit.draw_text_right(ci, cd_text, rect.end.x - 5, rect.position.y + 7, 16, UiKit.COLOR_CREAM, true, true)
		# Recovering progress bar under the icon (fills as the cooldown finishes).
		var bar := Rect2(icon_rect.position.x, icon_rect.end.y + 1, icon_rect.size.x, 2)
		ci.draw_rect(bar, Color("16243d"))
		ci.draw_rect(Rect2(bar.position.x, bar.position.y, roundf(bar.size.x * (1.0 - ratio)), bar.size.y), col)
	else:
		# Ready pip.
		ci.draw_rect(Rect2(rect.end.x - 7, rect.position.y + 5, 4, 4), Color("62d47c") if mana_ok else Color("ff7c78"))


func _draw_potion_slot(ci: CanvasItem, rect: Rect2) -> void:
	var count: int = arena.hero.potions
	var has_potions := count > 0
	UiKit.draw_panel(ci, rect, Color(0.05, 0.086, 0.156, 0.94), UiKit.COLOR_PANEL_BORDER, false, true)
	var icon_rect := Rect2(rect.position.x + 4, rect.position.y + 4, 24, 24)
	ci.draw_rect(icon_rect, Color("0a111f"))
	ci.draw_rect(Rect2(icon_rect.position.x, icon_rect.position.y, icon_rect.size.x, 1), Color("2b4264"))
	ci.draw_rect(Rect2(icon_rect.position.x, icon_rect.end.y - 1, icon_rect.size.x, 1), Color("2b4264"))
	# Flask glyph (placeholder potion icon).
	var cx := int(icon_rect.position.x) + 12
	var cy := int(icon_rect.position.y) + 4
	var glass := Color("cfe6ef") if has_potions else Color("4e6078")
	var liquid := Color("e05a6e") if has_potions else Color("3a4254")
	ci.draw_rect(Rect2(cx - 1, cy - 3, 3, 3), Color("b9844f") if has_potions else Color("4e6078"))
	ci.draw_rect(Rect2(cx - 2, cy, 5, 4), glass)
	ci.draw_rect(Rect2(cx - 5, cy + 4, 11, 2), glass)
	ci.draw_rect(Rect2(cx - 6, cy + 6, 13, 11), glass)
	ci.draw_rect(Rect2(cx - 4, cy + 8, 9, 7), liquid)
	ci.draw_rect(Rect2(cx - 3, cy + 8, 3, 2), liquid.lightened(0.4))
	ci.draw_rect(Rect2(cx - 6, cy + 17, 13, 2), glass)
	UiKit.draw_text(ci, "POTION", Vector2(rect.position.x + 32, rect.position.y + 3), 8, Color("fff6dc") if has_potions else Color("9aa9c2"), true, true)
	var key_label := Settings.binding_label("use_potion")
	UiKit.draw_text(ci, key_label, Vector2(rect.position.x + 32, rect.position.y + 16), 8, UiKit.COLOR_GOLD_LIGHT if has_potions else UiKit.COLOR_MUTED, true, true)
	var cap := 3
	if arena != null and arena.get("rules") != null:
		cap = int((arena.get("rules") as CombatRules).max_potions)
	UiKit.draw_text(ci, "x%d/%d" % [count, cap], Vector2(rect.position.x + 32 + 22, rect.position.y + 16), 8, Color("fff6dc") if has_potions else Color("ff7c78"), true, true)


func _draw_glyph(ci: CanvasItem, rect: Rect2, kind: String, col: Color) -> void:
	var cx := roundf(rect.position.x + rect.size.x * 0.5)
	var cy := roundf(rect.position.y + rect.size.y * 0.5)
	match kind:
		"projectile":
			ci.draw_line(Vector2(cx - 7, cy + 2), Vector2(cx + 6, cy - 4), col, 2.0)
			ci.draw_rect(Rect2(cx + 5, cy - 6, 4, 4), col)
			ci.draw_line(Vector2(cx - 7, cy + 2), Vector2(cx - 7, cy + 6), col, 2.0)
			ci.draw_line(Vector2(cx - 7, cy + 2), Vector2(cx - 3, cy + 6), col, 2.0)
		"melee_arc":
			ci.draw_line(Vector2(cx - 7, cy + 7), Vector2(cx + 6, cy - 7), col, 2.0)
			ci.draw_line(Vector2(cx - 2, cy + 8), Vector2(cx + 7, cy - 2), Color(col.r, col.g, col.b, 0.6), 2.0)
			ci.draw_rect(Rect2(cx - 8, cy + 6, 4, 4), col)
		"area_barrage":
			for i in range(3):
				var ax := cx - 6 + i * 6
				var ay := cy - 8 + i * 3
				ci.draw_line(Vector2(ax, ay), Vector2(ax, ay + 7), col, 2.0)
				ci.draw_rect(Rect2(ax - 1, ay + 7, 3, 2), col)
			ci.draw_rect(Rect2(cx - 8, cy + 9, 17, 1), col)
		"area_heal":
			ci.draw_rect(Rect2(cx - 2, cy - 8, 4, 16), col)
			ci.draw_rect(Rect2(cx - 8, cy - 2, 16, 4), col)
			ci.draw_rect(Rect2(cx - 1, cy - 6, 2, 12), col.lightened(0.4))
		"shield":
			ci.draw_rect(Rect2(cx - 7, cy - 8, 15, 9), col)
			ci.draw_rect(Rect2(cx - 5, cy + 1, 11, 4), col)
			ci.draw_rect(Rect2(cx - 3, cy + 5, 7, 3), col)
			ci.draw_rect(Rect2(cx - 1, cy - 5, 3, 10), Color(0.05, 0.09, 0.16, 0.7))
		"self_buff":
			for i in range(3):
				var yy := cy + 6 - i * 6
				ci.draw_rect(Rect2(cx - 8, yy, 17, 3), col)
				ci.draw_rect(Rect2(cx - 5, yy - 3, 11, 3), Color(col.r, col.g, col.b, 0.7))
		"area_freeze":
			ci.draw_line(Vector2(cx, cy - 9), Vector2(cx, cy + 9), col, 2.0)
			ci.draw_line(Vector2(cx - 8, cy - 5), Vector2(cx + 8, cy + 5), col, 2.0)
			ci.draw_line(Vector2(cx - 8, cy + 5), Vector2(cx + 8, cy - 5), col, 2.0)
			ci.draw_rect(Rect2(cx - 2, cy - 2, 5, 5), col.lightened(0.4))
		_:
			UiKit.draw_pixel_diamond(ci, Vector2(cx, cy), col, 4)


func _draw_downed(ci: CanvasItem) -> void:
	ci.draw_rect(Rect2(0, 0, 640, 360), Color(0.02, 0.03, 0.07, 0.42))
	var timer: float = arena.downed_timer
	UiKit.draw_text_centered(ci, "DOWNED", 320, 128, 24, UiKit.COLOR_RED, true, true, 3, Color("2a1608"), Vector2(2, 2))
	UiKit.draw_text_centered(ci, "REVIVING IN %.1f S" % maxf(timer, 0.0), 320, 162, 8, UiKit.COLOR_CREAM, true, true)
	UiKit.draw_text_centered(ci, "YOU RETURN WITH %d%% HP AND FULL POTIONS" % int(roundf(arena.revive_hp_percent())), 320, 178, 8, UiKit.COLOR_MUTED, false, true)


func _draw_pause(ci: CanvasItem) -> void:
	ci.draw_rect(Rect2(0, 0, 640, 360), Color(0.027, 0.051, 0.094, 0.78))
	UiKit.draw_panel(ci, Rect2(170, 44, 300, 268), UiKit.COLOR_PANEL, UiKit.COLOR_PANEL_BORDER, true, true)
	UiKit.draw_text_centered(ci, "PAUSED", 320, 55, 24, UiKit.COLOR_GOLD, true, true, 3, Color("2a1608"), Vector2(2, 2))
	UiKit.draw_text_centered(ci, _pause_title(), 320, 89, 8, UiKit.COLOR_GOLD_LIGHT, false, true)
	ci.draw_rect(Rect2(268, 102, 104, 1), UiKit.COLOR_GOLD_DEEP)
	UiKit.draw_text_centered(ci, "UP/DOWN: NAVIGATE   ENTER: SELECT   ESC: RESUME", 320, 291, 8, UiKit.COLOR_MUTED, false, true)


# ---------------------------------------------------------------------------
# Optional tutorial drawing
# ---------------------------------------------------------------------------

## Greedy word wrap for the HUD pixel font.
func _wrap_lines(text: String, font_size: int, max_width: float) -> Array:
	var lines: Array = []
	var current := ""
	for word in text.split(" ", false):
		var candidate := word if current == "" else current + " " + word
		if current == "" or UiKit.text_size(candidate, font_size, false).x <= max_width:
			current = candidate
		else:
			lines.append(current)
			current = word
	if current != "":
		lines.append(current)
	return lines


## Tutorial guide card: step counter, step title, DONE mark and the step text
## with the current key bindings filled in. Drawn top-centre between the
## status panel (ends at x 232) and the top-right button column (x 552).
func _draw_tutorial_card(ci: CanvasItem) -> void:
	if arena == null or not arena.has_method("hud_tutorial_state"):
		return
	var st: Dictionary = arena.call("hud_tutorial_state")
	if not bool(st.get("active", false)) or str(st.get("end", "")) != "" or int(st.get("step", 0)) <= 0:
		return
	var done := bool(st.get("done", false))
	var rect := Rect2(238, 62, 300, 76)
	UiKit.draw_panel(ci, rect, Color(0.05, 0.086, 0.156, 0.92), UiKit.COLOR_GOLD if done else UiKit.COLOR_PANEL_BORDER, true, true)
	ci.draw_rect(Rect2(rect.position.x + 2, rect.position.y + 4, 3, rect.size.y - 8), UiKit.COLOR_GOLD if done else UiKit.COLOR_GOLD_DEEP)
	UiKit.draw_text(ci, "TUTORIAL %d/%d  -  %s" % [int(st.get("step", 0)), int(st.get("total", 0)), str(st.get("title", ""))], Vector2(rect.position.x + 12, rect.position.y + 8), 8, UiKit.COLOR_GOLD, true, true)
	if done:
		UiKit.draw_text_right(ci, "DONE", rect.end.x - 10, rect.position.y + 8, 8, UiKit.COLOR_GREEN, true, true)
	ci.draw_rect(Rect2(rect.position.x + 10, rect.position.y + 20, rect.size.x - 20, 1), UiKit.COLOR_GOLD_DEEP)
	var lines := _wrap_lines(str(st.get("text", "")), 8, rect.size.x - 26)
	for i in mini(lines.size(), 4):
		UiKit.draw_text(ci, str(lines[i]), Vector2(rect.position.x + 12, rect.position.y + 27 + i * 10), 8, UiKit.COLOR_GREEN if done else UiKit.COLOR_CREAM, false, false)


## Tutorial end panel: end title, short text and a hint line. The three
## action buttons are real buttons in _tut_end_root above this canvas.
func _draw_tutorial_end(ci: CanvasItem) -> void:
	var st := {}
	if arena != null and arena.has_method("hud_tutorial_state"):
		st = arena.call("hud_tutorial_state")
	ci.draw_rect(Rect2(0, 0, 640, 360), Color(0.027, 0.051, 0.094, 0.78))
	UiKit.draw_panel(ci, Rect2(140, 50, 360, 244), UiKit.COLOR_PANEL, UiKit.COLOR_PANEL_BORDER, true, true)
	UiKit.draw_text_centered(ci, str(st.get("endTitle", "TUTORIAL COMPLETE")), 320, 64, 24, UiKit.COLOR_GOLD, true, true, 3, Color("2a1608"), Vector2(2, 2))
	UiKit.draw_text_centered(ci, str(st.get("subtitle", "TRAINING GROUNDS")), 320, 98, 8, UiKit.COLOR_GOLD_LIGHT, false, true)
	ci.draw_rect(Rect2(268, 112, 104, 1), UiKit.COLOR_GOLD_DEEP)
	var lines := _wrap_lines(str(st.get("endText", "")), 8, 250.0)
	for i in mini(lines.size(), 3):
		UiKit.draw_text_centered(ci, str(lines[i]), 320, 124 + i * 10, 8, UiKit.COLOR_CREAM, false, false)
	UiKit.draw_text_centered(ci, "UP/DOWN: NAVIGATE   ENTER: SELECT", 320, 278, 8, UiKit.COLOR_MUTED, false, true)


func get_debug_state() -> Dictionary:
	var focus_owner := get_viewport().gui_get_focus_owner()
	var focused := ""
	if focus_owner is Button:
		focused = (focus_owner as Button).text
	var buttons := {}
	if _pause_root != null and _pause_root.visible:
		for pair in [["resume", _resume_button], ["settings", _pause_settings_button], ["feedback", _pause_feedback_button], ["reset", _reset_button], ["exit", _exit_button]]:
			var ctrl: Control = pair[1]
			if ctrl != null and ctrl.is_visible_in_tree():
				var r := ctrl.get_global_rect()
				buttons[pair[0]] = {"x": r.position.x, "y": r.position.y, "w": r.size.x, "h": r.size.y}
	if _menu_button != null and _menu_button.is_visible_in_tree():
		var mr := _menu_button.get_global_rect()
		buttons["menu"] = {"x": mr.position.x, "y": mr.position.y, "w": mr.size.x, "h": mr.size.y}
	for pair in [["mute_music", _mute_music_button], ["mute_sfx", _mute_sfx_button], ["settings_hud", _settings_hud_button]]:
		var mute_ctrl: Button = pair[1]
		if mute_ctrl != null and mute_ctrl.is_visible_in_tree():
			var r := mute_ctrl.get_global_rect()
			buttons[pair[0]] = {"x": r.position.x, "y": r.position.y, "w": r.size.x, "h": r.size.y, "text": mute_ctrl.text}
	for pair in [["tutorial_skip", _skip_button], ["tutorial_play", _tut_play_button], ["tutorial_replay", _tut_replay_button], ["tutorial_menu", _tut_menu_button]]:
		var tut_ctrl: Button = pair[1]
		if tut_ctrl != null and tut_ctrl.is_visible_in_tree():
			var r := tut_ctrl.get_global_rect()
			buttons[pair[0]] = {"x": r.position.x, "y": r.position.y, "w": r.size.x, "h": r.size.y, "text": tut_ctrl.text}
	var tutorial_state := {}
	if arena != null and arena.has_method("hud_tutorial_state"):
		tutorial_state = arena.call("hud_tutorial_state")
	var boss_state := {}
	var cine_state := {}
	if arena != null and arena.has_method("hud_boss_state"):
		boss_state = arena.call("hud_boss_state")
	if arena != null and arena.has_method("hud_cinematic_state"):
		cine_state = arena.call("hud_cinematic_state")
	return {
		"paused": _paused,
		"focused": focused,
		"mute": {"music": Settings.is_muted("music"), "sfx": Settings.is_muted("sfx")},
		"bossBar": boss_state,
		"cinematic": cine_state,
		"toast": toast_text if toast_t > 0.0 else "",
		"buttons": buttons,
		"hints": _hint1,
		"hints2": _hint2,
		"abilityArmed": arena != null and bool(arena.get("ability_armed")),
		"showsHp": true,
		"showsMana": true,
		"showsStamina": true,
		"showsAbilityIcons": true,
		"showsCooldowns": true,
		"showsPotionPlaceholder": true,
		"inventory": {"potions": int(arena.hero.potions) if arena != null and arena.get("hero") != null else 0, "maxPotions": int((arena.get("rules") as CombatRules).max_potions) if arena != null and arena.get("rules") != null else 3},
		"potionText": "x%d/%d" % [int(arena.hero.potions) if arena != null and arena.get("hero") != null else 0, int((arena.get("rules") as CombatRules).max_potions) if arena != null and arena.get("rules") != null else 3],
		"buffRows": (arena.hero.buffs_debug() if arena != null and arena.get("hero") != null else []),
		"objective": (arena.call("hud_objective_state") if arena != null and arena.has_method("hud_objective_state") else {}),
		"pauseLabels": {
			"resume": _resume_button.text if _resume_button != null else "",
			"settings": _pause_settings_button.text if _pause_settings_button != null else "",
			"feedback": _pause_feedback_button.text if _pause_feedback_button != null else "",
			"reset": _reset_button.text if _reset_button != null else "",
			"exit": _exit_button.text if _exit_button != null else "",
		},
		"teammates": _teammates_debug(),
		"tutorial": tutorial_state,
		"tutorialEndVisible": _tut_end_visible,
	}


## Phase 9: teammate health rows shown by the HUD. The solo mission has no
## teammates; the online mission draws its own party frames (see mp_mission).
func _teammates_debug() -> Array:
	if arena == null or not arena.has_method("hud_teammates"):
		return []
	var list: Variant = arena.call("hud_teammates")
	return list if list is Array else []
