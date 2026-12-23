extends Control

## Animated hero card for the character-selection screen (68 x 92 logical px):
## parchment niche with the hero's sprite preview, carved dark-wood frame, hero
## name and ability name. States:
##   idle        - idle preview loop
##   highlighted - hover / keyboard preview: lifts 2 px, gold top pin, accent
##                 glow and the hero's showcase loop
##   selected    - thick gold frame, corner pins, check badge, SELECTED label,
##                 ready (victory) pose
##   locked      - picked by another slot (multiplayer, duplicates disabled):
##                 desaturated with a PICKED label

signal hovered(index: int)
signal exited(index: int)
signal chosen(index: int)

const HeroSpriteScript := preload("res://src/core/hero_sprite.gd")

const CARD_SIZE := Vector2(68, 96)
const NICHE := Rect2(5, 2, 58, 68)
const CLIP_FEET := Vector2(29, 67)

var index := 0
var hero: Dictionary = {}
var selected := false
var highlighted := false
var locked := false
var lock_text := "PICKED"

var _time := 0.0
var _redraw_accum := 0.0
var _lift := 0.0
var _clip: Control = null
var _sprite: Node2D = null
var _has_sprite := false
var _hero_id := ""
var _steps: Array = []


func setup(hero_data: Dictionary, card_index: int) -> void:
	hero = hero_data
	index = card_index
	custom_minimum_size = CARD_SIZE
	size = CARD_SIZE
	mouse_filter = Control.MOUSE_FILTER_STOP
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	focus_mode = Control.FOCUS_NONE
	tooltip_text = ""


func _ready() -> void:
	mouse_entered.connect(func() -> void: hovered.emit(index))
	mouse_exited.connect(func() -> void: exited.emit(index))
	_clip = Control.new()
	_clip.name = "Portrait"
	_clip.position = NICHE.position
	_clip.size = NICHE.size
	_clip.clip_contents = true
	_clip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_clip)
	_sprite = HeroSpriteScript.new()
	_sprite.name = "CardSprite"
	_clip.add_child(_sprite)
	_sprite.position = CLIP_FEET
	_hero_id = str(hero.get("id", ""))
	_has_sprite = _sprite.load_hero(_hero_id, 1.0)
	if _has_sprite:
		_steps = _sprite.showcase_steps_for(hero, _sprite)
		_sprite.play("idle", true)
	set_process(true)


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		chosen.emit(index)
		accept_event()


func set_states(is_selected: bool, is_highlighted: bool, is_locked: bool, p_lock_text: String = "PICKED") -> void:
	if selected == is_selected and highlighted == is_highlighted and locked == is_locked and lock_text == p_lock_text:
		return
	selected = is_selected
	highlighted = is_highlighted
	locked = is_locked
	lock_text = p_lock_text
	mouse_default_cursor_shape = Control.CURSOR_ARROW if locked else Control.CURSOR_POINTING_HAND
	_apply_pose()
	queue_redraw()


func _process(delta: float) -> void:
	_time += delta
	var want_lift := -2.0 if (highlighted or selected) and not locked else 0.0
	if not is_equal_approx(want_lift, _lift):
		_lift = want_lift
		if _clip != null:
			_clip.position = NICHE.position + Vector2(0, _lift)
	_redraw_accum += delta
	if _redraw_accum >= 1.0 / 30.0:
		_redraw_accum = 0.0
		queue_redraw()


func _apply_pose() -> void:
	if not _has_sprite or _sprite == null:
		return
	if locked:
		_sprite.sprite.modulate = Color(0.58, 0.62, 0.7, 0.85)
		if _sprite.showcase_active or _sprite.anim != "idle":
			_sprite.play("idle", true)
		return
	_sprite.sprite.modulate = Color(1, 1, 1, 1)
	if highlighted:
		if not _sprite.showcase_active:
			_sprite.start_showcase(_steps)
	elif selected:
		if _sprite.showcase_active or _sprite.anim != "victory":
			_sprite.play("victory", true)
	elif _sprite.showcase_active or _sprite.anim != "idle":
		_sprite.play("idle", true)


func _accent() -> Color:
	var raw := str(hero.get("accentColor", "#e2b85b"))
	if raw.is_empty():
		return Color("e2b85b")
	return Color(raw)


func _ability_label() -> String:
	var abilities: Array = hero.get("abilities", [])
	if abilities.size() >= 2 and abilities[1] is Dictionary:
		return str(abilities[1].get("name", "")).to_upper()
	if abilities.size() >= 1 and abilities[0] is Dictionary:
		return str(abilities[0].get("name", "")).to_upper()
	return ""


func _draw() -> void:
	if hero.is_empty():
		return
	var accent := _accent()
	var top := _lift
	var pulse := 0.5 + 0.5 * sin(_time * 2.6 + float(index) * 0.9)

	# Hard drop shadow, then carved dark-wood frame.
	draw_rect(Rect2(2, 2 + top, 68, 96), Color(0.01, 0.02, 0.04, 0.7))
	draw_rect(Rect2(0, top, 68, 96), UiKit.COLOR_WOOD_LIGHT)
	draw_rect(Rect2(0, top, 68, 1), Color("2a1a12"))
	draw_rect(Rect2(0, top + 95, 68, 1), Color("2a1a12"))
	draw_rect(Rect2(0, top, 1, 96), Color("2a1a12"))
	draw_rect(Rect2(67, top, 1, 96), Color("2a1a12"))
	draw_rect(Rect2(1, top + 1, 66, 1), UiKit.COLOR_WOOD_HI)
	draw_rect(Rect2(1, top + 1, 1, 94), UiKit.COLOR_WOOD_HI)
	draw_rect(Rect2(1, top + 94, 66, 1), UiKit.COLOR_WOOD)
	for px in [18, 34, 50]:
		draw_rect(Rect2(px, top + 1, 1, 2), UiKit.COLOR_WOOD)
	for corner in [Vector2(1, top + 1), Vector2(65, top + 1), Vector2(1, top + 93), Vector2(65, top + 93)]:
		draw_rect(Rect2(corner, Vector2(2, 2)), UiKit.COLOR_GOLD)

	# Parchment interior.
	draw_rect(Rect2(3, top + 3, 62, 90), UiKit.COLOR_PARCHMENT)
	draw_rect(Rect2(4, top + 4, 60, 1), UiKit.COLOR_PARCHMENT_LIGHT)
	draw_rect(Rect2(4, top + 91, 60, 1), UiKit.COLOR_PARCHMENT_DARK)
	draw_rect(Rect2(3, top + 4, 1, 88), UiKit.COLOR_PARCHMENT_DARK)
	draw_rect(Rect2(64, top + 4, 1, 88), Color("b39c74"))

	# Portrait niche background (the sprite sits above it in a clipped child).
	var niche := Rect2(NICHE.position.x, NICHE.position.y + top, NICHE.size.x, NICHE.size.y)
	draw_rect(Rect2(niche.position.x - 1, niche.position.y - 1, niche.size.x + 2, niche.size.y + 2), Color("2a1a12"))
	draw_rect(niche, Color("111c32"))
	draw_rect(Rect2(niche.position.x, niche.position.y, niche.size.x, 22), Color("17253f"))
	draw_rect(Rect2(niche.position.x, niche.position.y + 44, niche.size.x, 24), Color("0c1526"))
	var halo_base := 0.20 + (0.10 * pulse if selected else 0.0) + (0.08 * pulse if highlighted else 0.0)
	draw_circle(Vector2(34, niche.position.y + 36), 24.0, Color(accent, halo_base * 0.5))
	draw_circle(Vector2(34, niche.position.y + 36), 16.0, Color(accent, minf(halo_base * 0.85, 0.42)))
	draw_rect(Rect2(niche.position.x + 1, niche.position.y + 64, niche.size.x - 2, 3), Color("1b2a46"))
	draw_rect(Rect2(niche.position.x + 1, niche.position.y + 64, niche.size.x - 2, 1), accent.darkened(0.3))

	if not _has_sprite:
		HeroPuppet.draw(self, _hero_id, Vector2(34, niche.position.y + 66), 1, {"facing": 1, "pulse": pulse})

	if locked:
		# Desaturated, clearly marked as picked by another player.
		draw_rect(Rect2(3, top + 3, 62, 90), Color(0.32, 0.36, 0.44, 0.55))
		draw_rect(Rect2(niche.position.x, niche.position.y, niche.size.x, niche.size.y), Color(0.2, 0.24, 0.32, 0.35))

	# Name.
	UiKit.draw_text_centered(self, str(hero.get("name", "")).to_upper(), 34, top + 70, 8, UiKit.COLOR_INK if not locked else Color("3f3630"), true)

	# Bottom line: SELECTED / PICKED / ability name.
	if selected:
		UiKit.draw_text_centered(self, "SELECTED", 34, top + 80, 8, Color("7a4d12"), true)
	elif locked:
		UiKit.draw_text_centered(self, lock_text, 34, top + 80, 8, Color("7a1f2b"), true)
	else:
		UiKit.draw_text_centered(self, _ability_label(), 34, top + 80, 8, accent.darkened(0.45), true)

	# Highlight: gold pin on the top edge and accent corner ticks.
	if highlighted and not locked:
		UiKit.draw_pixel_diamond(self, Vector2(34, top), UiKit.COLOR_GOLD_LIGHT, 3)
		draw_rect(Rect2(1, top + 1, 66, 1), UiKit.COLOR_GOLD_LIGHT)
		draw_rect(Rect2(1, top + 1, 1, 94), UiKit.COLOR_GOLD)
		draw_rect(Rect2(66, top + 1, 1, 94), UiKit.COLOR_GOLD)
		draw_rect(Rect2(1, top + 94, 66, 1), UiKit.COLOR_GOLD)
		draw_rect(Rect2(1, top, 3, 2), accent)
		draw_rect(Rect2(64, top, 3, 2), accent)

	# Selected: thick gold frame, inner glow steps and a check badge.
	if selected:
		for i in range(4):
			var c := Color("fff6d8") if i < 2 else UiKit.COLOR_GOLD
			draw_rect(Rect2(i, top + i, 68 - i * 2, 1), c)
			draw_rect(Rect2(i, top + 96 - 1 - i, 68 - i * 2, 1), c)
			draw_rect(Rect2(i, top + i, 1, 96 - i * 2), c)
			draw_rect(Rect2(68 - 1 - i, top + i, 1, 96 - i * 2), c)
		# Corner pins on the gold frame.
		for corner in [Vector2(0, top), Vector2(65, top), Vector2(0, top + 93), Vector2(65, top + 93)]:
			draw_rect(Rect2(corner, Vector2(3, 3)), UiKit.COLOR_GOLD_LIGHT)
		# Check badge (top-right).
		draw_rect(Rect2(55, top + 0, 12, 12), Color("2a1608"))
		draw_rect(Rect2(56, top + 1, 10, 10), UiKit.COLOR_GOLD)
		draw_rect(Rect2(56, top + 1, 10, 1), UiKit.COLOR_GOLD_LIGHT)
		draw_rect(Rect2(58, top + 5, 2, 2), UiKit.COLOR_NAVY)
		draw_rect(Rect2(60, top + 7, 2, 2), UiKit.COLOR_NAVY)
		draw_rect(Rect2(62, top + 5, 2, 2), UiKit.COLOR_NAVY)
		draw_rect(Rect2(64, top + 3, 2, 2), UiKit.COLOR_NAVY)


func get_state() -> Dictionary:
	return {
		"index": index,
		"heroId": _hero_id,
		"selected": selected,
		"highlighted": highlighted,
		"locked": locked,
		"sprite": _sprite.get_state() if _has_sprite and _sprite != null else {"loaded": false},
	}
