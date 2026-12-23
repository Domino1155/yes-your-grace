extends Control

## Animated main-menu backdrop for "Yes, Your Grace!": a stormy pixel-art
## landscape with a red-brick castle on the hill, a village and snowy mountains
## on the left, a lake in the foreground and the five heroes on the near bank.
##
## Layers drawn in order (all at 640 x 360 logical pixels, 1 px shapes):
##   sky gradient -> drifting storm clouds (2 layers) -> scenery texture ->
##   flickering castle windows -> waving tower flags -> lake ripples, glints
##   and rain splashes -> two rain layers -> occasional lightning ->
##   left shade for the title / menu column, bottom shade and vignette.
## The hero sprites, title logo and menu buttons are added by main_menu.gd.
## Art: art_src/ui/menu_scene.py -> client/assets/sprites/ui/menu_*.png.

const UI_DIR := "res://assets/sprites/ui/"
const W := 640.0
const H := 360.0
const FPS := 30.0
const LIGHTNING_PERIOD := 6.4

var _sky: Texture2D = null
var _scene: Texture2D = null
var _clouds: Texture2D = null
var _meta: Dictionary = {}
var _flags: Array = []
var _windows: Array = []
var _water_top := 250.0
var _cloud_w := 960.0
var _cloud_h := 236.0
var _cloud_speed := 5.0
var _cloud_speed2 := 9.0

var _time := 0.0
var _frame := -1
var _flash := 0.0
var _bolt_x := 300.0
var _bolt_cycle := -1


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)


func _ready() -> void:
	_sky = load(UI_DIR + "menu_sky.png") as Texture2D
	_scene = load(UI_DIR + "menu_backdrop.png") as Texture2D
	_clouds = load(UI_DIR + "menu_clouds.png") as Texture2D
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(UI_DIR + "menu_scene.json"))
	if parsed is Dictionary:
		_meta = parsed
		var water: Dictionary = _meta.get("water", {})
		_water_top = float(water.get("top", 250.0))
		var clouds: Dictionary = _meta.get("clouds", {})
		_cloud_w = float(clouds.get("w", 960.0))
		_cloud_h = float(clouds.get("h", 236.0))
		_cloud_speed = float(clouds.get("speed", 5.0))
		_cloud_speed2 = float(clouds.get("speed2", 9.0))
		var flags: Variant = _meta.get("flags", [])
		if flags is Array:
			_flags = flags
		var windows: Variant = _meta.get("windows", [])
		if windows is Array:
			_windows = windows
	set_process(true)
	queue_redraw()


## Scene anchors (flags, windows, hero line-up, logo rect) from menu_scene.json.
func get_scene_meta() -> Dictionary:
	return _meta


func _process(delta: float) -> void:
	_time += delta
	_update_lightning()
	var f := int(_time * FPS)
	if f != _frame:
		_frame = f
		queue_redraw()


func _update_lightning() -> void:
	var cycle := int(_time / LIGHTNING_PERIOD)
	var t := _time - float(cycle) * LIGHTNING_PERIOD
	_flash = 0.0
	if t < 0.07:
		_flash = 0.30 * (t / 0.07)
	elif t < 0.12:
		_flash = 0.30 * (1.0 - (t - 0.07) / 0.05)
	elif t >= 0.17 and t < 0.25:
		_flash = 0.22 * (1.0 - (t - 0.17) / 0.08)
	if cycle != _bolt_cycle:
		_bolt_cycle = cycle
		_bolt_x = 120.0 + float(_h(cycle, 7) % 360)


func _h(a: int, b: int) -> int:
	var v := int(a * 73856093) ^ int(b * 19349663)
	return v if v >= 0 else -v


# ---------------------------------------------------------------------------
# Drawing
# ---------------------------------------------------------------------------

func _draw() -> void:
	_draw_sky()
	_draw_clouds()
	if _scene != null:
		draw_texture(_scene, Vector2.ZERO)
	_draw_windows()
	_draw_flags()
	_draw_water()
	_draw_rain()
	_draw_lightning()
	_draw_shade()


func _draw_sky() -> void:
	if _sky != null:
		draw_texture(_sky, Vector2.ZERO)
	else:
		draw_rect(Rect2(0, 0, W, H), Color("283a58"))


func _draw_clouds() -> void:
	if _clouds == null:
		return
	# far layer: slower, fainter, a little higher
	_cloud_layer(fmod(_time * _cloud_speed + 120.0, _cloud_w), -26.0, 0.55)
	# near layer: faster and darker
	_cloud_layer(fmod(_time * _cloud_speed2 + 380.0, _cloud_w), 0.0, 0.88)


func _cloud_layer(offset: float, y: float, alpha: float) -> void:
	var a := minf(1.0, alpha + _flash * 1.4)
	var x := -offset
	while x < W:
		var x1 := x + _cloud_w
		if x1 > 0.0 and x < W:
			var x0c := maxf(x, 0.0)
			var x1c := minf(x1, W)
			draw_texture_rect_region(_clouds, Rect2(x0c, y, x1c - x0c, _cloud_h),
				Rect2(x0c - x, 0.0, x1c - x0c, _cloud_h), Color(1.0, 1.0, 1.0, a))
		x += _cloud_w


func _draw_windows() -> void:
	for i in range(_windows.size()):
		var w: Variant = _windows[i]
		if not (w is Array) or (w as Array).size() < 5 or int(w[4]) != 1:
			continue
		var x := float(w[0])
		var y := float(w[1])
		var ww := float(w[2])
		var hh := float(w[3])
		var flick := 0.72 + 0.28 * sin(_time * 3.1 + float(i) * 1.7) * sin(_time * 1.27 + float(i) * 0.63)
		# warm halo on the wall and the bright pane
		draw_rect(Rect2(x - 2.0, y - 2.0, ww + 4.0, hh + 4.0), Color(1.0, 0.72, 0.36, 0.07 + 0.06 * flick))
		draw_rect(Rect2(x, y + 1.0, ww, hh - 1.0), Color(1.0, 0.80, 0.44, 0.55 + 0.40 * flick))
		draw_rect(Rect2(x + 1.0, y + 2.0, maxf(1.0, ww - 2.0), maxf(1.0, hh - 3.0)), Color(1.0, 0.93, 0.68, 0.45 + 0.45 * flick))
		# warm light spill under the sill
		draw_rect(Rect2(x, y + hh + 1.0, ww, 1.0), Color(1.0, 0.74, 0.40, 0.18 + 0.12 * flick))


func _draw_flags() -> void:
	for idx in range(_flags.size()):
		var f: Variant = _flags[idx]
		if not (f is Dictionary):
			continue
		var fx := float(f.get("x", 0.0)) + 1.0
		var fy := float(f.get("y", 0.0))
		var fw := int(f.get("w", 15))
		var fh := int(f.get("h", 8))
		var phase := float(idx) * 1.3
		for c in range(fw):
			var t := float(c) / float(maxi(1, fw - 1))
			var off := sin(_time * 6.2 + float(c) * 0.72 + phase) * 1.8 * t
			var col_h := fh - int(round(t * 2.0))
			var y0 := roundf(fy + off)
			var x := roundf(fx + float(c))
			draw_rect(Rect2(x, y0, 1.0, float(col_h)), Color("b23e37"))
			draw_rect(Rect2(x, y0, 1.0, 2.0), Color("d85c4a"))
			draw_rect(Rect2(x, y0 + float(col_h) - 2.0, 1.0, 2.0), Color("7c2a2e"))
			if c >= 4 and c <= 6:
				draw_rect(Rect2(x, y0 + 3.0, 1.0, 2.0), Color("f2e6c8"))


func _draw_water() -> void:
	var top := _water_top
	# slow drifting ripple bands
	for i in range(12):
		var speed := 5.0 + float(i % 4) * 3.0
		var ln := 22.0 + float(_h(i, 3) % 42)
		var y := top + 8.0 + float(i) * 8.2 + 2.0 * sin(_time * 0.5 + float(i))
		var dir := 1.0 if i % 2 == 0 else -1.0
		var x := fmod(float(_h(i, 5) % 700) + _time * speed * dir, 720.0) - 40.0
		var a := 0.15 + 0.10 * sin(_time * 1.1 + float(i) * 1.7)
		draw_rect(Rect2(roundf(x), roundf(y), roundf(ln), 1.0), Color(0.58, 0.80, 0.86, maxf(0.04, a)))
	# twinkling glints
	for i in range(34):
		var gx := float(_h(i, 11) % 632) + sin(_time * 0.6 + float(i)) * 3.0
		var gy := top + 6.0 + float(_h(i, 13) % 96)
		var tw := 0.5 + 0.5 * sin(_time * 1.9 + float(i) * 1.3)
		if tw > 0.2:
			var gl := 3.0 + float(_h(i, 17) % 6)
			draw_rect(Rect2(roundf(gx), roundf(gy), roundf(gl), 1.0), Color(0.72, 0.88, 0.92, 0.08 + 0.36 * tw))
	# rain splashes: short rings that grow and fade
	for i in range(9):
		var period := 1.5 + float(_h(i, 19) % 9) * 0.1
		var cyc := _time / period + float(i) * 0.37
		var k := int(floor(cyc))
		var t := cyc - float(k)
		var sx := float(_h(i * 31 + k, 23) % 612) + 12.0
		var sy := top + 8.0 + float(_h(i * 17 + k, 29) % 92)
		var sw := 2.0 + t * 9.0
		var sa := 0.42 * (1.0 - t)
		if sa > 0.02:
			draw_rect(Rect2(roundf(sx - sw * 0.5), roundf(sy), roundf(sw), 1.0), Color(0.72, 0.88, 0.92, sa))
			if t > 0.38:
				draw_rect(Rect2(roundf(sx - sw * 0.85), roundf(sy + 2.0), roundf(sw * 1.7), 1.0), Color(0.72, 0.88, 0.92, sa * 0.6))


func _draw_rain() -> void:
	# [count, min speed, max speed, min length, max length, alpha, seed]
	var layers := [
		[62, 300.0, 420.0, 8.0, 14.0, 0.20, 3],
		[26, 470.0, 600.0, 15.0, 24.0, 0.30, 5],
	]
	for li in range(layers.size()):
		var l: Array = layers[li]
		var count := int(l[0])
		var sp0 := float(l[1])
		var sp1 := float(l[2])
		var len0 := float(l[3])
		var len1 := float(l[4])
		var alpha := float(l[5])
		var sb := int(l[6])
		for i in range(count):
			var speed := sp0 + float(_h(i, sb) % 100) / 100.0 * (sp1 - sp0)
			var ln := len0 + float(_h(i, sb + 1) % 100) / 100.0 * (len1 - len0)
			var x0 := float(_h(i, sb + 2) % 720)
			var y0 := float(_h(i, sb + 3) % 400)
			var x := W + 40.0 - fmod(x0 + _time * speed * 0.28, W + 80.0)
			var y := fmod(y0 + _time * speed, H + 60.0) - 30.0
			var a := alpha + _flash * 0.25
			draw_line(Vector2(roundf(x + ln * 0.28), roundf(y - ln)), Vector2(roundf(x), roundf(y)),
				Color(0.80, 0.88, 0.96, a), 1.0)


func _draw_lightning() -> void:
	if _flash <= 0.01:
		return
	# brief blue-white flash over the sky and the scene
	draw_rect(Rect2(0, 0, W, _water_top + 10.0), Color(0.80, 0.87, 1.0, _flash * 0.50))
	# jagged bolt between the clouds and the horizon
	var bx := _bolt_x
	var by := 18.0
	var prev := Vector2(bx, by)
	var seg := 0
	while by < _water_top - 14.0 and seg < 24:
		by += 16.0 + float(_h(seg + _bolt_cycle * 13, 3) % 10)
		bx += float(int(_h(seg + _bolt_cycle * 13, 5) % 25) - 12)
		var cur := Vector2(roundf(bx), roundf(by))
		draw_line(prev, cur, Color(0.92, 0.95, 1.0, minf(1.0, _flash * 3.6)), 2.0)
		prev = cur
		seg += 1


func _draw_shade() -> void:
	# darken the title / menu column so the logo and the menu items read clearly
	for i in range(14):
		var x := float(i) * 20.0
		var a := 0.40 * pow(maxf(0.0, 1.0 - x / 280.0), 1.4)
		if a > 0.01:
			draw_rect(Rect2(x, 0, 20.0, H), Color(0.03, 0.055, 0.11, a))
	# bottom edge shade
	for i in range(6):
		draw_rect(Rect2(0, 330.0 + float(i) * 5.0, W, 5.0), Color(0.02, 0.04, 0.09, 0.08 + float(i) * 0.05))
	# stepped vignette
	for k in range(6):
		var va := 0.10 - float(k) * 0.014
		draw_rect(Rect2(float(k) * 5.0, 0, 5.0, H), Color(0.02, 0.04, 0.08, va))
		draw_rect(Rect2(W - float(k + 1) * 5.0, 0, 5.0, H), Color(0.02, 0.04, 0.08, va))
		draw_rect(Rect2(0, float(k) * 4.0, W, 4.0), Color(0.02, 0.04, 0.08, va * 0.8))
		draw_rect(Rect2(0, H - float(k + 1) * 4.0, W, 4.0), Color(0.02, 0.04, 0.08, va))


func get_debug_state() -> Dictionary:
	var lit := 0
	for w in _windows:
		if w is Array and (w as Array).size() > 4 and int(w[4]) == 1:
			lit += 1
	return {
		"time": snappedf(_time, 0.01),
		"frame": _frame,
		"cloudOffset": snappedf(fmod(_time * _cloud_speed2, _cloud_w), 0.01),
		"sceneLoaded": _scene != null,
		"cloudsLoaded": _clouds != null,
		"skyLoaded": _sky != null,
		"flags": _flags.size(),
		"windows": _windows.size(),
		"litWindows": lit,
		"lightning": _flash > 0.01,
	}
