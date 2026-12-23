extends Control

## Placeholder parallax backdrop for the test level: dusk sky, low sun, drifting
## clouds, far mountains, two forest layers and ground mist. Drawn on a
## full-screen layer behind the world and offset by the camera X position.

const W := 640.0
const H := 360.0

const SKY_BANDS := [
	[0.0, 20.0, Color("0b142c")],
	[20.0, 44.0, Color("122040")],
	[44.0, 70.0, Color("1b2f55")],
	[70.0, 96.0, Color("2a3f69")],
	[96.0, 122.0, Color("41507a")],
	[122.0, 148.0, Color("635a7e")],
	[148.0, 172.0, Color("8f6373")],
	[172.0, 194.0, Color("c07a5c")],
	[194.0, 214.0, Color("e09a62")],
	[214.0, 234.0, Color("f0b277")],
]

var _camera_x := 320.0
var _time := 0.0


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	set_process(true)


func set_camera_x(value: float) -> void:
	_camera_x = value


func _process(delta: float) -> void:
	_time += delta
	queue_redraw()


func _draw() -> void:
	_draw_sky()
	_draw_sun()
	_draw_clouds()
	_draw_mountains()
	_draw_forest_layer(0.28, 0.0)
	_draw_hills()
	_draw_forest_layer(0.52, 1.0)
	_draw_mist()
	draw_rect(Rect2(0, 296, W, 64), Color("0b1816"))


func _draw_sky() -> void:
	for band in SKY_BANDS:
		draw_rect(Rect2(0, band[0], W, band[1] - band[0]), band[2])
	draw_rect(Rect2(0, 234, W, 70), Color("30415f"))
	draw_rect(Rect2(0, 262, W, 42), Color("243652"))
	# Stars in the upper sky, twinkling.
	for i in 26:
		var sx := float((i * 97 + 31) % 620) + 8.0
		var sy := float((i * 53 + 11) % 86) + 6.0
		var tw := (int(_time * 2.0) + i * 3) % 7
		if tw == 0:
			continue
		var col := Color(1.0, 0.95, 0.78, 0.85 if tw > 3 else 0.4)
		draw_rect(Rect2(sx, sy, 2 if tw > 4 else 1, 2 if tw > 4 else 1), col)


func _draw_sun() -> void:
	var sx := 168.0 - (_camera_x - 320.0) * 0.03
	var sy := 236.0
	draw_circle(Vector2(sx, sy), 34.0, Color(1.0, 0.72, 0.42, 0.10))
	draw_circle(Vector2(sx, sy), 24.0, Color(1.0, 0.78, 0.5, 0.22))
	draw_circle(Vector2(sx, sy), 17.0, Color("ffd28a"))
	draw_circle(Vector2(sx, sy), 12.0, Color("ffe7b8"))


func _draw_clouds() -> void:
	for i in 4:
		var cx := fposmod(i * 193.0 - _time * 2.4 - (_camera_x - 320.0) * 0.05, 780.0) - 70.0
		var cy := 54.0 + i * 24.0
		var col := Color(0.26, 0.33, 0.52, 0.85) if i % 2 == 0 else Color(0.35, 0.38, 0.56, 0.8)
		draw_rect(Rect2(cx, cy + 5, 78, 7), col)
		draw_rect(Rect2(cx + 12, cy, 46, 6), col)
		draw_rect(Rect2(cx + 24, cy - 4, 22, 5), col.lightened(0.12))
		draw_rect(Rect2(cx + 16, cy + 12, 48, 3), col.darkened(0.12))


func _draw_mountains() -> void:
	var off := (_camera_x - 320.0) * 0.12
	var base_y := 262.0
	var spacing := 230.0
	var first := int(floor((off - 200.0) / spacing))
	for i in range(first, first + 6):
		var cx := i * spacing + 110.0 - off
		if cx < -140.0 or cx > W + 140.0:
			continue
		var peak := 128.0 + float((i * 37) % 34)
		for step in 8:
			var half_w := 118.0 - step * 14.0
			var y := base_y - (step + 1) * ((base_y - peak) / 8.0)
			var h := (base_y - peak) / 8.0 + 1.0
			draw_rect(Rect2(cx - half_w, y, half_w * 2.0, h), Color("2c3a5e"))
			draw_rect(Rect2(cx - half_w, y, half_w * 2.0, 2), Color("46587f"))
			# Lit left flank.
			draw_rect(Rect2(cx - half_w, y, 10, h), Color("3a4a70"))
		# Snow cap.
		draw_rect(Rect2(cx - 16, peak, 32, 5), Color("d9c7c0"))
		draw_rect(Rect2(cx - 10, peak - 4, 20, 5), Color("f0ddd0"))
	# Slightly lighter distant ridge.
	var off2 := (_camera_x - 320.0) * 0.2
	for i in 5:
		var cx := fposmod(i * 260.0 + 60.0 - off2, 1300.0) - 160.0
		for step in 5:
			var half_w := 130.0 - step * 22.0
			draw_rect(Rect2(cx - half_w, 268.0 - (step + 1) * 7.0, half_w * 2.0, 8), Color("33425f"))


func _draw_hills() -> void:
	var off := (_camera_x - 320.0) * 0.2
	var col := Color("243450")
	for i in 8:
		var cx := fposmod(i * 150.0 + 40.0 - off, 1200.0) - 120.0
		draw_rect(Rect2(cx, 262, 150, 34), col)
		draw_rect(Rect2(cx + 16, 256, 118, 8), col)
		draw_rect(Rect2(cx + 34, 252, 80, 6), col.lightened(0.05))
		draw_rect(Rect2(cx + 48, 248, 50, 5), col.lightened(0.08))


func _draw_forest_layer(factor: float, variant: float) -> void:
	var off := (_camera_x - 320.0) * factor
	var spacing := 86.0 if factor < 0.4 else 132.0
	var base_y := 300.0 if factor < 0.4 else 312.0
	var tree_col := Color("16352c") if factor < 0.4 else Color("0e2620")
	var lit_col := Color("24503c") if factor < 0.4 else Color("183c2e")
	var trunk_col := Color("2a1f1a") if factor < 0.4 else Color("1a1412")
	var first := int(floor((off - 80.0) / spacing))
	for i in range(first, first + 12):
		var tx := i * spacing + 20.0 - off
		if tx < -60.0 or tx > W + 60.0:
			continue
		var height := 38.0 + float((i * 29 + 13) % 22) + variant * 16.0
		draw_rect(Rect2(tx - 2, base_y - 8, 4, 10), trunk_col)
		var tiers := 4
		for t in tiers:
			var w := (34.0 + variant * 16.0) * (1.0 - float(t) / float(tiers + 1))
			var y := base_y - 8.0 - (t + 1) * (height / 5.0)
			draw_rect(Rect2(tx - w * 0.5, y, w, height / 5.0 + 2.0), tree_col)
			draw_rect(Rect2(tx - w * 0.5, y, maxf(2.0, w * 0.18), height / 5.0 + 2.0), lit_col)
		draw_rect(Rect2(tx - 2, base_y - 8 - height - 4, 4, 6), tree_col)


func _draw_mist() -> void:
	draw_rect(Rect2(0, 270, W, 6), Color(0.95, 0.62, 0.42, 0.08))
	draw_rect(Rect2(0, 280, W, 10), Color(0.9, 0.62, 0.45, 0.06))
	draw_rect(Rect2(0, 294, W, 16), Color(0.55, 0.65, 0.8, 0.05))
