class_name CameraRig
extends Camera2D

## Side-scrolling camera rig.
## - Smooth exponential follow with a small facing/velocity look-ahead.
## - Hard world bounds (manual clamp + Camera2D limits).
## - Configurable zoom (1.0 - 2.0) that stays pixel crisp at integer steps.
## - Target list structure for future multiplayer: set_targets([hero, ally...])
##   frames the group centroid and horizontal spread when more than one target
##   is registered. Phase 1 uses a single target.

@export var look_ahead_x := 26.0
@export var look_ahead_velocity_seconds := 0.16
@export var look_ahead_max_velocity := 30.0
@export var vertical_anchor := -26.0
@export var follow_smoothing := 7.0
@export var look_smoothing := 4.5
@export var max_zoom := 2.0

var zoom_level := 1.0
var targets: Array[Node2D] = []
var world_bounds := Rect2(0, 0, 1920, 360)
var _look := Vector2.ZERO
var _snap_next := true
## Cinematic focus (boss introduction): while active the camera pans to and
## holds `focus_position` instead of following the targets.
var focus_active := false
var focus_position := Vector2.ZERO
var focus_speed := 5.0
## Screen shake (Settings > Quality: SCREEN SHAKE). `add_shake(amount)` adds
## trauma (0..1); the offset grows with trauma squared and fades out quickly.
@export var shake_max_offset := Vector2(5.0, 4.0)
@export var shake_decay := 2.6
var _shake := 0.0
var _shake_time := 0.0
var _shake_hits := 0


func _ready() -> void:
	position_smoothing_enabled = false
	rotation_smoothing_enabled = false
	ignore_rotation = true
	process_callback = Camera2D.CAMERA2D_PROCESS_PHYSICS
	make_current()


func configure(bounds: Rect2, zoom_value: float) -> void:
	world_bounds = bounds
	limit_left = int(bounds.position.x)
	limit_top = int(bounds.position.y)
	limit_right = int(bounds.end.x)
	limit_bottom = int(bounds.end.y)
	limit_smoothed = false
	set_zoom_level(zoom_value)


func set_zoom_level(value: float) -> void:
	zoom_level = clampf(value, 1.0, max_zoom)
	zoom = Vector2(zoom_level, zoom_level)


## Pans to and holds a world position (boss introduction, victory shots).
func set_focus_override(pos: Vector2, speed: float = 5.0) -> void:
	focus_active = true
	focus_position = pos
	focus_speed = maxf(0.5, speed)


func clear_focus_override() -> void:
	focus_active = false


## Adds screen shake trauma (0..1). Ignored while SCREEN SHAKE is off.
func add_shake(amount: float) -> void:
	if not Settings.screen_shake:
		return
	_shake_hits += 1
	_shake = clampf(maxf(_shake, amount), 0.0, 1.0)


func clear_shake() -> void:
	_shake = 0.0
	_shake_time = 0.0


func shake_amount() -> float:
	return _shake


func shake_hits() -> int:
	return _shake_hits


## Replaces the world bounds at runtime (boss arena lock).
func set_world_bounds(bounds: Rect2) -> void:
	world_bounds = bounds
	limit_left = int(bounds.position.x)
	limit_top = int(bounds.position.y)
	limit_right = int(bounds.end.x)
	limit_bottom = int(bounds.end.y)


## Registers the nodes the camera follows. With one target the camera tracks it
## with look-ahead; with several it frames the group (multiplayer foundation).
func set_targets(new_targets: Array, snap: bool = true) -> void:
	targets.clear()
	for node in new_targets:
		if node is Node2D:
			targets.append(node)
	if snap:
		_snap_next = true


func _physics_process(delta: float) -> void:
	var alive: Array[Node2D] = []
	var weighted := Vector2.ZERO
	for node in targets:
		if is_instance_valid(node) and node.is_inside_tree():
			alive.append(node)
			weighted += node.global_position
	if alive.is_empty():
		return
	var dt := minf(delta, 1.0 / 20.0)
	var centroid := weighted / float(alive.size())
	var primary := alive[0]

	# Look-ahead from the primary target's facing, velocity and vertical aim.
	var facing := 1.0
	if "facing" in primary:
		facing = float(primary.get("facing"))
	var vx := 0.0
	if primary is CharacterBody2D:
		vx = (primary as CharacterBody2D).velocity.x
	var vertical_extra := 0.0
	if primary is PlaceholderHero:
		var hero := primary as PlaceholderHero
		if hero.crouching:
			vertical_extra = 14.0
		elif hero.aiming_up:
			vertical_extra = -16.0
	var desired_look := Vector2(
		facing * look_ahead_x + clampf(vx * look_ahead_velocity_seconds, -look_ahead_max_velocity, look_ahead_max_velocity),
		vertical_extra
	)
	_look = _look.lerp(desired_look, 1.0 - exp(-look_smoothing * dt))

	var desired := Vector2(centroid.x + _look.x, centroid.y + vertical_anchor + _look.y)
	if alive.size() > 1:
		# Group framing: centre on the horizontal spread and keep the shared
		# vertical anchor. Zoom-to-fit can be layered on later.
		var min_x := alive[0].global_position.x
		var max_x := min_x
		for node in alive:
			min_x = minf(min_x, node.global_position.x)
			max_x = maxf(max_x, node.global_position.x)
		desired.x = (min_x + max_x) * 0.5 + _look.x * 0.35

	if _snap_next:
		position = desired
		_snap_next = false
	elif focus_active:
		position = position.lerp(focus_position, 1.0 - exp(-focus_speed * dt))
	else:
		position = position.lerp(desired, 1.0 - exp(-follow_smoothing * dt))

	# Clamp the centre so the view never leaves the world bounds.
	var view := get_viewport_rect().size / zoom_level
	var half := view * 0.5
	var center_x := world_bounds.position.x + world_bounds.size.x * 0.5
	var center_y := world_bounds.position.y + world_bounds.size.y * 0.5
	if view.x < world_bounds.size.x:
		center_x = clampf(position.x, world_bounds.position.x + half.x, world_bounds.end.x - half.x)
	if view.y < world_bounds.size.y:
		center_y = clampf(position.y, world_bounds.position.y + half.y, world_bounds.end.y - half.y)
	global_position = Vector2(center_x, center_y).round()
	if _shake > 0.0:
		_shake_time += dt
		var k := _shake * _shake
		var ox := sin(_shake_time * 67.0) + 0.5 * sin(_shake_time * 103.0 + 0.7)
		var oy := sin(_shake_time * 53.0 + 1.3) + 0.5 * sin(_shake_time * 89.0 + 2.1)
		global_position += Vector2(roundf(ox * shake_max_offset.x * k), roundf(oy * shake_max_offset.y * k))
		_shake = maxf(0.0, _shake - dt * shake_decay)


func debug_state() -> Dictionary:
	var screen_center := get_screen_center_position()
	return {
		"position": {"x": position.x, "y": position.y},
		"screenCenter": {"x": screen_center.x, "y": screen_center.y},
		"zoom": zoom_level,
		"targets": targets.size(),
		"focus": focus_active,
		"focusX": focus_position.x,
		"shake": _shake,
		"shakeHits": _shake_hits,
		"bounds": {
			"left": world_bounds.position.x, "top": world_bounds.position.y,
			"right": world_bounds.end.x, "bottom": world_bounds.end.y,
		},
		"viewSize": {"x": 640.0 / zoom_level, "y": 360.0 / zoom_level},
	}
