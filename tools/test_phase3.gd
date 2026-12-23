extends SceneTree

## Headless Phase 3 tests: five playable heroes, character selection and the
## Mission 1 launch. Run from the client folder:
##   godot --headless --path . --script ../tools/test_phase3.gd
## Sections 1-8 are pure model/combat checks; sections 9-11 instantiate the
## real selection, mission and arena scenes and drive them frame by frame.

const EngineScript = preload("res://src/combat/combat_engine.gd")
const RulesScript = preload("res://src/combat/combat_rules.gd")
const StatsScript = preload("res://src/combat/combat_stats.gd")
const CombatantScript = preload("res://src/combat/combatant.gd")
const HeroSelectionScript := preload("res://src/ui/hero_selection.gd")
const HeroSpriteScript := preload("res://src/core/hero_sprite.gd")

const GROUND := 320.0
const HERO_ORDER := ["archer", "templar", "berserker", "healer", "mage"]
const SPRITE_ANIMS := ["idle", "run", "jump", "fall", "land", "attack_primary", "attack_primary_up", "hurt", "knockdown", "downed", "revive", "heal", "victory", "block", "dash"]

var passed := 0
var failed := 0
var failures: Array = []

var balance: Dictionary = {}
var heroes_data: Dictionary = {}
var buffs_data: Dictionary = {}
var training_data: Dictionary = {}
var missions_data: Dictionary = {}
var rules: Variant = null
var section_name := ""


func _initialize() -> void:
	var base := "res://data/"
	balance = _read_json(base + "balance.json")
	heroes_data = _read_json(base + "heroes.json")
	buffs_data = _read_json(base + "buffs.json")
	training_data = _read_json(base + "training.json")
	missions_data = _read_json(base + "missions.json")
	if balance.is_empty() or heroes_data.is_empty() or buffs_data.is_empty() or training_data.is_empty() or missions_data.is_empty():
		print("PHASE 3 TESTS: could not load data files")
		quit(1)
		return
	rules = RulesScript.from_balance(balance)
	_run()


func _run() -> void:
	var sync_sections: Array = [
		["roster_configuration", "_section_roster"],
		["hero_archer", "_section_archer"],
		["hero_templar", "_section_templar"],
		["hero_berserker", "_section_berserker"],
		["hero_healer", "_section_healer"],
		["hero_mage", "_section_mage"],
		["hero_feel_differences", "_section_feel"],
		["selection_model", "_section_selection_model"],
	]
	for entry in sync_sections:
		section_name = str(entry[0])
		var passed_before := passed
		var failed_before := failed
		call(str(entry[1]))
		print("  %-34s %3d passed, %d failed" % [section_name, passed - passed_before, failed - failed_before])

	var async_sections: Array = [
		["selection_screen_scene", "_section_selection_scene"],
		["mission_scene_boot", "_section_mission_scene"],
		["arena_scene_boot", "_section_arena_scene"],
	]
	for entry in async_sections:
		section_name = str(entry[0])
		var passed_before := passed
		var failed_before := failed
		await call(str(entry[1]))
		print("  %-34s %3d passed, %d failed" % [section_name, passed - passed_before, failed - failed_before])

	section_name = "summary"
	print("")
	if not failures.is_empty():
		for line in failures:
			print("  FAILED: " + line)
	print("PHASE 3 TESTS: %d passed, %d failed" % [passed, failed])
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


func _approx(actual: Variant, expected: float, tolerance: float, label: String) -> void:
	var diff: float = absf(float(actual) - expected)
	if diff <= tolerance:
		passed += 1
	else:
		failed += 1
		failures.append("[%s] %s (expected %.4f +/- %.4f, got %.4f)" % [section_name, label, expected, tolerance, float(actual)])


func _hero_ids() -> Array:
	var ids: Array = []
	for entry in heroes_data.get("heroes", []):
		ids.append(str(entry.get("id", "")))
	return ids


func _hero_def(hero_id: String) -> Dictionary:
	for entry in heroes_data.get("heroes", []):
		if str(entry.get("id", "")) == hero_id:
			return entry
	return {}


func _ability_of(hero_id: String, slot: String) -> Dictionary:
	for entry in _hero_def(hero_id).get("abilities", []):
		if str(entry.get("slot", entry.get("inputSlot", ""))) == slot:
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
		else:
			base_dummy[key] = overrides[key]
	return base_dummy


func _new_engine(seed_value: int = 20261221) -> Variant:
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


func _fixture_ability(overrides: Dictionary) -> Dictionary:
	var a := {
		"id": "fixture_ability", "name": "Fixture Ability", "kind": "direct_damage", "targeting": "target_enemy",
		"manaCost": 0.0, "cooldownSeconds": 1.0, "baseDamage": 0.0, "damageScale": 1.0,
		"animation": "attack_primary", "vfx": "fixture",
	}
	for key in overrides:
		a[key] = overrides[key]
	return a


func _frames_for(hero_id: String) -> SpriteFrames:
	var path := "res://assets/sprites/heroes/%s/%s_frames.tres" % [hero_id, hero_id]
	if not ResourceLoader.exists(path):
		return null
	return load(path) as SpriteFrames


func _wait_frames(count: int) -> void:
	for i in count:
		await process_frame


func _wait_physics(count: int) -> void:
	for i in count:
		await physics_frame


# ---------------------------------------------------------------------------
# 1. Roster configuration (data + sprite-set bindings)
# ---------------------------------------------------------------------------

func _section_roster() -> void:
	_eq(_hero_ids(), HERO_ORDER, "heroes.json lists the five Phase 3 heroes in order")
	_eq(heroes_data.get("heroes", []).size(), 5, "roster has exactly five heroes")
	var primary_names := {}
	var ability_names := {}
	var primary_vfx := {}
	var ability_vfx := {}
	var stat_signatures := {}
	for hero in heroes_data.get("heroes", []):
		var id := str(hero.get("id", ""))
		for key in ["name", "role", "roleCode", "tagline", "description", "showcaseAnimation", "accentColor"]:
			_check(str(hero.get(key, "")) != "", "%s defines %s" % [id, key])
		_check(Color.html_is_valid(str(hero.get("accentColor", ""))), "%s accentColor is a valid colour" % id)
		var stats: Dictionary = hero.get("stats", {})
		for key in ["maxHp", "damage", "maxMana", "manaRegenPerSecond", "moveSpeed", "attackIntervalSeconds", "critChance"]:
			_check(float(stats.get(key, 0.0)) > 0.0, "%s stat %s > 0" % [id, key])
		_check(stats.has("defense") and float(stats.get("defense", -1.0)) >= 0.0, "%s defines defense" % id)
		var sig := "%s|%s|%s|%s|%s|%s|%s|%s" % [stats.get("maxHp"), stats.get("damage"), stats.get("maxMana"), stats.get("moveSpeed"), stats.get("attackIntervalSeconds"), stats.get("defense"), stats.get("critChance"), stats.get("manaRegenPerSecond")]
		_check(not stat_signatures.has(sig), "%s stat block is unique" % id)
		stat_signatures[sig] = id

		var abilities: Array = hero.get("abilities", [])
		_eq(abilities.size(), 2, "%s has primary + one ability (Phase 3 rule set)" % id)
		var slots: Array = []
		for ability in abilities:
			slots.append(str(ability.get("inputSlot", "")))
		_eq(slots, ["primary", "ability1"], "%s ability slots are primary and ability1" % id)
		var primary := _ability_of(id, "primary")
		var ability1 := _ability_of(id, "ability1")
		_check(float(primary.get("manaCost", -1.0)) == 0.0, "%s primary costs no mana" % id)
		_check(float(ability1.get("manaCost", 0.0)) > 0.0, "%s ability costs mana" % id)
		_check(float(primary.get("cooldownSeconds", 0.0)) > 0.0, "%s primary has a cooldown/interval" % id)
		_check(float(ability1.get("cooldownSeconds", 0.0)) >= 8.0, "%s ability has a real cooldown" % id)
		for ability in abilities:
			for key in ["name", "description", "kind", "targeting", "animation", "vfx"]:
				_check(str(ability.get(key, "")) != "", "%s %s defines %s" % [id, str(ability.get("id", "")), key])
			_check(str(ability.get("description", "")).length() > 40, "%s %s has an explanation for the selection panel" % [id, str(ability.get("id", ""))])
		primary_names[str(primary.get("name", ""))] = id
		ability_names[str(ability1.get("name", ""))] = id
		primary_vfx[str(primary.get("vfx", ""))] = id
		ability_vfx[str(ability1.get("vfx", ""))] = id

		# Sprite set binding: every animation the hero data references exists.
		var frames := _frames_for(id)
		_check(frames != null, "%s has a SpriteFrames resource" % id)
		if frames == null:
			continue
		for anim in SPRITE_ANIMS:
			for side in ["right", "left"]:
				_check(frames.has_animation(anim + "_" + side), "%s frames contain %s_%s" % [id, anim, side])
		for ability in abilities:
			var anim_name := str(ability.get("animation", ""))
			for side in ["right", "left"]:
				_check(frames.has_animation(anim_name + "_" + side), "%s ability animation %s_%s exists" % [id, anim_name, side])
		var idle := frames.get_frame_texture("idle_right", 0)
		_check(idle != null and int(idle.get_width()) == 96 and int(idle.get_height()) == 96, "%s sprite frame is a 96 x 96 cell" % id)
		var sprite: Node2D = HeroSpriteScript.new()
		_check(sprite.load_hero(id, 1.0), "%s HeroSprite loads its frames" % id)
		var steps: Array = HeroSpriteScript.showcase_steps_for(hero, sprite)
		var step_anims: Array = []
		for step in steps:
			step_anims.append(str(step.get("anim", "")))
		if sprite.has_anim("showcase"):
			# Phase 8: dedicated signature showcase strip (idle, signature action, settle).
			_eq(steps.size(), 1, "%s showcase loop is one dedicated showcase step" % id)
			_eq(step_anims, ["showcase"], "%s showcase step plays the showcase animation" % id)
			_check(str(steps[0].get("tag", "")) == "ability", "%s showcase step carries the accent tag" % id)
			_check(sprite.anim_length("showcase") >= 1.5 and sprite.anim_length("showcase") <= 2.5, "%s showcase loop is 1.5-2.5 s long (%.2f s)" % [id, sprite.anim_length("showcase")])
			_check(frames.get_frame_count("showcase_right") >= 10, "%s showcase strip has a full animation (%d frames)" % [id, frames.get_frame_count("showcase_right")])
			for side in ["right", "left"]:
				var show_tex := frames.get_frame_texture("showcase_" + side, 0)
				_check(show_tex != null and int(show_tex.get_width()) == 96 and int(show_tex.get_height()) == 96, "%s showcase_%s frame is a 96 x 96 cell" % [id, side])
		else:
			_check(steps.size() >= 3, "%s showcase loop has several poses" % id)
			_check(step_anims.has("idle"), "%s showcase loop starts from idle" % id)
			_check(step_anims.has(str(primary.get("animation", ""))), "%s showcase loop plays the primary attack" % id)
			_check(step_anims.has(str(ability1.get("animation", ""))), "%s showcase loop plays the signature ability" % id)
			for anim_name in step_anims:
				_check(sprite.has_anim(anim_name), "%s showcase step %s exists in the sprite set" % [id, anim_name])
		_approx(float(sprite.anim_length("idle")), 4.0 / 6.0, 0.05, "%s idle animation length matches 4 frames at 6 fps" % id)
		sprite.free()
	_eq(primary_names.size(), 5, "all five primary attack names are unique")
	_eq(ability_names.size(), 5, "all five ability names are unique")
	_eq(primary_vfx.size(), 5, "all five primary vfx ids are unique")
	_eq(ability_vfx.size(), 5, "all five ability vfx ids are unique")


# ---------------------------------------------------------------------------
# 2. Archer (long range, low HP, high fast damage; Volley)
# ---------------------------------------------------------------------------

func _section_archer() -> void:
	var def := _hero_def("archer")
	var stats: Dictionary = def.get("stats", {})
	_eq(float(stats.get("maxHp", 0.0)), 90.0, "Archer has low HP (90)")
	var all_hp: Array = []
	for hero in heroes_data.get("heroes", []):
		all_hp.append(float(hero.get("stats", {}).get("maxHp", 0.0)))
	all_hp.sort()
	_eq(float(stats.get("maxHp", 0.0)), float(all_hp[0]), "Archer has the lowest HP of the roster")
	_eq(float(stats.get("moveSpeed", 0.0)), 250.0, "Archer is the fastest hero (250)")
	_approx(float(stats.get("attackIntervalSeconds", 0.0)), 0.38, 0.0001, "Archer attacks fastest (0.38 s)")
	_approx(float(stats.get("critChance", 0.0)), 0.2, 0.0001, "Archer has the highest crit chance (20%)")
	var primary := _ability_of("archer", "primary")
	var volley := _ability_of("archer", "ability1")
	_eq(str(primary.get("name", "")), "Longbow Shot", "Archer primary is Longbow Shot")
	_eq(str(primary.get("kind", "")), "projectile", "Longbow Shot fires a projectile")
	var all_range: Array = []
	for hero in heroes_data.get("heroes", []):
		all_range.append(float(hero.get("abilities", [])[0].get("range", 0.0)))
	all_range.sort()
	_eq(float(primary.get("range", 0.0)), float(all_range[all_range.size() - 1]), "Longbow Shot has the longest range in the roster")
	_eq(float(primary.get("projectileSpeed", 0.0)), 720.0, "Archer arrow is the fastest projectile (720 px/s)")

	# Fast arrow: 14 damage at 300 px, cooldown gating, quick follow-up.
	var e: Variant = _new_engine()
	var archer: Variant = _spawn_hero(e, "archer", 100)
	var near: Variant = _spawn_dummy(e, "near", 300)
	var cast: Dictionary = e.try_cast(archer, "primary", {"dir": Vector2(1, 0)})
	_check(bool(cast.get("ok", false)), "Longbow Shot cast succeeds")
	_eq(e.projectiles.size(), 1, "one arrow in flight")
	_advance(e, 0.05)
	_eq(float(near.stats.hp), 300.0, "arrow still travelling at 0.05 s")
	_advance(e, 0.25)
	_eq(float(near.stats.hp), 286.0, "arrow hits for 14")
	_eq(str(e.try_cast(archer, "primary", {"dir": Vector2(1, 0)}).get("reason", "")), "cooldown", "second shot blocked during the 0.38 s interval")
	_advance(e, 0.1)
	_check(bool(e.try_cast(archer, "primary", {"dir": Vector2(1, 0)}).get("ok", false)), "second shot allowed after the interval")
	_advance(e, 0.3)
	_eq(float(near.stats.hp), 272.0, "second arrow hits for 14")

	# Long range: hits a target 560 px away.
	var e2: Variant = _new_engine()
	var archer2: Variant = _spawn_hero(e2, "archer", 100)
	var far: Variant = _spawn_dummy(e2, "far", 660)
	e2.try_cast(archer2, "primary", {"dir": Vector2(1, 0)})
	_advance(e2, 0.65)
	_eq(float(far.stats.hp), 300.0, "arrow at 560 px still in flight at 0.65 s")
	_advance(e2, 0.15)
	_eq(float(far.stats.hp), 286.0, "arrow hits a target 560 px away")

	# Volley: area barrage at the cursor clamped to 420 px, 170 radius, 5 ticks, multiple enemies.
	var e3: Variant = _new_engine()
	var archer3: Variant = _spawn_hero(e3, "archer", 100)
	var a: Variant = _spawn_dummy(e3, "a", 480)
	var b: Variant = _spawn_dummy(e3, "b", 560)
	var outside: Variant = _spawn_dummy(e3, "outside", 900)
	e3.events.clear()
	var vcast: Dictionary = e3.try_cast(archer3, "ability1", {"point": Vector2(1200, GROUND), "dir": Vector2(1, 0)})
	_check(bool(vcast.get("ok", false)), "Volley cast starts")
	_eq(archer3.stats.mana, 45.0, "Volley costs 35 mana")
	_approx(float(vcast.get("castSeconds", 0.0)), 0.25, 0.0001, "Volley has a 0.25 s cast")
	_advance(e3, 0.25)
	_eq(e3.areas.size(), 1, "Volley area spawned when the cast completes")
	var spawn_ev: Dictionary = e3.events_of("area_spawned")[0]
	_approx(spawn_ev.get("position", Vector2.ZERO).x, 520.0, 0.01, "Volley area clamped to 420 px from the Archer")
	_eq(float(spawn_ev.get("radius", 0.0)), 170.0, "Volley radius 170")
	_eq(int(spawn_ev.get("ticks", 0)), 5, "Volley fires 5 ticks")
	_check(archer3.cooldown_of("volley") > 9.9, "Volley cooldown starts at cast completion")
	_check(str(archer3.ability_in_slot("ability1").get("animation", "")) == "ability_volley", "Volley plays the ability_volley animation")
	_advance(e3, 0.15)
	_eq(float(a.stats.hp), 300.0, "no tick before 0.25 s after spawn")
	_advance(e3, 0.10)
	_eq(float(a.stats.hp), 290.0, "tick 1 hits dummy A for 10")
	_eq(float(b.stats.hp), 290.0, "tick 1 hits dummy B for 10 (multiple enemies)")
	_advance(e3, 0.25)
	_eq(float(a.stats.hp), 280.0, "tick 2 hits")
	_advance(e3, 0.75)
	_eq(float(a.stats.hp), 250.0, "all 5 ticks hit dummy A (50 damage)")
	_eq(float(b.stats.hp), 250.0, "all 5 ticks hit dummy B (50 damage)")
	_eq(float(outside.stats.hp), 300.0, "dummy outside the 170 px radius is untouched")
	_eq(e3.events_of("area_tick").size(), 5, "five area tick events")
	_eq(e3.areas.size(), 0, "Volley area expires")
	_eq(str(e3.try_cast(archer3, "ability1", {"point": Vector2(400, GROUND)}).get("reason", "")), "cooldown", "Volley blocked by its cooldown")


# ---------------------------------------------------------------------------
# 3. Templar (defensive frontline; Sword Slash; Shield)
# ---------------------------------------------------------------------------

func _section_templar() -> void:
	var def := _hero_def("templar")
	var stats: Dictionary = def.get("stats", {})
	_eq(float(stats.get("maxHp", 0.0)), 170.0, "Templar has high HP (170)")
	_approx(float(stats.get("defense", 0.0)), 0.25, 0.0001, "Templar has 25% defense")
	_eq(float(stats.get("moveSpeed", 0.0)), 205.0, "Templar is the slowest hero (205)")
	var all_hp: Array = []
	var all_def: Array = []
	for hero in heroes_data.get("heroes", []):
		all_hp.append(float(hero.get("stats", {}).get("maxHp", 0.0)))
		all_def.append(float(hero.get("stats", {}).get("defense", 0.0)))
	all_hp.sort()
	all_def.sort()
	_eq(float(stats.get("maxHp", 0.0)), float(all_hp[all_hp.size() - 1]), "Templar has the highest HP of the roster")
	_eq(float(stats.get("defense", 0.0)), float(all_def[all_def.size() - 1]), "Templar has the highest defense of the roster")
	var primary := _ability_of("templar", "primary")
	var shield := _ability_of("templar", "ability1")
	_eq(str(primary.get("name", "")), "Sword Slash", "Templar primary is Sword Slash")
	_eq(str(primary.get("kind", "")), "melee_arc", "Sword Slash is a melee arc")
	_eq(str(shield.get("name", "")), "Shield", "Templar ability is Shield (2026-12-21 rules)")
	_eq(str(shield.get("kind", "")), "shield", "Shield kind is shield")

	# Sword Slash: 110 degree arc, 84 px reach, 18 damage, knockback.
	var e: Variant = _new_engine()
	var templar: Variant = _spawn_hero(e, "templar", 100)
	var front: Variant = _spawn_dummy(e, "front", 150)
	var back: Variant = _spawn_dummy(e, "back", 50)
	var far: Variant = _spawn_dummy(e, "far", 215)
	e.events.clear()
	var cast: Dictionary = e.try_cast(templar, "primary", {"dir": Vector2(1, 0)})
	_check(bool(cast.get("ok", false)), "Sword Slash cast succeeds")
	_eq(float(front.stats.hp), 282.0, "Sword Slash deals 18")
	_eq(float(back.stats.hp), 300.0, "target behind the Templar is not hit")
	_eq(float(far.stats.hp), 300.0, "target beyond the 84 px reach is not hit")
	_check(front.knockback_velocity.x > 79.0, "Sword Slash applies 80 knockback")
	_approx(templar.cooldown_of("sword_slash"), 0.55, 0.0001, "Sword Slash interval 0.55 s")
	_eq(str(e.try_cast(templar, "primary", {"dir": Vector2(1, 0)}).get("reason", "")), "cooldown", "Sword Slash blocked during the interval")
	var result: Dictionary = e.events_of("cast_completed")[0]["result"]
	_eq(int(result.get("arcDegrees", 0)), 110, "Sword Slash arc is 110 degrees")

	# Shield: 40 mana, 0.30 s cast, 60 absorb for 6 s, 11 s cooldown; self when no ally at cursor.
	var e2: Variant = _new_engine()
	var t2: Variant = _spawn_hero(e2, "templar", 100)
	var ally: Variant = _spawn_hero(e2, "archer", 220)
	e2.events.clear()
	var scast: Dictionary = e2.try_cast(t2, "ability1", {"point": Vector2(220, GROUND), "dir": Vector2(1, 0)})
	_check(bool(scast.get("ok", false)), "Shield cast starts")
	_eq(str(scast.get("targetId", "")), "archer", "Shield selects the ally at the cursor")
	_eq(t2.stats.mana, 30.0, "Shield costs 40 mana")
	_advance(e2, 0.2)
	_eq(ally.status.shield_pool, 0.0, "shield not applied before the 0.30 s cast ends")
	_advance(e2, 0.11)
	_eq(ally.status.shield_pool, 60.0, "ally gains a 60 point shield")
	_approx(ally.status.shield_time, 6.0, 0.08, "shield lasts 6 s")
	_eq(t2.status.shield_pool, 0.0, "Templar gets no shield when an ally is picked")
	_approx(t2.cooldown_of("shield"), 11.0, 0.05, "Shield cooldown 11 s")
	_check(str(t2.ability_in_slot("ability1").get("animation", "")) == "ability_shield", "Shield plays the ability_shield animation")

	# Absorb on the shielded Archer (0% defense): a 30 damage hit is fully absorbed.
	var hit1: Dictionary = ally.take_damage(_make_stats({"damage": 0}), _fixture_ability({"baseDamage": 30.0}))
	_eq(int(hit1["amount"]), 30, "hit is 30 on the Archer")
	_eq(float(hit1["absorbed"]), 30.0, "shield absorbs the full hit")
	_eq(float(ally.stats.hp), ally.stats.max_hp(), "ally HP untouched while the shield holds")
	_eq(ally.status.shield_pool, 30.0, "shield pool reduced to 30")
	var hit2: Dictionary = ally.take_damage(_make_stats({"damage": 0}), _fixture_ability({"baseDamage": 50.0}))
	_eq(int(hit2["amount"]), 50, "second hit is 50")
	_eq(float(hit2["absorbed"]), 30.0, "remaining 30 absorbed")
	_eq(float(hit2["hp_damage"]), 20.0, "only the overflow reaches HP")
	_eq(float(ally.stats.hp), ally.stats.max_hp() - 20.0, "ally loses 20 HP")
	_eq(bool(hit2["shield_broken"]), true, "shield breaks at zero")

	# Self shield when no ally is near the cursor; cast does not restrict the Templar.
	var e3: Variant = _new_engine()
	var t3: Variant = _spawn_hero(e3, "templar", 100)
	var post: Variant = _spawn_dummy(e3, "post", 150)
	t3.stats.mana = 70.0
	e3.try_cast(t3, "ability1", {"point": Vector2(600, GROUND), "dir": Vector2(1, 0)})
	e3.apply_movement(t3, 0.1, 1.0, false)
	_approx(t3.position.x, 120.5, 0.01, "Templar keeps moving during the Shield cast")
	_advance(e3, 0.32)
	_eq(t3.status.shield_pool, 60.0, "no ally at the cursor -> self shield")
	_check(bool(e3.try_cast(t3, "primary", {"dir": Vector2(1, 0)}).get("ok", false)), "Templar can still attack while shielded")
	_eq(float(post.stats.hp), 282.0, "Sword Slash still works with a shield up")
	_advance(e3, 6.1)
	_eq(t3.status.shield_pool, 0.0, "self shield expires after 6 s")


# ---------------------------------------------------------------------------
# 4. Berserker (aggressive melee; Dual Axe Swing; Enrage)
# ---------------------------------------------------------------------------

func _section_berserker() -> void:
	var def := _hero_def("berserker")
	var stats: Dictionary = def.get("stats", {})
	_eq(float(stats.get("maxHp", 0.0)), 140.0, "Berserker has high HP (140)")
	_eq(float(stats.get("damage", 0.0)), 21.0, "Berserker has the highest damage per hit (21)")
	var all_dmg: Array = []
	for hero in heroes_data.get("heroes", []):
		all_dmg.append(float(hero.get("stats", {}).get("damage", 0.0)))
	all_dmg.sort()
	_eq(float(stats.get("damage", 0.0)), float(all_dmg[all_dmg.size() - 1]), "Berserker damage is the roster maximum")
	var primary := _ability_of("berserker", "primary")
	var enrage := _ability_of("berserker", "ability1")
	_eq(str(primary.get("name", "")), "Dual Axe Swing", "Berserker primary is Dual Axe Swing")
	_eq(str(primary.get("kind", "")), "melee_arc", "Dual Axe Swing is a melee arc")
	_eq(str(enrage.get("name", "")), "Enrage", "Berserker ability is Enrage")
	_eq(str(enrage.get("kind", "")), "self_buff", "Enrage is a self buff")
	_eq(str(enrage.get("targeting", "")), "self", "Enrage ignores the cursor")
	var kinds: Array = []
	for hero in heroes_data.get("heroes", []):
		for ability in hero.get("abilities", []):
			if str(ability.get("kind", "")) == "block":
				kinds.append(hero.get("id", ""))
	_check(not kinds.has("berserker"), "Berserker has no block ability")

	# Dual Axe Swing: 100 degree arc, 80 px, 23 damage, 110 knockback, 0.42 s interval.
	var e: Variant = _new_engine()
	var zerker: Variant = _spawn_hero(e, "berserker", 100)
	var post: Variant = _spawn_dummy(e, "post", 150)
	var behind: Variant = _spawn_dummy(e, "behind", 50)
	var out_of_reach: Variant = _spawn_dummy(e, "reach", 190)
	e.events.clear()
	_check(bool(e.try_cast(zerker, "primary", {"dir": Vector2(1, 0)}).get("ok", false)), "Dual Axe Swing cast succeeds")
	_eq(float(post.stats.hp), 279.0, "Dual Axe Swing deals 21")
	_eq(float(behind.stats.hp), 300.0, "target behind is not hit")
	_eq(float(out_of_reach.stats.hp), 300.0, "target beyond 80 px is not hit")
	_check(post.knockback_velocity.x > 109.0, "Dual Axe Swing applies 110 knockback")
	_approx(zerker.cooldown_of("dual_axe_swing"), 0.42, 0.0001, "Dual Axe Swing interval 0.42 s")
	var result: Dictionary = e.events_of("cast_completed")[0]["result"]
	_eq(int(result.get("arcDegrees", 0)), 100, "Dual Axe Swing arc is 100 degrees")

	# Enrage: 30 mana, 18 s cooldown, 6 s duration; +40% damage, +35% attack speed, +10% move speed.
	var e2: Variant = _new_engine()
	var z2: Variant = _spawn_hero(e2, "berserker", 100)
	var target: Variant = _spawn_dummy(e2, "target", 150)
	e2.events.clear()
	var cast: Dictionary = e2.try_cast(z2, "ability1", {})
	_check(bool(cast.get("ok", false)), "Enrage cast succeeds")
	_eq(z2.stats.mana, 30.0, "Enrage costs 30 mana")
	_eq(z2.stats.damage_percent, 40.0, "Enrage adds 40% damage")
	_eq(z2.stats.attack_speed_percent, 35.0, "Enrage adds 35% attack speed")
	_eq(z2.stats.move_speed_percent, 10.0, "Enrage adds 10% move speed")
	_approx(z2.stats.damage(), 29.4, 0.001, "Enraged damage 21 x 1.4 = 29.4")
	_approx(z2.stats.attack_interval(), 0.42 / 1.35, 0.0005, "Enraged attack interval 0.42 / 1.35 = 0.311 s")
	_approx(z2.stats.move_speed(), 253.0, 0.001, "Enraged move speed 230 x 1.1 = 253")
	_eq(z2.buffs_debug().size(), 1, "Enrage shows one buff (HUD buff list + aura)")
	_eq(str(z2.buffs_debug()[0].get("id", "")), "enrage_buff", "Enrage buff id enrage_buff")
	_approx(z2.buffs_debug()[0].get("remaining", 0.0), 6.0, 0.001, "Enrage lasts 6 s")
	_approx(z2.cooldown_of("enrage"), 18.0, 0.001, "Enrage cooldown 18 s")
	_check(not e2.events_of("buff_applied").is_empty(), "buff_applied event fires for the Enrage VFX")
	_check(str(z2.ability_in_slot("ability1").get("animation", "")) == "ability_enrage", "Enrage plays ability_enrage")
	_eq(str(z2.ability_in_slot("ability1").get("vfx", "")), "enrage_aura", "Enrage vfx id is enrage_aura")

	e2.try_cast(z2, "primary", {"dir": Vector2(1, 0)})
	_eq(float(target.stats.hp), 271.0, "Enraged axe hit: 21 x 1.4 = 29.4 -> 29")
	_approx(z2.cooldown_of("dual_axe_swing"), 0.42 / 1.35, 0.0005, "Enraged attack cooldown is shorter (0.311 s)")
	_advance(e2, 5.9)
	_check(z2.status.has_buff("enrage_buff"), "Enrage still active at 5.9 s")
	_eq(str(e2.try_cast(z2, "ability1", {}).get("reason", "")), "cooldown", "Enrage cannot be re-cast during its cooldown")
	_advance(e2, 0.2)
	_check(not z2.status.has_buff("enrage_buff"), "Enrage expires after 6 s")
	_eq(z2.stats.damage(), 21.0, "base damage restored")
	_approx(z2.stats.attack_interval(), 0.42, 0.0001, "base attack interval restored")
	_eq(z2.stats.move_speed(), 230.0, "base move speed restored")
	_check(not e2.events_of("buff_expired").is_empty(), "buff_expired event ends the VFX")


# ---------------------------------------------------------------------------
# 5. Healer (support; Radiant Bolt; Heal AOE)
# ---------------------------------------------------------------------------

func _section_healer() -> void:
	var def := _hero_def("healer")
	var stats: Dictionary = def.get("stats", {})
	_eq(float(stats.get("maxHp", 0.0)), 115.0, "Healer has moderate HP (115)")
	_eq(float(stats.get("damage", 0.0)), 14.0, "Healer has the lowest basic DPS (14 per bolt, 0.6 s)")
	_eq(float(stats.get("maxMana", 0.0)), 120.0, "Healer has the largest mana pool (120)")
	_approx(float(stats.get("manaRegenPerSecond", 0.0)), 8.0, 0.0001, "Healer mana regen 8/s")
	var all_dmg: Array = []
	for hero in heroes_data.get("heroes", []):
		all_dmg.append(float(hero.get("stats", {}).get("damage", 0.0)))
	all_dmg.sort()
	_eq(float(stats.get("damage", 0.0)), float(all_dmg[0]), "Healer damage is the roster minimum")
	var primary := _ability_of("healer", "primary")
	var heal := _ability_of("healer", "ability1")
	_eq(str(primary.get("name", "")), "Radiant Bolt", "Healer primary is Radiant Bolt")
	_eq(str(primary.get("kind", "")), "projectile", "Radiant Bolt is a projectile")
	_eq(str(primary.get("vfx", "")), "radiant_bolt", "Radiant Bolt vfx")
	_eq(float(primary.get("range", 0.0)), 280.0, "Radiant Bolt is short range (280)")
	_eq(str(heal.get("name", "")), "Heal", "Healer ability is Heal AOE (2026-12-21 rules)")
	_eq(str(heal.get("kind", "")), "area_heal", "Heal kind is area_heal")
	_eq(str(heal.get("targeting", "")), "aimed_point", "Heal targets the cursor area")
	_eq(float(heal.get("radius", 0.0)), 100.0, "Heal radius 100")
	_eq(float(heal.get("healing", 0.0)), 30.0, "Heal restores 30 HP")

	# Radiant Bolt: 11 magic damage, never heals; short range.
	var e: Variant = _new_engine()
	var healer: Variant = _spawn_hero(e, "healer", 100)
	var ally: Variant = _spawn_hero(e, "templar", 90)
	var target: Variant = _spawn_dummy(e, "target", 180)
	var far: Variant = _spawn_dummy(e, "far", 460)
	healer.stats.hp = 60.0
	ally.stats.hp = 60.0
	e.events.clear()
	_check(bool(e.try_cast(healer, "primary", {"dir": Vector2(1, 0)}).get("ok", false)), "Radiant Bolt cast succeeds")
	_advance(e, 0.25)
	_eq(float(target.stats.hp), 286.0, "Radiant Bolt deals 14 magic damage")
	_eq(float(healer.stats.hp), 60.0, "Radiant Bolt never heals the caster")
	_eq(float(ally.stats.hp), 60.0, "Radiant Bolt never heals allies")
	_eq(e.events_of("heal").size(), 0, "Radiant Bolt emits no heal events")
	_approx(healer.cooldown_of("radiant_bolt"), 0.35, 0.06, "Radiant Bolt 0.60 s interval counts down after the cast (0.35 s left)")
	var e1b: Variant = _new_engine()
	var h1b: Variant = _spawn_hero(e1b, "healer", 100)
	var far_dummy: Variant = _spawn_dummy(e1b, "far", 460)
	e1b.try_cast(h1b, "primary", {"dir": Vector2(1, 0)})
	_advance(e1b, 0.8)
	_eq(float(far_dummy.stats.hp), 300.0, "Radiant Bolt expires at 280 px (target at 360 px is untouched)")

	# Heal AOE at the cursor: restores 30 HP to living allies inside the 100 px area.
	var e2: Variant = _new_engine()
	var healer2: Variant = _spawn_hero(e2, "healer", 100)
	var templar2: Variant = _spawn_hero(e2, "templar", 160)
	var far_ally: Variant = _spawn_hero(e2, "archer", 700)
	var enemy: Variant = _spawn_dummy(e2, "enemy", 130)
	healer2.stats.hp = 60.0
	templar2.stats.hp = 50.0
	far_ally.stats.hp = 40.0
	e2.events.clear()
	var hcast: Dictionary = e2.try_cast(healer2, "ability1", {"point": Vector2(130, GROUND), "dir": Vector2(1, 0)})
	_check(bool(hcast.get("ok", false)), "Heal cast starts")
	_eq(healer2.stats.mana, 80.0, "Heal costs 40 mana")
	_approx(float(hcast.get("castSeconds", 0.0)), 0.35, 0.0001, "Heal has a 0.35 s cast")
	_advance(e2, 0.34)
	_eq(float(templar2.stats.hp), 50.0, "Heal has not landed before 0.35 s")
	_advance(e2, 0.02)
	_eq(float(healer2.stats.hp), 90.0, "Heal restores 30 HP to the Healer inside the area")
	_eq(float(templar2.stats.hp), 80.0, "Heal restores 30 HP to the ally inside the area")
	_eq(float(far_ally.stats.hp), 40.0, "ally outside the 100 px area is not healed")
	_eq(float(enemy.stats.hp), 300.0, "Heal never affects or heals enemies")
	_eq(e2.events_of("heal").size(), 2, "two heal events (Healer and ally)")
	_approx(healer2.cooldown_of("heal"), 10.0, 0.05, "Heal cooldown 10 s")
	_eq(str(e2.try_cast(healer2, "ability1", {"point": Vector2(130, GROUND)}).get("reason", "")), "cooldown", "Heal blocked by its cooldown")
	_check(str(healer2.ability_in_slot("ability1").get("animation", "")) == "ability_heal", "Heal plays the ability_heal animation")

	# Heal never overheals, and the cursor area clamps to 480 px.
	var e3: Variant = _new_engine()
	var h3: Variant = _spawn_hero(e3, "healer", 100)
	h3.stats.hp = 110.0
	e3.try_cast(h3, "ability1", {"point": Vector2(100, GROUND), "dir": Vector2(1, 0)})
	_advance(e3, 0.36)
	_eq(float(h3.stats.hp), 115.0, "Heal caps at maximum HP (110 + 30 -> 115)")
	var e4: Variant = _new_engine()
	var h4: Variant = _spawn_hero(e4, "healer", 100)
	var far_ally4: Variant = _spawn_hero(e4, "templar", 700)
	far_ally4.stats.hp = 50.0
	e4.try_cast(h4, "ability1", {"point": Vector2(2000, GROUND), "dir": Vector2(1, 0)})
	_advance(e4, 0.36)
	var completed: Dictionary = e4.events_of("cast_completed")[0]
	_approx(completed.get("aim_point", Vector2.ZERO).x, 580.0, 0.01, "Heal aim point clamps to 480 px from the Healer")
	_eq(float(far_ally4.stats.hp), 50.0, "ally at 700 px is outside the clamped Heal area")


# ---------------------------------------------------------------------------
# 6. Mage (ranged magic + crowd control; Fireball; Ice Blast)
# ---------------------------------------------------------------------------

func _section_mage() -> void:
	var def := _hero_def("mage")
	var stats: Dictionary = def.get("stats", {})
	_eq(float(stats.get("maxHp", 0.0)), 100.0, "Mage has moderate HP (100)")
	_eq(float(stats.get("damage", 0.0)), 20.0, "Mage damage 20")
	_approx(float(stats.get("attackIntervalSeconds", 0.0)), 0.62, 0.0001, "Mage attack interval 0.62 s")
	var primary := _ability_of("mage", "primary")
	var ice := _ability_of("mage", "ability1")
	_eq(str(primary.get("name", "")), "Fireball", "Mage primary is Fireball")
	_eq(str(primary.get("vfx", "")), "fireball", "Fireball vfx id")
	_eq(str(primary.get("damageType", "")), "magic", "Fireball deals magic damage")
	_eq(str(ice.get("name", "")), "Ice Blast", "Mage ability is Ice Blast")
	_eq(str(ice.get("kind", "")), "area_freeze", "Ice Blast kind is area_freeze")
	_eq(float(ice.get("freezeSeconds", 0.0)), 3.0, "Ice Blast freezes for 3 s")

	# Fireball: 20 magic damage on hit, 50% splash within 36 px, 0.62 s interval.
	var e: Variant = _new_engine()
	var mage: Variant = _spawn_hero(e, "mage", 100)
	var hit: Variant = _spawn_dummy(e, "hit", 300)
	e.events.clear()
	_check(bool(e.try_cast(mage, "primary", {"dir": Vector2(1, 0)}).get("ok", false)), "Fireball cast succeeds")
	_advance(e, 0.4)
	_eq(float(hit.stats.hp), 300.0, "Fireball still flying at 0.40 s (430 px/s from 100 to 300)")
	_advance(e, 0.1)
	_eq(float(hit.stats.hp), 280.0, "Fireball hits for 20 magic damage")
	_eq(str(e.try_cast(mage, "primary", {"dir": Vector2(1, 0)}).get("reason", "")), "cooldown", "Fireball blocked during the 0.62 s interval")
	var e1b: Variant = _new_engine()
	var m1b: Variant = _spawn_hero(e1b, "mage", 100)
	var direct: Variant = _spawn_dummy(e1b, "direct", 300)
	var splash: Variant = _spawn_dummy(e1b, "splash", 325)
	var away: Variant = _spawn_dummy(e1b, "away", 420)
	# Aim at the dummy (cursor on its body): the fireball leaves the staff and flies to the aim point.
	e1b.try_cast(m1b, "primary", {"dir": Vector2(1, 0), "point": Vector2(direct.center().x, direct.center().y)})
	_advance(e1b, 0.5)
	_eq(float(direct.stats.hp), 280.0, "direct hit 20")
	_eq(float(splash.stats.hp), 290.0, "splash target within 36 px takes 50% (10)")
	_eq(float(away.stats.hp), 300.0, "target outside the splash radius is untouched")

	# Ice Blast: area at the cursor (clamped to 380 px), 150 radius, 16 damage, freeze 3 s, immunity 6 s.
	var e2: Variant = _new_engine()
	var mage2: Variant = _spawn_hero(e2, "mage", 100)
	var bolt := _fixture_ability({"id": "dummy_bolt", "name": "Dummy Bolt", "kind": "projectile", "targeting": "aimed_direction", "cooldownSeconds": 1.0, "damageScale": 0.0, "baseDamage": 1.0, "range": 200.0, "projectileSpeed": 300.0, "projectileRadius": 4.0})
	var in_a: Variant = _spawn_dummy(e2, "in_a", 420, GROUND, {"stats": {"moveSpeed": 150}, "attacks": [bolt]})
	var in_b: Variant = _spawn_dummy(e2, "in_b", 470, GROUND, {"stats": {"moveSpeed": 150}})
	var outside: Variant = _spawn_dummy(e2, "outside", 700)
	e2.events.clear()
	var cast: Dictionary = e2.try_cast(mage2, "ability1", {"point": Vector2(900, GROUND), "dir": Vector2(1, 0)})
	_check(bool(cast.get("ok", false)), "Ice Blast cast starts")
	_eq(mage2.stats.mana, 65.0, "Ice Blast costs 45 mana")
	_approx(float(cast.get("castSeconds", 0.0)), 0.45, 0.0001, "Ice Blast cast time 0.45 s")
	_advance(e2, 0.44)
	_eq(float(in_a.stats.hp), 300.0, "Ice Blast lands only after 0.45 s")
	_advance(e2, 0.02)
	var blast: Dictionary = e2.events_of("area_pulse")[0]
	_approx(blast.get("position", Vector2.ZERO).x, 480.0, 0.01, "Ice Blast aim point clamps to 380 px from the Mage")
	_eq(float(blast.get("radius", 0.0)), 150.0, "Ice Blast radius 150")
	_eq(float(in_a.stats.hp), 284.0, "Ice Blast deals 16 to enemy A")
	_eq(float(in_b.stats.hp), 284.0, "Ice Blast deals 16 to enemy B")
	_eq(float(outside.stats.hp), 300.0, "enemy outside the 150 px radius is untouched")
	_check(in_a.is_frozen() and in_b.is_frozen(), "enemies in the area are frozen")
	_approx(in_a.status.freeze_remaining, 3.0, 0.06, "freeze lasts 3 s")
	_check(str(e2.try_cast(in_a, "primary", {}).get("reason", "")) == "frozen", "frozen enemy cannot attack")
	e2.apply_movement(in_a, 0.5, 1.0, true)
	_eq(in_a.position.x, 420.0, "frozen enemy cannot move")
	_eq(in_a.position.y, GROUND, "frozen enemy cannot jump")
	_approx(mage2.cooldown_of("ice_blast"), 12.0, 0.05, "Ice Blast cooldown 12 s")
	_check(str(mage2.ability_in_slot("ability1").get("animation", "")) == "ability_ice_blast", "Ice Blast plays ability_ice_blast")

	# Freeze immunity prevents repeated freezing.
	_advance(e2, 3.05)
	_check(not in_a.is_frozen(), "freeze ends after 3 s")
	_approx(in_a.status.freeze_immunity, 6.0, 0.1, "frozen target gains 6 s freeze immunity")
	_check(in_a.status.strongest_slow_percent() == 0.0, "post-freeze slow (2 s) already ended")
	# Direct API: a second freeze during immunity is refused, accepted after 6 s.
	_eq(in_a.apply_freeze(3.0), false, "repeated freeze blocked during immunity")
	_check(not in_a.is_frozen(), "target stays unfrozen while immune")
	_advance(e2, 6.1)
	_eq(in_a.status.freeze_immunity, 0.0, "immunity expires after 6 s")
	_eq(in_a.apply_freeze(3.0), true, "freeze works again after immunity ends")
	_check(in_a.is_frozen(), "target frozen again after immunity ends")
	_advance(e2, 3.05)
	# A second Ice Blast cast while targets are immune deals damage but does not re-freeze.
	var e3: Variant = _new_engine()
	var m3: Variant = _spawn_hero(e3, "mage", 100)
	var tank: Variant = _spawn_dummy(e3, "tank", 400, GROUND, {"stats": {"maxHp": 400, "moveSpeed": 150}})
	tank.apply_freeze(3.0)
	_advance(e3, 3.1)
	_check(tank.status.freeze_immunity > 5.5, "tank immune 3.1 s after the first freeze")
	e3.try_cast(m3, "ability1", {"point": Vector2(400, GROUND), "dir": Vector2(1, 0)})
	_advance(e3, 0.5)
	_eq(float(tank.stats.hp), 384.0, "Ice Blast still deals 16 damage during immunity")
	_check(not tank.is_frozen(), "Ice Blast does not freeze an immune target")
	_check(not e3.events_of("freeze_immune").is_empty(), "freeze_immune event explains the blocked freeze")


# ---------------------------------------------------------------------------
# 7. The five heroes feel different
# ---------------------------------------------------------------------------

func _section_feel() -> void:
	# (a) Pairwise feature comparison: every pair differs in at least 5 dimensions.
	var features: Dictionary = {}
	for hero in heroes_data.get("heroes", []):
		var id := str(hero.get("id", ""))
		var stats: Dictionary = hero.get("stats", {})
		var primary := _ability_of(id, "primary")
		var ability1 := _ability_of(id, "ability1")
		features[id] = {
			"hp": float(stats.get("maxHp", 0.0)),
			"damage": float(stats.get("damage", 0.0)),
			"mana": float(stats.get("maxMana", 0.0)),
			"speed": float(stats.get("moveSpeed", 0.0)),
			"interval": float(stats.get("attackIntervalSeconds", 0.0)),
			"defense": float(stats.get("defense", 0.0)),
			"primaryKind": str(primary.get("kind", "")),
			"primaryRange": float(primary.get("range", 0.0)),
			"abilityKind": str(ability1.get("kind", "")),
			"abilityVfx": str(ability1.get("vfx", "")),
		}
	var ids: Array = _hero_ids()
	for i in ids.size():
		for j in range(i + 1, ids.size()):
			var a: Dictionary = features[ids[i]]
			var b: Dictionary = features[ids[j]]
			var diffs := 0
			for key in a.keys():
				if a[key] != b[key]:
					diffs += 1
			_check(diffs >= 5, "%s vs %s differ in at least 5 dimensions (%d)" % [ids[i], ids[j], diffs])

	# (b) Mobility in one second of movement.
	var speeds := {}
	for hero in heroes_data.get("heroes", []):
		var id := str(hero.get("id", ""))
		var e: Variant = _new_engine()
		var c: Variant = _spawn_hero(e, id, 100)
		e.apply_movement(c, 1.0, 1.0, false)
		speeds[id] = float(c.position.x - 100.0)
	var values: Array = []
	for id in speeds:
		values.append(snappedf(float(speeds[id]), 0.01))
		var hero_stats: Dictionary = _hero_def(id)["stats"]
		_check(absf(float(speeds[id]) - float(hero_stats.get("moveSpeed", 0.0))) < 0.01, "%s moves at its own speed (%s px/s)" % [id, str(hero_stats.get("moveSpeed", 0.0))])
	values.sort()
	for i in range(1, values.size()):
		_check(values[i] != values[i - 1], "distinct movement speeds at index %d" % i)

	# (c) Reach: melee heroes cannot touch a target 180 px away; ranged heroes can.
	var reach_hits := {}
	for id in ["templar", "berserker", "archer", "healer", "mage"]:
		var e_r: Variant = _new_engine()
		var c: Variant = _spawn_hero(e_r, id, 100)
		var d: Variant = _spawn_dummy(e_r, "far", 280)
		e_r.try_cast(c, "primary", {"dir": Vector2(1, 0)})
		_advance(e_r, 0.6)
		reach_hits[id] = float(d.stats.hp) < 300.0
	_check(reach_hits["archer"], "Archer hits a target 180 px away")
	_check(not reach_hits["templar"], "Templar cannot hit a target 180 px away (melee)")
	_check(not reach_hits["berserker"], "Berserker cannot hit a target 180 px away (melee)")
	_check(reach_hits["healer"], "Healer bolt reaches 180 px")
	_check(reach_hits["mage"], "Mage fireball reaches 180 px")

	# Archer out-ranges the Healer: target at 450 px.
	var e_arc: Variant = _new_engine()
	var archer: Variant = _spawn_hero(e_arc, "archer", 100)
	var d_arc: Variant = _spawn_dummy(e_arc, "far", 550)
	e_arc.try_cast(archer, "primary", {"dir": Vector2(1, 0)})
	_advance(e_arc, 0.75)
	_eq(float(d_arc.stats.hp), 286.0, "Archer hits at 450 px within 0.75 s")
	var e_heal: Variant = _new_engine()
	var healer: Variant = _spawn_hero(e_heal, "healer", 100)
	var d_heal: Variant = _spawn_dummy(e_heal, "far", 550)
	e_heal.try_cast(healer, "primary", {"dir": Vector2(1, 0)})
	_advance(e_heal, 0.75)
	_eq(float(d_heal.stats.hp), 300.0, "Healer cannot reach 450 px")
	var e_mage: Variant = _new_engine()
	var mage: Variant = _spawn_hero(e_mage, "mage", 100)
	var d_mage: Variant = _spawn_dummy(e_mage, "far", 550)
	e_mage.try_cast(mage, "primary", {"dir": Vector2(1, 0)})
	_advance(e_mage, 0.75)
	_eq(float(d_mage.stats.hp), 300.0, "Mage fireball needs longer than 0.75 s to reach 450 px")
	_advance(e_mage, 0.35)
	_eq(float(d_mage.stats.hp), 280.0, "Mage fireball reaches 450 px in 1.1 s")

	# (d) Burst damage in 3 s of held primary on a 300 HP dummy at 60 px (melee in range).
	var burst := {}
	for hero in heroes_data.get("heroes", []):
		var id := str(hero.get("id", ""))
		var e_b: Variant = _new_engine()
		var c: Variant = _spawn_hero(e_b, id, 100)
		var d: Variant = _spawn_dummy(e_b, "post", 160)
		var elapsed := 0.0
		while elapsed < 3.0:
			# Hold the target in place so melee knockback does not end the test early.
			d.position.x = 160.0
			d.knockback_velocity = Vector2.ZERO
			e_b.try_cast(c, "primary", {"dir": Vector2(1, 0)})
			_advance(e_b, 0.05)
			elapsed += 0.05
		burst[id] = 300.0 - float(d.stats.hp)
		_check(float(d.stats.hp) < 300.0, "%s damages a target 60 px away in 3 s" % id)
	_check(burst["berserker"] > burst["archer"], "Berserker out-damages Archer up close over 3 s")
	_check(burst["archer"] > burst["healer"], "Archer out-damages Healer over 3 s")
	_check(burst["berserker"] > burst["templar"], "Berserker out-damages Templar over 3 s")
	_check(burst["mage"] > burst["healer"], "Mage out-damages Healer over 3 s")

	# (e) Ability signature: each hero leaves a different engine effect behind.
	var sig := {}
	var e1: Variant = _new_engine()
	var a1: Variant = _spawn_hero(e1, "archer", 100)
	e1.try_cast(a1, "ability1", {"point": Vector2(300, GROUND)})
	_advance(e1, 0.3)
	sig["archer"] = "area" if e1.areas.size() > 0 else ""
	var e2: Variant = _new_engine()
	var t2: Variant = _spawn_hero(e2, "templar", 100)
	e2.try_cast(t2, "ability1", {})
	_advance(e2, 0.32)
	sig["templar"] = "shield" if t2.status.shield_pool > 0.0 else ""
	var e3: Variant = _new_engine()
	var z3: Variant = _spawn_hero(e3, "berserker", 100)
	e3.try_cast(z3, "ability1", {})
	_advance(e3, 0.05)
	sig["berserker"] = "buff" if z3.status.has_buff("enrage_buff") else ""
	var e4: Variant = _new_engine()
	var h4: Variant = _spawn_hero(e4, "healer", 100)
	h4.stats.hp = 50.0
	e4.try_cast(h4, "ability1", {"point": h4.position})
	_advance(e4, 0.4)
	sig["healer"] = "healed" if h4.stats.hp > 50.0 else ""
	var e5: Variant = _new_engine()
	var m5: Variant = _spawn_hero(e5, "mage", 100)
	var victim: Variant = _spawn_dummy(e5, "victim", 300)
	e5.try_cast(m5, "ability1", {"point": Vector2(300, GROUND)})
	_advance(e5, 0.5)
	sig["mage"] = "frozen" if victim.is_frozen() else ""
	_eq(sig, {"archer": "area", "templar": "shield", "berserker": "buff", "healer": "healed", "mage": "frozen"}, "every hero's ability has its own signature effect")


# ---------------------------------------------------------------------------
# 8. Selection model (slots, duplicate rule, payloads)
# ---------------------------------------------------------------------------

func _section_selection_model() -> void:
	var heroes: Array = heroes_data.get("heroes", [])
	var sel: RefCounted = HeroSelectionScript.new()
	sel.configure(heroes, balance.get("rules", {}), 1)
	_eq(sel.hero_count(), 5, "model reads all five heroes")
	_eq(sel.slot_count(), 1, "solo has one slot")
	_check(not sel.all_ready(), "no hero selected -> not ready")
	_eq(sel.selected_hero_id(), "", "no hero selected at start")
	_eq(sel.preview_hero_id(), "archer", "first hero is previewed at start")
	_eq(sel.allow_duplicates, false, "duplicate rule defaults to balance.json (false)")
	_check(sel.select(0, "berserker"), "select Berserker for slot 0")
	_check(sel.all_ready(), "selection makes the slot ready")
	_eq(sel.selected_hero_id(), "berserker", "slot 0 holds Berserker")
	_eq(sel.preview_hero_id(), "berserker", "selecting moves the preview cursor")
	_check(sel.preview_is_selected(), "preview matches the selection")
	_check(not sel.select(0, "unknown_hero"), "unknown hero id is rejected")
	_check(sel.select(0, 4), "select by roster index works")
	_eq(sel.selected_hero_id(), "mage", "index 4 is Mage")
	var payload: Dictionary = sel.start_payload("solo", str(missions_data.get("startMissionId", "")))
	_eq(str(payload.get("mode", "")), "solo", "solo start payload mode")
	_eq(str(payload.get("heroId", "")), "mage", "start payload heroId")
	_eq(str(payload.get("heroName", "")), "Mage", "start payload heroName")
	_eq(str(payload.get("missionId", "")), "mission_1_bandit_territory", "solo start payload loads Mission 1")
	_eq(payload.get("players", []).size(), 1, "solo start payload has one player")
	_eq(str(payload.get("players", [])[0].get("heroId", "")), "mage", "solo player 0 is the chosen hero")
	_eq(str(payload.get("players", [])[0].get("slot", -1)), "0", "solo player slot is 0")
	var arena_payload: Dictionary = sel.start_payload("arena", "")
	_eq(str(arena_payload.get("mode", "")), "arena", "arena start payload mode")
	_check(not arena_payload.has("missionId"), "arena payload keeps the Phase 2 shape (no missionId)")

	# Preview cursor wraps around the roster.
	sel.preview(-1)
	_eq(sel.preview_index, 4, "preview wraps to the last hero")
	sel.preview(5)
	_eq(sel.preview_index, 0, "preview wraps to the first hero")

	# Duplicate rule disabled: a hero picked by one slot is locked for the other.
	var party: RefCounted = HeroSelectionScript.new()
	party.configure(heroes, balance.get("rules", {}), 4, null, ["ANNA", "BRAM", "CORA", "DOV"])
	_eq(party.slot_count(), 4, "multiplayer lobby has four slots")
	_eq(str(party.slots[1].get("name", "")), "BRAM", "player names come from the payload")
	_check(party.select(0, "archer"), "slot 0 picks Archer")
	_check(not party.select(1, "archer"), "slot 1 cannot pick Archer while duplicates are off")
	_eq(party.selected_hero_id(1), "", "slot 1 stays empty after the rejected pick")
	_eq(party.picked_by("archer", 1), 0, "picked_by reports slot 0")
	_check(not party.can_pick("archer", 2), "Archer is locked for slot 2")
	_check(party.can_pick("archer", 0), "Archer stays available to the slot that owns it")
	_check(party.select(1, "archer") == false, "locked pick is refused")
	_check(party.select(1, "templar"), "slot 1 can pick Templar")
	_check(not party.all_ready(), "party not ready while slots 2 and 3 are empty")
	_check(party.select(2, "berserker") and party.select(3, "mage"), "slots 2 and 3 pick Berserker and Mage")
	_check(party.all_ready(), "four unique heroes -> party ready")
	var party_payload: Dictionary = party.selection_payload()
	_eq(party_payload.get("players", []).size(), 4, "selection payload lists four players")
	_eq(party_payload.get("allowDuplicates", true), false, "payload carries the duplicate flag (false)")
	_check(party.select(1, "healer"), "slot 1 changes its pick to Healer")
	_check(party.can_pick("templar", 2), "Templar is free again after slot 1 changed pick")

	# Duplicate rule enabled: several slots may pick the same hero.
	var dup: RefCounted = HeroSelectionScript.new()
	dup.configure(heroes, balance.get("rules", {}), 2, true)
	_check(dup.allow_duplicates, "payload/balance override enables duplicate heroes")
	_check(dup.select(0, "archer") and dup.select(1, "archer"), "both slots pick Archer when duplicates are allowed")
	_check(dup.all_ready(), "duplicate party is ready")
	var dup_payload: Dictionary = dup.selection_payload()
	_eq(str(dup_payload["players"][1].get("heroId", "")), "archer", "duplicate hero appears for both players")
	# Configurable from balance rules too (test/alternate mode).
	var alt_rules: Dictionary = (balance.get("rules", {}) as Dictionary).duplicate(true)
	alt_rules["allowDuplicateHeroes"] = true
	var dup2: RefCounted = HeroSelectionScript.new()
	dup2.configure(heroes, alt_rules, 2)
	_check(dup2.allow_duplicates, "rules.allowDuplicateHeroes = true enables duplicates")
	_check(dup2.select(0, "mage") and dup2.select(1, "mage"), "duplicates allowed from the balance rule")

	# The model is roster-size agnostic: a sixth hero works without changes.
	var extended: Array = heroes.duplicate(true)
	var extra: Dictionary = (heroes[0] as Dictionary).duplicate(true)
	extra["id"] = "sixth_hero"
	extra["name"] = "Sixth"
	extended.append(extra)
	var big: RefCounted = HeroSelectionScript.new()
	big.configure(extended, balance.get("rules", {}), 1)
	_eq(big.hero_count(), 6, "model accepts a sixth hero from data")
	_check(big.select(0, "sixth_hero"), "sixth hero is selectable")
	_eq(str(big.start_payload("solo", "m").get("heroName", "")), "Sixth", "sixth hero flows into the start payload")


# ---------------------------------------------------------------------------
# 9. Character selection scene (headless, real scene + sprites)
# ---------------------------------------------------------------------------

func _section_selection_scene() -> void:
	var cs = load("res://src/ui/character_select.gd").new()
	cs.setup({"mode": "solo"})
	root.add_child(cs)
	await _wait_frames(4)

	var dbg: Dictionary = cs.get_debug_state()
	_eq(dbg.get("heroes", []), HERO_ORDER, "selection lists all five heroes from data")
	_eq(dbg.get("heroCount", 0), 5, "selection builds five cards")
	_eq(str(dbg.get("selectedId", "")), "", "nothing selected at start")
	_eq(dbg.get("startEnabled", true), false, "START disabled before a hero is selected")
	_eq(str(dbg.get("startLabel", "")), "SELECT A HERO", "START label asks for a selection")
	_eq(str(dbg.get("previewId", "")), "archer", "Archer previewed at start")
	_eq(str(dbg.get("mode", "")), "solo", "solo mode label")
	_eq(str(dbg.get("missionId", "")), "mission_1_bandit_territory", "Mission 1 resolved from missions.json")
	_eq(str(dbg.get("missionName", "")), "Bandit Territory", "Mission 1 name resolved")
	var stage: Dictionary = dbg.get("stage", {})
	_eq(str(stage.get("state", "")), "preview", "stage ribbon shows PREVIEW before selection")
	var stage_sprite: Dictionary = stage.get("sprite", {})
	_check(bool(stage_sprite.get("loaded", false)), "stage hero sprite loaded")
	_check(bool(stage_sprite.get("showcase", false)), "stage plays the showcase loop")
	_eq(str(stage_sprite.get("heroId", "")), "archer", "stage sprite is Archer")
	_check(is_equal_approx(float(stage_sprite.get("scale", 0.0)), 3.0), "stage preview is 3x (prominent)")
	var card_states: Array = dbg.get("cardStates", [])
	_eq(card_states.size(), 5, "five card states reported")
	for i in card_states.size():
		var cstate: Dictionary = card_states[i]
		_check(bool(cstate.get("sprite", {}).get("loaded", false)), "card %d has an animated sprite preview" % i)
		_eq(str(cstate.get("heroId", "")), HERO_ORDER[i], "card %d shows %s" % [i, HERO_ORDER[i]])
	_check(bool(card_states[0].get("highlighted", false)), "card 0 is highlighted (preview cursor)")
	_check(not bool(card_states[0].get("selected", true)), "card 0 is not selected yet")
	# Layout sanity: five cards fit the right column and sit inside the 640 x 360 screen.
	var cards: Array = dbg.get("cards", [])
	var prev_right := 0.0
	for i in cards.size():
		var r: Dictionary = cards[i]
		_check(float(r["x"]) >= float(cards[0]["x"]), "card %d is placed in the card row" % i)
		_check(float(r["x"]) + float(r["w"]) <= 640.0, "card %d fits inside the screen" % i)
		_check(float(r["y"]) >= 224.0 and float(r["y"]) + float(r["h"]) <= 324.0, "card %d sits between the info panel and the footer" % i)
		_check(float(r["x"]) >= prev_right - 0.01, "card %d does not overlap the previous card" % i)
		prev_right = float(r["x"]) + float(r["w"])
	_check(prev_right <= 634.0, "card row ends inside the right margin")

	# Hover every hero: role, HP, damage, mana, primary, ability name and explanation update.
	for i in HERO_ORDER.size():
		cs._on_card_hovered(i)
		await _wait_frames(2)
		var d: Dictionary = cs.get_debug_state()
		var hero: Dictionary = _hero_def(HERO_ORDER[i])
		var hero_stats: Dictionary = hero.get("stats", {})
		var primary := _ability_of(HERO_ORDER[i], "primary")
		var ability1 := _ability_of(HERO_ORDER[i], "ability1")
		_eq(str(d.get("previewId", "")), HERO_ORDER[i], "hover card %d previews %s" % [i, HERO_ORDER[i]])
		_eq(str(d.get("hoveredId", "")), HERO_ORDER[i], "hover card %d is tracked" % i)
		_eq(str(d.get("role", "")), str(hero.get("role", "")), "hover shows the role of %s" % HERO_ORDER[i])
		_eq(float(d.get("stats", {}).get("hp", 0.0)), float(hero_stats.get("maxHp", 0.0)), "hover shows HP of %s" % HERO_ORDER[i])
		_eq(float(d.get("stats", {}).get("damage", 0.0)), float(hero_stats.get("damage", 0.0)), "hover shows Damage of %s" % HERO_ORDER[i])
		_eq(float(d.get("stats", {}).get("mana", 0.0)), float(hero_stats.get("maxMana", 0.0)), "hover shows Mana of %s" % HERO_ORDER[i])
		_eq(str(d.get("primary", {}).get("name", "")), str(primary.get("name", "")), "hover shows the primary attack name of %s" % HERO_ORDER[i])
		_eq(str(d.get("primary", {}).get("description", "")), str(primary.get("description", "")), "hover shows the primary explanation of %s" % HERO_ORDER[i])
		_eq(str(d.get("ability", {}).get("name", "")), str(ability1.get("name", "")), "hover shows the ability name of %s" % HERO_ORDER[i])
		_eq(str(d.get("ability", {}).get("description", "")), str(ability1.get("description", "")), "hover shows the ability explanation of %s" % HERO_ORDER[i])
		_check(str(d.get("ability", {}).get("tag", "")).contains("MANA"), "ability tag shows the mana cost for %s" % HERO_ORDER[i])
		_check(str(d.get("ability", {}).get("tag", "")).contains("COOLDOWN"), "ability tag shows the cooldown for %s" % HERO_ORDER[i])
		var st: Dictionary = d.get("stage", {}).get("sprite", {})
		_eq(str(st.get("heroId", "")), HERO_ORDER[i], "stage shows %s on hover" % HERO_ORDER[i])
		_check(bool(st.get("showcase", false)), "stage plays the %s showcase loop on hover" % HERO_ORDER[i])
		_check(str(d.get("detailTitle", "")).contains(str(hero.get("name", "")).to_upper()), "detail title names %s" % HERO_ORDER[i])
		_eq(bool(d.get("startEnabled", true)), false, "start stays disabled while only hovering %s" % HERO_ORDER[i])
		var states: Array = d.get("cardStates", [])
		_check(bool(states[i].get("highlighted", false)), "hovered card %d is highlighted" % i)
		for k in states.size():
			if k != i:
				_check(not bool(states[k].get("highlighted", true)), "card %d is not highlighted while hovering %d" % [k, i])
	# Wait long enough for a hovered card to play its showcase into the attack pose.
	await _wait_physics(50)
	var hover_states: Array = cs.get_debug_state().get("cardStates", [])
	_check(bool(hover_states[HERO_ORDER.size() - 1].get("sprite", {}).get("showcase", false)), "hovered card plays its showcase loop")

	# Click selects: highlight, confirmation, START enabled.
	cs._on_card_chosen(2)
	await _wait_frames(2)
	dbg = cs.get_debug_state()
	_eq(str(dbg.get("selectedId", "")), "berserker", "click selects Berserker")
	_eq(str(dbg.get("selectedName", "")), "Berserker", "selected name reported")
	_eq(dbg.get("startEnabled", false), true, "START enabled after selecting")
	_eq(str(dbg.get("startLabel", "")), "START MISSION 1", "START label announces Mission 1")
	_check(str(dbg.get("confirmation", "")).contains("BERSERKER"), "confirmation names the selected hero")
	_eq(str(dbg.get("stage", {}).get("state", "")), "selected", "stage ribbon switches to SELECTED")
	card_states = dbg.get("cardStates", [])
	_check(bool(card_states[2].get("selected", false)), "card 2 shows the selected state")
	_check(not bool(card_states[0].get("selected", true)), "card 0 is not selected")
	var selection: Dictionary = dbg.get("selection", {})
	_eq(str(selection.get("selected", "")), "berserker", "selection model holds Berserker")
	_check(bool(selection.get("ready", false)), "selection model ready")

	# Moving the preview cursor away keeps the selection and shows the ready pose.
	cs._on_card_hovered(0)
	await _wait_frames(2)
	dbg = cs.get_debug_state()
	_eq(str(dbg.get("previewId", "")), "archer", "hovering another card changes only the preview")
	_eq(str(dbg.get("selectedId", "")), "berserker", "selection stays on Berserker while previewing Archer")
	_eq(bool(dbg.get("startEnabled", false)), true, "START stays enabled while previewing another hero")
	_eq(str(dbg.get("stage", {}).get("state", "")), "preview", "stage ribbon shows PREVIEW for a non-selected hero")
	card_states = dbg.get("cardStates", [])
	_check(bool(card_states[2].get("selected", false)), "Berserker card keeps the selected frame")
	_eq(str(card_states[2].get("sprite", {}).get("anim", "")), "victory", "selected card holds the ready pose when not hovered")
	_eq(str(card_states[0].get("sprite", {}).get("showcase", "")), "true", "hovered card plays its showcase loop")
	# START emits navigation to Mission 1 with one player.
	var captured: Array = []
	cs.connect("navigate", func(screen_name: String, payload: Dictionary) -> void:
		captured.append({"screen": screen_name, "payload": payload})
	)
	cs._start()
	await _wait_frames(1)
	_eq(captured.size(), 1, "START emits one navigation")
	if captured.size() == 1:
		_eq(str(captured[0]["screen"]), "mission", "Solo START goes to the mission screen")
		var p: Dictionary = captured[0]["payload"]
		_eq(str(p.get("heroId", "")), "berserker", "mission payload heroId")
		_eq(str(p.get("missionId", "")), "mission_1_bandit_territory", "mission payload loads Mission 1")
		_eq(str(p.get("missionName", "")), "Bandit Territory", "mission payload names Mission 1")
		_eq(p.get("players", []).size(), 1, "solo spawns one player")
		_eq(str(p.get("players", [])[0].get("heroId", "")), "berserker", "solo player is the chosen hero")
		_eq(str(p.get("mode", "")), "solo", "mission payload mode solo")
	cs.queue_free()
	await _wait_frames(2)

	# Keyboard flow: right arrow browses, Enter confirms, Enter again starts.
	var cs2 = load("res://src/ui/character_select.gd").new()
	cs2.setup({"mode": "solo"})
	root.add_child(cs2)
	await _wait_frames(3)
	var right := InputEventAction.new()
	right.action = "ui_right"
	right.pressed = true
	cs2._unhandled_input(right)
	await _wait_frames(1)
	_eq(str(cs2.get_debug_state().get("previewId", "")), "templar", "right arrow browses to Templar")
	_check(bool(cs2.get_debug_state().get("stage", {}).get("sprite", {}).get("showcase", false)), "keyboard browsing plays the showcase loop")
	var accept := InputEventAction.new()
	accept.action = "ui_accept"
	accept.pressed = true
	cs2._unhandled_input(accept)
	await _wait_frames(1)
	_eq(str(cs2.get_debug_state().get("selectedId", "")), "templar", "Enter confirms the previewed hero")
	_eq(cs2.get_debug_state().get("startEnabled", false), true, "keyboard confirm enables START")
	var captured2: Array = []
	cs2.connect("navigate", func(screen_name: String, payload: Dictionary) -> void:
		captured2.append({"screen": screen_name, "payload": payload})
	)
	cs2._unhandled_input(accept)
	await _wait_frames(1)
	_eq(captured2.size(), 1, "second Enter starts the mission")
	if captured2.size() == 1:
		_eq(str(captured2[0]["screen"]), "mission", "keyboard start goes to the mission screen")
		_eq(str(captured2[0]["payload"].get("heroId", "")), "templar", "keyboard start uses the confirmed hero")
	cs2.queue_free()
	await _wait_frames(2)

	# Arena mode keeps working from the same screen.
	var cs3 = load("res://src/ui/character_select.gd").new()
	cs3.setup({"mode": "arena"})
	root.add_child(cs3)
	await _wait_frames(3)
	cs3._on_card_chosen(0)
	await _wait_frames(1)
	_eq(str(cs3.get_debug_state().get("startLabel", "")), "ENTER ARENA", "arena mode start label")
	var captured3: Array = []
	cs3.connect("navigate", func(screen_name: String, payload: Dictionary) -> void:
		captured3.append({"screen": screen_name, "payload": payload})
	)
	cs3._start()
	await _wait_frames(1)
	_eq(captured3.size(), 1, "arena start emits one navigation")
	if captured3.size() == 1:
		_eq(str(captured3[0]["screen"]), "combat_arena", "arena mode goes to the combat arena")
		_eq(str(captured3[0]["payload"].get("heroId", "")), "archer", "arena payload heroId")
	cs3.queue_free()
	await _wait_frames(2)

	# Multiplayer layout: duplicates off locks picked heroes; duplicates on allows them.
	var mps = load("res://src/ui/character_select.gd").new()
	mps.setup({"mode": "multiplayer", "slotCount": 2, "playerNames": ["ANNA", "BRAM"]})
	root.add_child(mps)
	await _wait_frames(3)
	_eq(mps.get_debug_state().get("heroCount", 0), 5, "multiplayer uses the same screen")
	mps._on_card_chosen(0)
	await _wait_frames(1)
	_eq(str(mps.get_debug_state().get("selectedId", "")), "archer", "player 1 picks Archer")
	mps._selection.set_active_slot(1)
	mps._refresh()
	await _wait_frames(1)
	dbg = mps.get_debug_state()
	_check(bool(dbg.get("cardStates", [])[0].get("locked", false)), "Archer card is locked (PICKED) for player 2")
	_eq(str(dbg.get("startLabel", "")), "SELECT A HERO", "lobby start button asks for a pick while not ready")
	_eq(dbg.get("startEnabled", true), false, "lobby not ready until player 2 picks a free hero")
	mps._on_card_hovered(0)
	mps._on_card_chosen(0)
	await _wait_frames(1)
	_eq(str(mps.get_debug_state().get("selectedId", "")), "", "player 2 cannot pick the locked Archer")
	_check(str(mps.get_debug_state().get("confirmation", "")).contains("PICKED"), "locked pick shows the PICKED reason")
	mps._on_card_hovered(3)
	mps._on_card_chosen(3)
	await _wait_frames(1)
	_eq(str(mps.get_debug_state().get("selectedId", "")), "healer", "player 2 picks Healer")
	_eq(mps.get_debug_state().get("startEnabled", false), true, "lobby ready with two unique heroes")
	_eq(str(mps.get_debug_state().get("startLabel", "")), "READY", "lobby start button reads READY when everyone has a hero")
	mps.queue_free()
	await _wait_frames(2)

	var mpd = load("res://src/ui/character_select.gd").new()
	mpd.setup({"mode": "multiplayer", "slotCount": 2, "allowDuplicateHeroes": true})
	root.add_child(mpd)
	await _wait_frames(3)
	mpd._on_card_chosen(0)
	mpd._selection.set_active_slot(1)
	mpd._refresh()
	mpd._on_card_hovered(0)
	mpd._on_card_chosen(0)
	await _wait_frames(1)
	dbg = mpd.get_debug_state()
	_eq(str(dbg.get("selectedId", "")), "archer", "duplicates allowed: player 2 picks Archer too")
	_eq(dbg.get("startEnabled", false), true, "duplicate picks make the lobby ready")
	_check(not bool(dbg.get("cardStates", [])[0].get("locked", true)), "card is not locked when duplicates are allowed")
	_eq(str(dbg.get("selection", {}).get("picks", [{}, {}])[0].get("heroId", "")), "archer", "player 1 keeps Archer")
	mpd.queue_free()
	await _wait_frames(2)


# ---------------------------------------------------------------------------
# 10. Mission 1 scene: briefing -> play -> every hero's primary + ability
# ---------------------------------------------------------------------------

func _section_mission_scene() -> void:
	for hero_id in HERO_ORDER:
		var hero := _hero_def(hero_id)
		var hero_name := str(hero.get("name", ""))
		var primary := _ability_of(hero_id, "primary")
		var ability1 := _ability_of(hero_id, "ability1")
		var mission_node = load("res://src/mission/mission.gd").new()
		mission_node.setup({
			"mode": "solo",
			"heroId": hero_id,
			"heroName": hero_name,
			"missionId": "mission_1_bandit_territory",
			"missionName": "Bandit Territory",
			"encounterId": "m1_forest_road_slice",
			"players": [{"slot": 0, "name": "PLAYER 1", "heroId": hero_id, "heroName": hero_name}],
		})
		root.add_child(mission_node)
		await _wait_frames(3)

		var dbg: Dictionary = mission_node.get_debug_state()
		_eq(str(dbg.get("mission", {}).get("id", "")), "mission_1_bandit_territory", "%s mission: Mission 1 loaded" % hero_id)
		_eq(str(dbg.get("mission", {}).get("name", "")), "Bandit Territory", "%s mission: title resolved" % hero_id)
		_eq(dbg.get("mission", {}).get("sections", 0), 12, "%s mission: roadmap sections read from missions.json (Phase 6: 12 sections)" % hero_id)
		_eq(dbg.get("briefing", false), true, "%s mission: briefing shown first" % hero_id)
		_eq(dbg.get("paused", true), true, "%s mission: paused during the briefing" % hero_id)
		_eq(dbg.get("players", []).size(), 1, "%s mission: one solo player in the payload" % hero_id)
		_eq(dbg.get("spawnedPlayers", 0), 1, "%s mission: one player spawned" % hero_id)
		_eq(str(dbg.get("heroId", "")), hero_id, "%s mission: chosen hero is active" % hero_id)
		_eq(dbg.get("dummies", []).size(), 6, "%s mission: practice targets placed on the forest trail" % hero_id)
		_eq(dbg.get("briefingButtons", {}).keys().size(), 3, "%s mission: briefing offers BEGIN / CHANGE HERO / MAIN MENU" % hero_id)
		var slots: Dictionary = dbg.get("slots", {})
		_eq(str(slots.get("primary", {}).get("name", "")), str(primary.get("name", "")), "%s HUD primary slot shows %s" % [hero_id, str(primary.get("name", ""))])
		_eq(str(slots.get("ability1", {}).get("name", "")), str(ability1.get("name", "")), "%s HUD ability slot shows %s" % [hero_id, str(ability1.get("name", ""))])
		_eq(slots.get("ability1", {}).get("ready", false), true, "%s HUD ability starts ready" % hero_id)
		var sprite_state: Dictionary = dbg.get("heroSprite", {})
		_check(bool(sprite_state.get("loaded", false)), "%s mission: hero sprite loaded" % hero_id)
		_eq(str(sprite_state.get("anim", "")), "idle", "%s mission: hero starts idle" % hero_id)
		_check(is_equal_approx(float(sprite_state.get("scale", 0.0)), preload("res://src/core/actor_scale.gd").SCALE), "%s mission: hero sprite at the in-game actor scale" % hero_id)
		var hud_dbg: Dictionary = dbg.get("hud", {})
		_check(bool(hud_dbg.get("showsAbilityIcons", false)) and bool(hud_dbg.get("showsCooldowns", false)), "%s HUD reports ability icons and cooldowns" % hero_id)

		# Begin the mission: briefing closes, game unpauses.
		mission_node._begin_mission()
		await _wait_frames(2)
		dbg = mission_node.get_debug_state()
		_eq(dbg.get("briefing", true), false, "%s mission: briefing closes on BEGIN" % hero_id)
		_eq(dbg.get("paused", true), false, "%s mission: play resumes after BEGIN" % hero_id)
		await _wait_physics(4)
		var ev0: int = int(mission_node.get_debug_state().get("eventCount", 0))

		# Primary attack: aim at the nearest practice target.
		var targets: Array = mission_node.dummy_views
		var target0: Variant = targets[0]["c"]
		var target_x: float = float(targets[0]["x"])
		var cast_from := Vector2(target_x - 60.0, GROUND)
		mission_node.hero.position = cast_from
		mission_node.hero.ground_y = GROUND
		mission_node.hero_node.position = cast_from
		mission_node.cursor_world = Vector2(target_x, GROUND - 18.0)
		var hp_before: float = target0.stats.hp
		mission_node.control_primary(true)
		dbg = mission_node.get_debug_state()
		_eq(str(dbg.get("heroSprite", {}).get("anim", "")), "attack_primary", "%s primary attack plays the attack_primary animation" % hero_id)
		await _wait_physics(60)
		_eq(target0.stats.hp < hp_before, true, "%s primary attack damages the practice target in Mission 1" % hero_id)
		dbg = mission_node.get_debug_state()
		var primary_slot: Dictionary = dbg.get("slots", {}).get("primary", {})
		_check(float(primary_slot.get("cooldown", 0.0)) >= 0.0 and bool(primary_slot.get("ready", false)) == (float(primary_slot.get("cooldown", 1.0)) <= 0.0), "%s HUD primary slot reports its cooldown" % hero_id)
		_check(int(dbg.get("eventCount", 0)) > ev0, "%s combat events flow in the mission" % hero_id)

		# Ability: use it toward the practice targets and verify its effect + HUD cooldown.
		mission_node.hero.position = Vector2(target_x - 60.0, GROUND)
		mission_node.hero_node.position = mission_node.hero.position
		mission_node.hero.stats.hp = 60.0
		mission_node.hero.cooldowns.clear()
		mission_node.cursor_world = Vector2(target_x + 10.0, GROUND - 18.0)
		mission_node.hero.stats.mana = mission_node.hero.stats.max_mana()
		mission_node.control_ability()
		dbg = mission_node.get_debug_state()
		_eq(str(dbg.get("heroSprite", {}).get("anim", "")), str(ability1.get("animation", "")), "%s ability plays %s" % [hero_id, str(ability1.get("animation", ""))])
		await _wait_physics(40)
		dbg = mission_node.get_debug_state()
		var after_slots: Dictionary = dbg.get("slots", {})
		var started_cd: float = float(after_slots.get("ability1", {}).get("cooldown", 0.0))
		_check(started_cd > 0.0, "%s HUD ability slot shows the cooldown after the cast (%.2f s)" % [hero_id, started_cd])
		_eq(after_slots.get("ability1", {}).get("ready", true), false, "%s HUD ability slot is not ready during cooldown" % hero_id)
		var cd_after: float = float(after_slots.get("ability1", {}).get("cooldown", 0.0))
		var cd_max: float = float(after_slots.get("ability1", {}).get("cooldownMax", 0.0))
		_check(cd_after > 0.0 and cd_after < cd_max, "%s HUD cooldown counts down (%.2f of %.2f)" % [hero_id, cd_after, cd_max])
		_check(mission_node.hero.stats.mana < mission_node.hero.stats.max_mana(), "%s ability spent mana in the mission" % hero_id)
		var dummies: Array = mission_node.dummy_views
		var total_hp_lost := 0.0
		for view in dummies:
			total_hp_lost += (float(view["c"].stats.max_hp()) - float(view["c"].stats.hp))
		match hero_id:
			"archer":
				_check(mission_node.engine.areas.size() > 0 and total_hp_lost >= 24.0, "archer: Volley ticks on practice targets in the mission")
			"templar":
				_check(mission_node.hero.status.shield_pool > 0.0, "templar: Shield absorb pool active on the hero in the mission")
			"berserker":
				_check(mission_node.hero.status.has_buff("enrage_buff"), "berserker: Enrage buff active in the mission")
				_check(mission_node.hero.stats.damage_percent == 40.0, "berserker: Enrage damage bonus applied")
			"healer":
				_check(float(mission_node.hero.stats.hp) > 60.0, "healer: Heal restored HP in the mission")
			"mage":
				var any_frozen := false
				for view in dummies:
					if view["c"].is_frozen():
						any_frozen = true
				_check(any_frozen, "mage: practice target frozen by Ice Blast in the mission")
		# Do not leave the hero bleeding out when the next hero starts.
		mission_node.queue_free()
		await _wait_frames(3)


# ---------------------------------------------------------------------------
# 11. Arena regression: Phase 2 arena still works with sprite heroes
# ---------------------------------------------------------------------------

func _section_arena_scene() -> void:
	for hero_id in HERO_ORDER:
		var hero := _hero_def(hero_id)
		var hero_name := str(hero.get("name", ""))
		var primary := _ability_of(hero_id, "primary")
		var ability1 := _ability_of(hero_id, "ability1")
		var arena_node = load("res://src/arena/arena.gd").new()
		arena_node.setup({"mode": "arena", "heroId": hero_id, "heroName": hero_name})
		root.add_child(arena_node)
		await _wait_frames(3)
		var dbg: Dictionary = arena_node.get_debug_state()
		_eq(str(dbg.get("heroId", "")), hero_id, "arena: %s loads" % hero_id)
		_eq(dbg.get("dummies", []).size(), 4, "arena: four training dummies placed for %s" % hero_id)
		_check(bool(dbg.get("heroSprite", {}).get("loaded", false)), "arena: %s uses the production sprite" % hero_id)
		_eq(str(dbg.get("heroSprite", {}).get("anim", "")), "idle", "arena: %s starts idle" % hero_id)
		var slots: Dictionary = dbg.get("slots", {})
		_eq(str(slots.get("primary", {}).get("name", "")), str(primary.get("name", "")), "arena HUD primary slot for %s" % hero_id)
		_eq(str(slots.get("ability1", {}).get("name", "")), str(ability1.get("name", "")), "arena HUD ability slot for %s" % hero_id)
		_check(dbg.get("hud", {}).get("buttons", {}).has("menu"), "arena HUD keeps its MENU button")
		# Primary attack triggers the sprite animation and hits the sparring dummy.
		var dummy_c: Variant = arena_node.dummy_views[0]["c"]
		var dx: float = float(arena_node.dummy_views[0]["x"])
		arena_node.hero.position = Vector2(dx - 60.0, GROUND)
		arena_node.hero.ground_y = GROUND
		arena_node.hero_node.position = arena_node.hero.position
		arena_node.cursor_world = Vector2(dx, GROUND - 18.0)
		var hp_before: float = dummy_c.stats.hp
		arena_node.control_primary(true)
		_eq(str(arena_node.get_debug_state().get("heroSprite", {}).get("anim", "")), "attack_primary", "arena: %s primary plays attack_primary" % hero_id)
		await _wait_physics(35)
		_check(dummy_c.stats.hp < hp_before, "arena: %s primary still damages the dummy" % hero_id)
		arena_node.queue_free()
		await _wait_frames(3)
