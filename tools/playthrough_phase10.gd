extends SceneTree
##
## Phase 10 balance bot: plays Mission 1 - Bandit Territory solo with a chosen
## hero, from the BEGIN button to the Mission Success screen, with real inputs
## (move, jump, primary attack, ability 1, interact, potion). No teleports and
## no state changes: only the same control_* calls the player's keyboard/mouse
## make. Based on tools/playthrough_phase6.gd.
##
## Run it headless with a fixed 60 Hz step so it finishes fast:
##   godot --headless --fixed-fps 60 --path client -s ../tools/playthrough_phase10.gd -- --hero=berserker
##
## Output: a timeline of every section, wave, rescue, container, boss phase and
## overlay transition, printed to stdout and written to
## docs/evidence/phase10_playthrough_<hero>.json.
##

const DT := 1.0 / 60.0
const GROUND := 320.0
var hero_id := "archer"
var max_sim_seconds := 2700.0
var boss_log_t := 0.0
var unstuck_t := 0.0
var unstuck_phase := 0
var unstuck_dir := 0.0
var still_t := 0.0
var still_x := 0.0
var primary_id := "longbow_shot"
var ability_casts := 0
var melee := false
var ability_want := {"min": 0.0, "max": 380.0}
var primary_range := 100.0


## True when the hero's ability 1 should be used now given its kind and the
## distance to the target.
func _ability_ready(hero: Combatant, target: Combatant, adx: float) -> bool:
	if target == null:
		return false
	if adx > float(ability_want["max"]) or adx < float(ability_want["min"]) and hero_id != "healer":
		return false
	match hero_id:
		"healer":
			return hero.stats.hp < hero.stats.max_hp() * 0.70
		"templar":
			return hero.stats.hp < hero.stats.max_hp() * 0.85
		"berserker":
			return adx <= float(ability_want["max"])
		"mage":
			return adx <= float(ability_want["max"])
		_:
			# archer: volley with a target in range (best with several enemies, but
			# the cooldown is short enough to use on single targets too)
			return adx <= float(ability_want["max"])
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
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--hero="):
			hero_id = argument.trim_prefix("--hero=")
		elif argument.begins_with("--max="):
			max_sim_seconds = float(argument.trim_prefix("--max="))
	var hero_name := hero_id.capitalize()
	var heroes: Variant = _read_json("res://data/heroes.json").get("heroes", [])
	var primary: Dictionary = {}
	var ability: Dictionary = {}
	if heroes is Array:
		for entry in heroes:
			if entry is Dictionary and str((entry as Dictionary).get("id", "")) == hero_id:
				hero_name = str((entry as Dictionary).get("name", hero_name))
				for ab in (entry as Dictionary).get("abilities", []):
					if ab is Dictionary and str(ab.get("inputSlot", "")) == "primary":
						primary = ab
					elif ab is Dictionary and str(ab.get("inputSlot", "")) == "ability1":
						ability = ab
	primary_id = str(primary.get("id", "longbow_shot"))
	melee = str(primary.get("kind", "")) == "melee_arc"
	primary_range = float(primary.get("range", 100.0))
	setup_hero_profile(str(ability.get("kind", "")), primary_range)
	var mission_node = load("res://src/mission/mission.gd").new()
	mission_node.setup({
		"mode": "solo", "heroId": hero_id, "heroName": hero_name,
		"missionId": "mission_1_bandit_territory", "missionName": "Bandit Territory",
		"players": [{"slot": 0, "name": "PLAYER 1", "heroId": hero_id, "heroName": hero_name}],
	})
	root.add_child(mission_node)
	m = mission_node
	for i in 3:
		await physics_frame
	_rec("begin_pressed")
	m._begin_mission()
	for i in 2:
		await physics_frame
	m.hero_node.active = false
	var limit := int(max_sim_seconds / DT)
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
			if m.hero != null:
				var dbg: Array = []
				for rec in m.civilian_mgr.civilians:
					if str(rec["state"]) != "rescued":
						dbg.append("civ %s x=%.0f state=%s anim=%s" % [str(rec["id"]), float(rec["x"]), str(rec["state"]), str(rec.get("anim", ""))])
				for rec in m.container_states:
					if not bool(rec["opened"]):
						dbg.append("loot %s x=%.0f" % [str(rec["id"]), float(rec["x"])])
				print("STALL hero x=%.1f y=%.1f on_ground=%s hp=%.0f downed=%s section=%s" % [m.hero.position.x, m.hero.position.y, str(m.hero.on_ground), m.hero.stats.hp, str(m.hero.downed), str(m.current_section_id)])
				print("STALL objectives: %s" % ", ".join(dbg))
			break
	_track()
	for i in 3:
		await physics_frame
	_finish()


## Distance band and ability trigger per hero, so every hero fights in its own
## role: melee heroes stay in reach, ranged heroes keep their distance.
func setup_hero_profile(ability_kind: String, primary_range: float) -> void:
	match hero_id:
		"templar":
			ability_want = {"min": 30.0, "max": 300.0}
		"berserker":
			ability_want = {"min": 20.0, "max": 120.0}
		"healer":
			ability_want = {"min": 0.0, "max": 120.0}   # heal: self-centred radius 100
		"mage":
			ability_want = {"min": 100.0, "max": 300.0} # ice blast radius 150, range 380
		_:
			ability_want = {"min": 100.0, "max": 380.0} # archer volley radius 170, range 420


func _reach() -> float:
	# distance to keep from a target for the primary attack
	if melee:
		return 42.0
	return 150.0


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
	if ["fight", "phase_2"].has(str(m.boss.get("phase", ""))) and sim_time >= boss_log_t:
		boss_log_t = sim_time + 15.0
		var bc = null
		for st in m.enemies:
			if str(st.get("enemyId", "")) == "rusk":
				bc = st["c"]
		if bc != null and m.hero != null:
			print("BOSSDBG t=%.1f hp=%.0f/%.0f hero_x=%.0f boss_x=%.0f dist=%.0f hero_hp=%.0f" % [sim_time, float(bc.stats.hp), float(bc.stats.max_hp()), m.hero.position.x, bc.position.x, absf(bc.position.x - m.hero.position.x), m.hero.stats.hp])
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
	if melee:
		want_min = 12.0
		want_max = 48.0
	elif hero_id == "healer":
		want_min = 110.0
		want_max = 200.0
	elif hero_id == "mage":
		want_min = 160.0
		want_max = 320.0
	if is_boss_target:
		match hero_id:
			"berserker": want_min = 12.0; want_max = 70.0
			"templar": want_min = 30.0; want_max = 70.0
			"healer": want_min = 110.0; want_max = 260.0
			"mage": want_min = 160.0; want_max = 320.0
			_: want_min = 200.0; want_max = 300.0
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
	var in_reach: bool = adx <= (float(primary_range) * 0.9 if melee else 620.0) or is_boss_target
	if m.ability_armed and not _ability_ready(hero, target, adx):
		m.control_toggle_ability()
	if in_reach and float(hero.cooldown_of(primary_id)) <= 0.0 and not m.engine.is_casting(hero.id):
		m.control_primary(true)
		shots_fired += 1
	var ab: Dictionary = hero.ability_in_slot("ability1")
	if not ab.is_empty():
		var aid := str(ab.get("id", ""))
		if m.ability_armed:
			m.control_toggle_ability()
		elif float(hero.cooldown_of(aid)) <= 0.0 and hero.stats.mana >= float(ab.get("manaCost", 0.0)) and _ability_ready(hero, target, adx) and not m.engine.is_casting(hero.id):
			m.cursor_world = target.center()
			if m.control_ability():
				volleys_cast += 1
				ability_casts += 1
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
	# Unstick: step back for a short run-up, then hop forward over the obstacle.
	if unstuck_t > 0.0:
		unstuck_t -= DT
		if unstuck_t <= 0.0 and unstuck_phase == 1:
			unstuck_phase = 2
			unstuck_t = 0.6
		elif unstuck_t <= 0.0:
			unstuck_phase = 0
		m.control_move(DT, -unstuck_dir if unstuck_phase == 1 else unstuck_dir, true, false)
		return false
	if axis != 0.0 and absf(hero.position.x - still_x) < 0.3:
		still_t += DT
	else:
		still_t = 0.0
		still_x = hero.position.x
	if still_t > 1.5:
		still_t = 0.0
		unstuck_t = 30.0 / maxf(120.0, float(hero.stats.move_speed()))
		unstuck_phase = 1
		unstuck_dir = axis
		m.control_move(DT, -axis, true, false)
		return false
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
	if absf(c.position.x - hero.position.x) <= (float(primary_range) * 0.9 if melee else 640.0) and float(hero.cooldown_of(primary_id)) <= 0.0 and not m.engine.is_casting(hero.id):
		m.control_primary(true)
		shots_fired += 1


func _civ_objective(rec: Dictionary, cx: float) -> void:
	var hero: Combatant = m.hero
	var rope: Combatant = rec.get("rope")
	var rope_dead: bool = rope == null or not rope.alive or rope.stats.hp <= 0.0
	var anim := str(rec.get("anim", ""))
	if not rope_dead:
		var stop_x := float(rope.position.x) - (42.0 if melee else 34.0)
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
	var stop_x := cx - (42.0 if melee else 36.0)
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
		"hero": hero_id,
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
		"abilityCasts": ability_casts,
		"damageDealt": snappedf(float(m.stats.get("damageDealt", 0.0)), 0.1),
		"damageTaken": snappedf(float(m.stats.get("damageTaken", 0.0)), 0.1),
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
	var out_json := "res://../docs/evidence/phase10_playthrough_%s.json" % hero_id
	var f := FileAccess.open(out_json, FileAccess.WRITE)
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
	print("  hero deaths: %d, potions used: %d, shots: %d, abilities: %d" % [deaths, potions_used, shots_fired, volleys_cast])
	print("  stats: %s" % JSON.stringify(out["stats"]))
	print("  music cues: %s" % JSON.stringify(m.music_log))
	var ok: bool = str(out["overlay"]) == "success" and bool(out["bossDefeated"])
	print("  COMPLETE: %s" % ("YES" if ok else "NO"))
	quit(0 if ok else 1)
