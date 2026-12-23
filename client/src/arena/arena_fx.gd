extends Node2D

const ActorScale := preload("res://src/core/actor_scale.gd")
const VfxKit := preload("res://src/core/vfx_kit.gd")
## World-space presentation for the combat arena: aim reticle, hero puppet,
## cast bar, projectiles, area zones, slash arcs, shields, status overlays,
## floating combat numbers and buff/shield flashes. Purely visual: it reads
## engine state and events and never changes combat state.

var arena: Node = null
var time := 0.0
var pulses: Array = []
var numbers: Array = []
var slashes: Array = []
var sparks: Array = []
## Phase 8: production VFX sprite effects: {name, pos, dir, t, life, modulate, offset}.
var fx_sprites: Array = []


func bind(arena_node: Node) -> void:
	arena = arena_node


func clear() -> void:
	pulses.clear()
	numbers.clear()
	slashes.clear()
	sparks.clear()
	fx_sprites.clear()


func _process(delta: float) -> void:
	if arena != null and arena.is_paused():
		return
	time += delta
	_update_effects(delta)
	queue_redraw()


func _update_effects(delta: float) -> void:
	for i in range(pulses.size() - 1, -1, -1):
		pulses[i]["t"] = float(pulses[i]["t"]) + delta
		if float(pulses[i]["t"]) >= float(pulses[i]["duration"]):
			pulses.remove_at(i)
	for i in range(numbers.size() - 1, -1, -1):
		numbers[i]["t"] = float(numbers[i]["t"]) + delta
		if float(numbers[i]["t"]) >= float(numbers[i]["life"]):
			numbers.remove_at(i)
	for i in range(slashes.size() - 1, -1, -1):
		slashes[i]["t"] = float(slashes[i]["t"]) + delta
		if float(slashes[i]["t"]) >= float(slashes[i]["life"]):
			slashes.remove_at(i)
	for i in range(sparks.size() - 1, -1, -1):
		var s: Dictionary = sparks[i]
		s["t"] = float(s["t"]) + delta
		s["pos"] = s["pos"] + s["vel"] * delta
		s["vel"] = (s["vel"] as Vector2) * 0.92 + Vector2(0.0, 190.0) * delta
		if float(s["t"]) >= float(s["life"]):
			sparks.remove_at(i)
	for i in range(fx_sprites.size() - 1, -1, -1):
		var fxs: Dictionary = fx_sprites[i]
		fxs["t"] = float(fxs["t"]) + delta
		if float(fxs["t"]) >= float(fxs["life"]):
			fx_sprites.remove_at(i)


# ---------------------------------------------------------------------------
# Event intake
# ---------------------------------------------------------------------------

func _add_number(pos: Vector2, text: String, color: Color, size: int = 8, life: float = 0.9, rise: float = -34.0, jitter: float = -1.0) -> void:
	var j := jitter
	if j < 0.0:
		j = float((numbers.size() * 7 + int(pos.x)) % 17) - 8.0
	numbers.append({
		"pos": pos, "text": text, "color": color, "size": size,
		"t": 0.0, "life": life, "rise": rise, "jitter": j,
	})


func _burst(pos: Vector2, color: Color, count: int = 6, speed: float = 90.0) -> void:
	# Settings > Quality > PARTICLES: FULL keeps the count, LOW halves it, OFF skips it.
	count = Settings.particle_count(count)
	if count <= 0:
		return
	for i in range(count):
		var a := float(i) * TAU / float(maxi(1, count)) + time * 3.0
		var v := Vector2(cos(a), sin(a) * 0.7 - 0.4) * speed * (0.55 + 0.45 * float((i * 37) % 10) / 10.0)
		sparks.append({"pos": pos, "vel": v, "color": color, "t": 0.0, "life": 0.28 + 0.05 * float(i % 3), "size": 2 + (i % 2)})


## Spawns a one-shot production VFX sprite (Phase 8). Returns false when the
## effect asset is missing.
func _add_fx_sprite(name: String, pos: Vector2, dir: int = 0, opts: Dictionary = {}) -> bool:
	if not VfxKit.has(name):
		return false
	fx_sprites.append({
		"name": name,
		"pos": pos,
		"dir": dir,
		"t": 0.0,
		"life": maxf(0.08, VfxKit.length(name)),
		"modulate": opts.get("modulate", Color(1, 1, 1, 1)),
		"offset": opts.get("offset", Vector2.ZERO),
	})
	if fx_sprites.size() > 48:
		fx_sprites.pop_front()
	return true


static func _hex(value: Variant, fallback: String = "#e2b85b") -> Color:
	var text := str(value)
	if text.is_empty() or text == "<null>" or not text.begins_with("#") or text.length() < 4:
		text = fallback
	return Color(text)


func on_event(ev: Dictionary) -> void:
	if arena == null:
		return
	var type := str(ev.get("type", ""))
	var pos: Vector2 = ev.get("position", Vector2.ZERO)
	var target: Variant = ev.get("target", null)
	var is_hero := target != null and target is Combatant and (target as Combatant).team == "hero"
	match type:
		"damage":
			if bool(ev.get("blocked", false)):
				# Guard block: the whole hit was negated. Show the parry cue only.
				_add_number(pos, "BLOCKED", Color("8fe0ff"), 9, 0.9, -36.0, 0.0)
				_add_fx_sprite("impact_block", pos, 0, {"offset": Vector2(0.0, -6.0)})
				return
			var amount := int(ev.get("amount", 0))
			var absorbed := float(ev.get("absorbed", 0.0))
			var hp_damage := float(ev.get("hp_damage", 0.0))
			var crit := bool(ev.get("crit", false))
			var is_dot := bool(ev.get("is_dot", false))
			var dtype := str(ev.get("damage_type", "physical"))
			var spark_col := Color("fff1dc") if dtype == "physical" else Color("b9a8ff")
			if is_dot:
				_add_number(pos, str(amount), Color("ff9a45"), 8, 0.7, -22.0)
			elif is_hero:
				_add_number(pos, "-" + str(amount), Color("ff7c78"), 10 if crit else 8, 0.9, -32.0)
			else:
				_add_number(pos, str(amount) + ("!" if crit else ""), Color("ffe28a") if crit else Color("fff1dc"), 11 if crit else 8, 0.9, -32.0)
			if absorbed > 0.0:
				_add_number(pos, "BLOCK %d" % int(roundf(absorbed)), Color("8fe0ff"), 8, 0.95, -44.0, 0.0)
				_add_fx_sprite("impact_block", pos, 0, {"offset": Vector2(0.0, -6.0)})
			if hp_damage > 0.0 or absorbed <= 0.0:
				_burst(pos, spark_col, 6 if crit else 4, 110.0 if crit else 80.0)
				_add_fx_sprite("impact_sword" if dtype == "physical" else "impact_arcane", pos, 0, {"offset": Vector2(0.0, -6.0)})
		"heal":
			var healed := float(ev.get("amount", 0.0))
			if healed > 0.0:
				_add_number(pos, "+" + str(int(roundf(healed))), Color("7de08f"), 10, 0.95, -30.0)
				_burst(pos, Color("7de08f"), 4, 60.0)
		"shield_applied":
			_add_number(pos, "SHIELD +%d" % int(roundf(float(ev.get("pool", 0.0)))), Color("ffe28a"), 8, 1.05, -36.0, 0.0)
			_burst(pos, Color("ffe28a"), 6, 70.0)
			pulses.append({"pos": pos, "radius": 26.0, "kind": "shield", "color": Color("ffe28a"), "t": 0.0, "duration": 0.32})
		"shield_broken":
			_add_number(pos, "SHIELD BROKEN", Color("ffe28a"), 8, 0.95, -38.0, 0.0)
			_burst(pos, Color("ffe28a"), 8, 120.0)
			_add_fx_sprite("shield_pop", pos)
		"buff_applied":
			_add_number(pos, str(ev.get("name", "")).to_upper(), _hex(ev.get("color")), 8, 1.15, -40.0, 0.0)
			_burst(pos, _hex(ev.get("color")), 7, 74.0)
			_add_fx_sprite("loot_glint", pos, 0, {"offset": Vector2(0.0, -14.0)})
		"buff_refreshed":
			_add_number(pos, str(ev.get("name", "")).to_upper() + " +", _hex(ev.get("color")), 8, 1.05, -38.0, 0.0)
		"buff_expired":
			_add_number(pos, str(ev.get("name", "")).to_upper() + " ENDED", Color("9aa9c2"), 8, 1.05, -38.0, 0.0)
		"status_frozen":
			_add_number(pos, "FROZEN", Color("9fe2ff"), 8, 0.95, -36.0, 0.0)
		"status_stunned":
			_add_number(pos, "STUNNED", Color("ffe28a"), 8, 0.95, -36.0, 0.0)
		"freeze_immune":
			_add_number(pos, "FREEZE IMMUNE", Color("9aa9c2"), 8, 0.9, -36.0, 0.0)
		"cast_completed":
			var result: Variant = ev.get("result", {})
			if result is Dictionary and result.has("arcDegrees"):
				slashes.append({
					"origin": result.get("origin", pos),
					"dir": result.get("direction", Vector2.RIGHT),
					"range": float(result.get("range", 60.0)),
					"arc_deg": float(result.get("arcDegrees", 110.0)),
					"color": _hex(result.get("color", "#ffffff")),
					"vfx": str(ev.get("vfx", result.get("vfx", ""))),
					"t": 0.0,
					"life": 0.2,
				})
		"area_pulse":
			pulses.append({
				"pos": pos,
				"radius": float(ev.get("radius", 80.0)),
				"kind": str(ev.get("kind", "damage")),
				"color": _hex(ev.get("color", "#ffffff")),
				"t": 0.0,
				"duration": maxf(0.2, float(ev.get("duration", 0.45))),
			})
		"area_tick":
			var vy := float(ev.get("visible_y", pos.y)) - 2.0
			pulses.append({"pos": Vector2(pos.x, vy), "radius": float(ev.get("radius", 100.0)) * 0.88, "kind": "tick", "color": Color("e6e2a8"), "t": 0.0, "duration": 0.22})
			for i in range(4):
				var ox := float(((i * 53 + int(pos.x)) % 100) - 50) * float(ev.get("radius", 100.0)) / 60.0
				_burst(pos + Vector2(ox, -34.0 - float(i) * 8.0), Color("e6e2a8"), 2, 26.0)
		"projectile_hit":
			var hit_dmg: Variant = ev.get("damage", {})
			var dtype2 := "physical"
			if hit_dmg is Dictionary:
				dtype2 = str(hit_dmg.get("damage_type", "physical"))
			_burst(pos, Color("fff1dc") if dtype2 == "physical" else Color("ffd28a"), 4, 70.0)
			_add_fx_sprite("impact_arrow" if dtype2 == "physical" else "impact_arcane", pos)
			if bool(ev.get("splash", false)):
				pulses.append({"pos": pos, "radius": 20.0, "kind": "splash", "color": Color("ffb066"), "t": 0.0, "duration": 0.26})
		"downed":
			if is_hero:
				_add_number(pos, "DOWNED", Color("ff7c78"), 11, 1.3, -44.0, 0.0)
		"revived":
			if is_hero:
				_add_number(pos, "REVIVED", Color("7de08f"), 10, 1.15, -40.0, 0.0)
				pulses.append({"pos": pos, "radius": 40.0, "kind": "heal", "color": Color("7de08f"), "t": 0.0, "duration": 0.45})
		# --- Phase 4: civilian rescue events (emitted by CivilianManager) ---
		"rope_hit":
			_burst(pos, Color("ffe08a"), 4, 62.0)
			pulses.append({"pos": pos, "radius": 14.0, "kind": "tick", "color": Color("ffe08a"), "t": 0.0, "duration": 0.2})
		"rope_broken":
			_add_number(pos, "FREED", Color("ffe38f"), 9, 1.1, -38.0, 0.0)
			_burst(pos, Color("ffe08a"), 10, 110.0)
			pulses.append({"pos": pos, "radius": 34.0, "kind": "heal", "color": Color("ffe38f"), "t": 0.0, "duration": 0.45})
			_add_fx_sprite("rescue_burst", pos)
		"reward_granted":
			var rw: Variant = ev.get("reward", {})
			var rcol := Color("ffe38f")
			var rtext := "RESCUED!"
			if rw is Dictionary:
				rcol = _hex((rw as Dictionary).get("color", "#ffe38f"), "#ffe38f")
				rtext = str((rw as Dictionary).get("name", "RESCUED!")).to_upper()
			_add_number(pos, rtext, rcol, 9, 1.25, -42.0, 0.0)
			_burst(pos, rcol, 9, 92.0)
			pulses.append({"pos": pos, "radius": 32.0, "kind": "shield", "color": rcol, "t": 0.0, "duration": 0.5})
			_add_fx_sprite("loot_glint", pos, 0, {"offset": Vector2(0.0, -18.0)})


# ---------------------------------------------------------------------------
# Drawing
# ---------------------------------------------------------------------------

func _draw() -> void:
	if arena == null or arena.engine == null:
		return
	_draw_aim_assist()
	_draw_areas()
	_draw_pulses()
	_draw_projectiles()
	_draw_hero()
	_draw_dash_trail()
	_draw_slashes()
	_draw_fx_sprites()
	_draw_sparks()
	_draw_numbers()


func _dashed_circle(center: Vector2, radius: float, color: Color, dashes: int, width: float = 1.0) -> void:
	if radius <= 1.0:
		return
	for i in range(dashes):
		if i % 2 == 1:
			continue
		var a0 := TAU * float(i) / float(dashes)
		var a1 := TAU * float(i + 1) / float(dashes)
		draw_arc(center, radius, a0, a1, 6, color, width)


func _dotted_line(from: Vector2, to: Vector2, color: Color) -> void:
	var delta := to - from
	var length := delta.length()
	if length < 1.0:
		return
	var dir := delta / length
	var d := 0.0
	while d < length:
		draw_rect(Rect2(roundf(from.x + dir.x * d), roundf(from.y + dir.y * d), 2, 2), color)
		d += 8.0


func _draw_aim_assist() -> void:
	var hero: Combatant = arena.hero
	if hero == null or not hero.is_targetable():
		return
	var cursor: Vector2 = arena.cursor_world
	var hero_center := hero.center()
	var to_cursor := cursor - hero_center
	var dir := Vector2(float(hero.facing), 0.0)
	if to_cursor.length_squared() > 4.0:
		dir = to_cursor.normalized()

	# Ability range and area preview: only while the ability is armed with R.
	# While armed the cursor becomes the ability cursor (double ring).
	var armed := bool(arena.get("ability_armed"))
	var ability: Dictionary = hero.ability_in_slot("ability1")
	if armed and not ability.is_empty():
		var ability_range := float(ability.get("range", 0.0))
		if ability_range > 0.0:
			_dashed_circle(hero.position, ability_range, Color(0.89, 0.72, 0.36, 0.14), 44, 1.0)
		var targeting := str(ability.get("targeting", ""))
		var point := cursor
		if ability_range > 0.0 and point.distance_to(hero.position) > ability_range:
			point = hero.position + (point - hero.position).normalized() * ability_range
		var radius := float(ability.get("radius", 0.0))
		var col: Color = arena.engine.ability_color(ability)
		if targeting == "aimed_point" or targeting == "cursor_area":
			if radius > 0.0:
				var pc := Vector2(point.x, point.y - 2.0)
				draw_set_transform(pc, 0.0, Vector2(1.0, 0.36))
				draw_circle(Vector2.ZERO, radius, Color(col.r, col.g, col.b, 0.07))
				_dashed_circle(Vector2.ZERO, radius, Color(col.r, col.g, col.b, 0.55), 28, 1.5)
				draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
			if point.distance_to(cursor) > 0.5:
				draw_rect(Rect2(point.x - 2, point.y - 2, 4, 4), Color(col.r, col.g, col.b, 0.8))
		elif targeting == "cursor_ally_or_self" or targeting == "cursor_ally":
			var picked_id: String = arena.engine.preview_ally_selector(hero, point, radius if radius > 0.0 else 70.0, ability_range)
			var picked: Combatant = arena.engine.get_combatant(picked_id)
			if picked != null:
				var pcol := Color(col.r, col.g, col.b, 0.85) if picked.id != hero.id else Color(1.0, 0.94, 0.8, 0.75)
				_dashed_circle(Vector2(picked.position.x, picked.position.y - 2.0), 22.0, pcol, 18, 1.5)
				UiKit.draw_text_centered(self, "SELF" if picked.id == hero.id else picked.display_name.to_upper(), picked.position.x, picked.position.y - 56.0, 8, pcol, true, true)

	# Primary aim line and melee arc preview (only in normal aiming mode).
	if not armed:
		var primary: Dictionary = hero.primary_ability
		if not primary.is_empty():
			var pkind := str(primary.get("kind", ""))
			if pkind == "melee_arc":
				_draw_wedge(hero_center, dir, float(primary.get("range", 60.0)), float(primary.get("arcDegrees", 120.0)), Color(1.0, 0.95, 0.85, 0.09), 0.0)
			var line_len := minf(cursor.distance_to(hero_center), float(primary.get("range", 480.0)))
			_dotted_line(hero_center, hero_center + dir * line_len, Color(0.96, 0.9, 0.78, 0.20))

	# Reticle: normal diamond, or the ability cursor (double ring) while armed.
	UiKit.draw_pixel_diamond(self, cursor, Color("2a1608"), 6)
	if armed:
		var acol: Color = arena.engine.ability_color(ability) if not ability.is_empty() else Color("ffd76a")
		var pulse := 0.5 + 0.5 * sin(time * 6.0)
		draw_arc(cursor, 12.0 + pulse * 1.5, 0.0, TAU, 24, Color(0.1, 0.07, 0.03, 0.7), 3.5)
		draw_arc(cursor, 12.0 + pulse * 1.5, 0.0, TAU, 24, Color(acol.r, acol.g, acol.b, 0.95), 1.75)
		for i in range(4):
			var a := time * 1.6 + float(i) * TAU * 0.25
			draw_rect(Rect2(roundf(cursor.x + cos(a) * 17.0) - 1, roundf(cursor.y + sin(a) * 17.0) - 1, 3, 3), Color(acol.r, acol.g, acol.b, 0.9))
		UiKit.draw_pixel_diamond(self, cursor, Color(acol.r * 0.35, acol.g * 0.35, acol.b * 0.35), 5)
		UiKit.draw_pixel_diamond(self, cursor, Color(acol.r, acol.g, acol.b).lightened(0.35), 3)
	else:
		UiKit.draw_pixel_diamond(self, cursor, Color("ffe6a8"), 4)
		draw_rect(Rect2(cursor.x, cursor.y, 2, 2), Color("fff6dc"))


func _draw_dash_trail() -> void:
	var hero: Combatant = arena.hero
	if hero == null or hero.downed or hero.dash_time_left <= 0.0:
		return
	var dir := Vector2(signf(hero.dash_dir_x) if absf(hero.dash_dir_x) > 0.01 else float(hero.facing), 0.0)
	var feet := hero.position
	for i in range(1, 5):
		var back := feet - dir * (float(i) * 13.0)
		var alpha := 0.26 * (1.0 - float(i) / 5.0)
		draw_rect(Rect2(roundf(back.x) - 7, roundf(back.y) - 46.0, 14, 44), Color(0.86, 0.93, 1.0, alpha))


func _draw_wedge(origin: Vector2, dir: Vector2, reach: float, arc_deg: float, color: Color, alpha_override: float = -1.0) -> void:
	if reach <= 1.0:
		return
	var base_angle := dir.angle()
	var half := deg_to_rad(arc_deg * 0.5)
	var points := PackedVector2Array()
	points.append(origin)
	var steps := 12
	for i in range(steps + 1):
		var a := base_angle - half + (2.0 * half) * float(i) / float(steps)
		points.append(origin + Vector2(cos(a), sin(a)) * reach)
	var col := color
	if alpha_override >= 0.0:
		col = Color(color.r, color.g, color.b, alpha_override)
	if points.size() >= 3:
		draw_colored_polygon(points, col)
	draw_arc(origin, reach, base_angle - half, base_angle + half, 12, Color(color.r, color.g, color.b, minf(1.0, color.a + 0.35)), 2.0)


func _draw_areas() -> void:
	for entry in arena.engine.areas:
		var a: Dictionary = entry
		var pos: Vector2 = a["position"]
		var vy := float(a.get("visible_y", pos.y))
		var radius := float(a["radius"])
		var col: Color = _hex(a.get("color", "#ffffff"))
		var remaining := float(a["remaining"])
		var fade := clampf(remaining / 0.22, 0.0, 1.0)
		var center := Vector2(pos.x, vy - 2.0)
		draw_set_transform(center, 0.0, Vector2(1.0, 0.36))
		draw_circle(Vector2.ZERO, radius, Color(col.r, col.g, col.b, 0.11 * fade))
		draw_arc(Vector2.ZERO, radius, 0.0, TAU, 48, Color(col.r, col.g, col.b, 0.78 * fade), 2.0)
		_dashed_circle(Vector2.ZERO, radius * 0.72, Color(col.r, col.g, col.b, 0.35 * fade), 24, 1.0)
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		var vfx := str(a.get("vfx", ""))
		if vfx == "volley":
			# Falling arrow streaks inside the zone.
			for i in range(11):
				var ox := fposmod(float(i) * 97.0 + pos.x * 0.37, radius * 2.0) - radius
				var fall := fposmod(time * 300.0 + float(i) * 47.0, 130.0)
				var ax := roundf(pos.x + ox)
				var ay := roundf(vy - 118.0 + fall)
				var alpha := 0.75 * fade if absf(ox) < radius * 0.92 else 0.0
				if alpha > 0.0:
					draw_line(Vector2(ax, ay - 10.0), Vector2(ax, ay), Color(col.r, col.g, col.b, alpha), 2.0)
					draw_rect(Rect2(ax - 1, ay, 3, 2), Color(1.0, 1.0, 0.9, alpha))
		# Countdown rim marker.
		var duration := maxf(0.01, float(a["duration"]))
		var frac := clampf(remaining / duration, 0.0, 1.0)
		UiKit.draw_pixel_diamond(self, Vector2(pos.x, vy + 10.0), Color(col.r, col.g, col.b, 0.8 * fade), 2 + int(frac * 2.0))


## Production VFX sprite drawn over a ground pulse of this kind ("" = none).
static func pulse_sprite_for(kind: String) -> String:
	match kind:
		"heal":
			return "heal_ring"
		"freeze":
			return "ice_burst"
		"splash":
			return "explosion_small"
		"damage":
			return "explosion"
		"shield":
			return "shield_cast"
	return ""


func _draw_pulses() -> void:
	for entry in pulses:
		var p: Dictionary = entry
		var k := clampf(float(p["t"]) / float(p["duration"]), 0.0, 1.0)
		var col: Color = p["color"]
		var radius := float(p["radius"])
		var kind := str(p["kind"])
		var base := Vector2(p["pos"].x, p["pos"].y - 2.0)
		var grow := 0.4 + 0.6 * k
		var alpha := (1.0 - k)
		# Phase 8: production sprite for the named pulse families (the ring stays
		# as the gameplay reach read underneath).
		var fx_name := pulse_sprite_for(kind)
		if fx_name != "":
			VfxKit.draw(self, fx_name, base, float(p["t"]), {})
		draw_set_transform(base, 0.0, Vector2(1.0, 0.36))
		if kind == "heal" or kind == "shield":
			draw_circle(Vector2.ZERO, radius * grow, Color(col.r, col.g, col.b, 0.14 * alpha))
			draw_arc(Vector2.ZERO, radius * grow, 0.0, TAU, 36, Color(col.r, col.g, col.b, 0.9 * alpha), 2.0)
			draw_arc(Vector2.ZERO, radius * grow * 0.72, 0.0, TAU, 28, Color(col.r, col.g, col.b, 0.55 * alpha), 1.5)
		elif kind == "freeze":
			draw_circle(Vector2.ZERO, radius * grow, Color(col.r, col.g, col.b, 0.16 * alpha))
			draw_arc(Vector2.ZERO, radius * grow, 0.0, TAU, 36, Color(col.r, col.g, col.b, 0.95 * alpha), 2.0)
			_dashed_circle(Vector2.ZERO, radius * grow * 0.8, Color(1.0, 1.0, 1.0, 0.6 * alpha), 16, 1.0)
		elif kind == "tick":
			draw_arc(Vector2.ZERO, radius * (0.94 + 0.06 * k), 0.0, TAU, 36, Color(col.r, col.g, col.b, 0.55 * alpha), 1.5)
		elif kind == "rally":
			# Bandit Commander Rallying Cry: gold command ring with a second, inner pulse.
			draw_circle(Vector2.ZERO, radius * grow, Color(col.r, col.g, col.b, 0.10 * alpha))
			draw_arc(Vector2.ZERO, radius * grow, 0.0, TAU, 40, Color(col.r, col.g, col.b, 0.9 * alpha), 2.5)
			_dashed_circle(Vector2.ZERO, radius * grow * 0.78, Color(col.r, col.g, col.b, 0.7 * alpha), 20, 1.5)
		elif kind == "damage" or kind == "splash":
			# Ground Slam and other enemy damage pulses: filled shock ring.
			draw_circle(Vector2.ZERO, radius * grow, Color(col.r, col.g, col.b, 0.16 * alpha))
			draw_arc(Vector2.ZERO, radius * grow, 0.0, TAU, 40, Color(col.r, col.g, col.b, 0.92 * alpha), 2.5)
			draw_arc(Vector2.ZERO, radius * grow * 0.55, 0.0, TAU, 28, Color(1.0, 0.9, 0.72, 0.45 * alpha), 1.5)
		else:
			draw_circle(Vector2.ZERO, radius * grow, Color(col.r, col.g, col.b, 0.12 * alpha))
			draw_arc(Vector2.ZERO, radius * grow, 0.0, TAU, 36, Color(col.r, col.g, col.b, 0.85 * alpha), 2.0)
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


func _draw_projectiles() -> void:
	for entry in arena.engine.projectiles:
		var p: CombatProjectile = entry
		var col: Color = p.color
		var dir: Vector2 = p.direction
		var pos: Vector2 = p.position
		# Phase 8: production projectile sprites (8 directions). Fallback to the
		# procedural streaks below when an asset is missing.
		var fx_name := ""
		match p.vfx:
			"arrow_shot": fx_name = "arrow_player"
			"enemy_arrow": fx_name = "arrow_enemy"
			"enemy_knife": fx_name = "knife_enemy"
			"fireball": fx_name = "fireball"
			"radiant_bolt": fx_name = "radiant_bolt"
		if fx_name != "" and VfxKit.draw(self, fx_name, pos, time + float(p.id) * 0.07, {"dir": VfxKit.dir_index(dir)}):
			continue
		match p.vfx:
			"arrow_shot":
				draw_line(pos - dir * 14.0, pos, Color(col.r, col.g, col.b, 0.55), 2.0)
				draw_line(pos - dir * 4.0, pos + dir * 6.0, col, 2.0)
				draw_rect(Rect2(pos.x - 2, pos.y - 2, 4, 4), col)
				var side := Vector2(-dir.y, dir.x)
				draw_line(pos - dir * 12.0 + side * 3.0, pos - dir * 8.0, Color(0.85, 0.86, 0.9, 0.85), 1.5)
				draw_line(pos - dir * 12.0 - side * 3.0, pos - dir * 8.0, Color(0.85, 0.86, 0.9, 0.85), 1.5)
			"enemy_arrow":
				# Bandit Archer arrow: dark shaft, warm head, red bandit fletching.
				draw_line(pos - dir * 16.0, pos, Color(col.r, col.g, col.b, 0.5), 2.0)
				draw_line(pos - dir * 6.0, pos + dir * 7.0, col, 2.0)
				draw_rect(Rect2(pos.x - 2, pos.y - 2, 4, 4), Color("fff1dc"))
				var side_a := Vector2(-dir.y, dir.x)
				draw_line(pos - dir * 14.0 + side_a * 3.0, pos - dir * 9.0, Color("c23a3a"), 1.5)
				draw_line(pos - dir * 14.0 - side_a * 3.0, pos - dir * 9.0, Color("c23a3a"), 1.5)
			"enemy_knife":
				# Bandit Commander throwing knife: spinning blade.
				var spin := Vector2(cos(float(Time.get_ticks_msec()) * 0.02), sin(float(Time.get_ticks_msec()) * 0.02)) * 5.0
				draw_line(pos - spin, pos + spin, Color("e6e9f2"), 2.0)
				draw_line(pos + spin, pos + dir * 6.0, col, 2.0)
				draw_line(pos - dir * 10.0, pos - dir * 2.0, Color(col.r, col.g, col.b, 0.45), 2.0)
			"fireball", "radiant_bolt":
				draw_circle(pos, p.radius * 2.1, Color(col.r, col.g, col.b, 0.16))
				draw_circle(pos, p.radius * 1.35, Color(col.r, col.g, col.b, 0.45))
				draw_circle(pos, p.radius, col)
				draw_circle(pos, maxf(2.0, p.radius * 0.45), Color(1.0, 0.96, 0.82))
				draw_line(pos - dir * (p.radius * 2.6), pos - dir * p.radius, Color(col.r, col.g, col.b, 0.35), 3.0)
				UiKit.draw_pixel_diamond(self, pos + dir * 2.0, Color(1.0, 0.97, 0.86, 0.9), 2)
			_:
				draw_circle(pos, p.radius * 1.6, Color(col.r, col.g, col.b, 0.3))
				draw_circle(pos, p.radius, col)


func _hero_uses_sprite() -> bool:
	return arena.hero_sprite != null and is_instance_valid(arena.hero_sprite) and arena.hero_sprite.is_loaded()


func _draw_enrage_aura(feet: Vector2, draw_feet: Vector2) -> void:
	if VfxKit.draw(self, "enrage_embers", Vector2(feet.x, draw_feet.y + 2.0), time, {}):
		return
	var aura := Color("ff5d47")
	var cx := feet.x
	var pulse_a := 0.5 + 0.5 * sin(time * 9.0)
	var cy := draw_feet.y - 34.0
	draw_circle(Vector2(cx, cy), 25.0 + pulse_a * 2.0, Color(aura.r, aura.g, aura.b, 0.10 + 0.05 * pulse_a))
	draw_arc(Vector2(cx, cy), 26.0 + pulse_a * 2.0, 0.0, TAU, 26, Color(1.0, 0.55, 0.3, 0.55 + 0.25 * pulse_a), 2.0)
	# Ground ring under the feet.
	draw_set_transform(Vector2(cx, draw_feet.y - 2.0), 0.0, Vector2(1.0, 0.36))
	draw_arc(Vector2.ZERO, 19.0 + 4.0 * pulse_a, 0.0, TAU, 24, Color(aura.r, aura.g, aura.b, 0.55), 2.0)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	# Rising embers.
	for i in range(6):
		var phase := fposmod(time * 1.7 + float(i) * 0.37, 1.0)
		var ex := cx + sin(float(i) * 2.1 + time * 4.0) * 16.0
		var ey := draw_feet.y - 18.0 - phase * 56.0
		draw_rect(Rect2(roundf(ex), roundf(ey), 2, 2 + (i % 2)), Color(1.0, 0.65 - 0.3 * phase, 0.25, (1.0 - phase) * 0.9))


func _draw_hero() -> void:
	var hero: Combatant = arena.hero
	if hero == null:
		return
	var use_sprite := _hero_uses_sprite()
	var feet: Vector2 = hero.position
	draw_rect(Rect2(feet.x - 10, feet.y - 2, 20, 3), Color(0.02, 0.04, 0.08, 0.55))
	if hero.downed:
		if not use_sprite:
			draw_set_transform(Vector2(feet.x, feet.y - 6.0), -PI * 0.5 * float(hero.facing), Vector2.ONE)
			HeroPuppet.draw(self, arena.hero_id, Vector2.ZERO, ActorScale.SCALE, {"facing": 1, "silhouette": true})
			draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		UiKit.draw_text_centered(self, "DOWNED", feet.x, feet.y - 46.0, 8, UiKit.COLOR_RED, true, true)
		return

	var draw_feet := feet
	var bob := 0
	if arena.crouching:
		draw_feet.y += 5.0
	elif arena.hero_node != null and absf(arena.hero_node.velocity.x) > 20.0 and hero.on_ground:
		bob = 1 if fposmod(time * 7.0, 1.0) < 0.5 else 0
	var pulse := 0.0
	if arena.hero_id == "healer" or arena.hero_id == "mage":
		pulse = 0.5 + 0.5 * sin(time * 3.0)
	if not use_sprite:
		HeroPuppet.draw(self, arena.hero_id, draw_feet, ActorScale.SCALE, {"facing": hero.facing, "bob": bob, "pulse": pulse})
	else:
		# Sprite heroes keep their feet on the ground; the crouch offset above
		# only applies to the procedural puppet.
		draw_feet = feet

	var active_buffs: Array = hero.buffs_debug()
	for buff in active_buffs:
		if str(buff.get("id", "")) == "enrage_buff":
			_draw_enrage_aura(feet, draw_feet)
			break

	if hero.hit_flash > 0.0:
		var flash := clampf(hero.hit_flash / 0.14, 0.0, 1.0)
		draw_rect(Rect2(feet.x - 10, draw_feet.y - 64, 20, 64), Color(1.0, 1.0, 1.0, 0.45 * flash))
	if hero.is_frozen():
		draw_rect(Rect2(feet.x - 12, draw_feet.y - 68, 24, 69), Color(0.55, 0.82, 1.0, 0.42))
		draw_rect(Rect2(feet.x - 12, draw_feet.y - 68, 24, 2), Color(0.86, 0.96, 1.0, 0.85))
		draw_rect(Rect2(feet.x - 12, draw_feet.y - 68, 2, 69), Color(0.86, 0.96, 1.0, 0.7))
	if hero.is_stunned():
		for i in range(3):
			var a := time * 5.0 + float(i) * TAU / 3.0
			draw_rect(Rect2(roundf(feet.x + cos(a) * 13.0) - 1, roundf(draw_feet.y - 70.0 + sin(a) * 4.0) - 1, 3, 3), Color("ffe28a"))

	# Block guard arc toward the cursor.
	if hero.is_blocking():
		var guard_origin := Vector2(feet.x, draw_feet.y - 32.0)
		var guard_to: Vector2 = arena.cursor_world - guard_origin
		var guard_dir := Vector2(float(hero.facing), 0.0)
		if guard_to.length_squared() > 4.0:
			guard_dir = guard_to.normalized()
		_draw_wedge(guard_origin, guard_dir, 32.0, 115.0, Color(0.55, 0.78, 1.0, 0.16), 0.42)

	# Shield bubble.
	if hero.status.shield_pool > 0.0:
		var sc := Vector2(feet.x, draw_feet.y - 33.0)
		if not VfxKit.draw(self, "shield_bubble", sc, time, {}):
			draw_circle(sc, 28.0, Color(1.0, 0.84, 0.4, 0.10))
			draw_arc(sc, 28.0, 0.0, TAU, 30, Color(1.0, 0.84, 0.4, 0.85), 2.0)
			draw_arc(sc, 24.0, time * 1.5, time * 1.5 + PI * 1.2, 16, Color(1.0, 0.95, 0.75, 0.55), 1.5)
		UiKit.draw_text_centered(self, str(int(roundf(hero.status.shield_pool))), feet.x, draw_feet.y - 70.0, 8, Color("ffe28a"), true, true)

	# Buff orbs orbiting the hero.
	var buffs: Array = hero.buffs_debug()
	for i in range(buffs.size()):
		var ang := time * 2.2 + float(i) * TAU / float(maxi(1, buffs.size()))
		var bx := roundf(feet.x + cos(ang) * 19.0)
		var by := roundf(draw_feet.y - 34.0 + sin(ang) * 8.0)
		UiKit.draw_pixel_diamond(self, Vector2(bx, by), _hex(buffs[i].get("color", "#e2b85b")), 2)

	# Cast bar.
	var progress: float = arena.cast_progress()
	if progress >= 0.0:
		var bar_w := 44.0
		var bx0 := roundf(feet.x - bar_w * 0.5)
		var by0 := roundf(draw_feet.y - 78.0)
		draw_rect(Rect2(bx0 - 1, by0 - 1, bar_w + 2, 6), Color("070d18"))
		draw_rect(Rect2(bx0, by0, bar_w, 4), Color("1d2f4f"))
		draw_rect(Rect2(bx0, by0, roundf(bar_w * clampf(progress, 0.0, 1.0)), 4), Color("ffe28a"))
		draw_rect(Rect2(bx0, by0, roundf(bar_w * clampf(progress, 0.0, 1.0)), 1), Color("fff6dc"))
		UiKit.draw_text_centered(self, arena.cast_label(), feet.x, by0 - 11.0, 8, Color("ffe28a"), true, true)


## Picks the production slash sprite for a melee cast from its vfx id / colour.
static func slash_sprite_for(vfx: String, color: Color, arc_deg: float, reach: float) -> String:
	match vfx:
		"sword_slash":
			return "slash_sword"
		"axe_slash":
			return "slash_axe"
		"enemy_slash", "enemy_cleave":
			return "slash_bandit"
		"boss_cleave", "boss_charge":
			return "slash_boss"
		"boss_whirlwind":
			return "slash_whirl"
	if arc_deg >= 300.0:
		return "slash_whirl"
	if reach >= 110.0:
		return "slash_boss"
	if color.r > 0.85 and color.g > 0.35 and color.g < 0.72 and color.b < 0.45:
		return "slash_axe"
	if color.r < 0.80 and color.g < 0.62 and color.b < 0.62:
		return "slash_bandit"
	return "slash_sword"


func _draw_slashes() -> void:
	for entry in slashes:
		var s: Dictionary = entry
		var k := clampf(float(s["t"]) / float(s["life"]), 0.0, 1.0)
		var col: Color = s["color"]
		var origin: Vector2 = s["origin"]
		var dir: Vector2 = s["dir"]
		var reach := float(s["range"]) * (0.86 + 0.14 * k)
		_draw_wedge(origin, dir, reach, float(s["arc_deg"]), col, (1.0 - k) * 0.42)
		var sprite := slash_sprite_for(str(s.get("vfx", "")), col, float(s["arc_deg"]), float(s["range"]))
		var d := VfxKit.info(sprite)
		var side := 0 if dir.x >= -0.01 else 1
		if sprite == "slash_whirl":
			side = 0
		if not d.is_empty():
			var half_cell := float(int(d["cell"][0])) * 0.5
			# Put the sprite's arc ring on the gameplay reach.
			var center: Vector2 = origin + dir * maxf(0.0, float(s["range"]) - half_cell * 0.78)
			if sprite == "slash_whirl":
				center = origin
			VfxKit.draw(self, sprite, center, float(s["t"]), {"dir": side, "modulate": Color(1.0, 1.0, 1.0, 1.0)})


func _draw_fx_sprites() -> void:
	for entry in fx_sprites:
		var e: Dictionary = entry
		VfxKit.draw(self, str(e["name"]), e["pos"] + (e.get("offset", Vector2.ZERO) as Vector2), float(e["t"]), {"dir": int(e["dir"]), "modulate": e["modulate"]})


func _draw_sparks() -> void:
	for entry in sparks:
		var s: Dictionary = entry
		var k := clampf(float(s["t"]) / float(s["life"]), 0.0, 1.0)
		var col: Color = s["color"]
		var sz := float(s["size"])
		var pos: Vector2 = s["pos"]
		draw_rect(Rect2(roundf(pos.x - sz * 0.5), roundf(pos.y - sz * 0.5), sz, sz), Color(col.r, col.g, col.b, 1.0 - k))


func _draw_numbers() -> void:
	for entry in numbers:
		var n: Dictionary = entry
		var k := clampf(float(n["t"]) / float(n["life"]), 0.0, 1.0)
		var col: Color = n["color"]
		var pos: Vector2 = n["pos"]
		var y := pos.y - 30.0 + float(n["rise"]) * (1.0 - (1.0 - k) * (1.0 - k))
		var alpha := 1.0 if k < 0.6 else clampf((1.0 - k) / 0.4, 0.0, 1.0)
		UiKit.draw_text_centered(self, str(n["text"]), pos.x + float(n["jitter"]), y, int(n["size"]), Color(col.r, col.g, col.b, alpha), true, true, 2, Color(0.03, 0.05, 0.09, alpha))
