extends Node2D

## Sprite-based hero renderer used by character selection, the combat arena and
## the mission stage. It loads the production SpriteFrames set of one hero
## (res://assets/sprites/heroes/<hero>/<hero>_frames.tres, built from the
## per-animation strips) and exposes two modes:
##   - playback mode: play(anim) / set_facing(dir) driven by gameplay state;
##   - aim mode (Archer): set_aim(offset) shows the aim_<anim> strip frame for
##     the cursor direction (24 world directions in 15 degree steps);
##   - showcase mode: start_showcase(steps) plays the hero's preview loop.
## The node origin is the hero's feet anchor (48, 88) inside the 96 x 96 cell,
## so placing the node on a floor position puts the hero's feet there at any
## integer scale.

const FRAMES_PATH := "res://assets/sprites/heroes/%s/%s_frames.tres"
const FEET := Vector2(48.0, 88.0)
## Right-facing aim samples per loop frame: -90..+90 degrees in 15 deg steps.
## The mirrored left strip covers the other half circle (24 world directions).
const AIM_FRAMES := 13
const AIM_STEP_DEG := 15.0
const AIM_WORLD_DIRECTIONS := 24

var hero_id := ""
var facing := 1
var sprite: AnimatedSprite2D = null
var frames: SpriteFrames = null
var anim := ""
var showcase_active := false
var showcase_steps: Array = []
var showcase_index := 0

# Aim mode (Archer). aim_dir_world is the world-space offset from the hero to
# the cursor; facing and frame index are derived from it.
var aim_active := false
var aim_dir_world := Vector2.RIGHT
var aim_facing := 1
var aim_dir_index := 6
var _aim_showing := false
var _aim_anim := ""
var _aim_loop_frame := 0
var _aim_time := 0.0

var _step_left := 0.0
var _paused_for_status := false
var _showcase_anim := ""


func _init() -> void:
	sprite = AnimatedSprite2D.new()
	sprite.name = "Anim"
	sprite.centered = false
	add_child(sprite)


## Loads the hero's SpriteFrames and shows the idle pose. Returns false when
## the hero has no sprite set (callers then fall back to the procedural puppet).
func load_hero(id: String, pixels: float = 1.0) -> bool:
	hero_id = id
	frames = null
	var path := FRAMES_PATH % [id, id]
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
	showcase_active = false
	showcase_steps = []
	_paused_for_status = false
	aim_active = false
	aim_dir_world = Vector2.RIGHT
	aim_facing = 1
	aim_dir_index = 6
	_aim_showing = false
	_aim_anim = ""
	_aim_loop_frame = 0
	_aim_time = 0.0
	anim = ""
	facing = 1
	play("idle", true)
	return true


func is_loaded() -> bool:
	return frames != null and sprite != null and sprite.sprite_frames != null and not anim.is_empty()


func set_scale_factor(pixels: float) -> void:
	scale = Vector2(pixels, pixels)


func has_anim(name: String) -> bool:
	return frames != null and frames.has_animation(name + "_right") and frames.has_animation(name + "_left")


## True when this hero has aim-directed frames for the logical animation.
func has_aim_anim(name: String) -> bool:
	return frames != null and frames.has_animation("aim_%s_right" % name) and frames.has_animation("aim_%s_left" % name)


func has_any_aim() -> bool:
	return has_aim_anim("idle")


## Length in seconds of one full pass of an animation (frame durations / speed).
## Aim animations hold AIM_FRAMES directions per loop frame, so only one
## direction's frames count toward the length.
func anim_length(name: String) -> float:
	if not has_anim(name):
		return 0.0
	var key := name + "_right"
	var count := frames.get_frame_count(key)
	if has_aim_anim(name):
		key = "aim_%s_right" % name
		count = maxi(1, frames.get_frame_count(key) / AIM_FRAMES)
	var total := 0.0
	var speed := maxf(0.01, frames.get_animation_speed(key))
	for i in count:
		total += frames.get_frame_duration(key, i) / speed
	return total


func set_facing(dir: int) -> void:
	var f := 1 if dir >= 0 else -1
	if f == facing:
		return
	facing = f
	if is_loaded():
		_apply_animation(false)


## Plays a logical animation ("idle", "run", "attack_primary", "ability_volley"),
## picking the right/left strip from the current facing. Leaves showcase mode.
func play(name: String, restart: bool = true) -> bool:
	if frames == null or not has_anim(name):
		return false
	showcase_active = false
	var changed := name != anim
	anim = name
	_apply_animation(restart or changed)
	return true


func _side_anim(name: String) -> String:
	return name + ("_right" if facing >= 0 else "_left")


## Points the bow at a world-space offset (cursor minus hero centre). While
## active, animations that have aim strips (idle, run, jump, fall, land, block,
## dash, attack_primary, ability_volley) show the frame for that direction and
## stop the automatic playback so the aim can change on any frame.
func set_aim(offset: Vector2, active: bool = true) -> void:
	var was_active := aim_active
	var prev_facing := aim_facing
	var prev_dir := aim_dir_index
	aim_active = active and has_any_aim()
	if active and offset.length_squared() > 0.0001:
		aim_dir_world = offset
	if aim_active:
		_update_aim_values()
	if frames == null or anim.is_empty():
		return
	if was_active != aim_active or prev_facing != aim_facing or prev_dir != aim_dir_index:
		_apply_animation(false)


func _update_aim_values() -> void:
	var dx := aim_dir_world.x
	var dy := aim_dir_world.y
	# Facing follows the cursor side; keep the current side when the cursor is
	# almost straight above or below the hero.
	if dx > 1.0:
		aim_facing = 1
	elif dx < -1.0:
		aim_facing = -1
	var ang := rad_to_deg(atan2(-dy, dx))
	var local := ang if aim_facing >= 0 else 180.0 - ang
	local = clampf(wrapf(local, -180.0, 180.0), -90.0, 90.0)
	aim_dir_index = clampi(int(round((local + 90.0) / AIM_STEP_DEG)), 0, AIM_FRAMES - 1)


func _apply_animation(restart: bool) -> void:
	if frames == null or anim.is_empty():
		return
	if aim_active and has_aim_anim(anim):
		_apply_aim_animation(restart)
		return
	_aim_showing = false
	_aim_anim = ""
	var target := _side_anim(anim)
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


func _apply_aim_animation(restart: bool) -> void:
	_update_aim_values()
	var target := "aim_%s_%s" % [anim, "right" if aim_facing >= 0 else "left"]
	if not frames.has_animation(target):
		target = "aim_%s_right" % anim
	var same_logical := _aim_showing and _aim_anim.begins_with("aim_%s_" % anim)
	var same_target := _aim_anim == target and sprite.animation == target
	_aim_showing = true
	_aim_anim = target
	if not same_target:
		sprite.play(target)
		sprite.pause()
	if restart or not same_logical:
		_aim_time = 0.0
		_aim_loop_frame = 0
	_apply_aim_frame()


func _apply_aim_frame() -> void:
	if not _aim_showing or _aim_anim == "" or frames == null or not frames.has_animation(_aim_anim):
		return
	var total := frames.get_frame_count(_aim_anim)
	var loop_count := maxi(1, total / AIM_FRAMES)
	var loop_frame := clampi(_aim_loop_frame, 0, loop_count - 1)
	sprite.frame = loop_frame * AIM_FRAMES + aim_dir_index
	sprite.frame_progress = 0.0


## Advances the manual playback of the aim strip: loop animations cycle their
## loop frames, one-shot animations hold the last loop frame.
func _advance_aim(delta: float) -> void:
	if frames == null or _aim_anim == "" or not frames.has_animation(_aim_anim):
		return
	var total := frames.get_frame_count(_aim_anim)
	var loop_count := maxi(1, total / AIM_FRAMES)
	var fps := maxf(0.01, frames.get_animation_speed(_aim_anim))
	_aim_time += delta
	var step := int(floor(_aim_time * fps))
	var frame_idx := step % loop_count if frames.get_animation_loop(_aim_anim) else mini(step, loop_count - 1)
	if frame_idx != _aim_loop_frame:
		_aim_loop_frame = frame_idx
		_apply_aim_frame()


func is_status_paused() -> bool:
	return _paused_for_status


## Freezes or resumes playback (used while the hero is frozen by Ice Blast).
func set_status_paused(paused: bool) -> void:
	if paused == _paused_for_status:
		return
	_paused_for_status = paused
	if frames == null or showcase_active:
		return
	if paused:
		sprite.pause()
	elif _aim_showing:
		_apply_aim_frame()
	elif sprite.sprite_frames != null and sprite.sprite_frames.has_animation(sprite.animation):
		var keep_frame := sprite.frame
		var keep_progress := sprite.frame_progress
		sprite.play(sprite.animation)
		sprite.set_frame_and_progress(keep_frame, keep_progress)


# ---------------------------------------------------------------------------
# Showcase (character selection previews)
# ---------------------------------------------------------------------------

## Builds the showcase loop for a hero from its data. When the sprite set has
## the animation named by the hero's `showcaseAnimation` field it is played
## as-is; otherwise the loop is composed from the hero's own poses:
##   idle -> primary attack -> idle -> signature ability
static func showcase_steps_for(hero_def: Dictionary, hero_sprite: Node) -> Array:
	var steps: Array = []
	var configured := str(hero_def.get("showcaseAnimation", "showcase"))
	if hero_sprite != null and hero_sprite.has_anim(configured):
		# Phase 8: dedicated signature showcase strip. The "ability" tag fires the
		# stage's accent ring once when each loop starts.
		return [{"anim": configured, "hold": -1.0, "pad": 0.0, "tag": "ability"}]
	steps.append({"anim": "idle", "hold": 1.05, "pad": 0.0})
	var primary_anim := "attack_primary"
	var ability_anim := ""
	for entry in hero_def.get("abilities", []):
		if not entry is Dictionary:
			continue
		var ability: Dictionary = entry
		var slot := str(ability.get("inputSlot", ""))
		if slot == "primary":
			primary_anim = str(ability.get("animation", "attack_primary"))
		elif str(ability.get("animation", "")) != "":
			ability_anim = str(ability.get("animation", ""))
	if hero_sprite != null and hero_sprite.has_anim(primary_anim):
		steps.append({"anim": primary_anim, "hold": -1.0, "pad": 0.22, "tag": "attack"})
	steps.append({"anim": "idle", "hold": 0.3, "pad": 0.0})
	if ability_anim != "" and hero_sprite != null and hero_sprite.has_anim(ability_anim):
		steps.append({"anim": ability_anim, "hold": -1.0, "pad": 0.65, "tag": "ability"})
	elif hero_sprite != null and hero_sprite.has_anim("victory"):
		steps.append({"anim": "victory", "hold": 1.0, "pad": 0.0, "tag": "ability"})
	return steps


func start_showcase(steps: Array = []) -> void:
	if frames == null or steps.is_empty():
		return
	showcase_active = true
	showcase_steps = steps
	showcase_index = 0
	_paused_for_status = false
	_enter_showcase_step()


func stop_showcase() -> void:
	showcase_active = false
	showcase_steps = []
	showcase_index = 0
	_showcase_anim = ""
	if frames != null and _paused_for_status:
		set_status_paused(false)


## Current showcase step tag: "" for idle, "attack" or "ability" for the
## signature poses (used by the selection stage for accent effects).
func showcase_tag() -> String:
	if not showcase_active or showcase_steps.is_empty():
		return ""
	return str(showcase_steps[showcase_index].get("tag", ""))


func _enter_showcase_step() -> void:
	var step: Dictionary = showcase_steps[showcase_index]
	var name := str(step.get("anim", "idle"))
	_showcase_anim = name
	var ok := false
	if frames != null and has_anim(name):
		var changed := name != anim
		anim = name
		_apply_animation(changed)
		ok = true
	if not ok and frames != null and has_anim("idle"):
		anim = "idle"
		_apply_animation(true)
	var hold := float(step.get("hold", -1.0))
	if hold < 0.0:
		hold = maxf(0.3, anim_length(name) + float(step.get("pad", 0.0)))
	_step_left = hold


func _process(delta: float) -> void:
	if _aim_showing and not _paused_for_status and not showcase_active:
		_advance_aim(delta)
	if not showcase_active or showcase_steps.is_empty():
		return
	_step_left -= delta
	if _step_left <= 0.0:
		showcase_index = (showcase_index + 1) % showcase_steps.size()
		_enter_showcase_step()


# ---------------------------------------------------------------------------
# Read-only state for HUD tests and the browser bridge
# ---------------------------------------------------------------------------

func get_state() -> Dictionary:
	var frame := -1
	var playing := false
	var shown := ""
	if sprite != null and sprite.sprite_frames != null:
		frame = sprite.frame
		playing = sprite.is_playing()
		shown = str(sprite.animation)
	var aiming := _aim_showing and frames != null and _aim_anim != ""
	return {
		"heroId": hero_id,
		"loaded": frames != null,
		"anim": anim,
		"animation": shown,
		"facing": facing,
		"frame": frame,
		"playing": playing,
		"showcase": showcase_active,
		"showcaseIndex": showcase_index,
		"showcaseTag": showcase_tag(),
		"scale": scale.x,
		"aimActive": aim_active,
		"aimed": aiming,
		"aimFacing": aim_facing,
		"aimDir": aim_dir_index,
		"aimAngle": aim_dir_index * AIM_STEP_DEG - 90.0,
		"aimLoop": _aim_loop_frame,
		"aimAnim": _aim_anim if aiming else "",
		"aimWorldDirs": AIM_WORLD_DIRECTIONS,
	}
