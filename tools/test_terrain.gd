extends SceneTree

## Headless tests for the Metal Slug-style level terrain (Phase 6):
## jump-over obstacles, stairs, one-way decks, walk-off edges and the
## Crouch + Jump drop-down. Run from the client folder:
##   godot --headless --path . --script ../tools/test_terrain.gd
## Uses the real Mission 1 terrain from res://data/encounters.json.

const EngineScript = preload("res://src/combat/combat_engine.gd")
const RulesScript = preload("res://src/combat/combat_rules.gd")
const CombatantScript = preload("res://src/combat/combatant.gd")
const TerrainScript = preload("res://src/combat/terrain.gd")
const EnemyAIScript = preload("res://src/combat/enemy_ai.gd")

const DT := 1.0 / 30.0
const GROUND := 320.0

var passed := 0
var failed := 0
var failures: Array = []
var section_name := ""

var balance: Dictionary = {}
var heroes_data: Dictionary = {}
var buffs_data: Dictionary = {}
var encounters_data: Dictionary = {}
var enemies_data: Dictionary = {}
var rules: Variant
var encounter: Dictionary = {}
var terrain: Variant


func _initialize() -> void:
	var base := "res://data/"
	balance = _read_json(base + "balance.json")
	heroes_data = _read_json(base + "heroes.json")
	buffs_data = _read_json(base + "buffs.json")
	encounters_data = _read_json(base + "encounters.json")
	enemies_data = _read_json(base + "enemies.json")
	if balance.is_empty() or heroes_data.is_empty() or buffs_data.is_empty() or encounters_data.is_empty() or enemies_data.is_empty():
		print("TERRAIN TESTS: could not load data files")
		quit(1)
		return
	rules = RulesScript.from_balance(balance)
	for entry in encounters_data.get("encounters", []):
		if str(entry.get("id", "")) == "m1_forest_road_slice":
			encounter = entry
			break
	if encounter.is_empty():
		print("TERRAIN TESTS: encounter m1_forest_road_slice missing")
		quit(1)
		return
	terrain = TerrainScript.new()
	terrain.load_from_encounter(encounter)
	var sections: Array = [
		["terrain_queries", "_section_queries"],
		["jump_over_obstacles", "_section_jump_over"],
		["one_way_deck", "_section_deck"],
		["crouch_jump_drop_down", "_section_drop_down"],
		["stairs_and_terrace", "_section_stairs"],
		["ramp_landing", "_section_ramp_landing"],
		["mission_decks_filled", "_section_mission_decks"],
		["ai_walk_and_plain_engine", "_section_ai_walk"],
	]
	for entry in sections:
		section_name = str(entry[0])
		var passed_before := passed
		var failed_before := failed
		call(str(entry[1]))
		print("  %-34s %3d passed, %d failed" % [section_name, passed - passed_before, failed - failed_before])
	print("")
	if not failures.is_empty():
		for line in failures:
			print("  FAILED: " + line)
	print("TERRAIN TESTS: %d passed, %d failed" % [passed, failed])
	quit(1 if failed > 0 else 0)


# ---------------------------------------------------------------------------
# Harness
# ---------------------------------------------------------------------------

func _read_json(path: String) -> Dictionary:
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		return {}
	var parsed: Variant = JSON.parse_string(file.get_as_text())
	if parsed is Dictionary:
		return parsed
	return {}


func _check(condition: bool, label: String) -> void:
	if condition:
		passed += 1
	else:
		failed += 1
		failures.append("[%s] %s" % [section_name, label])


func _approx(actual: Variant, expected: float, tolerance: float, label: String) -> void:
	var diff: float = absf(float(actual) - expected)
	if diff <= tolerance:
		passed += 1
	else:
		failed += 1
		failures.append("[%s] %s (expected %.4f +/- %.4f, got %.4f)" % [section_name, label, expected, tolerance, float(actual)])


func _new_engine(with_terrain: bool = true) -> Variant:
	var e: Variant = EngineScript.new(rules, 12345)
	e.load_buff_defs(buffs_data)
	e.bounds = Rect2(0.0, 0.0, 2600.0, 360.0)
	if with_terrain:
		e.terrain = terrain
	return e


func _spawn_hero(engine: Variant, x: float, y: float = GROUND) -> Variant:
	var hero_def: Dictionary = {}
	for entry in heroes_data.get("heroes", []):
		if str(entry.get("id", "")) == "archer":
			hero_def = entry
			break
	var c: Variant = CombatantScript.from_hero(hero_def, rules)
	c.stats.base_crit_chance = 0.0
	engine.add_combatant(c, Vector2(x, y))
	return c


func _step(engine: Variant, c: Variant, axis: float, jump: bool = false, crouch: bool = false) -> void:
	engine.apply_movement(c, DT, axis, jump, false, crouch)


# ---------------------------------------------------------------------------
# Sections
# ---------------------------------------------------------------------------

func _section_queries() -> void:
	_check(not terrain.is_empty(), "terrain is not empty")
	_eq_count(terrain.solids.size(), 3, "three solid obstacles")
	_check(str(terrain.solids[0].get("kind", "")) == "log" and str(terrain.solids[1].get("kind", "")) == "barricade" and str(terrain.solids[2].get("kind", "")) == "terrace", "solid kinds kept for drawing")
	_eq_count(terrain.platforms.size(), 3, "three one-way decks")
	_eq_count(terrain.stairs.size(), 2, "two stair ramps")
	_approx(terrain.ground_y, 320.0, 0.001, "ground_y from encounter")
	# Walking on plain ground stays on the ground; decks above do not snap.
	_approx(terrain.walk_floor(500.0, 320.0), 320.0, 0.001, "plain ground walk floor is 320")
	_approx(terrain.walk_floor(980.0, 320.0), 320.0, 0.001, "ground under a deck stays on the ground")
	_check(is_nan(terrain.walk_floor(1035.0, 284.0)), "walking off the deck has no floor within step range")
	_check(is_nan(terrain.walk_floor(936.0, 284.0)), "walking off the left deck edge has no floor within step range")
	_approx(terrain.floor_below(960.0, 284.0), 320.0, 0.001, "floor below the deck is the ground")
	_approx(terrain.drop_floor(960.0, 284.0), 320.0, 0.001, "Crouch+Jump on a deck drops to the ground")
	_check(is_nan(terrain.drop_floor(1140.0, 244.0)), "no drop-through on the solid terrace")
	_check(is_nan(terrain.drop_floor(600.0, 320.0)), "no drop-through on plain ground")
	# Solid blocking.
	_approx(terrain.block_x(800.0, 812.0, 320.0, 10.0), 806.0, 0.001, "log blocks walking at x1 - half width")
	_approx(terrain.block_x(806.0, 814.0, 320.0, 10.0), 806.0, 0.001, "log keeps blocking while feet are below its top")
	_approx(terrain.block_x(800.0, 812.0, 292.0, 10.0), 812.0, 0.001, "feet at the log top walk over it")
	_approx(terrain.block_x(870.0, 860.0, 320.0, 10.0), 862.0, 0.001, "barricade blocks walking left at x2 + half width")
	# Stairs: left ramp climbs to the terrace (244), right ramp descends to 320.
	_approx(terrain.stair_y(terrain.stairs[0], 1090.0), 282.0, 0.05, "left stairs rise at mid ramp")
	_approx(terrain.walk_floor(1090.0, 283.0), 282.0, 0.05, "walking snaps to the left ramp height")
	_approx(terrain.walk_floor(1140.0, 244.0), 244.0, 0.001, "terrace top is flat at 244")
	_approx(terrain.stair_y(terrain.stairs[1], 1204.0), 282.0, 0.05, "right stairs descend at mid ramp")
	_approx(terrain.walk_floor(1204.0, 283.0), 282.0, 0.05, "walking follows the right ramp down")
	# Side of the stairs at the high end is a wall when standing on the ground.
	_approx(terrain.block_x(1055.0, 1075.0, 320.0, 10.0), 1075.0, 0.001, "low end of stairs is walkable from the ground")
	_approx(terrain.block_x(1186.0, 1170.0, 320.0, 10.0), 1186.0, 0.001, "terrace side wall blocks from the right")
	_approx(terrain.block_x(1100.0, 1130.0, 320.0, 10.0), 1108.0, 0.001, "terrace side wall blocks from the left")


func _eq_count(actual: int, expected: int, label: String) -> void:
	_check(actual == expected, "%s (expected %d, got %d)" % [label, expected, actual])


func _section_jump_over() -> void:
	# Walking into the fallen log stops the hero.
	var engine: Variant = _new_engine()
	var hero: Variant = _spawn_hero(engine, 780.0)
	for i in 30:
		_step(engine, hero, 1.0)
	_approx(hero.position.x, 806.0, 0.01, "walking into the log stops at 806")
	_approx(hero.position.y, 320.0, 0.01, "blocked hero stays on the ground")
	_check(hero.on_ground, "blocked hero is grounded")

	# Jumping clears the log (top 292, 28 px high; jump apex is ~40 px at 30 Hz).
	engine = _new_engine()
	hero = _spawn_hero(engine, 784.0)
	var max_x: float = float(hero.position.x)
	var min_y: float = float(hero.position.y)
	var airborne_frames := 0
	var landed := false
	for i in 60:
		_step(engine, hero, 1.0, i == 0)
		max_x = maxf(max_x, hero.position.x)
		min_y = minf(min_y, hero.position.y)
		if not hero.on_ground:
			airborne_frames += 1
		elif i > 0:
			landed = true
			break
	_check(airborne_frames >= 10, "jump stays airborne for a full arc")
	_check(min_y <= 292.0, "jump rises above the log top (min y %.2f)" % min_y)
	_check(max_x > 862.0, "jump carries the hero past the log (max x %.1f)" % max_x)
	_check(landed, "hero lands after jumping the log")
	_check(hero.on_ground, "hero is grounded after the jump")

	# Jumping the barricade (top 294) from the ground just left of it.
	engine = _new_engine()
	hero = _spawn_hero(engine, 868.0)
	max_x = hero.position.x
	landed = false
	for i in 60:
		_step(engine, hero, 1.0, i == 0)
		max_x = maxf(max_x, hero.position.x)
		if hero.on_ground and i > 0:
			landed = true
			break
	_check(max_x > 926.0, "jump clears the barricade (max x %.1f)" % max_x)
	_check(landed and hero.on_ground, "hero lands after the barricade jump")

	# A lower hop from the log lands on the barricade top edge (or is held at
	# its face) instead of falling inside the solid at ground level.
	engine = _new_engine()
	hero = _spawn_hero(engine, 790.0)
	var clean := true
	for i in 60:
		_step(engine, hero, 1.0, i == 0)
		if hero.on_ground and i > 0:
			break
		if hero.on_ground:
			var inside_barricade: bool = hero.position.x > 884.0 and hero.position.x < 916.0 and hero.position.y > 294.5
			var inside_log: bool = hero.position.x > 816.0 and hero.position.x < 852.0 and hero.position.y > 292.5
			if inside_barricade or inside_log:
				clean = false
	_check(clean, "never stands at ground level inside an obstacle")
	var ok_landing: bool = absf(hero.position.y - 294.0) < 0.01 or (absf(hero.position.y - 320.0) < 0.01 and hero.position.x <= 874.01)
	_check(ok_landing, "lands on the barricade top or in front of its face (x %.1f, y %.1f)" % [hero.position.x, hero.position.y])
	for i in 30:
		_step(engine, hero, 1.0)
	if hero.position.x < 900.0:
		# Held at the barricade face: a second jump from there clears it.
		_approx(hero.position.x, 874.0, 0.01, "barricade face holds the hero at 874")
		for i in 60:
			_step(engine, hero, 1.0, i == 0)
			if hero.on_ground and i > 0:
				break
	_check(hero.position.x > 926.0, "hero continues past the barricade (x %.1f)" % hero.position.x)


func _section_deck() -> void:
	# A jump from under the deck (y 284, 36 px above the ground) lands on it.
	var engine: Variant = _new_engine()
	var hero: Variant = _spawn_hero(engine, 965.0)
	var landed_on_deck := false
	for i in 40:
		_step(engine, hero, 0.0, i == 0)
		if hero.on_ground and i > 0:
			landed_on_deck = true
			break
	_check(landed_on_deck, "jump under the deck lands on the deck")
	_approx(hero.position.y, 284.0, 0.01, "standing on the deck at y 284")
	_approx(hero.ground_y, 284.0, 0.01, "deck sets the ground floor")

	# Walking on the deck is flat.
	for i in 6:
		_step(engine, hero, 1.0)
	_approx(hero.position.y, 284.0, 0.01, "deck is flat to walk on")
	_approx(hero.position.x, 965.0 + 6.0 * 250.0 * DT, 0.05, "walking on the deck moves at run speed")

	# Walk off the left edge: fall, land on the barricade top (294), walk off it,
	# fall to the ground and get stopped by the log on the left (862).
	engine = _new_engine()
	hero = _spawn_hero(engine, 960.0, 284.0)
	hero.ground_y = 284.0
	var fell := false
	for i in 40:
		_step(engine, hero, -1.0)
		if not hero.on_ground:
			fell = true
	_check(fell, "walking off the deck edge starts a fall")
	_approx(hero.position.y, 320.0, 0.01, "hero ends on the ground after dropping off the deck")
	_approx(hero.position.x, 862.0, 0.05, "hero is stopped by the log after the drop")
	_check(hero.on_ground, "hero is grounded at the log")

	# Jumping up onto the tall watch deck (y 284) from the ground under it.
	engine = _new_engine()
	hero = _spawn_hero(engine, 1440.0)
	for i in 40:
		_step(engine, hero, 0.0, i == 0)
		if hero.on_ground and i > 0:
			break
	_approx(hero.position.y, 284.0, 0.01, "watch deck can be jumped onto from below")


func _section_drop_down() -> void:
	# Crouch + Jump on a one-way deck drops straight down to the ground.
	var engine: Variant = _new_engine()
	var hero: Variant = _spawn_hero(engine, 975.0, 284.0)
	hero.ground_y = 284.0
	_step(engine, hero, 0.0, true, true)
	_check(not hero.on_ground, "Crouch+Jump leaves the deck")
	_check(hero.jump_velocity >= 0.0, "drop falls instead of jumping (velocity %.2f)" % hero.jump_velocity)
	_approx(hero.ground_y, 320.0, 0.01, "drop targets the floor below")
	var min_y: float = float(hero.position.y)
	for i in 30:
		_step(engine, hero, 0.0, false, true)
		min_y = minf(min_y, hero.position.y)
	_check(min_y >= 283.99, "drop never rises above the deck (min y %.2f)" % min_y)
	_approx(hero.position.y, 320.0, 0.01, "drop lands on the ground below the deck")
	_check(hero.on_ground, "hero is grounded after the drop")
	_approx(hero.position.x, 975.0, 0.001, "drop keeps the horizontal position")

	# Crouch + Jump on plain ground (no deck above) is a normal jump.
	engine = _new_engine()
	hero = _spawn_hero(engine, 600.0)
	_step(engine, hero, 0.0, true, true)
	_check(hero.jump_velocity < 0.0, "Crouch+Jump on the ground jumps up")
	min_y = float(hero.position.y)
	for i in 40:
		_step(engine, hero, 0.0, false, true)
		min_y = minf(min_y, hero.position.y)
		if hero.on_ground and i > 0:
			break
	_check(min_y <= 282.0, "ground Crouch+Jump rises about 40 px (min y %.2f)" % min_y)
	_approx(hero.position.y, 320.0, 0.01, "ground Crouch+Jump lands back on the ground")

	# A jump under the deck lands back on the deck instead of passing through it.
	engine = _new_engine()
	hero = _spawn_hero(engine, 975.0)
	for i in 40:
		_step(engine, hero, 0.0, i == 0)
		if hero.on_ground and i > 0:
			break
	_approx(hero.position.y, 284.0, 0.01, "jump under the deck lands on the deck again")

	# Crouch + Jump on the solid terrace behaves like a normal jump too
	# (stand at the left edge, clear of the plank deck above the terrace).
	engine = _new_engine()
	hero = _spawn_hero(engine, 1120.0, 244.0)
	hero.ground_y = 244.0
	_step(engine, hero, 0.0, true, true)
	_check(hero.jump_velocity < 0.0, "Crouch+Jump on the terrace is a normal jump")
	min_y = hero.position.y
	for i in 40:
		_step(engine, hero, 0.0, false, true)
		min_y = minf(min_y, hero.position.y)
		if hero.on_ground and i > 0:
			break
	_check(min_y <= 206.0, "terrace Crouch+Jump rises (min y %.2f)" % min_y)
	_approx(hero.position.y, 244.0, 0.01, "terrace Crouch+Jump lands back on the terrace")

	# Holding Crouch keeps the hero still (axis is ignored while crouched).
	engine = _new_engine()
	hero = _spawn_hero(engine, 600.0)
	for i in 10:
		_step(engine, hero, 1.0, false, true)
	_approx(hero.position.x, 600.0, 0.001, "crouch stops horizontal movement")
	_step(engine, hero, 1.0, false, false)
	_approx(hero.position.x, 600.0 + 250.0 * DT, 0.01, "releasing crouch walks again")

	# Dropping through the watch deck with Crouch + Jump.
	engine = _new_engine()
	hero = _spawn_hero(engine, 1440.0, 284.0)
	hero.ground_y = 284.0
	_step(engine, hero, 0.0, true, true)
	for i in 30:
		_step(engine, hero, 0.0, false, true)
	_approx(hero.position.y, 320.0, 0.01, "watch deck drop lands on the ground")
	_check(hero.on_ground, "grounded after the watch deck drop")


func _section_stairs() -> void:
	# Walk right from 1040: up the left stairs, across the terrace, down the
	# right stairs, then along the ground.
	var engine: Variant = _new_engine()
	var hero: Variant = _spawn_hero(engine, 1040.0)
	var on_terrace_y := -1.0
	var on_left_ramp := false
	var on_right_ramp := false
	var max_rise := 320.0
	for i in 60:
		var before_x: float = float(hero.position.x)
		_step(engine, hero, 1.0)
		max_rise = minf(max_rise, hero.position.y)
		if hero.position.x > 1120.0 and hero.position.x < 1174.0 and absf(hero.position.y - 244.0) < 0.01:
			on_terrace_y = hero.position.y
		if before_x < 1090.0 and hero.position.x >= 1090.0 and absf(hero.position.y - 282.0) < 0.2:
			on_left_ramp = true
		if before_x < 1204.0 and hero.position.x >= 1204.0 and absf(hero.position.y - terrain.stair_y(terrain.stairs[1], hero.position.x)) < 0.05:
			on_right_ramp = true
	_check(on_left_ramp, "left stairs raise the hero to the ramp height")
	_approx(on_terrace_y, 244.0, 0.001, "terrace top reached at y 244")
	_check(on_right_ramp, "right stairs lower the hero along the ramp")
	_approx(max_rise, 244.0, 0.01, "terrace is the highest point of the walk")
	_approx(hero.position.y, 320.0, 0.01, "hero is back on the ground after the stairs")
	_approx(hero.position.x, 1040.0 + 60.0 * 250.0 * DT, 0.1, "stairs do not slow the horizontal speed")
	_check(hero.on_ground, "grounded at the end of the stair walk")

	# Walk left from 1250: climb the right stairs, cross the terrace, go down the
	# left stairs, then get blocked by the barricade at 926.
	engine = _new_engine()
	hero = _spawn_hero(engine, 1250.0)
	var reached_terrace := false
	for i in 60:
		_step(engine, hero, -1.0)
		if absf(hero.position.y - 244.0) < 0.01 and hero.position.x > 1120.0 and hero.position.x < 1174.0:
			reached_terrace = true
	_check(reached_terrace, "walking left climbs the right stairs to the terrace")
	_approx(hero.position.x, 926.0, 0.05, "barricade blocks the hero walking left at 926")
	_approx(hero.position.y, 320.0, 0.01, "hero is back on the ground after descending")
	_check(hero.on_ground, "grounded at the barricade")

	# Walking off the terrace edge is impossible: the side walls block it.
	engine = _new_engine()
	hero = _spawn_hero(engine, 1146.0, 244.0)
	hero.ground_y = 244.0
	_step(engine, hero, -1.0)
	_approx(hero.position.x, 1146.0 - 250.0 * DT, 0.01, "can walk on the terrace toward the stairs")
	_approx(hero.position.y, 244.0, 0.01, "terrace stays at 244")


func _section_ramp_landing() -> void:
	# Jumping right from x 956 sweeps low over the low end of the left stairs:
	# the hero must land on the ramp, not on the ground inside the staircase.
	var engine: Variant = _new_engine()
	var hero: Variant = _spawn_hero(engine, 956.0)
	for i in 60:
		_step(engine, hero, 1.0, i == 0)
		if hero.on_ground and i > 0:
			break
	_check(hero.position.x > 1062.0, "jump carries the hero onto the stairs (x %.1f)" % hero.position.x)
	_check(hero.position.y < 320.0, "lands on the ramp surface, not the ground inside it (y %.2f)" % hero.position.y)
	_approx(hero.position.y, terrain.stair_y(terrain.stairs[0], hero.position.x), 0.02, "feet rest on the left ramp")
	_check(hero.on_ground, "grounded on the ramp")
	for i in 40:
		_step(engine, hero, 1.0)
	_check(hero.position.x > 1180.0, "hero walks off the ramp and across the terrace (x %.1f)" % hero.position.x)
	_check(hero.position.y >= 243.99, "hero is on the terrace or descending (y %.2f)" % hero.position.y)


func _enemy_def(enemy_id: String) -> Dictionary:
	for entry in enemies_data.get("enemies", []):
		if str(entry.get("id", "")) == enemy_id:
			return entry
	return {}


func _section_ai_walk() -> void:
	# AI enemies use move_actor_x: they climb stairs onto and off the terrace.
	var engine: Variant = _new_engine()
	var enemy: Variant = _spawn_hero(engine, 1040.0)
	var enemy_on_terrace := false
	for i in 20:
		engine.move_actor_x(enemy, enemy.position.x + 8.0)
		if enemy.position.x > 1120.0 and enemy.position.x < 1174.0 and absf(enemy.position.y - 244.0) < 0.01:
			enemy_on_terrace = true
	_check(enemy_on_terrace, "enemy walks up the stairs onto the terrace (x %.1f, y %.1f)" % [enemy.position.x, enemy.position.y])
	for i in 20:
		engine.move_actor_x(enemy, enemy.position.x + 8.0)
	_approx(enemy.position.y, 320.0, 0.01, "enemy walks down the far stairs to the ground")

	# A solid obstacle in the walk path: the enemy AI hops over the log (816-852)
	# instead of standing against it forever.
	engine = _new_engine()
	var st: Dictionary = EnemyAIScript.make_state("log_hopper", _enemy_def("bandit_swordsman"), {"x": 780.0, "patrolFromX": 780.0, "patrolToX": 780.0}, rules, 1.0, "ai_walk")
	var hopper: Variant = st["c"]
	engine.add_combatant(hopper, Vector2(780.0, GROUND))
	_spawn_hero(engine, 960.0)
	var hopped := false
	for i in 120:
		EnemyAIScript.update(st, engine, DT)
		if not hopper.on_ground and hopper.position.y < GROUND - 4.0:
			hopped = true
		if hopper.position.x > 860.0 and hopper.on_ground:
			break
	_check(hopped, "enemy hops when the log blocks the way")
	_check(hopper.position.x > 860.0, "enemy clears the log (x %.1f)" % hopper.position.x)
	_approx(hopper.position.y, GROUND, 0.01, "enemy lands on the ground past the log")

	# Without terrain the engine keeps flat-ground behaviour (crouch + jump = jump).
	engine = _new_engine(false)
	var hero: Variant = _spawn_hero(engine, 800.0)
	_step(engine, hero, 1.0)
	_approx(hero.position.x, 800.0 + 250.0 * DT, 0.01, "no terrain: walking is unobstructed")
	_step(engine, hero, 0.0, true, true)
	_check(hero.jump_velocity < 0.0, "no terrain: Crouch+Jump is a normal jump")
	for i in 30:
		_step(engine, hero, 0.0, false, true)
	_approx(hero.position.y, 320.0, 0.01, "no terrain: hero lands on the flat ground")


# ---------------------------------------------------------------------------
# Full Mission 1 decks (Phase 11 fix for the under-deck soft-lock)
# ---------------------------------------------------------------------------

func _mission_engine(mt: Variant) -> Variant:
	var e: Variant = EngineScript.new(rules, 12345)
	e.load_buff_defs(buffs_data)
	e.bounds = Rect2(0.0, 0.0, 14800.0, 360.0)
	e.terrain = mt
	return e


func _section_mission_decks() -> void:
	# Full Mission 1: the camp watch deck and the cave deck are solid raised
	# decks. Their base fills the space under the deck, so no player can end up
	# in a pocket between the two stair ramps (the soft-lock seen in Mission 1
	# playtests). A one-way deck is left only at path_deck_a.
	var mission: Dictionary = {}
	for entry in encounters_data.get("encounters", []):
		if str(entry.get("id", "")) == "m1_bandit_territory":
			mission = entry
			break
	_check(not mission.is_empty(), "full mission encounter exists")
	if mission.is_empty():
		return
	var mt: Variant = TerrainScript.new()
	mt.load_from_encounter(mission)
	_check(mt.platforms.size() == 1, "only one one-way deck is left in the mission (path_deck_a)")
	# No one-way deck is left at the camp or the cave: Crouch + Jump cannot drop
	# the hero under a deck.
	_check(is_nan(mt.drop_floor(5720.0, 250.0)), "no Crouch + Jump drop on the camp watch deck")
	_check(is_nan(mt.drop_floor(10160.0, 272.0)), "no Crouch + Jump drop on the cave deck")
	# Nothing can enter the space under a deck at ground level: the base blocks a
	# body like a solid wall, on the ground and in the air.
	_approx(mt.block_x(5630.0, 5700.0, GROUND, 10.0, true), 5640.0, 0.001, "camp deck base blocks a body on the ground")
	_approx(mt.block_x(5630.0, 5700.0, 280.0, 10.0, false), 5640.0, 0.001, "camp deck base blocks a jumping body")
	_approx(mt.block_x(10090.0, 10160.0, GROUND, 10.0, true), 10110.0, 0.001, "cave deck base blocks a body on the ground")
	# A fall over a deck lands on its top, never inside the base.
	_approx(mt.land_floor(5720.0, 240.0, 310.0), 250.0, 0.001, "a fall over the camp deck lands on its top")
	_approx(mt.land_floor(10160.0, 260.0, 310.0), 272.0, 0.001, "a fall over the cave deck lands on its top")
	# Walking right from the left of the camp climbs the stairs, crosses the top
	# of the deck and comes down the right stairs; walking back does the same.
	for dir in [1.0, -1.0]:
		var engine: Variant = _mission_engine(mt)
		var hero: Variant = _spawn_hero(engine, 5500.0 if dir > 0.0 else 5950.0)
		var on_top := false
		for i in 150:
			_step(engine, hero, dir)
			if hero.position.x > 5660.0 and hero.position.x < 5790.0 and absf(hero.position.y - 250.0) < 0.01:
				on_top = true
			if (dir > 0.0 and hero.position.x > 5900.0) or (dir < 0.0 and hero.position.x < 5550.0):
				break
		_check(on_top, "hero walks over the camp watch deck top (dir %.0f)" % dir)
		if dir > 0.0:
			_check(hero.position.x > 5900.0, "hero crosses the camp deck to the right (x %.1f)" % hero.position.x)
			_approx(hero.position.y, GROUND, 0.01, "hero is back on the ground right of the camp")
		else:
			_check(hero.position.x < 5550.0, "hero crosses the camp deck back to the left (x %.1f)" % hero.position.x)
			_approx(hero.position.y, GROUND, 0.01, "hero is back on the ground left of the camp")
	# The same walk over the cave deck: y 272 on top.
	var cave_engine: Variant = _mission_engine(mt)
	var cave_hero: Variant = _spawn_hero(cave_engine, 9980.0)
	var cave_top := false
	for i in 150:
		_step(cave_engine, cave_hero, 1.0)
		if cave_hero.position.x > 10130.0 and cave_hero.position.x < 10190.0 and absf(cave_hero.position.y - 272.0) < 0.01:
			cave_top = true
		if cave_hero.position.x > 10300.0:
			break
	_check(cave_top, "hero walks over the cave deck top")
	_check(cave_hero.position.x > 10300.0, "hero crosses the cave deck to the right (x %.1f)" % cave_hero.position.x)
	_approx(cave_hero.position.y, GROUND, 0.01, "hero is back on the ground right of the cave deck")
