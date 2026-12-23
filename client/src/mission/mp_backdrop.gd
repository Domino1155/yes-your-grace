extends RefCounted

## Static co-op stage backdrop as coloured triangles, built per 512 px strip.
##
## The online stage is 14800 px wide and the old backdrop issued ~150 separate
## draw_rect / draw_colored_polygon / draw_line calls per frame (about 100
## draw calls at the spawn point alone). mp_world now asks this builder for
## the strips near the camera and draws each strip with ONE
## RenderingServer.canvas_item_add_triangle_array call (a few per frame).
## The shapes, colours and paint order match the old drawing code exactly.

const STRIP_W := 512.0

var _pts := PackedVector2Array()
var _cols := PackedColorArray()
var _idx := PackedInt32Array()
var _x0 := 0.0
var _x1 := 0.0


static func _h(a: int, b: int) -> int:
	var n := (a * 374761393 + b * 668265263) & 0x7fffffff
	n = (n ^ (n >> 13)) * 1274126177 & 0x7fffffff
	return absi(n ^ (n >> 16)) & 0xffff


## Builds the triangle soup for the world x range [strip_x0, strip_x1].
## Returns {"points": PackedVector2Array, "colors": PackedColorArray, "indices": PackedInt32Array}.
func build(strip_x0: float, strip_x1: float, w: float, gy: float) -> Dictionary:
	_x0 = strip_x0
	_x1 = strip_x1
	_pts = PackedVector2Array()
	_cols = PackedColorArray()
	_idx = PackedInt32Array()
	_fill(w, gy)
	return {"points": _pts, "colors": _cols, "indices": _idx}


func _hits(xa: float, xb: float) -> bool:
	return xb >= _x0 and xa <= _x1


func _tri(a: Vector2, b: Vector2, c: Vector2, col: Color) -> void:
	var base := _pts.size()
	_pts.append(a)
	_pts.append(b)
	_pts.append(c)
	_cols.append(col)
	_cols.append(col)
	_cols.append(col)
	_idx.append(base)
	_idx.append(base + 1)
	_idx.append(base + 2)


func _quad4(a: Vector2, b: Vector2, c: Vector2, d: Vector2, col: Color) -> void:
	var base := _pts.size()
	_pts.append(a)
	_pts.append(b)
	_pts.append(c)
	_pts.append(d)
	_cols.append(col)
	_cols.append(col)
	_cols.append(col)
	_cols.append(col)
	_idx.append(base)
	_idx.append(base + 1)
	_idx.append(base + 2)
	_idx.append(base)
	_idx.append(base + 2)
	_idx.append(base + 3)


func _rect(x: float, y: float, rw: float, rh: float, col: Color) -> void:
	if rw <= 0.0 or rh <= 0.0:
		return
	_quad4(Vector2(x, y), Vector2(x + rw, y), Vector2(x + rw, y + rh), Vector2(x, y + rh), col)


## Rect clipped to the strip (for full-width bands).
func _band(y: float, rh: float, col: Color, w: float) -> void:
	var a := maxf(0.0, _x0)
	var b := minf(w, _x1)
	if b <= a:
		return
	_quad4(Vector2(a, y), Vector2(b, y), Vector2(b, y + rh), Vector2(a, y + rh), col)


func _line(a: Vector2, b: Vector2, width: float, col: Color) -> void:
	var d := b - a
	if d.length_squared() < 0.0001:
		return
	var n := Vector2(-d.y, d.x).normalized() * (width * 0.5)
	_quad4(a + n, b + n, b - n, a - n, col)


func _circle(cx: float, cy: float, r: float, col: Color, segs: int = 20) -> void:
	var center := _pts.size()
	_pts.append(Vector2(cx, cy))
	_cols.append(col)
	for i in segs:
		var ang := TAU * float(i) / float(segs)
		_pts.append(Vector2(cx + cos(ang) * r, cy + sin(ang) * r))
		_cols.append(col)
	for i in segs:
		_idx.append(center)
		_idx.append(center + 1 + i)
		_idx.append(center + 1 + ((i + 1) % segs))


func _pine(x: float, base_y: float, height: float, col: Color, lit: Color) -> void:
	var reach := 5.0 + height * 0.27
	if not _hits(x - reach, x + reach):
		return
	_rect(x - 3.0, base_y - height * 0.24, 6.0, height * 0.24, Color("1a120e"))
	for k in 3:
		var t := float(k) / 3.0
		var y0 := base_y - height + height * 0.68 * t
		var half := 5.0 + (height * 0.27) * (0.55 + t * 0.45)
		var apex := Vector2(x, y0)
		var right := Vector2(x + half, y0 + height * 0.34)
		var left := Vector2(x - half, y0 + height * 0.34)
		_tri(apex, right, left, col)
		_line(apex, right, 1.0, lit)


func _tent(at: Vector2, scale_f: float) -> void:
	if not _hits(at.x - 62.0 * scale_f - 3.0, at.x + 62.0 * scale_f + 3.0):
		return
	var half := 62.0 * scale_f
	var h := 98.0 * scale_f
	_rect(at.x - half, at.y - 4.0, half * 2.0, 4.0, Color(0.02, 0.04, 0.06, 0.5))
	_tri(Vector2(at.x, at.y - h), Vector2(at.x + half, at.y), Vector2(at.x - half, at.y), Color("3a2a22"))
	_line(Vector2(at.x, at.y - h), Vector2(at.x + half, at.y), 2.5, Color("5b4232"))
	_line(Vector2(at.x, at.y - h), Vector2(at.x - half, at.y), 2.5, Color("20160f"))
	_rect(at.x - 13.0 * scale_f, at.y - 46.0 * scale_f, 26.0 * scale_f, 46.0 * scale_f, Color("150e0a"))
	_rect(at.x - half * 0.62, at.y - h * 0.36, half * 1.24, 7.0, Color("6a1c26"))
	_rect(at.x - 2.0, at.y - h - 10.0, 4.0, 11.0, Color("5a3f2a"))


func _campfire(at: Vector2) -> void:
	if not _hits(at.x - 58.0, at.x + 58.0):
		return
	_circle(at.x, at.y - 20.0, 56.0, Color(1.0, 0.6, 0.25, 0.08), 24)
	_rect(at.x - 22.0, at.y - 5.0, 44.0, 6.0, Color("2b1d14"))
	_rect(at.x - 14.0, at.y - 14.0, 28.0, 9.0, Color("3a2416"))
	_rect(at.x - 7.0, at.y - 32.0, 14.0, 18.0, Color("e2662a"))
	_rect(at.x - 4.0, at.y - 42.0, 8.0, 12.0, Color("ffd27a"))


func _fill(w: float, gy: float) -> void:
	# Night-blue forest sky bands.
	_band(0.0, 120.0, Color("0b1626"), w)
	_band(120.0, 80.0, Color("0e1e30"), w)
	_band(200.0, 90.0, Color("12283a"), w)
	# Moon.
	if _hits(380.0, 460.0):
		_circle(420.0, 62.0, 26.0, Color(0.85, 0.9, 0.98, 0.10), 24)
		_circle(420.0, 62.0, 18.0, Color("d8e4f2"), 24)
		_circle(427.0, 57.0, 16.0, Color("0b1626"), 24)
	# Far ridge.
	var ridge_x := 0.0
	while ridge_x < w:
		if _hits(ridge_x, ridge_x + 16.0):
			var ridge := 26.0 + float(_h(int(ridge_x) / 16, 5) % 30)
			_rect(ridge_x, 246.0 - ridge, 16.0, ridge + 90.0, Color("0b2029"))
		ridge_x += 16.0
	# Far pines.
	var x := 8.0
	var i := 0
	while x < w + 70.0:
		_pine(x, 268.0 + float(_h(i, 23) % 12), 120.0 + float(_h(i, 17) % 60), Color("0d2429"), Color("13343a"))
		x += 78.0 + float(_h(i, 29) % 46)
		i += 1
	# Near pines behind the road.
	x = -12.0
	i = 0
	while x < w + 90.0:
		_pine(x, gy - 14.0, 210.0 + float(_h(i, 41) % 90), Color("0a1d1e"), Color("173a36"))
		x += 150.0 + float(_h(i, 47) % 90)
		i += 1
	# Low mist band.
	_band(gy - 34.0, 22.0, Color(0.42, 0.62, 0.62, 0.07), w)
	_band(gy - 46.0, 12.0, Color(0.42, 0.62, 0.62, 0.04), w)
	# Road bed.
	_band(gy - 4.0, 44.0, Color("1d2a30"), w)
	_band(gy - 4.0, 3.0, Color("2b3d3a"), w)
	_band(gy + 1.0, 1.0, Color("4a6a5c"), w)
	_band(gy + 4.0, 360.0 - gy, Color("14202a"), w)
	_band(gy + 40.0, 3.0, Color("0e1820"), w)
	# Road ruts / planks.
	var rx := 0.0
	while rx < w:
		var seg := 46.0 + float(_h(int(rx), 71) % 40)
		if _hits(rx, rx + seg + 12.0):
			_rect(rx, gy + 14.0, seg, 2.0, Color("1f2e36"))
			_rect(rx + 12.0, gy + 28.0, seg * 0.6, 2.0, Color("1a2830"))
		rx += seg + 30.0
	# Fence posts and camp props.
	x = 70.0
	i = 0
	while x < w - 40.0:
		if int(x) % 5 != 0 and _hits(x, x + 14.0):
			var sh := 46.0 + float(_h(i, 61) % 16)
			_rect(x, gy - sh, 14.0, sh, Color("1b1410"))
			_rect(x, gy - sh, 14.0, 3.0, Color("3a2a1e"))
			_rect(x + 3.0, gy - sh - 5.0, 8.0, 5.0, Color("241a14"))
		x += 150.0
		i += 1
	# Tents and campfires along the road.
	for tent in [[420.0, 1.0], [980.0, 0.85], [1180.0, 0.9], [1560.0, 0.95], [2180.0, 1.0]]:
		_tent(Vector2(float(tent[0]), gy), float(tent[1]))
	_campfire(Vector2(700.0, gy))
	_campfire(Vector2(1820.0, gy))
	# End markers (tall camp gate posts).
	if _hits(w - 80.0, w - 9.0):
		_rect(w - 62.0, gy - 160.0, 11.0, 160.0, Color("3b2a1e"))
		_rect(w - 20.0, gy - 160.0, 11.0, 160.0, Color("3b2a1e"))
		_rect(w - 66.0, gy - 166.0, 63.0, 13.0, Color("5a3f2a"))
		_rect(w - 44.0, gy - 156.0, 20.0, 30.0, Color("7c1f2b"))
		_rect(w - 44.0, gy - 156.0, 20.0, 3.0, Color("e2b85b"))
		_rect(w - 80.0, gy - 70.0, 18.0, 70.0, Color("3b2a1e"))
