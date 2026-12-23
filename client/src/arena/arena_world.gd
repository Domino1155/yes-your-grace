extends Node2D

const ActorScale := preload("res://src/core/actor_scale.gd")
## Combat arena environment drawn in world space: stone floor, arena walls,
## six buff pedestals and the training dummies. All state is read from the
## arena controller (arena.gd), so this script never changes combat state.

var arena: Node = null
var time := 0.0


func bind(arena_node: Node) -> void:
	arena = arena_node


func _process(delta: float) -> void:
	if arena != null and arena.is_paused():
		return
	time += delta
	queue_redraw()


func _draw() -> void:
	if arena == null:
		return
	var w := float(arena.arena_width)
	var h := float(arena.arena_height)
	var gy := float(arena.ground_y)
	_draw_back_wall(w, gy)
	_draw_floor(w, gy, h)
	_draw_side_pillars(w, gy)
	for pedestal in arena.pedestals:
		_draw_pedestal(pedestal)
	for view in arena.dummy_views:
		_draw_dummy(view)


func _h(a: int, b: int) -> int:
	return (a * 73856093 ^ b * 19349663) & 0x7fffffff


func _draw_back_wall(w: float, gy: float) -> void:
	# Ruined stone balustrade behind the floor so the arena reads as a courtyard.
	# Taller than the actors (a hero is ~65 px at 1x) for the Metal Slug feel.
	var y := gy - 40.0
	draw_rect(Rect2(0, y + 18, w, 22), Color(0.06, 0.1, 0.18, 0.55))
	var x := 20.0
	var i := 0
	while x < w - 40.0:
		# Leave gaps around the pedestal stand (first 420 px) for clarity.
		if x > 420.0 or i % 2 == 0:
			draw_rect(Rect2(x, y + 4, 12, 20), Color("243553"))
			draw_rect(Rect2(x, y + 4, 12, 2), Color("4a6590"))
			draw_rect(Rect2(x - 3, y, 18, 5), Color("2f4669"))
			draw_rect(Rect2(x - 3, y, 18, 1), Color("6f8bb2"))
		x += 68.0
		i += 1


func _draw_floor(w: float, gy: float, h: float) -> void:
	draw_rect(Rect2(0, gy, w, h - gy), Color("14213a"))
	draw_rect(Rect2(0, gy, w, 2), Color("8aa2c0"))
	draw_rect(Rect2(0, gy + 2, w, 2), Color("46628f"))
	draw_rect(Rect2(0, gy + 4, w, 4), Color("1d2f4f"))
	# Flagstone joints.
	var row := 0
	var y := gy + 8.0
	while y < h:
		draw_rect(Rect2(0, y, w, 1), Color("0d1830"))
		var offset := 22.0 if row % 2 == 1 else 0.0
		var sx := offset
		while sx < w:
			draw_rect(Rect2(sx, y + 1, 1, 11), Color("0d1830"))
			if _h(int(sx), row + 7) % 6 == 0:
				draw_rect(Rect2(sx + 3, y + 3, 16, 6), Color("1a2a48"))
			sx += 44.0
		y += 12.0
		row += 1
	# Center emblem.
	var cx := w * 0.5
	draw_rect(Rect2(cx - 26, gy + 5, 52, 2), Color("2b4264"))
	draw_rect(Rect2(cx - 18, gy + 7, 36, 2), Color("2b4264"))
	UiKit.draw_pixel_diamond(self, Vector2(cx, gy + 6), Color("3f5a80"), 3)


func _draw_side_pillars(w: float, gy: float) -> void:
	# Tall ruined columns with banners and a torch brazier on top.
	for side in [0, 1]:
		var x := 0.0 if side == 0 else w - 40.0
		draw_rect(Rect2(x, gy - 178, 40, 178), Color("22344f"))
		draw_rect(Rect2(x, gy - 178, 3, 178), Color("0d1a2e") if side == 0 else Color("3f5a80"))
		draw_rect(Rect2(x + 36, gy - 178, 4, 178), Color("3f5a80") if side == 0 else Color("0d1a2e"))
		# Plinth and capital.
		draw_rect(Rect2(x - 4, gy - 14, 48, 14), Color("1b2c48"))
		draw_rect(Rect2(x - 4, gy - 14, 48, 2), Color("3f5a80"))
		draw_rect(Rect2(x - 4, gy - 186, 48, 9), Color("4a6590"))
		draw_rect(Rect2(x - 4, gy - 186, 48, 2), Color("8aa2c0"))
		# Carved bands.
		for band in 5:
			draw_rect(Rect2(x + 3, gy - 158 + band * 32, 34, 3), Color("182944"))
		# Banner.
		var banner_col := Color("7c1f2b") if side == 0 else Color("1f4a7c")
		draw_rect(Rect2(x + 8, gy - 158, 24, 56), banner_col)
		draw_rect(Rect2(x + 8, gy - 158, 24, 3), Color("e2b85b"))
		draw_rect(Rect2(x + 8, gy - 158, 3, 56), banner_col.darkened(0.3))
		UiKit.draw_pixel_diamond(self, Vector2(x + 20, gy - 132), Color("e2b85b"), 5)
		draw_rect(Rect2(x + 14, gy - 102, 12, 8), banner_col.darkened(0.3))
		# Torch brazier on top.
		var fx := x + 20.0
		var fy := gy - 198.0
		var flick := int(time * 9.0 + (side * 3)) % 3
		draw_circle(Vector2(fx, fy), 26.0, Color(1.0, 0.6, 0.25, 0.10))
		draw_rect(Rect2(fx - 8, fy - 4, 16, 13), Color("1a2438"))
		draw_rect(Rect2(fx - 8, fy - 4, 16, 2), Color("5a7096"))
		draw_rect(Rect2(fx - 6, fy - 20, 12, 16), Color("e2662a"))
		draw_rect(Rect2(fx - 3, fy - 28 + flick, 6, 11), Color("ff9b3d"))
		draw_rect(Rect2(fx - 2, fy - 16, 4, 9), Color("ffd27a"))


func _draw_pedestal(p: Dictionary) -> void:
	var x := float(p["x"])
	var y := float(p["y"])
	var col: Color = p["color"]
	var ready: bool = float(p["cooldown"]) <= 0.0
	var big := 28.0
	# Plinth (waist-high stone stand).
	draw_rect(Rect2(x - 15, y - 5, 30, 5), Color("0d1830"))
	draw_rect(Rect2(x - 13, y - 11, 26, 7), Color("2f4669"))
	draw_rect(Rect2(x - 13, y - 11, 26, 2), Color("8aa2c0"))
	draw_rect(Rect2(x - 8, y - 17, 16, 6), Color("3a4d6b"))
	draw_rect(Rect2(x - 8, y - 17, 16, 2), Color("6f8bb2"))
	# Crystal.
	var bob := roundf(sin(time * 2.2 + x * 0.05) * 2.0)
	var cy := y - 40.0 + bob
	var crystal_col := col if ready else Color("3a4d6b")
	if ready:
		draw_circle(Vector2(x, cy), big, Color(col.r, col.g, col.b, 0.10))
		UiKit.draw_pixel_diamond(self, Vector2(x, cy), crystal_col, 8)
		UiKit.draw_pixel_diamond(self, Vector2(x, cy), crystal_col.lightened(0.35), 4)
		draw_rect(Rect2(x - 1, cy - 1, 2, 2), Color("fff6dc"))
	else:
		UiKit.draw_pixel_diamond(self, Vector2(x, cy), crystal_col, 6)
		UiKit.draw_pixel_diamond(self, Vector2(x, cy + 1), Color("1a2740"), 3)
	# Faint beam when the hero stands in range.
	if bool(p.get("in_range", false)):
		draw_rect(Rect2(x - 1, cy + 10, 2, y - cy - 24), Color(col.r, col.g, col.b, 0.35))
		# Range marker on the floor.
		var ring := float(arena.pedestal_range)
		draw_rect(Rect2(x - ring, y - 1, ring * 2.0, 1), Color(col.r, col.g, col.b, 0.35))

	# Labels: staggered in two rows so names never collide.
	var index := int(p.get("index", 0))
	var label_y := y - 78.0 if index % 2 == 0 else y - 92.0
	var name_col := col.lightened(0.25) if ready else UiKit.COLOR_MUTED
	if bool(p.get("in_range", false)) or bool(p.get("hovered", false)):
		name_col = Color("fff6dc")
	var label := str(p["name"]).to_upper()
	UiKit.draw_text_centered(self, label, x, label_y, 8, name_col, true, true)
	# The F prompt only appears on the nearest pedestal in range (F picks it).
	var show_prompt: bool = bool(p.get("in_range", false)) and _is_nearest_in_range(p)
	if show_prompt:
		if ready:
			var key := Settings.binding_label("interact")
			UiKit.draw_text_centered(self, "%s: TAKE" % key, x, y - 68.0 if index % 2 == 0 else y - 82.0, 8, UiKit.COLOR_GOLD_LIGHT, false, true)
		else:
			UiKit.draw_text_centered(self, "WAIT %.1f" % float(p["cooldown"]), x, y - 68.0 if index % 2 == 0 else y - 82.0, 8, UiKit.COLOR_MUTED, false, true)


func _is_nearest_in_range(p: Dictionary) -> bool:
	if arena.hero == null:
		return false
	var best: Dictionary = {}
	var best_dx := INF
	for q in arena.pedestals:
		if not bool(q.get("in_range", false)):
			continue
		var dx := absf(arena.hero.position.x - float(q["x"]))
		if dx < best_dx:
			best_dx = dx
			best = q
	return best == p


func _draw_dummy(view: Dictionary) -> void:
	var c: Combatant = view["c"]
	var x := roundf(c.position.x)
	var y := roundf(c.position.y)
	var role := str(view["role"])
	# The dummy is drawn DUMMY_VISUAL_SCALE times bigger than its hurtbox
	# (body_size) so it matches the big world next to the 1x actors.
	var vs := ActorScale.DUMMY_VISUAL_SCALE
	var half_w := c.body_size.x * 0.5 * vs
	var tall := c.body_size.y * vs
	var tall0 := c.body_size.y
	var top0 := -tall0
	var is_sparring := role == "sparring"
	var dead := not c.alive
	var flash := clampf(c.hit_flash / 0.14, 0.0, 1.0)
	var frozen := c.is_frozen()
	var stunned := c.is_stunned()

	# Ground shadow.
	draw_rect(Rect2(x - half_w - 2, y - 2, half_w * 2.0 + 4, 3), Color(0.02, 0.04, 0.08, 0.55))

	if dead:
		# Broken dummy remains and respawn countdown (in dummy units).
		draw_set_transform(Vector2(x, y), 0.0, Vector2(vs, vs))
		draw_rect(Rect2(-10, -6, 20, 4), Color("3b2a20"))
		draw_rect(Rect2(-3, -10, 6, 5), Color("4a3527"))
		draw_rect(Rect2(6, -5, 8, 3), Color("2a1d16"))
		if is_sparring:
			draw_rect(Rect2(-16, -2, 12, 2), Color("5b2a2a"))
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		var respawn_in := float(view.get("respawn_in", 0.0))
		UiKit.draw_text_centered(self, "RESPAWN %.1f" % maxf(respawn_in, 0.0), x, y - tall - 12.0, 8, UiKit.COLOR_MUTED, false, true)
		return

	var body_col := Color("8a5f3f") if not is_sparring else Color("7a4a4a")
	var body_lit := Color("b9844f") if not is_sparring else Color("a86565")
	var body_dark := Color("4a3222") if not is_sparring else Color("3e2222")
	var pad_col := Color("c9c2a8") if not is_sparring else Color("d8c7a0")

	# Body geometry is drawn in dummy units relative to the feet, scaled by vs.
	draw_set_transform(Vector2(x, y), 0.0, Vector2(vs, vs))
	# Post and base.
	draw_rect(Rect2(-7, -5, 14, 5), body_dark)
	draw_rect(Rect2(-7, -5, 14, 1), body_lit)
	draw_rect(Rect2(-3, top0 + 10, 6, tall0 - 14), body_col)
	draw_rect(Rect2(-3, top0 + 10, 2, tall0 - 14), body_lit)
	# Crossbar arms.
	draw_rect(Rect2(-11, top0 + 14, 22, 4), body_col)
	draw_rect(Rect2(-11, top0 + 14, 22, 1), body_lit)
	# Padded head.
	draw_rect(Rect2(-8, top0 + 1, 16, 10), pad_col)
	draw_rect(Rect2(-8, top0 + 1, 16, 2), pad_col.lightened(0.2))
	draw_rect(Rect2(-8, top0 + 9, 16, 2), Color("8f8a74"))
	# Face mark: target rings for the passive dummy, angry stripe for the sparring one.
	if is_sparring:
		draw_rect(Rect2(-5, top0 + 4, 3, 2), Color("7c1f2b"))
		draw_rect(Rect2(2, top0 + 4, 3, 2), Color("7c1f2b"))
		draw_rect(Rect2(-3, top0 + 7, 6, 1), Color("7c1f2b"))
	else:
		draw_rect(Rect2(-4, top0 + 3, 8, 6), Color("8a5f3f"))
		draw_rect(Rect2(-2, top0 + 4, 4, 4), Color("e2b85b"))
		draw_rect(Rect2(-1, top0 + 5, 2, 2), Color("7c1f2b"))

	if is_sparring:
		# Padded belt and the swinging stick.
		draw_rect(Rect2(-6, -26, 12, 5), Color("7c1f2b"))
		draw_rect(Rect2(-6, -26, 12, 1), Color("c05050"))
		var face := int(view.get("face", -1))
		var winding := bool(view.get("winding", false))
		var windup := float(view.get("windup", 0.0))
		var windup_total := maxf(0.01, float(view.get("windup_total", 0.55)))
		var swing_progress := 0.0
		if winding:
			swing_progress = clampf(1.0 - windup / windup_total, 0.0, 1.0)
		var stick_col := Color("d8c7a0")
		var arm_x := face * 7.0
		var arm_y := -28.0
		if winding:
			# Telegraph: the stick rises behind the dummy's head.
			var tip := Vector2(arm_x - face * (6.0 + swing_progress * 8.0), arm_y - 18.0 - swing_progress * 14.0)
			draw_line(Vector2(arm_x, arm_y), tip, stick_col, 3.0)
			draw_rect(Rect2(tip.x - 3, tip.y - 3, 6, 6), Color("b0603a"))
			# Warning flash bar above the head.
			draw_rect(Rect2(-14, top0 - 10, 28, 3), Color("3a1a1a"))
			draw_rect(Rect2(-14, top0 - 10, 28.0 * swing_progress, 3), Color("ff7c5a"))
		else:
			var rest_tip := Vector2(arm_x + face * 10.0, arm_y - 6.0 + sin(time * 2.0 + x) * 1.0)
			draw_line(Vector2(arm_x, arm_y), rest_tip, stick_col, 3.0)
			draw_rect(Rect2(rest_tip.x - 3, rest_tip.y - 3, 6, 6), Color("b0603a"))

	# Hit reaction flash.
	if flash > 0.0:
		draw_rect(Rect2(-half_w / vs, top0 - 1, half_w * 2.0 / vs, tall0 + 1), Color(1.0, 1.0, 1.0, 0.55 * flash))
	# Frozen ice block.
	if frozen:
		var hw0 := half_w / vs
		draw_rect(Rect2(-hw0 - 2, top0 - 3, hw0 * 2.0 + 4, tall0 + 4), Color(0.55, 0.82, 1.0, 0.42))
		draw_rect(Rect2(-hw0 - 2, top0 - 3, hw0 * 2.0 + 4, 2), Color(0.86, 0.96, 1.0, 0.85))
		draw_rect(Rect2(-hw0 - 2, top0 - 3, 2, tall0 + 4), Color(0.86, 0.96, 1.0, 0.7))
		draw_rect(Rect2(hw0, top0 - 3, 2, tall0 + 4), Color(0.5, 0.74, 0.95, 0.8))
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

	if stunned:
		for i in 3:
			var a := time * 5.0 + i * TAU / 3.0
			var sx := roundf(x + cos(a) * 16.0)
			var sy := roundf(y - tall - 8.0 + sin(a) * 4.0)
			draw_rect(Rect2(sx - 1, sy - 1, 3, 3), Color("ffe28a"))

	# Shield bubble on the dummy (if any).
	if c.status.shield_pool > 0.0:
		draw_arc(Vector2(x, y - tall * 0.5), half_w + 12.0, 0.0, TAU, 24, Color(1.0, 0.84, 0.4, 0.75), 2.0)

	# Overhead bar: HP, shield, status icons.
	var bar_w := 44.0
	var bar_x := x - bar_w * 0.5
	var bar_y := y - tall - 16.0
	draw_rect(Rect2(bar_x - 1, bar_y - 1, bar_w + 2, 6), Color("070d18"))
	draw_rect(Rect2(bar_x, bar_y, bar_w, 4), Color("2b1a1a"))
	var ratio := clampf(c.stats.hp / maxf(1.0, c.stats.max_hp()), 0.0, 1.0)
	var hp_col := Color("e05a5a") if is_sparring else Color("d0764a")
	draw_rect(Rect2(bar_x, bar_y, roundf(bar_w * ratio), 4), hp_col)
	draw_rect(Rect2(bar_x, bar_y, roundf(bar_w * ratio), 1), hp_col.lightened(0.3))
	if c.status.shield_pool > 0.0:
		var s_ratio := clampf(c.status.shield_pool / maxf(1.0, c.stats.max_hp()), 0.0, 1.0)
		draw_rect(Rect2(bar_x, bar_y, roundf(bar_w * s_ratio), 1), Color("ffe28a"))
	UiKit.draw_text_centered(self, str(view.get("name", c.display_name)).to_upper(), x, bar_y - 11.0, 8, UiKit.COLOR_TEXT, false, true)
	if is_sparring and not c.is_frozen() and not c.is_stunned():
		var swing_left := c.cooldown_of("dummy_swing")
		if swing_left > 0.0 and swing_left < 0.6:
			UiKit.draw_text_centered(self, "READY", x, bar_y - 21.0, 8, Color("ffb27a"), false, true)
