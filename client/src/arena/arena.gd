extends Node2D

const ActorScale := preload("res://src/core/actor_scale.gd")
## Phase 2 combat testing arena. Owns the CombatEngine, the hero and dummy
## combatants, buff pedestals and the arena rules (respawn timer, potions,
## pedestal cooldowns), all read from shared/data/training.json, heroes.json,
## buffs.json and balance.json. Presentation lives in arena_world.gd,
## arena_fx.gd and arena_hud.gd; input in arena_hero.gd.

signal navigate(screen_name: String, payload: Dictionary)

const BackdropScript := preload("res://src/gameplay/test_backdrop.gd")
const CameraRigScript := preload("res://src/gameplay/camera_rig.gd")
const WorldScript := preload("res://src/arena/arena_world.gd")
const FxScript := preload("res://src/arena/arena_fx.gd")
const HeroScript := preload("res://src/arena/arena_hero.gd")
const HudScript := preload("res://src/arena/arena_hud.gd")
const HeroSpriteScript := preload("res://src/core/hero_sprite.gd")
const HeroAnimScript := preload("res://src/core/hero_anim_driver.gd")

const SLOTS := ["primary", "ability1"]
const SIM_SEED := 20261221

var _payload: Dictionary = {}
var hero_id := "archer"
var hero_name := "Hero"
var hero_def: Dictionary = {}

var arena_width := 1280.0
var arena_height := 360.0
var ground_y := 320.0
var spawn_point := Vector2(110.0, 320.0)
var hero_respawn_seconds := 2.5
var potions_start := 3
var pedestal_range := 36.0
var pedestal_cooldown_seconds := 4.0

var rules: CombatRules
var engine: CombatEngine
var hero: Combatant
var buffs_data: Dictionary = {}
var training_data: Dictionary = {}
var dummy_defs: Dictionary = {}

var backdrop: Control
var world: Node2D
var fx: Node2D
var hero_node: CharacterBody2D
var hero_sprite: Node2D = null
var hero_anim: RefCounted = null
var camera: CameraRig
var hud: CanvasLayer

var dummy_views: Array = []
var pedestals: Array = []
var cursor_world := Vector2.ZERO
var crouching := false
## Ability aiming mode: R arms the ability (ability cursor, range and area
## preview); the next left click casts it. R again cancels.
var ability_armed := false
var downed_timer := 0.0
var _paused := false
var _time := 0.0
var _recent_events: Array = []

# Optional tutorial (payload mode "tutorial"). Every goal is data-driven from
# training.json -> tutorial; the arena only watches the hero for each goal.
var tutorial_mode := false
var tutorial_data: Dictionary = {}
var tutorial_steps: Array = []
var tutorial_step := -1
var tutorial_step_done := false
var tutorial_done_t := 0.0
var tutorial_end := ""
var _tut_start_x := 0.0
var _tut_air := false
var _tut_hit := false
var _tut_ability_cast := false
var _tut_dash := false
var _tut_interact := false
var _tut_block_hold := 0.0


func setup(payload: Dictionary) -> void:
	_payload = payload


func _ready() -> void:
	hero_id = str(_payload.get("heroId", "archer"))
	hero_name = str(_payload.get("heroName", "Hero"))
	_load_data()
	_build_scene()
	_build_simulation()
	if not Settings.settings_changed.is_connected(_on_settings_changed):
		Settings.settings_changed.connect(_on_settings_changed)
	Audio.play_music("combat")
	Audio.stop_ambience()
	set_process(true)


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
	var balance: Dictionary = HeroData.load_balance()
	rules = CombatRules.from_balance(balance)
	buffs_data = HeroData.load_buffs()
	training_data = HeroData.load_training()
	var arena: Dictionary = training_data.get("arena", {})
	arena_width = float(arena.get("width", arena_width))
	arena_height = float(arena.get("height", arena_height))
	ground_y = float(arena.get("groundY", ground_y))
	spawn_point = Vector2(float(arena.get("spawnX", 110.0)), float(arena.get("spawnY", ground_y)))
	hero_respawn_seconds = float(arena.get("heroRespawnSeconds", hero_respawn_seconds))
	potions_start = int(arena.get("potionsStart", potions_start))
	pedestal_range = float(arena.get("pedestalRange", pedestal_range))
	pedestal_cooldown_seconds = float(arena.get("pedestalCooldownSeconds", pedestal_cooldown_seconds))
	dummy_defs.clear()
	for entry in training_data.get("dummies", []):
		if entry is Dictionary:
			dummy_defs[str(entry.get("id", ""))] = entry
	# Optional tutorial: the steps come from shared/data/training.json.
	tutorial_mode = str(_payload.get("mode", "")) == "tutorial" or bool(_payload.get("tutorial", false))
	var tut: Variant = training_data.get("tutorial", {})
	tutorial_data = tut if tut is Dictionary else {}
	tutorial_steps = []
	for entry in tutorial_data.get("steps", []):
		if entry is Dictionary:
			tutorial_steps.append(entry)


# ---------------------------------------------------------------------------
# Scene
# ---------------------------------------------------------------------------

func _build_scene() -> void:
	var layer := CanvasLayer.new()
	layer.name = "BackdropLayer"
	layer.layer = -10
	add_child(layer)
	backdrop = BackdropScript.new()
	backdrop.name = "ArenaBackdrop"
	layer.add_child(backdrop)
	backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	world = WorldScript.new()
	world.name = "ArenaWorld"
	add_child(world)
	world.bind(self)

	fx = FxScript.new()
	fx.name = "ArenaFx"
	add_child(fx)
	fx.bind(self)

	# Production hero sprites (Phase 3). The slot is created before fx so the
	# hero draws above the arena world and below aim/effect overlays. When a
	# hero has no sprite set the arena falls back to the procedural HeroPuppet.
	hero_sprite = HeroSpriteScript.new()
	hero_sprite.name = "HeroSprite"
	if hero_sprite.load_hero(hero_id, ActorScale.SCALE):
		add_child(hero_sprite)
		move_child(hero_sprite, fx.get_index())
		hero_sprite.position = spawn_point
		hero_anim = HeroAnimScript.new()
	else:
		hero_sprite = null
		hero_anim = null

	hero_node = HeroScript.new()
	hero_node.name = "ArenaHero"
	hero_node.arena = self
	add_child(hero_node)
	hero_node.snap_to(spawn_point)

	camera = CameraRigScript.new()
	camera.name = "CameraRig"
	add_child(camera)
	camera.configure(Rect2(0.0, 0.0, arena_width, arena_height), Settings.camera_zoom)
	camera.set_targets([hero_node], true)

	hud = HudScript.new()
	hud.name = "ArenaHud"
	add_child(hud)
	hud.bind(self)
	hud.menu_pressed.connect(_open_pause)
	hud.resume_requested.connect(_resume)
	hud.reset_requested.connect(_reset_arena)
	hud.exit_requested.connect(_exit_to_menu)
	hud.settings_requested.connect(_on_settings_pressed)
	hud.feedback_requested.connect(_on_feedback_pressed)
	hud.tutorial_skip_requested.connect(_tutorial_skip)
	hud.tutorial_play_requested.connect(_tutorial_play_mission)
	hud.tutorial_replay_requested.connect(_tutorial_replay)
	hud.tutorial_menu_requested.connect(_exit_to_menu)


func _build_simulation() -> void:
	engine = CombatEngine.new(rules, SIM_SEED)
	engine.load_buff_defs(buffs_data)
	engine.bounds = Rect2(0.0, 0.0, arena_width, arena_height)
	engine.combat_event.connect(_on_combat_event)
	if camera != null:
		camera.clear_shake()

	hero = Combatant.from_hero(hero_def, rules)
	hero.id = "hero"
	hero.display_name = hero_name
	hero.team = "hero"
	hero.potions = clampi(potions_start, 0, rules.max_potions)
	engine.add_combatant(hero, spawn_point, 1)

	dummy_views.clear()
	var index := 0
	for spawn in training_data.get("spawns", []):
		index += 1
		var dummy_id := str(spawn.get("dummyId", ""))
		if not dummy_defs.has(dummy_id):
			continue
		var def: Dictionary = dummy_defs[dummy_id]
		var c := Combatant.from_dummy("d_%s_%d" % [dummy_id, index], def, rules)
		var pos := Vector2(float(spawn.get("x", 500.0)), float(spawn.get("y", ground_y)))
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

	pedestals.clear()
	var p_index := 0
	for entry in training_data.get("pedestals", []):
		var buff_id := str(entry.get("buffId", ""))
		if not engine.buff_defs.has(buff_id):
			continue
		var def: Dictionary = engine.buff_defs[buff_id]
		pedestals.append({
			"index": p_index,
			"buff_id": buff_id,
			"name": str(def.get("name", buff_id)),
			"color": Color(str(def.get("color", "#e2b85b"))),
			"x": float(entry.get("x", 0.0)),
			"y": float(entry.get("y", ground_y)),
			"cooldown": 0.0,
			"in_range": false,
			"hovered": false,
		})
		p_index += 1

	downed_timer = 0.0
	crouching = false
	ability_armed = false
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
	# Tutorial state always starts clean for a new simulation (first build,
	# pause-menu restart or REPLAY TUTORIAL).
	tutorial_end = ""
	tutorial_step_done = false
	tutorial_done_t = 0.0
	if tutorial_mode and not tutorial_steps.is_empty():
		_begin_tutorial_step(0)
	else:
		tutorial_step = -1
	if hud != null:
		hud.show_tutorial_end(false)


# ---------------------------------------------------------------------------
# Frame loop
# ---------------------------------------------------------------------------

func _process(delta: float) -> void:
	_time += delta
	cursor_world = _touch_aim_world() if Touch.controls_active else get_global_mouse_position()
	if backdrop != null and is_instance_valid(backdrop) and camera != null and is_instance_valid(camera):
		backdrop.set_camera_x(camera.get_screen_center_position().x)


func _physics_process(delta: float) -> void:
	if _paused or tutorial_end != "" or engine == null or hero == null:
		return
	var dt := minf(delta, 0.05)
	engine.update(dt)
	_update_pedestals(dt)
	_update_dummies(dt)
	_update_hero_respawn(dt)
	_update_tutorial(dt)
	if hero_sprite != null:
		hero_sprite.position = hero.position
	if hero_anim != null:
		hero_anim.update(dt)


func _update_pedestals(delta: float) -> void:
	for p in pedestals:
		p["cooldown"] = maxf(0.0, float(p["cooldown"]) - delta)
		var dx := absf(hero.position.x - float(p["x"]))
		var near: bool = hero.is_targetable() and dx <= pedestal_range and absf(hero.position.y - float(p["y"])) <= 46.0
		p["in_range"] = near
		var cx := absf(cursor_world.x - float(p["x"]))
		var crystal_y := float(p["y"]) - 32.0
		p["hovered"] = cx <= 13.0 and (absf(cursor_world.y - crystal_y) <= 24.0 or absf(cursor_world.y - float(p["y"])) <= 12.0)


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
	hero.position = spawn_point
	hero.ground_y = spawn_point.y
	hero.knockback_velocity = Vector2.ZERO
	hero.jump_velocity = 0.0
	hero.on_ground = true
	hero.revive(rules.revive_hp_percent, "arena")
	hero.potions = clampi(potions_start, 0, rules.max_potions)
	hero.cooldowns.clear()
	ability_armed = false
	if hero_node != null:
		hero_node.snap_to(hero.position)
	if hero_sprite != null:
		hero_sprite.position = hero.position
	if hud != null:
		hud.show_toast("REVIVED AT SPAWN", UiKit.COLOR_GREEN, 1.6)


# ---------------------------------------------------------------------------
# Player controls (called by arena_hero.gd)
# ---------------------------------------------------------------------------

func is_paused() -> bool:
	return _paused


func control_move(delta: float, axis: float, jump: bool, crouch: bool) -> void:
	crouching = crouch
	if hero == null or not hero.is_targetable():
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
## real target (the hero for heal, the enemy group for volley and ice blast).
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


## Touch overlay: hidden and ignored while the pause menu or the tutorial end
## panel owns the input.
func touch_controls_blocked() -> bool:
	return _paused or tutorial_end != ""


func _build_aim() -> Dictionary:
	var center := hero.center()
	var to_cursor := cursor_world - center
	var dir := Vector2(float(hero.facing), 0.0)
	if to_cursor.length_squared() > 4.0:
		dir = to_cursor.normalized()
	return {"dir": dir, "point": cursor_world}


func control_primary(pressed_edge: bool) -> void:
	if hero == null or hero.downed:
		return
	if ability_armed:
		# Left click in ability aiming mode casts the ability at the cursor.
		if pressed_edge:
			var cast: Dictionary = engine.try_cast(hero, "ability1", _build_aim())
			if bool(cast.get("ok", false)):
				ability_armed = false
				_tut_ability_cast = true
			else:
				_toast_failure(cast)
		return
	var result: Dictionary = engine.try_cast(hero, "primary", _build_aim())
	if not bool(result.get("ok", false)) and pressed_edge:
		_toast_failure(result)


## R: arm or disarm the ability aiming mode. Cannot arm while the ability is on
## cooldown, short of mana, or while the hero cannot act.
func control_toggle_ability() -> void:
	if hero == null or hero.downed or engine == null:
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
	if hero == null or hero.downed:
		return false
	var result: Dictionary = engine.try_cast(hero, "ability1", _build_aim())
	if not bool(result.get("ok", false)):
		_toast_failure(result)
		return false
	ability_armed = false
	_tut_ability_cast = true
	return true


## Right mouse button (held): raises or lowers the stamina block. Blocking roots
## the hero, stops attacks and casts, and drains stamina until released.
func control_block(held: bool) -> void:
	if hero == null or engine == null:
		return
	if not held and not hero.is_blocking():
		return
	engine.set_block(hero, held)
	if hero.is_blocking():
		ability_armed = false


## Shift: a short dash toward the cursor. Spends stamina.
func control_dash() -> void:
	if hero == null or hero.downed or engine == null:
		return
	var result: Dictionary = engine.try_dash(hero, _build_aim())
	if not bool(result.get("ok", false)):
		_toast_failure(result)
	else:
		_tut_dash = true


func control_potion() -> void:
	if hero == null or hero.downed:
		return
	if hero.potions <= 0:
		hud.show_toast("NO POTIONS LEFT", UiKit.COLOR_RED, 1.3)
		return
	if hero.stats.hp >= hero.stats.max_hp() - 0.01:
		hud.show_toast("HP IS ALREADY FULL", UiKit.COLOR_MUTED, 1.2)
		return
	hero.potions -= 1
	Audio.play_sfx("potion")
	var info: Dictionary = hero.heal_percent(rules.potion_heal_percent, hero.id, "potion")
	hud.show_toast("POTION +%d HP" % int(roundf(float(info.get("amount", 0.0)))), UiKit.COLOR_GREEN, 1.4)


func control_interact() -> void:
	if hero == null or hero.downed:
		return
	var best: Dictionary = _pedestal_in_range()
	if best.is_empty():
		hud.show_toast("NO PEDESTAL IN RANGE", UiKit.COLOR_MUTED, 1.2)
		return
	if float(best["cooldown"]) > 0.0:
		hud.show_toast("PEDESTAL RECHARGING %.1fS" % float(best["cooldown"]), UiKit.COLOR_MUTED, 1.2)
		return
	var def: Dictionary = engine.buff_defs.get(str(best["buff_id"]), {})
	if def.is_empty():
		return
	hero.apply_buff(def, "pedestal")
	Audio.play_sfx("buff")
	best["cooldown"] = pedestal_cooldown_seconds
	_tut_interact = true


func _pedestal_in_range() -> Dictionary:
	var best: Dictionary = {}
	var best_dx := INF
	for p in pedestals:
		if not bool(p["in_range"]):
			continue
		var dx := absf(hero.position.x - float(p["x"]))
		if dx < best_dx:
			best_dx = dx
			best = p
	return best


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
	match type:
		"damage":
			# Tutorial: any damage on a non-hero target (a training dummy) counts as a hit.
			if tutorial_mode and target != null and target is Combatant and (target as Combatant).team != "hero":
				_tut_hit = true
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
		"death":
			if target != null and target is Combatant:
				for view in dummy_views:
					if view["c"] == target:
						view["respawn_in"] = float(view["def"].get("respawnSeconds", 4.0))
						view["winding"] = false
						view["windup"] = 0.0
						hud.show_toast("%s DOWN" % str(view["name"]).to_upper(), UiKit.COLOR_GOLD_LIGHT, 1.2)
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


func _event_color(ev: Dictionary) -> Color:
	var text := str(ev.get("color", ""))
	if text.is_empty():
		return UiKit.COLOR_CREAM
	return Color(text)


# ---------------------------------------------------------------------------
# Pause and navigation
# ---------------------------------------------------------------------------

func _unhandled_input(event: InputEvent) -> void:
	# The tutorial end panel owns input while it is open (its buttons take Enter
	# and Space; ESC does nothing there).
	if tutorial_end != "":
		return
	if event.is_action_pressed("pause") or (_paused and event.is_action_pressed("ui_cancel")):
		if _paused:
			_resume()
		else:
			_open_pause()
		get_viewport().set_input_as_handled()


func _open_pause() -> void:
	if _paused or tutorial_end != "":
		return
	_paused = true
	if hero_node != null:
		hero_node.active = false
	if hud != null:
		hud.show_pause(true)


## SETTINGS (pause menu or HUD button): pause the arena, then let the app
## open the full settings menu on top. BACK / ESC there returns to the pause
## menu with the arena still paused.
func _on_settings_pressed() -> void:
	if not _paused:
		_open_pause()
	navigate.emit("settings", {"overlay": true})


## SEND FEEDBACK (pause menu, 2026-12-23): keeps the arena paused and opens
## the feedback form over it. BACK / ESC on the form returns to the pause menu.
func _on_feedback_pressed() -> void:
	if not _paused:
		_open_pause()
	navigate.emit("feedback", {"overlay": true})


## App calls this when an overlay (settings / feedback) closes over the paused
## arena: the pause menu takes keyboard focus back.
func on_overlay_closed() -> void:
	if _paused and hud != null and is_instance_valid(hud) and hud.has_method("refocus_pause"):
		hud.call("refocus_pause")


## Compact facts for feedback and automatic error reports (App.feedback_context).
func feedback_state() -> Dictionary:
	return {
		"missionPhase": "arena",
		"arenaMode": "tutorial" if tutorial_mode else "arena",
		"arenaPaused": _paused,
		"arenaTime": snappedf(_time, 0.1),
		"tutorialStep": tutorial_step,
		"dummies": dummy_views.size(),
		"pedestals": pedestals.size(),
	}


func _resume() -> void:
	if not _paused:
		return
	_paused = false
	if hud != null:
		hud.show_pause(false)
	if hero_node != null:
		hero_node.active = true


func _reset_arena() -> void:
	_paused = false
	_build_simulation()
	_time = 0.0
	if hud != null:
		hud.show_pause(false)
		hud.show_toast("TUTORIAL RESTARTED" if tutorial_mode else "ARENA RESET", UiKit.COLOR_GOLD_LIGHT, 1.5)
	if hero_node != null:
		hero_node.active = true


func _exit_to_menu() -> void:
	navigate.emit("main_menu", {})


func _on_settings_changed() -> void:
	if camera != null and is_instance_valid(camera):
		camera.set_zoom_level(Settings.camera_zoom)
	if hud != null:
		hud.call("_refresh_hints")


# ---------------------------------------------------------------------------
# Optional tutorial
# ---------------------------------------------------------------------------

func _begin_tutorial_step(index: int) -> void:
	if tutorial_steps.is_empty():
		tutorial_step = -1
		return
	tutorial_step = clampi(index, 0, tutorial_steps.size() - 1)
	tutorial_step_done = false
	tutorial_done_t = 0.0
	_tut_start_x = hero.position.x if hero != null else spawn_point.x
	_tut_air = false
	_tut_hit = false
	_tut_ability_cast = false
	_tut_dash = false
	_tut_interact = false
	_tut_block_hold = 0.0


func _update_tutorial(delta: float) -> void:
	if not tutorial_mode or tutorial_end != "" or tutorial_steps.is_empty():
		return
	if tutorial_step < 0 or tutorial_step >= tutorial_steps.size():
		return
	# A jump can start and land between two checks: remember any air time.
	if not hero.on_ground:
		_tut_air = true
	if not tutorial_step_done:
		if _tutorial_goal_met(tutorial_steps[tutorial_step], delta):
			tutorial_step_done = true
			tutorial_done_t = maxf(0.15, float(tutorial_data.get("stepDoneSeconds", 0.9)))
		return
	tutorial_done_t -= delta
	if tutorial_done_t > 0.0:
		return
	if tutorial_step + 1 < tutorial_steps.size():
		_begin_tutorial_step(tutorial_step + 1)
	else:
		_finish_tutorial("complete")


## True when the hero has shown the action the step asks for.
func _tutorial_goal_met(step: Dictionary, delta: float = 0.0) -> bool:
	match str(step.get("goal", "")):
		"move":
			return absf(hero.position.x - _tut_start_x) >= float(step.get("amount", 100.0))
		"jump":
			return _tut_air
		"attack":
			return _tut_hit
		"ability":
			return _tut_ability_cast
		"block":
			if hero.is_blocking():
				_tut_block_hold += delta
			return _tut_block_hold >= float(step.get("seconds", 0.5))
		"dash":
			return _tut_dash
		"interact":
			return _tut_interact
	return false


## kind: "complete" (all steps done) or "skipped" (SKIP TUTORIAL pressed).
## The arena freezes and the HUD shows the tutorial end panel.
func _finish_tutorial(kind: String) -> void:
	if not tutorial_mode or tutorial_end != "":
		return
	tutorial_end = kind
	tutorial_step_done = false
	ability_armed = false
	crouching = false
	if hero_node != null:
		hero_node.active = false
	if hud != null:
		hud.show_tutorial_end(true)


func _tutorial_skip() -> void:
	if not tutorial_mode or tutorial_end != "":
		return
	_finish_tutorial("skipped")


## REPLAY TUTORIAL on the end panel: fresh arena, back to step 1.
func _tutorial_replay() -> void:
	if not tutorial_mode:
		return
	_paused = false
	_build_simulation()
	_time = 0.0
	if hud != null:
		hud.show_pause(false)
		hud.show_toast("TUTORIAL RESTARTED", UiKit.COLOR_GOLD_LIGHT, 1.4)
	if hero_node != null:
		hero_node.active = true


## PLAY MISSION 1 on the end panel: hero select in solo mode.
func _tutorial_play_mission() -> void:
	if not tutorial_mode:
		return
	navigate.emit("character_select", {"mode": "solo"})


# ---------------------------------------------------------------------------
# Read-only helpers for HUD and tests
# ---------------------------------------------------------------------------

func is_tutorial() -> bool:
	return tutorial_mode


## HUD title: empty in arena mode (the HUD falls back to its own label).
func hud_title() -> String:
	if tutorial_mode:
		return "%s - %s" % [str(tutorial_data.get("title", "TUTORIAL")).to_upper(), str(tutorial_data.get("subtitle", "TRAINING GROUNDS")).to_upper()]
	return ""


func hud_subtitle() -> String:
	if tutorial_mode:
		return str(tutorial_data.get("subtitle", "TRAINING GROUNDS")).to_upper()
	return "ARENA FLOOR 1"


func hud_reset_label() -> String:
	return "RESTART TUTORIAL" if tutorial_mode else "RESET ARENA"


func hud_exit_label() -> String:
	return "LEAVE TUTORIAL" if tutorial_mode else "RETURN TO MENU"


## Touch wording of the tutorial steps (no keys and no cursor on a phone or
## tablet): the stick and the button labels take the place of the keys.
const TOUCH_STEP_TEXT := {
	"move": "HOLD THE STICK LEFT OR RIGHT TO WALK ACROSS THE TRAINING GROUND.",
	"jump": "PRESS JUMP TO JUMP. A JUMP CLEARS LOGS AND BARRICADES ON THE ROAD.",
	"attack": "WALK TO A TRAINING DUMMY AND PRESS ATTACK. YOUR HERO AIMS AT THE NEAREST ENEMY IN FRONT.",
	"ability": "PRESS ABILITY TO READY YOUR HERO ABILITY, THEN ATTACK TO CAST IT.",
	"block": "HOLD BLOCK TO BLOCK. BLOCKING STOPS ATTACKS AND DRAINS STAMINA.",
	"dash": "PRESS DASH TO DASH FORWARD. A DASH SPENDS STAMINA.",
	"interact": "WALK TO A GLOWING PEDESTAL AND PRESS USE TO TAKE ITS BUFF.",
}


## Fills {action} placeholders with the current key / button names. On a phone
## or tablet the step text names the touch controls instead of keys and cursor.
func _tutorial_text(raw: String, step_id: String = "") -> String:
	if Touch.controls_active:
		if TOUCH_STEP_TEXT.has(step_id):
			return str(TOUCH_STEP_TEXT[step_id])
		return raw
	var out := raw
	for action_id in ["move_left", "move_right", "jump", "crouch", "primary_attack", "use_ability", "block", "dash", "use_potion", "interact", "revive", "pause"]:
		out = out.replace("{%s}" % action_id, Settings.binding_label(action_id))
	return out


## Tutorial state for the HUD guide card, end panel and debug tools. Empty
## object outside tutorial mode.
func hud_tutorial_state() -> Dictionary:
	if not tutorial_mode:
		return {}
	var active := not tutorial_steps.is_empty() and tutorial_step >= 0 and tutorial_step < tutorial_steps.size() and tutorial_end == ""
	var step: Dictionary = tutorial_steps[tutorial_step] if active else {}
	var end_title := ""
	var end_text := ""
	if tutorial_end == "complete":
		end_title = str(tutorial_data.get("completeTitle", "TUTORIAL COMPLETE")).to_upper()
		end_text = _tutorial_text(str(tutorial_data.get("completeText", ""))).to_upper()
	elif tutorial_end == "skipped":
		end_title = "TUTORIAL SKIPPED"
		end_text = "YOU CAN START THE TUTORIAL AGAIN FROM THE MAIN MENU."
	return {
		"active": true,
		"step": (tutorial_step + 1) if active else 0,
		"total": tutorial_steps.size(),
		"id": str(step.get("id", "")),
		"goal": str(step.get("goal", "")),
		"title": str(step.get("title", "")).to_upper(),
		"text": _tutorial_text(str(step.get("text", "")), str(step.get("id", ""))).to_upper(),
		"done": tutorial_step_done and tutorial_end == "",
		"end": tutorial_end,
		"endTitle": end_title,
		"endText": end_text,
		"subtitle": str(tutorial_data.get("subtitle", "TRAINING GROUNDS")).to_upper(),
	}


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
			"winding": bool(view["winding"]),
			"windup": snappedf(float(view["windup"]), 0.01),
			"face": int(view["face"]),
			"hitsTaken": c.hits_taken,
			"lastDamageTaken": snappedf(c.last_damage_taken, 0.01),
			"buffs": c.buffs_debug(),
			"status": c.status_summary(),
			"moveSpeed": snappedf(c.stats.move_speed(), 0.01),
		})

	var pedestal_states: Array = []
	for p in pedestals:
		pedestal_states.append({
			"buffId": str(p["buff_id"]),
			"name": str(p["name"]),
			"x": p["x"],
			"y": p["y"],
			"color": (p["color"] as Color).to_html(false),
			"cooldown": snappedf(float(p["cooldown"]), 0.01),
			"inRange": bool(p["in_range"]),
			"hovered": bool(p["hovered"]),
		})

	var labels := {}
	for action_id in ["move_left", "move_right", "jump", "crouch", "primary_attack", "use_ability", "block", "dash", "use_potion", "interact", "pause"]:
		labels[action_id] = Settings.binding_label(action_id)
	var focus_owner := get_viewport().gui_get_focus_owner()
	var focused := ""
	if focus_owner is Button:
		focused = (focus_owner as Button).text
	var buff_defs: Array = []
	for buff_id in engine.buff_defs:
		var bdef: Dictionary = engine.buff_defs[buff_id]
		buff_defs.append({
			"id": buff_id,
			"name": str(bdef.get("name", "")),
			"durationSeconds": float(bdef.get("durationSeconds", 0.0)),
			"modifiers": bdef.get("modifiers", {}),
			"color": str(bdef.get("color", "")),
		})
	return {
		"arena": {
			"width": arena_width, "height": arena_height, "groundY": ground_y,
			"spawnX": spawn_point.x, "spawnY": spawn_point.y,
			"heroRespawnSeconds": hero_respawn_seconds, "potionsStart": potions_start,
			"pedestalRange": pedestal_range, "pedestalCooldownSeconds": pedestal_cooldown_seconds,
			"paused": _paused, "time": snappedf(_time, 0.01),
		},
		"heroId": hero_id,
		"heroName": hero_name,
		"cursor": {"x": snappedf(cursor_world.x, 0.1), "y": snappedf(cursor_world.y, 0.1)},
		"camera": {
			"x": snappedf(camera.get_screen_center_position().x, 0.1) if camera != null else 320.0,
			"y": snappedf(camera.get_screen_center_position().y, 0.1) if camera != null else 180.0,
			"zoom": camera.zoom_level if camera != null else 1.0,
		},
		"hero": hero_dbg,
		"slots": slots,
		"dummies": dummy_states,
		"pedestals": pedestal_states,
		"buffDefs": buff_defs,
		"projectiles": engine.projectiles.size(),
		"areas": engine.areas.size(),
		"casts": engine.casts.size(),
		"recentEvents": _recent_events.duplicate(true),
		"eventCount": engine.events.size(),
		"placeholderArt": true,
		"heroSprite": hero_sprite.get_state() if hero_sprite != null else {"loaded": false},
		"heroAnim": hero_anim.get_state() if hero_anim != null else {},
		"focused": focused,
		"hud": hud.get_debug_state() if hud != null and is_instance_valid(hud) else {},
		"bindings": labels,
		"tutorialMode": tutorial_mode,
		"tutorial": hud_tutorial_state(),
		"ruleValues": {
			"critMultiplier": rules.crit_multiplier, "minDamage": rules.min_damage,
			"maxDefenseReduction": rules.max_defense_reduction, "maxDamageReduction": rules.max_damage_reduction,
			"freezeImmunitySeconds": rules.freeze_immunity_seconds,
			"potionHealPercent": rules.potion_heal_percent, "reviveHpPercent": rules.revive_hp_percent,
			"maxPotions": rules.max_potions,
		},
		"dataSource": {
			"heroes": HeroData.HEROES_PATH, "training": HeroData.TRAINING_PATH,
			"buffs": HeroData.BUFFS_PATH, "balance": HeroData.BALANCE_PATH,
		},
		"singleAbility": true,
	}
