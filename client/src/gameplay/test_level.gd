extends Node2D

## Phase 1 test level ("Training Grounds"). Builds the whole placeholder level
## from data in this script: collision bodies, ground, floating platforms,
## one-way wooden decks, crates, a terrace, a fall pit, a ruined gatehouse,
## parallax backdrop, placeholder hero, camera rig and HUD.
## World: 1920 x 360 px, ground surface at y = 320.

signal navigate(screen_name: String, payload: Dictionary)

const BackdropScript := preload("res://src/gameplay/test_backdrop.gd")
const CameraRigScript := preload("res://src/gameplay/camera_rig.gd")
const HeroScript := preload("res://src/gameplay/placeholder_hero.gd")
const HudScript := preload("res://src/gameplay/test_hud.gd")

const WORLD_W := 1920.0
const WORLD_H := 360.0
const FLOOR_Y := 320.0
const PIT_LEFT := 760.0
const PIT_RIGHT := 832.0
const SPAWN := Vector2(80.0, 320.0)
const FALL_RESET_Y := 432.0

# Solid geometry: [x, y, w, h, kind]. Top of each box is its standable surface.
const SOLIDS := [
	# Ground, split by a 72 px fall pit (x = 760 .. 832).
	[0.0, 320.0, 760.0, 40.0, "ground"],
	[832.0, 320.0, 1088.0, 40.0, "ground"],
	# Level edge walls.
	[-16.0, 0.0, 16.0, 360.0, "edge"],
	[1920.0, 0.0, 16.0, 360.0, "edge"],
	# Section 1: crate + barrel obstacle before the first platform.
	[214.0, 290.0, 30.0, 30.0, "crate"],
	[246.0, 296.0, 20.0, 24.0, "barrel"],
	# Floating stone platforms (platform 1 has a 32 px crawl space below).
	[360.0, 276.0, 96.0, 12.0, "platform"],
	[490.0, 232.0, 90.0, 12.0, "platform"],
	# Raised stone terrace (top y = 280) with a broken column stub.
	[1110.0, 280.0, 190.0, 80.0, "terrace"],
	[1180.0, 248.0, 20.0, 32.0, "column"],
	# Section 3: stepped barricade blocks.
	[1430.0, 288.0, 28.0, 32.0, "crate"],
	[1470.0, 272.0, 36.0, 48.0, "crate"],
	# Crate near the end.
	[1580.0, 290.0, 30.0, 30.0, "crate"],
	# Ruined gatehouse wall at the end of the test level.
	[1810.0, 200.0, 90.0, 120.0, "gate"],
]

# One-way wooden decks: [x, y, w, h]. Jump up through, land on top, or press
# crouch + jump while standing on one to drop through.
const ONE_WAY := [
	[640.0, 272.0, 80.0, 6.0],
	[880.0, 272.0, 100.0, 6.0],
	[1010.0, 232.0, 84.0, 6.0],
]

const BRAZIERS := [Vector2(1132, 280), Vector2(536, 232), Vector2(1756, 320)]
const FLICKER := [0, 1, 0, -1, 0, 1, 0, 0, -1, 1, 0, 1, -1, 0, 1, 0]

var _payload: Dictionary = {}
var _hero_id := ""
var _hero_name := ""
var _hero: PlaceholderHero
var _camera: CameraRig
var _backdrop: Control
var _hud: CanvasLayer
var _paused := false
var _time := 0.0
var _frame := -1


func setup(payload: Dictionary) -> void:
	_payload = payload


func _ready() -> void:
	_hero_id = str(_payload.get("heroId", "archer"))
	_hero_name = str(_payload.get("heroName", "Knight"))
	_build_backdrop()
	_build_collisions()

	_hero = HeroScript.new()
	_hero.name = "PlaceholderHero"
	add_child(_hero)
	_hero.setup(_hero_id, _hero_name, SPAWN)
	_hero.level_bounds = Rect2(14.0, 0.0, WORLD_W - 28.0, WORLD_H)
	_hero.fall_reset_y = FALL_RESET_Y

	_camera = CameraRigScript.new()
	_camera.name = "CameraRig"
	add_child(_camera)
	_camera.configure(Rect2(0.0, 0.0, WORLD_W, WORLD_H), Settings.camera_zoom)
	_camera.set_targets([_hero], true)

	_hud = HudScript.new()
	_hud.name = "TestHud"
	add_child(_hud)
	_hud.bind(_hero, _camera, _hero_name)
	_hud.menu_pressed.connect(_open_pause)
	_hud.resume_requested.connect(_resume)
	_hud.respawn_requested.connect(_on_respawn_requested)
	_hud.exit_to_menu_requested.connect(_exit_to_menu)
	if not Settings.settings_changed.is_connected(_on_settings_changed):
		Settings.settings_changed.connect(_on_settings_changed)
	set_process(true)
	queue_redraw()


func _build_backdrop() -> void:
	var layer := CanvasLayer.new()
	layer.name = "BackdropLayer"
	layer.layer = -10
	add_child(layer)
	_backdrop = BackdropScript.new()
	_backdrop.name = "TestBackdrop"
	layer.add_child(_backdrop)
	_backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)


func _build_collisions() -> void:
	var solid_body := StaticBody2D.new()
	solid_body.name = "SolidWorld"
	solid_body.collision_layer = 1
	solid_body.collision_mask = 0
	add_child(solid_body)
	for s in SOLIDS:
		var box := RectangleShape2D.new()
		box.size = Vector2(s[2], s[3])
		var shape := CollisionShape2D.new()
		shape.shape = box
		shape.position = Vector2(s[0] + s[2] * 0.5, s[1] + s[3] * 0.5)
		solid_body.add_child(shape)

	var one_way_body := StaticBody2D.new()
	one_way_body.name = "OneWayPlatforms"
	one_way_body.collision_layer = 2
	one_way_body.collision_mask = 0
	one_way_body.set_meta("one_way", true)
	add_child(one_way_body)
	for d in ONE_WAY:
		var deck := RectangleShape2D.new()
		deck.size = Vector2(d[2], d[3])
		var shape := CollisionShape2D.new()
		shape.shape = deck
		shape.position = Vector2(d[0] + d[2] * 0.5, d[1] + d[3] * 0.5)
		shape.one_way_collision = true
		shape.one_way_collision_margin = 4.0
		one_way_body.add_child(shape)


func _process(delta: float) -> void:
	_time += delta
	if _backdrop != null and is_instance_valid(_backdrop) and _camera != null and is_instance_valid(_camera):
		_backdrop.set_camera_x(_camera.get_screen_center_position().x)
	var f := int(_time * 8.0)
	if f != _frame:
		_frame = f
		queue_redraw()


func _on_settings_changed() -> void:
	if _camera != null and is_instance_valid(_camera):
		_camera.set_zoom_level(Settings.camera_zoom)


# ---------------------------------------------------------------------------
# Pause / navigation
# ---------------------------------------------------------------------------

func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("pause") or (_paused and event.is_action_pressed("ui_cancel")):
		if _paused:
			_resume()
		else:
			_open_pause()
		get_viewport().set_input_as_handled()


func _open_pause() -> void:
	if _paused:
		return
	_paused = true
	_hero.set_active(false)
	if _hud != null:
		_hud.show_pause(true)


func _resume() -> void:
	if not _paused:
		return
	_paused = false
	if _hud != null:
		_hud.show_pause(false)
	_hero.set_active(true)


func _on_respawn_requested() -> void:
	_hero.respawn()
	_resume()


func _exit_to_menu() -> void:
	navigate.emit("main_menu", {})


# ---------------------------------------------------------------------------
# World drawing (placeholder pixel art drawn in world coordinates)
# ---------------------------------------------------------------------------

func _h(a: int, b: int) -> int:
	return (a * 73856093 ^ b * 19349663) & 0x7fffffff


func _draw() -> void:
	var frame := maxi(_frame, 0)
	# Ground segments.
	_draw_ground(0.0, PIT_LEFT)
	_draw_ground(PIT_RIGHT, WORLD_W - PIT_RIGHT)
	# Fall pit edge markers.
	_draw_hazard_edge(PIT_LEFT - 8.0, PIT_LEFT, true)
	_draw_hazard_edge(PIT_RIGHT, PIT_RIGHT + 8.0, false)

	for s in SOLIDS:
		var rect := Rect2(s[0], s[1], s[2], s[3])
		match str(s[4]):
			"terrace":
				_draw_terrace(rect)
			"platform":
				_draw_stone_platform(rect)
			"column":
				_draw_column(rect)
			"gate":
				_draw_gate(rect)
			"crate":
				_draw_crate(rect)
			"barrel":
				_draw_barrel(rect)
			_:
				pass
	for d in ONE_WAY:
		_draw_wood_deck(Rect2(d[0], d[1], d[2], d[3]))
	_draw_signs()
	_draw_braziers(frame)


func _draw_ground(x: float, w: float) -> void:
	var top := FLOOR_Y
	draw_rect(Rect2(x, top, w, WORLD_H - top), Color("1a2a44"))
	draw_rect(Rect2(x, top, w, 1), Color("8aa2c0"))
	draw_rect(Rect2(x, top + 1, w, 3), Color("4a6590"))
	draw_rect(Rect2(x, top + 4, w, 3), Color("2f4669"))
	# Brick rows.
	var rows := int(ceil((WORLD_H - top - 7.0) / 9.0))
	for row in rows:
		var y := top + 7.0 + row * 9.0
		draw_rect(Rect2(x, y, w, 1), Color("0d1a2e"))
		var offset := 16.0 if row % 2 == 1 else 0.0
		var seam_x := x + fposmod(offset - x, 32.0)
		while seam_x < x + w:
			draw_rect(Rect2(seam_x, y + 1, 1, 8), Color("0d1a2e"))
			if _h(int(seam_x / 32.0), row + 7) % 4 == 0:
				draw_rect(Rect2(seam_x + 2, y + 1, 30, 8), Color("1f3150"))
			seam_x += 32.0
	# Moss and grass tufts along the surface.
	var gx := x + 10.0
	var i := 0
	while gx < x + w - 8.0:
		var hsh := _h(i + 3, int(x / 40.0) + 11)
		if hsh % 3 == 0:
			draw_rect(Rect2(gx, top - 2, 2, 2), Color("3f7a4a"))
			draw_rect(Rect2(gx + 3, top - 3, 2, 3), Color("5c9a52"))
			draw_rect(Rect2(gx + 6, top - 1, 2, 1), Color("3f7a4a"))
		elif hsh % 7 == 0:
			draw_rect(Rect2(gx, top - 1, 4, 1), Color("3f7a4a"))
		gx += 23.0
		i += 1


func _draw_hazard_edge(x0: float, x1: float, left_side: bool) -> void:
	# Gold / dark warning chevrons on the pit edge.
	for i in 4:
		var px := x0 + i * 2.0
		draw_rect(Rect2(px, FLOOR_Y - 1, 2, 2), UiKit.COLOR_GOLD if i % 2 == 0 else Color("2a1a12"))
	draw_rect(Rect2(x0, FLOOR_Y, x1 - x0, 3), Color("6b5a2a"))
	if left_side:
		draw_rect(Rect2(x1 - 2, FLOOR_Y + 3, 2, 37), Color("0b1526"))
	else:
		draw_rect(Rect2(x0, FLOOR_Y + 3, 2, 37), Color("0b1526"))


func _draw_stone_platform(r: Rect2) -> void:
	draw_rect(r, Color("35496c"))
	draw_rect(Rect2(r.position.x, r.position.y, r.size.x, 1), Color("a9bdd6"))
	draw_rect(Rect2(r.position.x, r.position.y + 1, r.size.x, 2), Color("7b93b2"))
	draw_rect(Rect2(r.position.x, r.position.y + r.size.y - 2, r.size.x, 2), Color("16243d"))
	draw_rect(Rect2(r.position.x, r.position.y, 1, r.size.y), Color("16243d"))
	draw_rect(Rect2(r.position.x + r.size.x - 1, r.position.y, 1, r.size.y), Color("16243d"))
	var sx := r.position.x + 16.0
	while sx < r.end.x - 4.0:
		draw_rect(Rect2(sx, r.position.y + 4, 1, r.size.y - 6), Color("223453"))
		sx += 16.0
	# Hanging moss under the slab.
	for i in int(r.size.x / 18.0):
		if _h(i + 9, int(r.position.x)) % 3 == 0:
			var mx := r.position.x + 8.0 + i * 18.0
			draw_rect(Rect2(mx, r.end.y, 2, 4), Color("2f6b44"))
			draw_rect(Rect2(mx + 3, r.end.y, 2, 2), Color("3f7a4a"))


func _draw_wood_deck(r: Rect2) -> void:
	draw_rect(r, Color("6c4630"))
	draw_rect(Rect2(r.position.x, r.position.y, r.size.x, 1), Color("d09a62"))
	draw_rect(Rect2(r.position.x, r.position.y + 1, r.size.x, 1), Color("b9844f"))
	draw_rect(Rect2(r.position.x, r.end.y - 1, r.size.x, 1), Color("2a1a12"))
	var px := r.position.x + 8.0
	var i := 0
	while px < r.end.x - 2.0:
		draw_rect(Rect2(px, r.position.y + 1, 1, r.size.y - 2), Color("3b271d"))
		if i % 2 == 0:
			draw_rect(Rect2(px + 3, r.position.y + 2, 2, 2), Color("c29a58"))
		px += 9.0
		i += 1
	# Support brackets under the ends.
	draw_rect(Rect2(r.position.x + 6, r.end.y, 4, 5), Color("3b271d"))
	draw_rect(Rect2(r.end.x - 10, r.end.y, 4, 5), Color("3b271d"))
	draw_rect(Rect2(r.position.x + 4, r.end.y, 8, 2), Color("4a3222"))
	draw_rect(Rect2(r.end.x - 12, r.end.y, 8, 2), Color("4a3222"))


func _draw_crate(r: Rect2) -> void:
	draw_rect(Rect2(r.position.x - 1, r.position.y - 1, r.size.x + 2, r.size.y + 2), Color("2a1a12"))
	draw_rect(r, Color("6c4630"))
	draw_rect(Rect2(r.position.x, r.position.y, r.size.x, 2), Color("9c6c46"))
	draw_rect(Rect2(r.position.x, r.position.y, 2, r.size.y), Color("8a5f3f"))
	draw_rect(Rect2(r.position.x, r.end.y - 2, r.size.x, 2), Color("3b271d"))
	draw_rect(Rect2(r.end.x - 2, r.position.y, 2, r.size.y), Color("4a3222"))
	# Cross braces.
	draw_line(Vector2(r.position.x + 4, r.position.y + 4), Vector2(r.end.x - 4, r.end.y - 4), Color("4a3222"), 2.0)
	draw_line(Vector2(r.end.x - 4, r.position.y + 4), Vector2(r.position.x + 4, r.end.y - 4), Color("4a3222"), 2.0)
	# Corner studs.
	for corner in [Vector2(r.position.x + 3, r.position.y + 3), Vector2(r.end.x - 6, r.position.y + 3), Vector2(r.position.x + 3, r.end.y - 6), Vector2(r.end.x - 6, r.end.y - 6)]:
		draw_rect(Rect2(corner, Vector2(3, 3)), Color("c29a58"))


func _draw_barrel(r: Rect2) -> void:
	draw_rect(Rect2(r.position.x - 1, r.position.y - 1, r.size.x + 2, r.size.y + 2), Color("2a1a12"))
	draw_rect(r, Color("6c4630"))
	draw_rect(Rect2(r.position.x + 2, r.position.y, 2, r.size.y), Color("8a5f3f"))
	draw_rect(Rect2(r.position.x + r.size.x * 0.5 - 1, r.position.y, 2, r.size.y), Color("4a3222"))
	draw_rect(Rect2(r.position.x, r.position.y + 4, r.size.x, 2), Color("8f9bb0"))
	draw_rect(Rect2(r.position.x, r.position.y + 4, r.size.x, 1), Color("c6d0de"))
	draw_rect(Rect2(r.position.x, r.end.y - 6, r.size.x, 2), Color("8f9bb0"))
	draw_rect(Rect2(r.position.x, r.end.y - 6, r.size.x, 1), Color("c6d0de"))
	draw_rect(Rect2(r.position.x + 2, r.position.y, r.size.x - 4, 2), Color("9c6c46"))


func _draw_terrace(r: Rect2) -> void:
	draw_rect(r, Color("22344f"))
	draw_rect(Rect2(r.position.x, r.position.y, r.size.x, 1), Color("8aa2c0"))
	draw_rect(Rect2(r.position.x, r.position.y + 1, r.size.x, 3), Color("4a6590"))
	draw_rect(Rect2(r.position.x, r.position.y + 4, r.size.x, 2), Color("2f4669"))
	draw_rect(Rect2(r.position.x, r.position.y, 1, r.size.y), Color("0d1a2e"))
	draw_rect(Rect2(r.end.x - 1, r.position.y, 1, r.size.y), Color("0d1a2e"))
	var row := 0
	var y := r.position.y + 7.0
	while y < r.end.y:
		draw_rect(Rect2(r.position.x + 1, y, r.size.x - 2, 1), Color("12203a"))
		var offset := 16.0 if row % 2 == 1 else 0.0
		var sx := r.position.x + 1.0 + fposmod(offset, 32.0)
		while sx < r.end.x - 1.0:
			draw_rect(Rect2(sx, y + 1, 1, 8), Color("12203a"))
			sx += 32.0
		y += 9.0
		row += 1
		# Carved band at mid height.
	draw_rect(Rect2(r.position.x + 4, r.position.y + 24, r.size.x - 8, 2), Color("31486b"))
	for i in 5:
		draw_rect(Rect2(r.position.x + 12 + i * 38, r.position.y + 22, 4, 6), Color("3f5a80"))


func _draw_column(r: Rect2) -> void:
	draw_rect(Rect2(r.position.x - 1, r.position.y - 1, r.size.x + 2, r.size.y + 1), Color("0d1a2e"))
	draw_rect(r, Color("3a4d6b"))
	draw_rect(Rect2(r.position.x, r.position.y, r.size.x, 3), Color("8aa2c0"))
	draw_rect(Rect2(r.position.x + 2, r.position.y + 3, 3, r.size.y - 3), Color("556d92"))
	draw_rect(Rect2(r.position.x + 6, r.position.y + 6, r.size.x - 9, 2), Color("1c2c47"))
	draw_rect(Rect2(r.position.x + 9, r.position.y + 8, 2, 8), Color("1c2c47"))
	# Chipped corner.
	draw_rect(Rect2(r.end.x - 5, r.position.y, 5, 4), Color("22344f"))


func _draw_gate(r: Rect2) -> void:
	var x := r.position.x
	var y := r.position.y
	var w := r.size.x
	var h := r.size.y
	# Battlements above the wall.
	for i in 4:
		var mx := x + 4.0 + i * 22.0
		draw_rect(Rect2(mx, y - 8, 14, 9), Color("2a3b59"))
		draw_rect(Rect2(mx, y - 8, 14, 1), Color("7b93b2"))
		draw_rect(Rect2(mx, y - 8, 1, 8), Color("16243d"))
	# Wall body.
	draw_rect(r, Color("2a3b59"))
	draw_rect(Rect2(x, y, 1, h), Color("16243d"))
	draw_rect(Rect2(x + w - 1, y, 1, h), Color("16243d"))
	draw_rect(Rect2(x, y, w, 2), Color("7b93b2"))
	var row := 0
	var by := y + 3.0
	while by < y + h:
		draw_rect(Rect2(x + 1, by, w - 2, 1), Color("14213a"))
		var offset := 12.0 if row % 2 == 1 else 0.0
		var sx := x + 1.0 + offset
		while sx < x + w - 1.0:
			draw_rect(Rect2(sx, by + 1, 1, 7), Color("14213a"))
			if _h(int(sx), row + 3) % 5 == 0:
				draw_rect(Rect2(sx + 1, by + 1, 11, 7), Color("32466a"))
			sx += 24.0
		by += 8.0
		row += 1
	# Arched doorway.
	var cx := x + w * 0.5
	draw_rect(Rect2(cx - 22, y + 46, 44, h - 46), Color("4a6086"))
	draw_rect(Rect2(cx - 18, y + 50, 36, h - 50), Color("0b1526"))
	draw_rect(Rect2(cx - 14, y + 46, 28, 6), Color("4a6086"))
	draw_rect(Rect2(cx - 18, y + 50, 36, 4), Color("16243d"))
	# Crimson banner on the left.
	draw_rect(Rect2(x + 6, y + 30, 22, 3), Color("4a3222"))
	draw_rect(Rect2(x + 8, y + 33, 18, 34), Color("7c1f2b"))
	draw_rect(Rect2(x + 8, y + 33, 3, 34), Color("581520"))
	draw_rect(Rect2(x + 15, y + 33, 4, 34), Color("a12a38"))
	draw_rect(Rect2(x + 8, y + 62, 18, 2), UiKit.COLOR_GOLD)
	draw_rect(Rect2(x + 15, y + 46, 4, 8), UiKit.COLOR_GOLD)
	# Moss on the lower edge.
	for i in 6:
		if i % 2 == 0:
			draw_rect(Rect2(x + 6 + i * 13, y + h - 5, 6, 5), Color("1d4436"))
			draw_rect(Rect2(x + 8 + i * 13, y + h - 8, 2, 4), Color("2f6b44"))
	# End-of-level label above the battlements.
	UiKit.draw_panel(self, Rect2(cx - 42, y - 30, 84, 17), UiKit.COLOR_PANEL, UiKit.COLOR_PANEL_BORDER, true, false)
	UiKit.draw_text_centered(self, "END OF TEST", cx, y - 26, 8, UiKit.COLOR_GOLD, true)


func _draw_signs() -> void:
	_draw_sign(Vector2(45, 320), ["TEST", "LEVEL"])
	_draw_sign(Vector2(1358, 320), ["THIS WAY"])
	_draw_sign(Vector2(868, 320), ["WOOD: JUMP", "CROUCH: DROP"])


func _draw_sign(base: Vector2, lines: Array) -> void:
	var line_count := lines.size()
	var board_h := 7.0 + line_count * 10.0
	var max_chars := 0
	for line in lines:
		max_chars = maxi(max_chars, str(line).length())
	var board_w := maxf(40.0, max_chars * 6.0 + 12.0)
	var board := Rect2(base.x - board_w * 0.5, base.y - 48.0 - (line_count - 1) * 8.0, board_w, board_h)
	# Post.
	draw_rect(Rect2(base.x - 2, board.end.y, 4, base.y - board.end.y), Color("4a3222"))
	draw_rect(Rect2(base.x - 2, board.end.y, 1, base.y - board.end.y), Color("6c4630"))
	# Board.
	draw_rect(Rect2(board.position.x - 1, board.position.y - 1, board.size.x + 2, board.size.y + 2), Color("2a1a12"))
	draw_rect(board, Color("c9955c"))
	draw_rect(Rect2(board.position.x, board.position.y, board.size.x, 1), Color("e8bd8a"))
	draw_rect(Rect2(board.position.x, board.position.y, 1, board.size.y), Color("b9844f"))
	draw_rect(Rect2(board.position.x, board.end.y - 1, board.size.x, 1), Color("8a5f3f"))
	for i in line_count:
		UiKit.draw_text_centered(self, str(lines[i]), base.x, board.position.y + 3.0 + i * 10.0, 8, UiKit.COLOR_INK)


func _draw_braziers(frame: int) -> void:
	var f: int = FLICKER[frame % FLICKER.size()]
	for pos in BRAZIERS:
		var x: float = pos.x
		var y: float = pos.y
		draw_circle(Vector2(x, y - 20), 20.0, Color(1.0, 0.55, 0.2, 0.06))
		draw_rect(Rect2(x - 8, y - 10, 16, 3), Color("1a2438"))
		draw_rect(Rect2(x - 8, y - 10, 16, 1), Color("5a7096"))
		draw_rect(Rect2(x - 5, y - 13, 10, 3), Color("131d30"))
		draw_rect(Rect2(x - 2, y - 7, 4, 7), Color("3b271d"))
		draw_rect(Rect2(x - 2, y - 7, 1, 7), Color("6c4630"))
		# Flame.
		draw_rect(Rect2(x - 4, y - 25, 8, 12), Color("e2662a"))
		draw_rect(Rect2(x - 2, y - 29 + f, 4, 6), Color("e2662a"))
		draw_rect(Rect2(x - 3, y - 23, 6, 8), Color("ff9b3d"))
		draw_rect(Rect2(x - 1, y - 27 + f, 2, 5), Color("ff9b3d"))
		draw_rect(Rect2(x - 1, y - 19, 2, 4), Color("ffd27a"))
		draw_rect(Rect2(x - 1, y - 24 + f, 2, 3), Color("ffd27a"))
		# Ember.
		var ep := (frame * 2 + int(x)) % 24
		draw_rect(Rect2(x + 5 - ep * 0.2, y - 26 - ep, 2, 2), Color(1.0, 0.72, 0.35, 1.0 - ep / 28.0))


# ---------------------------------------------------------------------------
# Debug state (browser tests)
# ---------------------------------------------------------------------------

func get_debug_state() -> Dictionary:
	var hero_state := {}
	var camera_state := {}
	var hud_state := {}
	if _hero != null and is_instance_valid(_hero):
		hero_state = _hero.debug_state()
	if _camera != null and is_instance_valid(_camera):
		camera_state = _camera.debug_state()
	if _hud != null and is_instance_valid(_hud):
		hud_state = _hud.debug_state()
	var labels := {}
	for action_id in ["move_left", "move_right", "jump", "crouch", "aim_up", "primary_attack", "use_ability", "use_potion", "revive", "interact", "pause"]:
		labels[action_id] = Settings.binding_label(action_id)
	var solids: Array = []
	for s in SOLIDS:
		solids.append({"x": s[0], "y": s[1], "w": s[2], "h": s[3], "kind": s[4]})
	var one_way: Array = []
	for d in ONE_WAY:
		one_way.append({"x": d[0], "y": d[1], "w": d[2], "h": d[3]})
	var pressed_actions: Array = []
	for action_id in labels:
		if Input.is_action_pressed(action_id):
			pressed_actions.append(action_id)
	var focus_owner := get_viewport().gui_get_focus_owner()
	var focused := ""
	if focus_owner is Button:
		focused = (focus_owner as Button).text
	elif focus_owner != null:
		focused = str(focus_owner.name) if not focus_owner.name.is_empty() else focus_owner.get_class()
	return {
		"pressedActions": pressed_actions,
		"focused": focused,
		"focusClass": focus_owner.get_class() if focus_owner != null else "",
		"hero": hero_state,
		"camera": camera_state,
		"hud": hud_state,
		"paused": _paused,
		"placeholderArt": true,
		"selectedHeroId": _hero_id,
		"selectedHeroName": _hero_name,
		"cameraZoomSetting": Settings.camera_zoom,
		"level": {
			"width": WORLD_W, "height": WORLD_H, "floorY": FLOOR_Y,
			"spawn": {"x": SPAWN.x, "y": SPAWN.y},
			"pit": {"left": PIT_LEFT, "right": PIT_RIGHT},
			"fallResetY": FALL_RESET_Y,
		},
		"solids": solids,
		"oneWay": one_way,
		"bindings": labels,
	}
