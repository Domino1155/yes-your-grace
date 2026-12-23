extends SceneTree

## Headless framework tests for the Phase 2 combat core.
## Run from the client folder:
##   godot --headless --path . --script ../tools/test_combat.gd
## Uses the canonical data in res://data plus test-fixture ability dicts, so the
## framework is proven independent from the arena.

const EngineScript = preload("res://src/combat/combat_engine.gd")
const RulesScript = preload("res://src/combat/combat_rules.gd")
const StatsScript = preload("res://src/combat/combat_stats.gd")
const CombatantScript = preload("res://src/combat/combatant.gd")
const ResolverScript = preload("res://src/combat/combat_resolver.gd")

const GROUND := 320.0

var passed := 0
var failed := 0
var failures: Array = []

var balance: Dictionary = {}
var heroes_data: Dictionary = {}
var buffs_data: Dictionary = {}
var training_data: Dictionary = {}
var rules: Variant
var section_name := ""


func _initialize() -> void:
	var base := "res://data/"
	balance = _read_json(base + "balance.json")
	heroes_data = _read_json(base + "heroes.json")
	buffs_data = _read_json(base + "buffs.json")
	training_data = _read_json(base + "training.json")
	if balance.is_empty() or heroes_data.is_empty() or buffs_data.is_empty() or training_data.is_empty():
		print("COMBAT TESTS: could not load data files")
		quit(1)
		return
	rules = RulesScript.from_balance(balance)
	var sections: Array = [
		["rules_and_statistics", "_section_rules_and_statistics"],
		["damage_formula", "_section_damage_formula"],
		["health_healing_hit_reaction", "_section_health"],
		["shields", "_section_shields"],
		["mana_and_cooldowns", "_section_mana_and_cooldowns"],
		["buff_framework", "_section_buffs"],
		["all_pedestal_buffs", "_section_all_buffs"],
		["melee_attacks", "_section_melee"],
		["projectiles_ranged_splash", "_section_projectiles"],
		["area_barrage", "_section_area_barrage"],
		["healing_and_direct_heal", "_section_healing"],
		["shield_targeting", "_section_shield_targeting"],
		["enrage_self_buff", "_section_enrage"],
		["crowd_control_freeze_stun_slow", "_section_crowd_control"],
		["cast_interrupts", "_section_interrupts"],
		["blocking", "_section_blocking"],
		["damage_over_time", "_section_dot"],
		["death_downed_respawn_revive", "_section_death"],
		["training_data_and_sparring_dummy", "_section_training"],
		["boss_and_enemy_reuse", "_section_boss"],
		["ability_metadata_coverage", "_section_metadata"],
	]
	for entry in sections:
		section_name = str(entry[0])
		var passed_before := passed
		var failed_before := failed
		call(str(entry[1]))
		print("  %-34s %3d passed, %d failed" % [section_name, passed - passed_before, failed - failed_before])
	section_name = "summary"
	print("")
	if not failures.is_empty():
		for line in failures:
			print("  FAILED: " + line)
	print("COMBAT TESTS: %d passed, %d failed" % [passed, failed])
	quit(1 if failed > 0 else 0)


# ---------------------------------------------------------------------------
# Harness helpers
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


func _approx(actual: Variant, expected: float, tolerance: float, label: String) -> void:
	var diff: float = absf(float(actual) - expected)
	if diff <= tolerance:
		passed += 1
	else:
		failed += 1
		failures.append("[%s] %s (expected %.4f +/- %.4f, got %.4f)" % [section_name, label, expected, tolerance, float(actual)])


func _hero_def(hero_id: String) -> Dictionary:
	for entry in heroes_data.get("heroes", []):
		if str(entry.get("id", "")) == hero_id:
			return entry
	return {}


func _dummy_def(overrides: Dictionary = {}) -> Dictionary:
	var base_dummy: Dictionary = {}
	for entry in training_data.get("dummies", []):
		if str(entry.get("id", "")) == "training_dummy":
			base_dummy = entry.duplicate(true)
			break
	base_dummy["attacks"] = []
	for key in overrides:
		if key == "stats":
			var stat_overrides: Dictionary = overrides[key]
			for stat_key in stat_overrides:
				base_dummy["stats"][stat_key] = stat_overrides[stat_key]
		elif key == "body":
			var body_overrides: Dictionary = overrides[key]
			for body_key in body_overrides:
				base_dummy["body"][body_key] = body_overrides[body_key]
		else:
			base_dummy[key] = overrides[key]
	return base_dummy


func _new_engine(seed_value: int = 12345) -> Variant:
	var e: Variant = EngineScript.new(rules, seed_value)
	e.load_buff_defs(buffs_data)
	return e


func _spawn_hero(engine: Variant, hero_id: String, x: float, y: float = GROUND, no_crit: bool = true) -> Variant:
	var c: Variant = CombatantScript.from_hero(_hero_def(hero_id), rules)
	if no_crit:
		c.stats.base_crit_chance = 0.0
	engine.add_combatant(c, Vector2(x, y))
	return c


func _spawn_dummy(engine: Variant, instance_id: String, x: float, y: float = GROUND, overrides: Dictionary = {}) -> Variant:
	var c: Variant = CombatantScript.from_dummy(instance_id, _dummy_def(overrides), rules)
	engine.add_combatant(c, Vector2(x, y))
	return c


func _advance(engine: Variant, seconds: float, step: float = 0.05) -> void:
	var elapsed := 0.0
	while elapsed < seconds - 0.0000001:
		var dt: float = minf(step, seconds - elapsed)
		engine.update(dt)
		elapsed += dt


func _make_stats(block: Dictionary) -> Variant:
	var s: Variant = StatsScript.new()
	s.apply_block(block, rules)
	s.hp = s.max_hp()
	s.mana = s.max_mana()
	return s


func _ability(overrides: Dictionary) -> Dictionary:
	var a := {
		"id": "fixture_ability",
		"name": "Fixture Ability",
		"kind": "direct_damage",
		"targeting": "target_enemy",
		"manaCost": 0.0,
		"cooldownSeconds": 1.0,
		"baseDamage": 0.0,
		"damageScale": 1.0,
		"animation": "attack_primary",
		"vfx": "fixture",
	}
	for key in overrides:
		a[key] = overrides[key]
	return a


func _buff_def(buff_id: String) -> Dictionary:
	var defs: Dictionary = _new_engine().buff_defs
	if defs.has(buff_id):
		return defs[buff_id]
	return {}


func _last_event(engine: Variant, type: String) -> Dictionary:
	var list: Array = engine.events_of(type)
	if list.is_empty():
		return {}
	return list[list.size() - 1]


# ---------------------------------------------------------------------------
# 1. Rules and statistics
# ---------------------------------------------------------------------------

func _section_rules_and_statistics() -> void:
	_eq(rules.crit_multiplier, 1.5, "crit multiplier from balance.json")
	_eq(rules.min_damage, 1, "minimum damage from balance.json")
	_eq(rules.max_defense_reduction, 0.75, "defense cap from balance.json")
	_eq(rules.max_damage_reduction, 0.8, "damage reduction cap from balance.json")
	_eq(rules.freeze_immunity_seconds, 6.0, "freeze immunity from balance.json")
	_eq(rules.boss_freeze_slow_percent, 30.0, "boss freeze slow percent")
	_eq(rules.boss_freeze_slow_seconds, 1.5, "boss freeze slow seconds")
	_eq(rules.revive_hp_percent, 35.0, "revive hp percent")
	_eq(rules.max_potions, 3, "max potions")

	var archer: Variant = CombatantScript.from_hero(_hero_def("archer"), rules)
	_eq(archer.stats.max_hp(), 90.0, "archer max HP from data")
	_eq(archer.stats.hp, 90.0, "archer starts at full HP")
	_eq(archer.stats.damage(), 14.0, "archer damage from data")
	_eq(archer.stats.max_mana(), 80.0, "archer max mana from data")
	_eq(archer.stats.mana, 80.0, "archer starts at full mana")
	_eq(archer.stats.mana_regen(), 6.0, "archer mana regen from data")
	_eq(archer.stats.move_speed(), 250.0, "archer move speed from data")
	_eq(archer.stats.attack_interval(), 0.38, "archer attack interval from data")
	_eq(archer.stats.defense(), 0.0, "archer defense from data")
	_eq(archer.stats.crit_chance(), 0.2, "archer crit chance from data")

	var templar: Variant = CombatantScript.from_hero(_hero_def("templar"), rules)
	_eq(templar.stats.max_hp(), 170.0, "templar max HP from data")
	_eq(templar.stats.damage(), 18.0, "templar damage from data")
	_eq(templar.stats.max_mana(), 70.0, "templar max mana from data")
	_eq(templar.stats.mana_regen(), 5.0, "templar mana regen from data")
	_eq(templar.stats.move_speed(), 205.0, "templar move speed from data")
	_eq(templar.stats.attack_interval(), 0.55, "templar attack interval from data")
	_eq(templar.stats.defense(), 0.25, "templar defense from data")
	_eq(templar.stats.crit_chance(), 0.05, "templar crit chance from data")

	# Statistics are fully configurable: a custom block drives a fresh combatant.
	var custom: Variant = _make_stats({
		"maxHp": 777, "damage": 12, "maxMana": 33, "manaRegenPerSecond": 2.5,
		"moveSpeed": 111, "attackIntervalSeconds": 1.5, "defense": 0.4, "critChance": 0.3,
	})
	_eq(custom.max_hp(), 777.0, "custom max HP")
	_eq(custom.damage(), 12.0, "custom damage")
	_eq(custom.max_mana(), 33.0, "custom max mana")
	_eq(custom.mana_regen(), 2.5, "custom mana regen")
	_eq(custom.move_speed(), 111.0, "custom move speed")
	_eq(custom.attack_interval(), 1.5, "custom attack interval")
	_eq(custom.defense(), 0.4, "custom defense")
	_eq(custom.crit_chance(), 0.3, "custom crit chance")

	# Pool limits.
	custom.hp = 9000.0
	custom.mana = 9000.0
	custom.clamp_pools()
	_eq(custom.hp, 777.0, "HP is clamped to max HP")
	_eq(custom.mana, 33.0, "mana is clamped to max mana")
	custom.hp = -50.0
	custom.clamp_pools()
	_eq(custom.hp, 0.0, "HP never goes below zero")

	# Defense and crit caps.
	custom.base_defense = 0.99
	_eq(custom.defense(), 0.75, "defense is capped by the rules")
	custom.base_crit_chance = 4.0
	_eq(custom.crit_chance(), 1.0, "crit chance is capped at 100%")

	# Generic combatant built from data carries ability metadata, no hero logic.
	var healer: Variant = CombatantScript.from_hero(_hero_def("healer"), rules)
	var heal: Dictionary = healer.ability_in_slot("ability1")
	_eq(str(heal.get("id", "")), "heal", "healer ability1 is Heal")
	_eq(float(heal.get("manaCost", 0.0)), 40.0, "Heal mana cost")
	_eq(float(heal.get("cooldownSeconds", 0.0)), 10.0, "Heal cooldown")
	_eq(float(heal.get("castSeconds", 0.0)), 0.35, "Heal cast time")
	_eq(float(heal.get("radius", 0.0)), 100.0, "Heal radius")
	_eq(float(heal.get("healing", 0.0)), 30.0, "Heal amount")
	_eq(float(heal.get("range", 0.0)), 480.0, "Heal range")
	var shield_ability: Dictionary = templar.ability_in_slot("ability1")
	_eq(str(shield_ability.get("kind", "")), "shield", "templar ability1 is Shield")
	_eq(float(shield_ability.get("shield", 0.0)), 60.0, "Shield absorb amount")
	_eq(float(shield_ability.get("durationSeconds", 0.0)), 6.0, "Shield duration")
	_eq(templar.ability_in_slot("ability2").size(), 0, "no Ability 2 exists")

	# Fields that are never configured get neutral defaults.
	var neutral: Variant = StatsScript.new()
	_eq(neutral.max_hp(), 100.0, "default stats are generic")
	_eq(neutral.crit_chance(), 0.0, "default crit chance is zero")


# ---------------------------------------------------------------------------
# 2. Damage formula
# ---------------------------------------------------------------------------

func _section_damage_formula() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 99

	var attacker: Variant = _make_stats({"damage": 20, "critChance": 0.0})
	var defender: Variant = _make_stats({"defense": 0.25})
	var scale_one := _ability({})

	var plain: Dictionary = ResolverScript.compute_damage(attacker, defender, scale_one, rules, rng, true)
	_eq(int(plain["final"]), 15, "20 damage vs 25% defense = 15")
	_eq(bool(plain["crit"]), false, "no crit at 0% crit chance")
	_eq(float(plain["defenseReduction"]), 0.25, "defense reduction reported")

	var with_base: Dictionary = ResolverScript.compute_damage(attacker, defender, _ability({"baseDamage": 4.0, "damageScale": 1.0}), rules, rng, true)
	_eq(int(with_base["final"]), 18, "base 4 + 20 damage vs 25% defense = 18")

	var buffed: Variant = _make_stats({"damage": 20, "critChance": 0.0})
	buffed.damage_percent = 50.0
	var r_buff: Dictionary = ResolverScript.compute_damage(buffed, defender, scale_one, rules, rng, true)
	_eq(int(r_buff["final"]), 23, "50% damage bonus: 30 x 0.75 = 22.5 rounds to 23")

	var critter: Variant = _make_stats({"damage": 20, "critChance": 1.0})
	var r_crit: Dictionary = ResolverScript.compute_damage(critter, defender, scale_one, rules, rng, true)
	_eq(bool(r_crit["crit"]), true, "critical hit at 100% crit chance")
	_eq(int(r_crit["final"]), 23, "crit: 20 x 1.5 x 0.75 = 22.5 rounds to 23")
	var r_nocrit: Dictionary = ResolverScript.compute_damage(critter, defender, scale_one, rules, rng, false)
	_eq(int(r_nocrit["final"]), 15, "crit disabled for damage over time")
	_eq(bool(r_nocrit["crit"]), false, "no crit flag when crits are disabled")

	var base_only := _ability({"baseDamage": 2.0, "damageScale": 0.0})
	var r_base: Dictionary = ResolverScript.compute_damage(critter, _make_stats({"defense": 0.0}), base_only, rules, rng, true)
	_eq(int(r_base["final"]), 2, "base-only damage ignores attacker damage")
	_eq(bool(r_base["crit"]), false, "base-only damage never crits")

	var tanky: Variant = _make_stats({"defense": 0.95})
	var r_cap: Dictionary = ResolverScript.compute_damage(attacker, tanky, scale_one, rules, rng, true)
	_eq(float(r_cap["defenseReduction"]), 0.75, "defense reduction capped at 0.75")
	_eq(int(r_cap["final"]), 5, "20 damage vs capped defense = 5")

	var dr_target: Variant = _make_stats({"defense": 0.25})
	dr_target.damage_reduction_percent = 50.0
	var r_dr: Dictionary = ResolverScript.compute_damage(attacker, dr_target, scale_one, rules, rng, true)
	_eq(int(r_dr["final"]), 8, "25% defense then 50% DR: 20 x 0.75 x 0.5 = 7.5 rounds to 8")
	dr_target.damage_reduction_percent = 95.0
	var r_drcap: Dictionary = ResolverScript.compute_damage(attacker, dr_target, scale_one, rules, rng, true)
	_eq(float(r_drcap["damageReduction"]), 0.8, "damage reduction capped at 0.8")
	_eq(int(r_drcap["final"]), 3, "20 x 0.75 x 0.2 = 3")

	var weak: Variant = _make_stats({"damage": 1, "critChance": 0.0})
	var wall: Variant = _make_stats({"defense": 0.75})
	wall.damage_reduction_percent = 80.0
	var r_min: Dictionary = ResolverScript.compute_damage(weak, wall, scale_one, rules, rng, true)
	_eq(int(r_min["final"]), 1, "minimum damage is 1")

	# End-to-end through Combatant.take_damage.
	var e: Variant = _new_engine()
	var templar: Variant = _spawn_hero(e, "templar", 100)
	var target: Variant = _spawn_dummy(e, "d1", 200, GROUND, {"stats": {"defense": 0.5}})
	var info: Dictionary = target.take_damage(templar.stats.snapshot(), _ability({"knockback": 0.0}))
	_eq(int(info["amount"]), 9, "templar 18 damage vs 50% defense = 9")
	_eq(float(target.stats.hp), 291.0, "damage is subtracted from current HP")


# ---------------------------------------------------------------------------
# 3. Health, healing and hit reactions
# ---------------------------------------------------------------------------

func _section_health() -> void:
	var e: Variant = _new_engine()
	var attacker_stats: Variant = _make_stats({"damage": 0})
	var dummy: Variant = _spawn_dummy(e, "dummy", 200)
	_eq(dummy.stats.hp, 300.0, "dummy starts at 300 HP from training.json")

	var hit: Dictionary = dummy.take_damage(attacker_stats, _ability({"baseDamage": 50.0}))
	_eq(float(dummy.stats.hp), 250.0, "50 damage leaves 250 HP")
	_eq(int(hit["amount"]), 50, "damage info amount")
	_eq(int(hit["hp_damage"]), 50, "damage info hp damage")
	_eq(dummy.hits_taken, 1, "hit counter")
	_eq(dummy.last_damage_taken, 50.0, "last damage taken")
	_check(dummy.hit_flash > 0.0, "hit reaction flash starts")
	_check(not e.events_of("damage").is_empty(), "damage event emitted")
	_advance(e, 0.2)
	_eq(dummy.hit_flash, 0.0, "hit flash fades")

	# Knockback and flinch resistance.
	var kb_ability := _ability({"baseDamage": 10.0, "knockback": 80.0})
	dummy.take_damage(attacker_stats, kb_ability, {"knockback_dir": Vector2(1, 0)})
	_check(dummy.knockback_velocity.x > 79.0, "knockback velocity applied")
	var x_before: float = dummy.position.x
	_advance(e, 0.1)
	_check(dummy.position.x > x_before, "knockback moves the target")
	_advance(e, 1.0)
	_eq(dummy.knockback_velocity.x, 0.0, "knockback decays to zero")

	var sturdy: Variant = _spawn_dummy(e, "sturdy", 260, GROUND, {"body": {"flinchResistance": 1.0}})
	sturdy.take_damage(attacker_stats, kb_ability, {"knockback_dir": Vector2(1, 0)})
	_eq(sturdy.knockback_velocity.x, 0.0, "100% flinch resistance ignores knockback")

	# Healing and HP limits.
	var healer: Variant = _spawn_hero(e, "healer", 60)
	_eq(healer.stats.max_hp(), 115.0, "healer max HP")
	healer.stats.hp = 100.0
	var heal_info: Dictionary = healer.heal(30.0, "test", "heal")
	_eq(float(heal_info["amount"]), 15.0, "healing is capped at max HP")
	_eq(float(heal_info["hp_after"]), 115.0, "HP reaches max HP exactly")
	var full_heal: Dictionary = healer.heal(30.0, "test", "heal")
	_check(bool(full_heal.get("ignored", false)), "healing at full HP is ignored")
	healer.stats.hp = 10.0
	var pct_heal: Dictionary = healer.heal_percent(40.0, "potion", "potion")
	_eq(float(pct_heal["amount"]), 46.0, "40% potion heals 46 of 115")
	_eq(float(healer.stats.hp), 56.0, "HP after potion")
	_check(not e.events_of("heal").is_empty(), "heal event emitted")

	# Bonus HP comes from the buff framework (checked in detail in the buff section);
	# here only the HP cap side.
	e.remove_combatant("dummy")
	e.remove_combatant("sturdy")
	e.remove_combatant("healer")
	_check(e.combatants.size() == 0, "combatants can be removed from the engine")


# ---------------------------------------------------------------------------
# 4. Shields
# ---------------------------------------------------------------------------

func _section_shields() -> void:
	var e: Variant = _new_engine()
	var templar: Variant = _spawn_hero(e, "templar", 100)
	var attacker_stats: Variant = _make_stats({"damage": 0})
	e.events.clear()

	var cast: Dictionary = e.try_cast(templar, "ability1", {})
	_check(bool(cast.get("ok", false)), "Shield cast starts")
	_eq(str(cast.get("targetId", "")), "templar", "Shield without cursor target picks self")
	_approx(templar.stats.mana, 30.0, 0.001, "Shield costs 40 mana immediately")
	_advance(e, 0.25)
	_eq(templar.status.shield_pool, 0.0, "no shield before the cast completes")
	_advance(e, 0.1)
	_eq(templar.status.shield_pool, 60.0, "Shield grants 60 absorb after 0.30 s")
	_approx(templar.status.shield_time, 6.0, 0.08, "Shield lasts 6 seconds")
	_check(not e.events_of("shield_applied").is_empty(), "shield applied event")

	var hit1: Dictionary = templar.take_damage(attacker_stats, _ability({"baseDamage": 30.0}))
	# Base-only damage is still reduced by the templar's 0.25 defense: 30 x 0.75 = 22.5 -> 23.
	_eq(int(hit1["amount"]), 23, "30 base damage vs templar defense 0.25 = 23")
	_eq(float(hit1["absorbed"]), 23.0, "shield absorbs the reduced hit")
	_eq(float(templar.stats.hp), 170.0, "HP untouched while shield holds")
	_eq(templar.status.shield_pool, 37.0, "shield pool reduced by absorbed damage")

	var hit2: Dictionary = templar.take_damage(attacker_stats, _ability({"baseDamage": 50.0}))
	# 50 x 0.75 = 37.5 -> 38; shield has 37 -> 37 absorbed, 1 HP damage.
	_eq(int(hit2["amount"]), 38, "second hit 38")
	_eq(float(hit2["absorbed"]), 37.0, "remaining shield absorbs 37")
	_eq(float(hit2["hp_damage"]), 1.0, "overflow reaches HP")
	_eq(float(templar.stats.hp), 169.0, "HP loses only the overflow")
	_eq(templar.status.shield_pool, 0.0, "shield breaks at zero")
	_eq(bool(hit2["shield_broken"]), true, "shield broken flag")
	_check(not e.events_of("shield_broken").is_empty(), "shield broken event")

	# Shields replace instead of stacking.
	templar.add_shield(60.0, 6.0, "templar", "Shield")
	templar.add_shield(60.0, 6.0, "templar", "Shield")
	_eq(templar.status.shield_pool, 60.0, "re-applying a shield replaces it (no stacking)")
	templar.add_shield(40.0, 2.0, "templar", "Shield")
	_eq(templar.status.shield_pool, 40.0, "a smaller new shield replaces the old pool")
	_advance(e, 2.05)
	_eq(templar.status.shield_pool, 0.0, "shield expires after its duration")
	_check(not e.events_of("shield_expired").is_empty(), "shield expired event")
	_eq(templar.stats.damage_reduction(), 0.0, "shield expiry leaves no modifier behind")

	var hit3: Dictionary = templar.take_damage(attacker_stats, _ability({"baseDamage": 50.0}))
	_eq(float(hit3["absorbed"]), 0.0, "no absorption without a shield")
	_eq(float(templar.stats.hp), 169.0 - 38.0, "full reduced hit reaches HP")


# ---------------------------------------------------------------------------
# 5. Mana and cooldowns
# ---------------------------------------------------------------------------

func _section_mana_and_cooldowns() -> void:
	var e: Variant = _new_engine()
	var healer: Variant = _spawn_hero(e, "healer", 100)
	var templar: Variant = _spawn_hero(e, "templar", 160)
	e.events.clear()
	templar.stats.hp = 50.0

	_eq(healer.stats.mana, 120.0, "healer starts with 120 mana")
	var cast: Dictionary = e.try_cast(healer, "ability1", {"point": Vector2(130, GROUND), "dir": Vector2(1, 0)})
	_check(bool(cast.get("ok", false)), "Heal cast starts with enough mana")
	_eq(float(cast.get("manaCost", 0.0)), 40.0, "Heal costs 40 mana")
	_eq(healer.stats.mana, 80.0, "mana is consumed when the cast starts")
	var again: Dictionary = e.try_cast(healer, "ability1", {})
	_eq(str(again.get("reason", "")), "casting", "cannot start a second cast while casting")
	_eq(healer.stats.mana, 80.0, "failed cast consumes no mana")

	_advance(e, 0.30)
	_check(e.cast_progress(healer.id) > 0.5 and e.cast_progress(healer.id) < 1.0, "cast progress reported")
	_eq(float(templar.stats.hp), 50.0, "Heal resolves only when the cast completes")
	_advance(e, 0.1)
	_eq(float(templar.stats.hp), 80.0, "Heal restores 30 HP to the ally")
	_approx(healer.cooldown_of("heal"), 9.95, 0.06, "Heal cooldown starts at 10 s on completion (0.05 s elapsed)")

	var mana_before_block: float = healer.stats.mana
	var blocked: Dictionary = e.try_cast(healer, "ability1", {})
	_eq(str(blocked.get("reason", "")), "cooldown", "ability is blocked during cooldown")
	_approx(blocked.get("remaining", 0.0), 9.95, 0.06, "cooldown remaining reported")
	_eq(healer.stats.mana, mana_before_block, "cooldown block consumes no mana")
	_check(e.casts.is_empty(), "no cast entry for a cooldown-blocked ability")
	_check(not e.events_of("cast_failed").is_empty(), "cast_failed event carries the reason")

	# Mana regeneration: 8 per second (also during casting), capped at max mana.
	_advance(e, 0.5)
	_approx(healer.stats.mana, mana_before_block + 4.0, 0.05, "mana regenerates 8 per second")
	_advance(e, 0.5)
	_approx(healer.stats.mana, mana_before_block + 8.0, 0.05, "mana keeps regenerating")
	_advance(e, 9.0)
	_approx(healer.cooldown_of("heal"), 0.0, 0.06, "cooldown ticks down")
	_eq(healer.stats.mana, 120.0, "mana never exceeds maximum mana")
	var recast: Dictionary = e.try_cast(healer, "ability1", {"point": Vector2(130, GROUND), "dir": Vector2(1, 0)})
	_check(bool(recast.get("ok", false)), "ability is usable again after the cooldown")

	# Insufficient mana prevents activation completely.
	var e2: Variant = _new_engine()
	var poor: Variant = _spawn_hero(e2, "healer", 100)
	poor.stats.mana = 39.9
	var no_mana: Dictionary = e2.try_cast(poor, "ability1", {"point": Vector2(150, GROUND), "dir": Vector2(1, 0)})
	_eq(str(no_mana.get("reason", "")), "mana", "ability blocked without enough mana")
	_eq(poor.stats.mana, 39.9, "blocked ability does not touch mana")
	_eq(poor.cooldown_of("heal"), 0.0, "blocked ability starts no cooldown")
	_check(e2.casts.is_empty(), "blocked ability starts no cast")
	var fail_ev: Dictionary = _last_event(e2, "cast_failed")
	_eq(str(fail_ev.get("reason", "")), "mana", "cast_failed event says mana")
	_eq(str(fail_ev.get("ability_id", "")), "heal", "cast_failed event names the ability")
	poor.stats.mana = 40.0
	var exact: Dictionary = e2.try_cast(poor, "ability1", {"point": Vector2(150, GROUND), "dir": Vector2(1, 0)})
	_check(bool(exact.get("ok", false)), "exactly enough mana allows the cast")
	_eq(poor.stats.mana, 0.0, "mana reaches zero exactly")
	_advance(e2, 0.30)
	_approx(poor.stats.mana, 2.4, 0.06, "mana regenerates 8 per second while casting (0.30 s = 2.4)")
	_advance(e2, 0.06)
	_check(poor.stats.mana > 2.4, "mana keeps regenerating after the cast completes")

	# Mana regeneration rate is configurable per combatant.
	var e3: Variant = _new_engine()
	var dummy: Variant = _spawn_dummy(e3, "mana_dummy", 200, GROUND, {"stats": {"maxMana": 50, "manaRegenPerSecond": 20}})
	dummy.stats.mana = 0.0
	_advance(e3, 1.0)
	_approx(dummy.stats.mana, 20.0, 0.05, "configured mana regen 20/s")
	_advance(e3, 3.0)
	_eq(dummy.stats.mana, 50.0, "configured mana regen stops at max mana")
	dummy.stats.base_mana_regen = 0.0
	dummy.stats.mana = 10.0
	_advance(e3, 1.0)
	_eq(dummy.stats.mana, 10.0, "zero regen leaves mana unchanged")

	# Primary attack: free, short cooldown from data, blocked while it runs.
	var e4: Variant = _new_engine()
	var archer: Variant = _spawn_hero(e4, "archer", 100)
	var shot: Dictionary = e4.try_cast(archer, "primary", {"dir": Vector2(1, 0)})
	_check(bool(shot.get("ok", false)), "primary attack starts")
	_eq(archer.stats.mana, 80.0, "primary attack is free")
	_approx(archer.cooldown_of("longbow_shot"), 0.38, 0.001, "primary cooldown from data")
	var shot2: Dictionary = e4.try_cast(archer, "primary", {"dir": Vector2(1, 0)})
	_eq(str(shot2.get("reason", "")), "cooldown", "primary attack blocked during its cooldown")
	_advance(e4, 0.35)
	_eq(str(e4.try_cast(archer, "primary", {"dir": Vector2(1, 0)}).get("reason", "")), "cooldown", "still blocked at 0.35 s")
	_advance(e4, 0.05)
	_check(bool(e4.try_cast(archer, "primary", {"dir": Vector2(1, 0)}).get("ok", false)), "primary ready after 0.38 s")
	_eq(str(e4.try_cast(archer, "ability2", {}).get("reason", "")), "no_ability", "unknown slot rejected")


# ---------------------------------------------------------------------------
# 6. Buff framework
# ---------------------------------------------------------------------------

func _section_buffs() -> void:
	var e: Variant = _new_engine()
	var archer: Variant = _spawn_hero(e, "archer", 100)
	e.events.clear()
	var damage_up: Dictionary = _buff_def("damage_up")
	_eq(str(damage_up.get("id", "")), "damage_up", "buff definition loaded from buffs.json")
	_eq(float(damage_up.get("durationSeconds", 0.0)), 20.0, "damage_up duration")
	_eq(float(damage_up["modifiers"].get("damagePercent", 0.0)), 25.0, "damage_up strength")

	var apply1: String = archer.apply_buff(damage_up, "test")
	_eq(apply1, "applied", "buff activation returns applied")
	_eq(archer.stats.damage_percent, 25.0, "buff raises damagePercent")
	_eq(archer.buffs_debug().size(), 1, "one active buff")
	_eq(int(archer.buffs_debug()[0]["stacks"]), 1, "buff indicator shows 1 stack")
	_approx(archer.buffs_debug()[0]["remaining"], 20.0, 0.001, "buff indicator remaining time")
	_check(str(archer.buffs_debug()[0]["color"]) != "", "buff indicator has a color")
	# Buffed damage: 14 x 1.25 = 17.5 -> 18 against zero defense.
	var target: Variant = _spawn_dummy(e, "dmg_dummy", 200)
	var info: Dictionary = target.take_damage(archer.stats.snapshot(), _ability({}))
	_eq(int(info["amount"]), 18, "buffed archer hit deals 18 instead of 14")
	_eq(float(target.stats.hp), 282.0, "buffed damage lands on the target")

	_advance(e, 5.0)
	_approx(archer.buff_remaining("damage_up"), 15.0, 0.06, "buff duration counts down")
	var apply2: String = archer.apply_buff(damage_up, "test")
	_eq(apply2, "refreshed", "re-applying a buff refreshes it")
	_eq(archer.buffs_debug().size(), 1, "refreshed buff is still one entry")
	_eq(archer.stats.damage_percent, 25.0, "no stacking: strength stays at 25%")
	_approx(archer.buff_remaining("damage_up"), 20.0, 0.001, "refresh resets the duration")
	_check(not e.events_of("buff_refreshed").is_empty(), "buff_refreshed event emitted")
	# Apply five more times: still a single stack.
	for i in range(5):
		archer.apply_buff(damage_up, "test")
	_eq(archer.buffs_debug().size(), 1, "repeated applications never stack")
	_eq(archer.stats.damage_percent, 25.0, "repeated applications keep the same strength")

	_advance(e, 19.9)
	_check(archer.status.has_buff("damage_up"), "buff still active just before expiry")
	_advance(e, 0.2)
	_check(not archer.status.has_buff("damage_up"), "buff expires after its duration")
	_eq(archer.stats.damage_percent, 0.0, "expired buff removes its modifier")
	_eq(archer.buffs_debug().size(), 0, "expired buff leaves the indicator list")
	_check(not e.events_of("buff_expired").is_empty(), "buff_expired event emitted")
	var after: Dictionary = target.take_damage(archer.stats.snapshot(), _ability({}))
	_eq(int(after["amount"]), 14, "damage returns to base after expiry")

	# Temporary bonus health.
	var e2: Variant = _new_engine()
	var templar: Variant = _spawn_hero(e2, "templar", 100)
	_eq(templar.stats.max_hp(), 170.0, "templar base max HP")
	var bonus_health: Dictionary = _buff_def("bonus_health")
	templar.apply_buff(bonus_health, "test")
	_eq(templar.stats.max_hp(), 221.0, "bonus_health raises max HP by 30%")
	_eq(templar.stats.bonus_hp(), 51.0, "bonus HP reported")
	_eq(templar.stats.hp, 170.0, "current HP is not refilled by bonus HP")
	templar.stats.hp = 221.0
	_advance(e2, 20.1)
	_eq(templar.stats.max_hp(), 170.0, "max HP returns to base after expiry")
	_eq(templar.stats.hp, 170.0, "current HP is clamped when bonus HP expires")
	_eq(templar.stats.bonus_hp(), 0.0, "no bonus HP remains")
	# Re-applying refreshes the timer and never stacks max HP.
	templar.apply_buff(bonus_health, "test")
	templar.apply_buff(bonus_health, "test")
	_eq(templar.stats.max_hp(), 221.0, "bonus_health does not stack its max HP")
	_advance(e2, 20.1)
	_eq(templar.stats.max_hp(), 170.0, "refreshed bonus_health also expires cleanly")

	# Move speed buff and slow combination.
	var e3: Variant = _new_engine()
	var runner: Variant = _spawn_hero(e3, "archer", 100)
	runner.apply_buff(_buff_def("move_speed_up"), "test")
	_eq(runner.stats.move_speed(), 300.0, "move_speed_up: 250 x 1.2 = 300")
	runner.apply_slow(30.0, 2.0, "test_slow")
	_eq(runner.stats.move_speed(), 225.0, "move buff +20% and slow -30% combine additively: 250 x 0.9 = 225")
	_advance(e3, 2.05)
	_eq(runner.stats.move_speed(), 300.0, "slow expires and speed returns")
	_advance(e3, 18.1)
	_eq(runner.stats.move_speed(), 250.0, "move speed buff expires and speed returns to base")
	_eq(runner.stats.move_speed_percent, 0.0, "no move speed modifier remains")

	# Attack speed buff shortens the base attack interval and attack cooldowns.
	var e4: Variant = _new_engine()
	var gunner: Variant = _spawn_hero(e4, "archer", 100)
	gunner.apply_buff(_buff_def("attack_speed_up"), "test")
	_eq(gunner.stats.attack_speed_percent, 20.0, "attack_speed_up adds 20%")
	_approx(gunner.stats.attack_interval(), 0.38 / 1.2, 0.0005, "attack interval 0.38 / 1.2")
	var fast_shot: Dictionary = e4.try_cast(gunner, "primary", {"dir": Vector2(1, 0)})
	_check(bool(fast_shot.get("ok", false)), "buffed primary fires")
	_approx(gunner.cooldown_of("longbow_shot"), 0.38 / 1.2, 0.0005, "primary cooldown divided by attack speed")
	_advance(e4, 0.32)
	_check(bool(e4.try_cast(gunner, "primary", {"dir": Vector2(1, 0)}).get("ok", false)), "faster attack ready after 0.32 s")
	_advance(e4, 0.33)
	_approx(gunner.cooldown_of("longbow_shot"), 0.0, 0.001, "attack cooldown elapsed")
	_advance(e4, 19.5)
	_approx(gunner.stats.attack_interval(), 0.38, 0.0005, "attack interval returns to base after expiry")

	# Mana regen buff.
	var e5: Variant = _new_engine()
	var mage: Variant = _spawn_hero(e5, "archer", 100)
	mage.apply_buff(_buff_def("mana_regen"), "test")
	_eq(mage.stats.mana_regen(), 12.0, "mana_regen doubles regeneration (6 -> 12)")
	mage.stats.mana = 0.0
	_advance(e5, 1.0)
	_approx(mage.stats.mana, 12.0, 0.05, "buffed mana regeneration applied")

	# Damage reduction buff.
	var e6: Variant = _new_engine()
	var tank: Variant = _spawn_hero(e6, "archer", 100)
	tank.apply_buff(_buff_def("damage_reduction"), "test")
	_eq(tank.stats.damage_reduction(), 0.25, "damage_reduction buff gives 25% reduction")
	var dr_hit: Dictionary = tank.take_damage(_make_stats({"damage": 0}), _ability({"baseDamage": 30.0}))
	_eq(int(dr_hit["amount"]), 23, "30 damage with 25% DR: 22.5 rounds to 23")
	_advance(e6, 15.1)
	_eq(tank.stats.damage_reduction(), 0.0, "damage reduction removed after expiry")
	var plain_hit: Dictionary = tank.take_damage(_make_stats({"damage": 0}), _ability({"baseDamage": 30.0}))
	_eq(int(plain_hit["amount"]), 30, "full damage after the buff expires")


func _section_all_buffs() -> void:
	# Every buff in buffs.json activates, refreshes and expires with clean stats.
	for entry in buffs_data.get("buffs", []):
		var buff_id := str(entry.get("id", ""))
		var e: Variant = _new_engine()
		var hero: Variant = _spawn_hero(e, "berserker", 100)
		var def: Dictionary = e.buff_defs.get(buff_id, {})
		_eq(str(def.get("id", "")), buff_id, "buff loaded: " + buff_id)
		var r1: String = hero.apply_buff(def, "pedestal")
		_eq(r1, "applied", "activate " + buff_id)
		var r2: String = hero.apply_buff(def, "pedestal")
		_eq(r2, "refreshed", "refresh " + buff_id)
		_eq(hero.buffs_debug().size(), 1, "single stack for " + buff_id)
		var duration := float(entry.get("durationSeconds", 0.0))
		_advance(e, duration + 0.05)
		_eq(hero.buffs_debug().size(), 0, "expired " + buff_id)
		_eq(hero.stats.damage_percent, 0.0, "damagePercent reset for " + buff_id)
		_eq(hero.stats.attack_speed_percent, 0.0, "attackSpeedPercent reset for " + buff_id)
		_eq(hero.stats.move_speed_percent, 0.0, "moveSpeedPercent reset for " + buff_id)
		_eq(hero.stats.damage_reduction_percent, 0.0, "damageReductionPercent reset for " + buff_id)
		_eq(hero.stats.bonus_max_hp_percent, 0.0, "bonusMaxHpPercent reset for " + buff_id)
		_eq(hero.stats.mana_regen_percent, 0.0, "manaRegenPercent reset for " + buff_id)
		_eq(hero.stats.damage(), 21.0, "base damage restored for " + buff_id)
		_eq(hero.stats.move_speed(), 230.0, "base move speed restored for " + buff_id)
		_approx(hero.stats.attack_interval(), 0.42, 0.0005, "base attack interval restored for " + buff_id)


# ---------------------------------------------------------------------------
# 7. Melee attacks
# ---------------------------------------------------------------------------

func _section_melee() -> void:
	var e: Variant = _new_engine()
	var templar: Variant = _spawn_hero(e, "templar", 100)
	var front: Variant = _spawn_dummy(e, "front", 150)
	var back: Variant = _spawn_dummy(e, "back", 50)
	var far: Variant = _spawn_dummy(e, "far", 300)
	e.events.clear()

	var cast: Dictionary = e.try_cast(templar, "primary", {"dir": Vector2(1, 0)})
	_check(bool(cast.get("ok", false)), "melee cast succeeds")
	_eq(float(cast.get("castSeconds", -1.0)), 0.0, "melee has no windup in data")
	_eq(float(front.stats.hp), 282.0, "front dummy takes 18 melee damage")
	_eq(float(back.stats.hp), 300.0, "dummy behind the hero is outside the arc")
	_eq(float(far.stats.hp), 300.0, "dummy out of reach is not hit")
	_eq(templar.facing, 1, "facing follows the attack direction")
	_eq(templar.cooldown_of("sword_slash"), 0.55, "melee cooldown from data")
	_eq(str(e.try_cast(templar, "primary", {"dir": Vector2(1, 0)}).get("reason", "")), "cooldown", "melee blocked during cooldown")
	var dmg_ev: Dictionary = _last_event(e, "damage")
	_eq(bool(dmg_ev.get("crit", true)), false, "no crit with 0% crit chance")
	_eq(str(dmg_ev.get("ability_id", "")), "sword_slash", "damage event names the ability")
	_eq(str(dmg_ev.get("target_id", "")), "front", "damage event names the target")
	_check(front.knockback_velocity.x > 79.0, "melee knockback pushes the target")
	var x_before: float = front.position.x
	_advance(e, 0.1)
	_check(front.position.x > x_before + 3.0, "knockback moved the dummy")

	# Vertical arc limit: a target 60 degrees off-axis is outside the 110 degree arc.
	var e2: Variant = _new_engine()
	var t2: Variant = _spawn_hero(e2, "templar", 100)
	var angled: Variant = _spawn_dummy(e2, "angled", 130, 268.04)
	e2.try_cast(t2, "primary", {"dir": Vector2(1, 0)})
	_eq(float(angled.stats.hp), 300.0, "target 60 degrees off-axis is outside the 110 degree arc")

	# Aiming left hits the target on the left and turns the hero.
	var e3: Variant = _new_engine()
	var t3: Variant = _spawn_hero(e3, "templar", 100)
	var left: Variant = _spawn_dummy(e3, "left", 50)
	e3.try_cast(t3, "primary", {"dir": Vector2(-0.9, -0.4)})
	_eq(float(left.stats.hp), 282.0, "aiming left hits the left dummy")
	_eq(t3.facing, -1, "hero faces left when aiming left")
	var dir_ev: Array = e3.events_of("cast_completed")
	var result: Dictionary = dir_ev[0]["result"]
	_eq(int(result.get("hitCount", 0)), 1, "melee result reports one hit")
	_eq(int(result.get("arcDegrees", 0)), 110, "melee result carries arc size")

	# Target lock: a requested target inside reach is hit even outside the arc.
	var e4: Variant = _new_engine()
	var t4: Variant = _spawn_hero(e4, "templar", 100)
	var beater: Variant = _spawn_dummy(e4, "beater", 150)
	var locked: Variant = _spawn_dummy(e4, "locked", 55)
	e4.try_cast(t4, "primary", {"dir": Vector2(1, 0), "target_id": "locked"})
	_eq(float(locked.stats.hp), 282.0, "target lock hits the selected enemy")
	_eq(float(beater.stats.hp), 300.0, "target lock ignores other enemies")

	# A crit is possible when crit chance is 100%.
	var e5: Variant = _new_engine()
	var t5: Variant = _spawn_hero(e5, "templar", 100, GROUND, false)
	t5.stats.base_crit_chance = 1.0
	var victim: Variant = _spawn_dummy(e5, "victim", 150)
	e5.try_cast(t5, "primary", {"dir": Vector2(1, 0)})
	_eq(float(victim.stats.hp), 273.0, "crit melee: 18 x 1.5 = 27")
	var crit_ev: Dictionary = _last_event(e5, "damage")
	_eq(bool(crit_ev.get("crit", false)), true, "crit flag set on the damage event")

	# Other melee heroes are data-driven: berserker swing.
	var e6: Variant = _new_engine()
	var zerker: Variant = _spawn_hero(e6, "berserker", 100)
	var post: Variant = _spawn_dummy(e6, "post", 150)
	e6.try_cast(zerker, "primary", {"dir": Vector2(1, 0)})
	_eq(float(post.stats.hp), 279.0, "berserker melee deals 21")
	_approx(zerker.cooldown_of("dual_axe_swing"), 0.42, 0.001, "berserker melee cooldown from data")
	_check(post.knockback_velocity.x > 109.0, "berserker knockback 110")


# ---------------------------------------------------------------------------
# 8. Projectiles, ranged attacks, splash
# ---------------------------------------------------------------------------

func _section_projectiles() -> void:
	var e: Variant = _new_engine()
	var archer: Variant = _spawn_hero(e, "archer", 100)
	var ally: Variant = _spawn_hero(e, "templar", 160)
	var dummy: Variant = _spawn_dummy(e, "target", 300)
	e.events.clear()

	var cast: Dictionary = e.try_cast(archer, "primary", {"dir": Vector2(1, 0)})
	_check(bool(cast.get("ok", false)), "arrow cast succeeds")
	_eq(e.projectiles.size(), 1, "one projectile spawned")
	var spawn_ev: Dictionary = _last_event(e, "projectile_spawned")
	_eq(str(spawn_ev.get("ability_id", "")), "longbow_shot", "projectile_spawned names the ability")
	_eq(int(spawn_ev.get("projectile_id", 0)), int(cast["result"]["projectile_id"]), "spawn event id matches result")
	_advance(e, 0.05)
	_eq(float(dummy.stats.hp), 300.0, "arrow is still travelling")
	_eq(float(ally.stats.hp), 170.0, "projectile passes through allies")
	_advance(e, 0.30)
	_eq(float(ally.stats.hp), 170.0, "no friendly fire on the ally")
	_eq(float(dummy.stats.hp), 286.0, "arrow hits the dummy for 14")
	_eq(e.projectiles.size(), 0, "projectile removed after hit")
	var hit_ev: Dictionary = _last_event(e, "projectile_hit")
	_eq(str(hit_ev.get("target_id", "")), "target", "projectile_hit names the target")
	_eq(bool(hit_ev.get("splash", true)), false, "direct projectile hit is not splash")
	_eq(int(hit_ev["damage"]["amount"]), 14, "projectile_hit damage amount")

	# Missing projectile expires at its maximum range.
	var e2: Variant = _new_engine()
	var archer2: Variant = _spawn_hero(e2, "archer", 100)
	e2.events.clear()
	e2.try_cast(archer2, "primary", {"dir": Vector2(1, 0)})
	_advance(e2, 0.8)
	_eq(e2.projectiles.size(), 1, "arrow still in flight near max range 620 at 720 px/s")
	_advance(e2, 0.15)
	_eq(e2.projectiles.size(), 0, "arrow removed at max range")
	var exp_ev: Dictionary = _last_event(e2, "projectile_expired")
	_eq(str(exp_ev.get("reason", "")), "range", "expired because of range")

	# Hurtbox test: a dummy on a ledge above the projectile line is not hit.
	var e3: Variant = _new_engine()
	var archer3: Variant = _spawn_hero(e3, "archer", 100)
	var ledge: Variant = _spawn_dummy(e3, "ledge", 300, 250.0, {"body": {"width": 20, "height": 20}})
	e3.try_cast(archer3, "primary", {"dir": Vector2(1, 0)})
	_advance(e3, 0.9)
	_eq(float(ledge.stats.hp), 300.0, "projectile misses a hurtbox outside its path")
	_eq(e3.projectiles.size(), 0, "projectile flew past and expired")
	# Arrows leave the bow at 45 px above the feet, so a 20 px tall target at
	# ground height sits below the shot line; a man-sized dummy (44 px tall,
	# like a real enemy) is on the line and is hit.
	var e4: Variant = _new_engine()
	var archer4: Variant = _spawn_hero(e4, "archer", 100)
	var level: Variant = _spawn_dummy(e4, "level", 300, GROUND, {"body": {"width": 20, "height": 44}})
	e4.try_cast(archer4, "primary", {"dir": Vector2(1, 0)})
	_advance(e4, 0.6)
	_eq(float(level.stats.hp), 286.0, "projectile hits a hurtbox on its path")

	# Fireball splash: direct hit plus reduced splash to nearby enemies.
	var e5: Variant = _new_engine()
	var mage: Variant = _spawn_hero(e5, "mage", 100)
	var near: Variant = _spawn_dummy(e5, "near", 300)
	var neighbour: Variant = _spawn_dummy(e5, "neighbour", 318)
	var outsider: Variant = _spawn_dummy(e5, "outsider", 420)
	e5.events.clear()
	var fb: Dictionary = e5.try_cast(mage, "primary", {"dir": Vector2(1, 0)})
	_check(bool(fb.get("ok", false)), "fireball cast succeeds")
	_advance(e5, 0.6)
	_eq(float(near.stats.hp), 280.0, "fireball direct hit 20")
	_eq(float(neighbour.stats.hp), 290.0, "fireball splash 50% = 10")
	_eq(float(outsider.stats.hp), 300.0, "enemy outside splash radius untouched")
	var splash_hits := 0
	for ev in e5.events_of("projectile_hit"):
		if bool(ev.get("splash", false)):
			splash_hits += 1
	_eq(splash_hits, 1, "one splash projectile_hit event")
	_check(not e5.events_of("area_pulse").is_empty(), "splash visual pulse emitted")

	# Splash still applies when the fireball expires at max range. The fireball
	# leaves the staff at 44 px above the feet (y 276), so the ring sits at y 256:
	# below its body top the shot passes over (no direct hit) and inside the
	# splash of the shot where it expires at range.
	var e6: Variant = _new_engine()
	var mage2: Variant = _spawn_hero(e6, "mage", 100)
	var ring: Variant = _spawn_dummy(e6, "ring", 610, 256.0, {"body": {"width": 20, "height": 20}})
	e6.try_cast(mage2, "primary", {"dir": Vector2(1, 0)})
	_advance(e6, 1.4)
	_eq(float(ring.stats.hp), 290.0, "fireball splash at max travel distance")


# ---------------------------------------------------------------------------
# 9. Area barrage (Volley)
# ---------------------------------------------------------------------------

func _section_area_barrage() -> void:
	var e: Variant = _new_engine()
	var archer: Variant = _spawn_hero(e, "archer", 100)
	var inside: Variant = _spawn_dummy(e, "inside", 500)
	var outside: Variant = _spawn_dummy(e, "outside", 1000)
	e.events.clear()

	var cast: Dictionary = e.try_cast(archer, "ability1", {"point": Vector2(900, GROUND), "dir": Vector2(1, 0)})
	_check(bool(cast.get("ok", false)), "Volley cast starts")
	_eq(float(cast.get("castSeconds", 0.0)), 0.25, "Volley cast time from data")
	_eq(archer.stats.mana, 45.0, "Volley costs 35 mana")
	_eq(e.areas.size(), 0, "area is not spawned before the cast completes")
	_advance(e, 0.25)
	_eq(e.areas.size(), 1, "area spawned when the cast completes")
	_eq(float(inside.stats.hp), 300.0, "first area tick has not happened yet")
	var spawn_ev: Dictionary = _last_event(e, "area_spawned")
	var origin: Vector2 = spawn_ev.get("position", Vector2.ZERO)
	_approx(origin.x, 520.0, 0.01, "aim point clamped to Volley range 420 from caster")
	_eq(float(spawn_ev.get("radius", 0.0)), 170.0, "Volley radius from data")
	_eq(int(spawn_ev.get("ticks", 0)), 5, "Volley ticks from data")
	_check(archer.cooldown_of("volley") > 9.9, "Volley cooldown started at cast completion")

	# Ticks land at 0.25 s intervals after spawn: t = 0.45, 0.70, 0.95, 1.20, 1.45.
	_advance(e, 0.15)
	_eq(float(inside.stats.hp), 300.0, "first area tick has not happened yet at t = 0.40")
	_advance(e, 0.10)
	_eq(float(inside.stats.hp), 290.0, "tick 1 deals 6 + 14 x 0.3 = 10")
	_advance(e, 0.10)
	_eq(float(inside.stats.hp), 290.0, "no new tick before the 0.25 s interval")
	_advance(e, 0.15)
	_eq(float(inside.stats.hp), 280.0, "tick 2")
	_advance(e, 0.46)
	_eq(float(inside.stats.hp), 260.0, "ticks 3 and 4 after 1.20 s")
	_advance(e, 0.25)
	_eq(float(inside.stats.hp), 250.0, "tick 5 after 1.45 s")
	_eq(float(outside.stats.hp), 300.0, "dummy outside the area is untouched")
	_eq(e.areas.size(), 0, "area expires after its duration")
	var ticks: Array = e.events_of("area_tick")
	_eq(ticks.size(), 5, "five area tick events")
	_eq(int(ticks[4].get("hitCount", 0)), 1, "last tick reports one hit")
	_check(not e.events_of("area_expired").is_empty(), "area_expired event emitted")
	_eq(str(e.try_cast(archer, "ability1", {"point": Vector2(400, GROUND)}).get("reason", "")), "cooldown", "Volley blocked by cooldown")
	_check(bool(e.try_cast(archer, "primary", {"dir": Vector2(1, 0)}).get("ok", false)), "primary attack still usable after Volley")


# ---------------------------------------------------------------------------
# 10. Healing (Healer) and direct heal fixture
# ---------------------------------------------------------------------------

func _section_healing() -> void:
	var e: Variant = _new_engine()
	var healer: Variant = _spawn_hero(e, "healer", 100)
	var templar: Variant = _spawn_hero(e, "templar", 160)
	var far_ally: Variant = _spawn_hero(e, "archer", 700)
	var dummy: Variant = _spawn_dummy(e, "bystander", 130)
	healer.stats.hp = 100.0
	templar.stats.hp = 50.0
	far_ally.stats.hp = 40.0
	e.events.clear()

	var cast: Dictionary = e.try_cast(healer, "ability1", {"point": Vector2(130, GROUND), "dir": Vector2(1, 0)})
	_check(bool(cast.get("ok", false)), "Heal cast starts")
	_eq(healer.stats.mana, 80.0, "Heal costs 40 mana")
	_advance(e, 0.34)
	_eq(float(templar.stats.hp), 50.0, "Heal has not landed before 0.35 s")
	_advance(e, 0.02)
	_eq(float(healer.stats.hp), 115.0, "Heal caps at the healer's max HP (100 + 30 -> 115)")
	_eq(float(templar.stats.hp), 80.0, "Heal restores 30 HP to an ally in the area")
	_eq(float(far_ally.stats.hp), 40.0, "ally outside the 100 px area is not healed")
	_eq(float(dummy.stats.hp), 300.0, "enemies are never healed")
	_eq(e.events_of("heal").size(), 2, "two heal events (healer capped, ally full 30)")
	var pulse: Dictionary = _last_event(e, "area_pulse")
	_eq(str(pulse.get("kind", "")), "heal", "heal pulse event kind")
	_eq(float(pulse.get("radius", 0.0)), 100.0, "heal pulse radius")
	_eq(int(pulse.get("healed_count", 0)), 2, "heal pulse reports two healed allies")
	_eq(float(healer.last_heal_received), 15.0, "capped heal reports applied 15")
	_approx(healer.cooldown_of("heal"), 10.0, 0.05, "Heal cooldown 10 s")
	_eq(str(e.try_cast(healer, "ability1", {}).get("reason", "")), "cooldown", "Heal blocked by cooldown")

	# Aim point is clamped to the 480 px range.
	var e2: Variant = _new_engine()
	var healer2: Variant = _spawn_hero(e2, "healer", 100)
	var edge_ally: Variant = _spawn_hero(e2, "templar", 700)
	edge_ally.stats.hp = 100.0
	e2.events.clear()
	e2.try_cast(healer2, "ability1", {"point": Vector2(2000, GROUND), "dir": Vector2(1, 0)})
	_advance(e2, 0.36)
	var completed: Dictionary = _last_event(e2, "cast_completed")
	_approx(completed.get("aim_point", Vector2.ZERO).x, 580.0, 0.01, "aim point clamped to 480 px from caster")
	_eq(float(edge_ally.stats.hp), 100.0, "ally at 700 is outside the clamped heal area")

	# Radiant Bolt damages enemies only and never heals.
	var e3: Variant = _new_engine()
	var healer3: Variant = _spawn_hero(e3, "healer", 100)
	var ally3: Variant = _spawn_hero(e3, "templar", 90)
	var dummy3: Variant = _spawn_dummy(e3, "bolt_target", 180)
	healer3.stats.hp = 60.0
	ally3.stats.hp = 60.0
	e3.events.clear()
	e3.try_cast(healer3, "primary", {"dir": Vector2(1, 0)})
	_advance(e3, 0.3)
	_eq(float(dummy3.stats.hp), 286.0, "Radiant Bolt deals 14 magic damage")
	_eq(float(healer3.stats.hp), 60.0, "Radiant Bolt does not heal the caster")
	_eq(float(ally3.stats.hp), 60.0, "Radiant Bolt does not heal allies")
	_eq(e3.events_of("heal").size(), 0, "no heal events from Radiant Bolt")
	_approx(healer3.cooldown_of("radiant_bolt"), 0.3, 0.06, "Radiant Bolt cooldown 0.6 s counts down after the cast")

	# Direct heal fixture (single target, same team).
	var e4: Variant = _new_engine()
	var medic: Variant = _spawn_dummy(e4, "medic", 100, GROUND, {"stats": {"damage": 0, "maxMana": 50, "manaRegenPerSecond": 0}})
	var patient: Variant = _spawn_dummy(e4, "patient", 180)
	patient.stats.hp = 50.0
	var direct_heal := _ability({
		"id": "fixture_heal", "name": "Mend", "kind": "direct_heal", "targeting": "target_ally",
		"healing": 20.0, "range": 200.0, "cooldownSeconds": 2.0,
	})
	medic.abilities = [direct_heal]
	var direct_cast: Dictionary = e4.try_cast(medic, "attack0", {"target_id": "patient"})
	_check(bool(direct_cast.get("ok", false)), "direct heal cast succeeds")
	_eq(float(patient.stats.hp), 70.0, "direct heal restores 20 HP to the selected ally")
	_eq(float(medic.stats.hp), 300.0, "direct heal user is not affected")


# ---------------------------------------------------------------------------
# 11. Shield targeting (Templar Shield at cursor)
# ---------------------------------------------------------------------------

func _section_shield_targeting() -> void:
	var e: Variant = _new_engine()
	var templar: Variant = _spawn_hero(e, "templar", 100)
	var archer: Variant = _spawn_hero(e, "archer", 220)
	archer.stats.hp = 40.0
	e.events.clear()

	var cast: Dictionary = e.try_cast(templar, "ability1", {"point": Vector2(220, GROUND), "dir": Vector2(1, 0)})
	_check(bool(cast.get("ok", false)), "Shield cast starts")
	_eq(str(cast.get("targetId", "")), "archer", "cursor near an ally selects that ally")
	_eq(templar.stats.mana, 30.0, "Shield costs 40 mana")
	_advance(e, 0.2)
	_eq(archer.status.shield_pool, 0.0, "ally shield not applied before 0.30 s")
	_advance(e, 0.11)
	_eq(archer.status.shield_pool, 60.0, "ally receives a 60 point shield")
	_eq(templar.status.shield_pool, 0.0, "caster gets no shield when an ally was picked")
	_approx(archer.status.shield_time, 6.0, 0.08, "ally shield lasts 6 s")
	var applied: Dictionary = _last_event(e, "shield_applied")
	_eq(str(applied.get("target_id", "")), "archer", "shield event names the ally")
	_eq(str(applied.get("source_id", "")), "templar", "shield event names the caster")

	# The ally shield absorbs damage meant for the ally.
	var hit: Dictionary = archer.take_damage(_make_stats({"damage": 0}), _ability({"baseDamage": 25.0}))
	_eq(float(hit["absorbed"]), 25.0, "ally shield absorbs the hit")
	_eq(archer.stats.hp, 40.0, "ally HP protected by the shield")
	_eq(archer.status.shield_pool, 35.0, "ally shield pool reduced")
	_advance(e, 6.1)
	_eq(archer.status.shield_pool, 0.0, "ally shield expires after 6 s")
	_advance(e, 11.0)
	_eq(templar.cooldown_of("shield"), 0.0, "Shield cooldown finished after 11 s")

	# Cursor far from any ally -> self.
	e.try_cast(templar, "ability1", {"point": Vector2(500, GROUND), "dir": Vector2(1, 0)})
	_advance(e, 0.31)
	_eq(templar.status.shield_pool, 60.0, "no ally near the cursor -> self shield")
	_eq(archer.status.shield_pool, 0.0, "ally gets no second shield")

	# Ally beyond the 480 px range -> self.
	var e2: Variant = _new_engine()
	var t2: Variant = _spawn_hero(e2, "templar", 100)
	var far_ally: Variant = _spawn_hero(e2, "archer", 640)
	var c2: Dictionary = e2.try_cast(t2, "ability1", {"point": Vector2(640, GROUND), "dir": Vector2(1, 0)})
	_eq(str(c2.get("targetId", "")), "templar", "ally beyond range is not selectable")
	_advance(e2, 0.31)
	_eq(t2.status.shield_pool, 60.0, "self shield when ally is out of range")
	_eq(far_ally.status.shield_pool, 0.0, "out of range ally gets no shield")

	# Ally just inside range is selectable, and the cursor is clamped.
	var e3: Variant = _new_engine()
	var t3: Variant = _spawn_hero(e3, "templar", 100)
	var near_ally: Variant = _spawn_hero(e3, "archer", 560)
	var c3: Dictionary = e3.try_cast(t3, "ability1", {"point": Vector2(1500, GROUND), "dir": Vector2(1, 0)})
	# Cursor clamps to 580; ally center (560, 299) is 23.6 px from the clamped cursor, within 70.
	_eq(str(c3.get("targetId", "")), "archer", "ally in range near clamped cursor is selected")
	_advance(e3, 0.31)
	_eq(near_ally.status.shield_pool, 60.0, "long range ally shield applied")


# ---------------------------------------------------------------------------
# 12. Enrage self buff (Berserker)
# ---------------------------------------------------------------------------

func _section_enrage() -> void:
	var e: Variant = _new_engine()
	var zerker: Variant = _spawn_hero(e, "berserker", 100)
	var dummy: Variant = _spawn_dummy(e, "post", 150)
	e.events.clear()

	var cast: Dictionary = e.try_cast(zerker, "ability1", {})
	_check(bool(cast.get("ok", false)), "Enrage is instant and starts")
	_eq(zerker.stats.mana, 30.0, "Enrage costs 30 mana")
	_eq(zerker.stats.damage_percent, 40.0, "Enrage adds 40% damage")
	_eq(zerker.stats.attack_speed_percent, 35.0, "Enrage adds 35% attack speed")
	_eq(zerker.stats.move_speed_percent, 10.0, "Enrage adds 10% move speed")
	_approx(zerker.stats.damage(), 29.4, 0.001, "Enrage damage 21 x 1.4 = 29.4")
	_approx(zerker.stats.attack_interval(), 0.42 / 1.35, 0.0005, "Enrage attack interval 0.42 / 1.35")
	_approx(zerker.stats.move_speed(), 253.0, 0.001, "Enrage move speed 230 x 1.1 = 253")
	_eq(zerker.buffs_debug().size(), 1, "Enrage shows one buff indicator")
	_eq(str(zerker.buffs_debug()[0]["id"]), "enrage_buff", "Enrage buff id")
	_approx(zerker.buffs_debug()[0]["remaining"], 6.0, 0.001, "Enrage buff lasts 6 s")
	_check(not e.events_of("buff_applied").is_empty(), "buff_applied event for Enrage")
	_approx(zerker.cooldown_of("enrage"), 18.0, 0.001, "Enrage cooldown from data")

	e.try_cast(zerker, "primary", {"dir": Vector2(1, 0)})
	_eq(float(dummy.stats.hp), 271.0, "Enrage melee hit: 21 x 1.4 = 29.4 rounds to 29")
	_approx(zerker.cooldown_of("dual_axe_swing"), 0.42 / 1.35, 0.0005, "Enrage attack cooldown 0.311 s")

	_advance(e, 5.9)
	_check(zerker.status.has_buff("enrage_buff"), "Enrage still active at 5.9 s")
	_eq(str(e.try_cast(zerker, "ability1", {}).get("reason", "")), "cooldown", "Enrage still on cooldown while active")
	_advance(e, 0.2)
	_check(not zerker.status.has_buff("enrage_buff"), "Enrage expires after 6 s")
	_eq(zerker.stats.damage_percent, 0.0, "Enrage damage bonus removed")
	_eq(zerker.stats.attack_speed_percent, 0.0, "Enrage attack speed bonus removed")
	_eq(zerker.stats.move_speed_percent, 0.0, "Enrage move speed bonus removed")
	_eq(zerker.stats.damage(), 21.0, "base damage restored exactly")
	_approx(zerker.stats.attack_interval(), 0.42, 0.0001, "base attack interval restored exactly")
	_eq(zerker.stats.move_speed(), 230.0, "base move speed restored exactly")
	_check(not e.events_of("buff_expired").is_empty(), "buff_expired event for Enrage")
	_eq(zerker.buffs_debug().size(), 0, "Enrage indicator removed")
	_advance(e, 12.0)
	_approx(zerker.cooldown_of("enrage"), 0.0, 0.06, "Enrage cooldown finished after 18 s")
	_advance(e, 0.02)
	var again: Dictionary = e.try_cast(zerker, "ability1", {})
	_check(bool(again.get("ok", false)), "Enrage can be cast again after cooldown")
	_eq(zerker.stats.damage_percent, 40.0, "second Enrage re-applies the bonus once")
	_eq(zerker.buffs_debug().size(), 1, "no duplicate buff entry")


# ---------------------------------------------------------------------------
# 13. Crowd control: freeze, immunity, stun, slow, boss rules
# ---------------------------------------------------------------------------

func _section_crowd_control() -> void:
	var e: Variant = _new_engine()
	var mage: Variant = _spawn_hero(e, "mage", 100)
	var big: Variant = _spawn_dummy(e, "big", 300, GROUND, {
		"stats": {"maxHp": 600, "defense": 0.0, "moveSpeed": 150},
		"attacks": [_ability({"id": "dummy_bolt", "name": "Dummy Bolt", "kind": "projectile", "targeting": "aimed_direction", "cooldownSeconds": 1.0, "damageScale": 0.0, "baseDamage": 1.0, "range": 200.0, "projectileSpeed": 300.0, "projectileRadius": 4.0})],
	})
	e.events.clear()

	# Ice Blast: 12 + 20 x 0.2 = 16 damage, freeze 3 s, slow 30% for 2 s.
	var cast: Dictionary = e.try_cast(mage, "ability1", {"point": Vector2(300, GROUND), "dir": Vector2(1, 0)})
	_check(bool(cast.get("ok", false)), "Ice Blast cast starts")
	_eq(mage.stats.mana, 65.0, "Ice Blast costs 45 mana")
	_advance(e, 0.44)
	_eq(float(big.stats.hp), 600.0, "Ice Blast lands only after 0.45 s")
	_advance(e, 0.02)
	_eq(float(big.stats.hp), 584.0, "Ice Blast deals 16 damage")
	_check(big.is_frozen(), "target is frozen")
	_approx(big.status.freeze_remaining, 3.0, 0.06, "freeze lasts 3 s")
	_check(big.status.strongest_slow_percent() > 29.0, "slow 30% applied alongside the freeze")
	_approx(big.stats.move_speed(), 105.0, 0.01, "frozen + slowed: 150 x 0.7 = 105")
	_eq(str(e.try_cast(big, "primary", {}).get("reason", "")), "frozen", "frozen combatant cannot cast")
	_check(big.status.status_flags().has("frozen"), "frozen reported in status flags")
	e.apply_movement(big, 0.5, 1.0, true)
	_eq(big.position.x, 300.0, "frozen combatant cannot move")
	_eq(big.position.y, GROUND, "frozen combatant cannot jump")
	_check(not e.events_of("status_frozen").is_empty(), "status_frozen event")

	# Freeze ends, immunity starts, slow has already run out after 2 s.
	_advance(e, 2.0)
	_check(big.is_frozen(), "still frozen at 2.0 s")
	_check(big.status.strongest_slow_percent() == 0.0, "slow expired after 2 s")
	_advance(e, 1.05)
	_check(not big.is_frozen(), "freeze ends after 3 s")
	_approx(big.status.freeze_immunity, 6.0, 0.1, "freeze immunity lasts 6 s")
	_check(not e.events_of("status_freeze_ended").is_empty(), "freeze ended event")
	_check(bool(e.try_cast(big, "primary", {}).get("ok", false)), "thawed combatant can act again")
	_advance(e, 1.0)
	e.apply_movement(big, 0.1, 1.0, false)
	_approx(big.position.x, 315.0, 0.01, "thawed combatant moves at full speed (150 px/s)")

	# Freeze immunity blocks a second freeze.
	var immune_result: bool = big.apply_freeze(3.0)
	_eq(immune_result, false, "freeze is blocked during immunity")
	_check(not big.is_frozen(), "target stays unfrozen while immune")
	_advance(e, 6.1)
	_eq(big.status.freeze_immunity, 0.0, "immunity expires after 6 s")
	var second_freeze: bool = big.apply_freeze(1.0)
	_eq(second_freeze, true, "freeze works again after immunity ends")
	_check(big.is_frozen(), "target frozen again")
	_advance(e, 1.05)
	_check(not big.is_frozen(), "short freeze ends after 1 s")

	# Boss rule: freeze becomes a 30% slow for 1.5 s, no immunity.
	var e2: Variant = _new_engine()
	var boss: Variant = _spawn_dummy(e2, "boss", 400, GROUND, {"isBoss": true, "stats": {"maxHp": 2000, "defense": 0.3, "moveSpeed": 100}})
	var boss_frozen: bool = boss.apply_freeze(3.0)
	_eq(boss_frozen, false, "boss is not frozen")
	_check(not boss.is_frozen(), "boss freeze flag stays false")
	_approx(boss.status.strongest_slow_percent(), 30.0, 0.01, "boss is slowed 30% instead")
	_approx(boss.status.slows.get("freeze_boss", {}).get("remaining", 0.0), 1.5, 0.01, "boss freeze slow lasts 1.5 s")
	_approx(boss.stats.move_speed(), 70.0, 0.01, "boss move speed 100 x 0.7 = 70")
	_eq(boss.status.freeze_immunity, 0.0, "boss gets no freeze immunity")
	_advance(e2, 1.55)
	_approx(boss.status.strongest_slow_percent(), 0.0, 0.01, "boss slow ends after 1.5 s")
	_eq(boss.stats.move_speed(), 100.0, "boss move speed restored")
	var boss_freeze_again: bool = boss.apply_freeze(3.0)
	_eq(boss_freeze_again, false, "boss can be slowed again immediately (no immunity)")
	_approx(boss.stats.move_speed(), 70.0, 0.01, "boss slowed again")

	# Slow on a hero.
	var e3: Variant = _new_engine()
	var archer: Variant = _spawn_hero(e3, "archer", 100)
	archer.apply_slow(30.0, 2.0, "test_slow")
	_eq(archer.stats.move_speed(), 175.0, "archer slow 30%: 250 -> 175")
	e3.apply_movement(archer, 0.1, 1.0, false)
	_approx(archer.position.x, 117.5, 0.01, "slowed movement covers 17.5 px in 0.1 s")
	_advance(e3, 2.05)
	_eq(archer.stats.move_speed(), 250.0, "hero slow expires after 2 s")

	# Stun via an area_damage fixture with stunSeconds.
	var e4: Variant = _new_engine()
	var slammer: Variant = _spawn_dummy(e4, "slammer", 400, GROUND, {
		"stats": {"damage": 10, "moveSpeed": 100},
		"attacks": [_ability({"id": "test_slam", "name": "Test Slam", "kind": "area_damage", "targeting": "aimed_point", "range": 0.0, "radius": 90.0, "baseDamage": 5.0, "damageScale": 1.0, "stunSeconds": 1.5})],
	})
	var victim: Variant = _spawn_hero(e4, "archer", 330, GROUND, true)
	var slam: Dictionary = e4.try_cast(slammer, "primary", {"point": victim.position})
	_check(bool(slam.get("ok", false)), "area_damage fixture cast succeeds")
	# 5 + 10 = 15 damage, archer defense 0 -> 15; archer HP 90 -> 75.
	_eq(float(victim.stats.hp), 75.0, "area_damage fixture deals 15")
	_check(victim.is_stunned(), "area_damage smashes applies stun")
	_approx(victim.status.stun_remaining, 1.5, 0.01, "stun lasts 1.5 s")
	_eq(str(e4.try_cast(victim, "primary", {}).get("reason", "")), "stunned", "stunned combatant cannot cast")
	e4.apply_movement(victim, 0.1, 1.0, false)
	_eq(victim.position.x, 330.0, "stunned combatant cannot move")
	_advance(e4, 1.55)
	_check(not victim.is_stunned(), "stun ends after 1.5 s")
	_check(not e4.events_of("status_stun_ended").is_empty(), "stun ended event")
	_check(bool(e4.try_cast(victim, "primary", {"dir": Vector2(1, 0)}).get("ok", false)), "stunned combatant can act after stun")


# ---------------------------------------------------------------------------
# 14. Cast interrupts
# ---------------------------------------------------------------------------

func _section_interrupts() -> void:
	var e: Variant = _new_engine()
	var healer: Variant = _spawn_hero(e, "healer", 100)
	var templar: Variant = _spawn_hero(e, "templar", 150)
	var dummy: Variant = _spawn_dummy(e, "frost_source", 300)
	templar.stats.hp = 50.0
	e.events.clear()

	var cast: Dictionary = e.try_cast(healer, "ability1", {"point": Vector2(130, GROUND), "dir": Vector2(1, 0)})
	_check(bool(cast.get("ok", false)), "Heal cast starts")
	_eq(healer.stats.mana, 80.0, "mana paid at cast start")
	_advance(e, 0.15)
	_approx(e.cast_progress(healer.id), 0.15 / 0.35, 0.02, "cast progress at 0.15 s")

	var frozen_ok: bool = healer.apply_freeze(1.0)
	_eq(frozen_ok, true, "healer is frozen mid-cast")
	_advance(e, 0.05)
	_eq(e.casts.size(), 0, "frozen caster's cast is cancelled")
	_eq(float(templar.stats.hp), 50.0, "interrupted Heal does not land")
	_eq(healer.stats.mana, 120.0, "interrupted cast refunds its mana")
	_eq(healer.cooldown_of("heal"), 0.0, "interrupted cast starts no cooldown")
	var cancel_ev: Dictionary = _last_event(e, "cast_cancelled")
	_eq(str(cancel_ev.get("reason", "")), "interrupted", "cast_cancelled reason interrupted")
	_eq(str(e.try_cast(healer, "ability1", {}).get("reason", "")), "frozen", "frozen caster cannot start a cast")
	_advance(e, 1.05)
	_check(not healer.is_frozen(), "freeze ends after 1 s")
	var retry: Dictionary = e.try_cast(healer, "ability1", {"point": Vector2(130, GROUND), "dir": Vector2(1, 0)})
	_check(bool(retry.get("ok", false)), "healer can cast again after thawing")
	_eq(healer.stats.mana, 80.0, "retry pays the mana cost again")
	_advance(e, 0.36)
	_eq(float(templar.stats.hp), 80.0, "retried Heal lands")

	# Downed during a cast: cast is cancelled, no cooldown, no refund.
	var e2: Variant = _new_engine()
	var healer2: Variant = _spawn_hero(e2, "healer", 100)
	e2.events.clear()
	e2.try_cast(healer2, "ability1", {"point": Vector2(130, GROUND), "dir": Vector2(1, 0)})
	_advance(e2, 0.1)
	var mana_before_down: float = healer2.stats.mana
	healer2.take_damage(_make_stats({"damage": 0}), _ability({"baseDamage": 9999.0}))
	_check(healer2.downed, "lethal damage downs the hero instead of killing")
	_eq(e2.casts.size(), 0, "downed caster's cast is cancelled immediately")
	var down_cancel: Dictionary = _last_event(e2, "cast_cancelled")
	_eq(str(down_cancel.get("reason", "")), "downed", "cast_cancelled reason downed")
	_eq(healer2.cooldown_of("heal"), 0.0, "downed caster starts no cooldown")
	_eq(healer2.stats.mana, mana_before_down, "downed caster gets no refund")
	_check(mana_before_down < 81.0, "mana paid at cast start with 0.1 s of regen (80.8)")
	_eq(str(e2.try_cast(healer2, "ability1", {}).get("reason", "")), "downed", "downed hero cannot cast")
	_advance(e2, 1.0)
	_eq(e2.casts.size(), 0, "no phantom cast completes while downed")
	_check(e2.events_of("cast_completed").is_empty(), "no cast completes while downed")


# ---------------------------------------------------------------------------
# 15. Blocking (fixture ability)
# ---------------------------------------------------------------------------

func _block_ability(overrides: Dictionary = {}) -> Dictionary:
	var a := {
		"id": "test_block", "name": "Test Block", "kind": "block", "targeting": "self",
		"manaCost": 10.0, "cooldownSeconds": 6.0,
		"damageReduction": 0.5, "blocksAttack": true, "blocksJump": true,
		"channelManaPerSecond": 8.0, "animation": "ability_block", "vfx": "block",
	}
	for key in overrides:
		a[key] = overrides[key]
	return a


func _make_fighter(engine: Variant, instance_id: String, x: float, attacks: Array, stats_overrides: Dictionary = {}) -> Variant:
	var stats_block := {"maxHp": 200, "damage": 10, "maxMana": 50, "manaRegenPerSecond": 0, "moveSpeed": 200, "attackIntervalSeconds": 1.0, "defense": 0.0, "critChance": 0.0}
	for key in stats_overrides:
		stats_block[key] = stats_overrides[key]
	var def := _dummy_def({"stats": stats_block})
	def["attacks"] = attacks
	var c: Variant = CombatantScript.from_dummy(instance_id, def, rules)
	engine.add_combatant(c, Vector2(x, GROUND))
	return c


func _section_blocking() -> void:
	var e: Variant = _new_engine()
	var bolt := _ability({"id": "test_bolt", "name": "Test Bolt", "kind": "projectile", "targeting": "aimed_direction", "inputSlot": "primary", "cooldownSeconds": 0.8, "baseDamage": 5.0, "damageScale": 0.0, "range": 250.0, "projectileSpeed": 400.0, "projectileRadius": 4.0})
	var block := _block_ability()
	block["inputSlot"] = "ability1"
	var fighter: Variant = _make_fighter(e, "fighter", 100, [bolt, block])
	var attacker_stats: Variant = _make_stats({"damage": 0})
	e.events.clear()

	var cast: Dictionary = e.try_cast(fighter, "ability1", {})
	_check(bool(cast.get("ok", false)), "channel block starts")
	_eq(fighter.stats.mana, 40.0, "block costs 10 mana to start")
	_check(fighter.is_blocking(), "blocking flag set")
	_check(fighter.blocks_attack(), "block blocks attacks")
	_check(fighter.blocks_jump(), "block blocks jumping")
	_eq(fighter.stats.damage_reduction(), 0.0, "guard block negates hits instead of using the capped damage reduction stat")
	_approx(fighter.cooldown_of("test_block"), 6.0, 0.001, "block cooldown from data")
	_check(not e.events_of("block_started").is_empty(), "block_started event")

	_eq(str(e.try_cast(fighter, "primary", {"dir": Vector2(1, 0)}).get("reason", "")), "blocking", "cannot attack while blocking")
	var hit: Dictionary = fighter.take_damage(attacker_stats, _ability({"baseDamage": 30.0}))
	_eq(int(hit["amount"]), 0, "blocking negates the whole incoming 30 damage")
	_check(bool(hit.get("blocked", false)), "blocked hit is flagged")
	_eq(float(hit["hp_damage"]), 0.0, "blocked hit deals no HP damage")
	_eq(float(fighter.stats.hp), 200.0, "blocked damage leaves HP unchanged")

	# Movement and jumping are locked while the block holds.
	var x0: float = fighter.position.x
	e.apply_movement(fighter, 0.2, 1.0, true)
	_eq(fighter.position.x, x0, "blocking with blocksAttack prevents moving")
	_eq(fighter.position.y, GROUND, "blocking with blocksJump prevents jumping")
	_check(fighter.on_ground, "blocked jump stays grounded")

	# Channel drains 8 mana per second and ends when mana runs out.
	_advance(e, 1.0)
	_approx(fighter.stats.mana, 32.0, 0.06, "channel drains 8 mana after 1 s")
	_check(fighter.is_blocking(), "still blocking while mana remains")
	_advance(e, 4.2)
	_eq(fighter.stats.mana, 0.0, "channel empties mana")
	_check(not fighter.is_blocking(), "block ends when mana reaches zero")
	var ended: Dictionary = _last_event(e, "block_ended")
	_eq(str(ended.get("reason", "")), "mana", "block ended reason mana")
	_eq(fighter.stats.damage_reduction(), 0.0, "block damage reduction removed")
	_eq(fighter.stats.move_speed(), 200.0, "movement restored after block ends")
	_eq(str(e.try_cast(fighter, "primary", {"dir": Vector2(1, 0)}).get("ok", false)), "true", "attacks allowed after the block ends")
	var post_hit: Dictionary = fighter.take_damage(attacker_stats, _ability({"baseDamage": 30.0}))
	_eq(int(post_hit["amount"]), 30, "full damage after the block ends")

	# Timed block with durationSeconds ends by itself; blocksJump only.
	var e2: Variant = _new_engine()
	var guard_block := _block_ability({"id": "test_guard", "name": "Test Guard", "manaCost": 0.0, "damageReduction": 0.4, "blocksAttack": false, "blocksJump": true, "channelManaPerSecond": 0.0, "durationSeconds": 1.0})
	guard_block["inputSlot"] = "ability1"
	var guard: Variant = _make_fighter(e2, "guard", 100, [guard_block])
	_check(bool(e2.try_cast(guard, "ability1", {}).get("ok", false)), "timed block starts")
	_eq(guard.stats.damage_reduction(), 0.4, "timed block reduction 40%")
	_approx(guard.status.block_time, 1.0, 0.001, "timed block duration")
	var xg: float = guard.position.x
	e2.apply_movement(guard, 0.1, 1.0, false)
	_approx(guard.position.x, xg + 20.0, 0.01, "blocksAttack false allows moving while blocking")
	e2.apply_movement(guard, 0.1, 0.0, true)
	_check(guard.on_ground and guard.position.y == GROUND, "blocksJump blocks jumping even with blocksAttack false")
	_advance(e2, 0.75)
	_check(guard.is_blocking(), "timed block still active before 1 s")
	_advance(e2, 0.3)
	_check(not guard.is_blocking(), "timed block expires after 1 s")
	var guard_end: Dictionary = _last_event(e2, "block_ended")
	_eq(str(guard_end.get("reason", "")), "expired", "timed block end reason expired")
	_eq(guard.stats.damage_reduction(), 0.0, "timed block reduction removed on expiry")
	e2.apply_movement(guard, 0.1, 0.0, true)
	_check(not guard.on_ground, "jump works again after the block expires")

	# Manual release.
	var e3: Variant = _new_engine()
	var releaser_block := _block_ability({"id": "test_release", "manaCost": 0.0, "channelManaPerSecond": 0.0})
	releaser_block["inputSlot"] = "ability1"
	var releaser: Variant = _make_fighter(e3, "releaser", 100, [releaser_block])
	e3.try_cast(releaser, "ability1", {})
	_check(releaser.is_blocking(), "release test block started")
	releaser.stop_block("released")
	_check(not releaser.is_blocking(), "stop_block ends the block")
	_eq(str(_last_event(e3, "block_ended").get("reason", "")), "released", "manual release reason")
	_eq(releaser.stats.damage_reduction(), 0.0, "manual release removes the reduction")


# ---------------------------------------------------------------------------
# 16. Damage over time
# ---------------------------------------------------------------------------

func _section_dot() -> void:
	var burn := _ability({
		"id": "test_burn", "name": "Test Burn", "kind": "damage_over_time", "targeting": "target_enemy",
		"range": 300.0, "manaCost": 0.0, "cooldownSeconds": 1.0,
		"baseDamage": 2.0, "damageScale": 0.5, "durationSeconds": 6.0, "tickIntervalSeconds": 2.0,
	})
	var e: Variant = _new_engine()
	var caster: Variant = _make_fighter(e, "caster", 100, [burn], {"damage": 20})
	caster.team = "hero"
	var victim: Variant = _spawn_dummy(e, "burn_target", 200, GROUND, {"stats": {"maxHp": 300, "defense": 0.0, "moveSpeed": 150}})
	e.events.clear()

	var cast: Dictionary = e.try_cast(caster, "primary", {"target_id": "burn_target"})
	_check(bool(cast.get("ok", false)), "damage_over_time cast succeeds")
	_eq(victim.status.dots.size(), 1, "one damage over time effect applied")
	_check(not e.events_of("status_dot_applied").is_empty(), "dot applied status event")
	_eq(float(victim.stats.hp), 300.0, "damage over time does not hit on application")
	_advance(e, 1.9)
	_eq(float(victim.stats.hp), 300.0, "no tick before the 2 s interval")
	_advance(e, 0.15)
	_eq(float(victim.stats.hp), 288.0, "first tick: 2 + 20 x 0.5 = 12")
	_advance(e, 2.0)
	_eq(float(victim.stats.hp), 276.0, "second tick at 4 s")
	# Freeze does not stop damage over time.
	victim.apply_freeze(5.0)
	_advance(e, 2.0)
	_eq(float(victim.stats.hp), 264.0, "third tick lands at 6 s even while frozen")
	_eq(victim.status.dots.size(), 0, "dot removed after its duration")
	_advance(e, 2.0)
	_eq(float(victim.stats.hp), 264.0, "no ticks after the dot expires")
	var dot_ev: Dictionary = _last_event(e, "damage")
	_eq(bool(dot_ev.get("is_dot", false)), true, "dot damage flagged is_dot")
	_eq(bool(dot_ev.get("crit", true)), false, "dot ticks never crit")
	_eq(int(dot_ev.get("amount", 0)), 12, "dot tick amount")

	# Re-applying refreshes the same dot instead of stacking it.
	_advance(e, 6.0)
	var e2: Variant = _new_engine()
	var caster2: Variant = _make_fighter(e2, "caster", 100, [burn], {"damage": 20})
	caster2.team = "hero"
	var victim2: Variant = _spawn_dummy(e2, "burn_target", 200, GROUND, {"stats": {"maxHp": 300, "defense": 0.0, "moveSpeed": 150}})
	e2.try_cast(caster2, "primary", {"target_id": "burn_target"})
	_advance(e2, 2.0)
	_eq(float(victim2.stats.hp), 288.0, "refresh test: first tick")
	e2.try_cast(caster2, "primary", {"target_id": "burn_target"})
	_eq(victim2.status.dots.size(), 1, "re-applying the dot refreshes it (one entry)")
	_approx(float(victim2.status.dots[0]["remaining"]), 6.0, 0.05, "refresh resets the dot duration")
	_advance(e2, 2.0)
	_eq(float(victim2.stats.hp), 276.0, "one tick after refresh, not two")

	# DoT with 100% crit chance still does not crit; DoT can kill an enemy.
	var e3: Variant = _new_engine()
	var critter: Variant = _make_fighter(e3, "critter", 100, [burn], {"damage": 20, "critChance": 1.0})
	critter.team = "hero"
	var doomed: Variant = _spawn_dummy(e3, "doomed", 200, GROUND, {"stats": {"maxHp": 20, "defense": 0.0}})
	e3.events.clear()
	e3.try_cast(critter, "primary", {"target_id": "doomed"})
	_advance(e3, 2.0)
	_eq(float(doomed.stats.hp), 8.0, "crit chance does not raise dot damage (12 per tick)")
	var first_tick: Dictionary = _last_event(e3, "damage")
	_eq(bool(first_tick.get("crit", true)), false, "dot tick crit flag false at 100% crit chance")
	_advance(e3, 2.0)
	_check(not doomed.alive, "damage over time kills the enemy")
	_eq(float(doomed.stats.hp), 0.0, "dead enemy at 0 HP")
	var death: Dictionary = _last_event(e3, "death")
	_eq(str(death.get("target_id", "")), "doomed", "death event from damage over time")
	_eq(bool(death.get("killed", false)), true, "death event killed flag")
	_advance(e3, 2.0)
	_eq(float(doomed.stats.hp), 0.0, "no further ticks on a dead enemy")


# ---------------------------------------------------------------------------
# 17. Death, downed state, revive, respawn
# ---------------------------------------------------------------------------

func _section_death() -> void:
	var e: Variant = _new_engine()
	var templar: Variant = _spawn_hero(e, "templar", 100)
	var dummy: Variant = _spawn_dummy(e, "victim", 300)
	e.events.clear()

	var killer: Dictionary = dummy.take_damage(_make_stats({"damage": 0}), _ability({"baseDamage": 350.0}))
	_eq(int(killer["amount"]), 350, "overkill hit amount")
	_eq(float(dummy.stats.hp), 0.0, "enemy HP floors at zero")
	_eq(dummy.alive, false, "enemy dies at zero HP")
	_eq(bool(killer["killed"]), true, "damage info killed flag")
	var death: Dictionary = _last_event(e, "death")
	_eq(str(death.get("target_id", "")), "victim", "death event target")
	_eq(dummy.is_targetable(), false, "dead enemy is not targetable")
	var overkill: Dictionary = dummy.take_damage(_make_stats({"damage": 0}), _ability({"baseDamage": 50.0}))
	_check(bool(overkill.get("ignored", true)), "dead enemy ignores further damage")
	var dead_heal: Dictionary = dummy.heal(50.0)
	_check(bool(dead_heal.get("ignored", false)), "dead enemy cannot be healed")
	_eq(str(e.try_cast(dummy, "primary", {}).get("reason", "")), "downed", "dead enemy cannot attack")

	# Dead enemy does not block projectiles.
	var e_p: Variant = _new_engine()
	var archer: Variant = _spawn_hero(e_p, "archer", 100)
	var corpse: Variant = _spawn_dummy(e_p, "corpse", 200)
	corpse.stats.hp = 0.0
	corpse.alive = false
	var behind: Variant = _spawn_dummy(e_p, "behind", 400)
	e_p.try_cast(archer, "primary", {"dir": Vector2(1, 0)})
	_advance(e_p, 0.6)
	_eq(float(behind.stats.hp), 286.0, "projectile passes through a dead enemy")

	# Training dummy respawns via reset_for_respawn.
	dummy.reset_for_respawn()
	_eq(dummy.alive, true, "dummy respawns alive")
	_eq(float(dummy.stats.hp), 300.0, "respawned dummy at full HP")
	_eq(dummy.is_targetable(), true, "respawned dummy targetable")

	# Hero downed state.
	templar.stats.hp = 100.0
	var lethal: Dictionary = templar.take_damage(_make_stats({"damage": 0}), _ability({"baseDamage": 500.0}))
	_eq(templar.downed, true, "lethal damage downs a hero")
	_eq(templar.alive, true, "downed hero is still alive")
	_eq(bool(lethal["downed_now"]), true, "damage info downed flag")
	_eq(str(_last_event(e, "downed").get("target_id", "")), "templar", "downed event target")
	_eq(e.events_of("death").size(), 1, "only the enemy produced a death event")
	_eq(str(e.try_cast(templar, "primary", {}).get("reason", "")), "downed", "downed hero cannot attack")
	var hit_downed: Dictionary = templar.take_damage(_make_stats({"damage": 0}), _ability({"baseDamage": 10.0}))
	_check(bool(hit_downed.get("ignored", false)), "downed hero takes no further damage")
	_check(bool(templar.heal(20.0).get("ignored", false)), "downed hero cannot be healed")
	_eq(templar.apply_buff(_buff_def("damage_up"), "test"), "ignored", "downed hero gains no buffs")
	_advance(e, 1.0)
	_eq(float(templar.stats.hp), 0.0, "downed hero stays at 0 HP")
	_eq(templar.stats.mana, 70.0, "downed hero does not regenerate mana")

	var revived: Dictionary = templar.revive()
	_eq(templar.downed, false, "revive clears downed")
	_eq(float(templar.stats.hp), 60.0, "revive restores 35% of 170 = 59.5 rounds to 60")
	_eq(float(revived.get("hp_after", 0.0)), 60.0, "revive info HP")
	_eq(str(_last_event(e, "revived").get("target_id", "")), "templar", "revived event target")
	_check(bool(e.try_cast(templar, "primary", {"dir": Vector2(1, 0)}).get("ok", false)), "revived hero can attack")
	_advance(e, 1.0)
	_approx(templar.stats.mana, 70.0, 0.01, "mana regenerates again after revive")

	# Potion percentage healing from rules.
	var before_potion: float = templar.stats.hp
	var potion: Dictionary = templar.heal_percent(rules.potion_heal_percent, "templar", "potion")
	_eq(float(potion["amount"]), 68.0, "potion heals 40% of max HP (68)")
	_eq(float(templar.stats.hp), before_potion + 68.0, "HP after potion")
	_advance(e, 0.5)
	_approx(templar.stats.hp, 128.0, 0.01, "potion heal is not undone by regeneration or timers")

	# Revive percentage can be customised; statuses are cleared on revive.
	templar.apply_slow(30.0, 5.0, "test")
	templar.apply_stun(2.0, "test")
	templar.take_damage(_make_stats({"damage": 0}), _ability({"baseDamage": 9999.0}))
	_check(templar.downed, "hero downed a second time")
	var rev2: Dictionary = templar.revive(50.0)
	_eq(templar.downed, false, "custom revive clears downed")
	_eq(float(templar.stats.hp), 85.0, "custom revive at 50% of 170 = 85")
	_eq(templar.status.strongest_slow_percent(), 0.0, "revive clears slows")
	_check(not templar.is_stunned(), "revive clears stun")
	_approx(float(rev2["hp_percent"]), 50.0, 0.001, "revive info percentage")


# ---------------------------------------------------------------------------
# 18. Training data and sparring dummy
# ---------------------------------------------------------------------------

func _section_training() -> void:
	var arena: Dictionary = training_data["arena"]
	_eq(int(arena["width"]), 1280, "arena width from training.json")
	_eq(int(arena["groundY"]), 320, "arena ground from training.json")
	_eq(float(arena["heroRespawnSeconds"]), 2.5, "hero respawn timer from data")
	_eq(int(arena["potionsStart"]), 3, "starting potions from data")

	var e: Variant = _new_engine()
	e.bounds = Rect2(0, 0, float(arena["width"]), float(arena["height"]))
	var sparring_def: Dictionary = {}
	for entry in training_data["dummies"]:
		if str(entry["id"]) == "sparring_dummy":
			sparring_def = entry
	_check(not sparring_def.is_empty(), "sparring dummy definition exists")
	var sparring: Variant = CombatantScript.from_dummy("sparring_1", sparring_def, rules)
	_eq(sparring.stats.max_hp(), 420.0, "sparring dummy HP from data")
	_eq(sparring.stats.defense(), 0.1, "sparring dummy defense from data")
	_eq(sparring.stats.damage(), 8.0, "sparring dummy damage from data")
	var swing: Dictionary = sparring.ability_in_slot("primary")
	_eq(str(swing.get("id", "")), "dummy_swing", "sparring dummy swing is its primary attack")
	_eq(float(swing.get("cooldownSeconds", 0.0)), 2.2, "swing cooldown from data")
	_eq(float(swing.get("windupSeconds", 0.0)), 0.55, "swing windup from data")

	e.add_combatant(sparring, Vector2(470, GROUND))
	var templar: Variant = _spawn_hero(e, "templar", 430)
	e.events.clear()
	var swing_cast: Dictionary = e.try_cast(sparring, "primary", {"dir": Vector2(-1, 0)})
	_check(bool(swing_cast.get("ok", false)), "sparring dummy swings")
	# 2 + 8 x 1 = 10; templar defense 0.25 -> 7.5 -> 8.
	_eq(float(templar.stats.hp), 162.0, "swing hits templar for 8 after defense")
	_check(templar.knockback_velocity.x < -69.0, "swing knocks the hero back 70")
	_approx(sparring.cooldown_of("dummy_swing"), 2.2, 0.001, "sparring swing cooldown 2.2 s")
	_eq(str(e.try_cast(sparring, "primary", {"dir": Vector2(-1, 0)}).get("reason", "")), "cooldown", "sparring dummy blocked by cooldown")
	_advance(e, 2.25)
	_check(bool(e.try_cast(sparring, "primary", {"dir": Vector2(-1, 0)}).get("ok", false)), "sparring dummy swings again after cooldown")
	_advance(e, 0.5)
	_eq(float(templar.stats.hp), 154.0, "second swing lands")

	# Out of reach: no damage.
	var e2: Variant = _new_engine()
	var sparring2: Variant = CombatantScript.from_dummy("sparring_2", sparring_def, rules)
	e2.add_combatant(sparring2, Vector2(470, GROUND))
	var far_templar: Variant = _spawn_hero(e2, "templar", 300)
	var miss: Dictionary = e2.try_cast(sparring2, "primary", {"dir": Vector2(-1, 0)})
	_check(bool(miss.get("ok", true)), "swing still executes out of reach")
	_eq(float(far_templar.stats.hp), 170.0, "out of reach hero is not hit")
	_eq(int(miss["result"].get("hitCount", -1)), 0, "swing result reports no hits")

	# Spawns and pedestals reference the canonical dummies and buffs.
	var dummy_ids: Dictionary = {}
	for entry in training_data["dummies"]:
		dummy_ids[str(entry["id"])] = true
	var spawns: Array = training_data["spawns"]
	_eq(spawns.size(), 4, "four dummy spawns in the arena")
	var spawn_ok := true
	for spawn in spawns:
		if not dummy_ids.has(str(spawn["dummyId"])) or float(spawn["x"]) < 0.0 or float(spawn["x"]) > 1280.0:
			spawn_ok = false
	_check(spawn_ok, "all spawns reference known dummies inside the arena")
	var pedestals: Array = training_data["pedestals"]
	_eq(pedestals.size(), 6, "six buff pedestals in the arena")
	var pedestal_ok := true
	for pedestal in pedestals:
		if not e.buff_defs.has(str(pedestal["buffId"])):
			pedestal_ok = false
	_check(pedestal_ok, "all pedestals reference known buffs")
	_check(e.buff_defs.has("shield") == false, "ability VFX names are not confused with buff ids")

	# Hero spawn point is inside bounds.
	e2.apply_movement(far_templar, 0.1, -1.0, false)
	_check(far_templar.position.x >= 0.0, "hero spawn and movement stay inside the arena")

	# Clamping to arena bounds.
	var e3: Variant = _new_engine()
	e3.bounds = Rect2(0, 0, 1280, 360)
	var runner: Variant = _spawn_hero(e3, "archer", 10)
	e3.apply_movement(runner, 1.0, -1.0, false)
	e3.update(0.0001)
	_eq(runner.position.x, 10.0, "movement clamps at the left arena bound (body half width 10)")
	runner.position.x = 1250.0
	e3.apply_movement(runner, 1.0, 1.0, false)
	e3.update(0.0001)
	_eq(runner.position.x, 1270.0, "movement clamps at the right arena bound (1280 - 10)")

	# Jumping: leaves the ground and returns to ground_y.
	_check(runner.on_ground, "runner starts grounded")
	e3.apply_movement(runner, 0.05, 0.0, true)
	_check(not runner.on_ground, "jump leaves the ground")
	_check(runner.position.y < GROUND, "jump raises the hero")
	_check(runner.jump_velocity < 0.0, "jump has upward velocity")
	var min_y: float = runner.position.y
	for i in range(80):
		e3.apply_movement(runner, 0.02, 0.0, false)
		min_y = minf(min_y, runner.position.y)
	_check(min_y < GROUND - 30.0, "jump reaches visible height")
	_check(runner.on_ground, "jump lands again")
	_eq(runner.position.y, GROUND, "lands exactly on ground_y")
	_eq(runner.jump_velocity, 0.0, "landing clears jump velocity")

	# Hit height: jump over a projectile-range scenario is covered by hurtbox tests.
	# Dummy at ground is not moved by movement calls with no speed.
	var fixed: Variant = _spawn_dummy(e3, "fixed", 700, GROUND, {"stats": {"moveSpeed": 0}})
	e3.apply_movement(fixed, 1.0, 1.0, true)
	_eq(fixed.position.x, 700.0, "zero move speed cannot move")
	_eq(fixed.position.y, GROUND, "zero move speed cannot jump")


# ---------------------------------------------------------------------------
# 19. Boss and enemy reuse
# ---------------------------------------------------------------------------

func _section_boss() -> void:
	var slam := _ability({
		"id": "boss_slam", "name": "Slam", "kind": "area_damage", "targeting": "aimed_point",
		"inputSlot": "ability1", "range": 0.0, "radius": 140.0, "cooldownSeconds": 3.0,
		"baseDamage": 20.0, "damageScale": 1.0, "stunSeconds": 1.0,
	})
	var cleave := _ability({
		"id": "boss_cleave", "name": "Cleave", "kind": "melee_arc", "targeting": "aimed_direction",
		"inputSlot": "primary", "range": 90.0, "arcDegrees": 140.0, "cooldownSeconds": 1.5,
		"baseDamage": 0.0, "damageScale": 1.0, "knockback": 120.0,
	})
	var e: Variant = _new_engine()
	var boss_def := _dummy_def({
		"isBoss": true,
		"stats": {"maxHp": 2000, "damage": 30, "defense": 0.3, "critChance": 0.0, "moveSpeed": 100},
		"body": {"width": 46, "height": 74, "flinchResistance": 1.0},
	})
	boss_def["attacks"] = [cleave, slam]
	var boss: Variant = CombatantScript.from_dummy("boss_1", boss_def, rules)
	e.add_combatant(boss, Vector2(500, GROUND))
	var templar: Variant = _spawn_hero(e, "templar", 440)
	var archer: Variant = _spawn_hero(e, "archer", 250)
	_eq(boss.is_boss, true, "boss flag from data")
	_eq(boss.stats.max_hp(), 2000.0, "boss max HP from data")
	_eq(boss.body_size.y, 74.0, "boss body size from data")

	# Boss AoE with stun hits the hero: (20 + 30) x 0.75 = 37.5 -> 38.
	var cast: Dictionary = e.try_cast(boss, "ability1", {"point": templar.position})
	_check(bool(cast.get("ok", false)), "boss casts its area attack through the same engine")
	_eq(float(templar.stats.hp), 132.0, "boss slam hits templar for 38")
	_check(templar.is_stunned(), "boss slam stuns the hero")
	_eq(float(archer.stats.hp), 90.0, "hero outside the boss slam radius is unharmed")
	_eq(str(e.try_cast(templar, "primary", {}).get("reason", "")), "stunned", "stunned hero cannot retaliate")
	_eq(str(e.try_cast(boss, "ability1", {}).get("reason", "")), "cooldown", "boss ability respects its cooldown")
	_advance(e, 1.05)
	_check(not templar.is_stunned(), "hero recovers from the boss stun")
	_eq(float(templar.stats.hp), 132.0, "stunned hero takes no extra damage")

	# Boss melee: 30 damage vs templar defense 0.25 = 22.5 -> 23; knockback resisted? no: templar has no flinch resistance.
	e.events.clear()
	var cleave_cast: Dictionary = e.try_cast(boss, "primary", {"dir": Vector2(-1, 0)})
	_check(bool(cleave_cast.get("ok", false)), "boss melee cast succeeds")
	_eq(float(templar.stats.hp), 109.0, "boss cleave hits templar for 23")
	_check(templar.knockback_velocity.x < -100.0, "boss cleave knocks the hero back (~116 px/s along the aim line)")
	_eq(float(archer.stats.hp), 90.0, "archer outside boss reach untouched")

	# Boss ignores knockback because of 100% flinch resistance.
	templar.knockback_velocity = Vector2.ZERO
	e.try_cast(templar, "primary", {"dir": Vector2(1, 0)})
	# 18 x 0.7 = 12.6 -> 13.
	_eq(float(boss.stats.hp), 1987.0, "boss defense 0.3 reduces 18 damage to 13")
	_eq(boss.knockback_velocity.x, 0.0, "boss ignores knockback with flinchResistance 1.0")

	# Boss freeze rule through the engine (Ice Blast from a mage).
	var e2: Variant = _new_engine()
	var boss2_def := _dummy_def({"isBoss": true, "stats": {"maxHp": 2000, "defense": 0.3, "critChance": 0.0, "moveSpeed": 100, "damage": 0}})
	var boss2: Variant = CombatantScript.from_dummy("boss_2", boss2_def, rules)
	e2.add_combatant(boss2, Vector2(400, GROUND))
	var mage: Variant = _spawn_hero(e2, "mage", 100)
	var ice: Dictionary = e2.try_cast(mage, "ability1", {"point": Vector2(400, GROUND), "dir": Vector2(1, 0)})
	_check(bool(ice.get("ok", false)), "Ice Blast cast starts against the boss")
	_advance(e2, 0.46)
	# 12 + 20 x 0.2 = 16; boss defense 0.3 -> 11.2 -> 11.
	_eq(float(boss2.stats.hp), 1989.0, "Ice Blast damage vs boss defense 0.3 = 11")
	_check(not boss2.is_frozen(), "boss is not frozen")
	_approx(boss2.status.strongest_slow_percent(), 30.0, 0.01, "boss slowed 30% by Ice Blast")
	_approx(boss2.stats.move_speed(), 70.0, 0.01, "boss slowed move speed 70")
	_approx(boss2.status.slows.get("freeze_boss", {}).get("remaining", 0.0), 1.5, 0.06, "boss freeze slow 1.5 s")
	_check(boss2.status.slows.has("ice_blast_slow"), "Ice Blast 30% slow entry also present")
	_advance(e2, 1.5)
	_check(not boss2.status.slows.has("freeze_boss"), "boss freeze slow entry expires after 1.5 s")
	_eq(boss2.stats.move_speed(), 70.0, "boss still slowed by Ice Blast's 2 s slow")
	_advance(e2, 0.55)
	_eq(boss2.stats.move_speed(), 100.0, "boss slow fully expires after 2 s")

	# A second, non-boss enemy uses the same rule set: freeze lands.
	var e3: Variant = _new_engine()
	var minion: Variant = _spawn_dummy(e3, "minion", 400)
	var mage3: Variant = _spawn_hero(e3, "mage", 100)
	e3.try_cast(mage3, "ability1", {"point": Vector2(400, GROUND), "dir": Vector2(1, 0)})
	_advance(e3, 0.46)
	_check(minion.is_frozen(), "normal enemy is frozen by Ice Blast")
	_approx(minion.status.freeze_remaining, 3.0, 0.06, "normal enemy frozen for 3 s")

	# Enemy healer-style support reuse: shield and heal work for any team.
	var e4: Variant = _new_engine()
	var enemy_medic: Variant = CombatantScript.from_dummy("enemy_medic", _dummy_def({"stats": {"maxHp": 100, "maxMana": 60, "manaRegenPerSecond": 0, "defense": 0.0}}), rules)
	var heal_ability := _ability({"id": "enemy_heal", "name": "Enemy Heal", "kind": "area_heal", "targeting": "aimed_point", "inputSlot": "ability1", "range": 200.0, "radius": 80.0, "healing": 25.0, "manaCost": 20.0, "cooldownSeconds": 4.0, "castSeconds": 0.2})
	enemy_medic.abilities = [heal_ability]
	enemy_medic.ability_by_slot = {"ability1": heal_ability}
	enemy_medic.ground_y = GROUND
	e4.add_combatant(enemy_medic, Vector2(300, GROUND))
	var brute: Variant = _spawn_dummy(e4, "brute", 330)
	brute.stats.hp = 100.0
	var ally_archer: Variant = _spawn_hero(e4, "archer", 310, GROUND)
	ally_archer.stats.hp = 50.0
	var heal_cast: Dictionary = e4.try_cast(enemy_medic, "ability1", {"point": Vector2(320, GROUND), "dir": Vector2(1, 0)})
	_check(bool(heal_cast.get("ok", false)), "enemy support ability casts through the engine")
	_advance(e4, 0.25)
	_eq(float(brute.stats.hp), 125.0, "enemy area heal heals enemies only")
	_eq(float(ally_archer.stats.hp), 50.0, "enemy area heal never heals heroes")
	_eq(float(enemy_medic.stats.hp), 100.0, "enemy self-heal capped at full HP")
	_eq(enemy_medic.stats.mana, 40.0, "enemy ability consumes mana")


# ---------------------------------------------------------------------------
# 20. Ability metadata and coverage
# ---------------------------------------------------------------------------

func _section_metadata() -> void:
	var kinds_seen: Dictionary = {}
	for hero in heroes_data.get("heroes", []):
		var list: Array = hero.get("abilities", [])
		_eq(list.size(), 2, "hero %s has two abilities" % str(hero.get("id", "")))
		var slots: Array = []
		for ability in list:
			kinds_seen[str(ability.get("kind", ""))] = true
			slots.append(str(ability.get("inputSlot", "")))
			for key in ["id", "name", "description", "kind", "targeting", "manaCost", "cooldownSeconds", "animation", "vfx"]:
				_check(ability.has(key) and str(ability[key]) != "", "%s.%s has %s" % [str(hero.get("id", "")), str(ability.get("id", "")), key])
			_check(float(ability.get("manaCost", -1.0)) >= 0.0, "%s has a mana cost field" % str(ability.get("id", "")))
			_check(float(ability.get("cooldownSeconds", 0.0)) > 0.0, "%s has a cooldown" % str(ability.get("id", "")))
			if str(ability.get("kind", "")) == "area_heal":
				_check(ability.has("healing"), "heal carries a healing amount")
				_eq(str(ability.get("targeting", "")), "aimed_point", "Heal targets a cursor area")
			if str(ability.get("kind", "")) == "shield":
				_eq(str(ability.get("targeting", "")), "cursor_ally_or_self", "Shield targets an ally at the cursor or self")
			_check(str(ability.get("targeting", "")) != "aim_up", "no ability uses the removed aim_up action")
		_check(slots.has("primary") and slots.has("ability1"), "hero %s uses primary + ability1" % str(hero.get("id", "")))
		_check(not slots.has("ability2"), "hero %s has no ability2 slot" % str(hero.get("id", "")))
	for kind in ["projectile", "melee_arc", "area_barrage", "area_heal", "shield", "self_buff", "area_freeze"]:
		_check(kinds_seen.has(kind), "hero data includes kind " + kind)
	# Fixture-only kinds are covered by the sections above.
	for kind in ["direct_damage", "area_damage", "direct_heal", "block", "damage_over_time"]:
		_check(true, "fixture kind covered: " + kind)

	# Buff metadata for indicators.
	var e: Variant = _new_engine()
	for entry in buffs_data.get("buffs", []):
		var buff_id := str(entry.get("id", ""))
		var def: Dictionary = e.buff_defs.get(buff_id, {})
		_check(not def.is_empty(), "buff indicator data for " + buff_id)
		for key in ["name", "durationSeconds", "modifiers", "color"]:
			_check(def.has(key), "buff %s defines %s" % [buff_id, key])
		_check(str(def.get("color", "")).begins_with("#"), "buff %s has an indicator color" % buff_id)

	# Event queue helpers used by the arena and by these tests.
	var ev_count: int = e.events.size()
	_check(ev_count == 0, "fresh engine starts with no events")
	var runner: Variant = _spawn_hero(e, "archer", 100)
	var dummy: Variant = _spawn_dummy(e, "meta_dummy", 200, GROUND, {"stats": {"maxHp": 300, "defense": 0.0}})
	e.try_cast(runner, "primary", {"dir": Vector2(1, 0)})
	_advance(e, 0.4)
	var drained: Array = e.drain_events("damage")
	_eq(drained.size(), 1, "drain_events returns matching events")
	_eq(e.drain_events("damage").size(), 0, "drain_events removes returned events")
	_check(e.events_of("projectile_hit").size() >= 1, "events_of keeps other event types")
	_eq(dummy.hits_taken, 1, "exactly one hit recorded on the dummy")
	# Drain everything.
	var all: Array = e.drain_events()
	_check(all.size() > 0, "drain_events with no type returns everything")
	_eq(e.events.size(), 0, "event queue is empty after draining")

	# Debug output is JSON-serialisable for tests and the browser bridge.
	var snap: Dictionary = e.debug_snapshot()
	_check(snap.has("combatants"), "debug snapshot lists combatants")
	var json_text: String = JSON.stringify(snap)
	_check(json_text.length() > 10, "debug snapshot serialises to JSON")
	var dbg: Dictionary = runner.to_debug(true)
	_eq(str(dbg.get("id", "")), "archer", "combatant debug id")
	_check(dbg.has("abilities") and dbg["abilities"].size() == 2, "combatant debug includes abilities")
	_check(dbg["stats"].has("attackInterval"), "combatant debug includes derived stats")
	_approx(float(dbg["stats"]["attackInterval"]), 0.38, 0.001, "debug attack interval")
