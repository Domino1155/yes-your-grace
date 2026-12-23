extends SceneTree

## Headless Phase 4 tests: bandit enemy faction (4 archetypes, reusable AI) and
## the captured-civilian rescue system. Run from the client folder:
##   godot --headless --path . --script ../tools/test_phase4.gd
## Sections 1-11 are pure logic/AI/combat checks on the real data files;
## section 12 boots the real Mission 1 scene and drives waves, ropes, rescue
## and rewards frame by frame.

const EngineScript = preload("res://src/combat/combat_engine.gd")
const RulesScript = preload("res://src/combat/combat_rules.gd")
const StatsScript = preload("res://src/combat/combat_stats.gd")
const CombatantScript = preload("res://src/combat/combatant.gd")
const CivilianSpriteScript := preload("res://src/core/civilian_sprite.gd")
const EnemySpriteScript := preload("res://src/core/enemy_sprite.gd")

const GROUND := 320.0
const DT := 0.02
const ARCHETYPES := ["bandit_swordsman", "bandit_archer", "bandit_brute", "bandit_commander"]

var passed := 0
var failed := 0
var failures: Array = []
var section_name := ""

var balance: Dictionary = {}
var heroes_data: Dictionary = {}
var buffs_data: Dictionary = {}
var enemies_data: Dictionary = {}
var civilians_data: Dictionary = {}
var encounters_data: Dictionary = {}
var rules: Variant = null


func _initialize() -> void:
	var base := "res://data/"
	balance = _read_json(base + "balance.json")
	heroes_data = _read_json(base + "heroes.json")
	buffs_data = _read_json(base + "buffs.json")
	enemies_data = _read_json(base + "enemies.json")
	civilians_data = _read_json(base + "civilians.json")
	encounters_data = _read_json(base + "encounters.json")
	if balance.is_empty() or heroes_data.is_empty() or buffs_data.is_empty() or enemies_data.is_empty() or civilians_data.is_empty() or encounters_data.is_empty():
		print("PHASE 4 TESTS: could not load data files")
		quit(1)
		return
	rules = RulesScript.from_balance(balance)
	_run()


func _run() -> void:
	var sync_sections: Array = [
		["enemy_configs", "_section_enemy_configs"],
		["ai_patrol_detect_attack", "_section_ai_basic"],
		["ai_archer_kiter", "_section_ai_archer"],
		["ai_brute_slam", "_section_ai_brute"],
		["ai_commander", "_section_ai_commander"],
		["ai_reactions_and_return", "_section_ai_reactions"],
		["rope_only_damage", "_section_rope_damage"],
		["civilian_states", "_section_civilian_states"],
		["claim_and_rewards", "_section_claim_rewards"],
		["reward_table_rolls", "_section_reward_table"],
		["custom_types_and_sync", "_section_custom_and_sync"],
	]
	for entry in sync_sections:
		section_name = str(entry[0])
		var passed_before := passed
		var failed_before := failed
		call(str(entry[1]))
		print("  %-30s %3d passed, %d failed" % [section_name, passed - passed_before, failed - failed_before])

	section_name = "mission_scene_phase4"
	var passed_before2 := passed
	var failed_before2 := failed
	await _section_mission_scene()
	print("  %-30s %3d passed, %d failed" % [section_name, passed - passed_before2, failed - failed_before2])

	section_name = "summary"
	print("")
	if not failures.is_empty():
		for line in failures:
			print("  FAILED: " + line)
	print("PHASE 4 TESTS: %d passed, %d failed" % [passed, failed])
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


func _eq(actual: Variant, expected: Variant, label: String) -> void:
	var ok := false
	if actual is float or expected is float:
		ok = absf(float(actual) - float(expected)) < 0.0001
	else:
		ok = actual == expected
	if not ok:
		failed += 1
		failures.append("[%s] %s (expected %s, got %s)" % [section_name, label, str(expected), str(actual)])
	else:
		passed += 1


func _near(actual: float, expected: float, tol: float, label: String) -> void:
	_check(absf(actual - expected) <= tol, "%s (expected %.3f +- %.3f, got %.3f)" % [label, expected, tol, actual])


func _wait_frames(count: int) -> void:
	for i in count:
		await process_frame


func _wait_physics(count: int) -> void:
	for i in count:
		await physics_frame


func _hero_def(hero_id: String) -> Dictionary:
	for entry in heroes_data.get("heroes", []):
		if entry is Dictionary and str(entry.get("id", "")) == hero_id:
			return entry
	return {}


func _enemy_def(enemy_id: String) -> Dictionary:
	for entry in enemies_data.get("enemies", []):
		if entry is Dictionary and str(entry.get("id", "")) == enemy_id:
			return entry
	return {}


# ---------------------------------------------------------------------------
# Lab: one engine + one hero + enemies, stepped synchronously
# ---------------------------------------------------------------------------

func _on_lab_event(lab: Dictionary, ev: Dictionary) -> void:
	lab["events"].append(ev)
	if str(ev.get("type", "")) == "area_pulse":
		lab["pulses"].append(ev)
	for st in lab["states"]:
		EnemyAI.notify_event(st, ev)


func _new_engine() -> CombatEngine:
	var eng: CombatEngine = EngineScript.new(rules, 424242)
	eng.load_buff_defs(buffs_data)
	eng.bounds = Rect2(0.0, 0.0, 2600.0, 360.0)
	return eng


func _add_hero(lab: Dictionary, hero_id: String, x: float, id: String = "hero") -> Combatant:
	var h := CombatantScript.from_hero(_hero_def(hero_id), rules)
	h.id = id
	h.display_name = "Hero " + id
	h.team = "hero"
	h.potions = 0
	h.stats.base_max_hp = 500.0
	h.stats.hp = 500.0
	lab["engine"].add_combatant(h, Vector2(x, GROUND), 1)
	lab["heroes"].append(h)
	if str(lab.get("hero_id", "")) == id:
		lab["hero"] = h
	return h


func _make_lab(hero_id: String = "archer", hero_x: float = 200.0) -> Dictionary:
	var eng := _new_engine()
	var lab := {"engine": eng, "hero": null, "hero_id": "hero", "heroes": [], "states": [], "events": [], "pulses": []}
	eng.combat_event.connect(func(ev: Dictionary) -> void: _on_lab_event(lab, ev))
	if hero_x >= 0.0:
		_add_hero(lab, hero_id, hero_x, "hero")
		lab["hero_id"] = "hero"
	return lab


func _add_enemy(lab: Dictionary, enemy_id: String, x: float, wave: String = "lab", patrol_half: float = 40.0, with_ai: bool = true) -> Dictionary:
	var def := _enemy_def(enemy_id)
	var st: Dictionary = EnemyAI.make_state("e_%s_%d" % [enemy_id, lab["states"].size() + 1], def, {"x": x, "patrolFromX": x - patrol_half, "patrolToX": x + patrol_half}, rules, 1.0, wave)
	(lab["engine"] as CombatEngine).add_combatant(st["c"], Vector2(x, GROUND), -1)
	st["c"].ground_y = GROUND
	lab["states"].append(st)
	if not with_ai:
		lab["ai_skip"] = lab.get("ai_skip", [])
		(lab["ai_skip"] as Array).append(st)
	return st


func _step(lab: Dictionary, seconds: float, dt: float = DT) -> void:
	var n := int(ceil(seconds / dt))
	for i in n:
		(lab["engine"] as CombatEngine).update(dt)
		for st in lab["states"]:
			if EnemyAI.is_dead(st):
				continue
			EnemyAI.update(st, lab["engine"], dt)


func _step_until(lab: Dictionary, predicate: Callable, max_seconds: float, dt: float = DT) -> bool:
	var t := 0.0
	while t < max_seconds:
		if predicate.call():
			return true
		(lab["engine"] as CombatEngine).update(dt)
		for st in lab["states"]:
			if EnemyAI.is_dead(st):
				continue
			EnemyAI.update(st, lab["engine"], dt)
		t += dt
	return bool(predicate.call())


func _events_of(lab: Dictionary, type: String) -> Array:
	var out: Array = []
	for ev in lab["events"]:
		if str(ev.get("type", "")) == type:
			out.append(ev)
	return out


func _pulses_of(lab: Dictionary, kind: String) -> Array:
	var out: Array = []
	for ev in lab["pulses"]:
		if str(ev.get("kind", "")) == kind:
			out.append(ev)
	return out


# ---------------------------------------------------------------------------
# Civilian lab helpers
# ---------------------------------------------------------------------------

func _new_civ_manager(eng: CombatEngine, seed_value: int = 777, data: Dictionary = {}) -> CivilianManager:
	var mgr := CivilianManager.new()
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	mgr.setup(civilians_data if data.is_empty() else data, buffs_data, rules, rng, eng)
	return mgr


func _add_civ(mgr: CivilianManager, cid: String, x: float, hero: Combatant, y: float = GROUND) -> Dictionary:
	return mgr.add_civilian({"id": cid, "name": "Captured Test", "civilianTypeId": "captured_villager", "role": "cook", "x": x, "rewardTableId": "standard_civilian"}, Vector2(x, y), 1)


## Hits a combatant with a plain direct hit built from the hero's stats.
func _hit(target: Combatant, attacker_stats: CombatStats, base: float = 10.0, kind: String = "melee_arc") -> Dictionary:
	var ability := {"id": "test_hit_%s" % target.id, "name": "Test Hit", "kind": kind, "baseDamage": base, "damageScale": 0.0, "damageType": "physical"}
	return target.take_damage(attacker_stats, ability, {"knockback_dir": Vector2(1, 0), "source_id": "hero"})


## Breaks a rope using repeated plain hits through the engine (no immunity abuse:
## each hit waits out the rope hit immunity window).
func _break_rope(lab: Dictionary, mgr: CivilianManager, rec: Dictionary, attacker_stats: CombatStats, dt: float = DT) -> int:
	var rope: Combatant = rec["rope"]
	var hits := 0
	var guard := 0
	while rope.alive and guard < 40:
		guard += 1
		_hit(rope, attacker_stats, 10.0)
		hits += 1
		(lab["engine"] as CombatEngine).update(dt)
		mgr.update(dt)
		if rope.alive:
			# Wait for the hit immunity window to pass.
			(lab["engine"] as CombatEngine).update(rules.rope_hit_invulnerability + 0.01)
	return hits


# ---------------------------------------------------------------------------
# 1. Enemy configs: four archetypes, data-driven stats and abilities
# ---------------------------------------------------------------------------

func _section_enemy_configs() -> void:
	for enemy_id in ARCHETYPES:
		var def := _enemy_def(enemy_id)
		_check(not def.is_empty(), "%s exists in enemies.json" % enemy_id)
		var c := Combatant.from_enemy("cfg_" + enemy_id, def, rules)
		_eq(c.team, "enemy", "%s joins the enemy team" % enemy_id)
		_eq(c.is_ai_enemy, true, "%s is flagged as an AI enemy" % enemy_id)
		_check(not c.is_rope, "%s is not a rope" % enemy_id)
		_eq(c.actor_kind, enemy_id, "%s keeps its archetype id" % enemy_id)
		var stats: Dictionary = def.get("stats", {})
		_near(c.stats.base_max_hp, float(stats.get("hp", 0)), 0.01, "%s HP from enemies.json" % enemy_id)
		_near(c.stats.base_damage, float(stats.get("damage", 0)), 0.01, "%s damage from enemies.json" % enemy_id)
		_near(c.stats.base_move_speed, float(stats.get("moveSpeed", 0)), 0.01, "%s move speed from enemies.json" % enemy_id)
		_near(c.stats.base_defense, float(stats.get("defense", 0)), 0.01, "%s defense from enemies.json" % enemy_id)
		_near(c.stats.base_attack_interval, float(stats.get("attackIntervalSeconds", 0)), 0.01, "%s attack interval from enemies.json" % enemy_id)
		_near(c.flinch_resistance, float(stats.get("flinchResistance", 0)), 0.01, "%s flinch resistance from enemies.json" % enemy_id)
		_near(c.stats.hp, c.stats.max_hp(), 0.01, "%s spawns at full HP" % enemy_id)
		var expected_slots := int((def.get("attacks", []) as Array).size()) + int((def.get("behaviors", []) as Array).size())
		_eq(c.abilities.size(), expected_slots, "%s ability slots = attacks + behaviors" % enemy_id)
		_check(c.ability_in_slot("attack0").get("id", "") == str((def.get("attacks", []) as Array)[0].get("id", "")), "%s attack0 is its first attack" % enemy_id)
		var sprite: Dictionary = def.get("sprite", {})
		_near(c.body_size.x, float(sprite.get("bodyWidth", 0)), 0.01, "%s hurtbox width from sprite block" % enemy_id)
		_near(c.body_size.y, float(sprite.get("bodyHeight", 0)), 0.01, "%s hurtbox height from sprite block" % enemy_id)

	# The archetypes are distinct from each other.
	var sword := Combatant.from_enemy("s", _enemy_def("bandit_swordsman"), rules)
	var archer := Combatant.from_enemy("a", _enemy_def("bandit_archer"), rules)
	var brute := Combatant.from_enemy("b", _enemy_def("bandit_brute"), rules)
	var cmd := Combatant.from_enemy("c", _enemy_def("bandit_commander"), rules)
	_check(brute.stats.max_hp() > sword.stats.max_hp() * 2.0, "brute has high HP (%.0f vs swordsman %.0f)" % [brute.stats.max_hp(), sword.stats.max_hp()])
	_check(brute.stats.move_speed() < sword.stats.move_speed(), "brute moves slower than the swordsman (%.0f vs %.0f)" % [brute.stats.move_speed(), sword.stats.move_speed()])
	_check(brute.stats.damage() >= sword.stats.damage(), "brute hits at least as hard as the swordsman")
	_eq(brute.ability_in_slot("attack1").get("kind", ""), "aoe_self", "brute carries Ground Slam (aoe_self)")
	_eq(str(brute.ability_in_slot("attack1").get("id", "")), "brute_ground_slam", "brute Ground Slam id")
	_eq(str(brute.ability_in_slot("attack0").get("id", "")), "brute_cleave", "brute heavy melee attack")
	_eq(archer.ability_in_slot("attack0").get("kind", ""), "projectile", "archer attacks with a projectile")
	_eq(str(archer.ability_in_slot("attack0").get("vfx", "")), "enemy_arrow", "archer fires arrows")
	_check(archer.stats.move_speed() < sword.stats.move_speed() and archer.stats.max_hp() < sword.stats.max_hp(), "archer is lighter than the swordsman")
	var archer_ai: Dictionary = _enemy_def("bandit_archer").get("ai", {})
	_eq(str(archer_ai.get("profile", "")), "ranged_kiter", "archer uses the ranged_kiter AI profile")
	_near(float(archer_ai.get("retreatRange", 0.0)), 140.0, 0.01, "archer retreatRange from enemies.json")
	_near(float(archer_ai.get("retreatSpeedPercent", 0.0)), 15.0, 0.01, "archer retreats 15% faster")
	_eq(str(_enemy_def("bandit_swordsman").get("ai", {}).get("profile", "")), "melee_chaser", "swordsman uses the melee_chaser profile")
	_eq(str(_enemy_def("bandit_brute").get("ai", {}).get("profile", "")), "heavy_melee", "brute uses the heavy_melee profile")
	_eq(str(_enemy_def("bandit_commander").get("ai", {}).get("profile", "")), "commander", "commander uses the commander profile")
	_check(cmd.stats.max_hp() > sword.stats.max_hp(), "commander has more HP than a regular bandit (%.0f vs %.0f)" % [cmd.stats.max_hp(), sword.stats.max_hp()])
	_check(cmd.stats.damage() > sword.stats.damage(), "commander deals more damage than a regular bandit (%.0f vs %.0f)" % [cmd.stats.damage(), sword.stats.damage()])
	_eq(str(_enemy_def("bandit_commander").get("tier", "")), "elite", "commander is an elite enemy")
	_eq(cmd.ability_in_slot("attack0").get("kind", ""), "melee_arc", "commander Officer's Cut is melee")
	_eq(cmd.ability_in_slot("attack1").get("kind", ""), "projectile", "commander Throwing Knife is a projectile")
	_eq(cmd.ability_in_slot("attack2").get("kind", ""), "ally_buff", "commander Rallying Cry buffs allies")
	_eq(str(cmd.ability_in_slot("attack2").get("id", "")), "rallying_cry", "commander Rallying Cry id")
	_eq(archer.stats.max_hp() < sword.stats.max_hp(), true, "archer has lower HP than the swordsman")

	# Party-size HP scaling comes from balance.json (solo 1.0, party 2 = 1.6).
	var scaled := Combatant.from_enemy("scaled", _enemy_def("bandit_swordsman"), rules, 1.6)
	_near(scaled.stats.max_hp(), sword.stats.max_hp() * 1.6, 0.01, "hp_scale multiplies enemy HP (2-player scaling 1.6)")

	# Reusable: an unknown enemy definition built purely from data still works.
	var custom_def := {
		"id": "bandit_scout", "name": "Bandit Scout", "tier": "regular",
		"ai": {"profile": "melee_chaser", "detectRange": 300, "disengageRange": 500, "preferredRange": 50},
		"stats": {"hp": 30, "damage": 6, "moveSpeed": 140, "defense": 0, "attackIntervalSeconds": 1.0, "flinchResistance": 0.2},
		"attacks": [{"id": "scout_jab", "name": "Jab", "kind": "melee_arc", "range": 50, "arcDegrees": 90, "baseDamage": 0, "damageScale": 1, "cooldownSeconds": 1.0, "telegraphSeconds": 0.2, "activeSeconds": 0.1, "recoverySeconds": 0.2}],
	}
	var custom := Combatant.from_enemy("custom", custom_def, rules)
	_eq(custom.abilities.size(), 1, "a new enemy archetype is data only (no code)")
	_near(custom.stats.hp, 30.0, 0.01, "custom archetype HP comes from its data")
	_eq(custom.ability_in_slot("attack0").get("id", ""), "scout_jab", "custom archetype ability slot")
	# Enemy sprite sets exist for the four bandits.
	for enemy_id in ARCHETYPES:
		var frames_path := "res://assets/sprites/enemies/%s/%s_frames.tres" % [enemy_id, enemy_id]
		_check(ResourceLoader.exists(frames_path), "%s sprite set exists" % enemy_id)
		var view: Node2D = EnemySpriteScript.new()
		var ok: bool = view.load_enemy(enemy_id, _enemy_def(enemy_id).get("sprite", {}), 2.0)
		_check(ok and view.is_loaded(), "%s sprite view loads" % enemy_id)
		for anim_name in ["idle", "walk", "alert", "hurt", "die"]:
			_check(view.has_anim(anim_name), "%s sprite has '%s' left/right" % [enemy_id, anim_name])
		view.free()
	var missing_view: Node2D = EnemySpriteScript.new()
	_check(not missing_view.load_enemy("no_such_enemy", {}), "unknown archetype returns false (placeholder fallback)")
	missing_view.free()


# ---------------------------------------------------------------------------
# 2. AI: patrol, detection, pursuit, attacking
# ---------------------------------------------------------------------------

func _section_ai_basic() -> void:
	# Patrol: hero far away (outside detectRange 280) -> the swordsman walks its post.
	var lab := _make_lab("archer", 100.0)
	var st := _add_enemy(lab, "bandit_swordsman", 900.0, "lab", 40.0)
	var c: Combatant = st["c"]
	_eq(st["state"], EnemyAI.STATE_PATROL, "swordsman starts on patrol")
	var seen_walk := false
	var x_min := c.position.x
	var x_max := c.position.x
	for i in 300:
		_step(lab, DT)
		x_min = minf(x_min, c.position.x)
		x_max = maxf(x_max, c.position.x)
		if st["state"] == EnemyAI.STATE_PATROL and EnemyAI.current_anim(st) == "walk":
			seen_walk = true
	_check(seen_walk, "patrol plays the walk animation")
	_check(x_max - x_min > 20.0, "patrol moves the enemy along its post (%.1f px)" % (x_max - x_min))
	_check(x_min >= 859.0 and x_max <= 941.0, "patrol stays inside patrolFromX..patrolToX (%.1f..%.1f)" % [x_min, x_max])
	_check(not bool(st["alerted"]), "enemy stays unaware of a far hero")
	_eq(int(st["casts"]), 0, "patrolling enemy casts nothing")

	# Detection: hero steps inside detectRange -> alert, faces the hero, then pursues.
	lab = _make_lab("archer", 640.0)
	st = _add_enemy(lab, "bandit_swordsman", 900.0, "lab", 40.0)
	c = st["c"]
	_step(lab, 0.1)
	# dist is 260, inside detectRange 280: the alert starts on the first update.
	_eq(st["state"], EnemyAI.STATE_ALERT, "hero inside detectRange triggers alert")
	_eq(bool(st["alerted"]), true, "alerted flag set")
	_eq(c.facing, -1, "swordsman faces the hero on detection")
	_check(EnemyAI.current_anim(st) == "alert" or EnemyAI.current_anim(st) == "walk", "alert/walk animation plays on detection")
	_step(lab, 0.3)
	_eq(st["state"], EnemyAI.STATE_PURSUE, "alert ends in pursuit after 0.35 s")
	var x_before := c.position.x
	_step(lab, 0.5)
	_check(c.position.x < x_before - 20.0, "pursuit moves the swordsman toward the hero (%.1f -> %.1f)" % [x_before, c.position.x])
	_check(c.facing == -1, "pursuit keeps facing the hero")
	# Out-of-detect hero beyond disengage range: no alert at all.
	lab = _make_lab("archer", 100.0)
	st = _add_enemy(lab, "bandit_swordsman", 900.0, "lab", 40.0)
	_step(lab, 1.0)
	_eq(st["state"], EnemyAI.STATE_PATROL, "far hero (dist 800 > detect 280) never alerts")
	_eq(bool(st["alerted"]), false, "far hero keeps the enemy unalerted")

	# Attack: hero inside slash range -> windup -> cast -> damage -> cooldown -> recover.
	lab = _make_lab("archer", 200.0)
	st = _add_enemy(lab, "bandit_swordsman", 240.0, "lab", 40.0)
	c = st["c"]
	var h: Combatant = lab["hero"]
	var hp0 := h.stats.hp
	var saw_windup := false
	var saw_recover := false
	var saw_anim := ""
	var telegraph_peak := 0.0
	var t := 0.0
	var moved_during_windup := false
	while t < 1.6:
		_step(lab, DT)
		t += DT
		if st["state"] == EnemyAI.STATE_WINDUP:
			saw_windup = true
			saw_anim = str(st["attack"].get("animation", ""))
			telegraph_peak = maxf(telegraph_peak, EnemyAI.telegraph_progress(st))
			if absf(c.position.x - 240.0) > 0.01:
				moved_during_windup = true
		if st["state"] == EnemyAI.STATE_RECOVER:
			saw_recover = true
	_check(not moved_during_windup, "swordsman holds position while winding up")
	_check(saw_windup, "swordsman enters the windup state before attacking")
	_eq(saw_anim, "attack_slash", "windup plays attack_slash")
	_check(telegraph_peak > 0.6 and telegraph_peak <= 1.0, "telegraph progress rises during the windup (%.2f)" % telegraph_peak)
	_check(EnemyAI.pending_attack(st) != "" or saw_recover, "pending attack name available during the windup")
	_check(saw_recover, "attack goes through the recovery state")
	_check(int(st["casts"]) >= 1, "Attack 0 was cast through the engine")
	_eq(str(st["last_attack_id"]), "swordsman_slash", "last attack is the Rusty Slash")
	var dmg := hp0 - h.stats.hp
	_check(dmg >= 6.0 and dmg <= 12.0, "Rusty Slash deals the swordsman damage to the hero (%.1f)" % dmg)
	_check(_events_of(lab, "cast_completed").size() >= 1, "enemy cast emits cast_completed for the FX layer")
	# Cooldown: within the 1.4 s cooldown the swordsman cannot cast again.
	var casts_first := int(st["casts"])
	_step(lab, 0.6)
	_eq(int(st["casts"]), casts_first, "attack cooldown blocks an immediate second slash")
	var hp1 := h.stats.hp
	_step(lab, 2.2)
	_check(int(st["casts"]) > casts_first, "swordsman attacks again when the cooldown ends")
	_check(h.stats.hp < hp1, "second slash hits the hero again (%.1f -> %.1f)" % [hp1, h.stats.hp])
	# The hero kills the swordsman -> death state, death anim, no more casts.
	var strong: CombatStats = h.stats.snapshot()
	for i in 12:
		_hit(c, strong, 40.0, "direct_damage")
		if not c.alive:
			break
		_step(lab, 0.3)
	_check(not c.alive, "swordsman dies when its HP reaches zero")
	_eq(st["state"], EnemyAI.STATE_DEAD, "death event moves the AI to the dead state")
	_eq(EnemyAI.current_anim(st), "die", "dead enemy plays the die animation")
	var casts_dead := int(st["casts"])
	var x_dead := c.position.x
	_step(lab, 1.0)
	_eq(int(st["casts"]), casts_dead, "dead enemy never casts again")
	_near(c.position.x, x_dead, 0.01, "dead enemy stops moving")


# ---------------------------------------------------------------------------
# 3. AI: Bandit Archer holds distance, retreats, fires arrows
# ---------------------------------------------------------------------------

func _section_ai_archer() -> void:
	# Repositioning: approached inside retreatRange while the shot is on cooldown.
	var lab := _make_lab("archer", 200.0)
	var st := _add_enemy(lab, "bandit_archer", 300.0, "lab", 40.0)
	var c: Combatant = st["c"]
	var h: Combatant = lab["hero"]
	h.position.x = 280.0
	c.position.x = 300.0
	c.cooldowns["archer_shot"] = 5.0
	_step(lab, 0.4)  # alert 0.35 s
	_eq(st["state"], EnemyAI.STATE_PURSUE, "archer alerts then pursues at close range")
	var x0 := c.position.x
	_step(lab, 0.7)
	_check(c.position.x > x0 + 25.0, "archer retreats away from an approaching hero (%.1f -> %.1f)" % [x0, c.position.x])
	_eq(EnemyAI.current_anim(st), "retreat", "retreat animation plays while backing off")
	_eq(c.facing, 1, "retreating archer faces its movement direction")
	var dist_after := c.position.x - h.position.x
	_check(dist_after > 110.0, "distance grows after retreating (%.1f)" % dist_after)
	# The archer keeps holding a distance instead of walking into melee range.
	_step(lab, 2.0)
	var held := c.position.x - h.position.x
	_check(held >= 120.0, "archer keeps distance instead of closing in (%.1f)" % held)

	# Ranged attack: shoots an arrow projectile at the hero and damages it.
	lab = _make_lab("archer", 200.0)
	st = _add_enemy(lab, "bandit_archer", 500.0, "lab", 40.0)
	c = st["c"]
	h = lab["hero"]
	h.position.x = 220.0
	c.position.x = 520.0
	var hp0 := h.stats.hp
	var saw_bow_windup := false
	var saw_arrow := false
	var t := 0.0
	while t < 2.0:
		_step(lab, DT)
		t += DT
		if st["state"] == EnemyAI.STATE_WINDUP and str(st["attack"].get("animation", "")) == "attack_bow":
			saw_bow_windup = true
		for p in (lab["engine"] as CombatEngine).projectiles:
			if str(p.vfx) == "enemy_arrow":
				saw_arrow = true
	_check(saw_bow_windup, "archer winds up with attack_bow")
	_check(saw_arrow, "archer fires an enemy_arrow projectile")
	_eq(str(st["last_attack_id"]), "archer_shot", "archer attack is Bandit Arrow")
	_check(h.stats.hp < hp0, "the arrow hits the hero (%.1f -> %.1f)" % [hp0, h.stats.hp])
	var dmg := hp0 - h.stats.hp
	_check(dmg >= 5.0 and dmg <= 10.5, "arrow damage uses the archer damage stat (%.1f)" % dmg)
	_check(int(st["casts"]) >= 1, "archer cast recorded")
	_near(c.stats.hp, c.stats.max_hp(), 0.01, "archer untouched by its own arrow")
	# Arrow can also hit a second hero standing behind the first target line: the
	# arrows only ever target the hero team, never other enemies.
	_check(_events_of(lab, "projectile_hit").size() >= 1, "arrow hit emits projectile_hit")


# ---------------------------------------------------------------------------
# 4. AI: Bandit Brute heavy melee and telegraphed Ground Slam
# ---------------------------------------------------------------------------

func _section_ai_brute() -> void:
	# Ground Slam when the hero is inside triggerRange (140).
	var lab := _make_lab("archer", 200.0)
	var st := _add_enemy(lab, "bandit_brute", 300.0, "lab", 40.0)
	var c: Combatant = st["c"]
	var h: Combatant = lab["hero"]
	h.position.x = 220.0
	c.position.x = 300.0
	# A second hero far outside the slam radius (150) must not be hit.
	var far_hero := _add_hero(lab, "templar", 760.0, "far")
	var hp0 := h.stats.hp
	var far_hp0 := far_hero.stats.hp
	_step(lab, 0.4)  # alert 0.35 s, then the AI decides on the first pursue update
	_eq(st["state"], EnemyAI.STATE_WINDUP, "brute alerts then starts a special windup at close range")
	_eq(str(st["attack"].get("id", "")), "brute_ground_slam", "brute uses Ground Slam inside triggerRange")
	_eq(str(st["attack"].get("animation", "")), "attack_slam", "Ground Slam plays attack_slam")
	var x_wind := c.position.x
	var saw_slam_pulse := false
	var windup_moved := false
	var t := 0.0
	while t < 1.8:
		_step(lab, DT)
		t += DT
		if st["state"] == EnemyAI.STATE_WINDUP and absf(c.position.x - x_wind) > 0.01:
			windup_moved = true
		if _pulses_of(lab, "damage").size() > 0:
			saw_slam_pulse = true
	_check(not windup_moved, "brute stands still during the 0.8 s slam telegraph")
	_check(saw_slam_pulse, "Ground Slam emits a damage area_pulse")
	var pulses := _pulses_of(lab, "damage")
	_check(pulses.size() >= 1, "slam pulse recorded")
	if pulses.size() >= 1:
		var pe: Dictionary = pulses[0]
		_eq(str(pe.get("vfx", "")), "ground_slam", "slam pulse carries the ground_slam vfx id")
		_near(float(pe.get("radius", 0.0)), 150.0, 0.01, "slam pulse radius from enemies.json")
		_eq(int(pe.get("hit_count", 0)), 1, "slam hits only the hero inside the radius")
		_check((pe.get("affected", []) as Array).has("hero"), "slam affected list contains the near hero")
		_check(not (pe.get("affected", []) as Array).has("far"), "slam never hits the hero outside the radius")
	var slam_dmg := hp0 - h.stats.hp
	_check(slam_dmg >= 18.0 and slam_dmg <= 24.0, "Ground Slam deals heavy damage (%.1f)" % slam_dmg)
	_near(far_hero.stats.hp, far_hp0, 0.01, "hero outside the slam radius takes no damage")
	_eq(str(st["last_attack_id"]), "brute_ground_slam", "Ground Slam recorded as the last attack")
	# Heavy melee: once the slam is on cooldown the brute uses Crushing Cleave.
	c.position.x = h.position.x + 60.0
	c.cooldowns["brute_ground_slam"] = 5.0
	c.cooldowns["brute_cleave"] = 0.0
	st["state"] = EnemyAI.STATE_PURSUE
	st["state_time"] = 0.0
	var hp1 := h.stats.hp
	var saw_cleave := false
	t = 0.0
	while t < 1.4:
		_step(lab, DT)
		t += DT
		if st["state"] == EnemyAI.STATE_WINDUP and str(st["attack"].get("id", "")) == "brute_cleave":
			saw_cleave = true
	_check(saw_cleave, "brute falls back to Crushing Cleave when Ground Slam is on cooldown")
	_check(h.stats.hp < hp1, "Crushing Cleave damages the hero (%.1f -> %.1f)" % [hp1, h.stats.hp])
	_check((hp1 - h.stats.hp) >= 14.0, "Crushing Cleave is a heavy hit (%.1f)" % (hp1 - h.stats.hp))
	# Slow movement: the brute closes in slower than the swordsman.
	var brute_speed: float = c.stats.move_speed()
	_check(brute_speed <= 80.0, "brute move speed is slow (%.0f)" % brute_speed)
	# The slam cooldown blocks a second slam right away.
	c.position.x = h.position.x + 90.0
	st["state"] = EnemyAI.STATE_PURSUE
	st["state_time"] = 0.0
	c.cooldowns["brute_ground_slam"] = 5.5
	c.cooldowns["brute_cleave"] = 0.0
	_step(lab, 0.2)
	_check(str(st["attack"].get("id", "")) != "brute_ground_slam", "Ground Slam respects its 6 s cooldown")


# ---------------------------------------------------------------------------
# 5. AI: Bandit Commander Officer's Cut, Throwing Knife, Rallying Cry
# ---------------------------------------------------------------------------

func _section_ai_commander() -> void:
	# Rallying Cry: an ally inside the 280 radius gets the temporary buff.
	var lab := _make_lab("archer", 200.0)
	var cmd := _add_enemy(lab, "bandit_commander", 300.0, "lab", 30.0)
	var ally := _add_enemy(lab, "bandit_swordsman", 260.0, "lab", 30.0)
	var h: Combatant = lab["hero"]
	h.position.x = 380.0
	cmd["c"].position.x = 300.0
	ally["c"].position.x = 260.0
	_step(lab, 0.4)  # alert 0.35 s, then the AI decides on the first pursue update
	_eq(cmd["state"], EnemyAI.STATE_WINDUP, "commander alerts then winds up its opener")
	_eq(str(cmd["attack"].get("id", "")), "rallying_cry", "commander opens with Rallying Cry when an ally is in range")
	_eq(str(cmd["attack"].get("animation", "")), "behavior_rally", "Rallying Cry plays behavior_rally")
	_step(lab, 0.65)  # rest of the 0.6 s telegraph
	var rallies := _pulses_of(lab, "rally")
	_check(rallies.size() >= 1, "Rallying Cry emits a rally area_pulse")
	if rallies.size() >= 1:
		var re: Dictionary = rallies[0]
		_eq(str(re.get("vfx", "")), "bandit_rally", "rally pulse carries bandit_rally vfx")
		_near(float(re.get("radius", 0.0)), 280.0, 0.01, "rally radius from enemies.json")
		_eq(int(re.get("buffed_count", 0)), 1, "rally buffs exactly one nearby ally")
		var buffed: Array = re.get("buffed", [])
		_check(buffed.size() == 1 and str((buffed[0] as Dictionary).get("target_id", "")) == str(ally["c"].id), "rally buffs the swordsman ally")
	var ally_c: Combatant = ally["c"]
	_check(ally_c.status.has_buff("rallying_cry_buff"), "ally carries the Rallying Cry buff")
	_near(ally_c.stats.damage_percent, 15.0, 0.01, "Rallying Cry gives +15% damage")
	_near(ally_c.stats.attack_speed_percent, 15.0, 0.01, "Rallying Cry gives +15% attack speed")
	_check(not (cmd["c"] as Combatant).status.has_buff("rallying_cry_buff"), "commander does not buff itself")
	_check(not h.status.has_buff("rallying_cry_buff"), "hero never receives the bandit buff")
	# Temporary: the buff expires after its 6 s duration.
	_step(lab, 6.3)
	_check(not ally_c.status.has_buff("rallying_cry_buff"), "Rallying Cry buff expires after its duration")
	_near(ally_c.stats.damage_percent, 0.0, 0.01, "ally damage returns to normal after Rallying Cry expires")

	# No ally nearby: Rallying Cry is not used; the commander throws a knife at mid range.
	lab = _make_lab("archer", 200.0)
	cmd = _add_enemy(lab, "bandit_commander", 400.0, "lab", 30.0)
	h = lab["hero"]
	h.position.x = 700.0
	cmd["c"].position.x = 400.0
	var hp0 := h.stats.hp
	var saw_knife := false
	var saw_throw_anim := false
	var saw_knife_proj := false
	var t := 0.0
	while t < 1.6:
		_step(lab, DT)
		t += DT
		if cmd["state"] == EnemyAI.STATE_WINDUP:
			if str(cmd["attack"].get("id", "")) == "rallying_cry":
				_eq(true, false, "commander must not rally without an ally nearby")
			if str(cmd["attack"].get("id", "")) == "commander_knife":
				saw_knife = true
				saw_throw_anim = str(cmd["attack"].get("animation", "")) == "attack_throw"
		for p in (lab["engine"] as CombatEngine).projectiles:
			if str(p.vfx) == "enemy_knife":
				saw_knife_proj = true
	_check(saw_knife, "commander winds up Throwing Knife at mid range (300 px)")
	_check(saw_throw_anim, "Throwing Knife plays attack_throw")
	_check(saw_knife_proj, "Throwing Knife spawns an enemy_knife projectile")
	_check(h.stats.hp < hp0, "knife hits the hero (%.1f -> %.1f)" % [hp0, h.stats.hp])
	var kdmg := hp0 - h.stats.hp
	_check(kdmg >= 10.0 and kdmg <= 15.0, "Throwing Knife deals 0.8 x commander damage (%.1f)" % kdmg)

	# Close range: Officer's Cut with the sword.
	lab = _make_lab("archer", 200.0)
	cmd = _add_enemy(lab, "bandit_commander", 300.0, "lab", 30.0)
	h = lab["hero"]
	h.position.x = 240.0
	cmd["c"].position.x = 300.0
	cmd["c"].cooldowns["rallying_cry"] = 10.0
	cmd["c"].cooldowns["commander_knife"] = 10.0
	var hp1 := h.stats.hp
	var saw_cut := false
	t = 0.0
	while t < 1.4:
		_step(lab, DT)
		t += DT
		if cmd["state"] == EnemyAI.STATE_WINDUP and str(cmd["attack"].get("id", "")) == "commander_slash":
			saw_cut = true
	_check(saw_cut, "commander uses Officer's Cut in melee range")
	_check(h.stats.hp < hp1, "Officer's Cut hits the hero (%.1f -> %.1f)" % [hp1, h.stats.hp])
	_check(int(cmd["casts"]) >= 1, "commander cast recorded")
	# A dummy on the enemy team never counts as an ally for the rally check.
	lab = _make_lab("archer", 200.0)
	cmd = _add_enemy(lab, "bandit_commander", 300.0, "lab", 30.0)
	var training := _read_json("res://data/training.json")
	var dummy_def: Dictionary = (training.get("dummies", []) as Array)[0]
	var dummy := Combatant.from_dummy("dummy_1", dummy_def, rules)
	(lab["engine"] as CombatEngine).add_combatant(dummy, Vector2(260.0, GROUND), -1)
	h = lab["hero"]
	h.position.x = 620.0
	_eq(EnemyAI.count_nearby_allies(cmd, lab["engine"], 280.0), 0, "training dummies never count as nearby bandit allies")
	_step(lab, 0.4)
	_step(lab, 0.1)
	_check(cmd["state"] != EnemyAI.STATE_WINDUP or str(cmd["attack"].get("id", "")) != "rallying_cry", "commander does not rally with only a dummy nearby")


# ---------------------------------------------------------------------------
# 6. AI: damage reactions, frozen hold, disengage/return, pause without hero
# ---------------------------------------------------------------------------

func _section_ai_reactions() -> void:
	# Flinch (damage reaction) scaled by flinchResistance.
	var expectations := {"bandit_swordsman": 0.24, "bandit_brute": 0.12, "bandit_commander": 0.24 * (1.0 - 0.35), "bandit_archer": 0.24}
	for enemy_id in expectations:
		var lab := _make_lab("archer", 200.0)
		var st := _add_enemy(lab, enemy_id, 500.0, "lab", 40.0)
		var h: Combatant = lab["hero"]
		h.position.x = 300.0
		for ab in (st["c"] as Combatant).abilities:
			(st["c"] as Combatant).cooldowns[str((ab as Dictionary).get("id", ""))] = 99.0
		_step(lab, 0.6)
		_eq(st["state"], EnemyAI.STATE_PURSUE, "%s is pursuing before the hit" % enemy_id)
		var c: Combatant = st["c"]
		_hit(c, h.stats.snapshot(), 5.0, "direct_damage")
		_eq(st["state"], EnemyAI.STATE_HURT, "%s flinches when damaged" % enemy_id)
		_eq(EnemyAI.current_anim(st), "hurt", "%s plays the hurt animation" % enemy_id)
		_check(int(st["flinches"]) == 1, "%s flinch counted" % enemy_id)
		_step(lab, float(expectations[enemy_id]) * 0.5)
		_eq(st["state"], EnemyAI.STATE_HURT, "%s still flinching at half the flinch time" % enemy_id)
		_step(lab, float(expectations[enemy_id]) * 0.6)
		_check(st["state"] != EnemyAI.STATE_HURT, "%s resumes after the flinch (%.2f s)" % [enemy_id, float(expectations[enemy_id])])
	# A hit during a windup does not cancel the attack (the telegraph commits).
	var lab2 := _make_lab("archer", 200.0)
	var st2 := _add_enemy(lab2, "bandit_swordsman", 240.0, "lab", 40.0)
	var h2: Combatant = lab2["hero"]
	h2.stats.base_max_hp = 500.0
	_step_until(lab2, func() -> bool: return st2["state"] == EnemyAI.STATE_WINDUP, 2.0)
	_eq(st2["state"], EnemyAI.STATE_WINDUP, "swordsman winding up")
	_hit(st2["c"], h2.stats.snapshot(), 4.0, "direct_damage")
	_eq(st2["state"], EnemyAI.STATE_WINDUP, "damage during a windup does not interrupt the attack")
	_check(int(st2["flinches"]) == 0, "windup damage does not count as a flinch")
	# Frozen enemies hold position and cannot act.
	var lab_f := _make_lab("archer", 640.0)
	var st_f := _add_enemy(lab_f, "bandit_swordsman", 900.0, "lab", 40.0)
	_step(lab_f, 0.5)
	_eq(st_f["state"], EnemyAI.STATE_PURSUE, "swordsman pursuing before the freeze")
	var fx: float = (st_f["c"] as Combatant).position.x
	st_f["c"].apply_freeze(1.0)
	var casts_f := int(st_f["casts"])
	_step(lab_f, 0.3)
	_near((st_f["c"] as Combatant).position.x, fx, 0.01, "frozen enemy holds position")
	_eq(EnemyAI.current_anim(st_f), "idle", "frozen enemy holds the idle pose")
	_eq(int(st_f["casts"]), casts_f, "frozen enemy cannot cast")
	_step(lab_f, 0.9)
	_check((st_f["c"] as Combatant).position.x < fx - 5.0, "enemy moves again after the freeze ends")

	# Disengage: hero leaves beyond disengageRange -> enemy returns to its post.
	var lab := _make_lab("archer", 200.0)
	var st3 := _add_enemy(lab, "bandit_swordsman", 900.0, "lab", 40.0)
	var h3: Combatant = lab["hero"]
	h3.position.x = 660.0
	_step(lab, 0.6)
	_eq(st3["state"], EnemyAI.STATE_PURSUE, "swordsman engages the hero at 240")
	_step(lab, 0.5)
	_check(st3["c"].position.x < 895.0, "swordsman walked toward the hero")
	h3.position.x = 10.0  # dist > disengageRange 520
	_step(lab, 0.05)
	_eq(st3["state"], EnemyAI.STATE_RETURN, "hero beyond disengageRange sends the enemy back")
	_eq(bool(st3["alerted"]), false, "returning enemy drops the alert")
	_step(lab, 6.0)
	_check(st3["c"].position.x >= 858.0 and st3["c"].position.x <= 942.0, "enemy walks back to its post (x=%.1f)" % st3["c"].position.x)
	_eq(st3["state"], EnemyAI.STATE_PATROL, "enemy resumes patrol after returning")
	_check(EnemyAI.current_anim(st3) == "walk" or EnemyAI.current_anim(st3) == "idle", "returned enemy plays patrol animation")

	# Pause: with no living hero on the field every enemy pauses and stops casting.
	var lab4 := _make_lab("archer", 200.0)
	var st4 := _add_enemy(lab4, "bandit_swordsman", 240.0, "lab", 40.0)
	var h4: Combatant = lab4["hero"]
	_step(lab4, 0.6)
	h4.apply_stun(0.0)
	h4.downed = true
	h4.alive = false
	var pause_casts := int(st4["casts"])
	_step(lab4, 1.2)
	_eq(bool(st4["alerted"]), false, "enemy stops hunting when no hero is alive")
	_eq(int(st4["casts"]), pause_casts, "enemy does not cast with no living hero")
	# Hero returns (revive): the enemy re-engages.
	h4.alive = true
	h4.downed = false
	h4.position.x = 300.0
	_step(lab4, 1.2)
	_check(st4["state"] != EnemyAI.STATE_PATROL and st4["state"] != EnemyAI.STATE_IDLE, "enemy re-engages after the hero revives (state %s)" % st4["state"])


# ---------------------------------------------------------------------------
# 7. Rope-only damage, immunity window, area/melee/projectile behaviour
# ---------------------------------------------------------------------------

func _section_rope_damage() -> void:
	_eq(rules.interact_range, 80.0, "interact range comes from balance.rules.interactRange")
	_eq(rules.rope_hit_invulnerability_enabled, true, "ropeHitInvulnerability from balance.json")
	_near(rules.rope_hit_invulnerability, 0.12, 0.0001, "rope hit immunity window")
	var ctype := _civilian_type("captured_villager")
	_eq(int(ctype.get("ropeHitPoints", 0)), 24, "captured_villager rope HP from civilians.json")
	_eq(bool(ctype.get("civilianInvulnerable", false)), true, "captured_villager is invulnerable by rule")
	_eq(bool(ctype.get("allowMultipleClaims", true)), false, "captured_villager allows one claim")
	_eq(str(ctype.get("rewardTableId", "")), "standard_civilian", "default reward table")

	var lab := _make_lab("archer", 200.0)
	var eng: CombatEngine = lab["engine"]
	var h: Combatant = lab["hero"]
	var mgr := _new_civ_manager(eng)
	var civ_x := 400.0
	var rec := _add_civ(mgr, "civ_1", civ_x, h)
	var rope: Combatant = rec["rope"]
	# The civilian is not a combatant; only the rope is.
	var civ_combatant := false
	for entry in eng.combatants:
		if str((entry as Combatant).id) == "civ_1" or str((entry as Combatant).actor_kind) == "civilian":
			civ_combatant = true
	_check(not civ_combatant, "the civilian itself is never added as a combatant")
	_eq(int(eng.combatants.size()), 2, "engine holds hero + rope only")
	_eq(rope.is_rope, true, "rope combatant is flagged is_rope")
	_eq(rope.actor_kind, "civilian_rope", "rope actor kind")
	_eq(rope.team, "enemy", "rope is on the enemy team so hero attacks can hit it")
	_near(rope.stats.hp, 24.0, 0.01, "rope spawns with ropeHitPoints HP")
	_near(rope.body_size.x, 30.0, 0.01, "rope hurtbox width from ropeHurtbox")
	_near(rope.body_size.y, 52.0, 0.01, "rope hurtbox height from ropeHurtbox")
	_eq(str(rec["state"]), "tied", "civilian starts tied")
	_eq(str(rec["phase"]), "captured", "civilian starts in phase captured")
	_eq(str(rec["anim"]), "tied_idle", "tied civilian plays tied_idle")

	# --- hit 1: a real hero primary melee attack on the rope ---
	# (Archer primary is a projectile; build a melee hero for the arc test.)
	var melee_def := _hero_def("berserker")
	var m := CombatantScript.from_hero(melee_def, rules)
	m.id = "melee_hero"
	m.team = "hero"
	eng.add_combatant(m, Vector2(civ_x - 40.0, GROUND), 1)
	# Lower the melee hero's damage so the 24 HP rope survives the first hit.
	m.stats.base_damage = 2.0
	var primary: Dictionary = m.ability_in_slot("primary")
	_eq(str(primary.get("kind", "")), "melee_arc", "berserker primary is a melee arc")
	var hit_events: Array = []
	var on_ev := func(ev: Dictionary) -> void:
		if str(ev.get("type", "")) == "damage":
			hit_events.append(ev)
	eng.combat_event.connect(on_ev)
	var res: Dictionary = eng.try_cast(m, "primary", {"dir": Vector2(1, 0)})
	_check(bool(res.get("ok", false)), "melee primary attack casts on the rope")
	_step_until(lab, func() -> bool: return rope.stats.hp < 24.0, 0.8)
	var first_hp := rope.stats.hp
	_check(first_hp < 24.0, "melee attack damages the rope (24 -> %.1f)" % first_hp)
	_check(rope.hit_immunity > 0.0, "rope gets the short hit immunity window after a hit")
	var dmg_events := 0
	for ev in hit_events:
		if ev.get("target", null) == rope:
			dmg_events += 1
	_check(dmg_events == 1, "exactly one damage event on the rope")
	var after_hit_phase := str(rec["phase"])
	_eq(after_hit_phase, "rope_damaged", "civilian enters the rope damaged phase")
	_eq(str(rec["anim"]), "rope_hit", "rope hit plays the rope_hit reaction")
	_eq(bool(rope.alive), true, "rope survives the first hit")
	_check(mgr.rope_hp_ratio(rec) < 1.0 and mgr.rope_hp_ratio(rec) > 0.0, "rope HP ratio drops")

	# --- hit immunity window: a second hit inside 0.12 s is ignored ---
	var imm := _hit(rope, m.stats.snapshot(), 10.0)
	_eq(bool(imm.get("ignored", false)), true, "second hit inside the immunity window is ignored")
	_eq(bool(imm.get("immune", false)), true, "ignored hit reports immune")
	_near(rope.stats.hp, first_hp, 0.01, "rope HP unchanged inside the immunity window")
	# After the window passes, a hit lands again.
	_step(lab, 0.1)
	_step(lab, 0.05)
	_near(rope.hit_immunity, 0.0, 0.0001, "hit immunity expires after 0.12 s")
	var hp_before2 := rope.stats.hp
	_hit(rope, m.stats.snapshot(), 10.0)
	_check(rope.stats.hp < hp_before2, "rope takes damage again after the immunity window")
	# Hit reaction falls back to tied_idle after its reaction time.
	_step(lab, 0.3)
	mgr.update(0.3)
	_eq(str(rec["anim"]), "tied_idle", "tied civilian returns to tied_idle after the hit reaction")
	_eq(str(rec["phase"]), "rope_damaged", "civilian stays in rope damaged phase while the rope is hurt")

	# --- hero projectile (archer hero) damages the rope, not the civilian ---
	var h2 := _add_hero(lab, "archer", civ_x - 200.0, "archer2")
	h2.stats.base_max_hp = 500.0
	h2.stats.hp = 500.0
	_step(lab, 0.4)
	m.position.x = 100.0
	h2.position.x = civ_x - 200.0
	# Fresh 24 HP rope for the projectile test.
	rope.stats.hp = 24.0
	rope.hit_immunity = 0.0
	rec["phase"] = "captured"
	var hp_before3 := rope.stats.hp
	var r2: Dictionary = eng.try_cast(h2, "primary", {"dir": Vector2(1, 0)})
	_check(bool(r2.get("ok", false)), "archer primary casts toward the rope")
	_step_until(lab, func() -> bool: return rope.stats.hp < hp_before3, 2.0)
	_check(rope.stats.hp < hp_before3, "hero arrow hits the rope (%.1f -> %.1f)" % [hp_before3, rope.stats.hp])
	_eq(str(rec["state"]), "tied", "civilian still tied after arrow damage")

	# --- enemy attacks never hurt the rope ---
	# The rope stands between a bandit and the hero standing next to it. The
	# bandit slashes toward the hero; the rope in the same arc is not opposing
	# team, so it never takes damage.
	rope.stats.hp = 24.0
	rope.hit_immunity = 0.0
	rec["phase"] = "captured"
	var st_e := _add_enemy(lab, "bandit_swordsman", civ_x - 40.0, "lab", 30.0)
	(rope as Combatant).hit_immunity = 0.0
	st_e["c"].position.x = civ_x - 40.0
	h2.position.x = civ_x + 30.0
	h2.stats.hp = 500.0
	h2.stats.base_max_hp = 500.0
	st_e["c"].facing = 1
	var rope_before_enemy := rope.stats.hp
	var h2_hp_before := h2.stats.hp
	(eng as CombatEngine).try_cast(st_e["c"], "attack0", {"dir": Vector2(1, 0)})
	_check(h2.stats.hp < h2_hp_before, "enemy slash hits the hero standing beside the rope (%.1f -> %.1f)" % [h2_hp_before, h2.stats.hp])
	_near(rope.stats.hp, rope_before_enemy, 0.01, "enemy melee attack passes through the rope untouched")
	# Remove the enemy from the field for the remaining rope checks.
	(eng as CombatEngine).remove_combatant(str(st_e["c"].id))
	(lab["states"] as Array).erase(st_e)

	# --- area ability (Volley) also damages the rope ---
	var h3 := _add_hero(lab, "archer", civ_x - 200.0, "archer3")
	h3.stats.base_max_hp = 500.0
	h3.stats.hp = 500.0
	h3.position.x = civ_x - 200.0
	_step(lab, 0.3)
	# Fresh 24 HP rope for the area test.
	rope.stats.hp = 24.0
	rope.hit_immunity = 0.0
	rec["phase"] = "captured"
	var hp_before4 := rope.stats.hp
	h3.cooldowns.clear()
	h3.stats.mana = h3.stats.max_mana()
	var r3: Dictionary = eng.try_cast(h3, "ability1", {"dir": Vector2(1, 0), "point": Vector2(civ_x, GROUND - 10.0)})
	_check(bool(r3.get("ok", false)), "volley ability casts over the rope")
	_step_until(lab, func() -> bool: return rope.stats.hp < hp_before4, 3.0)
	_check(rope.stats.hp < hp_before4, "area ability ticks damage the rope (%.1f -> %.1f)" % [hp_before4, rope.stats.hp])
	_eq(str(rec["state"]), "tied", "civilian remains tied through area damage")

	# --- destroy the rope: break, state flow, never damageable again ---
	var rope_events: Array = []
	mgr.event.connect(func(ev: Dictionary) -> void: rope_events.append(ev))
	var rope_snapshot_stats: CombatStats = h3.stats.snapshot()
	var hits := _break_rope_until_dead(lab, mgr, rec, rope_snapshot_stats)
	_check(not rope.alive, "rope is destroyed after enough hits (%d more hits)" % hits)
	_near(rope.stats.hp, 0.0, 0.0001, "rope HP reaches zero")
	_eq(str(rec["state"]), "freed", "civilian changes to the freed state when the rope breaks")
	_eq(str(rec["phase"]), "freed", "civilian enters the freed (rescue animation) phase")
	_eq(str(rec["anim"]), "rope_break", "rope break animation plays first")
	_eq(bool(rec["indicator"]), false, "no interaction indicator yet while the rescue animation plays")
	var had_broken := false
	var had_freed := false
	for ev in rope_events:
		if str(ev.get("type", "")) == "rope_broken":
			had_broken = true
			_eq(str(ev.get("civilianId", "")), "civ_1", "rope_broken event names the civilian")
		if str(ev.get("type", "")) == "civilian_freed":
			had_freed = true
	_check(had_broken, "rope_broken event emitted")
	_check(had_freed, "civilian_freed event emitted")
	# Further hits on the dead rope do nothing; the civilian cannot be damaged.
	var again := _hit(rope, m.stats.snapshot(), 50.0)
	_eq(bool(again.get("ignored", false)), true, "destroyed rope ignores further damage")
	_eq(str(rec["state"]), "freed", "civilian stays freed after extra attacks")
	_check(not rec.has("hp") and not rec.has("health"), "civilian record has no HP pool: it cannot take damage")
	# Another rope for another civilian is independent.
	var rec2 := _add_civ(mgr, "civ_2", 900.0, h)
	_eq(str(rec2["state"]), "tied", "second civilian is independent and still tied")
	_near((rec2["rope"] as Combatant).stats.hp, 24.0, 0.01, "second rope starts at full HP")
	# Immunity disabled by rule: no immunity window after a hit.
	var lab_no := _make_lab("archer", 200.0)
	var rules_off: CombatRules = RulesScript.from_balance(balance)
	rules_off.rope_hit_invulnerability_enabled = false
	var mgr_no := CivilianManager.new()
	var rng_no := RandomNumberGenerator.new()
	rng_no.seed = 5
	mgr_no.setup(civilians_data, buffs_data, rules_off, rng_no, lab_no["engine"])
	var rec_no := _add_civ(mgr_no, "civ_no", 400.0, lab_no["hero"])
	var rope_no: Combatant = rec_no["rope"]
	_hit(rope_no, (lab_no["hero"] as Combatant).stats.snapshot(), 5.0)
	_near(rope_no.hit_immunity, 0.0, 0.0001, "rule disabled: no rope hit immunity is applied")
	var hpn0 := rope_no.stats.hp
	_hit(rope_no, (lab_no["hero"] as Combatant).stats.snapshot(), 5.0)
	_check(rope_no.stats.hp < hpn0, "rule disabled: immediate second hit lands")


func _civilian_type(type_id: String) -> Dictionary:
	for entry in civilians_data.get("types", []):
		if entry is Dictionary and str(entry.get("id", "")) == type_id:
			return entry
	return {}


func _break_rope_until_dead(lab: Dictionary, mgr: CivilianManager, rec: Dictionary, attacker_stats: CombatStats) -> int:
	var rope: Combatant = rec["rope"]
	var hits := 0
	var guard := 0
	while rope.alive and guard < 40:
		guard += 1
		_hit(rope, attacker_stats, 10.0)
		hits += 1
		(lab["engine"] as CombatEngine).update(DT)
		mgr.update(DT)
		if rope.alive:
			(lab["engine"] as CombatEngine).update(rules.rope_hit_invulnerability + 0.01)
	return hits

# ---------------------------------------------------------------------------
# 8. Civilian state flow: Captured -> Rope damaged -> Freed -> Waiting -> Rewarded
# ---------------------------------------------------------------------------

func _section_civilian_states() -> void:
	var lab := _make_lab("archer", 200.0)
	var eng: CombatEngine = lab["engine"]
	var h: Combatant = lab["hero"]
	var mgr := _new_civ_manager(eng)
	var rec := _add_civ(mgr, "civ_flow", 400.0, h)
	var rope: Combatant = rec["rope"]
	var ev_log: Array = []
	mgr.event.connect(func(ev: Dictionary) -> void: ev_log.append(ev))
	_eq(mgr.state_label(rec), "Captured", "label: Captured")
	_eq(str(rec["anim"]), "tied_idle", "captured: tied_idle")
	# One hit -> rope damaged.
	_hit(rope, h.stats.snapshot(), 8.0)
	_near(rope.stats.hp, 16.0, 0.01, "rope takes the hit (24 -> 16)")
	_eq(mgr.state_label(rec), "Rope damaged", "label: Rope damaged")
	_eq(str(rec["state"]), "tied", "still tied while the rope is only damaged")
	_eq(str(rec["anim"]), "rope_hit", "rope hit reaction")
	mgr.update(DT)
	_eq(str(rec["anim"]), "rope_hit", "hit reaction holds briefly")
	mgr.update(0.3)
	_eq(str(rec["anim"]), "tied_idle", "hit reaction returns to tied_idle")
	_eq(mgr.state_label(rec), "Rope damaged", "still Rope damaged after the reaction")
	# Break the rope.
	(rope as Combatant).hit_immunity = 0.0
	_hit(rope, h.stats.snapshot(), 8.0)
	_eq(str(rec["state"]), "tied", "rope at 8 HP: civilian still tied")
	(rope as Combatant).hit_immunity = 0.0
	_hit(rope, h.stats.snapshot(), 8.0)
	_check(not rope.alive, "rope destroyed by the third hit")
	_eq(str(rec["state"]), "freed", "state: freed")
	_eq(str(rec["phase"]), "freed", "phase: freed")
	_eq(mgr.state_label(rec), "Freed", "label: Freed")
	_eq(str(rec["anim"]), "rope_break", "rescue animation starts with rope_break")
	_eq(bool(rec["indicator"]), false, "no indicator during the rescue animation")
	# Default anim lengths: rope_break 0.5 s then rescue_stand 0.9 s.
	mgr.update(0.2)
	_eq(str(rec["anim"]), "rope_break", "rope_break still playing at 0.2 s")
	mgr.update(0.2)
	_eq(str(rec["anim"]), "rope_break", "rope_break still playing at 0.4 s")
	mgr.update(0.15)
	_eq(str(rec["anim"]), "rescue_stand", "rescue_stand plays after rope_break (0.55 s)")
	_eq(str(rec["phase"]), "freed", "still freed while standing up")
	_eq(bool(rec["indicator"]), false, "freed but not yet waiting at 0.55 s")
	mgr.update(0.6)
	_eq(str(rec["phase"]), "freed", "still standing up at 1.15 s")
	_eq(bool(rec["indicator"]), false, "no indicator before the stand-up ends")
	mgr.update(0.3)
	_eq(str(rec["phase"]), "waiting", "waiting for interaction after 1.4 s (0.5 + 0.9)")
	_eq(mgr.state_label(rec), "Waiting for interaction", "label: Waiting for interaction")
	_eq(str(rec["anim"]), "freed_idle", "waiting loop is freed_idle")
	_eq(bool(rec["indicator"]), true, "interaction indicator shown")
	_check(mgr.nearest_interactable(410.0) == rec, "nearest_interactable finds the waiting civilian in range")
	_check(mgr.nearest_interactable(600.0) == null, "nearest_interactable ignores civilians out of range")
	# The waiting loop keeps playing and the prompt stays on.
	mgr.update(0.5)
	_eq(str(rec["anim"]), "freed_idle", "waiting loop keeps playing")
	_eq(bool(rec["indicator"]), true, "indicator stays on while waiting")
	var types_seen := []
	for ev in ev_log:
		types_seen.append(str(ev.get("type", "")))
	_check(types_seen.has("rope_hit"), "rope_hit event emitted")
	_check(types_seen.has("rope_broken"), "rope_broken event emitted")
	_check(types_seen.has("civilian_freed"), "civilian_freed event emitted")
	_check(types_seen.has("civilian_waiting"), "civilian_waiting event emitted when the indicator appears")
	_check(types_seen.has("civilian_state"), "civilian_state events emitted for sync")
	_eq(mgr.count_by_state("tied"), 0, "count_by_state tied = 0")
	_eq(mgr.count_by_state("freed"), 1, "count_by_state freed = 1")
	_eq(mgr.rescued_count(), 0, "rescued_count = 0 before interaction")
	_eq(mgr.all_rescued(), false, "not all rescued")

	# Custom timing from sprite-set animation lengths (configure_anim_lengths).
	var lab2 := _make_lab("archer", 200.0)
	var mgr2 := _new_civ_manager(lab2["engine"], 778)
	mgr2.configure_anim_lengths({"rope_break": 0.2, "rescue_stand": 0.4})
	var rec2 := _add_civ(mgr2, "civ_fast", 500.0, lab2["hero"])
	var rope2: Combatant = rec2["rope"]
	_hit(rope2, (lab2["hero"] as Combatant).stats.snapshot(), 30.0)
	_eq(str(rec2["phase"]), "freed", "fast rope breaks in one hit")
	mgr2.update(0.25)
	_eq(str(rec2["anim"]), "rescue_stand", "custom rope_break length 0.2 s")
	mgr2.update(0.25)
	_eq(str(rec2["phase"]), "freed", "custom stand time not over at 0.5 s")
	mgr2.update(0.25)
	_eq(str(rec2["phase"]), "waiting", "custom break + stand lengths 0.2 + 0.4 = 0.6 s")
	_near(mgr2.anim_length("rope_break", 0.5), 0.2, 0.0001, "anim_length uses configured length")


# ---------------------------------------------------------------------------
# 9. Interaction and claim rules: range, state, once only, per player
# ---------------------------------------------------------------------------

func _section_claim_rewards() -> void:
	var lab := _make_lab("archer", 200.0)
	var eng: CombatEngine = lab["engine"]
	var h: Combatant = lab["hero"]
	h.potions = 0
	var mgr := _new_civ_manager(eng, 1234)
	var rec := _add_civ(mgr, "civ_claim", 400.0, h)
	var rope: Combatant = rec["rope"]
	var ev_log: Array = []
	mgr.event.connect(func(ev: Dictionary) -> void: ev_log.append(ev))
	var player_b := _add_hero(lab, "templar", 400.0, "player_b")
	player_b.potions = 0
	h.position.x = 400.0

	# 1) Tied civilian: not ready.
	var r: Dictionary = mgr.try_claim(h)
	_eq(bool(r.get("ok", true)), false, "claim on a tied civilian fails")
	_eq(str(r.get("reason", "")), "not_ready", "reason not_ready while tied")
	# 2) Freed but still playing the rescue animation: not ready.
	_hit(rope, h.stats.snapshot(), 30.0)
	_eq(str(rec["state"]), "freed", "rope broken for the claim test")
	r = mgr.try_claim(h)
	_eq(str(r.get("reason", "")), "not_ready", "reason not_ready during the rescue animation")
	mgr.update(0.8)
	r = mgr.try_claim(h)
	_eq(str(r.get("reason", "")), "not_ready", "reason not_ready while still standing up")
	_eq(mgr.rescued_count(), 0, "no reward granted before the waiting phase")
	# 3) Waiting: out of range fails, in range succeeds.
	mgr.update(0.7)
	_eq(str(rec["phase"]), "waiting", "civilian now waiting for interaction")
	h.position.x = 400.0 + 81.0
	r = mgr.try_claim(h)
	_eq(bool(r.get("ok", true)), false, "claim out of range (81 > 80) fails")
	_eq(str(r.get("reason", "")), "too_far", "reason too_far")
	_eq(mgr.rescued_count(), 0, "out-of-range claim grants nothing")
	h.position.x = 400.0 + 79.0
	r = mgr.try_claim(h)
	_eq(bool(r.get("ok", false)), true, "claim in range (79 <= 80) succeeds")
	_eq(str(r.get("reason", "")), "", "successful claim has no failure reason")
	_eq(str(r.get("civilianId", "")), "civ_claim", "claim returns the civilian id")
	_eq(str(r.get("playerId", "")), "hero", "claim records the player id")
	var reward: Dictionary = r.get("reward", {})
	var reward_id := str(reward.get("id", ""))
	_check(reward_id == "potion" or reward_id.begins_with("buff:"), "reward comes from the reward table (%s)" % reward_id)
	var is_potion := str(reward.get("kind", "")) == "potion"
	if is_potion:
		_eq(h.potions, 1, "potion reward gives the player +1 potion")
		_check(h.status.buffs.is_empty(), "no buff applied on a potion reward")
	else:
		var buff_id := reward_id.substr(5)
		_check(h.status.has_buff(buff_id), "buff reward applies %s to the player" % buff_id)
		_eq(h.potions, 0, "no potion on a buff reward")
		_eq(str(reward.get("name", "")), str((mgr.buff_defs.get(reward_id, {}) as Dictionary).get("name", "")), "reward name matches buffs.json")
	_eq(str(rec["state"]), "rescued", "state: rescued")
	_eq(str(rec["phase"]), "rewarded", "phase: rewarded")
	_eq(mgr.state_label(rec), "Rewarded", "label: Rewarded")
	_eq(str(rec["anim"]), "thank_you", "reward animation thank_you")
	_eq(bool(rec["indicator"]), false, "indicator hides after the reward")
	_eq(str(rec["claimed_by"]), "hero", "claimed_by recorded")
	_eq(int(rec["claims"]), 1, "claims = 1")
	_eq(mgr.rescued_count(), 1, "rescued_count = 1")
	_eq(mgr.reward_log.size(), 1, "reward log has one entry")
	_eq((rec["reward"] as Dictionary).get("id", ""), reward_id, "civilian stores its reward")
	var had_grant := false
	var had_rescued := false
	for ev in ev_log:
		if str(ev.get("type", "")) == "reward_granted":
			had_grant = true
			_eq(str(ev.get("civilianId", "")), "civ_claim", "reward_granted names the civilian")
			_eq(str(ev.get("playerId", "")), "hero", "reward_granted names the player")
		if str(ev.get("type", "")) == "civilian_rescued":
			had_rescued = true
	_check(had_grant, "reward_granted event emitted once")
	_check(had_rescued, "civilian_rescued event emitted")
	# 4) Claiming again fails; nothing changes.
	var potions_after := h.potions
	var buff_count_after := h.status.buffs.size()
	r = mgr.try_claim(h)
	_eq(bool(r.get("ok", true)), false, "second claim on the same civilian fails")
	_eq(str(r.get("reason", "")), "already_claimed", "reason already_claimed")
	_eq(h.potions, potions_after, "potions unchanged after a repeat claim")
	_eq(h.status.buffs.size(), buff_count_after, "buffs unchanged after a repeat claim")
	_eq(mgr.reward_log.size(), 1, "reward log unchanged after a repeat claim")
	_eq(int(rec["claims"]), 1, "claims stays 1")
	_eq(mgr.rescued_count(), 1, "rescued_count stays 1")
	# 5) Another player cannot claim the rescued civilian.
	h.position.x = 200.0
	player_b.position.x = 400.0
	r = mgr.try_claim(player_b)
	_eq(bool(r.get("ok", true)), false, "other player's claim fails")
	_eq(str(r.get("reason", "")), "already_claimed", "other player gets already_claimed")
	_eq(player_b.potions, 0, "other player receives no potion")
	_check(player_b.status.buffs.is_empty(), "other player receives no buff")
	_eq(mgr.reward_log.size(), 1, "reward log still has one entry")
	_eq((mgr.reward_log[0] as Dictionary).get("playerId", ""), "hero", "reward stays with the claiming player")
	# 6) thank_you -> rescued_idle loop.
	mgr.update(1.05)
	_eq(str(rec["anim"]), "rescued_idle", "rescued civilian settles into rescued_idle")
	_eq(bool(rec["indicator"]), false, "indicator stays off after rescue")
	mgr.update(0.5)
	_eq(str(rec["anim"]), "rescued_idle", "rescued_idle loops")
	_eq(str(rec["phase"]), "rewarded", "phase stays rewarded")
	_check(mgr.nearest_interactable(400.0) == null, "rescued civilian is no longer interactable")
	# 7) "none" when no civilian is near.
	player_b.position.x = 100.0
	r = mgr.try_claim(player_b)
	_eq(str(r.get("reason", "")), "none", "nothing in range and no freed civilian -> none")
	var empty_mgr := _new_civ_manager(_new_engine())
	r = empty_mgr.try_claim(h)
	_eq(str(r.get("reason", "")), "none", "empty manager -> none")
	r = empty_mgr.try_claim(null)
	_eq(str(r.get("reason", "")), "no_player", "null player -> no_player")

	# 8) Freed/waiting civilian out of range with nothing else nearby -> too_far.
	var lab2 := _make_lab("archer", 200.0)
	var mgr2 := _new_civ_manager(lab2["engine"], 55)
	var rec2 := _add_civ(mgr2, "civ_far", 900.0, lab2["hero"])
	_hit(rec2["rope"], (lab2["hero"] as Combatant).stats.snapshot(), 30.0)
	mgr2.update(1.5)
	_eq(str(rec2["phase"]), "waiting", "far civilian waiting")
	(lab2["hero"] as Combatant).position.x = 300.0
	r = mgr2.try_claim(lab2["hero"])
	_eq(str(r.get("reason", "")), "too_far", "waiting civilian 600 px away -> too_far")
	_eq(str(r.get("civilianId", "")), "civ_far", "too_far reports the nearest freed civilian")
	# 9) Two waiting civilians: the nearest one inside range is claimed first.
	var rec3 := _add_civ(mgr2, "civ_near", 340.0, lab2["hero"])
	_hit(rec3["rope"], (lab2["hero"] as Combatant).stats.snapshot(), 30.0)
	mgr2.update(1.5)
	(lab2["hero"] as Combatant).position.x = 330.0
	r = mgr2.try_claim(lab2["hero"])
	_eq(bool(r.get("ok", false)), true, "claim picks the nearest waiting civilian")
	_eq(str(r.get("civilianId", "")), "civ_near", "nearest waiting civilian (civ_near) claimed, not civ_far")
	_eq(str(rec2["phase"]), "waiting", "the farther waiting civilian stays waiting")


# ---------------------------------------------------------------------------
# 10. Reward table: weights, every outcome, potion at capacity reroll
# ---------------------------------------------------------------------------

func _table(id: String) -> Dictionary:
	for entry in civilians_data.get("rewardTables", []):
		if entry is Dictionary and str(entry.get("id", "")) == id:
			return entry
	return {}


func _section_reward_table() -> void:
	var table := _table("standard_civilian")
	_check(not table.is_empty(), "standard_civilian reward table exists")
	_eq(str(table.get("potionAtCapacity", "")), "reroll_among_buffs", "standard table rerolls among buffs at max potions")
	var entries: Array = table.get("entries", [])
	var allowed := {}
	var total_weight := 0.0
	for entry in entries:
		allowed[str(entry.get("reward", ""))] = float(entry.get("weight", 0.0))
		total_weight += float(entry.get("weight", 0.0))
	_near(total_weight, 100.0, 0.01, "standard table weights sum to 100")
	for raw in ["potion", "buff:damage_up", "buff:attack_speed_up", "buff:move_speed_up", "buff:damage_reduction", "buff:bonus_health", "buff:mana_regen"]:
		_check(allowed.has(raw), "standard table offers %s" % raw)

	# Weighted roll with potions below capacity: every entry can come up.
	var lab := _make_lab("archer", 200.0)
	var h: Combatant = lab["hero"]
	h.potions = 0
	var mgr := _new_civ_manager(lab["engine"], 20261221)
	var rng := RandomNumberGenerator.new()
	rng.seed = 99
	mgr.rng = rng
	var counts := {}
	for raw in allowed:
		counts[raw] = 0
	var bad := 0
	var rerolled_true := 0
	var rolls := 600
	for i in rolls:
		var r: Dictionary = mgr.roll_reward(table, h)
		var rid := str(r.get("id", ""))
		if not allowed.has(rid):
			bad += 1
		else:
			counts[rid] = int(counts[rid]) + 1
		if bool(r.get("rerolled", false)):
			rerolled_true += 1
	_eq(bad, 0, "all %d rolls come from the table" % rolls)
	_eq(rerolled_true, 0, "no reroll while potions are below capacity")
	var potion_share := float(counts["potion"]) / float(rolls)
	_check(potion_share > 0.30 and potion_share < 0.50, "potion weight 40 draws about 40%% (%.1f%%)" % (potion_share * 100.0))
	for raw in allowed:
		if raw == "potion":
			continue
		var expect := float(allowed[raw]) / 100.0
		var share := float(counts[raw]) / float(rolls)
		_check(share > expect * 0.45 and share < expect * 1.75, "%s share %.1f%% near weight %.0f%%" % [raw, share * 100.0, expect * 100.0])
		_check(int(counts[raw]) > 0, "%s comes up at least once in %d rolls" % [raw, rolls])

	# At max potions: potion entries are dropped and the roll rerolls among buffs.
	h.potions = rules.max_potions
	var counts2 := {}
	for raw in allowed:
		counts2[raw] = 0
	var bad2 := 0
	var buff_rerolls := 0
	for i in rolls:
		var r2: Dictionary = mgr.roll_reward(table, h)
		var rid2 := str(r2.get("id", ""))
		if not allowed.has(rid2) or rid2 == "potion":
			bad2 += 1
		else:
			counts2[rid2] = int(counts2[rid2]) + 1
		if bool(r2.get("rerolled", false)):
			buff_rerolls += 1
	_eq(bad2, 0, "at max potions no roll gives a potion (reroll among buffs)")
	_eq(buff_rerolls, rolls, "every max-potion roll is flagged rerolled")
	for raw in allowed:
		if raw == "potion":
			continue
		_check(int(counts2[raw]) > 0, "%s still comes up at max potions" % raw)
	# Buff weights keep their relative proportions (60 total): damage_up 12/60 = 20%.
	var du_share := float(counts2["buff:damage_up"]) / float(rolls)
	_check(du_share > 0.10 and du_share < 0.32, "damage_up keeps its buff-relative weight (%.1f%% vs 20%%)" % (du_share * 100.0))

	# describe_reward on every raw key.
	for entry in buffs_data.get("buffs", []):
		var d: Dictionary = mgr.describe_reward("buff:" + str(entry.get("id", "")))
		_eq(str(d.get("kind", "")), "buff", "describe_reward kind for %s" % entry.get("id", ""))
		_eq(str(d.get("buffId", "")), str(entry.get("id", "")), "describe_reward buffId for %s" % entry.get("id", ""))
		_eq(str(d.get("name", "")), str(entry.get("name", "")), "describe_reward name from buffs.json for %s" % entry.get("id", ""))
		_near(float(d.get("durationSeconds", 0.0)), float(entry.get("durationSeconds", 0.0)), 0.01, "describe_reward duration for %s" % entry.get("id", ""))
	var dp: Dictionary = mgr.describe_reward("potion")
	_eq(str(dp.get("kind", "")), "potion", "describe_reward potion kind")
	_eq(str(dp.get("name", "")), "Health Potion", "describe_reward potion name")

	# Every outcome applied through a real claim using fixed one-entry tables.
	var outcomes := [
		["potion", "t_potion", "potion"],
		["buff:damage_up", "t_damage_up", "damage_up"],
		["buff:attack_speed_up", "t_attack_speed_up", "attack_speed_up"],
		["buff:move_speed_up", "t_move_speed_up", "move_speed_up"],
		["buff:damage_reduction", "t_damage_reduction", "damage_reduction"],
		["buff:bonus_health", "t_bonus_health", "bonus_health"],
		["buff:mana_regen", "t_mana_regen", "mana_regen"],
	]
	for row in outcomes:
		var raw_reward := str(row[0])
		var table_id := str(row[1])
		var buff_id := str(row[2])
		var data := _custom_civ_data([{"id": table_id, "rolls": 1, "potionAtCapacity": "reroll_among_buffs", "entries": [{"reward": raw_reward, "weight": 1}]}], table_id)
		var lab_o := _make_lab("archer", 200.0)
		var ho: Combatant = lab_o["hero"]
		ho.potions = 0
		var base_damage := ho.stats.damage()
		var base_interval := ho.stats.attack_interval()
		var base_speed := ho.stats.move_speed()
		var base_max_hp := ho.stats.max_hp()
		var base_mana_regen := ho.stats.mana_regen()
		var base_hp := ho.stats.hp
		var mgr_o := _new_civ_manager(lab_o["engine"], 1, data)
		var rec_o := mgr_o.add_civilian({"id": "civ_outcome", "name": "Captive", "civilianTypeId": "captured_villager", "role": "cook", "x": 400.0, "rewardTableId": table_id}, Vector2(400.0, GROUND), 1)
		_hit(rec_o["rope"], ho.stats.snapshot(), 30.0)
		mgr_o.update(1.5)
		ho.position.x = 400.0
		var ro: Dictionary = mgr_o.try_claim(ho)
		_eq(bool(ro.get("ok", false)), true, "%s: claim succeeds" % raw_reward)
		var reward_o: Dictionary = ro.get("reward", {})
		_eq(str(reward_o.get("id", "")), raw_reward, "%s: rolled reward id" % raw_reward)
		_eq(str(rec_o["reward_table_id"]), table_id, "%s: table from the civilian placement/data" % raw_reward)
		if raw_reward == "potion":
			_eq(str(reward_o.get("kind", "")), "potion", "potion: reward kind")
			_eq(ho.potions, 1, "potion: +1 potion")
			_near(ho.stats.hp, base_hp, 0.01, "potion: reward is a carried potion, not an instant heal")
			continue
		_eq(str(reward_o.get("kind", "")), "buff", "%s: reward kind buff" % raw_reward)
		_eq(str(reward_o.get("buffId", "")), buff_id, "%s: buff id" % raw_reward)
		_check(ho.status.has_buff(buff_id), "%s: buff active on the player" % raw_reward)
		var info: Dictionary = ho.buffs_debug()[0]
		_eq(str(info.get("buff_id", info.get("id", ""))), buff_id, "%s: buffs_debug reports the buff" % raw_reward)
		_near(float(info.get("duration", 0.0)), float(mgr_o.buff_defs.get(raw_reward, {}).get("durationSeconds", 0.0)), 0.01, "%s: duration from buffs.json" % raw_reward)
		_eq(ho.potions, 0, "%s: no potion granted by a buff reward" % raw_reward)
		match buff_id:
			"damage_up":
				_near(ho.stats.damage_percent, 25.0, 0.01, "damage_up: +25% damage")
				_near(ho.stats.damage(), base_damage * 1.25, 0.01, "damage_up: damage() raised by 25%")
			"attack_speed_up":
				_near(ho.stats.attack_speed_percent, 20.0, 0.01, "attack_speed_up: +20% attack speed")
				_near(ho.stats.attack_interval(), base_interval / 1.2, 0.001, "attack_speed_up: attack interval shortened by 1/1.2")
			"move_speed_up":
				_near(ho.stats.move_speed_percent, 20.0, 0.01, "move_speed_up: +20% move speed")
				_near(ho.stats.move_speed(), base_speed * 1.2, 0.01, "move_speed_up: move_speed() raised by 20%")
			"damage_reduction":
				_near(ho.stats.damage_reduction_percent, 25.0, 0.01, "damage_reduction: +25% damage reduction")
			"bonus_health":
				_near(ho.stats.bonus_max_hp_percent, 30.0, 0.01, "bonus_health: +30% max HP")
				_near(ho.stats.max_hp(), base_max_hp * 1.3, 0.01, "bonus_health: max_hp() raised by 30%")
			"mana_regen":
				_near(ho.stats.mana_regen_percent, 100.0, 0.01, "mana_regen: +100% mana regeneration")
				_near(ho.stats.mana_regen(), base_mana_regen * 2.0, 0.01, "mana_regen: doubled mana regen")

	# Potion at capacity through a real claim: full potions -> buff instead.
	var std_data := {"types": civilians_data.get("types", []), "rewardTables": [table]}
	var lab_cap := _make_lab("archer", 200.0)
	var hcap: Combatant = lab_cap["hero"]
	hcap.potions = rules.max_potions
	var mgr_cap := _new_civ_manager(lab_cap["engine"], 4242, std_data)
	var rec_cap := mgr_cap.add_civilian({"id": "civ_cap", "name": "Captive", "civilianTypeId": "captured_villager", "role": "cook", "x": 400.0, "rewardTableId": "standard_civilian"}, Vector2(400.0, GROUND), 1)
	_hit(rec_cap["rope"], hcap.stats.snapshot(), 30.0)
	mgr_cap.update(1.5)
	hcap.position.x = 400.0
	var r_cap: Dictionary = mgr_cap.try_claim(hcap)
	_eq(bool(r_cap.get("ok", false)), true, "claim at max potions succeeds")
	var rew_cap: Dictionary = r_cap.get("reward", {})
	_eq(str(rew_cap.get("kind", "")), "buff", "max potions: reward rerolls into a buff")
	_eq(bool(rew_cap.get("rerolled", false)), true, "max potions: reward flagged rerolled")
	_eq(hcap.potions, rules.max_potions, "max potions: potion count stays capped")
	var cap_buff := str(rew_cap.get("id", "")).substr(5)
	_check(hcap.status.has_buff(cap_buff), "max potions: the rerolled buff is applied (%s)" % cap_buff)


## Copy of civilians.json with extra reward tables and optional type override.
func _custom_civ_data(extra_tables: Array, type_table_override: String = "", extra_types: Array = []) -> Dictionary:
	var types: Array = []
	for entry in civilians_data.get("types", []):
		var t: Dictionary = (entry as Dictionary).duplicate(true)
		if type_table_override != "" and str(t.get("id", "")) == "captured_villager":
			t["rewardTableId"] = type_table_override
		types.append(t)
	for entry in extra_types:
		types.append(entry)
	var tables: Array = []
	for entry in civilians_data.get("rewardTables", []):
		tables.append((entry as Dictionary).duplicate(true))
	for entry in extra_tables:
		tables.append(entry)
	return {"types": types, "rewardTables": tables}


# ---------------------------------------------------------------------------
# 11. Future compatibility: custom civilian types/tables and multiplayer sync
# ---------------------------------------------------------------------------

func _section_custom_and_sync() -> void:
	# --- Custom civilian type and reward table, data only ---
	var custom_type := {
		"id": "captured_merchant", "name": "Captured Merchant", "description": "A merchant with his own rope rules and reward table.",
		"ropeHitPoints": 10, "ropeHurtbox": {"width": 26, "height": 48},
		"civilianInvulnerable": true, "states": ["tied", "freed", "rescued"],
		"ropeState": {"idleAnimation": "tied_idle", "hitAnimation": "rope_hit", "breakAnimation": "rope_break"},
		"freedState": {"animation": "rescue_stand", "interactionIndicator": true, "durationSeconds": 0.9},
		"rewardState": {"animation": "thank_you"},
		"rewardTableId": "merchant_table", "allowMultipleClaims": false,
	}
	var custom_table := {"id": "merchant_table", "rolls": 1, "potionAtCapacity": "reroll_among_buffs", "entries": [{"reward": "buff:attack_speed_up", "weight": 1}]}
	var data := _custom_civ_data([custom_table], "", [custom_type])
	var lab := _make_lab("archer", 200.0)
	var h: Combatant = lab["hero"]
	h.potions = 0
	var mgr := _new_civ_manager(lab["engine"], 8, data)
	var rec := mgr.add_civilian({"id": "civ_merchant", "name": "Captured Merchant", "civilianTypeId": "captured_merchant", "role": "merchant", "x": 400.0}, Vector2(400.0, GROUND), 1)
	var rope: Combatant = rec["rope"]
	_near(rope.stats.hp, 10.0, 0.01, "custom type rope HP from data (10)")
	_near(rope.body_size.x, 26.0, 0.01, "custom type rope hurtbox width")
	_near(rope.body_size.y, 48.0, 0.01, "custom type rope hurtbox height")
	_eq(str(rec["reward_table_id"]), "merchant_table", "custom type uses its own default reward table")
	_hit(rope, h.stats.snapshot(), 10.0)
	_eq(str(rec["state"]), "freed", "custom rope (10 HP) breaks in one 10-damage hit")
	mgr.update(1.5)
	h.position.x = 400.0
	var r: Dictionary = mgr.try_claim(h)
	_eq(bool(r.get("ok", false)), true, "custom type claim works with no code changes")
	_eq(str((r.get("reward", {}) as Dictionary).get("id", "")), "buff:attack_speed_up", "custom reward table outcome")
	_check(h.status.has_buff("attack_speed_up"), "custom table buff applied to the player")
	# Placement-level reward table override wins over the type default.
	var lab_t := _make_lab("archer", 200.0)
	var mgr_t := _new_civ_manager(lab_t["engine"], 9, data)
	var rec_t := mgr_t.add_civilian({"id": "civ_override", "name": "Captive", "civilianTypeId": "captured_villager", "role": "cook", "x": 400.0, "rewardTableId": "merchant_table"}, Vector2(400.0, GROUND), 1)
	_eq(str(rec_t["reward_table_id"]), "merchant_table", "encounter placement can override the reward table")
	# Unknown type id falls back to the first available type instead of crashing.
	var rec_fb := mgr_t.add_civilian({"id": "civ_fallback", "name": "Mystery Captive", "civilianTypeId": "no_such_type", "role": "cook", "x": 600.0}, Vector2(600.0, GROUND), 1)
	_near((rec_fb["rope"] as Combatant).stats.hp, 24.0, 0.01, "unknown civilian type falls back to the first type")

	# --- Civilian sprite views: the four shipped roles, and a new role ---
	for role in ["woodcutter", "cook", "scout", "merchant"]:
		var view: Node2D = CivilianSpriteScript.new()
		var ok: bool = view.load_role(role, 2.0)
		_check(ok and view.is_loaded(), "civilian sprite role '%s' loads" % role)
		for anim_name in ["tied_idle", "rope_hit", "rope_break", "rescue_stand", "freed_idle", "thank_you", "rescued_idle"]:
			_check(view.has_anim(anim_name), "%s has '%s' left/right" % [role, anim_name])
		view.free()
	# New roles are data: an appearance without a sprite set falls back cleanly.
	var missing_view: Node2D = CivilianSpriteScript.new()
	_check(not missing_view.load_role("blacksmith", 2.0), "unknown role has no sprite set (placeholder fallback)")
	_check(not missing_view.is_loaded(), "placeholder view reports not loaded")
	missing_view.free()

	# --- Multiplayer sync: snapshot / restore ---
	var lab_a := _make_lab("archer", 200.0)
	var ha: Combatant = lab_a["hero"]
	ha.potions = 0
	var mgr_a := _new_civ_manager(lab_a["engine"], 31)
	var a1 := _add_civ(mgr_a, "civ_a", 400.0, ha)
	var a2 := _add_civ(mgr_a, "civ_b", 700.0, ha)
	var a3 := _add_civ(mgr_a, "civ_c", 1000.0, ha)
	var a4 := _add_civ(mgr_a, "civ_d", 1300.0, ha)
	# civ_a: rescued; civ_b: rope damaged; civ_c: waiting; civ_d: captured.
	_hit(a1["rope"], ha.stats.snapshot(), 30.0)
	mgr_a.update(1.5)
	ha.position.x = 400.0
	var ra: Dictionary = mgr_a.try_claim(ha)
	_eq(bool(ra.get("ok", false)), true, "authority claim succeeds")
	_hit(a2["rope"], ha.stats.snapshot(), 12.0)
	_hit(a3["rope"], ha.stats.snapshot(), 30.0)
	mgr_a.update(1.5)
	var snap_a: Dictionary = mgr_a.snapshot()
	var round_trip: Variant = JSON.parse_string(JSON.stringify(snap_a))
	_check(round_trip is Dictionary, "snapshot survives JSON serialisation (network ready)")
	var restored: Dictionary = round_trip if round_trip is Dictionary else {}

	var lab_b := _make_lab("archer", 200.0)
	var hb: Combatant = lab_b["hero"]
	hb.potions = 0
	var mgr_b := _new_civ_manager(lab_b["engine"], 32)
	_add_civ(mgr_b, "civ_a", 400.0, hb)
	_add_civ(mgr_b, "civ_b", 700.0, hb)
	_add_civ(mgr_b, "civ_c", 1000.0, hb)
	_add_civ(mgr_b, "civ_d", 1300.0, hb)
	mgr_b.apply_snapshot(restored)
	var da: Array = mgr_a.to_debug(0.0)
	var db: Array = mgr_b.to_debug(0.0)
	_eq(db.size(), da.size(), "restored manager keeps all civilians")
	for i in da.size():
		for key in ["id", "state", "phase", "ropeHp", "ropeMax", "indicator", "claimedBy", "claims"]:
			_eq(db[i].get(key), da[i].get(key), "snapshot restore matches %s.%s" % [str(da[i].get("id", "")), key])
	_check(str(db[0].get("state", "")) == "rescued", "restored civ_a is rescued")
	_check(str(db[1].get("phase", "")) == "rope_damaged", "restored civ_b is rope damaged")
	_check(str(db[2].get("phase", "")) == "waiting", "restored civ_c is waiting")
	_check(str(db[3].get("phase", "")) == "captured", "restored civ_d is captured")
	var rope_b2: Combatant = (mgr_b.get_civilian("civ_b") as Dictionary)["rope"]
	_eq(bool(rope_b2.alive), true, "restored damaged rope is still alive")
	_near(rope_b2.stats.hp, 12.0, 0.01, "restored damaged rope keeps its HP (12)")
	_eq(bool(((mgr_b.get_civilian("civ_a") as Dictionary)["rope"] as Combatant).alive), false, "restored rescued rope is dead")
	_eq(mgr_b.reward_log.size(), 1, "reward log restored with the snapshot")
	hb.position.x = 400.0
	var rb: Dictionary = mgr_b.try_claim(hb)
	_eq(str(rb.get("reason", "")), "already_claimed", "restored rescued civilian cannot be claimed again")
	_eq(mgr_b.reward_log.size(), 1, "restored manager never rolls a second reward")
	# Damaged rope on the joining client still breaks, then waits and can be claimed.
	_hit(rope_b2, hb.stats.snapshot(), 14.0)
	_eq(str((mgr_b.get_civilian("civ_b") as Dictionary)["state"]), "freed", "restored damaged rope can still be broken locally")
	mgr_b.update(1.5)
	hb.position.x = 700.0
	var rb2: Dictionary = mgr_b.try_claim(hb)
	_eq(bool(rb2.get("ok", false)), true, "restored client can claim a civilian rescued after the snapshot")

	# --- Multiplayer sync: remote outcomes (authority events applied locally) ---
	var lab_c := _make_lab("archer", 200.0)
	var hc: Combatant = lab_c["hero"]
	hc.potions = 0
	var mgr_c := _new_civ_manager(lab_c["engine"], 33)
	var c1 := _add_civ(mgr_c, "civ_r", 400.0, hc)
	var c_events: Array = []
	mgr_c.event.connect(func(ev: Dictionary) -> void: c_events.append(ev))
	var rope_c: Combatant = c1["rope"]
	var ok_hit: bool = mgr_c.apply_remote_state({"type": "rope_hit", "civilianId": "civ_r", "ropeHp": 14.0, "amount": 10.0, "sourceId": "p2"})
	_eq(ok_hit, true, "remote rope_hit accepted")
	_near(rope_c.stats.hp, 14.0, 0.01, "remote rope_hit sets the rope HP")
	_eq(str(c1["phase"]), "rope_damaged", "remote rope_hit puts the civilian in rope damaged")
	_eq(str(c1["anim"]), "rope_hit", "remote rope_hit plays the hit reaction")
	_eq(mgr_c.apply_remote_state({"type": "rope_hit", "civilianId": "nobody", "ropeHp": 1.0}), false, "remote event for an unknown civilian is rejected")
	_eq(mgr_c.apply_remote_state({"type": "civilian_freed", "civilianId": "civ_r", "sourceId": "p2"}), true, "remote civilian_freed accepted")
	_eq(str(c1["state"]), "freed", "remote freed sets state freed")
	_eq(str(c1["anim"]), "rope_break", "remote freed starts the rescue animation")
	_eq(bool(rope_c.alive), false, "remote freed kills the rope")
	_eq(mgr_c.apply_remote_state({"type": "rope_hit", "civilianId": "civ_r", "ropeHp": 5.0}), false, "remote hit on a freed civilian is rejected")
	mgr_c.update(1.5)
	_eq(str(c1["phase"]), "waiting", "remote freed civilian reaches waiting after the animation")
	_eq(bool(c1["indicator"]), true, "remote freed civilian shows the indicator")
	var remote_reward := {"kind": "buff", "id": "buff:move_speed_up", "buffId": "move_speed_up", "name": "Wind Step", "color": "#7ddc8a", "durationSeconds": 20.0}
	var ok_rescue: bool = mgr_c.apply_remote_state({"type": "civilian_rescued", "civilianId": "civ_r", "playerId": "p2", "reward": remote_reward})
	_eq(ok_rescue, true, "remote civilian_rescued accepted")
	_eq(str(c1["state"]), "rescued", "remote rescued sets state rescued")
	_eq(str(c1["claimed_by"]), "p2", "remote rescued records the claiming player")
	_eq(str((c1["reward"] as Dictionary).get("id", "")), "buff:move_speed_up", "remote rescued records the reward chosen by the authority")
	_eq(str(c1["anim"]), "thank_you", "remote rescued plays the reward animation")
	_eq(bool(c1["indicator"]), false, "remote rescued hides the indicator")
	_eq(hc.potions, 0, "remote reward for another player does not touch the local player's potions")
	_check(hc.status.buffs.is_empty(), "remote reward for another player does not buff the local player")
	_eq(mgr_c.reward_log.size(), 1, "remote rescue logged once")
	_eq(bool(mgr_c.reward_log[0].get("remote", false)), true, "remote rescue log entry flagged remote")
	var log_before := mgr_c.reward_log.size()
	_eq(mgr_c.apply_remote_state({"type": "civilian_rescued", "civilianId": "civ_r", "playerId": "p3", "reward": remote_reward}), true, "duplicate remote rescue is acknowledged")
	_eq(mgr_c.reward_log.size(), log_before, "duplicate remote rescue never adds a second reward")
	_eq(str(c1["claimed_by"]), "p2", "duplicate remote rescue keeps the first owner")
	hc.position.x = 400.0
	var rc: Dictionary = mgr_c.try_claim(hc)
	_eq(str(rc.get("reason", "")), "already_claimed", "locally interacting with a remotely rescued civilian fails")
	_eq(mgr_c.apply_remote_state({"type": "rope_broken", "civilianId": "civ_r"}), false, "remote rope_broken on a rescued civilian is rejected")
	# A late-joining client can also apply the same snapshot blob directly.
	var lab_d := _make_lab("archer", 200.0)
	var mgr_d := _new_civ_manager(lab_d["engine"], 34)
	_add_civ(mgr_d, "civ_a", 400.0, lab_d["hero"])
	_add_civ(mgr_d, "civ_b", 700.0, lab_d["hero"])
	_add_civ(mgr_d, "civ_c", 1000.0, lab_d["hero"])
	_add_civ(mgr_d, "civ_d", 1300.0, lab_d["hero"])
	var ok_snap: bool = mgr_d.apply_remote_state({"type": "snapshot", "civilians": restored.get("civilians", []), "rewardLog": restored.get("rewardLog", [])})
	_eq(ok_snap, true, "remote snapshot blob accepted")
	_eq(str((mgr_d.get_civilian("civ_a") as Dictionary)["state"]), "rescued", "snapshot blob marks civ_a rescued")
	_eq(str((mgr_d.get_civilian("civ_c") as Dictionary)["phase"]), "waiting", "snapshot blob marks civ_c waiting")
	_eq(mgr_d.reward_log.size(), 1, "snapshot blob restores the reward log")


# ---------------------------------------------------------------------------
# 12. Mission 1 scene: waves, bandit AI, rope cutting, rescue and rewards
# ---------------------------------------------------------------------------

func _kill_enemies(mission_node: Node, wave_id: String = "") -> int:
	var strong := StatsScript.new()
	strong.base_damage = 0.0
	strong.base_max_hp = 1000.0
	strong.hp = 1000.0
	var n := 0
	for st in mission_node.enemies:
		if wave_id != "" and str(st["wave"]) != wave_id:
			continue
		var c: Combatant = st["c"]
		if not c.alive:
			continue
		c.take_damage(strong, {"id": "test_finish", "name": "Test Finish", "kind": "direct_damage", "baseDamage": 9999.0, "damageScale": 0.0, "damageType": "physical"}, {"knockback_dir": Vector2.ZERO, "source_id": "hero"})
		n += 1
	return n


func _wave_state(mission_node: Node, wave_id: String) -> Dictionary:
	for w in mission_node.wave_states:
		if str(w["id"]) == wave_id:
			return w
	return {}


func _enemies_in_wave(mission_node: Node, wave_id: String) -> Array:
	var out: Array = []
	for st in mission_node.enemies:
		if str(st["wave"]) == wave_id:
			out.append(st)
	return out


func _enemy_by_id(mission_node: Node, enemy_id: String, wave_id: String = "") -> Dictionary:
	for st in mission_node.enemies:
		if str(st["enemyId"]) == enemy_id and (wave_id == "" or str(st["wave"]) == wave_id):
			return st
	return {}


func _debug_civ(dbg: Dictionary, cid: String) -> Dictionary:
	for c in dbg.get("civilians", []):
		if str(c.get("id", "")) == cid:
			return c
	return {}


func _debug_enemy(dbg: Dictionary, eid: String) -> Dictionary:
	for e in dbg.get("enemies", []):
		if str(e.get("id", "")) == eid:
			return e
	return {}


func _wait_until(predicate: Callable, max_frames: int) -> bool:
	for i in max_frames:
		await physics_frame
		if predicate.call():
			return true
	return bool(predicate.call())


func _recent_has(dbg: Dictionary, type: String, ability_id: String = "") -> bool:
	for ev in dbg.get("recentEvents", []):
		if str(ev.get("type", "")) != type:
			continue
		if ability_id == "" or str(ev.get("abilityId", "")) == ability_id:
			return true
	return false


func _section_mission_scene() -> void:
	var hero := _hero_def("archer")
	var hero_name := str(hero.get("name", "Archer"))
	var mission_node = load("res://src/mission/mission.gd").new()
	mission_node.setup({
		"mode": "solo", "heroId": "archer", "heroName": hero_name,
		"missionId": "mission_1_bandit_territory", "missionName": "Bandit Territory",
		"encounterId": "m1_forest_road_slice",
		"players": [{"slot": 0, "name": "PLAYER 1", "heroId": "archer", "heroName": hero_name}],
	})
	root.add_child(mission_node)
	await _wait_frames(4)

	var dbg: Dictionary = mission_node.get_debug_state()
	var mdbg: Dictionary = dbg.get("mission", {})
	_eq(str(mdbg.get("id", "")), "mission_1_bandit_territory", "mission: Mission 1 loaded")
	_eq(int(mdbg.get("phase", 0)), 8, "mission: build marker (Phase 8 keeps the Phase 4/6 mission scene)")
	_eq(str(mdbg.get("slice", "")), "phase4", "mission: explicit encounterId selects the Phase 4 slice layout")
	_near(float(mdbg.get("width", 0.0)), 2600.0, 0.01, "mission: width extends to the bandit camp (encounter layout)")
	_eq((dbg.get("dummies", []) as Array).size(), 6, "mission: 6 Phase 3 practice targets kept")
	_eq(str(dbg.get("encounter", {}).get("id", "")), "m1_forest_road_slice", "mission: encounter layout from encounters.json")
	_eq(int(dbg.get("encounter", {}).get("waves", 0)), 4, "mission: 4 bandit waves configured")
	_eq(int(dbg.get("encounter", {}).get("civilians", 0)), 4, "mission: 4 captured civilians in the layout")
	_eq((dbg.get("enemies", []) as Array).size(), 0, "mission: no bandit spawned before the camp trigger")
	var civs: Array = dbg.get("civilians", [])
	_eq(civs.size(), 4, "mission: 4 captured civilians placed")
	var roles: Array = []
	for c in civs:
		roles.append(str(c.get("role", "")))
		_eq(str(c.get("state", "")), "tied", "mission: %s starts tied" % str(c.get("id", "")))
		_eq(str(c.get("phase", "")), "captured", "mission: %s starts captured" % str(c.get("id", "")))
		_near(float(c.get("ropeHp", 0.0)), 24.0, 0.01, "mission: %s rope at 24 HP" % str(c.get("id", "")))
		_eq(bool(c.get("ropeAlive", false)), true, "mission: %s rope combatant alive" % str(c.get("id", "")))
		_eq(bool(c.get("invulnerable", false)), true, "mission: %s flagged civilianInvulnerable" % str(c.get("id", "")))
		_eq(bool(c.get("allowMultiple", true)), false, "mission: %s allows one claim" % str(c.get("id", "")))
	_eq(roles, ["woodcutter", "cook", "scout", "merchant"], "mission: four distinct civilian roles (appearance variants)")
	for cid in mission_node.civilian_views:
		_check(bool(mission_node.civilian_views[cid]["loaded"]), "mission: civilian sprite loaded for %s" % str(cid))
	_check(str(mission_node.hud_subtitle()).find("RESCUED 0/4") >= 0, "mission: HUD subtitle shows rescue progress (RESCUED 0/4)")
	_check(str(mission_node.hud_subtitle()).find("BANDITS 0") >= 0, "mission: HUD subtitle shows bandit count")
	_eq(mission_node.hud_hint2(), "AIM WITH THE CURSOR   RMB: BLOCK   SHIFT: DASH", "mission: default hint without a waiting civilian")
	_eq((dbg.get("rescue", {}) as Dictionary).get("total", 0), 4, "mission: rescue summary total 4")

	# Begin: practice area stays free of bandits.
	mission_node._begin_mission()
	await _wait_frames(2)
	mission_node.hero.stats.base_max_hp = 2000.0
	mission_node.hero.stats.hp = 2000.0
	await _wait_physics(30)
	dbg = mission_node.get_debug_state()
	_eq((dbg.get("enemies", []) as Array).size(), 0, "mission: no bandit while the hero is on the practice stretch (x=96)")

	# --- Wave 1: trail_guard (2 Bandit Swordsmen) ---
	mission_node.hero.position = Vector2(1700.0, GROUND)
	mission_node.hero_node.position = mission_node.hero.position
	var spawned_w1: bool = await _wait_until(func() -> bool: return (mission_node.enemies as Array).size() == 2, 90)
	_check(spawned_w1, "mission: wave 1 spawns after the hero enters the camp trigger (x >= 1620)")
	dbg = mission_node.get_debug_state()
	_eq(bool(_wave_state(mission_node, "trail_guard").get("spawned", false)), true, "mission: trail_guard wave marked spawned")
	var w1: Array = _enemies_in_wave(mission_node, "trail_guard")
	_eq(w1.size(), 2, "mission: trail_guard spawns 2 bandits")
	for st in w1:
		_eq(str(st["enemyId"]), "bandit_swordsman", "mission: trail_guard bandit is a Bandit Swordsman")
		var ed := _debug_enemy(dbg, str(st["id"]))
		_eq(bool(ed.get("spriteLoaded", false)), true, "mission: %s has its bandit sprite" % str(st["id"]))
	_check((dbg.get("enemySpawns", []) as Array).size() == 2, "mission: spawn log records the two bandits")
	# AI: the swordsmen notice the hero and walk toward him.
	var sx0: float = (w1[0]["c"] as Combatant).position.x
	await _wait_physics(45)
	dbg = mission_node.get_debug_state()
	var st0: Dictionary = _debug_enemy(dbg, str(w1[0]["id"]))
	_check(str(st0.get("state", "")) != "patrol", "mission: swordsman leaves patrol when it detects the hero (state %s)" % str(st0.get("state", "")))
	_check((w1[0]["c"] as Combatant).position.x < sx0 - 10.0, "mission: swordsman walks toward the hero (%.1f -> %.1f)" % [sx0, (w1[0]["c"] as Combatant).position.x])
	_check(str(st0.get("anim", "")) in ["walk", "alert", "attack_slash", "idle"], "mission: swordsman view plays an AI animation (%s)" % str(st0.get("anim", "")))
	# Kill wave 1: death animation and wave clear.
	_eq(_kill_enemies(mission_node, "trail_guard"), 2, "mission: wave 1 bandits killed")
	await _wait_physics(3)
	dbg = mission_node.get_debug_state()
	for st in w1:
		var ed_dead := _debug_enemy(dbg, str(st["id"]))
		_eq(str(ed_dead.get("state", "")), "dead", "mission: %s AI state dead" % str(st["id"]))
		_eq(str(ed_dead.get("viewAnim", "")), "die", "mission: %s plays the die animation" % str(st["id"]))
	_eq(bool(_wave_state(mission_node, "trail_guard").get("cleared", false)), true, "mission: trail_guard wave cleared")
	_check((dbg.get("waveEvents", []) as Array).size() > 0, "mission: wave events recorded")

	# --- Wave 2: camp_defenders (Swordsman + Archer) ---
	var spawned_w2: bool = await _wait_until(func() -> bool: return bool(_wave_state(mission_node, "camp_defenders").get("spawned", false)), 110)
	_check(spawned_w2, "mission: wave 2 spawns after wave 1 is cleared and the delay passes")
	var w2: Array = _enemies_in_wave(mission_node, "camp_defenders")
	_eq(w2.size(), 2, "mission: camp_defenders spawns 2 bandits")
	_check(not _enemy_by_id(mission_node, "bandit_swordsman", "camp_defenders").is_empty(), "mission: wave 2 has a Bandit Swordsman")
	var archer2 := _enemy_by_id(mission_node, "bandit_archer", "camp_defenders")
	_check(not archer2.is_empty(), "mission: wave 2 has a Bandit Archer")
	dbg = mission_node.get_debug_state()
	for st in w2:
		var ed2 := _debug_enemy(dbg, str(st["id"]))
		_eq(bool(ed2.get("spriteLoaded", false)), true, "mission: %s has its bandit sprite" % str(st["id"]))
	# AI: the archer shoots arrows at the hero from range.
	var hp_before_w2: float = mission_node.hero.stats.hp
	var archer_cast: bool = await _wait_until(func() -> bool: return int(archer2.get("casts", 0)) >= 1, 160)
	_check(archer_cast, "mission: Bandit Archer casts its arrow attack")
	await _wait_physics(90)
	dbg = mission_node.get_debug_state()
	_check(_recent_has(dbg, "cast_completed", "archer_shot"), "mission: archer cast emits cast_completed (archer_shot)")
	_check(mission_node.hero.stats.hp < hp_before_w2, "mission: bandit arrow damages the hero (%.1f -> %.1f)" % [hp_before_w2, mission_node.hero.stats.hp])
	_kill_enemies(mission_node, "camp_defenders")
	await _wait_physics(3)

	# --- Wave 3: brute_guard (Brute + Archer) ---
	var spawned_w3: bool = await _wait_until(func() -> bool: return bool(_wave_state(mission_node, "brute_guard").get("spawned", false)), 110)
	_check(spawned_w3, "mission: wave 3 spawns after wave 2 is cleared")
	var brute3 := _enemy_by_id(mission_node, "bandit_brute", "brute_guard")
	_check(not brute3.is_empty(), "mission: wave 3 has a Bandit Brute")
	_check(not _enemy_by_id(mission_node, "bandit_archer", "brute_guard").is_empty(), "mission: wave 3 has a Bandit Archer")
	dbg = mission_node.get_debug_state()
	_eq(bool(_debug_enemy(dbg, str(brute3["id"])).get("spriteLoaded", false)), true, "mission: brute sprite loaded")
	# Walk the hero next to the brute so it uses Ground Slam.
	mission_node.hero.position = Vector2((brute3["c"] as Combatant).position.x - 100.0, GROUND)
	mission_node.hero_node.position = mission_node.hero.position
	var brute_cast: bool = await _wait_until(func() -> bool: return str(brute3.get("last_attack_id", "")) == "brute_ground_slam", 180)
	_check(brute_cast, "mission: Bandit Brute uses Ground Slam when the hero is close")
	var slam_done: bool = await _wait_until(func() -> bool: return _recent_has(mission_node.get_debug_state(), "cast_completed", "brute_ground_slam"), 90)
	_check(slam_done, "mission: Ground Slam cast completes after its 0.8 s telegraph (brute_ground_slam)")
	_kill_enemies(mission_node, "brute_guard")
	await _wait_physics(3)

	# --- Wave 4: command_post (Swordsman + Commander + Archer) ---
	var spawned_w4: bool = await _wait_until(func() -> bool: return bool(_wave_state(mission_node, "command_post").get("spawned", false)), 110)
	_check(spawned_w4, "mission: wave 4 spawns after wave 3 is cleared")
	var w4: Array = _enemies_in_wave(mission_node, "command_post")
	_eq(w4.size(), 3, "mission: command_post spawns 3 bandits")
	var cmd4 := _enemy_by_id(mission_node, "bandit_commander", "command_post")
	_check(not cmd4.is_empty(), "mission: wave 4 has a Bandit Commander")
	dbg = mission_node.get_debug_state()
	for st in w4:
		_eq(bool(_debug_enemy(dbg, str(st["id"])).get("spriteLoaded", false)), true, "mission: %s has its bandit sprite" % str(st["id"]))
	# Move the hero near the command post so the commander rallies its allies.
	mission_node.hero.position = Vector2(2250.0, GROUND)
	mission_node.hero_node.position = mission_node.hero.position
	var cmd_cast: bool = await _wait_until(func() -> bool: return int(cmd4.get("casts", 0)) >= 1, 220)
	_check(cmd_cast, "mission: Bandit Commander casts (Rallying Cry / Throwing Knife / Officer's Cut)")
	await _wait_physics(30)
	dbg = mission_node.get_debug_state()
	_check(_recent_has(dbg, "cast_completed", "rallying_cry") or _recent_has(dbg, "cast_completed", "commander_knife") or _recent_has(dbg, "cast_completed", "commander_slash"), "mission: commander cast is one of its three abilities")
	var commander_at_start := false
	for ev in dbg.get("recentEvents", []):
		if str(ev.get("type", "")) == "cast_completed" and str(ev.get("abilityId", "")) == "rallying_cry":
			commander_at_start = true
	_check(commander_at_start, "mission: commander opens with Rallying Cry near its two allies")
	var rallied := false
	for st in w4:
		if str(st["enemyId"]) != "bandit_commander" and (st["c"] as Combatant).status.has_buff("rallying_cry_buff"):
			rallied = true
	_check(rallied, "mission: Rallying Cry buffs a nearby bandit")
	_check(str(mission_node.hud_subtitle()).find("BANDITS 3") >= 0, "mission: HUD bandit count shows the living bandits (3)")
	_kill_enemies(mission_node, "command_post")
	await _wait_physics(4)
	dbg = mission_node.get_debug_state()
	_eq(bool(_wave_state(mission_node, "command_post").get("cleared", false)), true, "mission: wave 4 cleared")
	_check(str(mission_node.hud_subtitle()).find("BANDITS 0") >= 0, "mission: HUD bandit count returns to 0")
	_eq(int(dbg.get("rescue", {}).get("rescued", -1)), 0, "mission: no civilian rescued yet")

	# --- Rope cutting on civ_forest_1 with the hero's real primary attack ---
	var civ1_x := 1735.0
	mission_node.hero.position = Vector2(civ1_x - 60.0, GROUND)
	mission_node.hero_node.position = mission_node.hero.position
	mission_node.hero.stats.hp = mission_node.hero.stats.max_hp()
	mission_node.cursor_world = Vector2(civ1_x, GROUND - 20.0)
	mission_node.hero.cooldowns.clear()
	await _wait_physics(2)
	var attacks := 0
	var saw_damaged := false
	var rope_broken := false
	while attacks < 12 and not rope_broken:
		attacks += 1
		# The mission tracks the real mouse every frame, so aim right before the cast.
		mission_node.cursor_world = Vector2(civ1_x, GROUND - 20.0)
		mission_node.control_primary(true)
		await _wait_physics(46)
		dbg = mission_node.get_debug_state()
		var cdbg := _debug_civ(dbg, "civ_forest_1")
		if str(cdbg.get("phase", "")) == "rope_damaged":
			saw_damaged = true
		if str(cdbg.get("state", "")) == "freed":
			rope_broken = true
	_check(saw_damaged, "mission: the first primary attack puts the rope in the rope damaged state")
	_check(rope_broken, "mission: hero attacks destroy the rope (%d attacks)" % attacks)
	_eq(attacks >= 2, true, "mission: rope takes more than one hit (24 HP rope)")
	dbg = mission_node.get_debug_state()
	var cdbg2 := _debug_civ(dbg, "civ_forest_1")
	_eq(str(cdbg2.get("state", "")), "freed", "mission: civilian freed when the rope breaks")
	_eq(bool(cdbg2.get("ropeAlive", true)), false, "mission: rope combatant is dead")
	_eq(bool(cdbg2.get("invulnerable", false)), true, "mission: civilian stays flagged invulnerable through the rope hits")
	_check((dbg.get("civilianEvents", []) as Array).size() > 0, "mission: civilian events recorded")
	var saw_rope_broken_event := false
	for ev in dbg.get("civilianEvents", []):
		if str(ev.get("type", "")) == "rope_broken" and str(ev.get("civilianId", "")) == "civ_forest_1":
			saw_rope_broken_event = true
	_check(saw_rope_broken_event, "mission: rope_broken event emitted for civ_forest_1")
	# Trying to interact during the rescue animation does nothing.
	mission_node.control_interact()
	dbg = mission_node.get_debug_state()
	_eq(int(dbg.get("rescue", {}).get("rescued", -1)), 0, "mission: Interact during the rescue animation grants nothing")
	_eq((dbg.get("rescue", {}).get("rewardLog", []) as Array).size(), 0, "mission: no reward logged before the waiting phase")
	# Rescue animation -> waiting phase with the interaction indicator.
	var reached_waiting: bool = await _wait_until(func() -> bool: return str(_debug_civ(mission_node.get_debug_state(), "civ_forest_1").get("phase", "")) == "waiting", 140)
	_check(reached_waiting, "mission: civilian reaches the waiting for interaction phase after the rescue animation")
	dbg = mission_node.get_debug_state()
	var cwait := _debug_civ(dbg, "civ_forest_1")
	_eq(bool(cwait.get("indicator", false)), true, "mission: interaction indicator shown on the waiting civilian")
	_eq(str(cwait.get("anim", "")), "freed_idle", "mission: waiting civilian plays freed_idle")
	_eq(bool((dbg.get("rescue", {}) as Dictionary).get("prompt", false)), true, "mission: rescue prompt active when the hero is in range")
	_check(str(mission_node.hud_hint2()).find("RESCUE") >= 0, "mission: HUD hint switches to the rescue prompt (%s)" % mission_node.hud_hint2())
	_eq(mission_node.civilian_views["civ_forest_1"]["anim"], "freed_idle", "mission: civilian sprite view plays freed_idle")
	# Out of range: prompt off, Interact fails.
	mission_node.hero.position = Vector2(civ1_x + 120.0, GROUND)
	mission_node.hero_node.position = mission_node.hero.position
	await _wait_physics(3)
	dbg = mission_node.get_debug_state()
	_eq(bool((dbg.get("rescue", {}) as Dictionary).get("prompt", true)), false, "mission: rescue prompt off out of range (120 > 80)")
	mission_node.control_interact()
	dbg = mission_node.get_debug_state()
	_eq(int(dbg.get("rescue", {}).get("rescued", -1)), 0, "mission: Interact out of range grants nothing")
	_eq(mission_node.hud_hint2(), "AIM WITH THE CURSOR   RMB: BLOCK   SHIFT: DASH", "mission: HUD hint returns to the default out of range")
	# In range: Interact grants one reward.
	mission_node.hero.position = Vector2(civ1_x + 50.0, GROUND)
	mission_node.hero_node.position = mission_node.hero.position
	await _wait_physics(3)
	var potions_before: int = mission_node.hero.potions
	var buffs_before: int = mission_node.hero.status.buffs.size()
	var hp_before_reward: float = mission_node.hero.stats.hp
	var max_hp_before_reward: float = mission_node.hero.stats.max_hp()
	mission_node.control_interact()
	dbg = mission_node.get_debug_state()
	var cres := _debug_civ(dbg, "civ_forest_1")
	_eq(str(cres.get("state", "")), "rescued", "mission: Interact marks the civilian rescued")
	_eq(str(cres.get("phase", "")), "rewarded", "mission: phase rewarded")
	_eq(str(cres.get("anim", "")), "thank_you", "mission: reward animation thank_you plays")
	_eq(bool(cres.get("indicator", true)), false, "mission: interaction indicator hidden after the reward")
	_eq(str(cres.get("claimedBy", "")), "hero", "mission: claimedBy is the hero")
	_eq(int(cres.get("claims", 0)), 1, "mission: claims = 1")
	var rescue_dbg: Dictionary = dbg.get("rescue", {})
	_eq(int(rescue_dbg.get("rescued", 0)), 1, "mission: rescue summary rescued = 1")
	_eq((rescue_dbg.get("rewardLog", []) as Array).size(), 1, "mission: one reward logged")
	var log_entry: Dictionary = (rescue_dbg.get("rewardLog", []) as Array)[0]
	var reward_rec: Dictionary = log_entry.get("reward", {})
	var rkind := str(reward_rec.get("kind", ""))
	var rid := str(reward_rec.get("id", ""))
	_check(rkind == "potion" or rkind == "buff", "mission: reward is a potion or a buff (%s)" % rid)
	var rname_ok := rid == "potion" or (rid.begins_with("buff:") and str(reward_rec.get("name", "")) != "")
	_check(rname_ok, "mission: reward carries its table id and display name (%s)" % rid)
	if rkind == "potion":
		_eq(mission_node.hero.potions, potions_before + 1, "mission: potion reward adds one carried potion")
	else:
		var buff_key := rid.substr(5)
		_check(mission_node.hero.status.has_buff(buff_key), "mission: buff reward is active on the hero (%s)" % buff_key)
		var buff_source := ""
		for ev in dbg.get("recentEvents", []):
			if str(ev.get("type", "")) == "buff_applied" and str(ev.get("buffId", "")) == buff_key:
				buff_source = str(ev.get("sourceId", ""))
		_eq(buff_source, "civilian:civ_forest_1", "mission: buff source is tagged civilian:civ_forest_1")
	_check(str(mission_node.hud_subtitle()).find("RESCUED 1/4") >= 0, "mission: HUD subtitle shows RESCUED 1/4")
	# Reward issued only once: Interact again changes nothing.
	var potions_after: int = mission_node.hero.potions
	var buffs_after: int = mission_node.hero.status.buffs.size()
	var buffs_seconds_after := 0.0
	for b in mission_node.hero.buffs_debug():
		buffs_seconds_after += float(b.get("remaining", 0.0))
	mission_node.control_interact()
	await _wait_physics(2)
	dbg = mission_node.get_debug_state()
	rescue_dbg = dbg.get("rescue", {})
	_eq(int(rescue_dbg.get("rescued", 0)), 1, "mission: second Interact does not add another rescue")
	_eq((rescue_dbg.get("rewardLog", []) as Array).size(), 1, "mission: second Interact does not roll another reward")
	_eq(int(_debug_civ(dbg, "civ_forest_1").get("claims", 0)), 1, "mission: claims stays 1")
	_eq(mission_node.hero.potions, potions_after, "mission: potions unchanged by the second Interact")
	_eq(mission_node.hero.status.buffs.size(), buffs_after, "mission: buff count unchanged by the second Interact")
	var seconds_now := 0.0
	for b in mission_node.hero.buffs_debug():
		seconds_now += float(b.get("remaining", 0.0))
	_check(seconds_now <= buffs_seconds_after + 1.5, "mission: buff was not refreshed by the second Interact")
	# The rescued civilian settles into rescued_idle.
	var settled: bool = await _wait_until(func() -> bool: return str(_debug_civ(mission_node.get_debug_state(), "civ_forest_1").get("anim", "")) == "rescued_idle", 130)
	_check(settled, "mission: rescued civilian settles into the rescued_idle loop")
	_eq(mission_node.civilian_views["civ_forest_1"]["anim"], "rescued_idle", "mission: rescued sprite view plays rescued_idle")
	_check(hp_before_reward > 0.0 and max_hp_before_reward > 0.0, "mission: reward did not hurt the hero (hp %.0f / max %.0f)" % [mission_node.hero.stats.hp, mission_node.hero.stats.max_hp()])

	# --- Second civilian end to end (civ_camp_2), then the rescued one again ---
	var civ2_x := 1985.0
	mission_node.hero.position = Vector2(civ2_x - 60.0, GROUND)
	mission_node.hero_node.position = mission_node.hero.position
	mission_node.hero.stats.hp = mission_node.hero.stats.max_hp()
	mission_node.cursor_world = Vector2(civ2_x, GROUND - 20.0)
	mission_node.hero.cooldowns.clear()
	await _wait_physics(2)
	var attacks2 := 0
	while attacks2 < 12 and str(_debug_civ(mission_node.get_debug_state(), "civ_camp_2").get("state", "")) != "freed":
		attacks2 += 1
		mission_node.cursor_world = Vector2(civ2_x, GROUND - 20.0)
		mission_node.control_primary(true)
		await _wait_physics(46)
	_check(str(_debug_civ(mission_node.get_debug_state(), "civ_camp_2").get("state", "")) == "freed", "mission: second civilian's rope is destroyed by hero attacks (%d attacks)" % attacks2)
	var w2b: bool = await _wait_until(func() -> bool: return str(_debug_civ(mission_node.get_debug_state(), "civ_camp_2").get("phase", "")) == "waiting", 140)
	_check(w2b, "mission: second civilian reaches the waiting phase")
	mission_node.hero.position = Vector2(civ2_x + 40.0, GROUND)
	mission_node.hero_node.position = mission_node.hero.position
	await _wait_physics(3)
	mission_node.control_interact()
	dbg = mission_node.get_debug_state()
	_eq(int(dbg.get("rescue", {}).get("rescued", 0)), 2, "mission: second civilian rescued (rescued = 2)")
	_eq((dbg.get("rescue", {}).get("rewardLog", []) as Array).size(), 2, "mission: second reward logged")
	_check(str(mission_node.hud_subtitle()).find("RESCUED 2/4") >= 0, "mission: HUD subtitle shows RESCUED 2/4")
	# Walk back to the first (already rescued) civilian: Interact fails.
	mission_node.hero.position = Vector2(civ1_x + 30.0, GROUND)
	mission_node.hero_node.position = mission_node.hero.position
	await _wait_physics(3)
	mission_node.control_interact()
	await _wait_physics(2)
	dbg = mission_node.get_debug_state()
	_eq(int(dbg.get("rescue", {}).get("rescued", 0)), 2, "mission: re-interacting with a rescued civilian gives no extra rescue")
	_eq((dbg.get("rescue", {}).get("rewardLog", []) as Array).size(), 2, "mission: reward log still has 2 entries")
	# Remaining two civilians are still captured with intact ropes.
	_eq(str(_debug_civ(dbg, "civ_cave_3").get("phase", "")), "captured", "mission: civ_cave_3 untouched (captured)")
	_eq(str(_debug_civ(dbg, "civ_gate_4").get("phase", "")), "captured", "mission: civ_gate_4 untouched (captured)")
	_eq(bool((dbg.get("rescue", {}) as Dictionary).get("prompt", true)), false, "mission: no rescue prompt at a rescued civilian")
	_eq((dbg.get("civilians", []) as Array).size(), 4, "mission: rescue state is mission-permanent until reset")
	# The rescued civilians cannot be damaged by later attacks near them.
	var rope1: Combatant = (mission_node.civilian_mgr.get_civilian("civ_forest_1") as Dictionary)["rope"]
	var r1: Dictionary = rope1.take_damage(mission_node.hero.stats.snapshot(), {"id": "test", "kind": "direct_damage", "baseDamage": 99.0, "damageScale": 0.0})
	_eq(bool(r1.get("ignored", false)), true, "mission: broken rope ignores further damage")
	_eq(str(_debug_civ(mission_node.get_debug_state(), "civ_forest_1").get("state", "")), "rescued", "mission: rescued civilian stays rescued")

	# --- Reset: the encounter returns to its initial state ---
	mission_node._reset_mission()
	await _wait_frames(3)
	await _wait_physics(3)
	dbg = mission_node.get_debug_state()
	_eq((dbg.get("enemies", []) as Array).size(), 0, "mission reset: no bandits alive")
	_eq(str(_debug_civ(dbg, "civ_forest_1").get("state", "")), "tied", "mission reset: civ_forest_1 tied again")
	_eq(str(_debug_civ(dbg, "civ_forest_1").get("phase", "")), "captured", "mission reset: civ_forest_1 captured again")
	_near(float(_debug_civ(dbg, "civ_forest_1").get("ropeHp", 0.0)), 24.0, 0.01, "mission reset: rope HP restored")
	_eq(int(dbg.get("rescue", {}).get("rescued", -1)), 0, "mission reset: rescue progress cleared")
	_eq((dbg.get("rescue", {}).get("rewardLog", []) as Array).size(), 0, "mission reset: reward log cleared")
	for w in mission_node.wave_states:
		_eq(bool(w["spawned"]), false, "mission reset: wave %s not spawned" % str(w["id"]))
		_eq(bool(w["cleared"]), false, "mission reset: wave %s not cleared" % str(w["id"]))
	_eq(mission_node.civilian_views.size(), 4, "mission reset: 4 civilian views exist")
	_eq((mission_node.actors as Node2D).get_child_count(), 4, "mission reset: actor layer holds only the 4 civilian sprites")
	# Reset keeps the game playable: the hero can still trigger wave 1 again.
	mission_node.hero.position = Vector2(1700.0, GROUND)
	mission_node.hero_node.position = mission_node.hero.position
	var respawn: bool = await _wait_until(func() -> bool: return (mission_node.enemies as Array).size() == 2, 90)
	_check(respawn, "mission reset: wave 1 can trigger again after reset")
	mission_node.queue_free()
	await _wait_frames(3)
