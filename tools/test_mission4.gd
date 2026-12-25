extends SceneTree
##
## Mission 4 headless test: The Temple of Mirrors.
##   A. Data + progression (missions.json, enemies.json, encounters.json, nextMissionId chain)
##   B. Gorgon faction (petrified_guardian, gorgon_stalker, petrified_sentinel) and the
##      Thyria boss AI lab (6 attacks, minPhase 2 gates, Mirror Illusion / Serpent Army
##      summons, phase 2 at 50% HP)
##   C. Full Mission 4 scene: data-driven text, temple_of_mirrors theme, 16 gorgon waves
##      + boss, mirror-beam hazard lanes (warning -> flash -> hit / dodge / knockback),
##      captured traveller rescue, Thyria arrival video cutscene (headless: closes at
##      once), reinforcements, phase 2, death + defeat video cutscene, win rule,
##      MISSION SUCCESS, Next Mission -> MORE MISSIONS COMING SOON, replay reset
##   D. Mission 3 -> Next Mission -> Mission 4 (payload, pre-mission cutscene
##      mission_4_intro, return with cutsceneDone -> hero control)
##
## Mission 4 has three cutscene videos: mission_4_intro (BEGIN -> cutscene screen),
## mission_4_boss_thyria (boss arrival overlay) and mission_4_boss_defeat (overlay
## after the boss dies). The in-engine thyria_intro and the 3.8 s Eye of Truth
## death clue stay in data as fallbacks.
##

const EngineScript = preload("res://src/combat/combat_engine.gd")
const RulesScript = preload("res://src/combat/combat_rules.gd")
const CombatantScript = preload("res://src/combat/combatant.gd")
const EnemyAIScript = preload("res://src/combat/enemy_ai.gd")

const GROUND := 320.0
const DT := 0.02
const M3_ID := "mission_3_forgotten_graveyard"
const M4_ID := "mission_4_temple_of_mirrors"
const M4_ENCOUNTER := "m4_temple_of_mirrors"
const M4_SLICE := "m4_mirror_slice"
const THYRIA_ID := "boss_thyria"
const THYRIA_SLOTS := {
	"thyria_mirror_illusion": 0, "thyria_petrifying_gaze": 1, "thyria_serpent_strike": 2,
	"thyria_stone_curse": 3, "thyria_serpent_army": 4, "thyria_stone_prison": 5,
}
const M4_SECTION_IDS := [
	"temple_gate", "marble_steps", "hall_of_mirrors", "petrified_gallery", "gorgon_roost", "pillar_vault",
	"mirror_court", "oracle_chamber", "sun_terrace", "queens_antechamber", "inner_sanctum", "thyria_throne",
]
const HAZARD_ID := "hall_of_mirrors_beam"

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
	print("MISSION 4 TEST: %d passed, %d failed" % [passed, failed])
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
	var m3: Dictionary = _mission_def(M3_ID)
	var m4: Dictionary = _mission_def(M4_ID)
	_check(not m4.is_empty(), "missions.json: mission_4_temple_of_mirrors exists")
	_eq(str(m3.get("nextMissionId", "")), M4_ID, "Mission 3 nextMissionId -> mission_4_temple_of_mirrors")
	_check(m4.get("nextMissionId", "missing") == null, "Mission 4 nextMissionId is null (last mission in data)")
	_eq(m4.get("order", 0), 4, "Mission 4 order 4")
	_eq(int(m4.get("order", 0)), int(m3.get("order", 0)) + 1, "mission orders stay contiguous")
	_eq(str(m4.get("chapter", "")), "Mission 4", "Mission 4 chapter")
	_eq(str(m4.get("name", "")), "The Temple of Mirrors", "Mission 4 name")
	_eq(str(m4.get("encounterId", "")), M4_SLICE, "Mission 4 encounterId is the compact slice (full layout is the default entry)")
	_eq(str(m4.get("environmentTheme", "")), "temple_of_mirrors", "Mission 4 theme temple_of_mirrors")
	_eq(str(m4.get("enemyPlural", "")), "GORGONS", "Mission 4 enemy plural GORGONS")
	_eq(str(m4.get("advanceGoal", "")), "PUSH DEEPER INTO THE TEMPLE OF MIRRORS", "advance goal from data")
	_eq(str(m4.get("clearGoal", "")), "CLEAR THE GORGONS IN THIS AREA", "clear goal from data")
	var music: Dictionary = m4.get("music", {})
	_eq(str(music.get("exploration", "")), "mission_4_explore", "music exploration mission_4_explore")
	_eq(str(music.get("combat", "")), "mission_4_combat", "music combat mission_4_combat")
	_eq(str(music.get("boss", "")), "boss_thyria", "music boss boss_thyria")
	_eq(str(music.get("victory", "")), "mission_4_victory", "music victory mission_4_victory")
	_eq(str(music.get("ambience", "")), "hall", "ambience hall")
	var sections: Array = m4.get("sections", [])
	_eq(sections.size(), 12, "Mission 4 has 12 sections")
	var sec_ids: Array = []
	for sec in sections:
		sec_ids.append(str((sec as Dictionary).get("id", "")))
	_eq(sec_ids, M4_SECTION_IDS, "section ids match the temple route")
	var story: Dictionary = m4.get("storyCard", {})
	_eq(str(story.get("headline", "")), "INTO THE TEMPLE OF MIRRORS", "story card headline")
	_eq((story.get("roadAhead", []) as Array).size(), 4, "story card 4 road-ahead lines")
	_check(str(story.get("footer", "")).find("12 SECTIONS") >= 0, "story card footer names 12 sections")
	var brief: Dictionary = m4.get("briefingCard", {})
	_eq((brief.get("summary", []) as Array).size(), 3, "briefing card 3 lines")
	_check(str(m4.get("briefing", "")).find("Petrified") >= 0 and str(m4.get("briefing", "")).find("Petrifed") < 0, "briefing text uses the spelling 'Petrified'")
	var completion: Dictionary = m4.get("completion", {})
	_check(str(completion.get("summary", "")).find("Skyreach Peaks") >= 0, "completion summary hooks the Skyreach Peaks")
	_eq(str(completion.get("bossDefeated", "")), "Thyria, the Gorgon Queen", "completion bossDefeated line")
	_check(not completion.has("nextMissionId"), "completion has no nextMissionId (last mission)")
	var civs: Array = m4.get("civilians", [])
	_eq(civs.size(), 4, "Mission 4 has 4 captured civilians")
	var boss_cfg: Dictionary = m4.get("boss", {})
	_eq(str(boss_cfg.get("enemyId", "")), "thyria", "mission boss enemyId thyria")
	_eq(str(boss_cfg.get("introCinematicId", "")), "thyria_intro", "mission boss introCinematicId thyria_intro")
	var m4cut: Dictionary = m4.get("cutscene", {}) if m4.get("cutscene", {}) is Dictionary else {}
	_eq(str(m4cut.get("id", "")), "mission_4_intro", "Mission 4 cutscene id mission_4_intro")
	_eq(str(m4cut.get("video", "")), "res://assets/video/mission_4_intro.ogv", "Mission 4 cutscene video path")
	_eq(bool(m4cut.get("skippable", false)), true, "Mission 4 intro cutscene is skippable")
	_near(float(m4cut.get("durationSeconds", 0.0)), 53.0, 0.01, "Mission 4 intro cutscene duration 53 s")

	# --- Enemy data: the gorgon faction ---
	var en: Array = enemies_data.get("enemies", [])
	_eq(en.size(), 15, "enemies.json: 15 enemies")
	var by_id: Dictionary = {}
	var factions: Dictionary = {}
	for e in en:
		by_id[str((e as Dictionary).get("id", ""))] = e
		factions[str((e as Dictionary).get("factionId", ""))] = true
	_check(factions.has("gorgons"), "enemies.json: gorgons faction present")
	for eid in ["petrified_guardian", "gorgon_stalker", "petrified_sentinel", "thyria"]:
		_check(by_id.has(eid), "enemies.json: %s exists" % eid)
		if by_id.has(eid):
			_eq(str((by_id[eid] as Dictionary).get("factionId", "")), "gorgons", "%s faction gorgons" % eid)
	var guardian: Dictionary = by_id.get("petrified_guardian", {})
	var stalker: Dictionary = by_id.get("gorgon_stalker", {})
	var sentinel: Dictionary = by_id.get("petrified_sentinel", {})
	var thyria: Dictionary = by_id.get("thyria", {})
	_eq(int((guardian.get("stats", {}) as Dictionary).get("hp", 0)), 75, "petrified_guardian hp 75")
	_eq(int((stalker.get("stats", {}) as Dictionary).get("hp", 0)), 42, "gorgon_stalker hp 42")
	_eq(int((sentinel.get("stats", {}) as Dictionary).get("hp", 0)), 120, "petrified_sentinel hp 120")
	_eq(int((thyria.get("stats", {}) as Dictionary).get("hp", 0)), 2600, "thyria hp 2600")
	_eq((thyria.get("attacks", []) as Array).size(), 6, "thyria has 6 attacks")
	var atk_ids: Array = []
	for a in thyria.get("attacks", []):
		atk_ids.append(str((a as Dictionary).get("id", "")))
	for id in THYRIA_SLOTS.keys():
		_check(atk_ids.has(id), "thyria attack %s present" % str(id))
	var t_phases: Array = thyria.get("phases", [])
	_eq(t_phases.size(), 2, "thyria has 2 phases")
	if t_phases.size() == 2:
		_eq(int((t_phases[1] as Dictionary).get("hpAtOrBelowPercent", 0)), 50, "phase 2 at <= 50% HP")
		_eq(str((t_phases[1] as Dictionary).get("enterToast", "")), "THYRIA: GORGON QUEEN", "phase 2 toast from data")
	var t_intro: Dictionary = (thyria.get("boss", {}) as Dictionary).get("intro", {})
	_eq(str(t_intro.get("cinematicId", "")), "thyria_intro", "thyria intro cinematicId")
	_eq(str(t_intro.get("musicCue", "")), "boss_thyria", "thyria intro music cue")
	_eq(str(t_intro.get("name", "")), "THYRIA, THE GORGON QUEEN", "thyria intro name plate")
	_eq(str(t_intro.get("title", "")), "MISTRESS OF THE TEMPLE OF MIRRORS", "thyria intro title")
	var t_death: Dictionary = (thyria.get("boss", {}) as Dictionary).get("death", {})
	_eq(str(t_death.get("clueTitle", "")), "THE EYE OF TRUTH", "death clue title THE EYE OF TRUTH")
	_check(str(t_death.get("clueLine", "")).find("Skyreach Peaks") >= 0, "death clue line points to the Skyreach Peaks")
	_eq(int((t_death.get("durationSeconds", 0)) + 0.5), 4, "death sequence about 3.8 s")

	# --- Encounter data ---
	var enc: Dictionary = _encounter(M4_ENCOUNTER)
	_check(not enc.is_empty(), "encounters.json: m4_temple_of_mirrors exists")
	_eq(bool(enc.get("default", false)), true, "m4_temple_of_mirrors is the default Mission 4 layout")
	_check(float(enc.get("enemyHpScale", 0.0)) > 1.0, "encounter enemyHpScale scales enemy HP")
	var waves: Array = enc.get("waves", [])
	_eq(waves.size(), 17, "17 waves (16 regular + boss)")
	var totals: Dictionary = {"petrified_guardian": 0, "gorgon_stalker": 0, "petrified_sentinel": 0}
	for w in waves:
		if str((w as Dictionary).get("trigger", "")) == "boss_intro":
			continue
		for sp in (w as Dictionary).get("spawns", []):
			var eid0 := str((sp as Dictionary).get("enemyId", ""))
			totals[eid0] = int(totals.get(eid0, 0)) + 1
	_eq(int(totals.get("petrified_guardian", 0)), 31, "regular spawns: 31 petrified_guardian")
	_eq(int(totals.get("gorgon_stalker", 0)), 25, "regular spawns: 25 gorgon_stalker")
	_eq(int(totals.get("petrified_sentinel", 0)), 6, "regular spawns: 6 petrified_sentinel")
	var hzs: Array = enc.get("hazards", [])
	_eq(hzs.size(), 3, "3 mirror beam hazard lanes")
	for hz in hzs:
		_eq(str((hz as Dictionary).get("kind", "")), "mirror_beam", "hazard %s kind mirror_beam" % str((hz as Dictionary).get("id", "")))
	_eq((enc.get("civilians", []) as Array).size(), 4, "4 captured civilians in the layout")
	_eq((enc.get("loot", []) as Array).size(), 10, "10 loot containers in the layout")
	_check(not enc.has("cutscene"), "encounter has no cutscene key (the pre-mission cutscene is on the mission)")
	var bcfg: Dictionary = enc.get("boss", {})
	_eq(str(bcfg.get("enemyId", "")), "thyria", "encounter boss enemyId thyria")
	var bcut: Dictionary = bcfg.get("cutscene", {}) if bcfg.get("cutscene", {}) is Dictionary else {}
	_eq(str(bcut.get("id", "")), "mission_4_boss_thyria", "m4 boss arrival cutscene id mission_4_boss_thyria")
	_eq(str(bcut.get("video", "")), "res://assets/video/mission_4_boss_thyria.ogv", "m4 boss arrival cutscene video path")
	_eq(bool(bcut.get("skippable", false)), true, "m4 boss arrival cutscene is skippable")
	_near(float(bcut.get("durationSeconds", 0.0)), 31.0, 0.01, "m4 boss arrival cutscene duration 31 s")
	_near(float(bcut.get("holdSeconds", 0.0)), 45.0, 0.01, "m4 boss arrival cutscene online hold 45 s")
	_check(float(bcut.get("holdSeconds", 0.0)) >= float(bcut.get("durationSeconds", 0.0)), "m4 boss arrival hold outlasts the video")
	var dcut: Dictionary = bcfg.get("defeatCutscene", {}) if bcfg.get("defeatCutscene", {}) is Dictionary else {}
	_eq(str(dcut.get("id", "")), "mission_4_boss_defeat", "m4 boss defeat cutscene id mission_4_boss_defeat")
	_eq(str(dcut.get("video", "")), "res://assets/video/mission_4_boss_defeat.ogv", "m4 boss defeat cutscene video path")
	_eq(bool(dcut.get("skippable", false)), true, "m4 boss defeat cutscene is skippable")
	_near(float(dcut.get("durationSeconds", 0.0)), 42.0, 0.01, "m4 boss defeat cutscene duration 42 s")
	for vid in ["res://assets/video/mission_4_intro.ogv", "res://assets/video/mission_4_boss_thyria.ogv", "res://assets/video/mission_4_boss_defeat.ogv"]:
		_check(FileAccess.file_exists(vid), "video file exists: %s" % vid)
		if FileAccess.file_exists(vid):
			var vf := FileAccess.open(vid, FileAccess.READ)
			var vmagic := vf.get_buffer(4).get_string_from_ascii() if vf != null else ""
			var vlen := vf.get_length() if vf != null else 0
			_eq(vmagic, "OggS", "%s is an Ogg Theora file" % vid)
			_check(vlen > 500 * 1024, "%s is not a stub (%d bytes)" % [vid, vlen])
	var slice: Dictionary = _encounter(M4_SLICE)
	_check(not slice.is_empty(), "encounters.json: m4_mirror_slice exists")
	_eq((slice.get("waves", []) as Array).size(), 4, "m4_mirror_slice: 4 waves")
	_eq((slice.get("civilians", []) as Array).size(), 4, "m4_mirror_slice: 4 civilians")
	_eq((encounters_data.get("encounters", []) as Array).size(), 8, "encounters.json: 8 encounters total")

	# --- Progression chain ---
	MissionProgression.reset_completions()
	var mp := MissionProgression.new()
	_eq(mp.order.size(), 4, "progression manager loads 4 missions")
	_eq(mp.next_after(M3_ID), M4_ID, "next_after(Mission 3) -> Mission 4")
	_eq(mp.next_after(M4_ID), "", "next_after(Mission 4) -> none (coming soon)")
	_check(mp.has_next_mission(M3_ID), "has_next_mission true for Mission 3")
	_check(not mp.has_next_mission(M4_ID), "has_next_mission false for Mission 4")
	_eq(str(mp.next_mission_after(M3_ID).get("id", "")), M4_ID, "next mission after Mission 3 from data")
	_eq(str(mp.next_mission_after(M3_ID).get("name", "")), "The Temple of Mirrors", "next mission name after Mission 3 from data")
	_check(mp.next_mission_after(M4_ID).is_empty(), "next mission after Mission 4 is empty (last mission)")
	mp.begin_confirm(M4_ID, [{"id": "p1", "name": "ANNA"}, {"id": "p2", "name": "BRAM"}])
	mp.confirm("p1", "ANNA")
	var c2: Dictionary = mp.confirm("p2", "BRAM")
	_check(bool(c2.get("allConfirmed", false)) and bool(c2.get("comingSoon", false)) and not bool(c2.get("loadNext", false)), "Mission 4 vote: all confirmed -> comingSoon, no load")
	_eq(mp.load_count, 0, "Mission 4 vote never loads a mission")
	MissionProgression.reset_completions()
	await _wait_frames(1)


func arr_int(v: Variant) -> int:
	return int(v)


# ---------------------------------------------------------------------------
# B. Thyria boss AI lab
# ---------------------------------------------------------------------------

func _make_thyria_lab(hero_x: float = 13360.0) -> Dictionary:
	var engine = EngineScript.new(rules, 4244)
	engine.load_buff_defs(buffs_data)
	engine.bounds = Rect2(12800.0, 0.0, 1400.0, 360.0)
	var hero: Combatant = CombatantScript.from_hero(_hero_def("archer"), rules)
	hero.id = "hero"
	hero.team = "hero"
	hero.stats.base_max_hp = 100000.0
	hero.stats.base_max_mana = 100000.0
	hero.stats.hp = 100000.0
	hero.stats.mana = 100000.0
	engine.add_combatant(hero, Vector2(hero_x, GROUND), 1)
	var thy_def: Dictionary = _enemy_def("thyria")
	var st: Dictionary = EnemyAIScript.make_state(THYRIA_ID, thy_def, {"x": 13460.0, "patrolFromX": 13460.0, "patrolToX": 13460.0}, rules, 1.0, "boss_spawn")
	var c: Combatant = st["c"]
	engine.add_combatant(c, Vector2(13360.0 + 100.0, GROUND), -1)
	st["scripted"] = true
	return {"engine": engine, "hero": hero, "st": st, "boss": c}


func _thyria_lab_reset(lab: Dictionary) -> void:
	var engine = lab["engine"]
	var st: Dictionary = lab["st"]
	var boss: Combatant = lab["boss"]
	var hero: Combatant = lab["hero"]
	boss.stats.hp = boss.stats.max_hp()
	boss.downed = false
	boss.alive = true
	boss.cooldowns.clear()
	boss.invulnerable = false
	boss.position = Vector2(13460.0, GROUND)
	boss.knockback_velocity = Vector2.ZERO
	boss.jump_velocity = 0.0
	boss.ground_y = GROUND
	boss.on_ground = true
	boss.facing = -1
	boss.status.buffs.clear()
	hero.stats.hp = hero.stats.base_max_hp
	hero.downed = false
	hero.knockback_velocity = Vector2.ZERO
	hero.position = Vector2(13360.0, GROUND)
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
	st["poise_max"] = 160.0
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
	var lab := _make_thyria_lab()
	var engine = lab["engine"]
	var hero: Combatant = lab["hero"]
	var st: Dictionary = lab["st"]
	var boss: Combatant = lab["boss"]
	var thy_def: Dictionary = _enemy_def("thyria")
	_check(not thy_def.is_empty(), "lab: thyria definition loaded")
	_eq((st["attacks"] as Array).size(), 6, "lab: 6 attack slots")
	_eq(str(st["phase_id"]), "phase_1", "lab: starts in phase_1")
	_eq(str(st["scripted"]), "true", "lab: scripted flag until engaged")

	# --- Picker rules (phase 1) ---
	_thyria_lab_reset(lab)
	var phase1_picks: Dictionary = {}
	for i in 120:
		var pick := EnemyAIScript._boss_choose_attack(st, engine, 100.0)
		if pick >= 0:
			phase1_picks[pick] = int(phase1_picks.get(pick, 0)) + 1
	_check(phase1_picks.has(0), "lab phase 1: Mirror Illusion is pickable in melee")
	_check(phase1_picks.has(1), "lab phase 1: Petrifying Gaze is pickable in melee")
	_check(phase1_picks.has(2), "lab phase 1: Serpent Strike is pickable in melee")
	_check(phase1_picks.has(3), "lab phase 1: Stone Curse is pickable in melee")
	_check(not phase1_picks.has(4), "lab phase 1: Serpent Army is gated to phase 2 (minPhase 2)")
	_check(not phase1_picks.has(5), "lab phase 1: Stone Prison is gated to phase 2 (minPhase 2)")
	var mid_picks: Dictionary = {}
	for i in 80:
		var pick2 := EnemyAIScript._boss_choose_attack(st, engine, 250.0)
		if pick2 >= 0:
			mid_picks[pick2] = int(mid_picks.get(pick2, 0)) + 1
	_check(mid_picks.has(1), "lab: Petrifying Gaze is pickable at range 250")
	_check(not mid_picks.has(2) and not mid_picks.has(3), "lab: Serpent Strike and Stone Curse are not pickable from range 250")
	var far_only_illusion := true
	for i in 80:
		var pick3 := EnemyAIScript._boss_choose_attack(st, engine, 340.0)
		if pick3 != 0:
			far_only_illusion = false
	_check(far_only_illusion, "lab: beyond Petrifying Gaze range only Mirror Illusion is pickable")
	var ready_s: Dictionary = {}
	for a in st["attacks"]:
		ready_s[str((a as Dictionary).get("id", ""))] = a
	_check(EnemyAIScript._boss_attack_ready(st, engine, ready_s["thyria_stone_prison"], 100.0, 1, {}) == false, "lab: Stone Prison not ready in phase 1 (phase number 1)")
	_check(EnemyAIScript._boss_attack_ready(st, engine, ready_s["thyria_stone_prison"], 100.0, 2, {}) == true, "lab: Stone Prison ready in melee in phase 2")
	_check(EnemyAIScript._boss_attack_ready(st, engine, ready_s["thyria_serpent_army"], 100.0, 2, {}) == true, "lab: Serpent Army ready in phase 2 with no adds")
	var weights_p1: Dictionary = ((st["phases"] as Array)[0] as Dictionary).get("attackWeights", {})
	_check(EnemyAIScript._boss_attack_ready(st, engine, ready_s["thyria_petrifying_gaze"], 290.0, 2, weights_p1) == true, "lab: Petrifying Gaze ready at range 290 (range 320 x 0.92)")
	_check(EnemyAIScript._boss_attack_ready(st, engine, ready_s["thyria_petrifying_gaze"], 300.0, 2, weights_p1) == false, "lab: Petrifying Gaze not ready at range 300 (range 320 x 0.92)")
	_check(EnemyAIScript._boss_attack_ready(st, engine, ready_s["thyria_serpent_strike"], 150.0, 2, weights_p1) == true, "lab: Serpent Strike ready at range 150 (range 170 x 0.92)")
	_check(EnemyAIScript._boss_attack_ready(st, engine, ready_s["thyria_serpent_strike"], 160.0, 2, weights_p1) == false, "lab: Serpent Strike not ready at range 160 (range 170 x 0.92)")
	_check(EnemyAIScript._boss_attack_ready(st, engine, ready_s["thyria_stone_curse"], 180.0, 2, weights_p1) == true, "lab: Stone Curse ready at trigger range 180")
	_check(EnemyAIScript._boss_attack_ready(st, engine, ready_s["thyria_stone_curse"], 200.0, 2, weights_p1) == false, "lab: Stone Curse not ready at trigger range 200")

	# --- Attack 0: Mirror Illusion (summon_allies, 2 gorgon_stalker, maxUses 2) ---
	_thyria_lab_reset(lab)
	_force_attack(lab, 0)
	_eq(str(st["last_attack_id"]), "thyria_mirror_illusion", "Mirror Illusion: cast fires")
	var req1: Dictionary = st["summon_request"]
	_check(not req1.is_empty(), "Mirror Illusion: summon_request raised")
	_eq(str(req1.get("abilityId", "")), "thyria_mirror_illusion", "Mirror Illusion: summon_request abilityId")
	_eq((req1.get("summons", []) as Array).size(), 1, "Mirror Illusion: one summon entry")
	_eq(str((req1.get("summons", []) as Array)[0].get("enemyId", "")), "gorgon_stalker", "Mirror Illusion: summons gorgon_stalker")
	_eq(int((req1.get("summons", []) as Array)[0].get("count", 0)), 2, "Mirror Illusion: summons 2 gorgon_stalker")
	_eq(int((st["uses"] as Dictionary).get("thyria_mirror_illusion", 0)), 1, "Mirror Illusion: uses counter 1")
	_check(boss.cooldown_of("thyria_mirror_illusion") > 0.0, "Mirror Illusion: cooldown starts after the cast")
	var weights: Dictionary = ((st["phases"] as Array)[0] as Dictionary).get("attackWeights", {})
	_check(EnemyAIScript._boss_attack_ready(st, engine, ready_s["thyria_mirror_illusion"], 100.0, 1, weights) == false, "Mirror Illusion: on cooldown not ready")
	boss.cooldowns.clear()
	_check(EnemyAIScript._boss_attack_ready(st, engine, ready_s["thyria_mirror_illusion"], 100.0, 1, weights) == true, "Mirror Illusion: ready again after cooldown with 1 use left")
	st["state"] = EnemyAIScript.STATE_PURSUE
	_force_attack(lab, 0)
	_eq(int((st["uses"] as Dictionary).get("thyria_mirror_illusion", 0)), 2, "Mirror Illusion: uses counter 2")
	boss.cooldowns.clear()
	_check(EnemyAIScript._boss_attack_ready(st, engine, ready_s["thyria_mirror_illusion"], 100.0, 1, weights) == false, "Mirror Illusion: maxUses 2 reached")

	# --- Attack 1: Petrifying Gaze (long narrow melee arc, range 320) ---
	_thyria_lab_reset(lab)
	_force_attack(lab, 1)
	_eq(str(st["last_attack_id"]), "thyria_petrifying_gaze", "Petrifying Gaze: cast fires")
	await _hit_in_front(lab, "Petrifying Gaze: long gaze hits the hero in front of Thyria")

	# --- Attack 2: Serpent Strike (short melee arc, range 170) ---
	_thyria_lab_reset(lab)
	_force_attack(lab, 2)
	_eq(str(st["last_attack_id"]), "thyria_serpent_strike", "Serpent Strike: cast fires")
	await _hit_in_front(lab, "Serpent Strike: melee arc hits the hero in front of Thyria")

	# --- Attack 3: Stone Curse (aoe_self around Thyria, radius 200) ---
	_thyria_lab_reset(lab)
	_force_attack(lab, 3)
	_eq(str(st["last_attack_id"]), "thyria_stone_curse", "Stone Curse: cast fires")
	await _hit_in_front(lab, "Stone Curse: self AoE hits the hero close to Thyria")

	# --- Phase 2 at <= 50% HP ---
	_thyria_lab_reset(lab)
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

	# --- Phase 2 picker: Serpent Army + Stone Prison unlock ---
	var phase2_picks: Dictionary = {}
	for i in 120:
		var pick4 := EnemyAIScript._boss_choose_attack(st, engine, 100.0)
		if pick4 >= 0:
			phase2_picks[pick4] = int(phase2_picks.get(pick4, 0)) + 1
	_check(phase2_picks.has(4), "lab phase 2: Serpent Army is pickable in melee")
	_check(phase2_picks.has(5), "lab phase 2: Stone Prison is pickable in melee")

	# --- Attack 4: Serpent Army (1 petrified_guardian + 1 gorgon_stalker, minPhase 2, maxUses 1) ---
	_thyria_lab_reset(lab)
	boss.stats.hp = max_hp * 0.49
	EnemyAIScript.update(st, engine, DT)
	st["roar_left"] = 0.0
	st["state"] = EnemyAIScript.STATE_PURSUE
	_force_attack(lab, 4)
	_eq(str(st["last_attack_id"]), "thyria_serpent_army", "Serpent Army: cast fires in phase 2")
	_eq(str(st["summon_request"].get("abilityId", "")), "thyria_serpent_army", "Serpent Army: summon_request abilityId")
	_eq((st["summon_request"].get("summons", []) as Array).size(), 2, "Serpent Army: two summon entries")
	_eq(int((st["uses"] as Dictionary).get("thyria_serpent_army", 0)), 1, "Serpent Army: uses counter 1")
	boss.cooldowns.clear()
	var weights2: Dictionary = ((st["phases"] as Array)[1] as Dictionary).get("attackWeights", {})
	_check(EnemyAIScript._boss_attack_ready(st, engine, ready_s["thyria_serpent_army"], 100.0, 2, weights2) == false, "Serpent Army: maxUses 1 reached")
	_check(EnemyAIScript._boss_attack_ready(st, engine, ready_s["thyria_serpent_army"], 100.0, 1, weights2) == false, "Serpent Army: never ready in phase 1")

	# --- Attack 5: Stone Prison (aoe_self radius 180) ---
	_thyria_lab_reset(lab)
	boss.stats.hp = max_hp * 0.49
	EnemyAIScript.update(st, engine, DT)
	st["roar_left"] = 0.0
	st["state"] = EnemyAIScript.STATE_PURSUE
	_force_attack(lab, 5)
	_eq(str(st["last_attack_id"]), "thyria_stone_prison", "Stone Prison: cast fires in phase 2")
	await _hit_in_front(lab, "Stone Prison: self AoE hits the hero in radius")
	_eq(int(st["phase_changed"]), 1, "lab: no duplicate phase change")
	await _wait_frames(1)


func _hit_in_front(lab: Dictionary, label: String) -> void:
	var engine = lab["engine"]
	var hero: Combatant = lab["hero"]
	for i in 220:
		engine.update(DT)
		if hero.stats.hp < hero.stats.base_max_hp - 0.5:
			break
	_check(hero.stats.hp < hero.stats.base_max_hp - 0.5, label)


# ---------------------------------------------------------------------------
# C. Full Mission 4 scene
# ---------------------------------------------------------------------------

func _section_mission_scene() -> void:
	section_name = "mission_scene"
	MissionProgression.reset_completions()
	var prof: Node = root.get_node_or_null("Profile")
	var had_profile := prof != null
	if had_profile:
		prof.call("set_storage_path", "user://test_mission4_profile.json")
		prof.call("reset_profile")
	var hero := _hero_def("archer")
	var hero_name := str(hero.get("name", "Archer"))
	var mission_node = load("res://src/mission/mission.gd").new()
	mission_node.setup({
		"mode": "solo", "heroId": "archer", "heroName": hero_name,
		"missionId": M4_ID, "missionName": "The Temple of Mirrors", "cutsceneDone": true,
		"players": [{"slot": 0, "name": "PLAYER 1", "heroId": "archer", "heroName": hero_name}],
	})
	root.add_child(mission_node)
	keep_alive_node = mission_node
	await _wait_frames(4)

	var dbg: Dictionary = mission_node.get_debug_state()
	var mdbg: Dictionary = dbg.get("mission", {})
	_eq(str(mdbg.get("id", "")), M4_ID, "mission: Mission 4 loaded")
	_eq(str(mdbg.get("slice", "")), "full", "mission: no encounterId -> default full Mission 4 layout")
	_eq(str(mdbg.get("encounterId", "")), M4_ENCOUNTER, "mission: full encounter m4_temple_of_mirrors")
	_eq(str((dbg.get("encounter", {}) as Dictionary).get("id", "")), M4_ENCOUNTER, "mission: encounter from encounters.json")
	_eq(str(mdbg.get("name", "")), "The Temple of Mirrors", "mission: name The Temple of Mirrors")
	_eq(str(dbg.get("overlay", "")), "none", "mission: no overlay at start")
	_eq((dbg.get("sections", []) as Array).size(), 12, "mission: 12 sections tracked")
	_eq((dbg.get("waves", []) as Array).size(), 17, "mission: 17 waves")
	_eq((dbg.get("containers", []) as Array).size(), 10, "mission: 10 loot containers")
	_eq((dbg.get("civilians", []) as Array).size(), 4, "mission: 4 captured travellers")
	_eq((dbg.get("enemies", []) as Array).size(), 0, "mission: no enemies before the first trigger")
	_eq(bool((dbg.get("boss", {}) as Dictionary).get("present", false)), false, "mission: boss not present at start")
	# Data-driven presentation.
	_eq(mission_node.hud_title(), "MISSION 4 - THE TEMPLE OF MIRRORS", "HUD title uses Mission 4 chapter + name")
	_check(mission_node.hud_subtitle().find("GORGONS 0") >= 0, "HUD subtitle names the enemy plural: %s" % mission_node.hud_subtitle())
	_check(mission_node.hud_subtitle().find("RESCUED 0/4") >= 0, "HUD subtitle shows the rescue counter: %s" % mission_node.hud_subtitle())
	_eq(mission_node._ambience(), "hall", "ambience from mission data (hall)")
	_eq(mission_node._enemy_plural(), "GORGONS", "enemy plural helper")
	_eq(mission_node._story_headline(), "INTO THE TEMPLE OF MIRRORS", "story card headline from data")
	_eq(mission_node._story_road_ahead().size(), 4, "story card road-ahead lines from data")
	_check(mission_node._story_footer().find("12 SECTIONS") >= 0, "story card footer from data")
	_eq(mission_node._briefing_lines().size(), 3, "briefing card lines from data")
	_check(mission_node._briefing_enter_line().find("TEMPLE OF MIRRORS") >= 0, "briefing enter line from data")
	# World: procedural temple backdrop, not the baked Mission 1 layers or the other themes.
	var world = mission_node.world
	await _wait_frames(2)
	_check(world._is_temple(), "world: temple_of_mirrors theme detected from mission data")
	_check(not world._is_graveyard(), "world: graveyard theme off for Mission 4")
	_check(not world._is_fortress(), "world: fortress theme off for Mission 4")
	_check(not world._m1_ready, "world: Mission 1 baked strips are not loaded for Mission 4")
	for eid in ["petrified_guardian", "gorgon_stalker", "petrified_sentinel", "thyria"]:
		_check(mission_node.enemy_defs.has(eid), "mission: %s definition loaded" % eid)
	_eq(bool(dbg.get("briefing", true)), false, "mission: no briefing after the pre-mission cutscene (cutsceneDone)")
	_eq(bool((dbg.get("story", {}) as Dictionary).get("active", true)), false, "story card: skipped (cutsceneDone)")
	_eq(bool(mission_node.hero_node.active), true, "mission: hero active at start")
	_eq(mission_node._player_locked(), false, "mission: input unlocked at start")
	_eq(str(dbg.get("musicCue", "")), "mission_4_explore", "music cue: mission_4_explore at start")
	_check(_music_logged(dbg, "mission_4_explore"), "music hook logged mission_4_explore")
	_eq(str(dbg.get("currentSection", "")), "temple_gate", "mission: starts in section 1 temple_gate")
	_eq(str(mission_node.hud_objective_state().get("goal", "")), "PUSH DEEPER INTO THE TEMPLE OF MIRRORS", "first objective comes from Mission 4 data")
	_keep_hero_alive(mission_node)

	# --- Hazards: initial debug state ---
	dbg = mission_node.get_debug_state()
	var hzs: Array = dbg.get("hazards", [])
	_eq(hzs.size(), 3, "hazards: 3 mirror beam lanes tracked")
	var h0: Dictionary = _hazard_dbg(dbg, HAZARD_ID)
	_eq(str(h0.get("kind", "")), "mirror_beam", "hazard 1 kind mirror_beam")
	_near(float(h0.get("x0", 0.0)), 2540.0, 0.01, "hazard 1 x0 2540")
	_near(float(h0.get("x1", 0.0)), 3100.0, 0.01, "hazard 1 x1 3100")
	_near(float(h0.get("damage", 0.0)), 13.0, 0.01, "hazard 1 damage 13")
	_eq(str(h0.get("phase", "")), "safe", "hazards start safe")
	_eq(int(h0.get("hits", -1)), 0, "hazards: 0 hits at start")
	_eq(mission_node._hero_in_hazard(), {}, "hazards: hero at spawn is outside every lane")
	_eq(mission_node.hud_hint2().find("MIRROR BEAM LANE"), -1, "hazards: no lane hint at spawn")

	# --- Regular waves 1..16 (data-driven walkthrough) ---
	var enc: Dictionary = mission_node.encounter
	var waves_def: Array = enc.get("waves", [])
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
			if eid != "petrified_guardian" and eid != "gorgon_stalker" and eid != "petrified_sentinel":
				wave_kinds_ok = false
		if i == 0:
			dbg = mission_node.get_debug_state()
			_check(str(mission_node.hud.toast_text).find("GORGONS - MARBLE STEPS 1") >= 0, "wave 1: toast uses the Mission 4 enemy plural (%s)" % str(mission_node.hud.toast_text))
			_eq(str(dbg.get("currentSection", "")), "marble_steps", "wave 1: section 2 marble_steps active")
			var obj: Dictionary = mission_node.hud_objective_state()
			_eq(str(obj.get("goal", "")), "CLEAR THE GORGONS IN THIS AREA", "wave 1: clear goal from Mission 4 data")
			_check(str(obj.get("counters", "")).find("GORGONS 3") >= 0, "wave 1: objective counters name GORGONS (%s)" % str(obj.get("counters", "")))
			_eq(str(dbg.get("musicCue", "")), "mission_4_combat", "wave 1: music cue mission_4_combat")
			_check(_music_logged(dbg, "mission_4_combat"), "wave 1: combat cue logged")
			for st in alive:
				var v: Dictionary = mission_node.enemy_views.get(str(st.get("id", "")), {})
				var eid2 := str(st.get("enemyId", ""))
				_check(not v.is_empty() and bool(v.get("loaded", false)), "wave 1: %s sprite view loaded (%s_frames.tres)" % [eid2, eid2])
				if not v.is_empty() and bool(v.get("loaded", false)):
					var bnode = v.get("node")
					var frames: SpriteFrames = bnode.frames
					_check(frames != null, "wave 1: %s SpriteFrames loaded" % eid2)
					if frames != null:
						for an in ["idle", "walk", "hurt", "die"]:
							_check(frames.has_animation(str(an) + "_right") and frames.has_animation(str(an) + "_left"), "wave 1: %s animation %s present" % [eid2, str(an)])
						for atk in _enemy_def(eid2).get("attacks", []):
							var anim_name := str((atk as Dictionary).get("animation", ""))
							_check(frames.has_animation(anim_name + "_right") and frames.has_animation(anim_name + "_left"), "wave 1: %s attack animation %s present" % [eid2, anim_name])
		for st in _alive_enemies(mission_node):
			_keep_hero_alive(mission_node)
			_kill_enemy(mission_node, st)
		var cleared: bool = await _wait_until(func() -> bool: return bool(mission_node.wave_states[i].get("cleared", false)), 50)
		_check(cleared, "wave %s: cleared when its gorgons fall" % wid)
	_keep_hero_alive(mission_node)

	_check(wave_count_ok, "waves: every regular wave spawned the exact number of gorgons from data")
	_check(wave_kinds_ok, "waves: every regular spawn is a petrified_guardian, gorgon_stalker or petrified_sentinel")
	var log_totals: Dictionary = {}
	for sp in mission_node.enemy_spawn_log:
		var entry: Dictionary = sp
		if str(entry.get("waveId", "")).begins_with("boss_"):
			continue
		var eid3 := str(entry.get("enemyId", ""))
		log_totals[eid3] = int(log_totals.get(eid3, 0)) + 1
	_eq(int(log_totals.get("petrified_guardian", 0)), 31, "waves: total petrified_guardian spawns match data (31)")
	_eq(int(log_totals.get("gorgon_stalker", 0)), 25, "waves: total gorgon_stalker spawns match data (25)")
	_eq(int(log_totals.get("petrified_sentinel", 0)), 6, "waves: total petrified_sentinel spawns match data (6)")
	_eq(mission_node._story_road_ahead(), mission_node._story_road_ahead(), "story road-ahead stable")
	_eq(int((mission_node.get_debug_state().get("stats", {}) as Dictionary).get("banditsDefeated", 0)), 62, "waves: stats banditsDefeated = 62 after 16 waves")

	# --- Mirror beam lane (hall_of_mirrors, x 2540..3100) ---
	_tp(mission_node, 3160.0)
	await _wait_physics(2)
	await _wait_until(func() -> bool:
		var hz: Dictionary = _hazard_dbg(mission_node.get_debug_state(), HAZARD_ID)
		return str(hz.get("phase", "")) == "safe" and float(hz.get("left", 0.0)) > 1.8
	, 500)
	dbg = mission_node.get_debug_state()
	var hz_before: Dictionary = _hazard_dbg(dbg, HAZARD_ID)
	var hits_before := int(hz_before.get("hits", 0))
	var volleys_before := int(hz_before.get("volleys", 0))
	var ev_n := (dbg.get("hazardEvents", []) as Array).size()
	_tp(mission_node, 2400.0)
	await _wait_physics(2)
	_tp(mission_node, 2900.0)
	mission_node.hero.stats.hp = mission_node.hero.stats.max_hp()
	var hp_start: float = mission_node.hero.stats.hp
	await _wait_physics(2)
	dbg = mission_node.get_debug_state()
	_eq(str(dbg.get("currentSection", "")), "hall_of_mirrors", "hazards: section 3 hall_of_mirrors active in the lane")
	_eq(mission_node.hud_hint2(), "MIRROR BEAM LANE  -  CROSS RIGHT AFTER THE FLASH", "hazards: safe lane hint while inside the lane")
	_check(not mission_node._hero_in_hazard().is_empty(), "hazards: _hero_in_hazard() detects the hero inside the lane")
	var hit_ev: Array = []
	for f in 520:
		await physics_frame
		dbg = mission_node.get_debug_state()
		var hz: Dictionary = _hazard_dbg(dbg, HAZARD_ID)
		var phase := str(hz.get("phase", ""))
		var hint: String = str(mission_node.hud_hint2())
		if phase == "safe" and hint == "MIRROR BEAM LANE  -  CROSS RIGHT AFTER THE FLASH":
			saw_lane_hint = true
		if phase == "warning":
			if hint == "MIRROR BEAM CHARGING  -  GET CLEAR!":
				saw_warn_hint = true
			if str(mission_node.hud.toast_text).find("MIRROR BEAM  -  TIME YOUR RUN") >= 0:
				saw_warn_toast = true
		var evs: Array = (dbg.get("hazardEvents", []) as Array).slice(ev_n)
		hit_ev = _events_of_id(evs, "hazard_hit", HAZARD_ID)
		if hit_ev.size() > 0:
			break
	_check(saw_lane_hint, "hazards: safe-phase hint inside the lane")
	_check(saw_warn_hint, "hazards: warning-phase hint asks the hero to get clear (MIRROR BEAM CHARGING - GET CLEAR!)")
	_check(saw_warn_toast, "hazards: warning toast near the lane (MIRROR BEAM - TIME YOUR RUN)")
	_check(hit_ev.size() == 1, "hazards: one beam hit logged while the hero stands in the lane (got %d)" % hit_ev.size())
	dbg = mission_node.get_debug_state()
	var hz_after: Dictionary = _hazard_dbg(dbg, HAZARD_ID)
	_eq(int(hz_after.get("hits", 0)), hits_before + 1, "hazards: lane hits counter +1")
	_check(int(hz_after.get("volleys", 0)) >= volleys_before + 1, "hazards: flash cycles counter advanced")
	_check(_events_of_id(dbg.get("hazardEvents", []), "hazard_warning", HAZARD_ID).size() >= 1, "hazards: hazard_warning event logged")
	_check(_events_of_id(dbg.get("hazardEvents", []), "hazard_volley", HAZARD_ID).size() >= 1, "hazards: hazard_volley event logged")
	var hp_now: float = mission_node.hero.stats.hp
	var hp_drop := hp_start - hp_now
	var ev_hp := float((hit_ev[0] as Dictionary).get("hpDamage", 0.0)) if hit_ev.size() > 0 else -1.0
	_check(hp_drop > 4.0 and hp_drop <= 14.0, "hazards: mirror beam hit deals magic damage (13 base -> %.1f HP through the damage pipeline)" % hp_drop)
	_near(hp_drop, ev_hp, 0.06, "hazards: hero HP loss matches the hazard_hit event hpDamage")
	_check(str(mission_node.hud.toast_text).find("MIRROR BEAM HIT") >= 0, "hazards: hit toast shown (%s)" % str(mission_node.hud.toast_text))
	await _wait_physics(10)
	_check(mission_node.hero.position.x > 2900.2, "hazards: beam knockback pushes the hero toward the nearer lane edge (x %.1f)" % mission_node.hero.position.x)
	_check(mission_node._last_safe_pos.x < 2540.0, "hazards: the lane is excluded from the safe respawn position (last safe x %.1f)" % mission_node._last_safe_pos.x)
	# Dodge: stand past the lane edge and wait two flash cycles -> no new hits.
	_tp(mission_node, 3160.0)
	_keep_hero_alive(mission_node)
	await _wait_physics(2)
	dbg = mission_node.get_debug_state()
	var volleys2 := int(_hazard_dbg(dbg, HAZARD_ID).get("volleys", 0))
	var hits2 := int(_hazard_dbg(dbg, HAZARD_ID).get("hits", 0))
	await _wait_until(func() -> bool: return int(_hazard_dbg(mission_node.get_debug_state(), HAZARD_ID).get("volleys", 0)) >= volleys2 + 2, 720)
	dbg = mission_node.get_debug_state()
	var hz_dodge: Dictionary = _hazard_dbg(dbg, HAZARD_ID)
	_check(int(hz_dodge.get("volleys", 0)) >= volleys2 + 2, "hazards: two more flash cycles fired while the hero stood outside the lane")
	_eq(int(hz_dodge.get("hits", 0)), hits2, "hazards: standing outside the lane takes no beam hits")
	_eq(mission_node._hero_in_hazard(), {}, "hazards: hero past x 3100 is outside the lane")
	_check(mission_node.hud_hint2().find("MIRROR BEAM LANE") < 0, "hazards: no lane hint outside the lane")
	var h1: Dictionary = _hazard_dbg(dbg, "mirror_court_beam")
	var h2: Dictionary = _hazard_dbg(dbg, "sun_terrace_beam")
	_check(not h1.is_empty() and int(h1.get("volleys", 0)) >= 1 and str(h1.get("kind", "")) == "mirror_beam", "hazards: mirror_court_beam flashes on its own timer (%d cycles)" % int(h1.get("volleys", 0)))
	_check(not h2.is_empty() and int(h2.get("volleys", 0)) >= 1 and str(h2.get("kind", "")) == "mirror_beam", "hazards: sun_terrace_beam flashes on its own timer (%d cycles)" % int(h2.get("volleys", 0)))
	_eq(int(h2.get("hits", -1)), 0, "hazards: distant lanes never hit the hero")

	# --- Captured traveller rescue (civ_traveller_1 at x 5520) ---
	_tp(mission_node, 5520.0)
	await _wait_physics(3)
	dbg = mission_node.get_debug_state()
	_eq(str(dbg.get("currentSection", "")), "gorgon_roost", "rescue: section 5 gorgon_roost active")
	var civ_rec: Dictionary = mission_node.civilian_mgr.get_civilian("civ_traveller_1")
	_check(not civ_rec.is_empty(), "rescue: civ_traveller_1 exists")
	if not civ_rec.is_empty():
		var rope: Combatant = civ_rec["rope"]
		_keep_hero_alive(mission_node)
		rope.take_damage(mission_node.hero.stats.snapshot(), {"id": "test_rope", "name": "Test", "baseDamage": 40.0, "damageScale": 1.0}, {"source_id": mission_node.hero.id, "allow_crit": false})
		var freed: bool = await _wait_until(func() -> bool: return str(civ_rec.get("anim", "")) == "freed_idle", 140)
		_check(freed, "rescue: rope destroyed -> Captured Traveller freed (freed_idle)")
		_keep_hero_alive(mission_node)
		await _wait_physics(2)
		_check(str(mission_node.hud_objective_state().get("goal", "")) == "RESCUE THE WAITING CIVILIAN", "rescue: objective asks to rescue the waiting civilian (%s)" % str(mission_node.hud_objective_state().get("goal", "")))
		_check(mission_node.hud_hint2().find("TO RESCUE THE CIVILIAN") >= 0, "rescue: interact hint shown next to the freed traveller (%s)" % mission_node.hud_hint2())
		mission_node.control_interact()
		await _wait_frames(3)
		dbg = mission_node.get_debug_state()
		_eq(str(_civ_dbg(dbg, "civ_traveller_1").get("state", "")), "rescued", "rescue: civ_traveller_1 rescued")
		_eq(mission_node.civilian_mgr.rescued_count(), 1, "rescue: rescued_count = 1")
		_check(mission_node.hud_subtitle().find("RESCUED 1/4") >= 0, "rescue: HUD counter shows RESCUED 1/4")

	# --- Walk the traversal sections before the boss ---
	_force_rescue(mission_node, "civ_traveller_3")
	_force_rescue(mission_node, "civ_traveller_4")
	_eq(mission_node.civilian_mgr.rescued_count(), 3, "rescue: 3/4 travellers freed before the boss")
	_tp(mission_node, 10560.0)
	await _wait_physics(4)
	_keep_hero_alive(mission_node)
	_tp(mission_node, 12500.0)
	await _wait_physics(4)
	_keep_hero_alive(mission_node)
	dbg = mission_node.get_debug_state()
	var missing_secs: Array = []
	for sec in dbg.get("sections", []):
		if not bool((sec as Dictionary).get("entered", false)):
			missing_secs.append(str((sec as Dictionary).get("id", "")))
	_eq(int((dbg.get("stats", {}) as Dictionary).get("sectionsEntered", 0)), 11, "sections: 11 of 12 sections entered before the boss (%s)" % str(missing_secs))
	_eq(missing_secs, ["thyria_throne"], "sections: only Thyria's throne is still ahead")
	_eq(str(dbg.get("currentSection", "")), "inner_sanctum", "sections: inner_sanctum active before the boss")
	_check(not bool(mission_node.wave_states[16].get("spawned", false)), "boss: wave 17 has not spawned yet")

	# --- Section 12: Thyria arrival cutscene (headless: overlay closes at once, fight starts) ---
	_tp(mission_node, 12876.0)
	_keep_hero_alive(mission_node)
	# Mission 4 has a boss arrival video (boss.cutscene -> mission_4_boss_thyria). A
	# headless run cannot show the video: the overlay closes at once
	# ("unavailable") and the fight starts with no 5.4 s in-engine intro.
	var fight: bool = await _wait_until(func() -> bool: return not mission_node.boss.is_empty() and str(mission_node.boss.get("phase", "")) == "fight", 40)
	_check(fight, "boss arrival: Thyria fight starts at the throne threshold (video closes unavailable in headless)")
	if bool(mission_node._cine.get("cutsceneActive", false)):
		# Real display run: end the video through the normal handler.
		mission_node._on_boss_cutscene_finished("skipped")
		await _wait_physics(1)
	await _wait_physics(2)
	dbg = mission_node.get_debug_state()
	var boss0: Dictionary = dbg.get("boss", {})
	var bai0: Dictionary = boss0.get("ai", {}) if boss0.get("ai", {}) is Dictionary else {}
	_check(bool(boss0.get("present", false)), "boss intro: Thyria present")
	_eq(str(boss0.get("phase", "")), "fight", "boss arrival: boss phase = fight after the video cutscene")
	_check(not bool(bai0.get("scripted", true)), "boss arrival: Thyria is engaged after the cutscene")
	_check(not bool(bai0.get("invulnerable", true)), "boss arrival: Thyria is vulnerable after the cutscene")
	_eq(str(boss0.get("enemyId", "")), "thyria", "boss intro: boss enemyId thyria")
	_eq(str(boss0.get("name", "")), "THYRIA, THE GORGON QUEEN", "boss intro: name plate THYRIA, THE GORGON QUEEN")
	_eq(str(boss0.get("title", "")), "MISTRESS OF THE TEMPLE OF MIRRORS", "boss intro: title MISTRESS OF THE TEMPLE OF MIRRORS")
	_eq(_alive_enemies(mission_node).size(), 1, "boss intro: only Thyria is alive on the field")
	_eq(bool(dbg.get("arenaLocked", false)), true, "boss intro: arena is locked")
	_eq(bool(dbg.get("spawnsStopped", true)), true, "boss intro: normal spawns stop")
	_eq(str(dbg.get("musicCue", "")), "boss_thyria", "boss intro: boss music cue boss_thyria")
	_check(_music_logged(dbg, "boss_thyria"), "boss intro: boss_thyria logged")
	_check(_music_logged(dbg, "mission_4_explore") and _music_logged(dbg, "mission_4_combat"), "music hook history: explore -> combat -> boss")
	_check(str(mission_node.hud.toast_text).find("THYRIA AWAITS") >= 0, "boss arrival: await toast from data (%s)" % str(mission_node.hud.toast_text))
	var cine_n: Dictionary = mission_node.hud_cinematic_state()
	_check(not bool(cine_n.get("active", true)), "boss arrival: no in-engine cinematic HUD (video replaces the timeline)")
	var cam_dbg: Dictionary = mission_node.camera.debug_state()
	_check(not bool(cam_dbg.get("focus", true)), "boss arrival: camera focus override cleared (arena camera)")
	_eq(bool(mission_node.hero_node.active), true, "boss arrival: hero control is live after the cutscene")
	_check(not bool(mission_node._boss_defeat_cutscene_playing), "boss arrival: no defeat cutscene active")
	var boss_cine: Dictionary = boss0.get("cinematic", {}) if boss0.get("cinematic", {}) is Dictionary else {}
	_eq(bool(boss_cine.get("cutsceneActive", true)), false, "boss arrival: arrival cutscene finished")
	_eq(str(boss_cine.get("cutsceneState", "")), "unavailable", "boss arrival: cutscene state unavailable in headless")
	_eq(str(boss_cine.get("cinematicId", "")), "thyria_intro", "boss arrival: cinematic id thyria_intro stays as fallback data")
	_eq(str(boss_cine.get("cutsceneId", "")), "mission_4_boss_thyria", "boss arrival: cutscene id mission_4_boss_thyria from data")
	_eq(str(boss_cine.get("musicCue", "")), "boss_thyria", "boss arrival: cutscene music cue boss_thyria")
	_check(mission_node._boss_cutscene_debug().is_empty(), "boss arrival: video overlay freed")
	_eq(_events_of(dbg.get("bossEvents", []), "intro_started").size(), 1, "boss arrival: intro_started event logged once")
	_eq(_events_of(dbg.get("bossEvents", []), "intro_finished").size(), 1, "boss arrival: intro_finished event logged once")
	_eq(bool(boss0.get("barVisible", false)), true, "boss arrival: boss bar visible after the intro")
	var hb: Dictionary = mission_node.hud_boss_state()
	_check(bool(hb.get("visible", false)), "boss arrival: boss bar shown")
	_eq(str(hb.get("name", "")), "THYRIA, THE GORGON QUEEN", "boss bar: boss name")
	_near(float(hb.get("hpRatio", 0.0)), 1.0, 0.001, "boss bar: full HP after arrival")
	_check((hb.get("thresholds", []) as Array).size() >= 1, "boss bar: phase threshold marker")
	var bview: Dictionary = mission_node.enemy_views.get(THYRIA_ID, {})
	_check(not bview.is_empty() and bool(bview.get("loaded", false)), "boss arrival: Thyria sprite view loaded (thyria_frames.tres)")
	if not bview.is_empty() and bool(bview.get("loaded", false)):
		var bnode = bview.get("node")
		var frames: SpriteFrames = bnode.frames
		_check(frames != null, "boss view: Thyria SpriteFrames loaded")
		if frames != null:
			for an in ["idle", "intro_emerge", "intro_taunt", "die"]:
				_check(frames.has_animation(str(an) + "_right") and frames.has_animation(str(an) + "_left"), "boss view: animation %s present" % str(an))
	_eq(str(boss0.get("phaseId", "")), "phase_1", "boss fight: starts in phase 1")
	_eq(str(dbg.get("currentSection", "")), "thyria_throne", "boss fight: section 12 thyria_throne active")
	_eq(int((dbg.get("stats", {}) as Dictionary).get("sectionsEntered", 0)), 12, "boss fight: all 12 sections entered")
	_check(str(mission_node.hud_objective_state().get("goal", "")) == "DEFEAT THYRIA, THE GORGON QUEEN", "boss fight: objective names Thyria from data (%s)" % str(mission_node.hud_objective_state().get("goal", "")))

	# --- Boss fight: let Thyria act, then check summons + phase 2 + death ---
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
	_check(casts_seen.size() >= 1, "boss fight: Thyria attacks the hero (%s)" % str(casts_seen.keys()))
	_check(hero_damaged, "boss fight: Thyria's attacks damage the hero")
	for id in casts_seen.keys():
		_check(THYRIA_SLOTS.has(str(id)), "boss fight phase 1: cast %s is a Thyria attack" % str(id))
	var boss_c: Combatant = mission_node.boss_state["c"]
	_check(not casts_seen.has("thyria_serpent_army") and not casts_seen.has("thyria_stone_prison"), "boss fight phase 1: phase 2 abilities are not used")

	# Summons through the mission hook: 1 petrified_guardian + 1 gorgon_stalker inside the arena.
	var dbg_s0: Dictionary = mission_node.get_debug_state()
	var adds_before := int((dbg_s0.get("boss", {}) as Dictionary).get("addsSpawned", 0))
	var ids_before: Dictionary = {}
	for st in _alive_enemies(mission_node):
		ids_before[str(st.get("id", ""))] = true
	mission_node.boss_state["summon_request"] = {}
	mission_node._boss_summon({"abilityId": "thyria_serpent_army", "summons": [{"enemyId": "petrified_guardian", "count": 1}, {"enemyId": "gorgon_stalker", "count": 1}]})
	await _wait_frames(2)
	dbg = mission_node.get_debug_state()
	var boss2: Dictionary = dbg.get("boss", {})
	_eq(int(boss2.get("addsSpawned", 0)), adds_before + 2, "boss summons: 2 reinforcements spawned (1 petrified_guardian + 1 gorgon_stalker)")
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
		if ax < 12800.0 or ax > 14200.0:
			adds_in_arena = false
	_check(adds_alive >= 2, "boss summons: reinforcements are alive on the field (%d adds)" % adds_alive)
	_check(adds_in_arena, "boss summons: adds spawn inside the arena bounds (12800..14200)")
	_eq(int(adds_kinds.get("petrified_guardian", 0)), 1, "boss summons: 1 petrified_guardian add")
	_eq(int(adds_kinds.get("gorgon_stalker", 0)), 1, "boss summons: 1 gorgon_stalker add")
	var add_logs_tail: String = str((mission_node.enemy_spawn_log[mission_node.enemy_spawn_log.size() - 1] as Dictionary).get("waveId", ""))
	_eq(add_logs_tail, "boss_adds", "boss summons: logged with waveId boss_adds")
	_check(_events_of(dbg.get("bossEvents", []), "reinforcements").size() >= 1, "boss summons: reinforcements event logged")
	mission_node._boss_summon({"abilityId": "thyria_mirror_illusion", "summons": [{"enemyId": "gorgon_stalker", "count": 4}]})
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
	_eq(str(boss_p2.get("phaseId", "")), "phase_2", "phase 2: Thyria enters phase_2 at <= 50% HP")
	_check(int(boss_p2.get("phaseChanges", 0)) >= 1, "phase 2: phase change counted")
	_eq(_events_of(dbg.get("bossEvents", []), "phase_changed").size(), 1, "phase 2: phase_changed event logged once")
	_check(str(mission_node.hud.toast_text).find("THYRIA: GORGON QUEEN") >= 0, "phase 2: enter toast from data (%s)" % str(mission_node.hud.toast_text))
	for st in _alive_enemies(mission_node):
		if st != mission_node.boss_state:
			_keep_hero_alive(mission_node)
			_kill_enemy(mission_node, st)
	await _wait_physics(3)
	_keep_hero_alive(mission_node)
	boss_c.stats.hp = hp_max * 0.8
	await _wait_physics(2)
	_eq(str((mission_node.get_debug_state().get("boss", {}) as Dictionary).get("phaseId", "")), "phase_2", "phase 2: never goes back to phase 1")
	boss_c.stats.hp = hp_max * 0.49
	await _wait_physics(2)

	# --- Boss death: defeat video cutscene (closed at once in headless), victory cue, win rule needs all 4 travellers ---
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
	_eq(str(dbg.get("musicCue", "")), "mission_4_victory", "death: victory music cue from Mission 4 data")
	_check(_music_logged(dbg, "mission_4_victory"), "death: mission_4_victory logged")
	_eq(_events_of(dbg.get("bossEvents", []), "boss_defeated").size(), 1, "death: boss_defeated event logged once")
	_eq(_alive_enemies(mission_node).size(), 0, "death: no enemies alive")
	_eq(str(dbg.get("overlay", "")), "none", "death: victory sequence plays before the Mission Success screen")
	_eq(str(mission_node.enemy_views.get(THYRIA_ID, {}).get("anim", "")), "die", "death: Thyria sprite plays the die animation")
	var dcut_dbg: Dictionary = boss5.get("defeatCutscene", {}) if boss5.get("defeatCutscene", {}) is Dictionary else {}
	_eq(str(dcut_dbg.get("id", "")), "mission_4_boss_defeat", "death: defeat cutscene id from data")
	_check(not bool(dcut_dbg.get("active", true)), "death: defeat cutscene finished (video closed in headless)")
	_eq(str(dcut_dbg.get("state", "")), "unavailable", "death: defeat cutscene state unavailable in headless")
	_eq(_events_of(dbg.get("bossEvents", []), "defeat_cutscene_started").size(), 1, "death: defeat_cutscene_started event logged")
	_eq(_events_of(dbg.get("bossEvents", []), "defeat_cutscene_ended").size(), 1, "death: defeat_cutscene_ended event logged")
	_check(mission_node._boss_cutscene_debug().is_empty(), "death: defeat video overlay freed")
	_near(float(boss5.get("deathLeft", 9.0)), 0.0, 0.01, "death: death timer cleared after the defeat video closes in headless")
	var hint_shown: bool = await _wait_until(func() -> bool: return str(mission_node.hud.toast_text).find("RESCUE THE REMAINING CIVILIANS TO WIN") >= 0, 600)
	_check(hint_shown, "death: win-rule hint toast after the defeat video closes with 3/4 travellers (%s)" % str(mission_node.hud.toast_text))
	_check(str(boss5.get("clueTitle", "")) == "THE EYE OF TRUTH", "death: clue title THE EYE OF TRUTH stays as fallback data")
	_check(str(boss5.get("clueLine", "")).find("Skyreach Peaks") >= 0, "death: clue line points to the Skyreach Peaks (%s)" % str(boss5.get("clueLine", "")))
	_keep_hero_alive(mission_node)
	var hb6: Dictionary = mission_node.hud_boss_state()
	_check(bool(hb6.get("visible", false)) and str(hb6.get("stateLabel", "")) == "DEFEATED", "death: boss bar shows DEFEATED during the death sequence")
	_eq(mission_node.enemy_spawn_log.size(), spawns_before, "death: no new enemies spawn during the death sequence")
	await _wait_physics(60)
	_keep_hero_alive(mission_node)
	dbg = mission_node.get_debug_state()
	_eq(mission_node.civilian_mgr.rescued_count(), 3, "win rule: 3/4 travellers rescued when Thyria dies")
	_eq(str(dbg.get("overlay", "")), "none", "win rule: boss dead with 3/4 travellers does not end the mission")
	_eq(str(mission_node.hud_objective_state().get("goal", "")), "RESCUE THE REMAINING CIVILIANS", "win rule: objective asks for the missing travellers")
	_force_rescue(mission_node, "civ_traveller_2")
	await _wait_physics(3)
	_eq(mission_node.civilian_mgr.rescued_count(), 4, "win rule: all 4 travellers rescued")
	var success: bool = await _wait_until(func() -> bool: return str(mission_node.get_debug_state().get("overlay", "")) == "success", 180)
	_check(success, "victory: Mission Success screen appears once Thyria is dead and all 4 travellers are rescued")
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
	_check(mission_node.progression.is_completed(M4_ID), "success: progression manager recorded the Mission 4 completion")
	_eq(mission_node.progression.completion_count(M4_ID), 1, "success: Mission 4 completion stored once")
	_check(_events_of(dbg.get("progressionEvents", []), "mission_success").size() == 1, "success: mission_success progression event")
	_eq(mission_node._boss_defeated_label(), "THYRIA, THE GORGON QUEEN", "success: boss defeated line from Mission 4 data")
	_eq(str(((mission_node.mission.get("completion", {}) as Dictionary)).get("title", "")).to_upper(), "MISSION SUCCESS", "success: completion title MISSION SUCCESS")
	_check(str(((mission_node.mission.get("completion", {}) as Dictionary)).get("summary", "")).find("Skyreach Peaks") >= 0, "success: summary names the Skyreach Peaks")
	_eq(bool(mission_node.hud_boss_state().get("visible", true)), false, "success: boss bar hidden behind the overlay")
	_eq(bool(mission_node.hero_node.active), false, "success: hero input disabled on the success screen")

	# --- Next Mission on Mission 4 -> MORE MISSIONS COMING SOON (last mission in data) ---
	var nav: Array = []
	mission_node.navigate.connect(func(screen_name: String, payload: Dictionary) -> void:
		nav.append({"screen": screen_name, "payload": payload})
	)
	mission_node._on_next_mission_pressed()
	await _wait_frames(3)
	dbg = mission_node.get_debug_state()
	_eq(str(dbg.get("overlay", "")), "coming_soon", "next: Mission 4 has no next mission -> MORE MISSIONS COMING SOON state")
	_eq(nav.size(), 0, "next: no navigate signal for coming soon")
	var ob2: Dictionary = dbg.get("overlayButtons", {})
	_check(ob2.has("soon_replay") and ob2.has("soon_menu"), "coming soon: Replay Mission + Return to Main Menu buttons shown")
	_check(not ob2.has("next") and not ob2.has("replay") and not ob2.has("menu"), "coming soon: success buttons hidden")
	var pe: Array = _events_of(dbg.get("progressionEvents", []), "next_pressed")
	_eq(pe.size(), 1, "coming soon: next_pressed logged once")
	_check(str((pe[0] as Dictionary).get("nextMissionId", "x")) == "", "coming soon: next mission id is empty after Mission 4")
	_eq(_events_of(dbg.get("progressionEvents", []), "coming_soon").size(), 1, "coming soon: coming_soon event logged")
	_eq(str((dbg.get("progression", {}) as Dictionary).get("comingSoonTitle", "")), "MORE MISSIONS COMING SOON", "coming soon: title text")
	_eq(mission_node.progression.load_count, 0, "coming soon: no mission load requested")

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
	_eq(str(_civ_dbg(dbg, "civ_traveller_1").get("state", "")), "tied", "replay: civ_traveller_1 tied again")
	_eq(str(_civ_dbg(dbg, "civ_traveller_3").get("state", "")), "tied", "replay: civ_traveller_3 tied again")
	_eq((dbg.get("hazards", []) as Array).size(), 3, "replay: 3 mirror beam lanes rebuilt")
	var hz_r: Dictionary = _hazard_dbg(dbg, HAZARD_ID)
	_eq(int(hz_r.get("hits", -1)), 0, "replay: hazard hits reset")
	_eq(int(hz_r.get("volleys", -1)), 0, "replay: hazard cycles reset")
	_eq((dbg.get("hazardEvents", []) as Array).size(), 0, "replay: hazard event log reset")
	_eq(str(dbg.get("currentSection", "")), "temple_gate", "replay: back to section 1 temple_gate")
	_check(absf(mission_node.hero.position.x - float(dbg.get("mission", {}).get("spawnX", 96.0))) < 1.0, "replay: hero back at the start")
	_eq(str(dbg.get("musicCue", "")), "", "replay: music hook reset (waits for the new run)")
	_eq(bool(mission_node.hero_node.active), true, "replay: hero controllable again")
	_eq(mission_node.hud_title(), "MISSION 4 - THE TEMPLE OF MIRRORS", "replay: HUD title still Mission 4")

	keep_alive_node = null
	mission_node.queue_free()
	await _wait_frames(3)
	MissionProgression.reset_completions()
	if had_profile:
		var tmp_abs := ProjectSettings.globalize_path("user://test_mission4_profile.json")
		if FileAccess.file_exists("user://test_mission4_profile.json"):
			DirAccess.remove_absolute(tmp_abs)
		prof.call("set_storage_path", "user://profile.json")


# ---------------------------------------------------------------------------
# D. Mission 3 -> Next Mission -> Mission 4
# ---------------------------------------------------------------------------

func _section_next_mission_flow() -> void:
	section_name = "next_mission"
	MissionProgression.reset_completions()
	var prof: Node = root.get_node_or_null("Profile")
	var had_profile := prof != null
	if had_profile:
		prof.call("set_storage_path", "user://test_mission4_profile.json")
		prof.call("reset_profile")
	var hero := _hero_def("archer")
	var hero_name := str(hero.get("name", "Archer"))
	var m3 = load("res://src/mission/mission.gd").new()
	m3.setup({
		"mode": "solo", "heroId": "archer", "heroName": hero_name,
		"missionId": M3_ID, "missionName": "The Forgotten Graveyard", "cutsceneDone": true,
		"players": [{"slot": 0, "name": "PLAYER 1", "heroId": "archer", "heroName": hero_name}],
	})
	root.add_child(m3)
	keep_alive_node = m3
	await _wait_frames(4)
	var dbg: Dictionary = m3.get_debug_state()
	_eq(str((dbg.get("mission", {}) as Dictionary).get("id", "")), M3_ID, "M3: Mission 3 node loaded (data-driven strings intact)")
	_check(m3.hud_title().find("MISSION 3 - THE FORGOTTEN GRAVEYARD") >= 0, "M3: HUD title unchanged (%s)" % m3.hud_title())
	for cid in ["civ_scholar_1", "civ_scholar_2", "civ_scholar_3", "civ_scholar_4"]:
		_force_rescue(m3, cid)
	_eq(m3.civilian_mgr.rescued_count(), 4, "M3: 4 scholars rescued (shortcut)")
	_tp(m3, 12576.0)
	var fight0: bool = await _wait_until(func() -> bool: return not m3.boss.is_empty() and str(m3.boss.get("phase", "")) == "fight", 60)
	_check(fight0, "M3: boss fight starts at the crypt threshold")
	if bool(m3._cine.get("cutsceneActive", false)):
		m3._on_boss_cutscene_finished("skipped")
	await _wait_physics(3)
	_keep_hero_alive(m3)
	var boss_c: Combatant = m3.boss_state["c"]
	boss_c.invulnerable = false
	boss_c.take_damage(m3.hero.stats.snapshot(), {"id": "test_kill", "name": "Test Kill", "baseDamage": 99999.0, "damageScale": 1.0}, {"source_id": m3.hero.id, "allow_crit": false})
	await _wait_physics(4)
	_keep_hero_alive(m3)
	if m3._boss_defeat_cutscene_playing:
		m3._on_boss_cutscene_finished("skipped")
		await _wait_physics(2)
	var success: bool = await _wait_until(func() -> bool: return str(m3.get_debug_state().get("overlay", "")) == "success", 900)
	_check(success, "M3: Mission Success overlay appears")
	var nav: Array = []
	m3.navigate.connect(func(screen_name: String, payload: Dictionary) -> void:
		nav.append({"screen": screen_name, "payload": payload})
	)
	m3._on_next_mission_pressed()
	await _wait_frames(3)
	dbg = m3.get_debug_state()
	_eq(nav.size(), 1, "M3 next: Next Mission emits navigate once")
	if nav.size() == 1:
		_eq(str((nav[0] as Dictionary).get("screen", "")), "mission", "M3 next: navigate target screen 'mission'")
		var payload: Dictionary = ((nav[0] as Dictionary).get("payload", {}) as Dictionary).duplicate(true)
		_eq(str(payload.get("missionId", "")), M4_ID, "M3 next: payload carries mission_4_temple_of_mirrors")
		_eq(str(payload.get("heroId", "")), "archer", "M3 next: payload keeps the hero")
		_check(payload.has("players"), "M3 next: payload keeps the party")
		var pe: Array = _events_of(dbg.get("progressionEvents", []), "next_pressed")
		_eq(pe.size(), 1, "M3 next: next_pressed logged once")
		_eq(str((pe[0] as Dictionary).get("nextMissionId", "")) if pe.size() > 0 else "", M4_ID, "M3 next: next_pressed carries Mission 4 id")
		_eq(_events_of(dbg.get("progressionEvents", []), "coming_soon").size(), 0, "M3 next: no coming_soon event after Mission 3")
		_eq(str(m3.get_debug_state().get("overlay", "")), "success", "M3 next: the success overlay stays up until the app switches screens")
		# Mission 4 has a pre-mission cutscene video (mission_4_intro): BEGIN opens
		# the cutscene screen, and the app then opens the mission with cutsceneDone.
		payload["mode"] = "solo"
		keep_alive_node = null
		m3.queue_free()
		await _wait_frames(3)
		var m4 = load("res://src/mission/mission.gd").new()
		m4.setup(payload)
		root.add_child(m4)
		keep_alive_node = m4
		await _wait_frames(4)
		var dbg4: Dictionary = m4.get_debug_state()
		_eq(str((dbg4.get("mission", {}) as Dictionary).get("id", "")), M4_ID, "M4 node: loaded from the Next Mission payload")
		_eq(str((dbg4.get("encounter", {}) as Dictionary).get("id", "")), M4_ENCOUNTER, "M4 node: full Mission 4 encounter selected")
		_eq(m4.hud_title(), "MISSION 4 - THE TEMPLE OF MIRRORS", "M4 node: HUD title is Mission 4")
		_eq(str(dbg4.get("overlay", "")), "none", "M4 node: no overlay")
		_eq(bool(dbg4.get("briefing", false)), true, "M4 node: briefing is up before BEGIN")
		_eq(bool((dbg4.get("story", {}) as Dictionary).get("active", false)), false, "M4 node: story card waits for BEGIN")
		_eq(str(dbg4.get("musicCue", "")), "", "M4 node: mission music does not start before BEGIN")
		var nav4: Array = []
		m4.navigate.connect(func(screen_name: String, pl: Dictionary) -> void:
			nav4.append({"screen": screen_name, "payload": pl})
		)
		m4._begin_mission()
		await _wait_frames(3)
		_eq(nav4.size(), 1, "M4 node: BEGIN navigates to the pre-mission cutscene (one navigation)")
		if nav4.size() == 1:
			_eq(str((nav4[0] as Dictionary).get("screen", "")), "cutscene", "M4 node: BEGIN opens the cutscene screen")
			var cpay: Dictionary = (nav4[0] as Dictionary).get("payload", {}) if (nav4[0] as Dictionary).get("payload", {}) is Dictionary else {}
			var ccut: Dictionary = cpay.get("cutscene", {}) if cpay.get("cutscene", {}) is Dictionary else {}
			_eq(str(ccut.get("id", "")), "mission_4_intro", "M4 node: cutscene payload carries mission_4_intro from data")
			_eq(str(ccut.get("video", "")), "res://assets/video/mission_4_intro.ogv", "M4 node: cutscene payload carries the Mission 4 intro video")
			_eq(str(cpay.get("missionId", "")), M4_ID, "M4 node: cutscene payload keeps the mission id")
			_eq(str(cpay.get("next", "")), "mission", "M4 node: cutscene returns to the mission screen")
			_eq(str(cpay.get("context", "")), "solo", "M4 node: cutscene context solo")
			var npay: Dictionary = cpay.get("nextPayload", {}) if cpay.get("nextPayload", {}) is Dictionary else {}
			_check(bool(npay.get("cutsceneDone", false)), "M4 node: cutscene nextPayload carries cutsceneDone: true")
			_eq(str(npay.get("missionId", "")), M4_ID, "M4 node: cutscene nextPayload keeps the mission id")
			dbg4 = m4.get_debug_state()
			_eq(bool(dbg4.get("briefing", false)), true, "M4 node: briefing stays up while the cutscene is requested")
			_check(not bool((dbg4.get("story", {}) as Dictionary).get("active", true)), "M4 node: no story card before the cutscene plays")
			_eq(str(dbg4.get("musicCue", "")), "", "M4 node: mission music does not start before the cutscene")
			# Back from the cutscene: the app opens the mission with cutsceneDone;
			# the mission starts at once (no briefing, no section 1 story card).
			npay["mode"] = "solo"
			keep_alive_node = null
			m4.queue_free()
			await _wait_frames(3)
			var m4b = load("res://src/mission/mission.gd").new()
			m4b.setup(npay)
			root.add_child(m4b)
			keep_alive_node = m4b
			await _wait_frames(4)
			dbg4 = m4b.get_debug_state()
			_eq(str((dbg4.get("mission", {}) as Dictionary).get("id", "")), M4_ID, "M4 node: mission loads after the cutscene")
			_eq(bool((dbg4.get("briefing", true))), false, "M4 node: no briefing after the pre-mission cutscene (cutsceneDone)")
			_eq(bool((dbg4.get("story", {}) as Dictionary).get("active", true)), false, "M4 node: no story card after the pre-mission cutscene (cutsceneDone)")
			_eq(bool(m4b.hero_node.active), true, "M4 node: hero active right after the cutscene")
			_eq(m4b._player_locked(), false, "M4 node: input unlocked right after the cutscene")
			_eq(str(dbg4.get("currentSection", "")), "temple_gate", "M4 node: section 1 temple_gate active after the cutscene")
			_eq(str(dbg4.get("musicCue", "")), "mission_4_explore", "M4 node: exploration cue set after the cutscene")
			keep_alive_node = null
			m4b.queue_free()
			await _wait_frames(3)
	MissionProgression.reset_completions()
	if had_profile:
		var tmp_abs := ProjectSettings.globalize_path("user://test_mission4_profile.json")
		if FileAccess.file_exists("user://test_mission4_profile.json"):
			DirAccess.remove_absolute(tmp_abs)
		prof.call("set_storage_path", "user://profile.json")
