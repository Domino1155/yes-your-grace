extends Node2D

## Phase 4 - sprite view for one bandit enemy.
## Loads the archetype's SpriteFrames set
## (res://assets/sprites/enemies/<enemyId>/<enemyId>_frames.tres) and plays
## logical animations ("idle", "walk", "alert", "retreat", "attack_slash",
## "attack_bow", "attack_cleave", "attack_slam", "attack_throw",
## "behavior_rally", "hurt", "die") picked by EnemyAI.current_anim().
## The node origin is the enemy's feet anchor inside its cell: (48, 88) for
## the 96 x 96 sets and (64, 104) for the 128 x 112 brute set.

const FRAMES_PATH := "res://assets/sprites/enemies/%s/%s_frames.tres"
const DEFAULT_FEET := Vector2(48.0, 88.0)

var enemy_id := ""
var facing := 1
var sprite: AnimatedSprite2D = null
var frames: SpriteFrames = null
var anim := ""
var feet := DEFAULT_FEET
var pixels := 2.0


func _init() -> void:
	sprite = AnimatedSprite2D.new()
	sprite.name = "Anim"
	sprite.centered = false
	add_child(sprite)


## Loads the archetype's SpriteFrames and shows the idle pose. `sprite_def` is
## the `sprite` block of the enemy entry in enemies.json (cellWidth,
## cellHeight, bodyHeight, feetX/feetY optional). Returns false when the
## archetype has no sprite set (callers then draw a placeholder).
func load_enemy(id: String, sprite_def: Dictionary = {}, scale_pixels: float = 2.0) -> bool:
	enemy_id = id
	pixels = scale_pixels
	frames = null
	var path := FRAMES_PATH % [id, id]
	if ResourceLoader.exists(path):
		frames = load(path) as SpriteFrames
	if frames == null:
		sprite.sprite_frames = null
		return false
	var cell_w := float(sprite_def.get("cellWidth", 96.0))
	var cell_h := float(sprite_def.get("cellHeight", 96.0))
	if sprite_def.has("feetX") and sprite_def.has("feetY"):
		feet = Vector2(float(sprite_def["feetX"]), float(sprite_def["feetY"]))
	else:
		feet = Vector2(cell_w * 0.5, cell_h - 8.0)
	sprite.sprite_frames = frames
	sprite.offset = Vector2(-feet.x, -feet.y)
	set_scale_factor(pixels)
	sprite.visible = true
	sprite.modulate = Color(1, 1, 1, 1)
	anim = ""
	facing = 1
	play("idle", true)
	return true


func is_loaded() -> bool:
	return frames != null and sprite != null and sprite.sprite_frames != null and not anim.is_empty()


func set_scale_factor(p: float) -> void:
	pixels = p
	scale = Vector2(p, p)


func has_anim(name: String) -> bool:
	return frames != null and frames.has_animation(name + "_right") and frames.has_animation(name + "_left")


## Length in seconds of one full pass of an animation.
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


## Plays a logical animation for the current facing. Unknown names fall back to
## "idle" so a new archetype without an optional animation still renders.
func play(name: String, restart: bool = true) -> bool:
	if frames == null:
		return false
	var target_name := name
	if not has_anim(target_name):
		target_name = "idle" if has_anim("idle") else ""
	if target_name == "":
		return false
	var changed := target_name != anim
	anim = target_name
	_apply(restart or changed)
	return true


## Holds the last frame of a one-shot animation (used for death).
func hold_last(name: String) -> void:
	if not play(name, true):
		return
	sprite.pause()
	sprite.frame = maxi(0, frames.get_frame_count(name + ("_right" if facing >= 0 else "_left")) - 1)


func is_finished() -> bool:
	return sprite != null and not sprite.is_playing()


func _apply(restart: bool) -> void:
	if frames == null or anim.is_empty():
		return
	var target := anim + ("_right" if facing >= 0 else "_left")
	if not frames.has_animation(target):
		target = anim + "_right"
	if sprite.animation == target and not restart:
		return
	var same_anim := sprite.animation == anim + "_right" or sprite.animation == anim + "_left"
	var keep_frame := sprite.frame
	var keep_progress := sprite.frame_progress
	sprite.play(target)
	if not restart and same_anim and sprite.sprite_frames.get_frame_count(target) > 0:
		sprite.set_frame_and_progress(mini(keep_frame, sprite.sprite_frames.get_frame_count(target) - 1), keep_progress)
