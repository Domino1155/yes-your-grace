class_name PlaceholderHero
extends CharacterBody2D

## Phase 1 placeholder hero ("the Knight").
## Responsive run-and-gun movement: quick ground acceleration, run / idle /
## jump / fall / crouch / aim-up states, variable-height jump, coyote time,
## jump buffering, crouch under low gaps, and crouch + jump to drop through
## one-way wooden platforms. Every input is read through logical actions
## (move_left, move_right, jump, crouch, aim_up, primary_attack, use_ability,
## use_potion, revive, interact) - no raw key codes in this script.
##
## The sprite is procedural placeholder pixel art drawn on a child "Visual"
## node that is snapped to whole pixels. Final squad sprites come later.

signal action_triggered(label: String)

const RUN_SPEED := 160.0
const CROUCH_SPEED := 72.0
const AIM_SPEED_FACTOR := 0.55
const GROUND_ACCEL := 1500.0
const GROUND_DECEL := 1900.0
const AIR_ACCEL := 1150.0
const AIR_DECEL := 500.0
const GRAVITY := 1150.0
const MAX_FALL_SPEED := 460.0
const JUMP_VELOCITY := -360.0
const JUMP_CUT_VELOCITY := -110.0
const COYOTE_TIME := 0.10
const JUMP_BUFFER_TIME := 0.12
const DROP_TIME := 0.24

const STAND_SIZE := Vector2(20, 42)
const CROUCH_SIZE := Vector2(20, 28)

const COLLISION_LAYER_HERO := 4
## Press edges are captured from input events so very short taps between two
## physics frames are never lost.
const EDGE_ACTIONS := ["jump", "primary_attack", "use_ability", "use_potion", "revive", "interact", "aim_up", "crouch"]
const LAYER_ONE_WAY := 2
const MASK_WORLD := 3

# Placeholder knight palette.
const C_OUTLINE := Color("08101c")
const C_STEEL := Color("6b7f99")
const C_STEEL_HI := Color("a9b8c9")
const C_STEEL_LO := Color("3d4e68")
const C_STEEL_BRIGHT := Color("d5e0ea")
const C_CRIMSON := Color("b02a3a")
const C_CRIMSON_HI := Color("e2505c")
const C_CRIMSON_LO := Color("7c1c2a")
const C_TROUSER := Color("2b3a58")
const C_TROUSER_HI := Color("465b80")
const C_LEATHER := Color("5a3a28")
const C_LEATHER_HI := Color("8a5f3f")
const C_LEATHER_LO := Color("3b271d")
const C_GOLD := Color("e2b85b")
const C_GOLD_HI := Color("ffe6a8")
const C_SKIN := Color("e6b58a")
const C_SPARK := Color("7de08f")
const C_SPARK_HI := Color("d6ffe2")
const C_ARC := Color("ffe6a8")
const C_ARC_HI := Color("fffaf0")

# Collision layers: 1 = solid world, 2 = one-way platforms, 4 = heroes.
var hero_id := "placeholder"
var hero_name := "Knight"
var facing := 1
var state := "idle"
var active := true
var crouching := false
var aiming_up := false
var spawn_point := Vector2.ZERO
var level_bounds := Rect2(10, 0, 1900, 360)
var fall_reset_y := 430.0

var jumps := 0
var falls := 0
var actions_used := 0
var last_action := ""
var last_action_age := 999.0

var _time := 0.0
var _anim_time := 0.0
var _coyote := 0.0
var _jump_buffer := 0.0
var _jumping := false
var _drop_timer := 0.0
var _attack_anim := 0.0
var _ability_anim := 0.0
var _potion_anim := 0.0
var _interact_anim := 0.0
var _revive_anim := 0.0
var _shape: CollisionShape2D
var _rect: RectangleShape2D
var _visual: Node2D
var _edges: Dictionary = {}


func _ready() -> void:
	collision_layer = COLLISION_LAYER_HERO
	collision_mask = MASK_WORLD
	floor_snap_length = 4.0
	floor_stop_on_slope = true
	floor_max_angle = deg_to_rad(46.0)
	motion_mode = CharacterBody2D.MOTION_MODE_GROUNDED
	up_direction = Vector2.UP

	_rect = RectangleShape2D.new()
	_rect.size = STAND_SIZE
	_shape = CollisionShape2D.new()
	_shape.shape = _rect
	_shape.position = Vector2(0, -STAND_SIZE.y * 0.5)
	add_child(_shape)

	_visual = Node2D.new()
	_visual.name = "Visual"
	add_child(_visual)
	_visual.draw.connect(_draw_hero)
	_visual.queue_redraw()


func setup(id: String, display_name: String, start: Vector2) -> void:
	hero_id = id
	hero_name = display_name
	spawn_point = start
	global_position = start
	reset_motion()


func set_active(enabled: bool) -> void:
	active = enabled
	set_physics_process(enabled)
	_edges.clear()
	if not enabled:
		velocity = Vector2.ZERO
		_jumping = false
	else:
		_visual.queue_redraw()


func _input(event: InputEvent) -> void:
	if not active:
		return
	for action_id in EDGE_ACTIONS:
		if event.is_action_pressed(action_id):
			_edges[action_id] = true


func _consume_edge(action_id: String) -> bool:
	if bool(_edges.get(action_id, false)):
		_edges[action_id] = false
		return true
	return false


func respawn() -> void:
	global_position = spawn_point
	reset_motion()


func reset_motion() -> void:
	velocity = Vector2.ZERO
	crouching = false
	_set_shape(false)
	_jumping = false
	_coyote = 0.0
	_jump_buffer = 0.0
	_drop_timer = 0.0
	set_collision_mask_value(2, true)
	_visual.position = global_position.round() - global_position


func _set_shape(want_crouch: bool) -> void:
	var new_size := CROUCH_SIZE if want_crouch else STAND_SIZE
	_rect.size = new_size
	_shape.position = Vector2(0, -new_size.y * 0.5)


func _set_crouching(value: bool) -> void:
	crouching = value
	_set_shape(value)


func _can_stand() -> bool:
	_set_shape(false)
	var blocked := test_move(global_transform, Vector2(0.0, -1.0))
	if blocked:
		_set_shape(true)
	return not blocked


func _on_one_way_platform() -> bool:
	var space := get_world_2d().direct_space_state
	if space == null:
		return false
	var query := PhysicsRayQueryParameters2D.create(
		global_position + Vector2(0, -3),
		global_position + Vector2(0, 6),
		LAYER_ONE_WAY
	)
	query.exclude = [get_rid()]
	var hit := space.intersect_ray(query)
	if hit.is_empty():
		return false
	var collider: Object = hit.get("collider")
	return collider != null and collider.has_meta("one_way")


func _drop_through() -> void:
	_drop_timer = DROP_TIME
	set_collision_mask_value(2, false)
	velocity.y = 70.0
	_jumping = false


func _physics_process(delta: float) -> void:
	var dt := minf(delta, 1.0 / 30.0)
	_time += dt
	_anim_time += dt
	_tick_anim_timers(dt)

	if not active:
		_visual.position = global_position.round() - global_position
		return

	var on_floor := is_on_floor()
	if on_floor:
		_coyote = COYOTE_TIME
	else:
		_coyote = maxf(0.0, _coyote - dt)
	if _jump_buffer > 0.0:
		_jump_buffer -= dt
	if _drop_timer > 0.0:
		_drop_timer -= dt
		if _drop_timer <= 0.0:
			set_collision_mask_value(2, true)

	# --- Crouch / aim state (logical actions only) ---
	aiming_up = Input.is_action_pressed("aim_up")
	var want_crouch := Input.is_action_pressed("crouch") and not aiming_up and on_floor
	if want_crouch and not crouching:
		_set_crouching(true)
	elif crouching and not want_crouch:
		if not on_floor or _can_stand():
			_set_crouching(false)

	# --- Horizontal movement ---
	var move_axis := Input.get_axis("move_left", "move_right")
	if absf(move_axis) > 0.01:
		facing = 1 if move_axis > 0.0 else -1
	var speed := RUN_SPEED
	if crouching:
		speed = CROUCH_SPEED
	elif aiming_up and on_floor:
		speed *= AIM_SPEED_FACTOR
	var accel := GROUND_ACCEL if on_floor else AIR_ACCEL
	var decel := GROUND_DECEL if on_floor else AIR_DECEL
	if absf(move_axis) > 0.01:
		velocity.x = move_toward(velocity.x, move_axis * speed, accel * dt)
	else:
		velocity.x = move_toward(velocity.x, 0.0, decel * dt)

	# --- Jump: buffered input + coyote time + variable height ---
	if _consume_edge("jump"):
		_jump_buffer = JUMP_BUFFER_TIME
	if _jump_buffer > 0.0 and _coyote > 0.0:
		if crouching and _on_one_way_platform():
			_drop_through()
			_jump_buffer = 0.0
		elif crouching and not _can_stand():
			# Low ceiling above: stay crouched, do not jump.
			_jump_buffer = 0.0
		else:
			if crouching:
				_set_crouching(false)
			velocity.y = JUMP_VELOCITY
			_coyote = 0.0
			_jump_buffer = 0.0
			_jumping = true
			jumps += 1

	if _jumping and velocity.y < 0.0 and not Input.is_action_pressed("jump"):
		if velocity.y < JUMP_CUT_VELOCITY:
			velocity.y = JUMP_CUT_VELOCITY
		_jumping = false
	if velocity.y >= 0.0:
		_jumping = false

	# --- Gravity ---
	if not on_floor:
		velocity.y = minf(velocity.y + GRAVITY * dt, MAX_FALL_SPEED)
	elif velocity.y > 0.0:
		velocity.y = 0.0

	move_and_slide()

	# --- Level bounds and fall recovery ---
	global_position.x = clampf(global_position.x, level_bounds.position.x, level_bounds.end.x)
	if global_position.y > fall_reset_y:
		falls += 1
		respawn()

	# --- Action feedback (no combat yet; Phase 2 adds effects) ---
	_check_action("primary_attack", "PRIMARY ATTACK", 0.22)
	_check_action("use_ability", "USE ABILITY", 0.32)
	_check_action("use_potion", "USE POTION", 0.45)
	_check_action("revive", "REVIVE", 0.35)
	_check_action("interact", "INTERACT", 0.25)
	if _consume_edge("aim_up"):
		_emit_action("AIM UP")
	if _consume_edge("crouch"):
		_emit_action("CROUCH")

	# --- State for HUD, camera and tests ---
	if not is_on_floor():
		state = "jump" if velocity.y < -8.0 else "fall"
	elif crouching:
		state = "crouch"
	elif absf(velocity.x) > 14.0:
		state = "run"
	else:
		state = "idle"

	_visual.position = global_position.round() - global_position
	_visual.queue_redraw()


func _tick_anim_timers(dt: float) -> void:
	last_action_age += dt
	_attack_anim = maxf(0.0, _attack_anim - dt)
	_ability_anim = maxf(0.0, _ability_anim - dt)
	_potion_anim = maxf(0.0, _potion_anim - dt)
	_interact_anim = maxf(0.0, _interact_anim - dt)
	_revive_anim = maxf(0.0, _revive_anim - dt)


func _check_action(action_id: String, label: String, anim_time: float) -> void:
	if not _consume_edge(action_id):
		return
	match action_id:
		"primary_attack":
			_attack_anim = anim_time
		"use_ability":
			_ability_anim = anim_time
		"use_potion":
			_potion_anim = anim_time
		"revive":
			_revive_anim = anim_time
		"interact":
			_interact_anim = anim_time
	_emit_action(label)


func _emit_action(label: String) -> void:
	last_action = label
	last_action_age = 0.0
	actions_used += 1
	action_triggered.emit(label)


func debug_state() -> Dictionary:
	return {
		"position": {"x": global_position.x, "y": global_position.y},
		"velocity": {"x": velocity.x, "y": velocity.y},
		"facing": facing,
		"state": state,
		"crouching": crouching,
		"aimingUp": aiming_up,
		"onFloor": is_on_floor(),
		"active": active,
		"jumps": jumps,
		"falls": falls,
		"actionsUsed": actions_used,
		"lastAction": last_action,
		"lastActionAge": last_action_age,
		"heroId": hero_id,
		"heroName": hero_name,
	}


# ---------------------------------------------------------------------------
# Placeholder pixel-art knight (procedural; final sprites arrive later)
# ---------------------------------------------------------------------------

func _draw_hero() -> void:
	if _visual == null:
		return
	var ci: CanvasItem = _visual
	var f := 1 if facing >= 0 else -1
	var r := func(x: float, y: float, w: float, h: float, col: Color) -> void:
		var sx: float = x if f > 0 else -x - w
		ci.draw_rect(Rect2(sx, y, w, h), col)

	# --- Action glow layers behind the hero ---
	if _ability_anim > 0.0:
		var a := clampf(_ability_anim / 0.32, 0.0, 1.0)
		ci.draw_rect(Rect2(-22, -44, 44, 44), Color(0.89, 0.72, 0.36, 0.10 * a))
		ci.draw_rect(Rect2(-14, -52, 28, 52), Color(0.89, 0.72, 0.36, 0.08 * a))
	if _potion_anim > 0.0:
		var a := clampf(_potion_anim / 0.45, 0.0, 1.0)
		ci.draw_rect(Rect2(-18, -50, 36, 34), Color(0.49, 0.88, 0.56, 0.10 * a))

	# --- Scarf trail (behind the body) ---
	var moving_fast := absf(velocity.x) > 60.0 or not is_on_floor()
	if moving_fast:
		r.call(-13, -33, 4, 3, C_CRIMSON)
		r.call(-16, -31, 4, 2, C_CRIMSON_LO)
		r.call(-18, -33, 2, 2, C_CRIMSON_LO)
	else:
		r.call(-11, -33, 3, 3, C_CRIMSON)

	if crouching:
		_draw_crouch(r)
	elif _attack_anim > 0.0:
		_draw_body(r, 0, 0, false)
		_draw_attack(r)
	elif aiming_up:
		_draw_body(r, 0, 0, false)
		_draw_aim_up(r)
	elif state == "jump":
		_draw_body(r, -1, 0, false)
		_draw_jump(r, true)
	elif state == "fall":
		_draw_body(r, 0, 0, false)
		_draw_jump(r, false)
	elif state == "run":
		_draw_body(r, 0, 0, true)
		_draw_idle_sword(r)
	else:
		var bob := 1 if int(_time * 2.2) % 2 == 0 else 0
		_draw_body(r, 0, bob, false)
		_draw_idle_sword(r)

	# --- Action overlays in front ---
	if _ability_anim > 0.0:
		_draw_sparkle(r, 10, -42, C_GOLD_HI, 1.0)
		_draw_sparkle(r, 15, -34, C_GOLD, 0.9)
		_draw_sparkle(r, 5, -50, C_GOLD_HI, 0.8)
	if _potion_anim > 0.0:
		_draw_sparkle(r, -8, -46, C_SPARK, 1.0)
		_draw_sparkle(r, 8, -42, C_SPARK_HI, 0.9)
		_draw_sparkle(r, 1, -52, C_SPARK, 0.8)
	if _interact_anim > 0.0:
		r.call(12, -34, 2, 6, C_GOLD_HI)
		r.call(12, -27, 2, 2, C_GOLD_HI)
	if _revive_anim > 0.0:
		r.call(11, -36, 2, 8, C_SPARK_HI)
		r.call(8, -33, 8, 2, C_SPARK_HI)


func _draw_body(r: Callable, dx: float, bob: float, running: bool) -> void:
	# Silhouette backing (dark outline).
	r.call(-8 + dx, -6, 16, 6, C_OUTLINE)
	r.call(-7 + dx, -16, 14, 11, C_OUTLINE)
	r.call(-11 + dx, -33 + bob, 22, 18, C_OUTLINE)
	r.call(-7 + dx, -42 + bob, 14, 11, C_OUTLINE)
	r.call(-8 + dx, -47 + bob, 5, 7, C_OUTLINE)

	# Legs.
	if running:
		var phase := int(_anim_time * 11.0) % 4
		var front_dx: float = [3.0, 1.0, -3.0, -1.0][phase]
		var back_dx: float = [-3.0, -1.0, 3.0, 1.0][phase]
		var front_lift: float = [0.0, 1.0, 2.0, 1.0][phase]
		var back_lift: float = [2.0, 1.0, 0.0, 1.0][phase]
		r.call(-5 + back_dx, -15, 4, 9 - back_lift, C_TROUSER)
		r.call(-5 + back_dx, -15, 4, 1, C_TROUSER_HI)
		r.call(-6 + back_dx, -6 - back_lift, 6, 5, C_LEATHER)
		r.call(-6 + back_dx, -6 - back_lift, 6, 1, C_LEATHER_HI)
		r.call(1 + front_dx, -15, 4, 9 - front_lift, C_TROUSER)
		r.call(1 + front_dx, -15, 4, 1, C_TROUSER_HI)
		r.call(1 + front_dx, -6 - front_lift, 6, 5, C_LEATHER)
		r.call(1 + front_dx, -6 - front_lift, 6, 1, C_LEATHER_HI)
	else:
		r.call(-5, -15, 4, 9, C_TROUSER)
		r.call(-5, -15, 4, 1, C_TROUSER_HI)
		r.call(-6, -6, 6, 6, C_LEATHER)
		r.call(-6, -6, 6, 1, C_LEATHER_HI)
		r.call(1, -15, 4, 9, C_TROUSER)
		r.call(1, -15, 4, 1, C_TROUSER_HI)
		r.call(1, -6, 6, 6, C_LEATHER)
		r.call(1, -6, 6, 1, C_LEATHER_HI)

	# Tabard hanging between the legs and cuirass.
	r.call(-2, -17, 4, 10, C_CRIMSON)
	r.call(-2, -17, 1, 10, C_CRIMSON_HI)
	r.call(-6, -31 + bob, 12, 15, C_STEEL)
	r.call(-6, -31 + bob, 12, 2, C_STEEL_HI)
	r.call(-6, -19 + bob, 12, 3, C_STEEL_LO)
	r.call(4, -29 + bob, 2, 10, C_STEEL_LO)
	# Gold chest cross.
	r.call(-1, -28 + bob, 2, 7, C_GOLD)
	r.call(-3, -26 + bob, 6, 2, C_GOLD)
	# Belt and buckle.
	r.call(-6, -18 + bob, 12, 3, C_LEATHER_LO)
	r.call(-2, -18 + bob, 4, 3, C_GOLD)
	r.call(-1, -17 + bob, 2, 1, C_GOLD_HI)

	# Arms and pauldrons.
	r.call(-10, -29 + bob, 3, 9, C_STEEL_LO)
	r.call(7, -29 + bob, 3, 9, C_STEEL_LO)
	r.call(-10, -21 + bob, 3, 3, C_STEEL_HI)
	r.call(7, -21 + bob, 3, 3, C_STEEL_HI)
	r.call(-11, -33 + bob, 5, 5, C_STEEL)
	r.call(-11, -33 + bob, 5, 2, C_STEEL_HI)
	r.call(6, -33 + bob, 5, 5, C_STEEL)
	r.call(6, -33 + bob, 5, 2, C_STEEL_HI)

	# Helmet, visor, face and crimson plume.
	r.call(-6, -42 + bob, 12, 10, C_STEEL)
	r.call(-6, -42 + bob, 12, 2, C_STEEL_HI)
	r.call(4, -40 + bob, 2, 7, C_STEEL_LO)
	r.call(-2, -36 + bob, 7, 2, C_OUTLINE)
	r.call(-1, -34 + bob, 5, 2, C_SKIN)
	r.call(-7, -45 + bob, 3, 7, C_CRIMSON)
	r.call(-6, -47 + bob, 4, 3, C_CRIMSON_HI)
	r.call(-2, -46 + bob, 4, 2, C_CRIMSON)


func _draw_idle_sword(r: Callable) -> void:
	# Sword held low at the front side.
	r.call(10, -18, 3, 14, C_STEEL_HI)
	r.call(10, -18, 1, 14, C_STEEL_BRIGHT)
	r.call(12, -5, 2, 2, C_STEEL_BRIGHT)
	r.call(8, -20, 8, 2, C_GOLD)
	r.call(10, -23, 2, 4, C_LEATHER_LO)
	r.call(8, -22, 3, 3, C_STEEL)


func _draw_aim_up(r: Callable) -> void:
	# Front arm and sword raised straight up.
	r.call(7, -39, 3, 10, C_STEEL_LO)
	r.call(7, -40, 3, 2, C_STEEL_HI)
	r.call(8, -55, 3, 15, C_STEEL_HI)
	r.call(8, -55, 1, 15, C_STEEL_BRIGHT)
	r.call(9, -57, 2, 2, C_STEEL_BRIGHT)
	r.call(6, -41, 7, 2, C_GOLD)
	r.call(8, -39, 2, 2, C_LEATHER_LO)


func _draw_jump(r: Callable, rising: bool) -> void:
	if rising:
		# Tucked legs, sword raised.
		r.call(-6, -14, 5, 6, C_TROUSER)
		r.call(-8, -10, 6, 4, C_LEATHER)
		r.call(-8, -10, 6, 1, C_LEATHER_HI)
		r.call(2, -15, 5, 7, C_TROUSER)
		r.call(2, -10, 6, 4, C_LEATHER)
		r.call(2, -10, 6, 1, C_LEATHER_HI)
		r.call(7, -39, 3, 9, C_STEEL_LO)
		r.call(8, -54, 3, 15, C_STEEL_HI)
		r.call(8, -54, 1, 15, C_STEEL_BRIGHT)
		r.call(9, -56, 2, 2, C_STEEL_BRIGHT)
		r.call(6, -40, 7, 2, C_GOLD)
	else:
		# Spread legs, sword out to the front.
		r.call(-8, -14, 5, 8, C_TROUSER)
		r.call(-10, -8, 6, 5, C_LEATHER)
		r.call(-10, -8, 6, 1, C_LEATHER_HI)
		r.call(3, -14, 5, 8, C_TROUSER)
		r.call(3, -8, 6, 5, C_LEATHER)
		r.call(3, -8, 6, 1, C_LEATHER_HI)
		r.call(7, -31, 4, 3, C_STEEL_LO)
		r.call(10, -30, 3, 12, C_STEEL_HI)
		r.call(10, -30, 1, 12, C_STEEL_BRIGHT)
		r.call(11, -18, 2, 2, C_STEEL_BRIGHT)
		r.call(8, -32, 7, 2, C_GOLD)


func _draw_attack(r: Callable) -> void:
	var p := 1.0 - clampf(_attack_anim / 0.22, 0.0, 1.0)
	if p < 0.34:
		# Wind-up: blade raised diagonally.
		r.call(7, -42, 4, 3, C_STEEL_LO)
		r.call(10, -48, 3, 12, C_STEEL_HI)
		r.call(12, -38, 3, 6, C_STEEL_HI)
		r.call(10, -48, 1, 10, C_STEEL_BRIGHT)
		r.call(9, -50, 2, 2, C_STEEL_BRIGHT)
		r.call(8, -42, 7, 2, C_GOLD)
	elif p < 0.67:
		# Strike: horizontal extension with a slash arc.
		r.call(7, -31, 5, 4, C_STEEL_LO)
		r.call(11, -29, 14, 3, C_STEEL_HI)
		r.call(11, -29, 14, 1, C_STEEL_BRIGHT)
		r.call(25, -30, 2, 2, C_STEEL_BRIGHT)
		r.call(8, -31, 2, 7, C_GOLD)
		r.call(13, -38, 2, 2, C_ARC)
		r.call(17, -36, 2, 2, C_ARC)
		r.call(20, -33, 2, 2, C_ARC_HI)
		r.call(22, -28, 2, 3, Color(C_ARC, 0.85))
		r.call(20, -23, 2, 2, C_ARC)
		r.call(16, -20, 2, 2, C_ARC)
	else:
		# Follow-through: blade swung down-forward.
		r.call(7, -29, 4, 3, C_STEEL_LO)
		r.call(11, -20, 3, 11, C_STEEL_HI)
		r.call(13, -13, 3, 6, C_STEEL_HI)
		r.call(11, -20, 1, 10, C_STEEL_BRIGHT)
		r.call(14, -9, 2, 2, C_STEEL_BRIGHT)
		r.call(9, -22, 7, 2, C_GOLD)
		r.call(13, -38, 2, 2, Color(C_ARC, 0.6))
		r.call(18, -32, 2, 2, Color(C_ARC, 0.4))


func _draw_crouch(r: Callable) -> void:
	# Outline backing.
	r.call(-8, -5, 16, 5, C_OUTLINE)
	r.call(-8, -12, 16, 8, C_OUTLINE)
	r.call(-11, -22, 22, 13, C_OUTLINE)
	r.call(-7, -30, 14, 11, C_OUTLINE)
	r.call(-8, -35, 5, 7, C_OUTLINE)
	# Boots and folded knees.
	r.call(-8, -5, 8, 5, C_LEATHER)
	r.call(-8, -5, 8, 1, C_LEATHER_HI)
	r.call(1, -5, 8, 5, C_LEATHER)
	r.call(1, -5, 8, 1, C_LEATHER_HI)
	r.call(-6, -11, 5, 6, C_TROUSER)
	r.call(1, -11, 5, 6, C_TROUSER)
	r.call(-6, -11, 5, 1, C_TROUSER_HI)
	r.call(1, -11, 5, 1, C_TROUSER_HI)
	# Tabard, cuirass and belt.
	r.call(-2, -10, 4, 6, C_CRIMSON)
	r.call(-2, -10, 1, 6, C_CRIMSON_HI)
	r.call(-7, -20, 14, 11, C_STEEL)
	r.call(-7, -20, 14, 2, C_STEEL_HI)
	r.call(-7, -11, 14, 2, C_STEEL_LO)
	r.call(-1, -18, 2, 6, C_GOLD)
	r.call(-3, -16, 6, 2, C_GOLD)
	r.call(-7, -11, 14, 1, C_LEATHER_LO)
	# Arms and pauldrons.
	r.call(-10, -20, 3, 7, C_STEEL_LO)
	r.call(7, -20, 3, 7, C_STEEL_LO)
	r.call(-10, -14, 3, 2, C_STEEL_HI)
	r.call(7, -14, 3, 2, C_STEEL_HI)
	r.call(-11, -22, 5, 4, C_STEEL)
	r.call(-11, -22, 5, 2, C_STEEL_HI)
	r.call(6, -22, 5, 4, C_STEEL)
	r.call(6, -22, 5, 2, C_STEEL_HI)
	# Helmet, visor, face, plume.
	r.call(-6, -30, 12, 10, C_STEEL)
	r.call(-6, -30, 12, 2, C_STEEL_HI)
	r.call(4, -28, 2, 7, C_STEEL_LO)
	r.call(-2, -25, 7, 2, C_OUTLINE)
	r.call(-1, -23, 5, 2, C_SKIN)
	r.call(-7, -33, 3, 6, C_CRIMSON)
	r.call(-6, -35, 4, 3, C_CRIMSON_HI)
	r.call(-2, -34, 4, 2, C_CRIMSON)
	# Sword held forward at knee height.
	r.call(10, -14, 12, 3, C_STEEL_HI)
	r.call(10, -14, 12, 1, C_STEEL_BRIGHT)
	r.call(22, -15, 2, 2, C_STEEL_BRIGHT)
	r.call(8, -16, 2, 7, C_GOLD)


func _draw_sparkle(r: Callable, x: float, y: float, col: Color, scale: float) -> void:
	var s := 2.0 if scale >= 0.85 else 1.0
	r.call(x - 1, y - s * 3.0, 2, s * 6.0 + 2.0, col)
	r.call(x - s * 3.0, y - 1, s * 6.0 + 2.0, 2, col)
	r.call(x - 1, y - 1, 2, 2, C_ARC_HI)
