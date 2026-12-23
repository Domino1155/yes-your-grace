extends CharacterBody2D

## Input controller for the arena hero. Translates player input (keyboard /
## mouse / controller bindings from Settings, mouse cursor aiming) into arena
## calls and mirrors the engine position for the CameraRig. It holds no combat
## statistics: everything lives in the Combatant owned by the arena.

var arena: Node = null
var facing := 1
var active := true
var _jump_pressed := false
var _primary_pressed := false
var _ability_pressed := false
var _dash_pressed := false
var _potion_pressed := false
var _interact_pressed := false
var _prev_pos := Vector2.ZERO


func _ready() -> void:
	motion_mode = CharacterBody2D.MOTION_MODE_FLOATING
	collision_layer = 0
	collision_mask = 0
	_prev_pos = position


## Moves the controller without producing a velocity spike (spawn / respawn /
## reset). Keeps the animation state on idle.
func snap_to(pos: Vector2) -> void:
	position = pos
	_prev_pos = pos
	velocity = Vector2.ZERO


func _unhandled_input(event: InputEvent) -> void:
	if not active or arena == null or arena.is_paused():
		return
	if event.is_action_pressed("jump"):
		_jump_pressed = true
	elif event.is_action_pressed("primary_attack"):
		_primary_pressed = true
	elif event.is_action_pressed("use_ability"):
		_ability_pressed = true
	elif event.is_action_pressed("dash"):
		_dash_pressed = true
	elif event.is_action_pressed("use_potion"):
		_potion_pressed = true
	elif event.is_action_pressed("interact"):
		_interact_pressed = true


func _physics_process(delta: float) -> void:
	if arena == null:
		return
	if not active or arena.is_paused():
		_prev_pos = position
		velocity = Vector2.ZERO
		return
	var axis := Input.get_axis("move_left", "move_right")
	var crouching := Input.is_action_pressed("crouch")
	var jump_edge := _jump_pressed
	var primary_edge := _primary_pressed
	var ability_edge := _ability_pressed
	var dash_edge := _dash_pressed
	var potion_edge := _potion_pressed
	var interact_edge := _interact_pressed
	_jump_pressed = false
	_primary_pressed = false
	_ability_pressed = false
	_dash_pressed = false
	_potion_pressed = false
	_interact_pressed = false
	var primary_held := Input.is_action_pressed("primary_attack")
	var block_held := Input.is_action_pressed("block")

	arena.control_block(block_held)
	arena.control_move(delta, axis, jump_edge, crouching)
	if primary_held or primary_edge:
		arena.control_primary(primary_edge)
	if ability_edge:
		arena.control_toggle_ability()
	if dash_edge:
		arena.control_dash()
	if potion_edge:
		arena.control_potion()
	if interact_edge:
		arena.control_interact()

	position = arena.hero.position
	facing = arena.hero.facing
	if delta > 0.0001:
		velocity = (position - _prev_pos) / delta
	_prev_pos = position
