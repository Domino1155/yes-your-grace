extends Control

## Prominent showcase stage for the character-selection screen: a torchlit
## stone niche with the previewed hero at 3x sprite scale, playing the hero's
## showcase loop (idle -> primary attack -> signature ability), plus the hero
## name, role and a state ribbon (PREVIEW / SELECTED).
## Drawn procedurally at 260 x 284 logical pixels.

signal chosen(index: int)

const HeroSpriteScript := preload("res://src/core/hero_sprite.gd")

const STAGE_SIZE := Vector2(260, 286)
const NICHE := Rect2(5, 4, 250, 228)
const FEET := Vector2(131, 232)
const NAME_RECT := Rect2(8, 237, 244, 34)
const STATE_RECT := Rect2(8, 273, 244, 12)
const SPRITE_SCALE := 3.0

var index := 0
var hero: Dictionary = {}
var state := "preview"

var _sprite: Node2D = null
var _has_sprite := false
var _hero_id := ""
var _time := 0.0
var _pulse_t := -1.0
var _pulse_color := Color("ffe6a8")
var _last_tag := ""


func _init() -> void:
	custom_minimum_size = STAGE_SIZE
	size = STAGE_SIZE
	mouse_filter = Control.MOUSE_FILTER_STOP
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	focus_mode = Control.FOCUS_NONE
	clip_contents = false


func _ready() -> void:
	set_process(true)


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		chosen.emit(index)
		accept_event()


func _accent() -> Color:
	var raw := str(hero.get("accentColor", "#e2b85b"))
	if raw.is_empty():
		return Color("e2b85b")
	return Color(raw)


## Shows a hero on the stage and starts its showcase loop. Re-showing the same
## hero keeps the loop running without a restart.
func show_hero(hero_data: Dictionary, card_index: int = -1) -> void:
	hero = hero_data
	if card_index >= 0:
		index = card_index
	var id := str(hero.get("id", ""))
	if id == _hero_id and _sprite != null and _has_sprite:
		return
	_hero_id = id
	if _sprite == null:
		_sprite = HeroSpriteScript.new()
		_sprite.name = "StageSprite"
		add_child(_sprite)
	_sprite.position = FEET
	_has_sprite = _sprite.load_hero(id, SPRITE_SCALE)
	_pulse_t = -1.0
	_last_tag = ""
	if _has_sprite:
		var steps: Array = _sprite.showcase_steps_for(hero, _sprite)
		_sprite.start_showcase(steps)
	queue_redraw()


func set_state(new_state: String) -> void:
	state = new_state
	queue_redraw()


func _process(delta: float) -> void:
	_time += delta
	if _pulse_t >= 0.0:
		_pulse_t += delta
		if _pulse_t > 0.6:
			_pulse_t = -1.0
	if _has_sprite and _sprite != null:
		var tag: String = str(_sprite.showcase_tag())
		if tag == "ability" and _last_tag != "ability":
			_pulse_t = 0.0
			_pulse_color = _accent()
		_last_tag = tag
	queue_redraw()


func _draw() -> void:
	if hero.is_empty():
		return
	var accent := _accent()
	_draw_frame()
	_draw_niche(accent)
	if not _has_sprite:
		HeroPuppet.draw(self, _hero_id, FEET, 3, {"facing": 1, "pulse": 0.5 + 0.5 * sin(_time * 3.0)})
	_draw_showcase_fx(accent)
	_draw_ribbons(accent)


func _draw_frame() -> void:
	# Hard drop shadow.
	draw_rect(Rect2(3, 3, STAGE_SIZE.x, STAGE_SIZE.y), Color(0.01, 0.02, 0.04, 0.7))
	# Carved dark-wood outer frame.
	draw_rect(Rect2(0, 0, 260, STAGE_SIZE.y), UiKit.COLOR_WOOD_LIGHT)
	draw_rect(Rect2(0, 0, 260, 1), Color("2a1a12"))
	draw_rect(Rect2(0, STAGE_SIZE.y - 1, 260, 1), Color("2a1a12"))
	draw_rect(Rect2(0, 0, 1, STAGE_SIZE.y), Color("2a1a12"))
	draw_rect(Rect2(259, 0, 1, STAGE_SIZE.y), Color("2a1a12"))
	draw_rect(Rect2(1, 1, 258, 1), UiKit.COLOR_WOOD_HI)
	draw_rect(Rect2(1, 1, 1, STAGE_SIZE.y - 2), UiKit.COLOR_WOOD_HI)
	draw_rect(Rect2(1, STAGE_SIZE.y - 3, 258, 1), UiKit.COLOR_WOOD)
	for px in [40, 80, 120, 160, 200, 240]:
		draw_rect(Rect2(px, 1, 1, 2), UiKit.COLOR_WOOD)
	# Corner studs.
	for corner in [Vector2(2, 2), Vector2(256, 2), Vector2(2, STAGE_SIZE.y - 4), Vector2(256, STAGE_SIZE.y - 4)]:
		draw_rect(Rect2(corner, Vector2(2, 2)), UiKit.COLOR_GOLD)
	# Inner bevel around the niche.
	draw_rect(Rect2(3, 2, 254, 238), Color("2a1a12"))
	draw_rect(Rect2(3, 2, 254, 1), Color("4a2f1e"))


func _draw_niche(accent: Color) -> void:
	var n := NICHE
	# Night-stone backdrop bands.
	draw_rect(n, Color("111c32"))
	draw_rect(Rect2(n.position.x, n.position.y, n.size.x, 58), Color("17253f"))
	draw_rect(Rect2(n.position.x, n.position.y + 58, n.size.x, 1), Color("1e3050"))
	draw_rect(Rect2(n.position.x, n.position.y + 150, n.size.x, 78), Color("0c1526"))
	# Stone block joints.
	for row in range(3):
		var y := n.position.y + 58.0 + float(row) * 40.0
		draw_rect(Rect2(n.position.x, y, n.size.x, 1), Color(0.04, 0.07, 0.13, 0.55))
		var off := 24.0 if row % 2 == 1 else 0.0
		var bx := n.position.x + off
		while bx < n.end.x:
			draw_rect(Rect2(bx, y + 1, 1, 39), Color(0.04, 0.07, 0.13, 0.4))
			bx += 48.0

	# Accent halo behind the hero.
	var pulse := 0.5 + 0.5 * sin(_time * 2.6)
	var halo := 0.16 + (0.08 * pulse if state == "selected" else 0.0)
	if _has_sprite and _sprite != null and str(_sprite.showcase_tag()) != "":
		halo += 0.05
	var center := Vector2(130, 150)
	draw_circle(center, 82.0, Color(accent, halo * 0.40))
	draw_circle(center, 60.0, Color(accent, halo * 0.55))
	draw_circle(center, 38.0, Color(accent, minf(halo * 0.85, 0.42)))
	# Accent rays rising from the pedestal.
	for i in range(5):
		var rx := 66.0 + float(i) * 32.0
		var h := 24.0 + 10.0 * sin(_time * 1.8 + float(i) * 1.3)
		draw_rect(Rect2(rx, NICHE.end.y - 3.0 - h, 2, h), Color(accent, 0.10 + 0.05 * pulse))
	# Floating dust motes.
	for i in range(10):
		var speed := 6.0 + float(i % 3) * 2.0
		var ph := fposmod(_time * speed + float(i) * 41.0, 190.0)
		var mx := 22.0 + fposmod(float(i) * 67.0 + sin(_time * 0.8 + float(i)) * 6.0, 218.0)
		var my := NICHE.end.y - 8.0 - ph
		var a := 0.55 * (1.0 - ph / 190.0)
		draw_rect(Rect2(roundf(mx), roundf(my), 2, 2), Color(accent, a))

	# Wall torches on both sides of the niche.
	_draw_torch(Vector2(15, 66))
	_draw_torch(Vector2(245, 66))

	# Floor line and pedestal steps.
	draw_rect(Rect2(NICHE.position.x, NICHE.end.y, NICHE.size.x, 5), Color("1d2f4f"))
	draw_rect(Rect2(NICHE.position.x, NICHE.end.y, NICHE.size.x, 1), accent.darkened(0.25))
	draw_rect(Rect2(NICHE.position.x, NICHE.end.y + 3, NICHE.size.x, 2), Color("0d1830"))
	# Niche inner shadow at the top edge.
	draw_rect(Rect2(n.position.x, n.position.y, n.size.x, 3), Color(0.02, 0.035, 0.07, 0.55))


func _draw_torch(at: Vector2) -> void:
	var flick := int(_time * 9.0 + at.x) % 3
	draw_circle(at + Vector2(0, -4), 18.0, Color(1.0, 0.62, 0.28, 0.10))
	draw_circle(at + Vector2(0, -5), 10.0, Color(1.0, 0.66, 0.3, 0.14))
	draw_rect(Rect2(at.x - 4, at.y - 2, 8, 8), Color("1a2438"))
	draw_rect(Rect2(at.x - 4, at.y - 2, 8, 1), Color("5a7096"))
	draw_rect(Rect2(at.x - 3, at.y - 10, 6, 9), Color("e2662a"))
	draw_rect(Rect2(at.x - 1, at.y - 13 - flick, 2, 6), Color("ff9b3d"))
	draw_rect(Rect2(at.x - 1, at.y - 8, 2, 4), Color("ffd27a"))


func _draw_showcase_fx(accent: Color) -> void:
	# Expanding accent ring when the showcase reaches the signature ability.
	if _pulse_t >= 0.0:
		var k := clampf(_pulse_t / 0.6, 0.0, 1.0)
		var col := _pulse_color
		draw_set_transform(Vector2(FEET.x, FEET.y - 1.0), 0.0, Vector2(1.0, 0.36))
		draw_arc(Vector2.ZERO, 26.0 + 60.0 * k, 0.0, TAU, 36, Color(col.r, col.g, col.b, (1.0 - k) * 0.85), 2.0)
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		for i in range(6):
			var a := float(i) * TAU / 6.0 + 0.4
			var d := 20.0 + 46.0 * k
			var px := roundf(FEET.x + cos(a) * d)
			var py := roundf(FEET.y - 12.0 + sin(a) * d * 0.55 - 18.0 * k)
			draw_rect(Rect2(px, py, 2, 2), Color(col.r, col.g, col.b, 1.0 - k))
	# Soft accent underline that breathes with the halo.
	var underline := 0.45 + 0.25 * sin(_time * 2.6)
	draw_rect(Rect2(NICHE.position.x + 20, NICHE.end.y + 1, NICHE.size.x - 40, 1), Color(accent, underline))


func _draw_ribbons(accent: Color) -> void:
	# Name plate.
	UiKit.draw_panel(self, NAME_RECT, Color(0.047, 0.078, 0.14, 0.96), Color("34496b"), false, true, true)
	UiKit.draw_text_centered(self, str(hero.get("name", "")).to_upper(), 130, NAME_RECT.position.y + 2, 16, UiKit.COLOR_GOLD_LIGHT, true, true, 2, Color("070d18"))
	UiKit.draw_text_centered(self, str(hero.get("role", "")).to_upper(), 130, NAME_RECT.position.y + 21, 8, UiKit.COLOR_CREAM, false, true)

	# State ribbon: gold "SELECTED" bar or a dark "PREVIEW" bar.
	var r := STATE_RECT
	if state == "selected":
		draw_rect(Rect2(r.position.x - 1, r.position.y - 1, r.size.x + 2, r.size.y + 2), Color("fff6d8"))
		draw_rect(r, UiKit.COLOR_GOLD)
		draw_rect(Rect2(r.position.x, r.position.y, r.size.x, 1), UiKit.COLOR_GOLD_LIGHT)
		draw_rect(Rect2(r.position.x, r.end.y - 1, r.size.x, 1), UiKit.COLOR_GOLD_DEEP)
		# Pixel check mark on the left.
		var cx := int(r.position.x) + 8
		var cy := int(r.position.y) + 4
		draw_rect(Rect2(cx, cy + 2, 2, 2), UiKit.COLOR_NAVY)
		draw_rect(Rect2(cx + 2, cy + 4, 2, 2), UiKit.COLOR_NAVY)
		draw_rect(Rect2(cx + 4, cy + 2, 2, 2), UiKit.COLOR_NAVY)
		draw_rect(Rect2(cx + 6, cy, 2, 2), UiKit.COLOR_NAVY)
		UiKit.draw_text_centered(self, "SELECTED - READY TO START", 132, r.position.y + 1, 8, UiKit.COLOR_NAVY, true, false)
	else:
		draw_rect(Rect2(r.position.x - 1, r.position.y - 1, r.size.x + 2, r.size.y + 2), accent.darkened(0.35))
		draw_rect(r, Color("0e1a2e"))
		UiKit.draw_pixel_diamond(self, Vector2(r.position.x + 8, r.position.y + 6), accent, 2)
		UiKit.draw_text_centered(self, "PREVIEW - CLICK TO SELECT", 132, r.position.y + 1, 8, accent.lightened(0.25), true, false)


func get_state() -> Dictionary:
	return {
		"index": index,
		"heroId": _hero_id,
		"state": state,
		"sprite": _sprite.get_state() if _has_sprite and _sprite != null else {"loaded": false},
	}
