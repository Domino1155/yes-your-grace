extends Control

## Procedural placeholder pixel-art backdrop: a torchlit stone hall with a
## tall arched night window, crimson banners, pilasters, a tiled floor and the
## hero line-up in the midground. Used behind the main menu and sub-screens.
## Drawn at 640 x 360 logical pixels with hard 1 px shapes (no final art).

const W := 640.0
const H := 360.0
const FLOOR_Y := 306.0

const COL_MORTAR := Color("070d18")
const COL_WALL_A := Color("0f1b30")
const COL_WALL_B := Color("0d182a")
const COL_WALL_C := Color("122038")
const COL_WALL_D := Color("0b1526")
const COL_PILASTER := Color("18263f")
const COL_PILASTER_LIT := Color("2b3e60")
const COL_PILASTER_HI := Color("33496e")
const COL_WINDOW_FRAME := Color("223656")
const COL_WINDOW_LIT := Color("3c5986")
const COL_GLASS_TOP := Color("0a172e")
const COL_GLASS_BOTTOM := Color("12233f")
const COL_MULLION := Color("1d3152")
const COL_MULLION_HI := Color("34507a")
const COL_FLOOR_TOP := Color("40587e")
const COL_FLOOR_LIP := Color("26395a")
const COL_FLOOR := Color("17263f")
const COL_FLOOR_ALT := Color("1b2c48")
const COL_FLOOR_SEAM := Color("0a1322")
const COL_FLOOR_FRONT := Color("0f1b30")

const BANNER_RED := Color("7c1f2b")
const BANNER_LIGHT := Color("a12a38")
const BANNER_DARK := Color("581520")
const BANNER_TRIM := Color("e2b85b")
const BANNER_ROD := Color("4a3222")

const CROWN := [
	"G...G...G",
	"GG.GGG.GG",
	"GGGGGGGGG",
	"GGGGGGGGG",
	"..GGGGG..",
	"..G.G.G..",
]

const STARS := [
	[266, 142, 0], [284, 168, 1], [304, 138, 2], [336, 132, 3], [372, 170, 4],
	[270, 214, 5], [290, 248, 6], [312, 196, 7], [344, 218, 8], [368, 254, 9],
	[276, 276, 10], [378, 206, 11], [298, 222, 12], [352, 268, 13], [380, 236, 14],
]

var _time := 0.0
var _frame := -1


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)


func _ready() -> void:
	set_process(true)
	queue_redraw()


func _process(delta: float) -> void:
	_time += delta
	var f := int(_time * 8.0)
	if f != _frame:
		_frame = f
		queue_redraw()


func _draw() -> void:
	var frame := maxi(_frame, 0)
	_draw_wall()
	_draw_pilasters()
	_draw_window(frame)
	_draw_banners()
	_draw_torches(frame)
	_draw_floor()
	_draw_heroes(frame)
	_draw_vignette()


func _h(a: int, b: int) -> int:
	return (a * 73856093 ^ b * 19349663) & 0x7fffffff


func _draw_wall() -> void:
	draw_rect(Rect2(0, 0, W, FLOOR_Y), COL_MORTAR)
	# Stone bricks, 28 x 14 px with a 1 px mortar gap and staggered rows.
	var rows := int(ceil(FLOOR_Y / 14.0))
	for row in rows:
		var y := row * 14.0
		var offset := 14.0 if row % 2 == 1 else 0.0
		var col := 0
		var x := -offset
		while x < W:
			var hsh := _h(col + 17, row + 3)
			var brick := COL_WALL_A
			if row % 2 == 1:
				brick = COL_WALL_B
			match hsh % 7:
				0:
					brick = COL_WALL_C
				1:
					brick = COL_WALL_D
			# Rows near the floor are a little darker (cool shadow).
			if row >= 19:
				brick = brick.darkened(0.12)
			draw_rect(Rect2(x + 1, y + 1, 27, 13), brick)
			# Small worn highlight on some bricks.
			if hsh % 11 == 0:
				draw_rect(Rect2(x + 3, y + 2, 8, 1), brick.lightened(0.08))
			x += 28.0
			col += 1
	# Top shadow band.
	draw_rect(Rect2(0, 0, W, 10), Color(0.02, 0.035, 0.07, 0.55))
	draw_rect(Rect2(0, 0, W, 3), Color(0.02, 0.03, 0.06, 0.8))


func _draw_pilasters() -> void:
	for side in 2:
		var base_x := 0.0 if side == 0 else 614.0
		# Shaft.
		draw_rect(Rect2(base_x, 0, 26, FLOOR_Y), COL_PILASTER)
		# Lit edge toward the room.
		var lit_x := base_x + 22.0 if side == 0 else base_x
		draw_rect(Rect2(lit_x, 0, 2, FLOOR_Y), COL_PILASTER_LIT)
		var hi_x := base_x + 24.0 if side == 0 else base_x
		draw_rect(Rect2(hi_x, 0, 1, FLOOR_Y), COL_PILASTER_HI)
		# Block seams.
		var seam_color := Color("0a1322")
		for y in range(28, int(FLOOR_Y), 34):
			draw_rect(Rect2(base_x + 2, y, 22, 1), seam_color)
			if (y / 34) % 2 == 0:
				draw_rect(Rect2(base_x + 11, y, 2, 1), seam_color)
		# Capital and base blocks.
		draw_rect(Rect2(base_x, 40, 26, 12), Color("1e2f4c"))
		draw_rect(Rect2(base_x, 40, 26, 1), COL_PILASTER_HI)
		draw_rect(Rect2(base_x, 52, 26, 2), Color("0a1322"))
		draw_rect(Rect2(base_x, 286, 26, 20), Color("1e2f4c"))
		draw_rect(Rect2(base_x, 286, 26, 1), COL_PILASTER_HI)
		draw_rect(Rect2(base_x, 304, 26, 2), Color("0a1322"))


func _draw_window(frame: int) -> void:
	var glass := COL_GLASS_TOP.lerp(COL_GLASS_BOTTOM, 0.35)
	# Stepped pointed arch: [top, bottom, left, width].
	var steps := [
		[76, 86, 296, 48], [86, 94, 284, 72], [94, 102, 272, 96],
		[102, 110, 260, 120], [110, 118, 252, 136], [118, 300, 244, 152],
	]
	# Frame (4 px wider on each side).
	for s in steps:
		draw_rect(Rect2(s[2] - 5, s[0] - 5 if s[0] != 76 else 70, s[3] + 10, s[1] - s[0] + (5 if s[1] < 300 else 0)), COL_WINDOW_FRAME)
	# Frame top highlight on the arch.
	draw_rect(Rect2(300, 70, 40, 2), COL_WINDOW_LIT)
	draw_rect(Rect2(288, 80, 8, 2), COL_WINDOW_LIT)
	draw_rect(Rect2(344, 80, 8, 2), COL_WINDOW_LIT)
	draw_rect(Rect2(276, 88, 8, 2), COL_WINDOW_LIT)
	draw_rect(Rect2(356, 88, 8, 2), COL_WINDOW_LIT)
	# Glass panes.
	for s in steps:
		draw_rect(Rect2(s[2], s[0], s[3], s[1] - s[0]), glass)
	# Night sky gradient bands inside the glass.
	draw_rect(Rect2(252, 232, 136, 68), glass.darkened(0.18))
	draw_rect(Rect2(252, 268, 136, 32), glass.darkened(0.32))
	# Moon (crescent made from two circles) and stars.
	draw_circle(Vector2(366, 152), 9.0, Color("e9d9a4"))
	draw_circle(Vector2(370, 150), 8.0, glass)
	for star in STARS:
		var twinkle := (int(star[2]) + frame / 3) % 6
		if twinkle == 0:
			continue
		var col := Color("fff4c2") if twinkle > 2 else Color("cfd9e8")
		var size := 2 if twinkle > 3 else 1
		draw_rect(Rect2(star[0], star[1], size, size), col)
	# Mullions: two vertical bars, transoms and the arch stem.
	var bottom := 296
	draw_rect(Rect2(292, 118, 3, bottom - 118), COL_MULLION)
	draw_rect(Rect2(345, 118, 3, bottom - 118), COL_MULLION)
	draw_rect(Rect2(319, 82, 2, bottom - 82), COL_MULLION)
	draw_rect(Rect2(292, 118, 1, bottom - 118), COL_MULLION_HI)
	draw_rect(Rect2(345, 118, 1, bottom - 118), COL_MULLION_HI)
	draw_rect(Rect2(251, 170, 138, 3), COL_MULLION)
	draw_rect(Rect2(251, 232, 138, 3), COL_MULLION)
	draw_rect(Rect2(251, 170, 138, 1), COL_MULLION_HI)
	# Sill.
	draw_rect(Rect2(236, 296, 168, 10), Color("263b5c"))
	draw_rect(Rect2(236, 296, 168, 1), Color("48678f"))
	draw_rect(Rect2(236, 304, 168, 2), Color("0a1322"))


func _draw_banners() -> void:
	for side in 2:
		var x := 92.0 if side == 0 else 500.0
		var cx := x + 24.0
		# Rod and finials.
		draw_rect(Rect2(x - 8, 32, 64, 4), BANNER_ROD)
		draw_rect(Rect2(x - 8, 32, 64, 1), Color("6c4630"))
		draw_rect(Rect2(x - 10, 31, 3, 6), BANNER_TRIM)
		draw_rect(Rect2(x + 55, 31, 3, 6), BANNER_TRIM)
		# Swallowtail cloth (polygon) with a dark edge.
		var cloth := PackedVector2Array([
			Vector2(x, 36), Vector2(x + 48, 36), Vector2(x + 48, 162),
			Vector2(cx, 146), Vector2(x, 162),
		])
		draw_colored_polygon(cloth, BANNER_RED)
		# Fold shading bands (kept above the notch start).
		draw_rect(Rect2(x, 36, 6, 110), BANNER_DARK)
		draw_rect(Rect2(x + 14, 36, 7, 110), BANNER_LIGHT)
		draw_rect(Rect2(x + 30, 36, 6, 110), BANNER_DARK)
		draw_rect(Rect2(x + 41, 36, 7, 110), BANNER_LIGHT)
		# Gold trim band and tail pins.
		draw_rect(Rect2(x, 136, 48, 3), BANNER_TRIM)
		draw_rect(Rect2(x, 136, 48, 1), Color("fff1c2"))
		draw_rect(Rect2(x + 1, 154, 3, 3), BANNER_TRIM)
		draw_rect(Rect2(x + 44, 154, 3, 3), BANNER_TRIM)
		# Outline.
		draw_line(Vector2(x, 36), Vector2(x, 162), Color("050a14"), 1.0)
		draw_line(Vector2(x + 48, 36), Vector2(x + 48, 162), Color("050a14"), 1.0)
		draw_line(Vector2(x, 162), Vector2(cx, 146), Color("050a14"), 1.0)
		draw_line(Vector2(cx, 146), Vector2(x + 48, 162), Color("050a14"), 1.0)
		draw_line(Vector2(x, 36), Vector2(x + 48, 36), Color("050a14"), 1.0)
		# Gold crown emblem, 9 x 6 cells at 2 px.
		for row in CROWN.size():
			var line: String = CROWN[row]
			for col in line.length():
				if line[col] == "G":
					draw_rect(Rect2(cx - 9 + col * 2, 66 + row * 2, 2, 2), BANNER_TRIM)
		draw_rect(Rect2(cx - 10, 62, 2, 2), BANNER_TRIM)
		draw_rect(Rect2(cx + 8, 62, 2, 2), BANNER_TRIM)


func _draw_torches(frame: int) -> void:
	var flicker := [0, 1, 0, -1, 0, 1, 0, 0, -1, 1, 0, 1, -1, 0, 1, 0]
	for side in 2:
		var cx := 178.0 if side == 0 else 462.0
		var f: int = flicker[frame % flicker.size()]
		# Warm glow on the wall.
		draw_circle(Vector2(cx, 128), 34.0, Color(1.0, 0.55, 0.2, 0.045))
		draw_circle(Vector2(cx, 128), 22.0, Color(1.0, 0.55, 0.2, 0.06))
		draw_circle(Vector2(cx, 128), 12.0, Color(1.0, 0.6, 0.25, 0.08))
		# Iron sconce and wooden handle.
		draw_rect(Rect2(cx - 8, 144, 16, 3), Color("1a2438"))
		draw_rect(Rect2(cx - 8, 144, 16, 1), Color("46587a"))
		draw_rect(Rect2(cx - 5, 140, 10, 5), Color("131d30"))
		draw_rect(Rect2(cx - 5, 140, 10, 1), Color("3a4d70"))
		draw_rect(Rect2(cx - 2, 148, 4, 12), Color("3b271d"))
		draw_rect(Rect2(cx - 2, 148, 1, 12), Color("6c4630"))
		# Animated flame.
		draw_rect(Rect2(cx - 6, 130, 12, 11), Color("d9582a"))
		draw_rect(Rect2(cx - 4, 124, 8, 8), Color("e2662a"))
		draw_rect(Rect2(cx - 2, 120 + f, 4, 6), Color("e2662a"))
		draw_rect(Rect2(cx - 4, 134, 8, 7), Color("ff9b3d"))
		draw_rect(Rect2(cx - 3, 128, 6, 7), Color("ff9b3d"))
		draw_rect(Rect2(cx - 1, 124 + f, 2, 5), Color("ff9b3d"))
		draw_rect(Rect2(cx - 2, 137, 4, 4), Color("ffd27a"))
		draw_rect(Rect2(cx - 1, 132 + f, 2, 5), Color("ffd27a"))
		draw_rect(Rect2(cx - 1, 139, 2, 2), Color("fff4c2"))
		# Rising embers.
		for i in 3:
			var phase := (frame * 2 + i * 9) % 27
			var ey := 116.0 - phase * 1.6 + f
			var ex := cx - 9.0 + i * 9.0 + sin(float(frame + i * 5) * 0.7) * 2.0
			draw_rect(Rect2(roundf(ex), roundf(ey), 2, 2), Color(1.0, 0.72, 0.35, 0.9 - float(phase) / 34.0))


func _draw_floor() -> void:
	# Lip and upper band.
	draw_rect(Rect2(0, FLOOR_Y, W, 3), COL_FLOOR_TOP)
	draw_rect(Rect2(0, FLOOR_Y + 3, W, 4), COL_FLOOR_LIP)
	draw_rect(Rect2(0, FLOOR_Y + 7, W, 40), COL_FLOOR)
	# Flagstone rows with staggered seams.
	var rows := [[314.0, 44.0, 0.0], [332.0, 64.0, 22.0]]
	for r in rows:
		var y: float = r[0]
		var tile_w: float = r[1]
		var off: float = r[2]
		var x := -off
		var i := 0
		while x < W:
			if i % 2 == 1:
				draw_rect(Rect2(x + 1, y + 1, tile_w - 1, 17), COL_FLOOR_ALT)
			draw_rect(Rect2(x, y + 1, tile_w, 1), Color("223454"))
			draw_rect(Rect2(x, y, 1, 18), COL_FLOOR_SEAM)
			if _h(i + 5, int(y)) % 9 == 0:
				draw_rect(Rect2(x + 10, y + 8, 6, 1), COL_FLOOR_SEAM)
				draw_rect(Rect2(x + 13, y + 9, 1, 3), COL_FLOOR_SEAM)
			x += tile_w
			i += 1
		draw_rect(Rect2(0, y + 17, W, 1), COL_FLOOR_SEAM)
	# Foreground band (closest to the viewer, darkest).
	draw_rect(Rect2(0, 350, W, 10), COL_FLOOR_FRONT)
	draw_rect(Rect2(0, 350, W, 1), Color("223454"))
	# Warm torch light pools on the floor.
	for cx in [178.0, 462.0]:
		draw_rect(Rect2(cx - 26, FLOOR_Y + 1, 52, 2), Color(1.0, 0.62, 0.3, 0.16))


func _draw_heroes(frame: int) -> void:
	var lineup := [
		["archer", Vector2(60, FLOOR_Y), 1, 0],
		["templar", Vector2(106, FLOOR_Y), 1, 1],
		["healer", Vector2(470, FLOOR_Y), -1, 2],
		["berserker", Vector2(514, FLOOR_Y), -1, 3],
		["mage", Vector2(566, FLOOR_Y), -1, 4],
	]
	for entry in lineup:
		var hero_id: String = entry[0]
		var feet: Vector2 = entry[1]
		var facing: int = entry[2]
		var idx: int = entry[3]
		# Contact shadow.
		draw_rect(Rect2(feet.x - 16, FLOOR_Y - 1, 32, 3), Color(0.02, 0.03, 0.06, 0.6))
		var bob := -1 if (frame / 5 + idx) % 8 == 0 else 0
		var pulse := 0.5 + 0.5 * sin(float(frame) * 0.6 + idx)
		HeroPuppet.draw(self, hero_id, feet, 2, {
			"facing": facing,
			"bob": bob,
			"silhouette": true,
			"pulse": pulse,
		})


func _draw_vignette() -> void:
	# Stepped dark edges for a framed, torchlit look.
	for i in 4:
		var alpha := 0.14 - i * 0.03
		draw_rect(Rect2(i * 6, 0, 6, H), Color(0.02, 0.03, 0.06, alpha))
		draw_rect(Rect2(W - (i + 1) * 6, 0, 6, H), Color(0.02, 0.03, 0.06, alpha))
		draw_rect(Rect2(0, i * 4, W, 4), Color(0.02, 0.03, 0.06, alpha * 0.8))
		draw_rect(Rect2(0, H - (i + 1) * 4, W, 4), Color(0.02, 0.03, 0.06, alpha))
