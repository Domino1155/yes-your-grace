extends Node2D

const VfxKit := preload("res://src/core/vfx_kit.gd")

## Phase 5 - online mission effects layer: floating combat numbers, hit rings,
## slash arcs, spawn bursts, plus server-driven projectiles and ground areas.

var arena: Node = null

var _numbers: Array = []
var _rings: Array = []
var _slashes: Array = []
var _particles: Array = []
var _was_live := false


func _ready() -> void:
	z_index = 30
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST


func add_number(pos: Vector2, text: String, color: Color, crit: bool = false) -> void:
	_numbers.append({"pos": pos, "text": text, "color": color, "t": 0.0, "ttl": 0.9, "crit": crit, "vx": randf_range(-6.0, 6.0)})
	if _numbers.size() > 60:
		_numbers.pop_front()


func add_ring(pos: Vector2, radius: float, color: Color, ttl: float = 0.32, width: float = 3.0) -> void:
	_rings.append({"pos": pos, "radius": radius, "color": color, "t": 0.0, "ttl": ttl, "width": width})
	if _rings.size() > 40:
		_rings.pop_front()


func add_slash(pos: Vector2, facing: int, radius: float, color: Color, ttl: float = 0.18) -> void:
	_slashes.append({"pos": pos, "facing": 1 if facing >= 0 else -1, "radius": radius, "color": color, "t": 0.0, "ttl": ttl})
	if _slashes.size() > 30:
		_slashes.pop_front()


func add_burst(pos: Vector2, color: Color, count: int = 7, speed: float = 110.0) -> void:
	# Settings > Quality > PARTICLES: FULL keeps the count, LOW halves it, OFF skips it.
	count = Settings.particle_count(count)
	if count <= 0:
		return
	for i in count:
		var ang := TAU * float(i) / float(maxi(1, count)) + randf() * 0.6
		var sp := speed * randf_range(0.5, 1.15)
		_particles.append({"pos": pos, "vel": Vector2(cos(ang), sin(ang)) * sp, "color": color, "t": 0.0, "ttl": randf_range(0.25, 0.5)})
	if _particles.size() > 90:
		_particles = _particles.slice(_particles.size() - 90)


func clear_all() -> void:
	_numbers.clear()
	_rings.clear()
	_slashes.clear()
	_particles.clear()
	queue_redraw()


func _process(delta: float) -> void:
	if not _numbers.is_empty():
		for n in _numbers:
			n["t"] = float(n["t"]) + delta
		_numbers = _numbers.filter(func(n: Dictionary) -> bool: return float(n["t"]) < float(n["ttl"]))
	if not _rings.is_empty():
		for r in _rings:
			r["t"] = float(r["t"]) + delta
		_rings = _rings.filter(func(r: Dictionary) -> bool: return float(r["t"]) < float(r["ttl"]))
	if not _slashes.is_empty():
		for s in _slashes:
			s["t"] = float(s["t"]) + delta
		_slashes = _slashes.filter(func(s: Dictionary) -> bool: return float(s["t"]) < float(s["ttl"]))
	if not _particles.is_empty():
		for p in _particles:
			p["t"] = float(p["t"]) + delta
			p["pos"] = (p["pos"] as Vector2) + (p["vel"] as Vector2) * delta
			p["vel"] = (p["vel"] as Vector2) * (1.0 - 2.2 * delta)
		_particles = _particles.filter(func(p: Dictionary) -> bool: return float(p["t"]) < float(p["ttl"]))
	# Redraw only while something is visible (effects, projectiles or ground
	# areas). An idle effects layer no longer redraws every frame.
	var live := not (_numbers.is_empty() and _rings.is_empty() and _slashes.is_empty() and _particles.is_empty())
	if not live and arena != null and is_instance_valid(arena):
		var pj: Variant = arena.get("projectiles")
		if pj is Array and not (pj as Array).is_empty():
			live = true
		var ar: Variant = arena.get("areas")
		if ar is Array and not (ar as Array).is_empty():
			live = true
	if live or _was_live:
		queue_redraw()
	_was_live = live


func _draw() -> void:
	if arena == null:
		return
	_draw_areas()
	_draw_projectiles()
	for r in _rings:
		var k := clampf(float(r["t"]) / float(r["ttl"]), 0.0, 1.0)
		var col: Color = r["color"]
		var rad := float(r["radius"]) * (0.35 + 0.65 * k)
		draw_arc(r["pos"], rad, 0.0, TAU, 24, Color(col.r, col.g, col.b, col.a * (1.0 - k)), float(r["width"]) * (1.0 - 0.5 * k))
	for s in _slashes:
		var k2 := clampf(float(s["t"]) / float(s["ttl"]), 0.0, 1.0)
		var col2: Color = s["color"]
		var facing := int(s["facing"])
		var rad2 := float(s["radius"])
		var center: Vector2 = s["pos"] + Vector2(facing * 14.0, -22.0)
		# Phase 8: production slash sprite (arc ring on the gameplay radius).
		var slash_sprite := "slash_sword"
		if col2.r > 0.85 and col2.g > 0.35 and col2.g < 0.72 and col2.b < 0.45:
			slash_sprite = "slash_axe"
		elif col2.r < 0.78 and col2.g < 0.62 and col2.b < 0.62:
			slash_sprite = "slash_bandit"
		elif rad2 >= 60.0:
			slash_sprite = "slash_boss"
		var sd := VfxKit.info(slash_sprite)
		var drawn := false
		if not sd.is_empty():
			var half_cell := float(int(sd["cell"][0])) * 0.5
			var sc: Vector2 = center + Vector2(facing * maxf(0.0, rad2 - half_cell * 0.78), 0.0)
			drawn = VfxKit.draw(self, slash_sprite, sc, float(s["t"]), {"dir": 0 if facing > 0 else 1, "modulate": Color(1.0, 1.0, 1.0, col2.a)})
		if drawn:
			continue
		var a0 := -0.9 if facing > 0 else PI - 0.9
		var a1 := 0.9 if facing > 0 else PI + 0.9
		draw_arc(center, rad2, a0, a1, 14, Color(col2.r, col2.g, col2.b, col2.a * (1.0 - k2)), 4.0 - 2.0 * k2)
	for p in _particles:
		var k3 := clampf(float(p["t"]) / float(p["ttl"]), 0.0, 1.0)
		var col3: Color = p["color"]
		draw_rect(Rect2((p["pos"] as Vector2) - Vector2(1.5, 1.5), Vector2(3, 3)), Color(col3.r, col3.g, col3.b, col3.a * (1.0 - k3)))
	for n in _numbers:
		var k4 := clampf(float(n["t"]) / float(n["ttl"]), 0.0, 1.0)
		var col4: Color = n["color"]
		var alpha := 1.0 if k4 < 0.65 else 1.0 - (k4 - 0.65) / 0.35
		var pos: Vector2 = (n["pos"] as Vector2) + Vector2(float(n["vx"]) * k4, -34.0 * k4)
		var size := 16 if bool(n["crit"]) else 11
		var txt := str(n["text"])
		if bool(n["crit"]):
			txt += "!"
		UiKit.draw_text_centered(self, txt, pos.x, pos.y - 12.0, size, Color(col4.r, col4.g, col4.b, alpha), true, true, 2, Color(0.02, 0.03, 0.06, 0.9))


func _draw_areas() -> void:
	for a in arena.areas:
		if not a is Dictionary:
			continue
		var area: Dictionary = a
		var pos := Vector2(float(area.get("x", 0.0)), float(area.get("y", 0.0)))
		var radius := float(area.get("radius", 60.0))
		var col := Color(str(area.get("color", "#ffffff")))
		var remaining := float(area.get("remaining", 0.0))
		var duration := maxf(0.01, float(area.get("duration", 1.0)))
		var frac := clampf(remaining / duration, 0.0, 1.0)
		var pulse := 0.85 + 0.15 * sin(arena.clock * 12.0)
		draw_circle(pos, radius, Color(col.r, col.g, col.b, 0.10 * frac * pulse + 0.04))
		draw_arc(pos, radius, 0.0, TAU, 32, Color(col.r, col.g, col.b, 0.55), 2.0)
		draw_arc(pos, radius * (0.3 + 0.7 * frac), 0.0, TAU, 28, Color(col.r, col.g, col.b, 0.35), 1.0)
		var vfx := str(area.get("vfx", ""))
		if vfx == "ice" or vfx == "frost":
			for i in 6:
				var ang: float = TAU * float(i) / 6.0 + float(arena.clock) * 0.5
				UiKit.draw_pixel_diamond(self, pos + Vector2(cos(ang), sin(ang) * 0.45) * radius * 0.7, Color(0.75, 0.93, 1.0, 0.7), 3)


## Production projectile sprite for a server projectile vfx id and team (Phase 8).
static func projectile_sprite_for(vfx: String, team: String) -> String:
	match vfx:
		"arrow_shot", "arrow":
			return "arrow_enemy" if team == "enemy" else "arrow_player"
		"enemy_arrow":
			return "arrow_enemy"
		"enemy_knife", "knife", "throwing_knife":
			return "knife_enemy"
		"fireball":
			return "fireball"
		"radiant_bolt", "holy_bolt":
			return "radiant_bolt"
		"ice", "ice_shard", "frost":
			return "ice_shard"
	return ""


func _draw_projectiles() -> void:
	for pr in arena.projectiles:
		var p: Dictionary = pr
		var pos: Vector2 = p.get("render_pos", Vector2(float(p.get("x", 0.0)), float(p.get("y", 0.0))))
		var dir := Vector2(float(p.get("dirX", 1.0)), float(p.get("dirY", 0.0)))
		if dir.length_squared() < 0.0001:
			dir = Vector2(1, 0)
		dir = dir.normalized()
		var col := Color(str(p.get("color", "#ffd76a")))
		var team := str(p.get("team", "hero"))
		var vfx := str(p.get("vfx", ""))
		var radius := maxf(3.0, float(p.get("radius", 5.0)))
		# Phase 8: production projectile sprites (8 directions). Fallback below.
		var proj_sprite := projectile_sprite_for(vfx, team)
		if proj_sprite != "":
			var clock := float(arena.clock) if arena.get("clock") != null else 0.0
			if VfxKit.draw(self, proj_sprite, pos, clock + float((int(p.get("id", 0)) if p.get("id") != null else 0) % 7) * 0.06, {"dir": VfxKit.dir_index(dir)}):
				continue
		var tail := pos - dir * 26.0
		if team == "enemy":
			col = Color("ff7a5c") if vfx == "" else col
		draw_line(tail, pos, Color(col.r, col.g, col.b, 0.55), maxf(2.0, radius * 0.8))
		draw_line(tail.lerp(pos, 0.5), pos, Color(col.r, col.g, col.b, 0.8), maxf(3.0, radius * 1.1))
		# Arrow head / orb.
		draw_circle(pos, radius * 0.8, Color(col.r, col.g, col.b, 0.95))
		draw_circle(pos, radius * 0.4, Color(1, 1, 1, 0.85))
		if vfx == "ice" or vfx == "frost":
			UiKit.draw_pixel_diamond(self, pos + Vector2(-dir.y, dir.x) * radius, Color(0.8, 0.95, 1.0, 0.85), 3)
