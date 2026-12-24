extends SceneTree
##
## Mission 3 headless test: The Forgotten Graveyard.
##   A. Data + progression (missions.json, enemies.json, encounters.json, nextMissionId chain)
##   B. Undead enemies (skeleton_warrior, bone_archer) and Vespera boss AI lab
##      (6 attacks, minPhase 2 gates, Skeleton Summoning / Undead Army summons,
##      phase 2 at 50% HP)
##   C. Full Mission 3 scene: data-driven text, graveyard theme, 16 undead waves + boss,
##      grave-fire hazard lanes (warning -> burn -> hit / dodge / knockback / reset),
##      captured scholar rescue, Vespera arrival video cutscene (headless: closes at
##      once), reinforcements, phase 2, death + defeat video cutscene, win rule,
##      MISSION SUCCESS, Next Mission -> MORE MISSIONS COMING SOON, replay reset
##   D. Mission 2 -> Next Mission -> Mission 3 (payload, pre-mission cutscene
##      mission_3_intro, return with cutsceneDone -> hero control)
##
## Mission 3 has three cutscene videos: mission_3_intro (BEGIN -> cutscene screen),
## mission_3_boss_vespera (arrival) and mission_3_boss_defeat (defeat). The
## in-engine vespera_intro and 3.8 s death clue stay in data as fallbacks.
##

const EngineScript = preload("res://src/combat/combat_engine.gd")
const RulesScript = preload("res://src/combat/combat_rules.gd")
const CombatantScript = preload("res://src/combat/combatant.gd")
const EnemyAIScript = preload("res://src/combat/enemy_ai.gd")

const GROUND := 320.0
const DT := 0.02
const M2_ID := "mission_2_blackthorn_fortress"
const M3_ID := "mission_3_forgotten_graveyard"
const M3_ENCOUNTER := "m3_forgotten_graveyard"
const M3_SLICE := "m3_graveyard_slice"
const VESPERA_ID := "boss_vespera"
const VESPERA_SLOTS := {
	"vespera_skeleton_summoning": 0, "vespera_bone_storm": 1, "vespera_soul_drain": 2,
	"vespera_grave_eruption": 3, "vespera_undead_army": 4, "vespera_death_nova": 5,
}
const M3_SECTION_IDS := [
	"graveyard_gate", "ashen_road", "grave_mist", "broken_statues", "hallowed_crypt", "catacombs",
	"green_flames", "tomb_of_scribes", "grave_procession", "undead_court", "necromancers_spire", "vespera_crypt",
]
const HAZARD_ID := "grave_mist_fire"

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
	print("MISSION 3 TEST: %d passed, %d failed" % [passed, failed])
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
	_eq(missions.size(), 3, "missions.json: 3 configured missions (Mission 1 + Mission 2 + Mission 3)")
	var m2: Dictionary = _mission_def(M2_ID)
	var m3: Dictionary = _mission_def(M3_ID)
	_check(not m3.is_empty(), "missions.json: mission_3_forgotten_graveyard exists")
	_eq(str(m2.get("nextMissionId", "")), M3_ID, "Mission 2 nextMissionId -> Mission 3")
	_check(m3.get("nextMissionId") == null, "Mission 3 is the last mission (nextMissionId null)")
	_eq(int(m3.get("order", 0)), 3, "Mission 3 order 3")
	_eq(str(m3.get("chapter", "")), "Mission 3", "Mission 3 chapter")
	_eq(str(m3.get("name", "")), "The Forgotten Graveyard", "Mission 3 name")
	_eq(str(m3.get("encounterId", "")), M3_SLICE, "Mission 3 online slice encounter")
	_eq(str(m3.get("environmentTheme", "")), "forgotten_graveyard", "Mission 3 theme forgotten_graveyard")
	_eq(str(m3.get("enemyPlural", "")), "UNDEAD", "Mission 3 enemy plural UNDEAD")
	_eq(str(m3.get("advanceGoal", "")), "PUSH DEEPER INTO THE BURIAL CITY", "Mission 3 advance goal")
	_eq(str(m3.get("clearGoal", "")), "CLEAR THE UNDEAD IN THIS AREA", "Mission 3 clear goal")
	var music: Dictionary = m3.get("music", {})
	_eq(str(music.get("exploration", "")), "mission_3_explore", "music exploration mission_3_explore")
	_eq(str(music.get("combat", "")), "mission_3_combat", "music combat mission_3_combat")
	_eq(str(music.get("boss", "")), "boss_vespera", "music boss boss_vespera")
	_eq(str(music.get("victory", "")), "mission_3_victory", "music victory mission_3_victory")
	_eq(str(music.get("ambience", "")), "hall", "music ambience hall")
	var m3cut: Dictionary = m3.get("cutscene", {}) if m3.get("cutscene", {}) is Dictionary else {}
	_eq(str(m3cut.get("id", "")), "mission_3_intro", "Mission 3 cutscene id mission_3_intro")
	_eq(str(m3cut.get("video", "")), "res://assets/video/mission_3_intro.ogv", "Mission 3 cutscene video path")
	_eq(bool(m3cut.get("skippable", false)), true, "Mission 3 intro cutscene is skippable")
	_near(float(m3cut.get("durationSeconds", 0.0)), 53.0, 0.01, "Mission 3 intro cutscene duration 53 s")
	_eq(str(m3.get("storyCard", {}).get("headline", "")), "INTO THE FORGOTTEN GRAVEYARD", "story card headline from data")
	_eq((m3.get("storyCard", {}).get("roadAhead", []) as Array).size(), 4, "story card road ahead lines")
	_eq((m3.get("briefingCard", {}).get("summary", []) as Array).size(), 3, "briefing card lines")
	var sec_ids: Array = []
	var target_sum := 0
	for s in m3.get("sections", []):
		sec_ids.append(str((s as Dictionary).get("id", "")))
		target_sum += int((s as Dictionary).get("targetSeconds", 0))
	_eq(sec_ids, M3_SECTION_IDS, "Mission 3 sections in order (12)")
	_eq(target_sum, 1025, "Mission 3 target seconds sum 1025")
	var boss_m: Dictionary = m3.get("boss", {})
	_eq(str(boss_m.get("enemyId", "")), "vespera", "mission boss enemyId vespera")
	_eq(str(boss_m.get("sectionId", "")), "vespera_crypt", "mission boss sectionId vespera_crypt")
	_eq(str(boss_m.get("introCinematicId", "")), "vespera_intro", "mission boss introCinematicId vespera_intro")
	_eq((m3.get("civilians", []) as Array).size(), 4, "Mission 3 has 4 captured scholars")
	var civ_ids: Array = []
	for cv in m3.get("civilians", []):
		civ_ids.append(str((cv as Dictionary).get("id", "")))
	_eq(civ_ids, ["civ_scholar_1", "civ_scholar_2", "civ_scholar_3", "civ_scholar_4"], "scholar civilian ids")
	var comp: Dictionary = m3.get("completion", {})
	_eq(str(comp.get("bossDefeated", "")), "Vespera, the Necromancer Queen", "completion bossDefeated from data")
	_check(str(comp.get("summary", "")).find("Temple of Mirrors") >= 0, "completion summary hooks the Temple of Mirrors (Mission 4)")

	# Undead faction + enemies.
	var faction: Dictionary = {}
	for f in enemies_data.get("factions", []):
		if f is Dictionary and str((f as Dictionary).get("id", "")) == "undead":
			faction = f
	_check(not faction.is_empty(), "enemies.json: undead faction exists")
	var sk: Dictionary = _enemy_def("skeleton_warrior")
	var ar: Dictionary = _enemy_def("bone_archer")
	var ves: Dictionary = _enemy_def("vespera")
	_eq(str(sk.get("factionId", "")), "undead", "skeleton_warrior faction undead")
	_eq(str(sk.get("tier", "")), "regular", "skeleton_warrior regular")
	_eq(str((sk.get("ai", {}) as Dictionary).get("profile", "")), "heavy_melee", "skeleton_warrior AI heavy_melee")
	_eq((sk.get("attacks", []) as Array).size(), 2, "skeleton_warrior has 2 attacks")
	_eq(str((sk.get("attacks", []) as Array)[0].get("kind", "")), "melee_arc", "skeleton_slash melee_arc")
	_eq(str((sk.get("attacks", []) as Array)[1].get("kind", "")), "aoe_self", "skeleton_cleave aoe_self")
	_eq(str(ar.get("factionId", "")), "undead", "bone_archer faction undead")
	_eq(str((ar.get("ai", {}) as Dictionary).get("profile", "")), "ranged_kiter", "bone_archer AI ranged_kiter")
	_eq(str((ar.get("attacks", []) as Array)[0].get("kind", "")), "projectile", "bone_shard projectile")
	_eq(str(ves.get("tier", "")), "boss", "vespera is a boss")
	_eq(str(ves.get("name", "")), "Vespera, the Necromancer Queen", "vespera name")
	var ves_atk: Array = ves.get("attacks", [])
	_eq(ves_atk.size(), 6, "vespera has 6 attacks")
	var kinds: Dictionary = {}
	var summons_by_id: Dictionary = {}
	for a in ves_atk:
		var ad: Dictionary = a
		kinds[str(ad.get("id", ""))] = str(ad.get("kind", ""))
		if str(ad.get("kind", "")) == "summon_allies":
			summons_by_id[str(ad.get("id", ""))] = ad
	_eq(str(kinds.get("vespera_skeleton_summoning", "")), "summon_allies", "vespera_skeleton_summoning summon_allies")
	_eq(str(kinds.get("vespera_bone_storm", "")), "projectile", "vespera_bone_storm projectile")
	_eq(str(kinds.get("vespera_soul_drain", "")), "melee_arc", "vespera_soul_drain melee_arc")
	_eq(str(kinds.get("vespera_grave_eruption", "")), "aoe_self", "vespera_grave_eruption aoe_self")
	_eq(str(kinds.get("vespera_undead_army", "")), "summon_allies", "vespera_undead_army summon_allies")
	_eq(str(kinds.get("vespera_death_nova", "")), "aoe_self", "vespera_death_nova aoe_self")
	var sum1: Dictionary = summons_by_id.get("vespera_skeleton_summoning", {})
	var sum2: Dictionary = summons_by_id.get("vespera_undead_army", {})
	_eq(int(sum1.get("maxUses", 0)), 2, "skeleton summoning maxUses 2")
	_eq(int(sum1.get("maxActiveAllies", 0)), 4, "skeleton summoning maxActiveAllies 4")
	_eq((sum1.get("summons", []) as Array).size(), 1, "skeleton summoning has one summon entry")
	_eq(str((sum1.get("summons", []) as Array)[0].get("enemyId", "")), "skeleton_warrior", "skeleton summoning raises skeleton_warrior")
	_eq(int((sum1.get("summons", []) as Array)[0].get("count", 0)), 2, "skeleton summoning raises 2 skeleton_warrior")
	_eq(int(sum2.get("minPhase", 0)), 2, "undead army minPhase 2")
	_eq(int(sum2.get("maxUses", 0)), 1, "undead army maxUses 1")
	_eq(int(sum2.get("maxActiveAllies", 0)), 5, "undead army maxActiveAllies 5")
	_eq((sum2.get("summons", []) as Array).size(), 2, "undead army has two summon entries")
	_eq(str((sum2.get("summons", []) as Array)[0].get("enemyId", "")), "skeleton_warrior", "undead army raises skeleton_warrior")
	_eq(arr_int((sum2.get("summons", []) as Array)[0].get("count", 0)), 2, "undead army raises 2 skeleton_warrior")
	_eq(str((sum2.get("summons", []) as Array)[1].get("enemyId", "")), "bone_archer", "undead army raises bone_archer")
	_eq(arr_int((sum2.get("summons", []) as Array)[1].get("count", 0)), 2, "undead army raises 2 bone_archer")
	var death_nova: Dictionary = {}
	for a in ves_atk:
		if str((a as Dictionary).get("id", "")) == "vespera_death_nova":
			death_nova = a
	_eq(int(death_nova.get("minPhase", 0)), 2, "death nova minPhase 2")
	var phases: Array = ves.get("phases", [])
	_eq(phases.size(), 2, "vespera has 2 phases")
	_eq(int((phases[1] as Dictionary).get("hpAtOrBelowPercent", 0)), 50, "vespera phase 2 at 50% HP")
	_eq(str((phases[1] as Dictionary).get("enterToast", "")), "VESPERA: NECROMANCER QUEEN", "vespera phase 2 enter toast")
	var bdef: Dictionary = ves.get("boss", {})
	var introb: Dictionary = bdef.get("intro", {})
	_eq(str(introb.get("cinematicId", "")), "vespera_intro", "vespera intro cinematicId")
	_eq(str(introb.get("name", "")), "VESPERA, THE NECROMANCER QUEEN", "vespera intro name plate")
	_eq(str(introb.get("title", "")), "MISTRESS OF THE FORGOTTEN GRAVEYARD", "vespera intro title")
	_eq(str(introb.get("awaitToast", "")), "VESPERA AWAITS", "vespera await toast")
	_eq(str(introb.get("musicCue", "")), "boss_vespera", "vespera intro musicCue")
	var deathb: Dictionary = bdef.get("death", {})
	_eq(str(deathb.get("clueTitle", "")), "AN ANCIENT TABLET", "vespera death clue title")
	_check(str(deathb.get("clueLine", "")).find("Temple of Mirrors") >= 0, "vespera death clue points to the Temple of Mirrors")

	# Full encounter + slice.
	var enc: Dictionary = _encounter(M3_ENCOUNTER)
	_check(not enc.is_empty(), "encounters.json: m3_forgotten_graveyard exists")
	_eq(str(enc.get("missionId", "")), M3_ID, "full encounter missionId")
	_eq(str(enc.get("layout", "")), "full", "full encounter layout full")
	_eq(bool(enc.get("default", false)), true, "full encounter default true")
	_eq(int(enc.get("width", 0)), 13600, "full encounter width 13600")
	_near(float(enc.get("enemyHpScale", 0.0)), 1.8, 0.001, "full encounter enemyHpScale 1.8")
	var esecs: Array = enc.get("sections", [])
	_eq(esecs.size(), 12, "full encounter has 12 sections")
	var esec_ids: Array = []
	for s in esecs:
		esec_ids.append(str((s as Dictionary).get("id", "")))
	_eq(esec_ids, M3_SECTION_IDS, "full encounter section ids in order")
	var waves: Array = enc.get("waves", [])
	_eq(waves.size(), 17, "full encounter has 17 waves")
	var regular := 0
	var spawn_total := 0
	var sk_n := 0
	var ar_n := 0
	for w in waves:
		var wd: Dictionary = w
		if str(wd.get("trigger", "")) == "boss_intro":
			continue
		regular += 1
		for sp in wd.get("spawns", []):
			spawn_total += 1
			if str((sp as Dictionary).get("enemyId", "")) == "skeleton_warrior":
				sk_n += 1
			elif str((sp as Dictionary).get("enemyId", "")) == "bone_archer":
				ar_n += 1
	_eq(regular, 16, "full encounter has 16 regular waves")
	_eq(spawn_total, 62, "full encounter has 62 regular spawns")
	_eq(sk_n, 36, "full encounter: 36 skeleton_warrior spawns")
	_eq(ar_n, 26, "full encounter: 26 bone_archer spawns")
	var boss_wave: Dictionary = waves[16]
	_eq(str(boss_wave.get("trigger", "")), "boss_intro", "wave 17 is the boss wave")
	_eq(int(boss_wave.get("triggerX", 0)), 12560, "boss triggerX 12560")
	_eq(str((boss_wave.get("spawns", []) as Array)[0].get("enemyId", "")), "vespera", "boss wave spawns vespera")
	var eboss: Dictionary = enc.get("boss", {})
	_eq(str(eboss.get("enemyId", "")), "vespera", "encounter boss enemyId vespera")
	_eq(int(eboss.get("arenaX0", 0)), 12500, "arenaX0 12500")
	_eq(int(eboss.get("arenaX1", 0)), 13600, "arenaX1 13600")
	_eq(int(eboss.get("spawnX", 0)), 13160, "boss spawnX 13160")
	var bcut: Dictionary = eboss.get("cutscene", {}) if eboss.get("cutscene", {}) is Dictionary else {}
	_eq(str(bcut.get("id", "")), "mission_3_boss_vespera", "m3 boss arrival cutscene id mission_3_boss_vespera")
	_eq(str(bcut.get("video", "")), "res://assets/video/mission_3_boss_vespera.ogv", "m3 boss arrival cutscene video path")
	_eq(bool(bcut.get("skippable", false)), true, "m3 boss arrival cutscene is skippable")
	_near(float(bcut.get("durationSeconds", 0.0)), 31.0, 0.01, "m3 boss arrival cutscene duration 31 s")
	_near(float(bcut.get("holdSeconds", 0.0)), 45.0, 0.01, "m3 boss arrival cutscene online hold 45 s")
	_check(float(bcut.get("holdSeconds", 0.0)) >= float(bcut.get("durationSeconds", 0.0)), "m3 boss arrival hold outlasts the video")
	var dcut: Dictionary = eboss.get("defeatCutscene", {}) if eboss.get("defeatCutscene", {}) is Dictionary else {}
	_eq(str(dcut.get("id", "")), "mission_3_boss_defeat", "m3 boss defeat cutscene id mission_3_boss_defeat")
	_eq(str(dcut.get("video", "")), "res://assets/video/mission_3_boss_defeat.ogv", "m3 boss defeat cutscene video path")
	_eq(bool(dcut.get("skippable", false)), true, "m3 boss defeat cutscene is skippable")
	_near(float(dcut.get("durationSeconds", 0.0)), 35.0, 0.01, "m3 boss defeat cutscene duration 35 s")
	for vid in ["res://assets/video/mission_3_intro.ogv", "res://assets/video/mission_3_boss_vespera.ogv", "res://assets/video/mission_3_boss_defeat.ogv"]:
		_check(FileAccess.file_exists(vid), "video file exists: %s" % vid)
		if FileAccess.file_exists(vid):
			var vf := FileAccess.open(vid, FileAccess.READ)
			var vmagic := vf.get_buffer(4).get_string_from_ascii() if vf != null else ""
			var vlen := vf.get_length() if vf != null else 0
			_eq(vmagic, "OggS", "video is an Ogg Theora file: %s" % vid)
			_check(vlen > 500 * 1024, "video is not a stub: %s (%d bytes)" % [vid, vlen])
	_eq((enc.get("civilians", []) as Array).size(), 4, "full encounter: 4 captured scholars")
	_eq((enc.get("loot", []) as Array).size(), 10, "full encounter: 10 loot containers")
	var expect_civ_x: Dictionary = {"civ_scholar_1": 5560, "civ_scholar_2": 8600, "civ_scholar_3": 9200, "civ_scholar_4": 9700}
	for cv in enc.get("civilians", []):
		var cd: Dictionary = cv
		_eq(int(cd.get("x", 0)), int(expect_civ_x.get(str(cd.get("id", "")), -1)), "civilian %s x position" % str(cd.get("id", "")))
	var hzs: Array = enc.get("hazards", [])
	_eq(hzs.size(), 3, "full encounter: 3 grave-fire lanes")
	var expect_lanes: Array = [["grave_mist_fire", 2560, 3120], ["green_flames_fire", 7680, 8040], ["grave_procession_fire", 10080, 10440]]
	for i in hzs.size():
		var hz: Dictionary = hzs[i]
		_eq(str(hz.get("id", "")), str((expect_lanes[i] as Array)[0]), "hazard %d id" % (i + 1))
		_eq(str(hz.get("kind", "")), "grave_fire", "hazard %s kind grave_fire" % str(hz.get("id", "")))
		_eq(str(hz.get("name", "")), "Grave Fire", "hazard %s name Grave Fire" % str(hz.get("id", "")))
		_eq(int(hz.get("x0", 0)), int((expect_lanes[i] as Array)[1]), "hazard %s x0" % str(hz.get("id", "")))
		_eq(int(hz.get("x1", 0)), int((expect_lanes[i] as Array)[2]), "hazard %s x1" % str(hz.get("id", "")))
		var safe := float(hz.get("periodSeconds", 0.0)) - float(hz.get("warningSeconds", 0.0)) - float(hz.get("activeSeconds", 0.0))
		var crossing := (float(hz.get("x1", 0)) - float(hz.get("x0", 0))) / 205.0
		_check(safe >= crossing + 0.4, "hazard %s safe window %.2f s fits a crossing (%.2f s + 0.4 s)" % [str(hz.get("id", "")), safe, crossing])
		_check(float(hz.get("damage", 0.0)) > 0.0 and float(hz.get("knockback", 0.0)) > 0.0, "hazard %s deals damage and knockback" % str(hz.get("id", "")))
		var sec_ok := false
		for s in esecs:
			if str((s as Dictionary).get("id", "")) == str(hz.get("sectionId", "")):
				sec_ok = int(hz.get("x0", 0)) >= int((s as Dictionary).get("x0", 0)) and int(hz.get("x1", 0)) <= int((s as Dictionary).get("x1", 0))
		_check(sec_ok, "hazard %s sits inside its section" % str(hz.get("id", "")))
		for s in (enc.get("terrain", {}) as Dictionary).get("solids", []):
			var solid: Dictionary = s
			_check(not (int(solid.get("x1", 0)) > int(hz.get("x0", 0)) and int(solid.get("x0", 0)) < int(hz.get("x1", 0))), "hazard %s: no solid %s blocks the lane" % [str(hz.get("id", "")), str(solid.get("id", ""))])
	var slice: Dictionary = _encounter(M3_SLICE)
	_check(not slice.is_empty(), "Mission 3 co-op slice exists")
	_eq(str(slice.get("missionId", "")), M3_ID, "slice missionId")
	_eq(int(slice.get("width", 0)), 2600, "slice width 2600")
	_check(not slice.has("sections"), "slice has no section tracker")
	_eq((slice.get("waves", []) as Array).size(), 4, "slice has 4 waves")
	var slice_spawns := 0
	for w in slice.get("waves", []):
		slice_spawns += ((w as Dictionary).get("spawns", []) as Array).size()
	_eq(slice_spawns, 10, "slice has 10 spawns")
	_eq((slice.get("civilians", []) as Array).size(), 4, "slice has 4 civilians")
	_eq((slice.get("loot", []) as Array).size(), 3, "slice has 3 loot containers")
	_check(not slice.has("hazards"), "slice has no hazard lanes")

	# Progression chain (3 missions, Mission 3 ends in coming soon).
	var mp := MissionProgression.new()
	_eq(mp.order.size(), 3, "progression manager loads 3 missions")
	_eq(mp.next_after(M2_ID), M3_ID, "next_after(Mission 2) -> Mission 3")
	_eq(mp.next_after(M3_ID), "", "next_after(Mission 3) -> none (coming soon)")
	_check(mp.has_next_mission(M2_ID), "has_next_mission true for Mission 2")
	_check(not mp.has_next_mission(M3_ID), "has_next_mission false for Mission 3")
	_eq(str(mp.next_mission_after(M2_ID).get("name", "")), "The Forgotten Graveyard", "next mission name after Mission 2 from data")
	mp.begin_confirm(M3_ID, [{"id": "p1", "name": "ANNA"}, {"id": "p2", "name": "BRAM"}])
	mp.confirm("p1", "ANNA")
	var c2: Dictionary = mp.confirm("p2", "BRAM")
	_check(bool(c2.get("allConfirmed", false)) and bool(c2.get("comingSoon", false)) and not bool(c2.get("loadNext", false)), "Mission 3 vote: all confirmed -> comingSoon, no load")
	_eq(mp.load_count, 0, "Mission 3 vote never loads a mission")
	await _wait_frames(1)


func arr_int(v: Variant) -> int:
	return int(v)


# ---------------------------------------------------------------------------
# B. Vespera boss AI lab
# ---------------------------------------------------------------------------

func _make_vespera_lab(hero_x: float = 13060.0) -> Dictionary:
	var engine = EngineScript.new(rules, 4243)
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
	var ves_def: Dictionary = _enemy_def("vespera")
	var st: Dictionary = EnemyAIScript.make_state(VESPERA_ID, ves_def, {"x": 13160.0, "patrolFromX": 13160.0, "patrolToX": 13160.0}, rules, 1.0, "boss_spawn")
	var c: Combatant = st["c"]
	engine.add_combatant(c, Vector2(13160.0, GROUND), -1)
	st["scripted"] = true
	return {"engine": engine, "hero": hero, "st": st, "boss": c}


func _vespera_lab_reset(lab: Dictionary) -> void:
	var engine = lab["engine"]
	var st: Dictionary = lab["st"]
	var boss: Combatant = lab["boss"]
	var hero: Combatant = lab["hero"]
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
	boss.facing = -1
	boss.status.buffs.clear()
	hero.stats.hp = hero.stats.base_max_hp
	hero.downed = false
	hero.knockback_velocity = Vector2.ZERO
	hero.position = Vector2(13060.0, GROUND)
	hero.ground_y = GROUND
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
	st["poise_max"] = 150.0
	st["poise_regen"] = 9.0
	st["uses"] = {}
	st["summon_request"] = {}
	st["last_ok"] = false
	st["last_attack_id"] = ""
	st["anim"] = "idle"
	st["hits"] = 0
	st["casts"] = 0
	st["stagger_count"] = 0
	st["hurt_count"] = 0
	st["phase_changed"] = 0
	st["summons_done"] = 0
	engine.projectiles.clear()
	engine.areas.clear()


## Runs one forced wind-up for the attack in `slot` until the AI leaves wind-up.
func _force_attack(lab: Dictionary, slot: int) -> void:
	var engine = lab["engine"]
	var st: Dictionary = lab["st"]
	var hero: Combatant = lab["hero"]
	EnemyAIScript._start_windup(st, slot, hero)
	for i in 300:
		EnemyAIScript.update(st, engine, DT)
		engine.update(DT)
		if str(st["state"]) != EnemyAIScript.STATE_WINDUP:
			break


func _section_boss_ai() -> void:
	section_name = "boss_ai"
	var lab := _make_vespera_lab()
	var engine = lab["engine"]
	var hero: Combatant = lab["hero"]
	var st: Dictionary = lab["st"]
	var boss: Combatant = lab["boss"]
	var ves_def: Dictionary = _enemy_def("vespera")
	_check(not ves_def.is_empty(), "lab: vespera definition loaded")
	_eq((st["attacks"] as Array).size(), 6, "lab: 6 attack slots")
	_eq(str(st["phase_id"]), "phase_1", "lab: starts in phase_1")
	_eq(str(st["scripted"]), "true", "lab: scripted flag until engaged")

	# --- Picker rules (phase 1): only the two low abilities + Bone Storm are reachable ---
	_vespera_lab_reset(lab)
	var phase1_picks: Dictionary = {}
	for i in 80:
		var pick := EnemyAIScript._boss_choose_attack(st, engine, 100.0)
		if pick >= 0:
			phase1_picks[pick] = int(phase1_picks.get(pick, 0)) + 1
	_check(phase1_picks.has(0), "lab phase 1: Skeleton Summoning is pickable in melee")
	_check(phase1_picks.has(2), "lab phase 1: Soul Drain is pickable in melee")
	_check(phase1_picks.has(3), "lab phase 1: Grave Eruption is pickable in melee")
	_check(not phase1_picks.has(4), "lab phase 1: Undead Army is gated to phase 2 (minPhase 2)")
	_check(not phase1_picks.has(5), "lab phase 1: Death Nova is gated to phase 2 (minPhase 2)")
	_check(not phase1_picks.has(1), "lab phase 1: Bone Storm needs more distance (trigger range)")
	var far_picks: Dictionary = {}
	for i in 80:
		var pick2 := EnemyAIScript._boss_choose_attack(st, engine, 330.0)
		if pick2 >= 0:
			far_picks[pick2] = int(far_picks.get(pick2, 0)) + 1
	_check(far_picks.has(1), "lab: Bone Storm is pickable at range 330")
	_check(not far_picks.has(2) and not far_picks.has(3), "lab: Soul Drain and Grave Eruption are not pickable from range 330")
	var none_pick := EnemyAIScript._boss_choose_attack(st, engine, 390.0)
	_eq(none_pick, 0, "lab: beyond Bone Storm range only Skeleton Summoning is pickable")
	var ready_s: Dictionary = {}
	for a in st["attacks"]:
		ready_s[str((a as Dictionary).get("id", ""))] = a
	_check(EnemyAIScript._boss_attack_ready(st, engine, ready_s["vespera_death_nova"], 100.0, 1, {}) == false, "lab: Death Nova not ready in phase 1 (phase number 1)")
	_check(EnemyAIScript._boss_attack_ready(st, engine, ready_s["vespera_death_nova"], 100.0, 2, {}) == true, "lab: Death Nova ready in melee in phase 2")
	_check(EnemyAIScript._boss_attack_ready(st, engine, ready_s["vespera_undead_army"], 100.0, 2, {}) == true, "lab: Undead Army ready in phase 2 with no adds")
	_check(EnemyAIScript._boss_attack_ready(st, engine, ready_s["vespera_bone_storm"], 300.0, 2, {}) == true, "lab: Bone Storm ready at range 300")
	_check(EnemyAIScript._boss_attack_ready(st, engine, ready_s["vespera_soul_drain"], 300.0, 2, {}) == false, "lab: Soul Drain not ready at range 300")

	# --- Attack 0: Skeleton Summoning (summon_allies, 2 skeleton_warrior, maxUses 2) ---
	_vespera_lab_reset(lab)
	_force_attack(lab, 0)
	_eq(str(st["last_attack_id"]), "vespera_skeleton_summoning", "Skeleton Summoning: cast fires")
	var req1: Dictionary = st["summon_request"]
	_check(not req1.is_empty(), "Skeleton Summoning: summon_request raised")
	_eq(str(req1.get("abilityId", "")), "vespera_skeleton_summoning", "Skeleton Summoning: summon_request abilityId")
	_eq((req1.get("summons", []) as Array).size(), 1, "Skeleton Summoning: one summon entry")
	_eq(str((req1.get("summons", []) as Array)[0].get("enemyId", "")), "skeleton_warrior", "Skeleton Summoning: summons skeleton_warrior")
	_eq(int((req1.get("summons", []) as Array)[0].get("count", 0)), 2, "Skeleton Summoning: summons 2 skeleton_warrior")
	_eq(int((st["uses"] as Dictionary).get("vespera_skeleton_summoning", 0)), 1, "Skeleton Summoning: uses counter 1")
	_check(boss.cooldown_of("vespera_skeleton_summoning") > 0.0, "Skeleton Summoning: cooldown starts after the cast")
	var weights: Dictionary = ((st["phases"] as Array)[0] as Dictionary).get("attackWeights", {})
	_check(EnemyAIScript._boss_attack_ready(st, engine, ready_s["vespera_skeleton_summoning"], 100.0, 1, weights) == false, "Skeleton Summoning: on cooldown not ready")
	boss.cooldowns.clear()
	_check(EnemyAIScript._boss_attack_ready(st, engine, ready_s["vespera_skeleton_summoning"], 100.0, 1, weights) == true, "Skeleton Summoning: ready again after cooldown with 1 use left")
	st["state"] = EnemyAIScript.STATE_PURSUE
	_force_attack(lab, 0)
	_eq(int((st["uses"] as Dictionary).get("vespera_skeleton_summoning", 0)), 2, "Skeleton Summoning: uses counter 2")
	boss.cooldowns.clear()
	_check(EnemyAIScript._boss_attack_ready(st, engine, ready_s["vespera_skeleton_summoning"], 100.0, 1, weights) == false, "Skeleton Summoning: maxUses 2 reached")

	# --- Attack 1: Bone Storm (projectile splash) ---
	_vespera_lab_reset(lab)
	_force_attack(lab, 1)
	_eq(str(st["last_attack_id"]), "vespera_bone_storm", "Bone Storm: cast fires")
	_check(engine.projectiles.size() >= 1, "Bone Storm: projectile spawned (splash zone follows)")
	for i in 220:
		engine.update(DT)
		if hero.stats.hp < hero.stats.base_max_hp - 0.5:
			break
	_check(hero.stats.hp < hero.stats.base_max_hp - 0.5, "Bone Storm: projectile splashes the hero at the landing point")

	# --- Attack 2: Soul Drain (melee arc, range 240) ---
	_vespera_lab_reset(lab)
	_force_attack(lab, 2)
	_eq(str(st["last_attack_id"]), "vespera_soul_drain", "Soul Drain: cast fires")
	_check(hero.stats.hp < hero.stats.base_max_hp - 0.5, "Soul Drain: melee arc hits the hero in front of Vespera")
	_vespera_lab_reset(lab)
	st["state"] = EnemyAIScript.STATE_PURSUE
	_check(EnemyAIScript._boss_attack_ready(st, engine, ready_s["vespera_soul_drain"], 241.0, 1, weights) == false, "Soul Drain: out of range at 241 px")

	# --- Attack 3: Grave Eruption (aoe_self around Vespera) ---
	_vespera_lab_reset(lab)
	_force_attack(lab, 3)
	_eq(str(st["last_attack_id"]), "vespera_grave_eruption", "Grave Eruption: cast fires")
	for i in 160:
		engine.update(DT)
		if hero.stats.hp < hero.stats.base_max_hp - 0.5:
			break
	_check(hero.stats.hp < hero.stats.base_max_hp - 0.5, "Grave Eruption: self AoE hits the hero close to Vespera")
	_vespera_lab_reset(lab)
	st["state"] = EnemyAIScript.STATE_PURSUE
	_check(EnemyAIScript._boss_attack_ready(st, engine, ready_s["vespera_grave_eruption"], 201.0, 1, weights) == false, "Grave Eruption: out of trigger range at 201 px")

	# --- Phase 2 at <= 50% HP ---
	_vespera_lab_reset(lab)
	var max_hp: float = boss.stats.max_hp()
	boss.stats.hp = max_hp * 0.51
	EnemyAIScript.update(st, engine, DT)
	_eq(str(st["phase_id"]), "phase_1", "phase: stays phase_1 above 50% HP")
	boss.stats.hp = max_hp * 0.49
	EnemyAIScript.update(st, engine, DT)
	_eq(str(st["phase_id"]), "phase_2", "phase 2: enters phase_2 at <= 50% HP")
	_eq(int(st["phase_changed"]), 1, "phase 2: phase change counted once")
	_near(float(st["gap_base"]), 0.6, 0.001, "phase 2: faster attack gap 0.6 s")
	_near(float(st["phase_move_bonus"]), 1.18, 0.001, "phase 2: move speed +18%")
	_eq(str(st["phase_enter_vfx"]), "boss_enrage", "phase 2: enter VFX from data")
	boss.stats.hp = max_hp * 0.8
	EnemyAIScript.update(st, engine, DT)
	_eq(str(st["phase_id"]), "phase_2", "phase 2: never returns to phase 1")
	boss.stats.hp = max_hp * 0.49
	st["roar_left"] = 0.0
	st["state"] = EnemyAIScript.STATE_PURSUE

	# --- Phase 2 picker: Undead Army + Death Nova unlock ---
	var phase2_picks: Dictionary = {}
	for i in 120:
		var pick3 := EnemyAIScript._boss_choose_attack(st, engine, 100.0)
		if pick3 >= 0:
			phase2_picks[pick3] = int(phase2_picks.get(pick3, 0)) + 1
	_check(phase2_picks.has(4), "lab phase 2: Undead Army is pickable in melee")
	_check(phase2_picks.has(5), "lab phase 2: Death Nova is pickable in melee")

	# --- Attack 4: Undead Army (2 skeleton_warrior + 2 bone_archer, minPhase 2, maxUses 1) ---
	_vespera_lab_reset(lab)
	boss.stats.hp = max_hp * 0.49
	EnemyAIScript.update(st, engine, DT)
	st["roar_left"] = 0.0
	st["state"] = EnemyAIScript.STATE_PURSUE
	_force_attack(lab, 4)
	_eq(str(st["last_attack_id"]), "vespera_undead_army", "Undead Army: cast fires in phase 2")
	_eq(str(st["summon_request"].get("abilityId", "")), "vespera_undead_army", "Undead Army: summon_request abilityId")
	_eq((st["summon_request"].get("summons", []) as Array).size(), 2, "Undead Army: two summon entries")
	_eq(int((st["uses"] as Dictionary).get("vespera_undead_army", 0)), 1, "Undead Army: uses counter 1")
	boss.cooldowns.clear()
	var weights2: Dictionary = ((st["phases"] as Array)[1] as Dictionary).get("attackWeights", {})
	_check(EnemyAIScript._boss_attack_ready(st, engine, ready_s["vespera_undead_army"], 100.0, 2, weights2) == false, "Undead Army: maxUses 1 reached")
	_check(EnemyAIScript._boss_attack_ready(st, engine, ready_s["vespera_undead_army"], 100.0, 1, weights2) == false, "Undead Army: never ready in phase 1")

	# --- Attack 5: Death Nova (aoe_self radius 240) ---
	_vespera_lab_reset(lab)
	boss.stats.hp = max_hp * 0.49
	EnemyAIScript.update(st, engine, DT)
	st["roar_left"] = 0.0
	st["state"] = EnemyAIScript.STATE_PURSUE
	_force_attack(lab, 5)
	_eq(str(st["last_attack_id"]), "vespera_death_nova", "Death Nova: cast fires in phase 2")
	for i in 220:
		engine.update(DT)
		if hero.stats.hp < hero.stats.base_max_hp - 0.5:
			break
	_check(hero.stats.hp < hero.stats.base_max_hp - 0.5, "Death Nova: self AoE hits the hero in radius")
	_eq(int(st["phase_changed"]), 1, "lab: no duplicate phase change")
	await _wait_frames(1)


# ---------------------------------------------------------------------------
# C. Full Mission 3 scene
# ---------------------------------------------------------------------------

func _section_mission_scene() -> void:
	section_name = "mission_scene"
	MissionProgression.reset_completions()
	var prof: Node = root.get_node_or_null("Profile")
	var had_profile := prof != null
	if had_profile:
		prof.call("set_storage_path", "user://test_mission3_profile.json")
		prof.call("reset_profile")
	var hero := _hero_def("archer")
	var hero_name := str(hero.get("name", "Archer"))
	var mission_node = load("res://src/mission/mission.gd").new()
	mission_node.setup({
		"mode": "solo", "heroId": "archer", "heroName": hero_name,
		"missionId": M3_ID, "missionName": "The Forgotten Graveyard", "cutsceneDone": true,
		"players": [{"slot": 0, "name": "PLAYER 1", "heroId": "archer", "heroName": hero_name}],
	})
	root.add_child(mission_node)
	keep_alive_node = mission_node
	await _wait_frames(4)

	var dbg: Dictionary = mission_node.get_debug_state()
	var mdbg: Dictionary = dbg.get("mission", {})
	_eq(str(mdbg.get("id", "")), M3_ID, "mission: Mission 3 loaded")
	_eq(str(mdbg.get("slice", "")), "full", "mission: no encounterId -> default full Mission 3 layout")
	_eq(str(mdbg.get("encounterId", "")), M3_ENCOUNTER, "mission: full encounter m3_forgotten_graveyard")
	_eq(str((dbg.get("encounter", {}) as Dictionary).get("id", "")), M3_ENCOUNTER, "mission: encounter from encounters.json")
	_eq(str(mdbg.get("name", "")), "The Forgotten Graveyard", "mission: name The Forgotten Graveyard")
	_eq(str(dbg.get("overlay", "")), "none", "mission: no overlay at start")
	_eq((dbg.get("sections", []) as Array).size(), 12, "mission: 12 sections tracked")
	_eq((dbg.get("waves", []) as Array).size(), 17, "mission: 17 waves")
	_eq((dbg.get("containers", []) as Array).size(), 10, "mission: 10 loot containers")
	_eq((dbg.get("civilians", []) as Array).size(), 4, "mission: 4 captured scholars")
	_eq((dbg.get("enemies", []) as Array).size(), 0, "mission: no enemies before the first trigger")
	_eq(bool((dbg.get("boss", {}) as Dictionary).get("present", false)), false, "mission: boss not present at start")
	# Data-driven presentation (no Mission 1 / Mission 2 strings).
	_eq(mission_node.hud_title(), "MISSION 3 - THE FORGOTTEN GRAVEYARD", "HUD title uses Mission 3 chapter + name")
	_check(mission_node.hud_subtitle().find("UNDEAD 0") >= 0, "HUD subtitle names the enemy plural: %s" % mission_node.hud_subtitle())
	_check(mission_node.hud_subtitle().find("RESCUED 0/4") >= 0, "HUD subtitle shows the rescue counter: %s" % mission_node.hud_subtitle())
	_eq(mission_node._ambience(), "hall", "ambience from mission data (hall)")
	_eq(mission_node._enemy_plural(), "UNDEAD", "enemy plural helper")
	_eq(mission_node._story_headline(), "INTO THE FORGOTTEN GRAVEYARD", "story card headline from data")
	_eq(mission_node._story_road_ahead().size(), 4, "story card road-ahead lines from data")
	_check(mission_node._story_footer().find("12 SECTIONS") >= 0, "story card footer from data")
	_eq(mission_node._briefing_lines().size(), 3, "briefing card lines from data")
	_check(mission_node._briefing_enter_line().find("FORGOTTEN GRAVEYARD") >= 0, "briefing enter line from data")
	# World: procedural graveyard backdrop, not the baked Mission 1 layers or the fortress.
	var world = mission_node.world
	await _wait_frames(2)
	_check(world._is_graveyard(), "world: graveyard theme detected from mission data")
	_check(not world._is_fortress(), "world: fortress theme off for Mission 3")
	_check(not world._m1_ready, "world: Mission 1 baked strips are not loaded for Mission 3")
	# Sprite sets for the undead faction are wired through enemy_defs.
	for eid in ["skeleton_warrior", "bone_archer", "vespera"]:
		_check(mission_node.enemy_defs.has(eid), "mission: %s definition loaded" % eid)
	# Mission 3 has a pre-mission cutscene video (mission_3_intro): the mission node
	# is created after the cutscene with cutsceneDone: true, so it starts at once
	# (no briefing, no section 1 story card) in graveyard_gate.
	_eq(bool(dbg.get("briefing", true)), false, "mission: no briefing after the pre-mission cutscene (cutsceneDone)")
	_eq(bool((dbg.get("story", {}) as Dictionary).get("active", true)), false, "story card: skipped after the pre-mission cutscene (cutsceneDone)")
	_eq(bool(mission_node.hero_node.active), true, "mission: hero active right after the cutscene")
	_eq(mission_node._player_locked(), false, "mission: input unlocked right after the cutscene")
	_eq(str(dbg.get("musicCue", "")), "mission_3_explore", "music cue: mission_3_explore at start")
	_check(_music_logged(dbg, "mission_3_explore"), "music hook logged mission_3_explore")
	_eq(str(dbg.get("currentSection", "")), "graveyard_gate", "mission: starts in section 1 graveyard_gate")
	_eq(str(mission_node.hud_objective_state().get("goal", "")), "PUSH DEEPER INTO THE BURIAL CITY", "first objective comes from Mission 3 data")
	_keep_hero_alive(mission_node)

	# --- Hazards: initial debug state ---
	dbg = mission_node.get_debug_state()
	var hzs: Array = dbg.get("hazards", [])
	_eq(hzs.size(), 3, "hazards: 3 lanes tracked")
	var h0: Dictionary = _hazard_dbg(dbg, HAZARD_ID)
	_eq(str(h0.get("kind", "")), "grave_fire", "hazard 1 kind grave_fire")
	_near(float(h0.get("x0", 0.0)), 2560.0, 0.01, "hazard 1 x0 2560")
	_near(float(h0.get("x1", 0.0)), 3120.0, 0.01, "hazard 1 x1 3120")
	_near(float(h0.get("damage", 0.0)), 12.0, 0.01, "hazard 1 damage 12")
	_eq(str(h0.get("phase", "")), "safe", "hazards start safe")
	_eq(int(h0.get("hits", -1)), 0, "hazards: 0 hits at start")
	_eq(mission_node._hero_in_hazard(), {}, "hazards: hero at spawn is outside every lane")
	_eq(mission_node.hud_hint2().find("GRAVE FIRE LANE"), -1, "hazards: no lane hint at spawn")

	# --- Regular waves 1..16 (data-driven walkthrough) ---
	var enc: Dictionary = mission_node.encounter
	var waves_def: Array = enc.get("waves", [])
	var expected_totals: Dictionary = {"skeleton_warrior": 0, "bone_archer": 0}
	for wdef in waves_def:
		if str((wdef as Dictionary).get("trigger", "")) == "boss_intro":
			continue
		for sp in (wdef as Dictionary).get("spawns", []):
			var eid0 := str((sp as Dictionary).get("enemyId", ""))
			expected_totals[eid0] = int(expected_totals.get(eid0, 0)) + 1
	var saw_lane_hint := false
	var saw_warn_hint := false
	var saw_warn_toast := false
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
			if eid != "skeleton_warrior" and eid != "bone_archer":
				wave_kinds_ok = false
		if i == 0:
			dbg = mission_node.get_debug_state()
			_check(str(mission_node.hud.toast_text).find("UNDEAD - ASHEN ROAD 1") >= 0, "wave 1: toast uses the Mission 3 enemy plural (%s)" % str(mission_node.hud.toast_text))
			_eq(str(dbg.get("currentSection", "")), "ashen_road", "wave 1: section 2 ashen_road active")
			var obj: Dictionary = mission_node.hud_objective_state()
			_eq(str(obj.get("goal", "")), "CLEAR THE UNDEAD IN THIS AREA", "wave 1: clear goal from Mission 3 data")
			_check(str(obj.get("counters", "")).find("UNDEAD 3") >= 0, "wave 1: objective counters name UNDEAD (%s)" % str(obj.get("counters", "")))
			_eq(str(dbg.get("musicCue", "")), "mission_3_combat", "wave 1: music cue mission_3_combat")
			_check(_music_logged(dbg, "mission_3_combat"), "wave 1: combat cue logged")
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
						for an in ["idle", "walk", "hurt", "die"]:
							_check(frames.has_animation(str(an) + "_right") and frames.has_animation(str(an) + "_left"), "wave 1: %s animation %s present" % [eid, str(an)])
						for atk in _enemy_def(eid).get("attacks", []):
							var anim_name := str((atk as Dictionary).get("animation", ""))
							_check(frames.has_animation(anim_name + "_right") and frames.has_animation(anim_name + "_left"), "wave 1: %s attack animation %s present" % [eid, anim_name])
			_check(seen_views.has("skeleton_warrior") and seen_views.has("bone_archer"), "wave 1: both undead types are on the field")
		for st in _alive_enemies(mission_node):
			_keep_hero_alive(mission_node)
			_kill_enemy(mission_node, st)
		var cleared: bool = await _wait_until(func() -> bool: return bool(mission_node.wave_states[i].get("cleared", false)), 50)
		_check(cleared, "wave %s: cleared when its undead fall" % wid)
		if i == 1:
			await _wait_physics(3)
			dbg = mission_node.get_debug_state()
			_eq(str(mission_node.hud_objective_state().get("goal", "")), "PUSH DEEPER INTO THE BURIAL CITY", "field clear: objective returns to the advance goal from data")
			_eq(str(dbg.get("musicCue", "")), "mission_3_explore", "field clear: music returns to mission_3_explore")
			_check(int((dbg.get("stats", {}) as Dictionary).get("banditsDefeated", 0)) == 7, "after wave 2: stats banditsDefeated = 7 (got %d)" % int((dbg.get("stats", {}) as Dictionary).get("banditsDefeated", 0)))

		# --- Grave mist grave-fire lane (after wave 3 grave_mist_1 is cleared) ---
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
			_eq(str(dbg.get("currentSection", "")), "grave_mist", "hazards: section 3 grave_mist active in the lane")
			_eq(mission_node.hud_hint2(), "GRAVE FIRE LANE  -  CROSS RIGHT AFTER THE BURN", "hazards: safe lane hint while inside the lane")
			_check(not mission_node._hero_in_hazard().is_empty(), "hazards: _hero_in_hazard() detects the hero inside the lane")
			var hit_ev: Array = []
			for f in 420:
				await physics_frame
				dbg = mission_node.get_debug_state()
				var hz: Dictionary = _hazard_dbg(dbg, HAZARD_ID)
				var phase := str(hz.get("phase", ""))
				var hint: String = str(mission_node.hud_hint2())
				if phase == "safe" and hint == "GRAVE FIRE LANE  -  CROSS RIGHT AFTER THE BURN":
					saw_lane_hint = true
				if phase == "warning":
					if hint == "GRAVE FIRE RISING  -  GET CLEAR!":
						saw_warn_hint = true
					if str(mission_node.hud.toast_text).find("GRAVE FIRE  -  TIME YOUR RUN") >= 0:
						saw_warn_toast = true
				var evs: Array = (dbg.get("hazardEvents", []) as Array).slice(ev_n)
				hit_ev = _events_of_id(evs, "hazard_hit", HAZARD_ID)
				if hit_ev.size() > 0:
					break
			_check(saw_lane_hint, "hazards: safe-phase hint inside the lane")
			_check(saw_warn_hint, "hazards: warning-phase hint asks the hero to get clear (GRAVE FIRE RISING - GET CLEAR!)")
			_check(saw_warn_toast, "hazards: warning toast near the lane (GRAVE FIRE - TIME YOUR RUN)")
			_check(hit_ev.size() == 1, "hazards: one burn hit logged while the hero stands in the lane (got %d)" % hit_ev.size())
			dbg = mission_node.get_debug_state()
			var hz_after: Dictionary = _hazard_dbg(dbg, HAZARD_ID)
			_eq(int(hz_after.get("hits", 0)), hits_before + 1, "hazards: lane hits counter +1")
			_check(int(hz_after.get("volleys", 0)) >= volleys_before + 1, "hazards: burn cycles counter advanced")
			_check(_events_of_id(dbg.get("hazardEvents", []), "hazard_warning", HAZARD_ID).size() >= 1, "hazards: hazard_warning event logged")
			_check(_events_of_id(dbg.get("hazardEvents", []), "hazard_volley", HAZARD_ID).size() >= 1, "hazards: hazard_volley event logged")
			var hp_now: float = mission_node.hero.stats.hp
			var hp_drop := hp_start - hp_now
			var ev_hp := float((hit_ev[0] as Dictionary).get("hpDamage", 0.0)) if hit_ev.size() > 0 else -1.0
			_check(hp_drop > 4.0 and hp_drop <= 14.0, "hazards: grave-fire hit deals fire damage (12 base -> %.1f HP through the damage pipeline)" % hp_drop)
			_near(hp_drop, ev_hp, 0.06, "hazards: hero HP loss matches the hazard_hit event hpDamage")
			_check(float((hit_ev[0] as Dictionary).get("at", -1.0)) >= 0.0, "hazards: hazard_hit event has a timestamp")
			_check(str(mission_node.hud.toast_text).find("GRAVE FIRE HIT  -") >= 0, "hazards: hit toast shown (%s)" % str(mission_node.hud.toast_text))
			# Knockback pushes the hero toward the nearer lane edge (center 2840 -> mid 2840 -> pushed right).
			await _wait_physics(10)
			_check(mission_node.hero.position.x > 2840.2, "hazards: grave-fire knockback pushes the hero out of place (x %.1f)" % mission_node.hero.position.x)
			_check(mission_node._last_safe_pos.x < 2400.0, "hazards: the lane is excluded from the safe respawn position (last safe x %.1f)" % mission_node._last_safe_pos.x)
			# (b) Dodge: stand past the lane edge and wait two burn cycles -> no new hits.
			_tp(mission_node, 3160.0)
			_keep_hero_alive(mission_node)
			await _wait_physics(2)
			dbg = mission_node.get_debug_state()
			var volleys2 := int(_hazard_dbg(dbg, HAZARD_ID).get("volleys", 0))
			var hits2 := int(_hazard_dbg(dbg, HAZARD_ID).get("hits", 0))
			await _wait_until(func() -> bool: return int(_hazard_dbg(mission_node.get_debug_state(), HAZARD_ID).get("volleys", 0)) >= volleys2 + 2, 720)
			dbg = mission_node.get_debug_state()
			var hz_dodge: Dictionary = _hazard_dbg(dbg, HAZARD_ID)
			_check(int(hz_dodge.get("volleys", 0)) >= volleys2 + 2, "hazards: two more burn cycles fired while the hero stood outside the lane")
			_eq(int(hz_dodge.get("hits", 0)), hits2, "hazards: standing outside the lane takes no grave-fire hits")
			_eq(mission_node._hero_in_hazard(), {}, "hazards: hero past x 3120 is outside the lane")
			_check(mission_node.hud_hint2().find("GRAVE FIRE LANE") < 0, "hazards: no lane hint outside the lane")
			# Other lanes exist with their own timers and the same grave_fire kind.
			var h1: Dictionary = _hazard_dbg(dbg, "green_flames_fire")
			var h2: Dictionary = _hazard_dbg(dbg, "grave_procession_fire")
			_check(not h1.is_empty() and int(h1.get("volleys", 0)) >= 1 and str(h1.get("kind", "")) == "grave_fire", "hazards: green_flames_fire burns on its own timer (%d cycles)" % int(h1.get("volleys", 0)))
			_check(not h2.is_empty() and int(h2.get("volleys", 0)) >= 1 and str(h2.get("kind", "")) == "grave_fire", "hazards: grave_procession_fire burns on its own timer (%d cycles)" % int(h2.get("volleys", 0)))
			_eq(int(h2.get("hits", -1)), 0, "hazards: distant lanes never hit the hero")

		# --- Captured scholar rescue after the hallowed crypt waves (wave 7 = hallowed_crypt_2 cleared) ---
		if i == 6:
			await _wait_physics(3)
			_tp(mission_node, 5530.0)
			await _wait_physics(3)
			dbg = mission_node.get_debug_state()
			_eq(str(dbg.get("currentSection", "")), "hallowed_crypt", "rescue: section 5 hallowed_crypt active")
			var civ_rec: Dictionary = mission_node.civilian_mgr.get_civilian("civ_scholar_1")
			_check(not civ_rec.is_empty(), "rescue: civ_scholar_1 exists")
			if not civ_rec.is_empty():
				var rope: Combatant = civ_rec["rope"]
				_keep_hero_alive(mission_node)
				rope.take_damage(mission_node.hero.stats.snapshot(), {"id": "test_rope", "name": "Test", "baseDamage": 40.0, "damageScale": 1.0}, {"source_id": mission_node.hero.id, "allow_crit": false})
				var freed: bool = await _wait_until(func() -> bool: return str(civ_rec.get("anim", "")) == "freed_idle", 140)
				_check(freed, "rescue: rope destroyed -> Captured Scholar freed (freed_idle)")
				_keep_hero_alive(mission_node)
				await _wait_physics(2)
				_check(str(mission_node.hud_objective_state().get("goal", "")) == "RESCUE THE WAITING CIVILIAN", "rescue: objective asks to rescue the waiting civilian (%s)" % str(mission_node.hud_objective_state().get("goal", "")))
				_check(mission_node.hud_hint2().find("TO RESCUE THE CIVILIAN") >= 0, "rescue: interact hint shown next to the freed scholar (%s)" % mission_node.hud_hint2())
				mission_node.control_interact()
				await _wait_frames(3)
				dbg = mission_node.get_debug_state()
				_eq(str(_civ_dbg(dbg, "civ_scholar_1").get("state", "")), "rescued", "rescue: civ_scholar_1 rescued")
				_eq(mission_node.civilian_mgr.rescued_count(), 1, "rescue: rescued_count = 1")
				_check(mission_node.hud_subtitle().find("RESCUED 1/4") >= 0, "rescue: HUD counter shows RESCUED 1/4")
			# Loot: the hallowed crypt crate breaks by attack (crate at 5700, openMethod attack).
			var crate: Dictionary = _container_dbg(mission_node.get_debug_state(), "hallowed_crypt_crate")
			_eq(bool(crate.get("opened", true)), false, "loot: hallowed_crypt_crate starts closed")
			_eq(str(crate.get("openMethod", "")), "attack", "loot: hallowed_crypt_crate opens by attack")
			_tp(mission_node, 5700.0 - 28.0)
			await _wait_physics(3)
			_keep_hero_alive(mission_node)
			mission_node.cursor_world = Vector2(5700.0, 302.0)
			mission_node.control_primary(true)
			var crate_open: bool = await _wait_until(func() -> bool: return bool(mission_node._container_record("hallowed_crypt_crate").get("opened", false)), 120)
			_check(crate_open, "loot: hero arrow breaks the hallowed crypt supply crate")
			mission_node.control_primary(false)
			await _wait_frames(2)
			dbg = mission_node.get_debug_state()
			_check(int((dbg.get("stats", {}) as Dictionary).get("containersOpened", 0)) >= 1, "loot: stats containersOpened = 1")
			var opened_ev: Array = _events_of(dbg.get("lootEvents", []), "container_opened")
			_check(opened_ev.size() >= 1 and str((opened_ev[0] as Dictionary).get("method", "")) == "attack" and str((opened_ev[0] as Dictionary).get("containerId", "")) == "hallowed_crypt_crate", "loot: container_opened event with method attack")
			_eq(mission_node.engine.get_combatant("hallowed_crypt_crate") == null, true, "loot: the broken crate is removed from the engine")
			var spawned_ev: Array = _events_of(dbg.get("lootEvents", []), "pickup_spawned")
			_eq(mission_node.pickups.size(), spawned_ev.size(), "loot: world pickups match the pickup_spawned events (%d)" % spawned_ev.size())
			await _wait_physics(2)

	_check(wave_count_ok, "waves: every regular wave spawned the exact number of undead from data")
	_check(wave_kinds_ok, "waves: every regular spawn is a skeleton_warrior or a bone_archer")
	# Spawn log totals match the encounter data.
	var log_totals: Dictionary = {}
	for sp in mission_node.enemy_spawn_log:
		var entry: Dictionary = sp
		if str(entry.get("waveId", "")).begins_with("boss_"):
			continue
		var eid := str(entry.get("enemyId", ""))
		log_totals[eid] = int(log_totals.get(eid, 0)) + 1
	_eq(int(log_totals.get("skeleton_warrior", 0)), 36, "waves: total skeleton_warrior spawns match data (36)")
	_eq(int(log_totals.get("bone_archer", 0)), 26, "waves: total bone_archer spawns match data (26)")
	# After all regular waves: rescue two more scholars by shortcut, leave one for the win-rule check.
	_force_rescue(mission_node, "civ_scholar_3")
	_force_rescue(mission_node, "civ_scholar_4")
	_eq(mission_node.civilian_mgr.rescued_count(), 3, "rescue: 3/4 scholars freed before the boss")
	# Pass through the necromancer's spire (12000..12500) on the way to the crypt.
	_tp(mission_node, 12200.0)
	await _wait_physics(4)
	_keep_hero_alive(mission_node)
	dbg = mission_node.get_debug_state()
	var missing_secs: Array = []
	for sec in dbg.get("sections", []):
		if not bool((sec as Dictionary).get("entered", false)):
			missing_secs.append(str((sec as Dictionary).get("id", "")))
	_eq(int((dbg.get("stats", {}) as Dictionary).get("sectionsEntered", 0)), 11, "sections: 11 of 12 sections entered before the boss (%s)" % str(missing_secs))
	_eq(missing_secs, ["vespera_crypt"], "sections: only Vespera's crypt is still ahead")
	_eq(str(dbg.get("currentSection", "")), "necromancers_spire", "sections: necromancer's spire active before the boss")
	_eq(int((dbg.get("stats", {}) as Dictionary).get("banditsDefeated", 0)), 62, "waves: stats banditsDefeated = 62 after 16 waves")
	_check(not bool(mission_node.wave_states[16].get("spawned", false)), "boss: wave 17 has not spawned yet")

	# --- Section 12: Vespera arrival cutscene (headless: overlay closes at once, fight starts) ---
	_tp(mission_node, 12576.0)
	_keep_hero_alive(mission_node)
	# Mission 3 has a boss arrival video (boss.cutscene -> mission_3_boss_vespera). A
	# headless run cannot show the video: the overlay closes at once
	# ("unavailable") and the fight starts with no 5.4 s in-engine intro.
	var fight: bool = await _wait_until(func() -> bool: return not mission_node.boss.is_empty() and str(mission_node.boss.get("phase", "")) == "fight", 40)
	_check(fight, "boss arrival: Vespera fight starts at the crypt threshold (video closes unavailable in headless)")
	if bool(mission_node._cine.get("cutsceneActive", false)):
		# Real display run: end the video through the normal handler.
		mission_node._on_boss_cutscene_finished("skipped")
		await _wait_physics(1)
	await _wait_physics(2)
	dbg = mission_node.get_debug_state()
	var boss0: Dictionary = dbg.get("boss", {})
	var bai0: Dictionary = boss0.get("ai", {}) if boss0.get("ai", {}) is Dictionary else {}
	_check(bool(boss0.get("present", false)), "boss intro: Vespera present")
	_eq(str(boss0.get("phase", "")), "fight", "boss arrival: boss phase = fight after the video cutscene")
	_check(not bool(bai0.get("scripted", true)), "boss arrival: Vespera is engaged after the cutscene")
	_check(not bool(bai0.get("invulnerable", true)), "boss arrival: Vespera is vulnerable after the cutscene")
	_eq(str(boss0.get("enemyId", "")), "vespera", "boss intro: boss enemyId vespera")
	_eq(str(boss0.get("name", "")), "VESPERA, THE NECROMANCER QUEEN", "boss intro: name plate VESPERA, THE NECROMANCER QUEEN")
	_eq(str(boss0.get("title", "")), "MISTRESS OF THE FORGOTTEN GRAVEYARD", "boss intro: title MISTRESS OF THE FORGOTTEN GRAVEYARD")
	_eq(_alive_enemies(mission_node).size(), 1, "boss intro: only Vespera is alive on the field")
	_eq(bool(dbg.get("arenaLocked", false)), true, "boss intro: arena is locked")
	_eq(bool(dbg.get("spawnsStopped", true)), true, "boss intro: normal spawns stop")
	_eq(str(dbg.get("musicCue", "")), "boss_vespera", "boss intro: boss music cue boss_vespera")
	_check(_music_logged(dbg, "boss_vespera"), "boss intro: boss_vespera logged")
	_check(_music_logged(dbg, "mission_3_explore") and _music_logged(dbg, "mission_3_combat"), "music hook history: explore -> combat -> boss")
	_check(str(mission_node.hud.toast_text).find("VESPERA AWAITS") >= 0, "boss arrival: await toast from data (%s)" % str(mission_node.hud.toast_text))
	var cine_n: Dictionary = mission_node.hud_cinematic_state()
	_check(not bool(cine_n.get("active", true)), "boss arrival: no in-engine cinematic HUD (video replaces the timeline)")
	var cam_dbg: Dictionary = mission_node.camera.debug_state()
	_check(not bool(cam_dbg.get("focus", true)), "boss arrival: camera focus override cleared (arena camera)")
	_eq(bool(mission_node.hero_node.active), true, "boss arrival: hero control is live after the cutscene")
	_check(not bool(mission_node._boss_defeat_cutscene_playing), "boss arrival: no defeat cutscene active")
	var boss_cine: Dictionary = boss0.get("cinematic", {}) if boss0.get("cinematic", {}) is Dictionary else {}
	_eq(bool(boss_cine.get("cutsceneActive", true)), false, "boss arrival: arrival cutscene finished")
	_eq(str(boss_cine.get("cutsceneState", "")), "unavailable", "boss arrival: cutscene state unavailable in headless")
	_eq(str(boss_cine.get("cinematicId", "")), "vespera_intro", "boss arrival: cinematic id vespera_intro stays as fallback data")
	_eq(str(boss_cine.get("cutsceneId", "")), "mission_3_boss_vespera", "boss arrival: cutscene id mission_3_boss_vespera from data")
	_eq(str(boss_cine.get("musicCue", "")), "boss_vespera", "boss arrival: cutscene music cue boss_vespera")
	_check(mission_node._boss_cutscene_debug().is_empty(), "boss arrival: video overlay freed")
	_eq(_events_of(dbg.get("bossEvents", []), "intro_started").size(), 1, "boss arrival: intro_started event logged once")
	var fin: Array = _events_of(dbg.get("bossEvents", []), "intro_finished")
	_eq(fin.size(), 1, "boss arrival: intro_finished event")
	_eq(bool(boss0.get("barVisible", false)), true, "boss arrival: boss bar visible after the cutscene")
	var hb: Dictionary = mission_node.hud_boss_state()
	_check(bool(hb.get("visible", false)), "boss arrival: boss bar shown")
	_eq(str(hb.get("name", "")), "VESPERA, THE NECROMANCER QUEEN", "boss bar: boss name")
	_near(float(hb.get("hpRatio", 0.0)), 1.0, 0.001, "boss bar: full HP after arrival")
	_check((hb.get("thresholds", []) as Array).size() >= 1, "boss bar: phase threshold marker")
	var bview: Dictionary = mission_node.enemy_views.get(VESPERA_ID, {})
	_check(not bview.is_empty() and bool(bview.get("loaded", false)), "boss arrival: Vespera sprite view loaded (vespera_frames.tres)")
	if not bview.is_empty() and bool(bview.get("loaded", false)):
		var bnode = bview.get("node")
		var frames: SpriteFrames = bnode.frames
		_check(frames != null, "boss view: Vespera SpriteFrames loaded")
		if frames != null:
			for an in ["idle", "intro_emerge", "intro_taunt", "die"]:
				_check(frames.has_animation(str(an) + "_right") and frames.has_animation(str(an) + "_left"), "boss view: animation %s present" % str(an))
	_eq(str(boss0.get("phaseId", "")), "phase_1", "boss fight: starts in phase 1")
	_eq(str(dbg.get("currentSection", "")), "vespera_crypt", "boss fight: section 12 vespera_crypt active")
	_eq(int((dbg.get("stats", {}) as Dictionary).get("sectionsEntered", 0)), 12, "boss fight: all 12 sections entered")
	_check(str(mission_node.hud_objective_state().get("goal", "")) == "DEFEAT VESPERA, THE NECROMANCER QUEEN", "boss fight: objective names Vespera from data (%s)" % str(mission_node.hud_objective_state().get("goal", "")))

	# --- Boss fight: let Vespera act, then check summons + phase 2 + death ---
	var casts_seen: Dictionary = {}
	var casts_last := int(mission_node.boss_state.get("casts", 0))
	var hero_damaged := false
	var prev_hp: float = mission_node.hero.stats.hp
	for i in 1200:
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
	_check(casts_seen.size() >= 1, "boss fight: Vespera attacks the hero (%s)" % str(casts_seen.keys()))
	_check(hero_damaged, "boss fight: Vespera's attacks damage the hero")
	for id in casts_seen.keys():
		_check(VESPERA_SLOTS.has(str(id)), "boss fight phase 1: cast %s is a Vespera attack" % str(id))
	var boss_c: Combatant = mission_node.boss_state["c"]
	_check(not casts_seen.has("vespera_undead_army") and not casts_seen.has("vespera_death_nova"), "boss fight phase 1: phase 2 abilities are not used")

	# Summons through the mission hook: 2 skeleton_warrior + 2 bone_archer inside the arena.
	var dbg_s0: Dictionary = mission_node.get_debug_state()
	var adds_before := int((dbg_s0.get("boss", {}) as Dictionary).get("addsSpawned", 0))
	var ids_before: Dictionary = {}
	for st in _alive_enemies(mission_node):
		ids_before[str(st.get("id", ""))] = true
	mission_node.boss_state["summon_request"] = {}
	mission_node._boss_summon({"abilityId": "vespera_undead_army", "summons": [{"enemyId": "skeleton_warrior", "count": 2}, {"enemyId": "bone_archer", "count": 2}]})
	await _wait_frames(2)
	dbg = mission_node.get_debug_state()
	var boss2: Dictionary = dbg.get("boss", {})
	_eq(int(boss2.get("addsSpawned", 0)), adds_before + 4, "boss summons: 4 reinforcements spawned (2 skeleton_warrior + 2 bone_archer)")
	var adds_alive := 0
	var adds_in_arena := true
	var adds_kinds: Dictionary = {}
	for st in _alive_enemies(mission_node):
		if st == mission_node.boss_state:
			continue
		adds_alive += 1
		if not ids_before.has(str(st.get("id", ""))):
			adds_kinds[str(st.get("enemyId", ""))] = int(adds_kinds.get(str(st.get("enemyId", "")), 0)) + 1
		var ax: float = (st["c"] as Combatant).position.x
		if ax < 12500.0 or ax > 13600.0:
			adds_in_arena = false
	_check(adds_alive >= 4, "boss summons: reinforcements are alive on the field (%d adds)" % adds_alive)
	_check(adds_in_arena, "boss summons: adds spawn inside the arena bounds (12500..13600)")
	_eq(int(adds_kinds.get("skeleton_warrior", 0)), 2, "boss summons: 2 skeleton_warrior adds")
	_eq(int(adds_kinds.get("bone_archer", 0)), 2, "boss summons: 2 bone_archer adds")
	var add_logs_tail: String = str((mission_node.enemy_spawn_log[mission_node.enemy_spawn_log.size() - 1] as Dictionary).get("waveId", ""))
	_eq(add_logs_tail, "boss_adds", "boss summons: logged with waveId boss_adds")
	_check(_events_of(dbg.get("bossEvents", []), "reinforcements").size() >= 1, "boss summons: reinforcements event logged")
	# Cap: never more than 6 adds.
	mission_node._boss_summon({"abilityId": "vespera_skeleton_summoning", "summons": [{"enemyId": "skeleton_warrior", "count": 4}]})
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
	_eq(str(boss_p2.get("phaseId", "")), "phase_2", "phase 2: Vespera enters phase_2 at <= 50% HP")
	_check(int(boss_p2.get("phaseChanges", 0)) >= 1, "phase 2: phase change counted")
	_eq(_events_of(dbg.get("bossEvents", []), "phase_changed").size(), 1, "phase 2: phase_changed event logged once")
	_check(str(mission_node.hud.toast_text).find("VESPERA: NECROMANCER QUEEN") >= 0, "phase 2: enter toast from data (%s)" % str(mission_node.hud.toast_text))
	# Kill the adds to keep the death phase clean.
	for st in _alive_enemies(mission_node):
		if st != mission_node.boss_state:
			_keep_hero_alive(mission_node)
			_kill_enemy(mission_node, st)
	await _wait_physics(3)
	_keep_hero_alive(mission_node)
	# Phase never returns to phase_1.
	boss_c.stats.hp = hp_max * 0.8
	await _wait_physics(2)
	_eq(str((mission_node.get_debug_state().get("boss", {}) as Dictionary).get("phaseId", "")), "phase_2", "phase 2: never goes back to phase 1")
	boss_c.stats.hp = hp_max * 0.49
	await _wait_physics(2)

	# --- Boss death: defeat video cutscene (closed at once in headless), victory cue, win rule needs all 4 scholars ---
	var spawns_before: int = mission_node.enemy_spawn_log.size()
	_keep_hero_alive(mission_node)
	mission_node.boss_state["scripted"] = false
	boss_c.invulnerable = false
	boss_c.take_damage(mission_node.hero.stats.snapshot(), {"id": "test_kill", "name": "Test Kill", "baseDamage": 99999.0, "damageScale": 1.0}, {"source_id": mission_node.hero.id, "allow_crit": false})
	await _wait_physics(3)
	_keep_hero_alive(mission_node)
	dbg = mission_node.get_debug_state()
	var boss5: Dictionary = dbg.get("boss", {})
	_eq(str(boss5.get("phase", "")), "dead", "death: boss phase = dead")
	_eq(bool(boss5.get("dead", false)), true, "death: boss dead flag")
	_eq(bool(dbg.get("spawnsStopped", false)), true, "death: normal encounter spawning stopped")
	_eq(str(dbg.get("musicCue", "")), "mission_3_victory", "death: victory music cue from Mission 3 data")
	_check(_music_logged(dbg, "mission_3_victory"), "death: mission_3_victory logged")
	_eq(_events_of(dbg.get("bossEvents", []), "boss_defeated").size(), 1, "death: boss_defeated event logged")
	_eq(_alive_enemies(mission_node).size(), 0, "death: no enemies alive")
	_eq(str(mission_node.enemy_views.get(VESPERA_ID, {}).get("anim", "")), "die", "death: Vespera sprite plays the die animation")
	_eq(str(dbg.get("overlay", "")), "none", "death: victory sequence plays before the Mission Success screen")
	var dcut_dbg: Dictionary = boss5.get("defeatCutscene", {}) if boss5.get("defeatCutscene", {}) is Dictionary else {}
	_eq(str(dcut_dbg.get("id", "")), "mission_3_boss_defeat", "death: defeat cutscene id from data")
	_check(not bool(dcut_dbg.get("active", true)), "death: defeat cutscene finished (video closed in headless)")
	_eq(str(dcut_dbg.get("state", "")), "unavailable", "death: defeat cutscene state unavailable in headless")
	_eq(_events_of(dbg.get("bossEvents", []), "defeat_cutscene_started").size(), 1, "death: defeat_cutscene_started event logged")
	_eq(_events_of(dbg.get("bossEvents", []), "defeat_cutscene_ended").size(), 1, "death: defeat_cutscene_ended event logged")
	_check(mission_node._boss_cutscene_debug().is_empty(), "death: defeat video overlay freed")
	_near(float(boss5.get("deathLeft", 9.0)), 0.0, 0.01, "death: death timer cleared after the defeat video closes in headless")
	_check(str(mission_node.hud.toast_text).find("RESCUE THE REMAINING CIVILIANS TO WIN") >= 0, "death: win-rule hint toast after the defeat video closes with 3/4 scholars (%s)" % str(mission_node.hud.toast_text))
	var hb6: Dictionary = mission_node.hud_boss_state()
	_check(bool(hb6.get("visible", false)) and str(hb6.get("stateLabel", "")) == "DEFEATED", "death: boss bar shows DEFEATED during the death sequence")
	_check(str(boss5.get("clueTitle", "")) == "AN ANCIENT TABLET", "death: clue title AN ANCIENT TABLET from data")
	_check(str(boss5.get("clueLine", "")).find("Temple of Mirrors") >= 0, "death: clue line points to the Temple of Mirrors (%s)" % str(boss5.get("clueLine", "")))
	_eq(mission_node.enemy_spawn_log.size(), spawns_before, "death: no new enemies spawn during the death sequence")
	await _wait_physics(240)
	_keep_hero_alive(mission_node)
	dbg = mission_node.get_debug_state()
	_eq(mission_node.civilian_mgr.rescued_count(), 3, "win rule: 3/4 scholars rescued when Vespera dies")
	_eq(str(dbg.get("overlay", "")), "none", "win rule: boss dead with 3/4 scholars does not end the mission")
	_eq(str(mission_node.hud_objective_state().get("goal", "")), "RESCUE THE REMAINING CIVILIANS", "win rule: objective asks for the missing scholars")
	_check(str(mission_node.hud.toast_text).find("RESCUE THE REMAINING CIVILIANS TO WIN") >= 0, "death: win-rule hint toast with 3/4 scholars (%s)" % str(mission_node.hud.toast_text))
	_force_rescue(mission_node, "civ_scholar_2")
	await _wait_physics(3)
	_eq(mission_node.civilian_mgr.rescued_count(), 4, "win rule: all 4 scholars rescued")
	var success: bool = await _wait_until(func() -> bool: return str(mission_node.get_debug_state().get("overlay", "")) == "success", 180)
	_check(success, "victory: Mission Success screen appears once Vespera is dead and all 4 scholars are rescued")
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
	_check(mission_node.progression.is_completed(M3_ID), "success: progression manager recorded the Mission 3 completion")
	_eq(mission_node.progression.completion_count(M3_ID), 1, "success: Mission 3 completion stored once")
	_check(_events_of(dbg.get("progressionEvents", []), "mission_success").size() == 1, "success: mission_success progression event")
	_eq(mission_node._boss_defeated_label(), "VESPERA, THE NECROMANCER QUEEN", "success: boss defeated line from Mission 3 data")
	_eq(str(((mission_node.mission.get("completion", {}) as Dictionary)).get("title", "")).to_upper(), "MISSION SUCCESS", "success: completion title MISSION SUCCESS")
	_check(str(((mission_node.mission.get("completion", {}) as Dictionary)).get("summary", "")).find("Temple of Mirrors") >= 0, "success: summary names the Temple of Mirrors")
	_eq(bool(mission_node.hud_boss_state().get("visible", true)), false, "success: boss bar hidden behind the overlay")
	_eq(bool(mission_node.hero_node.active), false, "success: hero input disabled on the success screen")

	# --- Next Mission on Mission 3 -> MORE MISSIONS COMING SOON (no further mission in data) ---
	var nav: Array = []
	mission_node.navigate.connect(func(screen_name: String, payload: Dictionary) -> void:
		nav.append({"screen": screen_name, "payload": payload})
	)
	mission_node._on_next_mission_pressed()
	await _wait_frames(3)
	dbg = mission_node.get_debug_state()
	_eq(str(dbg.get("overlay", "")), "coming_soon", "next: Mission 3 has no next mission -> MORE MISSIONS COMING SOON state")
	_eq(nav.size(), 0, "next: no navigate signal for coming soon")
	var ob2: Dictionary = dbg.get("overlayButtons", {})
	_check(ob2.has("soon_replay") and ob2.has("soon_menu"), "coming soon: Replay Mission + Return to Main Menu buttons shown")
	_check(not ob2.has("next") and not ob2.has("replay") and not ob2.has("menu"), "coming soon: success buttons hidden")
	var pe: Array = _events_of(dbg.get("progressionEvents", []), "next_pressed")
	_eq(pe.size(), 1, "coming soon: next_pressed logged once")
	_check(str((pe[0] as Dictionary).get("nextMissionId", "x")) == "", "coming soon: next mission id is empty after Mission 3")
	_eq(_events_of(dbg.get("progressionEvents", []), "coming_soon").size(), 1, "coming soon: coming_soon event logged")
	_eq(str((dbg.get("progression", {}) as Dictionary).get("comingSoonTitle", "")), "MORE MISSIONS COMING SOON", "coming soon: title text")
	_eq(str((dbg.get("progression", {}) as Dictionary).get("comingSoonLine", "")), MissionProgression.COMING_SOON_LINE, "coming soon: line text from progression manager")
	_eq(mission_node.progression.load_count, 0, "coming soon: no mission load requested")
	mission_node._on_next_mission_pressed()
	await _wait_frames(2)
	_eq(str(mission_node.get_debug_state().get("overlay", "")), "coming_soon", "coming soon: pressing Next again keeps the screen")
	_eq(_events_of(mission_node.get_debug_state().get("progressionEvents", []), "coming_soon").size(), 1, "coming soon: no duplicate coming_soon event")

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
	_eq(str(_civ_dbg(dbg, "civ_scholar_1").get("state", "")), "tied", "replay: civ_scholar_1 tied again")
	_eq(str(_civ_dbg(dbg, "civ_scholar_3").get("state", "")), "tied", "replay: civ_scholar_3 tied again")
	_eq((dbg.get("hazards", []) as Array).size(), 3, "replay: 3 hazard lanes rebuilt")
	var hz_r: Dictionary = _hazard_dbg(dbg, HAZARD_ID)
	_eq(int(hz_r.get("hits", -1)), 0, "replay: hazard hits reset")
	_eq(int(hz_r.get("volleys", -1)), 0, "replay: hazard cycles reset")
	_eq((dbg.get("hazardEvents", []) as Array).size(), 0, "replay: hazard event log reset")
	_eq(str(dbg.get("currentSection", "")), "graveyard_gate", "replay: back to section 1 graveyard_gate")
	_check(absf(mission_node.hero.position.x - float(mission_node.get_debug_state().get("mission", {}).get("spawnX", 96.0))) < 1.0, "replay: hero back at the start")
	_eq(str(dbg.get("musicCue", "")), "", "replay: music hook reset (waits for the new run)")
	_eq(bool(mission_node.hero_node.active), true, "replay: hero controllable again")
	_eq(mission_node.hud_title(), "MISSION 3 - THE FORGOTTEN GRAVEYARD", "replay: HUD title still Mission 3")

	keep_alive_node = null
	mission_node.queue_free()
	await _wait_frames(3)
	MissionProgression.reset_completions()
	if had_profile:
		var tmp_abs := ProjectSettings.globalize_path("user://test_mission3_profile.json")
		if FileAccess.file_exists("user://test_mission3_profile.json"):
			DirAccess.remove_absolute(tmp_abs)
		prof.call("set_storage_path", "user://profile.json")


# ---------------------------------------------------------------------------
# D. Mission 2 -> Next Mission -> Mission 3
# ---------------------------------------------------------------------------

func _section_next_mission_flow() -> void:
	section_name = "next_mission"
	MissionProgression.reset_completions()
	var prof: Node = root.get_node_or_null("Profile")
	var had_profile := prof != null
	if had_profile:
		prof.call("set_storage_path", "user://test_mission3_profile.json")
		prof.call("reset_profile")
	var hero := _hero_def("archer")
	var hero_name := str(hero.get("name", "Archer"))
	var m2 = load("res://src/mission/mission.gd").new()
	m2.setup({
		"mode": "solo", "heroId": "archer", "heroName": hero_name,
		"missionId": M2_ID, "missionName": "Blackthorn Fortress", "cutsceneDone": true,
		"players": [{"slot": 0, "name": "PLAYER 1", "heroId": "archer", "heroName": hero_name}],
	})
	root.add_child(m2)
	keep_alive_node = m2
	await _wait_frames(4)
	var dbg: Dictionary = m2.get_debug_state()
	_eq(str((dbg.get("mission", {}) as Dictionary).get("id", "")), M2_ID, "M2: Mission 2 node loaded (data-driven strings intact)")
	_check(m2.hud_title().find("MISSION 2 - BLACKTHORN FORTRESS") >= 0, "M2: HUD title unchanged (%s)" % m2.hud_title())
	# Shortcut to a win: all 4 prisoners freed, jump to the boss trigger.
	for cid in ["civ_prisoner_1", "civ_prisoner_2", "civ_prisoner_3", "civ_prisoner_4"]:
		_force_rescue(m2, cid)
	_eq(m2.civilian_mgr.rescued_count(), 4, "M2: 4 prisoners rescued (shortcut)")
	_tp(m2, 12576.0)
	_keep_hero_alive(m2)
	# M2 has a boss arrival video: in a headless run the video overlay closes at once ("unavailable").
	var fight0: bool = await _wait_until(func() -> bool: return not m2.boss.is_empty() and str(m2.boss.get("phase", "")) == "fight", 40)
	_check(fight0, "M2: boss fight starts at the courtyard threshold (arrival video closes at once in headless)")
	if bool(m2._cine.get("cutsceneActive", false)):
		m2._on_boss_cutscene_finished("skipped")
	await _wait_physics(3)
	dbg = m2.get_debug_state()
	_eq(str((dbg.get("boss", {}) as Dictionary).get("phase", "")), "fight", "M2: boss fight starts after the arrival cutscene")
	var boss_c: Combatant = m2.boss_state["c"]
	_keep_hero_alive(m2)
	boss_c.invulnerable = false
	boss_c.take_damage(m2.hero.stats.snapshot(), {"id": "test_kill", "name": "Test Kill", "baseDamage": 99999.0, "damageScale": 1.0}, {"source_id": m2.hero.id, "allow_crit": false})
	await _wait_physics(4)
	_keep_hero_alive(m2)
	dbg = m2.get_debug_state()
	_eq(str((dbg.get("boss", {}) as Dictionary).get("phase", "")), "dead", "M2: Kael defeated")
	if m2._boss_defeat_cutscene_playing:
		m2._on_boss_cutscene_finished("skipped")
		await _wait_physics(2)
	var success: bool = await _wait_until(func() -> bool: return str(m2.get_debug_state().get("overlay", "")) == "success", 180)
	_check(success, "M2: Mission Success overlay appears")
	var nav: Array = []
	m2.navigate.connect(func(screen_name: String, payload: Dictionary) -> void:
		nav.append({"screen": screen_name, "payload": payload})
	)
	m2._on_next_mission_pressed()
	await _wait_frames(3)
	dbg = m2.get_debug_state()
	_eq(nav.size(), 1, "M2 next: Next Mission emits navigate once")
	if nav.size() == 1:
		_eq(str((nav[0] as Dictionary).get("screen", "")), "mission", "M2 next: navigate target screen 'mission'")
		var payload: Dictionary = ((nav[0] as Dictionary).get("payload", {}) as Dictionary).duplicate(true)
		_eq(str(payload.get("missionId", "")), M3_ID, "M2 next: payload carries mission_3_forgotten_graveyard")
		_eq(str(payload.get("heroId", "")), "archer", "M2 next: payload keeps the hero")
		_check(payload.has("players"), "M2 next: payload keeps the party")
		var pe: Array = _events_of(dbg.get("progressionEvents", []), "next_pressed")
		_eq(pe.size(), 1, "M2 next: next_pressed logged once")
		_eq(str((pe[0] as Dictionary).get("nextMissionId", "")) if pe.size() > 0 else "", M3_ID, "M2 next: next_pressed carries Mission 3 id")
		_eq(_events_of(dbg.get("progressionEvents", []), "coming_soon").size(), 0, "M2 next: no coming_soon event after Mission 2")
		_eq(str(m2.get_debug_state().get("overlay", "")), "success", "M2 next: the success overlay stays up until the app switches screens")
		# Mission 3 has a pre-mission cutscene video (mission_3_intro): BEGIN opens
		# the cutscene screen, and the app then opens the mission with cutsceneDone.
		payload["mode"] = "solo"
		keep_alive_node = null
		m2.queue_free()
		await _wait_frames(3)
		var m3 = load("res://src/mission/mission.gd").new()
		m3.setup(payload)
		root.add_child(m3)
		keep_alive_node = m3
		await _wait_frames(4)
		var dbg3: Dictionary = m3.get_debug_state()
		_eq(str((dbg3.get("mission", {}) as Dictionary).get("id", "")), M3_ID, "M3 node: loaded from the Next Mission payload")
		_eq(str((dbg3.get("encounter", {}) as Dictionary).get("id", "")), M3_ENCOUNTER, "M3 node: full Mission 3 encounter selected")
		_eq(m3.hud_title(), "MISSION 3 - THE FORGOTTEN GRAVEYARD", "M3 node: HUD title is Mission 3")
		_eq(str(dbg3.get("overlay", "")), "none", "M3 node: no overlay")
		_eq(bool((dbg3.get("story", {}) as Dictionary).get("active", false)), false, "M3 node: story card waits for BEGIN")
		_eq(str(dbg3.get("musicCue", "")), "", "M3 node: mission music does not start before BEGIN")
		var nav3: Array = []
		m3.navigate.connect(func(screen_name: String, pl: Dictionary) -> void:
			nav3.append({"screen": screen_name, "payload": pl})
		)
		m3._begin_mission()
		await _wait_frames(3)
		_eq(nav3.size(), 1, "M3 node: BEGIN navigates to the pre-mission cutscene (one navigation)")
		if nav3.size() == 1:
			_eq(str((nav3[0] as Dictionary).get("screen", "")), "cutscene", "M3 node: BEGIN opens the cutscene screen")
			var cpay: Dictionary = (nav3[0] as Dictionary).get("payload", {}) if (nav3[0] as Dictionary).get("payload", {}) is Dictionary else {}
			var ccut: Dictionary = cpay.get("cutscene", {}) if cpay.get("cutscene", {}) is Dictionary else {}
			_eq(str(ccut.get("id", "")), "mission_3_intro", "M3 node: cutscene payload carries mission_3_intro from data")
			_eq(str(ccut.get("video", "")), "res://assets/video/mission_3_intro.ogv", "M3 node: cutscene payload carries the Mission 3 intro video")
			_eq(str(cpay.get("missionId", "")), M3_ID, "M3 node: cutscene payload keeps the mission id")
			_eq(str(cpay.get("next", "")), "mission", "M3 node: cutscene returns to the mission screen")
			_eq(str(cpay.get("context", "")), "solo", "M3 node: cutscene context solo")
			var npay: Dictionary = cpay.get("nextPayload", {}) if cpay.get("nextPayload", {}) is Dictionary else {}
			_check(bool(npay.get("cutsceneDone", false)), "M3 node: cutscene nextPayload carries cutsceneDone: true")
			_eq(str(npay.get("missionId", "")), M3_ID, "M3 node: cutscene nextPayload keeps the mission id")
			dbg3 = m3.get_debug_state()
			_eq(bool(dbg3.get("briefing", false)), true, "M3 node: briefing stays up while the cutscene is requested")
			_check(not bool((dbg3.get("story", {}) as Dictionary).get("active", true)), "M3 node: no story card before the cutscene plays")
			_eq(str(dbg3.get("musicCue", "")), "", "M3 node: mission music does not start before the cutscene")
			# Back from the cutscene: the app opens the mission with cutsceneDone;
			# the mission starts at once (no briefing, no section 1 story card).
			npay["mode"] = "solo"
			keep_alive_node = null
			m3.queue_free()
			await _wait_frames(3)
			var m3b = load("res://src/mission/mission.gd").new()
			m3b.setup(npay)
			root.add_child(m3b)
			keep_alive_node = m3b
			await _wait_frames(4)
			dbg3 = m3b.get_debug_state()
			_eq(str((dbg3.get("mission", {}) as Dictionary).get("id", "")), M3_ID, "M3 node: mission loads after the cutscene")
			_eq(bool((dbg3.get("story", {}) as Dictionary).get("active", true)), false, "M3 node: no story card after the pre-mission cutscene (cutsceneDone)")
			_eq(bool(m3b.hero_node.active), true, "M3 node: hero active right after the cutscene")
			_eq(m3b._player_locked(), false, "M3 node: input unlocked right after the cutscene")
			_eq(str(dbg3.get("currentSection", "")), "graveyard_gate", "M3 node: section 1 graveyard_gate active after the cutscene")
			_eq(str(dbg3.get("musicCue", "")), "mission_3_explore", "M3 node: exploration cue set after the cutscene")
			keep_alive_node = null
			m3b.queue_free()
			await _wait_frames(3)
	MissionProgression.reset_completions()
	if had_profile:
		var tmp_abs := ProjectSettings.globalize_path("user://test_mission3_profile.json")
		if FileAccess.file_exists("user://test_mission3_profile.json"):
			DirAccess.remove_absolute(tmp_abs)
		prof.call("set_storage_path", "user://profile.json")
