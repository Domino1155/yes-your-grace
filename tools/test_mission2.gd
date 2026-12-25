extends SceneTree
##
## Mission 2 headless test: Blackthorn Fortress.
##   A. Data + progression (missions.json, enemies.json, encounters.json, nextMissionId chain)
##   B. New enemies (merc_halberdier, merc_crossbowman) and Kael Vorn boss AI lab
##      (5 attacks, Iron Defence self buff, Commanding Shout summons, phase 2 at 50% HP)
##   C. Full Mission 2 scene: data-driven text, 16 mercenary waves + boss, arrow-volley
##      hazards (warning -> volley -> hit / dodge / knockback / reset), prisoner rescue,
##      Kael arrival video cutscene (headless: closes at once), phase 2, reinforcements,
##      death + defeat video cutscene, win rule, MISSION SUCCESS, Next Mission ->
##      MORE MISSIONS COMING SOON, replay reset
##   D. Mission 1 -> Next Mission -> Mission 2 (cutscene payload, cutsceneDone, hero control)
##
## Mission 2 has its own pre-mission intro video (mission_2_intro), a Kael arrival
## video (mission_2_boss_kael) and a Kael defeat video (mission_2_boss_defeat).
## The full scene test uses cutsceneDone: true for Mission 2 (starts right away);
## the boss videos close at once in headless runs ("unavailable"), like Mission 1.
##

const EngineScript = preload("res://src/combat/combat_engine.gd")
const RulesScript = preload("res://src/combat/combat_rules.gd")
const CombatantScript = preload("res://src/combat/combatant.gd")
const EnemyAIScript = preload("res://src/combat/enemy_ai.gd")

const GROUND := 320.0
const DT := 0.02
const M1_ID := "mission_1_bandit_territory"
const M2_ID := "mission_2_blackthorn_fortress"
const M3_ID := "mission_3_forgotten_graveyard"
const M2_ENCOUNTER := "m2_blackthorn_fortress"
const M2_SLICE := "m2_blackthorn_slice"
const KAEL_ID := "boss_kael_vorn"
const KAEL_SLOTS := {
	"kael_executioners_strike": 0, "kael_shield_breaker": 1, "kael_whirlwind": 2,
	"kael_commanding_shout": 3, "kael_iron_defence": 4,
}
const M2_SECTION_IDS := [
	"fortress_road", "outer_gate", "arrow_run", "training_yard", "prison_steps", "undercroft",
	"siege_yard", "prison_block", "murder_holes", "inner_bailey", "war_council", "kael_courtyard",
]
const HAZARD_ID := "arrow_run_volley"

var passed := 0
var failed := 0
var failures: Array = []
var section_name := ""
var balance: Dictionary = {}
var heroes_data: Dictionary = {}
var enemies_data: Dictionary = {}
var buffs_data: Dictionary = {}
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
	missions_data = _read_json("res://data/missions.json")
	encounters_data = _read_json("res://data/encounters.json")
	loot_data = _read_json("res://data/loot.json")
	rules = RulesScript.from_balance(balance)
	_run()


func _run() -> void:
	await _section_data()
	await _section_boss_ai()
	await _section_mission_scene()
	await _section_next_mission_flow()
	print("")
	print("MISSION 2 TEST: %d passed, %d failed" % [passed, failed])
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


func _mission_def(mission_id: String) -> Dictionary:
	for entry in missions_data.get("missions", []):
		if entry is Dictionary and str(entry.get("id", "")) == mission_id:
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


func _events_of_id(ev_list: Array, ev_type: String, hazard_id: String) -> Array:
	var out: Array = []
	for ev in ev_list:
		if ev is Dictionary and str((ev as Dictionary).get("type", "")) == ev_type and str((ev as Dictionary).get("hazardId", "")) == hazard_id:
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


func _hazard_dbg(dbg: Dictionary, hid: String) -> Dictionary:
	for hz in dbg.get("hazards", []):
		if str((hz as Dictionary).get("id", "")) == hid:
			return hz
	return {}


func _container_dbg(dbg: Dictionary, cid: String) -> Dictionary:
	for c in dbg.get("containers", []):
		if str((c as Dictionary).get("id", "")) == cid:
			return c
	return {}


func _tp(m: Node, x: float) -> void:
	m.hero.position = Vector2(x, GROUND)
	m.hero.ground_y = GROUND
	m.hero.on_ground = true
	m.hero.jump_velocity = 0.0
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


## Test shortcut: marks a civilian as rescued without walking the hero there.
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


# ---------------------------------------------------------------------------
# A. Data + progression
# ---------------------------------------------------------------------------

func _section_data() -> void:
	section_name = "data"
	var missions: Array = missions_data.get("missions", [])
	_eq(missions.size(), 4, "missions.json: 4 configured missions (Mission 1..4)")
	var m1: Dictionary = _mission_def(M1_ID)
	var m2: Dictionary = _mission_def(M2_ID)
	_eq(str(m1.get("nextMissionId", "")), M2_ID, "Mission 1 nextMissionId -> Mission 2")
	_eq(str(m2.get("nextMissionId", "")), M3_ID, "Mission 2 nextMissionId -> Mission 3")
	_eq(str(_mission_def(M3_ID).get("nextMissionId", "")), "mission_4_temple_of_mirrors", "Mission 3 nextMissionId -> Mission 4")
	_check(_mission_def("mission_4_temple_of_mirrors").get("nextMissionId") == null, "Mission 4 is the last mission (nextMissionId null)")
	_eq(int(m2.get("order", 0)), 2, "Mission 2 order 2")
	_eq(str(m2.get("chapter", "")), "Mission 2", "Mission 2 chapter")
	_eq(str(m2.get("name", "")), "Blackthorn Fortress", "Mission 2 name")
	_eq(str(m2.get("environmentTheme", "")), "blackthorn_fortress", "Mission 2 theme blackthorn_fortress")
	var m2cut: Dictionary = m2.get("cutscene", {}) if m2.get("cutscene", {}) is Dictionary else {}
	_eq(str(m2cut.get("id", "")), "mission_2_intro", "Mission 2 cutscene id mission_2_intro")
	_eq(str(m2cut.get("video", "")), "res://assets/video/mission_2_intro.ogv", "Mission 2 cutscene video path")
	_eq(bool(m2cut.get("skippable", false)), true, "Mission 2 intro cutscene is skippable")
	_near(float(m2cut.get("durationSeconds", 0.0)), 53.0, 0.01, "Mission 2 intro cutscene duration 53 s")
	_eq(str(m2.get("encounterId", "")), M2_SLICE, "Mission 2 online encounter: compact co-op slice")
	_eq(str(m2.get("enemyPlural", "")), "MERCENARIES", "Mission 2 enemy plural")
	_check(str(m2.get("advanceGoal", "")).length() > 5, "Mission 2 advance goal text")
	_check(str(m2.get("clearGoal", "")).length() > 5, "Mission 2 clear goal text")
	var music: Dictionary = m2.get("music", {})
	_eq(str(music.get("exploration", "")), "mission_2_explore", "Mission 2 exploration cue")
	_eq(str(music.get("combat", "")), "mission_2_combat", "Mission 2 combat cue")
	_eq(str(music.get("boss", "")), "boss_kael", "Mission 2 boss cue")
	_eq(str(music.get("victory", "")), "mission_2_victory", "Mission 2 victory cue")
	_eq(str(music.get("ambience", "")), "hall", "Mission 2 ambience hall")
	var story: Dictionary = m2.get("storyCard", {}) if m2.get("storyCard", {}) is Dictionary else {}
	_eq(str(story.get("headline", "")), "INTO BLACKTHORN FORTRESS", "Mission 2 story card headline")
	_eq((story.get("roadAhead", []) as Array).size(), 4, "Mission 2 story card: 4 road-ahead lines")
	_check(str(story.get("footer", "")).find("12 SECTIONS") >= 0, "Mission 2 story card footer names 12 sections")
	var brief: Dictionary = m2.get("briefingCard", {}) if m2.get("briefingCard", {}) is Dictionary else {}
	_eq((brief.get("summary", []) as Array).size(), 3, "Mission 2 briefing card: 3 lines")
	_check(str(brief.get("enterLine", "")).find("BLACKTHORN FORTRESS") >= 0, "Mission 2 briefing enter line")
	var comp: Dictionary = m2.get("completion", {}) if m2.get("completion", {}) is Dictionary else {}
	_eq(str(comp.get("title", "")), "Mission Success", "Mission 2 completion title")
	_eq(str(comp.get("bossDefeated", "")), "General Kael Vorn, the Iron Warlord", "Mission 2 completion boss line")
	_check(str(comp.get("summary", "")).find("Vespera") >= 0, "Mission 2 completion summary hooks Vespera (Mission 3)")
	var sections: Array = m2.get("sections", [])
	_eq(sections.size(), 12, "Mission 2: 12 sections")
	var sids: Array = []
	var target_seconds := 0.0
	for sec in sections:
		sids.append(str((sec as Dictionary).get("id", "")))
		target_seconds += float((sec as Dictionary).get("targetSeconds", 0.0))
	_eq(sids, M2_SECTION_IDS, "Mission 2 section id order")
	var est: Dictionary = m2.get("estimatedMinutes", {})
	_check(target_seconds / 60.0 >= float(est.get("min", 0)) and target_seconds / 60.0 <= float(est.get("max", 99)), "Mission 2 section targets fit the estimated minutes (%0.1f min)" % (target_seconds / 60.0))
	_eq((m2.get("civilians", []) as Array).size(), 4, "Mission 2: 4 prisoners (civilians)")
	var mboss: Dictionary = m2.get("boss", {})
	_eq(str(mboss.get("enemyId", "")), "kael_vorn", "Mission 2 boss enemy kael_vorn")
	_eq(str(mboss.get("introCinematicId", "")), "kael_intro", "Mission 2 boss intro cinematic id")
	_check(bool(mboss.get("stopEnemySpawnsOnDeath", false)) and bool(mboss.get("arenaCameraLock", false)), "Mission 2 boss: arena lock + stop spawns")
	# Mission 1 data used by the shared code paths is unchanged.
	_eq(str(m1.get("enemyPlural", "")), "BANDITS", "Mission 1 keeps BANDITS plural")
	_eq(str(m1.get("advanceGoal", "")), "ADVANCE ALONG THE BANDIT ROAD", "Mission 1 advance goal unchanged")
	_eq(str(((m1.get("music", {}) as Dictionary)).get("ambience", "")), "forest", "Mission 1 keeps forest ambience")

	# --- Encounter m2_blackthorn_fortress ---
	var enc: Dictionary = _encounter(M2_ENCOUNTER)
	_check(not enc.is_empty(), "encounters.json: m2_blackthorn_fortress exists")
	_eq(str(enc.get("missionId", "")), M2_ID, "m2 encounter missionId")
	_eq(str(enc.get("layout", "")), "full", "m2 encounter is a full layout")
	_check(bool(enc.get("default", false)), "m2 full encounter is the mission default")
	_eq(str(_encounter(M2_SLICE).get("missionId", "")), M2_ID, "m2_blackthorn_slice belongs to Mission 2")
	_check(not bool(_encounter(M2_SLICE).get("default", false)), "m2 slice is not the default encounter")
	_near(float(enc.get("width", 0.0)), 13600.0, 0.01, "m2 width 13600")
	_near(float(enc.get("enemyHpScale", 0.0)), 1.5, 0.001, "m2 enemy HP scale 1.5")
	var enc_sections: Array = enc.get("sections", [])
	_eq(enc_sections.size(), 12, "m2: 12 encounter sections")
	var esids: Array = []
	for sec in enc_sections:
		esids.append(str((sec as Dictionary).get("id", "")))
	_eq(esids, M2_SECTION_IDS, "m2 encounter section ids follow missions.json")
	var waves: Array = enc.get("waves", [])
	_eq(waves.size(), 17, "m2: 17 waves (16 mercenary waves + boss)")
	var spawn_totals: Dictionary = {}
	var total_spawns := 0
	var boss_waves := 0
	var wave_ids: Array = []
	for w in waves:
		wave_ids.append(str((w as Dictionary).get("id", "")))
		if str((w as Dictionary).get("trigger", "")) == "boss_intro":
			boss_waves += 1
			_eq(str((((w as Dictionary).get("spawns", []) as Array)[0] as Dictionary).get("enemyId", "")), "kael_vorn", "boss_intro wave spawns kael_vorn")
			continue
		for sp in (w as Dictionary).get("spawns", []):
			var eid := str((sp as Dictionary).get("enemyId", ""))
			spawn_totals[eid] = int(spawn_totals.get(eid, 0)) + 1
			total_spawns += 1
	_eq(boss_waves, 1, "m2: exactly one boss_intro wave")
	_eq(total_spawns, 62, "m2: 62 regular mercenary spawns")
	_check(int(spawn_totals.get("merc_halberdier", 0)) >= 20, "m2: halberdiers are the backbone (%d)" % int(spawn_totals.get("merc_halberdier", 0)))
	_check(int(spawn_totals.get("merc_crossbowman", 0)) >= 10, "m2: crossbowmen support the waves (%d)" % int(spawn_totals.get("merc_crossbowman", 0)))
	_eq(int(spawn_totals.get("merc_halberdier", 0)) + int(spawn_totals.get("merc_crossbowman", 0)), 62, "m2: regular waves use only the two new mercenary types")
	_eq(wave_ids[16], "boss_spawn", "m2: wave 17 is boss_spawn")
	var eboss: Dictionary = enc.get("boss", {})
	_eq(str(eboss.get("enemyId", "")), "kael_vorn", "m2 encounter boss enemyId")
	_near(float(eboss.get("triggerX", 0.0)), 12560.0, 0.01, "m2 boss trigger x 12560")
	_near(float(eboss.get("arenaX0", 0.0)), 12500.0, 0.01, "m2 boss arena starts at 12500")
	_near(float(eboss.get("arenaX1", 0.0)), 13600.0, 0.01, "m2 boss arena ends at 13600")
	_eq(str(eboss.get("introCinematicId", "")), "kael_intro", "m2 encounter boss intro cinematic id (fallback data)")
	var bcut: Dictionary = eboss.get("cutscene", {}) if eboss.get("cutscene", {}) is Dictionary else {}
	_eq(str(bcut.get("id", "")), "mission_2_boss_kael", "m2 boss arrival cutscene id mission_2_boss_kael")
	_eq(str(bcut.get("video", "")), "res://assets/video/mission_2_boss_kael.ogv", "m2 boss arrival cutscene video path")
	_eq(bool(bcut.get("skippable", false)), true, "m2 boss arrival cutscene is skippable")
	_near(float(bcut.get("durationSeconds", 0.0)), 31.0, 0.01, "m2 boss arrival cutscene duration 31 s")
	_near(float(bcut.get("holdSeconds", 0.0)), 45.0, 0.01, "m2 boss arrival cutscene online hold 45 s")
	_check(float(bcut.get("holdSeconds", 0.0)) >= float(bcut.get("durationSeconds", 0.0)), "m2 boss arrival hold outlasts the video")
	var dcut: Dictionary = eboss.get("defeatCutscene", {}) if eboss.get("defeatCutscene", {}) is Dictionary else {}
	_eq(str(dcut.get("id", "")), "mission_2_boss_defeat", "m2 boss defeat cutscene id mission_2_boss_defeat")
	_eq(str(dcut.get("video", "")), "res://assets/video/mission_2_boss_defeat.ogv", "m2 boss defeat cutscene video path")
	_eq(bool(dcut.get("skippable", false)), true, "m2 boss defeat cutscene is skippable")
	_near(float(dcut.get("durationSeconds", 0.0)), 35.0, 0.01, "m2 boss defeat cutscene duration 35 s")
	for vid in ["res://assets/video/mission_2_intro.ogv", "res://assets/video/mission_2_boss_kael.ogv", "res://assets/video/mission_2_boss_defeat.ogv"]:
		_check(FileAccess.file_exists(vid), "video file exists: %s" % vid)
		if FileAccess.file_exists(vid):
			var vf := FileAccess.open(vid, FileAccess.READ)
			var vmagic := vf.get_buffer(4).get_string_from_ascii() if vf != null else ""
			var vlen := vf.get_length() if vf != null else 0
			_eq(vmagic, "OggS", "video is an Ogg Theora file: %s" % vid)
			_check(vlen > 500 * 1024, "video is not a stub: %s (%d bytes)" % [vid, vlen])
	var solids: Array = (enc.get("terrain", {}) as Dictionary).get("solids", [])
	_eq(solids.size(), 17, "m2: 17 terrain solids")
	var solid_kinds: Dictionary = {}
	for s in solids:
		solid_kinds[str((s as Dictionary).get("kind", ""))] = true
	for want in ["barricade", "cart", "rock", "post", "deck"]:
		_check(solid_kinds.has(want), "m2 solids include kind %s" % want)
	var loot_list: Array = enc.get("loot", [])
	_eq(loot_list.size(), 10, "m2: 10 loot containers")
	var container_ids: Dictionary = {}
	for c in loot_data.get("containers", []):
		container_ids[str((c as Dictionary).get("id", ""))] = true
	for l in loot_list:
		_check(container_ids.has(str((l as Dictionary).get("containerId", ""))), "m2 loot %s has a container definition" % str((l as Dictionary).get("id", "")))
	_eq((enc.get("civilians", []) as Array).size(), 4, "m2: 4 prisoners in the encounter")
	# --- New mechanic: tower arrow volleys (hazards) ---
	var hazards: Array = enc.get("hazards", [])
	_eq(hazards.size(), 3, "m2: 3 arrow-volley hazard lanes")
	var hz_ids: Array = []
	for hz in hazards:
		var h: Dictionary = hz
		hz_ids.append(str(h.get("id", "")))
		_eq(str(h.get("kind", "")), "arrow_volley", "hazard %s kind arrow_volley" % str(h.get("id", "")))
		_check(float(h.get("x1", 0.0)) > float(h.get("x0", 0.0)), "hazard %s spans a lane" % str(h.get("id", "")))
		var period := float(h.get("periodSeconds", 0.0))
		var warn := float(h.get("warningSeconds", 0.0))
		var active := float(h.get("activeSeconds", 0.0))
		var safe := period - warn - active
		_check(period > 2.0 and warn > 0.3 and active > 0.1 and safe > 1.5, "hazard %s cycle: %.1f s period, %.1f s warning, %.1f s volley, %.2f s safe" % [str(h.get("id", "")), period, warn, active, safe])
		# Every hero must be able to cross the lane inside the safe window (slowest hero 205 px/s).
		var cross_time := (float(h.get("x1", 0.0)) - float(h.get("x0", 0.0))) / 205.0
		_check(safe >= cross_time + 0.4, "hazard %s safe window %.2f s fits the slowest hero crossing (%.2f s + 0.4 s margin)" % [str(h.get("id", "")), safe, cross_time])
		_check(float(h.get("damage", 0.0)) > 0.0 and float(h.get("knockback", 0.0)) > 0.0, "hazard %s deals damage and knockback" % str(h.get("id", "")))
	_eq(hz_ids, ["arrow_run_volley", "siege_yard_volley", "murder_holes_volley"], "hazard lane ids")
	_eq(str((hazards[0] as Dictionary).get("sectionId", "")), "arrow_run", "arrow_run_volley sits in the arrow_run section")
	var run_lane: Array = [float((hazards[0] as Dictionary).get("x0", 0.0)), float((hazards[0] as Dictionary).get("x1", 0.0))]
	_eq(run_lane, [2560.0, 3120.0], "arrow_run_volley lane 2560..3120")

	# --- New enemies ---
	for eid in ["merc_halberdier", "merc_crossbowman", "kael_vorn"]:
		var edef: Dictionary = _enemy_def(eid)
		_check(not edef.is_empty(), "enemies.json: %s exists" % eid)
		_eq(str(edef.get("factionId", "")), "mercenaries", "%s faction mercenaries" % eid)
	var hal: Dictionary = _enemy_def("merc_halberdier")
	_eq(str(hal.get("tier", "")), "regular", "halberdier is a regular enemy")
	_eq(str((hal.get("ai", {}) as Dictionary).get("profile", "")), "heavy_melee", "halberdier profile heavy_melee")
	_eq((hal.get("attacks", []) as Array).size(), 2, "halberdier has 2 attacks")
	var hal_kinds: Dictionary = {}
	for a in hal.get("attacks", []):
		hal_kinds[str((a as Dictionary).get("kind", ""))] = a
	_check(hal_kinds.has("melee_arc") and hal_kinds.has("aoe_self"), "halberdier: melee_arc thrust + aoe_self sweep")
	_eq(str((hal_kinds.get("melee_arc", {}) as Dictionary).get("animation", "")), "attack_slash", "halberd thrust uses attack_slash (present in its sprite set)")
	_eq(str((hal_kinds.get("aoe_self", {}) as Dictionary).get("animation", "")), "attack_slash", "halberd sweep uses attack_slash (present in its sprite set)")
	var xb: Dictionary = _enemy_def("merc_crossbowman")
	_eq(str(xb.get("tier", "")), "regular", "crossbowman is a regular enemy")
	_eq(str((xb.get("ai", {}) as Dictionary).get("profile", "")), "ranged_kiter", "crossbowman profile ranged_kiter")
	var xb_att: Dictionary = (xb.get("attacks", []) as Array)[0]
	_eq(str(xb_att.get("kind", "")), "projectile", "crossbowman attacks with a projectile")
	_eq(str(xb_att.get("animation", "")), "attack_bow", "crossbow bolt uses attack_bow (present in its sprite set)")
	_near(float(xb_att.get("range", 0.0)), 360.0, 0.01, "crossbow range 360")
	var kael: Dictionary = _enemy_def("kael_vorn")
	_eq(str(kael.get("tier", "")), "boss", "kael_vorn is the boss")
	_eq(str((kael.get("ai", {}) as Dictionary).get("profile", "")), "boss", "kael_vorn uses the boss AI profile")
	_eq(str(kael.get("name", "")), "General Kael Vorn, the Iron Warlord", "kael_vorn display name")
	_eq((kael.get("attacks", []) as Array).size(), 5, "kael_vorn has 5 attacks")
	var kinds: Dictionary = {}
	for a in kael.get("attacks", []):
		kinds[str((a as Dictionary).get("id", ""))] = a
	for want in ["kael_executioners_strike", "kael_shield_breaker", "kael_whirlwind", "kael_commanding_shout", "kael_iron_defence"]:
		_check(kinds.has(want), "kael_vorn attack %s" % want)
	_eq(str((kinds["kael_executioners_strike"] as Dictionary).get("kind", "")), "melee_arc", "Executioner's Strike is a melee cone")
	_check(str((kinds["kael_executioners_strike"] as Dictionary).get("animation", "")) == "attack_cleave", "Executioner's Strike uses attack_cleave (rusk set)")
	_eq(str((kinds["kael_shield_breaker"] as Dictionary).get("kind", "")), "aoe_self", "Shield Breaker is a ground AOE")
	_eq(str((kinds["kael_whirlwind"] as Dictionary).get("kind", "")), "aoe_self", "Whirlwind is a big AOE")
	_eq(str((kinds["kael_commanding_shout"] as Dictionary).get("kind", "")), "summon_allies", "Commanding Shout summons allies")
	var shout_summons: Array = (kinds["kael_commanding_shout"] as Dictionary).get("summons", [])
	_eq(shout_summons.size(), 2, "Commanding Shout summons 2 ally groups")
	if shout_summons.size() == 2:
		_eq(str((shout_summons[0] as Dictionary).get("enemyId", "")), "merc_halberdier", "Commanding Shout summon 1: halberdier")
		_eq(int((shout_summons[0] as Dictionary).get("count", 0)), 1, "Commanding Shout summon 1 count 1")
		_eq(str((shout_summons[1] as Dictionary).get("enemyId", "")), "merc_crossbowman", "Commanding Shout summon 2: crossbowman")
		_eq(int((shout_summons[1] as Dictionary).get("count", 0)), 1, "Commanding Shout summon 2 count 1")
	_eq(str((kinds["kael_iron_defence"] as Dictionary).get("kind", "")), "self_buff", "Iron Defence is a self buff")
	_near(float(((kinds["kael_iron_defence"] as Dictionary).get("buffModifiers", {}) as Dictionary).get("damageReduction", 0.0)), 50.0, 0.001, "Iron Defence gives 50% damage reduction")
	_eq(str((kinds["kael_iron_defence"] as Dictionary).get("animation", "")), "attack_rage", "Iron Defence uses attack_rage (rusk set)")
	var kael_phases: Array = kael.get("phases", [])
	_eq(kael_phases.size(), 2, "kael_vorn has 2 phases")
	_eq(int((kael_phases[1] as Dictionary).get("hpAtOrBelowPercent", 0)), 50, "Kael phase 2 at 50% HP")
	_eq(str((kael_phases[1] as Dictionary).get("enterToast", "")), "KAEL VORN: IRON WARLORD", "Kael phase 2 toast from data")
	var kintro: Dictionary = (kael.get("boss", {}) as Dictionary).get("intro", {})
	_eq(str(kintro.get("cinematicId", "")), "kael_intro", "Kael intro cinematic id")
	_eq(str(kintro.get("name", "")), "GENERAL KAEL VORN", "Kael intro name plate")
	_eq(str(kintro.get("title", "")), "THE IRON WARLORD", "Kael intro title")
	_eq(str(kintro.get("musicCue", "")), "boss_kael", "Kael intro music cue")
	_eq(str(kintro.get("awaitToast", "")), "GENERAL KAEL VORN AWAITS", "Kael await toast from data")
	_check(str((((kael.get("boss", {}) as Dictionary).get("death", {}) as Dictionary)).get("clueLine", "")).find("crypts") >= 0, "Kael death clue points to the crypts (Vespera)")
	# Rusk data-driven toasts (shared code path must keep Mission 1 the same).
	var rusk_intro: Dictionary = (_enemy_def("rusk").get("boss", {}) as Dictionary).get("intro", {})
	_eq(str(rusk_intro.get("awaitToast", "")), "THE BANDIT CAPTAIN AWAITS", "Rusk await toast from data")
	_eq(str(((_enemy_def("rusk").get("phases", []) as Array)[1] as Dictionary).get("enterToast", "")), "RUSK IS ENRAGED!", "Rusk phase 2 toast from data")

	# --- Sprite sets exist for the new enemies ---
	for pair in [["kael_vorn", ["idle", "walk", "attack_cleave", "attack_slam", "attack_whirl", "attack_summon", "attack_rage", "hurt", "stagger", "die", "intro_emerge", "intro_taunt"]], ["merc_halberdier", ["idle", "walk", "alert", "attack_slash", "attack_throw", "behavior_rally", "hurt", "die"]], ["merc_crossbowman", ["idle", "walk", "alert", "attack_bow", "retreat", "hurt", "die"]]]:
		var sid := str(pair[0])
		var path := "res://assets/sprites/enemies/%s/%s_frames.tres" % [sid, sid]
		_check(ResourceLoader.exists(path), "sprite set %s_frames.tres exists" % sid)
		if ResourceLoader.exists(path):
			var frames := load(path) as SpriteFrames
			_check(frames != null, "%s_frames.tres loads as SpriteFrames" % sid)
			if frames != null:
				for an in pair[1]:
					_check(frames.has_animation(str(an) + "_right") and frames.has_animation(str(an) + "_left"), "%s sprite animation %s (right + left)" % [sid, str(an)])
				_check(frames.get_frame_count("idle_right") >= 2 and frames.get_frame_count("walk_right") >= 4, "%s idle + walk have multiple frames" % sid)

	# --- Progression manager ---
	section_name = "progression"
	_check(MissionProgression.COMING_SOON_TITLE == "MORE MISSIONS COMING SOON", "coming-soon title text")
	_check(MissionProgression.COMING_SOON_LINE.find("ONLY MISSION") < 0 and MissionProgression.COMING_SOON_LINE.length() > 5, "coming-soon line no longer claims Mission 1 is the only mission (%s)" % MissionProgression.COMING_SOON_LINE)
	var mp := MissionProgression.new()
	_eq(mp.order.size(), 4, "progression manager loads 4 missions")
	_eq(mp.next_after(M1_ID), M2_ID, "next_after(Mission 1) -> Mission 2")
	_eq(mp.next_after(M2_ID), M3_ID, "next_after(Mission 2) -> Mission 3")
	_eq(mp.next_after(M3_ID), "mission_4_temple_of_mirrors", "next_after(Mission 3) -> Mission 4")
	_eq(mp.next_after("mission_4_temple_of_mirrors"), "", "next_after(Mission 4) -> none (coming soon)")
	_check(mp.has_next_mission(M1_ID), "has_next_mission true for Mission 1")
	_check(mp.has_next_mission(M2_ID), "has_next_mission true for Mission 2")
	_check(mp.has_next_mission(M3_ID), "has_next_mission true for Mission 3")
	_check(not mp.has_next_mission("mission_4_temple_of_mirrors"), "has_next_mission false for Mission 4")
	_eq(str(mp.next_mission_after(M1_ID).get("name", "")), "Blackthorn Fortress", "next mission comes from data")
	_eq(str(mp.next_mission_after(M2_ID).get("name", "")), "The Forgotten Graveyard", "Mission 3 comes from data")
	# Mission 4 confirm vote with no next mission -> coming soon, never loads.
	mp.begin_confirm("mission_4_temple_of_mirrors", [{"id": "p1", "name": "ANNA"}, {"id": "p2", "name": "BRAM"}])
	var c1: Dictionary = mp.confirm("p1", "ANNA")
	_check(not bool(c1.get("allConfirmed", false)) and not bool(c1.get("comingSoon", false)), "Mission 4 vote: 1 of 2 not enough")
	var c2: Dictionary = mp.confirm("p2", "BRAM")
	_check(bool(c2.get("allConfirmed", false)) and bool(c2.get("comingSoon", false)) and not bool(c2.get("loadNext", false)), "Mission 4 vote: all confirmed -> comingSoon, no load")
	_eq(mp.load_count, 0, "Mission 4 vote never loads a mission")
	# Mission 2 confirm vote with a real next mission -> loads Mission 3 once all confirm.
	var mp_m2 := MissionProgression.new()
	mp_m2.begin_confirm(M2_ID, [{"id": "p1", "name": "ANNA"}, {"id": "p2", "name": "BRAM"}])
	_eq(mp_m2.next_mission_id, M3_ID, "Mission 2 vote: next mission id Mission 3 from data")
	mp_m2.confirm("p1", "ANNA")
	var m2v: Dictionary = mp_m2.confirm("p2", "BRAM")
	_check(bool(m2v.get("loadNext", false)) and str(m2v.get("loadMissionId", "")) == M3_ID, "Mission 2 vote: all confirmed loads Mission 3")
	_eq(mp_m2.load_count, 1, "Mission 2 vote: exactly one Mission 3 load")
	# Mission 1 confirm vote with a real next mission -> loads Mission 2 once all confirm.
	var mp1 := MissionProgression.new()
	mp1.begin_confirm(M1_ID, [{"id": "p1", "name": "ANNA"}, {"id": "p2", "name": "BRAM"}])
	_eq(mp1.next_mission_id, M2_ID, "Mission 1 vote: next mission id from data")
	var v1: Dictionary = mp1.confirm("p1", "ANNA")
	_check(not bool(v1.get("loadNext", false)), "Mission 1 vote: 1 of 2 does not load")
	var v2: Dictionary = mp1.confirm("p2", "BRAM")
	_check(bool(v2.get("loadNext", false)) and str(v2.get("loadMissionId", "")) == M2_ID, "Mission 1 vote: all confirmed loads Mission 2")
	_check(not bool(v2.get("comingSoon", false)), "Mission 1 vote: no coming soon when a next mission exists")
	_eq(mp1.load_count, 1, "Mission 1 vote: exactly one Mission 2 load")
	await _wait_frames(1)


# ---------------------------------------------------------------------------
# B. Kael Vorn boss AI lab (fast engine simulation, no scene)
# ---------------------------------------------------------------------------

func _make_kael_lab(hero_x: float = 13050.0) -> Dictionary:
	var engine = EngineScript.new(rules, 4242)
	engine.load_buff_defs(buffs_data)
	engine.bounds = Rect2(12500.0, 0.0, 1100.0, 360.0)
	var hero: Combatant = CombatantScript.from_hero(_hero_def("archer"), rules)
	hero.id = "hero"
	hero.team = "hero"
	hero.stats.base_max_hp = 100000.0
	hero.stats.base_max_mana = 100000.0
	hero.stats.hp = 100000.0
	hero.stats.mana = 100000.0
	engine.add_combatant(hero, Vector2(hero_x, GROUND), 1)
	var kael_def: Dictionary = _enemy_def("kael_vorn")
	var st: Dictionary = EnemyAIScript.make_state(KAEL_ID, kael_def, {"x": 13160.0, "patrolFromX": 13160.0, "patrolToX": 13160.0}, rules, 1.0, "boss_spawn")
	var c: Combatant = st["c"]
	engine.add_combatant(c, Vector2(13160.0, GROUND), -1)
	st["scripted"] = true
	return {"engine": engine, "hero": hero, "st": st, "boss": c}


func _kael_lab_reset(lab: Dictionary) -> void:
	var engine = lab["engine"]
	var st: Dictionary = lab["st"]
	var boss: Combatant = lab["boss"]
	boss.stats.hp = boss.stats.max_hp()
	boss.downed = false
	boss.alive = true
	boss.cooldowns.clear()
	boss.invulnerable = false
	boss.position = Vector2(13160.0, GROUND)
	boss.knockback_velocity = Vector2.ZERO
	boss.jump_velocity = 0.0
	boss.ground_y = GROUND
	boss.on_ground = true
	boss.status.buffs.clear()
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
	st["gap_base"] = 0.95
	st["phase_move_bonus"] = 1.0
	st["roar_left"] = 0.0
	st["poise_damage"] = 0.0
	st["poise_immune_until"] = 0.0
	st["poise_max"] = 170.0
	st["poise_regen"] = 9.0
	st["hurt_reaction_damage"] = 30.0
	st["uses"] = {}
	st["summon_request"] = {}
	st["last_ok"] = false
	st["anim"] = "idle"
	st["hits"] = 0
	st["casts"] = 0
	st["stagger_count"] = 0
	st["hurt_count"] = 0
	st["phase_changed"] = 0
	engine.projectiles.clear()
	engine.areas.clear()


func _section_boss_ai() -> void:
	section_name = "boss_ai"
	var lab := _make_kael_lab()
	var engine = lab["engine"]
	var hero: Combatant = lab["hero"]
	var st: Dictionary = lab["st"]
	var boss: Combatant = lab["boss"]
	_eq(str(st.get("profile", "")), "boss", "Kael uses the boss AI profile")
	_eq((st.get("attacks", []) as Array).size(), 5, "Kael state keeps all 5 attacks")
	_near(boss.stats.max_hp(), 2200.0, 0.01, "Kael solo HP 2200")
	_near(boss.body_size.x, 92.0, 0.01, "Kael body width 92 px")
	# scripted hold during the intro
	for i in 60:
		EnemyAIScript.update(st, engine, DT)
		engine.update(DT)
	_eq(str(st["state"]), EnemyAIScript.STATE_PATROL, "scripted: Kael holds position during the intro")
	_eq(int(st["casts"]), 0, "scripted: Kael does not attack during the intro")
	_near(boss.position.x, 13160.0, 0.01, "scripted: Kael stays at the throne (13160)")

	# engage
	EnemyAIScript.engage(st)
	_check(not bool(st["scripted"]) and bool(st["alerted"]), "engage(): Kael leaves the scripted intro state")
	_eq(str(st["state"]), EnemyAIScript.STATE_PURSUE, "engage(): Kael pursues")
	_near(float(st["gap_base"]), 0.95, 0.001, "phase 1 attack gap 0.95 s")
	_near(float(st["phase_move_bonus"]), 1.0, 0.001, "phase 1 move speed x1.0")

	# picker: every attack is eligible at melee range in phase 1, only the shouts at range
	var picked_melee: Dictionary = {}
	for i in 200:
		boss.cooldowns.clear()
		st["uses"] = {}
		var slot: int = EnemyAIScript._boss_choose_attack(st, engine, 110.0)
		if slot >= 0:
			picked_melee[slot] = true
	_eq(picked_melee.keys().size(), 5, "phase 1 at melee range: all 5 attacks are eligible (%s)" % str(picked_melee.keys()))
	var picked_far: Dictionary = {}
	for i in 200:
		boss.cooldowns.clear()
		st["uses"] = {}
		var slotf: int = EnemyAIScript._boss_choose_attack(st, engine, 330.0)
		if slotf >= 0:
			picked_far[slotf] = true
	_check(picked_far.has(KAEL_SLOTS["kael_commanding_shout"]) and picked_far.has(KAEL_SLOTS["kael_iron_defence"]), "at long range Kael only shouts or guards (buff + summons)")
	_check(not picked_far.has(KAEL_SLOTS["kael_executioners_strike"]) and not picked_far.has(KAEL_SLOTS["kael_shield_breaker"]) and not picked_far.has(KAEL_SLOTS["kael_whirlwind"]), "at long range Kael never picks melee or AOE attacks")

	# --- Fight simulation phase 1: watch every attack, the self buff and the summon request ---
	_kael_lab_reset(lab)
	hero.position = Vector2(13050.0, GROUND)
	hero.ground_y = GROUND
	hero.on_ground = true
	hero.stats.hp = hero.stats.max_hp()
	hero.hits_taken = 0
	hero.downed = false
	boss.position = Vector2(13160.0, GROUND)
	var seen: Dictionary = {}
	var summon_seen := 0
	var summon_payload: Dictionary = {}
	var defence_seen := false
	var defence_dr := 0.0
	var last_casts := 0
	var steps_max := int(120.0 / DT)
	for i in steps_max:
		var hp_before := hero.stats.hp
		EnemyAIScript.update(st, engine, DT)
		engine.update(DT)
		# keep the hero alive and close (melee band) to invite the whole kit
		if i % 30 == 0 and str(st["state"]) == EnemyAIScript.STATE_PURSUE:
			hero.position.x = boss.position.x - 100.0
		if hero.stats.hp < 50000.0 or hero.downed:
			hero.stats.hp = hero.stats.max_hp()
			hero.downed = false
		if hp_before > hero.stats.hp + 0.5:
			hero.hits_taken += 1
		if int(st["casts"]) > last_casts:
			last_casts = int(st["casts"])
			seen[str(st["last_attack_id"])] = true
		if not (st["summon_request"] as Dictionary).is_empty():
			summon_seen += 1
			summon_payload = (st["summon_request"] as Dictionary).duplicate(true)
			st["summon_request"] = {}
		if boss.buff_remaining("kael_iron_defence_buff") > 0.0:
			defence_seen = true
			defence_dr = maxf(defence_dr, float(boss.stats.damage_reduction_percent))
		if seen.size() >= 5 and summon_seen >= 1 and defence_seen and summon_payload.size() > 0:
			break
	for want in ["kael_executioners_strike", "kael_shield_breaker", "kael_whirlwind", "kael_commanding_shout", "kael_iron_defence"]:
		_check(seen.has(want), "phase 1 simulation: Kael casts %s" % want)
	_check(hero.hits_taken >= 1, "phase 1 simulation: Kael's attacks damage the hero")
	_check(summon_seen >= 1, "Commanding Shout raises a summon request for the mission")
	var sum_list: Array = summon_payload.get("summons", [])
	_eq(sum_list.size(), 2, "summon request carries 2 ally groups (halberdier + crossbowman)")
	if sum_list.size() == 2:
		_eq(str((sum_list[0] as Dictionary).get("enemyId", "")), "merc_halberdier", "summon group 1: merc_halberdier")
		_eq(str((sum_list[1] as Dictionary).get("enemyId", "")), "merc_crossbowman", "summon group 2: merc_crossbowman")
	_check(defence_seen, "Iron Defence applies its self buff (kael_iron_defence_buff)")
	_near(defence_dr, 50.0, 0.01, "Iron Defence grants 50% damage reduction while active")
	# The 6 s buff runs out on its own.
	_kael_lab_reset(lab)
	engine.try_cast(boss, "attack4", {})
	for i in 10:
		EnemyAIScript.update(st, engine, DT)
		engine.update(DT)
	_check(boss.buff_remaining("kael_iron_defence_buff") > 0.0, "Iron Defence buff is active after the cast")
	var hp0 := boss.stats.hp
	boss.take_damage(null, {"id": "test_hit", "name": "Test Hit", "baseDamage": 100.0, "damageScale": 0.0}, {"source_id": "test", "allow_crit": false})
	var taken_buffed := hp0 - boss.stats.hp
	_check(taken_buffed < 92.0, "armoured boss takes reduced damage while Iron Defence is up (%.0f of 100)" % taken_buffed)
	for i in int(6.4 / DT):
		EnemyAIScript.update(st, engine, DT)
		engine.update(DT)
	_eq(boss.buff_remaining("kael_iron_defence_buff"), 0.0, "Iron Defence expires after 6 s")
	boss.stats.hp = boss.stats.max_hp()
	var hp1 := boss.stats.hp
	boss.take_damage(null, {"id": "test_hit", "name": "Test Hit", "baseDamage": 100.0, "damageScale": 0.0}, {"source_id": "test", "allow_crit": false})
	var taken_plain := hp1 - boss.stats.hp
	_check(taken_plain > taken_buffed + 20.0, "without the buff the same hit deals more damage (%.0f vs %.0f)" % [taken_plain, taken_buffed])

	# --- Phase 2 at 50% HP ---
	_kael_lab_reset(lab)
	boss.stats.hp = boss.stats.max_hp() * 0.49
	for i in 20:
		hero.stats.hp = hero.stats.max_hp()
		hero.downed = false
		EnemyAIScript.update(st, engine, DT)
		engine.update(DT)
	_eq(int(st["phase_index"]), 1, "below 50% HP: phase index 1")
	_eq(str(st["phase_id"]), "phase_2", "below 50% HP: phase_2 active")
	_eq(int(st["phase_changed"]), 1, "phase change fires once")
	_near(float(st["gap_base"]), 0.6, 0.001, "phase 2 attack gap 0.6 s")
	_near(float(st["phase_move_bonus"]), 1.12, 0.001, "phase 2 move speed +12%")
	_eq(str((st["phases"][1] as Dictionary).get("enterToast", "")), "KAEL VORN: IRON WARLORD", "phase 2 enter toast available on the state phases")
	var phase2_attacks: Array = (st["phases"][1] as Dictionary).get("attackWeights", {}).keys()
	_eq(phase2_attacks.size(), 5, "phase 2 weights include all 5 attacks (Iron Defence weight rises to 3)")
	_eq(int(((st["phases"][1] as Dictionary).get("attackWeights", {}) as Dictionary).get("kael_iron_defence", 0)), 3, "phase 2 Iron Defence weight 3")
	# phase never goes back up
	boss.stats.hp = boss.stats.max_hp() * 0.9
	for i in 5:
		EnemyAIScript.update(st, engine, DT)
		engine.update(DT)
	_eq(str(st["phase_id"]), "phase_2", "phase never goes back to phase 1")
	await _wait_frames(1)


# ---------------------------------------------------------------------------
# C. Full Mission 2 scene
# ---------------------------------------------------------------------------

func _section_mission_scene() -> void:
	section_name = "mission_scene"
	MissionProgression.reset_completions()
	var prof: Node = root.get_node_or_null("Profile")
	var had_profile := prof != null
	if had_profile:
		prof.call("set_storage_path", "user://test_mission2_profile.json")
		prof.call("reset_profile")
	var hero := _hero_def("archer")
	var hero_name := str(hero.get("name", "Archer"))
	var mission_node = load("res://src/mission/mission.gd").new()
	mission_node.setup({
		"mode": "solo", "heroId": "archer", "heroName": hero_name,
		"missionId": M2_ID, "missionName": "Blackthorn Fortress", "cutsceneDone": true,
		"players": [{"slot": 0, "name": "PLAYER 1", "heroId": "archer", "heroName": hero_name}],
	})
	root.add_child(mission_node)
	keep_alive_node = mission_node
	await _wait_frames(4)

	var dbg: Dictionary = mission_node.get_debug_state()
	var mdbg: Dictionary = dbg.get("mission", {})
	_eq(str(mdbg.get("id", "")), M2_ID, "mission: Mission 2 loaded")
	_eq(str(mdbg.get("slice", "")), "full", "mission: no encounterId -> default full Mission 2 layout")
	_eq(str(mdbg.get("encounterId", "")), M2_ENCOUNTER, "mission: full encounter m2_blackthorn_fortress")
	_eq(str((dbg.get("encounter", {}) as Dictionary).get("id", "")), M2_ENCOUNTER, "mission: encounter from encounters.json")
	_eq(str(mdbg.get("name", "")), "Blackthorn Fortress", "mission: name Blackthorn Fortress")
	_eq(str(dbg.get("currentSection", "")), "fortress_road", "mission: starts in section 1 fortress_road")
	_eq(str(dbg.get("overlay", "")), "none", "mission: no overlay at start")
	_eq((dbg.get("sections", []) as Array).size(), 12, "mission: 12 sections tracked")
	_eq((dbg.get("waves", []) as Array).size(), 17, "mission: 17 waves")
	_eq((dbg.get("containers", []) as Array).size(), 10, "mission: 10 loot containers")
	_eq((dbg.get("civilians", []) as Array).size(), 4, "mission: 4 prisoners")
	_eq((dbg.get("enemies", []) as Array).size(), 0, "mission: no enemies before the first trigger")
	_eq(bool((dbg.get("boss", {}) as Dictionary).get("present", false)), false, "mission: boss not present at start")
	# Data-driven presentation (no Mission 1 strings).
	_eq(mission_node.hud_title(), "MISSION 2 - BLACKTHORN FORTRESS", "HUD title uses Mission 2 chapter + name")
	_check(mission_node.hud_subtitle().find("MERCENARIES 0") >= 0, "HUD subtitle names the enemy plural: %s" % mission_node.hud_subtitle())
	_check(mission_node.hud_subtitle().find("RESCUED 0/4") >= 0, "HUD subtitle shows the prisoner counter: %s" % mission_node.hud_subtitle())
	_eq(str(mission_node.hud_objective_state().get("goal", "")), "PUSH DEEPER INTO THE FORTRESS", "first objective comes from Mission 2 data")
	_eq(str(dbg.get("musicCue", "")), "mission_2_explore", "music cue: mission_2_explore at start")
	_check(_music_logged(dbg, "mission_2_explore"), "music hook logged mission_2_explore")
	_eq(mission_node._ambience(), "hall", "ambience from mission data (hall)")
	_eq(mission_node._enemy_plural(), "MERCENARIES", "enemy plural helper")
	_eq(mission_node._story_headline(), "INTO BLACKTHORN FORTRESS", "story card headline from data")
	_eq(mission_node._story_road_ahead().size(), 4, "story card road-ahead lines from data")
	_check(mission_node._story_footer().find("12 SECTIONS") >= 0, "story card footer from data")
	_eq(mission_node._briefing_lines().size(), 3, "briefing card lines from data")
	_check(mission_node._briefing_enter_line().find("BLACKTHORN FORTRESS") >= 0, "briefing enter line from data")
	_check(mission_node._briefing_lines()[0].find("KAEL VORN") >= 0, "briefing line 1 names Kael Vorn")
	# World: procedural fortress backdrop, not the baked Mission 1 layers.
	var world = mission_node.world
	await _wait_frames(2)
	_check(world._is_fortress(), "world: fortress theme detected from mission data")
	_check(not world._m1_ready, "world: Mission 1 baked strips are not loaded for Mission 2")
	# Sprite sets for the new enemies are wired through enemy_defs.
	for eid in ["merc_halberdier", "merc_crossbowman", "kael_vorn"]:
		_check(mission_node.enemy_defs.has(eid), "mission: %s definition loaded" % eid)
	# Story card path (Mission 2 has no pre-mission video): start it, read the timer, dismiss.
	mission_node._start_story()
	await _wait_frames(2)
	dbg = mission_node.get_debug_state()
	var story: Dictionary = dbg.get("story", {})
	_check(bool(story.get("active", false)), "story card: starts for Mission 2")
	_check(float(story.get("secondsLeft", 0.0)) > 6.0, "story card: 7 s timer (left %.1f s)" % float(story.get("secondsLeft", 0.0)))
	_eq(bool(mission_node.hero_node.active), false, "story card: locks the hero")
	_eq(mission_node._player_locked(), true, "story card: input locked")
	mission_node._dismiss_story()
	await _wait_frames(2)
	_eq(bool((mission_node.get_debug_state().get("story", {}) as Dictionary).get("active", true)), false, "story card: dismissed")
	_eq(bool(mission_node.hero_node.active), true, "story card: hero active after dismiss")
	_keep_hero_alive(mission_node)

	# --- Hazards: initial debug state ---
	dbg = mission_node.get_debug_state()
	var hzs: Array = dbg.get("hazards", [])
	_eq(hzs.size(), 3, "hazards: 3 lanes tracked")
	var h0: Dictionary = _hazard_dbg(dbg, HAZARD_ID)
	_eq(str(h0.get("kind", "")), "arrow_volley", "hazard 1 kind arrow_volley")
	_near(float(h0.get("x0", 0.0)), 2560.0, 0.01, "hazard 1 x0 2560")
	_near(float(h0.get("x1", 0.0)), 3120.0, 0.01, "hazard 1 x1 3120")
	_near(float(h0.get("damage", 0.0)), 12.0, 0.01, "hazard 1 damage 12")
	_eq(str(h0.get("phase", "")), "safe", "hazards start safe")
	_eq(int(h0.get("hits", -1)), 0, "hazards: 0 hits at start")
	_eq(mission_node._hero_in_hazard(), {}, "hazards: hero at spawn is outside every lane")
	_eq(mission_node.hud_hint2().find("ARROW VOLLEY LANE"), -1, "hazards: no lane hint at spawn")

	# --- Regular waves 1..16 (data-driven walkthrough) ---
	var enc: Dictionary = mission_node.encounter
	var waves_def: Array = enc.get("waves", [])
	var expected_totals: Dictionary = {"merc_halberdier": 0, "merc_crossbowman": 0}
	for wdef in waves_def:
		if str((wdef as Dictionary).get("trigger", "")) == "boss_intro":
			continue
		for sp in (wdef as Dictionary).get("spawns", []):
			var eid := str((sp as Dictionary).get("enemyId", ""))
			expected_totals[eid] = int(expected_totals.get(eid, 0)) + 1
	var saw_lane_hint := false
	var saw_warn_hint := false
	var saw_warn_toast := false
	var pr1_cleared := false
	var wave_count_ok := true
	var wave_kinds_ok := true
	for i in range(16):
		var wdef: Dictionary = waves_def[i]
		var wid := str(wdef.get("id", ""))
		var tx := float(wdef.get("triggerX", 0.0))
		var want := (wdef.get("spawns", []) as Array).size()
		_tp(mission_node, tx + 16.0)
		_keep_hero_alive(mission_node)
		var spawned: bool = await _wait_until(func() -> bool: return bool(mission_node.wave_states[i].get("spawned", false)), 90)
		_check(spawned, "wave %d %s: spawns after the hero crosses x %.0f" % [i + 1, wid, tx])
		await _wait_physics(1)
		var alive: Array = _alive_enemies(mission_node)
		if alive.size() != want:
			wave_count_ok = false
			failures.append("[%s] wave %s spawned %d enemies (expected %d)" % [section_name, wid, alive.size(), want])
			failed += 1
		else:
			passed += 1
		for st in alive:
			var eid := str(st.get("enemyId", ""))
			if eid != "merc_halberdier" and eid != "merc_crossbowman":
				wave_kinds_ok = false
		if i == 0:
			dbg = mission_node.get_debug_state()
			_check(str(mission_node.hud.toast_text).find("MERCENARIES - OUTER GATE 1") >= 0, "wave 1: toast uses the Mission 2 enemy plural (%s)" % str(mission_node.hud.toast_text))
			_eq(str(dbg.get("currentSection", "")), "outer_gate", "wave 1: section 2 outer_gate active")
			var obj: Dictionary = mission_node.hud_objective_state()
			_eq(str(obj.get("goal", "")), "CLEAR THE MERCENARIES IN THIS AREA", "wave 1: clear goal from Mission 2 data")
			_check(str(obj.get("counters", "")).find("MERCENARIES 3") >= 0, "wave 1: objective counters name MERCENARIES (%s)" % str(obj.get("counters", "")))
			_eq(str(dbg.get("musicCue", "")), "mission_2_combat", "wave 1: music cue mission_2_combat")
			_check(_music_logged(dbg, "mission_2_combat"), "wave 1: combat cue logged")
			# Sprite views for both new mercenary types are loaded and animated.
			var seen_views: Dictionary = {}
			for st in alive:
				var v: Dictionary = mission_node.enemy_views.get(str(st.get("id", "")), {})
				var eid := str(st.get("enemyId", ""))
				seen_views[eid] = v
				_check(not v.is_empty() and bool(v.get("loaded", false)), "wave 1: %s sprite view loaded (%s_frames.tres)" % [eid, eid])
				if not v.is_empty() and bool(v.get("loaded", false)):
					var bnode = v.get("node")
					var frames: SpriteFrames = bnode.frames
					_check(frames != null, "wave 1: %s SpriteFrames loaded" % eid)
					if frames != null:
						var want_anims: Array = ["idle", "walk", "hurt", "die"]
						if eid == "merc_halberdier":
							want_anims.append_array(["alert", "attack_slash", "behavior_rally"])
						else:
							want_anims.append_array(["alert", "attack_bow", "retreat"])
						for an in want_anims:
							_check(frames.has_animation(str(an) + "_right") and frames.has_animation(str(an) + "_left"), "wave 1: %s animation %s present" % [eid, str(an)])
			_check(seen_views.has("merc_halberdier") and seen_views.has("merc_crossbowman"), "wave 1: both new mercenary types are on the field")
		for st in _alive_enemies(mission_node):
			_keep_hero_alive(mission_node)
			_kill_enemy(mission_node, st)
		var cleared: bool = await _wait_until(func() -> bool: return bool(mission_node.wave_states[i].get("cleared", false)), 50)
		_check(cleared, "wave %s: cleared when its mercenaries fall" % wid)
		if i == 1:
			await _wait_physics(3)
			dbg = mission_node.get_debug_state()
			_eq(str(mission_node.hud_objective_state().get("goal", "")), "PUSH DEEPER INTO THE FORTRESS", "field clear: objective returns to the advance goal from data")
			_eq(str(dbg.get("musicCue", "")), "mission_2_explore", "field clear: music returns to mission_2_explore")
			_check(int((dbg.get("stats", {}) as Dictionary).get("banditsDefeated", 0)) == 7, "after wave 2: stats banditsDefeated = 7 (got %d)" % int((dbg.get("stats", {}) as Dictionary).get("banditsDefeated", 0)))

		# --- Arrow run hazards (after wave 3 arrow_run_1 is cleared, before entering the yard) ---
		if i == 2:
			# (a) Wait outside the lane until a clean safe window opens, then step in.
			await _wait_until(func() -> bool:
				var hz: Dictionary = _hazard_dbg(mission_node.get_debug_state(), HAZARD_ID)
				return str(hz.get("phase", "")) == "safe" and float(hz.get("left", 0.0)) > 1.6
			, 400)
			dbg = mission_node.get_debug_state()
			var hz_before: Dictionary = _hazard_dbg(dbg, HAZARD_ID)
			var hits_before := int(hz_before.get("hits", 0))
			var volleys_before := int(hz_before.get("volleys", 0))
			var ev_n := (dbg.get("hazardEvents", []) as Array).size()
			_tp(mission_node, 2840.0)
			mission_node.hero.stats.hp = mission_node.hero.stats.max_hp()
			var hp_start: float = mission_node.hero.stats.hp
			await _wait_physics(2)
			dbg = mission_node.get_debug_state()
			_eq(str(dbg.get("currentSection", "")), "arrow_run", "hazards: section 3 arrow_run active in the lane")
			_eq(mission_node.hud_hint2(), "ARROW VOLLEY LANE  -  CROSS RIGHT AFTER THE VOLLEY", "hazards: safe lane hint while inside the lane")
			_check(not mission_node._hero_in_hazard().is_empty(), "hazards: _hero_in_hazard() detects the hero inside the lane")
			var hit_ev: Array = []
			for f in 420:
				await physics_frame
				dbg = mission_node.get_debug_state()
				var hz: Dictionary = _hazard_dbg(dbg, HAZARD_ID)
				var phase := str(hz.get("phase", ""))
				var hint: String = str(mission_node.hud_hint2())
				if phase == "safe" and hint == "ARROW VOLLEY LANE  -  CROSS RIGHT AFTER THE VOLLEY":
					saw_lane_hint = true
				if phase == "warning":
					if hint == "VOLLEY INCOMING  -  GET CLEAR!":
						saw_warn_hint = true
					if str(mission_node.hud.toast_text).find("ARROW VOLLEY  -  TIME YOUR RUN") >= 0:
						saw_warn_toast = true
				var evs: Array = (dbg.get("hazardEvents", []) as Array).slice(ev_n)
				hit_ev = _events_of_id(evs, "hazard_hit", HAZARD_ID)
				if hit_ev.size() > 0:
					break
			_check(saw_lane_hint, "hazards: safe-phase hint inside the lane")
			_check(saw_warn_hint, "hazards: warning-phase hint asks the hero to get clear")
			_check(saw_warn_toast, "hazards: warning toast near the lane (ARROW VOLLEY - TIME YOUR RUN)")
			_check(hit_ev.size() == 1, "hazards: one volley hit logged while the hero stands in the lane (got %d)" % hit_ev.size())
			dbg = mission_node.get_debug_state()
			var hz_after: Dictionary = _hazard_dbg(dbg, HAZARD_ID)
			_eq(int(hz_after.get("hits", 0)), hits_before + 1, "hazards: lane hits counter +1")
			_check(int(hz_after.get("volleys", 0)) >= volleys_before + 1, "hazards: volleys counter advanced")
			_check(_events_of_id(dbg.get("hazardEvents", []), "hazard_warning", HAZARD_ID).size() >= 1, "hazards: hazard_warning event logged")
			_check(_events_of_id(dbg.get("hazardEvents", []), "hazard_volley", HAZARD_ID).size() >= 1, "hazards: hazard_volley event logged")
			var hp_now: float = mission_node.hero.stats.hp
			var hp_drop := hp_start - hp_now
			var ev_hp := float((hit_ev[0] as Dictionary).get("hpDamage", 0.0)) if hit_ev.size() > 0 else -1.0
			_check(hp_drop > 4.0 and hp_drop <= 14.0, "hazards: volley hit deals arrow damage (12 base -> %.1f HP through the damage pipeline)" % hp_drop)
			_near(hp_drop, ev_hp, 0.06, "hazards: hero HP loss matches the hazard_hit event hpDamage")
			_check(float((hit_ev[0] as Dictionary).get("at", -1.0)) >= 0.0, "hazards: hazard_hit event has a timestamp")
			_check(str(mission_node.hud.toast_text).find("ARROW VOLLEY HIT") >= 0, "hazards: hit toast shown (%s)" % str(mission_node.hud.toast_text))
			# Knockback pushes the hero toward the nearer lane edge (center 2840 -> mid 2840 -> pushed right).
			await _wait_physics(10)
			_check(mission_node.hero.position.x > 2840.2, "hazards: volley knockback pushes the hero out of place (x %.1f)" % mission_node.hero.position.x)
			_check(mission_node._last_safe_pos.x < 2400.0, "hazards: the lane is excluded from the safe respawn position (last safe x %.1f)" % mission_node._last_safe_pos.x)
			# (b) Dodge: stand past the lane edge and wait two volleys -> no new hits.
			_tp(mission_node, 3160.0)
			_keep_hero_alive(mission_node)
			await _wait_physics(2)
			dbg = mission_node.get_debug_state()
			var volleys2 := int(_hazard_dbg(dbg, HAZARD_ID).get("volleys", 0))
			var hits2 := int(_hazard_dbg(dbg, HAZARD_ID).get("hits", 0))
			await _wait_until(func() -> bool: return int(_hazard_dbg(mission_node.get_debug_state(), HAZARD_ID).get("volleys", 0)) >= volleys2 + 2, 620)
			dbg = mission_node.get_debug_state()
			var hz_dodge: Dictionary = _hazard_dbg(dbg, HAZARD_ID)
			_check(int(hz_dodge.get("volleys", 0)) >= volleys2 + 2, "hazards: two more volleys fired while the hero stood outside the lane")
			_eq(int(hz_dodge.get("hits", 0)), hits2, "hazards: standing outside the lane takes no volley hits")
			_eq(mission_node._hero_in_hazard(), {}, "hazards: hero past x 3120 is outside the lane")
			_check(mission_node.hud_hint2().find("ARROW VOLLEY LANE") < 0, "hazards: no lane hint outside the lane")
			# Other lanes exist with their own timers.
			var h1: Dictionary = _hazard_dbg(dbg, "siege_yard_volley")
			var h2: Dictionary = _hazard_dbg(dbg, "murder_holes_volley")
			_check(not h1.is_empty() and int(h1.get("volleys", 0)) >= 1, "hazards: siege_yard_volley fires on its own timer (%d volleys)" % int(h1.get("volleys", 0)))
			_check(not h2.is_empty() and int(h2.get("volleys", 0)) >= 1, "hazards: murder_holes_volley fires on its own timer (%d volleys)" % int(h2.get("volleys", 0)))
			_eq(int(h2.get("hits", -1)), 0, "hazards: distant lanes never hit the hero")

		# --- Prisoner rescue after the prison steps waves (wave 7 = prison_steps_2 cleared) ---
		if i == 6:
			await _wait_physics(3)
			_tp(mission_node, 5530.0)
			await _wait_physics(3)
			dbg = mission_node.get_debug_state()
			_eq(str(dbg.get("currentSection", "")), "prison_steps", "rescue: section 5 prison_steps active")
			var civ_rec: Dictionary = mission_node.civilian_mgr.get_civilian("civ_prisoner_1")
			_check(not civ_rec.is_empty(), "rescue: civ_prisoner_1 exists")
			if not civ_rec.is_empty():
				var rope: Combatant = civ_rec["rope"]
				_keep_hero_alive(mission_node)
				rope.take_damage(mission_node.hero.stats.snapshot(), {"id": "test_rope", "name": "Test", "baseDamage": 40.0, "damageScale": 1.0}, {"source_id": mission_node.hero.id, "allow_crit": false})
				var freed: bool = await _wait_until(func() -> bool: return str(civ_rec.get("anim", "")) == "freed_idle", 140)
				_check(freed, "rescue: rope destroyed -> Captured Royal Scout freed (freed_idle)")
				_keep_hero_alive(mission_node)
				await _wait_physics(2)
				_check(str(mission_node.hud_objective_state().get("goal", "")) == "RESCUE THE WAITING CIVILIAN", "rescue: objective asks to rescue the waiting civilian (%s)" % str(mission_node.hud_objective_state().get("goal", "")))
				_check(mission_node.hud_hint2().find("TO RESCUE THE CIVILIAN") >= 0, "rescue: interact hint shown next to the freed prisoner (%s)" % mission_node.hud_hint2())
				mission_node.control_interact()
				await _wait_frames(3)
				dbg = mission_node.get_debug_state()
				_eq(str(_civ_dbg(dbg, "civ_prisoner_1").get("state", "")), "rescued", "rescue: civ_prisoner_1 rescued")
				_eq(mission_node.civilian_mgr.rescued_count(), 1, "rescue: rescued_count = 1")
				_check(mission_node.hud_subtitle().find("RESCUED 1/4") >= 0, "rescue: HUD counter shows RESCUED 1/4")
			# Loot: the prison steps supply crate breaks by attack (crate at 5700, openMethod attack).
			var crate: Dictionary = _container_dbg(mission_node.get_debug_state(), "prison_steps_crate")
			_eq(bool(crate.get("opened", true)), false, "loot: prison_steps_crate starts closed")
			_eq(str(crate.get("openMethod", "")), "attack", "loot: prison_steps_crate opens by attack")
			# A nearby treasure chest waits in the undercroft (interact hold) and in the inner bailey.
			_tp(mission_node, 5700.0 - 28.0)
			await _wait_physics(3)
			_keep_hero_alive(mission_node)
			mission_node.cursor_world = Vector2(5700.0, 302.0)
			mission_node.control_primary(true)
			var crate_open: bool = await _wait_until(func() -> bool: return bool(mission_node._container_record("prison_steps_crate").get("opened", false)), 120)
			_check(crate_open, "loot: hero arrow breaks the prison steps supply crate")
			mission_node.control_primary(false)
			await _wait_frames(2)
			dbg = mission_node.get_debug_state()
			_check(int((dbg.get("stats", {}) as Dictionary).get("containersOpened", 0)) >= 1, "loot: stats containersOpened = 1")
			var opened_ev: Array = _events_of(dbg.get("lootEvents", []), "container_opened")
			_check(opened_ev.size() >= 1 and str((opened_ev[0] as Dictionary).get("method", "")) == "attack" and str((opened_ev[0] as Dictionary).get("containerId", "")) == "prison_steps_crate", "loot: container_opened event with method attack")
			_eq(mission_node.engine.get_combatant("prison_steps_crate") == null, true, "loot: the broken crate is removed from the engine")
			# Wooden crates can roll "nothing" (25%), so pickups are not guaranteed: every
			# spawned world pickup must match a pickup_spawned event instead.
			var spawned_ev: Array = _events_of(dbg.get("lootEvents", []), "pickup_spawned")
			_eq(mission_node.pickups.size(), spawned_ev.size(), "loot: world pickups match the pickup_spawned events (%d)" % spawned_ev.size())
			await _wait_physics(2)

	_check(wave_count_ok, "waves: every regular wave spawned the exact number of mercenaries from data")
	_check(wave_kinds_ok, "waves: every regular spawn is a halberdier or a crossbowman")
	# Spawn log totals match the encounter data.
	var log_totals: Dictionary = {}
	for sp in mission_node.enemy_spawn_log:
		var entry: Dictionary = sp
		if str(entry.get("waveId", "")).begins_with("boss_"):
			continue
		var eid := str(entry.get("enemyId", ""))
		log_totals[eid] = int(log_totals.get(eid, 0)) + 1
	_eq(int(log_totals.get("merc_halberdier", 0)), int(expected_totals.get("merc_halberdier", -1)), "waves: total halberdier spawns match data (%d)" % int(expected_totals.get("merc_halberdier", 0)))
	_eq(int(log_totals.get("merc_crossbowman", 0)), int(expected_totals.get("merc_crossbowman", -1)), "waves: total crossbowman spawns match data (%d)" % int(expected_totals.get("merc_crossbowman", 0)))
	_check(int(expected_totals.get("merc_halberdier", 0)) > 0 and int(expected_totals.get("merc_crossbowman", 0)) > 0, "waves: both new enemies appear in the mission")
	# After all regular waves: rescue the two prison block prisoners by shortcut, leave one for the win-rule check.
	_force_rescue(mission_node, "civ_prisoner_3")
	_force_rescue(mission_node, "civ_prisoner_4")
	_eq(mission_node.civilian_mgr.rescued_count(), 3, "rescue: 3/4 prisoners freed before the boss")
	# Pass through the war council antechamber (12000..12500) on the way to the courtyard.
	_tp(mission_node, 12200.0)
	await _wait_physics(4)
	_keep_hero_alive(mission_node)
	dbg = mission_node.get_debug_state()
	var missing_secs: Array = []
	for sec in dbg.get("sections", []):
		if not bool((sec as Dictionary).get("entered", false)):
			missing_secs.append(str((sec as Dictionary).get("id", "")))
	_eq(int((dbg.get("stats", {}) as Dictionary).get("sectionsEntered", 0)), 11, "sections: 11 of 12 sections entered before the boss (%s)" % str(missing_secs))
	_eq(missing_secs, ["kael_courtyard"], "sections: only the boss courtyard is still ahead")
	_eq(str(dbg.get("currentSection", "")), "war_council", "sections: war council antechamber active before the boss")
	_eq(int((dbg.get("stats", {}) as Dictionary).get("banditsDefeated", 0)), 62, "waves: stats banditsDefeated = 62 after 16 waves")
	_check(not bool(mission_node.wave_states[16].get("spawned", false)), "boss: wave 17 has not spawned yet")

	# --- Section 12: Kael Vorn arrival cutscene (headless: overlay closes at once, fight starts) ---
	_tp(mission_node, 12576.0)
	_keep_hero_alive(mission_node)
	# Mission 2 has a boss arrival video (boss.cutscene -> mission_2_boss_kael). A
	# headless run cannot show the video: the overlay closes at once
	# ("unavailable") and the fight starts with no 5.4 s in-engine intro.
	var fight: bool = await _wait_until(func() -> bool: return not mission_node.boss.is_empty() and str(mission_node.boss.get("phase", "")) == "fight", 40)
	_check(fight, "boss arrival: Kael fight starts at the courtyard threshold (video closes unavailable in headless)")
	if bool(mission_node._cine.get("cutsceneActive", false)):
		# Real display run: end the video through the normal handler.
		mission_node._on_boss_cutscene_finished("skipped")
		await _wait_physics(1)
	await _wait_physics(2)
	dbg = mission_node.get_debug_state()
	var boss0: Dictionary = dbg.get("boss", {})
	var bai0: Dictionary = boss0.get("ai", {}) if boss0.get("ai", {}) is Dictionary else {}
	_check(bool(boss0.get("present", false)), "boss intro: Kael present")
	_eq(str(boss0.get("phase", "")), "fight", "boss arrival: boss phase = fight after the video cutscene")
	_check(not bool(bai0.get("scripted", true)), "boss arrival: Kael is engaged after the cutscene")
	_check(not bool(bai0.get("invulnerable", true)), "boss arrival: Kael is vulnerable after the cutscene")
	_eq(str(boss0.get("enemyId", "")), "kael_vorn", "boss intro: boss enemyId kael_vorn")
	_eq(str(boss0.get("name", "")), "GENERAL KAEL VORN", "boss intro: name plate GENERAL KAEL VORN")
	_eq(str(boss0.get("title", "")), "THE IRON WARLORD", "boss intro: title THE IRON WARLORD")
	_eq(_alive_enemies(mission_node).size(), 1, "boss intro: only Kael is alive on the field")
	_eq(bool(dbg.get("arenaLocked", false)), true, "boss intro: arena is locked")
	_eq(bool(dbg.get("spawnsStopped", true)), true, "boss intro: normal spawns stop")
	_eq(str(dbg.get("musicCue", "")), "boss_kael", "boss intro: boss music cue boss_kael")
	_check(_music_logged(dbg, "boss_kael"), "boss intro: boss_kael logged")
	_check(_music_logged(dbg, "mission_2_explore") and _music_logged(dbg, "mission_2_combat"), "music hook history: explore -> combat -> boss")
	_check(str(mission_node.hud.toast_text).find("GENERAL KAEL VORN AWAITS") >= 0, "boss arrival: await toast from data (%s)" % str(mission_node.hud.toast_text))
	var cine_n: Dictionary = mission_node.hud_cinematic_state()
	_check(not bool(cine_n.get("active", true)), "boss arrival: no in-engine cinematic HUD (video replaces the timeline)")
	var cam_dbg: Dictionary = mission_node.camera.debug_state()
	_check(not bool(cam_dbg.get("focus", true)), "boss arrival: camera focus override cleared (arena camera)")
	_eq(bool(mission_node.hero_node.active), true, "boss arrival: hero control is live after the cutscene")
	_check(not bool(mission_node._boss_defeat_cutscene_playing), "boss arrival: no defeat cutscene active")
	var boss_cine: Dictionary = boss0.get("cinematic", {}) if boss0.get("cinematic", {}) is Dictionary else {}
	_eq(bool(boss_cine.get("cutsceneActive", true)), false, "boss arrival: arrival cutscene finished")
	_eq(str(boss_cine.get("cutsceneState", "")), "unavailable", "boss arrival: cutscene state unavailable in headless")
	_eq(str(boss_cine.get("cinematicId", "")), "kael_intro", "boss arrival: cinematic id kael_intro stays as fallback data")
	_eq(str(boss_cine.get("cutsceneId", "")), "mission_2_boss_kael", "boss arrival: cutscene id mission_2_boss_kael from data")
	_eq(str(boss_cine.get("musicCue", "")), "boss_kael", "boss arrival: cutscene music cue boss_kael")
	_check(mission_node._boss_cutscene_debug().is_empty(), "boss arrival: video overlay freed")
	_eq(_events_of(dbg.get("bossEvents", []), "intro_started").size(), 1, "boss arrival: intro_started event logged once")
	var fin: Array = _events_of(dbg.get("bossEvents", []), "intro_finished")
	_eq(fin.size(), 1, "boss arrival: intro_finished event")
	_eq(bool(boss0.get("barVisible", false)), true, "boss arrival: boss bar visible after the cutscene")
	var hb: Dictionary = mission_node.hud_boss_state()
	_check(bool(hb.get("visible", false)), "boss arrival: boss bar shown")
	_eq(str(hb.get("name", "")), "GENERAL KAEL VORN", "boss bar: boss name")
	_near(float(hb.get("hpRatio", 0.0)), 1.0, 0.001, "boss bar: full HP after arrival")
	_check((hb.get("thresholds", []) as Array).size() >= 1, "boss bar: phase threshold marker")
	var bview: Dictionary = mission_node.enemy_views.get(KAEL_ID, {})
	_check(not bview.is_empty() and bool(bview.get("loaded", false)), "boss arrival: Kael sprite view loaded (kael_vorn_frames.tres)")
	if not bview.is_empty():
		var bnode = bview.get("node")
		_near(bnode.scale.x, 1.12, 0.001, "boss view: drawn at 1.12x actor scale")
		var frames: SpriteFrames = bnode.frames
		_check(frames != null, "boss view: Kael SpriteFrames loaded")
	var boss1: Dictionary = boss0
	_eq(str(boss1.get("phaseId", "")), "phase_1", "boss fight: starts in phase 1")
	_eq(str(dbg.get("currentSection", "")), "kael_courtyard", "boss fight: section 12 kael_courtyard active")
	_eq(int((dbg.get("stats", {}) as Dictionary).get("sectionsEntered", 0)), 12, "boss fight: all 12 sections entered")
	_check(str(mission_node.hud_objective_state().get("goal", "")) == "DEFEAT GENERAL KAEL VORN", "boss fight: objective names Kael from data (%s)" % str(mission_node.hud_objective_state().get("goal", "")))

	# --- Boss fight: let Kael act, then check phase 2 + reinforcements + death ---
	var casts_seen: Dictionary = {}
	var casts_last := int(mission_node.boss_state.get("casts", 0))
	var hero_damaged := false
	var prev_hp: float = mission_node.hero.stats.hp
	for i in 1000:
		await physics_frame
		var hp_now2: float = mission_node.hero.stats.hp
		if hp_now2 < prev_hp - 0.5:
			hero_damaged = true
		if mission_node.hero.downed:
			mission_node.hero.downed = false
			mission_node.hero.stats.hp = 3000.0
		if mission_node.hero.stats.hp < 1500.0:
			mission_node.hero.stats.hp = 3000.0
		prev_hp = mission_node.hero.stats.hp
		if int(mission_node.boss_state.get("casts", 0)) > casts_last:
			casts_last = int(mission_node.boss_state.get("casts", 0))
			casts_seen[str(mission_node.boss_state.get("last_attack_id", ""))] = true
		if casts_seen.size() >= 2 and hero_damaged:
			break
	_check(casts_seen.size() >= 1, "boss fight: Kael attacks the hero (%s)" % str(casts_seen.keys()))
	_check(hero_damaged, "boss fight: Kael's attacks damage the hero")
	for id in casts_seen.keys():
		_check(KAEL_SLOTS.has(str(id)), "boss fight phase 1: cast %s is a Kael attack" % str(id))
	var boss_c: Combatant = mission_node.boss_state["c"]
	_check(boss_c.buff_remaining("kael_iron_defence_buff") >= 0.0, "boss fight: Iron Defence buff readable on the boss")

	# Summons through the mission hook (cap + inside arena): 2 halberdiers + 1 crossbowman.
	var dbg_s0: Dictionary = mission_node.get_debug_state()
	var adds_before := int((dbg_s0.get("boss", {}) as Dictionary).get("addsSpawned", 0))
	mission_node.boss_state["summon_request"] = {}
	mission_node._boss_summon({"abilityId": "kael_commanding_shout", "summons": [{"enemyId": "merc_halberdier", "count": 2}, {"enemyId": "merc_crossbowman", "count": 1}]})
	await _wait_frames(2)
	dbg = mission_node.get_debug_state()
	var boss2: Dictionary = dbg.get("boss", {})
	_eq(int(boss2.get("addsSpawned", 0)), adds_before + 3, "boss summons: 3 reinforcements spawned (2 halberdiers + 1 crossbowman)")
	var adds_alive := 0
	var adds_in_arena := true
	for st in _alive_enemies(mission_node):
		if st == mission_node.boss_state:
			continue
		adds_alive += 1
		var ax: float = (st["c"] as Combatant).position.x
		if ax < 12500.0 or ax > 13600.0:
			adds_in_arena = false
	_check(adds_alive >= 3, "boss summons: reinforcements are alive on the field (%d adds)" % adds_alive)
	_check(adds_in_arena, "boss summons: adds spawn inside the arena bounds (12500..13600)")
	var add_logs_tail: String = str((mission_node.enemy_spawn_log[mission_node.enemy_spawn_log.size() - 1] as Dictionary).get("waveId", ""))
	_eq(add_logs_tail, "boss_adds", "boss summons: logged with waveId boss_adds")
	_check(_events_of(dbg.get("bossEvents", []), "reinforcements").size() >= 1, "boss summons: reinforcements event logged")
	# Cap: never more than 6 adds.
	mission_node._boss_summon({"abilityId": "kael_commanding_shout", "summons": [{"enemyId": "merc_halberdier", "count": 4}]})
	await _wait_frames(2)
	_check(int((mission_node.get_debug_state().get("boss", {}) as Dictionary).get("addsSpawned", 0)) <= 6, "boss summons: never more than 6 adds")

	# --- Phase 2: enraged at <= 50% HP ---
	_keep_hero_alive(mission_node)
	var hp_max := boss_c.stats.max_hp()
	boss_c.stats.hp = hp_max * 0.49
	_keep_hero_alive(mission_node)
	await _wait_physics(6)
	_keep_hero_alive(mission_node)
	dbg = mission_node.get_debug_state()
	var boss_p2: Dictionary = dbg.get("boss", {})
	_eq(str(boss_p2.get("phaseId", "")), "phase_2", "phase 2: Kael enters phase_2 at <= 50% HP")
	_check(int(boss_p2.get("phaseChanges", 0)) >= 1, "phase 2: phase change counted")
	_eq(_events_of(dbg.get("bossEvents", []), "phase_changed").size(), 1, "phase 2: phase_changed event logged once")
	_check(str(mission_node.hud.toast_text).find("KAEL VORN: IRON WARLORD") >= 0, "phase 2: enter toast from data (%s)" % str(mission_node.hud.toast_text))
	# kill the adds to keep the death phase clean
	for st in _alive_enemies(mission_node):
		if st != mission_node.boss_state:
			_keep_hero_alive(mission_node)
			_kill_enemy(mission_node, st)
	await _wait_physics(3)
	_keep_hero_alive(mission_node)
	# phase never returns to phase_1
	boss_c.stats.hp = hp_max * 0.8
	await _wait_physics(2)
	_eq(str((mission_node.get_debug_state().get("boss", {}) as Dictionary).get("phaseId", "")), "phase_2", "phase 2: never goes back to phase 1")
	boss_c.stats.hp = hp_max * 0.49
	await _wait_physics(2)

	# --- Boss death: 3.8 s death sequence, victory cue, win rule needs all 4 prisoners ---
	var spawns_before: int = mission_node.enemy_spawn_log.size()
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
	_eq(str(dbg.get("musicCue", "")), "mission_2_victory", "death: victory music cue from Mission 2 data")
	_check(_music_logged(dbg, "mission_2_victory"), "death: mission_2_victory logged")
	_eq(_events_of(dbg.get("bossEvents", []), "boss_defeated").size(), 1, "death: boss_defeated event logged")
	_eq(_alive_enemies(mission_node).size(), 0, "death: no enemies alive")
	_eq(str(mission_node.enemy_views.get(KAEL_ID, {}).get("anim", "")), "die", "death: Kael sprite plays the die animation")
	_eq(str(dbg.get("overlay", "")), "none", "death: victory sequence plays before the Mission Success screen")
	var dcut_dbg: Dictionary = boss5.get("defeatCutscene", {}) if boss5.get("defeatCutscene", {}) is Dictionary else {}
	_eq(str(dcut_dbg.get("id", "")), "mission_2_boss_defeat", "death: defeat cutscene id from data")
	_check(not bool(dcut_dbg.get("active", true)), "death: defeat cutscene finished (video closed in headless)")
	_eq(str(dcut_dbg.get("state", "")), "unavailable", "death: defeat cutscene state unavailable in headless")
	_eq(_events_of(dbg.get("bossEvents", []), "defeat_cutscene_started").size(), 1, "death: defeat_cutscene_started event logged")
	_eq(_events_of(dbg.get("bossEvents", []), "defeat_cutscene_ended").size(), 1, "death: defeat_cutscene_ended event logged")
	_check(mission_node._boss_cutscene_debug().is_empty(), "death: defeat video overlay freed")
	_near(float(boss5.get("deathLeft", 9.0)), 0.0, 0.01, "death: death timer cleared after the defeat video closes in headless")
	_check(str(mission_node.hud.toast_text).find("RESCUE THE REMAINING CIVILIANS TO WIN") >= 0, "death: win-rule hint toast after the defeat video closes with 3/4 prisoners (%s)" % str(mission_node.hud.toast_text))
	var hb6: Dictionary = mission_node.hud_boss_state()
	_check(bool(hb6.get("visible", false)) and str(hb6.get("stateLabel", "")) == "DEFEATED", "death: boss bar shows DEFEATED during the death sequence")
	_check(str(boss5.get("clueTitle", "")) == "A SEALED LETTER", "death: clue title A SEALED LETTER from data")
	_check(str(boss5.get("clueLine", "")).find("crypts") >= 0, "death: clue line points to the crypts (%s)" % str(boss5.get("clueLine", "")))
	_eq(mission_node.enemy_spawn_log.size(), spawns_before, "death: no new enemies spawn during the death sequence")
	await _wait_physics(240)
	_keep_hero_alive(mission_node)
	dbg = mission_node.get_debug_state()
	_eq(mission_node.civilian_mgr.rescued_count(), 3, "win rule: 3/4 prisoners rescued when Kael dies")
	_eq(str(dbg.get("overlay", "")), "none", "win rule: boss dead with 3/4 prisoners does not end the mission")
	_eq(str(mission_node.hud_objective_state().get("goal", "")), "RESCUE THE REMAINING CIVILIANS", "win rule: objective asks for the missing prisoners")
	_force_rescue(mission_node, "civ_prisoner_2")
	await _wait_physics(3)
	_eq(mission_node.civilian_mgr.rescued_count(), 4, "win rule: all 4 prisoners rescued")
	var success: bool = await _wait_until(func() -> bool: return str(mission_node.get_debug_state().get("overlay", "")) == "success", 180)
	_check(success, "victory: Mission Success screen appears once Kael is dead and all 4 prisoners are rescued")
	dbg = mission_node.get_debug_state()
	var ob: Dictionary = dbg.get("overlayButtons", {})
	_check(ob.has("next"), "success: Next Mission button shown")
	_check(ob.has("replay"), "success: Replay Mission button shown")
	_check(ob.has("menu"), "success: Return to Main Menu button shown")
	_eq(str((ob.get("next", {}) as Dictionary).get("text", "")), "NEXT MISSION", "success: Next Mission button label")
	var stats_v: Dictionary = dbg.get("stats", {})
	_eq(bool(stats_v.get("bossDefeated", false)), true, "success: stats bossDefeated true")
	_check(int(stats_v.get("banditsDefeated", 0)) >= 62, "success: stats banditsDefeated (%d)" % int(stats_v.get("banditsDefeated", 0)))
	_eq(int(stats_v.get("civiliansRescued", 0)), 4, "success: stats civiliansRescued 4")
	_eq(int(stats_v.get("sectionsEntered", 0)), 12, "success: stats sectionsEntered 12")
	_check(float(stats_v.get("durationSeconds", 0.0)) > 0.0, "success: stats durationSeconds recorded (%.1f s)" % float(stats_v.get("durationSeconds", 0.0)))
	_check(int(stats_v.get("completionCount", 0)) >= 1, "success: completion count stored in stats")
	_check(mission_node.progression.is_completed(M2_ID), "success: progression manager recorded the Mission 2 completion")
	_eq(mission_node.progression.completion_count(M2_ID), 1, "success: Mission 2 completion stored once")
	_check(_events_of(dbg.get("progressionEvents", []), "mission_success").size() == 1, "success: mission_success progression event")
	_eq(mission_node._boss_defeated_label(), "GENERAL KAEL VORN, THE IRON WARLORD", "success: boss defeated line from Mission 2 data")
	_eq(str(((mission_node.mission.get("completion", {}) as Dictionary)).get("title", "")).to_upper(), "MISSION SUCCESS", "success: completion title MISSION SUCCESS")
	_eq(bool(mission_node.hud_boss_state().get("visible", true)), false, "success: boss bar hidden behind the overlay")
	_eq(bool(mission_node.hero_node.active), false, "success: hero input disabled on the success screen")

	# --- Next Mission on Mission 2 -> Mission 3 (The Forgotten Graveyard) ---
	var nav: Array = []
	mission_node.navigate.connect(func(screen_name: String, payload: Dictionary) -> void:
		nav.append({"screen": screen_name, "payload": payload})
	)
	mission_node._on_next_mission_pressed()
	await _wait_frames(3)
	dbg = mission_node.get_debug_state()
	_eq(nav.size(), 1, "next: Next Mission emits navigate once for Mission 3")
	if nav.size() == 1:
		_eq(str((nav[0] as Dictionary).get("screen", "")), "mission", "next: navigate target screen 'mission'")
		var npay: Dictionary = (nav[0] as Dictionary).get("payload", {}) if (nav[0] as Dictionary).get("payload", {}) is Dictionary else {}
		_eq(str(npay.get("missionId", "")), M3_ID, "next: payload carries mission_3_forgotten_graveyard")
		_eq(str(npay.get("heroId", "")), "archer", "next: payload keeps the hero")
	var pe: Array = _events_of(dbg.get("progressionEvents", []), "next_pressed")
	_eq(pe.size(), 1, "next: next_pressed logged once")
	_eq(str((pe[0] as Dictionary).get("nextMissionId", "")) if pe.size() > 0 else "", M3_ID, "next: next_pressed carries Mission 3 id")
	_eq(_events_of(dbg.get("progressionEvents", []), "coming_soon").size(), 0, "next: no coming_soon event after Mission 2")
	_eq(str(dbg.get("overlay", "")), "success", "next: the success overlay stays up until the app switches screens")

	# --- Replay Mission: full reset (hazards included) ---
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
	_check(all_closed, "replay: all 10 containers closed again")
	_eq(mission_node.pickups.size(), 0, "replay: pickups cleared")
	_eq(int((dbg.get("stats", {}) as Dictionary).get("bossDefeated", 0)), 0, "replay: stats reset")
	_eq(str(_civ_dbg(dbg, "civ_prisoner_1").get("state", "")), "tied", "replay: civ_prisoner_1 tied again")
	_eq(str(_civ_dbg(dbg, "civ_prisoner_3").get("state", "")), "tied", "replay: civ_prisoner_3 tied again")
	_eq((dbg.get("hazards", []) as Array).size(), 3, "replay: 3 hazard lanes rebuilt")
	var hz_r: Dictionary = _hazard_dbg(dbg, HAZARD_ID)
	_eq(int(hz_r.get("hits", -1)), 0, "replay: hazard hits reset")
	_eq(int(hz_r.get("volleys", -1)), 0, "replay: hazard volleys reset")
	_eq((dbg.get("hazardEvents", []) as Array).size(), 0, "replay: hazard event log reset")
	_eq(str(dbg.get("currentSection", "")), "fortress_road", "replay: back to section 1 fortress_road")
	_check(absf(mission_node.hero.position.x - float(mission_node.get_debug_state().get("mission", {}).get("spawnX", 96.0))) < 1.0, "replay: hero back at the start")
	_eq(str(dbg.get("musicCue", "")), "", "replay: music hook reset (waits for the new run)")
	_eq(bool(mission_node.hero_node.active), true, "replay: hero controllable again")
	_eq(mission_node.hud_title(), "MISSION 2 - BLACKTHORN FORTRESS", "replay: HUD title still Mission 2")

	keep_alive_node = null
	mission_node.queue_free()
	await _wait_frames(3)
	MissionProgression.reset_completions()
	if had_profile:
		var tmp_abs := ProjectSettings.globalize_path("user://test_mission2_profile.json")
		if FileAccess.file_exists("user://test_mission2_profile.json"):
			DirAccess.remove_absolute(tmp_abs)
		prof.call("set_storage_path", "user://profile.json")


# ---------------------------------------------------------------------------
# D. Mission 1 -> Next Mission -> Mission 2
# ---------------------------------------------------------------------------

func _section_next_mission_flow() -> void:
	section_name = "next_mission"
	MissionProgression.reset_completions()
	var prof: Node = root.get_node_or_null("Profile")
	var had_profile := prof != null
	if had_profile:
		prof.call("set_storage_path", "user://test_mission2_profile.json")
		prof.call("reset_profile")
	var hero := _hero_def("archer")
	var hero_name := str(hero.get("name", "Archer"))
	var m1 = load("res://src/mission/mission.gd").new()
	m1.setup({
		"mode": "solo", "heroId": "archer", "heroName": hero_name,
		"missionId": M1_ID, "missionName": "Bandit Territory", "cutsceneDone": true,
		"players": [{"slot": 0, "name": "PLAYER 1", "heroId": "archer", "heroName": hero_name}],
	})
	root.add_child(m1)
	keep_alive_node = m1
	await _wait_frames(4)
	var dbg: Dictionary = m1.get_debug_state()
	_eq(str((dbg.get("mission", {}) as Dictionary).get("id", "")), M1_ID, "M1: Mission 1 node loaded (data-driven strings intact)")
	_check(m1.hud_title().find("MISSION 1 - BANDIT TERRITORY") >= 0, "M1: HUD title unchanged (%s)" % m1.hud_title())
	_eq(str(m1.hud_objective_state().get("goal", "")), "ADVANCE ALONG THE BANDIT ROAD", "M1: first objective unchanged")
	_eq(m1._ambience(), "forest", "M1: ambience still forest")
	# Shortcut to a win: all 4 villagers freed, jump to the boss trigger.
	for cid in ["civ_forest_1", "civ_camp_2", "civ_bridge_3", "civ_bridge_4"]:
		_force_rescue(m1, cid)
	_eq(m1.civilian_mgr.rescued_count(), 4, "M1: 4 villagers rescued (shortcut)")
	_tp(m1, 13740.0)
	_keep_hero_alive(m1)
	# M1 has a boss arrival video: in a headless run the video overlay closes at
	# once ("unavailable") and the fight starts (no 5.4 s in-engine intro).
	var fight0: bool = await _wait_until(func() -> bool: return not m1.boss.is_empty() and str(m1.boss.get("phase", "")) == "fight", 40)
	_check(fight0, "M1: boss fight starts at the hall threshold (arrival video closes at once in headless)")
	if bool(m1._cine.get("cutsceneActive", false)):
		# Real display run: end the video through the normal handler.
		m1._on_boss_cutscene_finished("skipped")
	await _wait_physics(3)
	dbg = m1.get_debug_state()
	_eq(str((dbg.get("boss", {}) as Dictionary).get("phase", "")), "fight", "M1: boss fight starts after the arrival cutscene")
	_check(str(m1.hud.toast_text).find("THE BANDIT CAPTAIN AWAITS") >= 0 or _events_of(dbg.get("bossEvents", []), "intro_started").size() == 1, "M1: Rusk intro uses the data-driven await toast")
	var boss_c: Combatant = m1.boss_state["c"]
	_keep_hero_alive(m1)
	boss_c.invulnerable = false
	boss_c.take_damage(m1.hero.stats.snapshot(), {"id": "test_kill", "name": "Test Kill", "baseDamage": 99999.0, "damageScale": 1.0}, {"source_id": m1.hero.id, "allow_crit": false})
	await _wait_physics(4)
	_keep_hero_alive(m1)
	dbg = m1.get_debug_state()
	_eq(str((dbg.get("boss", {}) as Dictionary).get("phase", "")), "dead", "M1: Rusk defeated")
	if m1._boss_defeat_cutscene_playing:
		m1._on_boss_cutscene_finished("skipped")
		await _wait_physics(2)
	var success: bool = await _wait_until(func() -> bool: return str(m1.get_debug_state().get("overlay", "")) == "success", 180)
	_check(success, "M1: Mission Success overlay appears")
	var nav: Array = []
	m1.navigate.connect(func(screen_name: String, payload: Dictionary) -> void:
		nav.append({"screen": screen_name, "payload": payload})
	)
	m1._on_next_mission_pressed()
	await _wait_frames(3)
	dbg = m1.get_debug_state()
	_eq(nav.size(), 1, "M1 next: Next Mission emits navigate once")
	if nav.size() == 1:
		_eq(str((nav[0] as Dictionary).get("screen", "")), "mission", "M1 next: navigate target screen 'mission'")
		var payload: Dictionary = ((nav[0] as Dictionary).get("payload", {}) as Dictionary).duplicate(true)
		_eq(str(payload.get("missionId", "")), M2_ID, "M1 next: payload carries mission_2_blackthorn_fortress")
		_eq(str(payload.get("heroId", "")), "archer", "M1 next: payload keeps the hero")
		_check(payload.has("players"), "M1 next: payload keeps the party")
		var pe: Array = _events_of(dbg.get("progressionEvents", []), "next_pressed")
		_eq(pe.size(), 1, "M1 next: next_pressed logged once")
		_eq(str((pe[0] as Dictionary).get("nextMissionId", "")) if pe.size() > 0 else "", M2_ID, "M1 next: next_pressed carries Mission 2 id")
		_eq(_events_of(dbg.get("progressionEvents", []), "coming_soon").size(), 0, "M1 next: no coming_soon event for Mission 1 any more")
		_eq(str(m1.get_debug_state().get("overlay", "")), "success", "M1 next: the success overlay stays up until the app switches screens")
		# The app routes the payload to a new mission screen with mode solo. Mission 2
		# now has a pre-mission cutscene video (mission_2_intro): BEGIN opens the
		# cutscene screen, and the app then opens the mission with cutsceneDone.
		payload["mode"] = "solo"
		keep_alive_node = null
		m1.queue_free()
		await _wait_frames(3)
		var m2 = load("res://src/mission/mission.gd").new()
		m2.setup(payload)
		root.add_child(m2)
		keep_alive_node = m2
		await _wait_frames(4)
		var dbg2: Dictionary = m2.get_debug_state()
		_eq(str((dbg2.get("mission", {}) as Dictionary).get("id", "")), M2_ID, "M2 node: loaded from the Next Mission payload")
		_eq(str((dbg2.get("encounter", {}) as Dictionary).get("id", "")), M2_ENCOUNTER, "M2 node: full Mission 2 encounter selected")
		_eq(m2.hud_title(), "MISSION 2 - BLACKTHORN FORTRESS", "M2 node: HUD title is Mission 2")
		_eq(str(dbg2.get("overlay", "")), "none", "M2 node: no overlay")
		_eq(bool((dbg2.get("story", {}) as Dictionary).get("active", false)), false, "M2 node: story card waits for BEGIN")
		var nav2: Array = []
		m2.navigate.connect(func(screen_name: String, pl: Dictionary) -> void:
			nav2.append({"screen": screen_name, "payload": pl})
		)
		m2._begin_mission()
		await _wait_frames(3)
		_eq(nav2.size(), 1, "M2 node: BEGIN navigates to the pre-mission cutscene (one navigation)")
		if nav2.size() == 1:
			_eq(str((nav2[0] as Dictionary).get("screen", "")), "cutscene", "M2 node: BEGIN opens the cutscene screen")
			var cpay: Dictionary = (nav2[0] as Dictionary).get("payload", {}) if (nav2[0] as Dictionary).get("payload", {}) is Dictionary else {}
			var ccut: Dictionary = cpay.get("cutscene", {}) if cpay.get("cutscene", {}) is Dictionary else {}
			_eq(str(ccut.get("id", "")), "mission_2_intro", "M2 node: cutscene payload carries mission_2_intro from data")
			_eq(str(ccut.get("video", "")), "res://assets/video/mission_2_intro.ogv", "M2 node: cutscene payload carries the Mission 2 intro video")
			_eq(str(cpay.get("missionId", "")), M2_ID, "M2 node: cutscene payload keeps the mission id")
			_eq(str(cpay.get("next", "")), "mission", "M2 node: cutscene returns to the mission screen")
			_eq(str(cpay.get("context", "")), "solo", "M2 node: cutscene context solo")
			var npay: Dictionary = cpay.get("nextPayload", {}) if cpay.get("nextPayload", {}) is Dictionary else {}
			_check(bool(npay.get("cutsceneDone", false)), "M2 node: cutscene nextPayload carries cutsceneDone: true")
			_eq(str(npay.get("missionId", "")), M2_ID, "M2 node: cutscene nextPayload keeps the mission id")
			dbg2 = m2.get_debug_state()
			_eq(bool(dbg2.get("briefing", false)), true, "M2 node: briefing stays up while the cutscene is requested")
			_check(not bool((dbg2.get("story", {}) as Dictionary).get("active", true)), "M2 node: no story card before the cutscene plays")
			_eq(str(dbg2.get("musicCue", "")), "", "M2 node: mission music does not start before the cutscene")
			# Back from the cutscene: the app opens the mission with cutsceneDone;
			# the mission starts at once (no briefing, no section 1 story card).
			npay["mode"] = "solo"
			keep_alive_node = null
			m2.queue_free()
			await _wait_frames(3)
			var m2b = load("res://src/mission/mission.gd").new()
			m2b.setup(npay)
			root.add_child(m2b)
			keep_alive_node = m2b
			await _wait_frames(4)
			dbg2 = m2b.get_debug_state()
			_eq(str((dbg2.get("mission", {}) as Dictionary).get("id", "")), M2_ID, "M2 node: mission loads after the cutscene")
			_eq(bool((dbg2.get("story", {}) as Dictionary).get("active", true)), false, "M2 node: no story card after the pre-mission cutscene (cutsceneDone)")
			_eq(bool(m2b.hero_node.active), true, "M2 node: hero active right after the cutscene")
			_eq(m2b._player_locked(), false, "M2 node: input unlocked right after the cutscene")
			_eq(str(dbg2.get("currentSection", "")), "fortress_road", "M2 node: section 1 fortress_road active after the cutscene")
			_eq(str(dbg2.get("musicCue", "")), "mission_2_explore", "M2 node: exploration cue set after the cutscene")
			keep_alive_node = null
			m2b.queue_free()
			await _wait_frames(3)
	MissionProgression.reset_completions()
	if had_profile:
		var tmp_abs := ProjectSettings.globalize_path("user://test_mission2_profile.json")
		if FileAccess.file_exists("user://test_mission2_profile.json"):
			DirAccess.remove_absolute(tmp_abs)
		prof.call("set_storage_path", "user://profile.json")
