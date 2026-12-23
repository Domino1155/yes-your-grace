extends "res://src/ui/screen_base.gd"

## Main menu "Yes, Your Grace!": animated storm-castle backdrop with the five
## heroes on the near bank, the pixel title logo and a plain left menu column
## (PLAY SOLO, TUTORIAL, COMBAT ARENA, MULTIPLAYER, SETTINGS, CREDITS,
## SEND FEEDBACK).
## TUTORIAL is optional: it opens the hero select in "tutorial" mode and can
## be skipped at any time inside the training run.

const BackdropScript := preload("res://src/ui/menu_castle_backdrop.gd")
const HeroSpriteScript := preload("res://src/core/hero_sprite.gd")
const UI_DIR := "res://assets/sprites/ui/"
const TITLE := "YES, YOUR GRACE!"
const HERO_SCALE := 2.0
const HERO_SHOWCASE_DELAY := 2.4
const HERO_SHOWCASE_STAGGER := 1.8

var _buttons := {}
var _account_button: Button = null
var _backdrop: Control = null
var _title_tex: Texture2D = null
var _heroes: Array = []
var _top_layer: Control = null
var _time := 0.0
var _focus_label := ""


func _ready() -> void:
	_backdrop = BackdropScript.new()
	_backdrop.name = "Backdrop"
	add_child(_backdrop)
	_backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_title_tex = MenuStyle.logo_texture()
	_spawn_heroes()

	_add_chrome(_draw_chrome)

	var play := MenuStyle.make_menu_button("PLAY SOLO", 16, true, 220)
	var tutorial := MenuStyle.make_menu_button("TUTORIAL", 16, true, 220)
	var arena := MenuStyle.make_menu_button("COMBAT ARENA", 16, true, 220)
	var multi := MenuStyle.make_menu_button("MULTIPLAYER", 16, true, 220)
	var settings := MenuStyle.make_menu_button("SETTINGS", 16, true, 220)
	var credits := MenuStyle.make_menu_button("CREDITS", 16, true, 220)
	# SEND FEEDBACK (2026-12-23): bug reports, ideas and other notes go to the
	# game server with the screen, browser and recent errors attached.
	var feedback := MenuStyle.make_menu_button("SEND FEEDBACK", 16, true, 220)
	var column := [play, tutorial, arena, multi, settings, credits, feedback]
	for i in range(column.size()):
		var button: Button = column[i]
		_place(button, 36, 146 + i * 27, 220, 24)
	_buttons = {"play_solo": play, "tutorial": tutorial, "combat_arena": arena, "multiplayer": multi, "settings": settings, "credits": credits, "feedback": feedback}
	for key in _buttons:
		var button: Button = _buttons[key]
		add_child(button)
		_wire_hover_focus(button)
	play.pressed.connect(func() -> void: go("character_select"))
	tutorial.pressed.connect(func() -> void: go("character_select", {"mode": "tutorial"}))
	arena.pressed.connect(func() -> void: go("character_select", {"mode": "arena"}))
	multi.pressed.connect(func() -> void: go("multiplayer"))
	settings.pressed.connect(func() -> void: go("settings", {"from": "main_menu"}))
	credits.pressed.connect(func() -> void: go("credits", {"from": "main_menu"}))
	feedback.pressed.connect(func() -> void: go("feedback", {"from": "main_menu"}))
	UiKit.link_vertical_focus([play, tutorial, arena, multi, settings, credits, feedback], true)
	# Account button (2026-12-23): top-right corner, outside the menu column.
	# Shows "SIGN IN" for a guest or "ACCOUNT: NAME" when signed in.
	_account_button = MenuStyle.make_menu_button(Account.menu_label(), 8, false, 140)
	add_child(_account_button)
	_wire_hover_focus(_account_button, "ui_confirm")
	_account_button.pressed.connect(func() -> void: go("account", {"from": "main_menu"}))
	Account.changed.connect(_refresh_account_button)
	_refresh_account_button()
	play.grab_focus()
	# Focus marker layer above the buttons (gold highlight, diamond, underline
	# and the animated title glint).
	_top_layer = _add_chrome(_draw_focus_layer)
	Audio.play_music("menu")
	Audio.stop_ambience()
	set_process(true)


## Keeps the account button text in step with the sign-in state. The button
## grows with the name and stays pinned to the top-right corner (16 px margin).
func _refresh_account_button() -> void:
	if _account_button != null and is_instance_valid(_account_button):
		_account_button.text = Account.menu_label()
		var width := maxf(140.0, _account_button.get_combined_minimum_size().x)
		_place(_account_button, 624.0 - width, 12, width, 22)


## Places the five real hero sprites on the foreground bank (anchors from
## menu_scene.json) and starts their staggered showcase loops.
func _spawn_heroes() -> void:
	var meta: Dictionary = {}
	if _backdrop != null and _backdrop.has_method("get_scene_meta"):
		meta = _backdrop.call("get_scene_meta")
	var lineup: Variant = meta.get("heroes", [])
	if not (lineup is Array):
		return
	var defs := {}
	for h in HeroData.load_heroes():
		if h is Dictionary:
			defs[str(h.get("id", ""))] = h
	var idx := 0
	for entry in lineup:
		if not (entry is Dictionary):
			continue
		var hid := str(entry.get("id", ""))
		var node: Node2D = HeroSpriteScript.new()
		node.name = "MenuHero_" + hid
		add_child(node)
		if not node.load_hero(hid, HERO_SCALE):
			node.queue_free()
			continue
		node.position = Vector2(float(entry.get("x", 0.0)), float(entry.get("y", 0.0)))
		node.set_facing(int(entry.get("facing", -1)))
		node.play("idle", true)
		_heroes.append({
			"id": hid,
			"sprite": node,
			"def": defs.get(hid, {"id": hid}),
			"at": HERO_SHOWCASE_DELAY + float(idx) * HERO_SHOWCASE_STAGGER,
			"showing": false,
		})
		idx += 1


func _process(delta: float) -> void:
	_time += delta
	for h in _heroes:
		if bool(h.get("showing", false)):
			continue
		if _time < float(h.get("at", 0.0)):
			continue
		var node: Variant = h.get("sprite", null)
		if node != null and is_instance_valid(node):
			var steps: Array = HeroSpriteScript.showcase_steps_for(h.get("def", {}), node)
			node.start_showcase(steps)
		h["showing"] = true
	var focus := get_viewport().gui_get_focus_owner()
	var label := ""
	if focus is Button and _buttons.values().has(focus):
		label = (focus as Button).text
	if label != _focus_label:
		_focus_label = label
	# The focus layer animates (pulsing marker, highlight fade, title glint),
	# so it redraws every frame.
	if _top_layer != null and is_instance_valid(_top_layer):
		_top_layer.queue_redraw()


func _draw_chrome(ci: CanvasItem) -> void:
	# Left shade, accent line, pixel title logo and pulsing subtitle (shared).
	MenuStyle.draw_logo_block(ci, _time)
	# Footer: version line bottom-left, control hint bottom-right (shared).
	MenuStyle.draw_footer(ci, MenuStyle.FOOTER_HINT_DEFAULT)


func _draw_focus_layer(ci: CanvasItem) -> void:
	# Title glint: a short gold spark that sweeps across the logo every 5 s.
	var sweep := fmod(_time, 5.0) / 1.1
	if sweep > 0.0 and sweep < 1.0 and _title_tex != null:
		var gx := roundf(22.0 + sweep * float(_title_tex.get_width()))
		var ga := sin(sweep * PI)
		ci.draw_rect(Rect2(gx, 24, 2, 96), Color(1.0, 0.93, 0.72, 0.16 * ga))
		ci.draw_rect(Rect2(gx - 1, 24, 4, 96), Color(1.0, 0.93, 0.72, 0.07 * ga))
		for k in 3:
			var sy := 30.0 + fmod(float(k) * 41.0 + _time * 23.0, 86.0)
			UiKit.draw_pixel_diamond(ci, Vector2(gx, sy), Color(1.0, 0.93, 0.72, 0.85 * ga), 1)
	# Animated menu-item highlight: soft gold band, sliding diamond and a
	# shimmering underline on the hovered / focused item (shared with every
	# other menu screen through MenuStyle).
	MenuStyle.draw_focus_for(ci, _buttons.values(), _time, 244.0)


func get_debug_state() -> Dictionary:
	var focus := get_viewport().gui_get_focus_owner()
	var focused := ""
	if focus is Button:
		focused = (focus as Button).text
	var hero_states: Array = []
	for h in _heroes:
		var node: Variant = h.get("sprite", null)
		if node != null and is_instance_valid(node):
			var st: Dictionary = node.get_state()
			hero_states.append({
				"id": h.get("id", ""),
				"loaded": bool(st.get("loaded", false)),
				"anim": st.get("anim", ""),
				"animation": st.get("animation", ""),
				"facing": st.get("facing", 1),
				"showcase": bool(st.get("showcase", false)),
				"showcaseTag": st.get("showcaseTag", ""),
				"x": node.position.x,
				"y": node.position.y,
			})
	var backdrop_state: Dictionary = {}
	if _backdrop != null and is_instance_valid(_backdrop) and _backdrop.has_method("get_debug_state"):
		backdrop_state = _backdrop.call("get_debug_state")
	return {
		"focused": focused,
		"buttons": _button_rects(_buttons),
		"accountButton": {
			"text": _account_button.text if _account_button != null and is_instance_valid(_account_button) else "",
			"rect": _rect_info(_account_button) if _account_button != null and is_instance_valid(_account_button) else {},
		},
		"account": Account.to_debug(),
		"title": TITLE,
		"animated": bool(backdrop_state.get("cloudsLoaded", false)) and int(backdrop_state.get("frame", -1)) >= 0,
		"backdrop": backdrop_state,
		"heroes": hero_states,
		"music": Audio.current_music(),
		"time": _time,
		"focusFx": {
			"highlight": focused != "",
			"pulse": 0.5 + 0.5 * sin(_time * 4.2),
			"glintSweep": fmod(_time, 5.0) / 1.1,
		},
		"footerHint": "UP/DOWN: NAVIGATE   ENTER: SELECT   F11: FULLSCREEN",
	}
