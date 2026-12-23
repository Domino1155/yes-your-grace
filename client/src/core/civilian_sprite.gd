extends Node2D

## Phase 4 - sprite view for one captured civilian.
## Loads the civilian role's SpriteFrames set
## (res://assets/sprites/civilians/civilian_<role>/civilian_<role>_frames.tres)
## and plays the animation chosen by CivilianManager ("tied_idle", "rope_hit",
## "rope_break", "rescue_stand", "freed_idle", "thank_you", "rescued_idle").
## The node origin is the feet anchor (48, 88) inside the 96 x 96 cell.
## New roles become available by adding a folder with the same layout; the
## role name comes from the encounter placement, not from this script.

const FRAMES_PATH := "res://assets/sprites/civilians/civilian_%s/civilian_%s_frames.tres"
const FEET := Vector2(48.0, 88.0)

var role := ""
var facing := 1
var sprite: AnimatedSprite2D = null
var frames: SpriteFrames = null
var anim := ""
var pixels := 2.0


func _init() -> void:
	sprite = AnimatedSprite2D.new()
	sprite.name = "Anim"
	sprite.centered = false
	add_child(sprite)


## Loads the role sprite set. Returns false when the role has no sprite set.
func load_role(role_name: String, scale_pixels: float = 2.0) -> bool:
	role = role_name
	pixels = scale_pixels
	frames = null
	var path := FRAMES_PATH % [role, role]
	if ResourceLoader.exists(path):
		frames = load(path) as SpriteFrames
	if frames == null:
		sprite.sprite_frames = null
		return false
	sprite.sprite_frames = frames
	sprite.offset = Vector2(-FEET.x, -FEET.y)
	set_scale_factor(pixels)
	sprite.visible = true
	sprite.modulate = Color(1, 1, 1, 1)
	anim = ""
	facing = 1
	play("tied_idle", true)
	return true


func is_loaded() -> bool:
	return frames != null and sprite != null and sprite.sprite_frames != null and not anim.is_empty()


func set_scale_factor(p: float) -> void:
	pixels = p
	scale = Vector2(p, p)


func has_anim(name: String) -> bool:
	return frames != null and frames.has_animation(name + "_right") and frames.has_animation(name + "_left")


func anim_length(name: String) -> float:
	if not has_anim(name):
		return 0.0
	var key := name + "_right"
	var total := 0.0
	var speed := maxf(0.01, frames.get_animation_speed(key))
	for i in frames.get_frame_count(key):
		total += frames.get_frame_duration(key, i) / speed
	return total


func set_facing(dir: int) -> void:
	var f := 1 if dir >= 0 else -1
	if f == facing:
		return
	facing = f
	if is_loaded():
		_apply(false)


## Plays a logical animation. A one-shot animation (rope_hit, rope_break,
## rescue_stand, thank_you) restarts from frame 0 when requested again;
## looping animations keep playing. Unknown names fall back to tied_idle.
func play(name: String, restart: bool = true) -> bool:
	if frames == null:
		return false
	var target_name := name
	if not has_anim(target_name):
		target_name = "tied_idle" if has_anim("tied_idle") else ""
	if target_name == "":
		return false
	var changed := target_name != anim
	anim = target_name
	_apply(restart or changed)
	return true


func _apply(restart: bool) -> void:
	if frames == null or anim.is_empty():
		return
	var target := anim + ("_right" if facing >= 0 else "_left")
	if not frames.has_animation(target):
		target = anim + "_right"
	if sprite.animation == target and not restart:
		return
	sprite.play(target)
	if restart:
		sprite.set_frame_and_progress(0, 0.0)
