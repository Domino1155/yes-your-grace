extends SceneTree

## Headless tests for stamina, Block (right mouse) and Dash (Shift), plus the
## R ability aiming mode with left-click casting. Run from the client folder:
##   godot --headless --path . --script ../tools/test_actions.gd

const EngineScript = preload("res://src/combat/combat_engine.gd")
const RulesScript = preload("res://src/combat/combat_rules.gd")
const CombatantScript = preload("res://src/combat/combatant.gd")
const HeroSpriteScript = preload("res://src/core/hero_sprite.gd")

const GROUND := 320.0
const DT := 1.0 / 30.0
const HERO_ORDER := ["archer", "templar", "berserker", "healer", "mage"]
const EXPECTED_STAMINA := {"archer": 100.0, "templar": 140.0, "berserker": 115.0, "healer": 90.0, "mage": 80.0}

var passed := 0
var failed := 0
var failures: Array = []
var section_name := ""

var balance: Dictionary = {}
var heroes_data: Dictionary = {}
var buffs_data: Dictionary = {}
var training_data: Dictionary = {}
var rules: Variant = null


func _initialize() -> void:
	balance = _read_json("res://data/balance.json")
	heroes_data = _read_json("res://data/heroes.json")
	buffs_data = _read_json("res://data/buffs.json")
	training_data = _read_json("res://data/training.json")
	if balance.is_empty() or heroes_data.is_empty() or buffs_data.is_empty():
		print("ACTION TESTS: could not load data files")
		quit(1)
		return
	rules = RulesScript.from_balance(balance)
	_run()


func _run() -> void:
	var sync_sections: Array = [
		["hero_stamina", "_section_hero_stamina"],
		["block_and_stamina_engine", "_section_block_engine"],
		["block_depletion_regen", "_section_block_depletion"],
		["dash_engine", "_section_dash_engine"],
		["archer_aim_360", "_section_archer_aim"],
	]
	for entry in sync_sections:
		section_name = str(entry[0])
		var p0 := passed
		var f0 := failed
		call(str(entry[1]))
		print("  %-34s %3d passed, %d failed" % [section_name, passed - p0, failed - f0])

	section_name = "solo_mission_controls"
	var p1 := passed
	var f1 := failed
	await _section_mission_controls()
	print("  %-34s %3d passed, %d failed" % [section_name, passed - p1, failed - f1])

	print("")
	if not failures.is_empty():
		for line in failures:
			print("  FAILED: " + line)
	print("ACTION TESTS: %d passed, %d failed" % [passed, failed])
	quit(1 if failed > 0 else 0)


func _read_json(path: String) -> Dictionary:
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if parsed is Dictionary:
		return parsed
	return {}


func _check(condition: bool, label: String) -> void:
	if condition:
		passed += 1
	else:
		failed += 1
		failures.append("[%s] %s" % [section_name, label])


func _eq(actual: Variant, expected: Variant, label: String) -> void:
	if actual == expected:
		passed += 1
	else:
		failed += 1
		failures.append("[%s] %s (expected %s, got %s)" % [section_name, label, str(expected), str(actual)])


func _near(actual: float, expected: float, tol: float, label: String) -> void:
	if absf(actual - expected) <= tol:
		passed += 1
	else:
		failed += 1
		failures.append("[%s] %s (expected %.3f +- %.3f, got %.3f)" % [section_name, label, expected, tol, actual])


func _hero_def(hero_id: String) -> Dictionary:
	for entry in heroes_data.get("heroes", []):
		if str(entry.get("id", "")) == hero_id:
			return entry
	return {}


func _make_engine() -> Variant:
	var engine: Variant = EngineScript.new(rules, 4242)
	engine.load_buff_defs(buffs_data)
	engine.bounds = Rect2(0.0, 0.0, 2600.0, 360.0)
	var hero: Combatant = CombatantScript.from_hero(_hero_def("archer"), rules)
	hero.id = "hero"
	hero.team = "hero"
	engine.add_combatant(hero, Vector2(300.0, GROUND), 1)
	hero.ground_y = GROUND
	return engine


func _wait_frames(count: int) -> void:
	for i in range(count):
		await process_frame


func _wait_physics(count: int) -> void:
	for i in range(count):
		await physics_frame


# ---------------------------------------------------------------------------
# 1. Every hero has its own stamina pool.
# ---------------------------------------------------------------------------

func _section_hero_stamina() -> void:
	var seen := {}
	for hero_id in HERO_ORDER:
		var hero: Combatant = CombatantScript.from_hero(_hero_def(hero_id), rules)
		var max_stamina: float = hero.stats.max_stamina()
		_near(max_stamina, float(EXPECTED_STAMINA[hero_id]), 0.001, "%s max stamina from data" % hero_id)
		_near(hero.stats.stamina, max_stamina, 0.001, "%s starts at full stamina" % hero_id)
		seen[max_stamina] = true
	_eq(seen.size(), 5, "all five heroes have different stamina pools")
	_near(float(rules.block_stamina_per_second), 15.0, 0.001, "block drains 15 stamina per second")
	_near(float(rules.dash_stamina_cost), 20.0, 0.001, "dash costs 20 stamina")
	_near(float(rules.dash_distance), 110.0, 0.001, "dash distance 110 px")
	_near(float(rules.dash_cooldown_seconds), 0.5, 0.001, "dash cooldown 0.5 s")


# ---------------------------------------------------------------------------
# 2. Block: roots the hero, stops casts, drains stamina, reduces damage.
# ---------------------------------------------------------------------------

func _section_block_engine() -> void:
	var engine: Variant = _make_engine()
	var hero: Combatant = engine.get_combatant("hero")
	var x0: float = hero.position.x
	var res: Dictionary = engine.set_block(hero, true)
	_eq(bool(res.get("ok", false)), true, "set_block(true) starts the block")
	_eq(hero.is_blocking(), true, "hero is blocking")
	_eq(hero.can_act(), false, "blocking hero cannot act")
	_near(hero.stats.damage_reduction(), 0.0, 0.0001, "guard block negates hits instead of using the capped damage reduction stat")
	var hp_blocked: float = hero.stats.hp
	var blocked_probe: Dictionary = hero.take_damage(null, {"id": "probe", "baseDamage": 30.0}, {"source_id": "probe"})
	_eq(int(blocked_probe.get("amount", -1)), 0, "blocking negates a 30 damage hit")
	_eq(bool(blocked_probe.get("blocked", false)), true, "blocked hit is flagged")
	_eq(hero.stats.hp, hp_blocked, "blocked hit leaves HP unchanged")
	# Already rooted: movement input does nothing.
	for i in range(30):
		engine.apply_movement(hero, DT, 1.0, false, false, false)
		engine.update(DT)
	_near(hero.position.x, x0, 0.001, "blocking hero does not move")
	_eq(hero.is_blocking(), true, "block is held while stamina remains")
	_near(hero.stats.stamina, 100.0 - 15.0, 0.8, "one second of blocking drains 15 stamina")
	# Casting is rejected while blocking.
	var cast: Dictionary = engine.try_cast(hero, "primary", {"dir": Vector2(1, 0)})
	_eq(bool(cast.get("ok", true)), false, "primary attack is rejected while blocking")
	_eq(str(cast.get("reason", "")), "blocking", "cast failure reason is blocking")
	var dash: Dictionary = engine.try_dash(hero, {"dir": Vector2(1, 0)})
	_eq(bool(dash.get("ok", true)), false, "dash is rejected while blocking")
	_eq(str(dash.get("reason", "")), "blocking", "dash failure reason is blocking")
	# Release.
	engine.set_block(hero, false)
	_eq(hero.is_blocking(), false, "set_block(false) ends the block")
	_near(hero.stats.damage_reduction(), 0.0, 0.0001, "damage reduction ends with the block")
	# Starting a block needs at least block_min_stamina.
	hero.stats.stamina = 9.0
	var low: Dictionary = engine.set_block(hero, true)
	_eq(bool(low.get("ok", true)), false, "block needs 10 stamina to start")
	_eq(str(low.get("reason", "")), "stamina", "block failure reason is stamina")
	_eq(hero.is_blocking(), false, "no block below the minimum stamina")


# ---------------------------------------------------------------------------
# 3. Block ends at zero stamina, then stamina regenerates after the delay.
# ---------------------------------------------------------------------------

func _section_block_depletion() -> void:
	var engine: Variant = _make_engine()
	var hero: Combatant = engine.get_combatant("hero")
	hero.stats.stamina = 12.0
	engine.set_block(hero, true)
	_eq(hero.is_blocking(), true, "block starts at 12 stamina")
	var ticks := 0
	while hero.is_blocking() and ticks < 60:
		engine.update(DT)
		ticks += 1
	_eq(hero.is_blocking(), false, "block ends when stamina is depleted")
	_check(ticks >= 20 and ticks <= 28, "12 stamina lasts about 0.8 s of blocking (%d ticks)" % ticks)
	_near(hero.stats.stamina, 0.0, 0.001, "stamina is empty after the block breaks")
	# Held block does not restart at 0 stamina; no regen during the delay.
	engine.set_block(hero, true)
	_eq(hero.is_blocking(), false, "held block does not restart without stamina")
	for i in range(10):
		engine.update(DT)
	_near(hero.stats.stamina, 0.0, 0.001, "no stamina regeneration during the 0.6 s delay")
	for i in range(30):
		engine.update(DT)
	_check(hero.stats.stamina > 10.0 and hero.stats.stamina < 20.0, "stamina regenerates at 20 per second after the delay (%.1f)" % hero.stats.stamina)


# ---------------------------------------------------------------------------
# 4. Dash: fixed distance toward the cursor, stamina cost, cooldown.
# ---------------------------------------------------------------------------

func _section_dash_engine() -> void:
	var engine: Variant = _make_engine()
	var hero: Combatant = engine.get_combatant("hero")
	var x0: float = hero.position.x
	var res: Dictionary = engine.try_dash(hero, {"dir": Vector2(1, 0.3)})
	_eq(bool(res.get("ok", false)), true, "try_dash succeeds")
	_check(hero.dash_time_left > 0.0, "dash timer is running")
	_near(hero.stats.stamina, 80.0, 0.001, "dash spends 20 stamina")
	for i in range(6):
		engine.apply_movement(hero, DT, -1.0, false, false, false)
		engine.update(DT)
	var moved_right: float = hero.position.x - x0
	_check(moved_right > 100.0 and moved_right < 115.0, "dash moves about 110 px toward the cursor (%.1f)" % moved_right)
	_eq(hero.dash_time_left <= 0.0, true, "dash finishes after 0.14 s")
	_near(hero.stats.stamina, 80.0, 0.001, "no stamina regen during the dash and delay")
	# Cooldown refuses an immediate second dash.
	var cd_res: Dictionary = engine.try_dash(hero, {"dir": Vector2(1, 0)})
	_eq(bool(cd_res.get("ok", true)), false, "second dash during cooldown is refused")
	_eq(str(cd_res.get("reason", "")), "cooldown", "dash cooldown reason")
	# Wait out the cooldown, then dash left toward the cursor.
	for i in range(20):
		engine.update(DT)
	var x1: float = hero.position.x
	var res2: Dictionary = engine.try_dash(hero, {"dir": Vector2(-1, 0)})
	_eq(bool(res2.get("ok", false)), true, "dash after cooldown succeeds")
	for i in range(6):
		engine.apply_movement(hero, DT, 1.0, false, false, false)
		engine.update(DT)
	var moved_left: float = x1 - hero.position.x
	_check(moved_left > 100.0 and moved_left < 115.0, "dash moves left toward the cursor (%.1f)" % moved_left)
	# Refused without enough stamina.
	for i in range(40):
		engine.update(DT)
	hero.stats.stamina = 19.0
	var poor: Dictionary = engine.try_dash(hero, {"dir": Vector2(1, 0)})
	_eq(bool(poor.get("ok", true)), false, "dash needs 20 stamina")
	_eq(str(poor.get("reason", "")), "stamina", "dash failure reason is stamina")
	_eq(hero.dash_time_left, 0.0, "no dash without stamina")


# ---------------------------------------------------------------------------
# 5. Solo mission controls: R arms the ability, left click casts, block, dash.
# ---------------------------------------------------------------------------

func _section_mission_controls() -> void:
	var mission_node: Variant = load("res://src/mission/mission.gd").new()
	var hero_name := str(_hero_def("archer").get("name", "Archer"))
	mission_node.setup({
		"mode": "solo",
		"heroId": "archer",
		"heroName": hero_name,
		"missionId": "mission_1_bandit_territory",
		"missionName": "Bandit Territory",
		# Back from the pre-mission cutscene: the mission starts at once (no
		# briefing, no story card), so the control checks run with the hero live.
		"cutsceneDone": true,
		"players": [{"slot": 0, "name": "PLAYER 1", "heroId": "archer", "heroName": hero_name}],
	})
	root.add_child(mission_node)
	await _wait_frames(3)
	mission_node._begin_mission()
	await _wait_frames(2)
	if mission_node.has_method("_dismiss_story"):
		mission_node._dismiss_story()
		await _wait_frames(2)
	# The hero controller reads the real keyboard every frame; disable it so the
	# test drives arena.control_* directly.
	if mission_node.hero_node != null:
		mission_node.hero_node.active = false
	var hero: Combatant = mission_node.hero
	var hud: Variant = mission_node.hud
	var dbg: Dictionary = mission_node.get_debug_state()
	_eq(bool(dbg.get("hud", {}).get("showsStamina", false)), true, "HUD reports a stamina bar")
	var hints := str(dbg.get("hud", {}).get("hints", ""))
	_check(hints.contains("BLOCK") and hints.contains("DASH"), "HUD hints list BLOCK and DASH")
	var hint2 := str(dbg.get("hud", {}).get("hints2", ""))
	_check(hint2.contains("RMB: BLOCK") and hint2.contains("SHIFT: DASH"), "HUD mission hint names RMB block and Shift dash")
	_near(float(dbg.get("hero", {}).get("stamina", -1.0)), 100.0, 0.01, "HUD debug reports hero stamina")
	_near(float(dbg.get("hero", {}).get("maxStamina", -1.0)), 100.0, 0.01, "HUD debug reports hero max stamina")

	# R arms ability aiming; left click casts the ability and disarms.
	_check(bool(dbg.get("hero", {}).get("abilityArmed", true)) == false, "ability starts disarmed")
	mission_node.control_toggle_ability()
	dbg = mission_node.get_debug_state()
	_eq(bool(dbg.get("hero", {}).get("abilityArmed", false)), true, "R arms the ability aiming mode")
	_eq(bool(dbg.get("hud", {}).get("abilityArmed", false)), true, "HUD shows the armed state")
	check_no_cast(mission_node)
	# Left click outside armed mode would cast the primary; in armed mode it casts the ability.
	mission_node.cursor_world = Vector2(hero.position.x + 120.0, GROUND - 18.0)
	mission_node.control_primary(true)
	dbg = mission_node.get_debug_state()
	_eq(bool(dbg.get("hero", {}).get("abilityArmed", true)), false, "left click casts the ability and disarms")
	_eq(mission_node.engine.is_casting(hero.id), true, "armed left click starts casting the ability")
	await _wait_physics(45)
	dbg = mission_node.get_debug_state()
	_eq(mission_node.engine.is_casting(hero.id), false, "ability cast finishes")
	_check(float(dbg.get("slots", {}).get("ability1", {}).get("cooldown", 0.0)) > 0.0, "armed left click started the ability cooldown")
	# Toggling again while on cooldown does not arm.
	mission_node.control_toggle_ability()
	dbg = mission_node.get_debug_state()
	_eq(bool(dbg.get("hero", {}).get("abilityArmed", false)), false, "R does not arm while the ability is on cooldown")
	_check(str(dbg.get("hud", {}).get("toast", "")) != "", "cooldown refusal shows a toast")

	# Block: roots the hero and drains stamina; release restores movement.
	var bx: float = hero.position.x
	mission_node.control_block(true)
	await _wait_physics(2)
	dbg = mission_node.get_debug_state()
	_eq(bool(dbg.get("hero", {}).get("blocking", false)), true, "RMB hold starts a block")
	_eq(str(dbg.get("heroSprite", {}).get("anim", "")), "block", "blocking hero plays the block animation")
	mission_node.control_move(0.2, 1.0, false, false)
	_near(hero.position.x, bx, 0.5, "blocking hero does not move")
	mission_node.control_block(false)
	await _wait_physics(2)
	dbg = mission_node.get_debug_state()
	_eq(bool(dbg.get("hero", {}).get("blocking", true)), false, "releasing RMB ends the block")
	_eq(str(dbg.get("heroSprite", {}).get("anim", "")), "idle", "sprite returns to idle after the block ends")

	# Shift dash toward the cursor.
	hero.position = Vector2(140.0, GROUND)
	hero.ground_y = GROUND
	hero.stamina_regen_delay = 0.0
	hero.stats.stamina = hero.stats.max_stamina()
	hero.dash_cooldown = 0.0
	mission_node.cursor_world = Vector2(hero.position.x + 200.0, GROUND - 18.0)
	var dx0: float = hero.position.x
	mission_node.control_dash()
	_eq(hero.dash_time_left > 0.0, true, "Shift dash starts")
	await _wait_physics(1)
	_eq(str(mission_node.get_debug_state().get("heroSprite", {}).get("anim", "")), "dash", "Shift dash plays the dash animation")
	_near(hero.stats.stamina, hero.stats.max_stamina() - 20.0, 0.001, "dash spends 20 stamina")
	for i in range(8):
		mission_node.control_move(DT, 0.0, false, false)
		mission_node.engine.update(DT)
	var dx1: float = hero.position.x - dx0
	_check(dx1 > 100.0 and dx1 < 115.0, "dash moves the hero about 110 px toward the cursor (%.1f)" % dx1)

	# Not enough stamina: dash is refused with a toast.
	hero.stats.stamina = 5.0
	hero.dash_cooldown = 0.0
	hero.dash_time_left = 0.0
	mission_node.control_dash()
	_eq(hero.dash_time_left, 0.0, "dash is refused without enough stamina")
	_eq(str(mission_node.get_debug_state().get("hud", {}).get("toast", "")), "NOT ENOUGH STAMINA", "dash refusal shows NOT ENOUGH STAMINA")

	# Primary attack still works normally when the ability is not armed.
	await _wait_physics(20)
	hero.stats.stamina = hero.stats.max_stamina()
	mission_node.cursor_world = Vector2(hero.position.x + 100.0, GROUND - 18.0)
	mission_node.control_primary(true)
	_eq(str(mission_node.get_debug_state().get("heroSprite", {}).get("anim", "")), "attack_primary", "left click outside armed mode still does the primary attack")

	# Archer aim: the bow and arms follow the mission cursor in all directions.
	# Stop _process so the scripted cursor_world is not replaced by the OS mouse.
	mission_node.set_process(false)
	await _wait_physics(34)
	hero.position = Vector2(140.0, GROUND)
	hero.ground_y = GROUND
	mission_node.hero_node.position = hero.position
	mission_node.cursor_world = hero.position + Vector2(120.0, -21.0)
	await _wait_physics(2)
	dbg = mission_node.get_debug_state()
	_eq(str(dbg.get("hero", {}).get("heroId", "")), "archer", "aim check: solo mission hero is the Archer")
	_eq(str(dbg.get("heroSprite", {}).get("anim", "")), "idle", "aim check: Archer stays on logical idle while aiming")
	_eq(str(dbg.get("heroSprite", {}).get("animation", "")), "aim_idle_right", "aim check: cursor at the right plays aim_idle_right")
	_eq(int(dbg.get("heroSprite", {}).get("aimDir", -1)), 6, "aim check: cursor level shows 0 degrees")
	var aim_frames := {}
	for offset in [Vector2(0, -120), Vector2(-120, -120), Vector2(-120, 0), Vector2(-120, 120), Vector2(0, 120), Vector2(120, 120), Vector2(120, -120)]:
		mission_node.cursor_world = hero.position + Vector2(0.0, -21.0) + offset
		await _wait_physics(2)
		dbg = mission_node.get_debug_state()
		var spr: Dictionary = dbg.get("heroSprite", {})
		_check(bool(spr.get("aimed", false)), "aim check: cursor at %s shows an aim frame" % str(offset))
		aim_frames["%s|%s" % [str(spr.get("animation", "")), str(spr.get("aimDir", -1))]] = true
	_check(aim_frames.size() >= 7, "aim check: mission cursor picks a different frame per direction (%d)" % aim_frames.size())
	mission_node.cursor_world = hero.position + Vector2(120.0, -21.0 - 120.0)
	mission_node.control_primary(true)
	dbg = mission_node.get_debug_state()
	_eq(str(dbg.get("heroSprite", {}).get("anim", "")), "attack_primary", "aim check: aimed primary keeps logical attack_primary")
	_eq(str(dbg.get("heroSprite", {}).get("animation", "")), "aim_attack_primary_right", "aim check: aimed primary uses the aimed attack strip")
	_eq(int(dbg.get("heroSprite", {}).get("aimDir", -1)), 9, "aim check: cursor up-right shows 45 degrees on the attack strip")

	# Archer aim in the air: the jump, fall and land frames keep the bow on the cursor.
	await _wait_physics(34)
	hero.position = Vector2(140.0, GROUND)
	hero.ground_y = GROUND
	hero.jump_velocity = 0.0
	hero.on_ground = true
	hero.drop_ignore_y = -1.0e9
	mission_node.hero_node.position = hero.position
	hero.stats.stamina = hero.stats.max_stamina()
	await _air_aim_jump(mission_node, hero, "right")
	await _air_aim_jump(mission_node, hero, "left")
	mission_node.queue_free()
	await _wait_frames(3)


## Expected aim strip direction (0 = -90 deg straight down, 6 = 0 deg, 12 = +90 deg)
## for the current mission cursor seen from the hero center (mirrored strip for the left side).
func _air_expected_dir(mission_node: Variant, hero: Combatant) -> int:
	var to_cursor: Vector2 = mission_node.aim_world_point() - hero.center()
	var ang := rad_to_deg(atan2(-to_cursor.y, absf(to_cursor.x)))
	return clampi(int(round((ang + 90.0) / 15.0)), 0, 12)


## One jump in the solo mission with a fixed cursor 120 px ahead and 40 px above the
## hero center: rising plays aim_jump, the descent aim_fall, the landing aim_land.
## The hero node is inactive in this test, so the helper calls control_move() once
## per physics tick like arena_hero.gd and mirrors the vertical speed for the driver.
func _air_aim_jump(mission_node: Variant, hero: Combatant, side: String) -> void:
	var tick := 1.0 / 60.0
	var dx := 120.0 if side == "right" else -120.0
	var node: CharacterBody2D = mission_node.hero_node
	mission_node.cursor_world = Vector2(hero.position.x + dx, hero.position.y - 21.0 - 40.0)
	await _wait_physics(3)
	var dbg: Dictionary = mission_node.get_debug_state()
	_eq(str(dbg.get("heroSprite", {}).get("animation", "")), "aim_idle_" + side, "air aim (%s): standing aim uses aim_idle_%s" % [side, side])
	var prev: Vector2 = node.position
	var jump_edge := true
	var jump_spr := {}
	var jump_ok := false
	var jump_dir_ok := false
	var fall_spr := {}
	var fall_dir_ok := false
	var land_spr := {}
	for i in range(150):
		mission_node.control_move(tick, 0.0, jump_edge, false)
		jump_edge = false
		node.position = hero.position
		node.velocity = (node.position - prev) / tick
		prev = node.position
		await _wait_physics(1)
		dbg = mission_node.get_debug_state()
		var spr: Dictionary = dbg.get("heroSprite", {})
		var lg := str(spr.get("anim", ""))
		if lg == "jump" and jump_spr.is_empty():
			jump_spr = spr.duplicate()
			jump_ok = not hero.on_ground
			jump_dir_ok = int(spr.get("aimDir", -1)) == _air_expected_dir(mission_node, hero)
		elif lg == "fall" and fall_spr.is_empty():
			fall_spr = spr.duplicate()
			fall_dir_ok = int(spr.get("aimDir", -1)) == _air_expected_dir(mission_node, hero)
		elif lg == "land" and land_spr.is_empty():
			land_spr = spr.duplicate()
		elif lg == "idle" and not land_spr.is_empty():
			break
	_check(jump_ok, "air aim (%s): jump leaves the ground" % side)
	_eq(str(jump_spr.get("animation", "")), "aim_jump_" + side, "air aim (%s): rising uses the aimed jump strip" % side)
	_eq(bool(jump_spr.get("aimed", false)), true, "air aim (%s): rising frames are aimed" % side)
	_check(jump_dir_ok, "air aim (%s): rising bow points at the cursor" % side)
	_check(not fall_spr.is_empty(), "air aim (%s): the jump reaches the fall phase" % side)
	_eq(str(fall_spr.get("animation", "")), "aim_fall_" + side, "air aim (%s): falling uses the aimed fall strip" % side)
	_eq(bool(fall_spr.get("aimed", false)), true, "air aim (%s): fall frames are aimed" % side)
	_check(fall_dir_ok, "air aim (%s): fall bow points at the cursor from the airborne height" % side)
	_check(not land_spr.is_empty(), "air aim (%s): the jump ends with the land animation" % side)
	_eq(str(land_spr.get("animation", "")), "aim_land_" + side, "air aim (%s): landing uses the aimed land strip" % side)
	dbg = mission_node.get_debug_state()
	_eq(str(dbg.get("heroSprite", {}).get("animation", "")), "aim_idle_" + side, "air aim (%s): back on the ground plays aim_idle_%s" % [side, side])
	_check(hero.on_ground, "air aim (%s): the hero is back on the ground" % side)
	await _wait_physics(16)


# ---------------------------------------------------------------------------
# Archer aim: 24 world directions from the mirrored aim strips.
# ---------------------------------------------------------------------------

func _section_archer_aim() -> void:
	var sprite: Node2D = HeroSpriteScript.new()
	_check(sprite.load_hero("archer", 1.0), "archer aim: sprite loads its frames")
	_check(sprite.has_any_aim(), "archer aim: aim strips are present")
	for base in ["idle", "run", "jump", "fall", "land", "block", "dash", "attack_primary", "ability_volley"]:
		_check(sprite.has_aim_anim(base), "archer aim: %s has aim frames for both sides" % base)
	for other in ["templar", "berserker", "healer", "mage"]:
		var other_sprite: Node2D = HeroSpriteScript.new()
		other_sprite.load_hero(other, 1.0)
		_check(not other_sprite.has_any_aim(), "archer aim: aim strips are unique to the Archer (%s)" % other)
		other_sprite.free()
	_near(sprite.anim_length("idle"), 4.0 / 6.0, 0.001, "archer aim: idle length counts one direction only")
	_near(sprite.anim_length("attack_primary"), 6.0 / 16.0, 0.001, "archer aim: attack length counts one direction only")
	sprite.play("idle", true)
	var seen := {}
	var all_aimed := true
	for i in range(24):
		var ang := deg_to_rad(float(i) * 15.0)
		sprite.set_aim(Vector2(cos(ang), -sin(ang)) * 120.0, true)
		var st: Dictionary = sprite.get_state()
		seen["%s|%d|%d" % [str(st.get("animation", "")), int(st.get("aimDir", -1)), int(st.get("aimFacing", 0))]] = true
		if not bool(st.get("aimed", false)) or not str(st.get("animation", "")).begins_with("aim_idle_"):
			all_aimed = false
	_check(all_aimed, "archer aim: idle uses aim_idle frames for every cursor direction")
	_eq(seen.size(), 24, "archer aim: 24 cursor directions (15 deg steps) pick 24 distinct frames")
	sprite.set_aim(Vector2(120, 0), true)
	_eq(str(sprite.get_state().get("aimAnim", "")), "aim_idle_right", "archer aim: cursor right shows right-facing idle")
	_eq(int(sprite.get_state().get("aimDir", -1)), 6, "archer aim: cursor right aims 0 degrees (dir 6)")
	sprite.set_aim(Vector2(120, -120), true)
	_eq(int(sprite.get_state().get("aimDir", -1)), 9, "archer aim: cursor up-right aims 45 degrees (dir 9)")
	sprite.set_aim(Vector2(-120, -120), true)
	_eq(str(sprite.get_state().get("aimAnim", "")), "aim_idle_left", "archer aim: cursor up-left shows left-facing idle")
	_eq(int(sprite.get_state().get("aimDir", -1)), 9, "archer aim: cursor up-left aims 45 degrees on the mirrored strip")
	sprite.set_aim(Vector2(-120, 0), true)
	_eq(int(sprite.get_state().get("aimDir", -1)), 6, "archer aim: cursor left aims 0 degrees on the mirrored strip")
	sprite.set_aim(Vector2(0, -120), true)
	_eq(int(sprite.get_state().get("aimDir", -1)), 12, "archer aim: cursor straight up aims 90 degrees (dir 12)")
	sprite.set_aim(Vector2(0, 120), true)
	_eq(int(sprite.get_state().get("aimDir", -1)), 0, "archer aim: cursor straight down aims -90 degrees (dir 0)")
	sprite.set_aim(Vector2(120, 0), true)
	sprite.play("idle", true)
	sprite._advance_aim(1.0 / 6.0)
	_eq(int(sprite.get_state().get("frame", -1)), 13 + 6, "archer aim: idle loop advances the body frame at the same direction")
	sprite.play("attack_primary", true)
	sprite.set_aim(Vector2(0, -120), true)
	_eq(str(sprite.get_state().get("aimAnim", "")), "aim_attack_primary_right", "archer aim: primary attack uses the aimed attack strip")
	sprite._advance_aim(2.0)
	_eq(int(sprite.get_state().get("frame", -1)), 5 * 13 + 12, "archer aim: aimed attack holds its last body frame")
	sprite.play("hurt", true)
	_check(not bool(sprite.get_state().get("aimed", true)), "archer aim: reaction animations keep their own frames")
	sprite.set_aim(Vector2(120, 0), true)
	_eq(str(sprite.get_state().get("animation", "")), "hurt_right", "archer aim: turning the cursor does not override hurt frames")
	sprite.free()


func check_no_cast(mission_node: Variant) -> void:
	# Arming does not cast by itself.
	var slots: Dictionary = mission_node.get_debug_state().get("slots", {})
	_check(float(slots.get("ability1", {}).get("cooldown", 0.0)) <= 0.0, "arming with R does not cast by itself")
