extends Node2D

## Mission 1 runtime (Phase 3 playable slice of "Bandit Territory").
## Flow: character selection -> briefing -> Mission 1 forest road.
##
## - Loads the mission from res://data/missions.json (Mission 1 is the
##   startMissionId entry) and the chosen hero from res://data/heroes.json.
## - Solo spawns ONE player (payload players[0]); the payload already carries
##   the player list so the same Start payload can feed a lobby party later.
## - Reuses the Phase 2 combat core and the arena presentation stack (hero
##   controller, FX, camera, HUD with ability slots and cooldowns).
## - Phase 4 slice scope: the forest trail holds the six Phase 3 practice
##   targets, then the bandit camp from res://data/encounters.json: four
##   enemy waves (Bandit Swordsman, Archer, Brute, Commander) driven by the
##   reusable EnemyAI profiles, and four captured civilians freed by cutting
##   their ropes and rewarded once on Interact (CivilianManager).

signal navigate(screen_name: String, payload: Dictionary)

const WorldScript := preload("res://src/mission/mission_world.gd")
const FxScript := preload("res://src/arena/arena_fx.gd")
const HeroScript := preload("res://src/arena/arena_hero.gd")
const HudScript := preload("res://src/arena/arena_hud.gd")
const HeroSpriteScript := preload("res://src/core/hero_sprite.gd")
const HeroAnimScript := preload("res://src/core/hero_anim_driver.gd")
const EnemySpriteScript := preload("res://src/core/enemy_sprite.gd")
const CivilianSpriteScript := preload("res://src/core/civilian_sprite.gd")
const TerrainScript := preload("res://src/combat/terrain.gd")
const ActorScale := preload("res://src/core/actor_scale.gd")
const BossCutsceneOverlay := preload("res://src/ui/boss_cutscene_overlay.gd")

const SLOTS := ["primary", "ability1"]
const SIM_SEED := 20261221
const MISSION_WIDTH := 1600.0
const ARENA_HEIGHT := 360.0
const GROUND_Y := 320.0
const SPAWN_POINT := Vector2(96.0, 320.0)
const HERO_RESPAWN_SECONDS := 3.5
const PLAYABLE_SECTION_ID := "forest_trail"
## Phase 6: full Mission 1 (Bandit Territory) tuning constants.
const STORY_SECONDS := 7.0
const BOSS_VIEW_SCALE := 1.12
## Mission 2: tower arrow-volley hazard phases (encounter.hazards).
const HAZARD_SAFE := "safe"
const HAZARD_WARNING := "warning"
const HAZARD_VOLLEY := "volley"
## Phase 3 practice targets on the forest trail (replaced by mission waves in
## Phase 4). Clusters let area abilities hit several targets at once.
const PRACTICE_TARGETS := [
	{"dummyId": "training_dummy", "x": 430.0},
	{"dummyId": "training_dummy", "x": 700.0},
	{"dummyId": "training_dummy", "x": 760.0},
	{"dummyId": "sparring_dummy", "x": 1040.0},
	{"dummyId": "training_dummy", "x": 1260.0},
	{"dummyId": "training_dummy", "x": 1320.0},
]

var _payload: Dictionary = {}
var hero_id := "archer"
var hero_name := "Hero"
var hero_def: Dictionary = {}
var mission_id := ""
var mission: Dictionary = {}
var mission_name := ""
var mission_chapter := ""
var mission_width := MISSION_WIDTH
var arena_height := ARENA_HEIGHT
var ground_y := GROUND_Y
var spawn_point := SPAWN_POINT
var hero_respawn_seconds := HERO_RESPAWN_SECONDS
var potions_start := 3

var players: Array = []

var rules: CombatRules
var engine: CombatEngine
var terrain = null
var hero: Combatant
var buffs_data: Dictionary = {}
var training_data: Dictionary = {}
var dummy_defs: Dictionary = {}

var world: Node2D
var fx: Node2D
var hero_node: CharacterBody2D
var hero_sprite: Node2D = null
var hero_anim: RefCounted = null
var camera: CameraRig
var hud: CanvasLayer
## Boss cutscene overlay (encounters.json -> boss.cutscene on arrival, boss.defeatCutscene on defeat) while it plays.
var _boss_cutscene_overlay: CanvasLayer = null
## Which boss cutscene the overlay is showing: "arrival" or "defeat".
var _boss_cutscene_kind := ""
## True while the boss defeat story video plays before the Mission Success screen.
var _boss_defeat_cutscene_playing := false
var _boss_defeat_cutscene_state := ""

var dummy_views: Array = []
var pedestals: Array = []
var actors: Node2D = null

# --- Phase 4: bandit waves and civilian rescue ---
var balance_data: Dictionary = {}
var enemies_data: Dictionary = {}
var civilians_data: Dictionary = {}
var encounter: Dictionary = {}
var encounter_id := ""
var enemy_defs: Dictionary = {}
var practice_targets: Array = []
var enemies: Array = []              # EnemyAI states, one per spawned bandit
var enemy_views: Dictionary = {}     # enemy instance id -> {node, loaded, anim}
var enemy_spawn_log: Array = []
var wave_states: Array = []          # encounter waves: trigger, delay, spawns, cleared
var wave_events: Array = []
var wave_clock := 0.0
var civilian_mgr: CivilianManager = null
var civilian_views: Dictionary = {}  # civilian id -> {node, loaded, anim}
var civilian_events: Array = []
var encounter_rng: RandomNumberGenerator = null
var cursor_world := Vector2.ZERO
var crouching := false
## Ability aiming mode: R arms the ability (ability cursor, range and area
## preview); the next left click casts it. R again cancels.
var ability_armed := false
var downed_timer := 0.0
var _paused := false
var _briefing := true
var _time := 0.0
var _recent_events: Array = []

var _brief_root: Control = null
var _brief_canvas: Control = null
var _brief_buttons: Dictionary = {}

# --- Phase 6: full Mission 1 "Bandit Territory" -----------------------------
var _full := false                   # true for the full layout (encounter.layout == "full")
var enemy_hp_scale := 1.0            # encounter.enemyHpScale (full Mission 1 tuning; slice = 1.0)
var loot_data: Dictionary = {}
var buff_defs: Dictionary = {}
var container_states: Array = []     # loot containers: {id, containerId, def, c, x, y, opened, opening, near}
var pickups: Array = []              # world pickups: {id, kind, buffId, futureId, name, color, x, y, ttl, claimLock}
var loot_events: Array = []
# --- Phase 7: loot, inventory and player progression ---
var future_defs: Dictionary = {}     # future unlock id -> def (progression.json save.futureUnlocks)
var _profile_future_run: Dictionary = {}  # future items picked up this run, saved on mission success
var _profile_recorded := false      # true after the current run was saved on mission success
var profile_result: Dictionary = {}  # last mission success progress: {xpGained, xp, level, levelBefore, levelUp, potions}
# --- Replay rewards: medals, rank and the online weekly best-time list ---------
var _weekly_http: HTTPRequest = null
var _weekly: Dictionary = {}          # last weekly best-time list answer (server "weekly" JSON)
var _weekly_status := "idle"          # idle | loading | ok | offline
var _weekly_entry: Dictionary = {}    # this run's line from the POST answer
var _weekly_improved := false         # true when this run improved the player's weekly time
var _weekly_pending_kind := ""        # "list" | "submit" for the request in flight
var pending_pickup_id := 0
var section_states: Array = []       # mission sections in encounter order
var current_section_id := ""
var section_events: Array = []
var stats: Dictionary = {}
# Story card (section 1: mission introduction).
var _story_active := false
var _story_left := 0.0
var _story_shown_at := -1.0
var _story_dismissed_at := -1.0
# Boss encounter.
var boss: Dictionary = {}            # mission-side boss state (phase, intro timers, bar)
var boss_state: Dictionary = {}      # EnemyAI state of Rusk (also present in `enemies`)
var boss_id := ""
var _boss_active := false
var _boss_dead := false
var _boss_death_left := 0.0
var _boss_civilians_hint_shown := false
var _spawns_stopped := false
var arena_locked := false
var _cine: Dictionary = {}           # boss intro cinematic
var _cine_active := false
var music_cue := ""                  # music cue (mission_1_explore / combat / boss / victory)
var _result_time := 0.0               # Phase 9: time shown on the Mission Failed screen
var _abandoned := false               # Phase 9: the current run ended by ABANDON MISSION
var music_log: Array = []
# Progression + result overlays.
var progression: MissionProgression = null
var overlay := "none"                # "none" | "success" | "coming_soon"
var _over_root: Control = null
var _over_canvas: Control = null
var _over_buttons: Dictionary = {}
var _victory_time := 0.0
var _coming_soon_count := 0
var _next_requested := false         # guards against duplicate Next Mission requests
var progression_events: Array = []
var _last_safe_pos := Vector2.ZERO
var boss_events: Array = []
## Mission 2 hazard (tower arrow volleys): live timers and the event log.
var hazard_states: Array = []        # one record per encounter.hazards entry
var hazard_events: Array = []


func setup(payload: Dictionary) -> void:
	_payload = payload.duplicate(true)


func _ready() -> void:
	hero_id = str(_payload.get("heroId", "archer"))
	hero_name = str(_payload.get("heroName", "Hero"))
	_load_data()
	_build_scene()
	_build_simulation()
	_build_briefing()
	_build_overlays()
	_build_weekly_request()
	if not Settings.settings_changed.is_connected(_on_settings_changed):
		Settings.settings_changed.connect(_on_settings_changed)
	set_process(true)
	if bool(_payload.get("cutsceneDone", false)):
		# Back from the pre-mission cutscene video: the story was just shown,
		# so skip the briefing and the start story card and begin right away.
		_start_mission_now(false)
	else:
		# Replay rewards: load this week's best-time list while the briefing shows.
		_request_weekly_list()


func _exit_tree() -> void:
	if Settings.settings_changed.is_connected(_on_settings_changed):
		Settings.settings_changed.disconnect(_on_settings_changed)


# ---------------------------------------------------------------------------
# Data
# ---------------------------------------------------------------------------

func _load_data() -> void:
	var heroes: Array = HeroData.load_heroes()
	for entry in heroes:
		if entry is Dictionary and str(entry.get("id", "")) == hero_id:
			hero_def = entry
			break
	if hero_def.is_empty() and not heroes.is_empty() and heroes[0] is Dictionary:
		hero_def = heroes[0]
		hero_id = str(hero_def.get("id", "archer"))
	if not hero_def.is_empty():
		hero_name = str(hero_def.get("name", hero_name))

	# Solo spawns one player: players[0] from the selection payload.
	players.clear()
	for entry in _payload.get("players", []):
		if entry is Dictionary and str(entry.get("heroId", "")) != "":
			players.append(entry)
	if players.is_empty():
		players.append({"slot": 0, "name": "PLAYER 1", "heroId": hero_id, "heroName": hero_name})

	future_defs.clear()
	var progression_data: Dictionary = HeroData.load_progression()
	var save_cfg: Dictionary = PlayerProfile.save_block(progression_data)
	for entry in save_cfg.get("futureUnlocks", []):
		if entry is Dictionary and str(entry.get("id", "")) != "":
			future_defs[str(entry["id"])] = entry

	mission = HeroData.mission_by_id(str(_payload.get("missionId", "")))
	mission_id = str(mission.get("id", ""))
	mission_name = str(mission.get("name", "Mission 1"))
	mission_chapter = str(mission.get("chapter", "Mission 1"))

	var balance: Dictionary = HeroData.load_balance()
	balance_data = balance
	rules = CombatRules.from_balance(balance)
	buffs_data = HeroData.load_buffs()
	training_data = HeroData.load_training()
	var arena_cfg: Dictionary = training_data.get("arena", {})
	hero_respawn_seconds = float(arena_cfg.get("heroRespawnSeconds", HERO_RESPAWN_SECONDS)) + 1.0
	potions_start = int(arena_cfg.get("potionsStart", 3))
	arena_height = ARENA_HEIGHT
	dummy_defs.clear()
	for entry in training_data.get("dummies", []):
		if entry is Dictionary:
			dummy_defs[str(entry.get("id", ""))] = entry

	# Phase 4 encounter layout: bandit waves, captured civilians and the
	# practice targets of the playable slice (res://data/encounters.json).
	enemies_data = HeroData.load_enemies()
	civilians_data = HeroData.load_civilians()
	# Phase 6: payload encounterId selects a layout explicitly (the Phase 4
	# slice in the legacy tests); otherwise the full mission layout is the
	# default entry of the mission in encounters.json.
	encounter = HeroData.encounter_for_mission(mission_id, str(_payload.get("encounterId", "")))
	encounter_id = str(encounter.get("id", ""))
	_full = str(encounter.get("layout", "")) == "full"
	# Full-layout tuning knob (encounters.json): scales the HP of the regular
	# wave bandits for this mission only. Party scaling and boss HP scaling are
	# applied on top of it; damage is never scaled.
	enemy_hp_scale = maxf(0.1, float(encounter.get("enemyHpScale", 1.0))) if _full else 1.0
	loot_data = HeroData.load_loot()
	buff_defs.clear()
	for entry in buffs_data.get("buffs", []):
		if entry is Dictionary:
			var bdef: Dictionary = CombatEngine.buff_def_from_data(entry)
			buff_defs[str(bdef.get("id", ""))] = bdef
	if progression == null:
		progression = MissionProgression.new()
	else:
		progression.load_data()
	enemy_defs.clear()
	for entry in enemies_data.get("enemies", []):
		if entry is Dictionary:
			enemy_defs[str(entry.get("id", ""))] = entry
	mission_width = float(encounter.get("width", MISSION_WIDTH))
	ground_y = float(encounter.get("groundY", GROUND_Y))
	spawn_point = Vector2(float(encounter.get("heroSpawnX", SPAWN_POINT.x)), ground_y)
	# An encounter that lists `practiceTargets` (even an empty list, as the full
	# Mission 1 layout does) defines its own targets. Only encounters without
	# the key at all (the Phase 4 slice) fall back to the built-in list.
	practice_targets.clear()
	var has_targets_key: bool = encounter.has("practiceTargets") and encounter.get("practiceTargets") is Array
	if has_targets_key:
		for entry in encounter.get("practiceTargets", []):
			if entry is Dictionary:
				practice_targets.append(entry)
	else:
		practice_targets = PRACTICE_TARGETS.duplicate(true)


# ---------------------------------------------------------------------------
# Scene
# ---------------------------------------------------------------------------

func _build_scene() -> void:
	world = WorldScript.new()
	world.name = "MissionWorld"
	add_child(world)
	world.bind(self)

	# Phase 4 sprites (bandits, captured civilians) sit between the world and
	# the FX layer.
	actors = Node2D.new()
	actors.name = "MissionActors"
	add_child(actors)

	# Production hero sprite (Phase 3). Falls back to the procedural puppet in
	# the FX layer when a hero has no sprite set.
	hero_sprite = HeroSpriteScript.new()
	hero_sprite.name = "HeroSprite"
	if hero_sprite.load_hero(hero_id, ActorScale.SCALE):
		add_child(hero_sprite)
		hero_sprite.position = spawn_point
		hero_anim = HeroAnimScript.new()
	else:
		hero_sprite = null
		hero_anim = null

	fx = FxScript.new()
	fx.name = "MissionFx"
	add_child(fx)
	fx.bind(self)

	hero_node = HeroScript.new()
	hero_node.name = "MissionHero"
	hero_node.arena = self
	add_child(hero_node)
	hero_node.snap_to(spawn_point)

	camera = CameraRigScript.new()
	camera.name = "CameraRig"
	add_child(camera)
	camera.configure(Rect2(0.0, 0.0, mission_width, arena_height), Settings.camera_zoom)
	camera.set_targets([hero_node], true)

	hud = HudScript.new()
	hud.name = "MissionHud"
	add_child(hud)
	hud.bind(self)
	hud.menu_pressed.connect(_open_pause)
	hud.resume_requested.connect(_resume)
	hud.reset_requested.connect(_reset_mission)
	hud.exit_requested.connect(_on_abandon_pressed)
	hud.settings_requested.connect(_on_settings_pressed)
	hud.feedback_requested.connect(_on_feedback_pressed)


const CameraRigScript := preload("res://src/gameplay/camera_rig.gd")


func _build_simulation() -> void:
	engine = CombatEngine.new(rules, SIM_SEED)
	engine.load_buff_defs(buffs_data)
	engine.bounds = Rect2(0.0, 0.0, mission_width, arena_height)
	terrain = TerrainScript.new()
	terrain.load_from_encounter(encounter)
	engine.terrain = terrain if not terrain.is_empty() else null
	engine.combat_event.connect(_on_combat_event)

	arena_locked = false
	if camera != null:
		camera.clear_focus_override()
		camera.clear_shake()
		camera.set_world_bounds(Rect2(0.0, 0.0, mission_width, arena_height))
	hero = Combatant.from_hero(hero_def, rules)
	hero.id = "hero"
	hero.display_name = hero_name
	hero.team = "hero"
	hero.potions = _starting_potions()
	_sync_profile_potions()
	engine.add_combatant(hero, spawn_point, 1)
	ability_armed = false

	dummy_views.clear()
	var index := 0
	for spawn in practice_targets:
		index += 1
		var dummy_id := str(spawn.get("dummyId", ""))
		if not dummy_defs.has(dummy_id):
			continue
		var def: Dictionary = dummy_defs[dummy_id]
		var c := Combatant.from_dummy("t_%s_%d" % [dummy_id, index], def, rules)
		var pos := Vector2(float(spawn.get("x", 500.0)), ground_y)
		engine.add_combatant(c, pos, -1)
		dummy_views.append({
			"c": c,
			"def": def,
			"role": str(def.get("role", "passive")),
			"name": str(def.get("name", "Dummy")),
			"x": pos.x,
			"y": pos.y,
			"respawn_in": float(def.get("respawnSeconds", 4.0)),
			"winding": false,
			"windup": 0.0,
			"windup_total": 0.55,
			"face": -1,
		})

	downed_timer = 0.0
	crouching = false
	_recent_events.clear()
	if hero_anim != null:
		hero_anim.bind(self, hero_sprite)
	if hero_sprite != null:
		hero_sprite.position = hero.position
		hero_sprite.set_facing(1)
	if hero_node != null:
		hero_node.snap_to(hero.position)
		hero_node.facing = 1
	if camera != null and hero_node != null:
		camera.set_targets([hero_node], true)
	if fx != null:
		fx.clear()
	_build_encounter()


# ---------------------------------------------------------------------------
# Phase 4: bandit waves and civilian rescue
# ---------------------------------------------------------------------------

func _build_encounter() -> void:
	if actors != null:
		for child in actors.get_children():
			actors.remove_child(child)
			child.queue_free()
	enemies.clear()
	enemy_views.clear()
	enemy_spawn_log.clear()
	wave_states.clear()
	wave_events.clear()
	wave_clock = 0.0
	civilian_views.clear()
	civilian_events.clear()
	civilian_mgr = null
	encounter_rng = RandomNumberGenerator.new()
	encounter_rng.seed = SIM_SEED + 101
	container_states.clear()
	pickups.clear()
	pending_pickup_id = 0
	loot_events.clear()
	section_events.clear()
	_reset_boss_state()
	_build_hazards()
	_build_waves()
	_build_civilians()
	_build_sections()
	if _full:
		_build_containers()
	stats = {
		"banditsDefeated": 0, "bossDefeated": false, "civiliansRescued": 0,
		"containersOpened": 0, "pickupsCollected": 0, "deaths": 0,
		"sectionsEntered": 0,
	}
	_victory_time = 0.0
	_coming_soon_count = 0
	progression_events.clear()
	story_reset()
	_set_music("")
	_next_requested = false
	_set_overlay("none")


func _party_hp_scale() -> float:
	var party := maxi(1, players.size())
	for entry in balance_data.get("partySizeScaling", []):
		if entry is Dictionary and int(entry.get("partySize", 0)) == party:
			return float(entry.get("enemyHp", 1.0))
	return 1.0


## Boss health scaling by player count only (balance.json partySizeScaling.bossHp).
## Boss damage is never multiplied: only the HP pool scales with the party.
func _boss_hp_scale(party_size: int = -1) -> float:
	var party := party_size if party_size > 0 else maxi(1, players.size())
	for entry in balance_data.get("partySizeScaling", []):
		if entry is Dictionary and int(entry.get("partySize", 0)) == party:
			return float(entry.get("bossHp", 1.0))
	return 1.0


func _build_waves() -> void:
	var n := 0
	for entry in encounter.get("waves", []):
		if not (entry is Dictionary):
			continue
		n += 1
		wave_states.append({
			"id": str(entry.get("id", "wave_%d" % n)),
			"index": n,
			"trigger": str(entry.get("trigger", "enter")),
			"triggerX": float(entry.get("triggerX", 1600.0)),
			"delaySeconds": float(entry.get("delaySeconds", 0.5)),
			"delay_left": -1.0,
			"spawned": false,
			"cleared": false,
			"cleared_at": -1.0,
			"spawns": entry.get("spawns", []),
			"enemy_ids": [],
			"def": entry,
		})


func _build_civilians() -> void:
	civilian_mgr = CivilianManager.new()
	civilian_mgr.event.connect(_on_civilian_event)
	civilian_mgr.setup(civilians_data, buffs_data, rules, encounter_rng, engine)
	var lengths := {}
	var idx := 0
	for entry in encounter.get("civilians", []):
		if not (entry is Dictionary):
			continue
		idx += 1
		var place: Dictionary = (entry as Dictionary).duplicate(true)
		if not place.has("id"):
			place["id"] = "civ_%d" % idx
		var pos := Vector2(float(place.get("x", 500.0)), ground_y)
		var rec: Dictionary = civilian_mgr.add_civilian(place, pos, 1)
		var view: Node2D = CivilianSpriteScript.new()
		view.name = "Civilian_" + str(rec["id"])
		if actors != null:
			actors.add_child(view)
		else:
			add_child(view)
		view.position = pos
		var loaded: bool = view.load_role(str(rec["role"]), ActorScale.SCALE)
		view.set_facing(1)
		civilian_views[rec["id"]] = {"node": view, "loaded": loaded, "anim": str(rec["anim"])}
		if loaded:
			for anim_name in ["rope_hit", "rope_break", "rescue_stand", "thank_you"]:
				lengths[anim_name] = view.anim_length(anim_name)
	civilian_mgr.configure_anim_lengths(lengths)


func _update_waves(dt: float) -> void:
	wave_clock += dt
	if _spawns_stopped:
		# Boss death (or the start of the boss intro) stops all normal spawning.
		return
	for w in wave_states:
		if bool(w["spawned"]):
			if not bool(w["cleared"]) and _wave_alive(w) == 0:
				w["cleared"] = true
				w["cleared_at"] = snappedf(wave_clock, 0.01)
				wave_events.append({"type": "wave_cleared", "waveId": w["id"], "at": snappedf(wave_clock, 0.01)})
				if hud != null:
					hud.show_toast("WAVE CLEARED - %s" % _wave_label(w), UiKit.COLOR_GOLD_LIGHT, 1.4)
			continue
		if float(w["delay_left"]) >= 0.0:
			w["delay_left"] = float(w["delay_left"]) - dt
			if float(w["delay_left"]) <= 0.0:
				if str(w["trigger"]) == "boss_intro":
					_start_boss_intro(w)
				else:
					_spawn_wave(w)
			continue
		if _wave_trigger_ready(w):
			w["delay_left"] = maxf(0.0, float(w["delaySeconds"]))
			wave_events.append({"type": "wave_armed", "waveId": w["id"], "at": snappedf(wave_clock, 0.01)})


func _wave_trigger_ready(w: Dictionary) -> bool:
	if hero == null or hero.downed or not hero.is_targetable():
		return false
	if str(w["trigger"]) == "boss_intro":
		# The boss intro waits for the boss arena trigger and never re-fires.
		if _boss_active or _boss_dead or _cine_active or bool(w["spawned"]):
			return false
		return hero.position.x >= _boss_trigger_x()
	if _cine_active:
		return false
	if hero.position.x < float(w["triggerX"]):
		return false
	if str(w["trigger"]) == "previous_wave_cleared":
		var prev := int(w["index"]) - 2
		if prev < 0 or prev >= wave_states.size():
			return true
		return bool(wave_states[prev]["spawned"]) and bool(wave_states[prev]["cleared"])
	return true


func _wave_alive(w: Dictionary) -> int:
	var n := 0
	for st in enemies:
		if str(st["wave"]) == str(w["id"]) and not EnemyAI.is_dead(st):
			n += 1
	return n


func _wave_label(w: Dictionary) -> String:
	return str(w["id"]).replace("_", " ").to_upper()


func _spawn_wave(w: Dictionary) -> void:
	w["spawned"] = true
	var hp_scale := _party_hp_scale() * enemy_hp_scale
	var count := 0
	for entry in w["spawns"]:
		if not (entry is Dictionary):
			continue
		var enemy_id := str(entry.get("enemyId", ""))
		if not enemy_defs.has(enemy_id):
			continue
		count += 1
		var def: Dictionary = enemy_defs[enemy_id]
		var inst := "%s_%s_%d" % [str(w["id"]), enemy_id, count]
		# A spawn may give its own height (for example a guard on a raised deck);
		# most spawns stand on the ground.
		var spawn_y := float(entry.get("y", ground_y))
		var pos := Vector2(float(entry.get("x", hero.position.x + 300.0)), spawn_y)
		var st: Dictionary = EnemyAI.make_state(inst, def, entry, rules, hp_scale, str(w["id"]))
		var c: Combatant = st["c"]
		engine.add_combatant(c, pos, -1)
		c.ground_y = spawn_y
		enemies.append(st)
		w["enemy_ids"].append(inst)
		_spawn_enemy_view(st, def, pos)
		enemy_spawn_log.append({
			"waveId": str(w["id"]), "id": inst, "enemyId": enemy_id,
			"x": snappedf(pos.x, 0.1), "maxHp": snappedf(c.stats.max_hp(), 0.01),
			"at": snappedf(wave_clock, 0.01),
		})
	if count > 0:
		wave_events.append({"type": "wave_spawned", "waveId": str(w["id"]), "count": count, "at": snappedf(wave_clock, 0.01)})
		if hud != null:
			hud.show_toast("%s - %s" % [_enemy_plural(), _wave_label(w)], UiKit.COLOR_AMBER, 1.6)
		_set_music(_music_cue("combat", "mission_1_combat"))


func _spawn_enemy_view(st: Dictionary, def: Dictionary, pos: Vector2) -> void:
	var node: Node2D = EnemySpriteScript.new()
	node.name = "Enemy_" + str(st["id"])
	if actors != null:
		actors.add_child(node)
	else:
		add_child(node)
	node.position = pos
	var px_scale := ActorScale.SCALE
	var start_anim := "idle"
	if str(st["tier"]) == "boss":
		# The Bandit Captain is drawn about 2.2x the height of a regular bandit.
		px_scale = ActorScale.SCALE * BOSS_VIEW_SCALE
		start_anim = str(st.get("anim", "idle"))
	var loaded: bool = node.load_enemy(str(st["enemyId"]), def.get("sprite", {}), px_scale)
	node.set_facing(int(st["c"].facing) if int(st["c"].facing) != 0 else -1)
	if start_anim != "idle":
		node.play(start_anim, true)
	enemy_views[st["id"]] = {"node": node, "loaded": loaded, "anim": start_anim}


func _update_enemies(dt: float) -> void:
	for st in enemies:
		EnemyAI.update(st, engine, dt)
		var view: Variant = enemy_views.get(st["id"], null)
		if view == null:
			continue
		var node: Node2D = view["node"]
		if node == null or not is_instance_valid(node):
			continue
		var c: Combatant = st["c"]
		node.position = c.position
		node.set_facing(c.facing)
		var want := EnemyAI.current_anim(st)
		if str(view["anim"]) != want:
			view["anim"] = want
			node.play(want, true)


func _sync_civilian_views() -> void:
	if civilian_mgr == null:
		return
	for rec in civilian_mgr.civilians:
		var view: Variant = civilian_views.get(rec["id"], null)
		if view == null:
			continue
		var node: Node2D = view["node"]
		if node == null or not is_instance_valid(node):
			continue
		var want := str(rec["anim"])
		if str(view["anim"]) != want:
			view["anim"] = want
			node.play(want, true)
		var phase := str(rec["phase"])
		if phase == CivilianManager.PHASE_WAITING or phase == CivilianManager.PHASE_REWARDED:
			var near: bool = hero != null and absf(hero.position.x - float(rec["x"])) <= rules.interact_range
			node.set_facing((1 if hero.position.x >= float(rec["x"]) else -1) if near else 1)
		else:
			node.set_facing(1)


func _civilian_name(civilian_id: String) -> String:
	if civilian_mgr == null:
		return "CIVILIAN"
	var rec: Variant = civilian_mgr.get_civilian(civilian_id)
	if rec == null:
		return "CIVILIAN"
	return str(rec["name"])


func _summarize_civilian_event(ev: Dictionary) -> Dictionary:
	var out := {"type": str(ev.get("type", "")), "civilianId": str(ev.get("civilianId", ""))}
	for key in ["state", "phase", "ropeHp", "ropeMax", "playerId", "sourceId", "remote", "amount", "indicator"]:
		if ev.has(key):
			out[key] = ev[key]
	if ev.has("reward") and ev["reward"] is Dictionary:
		var r: Dictionary = ev["reward"]
		out["reward"] = str(r.get("id", ""))
		out["rewardName"] = str(r.get("name", ""))
	return out


func _on_civilian_event(ev: Dictionary) -> void:
	civilian_events.append(_summarize_civilian_event(ev))
	if civilian_events.size() > 48:
		civilian_events.pop_front()
	if fx != null:
		fx.on_event(ev)
	Audio.on_combat_event(ev, false)
	var type := str(ev.get("type", ""))
	match type:
		"rope_broken":
			var who := _civilian_name(str(ev.get("civilianId", "")))
			if hud != null:
				hud.show_toast("ROPES CUT - %s FREED" % who.to_upper(), UiKit.COLOR_GOLD_LIGHT, 1.6)
		"civilian_waiting":
			if hud != null:
				hud.show_toast("%s IS WAITING - PRESS %s TO RESCUE" % [_civilian_name(str(ev.get("civilianId", ""))).to_upper(), Settings.binding_label("interact")], UiKit.COLOR_GOLD_LIGHT, 2.2)
		"reward_granted":
			var reward: Dictionary = ev.get("reward", {})
			var kind := str(reward.get("kind", ""))
			var rname := str(reward.get("name", "")).to_upper()
			if hud != null:
				if kind == "potion":
					_sync_profile_potions()
					hud.show_toast("RESCUED! +1 HEALTH POTION (%d/%d)" % [hero.potions, rules.max_potions], UiKit.COLOR_GREEN, 2.0)
				else:
					hud.show_toast("RESCUED! %s" % rname, _event_color(reward), 2.0)
		"civilian_rescued":
			if bool(ev.get("remote", false)) and hud != null:
				var r2: Dictionary = ev.get("reward", {})
				hud.show_toast("%s RESCUED BY %s - %s" % [_civilian_name(str(ev.get("civilianId", ""))).to_upper(), str(ev.get("playerId", "ALLY")).to_upper(), str(r2.get("name", "")).to_upper()], UiKit.COLOR_GOLD_LIGHT, 1.8)
		_:
			pass


# ---------------------------------------------------------------------------
# Phase 6: Mission 1 sections, loot, story card, boss and overlays
# ---------------------------------------------------------------------------

func is_full_layout() -> bool:
	return _full


# --- sections ---------------------------------------------------------------

func _build_sections() -> void:
	section_states.clear()
	section_events.clear()
	current_section_id = ""
	var mdefs := {}
	for entry in mission.get("sections", []):
		if entry is Dictionary:
			mdefs[str(entry.get("id", ""))] = entry
	var idx := 0
	for sec in encounter.get("sections", []):
		if not (sec is Dictionary):
			continue
		idx += 1
		var sid := str(sec.get("id", ""))
		var md: Dictionary = mdefs.get(sid, {})
		section_states.append({
			"id": sid,
			"index": idx,
			"x0": float(sec.get("x0", 0.0)),
			"x1": float(sec.get("x1", 0.0)),
			"kind": str(sec.get("kind", "")),
			"name": str(md.get("name", sid.replace("_", " ").capitalize())),
			"targetSeconds": float(md.get("targetSeconds", 0.0)),
			"entered": false,
			"enteredAt": -1.0,
			"leftAt": -1.0,
		})


func _update_sections() -> void:
	if section_states.is_empty() or hero == null:
		return
	var x := hero.position.x
	var found := ""
	for sec in section_states:
		if x >= float(sec["x0"]) and x < float(sec["x1"]):
			found = str(sec["id"])
			break
	if found == "":
		found = str(section_states[section_states.size() - 1]["id"])
	if found == current_section_id:
		return
	for sec in section_states:
		if str(sec["id"]) == current_section_id and float(sec["leftAt"]) < 0.0:
			sec["leftAt"] = snappedf(wave_clock, 0.01)
	current_section_id = found
	for sec in section_states:
		if str(sec["id"]) == found:
			if not bool(sec["entered"]):
				sec["entered"] = true
				sec["enteredAt"] = snappedf(wave_clock, 0.01)
				stats["sectionsEntered"] = int(stats.get("sectionsEntered", 0)) + 1
			section_events.append({"type": "section_entered", "sectionId": found, "index": int(sec["index"]), "at": snappedf(wave_clock, 0.01)})
			if hud != null:
				hud.show_toast("%02d - %s" % [int(sec["index"]), str(sec["name"]).to_upper()], UiKit.COLOR_GOLD_LIGHT, 1.8)
			break
	if _over_canvas != null:
		_over_canvas.queue_redraw()


func section_name(section_id: String) -> String:
	for sec in section_states:
		if str(sec["id"]) == section_id:
			return str(sec["name"])
	return ""


# --- loot containers and world pickups --------------------------------------

func _build_containers() -> void:
	var defs := {}
	for d in loot_data.get("containers", []):
		if d is Dictionary:
			defs[str(d.get("id", ""))] = d
	for entry in encounter.get("loot", []):
		if not (entry is Dictionary):
			continue
		var cid := str(entry.get("containerId", ""))
		if not defs.has(cid):
			continue
		var def: Dictionary = defs[cid]
		var inst := str(entry.get("id", "loot_%d" % container_states.size()))
		var c: Combatant = Combatant.from_container(inst, def, rules)
		var pos := Vector2(float(entry.get("x", 0.0)), ground_y)
		engine.add_combatant(c, pos, -1)
		container_states.append({
			"id": inst, "containerId": cid, "def": def, "c": c,
			"x": pos.x, "y": ground_y, "opened": false, "opening": 0.0, "near": false, "openedBy": "",
		})


## Nearest unopened Interact container (chest / supply box) inside reach.
func _nearest_interact_container() -> Dictionary:
	if hero == null or not hero.is_targetable():
		return {}
	var best := {}
	var best_d := INF
	for rec in container_states:
		if bool(rec["opened"]):
			continue
		if str((rec["def"] as Dictionary).get("openMethod", "attack")) != "interact":
			continue
		var d := absf(hero.position.x - float(rec["x"]))
		if d <= rules.interact_range and d < best_d:
			best_d = d
			best = rec
	return best


func _nearest_interact_container_id() -> String:
	var rec: Dictionary = _nearest_interact_container()
	return str(rec.get("id", ""))


## Interact press near a chest / supply box starts the opening hold.
func _try_open_interact_container() -> bool:
	var rec: Dictionary = _nearest_interact_container()
	if rec.is_empty():
		return false
	if float(rec["opening"]) <= 0.0:
		rec["opening"] = maxf(0.05, float((rec["def"] as Dictionary).get("interactHoldSeconds", 0.5)))
		if hud != null:
			hud.show_toast("OPENING %s..." % str((rec["def"] as Dictionary).get("name", "CONTAINER")).to_upper(), UiKit.COLOR_GOLD_LIGHT, 1.0)
	return true


func _container_record(container_id: String) -> Dictionary:
	for rec in container_states:
		if str(rec["id"]) == container_id:
			return rec
	return {}


func _update_containers(dt: float) -> void:
	for rec in container_states:
		if bool(rec["opened"]):
			rec["near"] = false
			continue
		var near: bool = hero != null and hero.is_targetable() and not hero.downed and absf(hero.position.x - float(rec["x"])) <= rules.interact_range + 6.0
		rec["near"] = near
		if float(rec["opening"]) > 0.0:
			if not near or hero == null or not hero.is_targetable() or hero.downed:
				rec["opening"] = 0.0
				continue
			rec["opening"] = float(rec["opening"]) - dt
			if float(rec["opening"]) <= 0.0:
				_open_container(rec, "interact")


## Breaks / opens a container: removes its hurtbox and rolls its loot table
## into world pickups (ported from the multiplayer server mission logic).
func _open_container(rec: Dictionary, method: String) -> void:
	if rec.is_empty() or bool(rec["opened"]):
		return
	rec["opened"] = true
	rec["opening"] = 0.0
	rec["near"] = false
	rec["openedBy"] = "hero"
	var c: Combatant = rec["c"]
	if c.alive:
		c.alive = false
		c.stats.hp = 0.0
	engine.remove_combatant(c.id)
	stats["containersOpened"] = int(stats.get("containersOpened", 0)) + 1
	Audio.play_sfx("chest_open" if method == "interact" else "crate_break")
	var def: Dictionary = rec["def"]
	loot_events.append({
		"type": "container_opened", "containerId": rec["id"], "containerType": rec["containerId"],
		"name": str(def.get("name", "Container")), "method": method,
		"x": snappedf(float(rec["x"]), 0.1), "at": snappedf(wave_clock, 0.01),
	})
	var table := {}
	for t in loot_data.get("lootTables", []):
		if t is Dictionary and str(t.get("id", "")) == str(def.get("lootTableId", "")):
			table = t
			break
	if hud != null:
		hud.show_toast("%s OPENED" % str(def.get("name", "CONTAINER")).to_upper(), UiKit.COLOR_GOLD_LIGHT, 1.4)
	if table.is_empty():
		return
	var rolls := maxi(1, int(table.get("rolls", 1)))
	var cfg: Dictionary = loot_data.get("worldPickup", {})
	for i in rolls:
		var reward := _roll_loot_entry(table)
		if str(reward.get("kind", "none")) == "none":
			continue
		pending_pickup_id += 1
		var offset := (float(i) - float(rolls - 1) * 0.5) * 24.0 + (encounter_rng.randf() - 0.5) * 10.0
		var px := clampf(float(rec["x"]) + offset, 16.0, mission_width - 16.0)
		var pk := {
			"id": "pickup_%d" % pending_pickup_id, "kind": str(reward["kind"]), "buffId": str(reward["buffId"]),
			"futureId": str(reward.get("futureId", "")),
			"name": str(reward["name"]), "color": str(reward["color"]), "x": px, "y": ground_y,
			"ttl": float(cfg.get("dropLifetimeSeconds", 30.0)), "claimLock": float(cfg.get("claimLockSeconds", 0.25)),
		}
		pickups.append(pk)
		loot_events.append({
			"type": "pickup_spawned", "pickupId": pk["id"], "kind": pk["kind"], "buffId": pk["buffId"], "futureId": pk["futureId"],
			"name": pk["name"], "x": snappedf(px, 0.1), "at": snappedf(wave_clock, 0.01),
		})


## Phase 7: potions the hero carries into the mission. The full mission uses
## the saved profile inventory (persisted between missions); the Phase 4/6
## slice keeps its fixed start so the legacy slice tests stay unchanged.
func _starting_potions() -> int:
	if _full:
		return clampi(Profile.potions(), 0, rules.max_potions)
	return clampi(potions_start, 0, rules.max_potions)


func _sync_profile_potions() -> void:
	if not _full or hero == null:
		return
	Profile.set_potions(hero.potions)


func _roll_loot_entry(table: Dictionary) -> Dictionary:
	var entries: Array = []
	for entry in table.get("entries", []):
		if entry is Dictionary:
			entries.append(entry)
	if entries.is_empty():
		return {"kind": "none", "buffId": "", "futureId": "", "name": "Nothing", "color": "#9aa9c2"}
	var total := 0.0
	for entry in entries:
		total += maxf(0.0, float(entry.get("weight", 0.0)))
	if total <= 0.0:
		return {"kind": "none", "buffId": "", "futureId": "", "name": "Nothing", "color": "#9aa9c2"}
	var roll := encounter_rng.randf() * total
	var acc := 0.0
	var chosen := str((entries[entries.size() - 1] as Dictionary).get("reward", "nothing"))
	for entry in entries:
		acc += maxf(0.0, float(entry.get("weight", 0.0)))
		if roll < acc:
			chosen = str(entry.get("reward", "nothing"))
			break
	if chosen == "potion":
		return {"kind": "potion", "buffId": "", "futureId": "", "name": "Health Potion", "color": "#e05a5a"}
	if chosen == "mana":
		return {"kind": "mana", "buffId": "", "futureId": "", "name": "Mana Draught", "color": "#5b8def"}
	if chosen.begins_with("future:"):
		var fid := chosen.substr(7)
		var fdef: Dictionary = future_defs.get(fid, {})
		return {"kind": "future", "buffId": "", "futureId": fid, "name": str(fdef.get("name", fid.capitalize())), "color": str(fdef.get("color", "#c9a227"))}
	if chosen.begins_with("buff:"):
		var bid := chosen.substr(5)
		var def: Dictionary = buff_defs.get(bid, {})
		return {"kind": "buff", "buffId": bid, "futureId": "", "name": str(def.get("name", bid)), "color": str(def.get("color", "#e2b85b"))}
	return {"kind": "none", "buffId": "", "futureId": "", "name": "Nothing", "color": "#9aa9c2"}


func _update_pickups(dt: float) -> void:
	if pickups.is_empty():
		return
	var cfg: Dictionary = loot_data.get("worldPickup", {})
	var potion_radius := float(cfg.get("potionPickupRadius", 34.0))
	var buff_radius := float(cfg.get("buffPickupRadius", 34.0))
	var mana_radius := float(cfg.get("manaPickupRadius", 34.0))
	var default_radius := float(cfg.get("defaultPickupRadius", 34.0))
	var mana_restore := float(cfg.get("manaRestoreAmount", 40.0))
	var i := pickups.size() - 1
	while i >= 0:
		var pk: Dictionary = pickups[i]
		pk["ttl"] = float(pk["ttl"]) - dt
		pk["claimLock"] = maxf(0.0, float(pk["claimLock"]) - dt)
		if float(pk["ttl"]) <= 0.0:
			loot_events.append({"type": "pickup_expired", "pickupId": pk["id"], "kind": pk["kind"], "name": pk["name"], "x": snappedf(float(pk["x"]), 0.1), "at": snappedf(wave_clock, 0.01)})
			pickups.remove_at(i)
			i -= 1
			continue
		# Potions at capacity and mana draughts at full mana stay in the world
		# until the hero has room for them.
		if float(pk["claimLock"]) <= 0.0 and hero != null and hero.is_targetable() and not hero.downed:
			var kind := str(pk["kind"])
			var radius := potion_radius if kind == "potion" else (buff_radius if kind == "buff" else (mana_radius if kind == "mana" else default_radius))
			if absf(hero.position.x - float(pk["x"])) <= radius:
				var collected := false
				var event_extra: Dictionary = {}
				if kind == "potion":
					if hero.potions < rules.max_potions:
						hero.potions = mini(rules.max_potions, hero.potions + 1)
						collected = true
						_sync_profile_potions()
						if hud != null:
							hud.show_toast("+1 HEALTH POTION (%d/%d)" % [hero.potions, rules.max_potions], UiKit.COLOR_GREEN, 1.8)
				elif kind == "mana":
					var before := hero.stats.mana
					if before < hero.stats.max_mana() - 0.5:
						hero.stats.mana = minf(hero.stats.max_mana(), before + mana_restore)
						collected = true
						event_extra["mana"] = snappedf(hero.stats.mana, 0.1)
						event_extra["restored"] = snappedf(hero.stats.mana - before, 0.1)
						if hud != null:
							hud.show_toast("+%d MANA" % int(roundf(hero.stats.mana - before)), Color("#7fa7ff"), 1.6)
				elif kind == "future":
					var future_id := str(pk.get("futureId", ""))
					var known := future_defs.has(future_id)
					var fdef: Dictionary = future_defs.get(future_id, {})
					var fd_name := str(fdef.get("name", future_id.capitalize()))
					if known:
						Profile.add_future_unlock(future_id, 1)
					_profile_future_run[future_id] = int(_profile_future_run.get(future_id, 0)) + 1
					collected = true
					event_extra["futureId"] = future_id
					event_extra["futureCount"] = int(_profile_future_run[future_id])
					if hud != null:
						hud.show_toast("FOUND: %s  -  SAVED FOR A FUTURE UNLOCK" % fd_name.to_upper(), Color(str(pk["color"])), 2.2)
				else:
					var def: Dictionary = buff_defs.get(str(pk["buffId"]), {})
					if not def.is_empty():
						var action: String = hero.apply_buff(def, "loot:" + str(pk["id"]))
						collected = action != "ignored"
					if collected and hud != null:
						hud.show_toast("BUFF: %s" % str(pk["name"]).to_upper(), Color(str(pk["color"])), 1.8)
				if collected:
					stats["pickupsCollected"] = int(stats.get("pickupsCollected", 0)) + 1
					Audio.play_sfx("buff" if kind == "buff" else ("reward" if kind == "future" else "pickup"))
					var ev := {"type": "pickup_collected", "pickupId": pk["id"], "kind": pk["kind"], "buffId": pk["buffId"], "futureId": str(pk.get("futureId", "")), "name": pk["name"], "x": snappedf(float(pk["x"]), 0.1), "at": snappedf(wave_clock, 0.01)}
					for key in event_extra.keys():
						ev[key] = event_extra[key]
					loot_events.append(ev)
					pickups.remove_at(i)
		i -= 1


# --- Mission data helpers (shared by Mission 1 and Mission 2) ---------------

func _ambience() -> String:
	var music: Variant = mission.get("music", {})
	if music is Dictionary and str((music as Dictionary).get("ambience", "")) != "":
		return str((music as Dictionary).get("ambience"))
	return "forest"


func _enemy_plural() -> String:
	return str(mission.get("enemyPlural", "BANDITS")).to_upper()


func _story_card_cfg() -> Dictionary:
	var sc: Variant = mission.get("storyCard", {})
	return sc if sc is Dictionary else {}


func _story_headline() -> String:
	var headline := str(_story_card_cfg().get("headline", ""))
	if headline != "":
		return headline.to_upper()
	return mission_name.to_upper()


func _story_road_ahead() -> Array:
	var lines: Array = []
	var road: Variant = _story_card_cfg().get("roadAhead", [])
	if road is Array:
		for line in road:
			lines.append(str(line))
	if not lines.is_empty():
		return lines
	# Fallback: pair up the mission section names.
	var names: Array = []
	for sec in mission.get("sections", []):
		if sec is Dictionary:
			names.append(str((sec as Dictionary).get("name", "")).to_upper())
	var out: Array = []
	var i := 0
	while i < names.size():
		var row := str(names[i])
		if i + 1 < names.size():
			row += "  -  " + str(names[i + 1])
		out.append(row)
		i += 2
	return out


func _story_footer() -> String:
	var footer := str(_story_card_cfg().get("footer", ""))
	if footer != "":
		return footer
	var mins := int((mission.get("estimatedMinutes", {}) as Dictionary).get("target", 18))
	return "%d SECTIONS  -  ABOUT %d MINUTES  -  UP TO 3 PLAYERS ON THE WEB LOBBY" % [mission.get("sections", []).size(), mins]


func _briefing_lines() -> Array:
	var bc: Variant = mission.get("briefingCard", {})
	if bc is Dictionary and (bc as Dictionary).get("summary", []) is Array:
		var out: Array = []
		for line in (bc as Dictionary).get("summary", []):
			out.append(str(line).replace("{interact}", Settings.binding_label("interact")))
		if not out.is_empty():
			return out
	var mins := int((mission.get("estimatedMinutes", {}) as Dictionary).get("target", 18))
	return ["FULL MISSION: %d SECTIONS, ABOUT %d MINUTES. WIN: DEFEAT THE BOSS AND RESCUE ALL %d CIVILIANS." % [mission.get("sections", []).size(), mins, mission.get("civilians", []).size()]]


func _briefing_enter_line() -> String:
	var bc: Variant = mission.get("briefingCard", {})
	if bc is Dictionary and str((bc as Dictionary).get("enterLine", "")) != "":
		return str((bc as Dictionary).get("enterLine"))
	return "CHOOSE BEGIN MISSION TO ENTER THE %s." % mission_name.to_upper()


func _boss_defeated_label() -> String:
	var completion: Variant = mission.get("completion", {})
	var text := ""
	if completion is Dictionary:
		text = str((completion as Dictionary).get("bossDefeated", ""))
	if text == "":
		text = str(boss.get("displayName", "THE BOSS"))
	return text.to_upper()


func _phase_toast() -> String:
	if boss_state.is_empty():
		return ""
	var phases: Array = boss_state.get("phases", [])
	var pi := clampi(int(boss_state.get("phase_index", 0)), 0, maxi(0, phases.size() - 1))
	if pi < phases.size() and phases[pi] is Dictionary:
		var text := str((phases[pi] as Dictionary).get("enterToast", ""))
		if text != "":
			return text
	return "%s IS ENRAGED!" % str(boss.get("name", "THE BOSS")).to_upper()


# --- Mission 2: tower arrow-volley hazards (encounter.hazards) ---------------

func _build_hazards() -> void:
	hazard_states.clear()
	hazard_events.clear()
	var idx := 0
	for entry in encounter.get("hazards", []):
		if not (entry is Dictionary):
			continue
		idx += 1
		var period := maxf(0.6, float(entry.get("periodSeconds", 3.6)))
		var warn := clampf(float(entry.get("warningSeconds", 1.0)), 0.05, period - 0.2)
		var active := clampf(float(entry.get("activeSeconds", 0.4)), 0.05, maxf(0.05, period - warn - 0.05))
		var x0 := float(entry.get("x0", 0.0))
		var x1 := float(entry.get("x1", x0 + 1.0))
		if x1 <= x0:
			continue
		hazard_states.append({
			"id": str(entry.get("id", "hazard_%d" % idx)),
			"kind": str(entry.get("kind", "arrow_volley")),
			"name": str(entry.get("name", "Arrow Volley")),
			"sectionId": str(entry.get("sectionId", "")),
			"x0": x0, "x1": x1,
			"period": period, "warning": warn, "active": active,
			"offset": float(entry.get("offsetSeconds", 0.0)),
			"damage": maxf(0.0, float(entry.get("damage", 10.0))),
			"knockback": maxf(0.0, float(entry.get("knockback", 60.0))),
			"t": 0.0,
			"phase": HAZARD_SAFE,
			"left": maxf(0.0, period - warn - active),
			"cycles": 0, "warnings": 0, "volleys": 0, "hits": 0,
			"def": entry,
		})


func _hero_in_hazard() -> Dictionary:
	if hero == null or hero.downed:
		return {}
	var x := hero.position.x
	for hz in hazard_states:
		if x >= float(hz["x0"]) and x <= float(hz["x1"]):
			return hz
	return {}


func _hazard_near_hero(hz: Dictionary) -> bool:
	if hero == null:
		return false
	return hero.position.x >= float(hz["x0"]) - 160.0 and hero.position.x <= float(hz["x1"]) + 160.0


func _update_hazards(dt: float) -> void:
	if hazard_states.is_empty() or _player_locked():
		return
	for hz in hazard_states:
		hz["t"] = float(hz["t"]) + dt
		var period := float(hz["period"])
		var warn := float(hz["warning"])
		var active := float(hz["active"])
		var safe := maxf(0.05, period - warn - active)
		var local := fposmod(float(hz["t"]) + float(hz["offset"]), period)
		var phase := HAZARD_SAFE
		var left := safe - local
		if local >= safe + warn:
			phase = HAZARD_VOLLEY
			left = period - local
		elif local >= safe:
			phase = HAZARD_WARNING
			left = safe + warn - local
		if phase != str(hz["phase"]):
			hz["phase"] = phase
			if phase == HAZARD_WARNING:
				hz["warnings"] = int(hz["warnings"]) + 1
				hazard_events.append({"type": "hazard_warning", "hazardId": hz["id"], "at": snappedf(wave_clock, 0.01)})
				if hud != null and _hazard_near_hero(hz):
					hud.show_toast("%s  -  TIME YOUR RUN" % str(hz["name"]).to_upper(), UiKit.COLOR_AMBER, 1.0)
			elif phase == HAZARD_VOLLEY:
				hz["volleys"] = int(hz["volleys"]) + 1
				hz["cycles"] = int(hz["cycles"]) + 1
				_fire_arrow_volley(hz)
		hz["left"] = maxf(0.0, left)


## One tower volley: arrows sweep the whole lane. A hero on the ground inside
## [x0, x1] takes the hazard damage through the normal damage pipeline (block,
## shield, invulnerability and the downed flow still apply) and is pushed
## toward the nearer lane edge.
func _fire_arrow_volley(hz: Dictionary) -> void:
	hazard_events.append({"type": "hazard_volley", "hazardId": hz["id"], "at": snappedf(wave_clock, 0.01)})
	var magic_lane := str(hz.get("kind", "arrow_volley")) in ["grave_fire", "mirror_beam"]
	Audio.play_sfx("magic_hit" if magic_lane else "arrow_hit")
	if camera != null and _hazard_near_hero(hz):
		camera.add_shake(0.18)
	if hero == null or hero.downed or not hero.is_targetable() or not hero.on_ground:
		return
	var hx := hero.position.x
	if hx < float(hz["x0"]) or hx > float(hz["x1"]):
		return
	var dir_x := -1.0 if hx < (float(hz["x0"]) + float(hz["x1"])) * 0.5 else 1.0
	var ability := {
		"id": str(hz["id"]), "name": str(hz["name"]),
		"baseDamage": float(hz["damage"]), "damageScale": 0.0, "damageType": "physical",
		"knockback": float(hz["knockback"]),
	}
	var res: Dictionary = hero.take_damage(null, ability, {"source_id": "hazard:" + str(hz["id"]), "allow_crit": false, "knockback_dir": Vector2(dir_x, 0.0)})
	if bool(res.get("ignored", false)):
		return
	hz["hits"] = int(hz["hits"]) + 1
	hazard_events.append({"type": "hazard_hit", "hazardId": hz["id"], "at": snappedf(wave_clock, 0.01), "amount": float(res.get("amount", 0.0)), "hpDamage": float(res.get("hp_damage", 0.0)), "downed": bool(res.get("downed_now", false))})
	if hud != null:
		hud.show_toast("%s HIT  -%d HP" % [str(hz["name"]).to_upper(), int(roundf(float(res.get("hp_damage", 0.0))))], UiKit.COLOR_RED, 1.4)


func _hazards_debug() -> Array:
	var out: Array = []
	for hz in hazard_states:
		out.append({
			"id": hz["id"], "kind": hz["kind"], "name": hz["name"], "sectionId": hz["sectionId"],
			"x0": hz["x0"], "x1": hz["x1"], "period": hz["period"], "warning": hz["warning"], "active": hz["active"],
			"phase": hz["phase"], "left": snappedf(float(hz["left"]), 0.01), "t": snappedf(float(hz["t"]), 0.01),
			"cycles": int(hz["cycles"]), "warnings": int(hz["warnings"]), "volleys": int(hz["volleys"]), "hits": int(hz["hits"]),
			"damage": hz["damage"],
		})
	return out


# --- story card (section 1: mission introduction) ---------------------------

func story_reset() -> void:
	_story_active = false
	_story_left = 0.0
	_story_shown_at = -1.0
	_story_dismissed_at = -1.0


func story_state() -> Dictionary:
	return {"active": _story_active, "secondsLeft": snappedf(_story_left, 0.01), "shownAt": _story_shown_at, "dismissedAt": _story_dismissed_at}


func _start_story() -> void:
	if not _full:
		return
	_story_active = true
	_story_left = STORY_SECONDS
	_story_shown_at = snappedf(_time, 0.01)
	_story_dismissed_at = -1.0
	crouching = false
	ability_armed = false
	if hero_node != null:
		hero_node.active = false
	if _over_canvas != null:
		_over_canvas.queue_redraw()


func _dismiss_story() -> void:
	if not _story_active:
		return
	_story_active = false
	_story_dismissed_at = snappedf(_time, 0.01)
	if hero_node != null and not _paused and overlay == "none" and not _cine_active:
		hero_node.active = true
	if _over_canvas != null:
		_over_canvas.queue_redraw()
	_update_sections()


# --- music cue hook (no audio assets in this build) -------------------------

func _set_music(cue: String) -> void:
	if cue == music_cue:
		return
	music_cue = cue
	music_log.append({"cue": cue, "at": snappedf(wave_clock, 0.01)})
	# Phase 9: the cue drives the real audio (Audio maps mission_1_explore,
	# mission_1_combat, boss_rusk and mission_1_victory onto its tracks).
	Audio.play_cue(cue)


## Music cue for a missions.json `music` key (hook only: no audio assets).
func _music_cue(key: String, fallback: String) -> String:
	var music: Dictionary = mission.get("music", {}) if mission.get("music", {}) is Dictionary else {}
	return str(music.get(key, fallback))


# --- boss encounter ---------------------------------------------------------

func _reset_boss_state() -> void:
	_free_boss_cutscene()
	_boss_cutscene_kind = ""
	_boss_defeat_cutscene_playing = false
	_boss_defeat_cutscene_state = ""
	boss = {}
	boss_state = {}
	boss_id = ""
	boss_events.clear()
	_cine = {}
	_cine_active = false
	_boss_active = false
	_boss_dead = false
	_boss_death_left = 0.0
	_boss_civilians_hint_shown = false
	_spawns_stopped = false
	arena_locked = false


func _boss_trigger_x() -> float:
	var bcfg: Dictionary = encounter.get("boss", {})
	return float(bcfg.get("triggerX", 13720.0))


func _boss_death_seconds() -> float:
	if boss_state.is_empty():
		return 3.8
	var def: Dictionary = boss_state["def"]
	var death: Dictionary = (def.get("boss", {}) as Dictionary).get("death", {})
	return maxf(0.5, float(death.get("durationSeconds", 3.8)))


func _hide_enemy_view(st: Dictionary) -> void:
	var view: Variant = enemy_views.get(st["id"], null)
	if view == null:
		return
	var node: Node2D = view["node"]
	if node != null and is_instance_valid(node):
		node.visible = false


## Removes every living enemy except the boss (approach stragglers when the
## boss intro starts, reinforcements when the boss dies). No death events.
func _clear_other_enemies() -> void:
	for st in enemies:
		if not boss_state.is_empty() and st == boss_state:
			continue
		if EnemyAI.is_dead(st):
			continue
		var c: Combatant = st["c"]
		c.alive = false
		c.stats.hp = 0.0
		st["state"] = EnemyAI.STATE_DEAD
		engine.remove_combatant(c.id)
		_hide_enemy_view(st)


func _start_boss_intro(w: Dictionary) -> void:
	if _boss_active or _boss_dead or _cine_active:
		return
	var bcfg: Dictionary = encounter.get("boss", {})
	var def: Dictionary = enemy_defs.get(str(bcfg.get("enemyId", "rusk")), {})
	if def.is_empty():
		return
	w["spawned"] = true
	w["cleared"] = false
	var boss_enemy_id := str(bcfg.get("enemyId", "rusk"))
	boss_id = "boss_" + boss_enemy_id
	w["enemy_ids"].append(boss_id)
	# The approach adds retreat: the duel is one on one, and no normal wave
	# can spawn any more (only the boss's own Reinforcements can).
	_clear_other_enemies()
	_spawns_stopped = true
	ability_armed = false
	crouching = false
	# Lock the hall (hero and boss stay inside) and pan the camera to the throne.
	arena_locked = true
	var ax0 := float(bcfg.get("arenaX0", 13680.0))
	var ax1 := float(bcfg.get("arenaX1", 14720.0))
	engine.bounds = Rect2(ax0, 0.0, ax1 - ax0, arena_height)
	if camera != null:
		camera.focus_speed = 4.2
		camera.set_world_bounds(Rect2(ax0, 0.0, ax1 - ax0, arena_height))
		camera.set_focus_override(Vector2(float(bcfg.get("cameraX", 14260.0)), float(bcfg.get("cameraY", 180.0))))
	if hero_node != null:
		hero_node.active = false
	var boss_def_block: Dictionary = def.get("boss", {})
	var intro: Dictionary = boss_def_block.get("intro", {})
	var spawn_x := float(bcfg.get("spawnX", bcfg.get("throneX", 14260.0)))
	var st: Dictionary = EnemyAI.make_state(boss_id, def, {"x": spawn_x, "patrolFromX": spawn_x, "patrolToX": spawn_x}, rules, _boss_hp_scale(), str(w["id"]))
	st["scripted"] = true
	st["anim"] = "intro_emerge"
	var c: Combatant = st["c"]
	c.invulnerable = true
	c.position = Vector2(spawn_x, ground_y)
	c.ground_y = ground_y
	c.facing = -1
	engine.add_combatant(c, c.position, -1)
	enemies.append(st)
	boss_state = st
	_spawn_enemy_view(st, def, c.position)
	var death_block: Dictionary = boss_def_block.get("death", {})
	boss = {
		"enemyId": boss_enemy_id,
		"displayName": c.display_name,
		"phase": "intro",
		"phaseChanges": 0,
		"hpMax": snappedf(c.stats.max_hp(), 0.01),
		"hpScale": _boss_hp_scale(),
		"barVisible": false,
		"addsSpawned": 0,
		"introStartedAt": snappedf(wave_clock, 0.01),
		"fightStartedAt": -1.0,
		"defeatedAt": -1.0,
		"name": str(intro.get("name", c.display_name)),
		"title": str(intro.get("title", "")),
		"clueTitle": str(death_block.get("clueTitle", "A CLUE IN THE ASHES")),
		"clueLine": str(death_block.get("clueLine", "")),
	}
	_cine = {
		"cinematicId": str(intro.get("cinematicId", bcfg.get("introCinematicId", "rusk_intro"))),
		"t": 0.0,
		"stage": 0,
		"cameraFocusSeconds": float(intro.get("cameraFocusSeconds", bcfg.get("introCameraSeconds", 1.5))),
		"emergeSeconds": float(intro.get("emergeSeconds", bcfg.get("emergeSeconds", 1.7))),
		"tauntSeconds": float(intro.get("tauntSeconds", bcfg.get("tauntSeconds", 1.7))),
		"durationSeconds": float(intro.get("durationSeconds", 5.4)),
		"bossBarDelaySeconds": float(intro.get("bossBarDelaySeconds", bcfg.get("bossBarDelaySeconds", 3.6))),
		"name": str(intro.get("name", c.display_name)),
		"title": str(intro.get("title", "")),
		"musicCue": str(intro.get("musicCue", bcfg.get("musicCue", "boss_rusk"))),
		"cameraX": float(bcfg.get("cameraX", 14260.0)),
		"cameraY": float(bcfg.get("cameraY", 180.0)),
	}
	_cine_active = true
	_set_music(str(_cine["musicCue"]))
	Audio.play_sfx("boss_roar")
	boss_events.append({"type": "intro_started", "at": snappedf(wave_clock, 0.01), "cinematicId": _cine["cinematicId"], "musicCue": _cine["musicCue"]})
	var cut := _boss_cutscene()
	if not cut.is_empty():
		# Story cutscene: the boss arrival video plays over the frozen arena and
		# the fight begins when the video ends or the player skips it.
		_cine["cutsceneActive"] = true
		_cine["cutscene"] = cut
		_show_boss_cutscene(cut)
	if hud != null:
		hud.show_toast(str(intro.get("awaitToast", "%s AWAITS" % str(intro.get("name", c.display_name)).to_upper())), UiKit.COLOR_GOLD_LIGHT, 1.6)


## Boss arrival cutscene from encounters.json -> boss.cutscene ({} when the
## encounter has none).
func _boss_cutscene() -> Dictionary:
	return _boss_cutscene_entry("cutscene")


## Boss defeat cutscene from encounters.json -> boss.defeatCutscene ({} when
## the encounter has none).
func _boss_defeat_cutscene() -> Dictionary:
	return _boss_cutscene_entry("defeatCutscene")


func _boss_cutscene_entry(key: String) -> Dictionary:
	var bcfg: Variant = encounter.get("boss", {})
	if bcfg is Dictionary:
		var cut: Variant = (bcfg as Dictionary).get(key, {})
		if cut is Dictionary and str((cut as Dictionary).get("video", "")) != "":
			return cut
	return {}


func _show_boss_cutscene(cut: Dictionary, kind: String = "arrival") -> void:
	_free_boss_cutscene()
	_boss_cutscene_kind = kind
	_boss_cutscene_overlay = BossCutsceneOverlay.new()
	_boss_cutscene_overlay.name = "BossCutscene"
	_boss_cutscene_overlay.setup(cut)
	_boss_cutscene_overlay.finished.connect(_on_boss_cutscene_finished)
	add_child(_boss_cutscene_overlay)


func _free_boss_cutscene() -> void:
	if _boss_cutscene_overlay != null and is_instance_valid(_boss_cutscene_overlay):
		_boss_cutscene_overlay.queue_free()
	_boss_cutscene_overlay = null


func _on_boss_cutscene_finished(state: String) -> void:
	if _boss_cutscene_kind == "defeat":
		_boss_cutscene_kind = ""
		_boss_defeat_cutscene_state = state
		if state == "skipped":
			boss_events.append({"type": "defeat_skipped", "at": snappedf(wave_clock, 0.01)})
		else:
			boss_events.append({"type": "defeat_cutscene_ended", "state": state, "at": snappedf(wave_clock, 0.01)})
		_finish_boss_defeat_cutscene()
		return
	if not _cine_active or not bool(_cine.get("cutsceneActive", false)):
		return
	_boss_cutscene_kind = ""
	_cine["cutsceneActive"] = false
	_cine["cutsceneState"] = state
	if state == "skipped":
		boss_events.append({"type": "intro_skipped", "at": snappedf(wave_clock, 0.01)})
	_finish_boss_intro()


## The boss defeat video ended or was skipped: show MISSION SUCCESS now when
## the win rule is met (boss dead and all civilians rescued).
func _finish_boss_defeat_cutscene() -> void:
	if not _boss_defeat_cutscene_playing:
		return
	_boss_defeat_cutscene_playing = false
	_free_boss_cutscene()
	_boss_death_left = 0.0
	if not _paused and not _briefing and not _story_active and overlay == "none" and _win_condition_met():
		_show_mission_success()


func _boss_defeat_cutscene_active() -> bool:
	return _boss_defeat_cutscene_playing

func _update_cinematic(dt: float) -> void:
	if bool(_cine.get("cutsceneActive", false)):
		# The video overlay drives the timing; the in-engine timeline waits.
		return
	_cine["t"] = float(_cine.get("t", 0.0)) + dt
	var t := float(_cine["t"])
	var emerge := float(_cine.get("emergeSeconds", 1.7))
	var taunt := float(_cine.get("tauntSeconds", 1.7))
	var duration := float(_cine.get("durationSeconds", 5.4))
	var bar_delay := float(_cine.get("bossBarDelaySeconds", 3.6))
	if not boss_state.is_empty():
		if t < emerge:
			boss_state["anim"] = "intro_emerge"
		elif t < emerge + taunt:
			boss_state["anim"] = "intro_taunt"
		else:
			boss_state["anim"] = "idle"
	if t >= bar_delay and not boss_state.is_empty() and not bool(boss.get("barVisible", false)):
		boss["barVisible"] = true
	if t >= duration:
		_finish_boss_intro()


## Ends the cinematic: the camera returns to the hero, the boss is vulnerable
## and the fight begins.
func _finish_boss_intro() -> void:
	if not _cine_active:
		return
	_cine_active = false
	_cine["cutsceneActive"] = false
	_cine["active"] = false
	_free_boss_cutscene()
	_cine["endedAt"] = snappedf(wave_clock, 0.01)
	if camera != null:
		camera.clear_focus_override()
	if not boss_state.is_empty():
		boss_state["anim"] = "idle"
		(boss_state["c"] as Combatant).invulnerable = false
		EnemyAI.engage(boss_state)
	boss["phase"] = "fight"
	boss["barVisible"] = true
	boss["fightStartedAt"] = snappedf(wave_clock, 0.01)
	_boss_active = true
	boss_events.append({"type": "intro_finished", "at": snappedf(wave_clock, 0.01), "duration": float(_cine.get("t", 0.0))})
	if hero_node != null and not _paused and overlay == "none" and not _story_active:
		hero_node.active = true


func _skip_cinematic() -> void:
	if bool(_cine.get("cutsceneActive", false)):
		return
	if _cine_active and float(_cine.get("t", 0.0)) >= 0.4:
		boss_events.append({"type": "intro_skipped", "at": snappedf(wave_clock, 0.01)})
		_finish_boss_intro()


## Reinforcements: turns the boss summon_request into real bandits inside the
## arena (inside the arena bounds, never on top of the hero).
func _boss_summon(req: Dictionary) -> void:
	if boss_state.is_empty() or _boss_dead:
		return
	var bcfg: Dictionary = encounter.get("boss", {})
	var ax0 := float(bcfg.get("arenaX0", 13680.0))
	var ax1 := float(bcfg.get("arenaX1", 14720.0))
	var boss_x := (boss_state["c"] as Combatant).position.x
	var hero_x := hero.position.x if hero != null else boss_x
	var offsets := [-170.0, -110.0, 150.0, 210.0, -230.0, 250.0]
	var hp_scale := _party_hp_scale()
	var spawned := 0
	for entry in req.get("summons", []):
		if not (entry is Dictionary):
			continue
		var enemy_id := str(entry.get("enemyId", ""))
		var count := int(entry.get("count", 1))
		if not enemy_defs.has(enemy_id):
			continue
		for _i in count:
			var spawned_total := int(boss.get("addsSpawned", 0))
			if spawned_total >= 6:
				break
			var def: Dictionary = enemy_defs[enemy_id]
			var sx := clampf(boss_x + float(offsets[spawned_total % offsets.size()]), ax0 + 40.0, ax1 - 40.0)
			if absf(sx - hero_x) < 70.0:
				sx = clampf(hero_x + (90.0 if sx >= hero_x else -90.0), ax0 + 40.0, ax1 - 40.0)
			var inst := "boss_add_%d_%s" % [spawned_total + 1, enemy_id]
			var st: Dictionary = EnemyAI.make_state(inst, def, {"x": sx, "patrolFromX": ax0 + 40.0, "patrolToX": ax1 - 40.0}, rules, hp_scale, "boss_adds")
			var c: Combatant = st["c"]
			c.position = Vector2(sx, ground_y)
			c.ground_y = ground_y
			c.facing = -1 if sx > boss_x else 1
			engine.add_combatant(c, c.position, c.facing)
			enemies.append(st)
			_spawn_enemy_view(st, def, c.position)
			boss["addsSpawned"] = spawned_total + 1
			spawned += 1
			enemy_spawn_log.append({"waveId": "boss_adds", "id": inst, "enemyId": enemy_id, "x": snappedf(sx, 0.1), "maxHp": snappedf(c.stats.max_hp(), 0.01), "at": snappedf(wave_clock, 0.01)})
	boss_events.append({"type": "reinforcements", "count": spawned, "abilityId": str(req.get("abilityId", "")), "at": snappedf(wave_clock, 0.01)})
	if hud != null and spawned > 0:
		hud.show_toast("REINFORCEMENTS!", UiKit.COLOR_AMBER, 1.6)


func _on_boss_death() -> void:
	if _boss_dead or boss_state.is_empty():
		return
	_boss_dead = true
	_boss_active = false
	_cine_active = false
	_cine["cutsceneActive"] = false
	_free_boss_cutscene()
	_boss_cutscene_kind = ""
	boss["phase"] = "dead"
	boss["defeatedAt"] = snappedf(wave_clock, 0.01)
	_boss_death_left = _boss_death_seconds()
	_spawns_stopped = true
	if camera != null:
		camera.clear_focus_override()
		camera.add_shake(0.8)
	ability_armed = false
	crouching = false
	stats["bossDefeated"] = true
	# His remaining reinforcements break: removed quietly.
	_clear_other_enemies()
	_set_music(_music_cue("victory", "mission_1_victory"))
	boss_events.append({"type": "boss_defeated", "at": snappedf(wave_clock, 0.01), "duration": _boss_death_left})
	if hud != null:
		hud.show_toast("%s DEFEATED" % str((boss_state["c"] as Combatant).display_name).to_upper(), UiKit.COLOR_GOLD_LIGHT, 2.6)
	# Story cutscene: Rusk's last words play over the hall, then MISSION SUCCESS.
	var dcut := _boss_defeat_cutscene()
	if not dcut.is_empty():
		boss["defeatCutscene"] = str(dcut.get("id", ""))
		_boss_defeat_cutscene_playing = true
		_boss_defeat_cutscene_state = ""
		boss_events.append({"type": "defeat_cutscene_started", "cutsceneId": str(dcut.get("id", "")), "at": snappedf(wave_clock, 0.01)})
		_show_boss_cutscene(dcut, "defeat")


func _update_boss(dt: float) -> void:
	if not _full:
		return
	if _cine_active:
		_update_cinematic(dt)
	if boss_state.is_empty():
		return
	if _boss_dead:
		if _boss_defeat_cutscene_playing:
			# The defeat video drives the timing; MISSION SUCCESS follows it.
			return
		if _boss_death_left > 0.0:
			_boss_death_left = maxf(0.0, _boss_death_left - dt)
		if _boss_death_left <= 0.0 and overlay == "none":
			# Same win rule as online co-op: the boss is dead AND every civilian is rescued.
			if _win_condition_met():
				_show_mission_success()
			elif not _boss_civilians_hint_shown:
				_boss_civilians_hint_shown = true
				if hud != null:
					hud.show_toast("RESCUE THE REMAINING CIVILIANS TO WIN", UiKit.COLOR_GOLD_LIGHT, 2.6)
		return
	# Phase transition (enraged phase at low HP).
	if int(boss_state["phase_changed"]) > int(boss.get("phaseChanges", 0)):
		boss["phaseChanges"] = int(boss_state["phase_changed"])
		boss["phase"] = str(boss_state["phase_id"])
		boss_events.append({"type": "phase_changed", "phase": str(boss_state["phase_id"]), "at": snappedf(wave_clock, 0.01)})
		if hud != null:
			hud.show_toast(_phase_toast(), UiKit.COLOR_RED, 2.2)
	# Reinforcements request from the boss AI.
	if _boss_active and not bool(boss_state["scripted"]):
		var req: Dictionary = boss_state["summon_request"]
		if not req.is_empty():
			boss_state["summon_request"] = {}
			_boss_summon(req)


# --- result overlays (Mission Success / More Missions Coming Soon) ----------

func _build_overlays() -> void:
	var layer := CanvasLayer.new()
	layer.name = "OverlayLayer"
	layer.layer = 7
	add_child(layer)
	_over_root = Control.new()
	_over_root.name = "MissionOverlay"
	_over_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(_over_root)
	_over_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	_over_canvas = Control.new()
	_over_canvas.name = "OverlayCanvas"
	_over_canvas.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_over_canvas.draw.connect(_draw_overlay_canvas.bind(_over_canvas))
	_over_root.add_child(_over_canvas)
	_over_canvas.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var next_btn := UiKit.make_button("NEXT MISSION", "primary", 16, 29, 0)
	var replay_btn := UiKit.make_button("REPLAY MISSION", "secondary", 16, 29, 0)
	var menu_btn := UiKit.make_button("RETURN TO MAIN MENU", "secondary", 16, 29, 0)
	var soon_replay := UiKit.make_button("REPLAY MISSION", "primary", 16, 29, 0)
	var soon_menu := UiKit.make_button("RETURN TO MAIN MENU", "secondary", 16, 29, 0)
	# Phase 9: Mission Failed screen (reached when the player abandons the mission).
	var fail_retry := UiKit.make_button("RETRY MISSION", "primary", 16, 29, 0)
	var fail_menu := UiKit.make_button("RETURN TO MAIN MENU", "secondary", 16, 29, 0)
	_layout_row([next_btn], 222.0, 12.0)
	_layout_row([replay_btn, menu_btn], 256.0, 12.0)
	_layout_row([soon_replay, soon_menu], 248.0, 12.0)
	_layout_row([fail_retry, fail_menu], 212.0, 12.0)
	for b in [next_btn, replay_btn, menu_btn, soon_replay, soon_menu, fail_retry, fail_menu]:
		_over_root.add_child(b)
		_wire_focus(b)
		b.visible = false
	UiKit.link_horizontal_focus([next_btn], true)
	UiKit.link_horizontal_focus([replay_btn, menu_btn], true)
	UiKit.link_horizontal_focus([soon_replay, soon_menu], true)
	UiKit.link_horizontal_focus([fail_retry, fail_menu], true)
	next_btn.pressed.connect(_on_next_mission_pressed)
	replay_btn.pressed.connect(_on_replay_pressed)
	soon_replay.pressed.connect(_on_replay_pressed)
	menu_btn.pressed.connect(_on_overlay_menu_pressed)
	soon_menu.pressed.connect(_on_overlay_menu_pressed)
	fail_retry.pressed.connect(_on_replay_pressed)
	fail_menu.pressed.connect(_on_overlay_menu_pressed)
	_over_buttons = {"next": next_btn, "replay": replay_btn, "menu": menu_btn, "soon_replay": soon_replay, "soon_menu": soon_menu, "fail_retry": fail_retry, "fail_menu": fail_menu}
	_refresh_overlays()


func _layout_row(buttons: Array, y: float, gap: float) -> void:
	var widths: Array = []
	var total := 0.0
	for b in buttons:
		var w: float = ceilf(UiKit.text_size((b as Button).text, 16, true).x) + 28.0
		widths.append(w)
		total += w
	total += gap * float(buttons.size() - 1)
	var x := roundf(320.0 - total * 0.5)
	for i in buttons.size():
		var b: Button = buttons[i]
		b.position = Vector2(x, y)
		b.size = Vector2(widths[i], 29)
		x += float(widths[i]) + gap


func _refresh_overlays() -> void:
	if _over_buttons.is_empty():
		return
	var show_success := overlay == "success"
	var show_soon := overlay == "coming_soon"
	var show_failed := overlay == "failed"
	for key in _over_buttons:
		var b: Button = _over_buttons[key]
		if b == null or not is_instance_valid(b):
			continue
		var vis := false
		match str(key):
			"next", "replay", "menu":
				vis = show_success
			"soon_replay", "soon_menu":
				vis = show_soon
			"fail_retry", "fail_menu":
				vis = show_failed
		b.visible = vis
		if not vis:
			b.release_focus()
	if show_success and _over_buttons.get("next", null) != null:
		(_over_buttons["next"] as Button).grab_focus()
	elif show_soon and _over_buttons.get("soon_replay", null) != null:
		(_over_buttons["soon_replay"] as Button).grab_focus()
	elif show_failed and _over_buttons.get("fail_retry", null) != null:
		(_over_buttons["fail_retry"] as Button).grab_focus()
	if _over_canvas != null:
		_over_canvas.queue_redraw()


func _set_overlay(state: String) -> void:
	overlay = state
	if overlay != "none":
		ability_armed = false
		crouching = false
		if hero_node != null:
			hero_node.active = false
	_refresh_overlays()


## Every spawn and the encounter are finished: show MISSION SUCCESS.
## One win rule for solo and online co-op (server/src/sim/mission.ts):
## every wave cleared (the boss is defeated) and all four civilians rescued.
## In solo the boss death stops spawns and clears the remaining bandits, so
## after the boss falls only the civilians can still be missing.
func _win_condition_met() -> bool:
	if not _boss_dead:
		return false
	if civilian_mgr != null and not civilian_mgr.civilians.is_empty() and not civilian_mgr.all_rescued():
		return false
	return true


func _show_mission_success() -> void:
	if overlay == "success" or overlay == "coming_soon":
		return
	_next_requested = false
	_victory_time = snappedf(wave_clock, 0.01)
	stats["bossDefeated"] = true
	stats["durationSeconds"] = _victory_time
	if civilian_mgr != null:
		stats["civiliansRescued"] = civilian_mgr.rescued_count()
	var rec: Dictionary = progression.record_completion(mission_id)
	stats["completionCount"] = int(rec.get("count", 1))
	progression_events.append({"type": "mission_success", "at": _victory_time, "missionId": mission_id})
	_record_profile_success()
	_set_overlay("success")


## Phase 7: saves the finished run into the solo profile. Called once per
## mission success: potions kept, XP, level, completion, stats and the future
## unlock items picked up during the run.
func _record_profile_success() -> void:
	if not _full or _profile_recorded:
		return
	_profile_recorded = true
	var run := {
		"result": "success",
		"banditsDefeated": int(stats.get("banditsDefeated", 0)),
		"civiliansRescued": int(stats.get("civiliansRescued", 0)),
		"containersOpened": int(stats.get("containersOpened", 0)),
		"pickupsCollected": int(stats.get("pickupsCollected", 0)),
		"deaths": int(stats.get("deaths", 0)),
	}
	var kept := hero.potions if hero != null else Profile.potions()
	# Future unlock items were already saved to the profile when picked up, so the
	# run record must not add them a second time.
	# Replay rewards: pass the hero id and the mission's medals block so the
	# profile saves this hero's best time, medals and rank.
	profile_result = Profile.record_mission(mission_id, run, _victory_time, kept, {}, hero_id, Profile.mission_medals(mission_id))
	_profile_future_run.clear()
	# Replay rewards: enter this week's online best-time list when the server is there.
	_submit_weekly_best()
	loot_events.append({
		"type": "profile_recorded", "xpGained": int(profile_result.get("xpGained", 0)),
		"xp": int(profile_result.get("xp", 0)), "level": int(profile_result.get("level", 1)),
		"levelUp": bool(profile_result.get("levelUp", false)), "potions": int(profile_result.get("potions", 0)),
		"at": snappedf(wave_clock, 0.01),
	})


# ---------------------------------------------------------------------------
# Replay rewards: medals, rank and the online weekly best-time list
# ---------------------------------------------------------------------------

func _build_weekly_request() -> void:
	_weekly_http = HTTPRequest.new()
	_weekly_http.name = "WeeklyBestRequest"
	_weekly_http.timeout = 4.0
	add_child(_weekly_http)
	_weekly_http.request_completed.connect(_on_weekly_request_completed)


## Base URL of the game server for the weekly list. The Fly.io deployment
## serves this game page and the API together, so the page origin works.
## `?ws=` / `?server=` (or --ws= / --server= on desktop) point at another server.
## A desktop or headless run without --ws= / --server= stays offline (no
## request goes out; tests and local runs never post to a stray localhost).
func _weekly_base_url() -> String:
	# One implementation for the weekly list, feedback and error reports.
	return FeedbackClient.server_base_url()


func _queue_overlay_redraw() -> void:
	if _over_canvas != null and is_instance_valid(_over_canvas):
		_over_canvas.queue_redraw()
	if _brief_canvas != null and is_instance_valid(_brief_canvas):
		_brief_canvas.queue_redraw()


## Asks the server for this week's best-time list (Mission 1, all heroes).
func _request_weekly_list() -> void:
	if not _full or _weekly_http == null:
		return
	if _weekly_status == "loading":
		return
	var base := _weekly_base_url()
	if base == "":
		_weekly_status = "offline"
		_queue_overlay_redraw()
		return
	var url := "%s/leaderboard/weekly?missionId=%s&key=%s" % [base, mission_id.uri_encode(), Profile.profile_key().uri_encode()]
	_weekly_pending_kind = "list"
	_weekly_status = "loading"
	var err := _weekly_http.request(url, [], HTTPClient.METHOD_GET)
	if err != OK:
		_weekly_pending_kind = ""
		_weekly_status = "offline"
	_queue_overlay_redraw()


## Sends this successful run to the weekly list (the server keeps each
## player's best time of the week and sends back the updated list).
func _submit_weekly_best() -> void:
	if not _full or _weekly_http == null:
		return
	var base := _weekly_base_url()
	if base == "":
		_weekly_status = "offline"
		return
	var run_name := Net.display_name.strip_edges()
	if run_name == "":
		run_name = hero_name.to_upper()
	var payload := {
		"missionId": mission_id,
		"heroId": hero_id,
		"seconds": snappedf(_victory_time, 0.01),
		"name": run_name,
		"profileKey": Profile.profile_key(),
		"stats": {
			"civiliansRescued": int(stats.get("civiliansRescued", 0)),
			"containersOpened": int(stats.get("containersOpened", 0)),
			"downs": int(stats.get("deaths", 0)),
		},
	}
	_weekly_pending_kind = "submit"
	_weekly_status = "loading"
	var err := _weekly_http.request(base + "/leaderboard/weekly", ["Content-Type: application/json"], HTTPClient.METHOD_POST, JSON.stringify(payload))
	if err != OK:
		_weekly_pending_kind = ""
		_weekly_status = "offline"
	_queue_overlay_redraw()


func _on_weekly_request_completed(result: int, response_code: int, _headers: PackedStringArray, body: PackedByteArray) -> void:
	var kind := _weekly_pending_kind
	_weekly_pending_kind = ""
	if result != HTTPRequest.RESULT_SUCCESS or response_code != 200:
		_weekly_status = "offline"
		_queue_overlay_redraw()
		return
	var parsed: Variant = JSON.parse_string(body.get_string_from_utf8())
	if not (parsed is Dictionary) or not bool((parsed as Dictionary).get("ok", false)):
		_weekly_status = "offline"
		_queue_overlay_redraw()
		return
	var data: Dictionary = parsed
	var weekly: Variant = data.get("weekly", null)
	if weekly is Dictionary:
		_weekly = (weekly as Dictionary).duplicate(true)
	if kind == "submit":
		var entry: Variant = data.get("entry", null)
		_weekly_entry = (entry as Dictionary).duplicate(true) if entry is Dictionary else {}
		_weekly_improved = bool(data.get("improved", false))
	_weekly_status = "ok"
	_queue_overlay_redraw()


## Briefing: the saved record of this hero on this mission.
func _briefing_record_line() -> String:
	var record := Profile.hero_record(mission_id, hero_id)
	if record.is_empty() or int(record.get("clears", 0)) <= 0:
		return "NO CLEAR WITH %s YET  -  SET A TIME AND A RANK" % hero_name.to_upper()
	return "YOUR BEST WITH %s: RANK %s (%s)  -  BEST TIME %s" % [
		hero_name.to_upper(), str(record.get("rank", "D")), str(record.get("rankTitle", "")),
		_format_time(float(record.get("bestSeconds", 0.0))) if float(record.get("bestSeconds", 0.0)) > 0.0 else "-",
	]


## Briefing: the medal targets of this mission (gold / silver / bronze).
func _briefing_medals_line() -> String:
	var rules: Variant = mission.get("medals", null)
	if not MedalRules.has_rules(rules):
		return ""
	var cats: Dictionary = (rules as Dictionary).get("categories", {})
	var parts: Array = []
	for key in MedalRules.CATEGORIES:
		var cat: Dictionary = cats.get(key, {}) if cats.get(key, {}) is Dictionary else {}
		if cat.is_empty():
			continue
		if key == "time":
			parts.append("TIME %s/%s/%s" % [_format_time(float(cat.get("gold", 0.0))), _format_time(float(cat.get("silver", 0.0))), _format_time(float(cat.get("bronze", 0.0)))])
		else:
			parts.append("%s %d/%d/%d" % [str(cat.get("label", key.to_upper())), int(cat.get("gold", 0)), int(cat.get("silver", 0)), int(cat.get("bronze", 0))])
	return "MEDALS G/S/B: " + " - ".join(parts)


## Success overlay hint line: this week's best-time list when the server answered.
func _success_hint_line() -> String:
	var default_line := "NEXT MISSION  -  OR REPLAY / RETURN TO THE MAIN MENU"
	if _weekly_status == "loading":
		return "WEEKLY BEST: SENDING THIS RUN..."
	if _weekly_status != "ok" or _weekly.is_empty():
		return default_line
	var entries: Array = _weekly.get("entries", []) if _weekly.get("entries", []) is Array else []
	if entries.is_empty():
		return default_line
	var top: Dictionary = entries[0] if entries[0] is Dictionary else {}
	if top.is_empty():
		return default_line
	var top_line := "%s (%s) %s" % [str(top.get("name", "HERO")).to_upper(), str(top.get("heroId", "")).to_upper(), _format_time(float(top.get("seconds", 0.0)))]
	var you: Variant = _weekly.get("you", null)
	if you is Dictionary:
		return "WEEKLY BEST: YOU #%d OF %d  -  TOP %s" % [int((you as Dictionary).get("place", 0)), int(_weekly.get("total", entries.size())), top_line]
	return "WEEKLY BEST THIS WEEK: %s" % top_line


func _on_next_mission_pressed() -> void:
	if overlay != "success" or _next_requested:
		return
	_next_requested = true
	var next_id := progression.next_after(mission_id)
	progression_events.append({"type": "next_pressed", "at": snappedf(wave_clock, 0.01), "nextMissionId": next_id})
	if next_id == "":
		# Last configured mission: MORE MISSIONS COMING SOON.
		_coming_soon_count += 1
		progression_events.append({"type": "coming_soon", "at": snappedf(wave_clock, 0.01)})
		overlay = "coming_soon"
		_refresh_overlays()
		return
	# A next mission exists in missions.json: load it through the normal flow.
	navigate.emit("mission", {"heroId": hero_id, "heroName": hero_name, "missionId": next_id, "players": players})


func _on_replay_pressed() -> void:
	if overlay == "none":
		return
	_set_overlay("none")
	_reset_mission()


func _on_overlay_menu_pressed() -> void:
	navigate.emit("main_menu", {})


## Phase 9: the pause menu ABANDON MISSION button opens the MISSION FAILED
## screen (Retry Mission / Return to Main Menu). Gameplay rules are unchanged:
## in solo the hero still auto-revives when downed, so abandoning is the only
## way to end a run in defeat.
func _on_abandon_pressed() -> void:
	# Reached from the pause menu (so _paused is true here).
	if _briefing or overlay != "none" or _story_active:
		return
	_abandon_run()


func _abandon_run() -> void:
	if _briefing or overlay != "none" or _story_active:
		return
	if hud != null:
		hud.show_pause(false)
	_paused = false
	ability_armed = false
	crouching = false
	_result_time = snappedf(wave_clock, 0.01)
	_abandoned = true
	progression_events.append({"type": "mission_abandoned", "at": _result_time})
	_set_overlay("failed")
	Audio.play_defeat()


func _format_time(seconds: float) -> String:
	var total := int(maxf(0.0, seconds))
	return "%02d:%02d" % [total / 60, total % 60]


func _draw_overlay_canvas(ci: CanvasItem) -> void:
	if _story_active:
		_draw_story_card(ci)
	elif overlay == "success":
		_draw_success(ci)
	elif overlay == "coming_soon":
		_draw_coming_soon(ci)
	elif overlay == "failed":
		_draw_failed(ci)


func _draw_story_card(ci: CanvasItem) -> void:
	ci.draw_rect(Rect2(0, 0, 640, 360), Color(0.02, 0.03, 0.06, 0.80))
	var panel := Rect2(60, 30, 520, 300)
	UiKit.draw_panel(ci, panel, Color(0.055, 0.09, 0.16, 0.98), UiKit.COLOR_PANEL_BORDER, true, true)
	ci.draw_rect(Rect2(panel.position.x, panel.position.y, panel.size.x, 3), UiKit.COLOR_GOLD_DEEP)
	UiKit.draw_text_centered(ci, "%s  -  %s" % [mission_chapter.to_upper(), mission_name.to_upper()], 320, 44, 8, UiKit.COLOR_GOLD, true, true)
	UiKit.draw_text_centered(ci, _story_headline(), 320, 56, 24, UiKit.COLOR_GOLD_LIGHT, true, true, 3, Color("2a1608"), Vector2(2, 2))
	UiKit.draw_divider(ci, 86, 554, 92)
	var lore := str(mission.get("description", mission.get("briefing", "")))
	var lines := _wrap_text(lore, UiKit.font_regular(), 8, 460.0)
	var y := 102.0
	for i in mini(lines.size(), 6):
		UiKit.draw_text(ci, str(lines[i]), Vector2(92, y), 8, UiKit.COLOR_TEXT, false, false)
		y += 11.0
	y += 10.0
	UiKit.draw_text(ci, "THE ROAD AHEAD:", Vector2(92, y), 8, UiKit.COLOR_GOLD, true, false)
	y += 12.0
	for line in _story_road_ahead():
		UiKit.draw_text(ci, str(line), Vector2(92, y), 8, UiKit.COLOR_MUTED, false, false)
		y += 11.0
	UiKit.draw_text_centered(ci, _story_footer(), 320, 274, 8, UiKit.COLOR_GOLD_LIGHT, false, true)
	if Touch.controls_active:
		UiKit.draw_text_centered(ci, "STICK: MOVE AND CROUCH   JUMP  DASH  USE  POTION  BLOCK  ABILITY  ATTACK", 320, 286, 8, UiKit.COLOR_MUTED, false, true)
		UiKit.draw_text_centered(ci, "THE RIGHT BUTTONS RUN AND FIGHT - YOUR HERO AIMS AT THE NEAREST ENEMY IN FRONT", 320, 297, 8, UiKit.COLOR_MUTED, false, true)
	else:
		UiKit.draw_text_centered(ci, "A/D MOVE  SPACE JUMP  S CROUCH  LEFT CLICK ATTACK  RIGHT CLICK BLOCK", 320, 286, 8, UiKit.COLOR_MUTED, false, true)
		UiKit.draw_text_centered(ci, "R ABILITY  SHIFT DASH  Q POTION  %s INTERACT" % Settings.binding_label("interact"), 320, 297, 8, UiKit.COLOR_MUTED, false, true)
	UiKit.draw_text_centered(ci, ("TAP TO BEGIN  (AUTO IN %.0f)" if Touch.controls_active else "ANY KEY OR CLICK: BEGIN  (AUTO IN %.0f)") % ceilf(maxf(_story_left, 0.0)), 320, 310, 8, UiKit.COLOR_GOLD, true, true)


func _draw_success(ci: CanvasItem) -> void:
	ci.draw_rect(Rect2(0, 0, 640, 360), Color(0.02, 0.03, 0.06, 0.84))
	var panel := Rect2(56, 34, 528, 286)
	UiKit.draw_panel(ci, panel, Color(0.055, 0.09, 0.16, 0.98), UiKit.COLOR_PANEL_BORDER, true, true)
	ci.draw_rect(Rect2(panel.position.x, panel.position.y, panel.size.x, 3), UiKit.COLOR_GOLD_DEEP)
	UiKit.draw_text_centered(ci, "MISSION SUCCESS", 320, 46, 24, UiKit.COLOR_GOLD_LIGHT, true, true, 3, Color("2a1608"), Vector2(2, 2))
	UiKit.draw_text_centered(ci, "%s  -  %s" % [mission_chapter.to_upper(), mission_name.to_upper()], 320, 78, 8, UiKit.COLOR_GOLD, true, true)
	UiKit.draw_divider(ci, 112, 528, 89)
	var col_x := 112.0
	var val_x := 236.0
	var y := 96.0
	UiKit.draw_text(ci, "BOSS DEFEATED", Vector2(col_x, y), 8, UiKit.COLOR_MUTED, false, false)
	UiKit.draw_text(ci, _boss_defeated_label(), Vector2(val_x, y), 8, UiKit.COLOR_CREAM, true, false)
	y += 12.0
	# Replay rewards: the hero's best time on this mission, with NEW BEST on an improvement.
	UiKit.draw_text(ci, "COMPLETION STATUS", Vector2(col_x, y), 8, UiKit.COLOR_MUTED, false, false)
	var clear_txt := "COMPLETE  -  CLEAR #%d" % int(stats.get("completionCount", 1))
	var best_now := float(profile_result.get("bestSeconds", 0.0))
	if best_now > 0.0:
		clear_txt += "  -  BEST %s" % _format_time(best_now)
		if bool(profile_result.get("newBestTime", false)):
			clear_txt += "  -  NEW BEST!"
	UiKit.draw_text(ci, clear_txt, Vector2(val_x, y), 8, UiKit.COLOR_GREEN, true, false)
	y += 12.0
	UiKit.draw_text(ci, "MISSION TIME", Vector2(col_x, y), 8, UiKit.COLOR_MUTED, false, false)
	UiKit.draw_text(ci, _format_time(_victory_time), Vector2(val_x, y), 8, UiKit.COLOR_CREAM, true, false)
	UiKit.draw_text(ci, "SECTION %02d/%d  -  %s" % [int(stats.get("sectionsEntered", 0)), section_states.size(), section_name(current_section_id).to_upper()], Vector2(val_x + 70.0, y), 8, UiKit.COLOR_CREAM, false, false)
	y += 13.0
	UiKit.draw_text(ci, "%s DEFEATED %d" % [_enemy_plural(), int(stats.get("banditsDefeated", 0))], Vector2(col_x, y), 8, UiKit.COLOR_TEXT, false, false)
	UiKit.draw_text(ci, "CIVILIANS RESCUED %d/%d" % [int(stats.get("civiliansRescued", 0)), civilian_mgr.civilians.size() if civilian_mgr != null else 0], Vector2(col_x + 150.0, y), 8, UiKit.COLOR_TEXT, false, false)
	y += 12.0
	UiKit.draw_text(ci, "CONTAINERS OPENED %d/%d" % [int(stats.get("containersOpened", 0)), container_states.size()], Vector2(col_x, y), 8, UiKit.COLOR_TEXT, false, false)
	UiKit.draw_text(ci, "LOOT COLLECTED %d" % int(stats.get("pickupsCollected", 0)), Vector2(col_x + 150.0, y), 8, UiKit.COLOR_TEXT, false, false)
	UiKit.draw_divider(ci, 112, 528, 154)
	# Clue for the next chapter of the story (kept to two lines: the medal block follows).
	var clue_title := str(boss.get("clueTitle", "A CLUE IN THE ASHES"))
	var clue_line := str(boss.get("clueLine", ""))
	if clue_line == "":
		clue_line = str((mission.get("completion", {}) as Dictionary).get("summary", ""))
	UiKit.draw_text(ci, clue_title, Vector2(col_x, 159), 8, UiKit.COLOR_GOLD, true, false)
	var clue_lines := _wrap_text(clue_line, UiKit.font_regular(), 8, 416.0)
	for i in mini(clue_lines.size(), 2):
		UiKit.draw_text(ci, str(clue_lines[i]), Vector2(col_x, 169.0 + float(i) * 10.0), 8, UiKit.COLOR_TEXT, false, false)
	# Replay rewards: the four medals and the rank of this hero from this run.
	_draw_success_medals(ci, Vector2(col_x, 193.0))
	# Phase 7: saved progression from this run (profile XP, level and potions).
	var xp_gained := int(profile_result.get("xpGained", 0))
	var level_now := int(profile_result.get("level", Profile.level()))
	var potions_now := int(profile_result.get("potions", Profile.potions()))
	var prog_line := "LEVEL %d  -  +%d XP  -  POTIONS %d/%d SAVED" % [level_now, xp_gained, potions_now, rules.max_potions]
	if bool(profile_result.get("levelUp", false)):
		prog_line = "LEVEL UP!  " + prog_line
	# Sits below the button row (ends at y 285) and above the hint line (y 300).
	UiKit.draw_text_centered(ci, prog_line, 320, 289, 8, UiKit.COLOR_GOLD_LIGHT, true, true)
	UiKit.draw_text_centered(ci, _success_hint_line(), 320, 300, 8, UiKit.COLOR_GOLD, false, true)


## Replay rewards: the four medal categories (label above, tier below) and
## the hero rank of this run, drawn from the saved run record.
func _draw_success_medals(ci: CanvasItem, origin: Vector2) -> void:
	var medals: Variant = profile_result.get("medals", null)
	if not (medals is Dictionary):
		return
	var medal_dict: Dictionary = medals
	var rules: Variant = mission.get("medals", null)
	var cats: Dictionary = (rules as Dictionary).get("categories", {}) if MedalRules.has_rules(rules) else {}
	var offsets := [0.0, 66.0, 136.0, 202.0]
	for i in MedalRules.CATEGORIES.size():
		var key: String = MedalRules.CATEGORIES[i]
		var cat: Dictionary = cats.get(key, {}) if cats.get(key, {}) is Dictionary else {}
		var tier := str(medal_dict.get(key, "none"))
		var tier_txt := MedalRules.tier_label(tier)
		var cx: float = origin.x + float(offsets[i])
		UiKit.draw_text(ci, str(cat.get("label", key.to_upper())), Vector2(cx, origin.y), 8, UiKit.COLOR_MUTED, false, false)
		UiKit.draw_pixel_diamond(ci, Vector2(cx + 3.0, origin.y + 15.0), MedalRules.tier_color(tier), 3)
		UiKit.draw_text(ci, tier_txt if tier_txt != "" else "-", Vector2(cx + 9.0, origin.y + 11.0), 8, UiKit.COLOR_CREAM if tier_txt != "" else UiKit.COLOR_MUTED, tier_txt != "", false)
	UiKit.draw_text_right(ci, "RANK", 528.0, origin.y, 8, UiKit.COLOR_MUTED, false, false)
	var rank_id := str(profile_result.get("rank", ""))
	if rank_id != "":
		UiKit.draw_text_right(ci, "%s - %s" % [rank_id, str(profile_result.get("rankTitle", ""))], 528.0, origin.y + 11.0, 8, UiKit.COLOR_GOLD_LIGHT, true, false)


## Phase 9: Mission Failed screen. Shows why the run ended and the summary of
## the abandoned run. RETRY MISSION restarts from the briefing-less reset,
## RETURN TO MAIN MENU goes back to the title.
func _draw_failed(ci: CanvasItem) -> void:
	ci.draw_rect(Rect2(0, 0, 640, 360), Color(0.03, 0.02, 0.04, 0.86))
	var panel := Rect2(56, 42, 528, 250)
	UiKit.draw_panel(ci, panel, Color(0.075, 0.05, 0.075, 0.98), Color("6e2b39"), true, true)
	ci.draw_rect(Rect2(panel.position.x, panel.position.y, panel.size.x, 3), Color("b03440"))
	UiKit.draw_text_centered(ci, "MISSION FAILED", 320, 54, 24, Color("ff8a7e"), true, true, 3, Color("2a0d0d"), Vector2(2, 2))
	UiKit.draw_text_centered(ci, "THE MISSION WAS ABANDONED", 320, 88, 8, UiKit.COLOR_GOLD_LIGHT, true, true)
	UiKit.draw_text_centered(ci, "%s  -  %s" % [mission_chapter.to_upper(), mission_name.to_upper()], 320, 102, 8, UiKit.COLOR_MUTED, false, true)
	UiKit.draw_divider(ci, 136, 504, 116)
	var col_x := 140.0
	var val_x := 320.0
	var rows := [
		["TIME IN THE MISSION", _format_time(_result_time)],
		["SECTION REACHED", "%02d/%d  -  %s" % [int(stats.get("sectionsEntered", 0)), section_states.size(), section_name(current_section_id).to_upper()] if _full else section_name(current_section_id).to_upper()],
		["%s DEFEATED" % _enemy_plural(), str(int(stats.get("banditsDefeated", 0)))],
		["CIVILIANS RESCUED", "%d/%d" % [int(stats.get("civiliansRescued", 0)), civilian_mgr.civilians.size() if civilian_mgr != null else 0]],
	]
	for i in rows.size():
		var row: Array = rows[i]
		var ry := 124.0 + float(i) * 13.0
		UiKit.draw_text(ci, str(row[0]), Vector2(col_x, ry), 8, UiKit.COLOR_MUTED, false, false)
		UiKit.draw_text(ci, str(row[1]), Vector2(val_x, ry), 8, UiKit.COLOR_CREAM, true, false)
	UiKit.draw_text_centered(ci, "THIS RUN WAS NOT SAVED TO YOUR PROFILE.", 320, 186, 8, UiKit.COLOR_TEXT, false, true)
	UiKit.draw_text_centered(ci, "RETRY THE MISSION OR RETURN TO THE MAIN MENU.", 320, 198, 8, UiKit.COLOR_MUTED, false, true)
	UiKit.draw_text_centered(ci, "UP/DOWN: NAVIGATE   ENTER: SELECT", 320, 260, 8, UiKit.COLOR_MUTED, false, true)


func _draw_coming_soon(ci: CanvasItem) -> void:
	ci.draw_rect(Rect2(0, 0, 640, 360), Color(0.02, 0.03, 0.06, 0.88))
	var panel := Rect2(56, 56, 528, 256)
	UiKit.draw_panel(ci, panel, Color(0.055, 0.09, 0.16, 0.98), UiKit.COLOR_PANEL_BORDER, true, true)
	ci.draw_rect(Rect2(panel.position.x, panel.position.y, panel.size.x, 3), UiKit.COLOR_GOLD_DEEP)
	UiKit.draw_text_centered(ci, MissionProgression.COMING_SOON_TITLE, 320, 82, 24, UiKit.COLOR_GOLD_LIGHT, true, true, 3, Color("2a1608"), Vector2(2, 2))
	UiKit.draw_text_centered(ci, MissionProgression.COMING_SOON_LINE, 320, 120, 8, UiKit.COLOR_CREAM, false, true)
	UiKit.draw_divider(ci, 128, 512, 138)
	UiKit.draw_text_centered(ci, "%s  -  %s: COMPLETE" % [mission_chapter.to_upper(), mission_name.to_upper()], 320, 150, 8, UiKit.COLOR_GOLD, true, true)
	UiKit.draw_text_centered(ci, "REPLAY THE MISSION OR RETURN TO THE MAIN MENU.", 320, 166, 8, UiKit.COLOR_TEXT, false, true)
	UiKit.draw_text_centered(ci, "THE STORY OF PRINCESS ELARA CONTINUES IN A FUTURE UPDATE.", 320, 186, 8, UiKit.COLOR_MUTED, false, true)
	UiKit.draw_text_centered(ci, "COMPLETE %s AGAIN TO IMPROVE YOUR TIME AND SAVE EVERYONE." % mission_chapter.to_upper(), 320, 200, 8, UiKit.COLOR_MUTED, false, true)
	UiKit.draw_text_centered(ci, "UP/DOWN: NAVIGATE   ENTER: SELECT", 320, 292, 8, UiKit.COLOR_MUTED, false, true)


# ---------------------------------------------------------------------------
# Briefing overlay
# ---------------------------------------------------------------------------

func _build_briefing() -> void:
	var layer := CanvasLayer.new()
	layer.name = "BriefingLayer"
	layer.layer = 6
	add_child(layer)
	_brief_root = Control.new()
	_brief_root.name = "Briefing"
	_brief_root.mouse_filter = Control.MOUSE_FILTER_STOP
	layer.add_child(_brief_root)
	_brief_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_brief_canvas = Control.new()
	_brief_canvas.name = "BriefingCanvas"
	_brief_canvas.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_brief_canvas.draw.connect(_draw_briefing.bind(_brief_canvas))
	_brief_root.add_child(_brief_canvas)
	_brief_canvas.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var begin_button := UiKit.make_button("BEGIN MISSION", "primary", 16, 29, 0)
	var change_button := UiKit.make_button("CHANGE HERO", "secondary", 16, 29, 0)
	var menu_button := UiKit.make_button("MAIN MENU", "secondary", 16, 29, 0)
	var buttons := [begin_button, change_button, menu_button]
	var widths: Array = []
	var total := 0.0
	for button in buttons:
		var w: float = ceilf(UiKit.text_size(button.text, 16, true).x) + 28.0
		widths.append(w)
		total += w
	total += 12.0 * float(buttons.size() - 1)
	var x := roundf(320.0 - total * 0.5)
	for i in buttons.size():
		var button: Button = buttons[i]
		var w: float = widths[i]
		button.position = Vector2(x, 298)
		button.size = Vector2(w, 29)
		_brief_root.add_child(button)
		_wire_focus(button)
		x += w + 12.0
	_brief_buttons = {"begin": begin_button, "change": change_button, "menu": menu_button}
	begin_button.pressed.connect(_begin_mission)
	change_button.pressed.connect(_change_hero)
	menu_button.pressed.connect(func() -> void: navigate.emit("main_menu", {}))
	UiKit.link_horizontal_focus(buttons, true)
	begin_button.grab_focus()

	_paused = true
	_briefing = true
	if hero_node != null:
		hero_node.active = false


func _wire_focus(button: BaseButton) -> void:
	button.mouse_entered.connect(func() -> void:
		if is_instance_valid(button) and button.is_visible_in_tree() and button.focus_mode != Control.FOCUS_NONE:
			button.grab_focus()
	)


func _begin_mission() -> void:
	if not _briefing:
		return
	# Pre-mission story cutscene (missions.json -> cutscene.video). The cutscene
	# screen plays the video and returns to this screen with cutsceneDone = true;
	# the mission then starts directly (no second briefing, no story card).
	var cut: Dictionary = progression.cutscene_of(mission_id)
	if not cut.is_empty() and not bool(_payload.get("cutsceneDone", false)):
		var next_payload: Dictionary = _payload.duplicate(true)
		next_payload["cutsceneDone"] = true
		navigate.emit("cutscene", {
			"missionId": mission_id,
			"cutscene": cut,
			"next": "mission",
			"nextPayload": next_payload,
			"context": "solo",
		})
		return
	_start_mission_now(not bool(_payload.get("cutsceneDone", false)))


## Starts the run from the briefing screen. show_story shows the section 1
## story card; it is off when the pre-mission cutscene just told the story.
func _start_mission_now(show_story: bool) -> void:
	_briefing = false
	_paused = false
	if _brief_root != null:
		_brief_root.visible = false
		for key in _brief_buttons:
			var button: Button = _brief_buttons[key]
			if button != null:
				button.release_focus()
	if hero_node != null:
		hero_node.active = true
	Audio.play_ambience(_ambience())
	if _full:
		if show_story:
			# Section 1: mission introduction (story card, any key skips).
			_start_story()
		_set_music(str((mission.get("music", {}) as Dictionary).get("exploration", "mission_1_explore")))
	else:
		if hud != null:
			hud.show_toast("%s - %s" % [mission_chapter.to_upper(), mission_name.to_upper()], UiKit.COLOR_GOLD_LIGHT, 2.4)


func _change_hero() -> void:
	navigate.emit("character_select", {"mode": "solo", "missionId": str(_payload.get("missionId", ""))})


func _wrap_text(text: String, font: Font, font_size: int, max_width: float) -> Array:
	var lines: Array = []
	var words := text.split(" ", false)
	var current := ""
	for word in words:
		var candidate := word if current.is_empty() else current + " " + word
		if font.get_string_size(candidate, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x <= max_width or current.is_empty():
			current = candidate
		else:
			lines.append(current)
			current = word
	if not current.is_empty():
		lines.append(current)
	return lines


func _draw_briefing(ci: CanvasItem) -> void:
	ci.draw_rect(Rect2(0, 0, 640, 360), Color(0.027, 0.051, 0.094, 0.82))
	var panel := Rect2(52, 16, 536, 322)
	UiKit.draw_panel(ci, panel, Color(0.055, 0.09, 0.16, 0.98), UiKit.COLOR_PANEL_BORDER, true, true)
	ci.draw_rect(Rect2(panel.position.x, panel.position.y, panel.size.x, 3), UiKit.COLOR_GOLD_DEEP)

	UiKit.draw_text_centered(ci, mission_chapter.to_upper(), 320, 24, 8, UiKit.COLOR_GOLD, true, true)
	UiKit.draw_text_centered(ci, mission_name.to_upper(), 320, 35, 24, UiKit.COLOR_GOLD_LIGHT, true, true, 3, Color("2a1608"), Vector2(2, 2))
	var role := str(hero_def.get("role", "")).to_upper()
	UiKit.draw_text_centered(ci, "SOLO  -  1 PLAYER  -  HERO: %s (%s)" % [hero_name.to_upper(), role], 320, 66, 8, UiKit.COLOR_CREAM, false, true)
	UiKit.draw_divider(ci, 72, 568, 80)

	# Briefing text.
	var brief := _wrap_text(str(mission.get("briefing", "")), UiKit.font_regular(), 8, 488.0)
	for i in mini(brief.size(), 2):
		UiKit.draw_text(ci, str(brief[i]), Vector2(76, 86 + i * 10), 8, UiKit.COLOR_TEXT, false, false)
	UiKit.draw_divider(ci, 72, 568, 110)

	# Mission roadmap (sections from missions.json), playable section marked.
	UiKit.draw_text(ci, "MISSION ROADMAP", Vector2(76, 115), 8, UiKit.COLOR_GOLD, true, false)
	var sections: Array = mission.get("sections", [])
	var rows := int(ceil(float(sections.size()) / 2.0))
	for i in sections.size():
		var section: Dictionary = sections[i]
		var col := i / rows
		var row := i % rows
		var sx := 78.0 + float(col) * 248.0
		var sy := 128.0 + float(row) * 12.0
		var playable := str(section.get("id", "")) == PLAYABLE_SECTION_ID or _full
		var sname := "%02d  %s" % [i + 1, str(section.get("name", "")).to_upper()]
		UiKit.draw_text(ci, sname, Vector2(sx, sy), 8, UiKit.COLOR_GOLD_LIGHT if playable else UiKit.COLOR_MUTED, playable, false)
		if playable:
			UiKit.draw_pixel_diamond(ci, Vector2(sx - 8, sy + 4), UiKit.COLOR_GOLD, 2)

	# Layout note: full Mission 1 (12 sections) or the Phase 4 slice.
	var note := Rect2(72, 198, 496, 60)
	UiKit.draw_panel(ci, note, Color(0.035, 0.06, 0.11, 0.9), Color("2b4264"), false, false, true)
	if _full:
		var card_lines: Array = _briefing_lines()
		if card_lines.size() > 0:
			UiKit.draw_text(ci, str(card_lines[0]), Vector2(82, 205), 8, UiKit.COLOR_GOLD_LIGHT, true, false)
		if card_lines.size() > 1:
			UiKit.draw_text(ci, str(card_lines[1]), Vector2(82, 218), 8, UiKit.COLOR_TEXT, false, false)
		if card_lines.size() > 2:
			UiKit.draw_text(ci, str(card_lines[2]), Vector2(82, 229), 8, UiKit.COLOR_TEXT, false, false)
	else:
		UiKit.draw_text(ci, "PHASE 4 SLICE: BANDITS AND CAPTIVES IN THE FOREST TRAIL.", Vector2(82, 205), 8, UiKit.COLOR_GOLD_LIGHT, true, false)
		UiKit.draw_text(ci, "PRACTICE TARGETS FIRST, THEN FOUR BANDIT WAVES. CUT THE ROPES OF", Vector2(82, 218), 8, UiKit.COLOR_TEXT, false, false)
		UiKit.draw_text(ci, "CAPTURED VILLAGERS AND PRESS %s TO CLAIM THEIR REWARD." % Settings.binding_label("interact"), Vector2(82, 229), 8, UiKit.COLOR_TEXT, false, false)
	if Touch.controls_active:
		UiKit.draw_text(ci, "STICK: MOVE AND CROUCH   BUTTONS: ATTACK JUMP ABILITY BLOCK DASH POTION USE   AIM IS AUTOMATIC", Vector2(82, 243), 8, UiKit.COLOR_MUTED, false, false)
	else:
		UiKit.draw_text(ci, "A/D MOVE  SPACE JUMP  S CROUCH  LMB ATTACK  RMB BLOCK  R ABILITY  Q POTION  %s INTERACT" % Settings.binding_label("interact"), Vector2(82, 243), 8, UiKit.COLOR_MUTED, false, false)
	UiKit.draw_text_centered(ci, _briefing_enter_line() if _full else "CHOOSE BEGIN MISSION TO ENTER THE FOREST TRAIL.", 320, 266, 8, UiKit.COLOR_GOLD, false, true)
	if _full:
		# Replay rewards: this hero's saved record and the medal targets.
		UiKit.draw_text_centered(ci, _briefing_record_line(), 320, 277, 8, UiKit.COLOR_GOLD_LIGHT, false, true)
		var medals_line := _briefing_medals_line()
		if medals_line != "":
			UiKit.draw_text_centered(ci, medals_line, 320, 287, 8, UiKit.COLOR_MUTED, false, true)


# ---------------------------------------------------------------------------
# Frame loop
# ---------------------------------------------------------------------------

func _process(delta: float) -> void:
	_time += delta
	if not _briefing:
		cursor_world = _touch_aim_world() if Touch.controls_active else get_global_mouse_position()


func _physics_process(delta: float) -> void:
	if _paused or _briefing or engine == null or hero == null:
		return
	var dt := minf(delta, 0.05)
	engine.update(dt)
	_update_dummies(dt)
	_update_hero_respawn(dt)
	_update_waves(dt)
	_update_enemies(dt)
	_update_boss(dt)
	_update_hazards(dt)
	_update_containers(dt)
	_update_pickups(dt)
	if _story_active:
		_story_left = maxf(0.0, _story_left - dt)
		if _over_canvas != null:
			_over_canvas.queue_redraw()
		if _story_left <= 0.0:
			_dismiss_story()
	elif hero != null and hero.is_targetable() and hero.on_ground and not _cine_active:
		_update_sections()
		if _full and _hero_in_hazard().is_empty():
			_last_safe_pos = hero.position
	if civilian_mgr != null:
		civilian_mgr.update(dt)
	_sync_civilian_views()
	if hero_sprite != null:
		hero_sprite.position = hero.position
	if hero_anim != null:
		hero_anim.update(dt)


func _update_dummies(delta: float) -> void:
	for view in dummy_views:
		var c: Combatant = view["c"]
		if not c.alive:
			view["respawn_in"] = float(view["respawn_in"]) - delta
			if float(view["respawn_in"]) <= 0.0:
				c.reset_for_respawn()
				c.position = Vector2(float(view["x"]), float(view["y"]))
				c.ground_y = c.position.y
				c.facing = -1
				view["respawn_in"] = float(view["def"].get("respawnSeconds", 4.0))
				view["winding"] = false
				view["windup"] = 0.0
			continue
		if str(view["role"]) != "sparring":
			continue
		var swing: Dictionary = c.ability_in_slot("primary")
		if swing.is_empty():
			continue
		if bool(view["winding"]):
			if not c.can_act():
				continue
			view["windup"] = float(view["windup"]) - delta
			if float(view["windup"]) <= 0.0001:
				view["winding"] = false
				var dir := Vector2(1.0 if hero.position.x >= c.position.x else -1.0, 0.0)
				engine.try_cast(c, "primary", {"dir": dir})
		elif hero.is_targetable() and c.can_act() and c.cooldown_of(str(swing.get("id", ""))) <= 0.0:
			if c.center().distance_to(hero.center()) <= float(swing.get("triggerRange", 96.0)):
				var windup := maxf(0.05, float(swing.get("windupSeconds", 0.55)))
				view["winding"] = true
				view["windup"] = windup
				view["windup_total"] = windup
				view["face"] = 1 if hero.position.x >= c.position.x else -1


func _update_hero_respawn(delta: float) -> void:
	if not hero.downed:
		return
	downed_timer = maxf(0.0, downed_timer - delta)
	if downed_timer <= 0.0:
		_respawn_hero()


func _respawn_hero() -> void:
	# Full mission: return to the last safe ground inside the current section
	# (inside the boss arena during the boss fight); slice: mission start.
	var where := spawn_point
	if _full and _last_safe_pos.x > 0.0:
		where = Vector2(clampf(_last_safe_pos.x, 40.0, mission_width - 40.0), ground_y)
		if arena_locked:
			var bcfg: Dictionary = encounter.get("boss", {})
			where.x = clampf(where.x, float(bcfg.get("arenaX0", 13680.0)) + 48.0, float(bcfg.get("arenaX1", 14720.0)) - 48.0)
	hero.position = where
	hero.ground_y = where.y
	hero.knockback_velocity = Vector2.ZERO
	hero.jump_velocity = 0.0
	hero.on_ground = true
	hero.drop_ignore_y = -1.0e9
	hero.revive(rules.revive_hp_percent, "mission")
	# Phase 7: the full mission keeps the saved inventory across respawns (no free
	# refill); the slice keeps its original refill so legacy tests stay unchanged.
	if not _full:
		hero.potions = clampi(potions_start, 0, rules.max_potions)
	hero.cooldowns.clear()
	ability_armed = false
	if hero_node != null:
		hero_node.snap_to(hero.position)
	if hero_sprite != null:
		hero_sprite.position = hero.position
	if hud != null:
		hud.show_toast("REVIVED - BACK IN THE FIGHT" if _full else "REVIVED ON THE FOREST ROAD", UiKit.COLOR_GREEN, 1.8)


# ---------------------------------------------------------------------------
# Player controls (called by arena_hero.gd)
# ---------------------------------------------------------------------------

func is_paused() -> bool:
	return _paused


## True while the player may not act (pause, briefing, story card, boss
## cinematic or a result overlay).
func _player_locked() -> bool:
	return _paused or _briefing or _story_active or _cine_active or _boss_defeat_cutscene_playing or overlay != "none"


func control_move(delta: float, axis: float, jump: bool, crouch: bool) -> void:
	crouching = crouch
	if _player_locked() or hero == null or not hero.is_targetable():
		return
	if crouch:
		axis = 0.0
	engine.apply_movement(hero, delta, axis, jump, false, crouch)
	hero_node.position = hero.position
	if hero_sprite != null:
		hero_sprite.position = hero.position


## World point the archer aims at: the mouse cursor, the touch aim point on a
## phone or tablet, or a scripted test point.
func aim_world_point() -> Vector2:
	return cursor_world


## Phone / tablet aim (see Touch.aim_for): the nearest enemy in front for
## normal attacks; with an ability armed the spot that makes the ability hit a
## real target (the hero or an ally for heal, the enemy group for volley and
## ice blast).
func _touch_aim_world() -> Vector2:
	if hero == null or engine == null:
		return cursor_world
	var origin: Vector2 = hero.center()
	var points: Array = []
	for entry in engine.combatants:
		var c: Combatant = entry
		if c == hero or c.team == hero.team or not c.is_targetable():
			continue
		points.append(c.center())
	var primary: Dictionary = hero.ability_in_slot("primary")
	var primary_range := float(primary.get("range", 0.0)) if not primary.is_empty() else 0.0
	if not ability_armed:
		return Touch.aim_for(origin, int(hero.facing), points, primary_range)
	var ability: Dictionary = hero.ability_in_slot("ability1")
	if ability.is_empty():
		return Touch.aim_for(origin, int(hero.facing), points, primary_range)
	return Touch.aim_for(origin, int(hero.facing), points, primary_range, ability, float(ability.get("radius", 0.0)), [], hero.stats.hp, hero.stats.max_hp())


## Touch overlay: hidden and ignored while a pause, story, cutscene, briefing
## or result panel owns the input.
func touch_controls_blocked() -> bool:
	return _paused or _briefing or _story_active or _cine_active or _boss_defeat_cutscene_playing or overlay != "none"


func _build_aim() -> Dictionary:
	var center := hero.center()
	var to_cursor := cursor_world - center
	var dir := Vector2(float(hero.facing), 0.0)
	if to_cursor.length_squared() > 4.0:
		dir = to_cursor.normalized()
	return {"dir": dir, "point": cursor_world}


func control_primary(pressed_edge: bool) -> void:
	if _player_locked() or hero == null or hero.downed:
		return
	if ability_armed:
		# Left click in ability aiming mode casts the ability at the cursor.
		if pressed_edge:
			var cast: Dictionary = engine.try_cast(hero, "ability1", _build_aim())
			if bool(cast.get("ok", false)):
				ability_armed = false
			else:
				_toast_failure(cast)
		return
	var result: Dictionary = engine.try_cast(hero, "primary", _build_aim())
	if not bool(result.get("ok", false)) and pressed_edge:
		_toast_failure(result)


## R: arm or disarm the ability aiming mode. Cannot arm while the ability is on
## cooldown, short of mana, or while the hero cannot act.
func control_toggle_ability() -> void:
	if _player_locked() or hero == null or hero.downed or engine == null:
		return
	if ability_armed:
		ability_armed = false
		return
	var ability: Dictionary = hero.ability_in_slot("ability1")
	if ability.is_empty():
		return
	if hero.is_frozen():
		_toast_failure({"reason": "frozen"})
		return
	if hero.is_stunned():
		_toast_failure({"reason": "stunned"})
		return
	if hero.is_blocking():
		_toast_failure({"reason": "blocking"})
		return
	if engine.is_casting(hero.id):
		_toast_failure({"reason": "casting"})
		return
	var cd := hero.cooldown_of(str(ability.get("id", "")))
	if cd > 0.0:
		_toast_failure({"reason": "cooldown", "remaining": cd})
		return
	var cost := float(ability.get("manaCost", 0.0))
	if cost > 0.0 and hero.stats.mana < cost - 0.0001:
		_toast_failure({"reason": "mana"})
		return
	ability_armed = true


func control_ability() -> bool:
	if _player_locked() or hero == null or hero.downed:
		return false
	var result: Dictionary = engine.try_cast(hero, "ability1", _build_aim())
	if not bool(result.get("ok", false)):
		_toast_failure(result)
		return false
	ability_armed = false
	return true


## Right mouse button (held): raises or lowers the stamina block. Blocking roots
## the hero, stops attacks and casts, and drains stamina until released.
func control_block(held: bool) -> void:
	if _player_locked() or hero == null or engine == null:
		return
	if not held and not hero.is_blocking():
		return
	engine.set_block(hero, held)
	if hero.is_blocking():
		ability_armed = false


## Shift: a short dash toward the cursor. Spends stamina.
func control_dash() -> void:
	if _player_locked() or hero == null or hero.downed or engine == null:
		return
	var result: Dictionary = engine.try_dash(hero, _build_aim())
	if not bool(result.get("ok", false)):
		_toast_failure(result)


func control_potion() -> void:
	if _player_locked() or hero == null or hero.downed:
		return
	if hero.potions <= 0:
		hud.show_toast("NO POTIONS LEFT", UiKit.COLOR_RED, 1.3)
		return
	if hero.stats.hp >= hero.stats.max_hp() - 0.01:
		hud.show_toast("HP IS ALREADY FULL", UiKit.COLOR_MUTED, 1.2)
		return
	hero.potions -= 1
	_sync_profile_potions()
	Audio.play_sfx("potion")
	var info: Dictionary = hero.heal_percent(rules.potion_heal_percent, hero.id, "potion")
	hud.show_toast("POTION +%d HP" % int(roundf(float(info.get("amount", 0.0)))), UiKit.COLOR_GREEN, 1.4)


func control_interact() -> void:
	if _player_locked() or hero == null or hero.downed:
		return
	# Full mission: a chest or supply box in reach starts its opening hold.
	if _full and _try_open_interact_container():
		return
	if civilian_mgr == null:
		hud.show_toast("NOTHING TO INTERACT WITH", UiKit.COLOR_MUTED, 1.2)
		return
	var result: Dictionary = civilian_mgr.try_claim(hero)
	if bool(result.get("ok", false)):
		# The CivilianManager event handler shows the reward toast.
		return
	match str(result.get("reason", "")):
		"already_claimed":
			hud.show_toast("ALREADY RESCUED", UiKit.COLOR_MUTED, 1.3)
		"not_ready":
			hud.show_toast("CUT THE ROPES FIRST", UiKit.COLOR_MUTED, 1.3)
		"too_far":
			hud.show_toast("MOVE CLOSER TO INTERACT", UiKit.COLOR_MUTED, 1.2)
		_:
			hud.show_toast("NOTHING TO INTERACT WITH", UiKit.COLOR_MUTED, 1.2)


func _toast_failure(result: Dictionary) -> void:
	var reason := str(result.get("reason", ""))
	match reason:
		"cooldown":
			hud.show_toast("COOLDOWN %.1fS" % float(result.get("remaining", 0.0)), UiKit.COLOR_MUTED, 1.0)
		"mana":
			hud.show_toast("NOT ENOUGH MANA", Color("9cc8ff"), 1.3)
		"frozen":
			hud.show_toast("FROZEN - CANNOT ACT", Color("9fe2ff"), 1.2)
		"stunned":
			hud.show_toast("STUNNED - CANNOT ACT", UiKit.COLOR_AMBER, 1.2)
		"blocking":
			hud.show_toast("CANNOT CAST WHILE BLOCKING", UiKit.COLOR_AMBER, 1.2)
		"casting":
			hud.show_toast("ALREADY CASTING", UiKit.COLOR_MUTED, 0.9)
		"stamina":
			hud.show_toast("NOT ENOUGH STAMINA", Color("ffe28a"), 1.2)
		"downed":
			hud.show_toast("DOWNED", UiKit.COLOR_RED, 1.0)
		_:
			pass


# ---------------------------------------------------------------------------
# Engine events
# ---------------------------------------------------------------------------

func _summarize_event(ev: Dictionary) -> Dictionary:
	var summary := {
		"type": str(ev.get("type", "")),
		"targetId": str(ev.get("target_id", "")),
		"casterId": str(ev.get("caster_id", "")),
		"sourceId": str(ev.get("source_id", "")),
		"abilityId": str(ev.get("ability_id", "")),
		"buffId": str(ev.get("buff_id", "")),
		"reason": str(ev.get("reason", "")),
	}
	if ev.has("amount"):
		summary["amount"] = ev["amount"]
	if ev.has("crit"):
		summary["crit"] = bool(ev["crit"])
	if ev.has("absorbed"):
		summary["absorbed"] = ev["absorbed"]
	return summary


func _event_color(ev: Dictionary) -> Color:
	var text := str(ev.get("color", ""))
	if text.is_empty():
		return UiKit.COLOR_CREAM
	return Color(text)


func _on_combat_event(ev: Dictionary) -> void:
	_recent_events.append(_summarize_event(ev))
	if _recent_events.size() > 28:
		_recent_events.pop_front()
	if fx != null:
		fx.on_event(ev)
	if hero_anim != null:
		hero_anim.on_event(ev)
	var type := str(ev.get("type", ""))
	var target: Variant = ev.get("target", null)
	var is_hero_target := target != null and target is Combatant and (target as Combatant) == hero
	Audio.on_combat_event(ev, is_hero_target)
	# Phase 4: bandit AI reacts to damage and death events.
	var is_rope_target: bool = target != null and target is Combatant and (target as Combatant).is_rope
	if not is_rope_target and not enemies.is_empty():
		var attacked: Variant = null
		for st in enemies:
			EnemyAI.notify_event(st, ev)
			if target != null and target is Combatant and st["c"] == target:
				attacked = st
		# Shared aggro: an attacked bandit calls the allies posted near it.
		if attacked != null and type == "damage":
			var help_radius := float((attacked["ai"] as Dictionary).get("helpRadius", 0.0))
			EnemyAI.call_for_help(enemies, attacked, str(ev.get("source_id", "")), help_radius)
	match type:
		"damage":
			# Screen shake (Settings > Quality > SCREEN SHAKE): hero took real HP damage.
			if is_hero_target and float(ev.get("hp_damage", 0.0)) > 0.0 and camera != null:
				camera.add_shake(0.4 if bool(ev.get("crit", false)) else 0.25)
		"downed":
			if is_hero_target:
				downed_timer = hero_respawn_seconds
				crouching = false
				ability_armed = false
				if camera != null:
					camera.add_shake(0.75)
				if _full:
					stats["deaths"] = int(stats.get("deaths", 0)) + 1
					_set_music(str((mission.get("music", {}) as Dictionary).get("exploration", "mission_1_explore")))
		"death":
			if target != null and target is Combatant:
				for view in dummy_views:
					if view["c"] == target:
						view["respawn_in"] = float(view["def"].get("respawnSeconds", 4.0))
						view["winding"] = false
						view["windup"] = 0.0
						hud.show_toast("%s DOWN" % str(view["name"]).to_upper(), UiKit.COLOR_GOLD_LIGHT, 1.2)
				for st in enemies:
					if st["c"] == target:
						var label := "%s DOWN" % str((target as Combatant).display_name).to_upper()
						if hud != null:
							hud.show_toast(label, UiKit.COLOR_GOLD_LIGHT, 1.3)
				if _full and (target as Combatant).is_container:
					for rec in container_states:
						if rec["c"] == target:
							_open_container(rec, "attack")
							break
				if _full and not boss_state.is_empty() and target == boss_state["c"]:
					_on_boss_death()
				elif _full and (target as Combatant).is_ai_enemy:
					stats["banditsDefeated"] = int(stats.get("banditsDefeated", 0)) + 1
					# Controlled encounters: once the field is clear, the music hook
					# returns to exploration (the boss keeps its own cue).
					if _field_alive() == 0 and boss_state.is_empty() and not _story_active and overlay == "none":
						_set_music(_music_cue("exploration", "mission_1_explore"))
		"heal":
			if is_hero_target:
				var healed := float(ev.get("amount", 0.0))
				if healed > 0.0 and str(ev.get("ability_id", "")) != "heal":
					hud.show_toast("HEALED +%d HP" % int(roundf(healed)), UiKit.COLOR_GREEN, 1.4)
				elif str(ev.get("ability_id", "")) == "heal":
					hud.show_toast("HEAL +%d HP" % int(roundf(healed)), UiKit.COLOR_GREEN, 1.4)
		"buff_applied":
			if is_hero_target:
				hud.show_toast("BUFF: %s" % str(ev.get("name", "")).to_upper(), _event_color(ev), 1.6)
		"buff_refreshed":
			if is_hero_target:
				hud.show_toast("REFRESHED: %s" % str(ev.get("name", "")).to_upper(), _event_color(ev), 1.4)
		"buff_expired":
			if is_hero_target:
				hud.show_toast("BUFF ENDED: %s" % str(ev.get("name", "")).to_upper(), UiKit.COLOR_MUTED, 1.4)
		"shield_applied":
			if target != null and target is Combatant and (target as Combatant).team == "hero":
				var who := "SELF" if is_hero_target else str((target as Combatant).display_name).to_upper()
				hud.show_toast("SHIELD ON %s (+%d)" % [who, int(roundf(float(ev.get("pool", 0.0))))], Color("ffe28a"), 1.5)
		"shield_broken":
			if is_hero_target:
				hud.show_toast("SHIELD BROKEN", Color("ffe28a"), 1.2)
		_:
			pass


# ---------------------------------------------------------------------------
# Pause and navigation
# ---------------------------------------------------------------------------

func _unhandled_input(event: InputEvent) -> void:
	if _briefing:
		if event.is_action_pressed("pause") or event.is_action_pressed("ui_cancel"):
			_change_hero()
			get_viewport().set_input_as_handled()
		return
	# Story card: any fresh key press or a click begins the mission.
	if _story_active:
		var fresh := false
		if event is InputEventKey and (event as InputEventKey).pressed and not (event as InputEventKey).echo:
			fresh = true
		elif event is InputEventMouseButton and (event as InputEventMouseButton).pressed:
			fresh = true
		if fresh:
			_dismiss_story()
			get_viewport().set_input_as_handled()
		return
	# Result overlays (Mission Success / More Missions Coming Soon): buttons
	# and the UI handle all input; ESC or pause do nothing here.
	if overlay != "none":
		return
	# Boss defeat cutscene: the overlay handles its own skip input.
	if _boss_defeat_cutscene_playing:
		return
	# Boss intro cinematic: any fresh key press or a click skips it.
	if _cine_active:
		if bool(_cine.get("cutsceneActive", false)):
			return
		var fresh2 := false
		if event is InputEventKey and (event as InputEventKey).pressed and not (event as InputEventKey).echo:
			fresh2 = true
		elif event is InputEventMouseButton and (event as InputEventMouseButton).pressed:
			fresh2 = true
		if fresh2:
			_skip_cinematic()
			get_viewport().set_input_as_handled()
		return
	if event.is_action_pressed("pause") or (_paused and event.is_action_pressed("ui_cancel")):
		if _paused:
			_resume()
		else:
			_open_pause()
		get_viewport().set_input_as_handled()


func _open_pause() -> void:
	if _paused or _briefing or _story_active or _cine_active or _boss_defeat_cutscene_playing or overlay != "none":
		return
	_paused = true
	if hero_node != null:
		hero_node.active = false
	if hud != null:
		hud.show_pause(true)


## SETTINGS (pause menu or HUD button): pause the mission, then let the app
## open the full settings menu on top. BACK / ESC there returns to the pause
## menu with the mission still paused.
func _on_settings_pressed() -> void:
	if _briefing or _story_active or _cine_active or _boss_defeat_cutscene_playing or overlay != "none":
		return
	if not _paused:
		_open_pause()
	navigate.emit("settings", {"overlay": true})


## SEND FEEDBACK (pause menu, 2026-12-23): keeps the mission paused and opens
## the feedback form over it. BACK / ESC on the form returns to the pause menu.
func _on_feedback_pressed() -> void:
	if _briefing or _story_active or _cine_active or _boss_defeat_cutscene_playing or overlay != "none":
		return
	if not _paused:
		_open_pause()
	navigate.emit("feedback", {"overlay": true})


## App calls this when an overlay (settings / feedback) closes over the paused
## mission: the pause menu takes keyboard focus back.
func on_overlay_closed() -> void:
	if _paused and hud != null and is_instance_valid(hud) and hud.has_method("refocus_pause"):
		hud.call("refocus_pause")


## Compact facts for feedback and automatic error reports (App.feedback_context).
func feedback_state() -> Dictionary:
	var opened := 0
	for c in container_states:
		if c is Dictionary and bool((c as Dictionary).get("opened", false)):
			opened += 1
	return {
		"missionId": mission_id,
		"missionPhase": "solo",
		"missionFull": _full,
		"section": current_section_id,
		"missionTime": snappedf(wave_clock, 0.1),
		"paused": _paused,
		"briefing": _briefing,
		"inOverlay": overlay,
		"enemies": enemies.size(),
		"containersOpened": opened,
		"containers": container_states.size(),
		"pickups": pickups.size(),
		"downedTimer": snappedf(downed_timer, 0.01),
	}


func _resume() -> void:
	if not _paused or _briefing:
		return
	_paused = false
	if hud != null:
		hud.show_pause(false)
	if hero_node != null:
		hero_node.active = true


func _reset_mission() -> void:
	var was_abandoned := _abandoned
	_set_overlay("none")
	_profile_future_run.clear()
	_profile_recorded = false
	profile_result = {}
	_weekly_entry = {}
	_weekly_improved = false
	_abandoned = false
	_result_time = 0.0
	_build_simulation()
	_time = 0.0
	_resume()
	Audio.play_ambience(_ambience())
	if was_abandoned:
		# Phase 9: RETRY MISSION after ABANDON MISSION starts like a fresh run,
		# so the exploration music comes back (success replay keeps cue "").
		_set_music(_music_cue("exploration", "mission_1_explore"))
	if hero_node != null and not _story_active and not _cine_active and overlay == "none":
		hero_node.active = true
	if hud != null:
		hud.show_toast("MISSION RESET", UiKit.COLOR_GOLD_LIGHT, 1.5)


func _exit_to_menu() -> void:
	navigate.emit("main_menu", {})


func _on_settings_changed() -> void:
	if camera != null and is_instance_valid(camera):
		camera.set_zoom_level(Settings.camera_zoom)
	if hud != null and hud.has_method("_refresh_hints"):
		hud.call("_refresh_hints")


# ---------------------------------------------------------------------------
# HUD hooks (read by arena_hud.gd when present)
# ---------------------------------------------------------------------------

func hud_title() -> String:
	return "%s - %s" % [mission_chapter.to_upper(), mission_name.to_upper()]


func hud_subtitle() -> String:
	var parts: Array = [hud_title()]
	if _full and not section_states.is_empty():
		for sec in section_states:
			if str(sec["id"]) == current_section_id:
				parts.append("%02d/%d %s" % [int(sec["index"]), section_states.size(), str(sec["name"]).to_upper()])
				break
	if not _full or not enemies.is_empty() or not wave_states.is_empty():
		parts.append("%s %d" % [_enemy_plural(), _bandits_alive()])
	if civilian_mgr != null and civilian_mgr.civilians.size() > 0:
		parts.append("RESCUED %d/%d" % [civilian_mgr.rescued_count(), civilian_mgr.civilians.size()])
	return "   ".join(parts)


## Boss bar state for arena_hud (Phase 6).
func hud_boss_state() -> Dictionary:
	if boss_state.is_empty() or not _full:
		return {"visible": false}
	if not bool(boss.get("barVisible", false)) or overlay != "none":
		return {"visible": false}
	var c: Combatant = boss_state["c"]
	var max_hp := maxf(1.0, c.stats.max_hp())
	var phases: Array = boss_state.get("phases", [])
	var thresholds: Array = []
	for i in range(1, phases.size()):
		thresholds.append(clampf(float((phases[i] as Dictionary).get("hpAtOrBelowPercent", 50.0)) / 100.0, 0.0, 1.0))
	var label := ""
	if _boss_dead:
		label = "DEFEATED"
	elif _cine_active:
		label = ""
	elif str(boss_state["state"]) == EnemyAI.STATE_STAGGER:
		label = "STAGGERED"
	elif str(boss_state["state"]) == EnemyAI.STATE_CHARGE:
		label = "CHARGING"
	elif int(boss_state["phase_index"]) >= 1:
		label = "ENRAGED  -  %s" % str(boss_state["phase_id"]).replace("_", " ").to_upper()
	return {
		"visible": true,
		"name": str(boss.get("name", c.display_name)),
		"title": str(boss.get("title", "")),
		"hp": snappedf(c.stats.hp, 0.01),
		"maxHp": snappedf(max_hp, 0.01),
		"hpRatio": snappedf(clampf(c.stats.hp / max_hp, 0.0, 1.0), 0.001),
		"enraged": int(boss_state.get("phase_index", 0)) >= 1,
		"phaseIndex": int(boss_state.get("phase_index", 0)),
		"phase": str(boss.get("phase", "")),
		"thresholds": thresholds,
		"poiseRatio": snappedf(clampf(float(boss_state["poise_damage"]) / maxf(1.0, float(boss_state["max_poise"])), 0.0, 1.0), 0.001),
		"stateLabel": label,
	}


## Cinematic letterbox + name banner state for arena_hud (Phase 6).
func hud_cinematic_state() -> Dictionary:
	if not _cine_active:
		return {"active": false, "bars": 0.0, "nameAlpha": 0.0, "name": "", "title": "", "skipLabel": ""}
	var t := float(_cine.get("t", 0.0))
	var duration := float(_cine.get("durationSeconds", 5.4))
	var taunt_start := float(_cine.get("emergeSeconds", 1.7))
	var bars := clampf(t / 0.3, 0.0, 1.0) * clampf((duration - t) / 0.3, 0.0, 1.0)
	var name_alpha := 0.0
	if t >= taunt_start:
		name_alpha = clampf((t - taunt_start) / 0.3, 0.0, 1.0) * clampf((duration - 0.15 - t) / 0.35, 0.0, 1.0)
	return {
		"active": true,
		"bars": snappedf(bars, 0.001),
		"nameAlpha": snappedf(name_alpha, 0.001),
		"name": str(_cine.get("name", "")),
		"title": str(_cine.get("title", "")),
		"skipLabel": "ANY KEY: SKIP" if name_alpha > 0.05 else "",
		"t": snappedf(t, 0.01),
	}


## Alive non-boss AI enemies on the field (music hook: back to exploration).
func _field_alive() -> int:
	var n := 0
	for st in enemies:
		var c: Combatant = st["c"]
		if c != null and c.alive and (boss_state.is_empty() or st != boss_state):
			n += 1
	return n


func _bandits_alive() -> int:
	var n := 0
	for st in enemies:
		if not EnemyAI.is_dead(st):
			n += 1
	return n


func _interact_label() -> String:
	return "USE" if Touch.controls_active else Settings.binding_label("interact")


func hud_hint2() -> String:
	var lane: Dictionary = _hero_in_hazard()
	if not lane.is_empty():
		var lane_kind := str(lane.get("kind", "arrow_volley"))
		if lane_kind == "grave_fire" or lane_kind == "mirror_beam":
			var lane_name := str(lane.get("name", "Grave Fire")).to_upper()
			if lane_kind == "mirror_beam":
				if str(lane["phase"]) == HAZARD_WARNING:
					return "%s CHARGING  -  GET CLEAR!" % lane_name
				return "%s LANE  -  CROSS RIGHT AFTER THE FLASH" % lane_name
			if str(lane["phase"]) == HAZARD_WARNING:
				return "%s RISING  -  GET CLEAR!" % lane_name
			return "%s LANE  -  CROSS RIGHT AFTER THE BURN" % lane_name
		if str(lane["phase"]) == HAZARD_WARNING:
			return "VOLLEY INCOMING  -  GET CLEAR!"
		return "ARROW VOLLEY LANE  -  CROSS RIGHT AFTER THE VOLLEY"
	if _full and hero != null and not hero.downed and _nearest_interact_container_id() != "":
		return "PRESS %s TO OPEN THE SUPPLY CONTAINER" % _interact_label()
	if civilian_mgr != null and hero != null and not hero.downed and civilian_mgr.nearest_interactable(hero.position.x) != null:
		return "PRESS %s TO RESCUE THE CIVILIAN" % _interact_label()
	if Touch.controls_active:
		return "AIM IS AUTOMATIC   BLOCK AND DASH: RIGHT BUTTONS"
	return "AIM WITH THE CURSOR   %s: BLOCK   %s: DASH" % [Settings.binding_label("block"), Settings.binding_label("dash")]


func hud_reset_label() -> String:
	return "RESTART MISSION"


func hud_exit_label() -> String:
	return "ABANDON MISSION"


## Phase 9: mission objective indicator for arena_hud (top centre strip).
## Returns {visible, title, goal, counters}; hidden during briefing, story
## card and result overlays.
func hud_objective_state() -> Dictionary:
	if overlay != "none" or _briefing or _story_active or hero == null or hero.downed:
		return {"visible": false}
	var total_civ: int = civilian_mgr.civilians.size() if civilian_mgr != null else 0
	var rescued: int = civilian_mgr.rescued_count() if civilian_mgr != null else 0
	var bandits := _bandits_alive()
	var counters := ""
	if _full:
		var sec_txt := ""
		for sec in section_states:
			if str(sec["id"]) == current_section_id:
				sec_txt = "SEC %02d/%d  -  " % [int(sec["index"]), section_states.size()]
				break
		counters = "%sCIVILIANS %d/%d" % [sec_txt, rescued, total_civ]
		if not boss_state.is_empty() and not _boss_dead:
			if _cine_active:
				return {"visible": true, "title": "OBJECTIVE", "goal": "FACE %s" % str(boss.get("name", "THE BOSS")).to_upper(), "counters": counters}
			return {"visible": true, "title": "OBJECTIVE", "goal": "DEFEAT %s" % str(boss.get("name", "THE BOSS")).to_upper(), "counters": counters}
		if _boss_dead:
			# Win rule: the boss is dead, but the mission ends only when all civilians are rescued.
			if not _win_condition_met():
				return {"visible": true, "title": "OBJECTIVE", "goal": "RESCUE THE REMAINING CIVILIANS", "counters": counters}
			return {"visible": true, "title": "OBJECTIVE", "goal": "MISSION COMPLETE", "counters": counters}
		if bandits > 0:
			counters = "%s%s %d  -  CIVILIANS %d/%d" % [sec_txt, _enemy_plural(), bandits, rescued, total_civ]
			return {"visible": true, "title": "OBJECTIVE", "goal": str(mission.get("clearGoal", "CLEAR THE BANDITS IN THIS AREA")), "counters": counters}
		if civilian_mgr != null and civilian_mgr.nearest_interactable(hero.position.x) != null:
			return {"visible": true, "title": "OBJECTIVE", "goal": "RESCUE THE WAITING CIVILIAN", "counters": counters}
		return {"visible": true, "title": "OBJECTIVE", "goal": str(mission.get("advanceGoal", "ADVANCE ALONG THE BANDIT ROAD")), "counters": counters}
	# Phase 4 slice: practice targets, bandit waves, captured villagers.
	if bandits > 0:
		return {"visible": true, "title": "OBJECTIVE", "goal": "DEFEAT THE %s" % _enemy_plural(), "counters": "%s %d" % [_enemy_plural(), bandits]}
	if civilian_mgr != null and civilian_mgr.nearest_interactable(hero.position.x) != null:
		return {"visible": true, "title": "OBJECTIVE", "goal": "RESCUE THE VILLAGER", "counters": "CIVILIANS %d/%d" % [rescued, total_civ]}
	return {"visible": true, "title": "OBJECTIVE", "goal": "CLEAR THE FOREST TRAIL", "counters": "CIVILIANS %d/%d" % [rescued, total_civ]}


# ---------------------------------------------------------------------------
# Read-only helpers for HUD and tests
# ---------------------------------------------------------------------------

func cast_progress() -> float:
	if engine == null or hero == null:
		return -1.0
	return engine.cast_progress(hero.id)


func cast_label() -> String:
	if engine == null or hero == null:
		return ""
	for entry in engine.casts:
		if str(entry.get("caster_id", "")) == hero.id:
			return str(entry["ability"].get("name", "")).to_upper()
	return ""


func potion_heal_percent() -> float:
	return rules.potion_heal_percent


func revive_hp_percent() -> float:
	return rules.revive_hp_percent


func get_slot_info() -> Dictionary:
	var out := {}
	if hero == null or engine == null:
		return out
	for slot in SLOTS:
		var ability: Dictionary = hero.ability_in_slot(slot)
		if ability.is_empty():
			out[slot] = {}
			continue
		var ability_id := str(ability.get("id", ""))
		var cd := hero.cooldown_of(ability_id)
		var total: float = engine.effective_cooldown(hero, ability)
		var cost := float(ability.get("manaCost", 0.0))
		out[slot] = {
			"slot": slot,
			"id": ability_id,
			"name": str(ability.get("name", "")),
			"kind": str(ability.get("kind", "")),
			"icon": str(ability.get("vfx", "")),
			"color": engine.ability_color(ability),
			"cooldown": snappedf(cd, 0.01),
			"cooldownMax": snappedf(total, 0.01),
			"ratio": snappedf(hero.cooldown_ratio(ability_id, total), 0.001),
			"ready": cd <= 0.0,
			"manaCost": cost,
			"manaOk": hero.stats.mana >= cost - 0.0001,
		}
	return out


## Browser verification hook (Web build only, reached through the WebBridge
## test queue "debug" op; no effect on normal play): move the hero, toggle hero
## invulnerability, or hurt the live boss through the normal damage pipeline.
func web_debug(cmd: Dictionary) -> void:
	if hero == null:
		return
	match str(cmd.get("action", "")):
		"teleport":
			var tx := float(cmd.get("x", hero.position.x))
			hero.position = Vector2(tx, hero.position.y)
			hero.knockback_velocity = Vector2.ZERO
			hero.on_ground = true
			if hero_node != null:
				hero_node.position = hero.position
		"god":
			hero.invulnerable = bool(cmd.get("on", true))
		"heroHp":
			hero.stats.hp = clampf(float(cmd.get("hp", hero.stats.hp)), 1.0, hero.stats.max_hp())
		"heroMana":
			hero.stats.mana = clampf(float(cmd.get("mana", hero.stats.mana)), 0.0, hero.stats.max_mana())
		"setPotions":
			hero.potions = clampi(int(cmd.get("count", hero.potions)), 0, rules.max_potions)
			_sync_profile_potions()
		"dropPickup":
			# Spawns a pickup in front of the hero (browser verification of loot kinds).
			pending_pickup_id += 1
			var kind := str(cmd.get("kind", "potion"))
			var def_buff_id := str(cmd.get("buffId", ""))
			var future_id := str(cmd.get("futureId", ""))
			var pk_name := str(cmd.get("name", kind.capitalize()))
			var pk_color := str(cmd.get("color", "#e05a5a"))
			if kind == "buff":
				var bdef: Dictionary = buff_defs.get(def_buff_id, {})
				pk_name = str(bdef.get("name", def_buff_id))
				pk_color = str(bdef.get("color", "#e2b85b"))
			elif kind == "future":
				var fdef: Dictionary = future_defs.get(future_id, {})
				pk_name = str(fdef.get("name", future_id.capitalize()))
				pk_color = str(fdef.get("color", "#c9a227"))
			elif kind == "mana":
				pk_name = "Mana Draught"
				pk_color = "#5b8def"
			var pk := {
				"id": "pickup_%d" % pending_pickup_id, "kind": kind, "buffId": def_buff_id, "futureId": future_id,
				"name": pk_name, "color": pk_color, "x": hero.position.x + float(cmd.get("dx", 10.0)), "y": ground_y,
				"ttl": 30.0, "claimLock": 0.0,
			}
			pickups.append(pk)
			loot_events.append({"type": "pickup_spawned", "pickupId": pk["id"], "kind": pk["kind"], "buffId": pk["buffId"], "futureId": pk["futureId"], "name": pk["name"], "x": snappedf(float(pk["x"]), 0.1), "at": snappedf(wave_clock, 0.01), "debug": true})
		"requestWeekly":
			# Replay rewards: re-ask the server for this week's best-time list.
			_weekly_status = "idle"
			_request_weekly_list()
		"winMission":
			# Browser verification helper: finish the current run as a full clear
			# with the given numbers, through the same win path as a real clear.
			wave_clock = maxf(0.0, float(cmd.get("seconds", 540.0)))
			if civilian_mgr != null:
				for rec in civilian_mgr.civilians:
					if rec is Dictionary:
						(rec as Dictionary)["state"] = "rescued"
			stats["banditsDefeated"] = int(cmd.get("bandits", 72))
			stats["containersOpened"] = int(cmd.get("containers", 14))
			stats["deaths"] = int(cmd.get("downs", 0))
			stats["pickupsCollected"] = int(cmd.get("pickups", 10))
			stats["sectionsEntered"] = int(cmd.get("sections", section_states.size()))
			_boss_dead = true
			_show_mission_success()
		"hurtBoss":
			if not boss_state.is_empty():
				var bc: Combatant = boss_state["c"]
				if bc != null and bc.alive:
					bc.invulnerable = false
					bc.take_damage(hero.stats.snapshot(), {"id": "web_debug", "name": "Debug", "baseDamage": float(cmd.get("amount", 0.0)), "damageScale": 1.0}, {"source_id": hero.id, "allow_crit": false})


func get_debug_state() -> Dictionary:
	if engine == null or hero == null:
		return {}
	var hero_dbg: Dictionary = hero.to_debug(true)
	hero_dbg["heroId"] = hero_id
	hero_dbg["heroName"] = hero_name
	hero_dbg["downedTimer"] = snappedf(downed_timer, 0.01)
	hero_dbg["castProgress"] = snappedf(engine.cast_progress(hero.id), 0.001)
	hero_dbg["crouching"] = crouching
	hero_dbg["abilityArmed"] = ability_armed
	hero_dbg["onGround"] = hero.on_ground
	hero_dbg["floorY"] = snappedf(hero.ground_y, 0.01)
	hero_dbg["attackInterval"] = snappedf(hero.stats.attack_interval(), 0.0001)
	hero_dbg["heroNameLabel"] = hero_name

	var slot_info := get_slot_info()
	var slots := {}
	for slot in slot_info:
		var s: Dictionary = slot_info[slot].duplicate()
		if s.has("color"):
			s["color"] = (s["color"] as Color).to_html(false)
		var ability: Dictionary = hero.ability_in_slot(slot)
		s["description"] = str(ability.get("description", ""))
		s["targeting"] = str(ability.get("targeting", ""))
		s["range"] = float(ability.get("range", 0.0))
		s["radius"] = float(ability.get("radius", 0.0))
		s["castSeconds"] = float(ability.get("castSeconds", 0.0))
		s["animation"] = str(ability.get("animation", ""))
		s["vfx"] = str(ability.get("vfx", ""))
		slots[slot] = s

	var dummy_states: Array = []
	for view in dummy_views:
		var c: Combatant = view["c"]
		dummy_states.append({
			"id": c.id,
			"kind": c.actor_kind,
			"name": str(view["name"]),
			"role": str(view["role"]),
			"alive": c.alive,
			"hp": snappedf(c.stats.hp, 0.01),
			"maxHp": snappedf(c.stats.max_hp(), 0.01),
			"x": snappedf(c.position.x, 0.1),
			"y": snappedf(c.position.y, 0.1),
			"frozen": c.is_frozen(),
			"stunned": c.is_stunned(),
			"shield": snappedf(c.status.shield_pool, 0.01),
			"respawnIn": snappedf(float(view["respawn_in"]), 0.01) if not c.alive else 0.0,
			"hitsTaken": c.hits_taken,
			"lastDamageTaken": snappedf(c.last_damage_taken, 0.01),
			"buffs": c.buffs_debug(),
			"status": c.status_summary(),
			"moveSpeed": snappedf(c.stats.move_speed(), 0.01),
		})

	var labels := {}
	for action_id in ["move_left", "move_right", "jump", "crouch", "primary_attack", "use_ability", "block", "dash", "use_potion", "interact", "pause"]:
		labels[action_id] = Settings.binding_label(action_id)
	var brief_buttons := {}
	if _brief_root != null and _brief_root.visible:
		for key in _brief_buttons:
			var ctrl: Button = _brief_buttons[key]
			if ctrl != null and ctrl.is_visible_in_tree():
				var r := ctrl.get_global_rect()
				brief_buttons[key] = {"x": r.position.x, "y": r.position.y, "w": r.size.x, "h": r.size.y}
	var focus_owner := get_viewport().gui_get_focus_owner()
	var focused := ""
	if focus_owner is Button:
		focused = (focus_owner as Button).text
	return {
		"mission": {
			"id": mission_id,
			"chapter": mission_chapter,
			"name": mission_name,
			"briefing": str(mission.get("briefing", "")),
			"sections": mission.get("sections", []).size(),
			"playableSection": PLAYABLE_SECTION_ID,
			"slice": "full" if _full else "phase4",
			"phase": 8,
			"layout": str(encounter.get("layout", "phase4")),
			"encounterId": encounter_id,
			"storyActive": _story_active,
			"musicCue": music_cue,
			"fullMission": _full,
			"width": mission_width,
			"height": arena_height,
			"groundY": ground_y,
			"spawnX": spawn_point.x,
			"spawnY": spawn_point.y,
		},
		"briefing": _briefing,
		"paused": _paused,
		"story": story_state(),
		"overlay": overlay,
		"overlayButtons": _overlay_buttons_debug(),
		"musicCue": music_cue,
		"musicLog": music_log.duplicate(true),
		"stats": stats.duplicate(true),
		"progression": progression.to_debug() if progression != null else {},
		"progressionEvents": progression_events.duplicate(true),
		"sections": _sections_debug(),
		"currentSection": current_section_id,
		"sectionEvents": section_events.duplicate(true),
		"boss": _boss_debug(),
		"bossEvents": boss_events.duplicate(true),
		"hazards": _hazards_debug(),
		"hazardEvents": hazard_events.duplicate(true),
		"bossCutscene": _boss_cutscene_debug(),
		"arenaLocked": arena_locked,
		"spawnsStopped": _spawns_stopped,
		"containers": _containers_debug(),
		"pickups": _pickups_debug(),
		"lootEvents": loot_events.duplicate(true),
		"inventory": {"potions": hero.potions, "maxPotions": rules.max_potions},
		"profile": Profile.to_debug(),
		"profileResult": profile_result.duplicate(true),
		"replay": {
			"heroId": hero_id,
			"medals": profile_result.get("medals", {}),
			"score": int(profile_result.get("score", 0)),
			"rank": str(profile_result.get("rank", "")),
			"rankTitle": str(profile_result.get("rankTitle", "")),
			"bestSeconds": float(profile_result.get("bestSeconds", 0.0)),
			"newBestTime": bool(profile_result.get("newBestTime", false)),
			"heroRecord": Profile.hero_record(mission_id, hero_id),
			"weeklyStatus": _weekly_status,
			"weekly": _weekly.duplicate(true),
			"weeklyEntry": _weekly_entry.duplicate(true),
			"weeklyImproved": _weekly_improved,
			"hintLine": _success_hint_line(),
		},
		"futureUnlocksRun": _profile_future_run.duplicate(true),
		"players": players.duplicate(true),
		"spawnedPlayers": 1,
		"heroId": hero_id,
		"heroName": hero_name,
		"cursor": {"x": snappedf(cursor_world.x, 0.1), "y": snappedf(cursor_world.y, 0.1)},
		"camera": {
			"x": snappedf(camera.get_screen_center_position().x, 0.1) if camera != null else 320.0,
			"y": snappedf(camera.get_screen_center_position().y, 0.1) if camera != null else 180.0,
			"zoom": camera.zoom_level if camera != null else 1.0,
			"shake": snappedf(camera.shake_amount(), 0.01) if camera != null else 0.0,
			"shakeHits": camera.shake_hits() if camera != null else 0,
		},
		"hero": hero_dbg,
		"slots": slots,
		"dummies": dummy_states,
		"encounter": {
			"id": encounter_id,
			"waves": wave_states.size(),
			"civilians": civilian_mgr.civilians.size() if civilian_mgr != null else 0,
		},
		"terrain": {
			"active": terrain != null and engine.terrain != null,
			"solids": terrain.solids.size() if terrain != null else 0,
			"platforms": terrain.platforms.size() if terrain != null else 0,
			"stairs": terrain.stairs.size() if terrain != null else 0,
		},
		"enemies": _enemies_debug(),
		"waves": _waves_debug(),
		"civilians": civilian_mgr.to_debug(hero.position.x) if civilian_mgr != null else [],
		"rescue": {
			"total": civilian_mgr.civilians.size() if civilian_mgr != null else 0,
			"rescued": civilian_mgr.rescued_count() if civilian_mgr != null else 0,
			"freed": civilian_mgr.count_by_state(CivilianManager.STATE_FREED) if civilian_mgr != null else 0,
			"waiting": _civilians_in_phase(CivilianManager.PHASE_WAITING),
			"rewardLog": civilian_mgr.reward_log.duplicate(true) if civilian_mgr != null else [],
			"prompt": civilian_mgr.nearest_interactable(hero.position.x) != null if civilian_mgr != null else false,
		},
		"enemySpawns": enemy_spawn_log.duplicate(true),
		"waveEvents": wave_events.duplicate(true),
		"civilianEvents": civilian_events.duplicate(true),
		"projectiles": engine.projectiles.size(),
		"areas": engine.areas.size(),
		"casts": engine.casts.size(),
		"recentEvents": _recent_events.duplicate(true),
		"eventCount": engine.events.size(),
		"heroSprite": hero_sprite.get_state() if hero_sprite != null else {"loaded": false},
		"heroAnim": hero_anim.get_state() if hero_anim != null else {},
		"placeholderArt": true,
		"focused": focused,
		"briefingButtons": brief_buttons,
		"hud": hud.get_debug_state() if hud != null and is_instance_valid(hud) else {},
		"bindings": labels,
		"ruleValues": {
			"freezeImmunitySeconds": rules.freeze_immunity_seconds,
			"potionHealPercent": rules.potion_heal_percent,
			"reviveHpPercent": rules.revive_hp_percent,
			"maxPotions": rules.max_potions,
			"interactRange": rules.interact_range,
			"ropeHitInvulnerability": rules.rope_hit_invulnerability_enabled,
			"ropeHitInvulnerabilitySeconds": rules.rope_hit_invulnerability,
		},
		"dataSource": {
			"heroes": HeroData.HEROES_PATH, "missions": HeroData.MISSIONS_PATH,
			"training": HeroData.TRAINING_PATH, "buffs": HeroData.BUFFS_PATH,
			"balance": HeroData.BALANCE_PATH, "enemies": HeroData.ENEMIES_PATH,
			"civilians": HeroData.CIVILIANS_PATH, "encounters": HeroData.ENCOUNTERS_PATH,
			"progression": HeroData.PROGRESSION_PATH, "loot": HeroData.LOOT_PATH,
		},
	}


func _overlay_buttons_debug() -> Dictionary:
	var out := {}
	if _over_buttons.is_empty():
		return out
	for key in _over_buttons:
		var b: Button = _over_buttons[key]
		if b != null and is_instance_valid(b) and b.is_visible_in_tree():
			var r := b.get_global_rect()
			out[key] = {"x": r.position.x, "y": r.position.y, "w": r.size.x, "h": r.size.y, "text": b.text}
	return out


func _sections_debug() -> Array:
	var out: Array = []
	for sec in section_states:
		out.append({
			"id": sec["id"], "index": sec["index"], "name": sec["name"], "kind": sec["kind"],
			"x0": sec["x0"], "x1": sec["x1"], "entered": sec["entered"],
			"enteredAt": sec["enteredAt"], "leftAt": sec["leftAt"],
		})
	return out


func _containers_debug() -> Array:
	var out: Array = []
	for rec in container_states:
		out.append({
			"id": rec["id"], "containerId": rec["containerId"], "name": str((rec["def"] as Dictionary).get("name", "")),
			"x": snappedf(float(rec["x"]), 0.1), "opened": rec["opened"], "opening": snappedf(float(rec["opening"]), 0.01),
			"near": rec["near"], "openedBy": rec["openedBy"], "openMethod": str((rec["def"] as Dictionary).get("openMethod", "attack")),
		})
	return out


func _pickups_debug() -> Array:
	var out: Array = []
	for pk in pickups:
		out.append({
			"id": pk["id"], "kind": pk["kind"], "buffId": pk["buffId"], "futureId": str(pk.get("futureId", "")), "name": pk["name"],
			"x": snappedf(float(pk["x"]), 0.1), "ttl": snappedf(float(pk["ttl"]), 0.01), "claimLock": snappedf(float(pk["claimLock"]), 0.01),
		})
	return out


func _boss_debug() -> Dictionary:
	if boss.is_empty() or boss_state.is_empty():
		return {"present": false}
	var st_dbg: Dictionary = EnemyAI.to_debug(boss_state)
	var out: Dictionary = {
		"present": true,
		"enemyId": str(boss.get("enemyId", "")),
		"name": str(boss.get("name", "")),
		"title": str(boss.get("title", "")),
		"active": _boss_active,
		"dead": _boss_dead,
		"deathLeft": snappedf(_boss_death_left, 0.01),
		"phase": str(boss.get("phase", "")),
		"phaseId": str(boss_state.get("phase_id", "")),
		"phaseIndex": int(boss_state.get("phase_index", 0)),
		"phaseChanges": int(boss_state.get("phase_changed", 0)),
		"hp": st_dbg["hp"], "maxHp": st_dbg["maxHp"], "hpRatio": snappedf(clampf(float(st_dbg["hp"]) / maxf(1.0, float(st_dbg["maxHp"])), 0.0, 1.0), 0.001),
		"hpMax": float(boss.get("hpMax", 0.0)), "hpScale": float(boss.get("hpScale", 1.0)),
		"barVisible": bool(boss.get("barVisible", false)),
		"addsSpawned": int(boss.get("addsSpawned", 0)),
		"introStartedAt": float(boss.get("introStartedAt", -1.0)),
		"fightStartedAt": float(boss.get("fightStartedAt", -1.0)),
		"defeatedAt": float(boss.get("defeatedAt", -1.0)),
		"clueTitle": str(boss.get("clueTitle", "")),
		"clueLine": str(boss.get("clueLine", "")),
		"ai": st_dbg,
		"cinematic": {
			"active": _cine_active,
			"t": snappedf(float(_cine.get("t", 0.0)), 0.01),
			"durationSeconds": float(_cine.get("durationSeconds", 0.0)),
			"cinematicId": str(_cine.get("cinematicId", "")),
			"musicCue": str(_cine.get("musicCue", "")),
			"stage": int(_cine.get("stage", 0)),
			"cutsceneActive": bool(_cine.get("cutsceneActive", false)),
			"cutsceneState": str(_cine.get("cutsceneState", "")),
			"cutsceneId": str((_cine.get("cutscene", {}) as Dictionary).get("id", "")),
		},
		"defeatCutscene": {
			"active": _boss_defeat_cutscene_playing,
			"state": _boss_defeat_cutscene_state,
			"id": str(boss.get("defeatCutscene", "")),
		},
	}
	return out


func _boss_cutscene_debug() -> Dictionary:
	if _boss_cutscene_overlay != null and is_instance_valid(_boss_cutscene_overlay):
		return _boss_cutscene_overlay.get_debug_state()
	return {}


func _civilians_in_phase(phase: String) -> int:
	var n := 0
	if civilian_mgr == null:
		return 0
	for rec in civilian_mgr.civilians:
		if str(rec["phase"]) == phase:
			n += 1
	return n


func _enemies_debug() -> Array:
	var out: Array = []
	for st in enemies:
		var d: Dictionary = EnemyAI.to_debug(st)
		var view: Variant = enemy_views.get(st["id"], null)
		d["spriteLoaded"] = bool(view["loaded"]) if view != null else false
		d["viewAnim"] = str(view["anim"]) if view != null else ""
		out.append(d)
	return out


func _waves_debug() -> Array:
	var out: Array = []
	for w in wave_states:
		out.append({
			"id": w["id"],
			"trigger": w["trigger"],
			"triggerX": float(w["triggerX"]),
			"spawned": bool(w["spawned"]),
			"cleared": bool(w["cleared"]),
			"delayLeft": snappedf(float(w["delay_left"]), 0.01),
			"alive": _wave_alive(w),
			"enemyIds": (w["enemy_ids"] as Array).duplicate(),
		})
	return out
