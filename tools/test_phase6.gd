extends SceneTree
##
## Phase 6 headless test: Mission 1 - Bandit Territory.
##   A. Mission + Rusk data (missions.json, encounters.json, enemies.json, loot.json, balance.json)
##   B. MissionProgression (reusable manager, coming-soon path, multiplayer confirm vote)
##   C. Rusk boss AI (scripted intro hold, all 7 attacks, phases, poise stagger, hurt reaction,
##      wall-impact stagger, HP scaling without damage scaling)
##   D. Full-mission scene (story card, controlled waves, containers + pickups, civilian rescue,
##      boss intro cinematic, boss fight, enrage, stagger, death, stop spawns, Mission Success
##      overlay, Next Mission -> MORE MISSIONS COMING SOON, replay reset, future-mission path)
##

const EngineScript = preload("res://src/combat/combat_engine.gd")
const RulesScript = preload("res://src/combat/combat_rules.gd")
const CombatantScript = preload("res://src/combat/combatant.gd")
const EnemyAIScript = preload("res://src/combat/enemy_ai.gd")

const GROUND := 320.0
const DT := 0.02
const BOSS_ID := "boss_rusk"
const BOSS_SLOTS := {
	"rusk_cleaver_smash": 0, "rusk_ground_slam": 1, "rusk_shoulder_charge": 2,
	"rusk_blazing_flask": 3, "rusk_berserker_rage": 4, "rusk_whirlwind": 5, "rusk_reinforcements": 6,
}
const SECTION_IDS := [
	"mission_intro", "forest_trail", "forest_paths", "first_captive", "outer_camp",
	"mixed_groups", "loot_cache", "cave_hidden_path", "wooden_bridge", "fortress_approach",
	"bandit_captain", "rusk_hall",
]

var passed := 0
var failed := 0
var failures: Array = []
var section_name := ""
var balance: Dictionary = {}
var heroes_data: Dictionary = {}
var enemies_data: Dictionary = {}
var buffs_data: Dictionary = {}
var civilians_data: Dictionary = {}
var missions_data: Dictionary = {}
var encounters_data: Dictionary = {}
var loot_data: Dictionary = {}
var rules: CombatRules = null
var keep_alive_node: Node = null


func _initialize() -> void:
	balance = _read_json("res://data/balance.json")
	heroes_data = _read_json("res://data/heroes.json")
	enemies_data = _read_json("res://data/enemies.json")
	buffs_data = _read_json("res://data/buffs.json")
	civilians_data = _read_json("res://data/civilians.json")
	missions_data = _read_json("res://data/missions.json")
	encounters_data = _read_json("res://data/encounters.json")
	loot_data = _read_json("res://data/loot.json")
	rules = RulesScript.from_balance(balance)
	_run()


func _run() -> void:
	await _section_data()
	await _section_progression()
	await _section_boss_ai()
	await _section_mission_scene()
	print("")
	print("PHASE 6 TEST: %d passed, %d failed" % [passed, failed])
	for f in failures:
		print("  FAIL " + str(f))
	quit(1 if failed > 0 else 0)


# ---------------------------------------------------------------------------
# Helpers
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


func _wait_until(predicate: Callable, max_frames: int) -> bool:
	for i in max_frames:
		await physics_frame
		if keep_alive_node != null and is_instance_valid(keep_alive_node):
			_keep_hero_alive(keep_alive_node)
		if predicate.call():
			return true
	return bool(predicate.call())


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


func _encounter(enc_id: String) -> Dictionary:
	for entry in encounters_data.get("encounters", []):
		if entry is Dictionary and str(entry.get("id", "")) == enc_id:
			return entry
	return {}


func _events_of(ev_list: Array, ev_type: String) -> Array:
	var out: Array = []
	for ev in ev_list:
		if ev is Dictionary and str((ev as Dictionary).get("type", "")) == ev_type:
			out.append(ev)
	return out


func _alive_enemies(m: Node) -> Array:
	var out: Array = []
	for st in m.enemies:
		var c: Combatant = st["c"]
		if c.alive and not c.downed:
			out.append(st)
	return out


func _civ_dbg(dbg: Dictionary, cid: String) -> Dictionary:
	for c in dbg.get("civilians", []):
		if str((c as Dictionary).get("id", "")) == cid:
			return c
	return {}


func _tp(m: Node, x: float) -> void:
	m.hero.position = Vector2(x, GROUND)
	m.hero.ground_y = GROUND
	m.hero.on_ground = true
	m.hero.knockback_velocity = Vector2.ZERO
	m.hero_node.position = m.hero.position


func _keep_hero_alive(m: Node, floor_hp: float = 3000.0) -> void:
	if m.hero.stats.hp < floor_hp:
		m.hero.stats.hp = floor_hp
	m.hero.downed = false


func _kill_enemy(m: Node, st: Dictionary) -> void:
	var c: Combatant = st["c"]
	c.invulnerable = false
	c.take_damage(m.hero.stats.snapshot(), {"id": "test_kill", "name": "Test Kill", "baseDamage": 99999.0, "damageScale": 1.0}, {"source_id": m.hero.id, "allow_crit": false})


## Test shortcut: marks a civilian as rescued (rope cut, reward claimed) without
## walking the hero there. Used to set up the unified win rule (boss dead AND
## all 4 civilians rescued).
func _force_rescue(m: Node, cid: String) -> void:
	var rec: Variant = m.civilian_mgr.get_civilian(cid)
	if rec == null:
		return
	var r: Dictionary = rec
	if str(r.get("state", "")) == "rescued":
		return
	var rope: Combatant = r["rope"]
	rope.stats.hp = 0.0
	rope.alive = false
	r["claimed_by"] = m.hero.id if m.hero != null else "p1"
	r["state"] = "rescued"
	r["phase"] = "rewarded"
	r["indicator"] = false
	r["anim_time"] = 0.0
	m.civilian_mgr._set_anim(r, "rescued_idle")


func _music_logged(dbg: Dictionary, cue: String) -> bool:
	for entry in dbg.get("musicLog", []):
		if entry is Dictionary and str((entry as Dictionary).get("cue", "")) == cue:
			return true
	return false


func _make_lab(hero_x: float, seed_value: int = 777) -> Dictionary:
	var engine = EngineScript.new(rules, seed_value)
	engine.load_buff_defs(buffs_data)
	engine.bounds = Rect2(13680.0, 0.0, 1040.0, 360.0)
	var hero: Combatant = CombatantScript.from_hero(_hero_def("archer"), rules)
	hero.id = "hero"
	hero.team = "hero"
	hero.stats.base_max_hp = 100000.0
	hero.stats.base_max_mana = 100000.0
	hero.stats.hp = 100000.0
	hero.stats.mana = 100000.0
	engine.add_combatant(hero, Vector2(hero_x, GROUND), 1)
	var rusk_def: Dictionary = _enemy_def("rusk")
	var st: Dictionary = EnemyAIScript.make_state(BOSS_ID, rusk_def, {"x": 14260.0, "patrolFromX": 14260.0, "patrolToX": 14260.0}, rules, 1.0, "boss_spawn")
	var c: Combatant = st["c"]
	engine.add_combatant(c, Vector2(14260.0, GROUND), -1)
	st["scripted"] = true
	return {"engine": engine, "hero": hero, "st": st, "boss": c}


func _lab_step(lab: Dictionary, seconds: float) -> void:
	var engine = lab["engine"]
	var st: Dictionary = lab["st"]
	var hero: Combatant = lab["hero"]
	var steps := maxi(1, int(round(seconds / DT)))
	for i in steps:
		hero.stats.hp = hero.stats.max_hp()
		hero.downed = false
		EnemyAIScript.update(st, engine, DT)
		engine.update(DT)


func _tp_lab(lab: Dictionary, x: float) -> void:
	var hero: Combatant = lab["hero"]
	hero.position = Vector2(x, GROUND)
	hero.knockback_velocity = Vector2.ZERO
	hero.ground_y = GROUND
	hero.on_ground = true
	hero.downed = false


## Puts the boss back into a clean, engaged phase-1 state at 100% HP.
func _lab_reset_boss(lab: Dictionary) -> void:
	var engine = lab["engine"]
	var st: Dictionary = lab["st"]
	var boss: Combatant = lab["boss"]
	boss.stats.hp = boss.stats.max_hp()
	boss.downed = false
	boss.alive = true
	boss.cooldowns.clear()
	boss.invulnerable = false
	boss.position = Vector2(14260.0, GROUND)
	boss.knockback_velocity = Vector2.ZERO
	boss.jump_velocity = 0.0
	boss.ground_y = GROUND
	boss.on_ground = true
	st["state"] = EnemyAIScript.STATE_PURSUE
	st["state_time"] = 0.0
	st["state_total"] = 0.0
	st["attack"] = {}
	st["scripted"] = false
	st["engaged"] = true
	st["alerted"] = true
	st["phase_index"] = 0
	st["phase_id"] = "phase_1"
	st["gap_left"] = 0.0
	st["gap_base"] = 0.9
	st["phase_move_bonus"] = 1.0
	st["roar_left"] = 0.0
	st["poise_damage"] = 0.0
	st["poise_immune_until"] = 0.0
	st["poise_immunity_seconds"] = 9.0
	st["poise_max"] = 140.0
	st["poise_regen"] = 8.0
	st["hurt_reaction_damage"] = 26.0
	st["uses"] = {}
	st["summon_request"] = {}
	st["charge_hit"] = false
	st["charge_ability"] = {}
	st["last_ok"] = false
	st["anim"] = "idle"
	st["hits"] = 0
	st["casts"] = 0
	st["wall_impact"] = 0
	st["stagger_count"] = 0
	st["hurt_count"] = 0
	st["phase_changed"] = 0
	engine.projectiles.clear()
	engine.areas.clear()


func _hit_boss(st: Dictionary, amount: float) -> void:
	EnemyAIScript.notify_event(st, {"type": "damage", "amount": amount, "target": st["c"]})


func _all_weights() -> Dictionary:
	var out: Dictionary = {}
	for id in BOSS_SLOTS.keys():
		out[str(id)] = 1
	return out


# ---------------------------------------------------------------------------
# A. Data
# ---------------------------------------------------------------------------

func _section_data() -> void:
	section_name = "data"
	var missions: Array = missions_data.get("missions", [])
	_eq(missions.size(), 2, "missions.json: Mission 1 + Mission 2 configured (no fake missions)")
	var mission: Dictionary = missions[0] if missions.size() > 0 else {}
	_eq(str(mission.get("id", "")), "mission_1_bandit_territory", "mission id")
	_eq(str(mission.get("nextMissionId", "")), "mission_2_blackthorn_fortress", "Mission 1 next mission is Mission 2 (nextMissionId)")
	var est: Dictionary = mission.get("estimatedMinutes", {}) if mission.get("estimatedMinutes", {}) is Dictionary else {}
	_eq(int(est.get("min", 0)), 15, "target duration min 15 minutes")
	_eq(int(est.get("max", 0)), 20, "target duration max 20 minutes")
	var comp: Dictionary = mission.get("completion", {}) if mission.get("completion", {}) is Dictionary else {}
	_eq(str(comp.get("title", "")), "Mission Success", "completion title")
	_eq(str(comp.get("bossDefeated", "")), "Rusk, the Bandit Captain", "completion boss name")
	_check(str(comp.get("summary", "")).length() > 20, "completion summary text")
	var sections: Array = mission.get("sections", [])
	_eq(sections.size(), 12, "12 playable sections (13 steps incl. the Mission Success screen)")
	var ids: Array = []
	var total_secs := 0.0
	for s in sections:
		ids.append(str((s as Dictionary).get("id", "")))
		total_secs += float((s as Dictionary).get("targetSeconds", 0.0))
	_eq(ids, SECTION_IDS, "section order: intro, first encounter, exploration, civilian rescue, camp, mixed groups, loot, harder, rescues, approach, boss intro, boss")
	var mmusic: Dictionary = mission.get("music", {}) if mission.get("music", {}) is Dictionary else {}
	for key in ["exploration", "combat", "boss", "victory"]:
		_check(str(mmusic.get(key, "")) != "", "mission music cue '%s' configured (%s)" % [key, str(mmusic.get(key, ""))])

	var enc: Dictionary = _encounter("m1_bandit_territory")
	_eq(str(enc.get("missionId", "")), "mission_1_bandit_territory", "full encounter belongs to Mission 1")
	_eq(str(enc.get("layout", "")), "full", "full mission encounter layout")
	_check(total_secs >= 15.0 * 60.0 and total_secs <= 20.0 * 60.0, "section pacing targets add up to 15-20 minutes (%.0f s)" % total_secs)
	_check(float(enc.get("width", 0.0)) >= 14000.0, "mission width is long enough for the full route (%.0f px)" % float(enc.get("width", 0.0)))
	_eq((enc.get("practiceTargets", ["x"]) as Array).size(), 0, "full encounter lists no practice targets")
	var waves: Array = enc.get("waves", [])
	_eq(waves.size(), 18, "18 controlled waves")
	var last_wave: Dictionary = waves[waves.size() - 1] if waves.size() > 0 else {}
	_eq(str(last_wave.get("trigger", "")), "boss_intro", "last wave is the boss intro trigger")
	_eq(str(((last_wave.get("spawns", []) as Array)[0] as Dictionary).get("enemyId", "")), "rusk", "last wave spawns Rusk")
	var kinds: Dictionary = {}
	var spawns_total := 0
	for w in waves:
		for sp in (w as Dictionary).get("spawns", []):
			kinds[str((sp as Dictionary).get("enemyId", ""))] = true
			spawns_total += 1
	for want in ["bandit_swordsman", "bandit_archer", "bandit_brute", "bandit_commander"]:
		_check(kinds.has(want), "encounter uses %s" % want)
	_eq(spawns_total, 72, "71 bandits + Rusk across the whole mission (fixed, not endless)")
	_eq(float(enc.get("enemyHpScale", 0.0)), 2.0, "full-layout bandit HP tuning knob (enemyHpScale 2.0)")
	_eq((enc.get("loot", []) as Array).size(), 14, "14 loot containers")
	_eq((enc.get("civilians", []) as Array).size(), 4, "4 civilians to rescue")
	var boss_block: Dictionary = enc.get("boss", {})
	_eq(str(boss_block.get("enemyId", "")), "rusk", "boss block enemy id")
	_near(float(boss_block.get("arenaX1", 0.0)) - float(boss_block.get("arenaX0", 0.0)), 1040.0, 0.01, "boss arena is 1040 px wide")
	var first: Dictionary = _encounter("m1_forest_road_slice")
	_eq(str(first.get("id", "")), "m1_forest_road_slice", "Phase 4 slice encounter kept for the multiplayer server and legacy tests")
	_eq(str(((encounters_data.get("encounters", []) as Array)[0] as Dictionary).get("id", "")), "m1_forest_road_slice", "slice stays first in encounters.json")
	_eq(str(first.get("layout", "slice")), "slice", "slice encounter has no full layout flag")

	var rusk: Dictionary = _enemy_def("rusk")
	_eq(str(rusk.get("tier", "")), "boss", "Rusk tier boss")
	_eq(str((rusk.get("ai", {}) as Dictionary).get("profile", "")), "boss", "Rusk boss AI profile")
	var atk_ids: Array = []
	var kinds_seen: Dictionary = {}
	for a in rusk.get("attacks", []):
		atk_ids.append(str((a as Dictionary).get("id", "")))
		kinds_seen[str((a as Dictionary).get("kind", ""))] = a
		_check(float((a as Dictionary).get("telegraphSeconds", 0.0)) > 0.0, "%s has a telegraph" % str((a as Dictionary).get("id", "")))
	_eq(atk_ids.size(), 7, "Rusk has 7 attacks")
	for want in ["melee_arc", "aoe_self", "charge", "projectile", "self_buff", "summon_allies"]:
		_check(kinds_seen.has(want), "Rusk attack kind %s" % want)
	var slam: Dictionary = kinds_seen.get("aoe_self", {})
	_check(float(slam.get("radius", 0.0)) > 100.0, "ground slam is a real AOE (radius %.0f)" % float(slam.get("radius", 0.0)))
	var flask: Dictionary = kinds_seen.get("projectile", {})
	_near(float(flask.get("splashRadius", 0.0)), 105.0, 0.01, "explosive flask splash radius")
	_near(float(flask.get("splashDamageScale", 0.0)), 0.7, 0.01, "explosive flask splash damage scale")
	var rage: Dictionary = kinds_seen.get("self_buff", {})
	_eq(int(rage.get("minPhase", 0)), 2, "berserker rage only in phase 2")
	var whirl: Dictionary = kinds_seen.get("aoe_self", {})
	_eq(str(whirl.get("id", "")), "rusk_whirlwind", "whirlwind is the extra phase-2 AOE")
	_eq(int(whirl.get("minPhase", 0)), 2, "whirlwind only in phase 2")
	var summon: Dictionary = kinds_seen.get("summon_allies", {})
	_eq(int(summon.get("maxUses", 0)), 2, "reinforcements can be called at most twice")
	var phases: Array = rusk.get("phases", [])
	_eq(phases.size(), 2, "two boss phases")
	var p1: Dictionary = phases[0] if phases.size() > 0 else {}
	var p2: Dictionary = phases[1] if phases.size() > 1 else {}
	_eq(int(p2.get("hpAtOrBelowPercent", 0)), 50, "phase 2 starts at 50% HP (enraged low-HP phase)")
	_check(float(p2.get("attackGapSeconds", 9.0)) < float(p1.get("attackGapSeconds", 0.0)), "phase 2 attacks faster (gap %.2f < %.2f)" % [float(p2.get("attackGapSeconds", 0.0)), float(p1.get("attackGapSeconds", 0.0))])
	_check(int(p2.get("moveSpeedPercent", 0)) > 0, "phase 2 moves faster (+%d%%)" % int(p2.get("moveSpeedPercent", 0)))
	var w1: Dictionary = p1.get("attackWeights", {})
	var w2: Dictionary = p2.get("attackWeights", {})
	_check(not w1.has("rusk_berserker_rage") and not w1.has("rusk_whirlwind"), "phase 1 never uses the phase-2 attacks")
	_check(w2.has("rusk_berserker_rage") and w2.has("rusk_whirlwind"), "phase 2 adds new attack behaviour (rage + whirlwind)")
	var poise: Dictionary = rusk.get("poise", {})
	_eq(float(poise.get("maxPoise", 0.0)), 140.0, "poise threshold")
	_eq(float(poise.get("breakSeconds", 0.0)), 2.4, "stagger (poise break) duration")
	_eq(float(poise.get("breakImmunitySeconds", 0.0)), 9.0, "stagger immunity after a break")
	_eq(float(poise.get("hurtReactionDamage", 0.0)), 26.0, "damage reaction threshold")
	var rboss: Dictionary = rusk.get("boss", {}) if rusk.get("boss", {}) is Dictionary else {}
	var intro: Dictionary = rboss.get("intro", {}) if rboss.get("intro", {}) is Dictionary else {}
	_eq(str(intro.get("musicCue", "")), "boss_rusk", "boss intro music cue")
	_eq(str(intro.get("name", "")), "RUSK, THE BANDIT CAPTAIN", "boss name display")
	_near(float(intro.get("durationSeconds", 0.0)), 5.4, 0.01, "boss intro duration")
	_check(float(intro.get("cameraFocusSeconds", 0.0)) > 0.0 and float(intro.get("emergeSeconds", 0.0)) > 0.0 and float(intro.get("tauntSeconds", 0.0)) > 0.0, "intro: camera focus, emerge, intimidating taunt")
	var death_block: Dictionary = rboss.get("death", {}) if rboss.get("death", {}) is Dictionary else {}
	_check(bool(death_block.get("stopEnemySpawns", false)), "boss death stops enemy spawns")
	_near(float(death_block.get("durationSeconds", 0.0)), 3.8, 0.01, "boss death sequence duration")
	_check(str(death_block.get("clueLine", "")).length() > 10, "boss death clue line")
	var sprite: Dictionary = rusk.get("sprite", {}) if rusk.get("sprite", {}) is Dictionary else {}
	_near(float(sprite.get("visualHeight", 0.0)), 128.0, 0.01, "Rusk sprite visual height (actor scale 1.0)")
	_check(int(sprite.get("cellWidth", 0)) == 224 and int(sprite.get("cellHeight", 0)) == 192, "Rusk sprite cell 224x192")
	var drawer: Dictionary = {}
	for a in rusk.get("attacks", []):
		drawer[str((a as Dictionary).get("animation", ""))] = true
	for want in ["attack_cleave", "attack_slam", "attack_charge", "attack_throw", "attack_rage", "attack_whirl", "attack_summon"]:
		_check(drawer.has(want), "boss animation %s wired to an attack" % want)

	var containers: Array = []
	var container_ids: Dictionary = {}
	for entry in loot_data.get("containers", []):
		if entry is Dictionary:
			containers.append(entry)
			container_ids[str((entry as Dictionary).get("id", ""))] = true
	_eq(containers.size(), 4, "loot.json: 4 container types")
	var methods: Dictionary = {}
	for c in containers:
		methods[str((c as Dictionary).get("openMethod", ""))] = true
	_check(methods.has("attack") and methods.has("interact"), "loot containers open by attack (breakables) or interact (hold)")
	for l in enc.get("loot", []):
		_check(container_ids.has(str((l as Dictionary).get("containerId", ""))), "container %s has a loot definition" % str((l as Dictionary).get("id", "")))
	var scaling: Array = balance.get("partySizeScaling", [])
	var boss_hp_scale := 1.0
	for row in scaling:
		if int((row as Dictionary).get("partySize", 0)) == 2:
			boss_hp_scale = float((row as Dictionary).get("bossHp", 1.0))
		_near(float((row as Dictionary).get("bossDamage", 1.0)), 1.0, 0.0001, "bossDamage stays 1.0 for party size %d" % int((row as Dictionary).get("partySize", 0)))
	_near(boss_hp_scale, 1.6, 0.001, "partySizeScaling: 2 players -> boss HP x1.6")
	# HP scaled, damage not.
	var rusk_base: Combatant = CombatantScript.from_enemy("r_a", rusk, rules, 1.0)
	var rusk_duo: Combatant = CombatantScript.from_enemy("r_b", rusk, rules, boss_hp_scale)
	_near(rusk_base.stats.max_hp(), 1800.0, 0.01, "Rusk base HP 1800 (solo)")
	_near(rusk_duo.stats.max_hp(), 2880.0, 0.01, "Rusk HP x1.6 with 2 players")
	_near(rusk_duo.stats.base_damage, rusk_base.stats.base_damage, 0.0001, "Rusk damage is identical for 1 and 2 players")
	await _wait_frames(1)


# ---------------------------------------------------------------------------
# B. MissionProgression (reusable manager + multiplayer confirm vote)
# ---------------------------------------------------------------------------

func _section_progression() -> void:
	section_name = "progression"
	_check(MissionProgression.COMING_SOON_TITLE == "MORE MISSIONS COMING SOON", "coming-soon title text")
	_check(MissionProgression.COMING_SOON_LINE.length() > 5, "coming-soon line text")
	var mp := MissionProgression.new()
	_check(mp.has_mission("mission_1_bandit_territory"), "manager loads missions from missions.json")
	_eq(mp.order.size(), 2, "two configured missions")
	_eq(mp.next_after("mission_1_bandit_territory"), "mission_2_blackthorn_fortress", "Mission 1 next mission is Mission 2")
	_check(mp.has_next_mission("mission_1_bandit_territory"), "has_next_mission true for Mission 1")
	_eq(mp.next_after("mission_2_blackthorn_fortress"), "", "Mission 2 has no next mission")
	_check(not mp.has_next_mission("mission_2_blackthorn_fortress"), "has_next_mission false for Mission 2")
	_eq(mp.next_after("mission_unknown"), "", "unknown mission has no next mission")
	# completion records
	MissionProgression.reset_completions()
	_eq(mp.completion_count("mission_1_bandit_territory"), 0, "no completion at start")
	mp.record_completion("mission_1_bandit_territory", 1234)
	_check(mp.is_completed("mission_1_bandit_territory"), "Mission 1 recorded as completed")
	_eq(mp.completion_count("mission_1_bandit_territory"), 1, "one completion recorded")
	mp.record_completion("mission_1_bandit_territory", 1300)
	_eq(mp.completion_count("mission_1_bandit_territory"), 2, "second completion increments the count")
	MissionProgression.reset_completions()
	_eq(mp.completion_count("mission_1_bandit_territory"), 0, "completions reset")

	# A configured future mission (in-memory only, not shipped data).
	mp.missions["mission_2_test"] = {"id": "mission_2_test", "name": "Test Mission 2"}
	(mp.missions["mission_1_bandit_territory"] as Dictionary)["nextMissionId"] = "mission_2_test"
	_eq(mp.next_after("mission_1_bandit_territory"), "mission_2_test", "manager follows nextMissionId from mission data")
	_check(mp.has_next_mission("mission_1_bandit_territory"), "has_next_mission true when data defines a next mission")
	_eq(str(mp.next_mission_after("mission_1_bandit_territory").get("name", "")), "Test Mission 2", "next mission comes from mission data")

	# --- Multiplayer confirm vote: 3 players, future mission exists ---
	var players := [
		{"id": "p1", "name": "ANNA"},
		{"id": "p2", "name": "BRAM"},
		{"id": "p3", "name": "CY"},
	]
	mp.begin_confirm("mission_1_bandit_territory", players)
	_eq(mp.next_mission_id, "mission_2_test", "confirm session: next mission id from data")
	_eq(mp.required.size(), 3, "confirm session: 3 players required")
	var r1: Dictionary = mp.confirm("p1", "ANNA")
	_check(bool(r1.get("ok", false)), "p1 confirm accepted")
	_check(not bool(r1.get("allConfirmed", false)), "one confirm is not enough")
	_eq(mp.confirmed_names(), ["ANNA"], "confirmed list shows ANNA")
	_eq(mp.pending_players(), ["p2", "p3"], "pending players p2, p3")
	_check(not mp.load_emitted, "next mission not loaded after 1 of 3 confirms")
	_eq(mp.load_count, 0, "loadCount 0 after 1 of 3 confirms")
	var r1b: Dictionary = mp.confirm("p1", "ANNA")
	_check(bool(r1b.get("duplicate", false)), "duplicate confirm from p1 is ignored")
	_eq(mp.confirmed_names(), ["ANNA"], "duplicate confirm does not add a second entry")
	_eq(mp.load_count, 0, "duplicate confirm does not load")
	var rx: Dictionary = mp.confirm("zz", "ZZ")
	_eq(str(rx.get("error", "")), "not_a_player", "confirm from a player who is not in the party is rejected")
	var r2: Dictionary = mp.confirm("p2", "BRAM")
	_check(not bool(r2.get("allConfirmed", false)), "2 of 3 confirms is not enough")
	_eq(mp.confirmed_names(), ["ANNA", "BRAM"], "confirmed list shows ANNA, BRAM")
	var r3: Dictionary = mp.confirm("p3", "CY")
	_check(bool(r3.get("allConfirmed", false)), "all 3 confirmed")
	_check(bool(r3.get("loadNext", false)), "next mission load requested once all confirmed")
	_eq(str(r3.get("loadMissionId", "")), "mission_2_test", "load targets the configured next mission")
	_eq(mp.load_count, 1, "exactly one next-mission load")
	var r3b: Dictionary = mp.confirm("p3", "CY")
	_check(bool(r3b.get("duplicate", false)) and not bool(r3b.get("loadNext", false)), "duplicate confirm after all confirmed does not load again")
	var r1c: Dictionary = mp.confirm("p1", "ANNA")
	_check(not bool(r1c.get("loadNext", false)), "earlier confirmer pressing again after the load does not load again")
	_eq(mp.load_count, 1, "no duplicate next-mission load")

	# --- Real Mission 2 data (last mission): no next mission -> coming soon, never loads ---
	var mp2 := MissionProgression.new()
	mp2.begin_confirm("mission_2_blackthorn_fortress", [{"id": "p1", "name": "ANNA"}, {"id": "p2", "name": "BRAM"}])
	_eq(mp2.next_mission_id, "", "Mission 2 vote: no next mission configured")
	var a1: Dictionary = mp2.confirm("p1", "ANNA")
	_check(not bool(a1.get("allConfirmed", false)) and not bool(a1.get("comingSoon", false)), "1 of 2: not all confirmed yet, not coming soon yet")
	_eq(mp2.confirmed_names(), ["ANNA"], "names list shows who confirmed")
	var a1b: Dictionary = mp2.confirm("p1", "ANNA")
	_check(bool(a1b.get("duplicate", false)), "duplicate ignored (Mission 1)")
	_eq(mp2.confirmed_names(), ["ANNA"], "still 1 confirmed")
	var a2: Dictionary = mp2.confirm("p2", "BRAM")
	_check(bool(a2.get("allConfirmed", false)), "all 2 confirmed (Mission 1)")
	_check(bool(a2.get("comingSoon", false)), "no next mission -> comingSoon")
	_check(not bool(a2.get("loadNext", false)), "comingSoon never requests a mission load")
	_eq(mp2.load_count, 0, "loadCount stays 0 (no fake mission)")
	_eq(str(a2.get("loadMissionId", "")), "", "no mission id to load")
	var dbg2: Dictionary = mp2.to_debug()
	_check(bool(dbg2.get("comingSoon", false)) and bool(dbg2.get("active", false)), "debug state: coming soon session active")
	_eq(str(dbg2.get("comingSoonTitle", "")), "MORE MISSIONS COMING SOON", "debug state: coming-soon title")
	# Mission 1 with real data: its next mission is Mission 2, so the vote loads it.
	var mp4 := MissionProgression.new()
	mp4.begin_confirm("mission_1_bandit_territory", [{"id": "p1", "name": "ANNA"}, {"id": "p2", "name": "BRAM"}])
	_eq(mp4.next_mission_id, "mission_2_blackthorn_fortress", "Mission 1 vote: next mission id from data")
	mp4.confirm("p1", "ANNA")
	var m4: Dictionary = mp4.confirm("p2", "BRAM")
	_check(bool(m4.get("loadNext", false)) and str(m4.get("loadMissionId", "")) == "mission_2_blackthorn_fortress", "Mission 1 vote: all confirmed loads Mission 2")
	_eq(mp4.load_count, 1, "Mission 1 vote: one Mission 2 load")

	# --- Server status applied on a client (multiplayer) ---
	var mp3 := MissionProgression.new()
	mp3.begin_confirm("mission_1_bandit_territory", [{"id": "p1", "name": "ANNA"}, {"id": "p2", "name": "BRAM"}, {"id": "p3", "name": "CY"}])
	mp3.apply_remote_status({"active": true, "missionId": "mission_1_bandit_territory", "nextMissionId": null, "requiredCount": 3, "confirmedList": [{"id": "p1", "name": "ANNA"}, {"id": "p3", "name": "CY"}], "allConfirmed": false, "comingSoon": false})
	_eq(mp3.confirmed_names(), ["ANNA", "CY"], "apply_remote_status: confirmed names from the server")
	_eq(mp3.pending_players(), ["p2"], "apply_remote_status: pending list from the server")
	_check(not mp3.all_confirmed, "apply_remote_status: not all confirmed yet")
	mp3.apply_remote_status({"active": true, "missionId": "mission_1_bandit_territory", "nextMissionId": null, "requiredCount": 3, "confirmedList": [{"id": "p1", "name": "ANNA"}, {"id": "p2", "name": "BRAM"}, {"id": "p3", "name": "CY"}], "allConfirmed": true, "comingSoon": true})
	_eq(mp3.confirmed_names(), ["ANNA", "BRAM", "CY"], "apply_remote_status: all names once everyone confirmed")
	_check(mp3.all_confirmed and mp3.coming_soon, "apply_remote_status: all confirmed + coming soon")
	_eq(mp3.load_count, 0, "apply_remote_status never loads a mission itself")
	mp3.apply_remote_status({"active": false})
	_check(not mp3.session_active, "apply_remote_status: inactive closes the session")
	await _wait_frames(1)


# ---------------------------------------------------------------------------
# C. Rusk boss AI
# ---------------------------------------------------------------------------

func _section_boss_ai() -> void:
	section_name = "boss_ai"
	# --- scripted during the cinematic intro ---
	var lab := _make_lab(14150.0)
	var engine = lab["engine"]
	var hero: Combatant = lab["hero"]
	var st: Dictionary = lab["st"]
	var boss: Combatant = lab["boss"]
	_eq(str(st.get("profile", "")), "boss", "Rusk uses the boss AI profile")
	_eq((st.get("attacks", []) as Array).size(), 7, "boss state keeps all 7 attacks (phase gating at pick time)")
	_near(boss.stats.max_hp(), 1800.0, 0.01, "solo boss HP 1800")
	_near(boss.body_size.x, 92.0, 0.01, "boss body width 92 px (swordsman 28 px)")
	_near(boss.body_size.y, 120.0, 0.01, "boss body height 120 px (swordsman 54 px)")
	_lab_step(lab, 1.2)
	_eq(str(st["state"]), EnemyAIScript.STATE_PATROL, "scripted: boss holds position during the intro")
	_eq(int(st["casts"]), 0, "scripted: boss does not attack during the intro")
	_near(boss.position.x, 14260.0, 0.01, "scripted: boss stays at the throne (14260)")

	# --- engage: opens with the gap, then picks legal attacks ---
	EnemyAIScript.engage(st)
	_check(not bool(st["scripted"]) and bool(st["alerted"]), "engage(): boss leaves the scripted intro state")
	_eq(str(st["state"]), EnemyAIScript.STATE_PURSUE, "engage(): boss pursues")
	_near(float(st["gap_left"]), 0.4, 0.001, "engage(): initial breathing gap 0.4 s")
	_near(float(st["gap_base"]), 0.9, 0.001, "phase 1 attack gap 0.9 s")
	_near(float(st["phase_move_bonus"]), 1.0, 0.001, "phase 1 move speed x1.0")
	# picker in phase 1: never a phase-2 attack
	var weights_all := _all_weights()
	var picked_melee: Dictionary = {}
	for i in 120:
		boss.cooldowns.clear()
		var slot: int = EnemyAIScript._boss_choose_attack(st, engine, 110.0)
		if slot >= 0:
			picked_melee[slot] = true
	_eq(picked_melee.keys().size(), 3, "phase 1 at melee range: cleaver, slam and reinforcements are eligible")
	_check(picked_melee.has(BOSS_SLOTS["rusk_cleaver_smash"]) and picked_melee.has(BOSS_SLOTS["rusk_ground_slam"]) and picked_melee.has(BOSS_SLOTS["rusk_reinforcements"]), "phase 1 melee picks: cleaver, slam, reinforcements")
	_check(not picked_melee.has(BOSS_SLOTS["rusk_berserker_rage"]) and not picked_melee.has(BOSS_SLOTS["rusk_whirlwind"]), "phase 1 picker never returns phase-2 attacks")
	var picked_mid: Dictionary = {}
	for i in 160:
		boss.cooldowns.clear()
		var slotm: int = EnemyAIScript._boss_choose_attack(st, engine, 260.0)
		if slotm >= 0:
			picked_mid[slotm] = true
	_eq(picked_mid.keys().size(), 3, "phase 1 at mid range: charge, flask and reinforcements are eligible")
	_check(picked_mid.has(BOSS_SLOTS["rusk_shoulder_charge"]) and picked_mid.has(BOSS_SLOTS["rusk_blazing_flask"]), "phase 1 mid-range picks include charge + flask")
	_check(not picked_mid.has(BOSS_SLOTS["rusk_cleaver_smash"]) and not picked_mid.has(BOSS_SLOTS["rusk_ground_slam"]), "phase 1 mid-range picks exclude melee-only attacks")
	# eligibility helpers
	_check(EnemyAIScript._boss_attack_ready(st, engine, st["attacks"][BOSS_SLOTS["rusk_berserker_rage"]], 110.0, 2, weights_all), "rage is ready in phase 2")
	_check(not EnemyAIScript._boss_attack_ready(st, engine, st["attacks"][BOSS_SLOTS["rusk_berserker_rage"]], 110.0, 1, weights_all), "rage is not ready in phase 1")
	_check(EnemyAIScript._boss_attack_ready(st, engine, st["attacks"][BOSS_SLOTS["rusk_whirlwind"]], 110.0, 2, weights_all), "whirlwind is ready in phase 2")
	_check(not EnemyAIScript._boss_attack_ready(st, engine, st["attacks"][BOSS_SLOTS["rusk_whirlwind"]], 110.0, 1, weights_all), "whirlwind is not ready in phase 1")
	_check(not EnemyAIScript._boss_attack_ready(st, engine, st["attacks"][BOSS_SLOTS["rusk_shoulder_charge"]], 110.0, 1, weights_all), "charge is not used at point-blank range")
	_check(EnemyAIScript._boss_attack_ready(st, engine, st["attacks"][BOSS_SLOTS["rusk_shoulder_charge"]], 260.0, 1, weights_all), "charge is used at mid range")
	_check(not EnemyAIScript._boss_attack_ready(st, engine, st["attacks"][BOSS_SLOTS["rusk_blazing_flask"]], 80.0, 1, weights_all), "flask is not used at point-blank range")
	_check(EnemyAIScript._boss_attack_ready(st, engine, st["attacks"][BOSS_SLOTS["rusk_blazing_flask"]], 260.0, 1, weights_all), "flask is used at mid range")

	# --- fight simulation phase 1 (melee): cleaver + slam used, reinforcements requested ---
	boss.stats.hp = boss.stats.max_hp()
	_tp_lab(lab, 14150.0)
	boss.position = Vector2(14260.0, GROUND)
	var seen_p1: Dictionary = {}
	var summon_seen := 0
	var last_casts := int(st["casts"])
	for i in int(32.0 / DT):
		_lab_step(lab, DT)
		if int(st["casts"]) > last_casts:
			last_casts = int(st["casts"])
			seen_p1[str(st["last_attack_id"])] = true
		if not (st["summon_request"] as Dictionary).is_empty():
			summon_seen += 1
			st["summon_request"] = {}
		if seen_p1.has("rusk_cleaver_smash") and seen_p1.has("rusk_ground_slam") and seen_p1.has("rusk_reinforcements"):
			break
	_check(seen_p1.has("rusk_cleaver_smash"), "phase 1: heavy melee swing (cleaver smash) used in combat")
	_check(seen_p1.has("rusk_ground_slam"), "phase 1: ground slam AOE used in combat")
	_check(seen_p1.has("rusk_reinforcements"), "phase 1: reinforcements special used in combat")
	_check(summon_seen >= 1, "summon request raised for the mission to spawn adds")
	_check(int(st["casts"]) >= 3, "boss performed several attacks (%d)" % int(st["casts"]))
	for id in seen_p1.keys():
		_check(str(id) != "rusk_berserker_rage" and str(id) != "rusk_whirlwind", "phase 1 never cast %s" % str(id))
	# maxUses: reinforcements only twice
	var re_slot: int = BOSS_SLOTS["rusk_reinforcements"]
	boss.cooldowns["rusk_reinforcements"] = 0.0
	st["uses"] = {"rusk_reinforcements": 1}
	_check(EnemyAIScript._boss_attack_ready(st, engine, st["attacks"][re_slot], 110.0, 1, weights_all), "reinforcements are ready for their 2nd use")
	st["uses"] = {"rusk_reinforcements": 2}
	_check(not EnemyAIScript._boss_attack_ready(st, engine, st["attacks"][re_slot], 110.0, 1, weights_all), "reinforcements are blocked after 2 uses")

	# --- fight simulation phase 1 (mid range): charge + flask ---
	_lab_reset_boss(lab)
	_tp_lab(lab, 13940.0)
	var seen_range: Dictionary = {}
	last_casts = int(st["casts"])
	for i in int(30.0 / DT):
		# keep the hero at mid range (260 px: inside the on-screen charge / flask band)
		_tp_lab(lab, boss.position.x - 260.0)
		_lab_step(lab, DT)
		if int(st["casts"]) > last_casts:
			last_casts = int(st["casts"])
			seen_range[str(st["last_attack_id"])] = true
		if not (st["summon_request"] as Dictionary).is_empty():
			st["summon_request"] = {}
		if seen_range.has("rusk_shoulder_charge") and seen_range.has("rusk_blazing_flask"):
			break
	_check(seen_range.has("rusk_shoulder_charge"), "phase 1: charging attack used at mid range")
	_check(seen_range.has("rusk_blazing_flask"), "phase 1: explosive ranged attack used at mid range")

	# --- flask splash: direct target + second hero inside the 105 px splash radius ---
	_lab_reset_boss(lab)
	_tp_lab(lab, 13960.0)
	boss.position = Vector2(14260.0, GROUND)
	boss.facing = -1
	var ally2: Combatant = CombatantScript.from_hero(_hero_def("archer"), rules)
	ally2.id = "hero2"
	ally2.team = "hero"
	ally2.stats.base_max_hp = 100000.0
	ally2.stats.hp = 100000.0
	engine.add_combatant(ally2, Vector2(13960.0 - 55.0, GROUND), 1)
	var hp_a := hero.stats.hp
	var hp_b := ally2.stats.hp
	var pulses: Array = []
	engine.area_pulse.connect(func(info: Dictionary) -> void:
		pulses.append(info)
	)
	var cast: Dictionary = engine.try_cast(boss, "attack3", {"point": hero.center(), "dir": (hero.center() - boss.center()).normalized()})
	_check(bool(cast.get("ok", false)), "explosive flask cast accepted")
	for i in int(3.0 / DT):
		engine.update(DT)
		if int(engine.projectiles.size()) == 0 and i > 5:
			break
	_check(hero.stats.hp < hp_a, "flask direct hit damages the primary target (%.0f -> %.0f)" % [hp_a, hero.stats.hp])
	_check(ally2.stats.hp < hp_b, "flask explosion splashes a second hero inside the radius (%.0f -> %.0f)" % [hp_b, ally2.stats.hp])
	var splash_pulse: Dictionary = {}
	for ev in pulses:
		if str((ev as Dictionary).get("kind", "")) == "splash":
			splash_pulse = ev
	_check(not splash_pulse.is_empty(), "flask hit emits a splash pulse event")
	_near(float(splash_pulse.get("radius", 0.0)), 105.0, 0.01, "splash pulse radius 105")
	_eq(str(splash_pulse.get("ability_id", splash_pulse.get("abilityId", ""))), "rusk_blazing_flask", "splash pulse is tagged with the flask ability")
	engine.remove_combatant("hero2")

	# --- charge: hits the hero once, then recovers ---
	_lab_reset_boss(lab)
	_tp_lab(lab, 13980.0)
	boss.position = Vector2(14260.0, GROUND)
	boss.facing = -1
	EnemyAIScript._start_charge(st, engine, st["attacks"][BOSS_SLOTS["rusk_shoulder_charge"]])
	_eq(str(st["state"]), EnemyAIScript.STATE_CHARGE, "charge starts")
	_check(bool(st["last_ok"]), "charge sets last_ok for the HUD telegraph")
	var hb := hero.stats.hp
	var hit_frame := -1
	var steps := 0
	for i in int(1.6 / DT):
		EnemyAIScript.update(st, engine, DT)
		engine.update(DT)
		steps += 1
		if hit_frame < 0 and hero.stats.hp < hb - 0.5:
			hit_frame = steps
			_check(bool(st["charge_hit"]), "charge registers a hit on the hero")
		if hit_frame >= 0:
			hero.stats.hp = hero.stats.max_hp()
			hero.downed = false
		if str(st["state"]) == EnemyAIScript.STATE_RECOVER:
			break
	_check(hit_frame >= 18 and hit_frame <= 28, "charge reaches the hero 280 px away in about 0.4 s (frame %d)" % hit_frame)
	_check(int(st["hits"]) >= 1, "charge counted as a hit")
	_eq(str(st["state"]), EnemyAIScript.STATE_RECOVER, "charge ends in recovery when it does not hit a wall")
	_check(int(st["wall_impact"]) == 0, "no wall impact on an open-floor charge")
	# --- charge into the arena wall -> wall-impact stagger ---
	_lab_reset_boss(lab)
	_tp_lab(lab, 14200.0)
	boss.position = Vector2(13790.0, GROUND)
	boss.facing = -1
	EnemyAIScript._start_charge(st, engine, st["attacks"][BOSS_SLOTS["rusk_shoulder_charge"]])
	for i in int(0.6 / DT):
		EnemyAIScript.update(st, engine, DT)
		engine.update(DT)
		if str(st["state"]) == EnemyAIScript.STATE_STAGGER:
			break
	_eq(str(st["state"]), EnemyAIScript.STATE_STAGGER, "charge into the arena wall ends in a stagger")
	_eq(int(st["wall_impact"]), 1, "wall impact counted")
	_near(float(st["state_total"]), 1.5, 0.01, "wall-impact stagger lasts 1.5 s")
	_check(boss.position.x >= 13680.0 + boss.body_size.x * 0.5 - 0.5, "boss never leaves the arena (x %.1f)" % boss.position.x)
	_eq(int(st["stagger_count"]), 0, "wall-impact stagger is not a poise break")

	# --- hurt reaction: single hits below 26 do nothing, >= 26 interrupts once ---
	_lab_reset_boss(lab)
	var hurt0 := int(st["hurt_count"])
	_hit_boss(st, 10.0)
	_eq(int(st["hurt_count"]), hurt0, "small hit does not trigger the damage reaction")
	_hit_boss(st, 26.0)
	_eq(int(st["hurt_count"]), hurt0 + 1, "hit >= 26 triggers the damage reaction")
	_eq(str(st["state"]), EnemyAIScript.STATE_HURT, "boss is in the hurt state")
	_near(float(st["state_total"]), 0.3, 0.001, "damage reaction lasts 0.3 s")
	_hit_boss(st, 30.0)
	_eq(int(st["hurt_count"]), hurt0 + 1, "no second reaction while already reacting")
	_lab_step(lab, 0.4)
	_check(str(st["state"]) != EnemyAIScript.STATE_HURT, "damage reaction ends after 0.3 s")

	# --- poise: build up, break -> stagger, immunity, recovery ---
	_lab_reset_boss(lab)
	_hit_boss(st, 30.0)
	_lab_step(lab, 0.35)
	_hit_boss(st, 30.0)
	_check(str(st["state"]) != EnemyAIScript.STATE_STAGGER, "60 poise damage does not break poise")
	_lab_step(lab, 1.0)
	_near(float(st["poise_damage"]), 49.12, 1.0, "poise recovers 8 per second (57.1 -> ~49.1 after 1 s)")
	_lab_reset_boss(lab)
	var staggers0 := int(st["stagger_count"])
	_hit_boss(st, 30.0)
	_lab_step(lab, 0.35)
	_hit_boss(st, 30.0)
	_lab_step(lab, 0.35)
	_hit_boss(st, 40.0)
	_lab_step(lab, 0.35)
	_hit_boss(st, 40.0)
	_lab_step(lab, 0.35)
	_check(str(st["state"]) != EnemyAIScript.STATE_STAGGER, "just below the poise threshold: no stagger yet")
	_hit_boss(st, 40.0)
	_eq(int(st["stagger_count"]), staggers0 + 1, "poise break (>= 140) triggers the stagger")
	_eq(str(st["state"]), EnemyAIScript.STATE_STAGGER, "boss is staggered")
	_near(float(st["state_total"]), 2.4, 0.01, "stagger lasts 2.4 s")
	_lab_step(lab, 1.0)
	_eq(str(st["state"]), EnemyAIScript.STATE_STAGGER, "boss is vulnerable for the whole stagger")
	_lab_step(lab, 1.5)
	_check(str(st["state"]) != EnemyAIScript.STATE_STAGGER, "stagger ends after 2.4 s")
	# immunity: 9 s after the break
	_hit_boss(st, 150.0)
	_lab_step(lab, 0.4)
	_eq(int(st["stagger_count"]), staggers0 + 1, "no second poise break during the 9 s immunity window")
	_lab_step(lab, 8.2)
	_hit_boss(st, 150.0)
	_eq(int(st["stagger_count"]), staggers0 + 2, "poise can break again after the immunity window")

	# --- phase 2: enraged at <= 50% HP ---
	_lab_reset_boss(lab)
	boss.stats.hp = boss.stats.max_hp() * 0.60
	_lab_step(lab, 0.1)
	_eq(str(st["phase_id"]), "phase_1", "still phase 1 above 50% HP")
	boss.stats.hp = boss.stats.max_hp() * 0.50
	EnemyAIScript.update(st, engine, DT)
	_eq(str(st["phase_id"]), "phase_2", "phase 2 at 50% HP")
	_eq(int(st["phase_changed"]), 1, "phase change counted once")
	_eq(str(st["anim"]), "attack_rage", "phase 2 enters with the enrage animation")
	_check(float(st["roar_left"]) > 0.0, "enrage roar holds the boss briefly")
	_near(float(st["gap_base"]), 0.55, 0.001, "phase 2 attack gap 0.55 s")
	_near(float(st["phase_move_bonus"]), 1.15, 0.001, "phase 2 move speed +15%")
	# picks in phase 2 at melee range include rage + whirlwind
	var picked_p2: Dictionary = {}
	for i in 200:
		boss.cooldowns.clear()
		st["uses"] = {}
		var slot2: int = EnemyAIScript._boss_choose_attack(st, engine, 110.0)
		if slot2 >= 0:
			picked_p2[slot2] = true
	_eq(picked_p2.keys().size(), 5, "phase 2 at melee range: 5 eligible attacks (cleaver, slam, rage, whirlwind, reinforcements)")
	_check(picked_p2.has(BOSS_SLOTS["rusk_berserker_rage"]), "phase 2 picker can choose berserker rage")
	_check(picked_p2.has(BOSS_SLOTS["rusk_whirlwind"]), "phase 2 picker can choose whirlwind")
	_check(picked_p2.has(BOSS_SLOTS["rusk_cleaver_smash"]) and picked_p2.has(BOSS_SLOTS["rusk_ground_slam"]), "phase 2 keeps cleaver + slam")
	# phase 2 simulation: rage buff + whirlwind are actually cast
	boss.stats.hp = boss.stats.max_hp() * 0.45
	boss.cooldowns.clear()
	st["roar_left"] = 0.0
	st["gap_left"] = 0.0
	st["uses"] = {}
	_tp_lab(lab, 14150.0)
	boss.position = Vector2(14260.0, GROUND)
	var seen_p2: Dictionary = {}
	var rage_buff_seen := false
	last_casts = int(st["casts"])
	for i in int(60.0 / DT):
		boss.stats.hp = minf(boss.stats.hp, boss.stats.max_hp() * 0.45)
		hero.stats.hp = hero.stats.max_hp()
		EnemyAIScript.update(st, engine, DT)
		engine.update(DT)
		if not (st["summon_request"] as Dictionary).is_empty():
			st["summon_request"] = {}
		if int(st["casts"]) > last_casts:
			last_casts = int(st["casts"])
			seen_p2[str(st["last_attack_id"])] = true
		if boss.buff_remaining("rusk_berserker_rage_buff") > 0.0:
			rage_buff_seen = true
		if seen_p2.has("rusk_berserker_rage") and seen_p2.has("rusk_whirlwind") and rage_buff_seen:
			break
	_check(seen_p2.has("rusk_berserker_rage"), "phase 2 casts berserker rage in combat")
	_check(rage_buff_seen, "berserker rage applies its self buff")
	_check(seen_p2.has("rusk_whirlwind"), "phase 2 casts whirlwind in combat")
	_eq(int(st["phase_changed"]), 1, "phase change does not repeat")
	boss.stats.hp = boss.stats.max_hp() * 0.80
	_lab_step(lab, 0.1)
	_eq(str(st["phase_id"]), "phase_2", "phase never goes back to phase 1")
	await _wait_frames(1)


# ---------------------------------------------------------------------------
# D. Full-mission scene
# ---------------------------------------------------------------------------

func _section_mission_scene() -> void:
	section_name = "mission_scene"
	MissionProgression.reset_completions()
	# Phase 7: the full mission saves its solo profile; keep that out of the
	# developer's real profile by using a temporary file for this test run.
	var prof: Node = root.get_node_or_null("Profile")
	var had_profile := prof != null
	if had_profile:
		prof.call("set_storage_path", "user://test_phase6_profile.json")
		prof.call("reset_profile")
	var hero := _hero_def("archer")
	var hero_name := str(hero.get("name", "Archer"))
	var mission_node = load("res://src/mission/mission.gd").new()
	mission_node.setup({
		"mode": "solo", "heroId": "archer", "heroName": hero_name,
		"missionId": "mission_1_bandit_territory", "missionName": "Bandit Territory",
		"players": [{"slot": 0, "name": "PLAYER 1", "heroId": "archer", "heroName": hero_name}],
	})
	root.add_child(mission_node)
	keep_alive_node = mission_node
	await _wait_frames(4)

	var dbg: Dictionary = mission_node.get_debug_state()
	var mdbg: Dictionary = dbg.get("mission", {})
	_eq(str(mdbg.get("id", "")), "mission_1_bandit_territory", "mission: Mission 1 loaded")
	_eq(int(mdbg.get("phase", 0)), 8, "mission: build marker (Phase 8 keeps the Phase 6 scene)")
	_eq(str(mdbg.get("slice", "")), "full", "mission: no encounterId -> default full Mission 1 layout")
	_eq(str(mdbg.get("encounterId", "")), "m1_bandit_territory", "mission: full encounter m1_bandit_territory")
	_eq(str((dbg.get("encounter", {}) as Dictionary).get("id", "")), "m1_bandit_territory", "mission: encounter from encounters.json")
	_eq((dbg.get("dummies", []) as Array).size(), 0, "mission: no Phase 3 practice targets in the full layout")
	_eq((dbg.get("sections", []) as Array).size(), 12, "mission: 12 sections tracked")
	_eq((dbg.get("waves", []) as Array).size(), 18, "mission: 18 waves")
	_eq((dbg.get("containers", []) as Array).size(), 14, "mission: 14 loot containers")
	_eq((dbg.get("enemies", []) as Array).size(), 0, "mission: no enemies before the first trigger")
	_eq(int((dbg.get("encounter", {}) as Dictionary).get("civilians", 0)), 4, "mission: 4 civilians")
	_eq(str(dbg.get("overlay", "")), "none", "mission: no overlay at start")
	_eq(bool((dbg.get("boss", {}) as Dictionary).get("present", false)), false, "mission: boss not present at start")
	_check(mission_node.hud_subtitle().find("RESCUED 0/4") >= 0, "mission HUD shows the civilian counter: %s" % mission_node.hud_subtitle())
	_check(mission_node.hud_title().find("BANDIT TERRITORY") >= 0, "mission HUD shows the mission name: %s" % mission_node.hud_title())
	var ids: Array = []
	for s in dbg.get("sections", []):
		ids.append(str((s as Dictionary).get("id", "")))
	_eq(ids, SECTION_IDS, "mission: section id order")
	# world art layers
	var world = mission_node.world
	await _wait_frames(2)
	_eq(world._m1_sections.size(), 12, "world: 12 baked section strips")
	_eq(world._m1_tex.size(), 12, "world: 12 section textures loaded")
	_check(world._m1_sky != null and world._m1_far != null and world._m1_mid != null and world._m1_fg != null, "world: sky + 3 parallax layers loaded")
	_check((world._m1_scene.get("fires", []) as Array).size() >= 8, "world: camp fires placed (%d)" % (world._m1_scene.get("fires", []) as Array).size())
	_check(world._m1_ready, "world: Mission 1 environment ready")
	_eq(mission_node.enemy_defs.has("rusk"), true, "mission: Rusk definition loaded")
	_near(mission_node._boss_hp_scale(1), 1.0, 0.001, "mission: boss HP scale solo 1.0")
	_near(mission_node._boss_hp_scale(2), 1.6, 0.001, "mission: boss HP scale 2 players 1.6")
	_near(mission_node._boss_hp_scale(3), 2.2, 0.001, "mission: boss HP scale 3 players 2.2")
	_near(mission_node._boss_hp_scale(4), 2.8, 0.001, "mission: boss HP scale 4 players 2.8")
	var spawn_x := float(mdbg.get("spawnX", 0.0))

	# --- Section 1: mission introduction story card ---
	mission_node._begin_mission()
	await _wait_frames(2)
	dbg = mission_node.get_debug_state()
	var story: Dictionary = dbg.get("story", {})
	_check(bool(story.get("active", false)), "intro: story card appears after BEGIN")
	_check(float(story.get("secondsLeft", 0.0)) > 6.0, "intro: story card shows for 7 s (left %.1f s)" % float(story.get("secondsLeft", 0.0)))
	_eq(bool(mission_node.hero_node.active), false, "intro: story card locks the hero")
	_eq(str(dbg.get("musicCue", "")), "mission_1_explore", "intro: exploration music cue set (music hook)")
	_eq(mission_node._player_locked(), true, "intro: mission input is locked while the story card shows")
	var x_before: float = mission_node.hero.position.x
	mission_node.control_move(0.02, 1.0, false, false)
	_near(mission_node.hero.position.x, x_before, 0.01, "intro: hero cannot move during the story card")
	var left_a := float(story.get("secondsLeft", 0.0))
	await _wait_physics(12)
	dbg = mission_node.get_debug_state()
	_check(float((dbg.get("story", {}) as Dictionary).get("secondsLeft", 0.0)) < left_a, "intro: story card timer runs down")
	mission_node._dismiss_story()
	await _wait_physics(3)
	dbg = mission_node.get_debug_state()
	_eq(bool((dbg.get("story", {}) as Dictionary).get("active", true)), false, "intro: story card dismissed")
	_eq(bool(mission_node.hero_node.active), true, "intro: hero active after the story card")
	_eq(str(dbg.get("currentSection", "")), "mission_intro", "intro: section 01 active after the story card")
	_check(str(mission_node.hud.toast_text).find("INTO THE BANDIT TERRITORY") >= 0, "intro: section 01 banner toast: %s" % str(mission_node.hud.toast_text))
	_check(str(dbg.get("currentSection", "")) != "bandit_captain" and not bool((dbg.get("mission", {}) as Dictionary).get("storyActive", true)), "intro: story flag cleared")
	_eq(bool(mission_node.is_paused()), false, "intro: mission running")

	# tanky hero for the scripted walkthrough
	mission_node.hero.stats.base_max_hp = 5000.0
	mission_node.hero.stats.base_damage = 60.0
	mission_node.hero.stats.hp = 5000.0

	# --- Section 2: initial bandit encounter (forest trail), controlled waves ---
	_tp(mission_node, 1180.0)
	var spawned: bool = await _wait_until(func() -> bool: return mission_node.enemies.size() >= 2, 110)
	_check(spawned, "encounter 1: forest_trail_1 spawns bandits after entering the trigger")
	_eq(mission_node.enemy_spawn_log.size(), 3, "encounter 1: exactly 3 enemies in the first wave")
	_eq(_alive_enemies(mission_node).size(), 3, "encounter 1: 3 alive")
	var trail1: Dictionary = mission_node.wave_states[0]
	_eq(str(trail1.get("id", "")), "forest_trail_1", "encounter 1: first wave id")
	_check(bool(trail1.get("spawned", false)), "encounter 1: wave marked spawned")
	_eq(str(mission_node.get_debug_state().get("currentSection", "")), "forest_trail", "encounter 1: section 02 active")
	_eq(str(mission_node.get_debug_state().get("musicCue", "")), "mission_1_combat", "encounter 1: combat music cue set (hook)")
	# no other wave spawned while the first wave is alive
	await _wait_physics(70)
	_eq(mission_node.enemy_spawn_log.size(), 3, "encounter 1: no extra spawns while the wave is alive (no continuous spawning)")
	# kill wave 1 -> wave 2 arms after its delay and spawns 3 more
	for st in _alive_enemies(mission_node):
		var s: Dictionary = st
		_keep_hero_alive(mission_node)
		_kill_enemy(mission_node, s)
	await _wait_physics(4)
	_eq(_alive_enemies(mission_node).size(), 0, "encounter 1: wave 1 cleared")
	var spawned2: bool = await _wait_until(func() -> bool: return mission_node.enemy_spawn_log.size() >= 5, 220)
	_check(spawned2, "encounter 1: forest_trail_2 spawns after wave 1 is cleared")
	_eq(mission_node.enemy_spawn_log.size(), 7, "encounter 1: 4 more bandits (7 total in section 2)")
	await _wait_physics(80)
	for st in _alive_enemies(mission_node):
		var s2: Dictionary = st
		_keep_hero_alive(mission_node)
		_kill_enemy(mission_node, s2)
	await _wait_physics(120)
	_eq(mission_node.enemy_spawn_log.size(), 7, "encounter 1: nothing else spawns after the section is cleared (breathing room)")
	_check(bool(mission_node.wave_states[1].get("cleared", false)), "encounter 1: wave 2 marked cleared")
	_eq(str(mission_node.get_debug_state().get("musicCue", "")), "mission_1_explore", "encounter 1: music hook returns to exploration when the field is clear")
	_eq(int((mission_node.get_debug_state().get("stats", {}) as Dictionary).get("banditsDefeated", 0)), 7, "encounter 1: stats banditsDefeated = 7")

	# --- Section 3: exploration + attack-opened container (barrel at 3430) ---
	_tp(mission_node, 3402.0)
	await _wait_physics(3)
	dbg = mission_node.get_debug_state()
	_eq(str(dbg.get("currentSection", "")), "forest_paths", "exploration: section 03 active")
	var barrel_state: Dictionary = {}
	for c in dbg.get("containers", []):
		if str((c as Dictionary).get("id", "")) == "forest_paths_barrel":
			barrel_state = c
	_eq(str(barrel_state.get("openMethod", "")), "attack", "loot: barrel opens by attacking it")
	_eq(bool(barrel_state.get("opened", true)), false, "loot: barrel starts closed")
	_check(mission_node.engine.get_combatant("forest_paths_barrel") != null, "loot: barrel has a breakable combatant in the engine")
	_eq(_alive_enemies(mission_node).size(), 0, "exploration: no bandits in the exploration section")
	mission_node.cursor_world = Vector2(3430.0, 302.0)
	mission_node.control_primary(true)
	var barrel_open: bool = await _wait_until(func() -> bool: return bool(mission_node._container_record("forest_paths_barrel").get("opened", false)), 100)
	_check(barrel_open, "loot: hero arrow breaks the barrel and opens it")
	dbg = mission_node.get_debug_state()
	var opened_ev: Array = _events_of(dbg.get("lootEvents", []), "container_opened")
	_check(opened_ev.size() >= 1 and str((opened_ev[0] as Dictionary).get("method", "")) == "attack", "loot: container_opened event with method attack")
	_eq(mission_node.engine.get_combatant("forest_paths_barrel") == null, true, "loot: opened barrel is removed from the engine")
	_eq(int((dbg.get("stats", {}) as Dictionary).get("containersOpened", 0)), 1, "loot: stats containersOpened = 1")

	# --- Section 4: civilian rescue (civ_forest_1 tied at 4300) ---
	_tp(mission_node, 4262.0)
	await _wait_physics(3)
	_eq(str(mission_node.get_debug_state().get("currentSection", "")), "first_captive", "rescue: section 04 active")
	var civ_rec: Dictionary = mission_node.civilian_mgr.get_civilian("civ_forest_1")
	var rope: Combatant = civ_rec["rope"]
	rope.take_damage(mission_node.hero.stats.snapshot(), {"id": "test_rope", "name": "Test", "baseDamage": 40.0, "damageScale": 1.0}, {"source_id": mission_node.hero.id, "allow_crit": false})
	_keep_hero_alive(mission_node)
	var freed: bool = await _wait_until(func() -> bool: return str(civ_rec.get("anim", "")) == "freed_idle", 140)
	_check(freed, "rescue: rope destroyed -> civilian freed (freed_idle)")
	_keep_hero_alive(mission_node)
	mission_node.control_interact()
	await _wait_frames(3)
	dbg = mission_node.get_debug_state()
	_eq(str(_civ_dbg(dbg, "civ_forest_1").get("state", "")), "rescued", "rescue: civ_forest_1 rescued")
	_eq(mission_node.civilian_mgr.rescued_count(), 1, "rescue: civilian manager rescued_count = 1")
	_check(mission_node.hud_subtitle().find("RESCUED 1/4") >= 0, "rescue: HUD counter shows RESCUED 1/4")

	# --- Section 5: bandit camp encounter + camp containers ---
	_tp(mission_node, 5300.0)
	await _wait_physics(4)
	# 3 bandits of first_captive_1 are still alive far behind + 3 new camp guards
	var camp_spawn: bool = await _wait_until(func() -> bool: return _alive_enemies(mission_node).size() >= 6, 130)
	_check(camp_spawn, "camp: outer_camp_1 spawns 3 bandits at the camp entrance")
	_eq(str(mission_node.get_debug_state().get("currentSection", "")), "outer_camp", "camp: section 05 active")
	for st in _alive_enemies(mission_node):
		var cs: Dictionary = st
		_keep_hero_alive(mission_node)
		_kill_enemy(mission_node, cs)
	var camp_spawn2: bool = await _wait_until(func() -> bool: return _alive_enemies(mission_node).size() >= 1, 260)
	_check(camp_spawn2, "camp: next camp wave spawns after the previous one is cleared")
	await _wait_physics(2)

	# --- Section 6: mixed enemy groups (ambush at the barricade) ---
	_tp(mission_node, 7400.0)
	var ambush_spawn: bool = await _wait_until(func() -> bool: return bool(mission_node.wave_states[7].get("spawned", false)), 100)
	_eq(str(mission_node.wave_states[7].get("id", "")), "ambush_1", "mixed groups: wave 8 is ambush_1")
	_check(ambush_spawn, "mixed groups: ambush_1 spawns at the barricade")
	_eq(str(mission_node.get_debug_state().get("currentSection", "")), "mixed_groups", "mixed groups: section 06 active")
	# clear every wave of the ambush section (3 waves)
	var guard := 0
	while guard < 8:
		guard += 1
		_keep_hero_alive(mission_node)
		for st in _alive_enemies(mission_node):
			var ms: Dictionary = st
			_kill_enemy(mission_node, ms)
		await _wait_physics(175)
		if bool(mission_node.wave_states[9].get("cleared", false)):
			break
	_check(bool(mission_node.wave_states[9].get("cleared", false)), "mixed groups: all 3 ambush waves cleared")
	var kinds_ambush: Dictionary = {}
	for sp in mission_node.enemy_spawn_log:
		if str((sp as Dictionary).get("waveId", "")).begins_with("ambush_"):
			kinds_ambush[str((sp as Dictionary).get("enemyId", ""))] = true
	_check(kinds_ambush.size() >= 3, "mixed groups: waves mix Swordsmen, Archers, Brutes and Commanders (%s)" % str(kinds_ambush.keys()))

	# --- Section 7: loot opportunities (smuggler's cache: chest at 9160, interact-hold) ---
	_tp(mission_node, 9142.0)
	await _wait_physics(3)
	dbg = mission_node.get_debug_state()
	_eq(str(dbg.get("currentSection", "")), "loot_cache", "loot: section 07 active")
	for st in _alive_enemies(mission_node):
		var ls: Dictionary = st
		_keep_hero_alive(mission_node)
		_kill_enemy(mission_node, ls)
	mission_node.hero.potions = 0
	var chest: Dictionary = mission_node._container_record("loot_cache_chest_3")
	_eq(str(((chest.get("def", {}) as Dictionary)).get("openMethod", "")), "interact", "loot: treasure chest opens by interaction")
	_eq(mission_node._nearest_interact_container_id(), "loot_cache_chest_3", "loot: chest is the nearest interactable container")
	var pickups_before: int = mission_node.pickups.size()
	mission_node.cursor_world = Vector2(9160.0, 300.0)
	_keep_hero_alive(mission_node)
	mission_node.control_interact()
	await _wait_frames(2)
	_check(float(chest.get("opening", 0.0)) > 0.0, "loot: INTERACT starts the opening hold (opening bar)")
	_near(float((chest.get("def", {}) as Dictionary).get("interactHoldSeconds", 0.0)), 0.6, 0.01, "loot: chest needs a 0.6 s hold to open")
	var chest_open: bool = await _wait_until(func() -> bool: return bool(mission_node._container_record("loot_cache_chest_3").get("opened", false)), 100)
	_check(chest_open, "loot: treasure chest opens after the hold completes")
	await _wait_frames(2)
	dbg = mission_node.get_debug_state()
	var spawned_ev: Array = _events_of(dbg.get("lootEvents", []), "pickup_spawned")
	_check(spawned_ev.size() >= 1, "loot: chest spawns pickups (%d)" % spawned_ev.size())
	_check(mission_node.pickups.size() > pickups_before, "loot: pickups exist in the world")
	var kinds_pick: Dictionary = {}
	for pk in mission_node.pickups:
		kinds_pick[str((pk as Dictionary).get("kind", ""))] = true
	_check(kinds_pick.has("potion") or kinds_pick.has("buff"), "loot: pickups are potions and/or buffs (%s)" % str(kinds_pick.keys()))
	var collected: bool = await _wait_until(func() -> bool: return int((mission_node.get_debug_state().get("stats", {}) as Dictionary).get("pickupsCollected", 0)) >= 1, 140)
	_check(collected, "loot: hero collects pickups by walking over them (pickupsCollected %d)" % int((mission_node.get_debug_state().get("stats", {}) as Dictionary).get("pickupsCollected", 0)))
	_check(_events_of(mission_node.get_debug_state().get("lootEvents", []), "pickup_collected").size() >= 1, "loot: pickup_collected event logged")
	# table roll: potions and buffs both come out of the loot tables
	var table := {}
	for t in mission_node.loot_data.get("lootTables", []):
		if t is Dictionary and str((t as Dictionary).get("id", "")) == "treasure_chest":
			table = t
	_check(not table.is_empty(), "loot: treasure_chest loot table exists")
	var kinds_rolled: Dictionary = {}
	for i in 80:
		var entry: Dictionary = mission_node._roll_loot_entry(table)
		kinds_rolled[str(entry.get("kind", ""))] = entry
	_check(kinds_rolled.has("potion") and kinds_rolled.has("buff"), "loot: table rolls produce potions and buff pickups (%s)" % str(kinds_rolled.keys()))

	# --- Section 8-9: cave hidden path, wooden bridge, rescues ---
	_tp(mission_node, 10150.0)
	var cave_ok: bool = await _wait_until(func() -> bool: return str(mission_node.get_debug_state().get("currentSection", "")) == "cave_hidden_path", 60)
	_check(cave_ok, "section 8: cave hidden path entered")
	var cave_spawn: bool = await _wait_until(func() -> bool: return _alive_enemies(mission_node).size() >= 3, 130)
	_check(cave_spawn, "cave: cave_1 spawns a bandit group in the hidden path")
	for st in _alive_enemies(mission_node):
		var ks: Dictionary = st
		_keep_hero_alive(mission_node)
		_kill_enemy(mission_node, ks)
	await _wait_physics(150)
	for st in _alive_enemies(mission_node):
		var ks1: Dictionary = st
		_keep_hero_alive(mission_node)
		_kill_enemy(mission_node, ks1)
	_tp(mission_node, 11200.0)
	var bridge_spawn: bool = await _wait_until(func() -> bool: return _alive_enemies(mission_node).size() >= 3, 150)
	_check(bridge_spawn, "bridge: wooden_bridge_1 spawns bandits on the bridge")
	_eq(str(mission_node.get_debug_state().get("currentSection", "")), "wooden_bridge", "bridge: section 09 active")
	# rescue civ_bridge_3 (bridge at 11420)
	_tp(mission_node, 11388.0)
	await _wait_physics(3)
	var civ3: Dictionary = mission_node.civilian_mgr.get_civilian("civ_bridge_3")
	var rope3: Combatant = civ3["rope"]
	_keep_hero_alive(mission_node)
	rope3.take_damage(mission_node.hero.stats.snapshot(), {"id": "test_rope", "name": "Test", "baseDamage": 40.0, "damageScale": 1.0}, {"source_id": mission_node.hero.id, "allow_crit": false})
	var freed3: bool = await _wait_until(func() -> bool: return str(civ3.get("anim", "")) == "freed_idle", 140)
	_check(freed3, "rescue: civ_bridge_3 freed on the wooden bridge")
	_keep_hero_alive(mission_node)
	mission_node.control_interact()
	await _wait_frames(3)
	_eq(mission_node.civilian_mgr.rescued_count(), 2, "rescue: 2 civilians rescued so far")
	_check(mission_node.hud_subtitle().find("RESCUED 2/4") >= 0, "rescue: HUD counter shows RESCUED 2/4")
	# final approach: approach_1 spawns and is cleared at the ruined keep
	_tp(mission_node, 12300.0)
	var appr: bool = await _wait_until(func() -> bool: return bool(mission_node.wave_states[15].get("spawned", false)), 100)
	_eq(str(mission_node.wave_states[15].get("id", "")), "approach_1", "final approach: wave 16 is approach_1")
	_check(appr, "final approach: approach_1 spawns at the ruined keep")
	_eq(str(mission_node.get_debug_state().get("currentSection", "")), "fortress_approach", "final approach: section 10 active")
	await _wait_physics(40)
	_keep_hero_alive(mission_node)

	# --- Section 11: Bandit Captain introduction (cinematic) ---
	var alive_before_boss := _alive_enemies(mission_node).size()
	_check(alive_before_boss >= 3, "approach adds are alive just before the boss trigger (%d)" % alive_before_boss)
	_tp(mission_node, 13740.0)
	var cine_started: bool = await _wait_until(func() -> bool: return mission_node._cine_active, 40)
	_check(cine_started, "boss intro: cinematic starts at the fortress threshold")
	dbg = mission_node.get_debug_state()
	var boss0: Dictionary = dbg.get("boss", {})
	var bai0: Dictionary = boss0.get("ai", {}) if boss0.get("ai", {}) is Dictionary else {}
	_check(bool(boss0.get("present", false)), "boss intro: Rusk present")
	_eq(str(boss0.get("phase", "")), "intro", "boss intro: boss phase = intro")
	_check(bool(bai0.get("scripted", false)), "boss intro: boss is scripted (holds at the throne)")
	_check(bool(bai0.get("invulnerable", false)), "boss intro: boss is invulnerable during the intro")
	_eq(_alive_enemies(mission_node).size(), 1, "boss intro: approach adds are cleared when the boss appears")
	_eq(bool(dbg.get("arenaLocked", false)), true, "boss intro: arena is locked")
	_eq(bool(dbg.get("spawnsStopped", true)), true, "boss intro: normal spawns stop")
	_eq(str(dbg.get("musicCue", "")), "boss_rusk", "boss intro: boss music cue set (boss_rusk)")
	_check(_music_logged(dbg, "boss_rusk"), "boss intro: boss music cue logged: %s" % str(dbg.get("musicLog", [])))
	_check(_music_logged(dbg, "mission_1_explore") and _music_logged(dbg, "mission_1_combat"), "music hook history: exploration -> combat -> boss -> victory")
	var cine_n: Dictionary = mission_node.hud_cinematic_state()
	_check(bool(cine_n.get("active", false)), "boss intro: cinematic HUD active (letterbox)")
	var cam_dbg: Dictionary = mission_node.camera.debug_state()
	_check(bool(cam_dbg.get("focus", false)), "boss intro: camera focus override active on the fortress")
	_near(float(cam_dbg.get("focusX", 0.0)), 14260.0, 1.0, "boss intro: camera focuses on the fortress throne (x 14260)")
	_eq(bool(mission_node.hero_node.active), false, "boss intro: hero input locked during the cinematic")
	var x_c: float = mission_node.hero.position.x
	mission_node.control_move(0.02, 1.0, false, false)
	_near(mission_node.hero.position.x, x_c, 0.01, "boss intro: hero cannot move during the cinematic")
	_eq(bool((boss0.get("cinematic", {}) as Dictionary).get("active", false)), true, "boss intro: boss cinematic block active")
	_eq(str((boss0.get("cinematic", {}) as Dictionary).get("cinematicId", "")), "rusk_intro", "boss intro: cinematic id rusk_intro")
	_eq(bool(boss0.get("barVisible", true)), false, "boss intro: boss bar hidden at the start of the intro")
	_eq(bool(mission_node.hud_boss_state().get("visible", true)), false, "boss intro: HUD boss bar hidden at the start")
	var bview: Dictionary = mission_node.enemy_views.get(BOSS_ID, {})
	_check(not bview.is_empty() and bool(bview.get("loaded", false)), "boss intro: Rusk sprite view loaded (rusk_frames.tres)")
	if not bview.is_empty():
		var bnode = bview.get("node")
		_near(bnode.scale.x, 1.12, 0.001, "boss view: drawn at 1.12x actor scale")
		_eq(str(bview.get("anim", "")), "intro_emerge", "boss intro: emerge animation plays first")
		var frames: SpriteFrames = bnode.frames
		_check(frames != null, "boss view: SpriteFrames loaded")
		if frames != null:
			for an in ["idle", "walk", "attack_cleave", "attack_slam", "attack_charge", "attack_throw", "attack_rage", "attack_whirl", "attack_summon", "hurt", "stagger", "die", "intro_emerge", "intro_taunt"]:
				_check(frames.has_animation(an + "_right") and frames.has_animation(an + "_left"), "boss sprite animation %s (right + left) present" % an)
			_check(frames.get_frame_count("walk_right") >= 4 and frames.get_frame_count("idle_right") >= 2, "boss walk + idle animations have multiple frames")
	# after ~1.9 s: taunt animation + name display
	await _wait_physics(116)
	dbg = mission_node.get_debug_state()
	cine_n = mission_node.hud_cinematic_state()
	bview = mission_node.enemy_views.get(BOSS_ID, {})
	_eq(str(bview.get("anim", "")), "intro_taunt", "boss intro: intimidating taunt animation after emerging (t >= 1.7 s)")
	_check(float(cine_n.get("nameAlpha", 0.0)) > 0.5, "boss intro: boss name displayed (alpha %.2f)" % float(cine_n.get("nameAlpha", 0.0)))
	_eq(str(cine_n.get("name", "")), "RUSK, THE BANDIT CAPTAIN", "boss intro: name text RUSK, THE BANDIT CAPTAIN")
	_check(str(cine_n.get("title", "")).length() > 5, "boss intro: boss title text (%s)" % str(cine_n.get("title", "")))
	_near(float(mission_node.camera.get_screen_center_position().x), 14260.0, 6.0, "boss intro: camera is on the fortress (x %.0f)" % mission_node.camera.get_screen_center_position().x)
	_eq(bool((dbg.get("boss", {}) as Dictionary).get("barVisible", true)), false, "boss intro: boss bar still hidden before 3.6 s")
	# after ~3.9 s the boss bar appears with the boss name and phase marker
	await _wait_physics(116)
	dbg = mission_node.get_debug_state()
	var hb: Dictionary = mission_node.hud_boss_state()
	_check(bool(hb.get("visible", false)), "boss intro: boss bar appears at t >= 3.6 s")
	_eq(str(hb.get("name", "")), "RUSK, THE BANDIT CAPTAIN", "boss bar: boss name")
	_near(float(hb.get("hpRatio", 0.0)), 1.0, 0.001, "boss bar: full HP at intro")
	_check((hb.get("thresholds", []) as Array).size() >= 1, "boss bar: phase threshold marker")
	_check(mission_node._cine_active, "boss intro: still playing at 3.9 s")
	# intro ends at 5.4 s -> combat begins
	var fight: bool = await _wait_until(func() -> bool: return not mission_node._cine_active, 140)
	_check(fight, "boss intro: cinematic ends at 5.4 s")
	dbg = mission_node.get_debug_state()
	var boss1: Dictionary = dbg.get("boss", {})
	var bai1: Dictionary = boss1.get("ai", {}) if boss1.get("ai", {}) is Dictionary else {}
	_eq(str(boss1.get("phase", "")), "fight", "boss intro: boss phase = fight after the intro")
	_check(not bool(bai1.get("scripted", true)), "boss intro: boss is engaged after the intro")
	_check(not bool(bai1.get("invulnerable", true)), "boss intro: boss is vulnerable after the intro")
	_eq(bool(mission_node.hero_node.active), true, "boss intro: hero control returns")
	_check(not bool(mission_node.camera.debug_state().get("focus", true)), "boss intro: camera focus override cleared (arena camera)")
	var fin: Array = _events_of(dbg.get("bossEvents", []), "intro_finished")
	_eq(fin.size(), 1, "boss intro: intro_finished event")
	if fin.size() > 0:
		_near(float((fin[0] as Dictionary).get("duration", 0.0)), 5.4, 0.35, "boss intro: measured intro duration ~5.4 s")
	_check(_events_of(dbg.get("bossEvents", []), "intro_started").size() == 1, "boss intro: intro_started event")
	_check(float(boss1.get("fightStartedAt", -1.0)) > 0.0, "boss intro: fight start time recorded")
	_eq(str(boss1.get("phaseId", "")), "phase_1", "boss fight: starts in phase 1")
	_eq(str(dbg.get("currentSection", "")), "rusk_hall", "boss fight: section 12 active")

	# --- Section 12: boss battle. Let the boss act; hero stays alive. ---
	# Remove the approach stragglers from earlier (none: cleared at intro). Fight for up to 16 s.
	var casts_seen: Dictionary = {}
	var casts_last := int(mission_node.boss_state.get("casts", 0))
	var hero_damaged := false
	var prev_hp: float = mission_node.hero.stats.hp
	for i in 1000:
		await physics_frame
		var hp_now: float = mission_node.hero.stats.hp
		if hp_now < prev_hp - 0.5:
			hero_damaged = true
		_keep_hero_alive(mission_node)
		prev_hp = mission_node.hero.stats.hp
		if int(mission_node.boss_state.get("casts", 0)) > casts_last:
			casts_last = int(mission_node.boss_state.get("casts", 0))
			casts_seen[str(mission_node.boss_state.get("last_attack_id", ""))] = true
		if casts_seen.size() >= 2 and hero_damaged:
			break
	_check(casts_seen.size() >= 1, "boss fight: Rusk attacks the hero (%s)" % str(casts_seen.keys()))
	_check(hero_damaged, "boss fight: boss attacks damage the hero (cast + damage taken)")
	var legal := ["rusk_cleaver_smash", "rusk_ground_slam", "rusk_shoulder_charge", "rusk_blazing_flask", "rusk_reinforcements"]
	for id in casts_seen.keys():
		_check(legal.has(str(id)), "boss fight phase 1: cast %s is a phase-1 attack" % str(id))
	dbg = mission_node.get_debug_state()
	var boss2: Dictionary = dbg.get("boss", {})
	var hb2: Dictionary = mission_node.hud_boss_state()
	_check(bool(hb2.get("visible", false)) and float(hb2.get("hpRatio", 1.0)) <= 1.0, "boss bar: visible in the fight (hp ratio %.2f)" % float(hb2.get("hpRatio", 1.0)))
	_check(str(hb2.get("stateLabel", "")).find("ENRAGED") < 0, "boss bar: not enraged in phase 1 (label '%s')" % str(hb2.get("stateLabel", "")))

	# reinforcements spawned by the boss through the mission hook (cap + inside arena)
	var adds_before: int = int(boss2.get("addsSpawned", 0))
	var arena: Dictionary = mission_node.encounter.get("boss", {})
	mission_node.boss_state["summon_request"] = {}
	mission_node._boss_summon({"abilityId": "rusk_reinforcements", "summons": [{"enemyId": "bandit_swordsman", "count": 2}, {"enemyId": "bandit_archer", "count": 1}]})
	await _wait_frames(2)
	dbg = mission_node.get_debug_state()
	var boss3: Dictionary = dbg.get("boss", {})
	_eq(int(boss3.get("addsSpawned", 0)), adds_before + 3, "boss summons 3 reinforcements (2 swordsmen + 1 archer)")
	var alive_adds := 0
	var adds_in_arena := true
	for st in _alive_enemies(mission_node):
		if str(st.get("enemyId", "")) == "rusk":
			continue
		alive_adds += 1
		var ax: float = (st["c"] as Combatant).position.x
		if ax < float(arena.get("arenaX0", 0.0)) or ax > float(arena.get("arenaX1", 99999.0)):
			adds_in_arena = false
	_check(alive_adds >= 3, "boss summons: reinforcements are alive on the field (%d adds)" % alive_adds)
	_check(adds_in_arena, "boss summons: adds spawn inside the arena bounds")
	var add_logs: Array = dbg.get("enemySpawns", [])
	_check(add_logs.size() > 0 and str((add_logs[add_logs.size() - 1] as Dictionary).get("waveId", "")) == "boss_adds", "boss summons: logged with waveId boss_adds")
	_check(_events_of(dbg.get("bossEvents", []), "reinforcements").size() >= 1, "boss summons: reinforcements event logged")
	# the cap: 6 adds at most
	mission_node._boss_summon({"abilityId": "rusk_reinforcements", "summons": [{"enemyId": "bandit_swordsman", "count": 4}]})
	await _wait_frames(2)
	_check(int((mission_node.get_debug_state().get("boss", {}) as Dictionary).get("addsSpawned", 0)) <= 6, "boss summons: never more than 6 adds")
	# clear the adds to keep the rest of the test focused on the boss
	for st in _alive_enemies(mission_node):
		if str(st.get("enemyId", "")) != "rusk":
			var as_: Dictionary = st
			_kill_enemy(mission_node, as_)
	await _wait_physics(3)

	# --- Phase 2: enraged at <= 50% HP ---
	var boss_c: Combatant = mission_node.boss_state["c"]
	var hp_max := boss_c.stats.max_hp()
	boss_c.stats.hp = hp_max * 0.49
	_keep_hero_alive(mission_node)
	var enraged: bool = await _wait_until(func() -> bool: return str((mission_node.get_debug_state().get("boss", {}) as Dictionary).get("phase", "")) == "phase_2", 40)
	_check(enraged, "enrage: phase 2 triggers at <= 50% HP")
	dbg = mission_node.get_debug_state()
	var boss4: Dictionary = dbg.get("boss", {})
	_eq(int(boss4.get("phaseChanges", 0)), 1, "enrage: phase change counted once")
	_eq(_events_of(dbg.get("bossEvents", []), "phase_changed").size(), 1, "enrage: phase_changed event logged")
	var hb4: Dictionary = mission_node.hud_boss_state()
	_check(bool(hb4.get("enraged", false)), "enrage: boss bar shows the enraged state")
	_check(str(mission_node.hud.toast_text).find("ENRAGED") >= 0, "enrage: toast announces the enrage: %s" % str(mission_node.hud.toast_text))
	_near(float(mission_node.boss_state.get("gap_base", 0.0)), 0.55, 0.001, "enrage: attack gap drops to 0.55 s")
	_near(float(mission_node.boss_state.get("phase_move_bonus", 0.0)), 1.15, 0.001, "enrage: move speed +15%")
	_check(float(mission_node.boss_state.get("roar_left", 0.0)) > 0.0 or str(mission_node.boss_state.get("state", "")) == EnemyAIScript.STATE_CHARGE, "enrage: boss roar (0.9 s) starts the enraged phase")
	# once the boss is not mid-charge or staggered, the bar label shows ENRAGED and the roar anim plays
	var lbl_enraged: bool = await _wait_until(func() -> bool: return str(mission_node.hud_boss_state().get("stateLabel", "")).find("ENRAGED") >= 0, 240)
	_check(lbl_enraged, "enrage: boss bar label shows ENRAGED (%s)" % str(mission_node.hud_boss_state().get("stateLabel", "")))
	var rage_anim_ok: bool = str(mission_node.enemy_views.get(BOSS_ID, {}).get("anim", "")) == "attack_rage"
	var rage_seen: bool = await _wait_until(func() -> bool: return str(mission_node.enemy_views.get(BOSS_ID, {}).get("anim", "")) == "attack_rage", 420)
	_check(rage_anim_ok or rage_seen, "enrage: boss sprite plays the rage animation")
	# trial: phase-2 attacks become available during the enraged fight
	var casts_p2: Dictionary = {}
	casts_last = int(mission_node.boss_state.get("casts", 0))
	for i in 1300:
		await physics_frame
		_keep_hero_alive(mission_node)
		if int(mission_node.boss_state.get("casts", 0)) > casts_last:
			casts_last = int(mission_node.boss_state.get("casts", 0))
			casts_p2[str(mission_node.boss_state.get("last_attack_id", ""))] = true
		if casts_p2.has("rusk_berserker_rage") or casts_p2.has("rusk_whirlwind"):
			break
	_check(casts_p2.has("rusk_berserker_rage") or casts_p2.has("rusk_whirlwind"), "enrage: boss uses new phase-2 attack behaviour in the fight (%s)" % str(casts_p2.keys()))

	# --- Stagger: poise break on the live mission boss ---
	var stag_before := int(mission_node.boss_state.get("stagger_count", 0))
	_keep_hero_alive(mission_node)
	boss_c.stats.hp = maxf(boss_c.stats.hp, hp_max * 0.45)
	mission_node.boss_state["state"] = EnemyAIScript.STATE_PURSUE
	mission_node.boss_state["state_time"] = 0.0
	mission_node.boss_state["state_total"] = 0.0
	mission_node.boss_state["attack"] = {}
	mission_node.boss_state["anim"] = "idle"
	mission_node.boss_state["poise_damage"] = 0.0
	mission_node.boss_state["poise_immune_until"] = 0.0
	mission_node.boss_state["hurt_count"] = 0
	mission_node.boss_state["roar_left"] = 0.0
	for i in 6:
		EnemyAIScript.notify_event(mission_node.boss_state, {"type": "damage", "amount": 30.0, "target": boss_c})
		if str(mission_node.boss_state.get("state", "")) == EnemyAIScript.STATE_STAGGER:
			break
	await _wait_physics(3)
	dbg = mission_node.get_debug_state()
	_eq(int(mission_node.boss_state.get("stagger_count", 0)), stag_before + 1, "stagger: poise break staggers the live boss")
	_eq(str(mission_node.enemy_views.get(BOSS_ID, {}).get("anim", "")), "stagger", "stagger: boss sprite plays the stagger animation")
	_check(int(mission_node.boss_state.get("hurt_count", 0)) >= 1, "damage reaction: hits >= 26 trigger the hurt reaction on the live boss")
	var hb5: Dictionary = mission_node.hud_boss_state()
	_check(str(hb5.get("stateLabel", "")).find("STAGGER") >= 0, "stagger: boss bar shows the stagger label: %s" % str(hb5.get("stateLabel", "")))
	_check(float(hb5.get("poiseRatio", 0.0)) >= 0.0, "boss bar: poise meter value readable")
	await _wait_physics(20)
	_keep_hero_alive(mission_node)

	# --- Boss death: memorable death, spawns stop, victory sequence ---
	# Spawn one add first so the "remaining adds are cleared" rule is visible.
	mission_node._boss_summon({"abilityId": "rusk_reinforcements", "summons": [{"enemyId": "bandit_swordsman", "count": 1}]})
	await _wait_physics(2)
	var spawns_before: int = mission_node.enemy_spawn_log.size()
	_check(spawns_before > 0, "death: spawn log present before the kill")
	_keep_hero_alive(mission_node)
	mission_node.boss_state["scripted"] = false
	boss_c.invulnerable = false
	boss_c.take_damage(mission_node.hero.stats.snapshot(), {"id": "test_kill", "name": "Test Kill", "baseDamage": 99999.0, "damageScale": 1.0}, {"source_id": mission_node.hero.id, "allow_crit": false})
	await _wait_physics(3)
	dbg = mission_node.get_debug_state()
	var boss5: Dictionary = dbg.get("boss", {})
	_eq(str(boss5.get("phase", "")), "dead", "death: boss phase = dead")
	_eq(bool(boss5.get("dead", false)), true, "death: boss dead flag")
	_eq(bool(dbg.get("spawnsStopped", false)), true, "death: normal encounter spawning stopped")
	_eq(str(dbg.get("musicCue", "")), "mission_1_victory", "death: victory music cue from mission data (hook)")
	_eq(_events_of(dbg.get("bossEvents", []), "boss_defeated").size(), 1, "death: boss_defeated event logged")
	_eq(_alive_enemies(mission_node).size(), 0, "death: remaining adds are cleared")
	_eq(str(mission_node.enemy_views.get(BOSS_ID, {}).get("anim", "")), "die", "death: boss sprite plays the die animation")
	_eq(str(dbg.get("overlay", "")), "none", "death: victory sequence plays before the Mission Success screen")
	_near(float(boss5.get("deathLeft", 0.0)), 3.8, 0.2, "death: 3.8 s death sequence is running")
	var hb6: Dictionary = mission_node.hud_boss_state()
	_check(bool(hb6.get("visible", false)) and str(hb6.get("stateLabel", "")) == "DEFEATED", "death: boss bar shows DEFEATED during the death sequence")
	_eq(mission_node.enemy_spawn_log.size(), spawns_before, "death: no new enemies spawn during the death sequence")
	# try to keep hitting the corpse: no extra death events
	boss_c.take_damage(mission_node.hero.stats.snapshot(), {"id": "test_kill2", "name": "Test Kill", "baseDamage": 500.0, "damageScale": 1.0}, {"source_id": mission_node.hero.id, "allow_crit": false})
	await _wait_physics(2)
	_eq(_events_of(mission_node.get_debug_state().get("bossEvents", []), "boss_defeated").size(), 1, "death: death is not triggered twice")
	# death sequence length ~3.8 s -> win check. One win rule (same as online co-op):
	# the boss is dead AND all 4 civilians are rescued. Only 2/4 are rescued here.
	await _wait_physics(150)
	_keep_hero_alive(mission_node)
	dbg = mission_node.get_debug_state()
	_eq(mission_node.civilian_mgr.rescued_count(), 2, "win rule: 2/4 civilians rescued when the boss dies")
	_eq(str(dbg.get("overlay", "")), "none", "win rule: boss dead with 2/4 civilians does not end the mission")
	_eq(str(mission_node.hud_objective_state().get("goal", "")), "RESCUE THE REMAINING CIVILIANS", "win rule: objective asks for the missing civilians")
	_force_rescue(mission_node, "civ_camp_2")
	_force_rescue(mission_node, "civ_bridge_4")
	await _wait_physics(3)
	_eq(mission_node.civilian_mgr.rescued_count(), 4, "win rule: all 4 civilians rescued")
	var success: bool = await _wait_until(func() -> bool: return str(mission_node.get_debug_state().get("overlay", "")) == "success", 180)
	_check(success, "victory: Mission Success screen appears once the boss is dead and all 4 civilians are rescued")
	dbg = mission_node.get_debug_state()
	var ob: Dictionary = dbg.get("overlayButtons", {})
	_check(ob.has("next"), "success: Next Mission button shown")
	_check(ob.has("replay"), "success: Replay Mission button shown")
	_check(ob.has("menu"), "success: Return to Main Menu button shown")
	_check(not ob.has("soon_replay") and not ob.has("soon_menu"), "success: coming-soon buttons hidden")
	_eq(str((ob.get("next", {}) as Dictionary).get("text", "")), "NEXT MISSION", "success: Next Mission button label")
	_eq(str((ob.get("replay", {}) as Dictionary).get("text", "")), "REPLAY MISSION", "success: Replay button label")
	_eq(str((dbg.get("mission", {}) as Dictionary).get("name", "")), "Bandit Territory", "success: Mission 1 name ready for the screen")
	_eq(str(((mission_node.mission.get("completion", {}) as Dictionary)).get("title", "")).to_upper(), "MISSION SUCCESS", "success: completion title MISSION SUCCESS (drawn with to_upper)")
	_check(str(((mission_node.mission.get("completion", {}) as Dictionary)).get("bossDefeated", "")).find("Rusk") >= 0, "success: boss defeated line from mission data")
	var stats_v: Dictionary = dbg.get("stats", {})
	_eq(bool(stats_v.get("bossDefeated", false)), true, "success: stats bossDefeated true")
	_check(int(stats_v.get("banditsDefeated", 0)) >= 20, "success: stats banditsDefeated (%d)" % int(stats_v.get("banditsDefeated", 0)))
	_check(float(stats_v.get("durationSeconds", 0.0)) > 0.0, "success: stats durationSeconds recorded (%.1f s)" % float(stats_v.get("durationSeconds", 0.0)))
	_check(int(stats_v.get("completionCount", 0)) >= 1, "success: completion count stored in stats")
	_check(mission_node.progression.is_completed("mission_1_bandit_territory"), "success: progression manager recorded the completion")
	_eq(mission_node.progression.completion_count("mission_1_bandit_territory"), 1, "success: completion record stored once")
	_check(_events_of(dbg.get("progressionEvents", []), "mission_success").size() == 1, "success: mission_success progression event")
	_check(str(boss5.get("clueTitle", "")).length() > 3 and str(boss5.get("clueLine", "")).length() > 10, "success: boss clue (title + line) from data")
	_check(str(boss5.get("clueLine", "")).find("Blackthorn") >= 0, "success: clue points to the next chapter (%s)" % str(boss5.get("clueLine", "")))
	_eq(bool(mission_node.hud_boss_state().get("visible", true)), false, "success: boss bar hidden behind the overlay")
	_eq(bool(mission_node.hero_node.active), false, "success: hero input disabled on the success screen")
	var x_ov: float = mission_node.hero.position.x
	mission_node.control_move(0.02, 1.0, false, false)
	_near(mission_node.hero.position.x, x_ov, 0.01, "success: hero cannot move on the success screen")
	_eq(_alive_enemies(mission_node).size(), 0, "success: no enemies alive")
	_eq(mission_node.enemy_spawn_log.size(), spawns_before, "success: no new spawns after the boss dies")

	# --- Next Mission -> MORE MISSIONS COMING SOON (no fake missions) ---
	mission_node._on_next_mission_pressed()
	await _wait_frames(3)
	dbg = mission_node.get_debug_state()
	_eq(str(dbg.get("overlay", "")), "coming_soon", "next: no next mission configured -> MORE MISSIONS COMING SOON state")
	ob = dbg.get("overlayButtons", {})
	_check(ob.has("soon_replay"), "coming soon: Replay Mission button shown")
	_check(ob.has("soon_menu"), "coming soon: Return to Main Menu button shown")
	_check(not ob.has("next") and not ob.has("replay") and not ob.has("menu"), "coming soon: success buttons hidden (no Next Mission button)")
	_eq(str((ob.get("soon_replay", {}) as Dictionary).get("text", "")), "REPLAY MISSION", "coming soon: Replay Mission label")
	_eq(str((ob.get("soon_menu", {}) as Dictionary).get("text", "")), "RETURN TO MAIN MENU", "coming soon: Return to Main Menu label")
	var pe: Array = _events_of(dbg.get("progressionEvents", []), "next_pressed")
	_eq(pe.size(), 1, "coming soon: next_pressed logged once")
	_check(str((pe[0] as Dictionary).get("nextMissionId", "x")) == "", "coming soon: next mission id is empty")
	_eq(_events_of(dbg.get("progressionEvents", []), "coming_soon").size(), 1, "coming soon: coming_soon event logged")
	_eq(str((dbg.get("progression", {}) as Dictionary).get("comingSoonTitle", "")), "MORE MISSIONS COMING SOON", "coming soon: title text MORE MISSIONS COMING SOON")
	_eq(str((dbg.get("progression", {}) as Dictionary).get("nextMissionId", "x")), "", "coming soon: progression manager has no next mission for Mission 1")
	_eq(mission_node.progression.load_count, 0, "coming soon: no mission load is requested")
	_eq(mission_node.enemy_spawn_log.size(), spawns_before, "coming soon: still no new spawns")
	# pressing next again while coming soon does nothing
	mission_node._on_next_mission_pressed()
	await _wait_frames(2)
	_eq(str(mission_node.get_debug_state().get("overlay", "")), "coming_soon", "coming soon: pressing Next again keeps the coming-soon screen")
	_eq(_events_of(mission_node.get_debug_state().get("progressionEvents", []), "coming_soon").size(), 1, "coming soon: no duplicate coming_soon event")

	# --- Replay Mission: full reset ---
	mission_node._on_replay_pressed()
	await _wait_frames(4)
	dbg = mission_node.get_debug_state()
	_eq(str(dbg.get("overlay", "")), "none", "replay: overlay closed")
	_eq(bool((dbg.get("boss", {}) as Dictionary).get("present", true)), false, "replay: boss removed")
	_eq((dbg.get("enemies", []) as Array).size(), 0, "replay: enemies cleared")
	_eq(bool(dbg.get("spawnsStopped", true)), false, "replay: spawning enabled again")
	_eq(bool(dbg.get("arenaLocked", true)), false, "replay: arena unlocked")
	var all_closed := true
	for c in dbg.get("containers", []):
		if bool((c as Dictionary).get("opened", false)) or float((c as Dictionary).get("opening", 0.0)) > 0.0:
			all_closed = false
	_check(all_closed, "replay: all 14 containers closed again")
	_eq(mission_node.pickups.size(), 0, "replay: pickups cleared")
	_eq(int((dbg.get("stats", {}) as Dictionary).get("bossDefeated", 0)), 0, "replay: stats reset")
	_eq(str(_civ_dbg(dbg, "civ_forest_1").get("state", "")), "tied", "replay: civ_forest_1 tied again")
	_eq(str(dbg.get("currentSection", "")), "mission_intro", "replay: back to section 01")
	_near(mission_node.hero.position.x, spawn_x, 0.5, "replay: hero back at the start")
	_eq(bool((dbg.get("story", {}) as Dictionary).get("active", false)), false, "replay: story card waits for BEGIN")
	_eq(mission_node.enemy_spawn_log.size(), 0, "replay: spawn log reset")
	_eq(str(dbg.get("musicCue", "")), "", "replay: music hook reset")
	_eq(bool(mission_node.hero_node.active), true, "replay: hero controllable again")

	# --- Second run: quick path to verify skip + navigate when a future mission IS configured ---
	var nav: Array = []
	mission_node.navigate.connect(func(screen_name: String, payload: Dictionary) -> void:
		nav.append({"screen": screen_name, "payload": payload})
	)
	mission_node._begin_mission()
	await _wait_frames(2)
	mission_node._dismiss_story()
	await _wait_frames(2)
	mission_node.hero.stats.base_max_hp = 5000.0
	mission_node.hero.stats.hp = 5000.0
	for cid in ["civ_forest_1", "civ_camp_2", "civ_bridge_3", "civ_bridge_4"]:
		_force_rescue(mission_node, cid)
	_eq(mission_node.civilian_mgr.rescued_count(), 4, "second run: all 4 civilians rescued for the win rule")
	_tp(mission_node, 13740.0)
	var cine2: bool = await _wait_until(func() -> bool: return mission_node._cine_active, 40)
	_check(cine2, "skip: cinematic restarts on the second run")
	await _wait_physics(12) # < 0.4 s: skip ignored
	mission_node._skip_cinematic()
	_check(mission_node._cine_active, "skip: input before 0.4 s does not skip the intro")
	await _wait_physics(24) # > 0.4 s
	mission_node._skip_cinematic()
	await _wait_physics(3)
	dbg = mission_node.get_debug_state()
	_check(not mission_node._cine_active, "skip: intro can be skipped after 0.4 s")
	_eq(str((dbg.get("boss", {}) as Dictionary).get("phase", "")), "fight", "skip: boss fight begins right after the skip")
	_eq(_events_of(dbg.get("bossEvents", []), "intro_skipped").size(), 1, "skip: intro_skipped event logged")
	_eq(bool(mission_node.hero_node.active), true, "skip: hero control returned after the skip")
	var boss_c2: Combatant = mission_node.boss_state["c"]
	_keep_hero_alive(mission_node)
	boss_c2.invulnerable = false
	boss_c2.take_damage(mission_node.hero.stats.snapshot(), {"id": "test_kill", "name": "Test Kill", "baseDamage": 99999.0, "damageScale": 1.0}, {"source_id": mission_node.hero.id, "allow_crit": false})
	var success2: bool = await _wait_until(func() -> bool: return str(mission_node.get_debug_state().get("overlay", "")) == "success", 280)
	_check(success2, "second run: Mission Success screen appears again")
	_eq(mission_node.progression.completion_count("mission_1_bandit_territory"), 2, "second run: completion count increments to 2")
	# configure a future mission in memory: Next Mission must navigate to it (no coming soon)
	mission_node.progression.missions["mission_2_test"] = {"id": "mission_2_test", "name": "Test Mission 2", "encounterId": "m1_bandit_territory"}
	(mission_node.progression.missions["mission_1_bandit_territory"] as Dictionary)["nextMissionId"] = "mission_2_test"
	mission_node._on_next_mission_pressed()
	await _wait_frames(3)
	_eq(str(mission_node.get_debug_state().get("overlay", "")), "success", "future mission: overlay stays until the navigate signal fires")
	_eq(nav.size(), 1, "future mission: navigate emitted once")
	if nav.size() == 1:
		_eq(str((nav[0] as Dictionary).get("screen", "")), "mission", "future mission: navigate target screen 'mission'")
		var payload: Dictionary = (nav[0] as Dictionary).get("payload", {})
		_eq(str(payload.get("missionId", "")), "mission_2_test", "future mission: payload carries the next mission id from data")
		_eq(str(payload.get("heroId", "")), "archer", "future mission: payload keeps the hero")
		_check(payload.has("players"), "future mission: payload keeps the party")
	pe = _events_of(mission_node.get_debug_state().get("progressionEvents", []), "next_pressed")
	_eq(pe.size(), 1, "future mission: next_pressed logged once")
	_eq(str((pe[0] as Dictionary).get("nextMissionId", "") if pe.size() > 0 else ""), "mission_2_test", "future mission: next_pressed carries the next mission id")
	var nav_before := nav.size()
	mission_node._on_next_mission_pressed()
	await _wait_frames(2)
	_eq(nav.size(), nav_before, "future mission: duplicate Next presses are ignored (no duplicate load)")
	# Return to Main Menu from the success overlay
	mission_node._on_overlay_menu_pressed()
	await _wait_frames(2)
	_eq(nav.size(), nav_before + 1, "menu: navigate emitted")
	if nav.size() > 0:
		_eq(str((nav[nav.size() - 1] as Dictionary).get("screen", "")), "main_menu", "menu: navigate target main_menu")

	keep_alive_node = null
	mission_node.queue_free()
	await _wait_frames(3)
	MissionProgression.reset_completions()
	if had_profile:
		var tmp_abs := ProjectSettings.globalize_path("user://test_phase6_profile.json")
		if FileAccess.file_exists("user://test_phase6_profile.json"):
			DirAccess.remove_absolute(tmp_abs)
		prof.call("set_storage_path", "user://profile.json")
