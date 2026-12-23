extends "res://src/arena/arena_world.gd"

## Mission 1 "Bandit Territory" playable slice environment, drawn in world
## space: a moonlit forest road with bandit camp props (tents, watch post,
## banners, campfire) and the practice targets. Reuses the dummy drawing from
## the arena world so target feedback (HP bars, freeze, shield, telegraphs) is
## identical. All state is read from the mission controller.
##
## Phase 4 adds the bandit camp (x 1650 - 2560) and the world-space overlays:
## enemy name tags and HP bars, attack telegraph markers and ground rings,
## Rallying Cry buff auras, rope HP bars over captured civilians, the
## interaction prompt on freed civilians and reward sparkles.

const SKY_STARS_COLOR := Color("c9d6e8")
const TerrainView := preload("res://src/mission/terrain_view.gd")
const VfxKit := preload("res://src/core/vfx_kit.gd")


## Phase 6 assets (full mission layout): parallax sky/far/mid/foreground tiles
## and one baked strip per section, all under res://assets/sprites/world/m1/.
const M1_DIR := "res://assets/sprites/world/m1/"
var _m1_ready := false
var _m1_scene: Dictionary = {}
var _m1_sections: Array = []
var _m1_tex: Dictionary = {}
var _m1_sky: Texture2D = null
var _m1_far: Texture2D = null
var _m1_mid: Texture2D = null
var _m1_fg: Texture2D = null


func _draw() -> void:
	if arena == null:
		return
	if arena.has_method("is_full_layout") and arena.is_full_layout():
		_draw_full()
		return
	var w := float(arena.mission_width)
	var gy := float(arena.ground_y)
	_draw_sky(w)
	_draw_moon(Vector2(w * 0.72, 62.0))
	_draw_far_forest(w, gy)
	_draw_camp_layer(w, gy)
	_draw_ground(w, gy, float(arena.arena_height))
	TerrainView.draw_all(self, arena.terrain, gy, time)
	for view in arena.dummy_views:
		_draw_dummy(view)
	_draw_foreground(w, gy)
	_draw_phase4_overlays()


func _draw_sky(w: float) -> void:
	draw_rect(Rect2(0, 0, w, 64), Color("07131b"))
	draw_rect(Rect2(0, 64, w, 62), Color("0a1b25"))
	draw_rect(Rect2(0, 126, w, 70), Color("0e2530"))
	draw_rect(Rect2(0, 196, w, 124), Color("123038"))
	# Stars.
	for i in range(70):
		var sx := float(_h(i, 3) % int(w))
		var sy := float(_h(i, 11) % 150)
		var tw := 0.45 + 0.35 * sin(time * 1.6 + float(i) * 1.7)
		draw_rect(Rect2(sx, sy, 1 + (1 if i % 3 == 0 else 0), 1 + (1 if i % 3 == 0 else 0)), Color(SKY_STARS_COLOR, tw * (1.0 - sy / 190.0)))


func _draw_moon(center: Vector2) -> void:
	draw_circle(center, 34.0, Color(0.75, 0.86, 0.95, 0.06))
	draw_circle(center, 22.0, Color(0.78, 0.88, 0.95, 0.10))
	draw_circle(center, 14.0, Color("e6e2c4"))
	draw_circle(center + Vector2(-4, -3), 3.0, Color("cfcaa8"))
	draw_circle(center + Vector2(5, 4), 2.0, Color("d4cfa9"))
	draw_circle(center + Vector2(2, -6), 1.5, Color("d8d3b0"))


func _draw_pine(x: float, base_y: float, height: float, col: Color, lit: Color) -> void:
	draw_rect(Rect2(x - 3, base_y - height * 0.2, 6, height * 0.2 + 3), Color("17120f"))
	var tiers := 4
	for i in tiers:
		var t := float(i) / float(tiers)
		var y0 := base_y - height + height * 0.68 * t
		var half := 5.0 + (height * 0.27) * t
		var pts := PackedVector2Array([Vector2(x, y0), Vector2(x + half, y0 + height * 0.32), Vector2(x - half, y0 + height * 0.32)])
		draw_colored_polygon(pts, col)
		draw_line(Vector2(x, y0), Vector2(x + half, y0 + height * 0.32), lit, 1.0)


func _draw_far_forest(w: float, gy: float) -> void:
	# Rolling far ridge.
	var x := 0.0
	while x < w:
		var ridge := 30.0 + float(_h(int(x) / 16, 5) % 34)
		draw_rect(Rect2(x, 252.0 - ridge, 16.0, ridge + 70.0), Color("0b2029"))
		x += 16.0
	# Far pines (dim, low contrast).
	x = 10.0
	var i := 0
	while x < w + 60.0:
		var h := 120.0 + float(_h(i, 17) % 60)
		_draw_pine(x, 268.0 + float(_h(i, 23) % 12), h, Color("0d2429"), Color("13343a"))
		x += 78.0 + float(_h(i, 29) % 46)
		i += 1
	# Near pines behind the road (tall: the actors are small).
	x = -24.0
	i = 0
	while x < w + 80.0:
		var near_h := 210.0 + float(_h(i, 41) % 90)
		_draw_pine(x, 320.0, near_h, Color("0a1d1e"), Color("173a36"))
		x += 150.0 + float(_h(i, 47) % 90)
		i += 1
	# Low mist band.
	draw_rect(Rect2(0, 286, w, 22), Color(0.42, 0.62, 0.62, 0.07))
	draw_rect(Rect2(0, 274, w, 12), Color(0.42, 0.62, 0.62, 0.04))


func _draw_camp_layer(w: float, gy: float) -> void:
	# Palisade stakes along the back of the road.
	var px := 60.0
	while px < w - 40.0:
		if int(px / 160.0) % 3 != 1:
			var sh := 46.0 + float(_h(int(px), 61) % 16)
			draw_rect(Rect2(px, gy - sh, 14, sh), Color("1b1410"))
			draw_rect(Rect2(px, gy - sh, 14, 3), Color("3a2a1e"))
			draw_rect(Rect2(px + 3, gy - sh - 5, 8, 5), Color("241a14"))
			draw_rect(Rect2(px + 3, gy - sh - 5, 8, 1), Color("4a3527"))
		px += 30.0
	# Signpost near the spawn.
	_draw_signpost(Vector2(212, gy))
	# Bandit tents.
	_draw_tent(Vector2(360, gy), 1.0)
	_draw_tent(Vector2(560, gy), 0.82)
	_draw_tent(Vector2(1150, gy), 0.92)
	_draw_tent(Vector2(1460, gy), 1.0)
	# Crates and barrels.
	_draw_crate(Vector2(452, gy), 26)
	_draw_crate(Vector2(480, gy - 22), 18)
	_draw_crate(Vector2(1008, gy), 24)
	# Watch post at the camp entrance.
	_draw_watch_post(Vector2(1560, gy))
	# Campfire.
	_draw_campfire(Vector2(782, gy))
	# Banner poles.
	_draw_banner(Vector2(286, gy))
	_draw_banner(Vector2(676, gy))
	_draw_banner(Vector2(1050, gy))
	_draw_banner(Vector2(1356, gy))
	# Phase 4 bandit camp beyond the practice targets: gate, tents, fire, banners.
	_draw_camp_gate(Vector2(1636, gy))
	_draw_banner(Vector2(1714, gy))
	_draw_tent(Vector2(1800, gy), 1.0)
	_draw_crate(Vector2(1886, gy), 26)
	_draw_campfire(Vector2(1960, gy))
	_draw_banner(Vector2(2036, gy))
	_draw_tent(Vector2(2085, gy), 0.9)
	_draw_watch_post(Vector2(2215, gy))
	_draw_crate(Vector2(2302, gy), 26)
	_draw_tent(Vector2(2372, gy), 1.05)
	_draw_banner(Vector2(2432, gy))
	_draw_banner(Vector2(2540, gy))


func _draw_camp_gate(at: Vector2) -> void:
	# Two tall torch posts marking the entrance to the bandit camp.
	for side in [-1.0, 1.0]:
		var px: float = at.x + float(side) * 34.0
		draw_rect(Rect2(px - 6, at.y - 108, 12, 108), Color("2c1d15"))
		draw_rect(Rect2(px - 6, at.y - 108, 3, 108), Color("5a3c28"))
		draw_rect(Rect2(px - 8, at.y - 112, 16, 6), Color("1b1410"))
		var flick: float = 0.5 + 0.5 * sin(time * 11.0 + px * 0.3)
		draw_circle(Vector2(px, at.y - 126), 20.0, Color(1.0, 0.6, 0.25, 0.10 + 0.06 * flick))
		draw_rect(Rect2(px - 5, at.y - 132, 10, 18), Color("e2662a"))
		draw_rect(Rect2(px - 2, at.y - 140 - roundf(flick * 3.0), 4, 12), Color("ffd27a"))
	# Cross beam with a warning banner.
	draw_rect(Rect2(at.x - 44, at.y - 100, 88, 6), Color("3b271d"))
	draw_rect(Rect2(at.x - 44, at.y - 100, 88, 2), Color("6c4630"))
	draw_rect(Rect2(at.x - 20, at.y - 94, 40, 18), Color("7c1f2b"))
	draw_rect(Rect2(at.x - 20, at.y - 94, 40, 2), Color("e2b85b"))
	UiKit.draw_pixel_diamond(self, Vector2(at.x, at.y - 85), Color("e2b85b"), 4)


func _draw_signpost(at: Vector2) -> void:
	draw_rect(Rect2(at.x - 3, at.y - 72, 6, 72), Color("3b271d"))
	draw_rect(Rect2(at.x - 3, at.y - 72, 2, 72), Color("6c4630"))
	draw_rect(Rect2(at.x - 44, at.y - 80, 88, 26), Color("6c4630"))
	draw_rect(Rect2(at.x - 44, at.y - 80, 88, 2), Color("8a5a3a"))
	draw_rect(Rect2(at.x - 44, at.y - 56, 88, 2), Color("3b271d"))
	UiKit.draw_text_centered(self, "DREADMAW", at.x, at.y - 73, 8, UiKit.COLOR_PARCHMENT, true, false)


func _draw_tent(at: Vector2, scale_k: float) -> void:
	var half := 68.0 * scale_k
	var tall := 98.0 * scale_k
	var canvas := Color("3a2c33")
	var lit := Color("5c444d")
	var dark := Color("1c1418")
	# Back shadow.
	draw_rect(Rect2(at.x - half, at.y - 4, half * 2.0, 4), Color(0.02, 0.04, 0.06, 0.5))
	# Canvas triangle.
	var tri := PackedVector2Array([Vector2(at.x, at.y - tall), Vector2(at.x + half, at.y), Vector2(at.x - half, at.y)])
	draw_colored_polygon(tri, canvas)
	draw_line(Vector2(at.x, at.y - tall), Vector2(at.x + half, at.y), lit, 3.0)
	draw_line(Vector2(at.x, at.y - tall), Vector2(at.x - half, at.y), dark, 3.0)
	# Opening.
	var door := PackedVector2Array([Vector2(at.x, at.y - tall * 0.62), Vector2(at.x + half * 0.34, at.y), Vector2(at.x - half * 0.34, at.y)])
	draw_colored_polygon(door, Color("110c10"))
	# Bandit cloth band.
	draw_rect(Rect2(at.x - half * 0.62, at.y - tall * 0.34, half * 1.24, 9), Color("7c1f2b"))
	draw_rect(Rect2(at.x - half * 0.62, at.y - tall * 0.34, half * 1.24, 2), Color("b03440"))
	UiKit.draw_pixel_diamond(self, Vector2(at.x, at.y - tall * 0.34 + 5), Color("e2b85b"), 4)
	# Pole tip.
	draw_rect(Rect2(at.x - 2, at.y - tall - 12, 4, 13), Color("6c4630"))


func _draw_crate(at: Vector2, size_px: float) -> void:
	var half := size_px * 0.5
	draw_rect(Rect2(at.x - half, at.y - size_px, size_px, size_px), Color("5a3c26"))
	draw_rect(Rect2(at.x - half, at.y - size_px, size_px, 3), Color("8a5f3f"))
	draw_rect(Rect2(at.x - half, at.y - 3, size_px, 3), Color("33220f"))
	draw_line(Vector2(at.x - half, at.y - size_px), Vector2(at.x + half, at.y), Color("3f2a18"), 2.0)
	draw_line(Vector2(at.x + half, at.y - size_px), Vector2(at.x - half, at.y), Color("3f2a18"), 2.0)
	draw_rect(Rect2(at.x - half, at.y - size_px * 0.5 - 2, size_px, 4), Color("6a4a2c"))


func _draw_watch_post(at: Vector2) -> void:
	var wood := Color("3b271d")
	var wood_lit := Color("6c4630")
	var wood_dark := Color("221610")
	# Tall legs.
	draw_rect(Rect2(at.x - 34, at.y - 126, 7, 126), wood)
	draw_rect(Rect2(at.x - 34, at.y - 126, 2, 126), wood_lit)
	draw_rect(Rect2(at.x + 27, at.y - 126, 7, 126), wood)
	draw_rect(Rect2(at.x + 27, at.y - 126, 2, 126), wood_lit)
	draw_line(Vector2(at.x - 27, at.y - 34), Vector2(at.x + 27, at.y - 88), wood_dark, 4.0)
	draw_line(Vector2(at.x + 27, at.y - 34), Vector2(at.x - 27, at.y - 88), wood_dark, 4.0)
	# Platform and rail.
	draw_rect(Rect2(at.x - 44, at.y - 134, 88, 8), wood)
	draw_rect(Rect2(at.x - 44, at.y - 134, 88, 2), wood_lit)
	draw_rect(Rect2(at.x - 44, at.y - 150, 4, 16), wood)
	draw_rect(Rect2(at.x + 40, at.y - 150, 4, 16), wood)
	draw_rect(Rect2(at.x - 44, at.y - 150, 88, 4), wood_lit)
	# Roof.
	var roof := PackedVector2Array([Vector2(at.x, at.y - 204), Vector2(at.x + 54, at.y - 154), Vector2(at.x - 54, at.y - 154)])
	draw_colored_polygon(roof, Color("2a2a3a"))
	draw_line(Vector2(at.x, at.y - 204), Vector2(at.x + 54, at.y - 154), Color("4a4a64"), 3.0)
	draw_line(Vector2(at.x, at.y - 204), Vector2(at.x - 54, at.y - 154), Color("171724"), 3.0)
	# Lookout brazier.
	draw_rect(Rect2(at.x + 20, at.y - 158, 3, 24), wood_lit)
	draw_rect(Rect2(at.x + 15, at.y - 166, 12, 10), Color("e2662a"))
	draw_rect(Rect2(at.x + 19, at.y - 174, 4, 10), Color("ffd27a"))
	draw_circle(Vector2(at.x + 21, at.y - 164), 20.0, Color(1.0, 0.6, 0.25, 0.10))
	# Ladder rungs.
	for r in range(5):
		draw_rect(Rect2(at.x + 2, at.y - 22 - r * 22, 22, 3), wood_lit)


func _draw_campfire(at: Vector2) -> void:
	var flick := int(time * 10.0) % 3
	draw_circle(Vector2(at.x, at.y - 20), 66.0, Color(1.0, 0.56, 0.22, 0.09))
	draw_circle(Vector2(at.x, at.y - 16), 38.0, Color(1.0, 0.6, 0.25, 0.12))
	# Stones.
	for i in range(6):
		var sx := at.x - 25.0 + float(i) * 9.0
		draw_rect(Rect2(sx, at.y - 7, 8, 7), Color("4a5560"))
		draw_rect(Rect2(sx, at.y - 7, 8, 2), Color("77838f"))
	# Logs.
	draw_line(Vector2(at.x - 18, at.y - 5), Vector2(at.x + 14, at.y - 16), Color("3b271d"), 5.0)
	draw_line(Vector2(at.x + 18, at.y - 5), Vector2(at.x - 14, at.y - 16), Color("2a1c14"), 5.0)
	# Flames.
	draw_rect(Rect2(at.x - 10, at.y - 32, 20, 25), Color("e2662a"))
	draw_rect(Rect2(at.x - 7, at.y - 48 - flick, 14, 24), Color("ff9b3d"))
	draw_rect(Rect2(at.x - 4, at.y - 36, 8, 18), Color("ffd27a"))
	draw_rect(Rect2(at.x + 7, at.y - 52, 4, 5), Color("ff9b3d", 0.8))
	draw_rect(Rect2(at.x - 11, at.y - 60 - flick, 3, 4), Color("ff9b3d", 0.7))


func _draw_banner(at: Vector2) -> void:
	draw_rect(Rect2(at.x - 3, at.y - 150, 6, 150), Color("3b271d"))
	draw_rect(Rect2(at.x - 3, at.y - 150, 2, 150), Color("6c4630"))
	draw_rect(Rect2(at.x - 5, at.y - 154, 10, 5), Color("6c4630"))
	draw_rect(Rect2(at.x - 20, at.y - 144, 40, 58), Color("7c1f2b"))
	draw_rect(Rect2(at.x - 20, at.y - 144, 40, 3), Color("e2b85b"))
	draw_rect(Rect2(at.x - 20, at.y - 144, 3, 58), Color("5a1620"))
	UiKit.draw_pixel_diamond(self, Vector2(at.x, at.y - 118), Color("e2b85b"), 6)
	var wave := roundf(sin(time * 3.0 + at.x * 0.05) * 2.0)
	draw_rect(Rect2(at.x - 15 + wave, at.y - 86, 13, 9), Color("5a1620"))
	draw_rect(Rect2(at.x + 2 + wave, at.y - 86, 13, 9), Color("5a1620"))


func _draw_ground(w: float, gy: float, h: float) -> void:
	# Forest floor.
	draw_rect(Rect2(0, gy, w, h - gy), Color("14241d"))
	draw_rect(Rect2(0, gy, w, 2), Color("6f9a58"))
	draw_rect(Rect2(0, gy + 2, w, 2), Color("3d6142"))
	draw_rect(Rect2(0, gy + 4, w, 3), Color("1d3527"))
	# Dirt road band with pebbles and roots.
	draw_rect(Rect2(0, gy + 11, w, 9), Color("2a2118"))
	draw_rect(Rect2(0, gy + 11, w, 1), Color("3c3022"))
	var x := 6.0
	var i := 0
	while x < w:
		if _h(i, 71) % 5 == 0:
			draw_rect(Rect2(x, gy + 13 + float(_h(i, 73) % 5), 4, 2), Color("43372a"))
		if _h(i, 79) % 9 == 0:
			draw_rect(Rect2(x, gy + 24 + float(_h(i, 83) % 10), 6, 3), Color("0e1c17"))
		x += 26.0
		i += 1
	# Grass tufts along the road edge.
	x = 14.0
	i = 0
	while x < w:
		var tall := 4 + _h(i, 89) % 4
		draw_rect(Rect2(x, gy - 3, 2, tall), Color("4c7a4c"))
		draw_rect(Rect2(x + 4, gy - 2, 2, tall - 1), Color("3d6142"))
		draw_rect(Rect2(x - 4, gy - 1, 2, tall - 2), Color("35563c"))
		if _h(i, 97) % 11 == 0:
			draw_rect(Rect2(x + 2, gy - 6, 2, 2), Color("e2b85b"))
			draw_rect(Rect2(x + 1, gy - 5, 1, 1), Color("fff6dc"))
		x += 38.0 + float(_h(i, 101) % 26)
		i += 1


func _draw_foreground(w: float, gy: float) -> void:
	# Dark fern silhouettes at the very bottom edge (below the action line).
	for i in range(26):
		var fx := float(_h(i, 131) % int(w))
		var base := gy + 34.0
		for side in [-1, 1]:
			var pts := PackedVector2Array([
				Vector2(fx, base),
				Vector2(fx + float(side) * 12.0, base - 10.0),
				Vector2(fx + float(side) * 18.0, base - 2.0),
			])
			draw_colored_polygon(pts, Color(0.02, 0.05, 0.05, 0.85))
		draw_rect(Rect2(fx - 1, base - 12, 2, 12), Color(0.02, 0.05, 0.05, 0.85))


# ---------------------------------------------------------------------------
# Phase 4 overlays: bandit camp, captives, telegraphs
# ---------------------------------------------------------------------------

func _draw_phase4_overlays() -> void:
	if arena == null:
		return
	var gy := float(arena.ground_y)
	for st in arena.enemies:
		var c: Combatant = st["c"]
		if not c.alive:
			continue
		var spr: Dictionary = (st["def"] as Dictionary).get("sprite", {})
		var vis_h := maxf(48.0, float(spr.get("visualHeight", 64.0)) * ActorScale.SCALE)
		_draw_enemy_overlay(st, c, c.position.x, c.position.y - vis_h - 10.0, c.position.y)
	if arena.civilian_mgr != null:
		for rec in arena.civilian_mgr.civilians:
			_draw_civilian_overlay(rec, float(rec["x"]), float(rec["y"]), gy)


func _enemy_tint(enemy_id: String) -> Color:
	match enemy_id:
		"bandit_commander":
			return Color("ffd76a")
		"bandit_brute":
			return Color("f08a4a")
		"bandit_archer":
			return Color("cfe08a")
		"merc_halberdier":
			return Color("a9c6ee")
		"merc_crossbowman":
			return Color("f0c27a")
	return Color("e2b85b")


func _draw_enemy_overlay(st: Dictionary, c: Combatant, x: float, bar_y: float, gy: float) -> void:
	var enemy_id := str(st["enemyId"])
	var tier := str(st["tier"])
	if tier == "boss":
		# Boss: the HUD draws the named boss bar; here only the ground
		# telegraphs (slam / whirlwind rings, charge lane, flask landing zone)
		# and the "staggered" cue are drawn.
		_draw_boss_overlay(st, c, x, gy)
		return
	var tint := _enemy_tint(enemy_id)
	# Rallying Cry (or any buff) aura: pulsing gold arc behind the feet + pip.
	if not c.buffs_debug().is_empty():
		var pulse := 0.5 + 0.5 * sin(time * 8.0)
		draw_arc(Vector2(x, gy - 2.0), 22.0, PI, TAU, 20, Color(1.0, 0.84, 0.42, 0.45 + 0.35 * pulse), 2.0)
		UiKit.draw_pixel_diamond(self, Vector2(x + 26.0, bar_y + 2.0), Color("ffd76a"), 3)
	# HP bar.
	var w := 46.0
	if enemy_id == "bandit_brute":
		w = 64.0
	elif enemy_id == "bandit_commander" or enemy_id == "merc_halberdier":
		w = 58.0
	elif enemy_id == "merc_crossbowman":
		w = 50.0
	var bx := x - w * 0.5
	var ratio := clampf(c.stats.hp / maxf(1.0, c.stats.max_hp()), 0.0, 1.0)
	draw_rect(Rect2(bx - 1.0, bar_y - 1.0, w + 2.0, 6.0), Color(0.03, 0.05, 0.09, 0.85))
	var fill := Color("e05a4a") if tier == "elite" else Color("d9703a")
	if c.is_frozen():
		fill = Color("7fc8ea")
	draw_rect(Rect2(bx, bar_y, w * ratio, 4.0), fill)
	draw_rect(Rect2(bx, bar_y, w * ratio, 1.0), Color(1.0, 0.88, 0.66, 0.7))
	if c.is_frozen():
		UiKit.draw_pixel_diamond(self, Vector2(bx - 7.0, bar_y + 2.0), Color("9fe2ff"), 3)
	elif c.is_stunned():
		UiKit.draw_pixel_diamond(self, Vector2(bx - 7.0, bar_y + 2.0), Color("ffe28a"), 3)
	# Name tag.
	var label := c.display_name.to_upper()
	if tier == "elite":
		label = "* " + label
	UiKit.draw_text_centered(self, label, x, bar_y - 12.0, 8, tint, true, true, 0, Color(0.02, 0.04, 0.07, 0.9), Vector2(1, 1))
	# Attack telegraph: warning diamond over the head and ground rings for specials.
	var state := str(st["state"])
	if state == EnemyAI.STATE_WINDUP:
		var prog := EnemyAI.telegraph_progress(st)
		var ability: Dictionary = st["attack"]
		var kind := str(ability.get("kind", ""))
		if kind == "aoe_self":
			var radius := float(ability.get("radius", 100.0))
			draw_set_transform(Vector2(x, gy - 2.0), 0.0, Vector2(1.0, 0.36))
			draw_circle(Vector2.ZERO, radius * prog, Color(1.0, 0.5, 0.22, 0.14))
			draw_arc(Vector2.ZERO, radius, 0.0, TAU, 40, Color(1.0, 0.55, 0.28, 0.5 + 0.35 * sin(time * 18.0)), 1.5)
			draw_arc(Vector2.ZERO, radius * maxf(0.05, prog), 0.0, TAU, 40, Color(1.0, 0.78, 0.42, 0.9), 2.5)
			draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		elif kind == "ally_buff":
			var rally_radius := float(ability.get("radius", 280.0))
			draw_set_transform(Vector2(x, gy - 2.0), 0.0, Vector2(1.0, 0.36))
			draw_arc(Vector2.ZERO, rally_radius, 0.0, TAU, 48, Color(1.0, 0.84, 0.42, 0.22 + 0.2 * prog), 1.5)
			draw_arc(Vector2.ZERO, rally_radius * maxf(0.05, prog), 0.0, TAU, 48, Color(1.0, 0.9, 0.55, 0.85), 2.5)
			draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		var special := kind == "aoe_self" or kind == "ally_buff"
		var mk_y := bar_y - 26.0
		var mk_a := 0.6 + 0.4 * prog
		UiKit.draw_pixel_diamond(self, Vector2(x, mk_y), Color(1.0, 0.72, 0.3, mk_a), 4 if special else 3)
		if special:
			UiKit.draw_text_centered(self, str(ability.get("name", "")).to_upper(), x, mk_y - 12.0, 8, Color(1.0, 0.82, 0.5), true, true, 0, Color(0.02, 0.04, 0.07, 0.9), Vector2(1, 1))


func _draw_civilian_overlay(rec: Dictionary, x: float, feet_y: float, gy: float) -> void:
	var top_y := feet_y - ActorScale.CIVILIAN_VISUAL_HEIGHT - 12.0
	var state := str(rec["state"])
	var phase := str(rec["phase"])
	if state == CivilianManager.STATE_TIED:
		# Rope HP bar: amber, turns orange as the rope weakens. The rope is the
		# only damageable part of a captured civilian.
		var mgr: CivilianManager = arena.civilian_mgr
		if mgr == null:
			return
		var w := 40.0
		var bx := x - w * 0.5
		var ratio := mgr.rope_hp_ratio(rec)
		draw_rect(Rect2(bx - 1.0, top_y - 1.0, w + 2.0, 6.0), Color(0.03, 0.05, 0.09, 0.85))
		draw_rect(Rect2(bx, top_y, w * ratio, 4.0), Color("ffd27a") if ratio > 0.35 else Color("e2703a"))
		draw_rect(Rect2(bx, top_y, w * ratio, 1.0), Color(1.0, 0.96, 0.85, 0.7))
		UiKit.draw_text_centered(self, "ROPE", x, top_y - 11.0, 8, Color("ffe2a8"), true, true, 0, Color(0.02, 0.04, 0.07, 0.9), Vector2(1, 1))
	elif phase == CivilianManager.PHASE_WAITING:
		# Interaction indicator: bouncing "F: RESCUE" plate and a chevron.
		var bob := roundf(sin(time * 4.0) * 2.0)
		var label := "%s: RESCUE" % Settings.binding_label("interact")
		var py := top_y - 14.0 + bob
		var pw := maxf(66.0, UiKit.text_size(label, 8, true).x + 16.0)
		draw_rect(Rect2(x - pw * 0.5 - 1.0, py - 1.0, pw + 2.0, 15.0), Color(0.02, 0.04, 0.07, 0.92))
		draw_rect(Rect2(x - pw * 0.5, py, pw, 13.0), Color("2b2213"))
		draw_rect(Rect2(x - pw * 0.5, py, pw, 1.0), Color("ffd76a"))
		draw_rect(Rect2(x - pw * 0.5, py + 12.0, pw, 1.0), Color("8a6a2c"))
		UiKit.draw_text_centered(self, label, x, py + 2.0, 8, Color("fff1c8"), true, false)
		var cy := py + 19.0
		draw_colored_polygon(PackedVector2Array([Vector2(x - 4.0, cy), Vector2(x + 4.0, cy), Vector2(x, cy + 5.0)]), Color("ffd76a"))
	elif phase == CivilianManager.PHASE_REWARDED:
		# Reward sparkle over the rescued civilian.
		var tw := 0.5 + 0.5 * sin(time * 5.0 + x * 0.1)
		UiKit.draw_pixel_diamond(self, Vector2(x + 18.0, top_y + 10.0), Color(1.0, 0.9, 0.6, 0.3 + 0.45 * tw), 2)
		UiKit.draw_pixel_diamond(self, Vector2(x - 22.0, top_y + 22.0), Color(1.0, 0.9, 0.6, 0.3 + 0.45 * (1.0 - tw)), 2)
		UiKit.draw_text_centered(self, "RESCUED", x, top_y - 4.0, 8, Color("ffe38f"), true, true, 0, Color(0.02, 0.04, 0.07, 0.9), Vector2(1, 1))


# ---------------------------------------------------------------------------
# Phase 6: full Mission 1 layout (layered parallax + section strips)
# ---------------------------------------------------------------------------

func _ensure_m1() -> void:
	if _m1_ready:
		return
	_m1_ready = true
	var path := M1_DIR + "m1_scene.json"
	if not FileAccess.file_exists(path):
		return
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not (parsed is Dictionary):
		return
	_m1_scene = parsed
	for key in ["sky", "far", "mid", "fg"]:
		var fname := str((_m1_scene.get("layers", {}) as Dictionary).get(key, ""))
		var tex: Texture2D = null
		if fname != "":
			var tp := M1_DIR + fname
			if ResourceLoader.exists(tp):
				tex = load(tp) as Texture2D
		match key:
			"sky": _m1_sky = tex
			"far": _m1_far = tex
			"mid": _m1_mid = tex
			"fg": _m1_fg = tex
	for sec in _m1_scene.get("sections", []):
		if not (sec is Dictionary):
			continue
		_m1_sections.append(sec)
		var tp2 := str(sec.get("texture", ""))
		if ResourceLoader.exists(tp2):
			_m1_tex[str(sec["id"])] = load(tp2) as Texture2D


func _draw_tiled(tex: Texture2D, tile: int, factor: float, cam_x: float, left: float, right: float) -> void:
	if tex == null or tile <= 0:
		return
	var shift := (factor - 1.0) * cam_x
	var x := floorf((left + shift) / float(tile)) * float(tile)
	var guard := 0
	while x < right + shift and guard < 40:
		draw_texture(tex, Vector2(x - shift, 0.0))
		x += float(tile)
		guard += 1


func _draw_full() -> void:
	if _is_fortress():
		_draw_full_fortress()
		return
	_ensure_m1()
	var cam_x := 320.0
	var zoom := 1.0
	if arena.camera != null:
		cam_x = arena.camera.get_screen_center_position().x
		zoom = arena.camera.zoom_level
	var half_w := 320.0 / maxf(0.5, zoom) + 12.0
	var left := cam_x - half_w
	var right := cam_x + half_w
	var layers: Dictionary = _m1_scene.get("parallax", {})
	_draw_tiled(_m1_sky, int(_m1_scene.get("skyTile", 640)), float(layers.get("sky", 0.06)), cam_x, left, right)
	# Distant fortress glow behind the final sections.
	var fx_x := 13240.0
	if fx_x > left - 400.0 and fx_x < right + 400.0:
		var pulse := 0.5 + 0.5 * sin(time * 1.3)
		draw_circle(Vector2(fx_x, 130.0), 130.0, Color(1.0, 0.42, 0.2, 0.05 + 0.02 * pulse))
	_draw_tiled(_m1_far, int(_m1_scene.get("farTile", 1024)), float(layers.get("far", 0.22)), cam_x, left, right)
	_draw_tiled(_m1_mid, int(_m1_scene.get("midTile", 1024)), float(layers.get("mid", 0.45)), cam_x, left, right)
	# Section strips in world space.
	for sec in _m1_sections:
		if float(sec["x1"]) < left - 4.0 or float(sec["x0"]) > right + 4.0:
			continue
		var tex: Texture2D = _m1_tex.get(str(sec["id"]), null)
		if tex != null:
			draw_texture(tex, Vector2(float(sec["x0"]), 0.0))
	_draw_m1_fires(left, right)
	_draw_full_world_objects(left, right)
	_draw_tiled(_m1_fg, int(_m1_scene.get("fgTile", 640)), float(layers.get("fg", 1.25)), cam_x, left, right)
	_draw_phase4_overlays()


## Production flame sprite for an m1_scene.json fire kind (Phase 8).
static func flame_sprite_for(kind: String) -> String:
	match kind:
		"campfire":
			return "flame_campfire"
		"brazier":
			return "flame_brazier"
		"torch":
			return "flame_torch"
	return "flame_small"


## Production pickup sprite for a world pickup kind (Phase 8).
static func pickup_sprite_for(kind: String) -> String:
	match kind:
		"potion":
			return "pickup_potion"
		"mana":
			return "pickup_mana"
		"future":
			return "pickup_future"
	return "pickup_buff"


func _draw_m1_fires(left: float, right: float) -> void:
	for f in _m1_scene.get("fires", []):
		if not (f is Dictionary):
			continue
		var fx := float(f.get("x", -9999.0))
		if fx < left - 40.0 or fx > right + 40.0:
			continue
		var fy := float(f.get("y", 320.0))
		var sz := float(f.get("size", 1.0))
		var kind := str(f.get("kind", "campfire"))
		var flick := 0.5 + 0.5 * sin(time * 9.0 + fx * 0.37)
		var glow_r := (34.0 if kind == "campfire" else 20.0) * sz + 6.0 * flick
		var glow_c := Color(1.0, 0.55, 0.22, 0.07 if kind == "campfire" else 0.06)
		draw_circle(Vector2(fx, fy - 12.0 * sz), glow_r, glow_c)
		draw_circle(Vector2(fx, fy - 8.0 * sz), glow_r * 0.5, Color(1.0, 0.62, 0.28, glow_c.a * 1.5))
		# Phase 8: production flame sprite loop (the glow above stays procedural light).
		if VfxKit.draw(self, flame_sprite_for(kind), Vector2(fx, fy + 1.0), time + fx * 0.11, {}):
			continue
		if kind == "campfire":
			draw_rect(Rect2(fx - 6.0 * sz, fy - 22.0 * sz - flick * 3.0, 12.0 * sz, 16.0 * sz), Color("e2661c"))
			draw_rect(Rect2(fx - 4.0 * sz, fy - 32.0 * sz - flick * 4.0, 8.0 * sz, 16.0 * sz), Color("ffab35"))
			draw_rect(Rect2(fx - 2.0 * sz, fy - 26.0 * sz - flick * 2.0, 4.0 * sz, 10.0 * sz), Color("ffe58a"))
			if int(time * 7.0 + fx) % 5 == 0:
				draw_rect(Rect2(fx + 5.0 * sz, fy - 38.0 * sz - flick * 8.0, 2.0, 2.0), Color(1.0, 0.72, 0.3, 0.8))
		elif kind == "torch":
			draw_rect(Rect2(fx - 3.0, fy - 12.0 - flick * 2.0, 6.0, 10.0), Color("e2661c"))
			draw_rect(Rect2(fx - 2.0, fy - 17.0 - flick * 3.0, 4.0, 8.0), Color("ffd27a"))
		else:
			draw_rect(Rect2(fx - 2.0 * sz, fy - 8.0 * sz - flick * 1.5, 4.0 * sz, 7.0 * sz), Color("ff9b3d"))
			draw_rect(Rect2(fx - 2.0 * sz + 1.0, fy - 6.0 * sz, 1.0, 4.0 * sz), Color("ffe58a"))


# ---------------------------------------------------------------------------
# Mission 2: Blackthorn Fortress backdrop (procedural, data-driven by zone)
# ---------------------------------------------------------------------------

const F_WALL := Color("1a2231")
const F_WALL_LIT := Color("38465e")
const F_WALL_DARK := Color("0d121c")


func _is_fortress() -> bool:
	if arena == null:
		return false
	if str(arena.mission.get("environmentTheme", "")) == "blackthorn_fortress":
		return true
	return str(arena.encounter.get("theme", "")) == "blackthorn_fortress"


func _draw_full_fortress() -> void:
	var gy := float(arena.ground_y)
	var cam_x := 320.0
	var zoom := 1.0
	if arena.camera != null:
		cam_x = arena.camera.get_screen_center_position().x
		zoom = arena.camera.zoom_level
	var half_w := 320.0 / maxf(0.5, zoom) + 12.0
	var left := cam_x - half_w
	var right := cam_x + half_w
	var span := right - left
	# Night sky, stars, moon and ridges.
	draw_rect(Rect2(left, -40.0, span, 420.0), Color("070c15"))
	draw_rect(Rect2(left, 120.0, span, 120.0), Color("0c1524"))
	draw_rect(Rect2(left, 220.0, span, 110.0), Color("142031"))
	var world_w := maxf(1.0, float(arena.mission_width))
	for i in range(110):
		var sx := float(_h(i, 301) % int(world_w))
		if sx < left - 4.0 or sx > right + 4.0:
			continue
		var sy := float(_h(i, 311) % 200)
		var tw := 0.4 + 0.35 * sin(time * 1.5 + float(i) * 2.1)
		var star_sz := 2.0 if i % 4 == 0 else 1.0
		draw_rect(Rect2(sx, sy, star_sz, star_sz), Color(SKY_STARS_COLOR, tw * (1.0 - sy / 230.0)))
	var moon_x := 360.0 + cam_x * 0.06
	if moon_x > left - 40.0 and moon_x < right + 40.0:
		draw_circle(Vector2(moon_x, 54.0), 30.0, Color(0.72, 0.8, 0.95, 0.05))
		draw_circle(Vector2(moon_x, 54.0), 17.0, Color("d8dcec"))
		draw_circle(Vector2(moon_x - 5.0, 50.0), 4.0, Color("bfc5da"))
		draw_circle(Vector2(moon_x + 6.0, 59.0), 2.5, Color("c6cbe0"))
	_draw_fortress_ridges(cam_x, left, right)
	# Section landmarks and wall backdrops.
	for zone in arena.encounter.get("sections", []):
		if not (zone is Dictionary):
			continue
		var zx0 := float(zone.get("x0", 0.0))
		var zx1 := float(zone.get("x1", 0.0))
		if zx1 < left - 40.0 or zx0 > right + 40.0:
			continue
		_draw_fortress_zone(str(zone.get("id", "")), zx0, zx1, gy, maxf(zx0, left - 24.0), minf(zx1, right + 24.0))
	# Stone floor.
	draw_rect(Rect2(left, gy, span, 64.0), Color("121722"))
	draw_rect(Rect2(left, gy, span, 2.0), Color("3d4860"))
	draw_rect(Rect2(left, gy + 2.0, span, 3.0), Color("0c1019"))
	var jx := floorf(left / 28.0) * 28.0
	while jx < right + 28.0:
		draw_rect(Rect2(jx, gy + 6.0, 1.0, 30.0), Color("0b0f17"))
		if _h(int(jx), 331) % 3 == 0:
			draw_rect(Rect2(jx + 4.0, gy + 12.0, 18.0, 1.0), Color("19202e"))
		jx += 28.0
	# Terrain solids (barricades, stone blocks, the undercroft deck and stairs).
	TerrainView.draw_all(self, arena.terrain, gy, time, Rect2(left, 0.0, span, 360.0))
	_draw_hazards(left, right)
	_draw_full_world_objects(left, right)
	_draw_phase4_overlays()


func _draw_fortress_ridges(cam_x: float, left: float, right: float) -> void:
	var shift := (0.22 - 1.0) * cam_x
	var x := floorf((left + shift) / 16.0) * 16.0 - shift
	while x < right + 16.0:
		var i := int(floorf(x / 16.0))
		var h := 52.0 + float(_h(i, 211) % 46)
		draw_colored_polygon(PackedVector2Array([Vector2(x, 320.0), Vector2(x + 8.0, 268.0 - h), Vector2(x + 16.0, 320.0)]), Color("0b1322"))
		x += 16.0
	shift = (0.4 - 1.0) * cam_x
	x = floorf((left + shift) / 32.0) * 32.0 - shift
	while x < right + 32.0:
		var j := int(floorf(x / 32.0))
		var h2 := 40.0 + float(_h(j, 223) % 40)
		draw_colored_polygon(PackedVector2Array([Vector2(x, 320.0), Vector2(x + 16.0, 282.0 - h2), Vector2(x + 32.0, 320.0)]), Color("0e1828"))
		x += 32.0
	draw_rect(Rect2(left, 286.0, right - left, 40.0), Color(0.04, 0.07, 0.12, 0.55))


## Crenellated stone wall from x0 to x1 with its top walk at `top`.
func _f_wall(x0: float, x1: float, top: float, gy: float) -> void:
	if x1 <= x0:
		return
	draw_rect(Rect2(x0, top, x1 - x0, gy - top), F_WALL)
	draw_rect(Rect2(x0, top, x1 - x0, 3.0), F_WALL_LIT)
	var mx := floorf(x0 / 16.0) * 16.0
	while mx < x1:
		if int(floorf(mx / 16.0)) % 2 == 0:
			draw_rect(Rect2(mx, top - 8.0, 10.0, 8.0), F_WALL)
			draw_rect(Rect2(mx, top - 8.0, 10.0, 2.0), F_WALL_LIT)
		mx += 16.0
	var course_y := top + 26.0
	var row := 0
	while course_y < gy - 6.0:
		draw_rect(Rect2(x0, course_y, x1 - x0, 1.0), F_WALL_DARK)
		var bx := floorf(x0 / 34.0) * 34.0 + (17.0 if row % 2 == 1 else 0.0)
		while bx < x1:
			if bx > x0:
				draw_rect(Rect2(bx, course_y + 1.0, 1.0, 14.0), F_WALL_DARK)
			bx += 34.0
		course_y += 15.0
		row += 1


func _f_tower(cx: float, half_w: float, top: float, gy: float, brazier: bool = false) -> void:
	draw_rect(Rect2(cx - half_w, top, half_w * 2.0, gy - top), F_WALL)
	draw_rect(Rect2(cx - half_w, top, 2.0, gy - top), F_WALL_DARK)
	draw_rect(Rect2(cx + half_w - 2.0, top, 2.0, gy - top), F_WALL_DARK)
	draw_rect(Rect2(cx - half_w - 4.0, top - 10.0, half_w * 2.0 + 8.0, 10.0), F_WALL)
	draw_rect(Rect2(cx - half_w - 4.0, top - 10.0, half_w * 2.0 + 8.0, 2.0), F_WALL_LIT)
	var mx := cx - half_w
	while mx < cx + half_w:
		draw_rect(Rect2(mx, top - 18.0, 8.0, 8.0), F_WALL)
		draw_rect(Rect2(mx, top - 18.0, 8.0, 2.0), F_WALL_LIT)
		mx += 14.0
	for i in range(3):
		var cy := top + 26.0 + float(i) * 36.0
		if cy < gy - 20.0:
			draw_rect(Rect2(cx - 2.0, cy, 4.0, 16.0), Color("05070c"))
	draw_rect(Rect2(cx - 1.0, top - 36.0, 2.0, 18.0), F_WALL_DARK)
	draw_colored_polygon(PackedVector2Array([Vector2(cx + 1.0, top - 36.0), Vector2(cx + 16.0, top - 31.0), Vector2(cx + 1.0, top - 26.0)]), Color("8c2f2a"))
	if brazier:
		_f_brazier(cx, top - 10.0, 0.7)


func _f_brazier(x: float, y: float, s: float = 1.0) -> void:
	var flick := 0.5 + 0.5 * sin(time * 9.0 + x * 0.37)
	draw_circle(Vector2(x, y - 8.0 * s), 26.0 * s + 5.0 * flick, Color(1.0, 0.5, 0.2, 0.07))
	draw_rect(Rect2(x - 5.0 * s, y - 4.0 * s, 10.0 * s, 4.0 * s), Color("2b313c"))
	draw_rect(Rect2(x - 7.0 * s, y - 6.0 * s, 14.0 * s, 3.0 * s), Color("4a5466"))
	if not VfxKit.draw(self, "flame_brazier", Vector2(x, y - 3.0 * s), time + x * 0.11, {}):
		draw_rect(Rect2(x - 3.0 * s, y - 16.0 * s - flick * 2.0, 6.0 * s, 10.0 * s), Color("e2661c"))
		draw_rect(Rect2(x - 2.0 * s, y - 21.0 * s - flick * 3.0, 4.0 * s, 9.0 * s), Color("ffab35"))


func _f_torch(x: float, y: float, tint: Color = Color(1.0, 0.62, 0.3)) -> void:
	var flick := 0.5 + 0.5 * sin(time * 10.0 + x * 0.31)
	draw_circle(Vector2(x, y), 30.0 + 5.0 * flick, Color(tint.r, tint.g, tint.b, 0.07))
	draw_rect(Rect2(x - 2.0, y - 1.0, 4.0, 9.0), Color("2b313c"))
	draw_rect(Rect2(x - 2.0, y - 10.0 - flick * 2.0, 4.0, 9.0), Color(tint.r, tint.g * 0.8, tint.b * 0.6, 0.95))
	draw_rect(Rect2(x - 1.0, y - 7.0 - flick * 3.0, 2.0, 5.0), Color(1.0, 0.9, 0.6, 0.9))


func _f_banner(x: float, top: float, length: float, col: Color, trim: Color) -> void:
	draw_rect(Rect2(x - 1.0, top - 4.0, 2.0, length + 12.0), Color("2b313c"))
	draw_rect(Rect2(x - 11.0, top + 2.0, 22.0, length), col)
	draw_rect(Rect2(x - 11.0, top + 2.0, 22.0, 3.0), trim)
	draw_colored_polygon(PackedVector2Array([Vector2(x - 11.0, top + 2.0 + length), Vector2(x, top + length + 10.0), Vector2(x + 11.0, top + 2.0 + length)]), col)
	UiKit.draw_pixel_diamond(self, Vector2(x, top + 6.0 + length * 0.5), trim, 3)


func _f_gate_door(cx: float, top: float, half_w: float, gy: float, col: Color = Color("2e3a50")) -> void:
	draw_rect(Rect2(cx - half_w - 6.0, top - 6.0, half_w * 2.0 + 12.0, gy - top + 6.0), col)
	draw_rect(Rect2(cx - half_w - 6.0, top - 6.0, half_w * 2.0 + 12.0, 3.0), Color("5a6a86"))
	draw_rect(Rect2(cx - half_w, top, half_w * 2.0, gy - top), Color("06090f"))
	var n := maxi(3, int(round(half_w * 2.0 / 9.0)))
	for i in range(1, n):
		draw_rect(Rect2(cx - half_w + half_w * 2.0 * float(i) / float(n) - 1.0, top, 2.0, gy - top), Color("5a667e"))
	for k in range(1, 4):
		draw_rect(Rect2(cx - half_w, top + (gy - top) * float(k) / 4.0, half_w * 2.0, 2.0), Color("5a667e"))


func _f_gatehouse(cx: float, gy: float) -> void:
	_f_tower(cx - 250.0, 42.0, 92.0, gy, true)
	_f_tower(cx + 250.0, 42.0, 92.0, gy, true)
	draw_rect(Rect2(cx - 170.0, 110.0, 340.0, gy - 110.0), F_WALL)
	draw_rect(Rect2(cx - 170.0, 110.0, 340.0, 3.0), F_WALL_LIT)
	draw_rect(Rect2(cx - 176.0, 100.0, 352.0, 10.0), F_WALL)
	var mx := cx - 176.0
	while mx < cx + 176.0:
		draw_rect(Rect2(mx, 92.0, 10.0, 8.0), F_WALL)
		draw_rect(Rect2(mx, 92.0, 10.0, 2.0), F_WALL_LIT)
		mx += 16.0
	_f_gate_door(cx, 156.0, 46.0, gy)
	_f_banner(cx - 112.0, 128.0, 58.0, Color("7c2a26"), Color("c9a24a"))
	_f_banner(cx + 112.0, 128.0, 58.0, Color("7c2a26"), Color("c9a24a"))
	_f_brazier(cx - 60.0, gy, 1.0)
	_f_brazier(cx + 60.0, gy, 1.0)


func _f_pine(x: float, base_y: float, height: float, col: Color, lit: Color) -> void:
	draw_rect(Rect2(x - 2.0, base_y - height * 0.18, 4.0, height * 0.18 + 2.0), Color("0c0f14"))
	for i in range(4):
		var t := float(i) / 4.0
		var y0 := base_y - height + height * 0.66 * t
		var half := 4.0 + (height * 0.24) * t
		draw_colored_polygon(PackedVector2Array([Vector2(x, y0), Vector2(x + half, y0 + height * 0.34), Vector2(x - half, y0 + height * 0.34)]), col)
		draw_line(Vector2(x, y0), Vector2(x + half, y0 + height * 0.34), lit, 1.0)


## Distant Blackthorn keep on the skyline at the end of the approach road.
func _f_keep_skyline(bx: float, gy: float) -> void:
	var col := Color("0f1826")
	for t in [[0.0, 14.0, 190.0], [30.0, 20.0, 166.0], [62.0, 14.0, 198.0], [86.0, 12.0, 176.0]]:
		var tx := bx + float(t[0])
		var hw := float(t[1])
		var top := float(t[2])
		draw_rect(Rect2(tx - hw, top, hw * 2.0, gy - top), col)
		draw_rect(Rect2(tx - hw - 3.0, top - 7.0, hw * 2.0 + 6.0, 7.0), col)
		var mx := tx - hw
		while mx < tx + hw:
			draw_rect(Rect2(mx, top - 13.0, 6.0, 6.0), col)
			mx += 11.0
		for k in range(2):
			draw_rect(Rect2(tx - 2.0, top + 22.0 + float(k) * 34.0, 4.0, 9.0), Color(1.0, 0.7, 0.38, 0.45 + 0.15 * sin(time * 2.0 + float(k) + tx)))
	draw_rect(Rect2(bx - 14.0, 248.0, 128.0, gy - 248.0), col)


func _f_cell_window(cx: float, y: float, w: float, h: float) -> void:
	draw_rect(Rect2(cx - w * 0.5 - 2.0, y - 2.0, w + 4.0, h + 4.0), Color("2c3442"))
	draw_rect(Rect2(cx - w * 0.5, y, w, h), Color("05070c"))
	for i in range(1, 4):
		draw_rect(Rect2(cx - w * 0.5 + w * float(i) / 4.0 - 1.0, y, 2.0, h), Color("566176"))
	draw_rect(Rect2(cx - w * 0.5, y + h * 0.5, w, 2.0), Color("566176"))


func _f_dummy(x: float, gy: float) -> void:
	draw_rect(Rect2(x - 2.0, gy - 34.0, 4.0, 34.0), Color("3a2a1e"))
	draw_rect(Rect2(x - 20.0, gy - 30.0, 40.0, 3.0), Color("3a2a1e"))
	draw_rect(Rect2(x - 8.0, gy - 48.0, 16.0, 20.0), Color("8a744a"))
	draw_rect(Rect2(x - 5.0, gy - 44.0, 10.0, 2.0), Color("5c4c2e"))
	draw_rect(Rect2(x - 6.0, gy - 58.0, 12.0, 10.0), Color("b09a66"))
	draw_rect(Rect2(x - 4.0, gy - 55.0, 8.0, 2.0), Color("7a2a22"))


func _f_siege_tower(cx: float, gy: float) -> void:
	var wood := Color("2a2018")
	var lit := Color("5a422c")
	var top := 88.0
	draw_rect(Rect2(cx - 26.0, top, 5.0, gy - top), wood)
	draw_rect(Rect2(cx + 21.0, top, 5.0, gy - top), wood)
	draw_line(Vector2(cx - 24.0, top + 14.0), Vector2(cx + 24.0, gy - 30.0), wood, 3.0)
	draw_line(Vector2(cx + 24.0, top + 14.0), Vector2(cx - 24.0, gy - 30.0), wood, 3.0)
	draw_rect(Rect2(cx - 34.0, top - 12.0, 68.0, 14.0), wood)
	draw_rect(Rect2(cx - 34.0, top - 12.0, 68.0, 2.0), lit)
	draw_rect(Rect2(cx - 38.0, top - 40.0, 76.0, 28.0), Color("3a2e22"))
	draw_rect(Rect2(cx - 38.0, top - 40.0, 76.0, 3.0), lit)
	for i in range(3):
		draw_rect(Rect2(cx - 26.0 + float(i) * 22.0, top - 34.0, 8.0, 16.0), Color("05070c"))
	draw_rect(Rect2(cx - 30.0, top + 26.0, 14.0, 18.0), Color("6a2a24"))
	draw_rect(Rect2(cx - 30.0, top + 26.0, 14.0, 2.0), Color("c9a24a"))


func _f_overhang(x0: float, x1: float, y0: float, y1: float) -> void:
	if x1 <= x0:
		return
	draw_rect(Rect2(x0 - 6.0, y0, x1 - x0 + 12.0, y1 - y0), Color("1c2536"))
	draw_rect(Rect2(x0 - 6.0, y0, x1 - x0 + 12.0, 3.0), Color("3a4863"))
	draw_rect(Rect2(x0 - 6.0, y1 - 3.0, x1 - x0 + 12.0, 3.0), Color("080b12"))
	var hx := x0 + 16.0
	while hx < x1 - 10.0:
		draw_rect(Rect2(hx, y0 + 8.0, 12.0, 6.0), Color("04060a"))
		draw_rect(Rect2(hx, y1 - 9.0, 16.0, 4.0), Color("04060a"))
		hx += 36.0


func _f_stairs(x0: float, x1: float, top: float, gy: float) -> void:
	var steps := maxi(3, int(round((gy - top) / 8.0)))
	var sw := (x1 - x0) / float(steps)
	for i in steps:
		var step_h := (gy - top) / float(steps)
		var sy := gy - float(i + 1) * step_h
		draw_rect(Rect2(x0 + sw * float(i), sy, sw + 1.0, step_h * float(i + 1)), Color("161d2b"))
		draw_rect(Rect2(x0 + sw * float(i), sy, sw + 1.0, 2.0), Color("3a4863"))
	draw_rect(Rect2(x1 - 4.0, top - 14.0, 4.0, 14.0), Color("242e42"))


func _draw_fortress_zone(id: String, zx0: float, zx1: float, gy: float, a: float, b: float) -> void:
	if b <= a:
		return
	match id:
		"fortress_road":
			var i := 0
			var px := floorf((zx0 - 40.0) / 86.0) * 86.0
			while px < zx1:
				var ph := 190.0 + float(_h(i, 401) % 70)
				if px + 60.0 >= a and px - 60.0 <= b:
					_f_pine(px, gy, ph, Color("0a1620"), Color("16303a"))
				px += 86.0 + float(_h(i, 409) % 40)
				i += 1
			_f_keep_skyline(zx1 - 30.0, gy)
		"outer_gate":
			_f_wall(a, b, 150.0, gy)
			_f_gatehouse(1120.0, gy)
			_f_banner(880.0, 168.0, 44.0, Color("7c2a26"), Color("c9a24a"))
			_f_banner(1880.0, 168.0, 44.0, Color("7c2a26"), Color("c9a24a"))
			_f_brazier(1620.0, gy, 1.0)
		"arrow_run":
			_f_wall(a, b, 138.0, gy)
			for hz in arena.hazard_states:
				if str(hz.get("sectionId", "")) == "arrow_run":
					_f_siege_tower(float(hz["x0"]) - 30.0, gy)
					_f_siege_tower(float(hz["x1"]) + 30.0, gy)
			_f_brazier(2320.0, gy, 1.0)
		"training_yard":
			_f_wall(a, b, 154.0, gy)
			_f_banner(3420.0, 172.0, 46.0, Color("7c2a26"), Color("c9a24a"))
			_f_banner(4500.0, 172.0, 46.0, Color("7c2a26"), Color("c9a24a"))
			_f_dummy(3520.0, gy)
			_f_dummy(3880.0, gy)
			_f_dummy(4300.0, gy)
			_f_dummy(4660.0, gy)
			_f_brazier(3720.0, gy, 1.0)
			_f_brazier(4440.0, gy, 1.0)
		"prison_steps":
			_f_wall(a, b, 146.0, gy)
			_f_stairs(4940.0, 5060.0, 250.0, gy)
			_f_stairs(5060.0, 5180.0, 250.0, gy)
			_f_gate_door(5400.0, 214.0, 26.0, gy)
			_f_cell_window(5060.0, 190.0, 26.0, 30.0)
			_f_cell_window(5760.0, 190.0, 26.0, 30.0)
			_f_cell_window(5960.0, 190.0, 26.0, 30.0)
			_f_banner(5340.0, 164.0, 40.0, Color("7c2a26"), Color("c9a24a"))
			_f_banner(5460.0, 164.0, 40.0, Color("7c2a26"), Color("c9a24a"))
			_f_brazier(4860.0, gy, 1.0)
			_f_brazier(6040.0, gy, 1.0)
		"undercroft":
			draw_rect(Rect2(a, 0.0, b - a, 132.0), Color("080c14"))
			draw_rect(Rect2(a, 126.0, b - a, 8.0), Color("1b2436"))
			draw_rect(Rect2(a, 134.0, b - a, gy - 134.0), Color("0e1420"))
			var axp := floorf(zx0 / 170.0) * 170.0 + 85.0
			while axp < zx1:
				if axp >= a - 40.0 and axp <= b + 40.0:
					draw_rect(Rect2(axp - 26.0, 134.0, 52.0, gy - 134.0), Color("070a10"))
					draw_arc(Vector2(axp, 160.0), 26.0, PI, TAU, 16, Color("2a3650"), 3.0)
					draw_rect(Rect2(axp - 30.0, 150.0, 4.0, gy - 150.0), Color("1d2740"))
					if axp >= a - 10.0 and axp <= b + 10.0:
						_f_torch(axp, 214.0, Color(0.55, 0.7, 1.0))
				axp += 170.0
		"siege_yard":
			_f_wall(a, b, 146.0, gy)
			for hz in arena.hazard_states:
				if str(hz.get("sectionId", "")) == "siege_yard":
					_f_siege_tower(float(hz["x0"]) - 30.0, gy)
					_f_siege_tower(float(hz["x1"]) + 30.0, gy)
			_f_banner(7520.0, 164.0, 44.0, Color("7c2a26"), Color("c9a24a"))
			_f_banner(8440.0, 164.0, 44.0, Color("7c2a26"), Color("c9a24a"))
			_f_brazier(8380.0, gy, 1.0)
			_f_brazier(8720.0, gy, 1.0)
		"prison_block":
			_f_wall(a, b, 144.0, gy)
			for cx in [8960.0, 9220.0, 9540.0, 9860.0]:
				_f_gate_door(cx, 208.0, 24.0, gy, Color("2a3448"))
				_f_torch(cx + 92.0, 204.0)
			_f_banner(9100.0, 162.0, 40.0, Color("7c2a26"), Color("c9a24a"))
			_f_banner(9700.0, 162.0, 40.0, Color("7c2a26"), Color("c9a24a"))
		"murder_holes":
			_f_wall(a, b, 132.0, gy)
			_f_overhang(maxf(a, 10040.0), minf(b, 10480.0), 196.0, 232.0)
			_f_torch(maxf(a + 20.0, 10020.0), 180.0)
			_f_torch(minf(b - 20.0, 10660.0), 180.0)
		"inner_bailey":
			_f_wall(a, b, 140.0, gy)
			for cx in [10900.0, 11350.0, 11800.0]:
				_f_gate_door(cx, 216.0, 22.0, gy, Color("2c384e"))
			for bx in [10760.0, 11140.0, 11640.0, 11920.0]:
				_f_banner(bx, 158.0, 44.0, Color("7c2a26"), Color("c9a24a"))
			_f_brazier(10820.0, gy, 1.0)
			_f_brazier(11480.0, gy, 1.0)
		"war_council":
			draw_rect(Rect2(a, 128.0, b - a, gy - 128.0), Color("232c3d"))
			var mx := floorf(a / 16.0) * 16.0
			while mx < b:
				if int(floorf(mx / 16.0)) % 2 == 0:
					draw_rect(Rect2(mx, 118.0, 10.0, 10.0), Color("232c3d"))
					draw_rect(Rect2(mx, 118.0, 10.0, 2.0), F_WALL_LIT)
				mx += 16.0
			draw_rect(Rect2(a, 128.0, b - a, 3.0), F_WALL_LIT)
			_f_gate_door(12250.0, 178.0, 44.0, gy, Color("3a4864"))
			_f_banner(12160.0, 142.0, 66.0, Color("7c2a26"), Color("c9a24a"))
			_f_banner(12340.0, 142.0, 66.0, Color("7c2a26"), Color("c9a24a"))
			_f_brazier(12200.0, gy, 1.0)
			_f_brazier(12300.0, gy, 1.0)
		"kael_courtyard":
			draw_rect(Rect2(a, 118.0, b - a, gy - 118.0), Color("0f1522"))
			draw_rect(Rect2(a, 118.0, b - a, 3.0), Color("2c3a54"))
			var kx := floorf(a / 16.0) * 16.0
			while kx < b:
				if int(floorf(kx / 16.0)) % 2 == 0:
					draw_rect(Rect2(kx, 110.0, 10.0, 8.0), Color("0f1522"))
				kx += 16.0
			var gx := float((arena.encounter.get("boss", {}) as Dictionary).get("arenaX0", 12500.0))
			_f_tower(gx, 18.0, 96.0, gy)
			_f_tower(13560.0, 30.0, 84.0, gy, true)
			var tx := float((arena.encounter.get("boss", {}) as Dictionary).get("throneX", 13160.0))
			if tx >= a - 90.0 and tx <= b + 90.0:
				draw_rect(Rect2(tx - 64.0, gy - 4.0, 128.0, 4.0), Color("5a1f1c"))
				draw_rect(Rect2(tx - 54.0, gy - 10.0, 108.0, 6.0), Color("1f2839"))
				draw_rect(Rect2(tx - 54.0, gy - 10.0, 108.0, 2.0), Color("44546f"))
				draw_rect(Rect2(tx - 42.0, gy - 16.0, 84.0, 6.0), Color("27324a"))
				draw_rect(Rect2(tx - 42.0, gy - 16.0, 84.0, 2.0), Color("52648a"))
				draw_colored_polygon(PackedVector2Array([Vector2(tx - 16.0, gy - 16.0), Vector2(tx - 22.0, gy - 86.0), Vector2(tx - 12.0, gy - 76.0), Vector2(tx - 12.0, gy - 44.0), Vector2(tx + 12.0, gy - 44.0), Vector2(tx + 12.0, gy - 76.0), Vector2(tx + 22.0, gy - 86.0), Vector2(tx + 16.0, gy - 16.0)]), Color("2b3448"))
				draw_rect(Rect2(tx - 12.0, gy - 44.0, 24.0, 28.0), Color("3a1a1c"))
				draw_rect(Rect2(tx - 12.0, gy - 44.0, 24.0, 3.0), Color("c9a24a"))
				draw_rect(Rect2(tx - 22.0, gy - 86.0, 44.0, 4.0), Color("52648a"))
				_f_banner(tx - 78.0, 120.0, 70.0, Color("7c2a26"), Color("c9a24a"))
				_f_banner(tx + 78.0, 120.0, 70.0, Color("7c2a26"), Color("c9a24a"))
				_f_brazier(tx - 98.0, gy, 1.1)
				_f_brazier(tx + 98.0, gy, 1.1)
			_f_brazier(12820.0, gy, 1.0)
			_f_brazier(13460.0, gy, 1.0)


## Tower arrow-volley lanes: ground strip, boundary posts, warning band,
## falling arrow streaks and the countdown / state label above the lane.
func _draw_hazards(left: float, right: float) -> void:
	if arena == null:
		return
	var gy := float(arena.ground_y)
	for hz in arena.hazard_states:
		var x0 := float(hz["x0"])
		var x1 := float(hz["x1"])
		if x1 < left - 40.0 or x0 > right + 40.0:
			continue
		var phase := str(hz["phase"])
		var left_t := float(hz["left"])
		var warn := float(hz["warning"])
		var mid := (x0 + x1) * 0.5
		if phase == "warning":
			var pulse := 0.5 + 0.5 * sin(time * 16.0)
			var prog := clampf(1.0 - left_t / maxf(0.05, warn), 0.0, 1.0)
			draw_rect(Rect2(x0, gy - 2.0, x1 - x0, 6.0), Color(1.0, 0.62, 0.22, 0.22 + 0.22 * pulse))
			draw_rect(Rect2(x0, gy - 2.0, x1 - x0, 6.0), Color(1.0, 0.42, 0.2, 0.3 + 0.35 * prog))
			var ax := x0 + 18.0
			while ax < x1 - 8.0:
				var drop := fposmod(time * 150.0 + ax * 0.7, 110.0)
				draw_line(Vector2(ax, 150.0 + drop), Vector2(ax, 158.0 + drop), Color(1.0, 0.75, 0.4, 0.35), 1.0)
				ax += 46.0
			for ex in [x0, x1]:
				draw_line(Vector2(ex, gy - 20.0), Vector2(ex, gy), Color(1.0, 0.62, 0.28, 0.75 + 0.25 * pulse), 2.0)
			UiKit.draw_text_centered(self, "ARROW VOLLEY  %.1f" % left_t, mid, 212.0, 8, Color(1.0, 0.72, 0.36), true, true, 0, Color(0.02, 0.03, 0.06, 0.9), Vector2(1, 1))
		elif phase == "volley":
			draw_rect(Rect2(x0, gy - 2.0, x1 - x0, 6.0), Color(1.0, 0.9, 0.62, 0.85))
			for ex in [x0, x1]:
				draw_line(Vector2(ex, gy - 20.0), Vector2(ex, gy), Color(1.0, 0.9, 0.62, 1.0), 2.0)
			var ax2 := x0 + 6.0
			var k := 0
			while ax2 < x1 - 4.0:
				var drop2 := fposmod(time * 900.0 + float(k) * 53.0, 190.0)
				var ay := 90.0 + drop2
				draw_line(Vector2(ax2, ay), Vector2(ax2 + 5.0, ay - 22.0), Color(1.0, 0.92, 0.68, 0.95), 2.0)
				draw_line(Vector2(ax2, ay + 2.0), Vector2(ax2 - 3.0, ay + 8.0), Color(1.0, 0.8, 0.5, 0.8), 1.0)
				ax2 += 14.0
				k += 1
			UiKit.draw_text_centered(self, "VOLLEY!", mid, 212.0, 8, Color(1.0, 0.95, 0.75), true, true, 0, Color(0.02, 0.03, 0.06, 0.9), Vector2(1, 1))
		else:
			draw_rect(Rect2(x0, gy - 1.0, x1 - x0, 4.0), Color(1.0, 0.78, 0.38, 0.14))
			for ex in [x0, x1]:
				draw_line(Vector2(ex, gy - 20.0), Vector2(ex, gy), Color(1.0, 0.78, 0.38, 0.5), 2.0)
			UiKit.draw_text_centered(self, "ARROW LANE", mid, 212.0, 8, Color(1.0, 0.78, 0.38, 0.65), true, true, 0, Color(0.02, 0.03, 0.06, 0.7), Vector2(1, 1))


func _draw_full_world_objects(left: float, right: float) -> void:
	if arena == null:
		return
	var gy := float(arena.ground_y)
	# Closed gate while the boss arena is locked.
	if bool(arena.get("arena_locked")):
		var gx := float(_m1_scene.get("gateX", 13692.0))
		if _is_fortress():
			gx = float((arena.encounter.get("boss", {}) as Dictionary).get("arenaX0", 13680.0))
		if gx > left - 30.0 and gx < right + 30.0:
			draw_rect(Rect2(gx - 10.0, 96.0, 20.0, gy - 96.0), Color(0.03, 0.04, 0.06, 0.55))
			for i in range(4):
				var bx := gx - 9.0 + float(i) * 5.0
				draw_rect(Rect2(bx, 96.0, 3.0, gy - 96.0), Color("39414c"))
				draw_rect(Rect2(bx, 96.0, 1.0, gy - 96.0), Color("6e7a88"))
			for by in [140.0, 200.0, 262.0]:
				draw_rect(Rect2(gx - 12.0, by, 24.0, 5.0), Color("39414c"))
				draw_rect(Rect2(gx - 12.0, by, 24.0, 1.0), Color("b4c0cd"))
	# Loot containers.
	for rec in arena.container_states:
		var cx := float(rec["x"])
		if cx < left - 60.0 or cx > right + 60.0:
			continue
		_draw_container(rec, cx, gy)
	# World pickups.
	for pk in arena.pickups:
		var px := float(pk["x"])
		if px < left - 30.0 or px > right + 30.0:
			continue
		_draw_pickup(pk, px, gy)


func _draw_container(rec: Dictionary, x: float, gy: float) -> void:
	var cid := str(rec["containerId"])
	var opened := bool(rec["opened"])
	var alpha := 0.62 if opened else 1.0
	# ground shadow
	draw_set_transform(Vector2(x, gy - 1.0), 0.0, Vector2(1.0, 0.3))
	draw_circle(Vector2.ZERO, 24.0, Color(0.02, 0.04, 0.06, 0.45))
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	match cid:
		"barrel":
			if opened:
				draw_rect(Rect2(x - 13.0, gy - 8.0, 26.0, 8.0), Color(0.23, 0.15, 0.10, alpha))
				draw_rect(Rect2(x - 13.0, gy - 8.0, 26.0, 2.0), Color(0.43, 0.28, 0.17, alpha))
				draw_line(Vector2(x - 18.0, gy - 2.0), Vector2(x + 2.0, gy - 12.0), Color(0.32, 0.21, 0.13, alpha), 3.0)
				draw_line(Vector2(x + 16.0, gy - 2.0), Vector2(x + 4.0, gy - 11.0), Color(0.27, 0.17, 0.11, alpha), 3.0)
			else:
				draw_rect(Rect2(x - 13.0, gy - 36.0, 26.0, 36.0), Color("4a2f1d"))
				draw_rect(Rect2(x - 11.0, gy - 34.0, 8.0, 32.0), Color("6b472c"))
				draw_rect(Rect2(x - 13.0, gy - 36.0, 4.0, 36.0), Color("5c3b24"))
				draw_rect(Rect2(x + 8.0, gy - 36.0, 5.0, 36.0), Color("2c1c12"))
				draw_rect(Rect2(x - 15.0, gy - 31.0, 30.0, 4.0), Color("39414c"))
				draw_rect(Rect2(x - 15.0, gy - 31.0, 30.0, 1.0), Color("6e7a88"))
				draw_rect(Rect2(x - 15.0, gy - 11.0, 30.0, 4.0), Color("39414c"))
				draw_rect(Rect2(x - 15.0, gy - 11.0, 30.0, 1.0), Color("6e7a88"))
				draw_rect(Rect2(x - 11.0, gy - 40.0, 22.0, 4.0), Color("5c3b24"))
				draw_rect(Rect2(x - 11.0, gy - 40.0, 22.0, 1.0), Color("94683f"))
				draw_rect(Rect2(x - 4.0, gy - 24.0, 8.0, 7.0), Color("7c1f2b"))
		"wooden_crate":
			if opened:
				draw_rect(Rect2(x - 18.0, gy - 7.0, 36.0, 7.0), Color(0.24, 0.16, 0.10, alpha))
				draw_rect(Rect2(x - 22.0, gy - 14.0, 22.0, 5.0), Color(0.36, 0.24, 0.15, alpha))
				draw_line(Vector2(x + 8.0, gy - 2.0), Vector2(x + 26.0, gy - 18.0), Color(0.33, 0.22, 0.14, alpha), 4.0)
			else:
				draw_rect(Rect2(x - 18.0, gy - 34.0, 36.0, 34.0), Color("4a2f1d"))
				draw_rect(Rect2(x - 18.0, gy - 34.0, 36.0, 4.0), Color("7a5636"))
				draw_rect(Rect2(x - 18.0, gy - 4.0, 36.0, 4.0), Color("2c1c12"))
				draw_rect(Rect2(x - 14.0, gy - 28.0, 3.0, 24.0), Color("5c3b24"))
				draw_rect(Rect2(x + 11.0, gy - 28.0, 3.0, 24.0), Color("5c3b24"))
				draw_line(Vector2(x - 18.0, gy - 34.0), Vector2(x + 18.0, gy - 2.0), Color("33220f"), 2.0)
				draw_line(Vector2(x + 18.0, gy - 34.0), Vector2(x - 18.0, gy - 2.0), Color("33220f"), 2.0)
				draw_rect(Rect2(x - 18.0, gy - 20.0, 36.0, 4.0), Color("6b472c"))
		"treasure_chest":
			if opened:
				draw_rect(Rect2(x - 21.0, gy - 15.0, 42.0, 15.0), Color("3e2a1c"))
				draw_rect(Rect2(x - 21.0, gy - 15.0, 42.0, 3.0), Color("e2b85b"))
				draw_rect(Rect2(x - 19.0, gy - 34.0, 38.0, 12.0), Color("2c1c12"))
				draw_rect(Rect2(x - 19.0, gy - 34.0, 38.0, 3.0), Color("8a6a2c"))
				for i in range(3):
					UiKit.draw_pixel_diamond(self, Vector2(x - 10.0 + float(i) * 10.0, gy - 24.0 - float(i % 2) * 4.0), Color(1.0, 0.86, 0.45, 0.5 + 0.4 * sin(time * 5.0 + float(i))), 2)
			else:
				draw_rect(Rect2(x - 21.0, gy - 20.0, 42.0, 20.0), Color("4a2f1d"))
				draw_rect(Rect2(x - 21.0, gy - 20.0, 42.0, 3.0), Color("7a5636"))
				draw_rect(Rect2(x - 21.0, gy - 22.0, 42.0, 8.0), Color("5c3b24"))
				draw_rect(Rect2(x - 21.0, gy - 22.0, 42.0, 2.0), Color("94683f"))
				for bx in [-19.0, -2.0, 15.0]:
					draw_rect(Rect2(x + bx, gy - 22.0, 4.0, 22.0), Color("e2b85b"))
					draw_rect(Rect2(x + bx, gy - 22.0, 1.0, 22.0), Color("fff2c0"))
				draw_rect(Rect2(x - 21.0, gy - 14.0, 42.0, 3.0), Color("8a6a2c"))
				draw_rect(Rect2(x - 5.0, gy - 17.0, 10.0, 10.0), Color("e2b85b"))
				draw_rect(Rect2(x - 2.0, gy - 14.0, 4.0, 4.0), Color("2a1608"))
		"supply_box":
			if opened:
				draw_rect(Rect2(x - 19.0, gy - 7.0, 38.0, 7.0), Color(0.28, 0.22, 0.14, alpha))
				draw_rect(Rect2(x - 24.0, gy - 13.0, 20.0, 5.0), Color(0.42, 0.33, 0.2, alpha))
			else:
				draw_rect(Rect2(x - 19.0, gy - 30.0, 38.0, 30.0), Color("6b5434"))
				draw_rect(Rect2(x - 19.0, gy - 30.0, 38.0, 4.0), Color("94784a"))
				draw_rect(Rect2(x - 19.0, gy - 4.0, 38.0, 4.0), Color("33281a"))
				draw_rect(Rect2(x - 19.0, gy - 20.0, 38.0, 5.0), Color("7c1f2b"))
				draw_rect(Rect2(x - 19.0, gy - 20.0, 38.0, 1.0), Color("b03440"))
				UiKit.draw_pixel_diamond(self, Vector2(x, gy - 17.5), Color("e2b85b"), 3)
				draw_rect(Rect2(x - 3.0, gy - 32.0, 6.0, 4.0), Color("39414c"))
				draw_rect(Rect2(x - 3.0, gy - 32.0, 6.0, 1.0), Color("6e7a88"))
	if opened:
		return
	# Interaction hint for chests / supply boxes (opened with Interact).
	var def: Dictionary = rec["def"]
	if str(def.get("openMethod", "attack")) == "interact":
		var near_player: bool = bool(rec.get("near", false))
		var opening := float(rec.get("opening", 0.0))
		var top_y := gy - 52.0
		if opening > 0.0:
			var hold := maxf(0.05, float(def.get("interactHoldSeconds", 0.5)))
			var prog := clampf(1.0 - opening / hold, 0.0, 1.0)
			draw_rect(Rect2(x - 21.0, top_y + 8.0, 42.0, 6.0), Color(0.03, 0.05, 0.09, 0.85))
			draw_rect(Rect2(x - 20.0, top_y + 9.0, 40.0 * prog, 4.0), Color("ffd76a"))
			UiKit.draw_text_centered(self, "OPENING...", x, top_y - 4.0, 8, Color("ffe38f"), true, true, 0, Color(0.02, 0.04, 0.07, 0.9), Vector2(1, 1))
		elif near_player:
			var bob := roundf(sin(time * 4.0) * 2.0)
			var label := "%s: OPEN" % Settings.binding_label("interact")
			var pw := maxf(56.0, UiKit.text_size(label, 8, true).x + 14.0)
			var py := top_y + bob
			draw_rect(Rect2(x - pw * 0.5 - 1.0, py - 1.0, pw + 2.0, 14.0), Color(0.02, 0.04, 0.07, 0.92))
			draw_rect(Rect2(x - pw * 0.5, py, pw, 12.0), Color("2b2213"))
			draw_rect(Rect2(x - pw * 0.5, py, pw, 1.0), Color("ffd76a"))
			UiKit.draw_text_centered(self, label, x, py + 2.0, 8, Color("fff1c8"), true, false)


func _draw_pickup(pk: Dictionary, x: float, gy: float) -> void:
	var ttl := float(pk["ttl"])
	var blink := 1.0 if ttl > 5.0 else (0.35 + 0.65 * (0.5 + 0.5 * sin(time * 16.0)))
	var bob := roundf(sin(time * 4.0 + x * 0.11) * 2.0)
	var y := gy - 12.0
	var col := Color(str(pk.get("color", "#e2b85b")))
	draw_set_transform(Vector2(x, gy - 1.0), 0.0, Vector2(1.0, 0.3))
	draw_circle(Vector2.ZERO, 12.0, Color(0.02, 0.04, 0.06, 0.4))
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	draw_circle(Vector2(x, y + bob), 16.0, Color(col.r, col.g, col.b, 0.12 * blink))
	# Phase 8: production pickup sprites. The buff crystal is tinted with the buff colour.
	var pk_kind := str(pk.get("kind", ""))
	var pk_sprite := pickup_sprite_for(pk_kind)
	var pk_mod := Color(1.0, 1.0, 1.0, blink) if pk_kind != "buff" else Color(col.r, col.g, col.b, blink)
	# Twinkle glint beside the pickup (flashes once per cycle).
	var glint_t := fposmod(time + x * 0.07, 1.1)
	if glint_t < VfxKit.length("loot_glint"):
		VfxKit.draw(self, "loot_glint", Vector2(x + 9.0, y - 8.0 + bob), glint_t, {"modulate": Color(1.0, 1.0, 1.0, blink)})
	if not VfxKit.draw(self, pk_sprite, Vector2(x, y - 4.0 + bob), time + x * 0.03, {"modulate": pk_mod}):
		_draw_pickup_fallback(pk, x, gy, y, bob, col, blink)


func _draw_pickup_fallback(pk: Dictionary, x: float, gy: float, y: float, bob: float, col: Color, blink: float) -> void:
	if str(pk["kind"]) == "potion":
		# Red health potion flask.
		draw_rect(Rect2(x - 2.0, y - 16.0 + bob, 4.0, 4.0), Color(0.73, 0.52, 0.31, blink))
		draw_rect(Rect2(x - 3.0, y - 12.0 + bob, 6.0, 4.0), Color(0.81, 0.90, 0.94, blink))
		draw_rect(Rect2(x - 6.0, y - 9.0 + bob, 12.0, 14.0), Color(0.81, 0.90, 0.94, blink))
		draw_rect(Rect2(x - 4.0, y - 5.0 + bob, 8.0, 8.0), Color(0.88, 0.35, 0.43, blink))
		draw_rect(Rect2(x - 3.0, y - 4.0 + bob, 2.0, 3.0), Color(1.0, 0.7, 0.74, blink))
		draw_rect(Rect2(x - 2.0, y - 18.0 + bob, 4.0, 2.0), Color(0.9, 0.78, 0.5, blink))
	else:
		# Buff crystal in the buff colour.
		UiKit.draw_pixel_diamond(self, Vector2(x, y - 2.0 + bob), Color(col.r, col.g, col.b, blink), 6)
		UiKit.draw_pixel_diamond(self, Vector2(x, y - 2.0 + bob), Color(1.0, 1.0, 1.0, 0.75 * blink), 2)


## Boss ground telegraphs: slam / whirlwind rings, the charge lane and the
## blazing flask landing zone.
func _draw_boss_overlay(st: Dictionary, c: Combatant, x: float, gy: float) -> void:
	# Enraged phase: production ember aura sprite (fallback: procedural red ring).
	if int(st.get("phase_index", 0)) >= 1 and str(st["state"]) != EnemyAI.STATE_DEAD:
		if not VfxKit.draw(self, "boss_enrage", Vector2(x, gy + 2.0), time, {}):
			var pulse2 := 0.5 + 0.5 * sin(time * 6.0)
			draw_set_transform(Vector2(x, gy - 2.0), 0.0, Vector2(1.0, 0.34))
			draw_arc(Vector2.ZERO, 46.0 + 4.0 * pulse2, 0.0, TAU, 28, Color(1.0, 0.3, 0.18, 0.35 + 0.25 * pulse2), 2.0)
			draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	var state := str(st["state"])
	var ability: Dictionary = st["attack"]
	if state == EnemyAI.STATE_STAGGER:
		var left_t := maxf(0.0, float(st["state_total"]) - float(st["state_time"]))
		UiKit.draw_text_centered(self, "STAGGERED %.1f" % left_t, x, gy - 150.0, 8, Color("ffe28a"), true, true, 0, Color(0.02, 0.04, 0.07, 0.9), Vector2(1, 1))
		# orbiting stars
		for i in range(3):
			var a := time * 4.0 + float(i) * TAU / 3.0
			UiKit.draw_pixel_diamond(self, Vector2(x + cos(a) * 26.0, gy - 122.0 + sin(a) * 6.0), Color("ffe28a"), 3)
		return
	if state == EnemyAI.STATE_CHARGE:
		# Motion streaks behind the charging boss.
		var dir := float(st.get("charge_dir", c.facing))
		for i in range(4):
			var off := 30.0 + float(i) * 16.0
			draw_line(Vector2(x - dir * off, gy - 40.0 - float(i) * 14.0), Vector2(x - dir * (off + 26.0), gy - 40.0 - float(i) * 14.0), Color(1.0, 0.75, 0.45, 0.35 - float(i) * 0.06), 2.0)
		return
	if state != EnemyAI.STATE_WINDUP:
		return
	var prog := EnemyAI.telegraph_progress(st)
	var kind := str(ability.get("kind", ""))
	var facing := float(c.facing) if c.facing != 0 else 1.0
	match kind:
		"aoe_self":
			var radius := float(ability.get("radius", 150.0))
			var hit_col := Color(1.0, 0.5, 0.22, 0.14) if str(ability.get("id", "")).find("whirl") < 0 else Color(1.0, 0.32, 0.2, 0.16)
			draw_set_transform(Vector2(x, gy - 2.0), 0.0, Vector2(1.0, 0.36))
			draw_circle(Vector2.ZERO, radius, Color(hit_col.r, hit_col.g, hit_col.b, 0.08))
			draw_circle(Vector2.ZERO, radius * prog, hit_col)
			draw_arc(Vector2.ZERO, radius, 0.0, TAU, 48, Color(1.0, 0.55, 0.28, 0.55 + 0.35 * sin(time * 18.0)), 1.5)
			draw_arc(Vector2.ZERO, radius * maxf(0.05, prog), 0.0, TAU, 48, Color(1.0, 0.82, 0.46, 0.95), 2.5)
			if radius > 200.0:
				draw_arc(Vector2.ZERO, radius * 0.55, 0.0, TAU, 40, Color(1.0, 0.7, 0.4, 0.45), 1.5)
			draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		"charge":
			var lane := float(ability.get("range", 420.0))
			var half_w2 := float(ability.get("chargeWidth", 80.0)) * 0.5
			draw_set_transform(Vector2(x, gy - 2.0), 0.0, Vector2(1.0, 0.36))
			draw_rect(Rect2(0.0 if facing > 0.0 else -lane, -half_w2, lane, half_w2 * 2.0), Color(1.0, 0.45, 0.2, 0.10 + 0.10 * prog))
			draw_rect(Rect2(0.0 if facing > 0.0 else -lane * prog, -half_w2, lane * prog, half_w2 * 2.0), Color(1.0, 0.55, 0.25, 0.22))
			draw_rect(Rect2(0.0 if facing > 0.0 else -lane, -half_w2, lane, 2.0), Color(1.0, 0.6, 0.3, 0.6 + 0.3 * sin(time * 20.0)))
			draw_rect(Rect2(0.0 if facing > 0.0 else -lane, half_w2 - 2.0, lane, 2.0), Color(1.0, 0.6, 0.3, 0.6 + 0.3 * sin(time * 20.0)))
			draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
			# arrow head at the end of the lane
			var ex := x + facing * lane
			draw_colored_polygon(PackedVector2Array([Vector2(ex, gy - 30.0), Vector2(ex + facing * 16.0, gy - 18.0), Vector2(ex, gy - 6.0)]), Color(1.0, 0.62, 0.3, 0.55 + 0.35 * prog))
		"projectile":
			# Landing zone: the flask lands on the point marked when the wind-up
			# started (locked, so stepping out of the ring dodges the blast).
			var splash := float(ability.get("splashRadius", 90.0))
			var land_x := x
			var aim_point: Vector2 = st.get("aim_point", Vector2.INF)
			if aim_point != Vector2.INF:
				land_x = aim_point.x
			elif arena != null and arena.hero != null:
				land_x = arena.hero.position.x
			draw_set_transform(Vector2(land_x, gy - 2.0), 0.0, Vector2(1.0, 0.36))
			draw_circle(Vector2.ZERO, splash, Color(1.0, 0.5, 0.15, 0.08 + 0.08 * prog))
			draw_circle(Vector2.ZERO, splash * prog, Color(1.0, 0.55, 0.18, 0.20))
			draw_arc(Vector2.ZERO, splash, 0.0, TAU, 40, Color(1.0, 0.6, 0.25, 0.55 + 0.35 * sin(time * 18.0)), 1.5)
			draw_arc(Vector2.ZERO, splash * maxf(0.05, prog), 0.0, TAU, 40, Color(1.0, 0.85, 0.45, 0.95), 2.5)
			draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		"summon_allies":
			draw_set_transform(Vector2(x, gy - 2.0), 0.0, Vector2(1.0, 0.36))
			draw_arc(Vector2.ZERO, 70.0 + 60.0 * prog, 0.0, TAU, 32, Color(0.9, 0.35, 0.35, 0.5 + 0.3 * sin(time * 16.0)), 2.0)
			draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		"self_buff":
			# Iron Defence (or any self ward): a steel-blue ring closes around the boss.
			draw_set_transform(Vector2(x, gy - 2.0), 0.0, Vector2(1.0, 0.36))
			draw_arc(Vector2.ZERO, 62.0, 0.0, TAU, 32, Color(0.55, 0.72, 1.0, 0.35 + 0.3 * sin(time * 14.0)), 2.0)
			draw_arc(Vector2.ZERO, 62.0 * maxf(0.08, 1.0 - 0.6 * prog), 0.0, TAU, 32, Color(0.82, 0.92, 1.0, 0.9), 2.5)
			draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		_:
			# melee_arc: a red wedge showing the cleave reach.
			var reach := float(ability.get("range", 130.0))
			draw_set_transform(Vector2(x, gy - 30.0), 0.0, Vector2(1.0, 0.9))
			var wedge_col := Color(1.0, 0.55, 0.25, 0.16 + 0.16 * prog)
			var a0 := 0.0 if facing > 0.0 else PI * 0.5
			var arc := PackedVector2Array([Vector2.ZERO])
			for i in range(9):
				var ang := (-0.95 + 1.9 * float(i) / 8.0)
				arc.append(Vector2(cos(ang) * reach * facing, sin(ang) * reach))
			draw_colored_polygon(arc, wedge_col)
			draw_arc(Vector2.ZERO, reach, -0.95 if facing > 0.0 else PI - 0.95, 0.95 if facing > 0.0 else PI + 0.95, 18, Color(1.0, 0.65, 0.32, 0.75), 2.0)
			draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
			a0 = a0
	if kind != "":
		var mk := float(ability.get("telegraphSeconds", 0.6))
		var remaining := maxf(0.0, mk * (1.0 - prog))
		UiKit.draw_text_centered(self, "%s  %.1f" % [str(ability.get("name", "")).to_upper(), remaining], x, gy - 168.0, 8, Color(1.0, 0.82, 0.5), true, true, 0, Color(0.02, 0.04, 0.07, 0.9), Vector2(1, 1))
