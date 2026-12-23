extends SceneTree
##
## Phase 6 pacing bot: plays Mission 1 - Bandit Territory from the BEGIN button
## to the Mission Success screen with real inputs (move, jump, shoot, volley,
## interact, potion). No teleports and no state changes: only the same
## control_* calls the player's keyboard/mouse make.
##
## Run it headless with a fixed 60 Hz step so it finishes fast:
##   godot --headless --fixed-fps 60 --path client -s ../tools/playthrough_phase6.gd
##
## Output: a timeline of every section, wave, rescue, container, boss phase and
## overlay transition, printed to stdout and written to
## docs/evidence/phase6_playthrough.json.
##

const DT := 1.0 / 60.0
const GROUND := 320.0
const OUT_JSON := "res://../docs/evidence/phase6_playthrough.json"
const MAX_SIM_SECONDS := 45.0 * 60.0

var m: Node = null
var sim_time := 0.0
var frames := 0
var timeline: Array = []
var deaths := 0
var potions_used := 0
var volleys_cast := 0
var shots_fired := 0
var wall_t0 := 0

var stuck := 0
var last_x := 0.0
var jump_lock := 0.0
var potion_lock := 0.0
var last_mode := ""

var prev_section := ""
var prev_wave_spawned: Dictionary = {}
var prev_wave_cleared: Dictionary = {}
var prev_civ_state: Dictionary = {}
var prev_opened: Dictionary = {}
var prev_boss_phase := ""
var prev_boss_events_n := 0
var prev_cine := false
var prev_story := false
var prev_downed := false
var prev_overlay := "none"
var stun_watch := 0.0
var last_progress_t := 0.0


func _initialize() -> void:
	wall_t0 = Time.get_ticks_msec()
	_run()


func _run() -> void:
	var hero_name := "Archer"
	var heroes: Variant = _read_json("res://data/heroes.json").get("heroes", [])
	if heroes is Array:
		for entry in heroes:
			if entry is Dictionary and str((entry as Dictionary).get("id", "")) == "archer":
				hero_name = str((entry as Dictionary).get("name", "Archer"))
	var mission_node = load("res://src/mission/mission.gd").new()
	mission_node.setup({
		"mode": "solo", "heroId": "archer", "heroName": hero_name,
		"missionId": "mission_1_bandit_territory", "missionName": "Bandit Territory",
		"players": [{"slot": 0, "name": "PLAYER 1", "heroId": "archer", "heroName": hero_name}],
	})
	root.add_child(mission_node)
	m = mission_node
	for i in 3:
		await physics_frame
	_rec("begin_pressed")
	m._begin_mission()
	# Mission 1 opens with the pre-mission cutscene. The app plays the video and
	# then returns to the mission with cutsceneDone = true; do the same here.
	if m._briefing:
		_rec("cutscene_opened")
		m._payload["cutsceneDone"] = true
		m._begin_mission()
	for i in 2:
		await physics_frame
	m.hero_node.active = false
	var limit := int(MAX_SIM_SECONDS / DT)
	while frames < limit:
		await physics_frame
		frames += 1
		sim_time += DT
		m.hero_node.active = false
		_track()
		if m.overlay != "none":
			break
		_tick()
		# safety: if the bot has not made progress for 150 s, the run is stuck
		if sim_time - last_progress_t > 150.0:
			_rec("bot_stalled")
			break
	_track()
	for i in 3:
		await physics_frame
	_finish()


func _read_json(path: String) -> Dictionary:
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		return {}
	var parsed: Variant = JSON.parse_string(file.get_as_text())
	if parsed is Dictionary:
		return parsed
	return {}


func _rec(ev: String, data: Dictionary = {}) -> void:
	var d: Dictionary = {"t": snappedf(sim_time, 0.01), "event": ev}
	for k in data:
		d[k] = data[k]
	timeline.append(d)
	if ev != "bot_mode":
		last_progress_t = sim_time
	print("[%6.1f s] %s %s" % [sim_time, ev, JSON.stringify(data) if not data.is_empty() else ""])


# ---------------------------------------------------------------------------
# Event tracking (read-only view of the mission state)
# ---------------------------------------------------------------------------

func _track() -> void:
	if m == null:
		return
	if str(m.current_section_id) != prev_section and str(m.current_section_id) != "":
		prev_section = str(m.current_section_id)
		var sec_idx := 0
		for sec in m.section_states:
			if str(sec["id"]) == prev_section:
				sec_idx = int(sec["index"])
		_rec("section_enter", {"id": prev_section, "index": sec_idx})
	if bool(m._story_active) != prev_story:
		prev_story = bool(m._story_active)
		_rec("story_shown" if prev_story else "story_dismissed")
	if bool(m._cine_active) != prev_cine:
		prev_cine = bool(m._cine_active)
		_rec("cinematic_start" if prev_cine else "cinematic_end")
	for w in m.wave_states:
		var wid := str(w["id"])
		if bool(w["spawned"]) and not prev_wave_spawned.has(wid):
			prev_wave_spawned[wid] = true
			_rec("wave_spawned", {"wave": wid, "count": (w["enemy_ids"] as Array).size()})
		if bool(w["cleared"]) and not prev_wave_cleared.has(wid):
			prev_wave_cleared[wid] = true
			_rec("wave_cleared", {"wave": wid})
	for rec in m.civilian_mgr.civilians:
		var cid := str(rec["id"])
		var st := str(rec["state"])
		if prev_civ_state.get(cid, "") != st:
			prev_civ_state[cid] = st
			if st == "freed":
				_rec("civilian_freed", {"id": cid})
			elif st == "rescued":
				_rec("civilian_rescued", {"id": cid})
	for rec in m.container_states:
		var kid := str(rec["id"])
		if bool(rec["opened"]) and not prev_opened.has(kid):
			prev_opened[kid] = true
			_rec("container_opened", {"id": kid, "by": str(rec.get("openedBy", ""))})
	var bphase := str(m.boss.get("phase", "")) if not m.boss.is_empty() else ""
	if bphase != prev_boss_phase:
		prev_boss_phase = bphase
		if bphase != "":
			_rec("boss_phase", {"phase": bphase, "hpRatio": float(m.boss.get("hpRatio", 1.0))})
	while prev_boss_events_n < m.boss_events.size():
		var ev: Dictionary = m.boss_events[prev_boss_events_n]
		prev_boss_events_n += 1
		_rec("boss_event", {"type": str(ev.get("type", "")), "detail": str(ev.get("phase", ev.get("duration", "")))})
	var downed: bool = bool(m.hero.downed)
	if downed and not prev_downed:
		deaths += 1
		_rec("hero_downed")
	elif not downed and prev_downed:
		_rec("hero_respawned")
	prev_downed = downed
	if str(m.overlay) != prev_overlay:
		prev_overlay = str(m.overlay)
		_rec("overlay", {"state": prev_overlay})


# ---------------------------------------------------------------------------
# Bot
# ---------------------------------------------------------------------------

func _tick() -> void:
	if m.is_paused():
		return
	if m._story_active:
		# read the story card for 2.5 s, then dismiss it (any key)
		if float(m._story_left) <= 4.5:
			m._dismiss_story()
		m.control_move(DT, 0.0, false, false)
		return
	if m._cine_active:
		return
	if m.hero == null or m.hero.downed:
		return
	if m.overlay != "none":
		return
	jump_lock = maxf(0.0, jump_lock - DT)
	potion_lock = maxf(0.0, potion_lock - DT)
	if m._boss_dead or str(m.boss.get("phase", "")) == "dead":
		m.control_move(DT, 0.0, false, false)
		return
	var adds: Array = []
	var boss_c: Combatant = null
	for st in m.enemies:
		var c: Combatant = st["c"]
		if not c.alive or c.downed:
			continue
		if str(st.get("enemyId", "")) == "rusk":
			boss_c = c
		else:
			adds.append(st)
	var bphase_now := str(m.boss.get("phase", ""))
	var boss_fight: bool = boss_c != null and bphase_now != "" and bphase_now != "intro" and bphase_now != "dead"
	if not adds.is_empty() or boss_fight:
		_fight(adds, boss_c, boss_fight)
	else:
		_explore()


func _fight(adds: Array, boss_c: Combatant, boss_fight: bool) -> void:
	var hero: Combatant = m.hero
	var target: Combatant = boss_c
	if not adds.is_empty():
		target = null
		var best := 1.0e9
		for st in adds:
			var c: Combatant = st["c"]
			var d := absf(c.position.x - hero.position.x)
			if d < best:
				best = d
				target = c
	if target == null:
		return
	var dx := target.position.x - hero.position.x
	var adx := absf(dx)
	var dir := 1.0 if dx >= 0.0 else -1.0
	var axis := 0.0
	var is_boss_target: bool = target == boss_c
	var want_min := 150.0
	var want_max := 250.0
	if is_boss_target:
		want_min = 200.0
		want_max = 300.0
	if boss_fight and boss_c != null:
		# Kite the boss (not the add): keep 200..300 px from Rusk, run away
		# from every wind-up / charge, and run THROUGH him when the wall is
		# close behind the hero (never get cornered).
		var bst := str(m.boss_state.get("state", ""))
		var bdx := hero.position.x - boss_c.position.x
		var bdist := absf(bdx)
		var away := 1.0 if bdx >= 0.0 else -1.0
		var arena: Dictionary = m.encounter.get("boss", {})
		var ax0 := float(arena.get("arenaX0", 13680.0)) + 72.0
		var ax1 := float(arena.get("arenaX1", 14720.0)) - 72.0
		var pending := ""
		if m.boss_state.get("attack", {}) is Dictionary:
			pending = str((m.boss_state["attack"] as Dictionary).get("id", ""))
		var winding: bool = bst == "windup" and (pending == "rusk_shoulder_charge" or ((pending == "rusk_ground_slam" or pending == "rusk_whirlwind" or pending == "rusk_berserker_rage") and bdist < 290.0) or (pending == "rusk_cleaver_smash" and bdist < 190.0) or (pending == "rusk_blazing_flask" and bdist < 200.0))
		if winding or bst == "charge":
			if (away < 0.0 and hero.position.x < ax0 + 70.0) or (away > 0.0 and hero.position.x > ax1 - 70.0):
				axis = -away
			else:
				axis = away
		elif bdist > want_max:
			axis = -away
		elif bdist < want_min:
			if (away < 0.0 and hero.position.x < ax0 + 50.0) or (away > 0.0 and hero.position.x > ax1 - 50.0):
				axis = -away
			else:
				axis = away
		else:
			axis = 0.0
		# hard wall guard: never stand in the corner strips
		if hero.position.x < ax0 + 20.0:
			axis = 1.0
		elif hero.position.x > ax1 - 20.0:
			axis = -1.0
	else:
		if adx < want_min:
			axis = -dir
		elif adx > want_max:
			axis = dir
	# Face the target, then shoot.
	m.cursor_world = target.center()
	if float(hero.cooldown_of("longbow_shot")) <= 0.0 and not m.engine.is_casting(hero.id):
		m.control_primary(true)
		shots_fired += 1
	var ab: Dictionary = hero.ability_in_slot("ability1")
	if not ab.is_empty():
		var aid := str(ab.get("id", ""))
		if m.ability_armed:
			m.control_toggle_ability()
		elif float(hero.cooldown_of(aid)) <= 0.0 and hero.stats.mana >= float(ab.get("manaCost", 0.0)) and adx <= 380.0 and not m.engine.is_casting(hero.id):
			m.cursor_world = target.center()
			if m.control_ability():
				volleys_cast += 1
	if hero.stats.hp < hero.stats.max_hp() * 0.45 and hero.potions > 0 and potion_lock <= 0.0:
		m.control_potion()
		potions_used += 1
		potion_lock = 0.6
	var jump := _stuck_jump(axis)
	m.control_move(DT, axis, jump, false)


func _explore() -> void:
	var hero: Combatant = m.hero
	var objs: Array = []
	for rec in m.civilian_mgr.civilians:
		if str(rec["state"]) != "rescued":
			objs.append({"kind": "civ", "x": float(rec["x"]), "rec": rec})
	for rec in m.container_states:
		if not bool(rec["opened"]):
			objs.append({"kind": "container", "x": float(rec["x"]), "rec": rec})
	objs.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return float(a["x"]) < float(b["x"]))
	if objs.is_empty():
		# nothing left: walk right into the Bandit Captain's hall
		_walk(hero.position.x + 300.0, 0.0)
		return
	var obj: Dictionary = objs[0]
	var rec: Dictionary = obj["rec"]
	if str(obj["kind"]) == "civ":
		_civ_objective(rec, float(obj["x"]))
	else:
		_container_objective(rec, float(obj["x"]))


func _walk(target_x: float, stop_dist: float) -> bool:
	var hero: Combatant = m.hero
	var dx := target_x - hero.position.x
	if absf(dx) <= stop_dist:
		m.control_move(DT, 0.0, false, false)
		return true
	var axis := 1.0 if dx > 0.0 else -1.0
	var jump := _stuck_jump(axis)
	m.control_move(DT, axis, jump, false)
	return false


func _stuck_jump(axis: float) -> bool:
	var hero: Combatant = m.hero
	if axis != 0.0 and hero.on_ground and absf(hero.position.x - last_x) < 0.4:
		stuck += 1
	else:
		stuck = 0
	last_x = hero.position.x
	if stuck >= 8 and jump_lock <= 0.0 and hero.on_ground:
		jump_lock = 0.35
		stuck = 0
		return true
	return false


func _fire_at(c: Combatant) -> void:
	var hero: Combatant = m.hero
	m.control_move(DT, 0.0, false, false)
	m.cursor_world = c.center()
	if float(hero.cooldown_of("longbow_shot")) <= 0.0 and not m.engine.is_casting(hero.id):
		m.control_primary(true)
		shots_fired += 1


func _civ_objective(rec: Dictionary, cx: float) -> void:
	var hero: Combatant = m.hero
	var rope: Combatant = rec.get("rope")
	var rope_dead: bool = rope == null or not rope.alive or rope.stats.hp <= 0.0
	var anim := str(rec.get("anim", ""))
	if not rope_dead:
		var stop_x := cx - 30.0
		if absf(hero.position.x - stop_x) > 5.0:
			_walk(stop_x, 4.0)
		else:
			_fire_at(rope)
		return
	if anim == "freed_idle":
		if absf(hero.position.x - cx) > 60.0:
			_walk(cx - 50.0 if hero.position.x < cx else cx + 50.0, 4.0)
		else:
			m.control_move(DT, 0.0, false, false)
			m.control_interact()
		return
	# rope just broke: wait for the civilian to settle (freed -> freed_idle)
	m.control_move(DT, 0.0, false, false)


func _container_objective(rec: Dictionary, cx: float) -> void:
	var hero: Combatant = m.hero
	var def: Dictionary = rec["def"]
	var kind := str(def.get("openMethod", "attack"))
	if float(rec.get("opening", 0.0)) > 0.0:
		# hold still while the interact timer runs
		m.control_move(DT, 0.0, false, false)
		return
	if kind == "interact":
		if absf(hero.position.x - cx) > 8.0:
			_walk(cx - 2.0, 3.0)
		else:
			m.control_move(DT, 0.0, false, false)
			m.control_interact()
		return
	# breakable (barrel / crate)
	var c: Combatant = rec["c"]
	if c == null or not c.alive or c.stats.hp <= 0.0:
		m.control_move(DT, 0.0, false, false)
		return
	var stop_x := cx - 36.0
	if absf(hero.position.x - stop_x) > 5.0:
		_walk(stop_x, 4.0)
	else:
		_fire_at(c)


# ---------------------------------------------------------------------------
# Result
# ---------------------------------------------------------------------------

func _finish() -> void:
	var wall := float(Time.get_ticks_msec() - wall_t0) / 1000.0
	var out: Dictionary = {
		"mission": "mission_1_bandit_territory",
		"hero": "archer",
		"simSeconds": snappedf(sim_time, 0.01),
		"simMinutes": snappedf(sim_time / 60.0, 0.01),
		"wallSeconds": snappedf(wall, 0.01),
		"frames": frames,
		"overlay": str(m.overlay),
		"stats": m.stats.duplicate(true),
		"deaths": deaths,
		"potionsUsed": potions_used,
		"shotsFired": shots_fired,
		"volleysCast": volleys_cast,
		"heroHp": snappedf(float(m.hero.stats.hp), 0.01),
		"heroMaxHp": snappedf(float(m.hero.stats.max_hp()), 0.01),
		"wavesSpawned": 0,
		"wavesCleared": 0,
		"civiliansRescued": m.civilian_mgr.rescued_count() if m.civilian_mgr != null else 0,
		"containersOpened": 0,
		"bossDefeated": bool(m.stats.get("bossDefeated", false)),
		"musicLog": m.music_log.duplicate(true),
		"timeline": timeline,
	}
	for w in m.wave_states:
		if bool(w["spawned"]):
			out["wavesSpawned"] = int(out["wavesSpawned"]) + 1
		if bool(w["cleared"]):
			out["wavesCleared"] = int(out["wavesCleared"]) + 1
	for rec in m.container_states:
		if bool(rec["opened"]):
			out["containersOpened"] = int(out["containersOpened"]) + 1
	var dir_path := ProjectSettings.globalize_path("res://../docs/evidence")
	DirAccess.make_dir_recursive_absolute(dir_path)
	var f := FileAccess.open(OUT_JSON, FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify(out, "  "))
		f.close()
	print("")
	print("PLAYTHROUGH RESULT")
	print("  result overlay: %s" % str(out["overlay"]))
	print("  mission time (sim): %.1f s = %.2f min" % [float(out["simSeconds"]), float(out["simMinutes"])])
	print("  wall time: %.1f s (%d frames)" % [wall, frames])
	print("  waves spawned: %d / cleared: %d" % [int(out["wavesSpawned"]), int(out["wavesCleared"])])
	print("  civilians rescued: %d / 4" % int(out["civiliansRescued"]))
	print("  containers opened: %d / 14" % int(out["containersOpened"]))
	print("  boss defeated: %s" % str(out["bossDefeated"]))
	print("  hero deaths: %d, potions used: %d, shots: %d, volleys: %d" % [deaths, potions_used, shots_fired, volleys_cast])
	print("  stats: %s" % JSON.stringify(out["stats"]))
	print("  music cues: %s" % JSON.stringify(m.music_log))
	var ok: bool = str(out["overlay"]) == "success" and bool(out["bossDefeated"])
	print("  COMPLETE: %s" % ("YES" if ok else "NO"))
	quit(0 if ok else 1)
