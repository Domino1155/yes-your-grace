extends RefCounted

## Drives a HeroSprite from combat-stage state and engine events, so the arena
## and the mission stage share one animation state machine:
##   locomotion  : idle / run / jump / fall  (+ land on touchdown)
##   actions     : primary attack / ability animations from the ability data
##   reactions   : hurt, heal (potion), knockdown -> downed, revive
##   defense     : block loop while guarding, dash burst when Shift is spent
##   status      : frozen holds the current pose
##   aim         : heroes with aim strips (Archer) point the bow at the cursor
## The driver only reads stage state; it never changes combat state.

var stage: Node = null
var sprite: Node = null

var _abilities: Dictionary = {}
var _oneshot := ""
var _oneshot_left := 0.0
var _last_anim := ""
var _was_airborne := false
var _event_count := 0


func bind(stage_node: Node, hero_sprite: Node) -> void:
	stage = stage_node
	sprite = hero_sprite
	_abilities.clear()
	if stage != null:
		var def: Dictionary = stage.hero_def
		for entry in def.get("abilities", []):
			if entry is Dictionary:
				_abilities[str(entry.get("id", ""))] = entry
	_oneshot = ""
	_oneshot_left = 0.0
	_last_anim = ""
	_was_airborne = false
	if sprite != null and sprite.is_loaded():
		_play("idle", true)


func is_bound() -> bool:
	return stage != null and sprite != null and sprite.is_loaded()


# ---------------------------------------------------------------------------
# Events
# ---------------------------------------------------------------------------

func on_event(ev: Dictionary) -> void:
	if not is_bound():
		return
	var hero: Variant = stage.hero
	if hero == null:
		return
	_event_count += 1
	var type := str(ev.get("type", ""))
	match type:
		"cast_started":
			if str(ev.get("caster_id", "")) == hero.id:
				_trigger_ability(str(ev.get("ability_id", "")), float(ev.get("cast_seconds", 0.0)))
		"cast_completed":
			if str(ev.get("caster_id", "")) == hero.id:
				var ability: Dictionary = _abilities.get(str(ev.get("ability_id", "")), {})
				if float(ability.get("castSeconds", 0.0)) <= 0.0:
					_trigger_ability(str(ev.get("ability_id", "")), 0.0)
		"damage":
			if ev.get("target", null) == hero and not hero.downed:
				if float(ev.get("hp_damage", 0.0)) > 0.0:
					_oneshot_play("hurt", 0.2)
		"heal":
			if ev.get("target", null) == hero and not hero.downed:
				var ability_id := str(ev.get("ability_id", ""))
				# Potions play the heal pose. The Healer's Heal ability already
				# plays its own ability animation when the cast completes.
				if ability_id == "potion" or (ability_id == "" and str(ev.get("source_id", "")) == "potion"):
					_oneshot_play("heal", maxf(0.35, sprite.anim_length("heal") * 0.9))
		"downed":
			if ev.get("target", null) == hero:
				_oneshot_play("knockdown", maxf(0.2, sprite.anim_length("knockdown") * 0.92))
		"revived":
			if ev.get("target", null) == hero:
				_oneshot_play("revive", maxf(0.3, sprite.anim_length("revive") * 0.9))


func _trigger_ability(ability_id: String, cast_seconds: float) -> void:
	var ability: Dictionary = _abilities.get(ability_id, {})
	if ability.is_empty():
		return
	var anim := str(ability.get("animation", "attack_primary"))
	if not sprite.has_anim(anim):
		anim = "attack_primary"
	if not sprite.has_anim(anim):
		return
	var length: float = float(sprite.anim_length(anim))
	var seconds := maxf(length + 0.05, cast_seconds + 0.08)
	_oneshot_play(anim, seconds)


func _oneshot_play(anim: String, seconds: float) -> void:
	if sprite == null or not sprite.has_anim(anim):
		return
	_play(anim, true)
	_oneshot = anim
	_oneshot_left = maxf(0.05, seconds)


func _play(anim: String, restart: bool) -> void:
	if sprite == null:
		return
	if not restart and _last_anim == anim:
		return
	_last_anim = anim
	sprite.set_status_paused(false)
	if not sprite.play(anim, true):
		sprite.play("idle", true)
		_last_anim = "idle"


# ---------------------------------------------------------------------------
# Per-frame update (call from the stage's physics step)
# ---------------------------------------------------------------------------

func update(delta: float) -> void:
	if not is_bound():
		return
	var hero: Variant = stage.hero
	if hero == null:
		return
	sprite.set_facing(int(hero.facing))
	_update_aim(hero)

	# Downed: knockdown once, then hold the downed loop until revived.
	if hero.downed:
		if _last_anim == "knockdown":
			_oneshot_left -= delta
			if _oneshot_left > 0.0:
				return
		_oneshot = "downed"
		_oneshot_left = 0.0
		if _last_anim != "downed":
			_play("downed", true)
		_was_airborne = false
		return
	if _last_anim == "downed":
		# Revived without an event (defensive): return to idle.
		_play("idle", true)

	# Frozen targets hold their pose (no idle motion).
	if hero.is_frozen():
		sprite.set_status_paused(true)
		return
	if sprite.is_status_paused():
		sprite.set_status_paused(false)

	# Dash burst: play the dash frames once, then fall through to locomotion.
	if float(hero.dash_time_left) > 0.0 and sprite.has_anim("dash"):
		if _oneshot != "dash":
			_play("dash", true)
			_oneshot = "dash"
			_oneshot_left = maxf(0.08, sprite.anim_length("dash"))
		_was_airborne = false
		return

	# Active one-shot pose (attack, ability, hurt, land, revive, dash tail).
	if _oneshot != "" and _oneshot_left > 0.0:
		_oneshot_left -= delta
		return
	_oneshot = ""
	_oneshot_left = 0.0

	# Block: hold the guard loop while the hero is guarding.
	if bool(hero.is_blocking()) and sprite.has_anim("block"):
		_play("block", false)
		_was_airborne = false
		return

	# Locomotion.
	var node: Variant = stage.hero_node
	var want := "idle"
	var airborne: bool = not hero.on_ground
	if airborne:
		var vy := 0.0
		if node != null and node is CharacterBody2D:
			vy = (node as CharacterBody2D).velocity.y
		want = "jump" if vy < -18.0 else "fall"
	elif bool(stage.crouching):
		want = "idle"
	elif node != null and node is CharacterBody2D and absf((node as CharacterBody2D).velocity.x) > 24.0:
		want = "run"
	if _was_airborne and not airborne and _last_anim != "idle":
		_play("land", true)
		_oneshot = "land"
		_oneshot_left = maxf(0.1, sprite.anim_length("land") * 0.9)
	else:
		_play(want, false)
	_was_airborne = airborne


## Archer aim: aims the bow at the stage's cursor/aim point in all 360 deg.
## Stages expose aim_world_point() (arena, solo mission, local MP hero).
func _update_aim(hero: Variant) -> void:
	if sprite == null or not sprite.has_any_aim():
		return
	if stage == null or not stage.has_method("aim_world_point"):
		return
	var target: Vector2 = stage.call("aim_world_point")
	var offset: Vector2 = target - hero.center()
	if offset.length_squared() > 4.0:
		sprite.set_aim(offset, true)
	elif not sprite.aim_active:
		sprite.set_aim(Vector2(float(hero.facing), 0.0), true)


func get_state() -> Dictionary:
	return {
		"oneshot": _oneshot,
		"oneshotLeft": snappedf(_oneshot_left, 0.01),
		"lastAnim": _last_anim,
		"events": _event_count,
	}
