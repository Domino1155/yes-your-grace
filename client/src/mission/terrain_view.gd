extends RefCounted

## Procedural drawing for the level terrain (solids, stairs, one-way decks).
## Used by mission_world.gd (solo) and mp_world.gd (online co-op). All shapes
## are drawn in world space on the given CanvasItem; actors draw above this.


## `view` is the visible world rectangle. When it has a size, terrain pieces
## outside it are skipped (the co-op stage is 2600 px wide).
static func draw_all(ci: CanvasItem, terrain, ground_y: float, time: float = 0.0, view: Rect2 = Rect2()) -> void:
	if terrain == null:
		return
	var cull := view.size.x > 0.0
	var vx0 := view.position.x - 8.0
	var vx1 := view.end.x + 8.0
	for r in terrain.stairs:
		if not cull or _overlaps(float(r["x0"]), float(r["x1"]), vx0, vx1):
			_draw_stairs(ci, r, ground_y)
	for s in terrain.solids:
		if not cull or _overlaps(float(s["x0"]), float(s["x1"]), vx0, vx1):
			_draw_solid(ci, s, ground_y, time)
	for p in terrain.platforms:
		if not cull or _overlaps(float(p["x0"]), float(p["x1"]), vx0, vx1):
			_draw_deck(ci, p, ground_y, time)
	for r in terrain.stairs:
		if not cull or _overlaps(float(r["x0"]), float(r["x1"]), vx0, vx1):
			_draw_stair_edges(ci, r)


static func _overlaps(x0: float, x1: float, vx0: float, vx1: float) -> bool:
	return maxf(x0, x1) >= vx0 and minf(x0, x1) <= vx1


static func _draw_stairs(ci: CanvasItem, r: Dictionary, ground_y: float) -> void:
	var x0: float = float(r["x0"])
	var x1: float = float(r["x1"])
	var y0: float = float(r["y0"])
	var y1: float = float(r["y1"])
	var rise: float = absf(y0 - y1)
	var n: int = maxi(2, int(round(rise / 9.5)))
	var stone := Color("2b3342")
	var stone_lit := Color("56637a")
	var stone_dark := Color("161c28")
	for i in n:
		var xa: float = lerpf(x0, x1, float(i) / float(n))
		var xb: float = lerpf(x0, x1, float(i + 1) / float(n))
		var ya: float = lerpf(y0, y1, float(i) / float(n))
		var yb: float = lerpf(y0, y1, float(i + 1) / float(n))
		var top: float = minf(ya, yb)
		var lx: float = minf(xa, xb)
		var w: float = absf(xb - xa)
		ci.draw_rect(Rect2(lx, top, w, ground_y - top), stone_dark)
		ci.draw_rect(Rect2(lx, top, w, ground_y - top - 1.0), stone)
		ci.draw_rect(Rect2(lx, top, w, 2.0), stone_lit)
		# Stone joint.
		ci.draw_rect(Rect2(lx, top + 2.0, 1.0, ground_y - top - 2.0), stone_dark)
		if i % 2 == 1 and ground_y - top > 14.0:
			ci.draw_rect(Rect2(lx + 2.0, top + 10.0, w - 4.0, 1.0), stone_dark)


static func _draw_stair_edges(ci: CanvasItem, r: Dictionary) -> void:
	# Highlight the sloped hand rail line so the slope reads at a glance.
	var x0: float = float(r["x0"])
	var y0: float = float(r["y0"])
	var x1: float = float(r["x1"])
	var y1: float = float(r["y1"])
	ci.draw_line(Vector2(x0, y0 - 1.0), Vector2(x1, y1 - 1.0), Color(0.42, 0.52, 0.68, 0.55), 1.0)


static func _draw_solid(ci: CanvasItem, s: Dictionary, ground_y: float, time: float = 0.0) -> void:
	var x0: float = float(s["x0"])
	var x1: float = float(s["x1"])
	var top: float = float(s["top"])
	var kind := str(s.get("kind", "crate"))
	var h: float = ground_y - top
	# Contact shadow on the road.
	ci.draw_rect(Rect2(x0 - 2.0, ground_y - 2.0, x1 - x0 + 4.0, 3.0), Color(0.02, 0.03, 0.05, 0.5))
	match kind:
		"log":
			_draw_log(ci, x0, x1, top, h)
		"barricade":
			_draw_barricade(ci, x0, x1, top, h)
		"deck":
			_draw_deck_base(ci, x0, x1, top, h, time)
		_:
			_draw_stone_block(ci, x0, x1, top, h)


static func _draw_log(ci: CanvasItem, x0: float, x1: float, top: float, h: float) -> void:
	var bark := Color("4a3220")
	var bark_lit := Color("7a5636")
	var bark_dark := Color("241710")
	var end_grain := Color("9a7448")
	# Main trunk.
	ci.draw_rect(Rect2(x0, top + 3.0, x1 - x0, h - 3.0), bark)
	ci.draw_rect(Rect2(x0, top + 3.0, x1 - x0, 3.0), bark_lit)
	ci.draw_rect(Rect2(x0, top + 3.0, x1 - x0, 1.0), Color("a98254"))
	ci.draw_rect(Rect2(x0, top + h - 3.0, x1 - x0, 3.0), bark_dark)
	# Bark streaks.
	var sx := x0 + 5.0
	var i := 0
	while sx < x1 - 4.0:
		ci.draw_rect(Rect2(sx, top + 9.0 + float((i * 5) % 7), 6.0, 1.0), bark_dark)
		sx += 14.0
		i += 1
	# Cut ends with growth rings.
	for side in [0, 1]:
		var ex: float = x0 + 2.0 if side == 0 else x1 - 6.0
		ci.draw_rect(Rect2(ex, top + 5.0, 4.0, h - 8.0), end_grain)
		ci.draw_rect(Rect2(ex + 1.0, top + 8.0, 2.0, h - 14.0), bark)
	# Broken branch stub.
	ci.draw_rect(Rect2((x0 + x1) * 0.5 - 2.0, top - 3.0, 4.0, 6.0), bark)
	ci.draw_rect(Rect2((x0 + x1) * 0.5 - 2.0, top - 3.0, 4.0, 1.0), bark_lit)


static func _draw_barricade(ci: CanvasItem, x0: float, x1: float, top: float, h: float) -> void:
	var wood := Color("5a3c26")
	var wood_lit := Color("8a5f3f")
	var wood_dark := Color("2e1e12")
	var iron := Color("6a7686")
	# Upright planks.
	var n: int = maxi(2, int(round((x1 - x0) / 9.0)))
	for i in n:
		var px: float = lerpf(x0, x1 - 8.0, float(i) / float(maxi(1, n - 1)))
		var spike: float = 4.0 if i % 2 == 0 else 0.0
		ci.draw_rect(Rect2(px, top + 2.0 - spike, 8.0, h - 2.0 + spike), wood)
		ci.draw_rect(Rect2(px, top + 2.0 - spike, 2.0, h - 2.0 + spike), wood_lit)
		ci.draw_rect(Rect2(px + 6.0, top + 2.0 - spike, 2.0, h - 2.0 + spike), wood_dark)
	# Cross brace.
	ci.draw_line(Vector2(x0 + 1.0, top + h * 0.35), Vector2(x1 - 1.0, top + h * 0.75), wood_dark, 3.0)
	ci.draw_line(Vector2(x0 + 1.0, top + h * 0.75), Vector2(x1 - 1.0, top + h * 0.35), wood, 3.0)
	# Iron band.
	ci.draw_rect(Rect2(x0, top + h * 0.48, x1 - x0, 3.0), iron)
	ci.draw_rect(Rect2(x0, top + h * 0.48, x1 - x0, 1.0), Color("aab6c6"))
	ci.draw_rect(Rect2(x0 + 1.0, top + 2.0, 2.0, 2.0), iron)
	ci.draw_rect(Rect2(x1 - 3.0, top + 2.0, 2.0, 2.0), iron)


static func _draw_stone_block(ci: CanvasItem, x0: float, x1: float, top: float, h: float) -> void:
	var stone := Color("38414f")
	var stone_lit := Color("6b7a90")
	var stone_dark := Color("1b222d")
	var moss := Color("56804e")
	ci.draw_rect(Rect2(x0, top, x1 - x0, h), stone_dark)
	ci.draw_rect(Rect2(x0 + 1.0, top + 1.0, x1 - x0 - 2.0, h - 1.0), stone)
	ci.draw_rect(Rect2(x0, top, x1 - x0, 3.0), stone_lit)
	ci.draw_rect(Rect2(x0, top, x1 - x0, 1.0), Color("9fb0c6"))
	# Brick courses.
	var row := 0
	var y := top + 12.0
	while y < top + h - 4.0:
		ci.draw_rect(Rect2(x0 + 1.0, y, x1 - x0 - 2.0, 1.0), stone_dark)
		var off: float = 9.0 if row % 2 == 1 else 0.0
		var bx := x0 + 10.0 + off
		while bx < x1 - 3.0:
			ci.draw_rect(Rect2(bx, y + 1.0, 1.0, 7.0), stone_dark)
			bx += 18.0
		y += 10.0
		row += 1
	# Moss on the top edge.
	var mx := x0 + 3.0
	var i := 0
	while mx < x1 - 4.0:
		if (i * 7 + int(x0)) % 3 != 0:
			ci.draw_rect(Rect2(mx, top - 1.0, 5.0 + float(i % 3), 2.0), moss)
			ci.draw_rect(Rect2(mx + 1.0, top + 1.0, 2.0, 2.0), moss.darkened(0.25))
		mx += 11.0
		i += 1
	# Side shading.
	ci.draw_rect(Rect2(x0, top, 2.0, h), Color(0.02, 0.03, 0.05, 0.45))
	ci.draw_rect(Rect2(x1 - 2.0, top, 2.0, h), Color(0.02, 0.03, 0.05, 0.55))


static func _draw_deck(ci: CanvasItem, p: Dictionary, ground_y: float, time: float) -> void:
	var x0: float = float(p["x0"])
	var x1: float = float(p["x1"])
	var y: float = float(p["y"])
	var wood := Color("6a4a2c")
	var wood_lit := Color("9a7448")
	var wood_dark := Color("33220f")
	var post := Color("3b271d")
	# Support posts down to the ground.
	for side in [0, 1]:
		var px: float = x0 + 5.0 if side == 0 else x1 - 9.0
		ci.draw_rect(Rect2(px, y + 4.0, 5.0, ground_y - y - 4.0), post)
		ci.draw_rect(Rect2(px, y + 4.0, 1.0, ground_y - y - 4.0), wood_lit)
	ci.draw_line(Vector2(x0 + 7.0, y + 10.0), Vector2(x1 - 7.0, ground_y - 6.0), Color("241710"), 2.0)
	# Shadow under the slab.
	ci.draw_rect(Rect2(x0 + 2.0, y + 6.0, x1 - x0 - 4.0, 3.0), Color(0.02, 0.03, 0.05, 0.4))
	# Plank slab.
	ci.draw_rect(Rect2(x0, y, x1 - x0, 7.0), wood_dark)
	ci.draw_rect(Rect2(x0, y, x1 - x0, 5.0), wood)
	ci.draw_rect(Rect2(x0, y, x1 - x0, 2.0), wood_lit)
	var px2 := x0 + 2.0
	var i := 0
	while px2 < x1 - 2.0:
		ci.draw_rect(Rect2(px2, y + 1.0, 1.0, 4.0), wood_dark)
		if i % 3 == 1:
			ci.draw_rect(Rect2(px2 - 1.0, y + 2.0, 2.0, 1.0), Color("c9a54a"))
		px2 += 11.0
		i += 1
	# Rope wraps on the ends.
	for ex in [x0 + 2.0, x1 - 5.0]:
		ci.draw_rect(Rect2(ex, y, 3.0, 5.0), Color("b9a072"))
		ci.draw_rect(Rect2(ex, y + 1.0, 3.0, 1.0), Color("6a5a3a"))
	# Small hanging torch on the left post.
	var flick: float = 0.5 + 0.5 * sin(time * 9.0 + x0 * 0.2)
	ci.draw_rect(Rect2(x0 + 12.0, y + 10.0, 2.0, 8.0), wood_lit)
	ci.draw_rect(Rect2(x0 + 10.0, y + 8.0, 6.0, 5.0), Color("e2662a"))
	ci.draw_rect(Rect2(x0 + 12.0, y + 5.0 - roundf(flick * 2.0), 2.0, 4.0), Color("ffd27a"))
	ci.draw_circle(Vector2(x0 + 13.0, y + 10.0), 12.0, Color(1.0, 0.6, 0.25, 0.10 + 0.05 * flick))


## Solid raised wooden deck: a plank slab on a closed timber base that reaches the
## ground, so nobody can walk or drop under it. The stairs at the ends lead up.
static func _draw_deck_base(ci: CanvasItem, x0: float, x1: float, top: float, h: float, time: float) -> void:
	var wood := Color("6a4a2c")
	var wood_lit := Color("9a7448")
	var wood_dark := Color("33220f")
	var post := Color("3b271d")
	var w: float = x1 - x0
	# Closed timber base: a dark frame with upright boards down to the ground.
	ci.draw_rect(Rect2(x0 + 4.0, top + 5.0, w - 8.0, h - 5.0), post)
	var px := x0 + 7.0
	while px < x1 - 12.0:
		ci.draw_rect(Rect2(px, top + 8.0, 8.0, h - 11.0), wood)
		ci.draw_rect(Rect2(px, top + 8.0, 1.0, h - 11.0), wood_lit)
		ci.draw_rect(Rect2(px + 7.0, top + 8.0, 1.0, h - 11.0), wood_dark)
		px += 11.0
	# Cross beams.
	ci.draw_rect(Rect2(x0 + 4.0, top + 8.0, w - 8.0, 4.0), wood_dark)
	ci.draw_rect(Rect2(x0 + 4.0, top + 8.0, w - 8.0, 1.0), wood_lit)
	ci.draw_rect(Rect2(x0 + 4.0, top + h - 9.0, w - 8.0, 4.0), wood_dark)
	# End posts.
	ci.draw_rect(Rect2(x0 + 1.0, top + 5.0, 5.0, h - 5.0), post)
	ci.draw_rect(Rect2(x1 - 6.0, top + 5.0, 5.0, h - 5.0), post)
	ci.draw_rect(Rect2(x0 + 1.0, top + 5.0, 1.0, h - 5.0), wood_lit)
	ci.draw_rect(Rect2(x1 - 3.0, top + 5.0, 1.0, h - 5.0), Color(0.02, 0.03, 0.05, 0.55))
	# Plank slab on top.
	ci.draw_rect(Rect2(x0, top, w, 7.0), wood_dark)
	ci.draw_rect(Rect2(x0, top, w, 5.0), wood)
	ci.draw_rect(Rect2(x0, top, w, 2.0), wood_lit)
	var px2 := x0 + 2.0
	var i := 0
	while px2 < x1 - 2.0:
		ci.draw_rect(Rect2(px2, top + 1.0, 1.0, 4.0), wood_dark)
		if i % 3 == 1:
			ci.draw_rect(Rect2(px2 - 1.0, top + 2.0, 2.0, 1.0), Color("c9a54a"))
		px2 += 11.0
		i += 1
	# Rope wraps on the slab ends.
	for ex in [x0 + 2.0, x1 - 5.0]:
		ci.draw_rect(Rect2(ex, top, 3.0, 5.0), Color("b9a072"))
		ci.draw_rect(Rect2(ex, top + 1.0, 3.0, 1.0), Color("6a5a3a"))
	# Small hanging torch on the left post.
	var flick: float = 0.5 + 0.5 * sin(time * 9.0 + x0 * 0.2)
	ci.draw_rect(Rect2(x0 + 12.0, top + 16.0, 2.0, 8.0), wood_lit)
	ci.draw_rect(Rect2(x0 + 10.0, top + 14.0, 6.0, 5.0), Color("e2662a"))
	ci.draw_rect(Rect2(x0 + 12.0, top + 11.0 - roundf(flick * 2.0), 2.0, 4.0), Color("ffd27a"))
	ci.draw_circle(Vector2(x0 + 13.0, top + 16.0), 12.0, Color(1.0, 0.6, 0.25, 0.10 + 0.05 * flick))
