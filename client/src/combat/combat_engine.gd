class_name CombatEngine
extends RefCounted

## Pure-logic combat simulation for any number of combatants: casting with
## windup, mana and cooldown checks, melee arcs, projectiles, area effects,
## buffs, shields, crowd control, damage over time, knockback and movement.
## It has no scene-tree dependencies, so the same engine runs headless tests
## and the arena presentation.

signal cast_started(info: Dictionary)
signal cast_completed(info: Dictionary)
signal cast_cancelled(info: Dictionary)
signal cast_failed(info: Dictionary)
signal area_spawned(info: Dictionary)
signal area_expired(info: Dictionary)
signal area_tick(info: Dictionary)
signal area_pulse(info: Dictionary)
signal projectile_spawned(info: Dictionary)
signal projectile_hit(info: Dictionary)
signal projectile_expired(info: Dictionary)
## Every event listed below is also appended to `events` and sent here.
signal combat_event(ev: Dictionary)

const EVENT_LIMIT := 600
## Ability kinds whose cooldown speeds up with the attack speed statistic.
const ATTACK_COOLDOWN_KINDS := ["melee_arc", "projectile", "direct_damage", "damage_over_time"]
const DEFAULT_PROJECTILE_COLOR := "#ffe6a8"
const VFX_COLORS := {
	"arrow_shot": "#efe6cf",
	"radiant_bolt": "#ffe28a",
	"fireball": "#ff9a45",
	"sword_slash": "#dfe8f5",
	"axe_slash": "#f0b38a",
	"volley": "#d8e6a8",
	"ice_blast": "#9fe2ff",
	"shield": "#ffd76a",
	"heal_aoe": "#8ff0a8",
	"enrage_aura": "#ff5d47",
	"enemy_slash": "#ffb14a",
	"enemy_cleave": "#ff9a45",
	"enemy_arrow": "#ffd27a",
	"enemy_knife": "#ffc06a",
	"ground_slam": "#ff8a3d",
	"bandit_rally": "#ffd76a",
	"rope_cut": "#ffe08a",
	"civilian_reward": "#ffe38f",
}

var rules: CombatRules
var rng: RandomNumberGenerator
var combatants: Array = []
var by_id: Dictionary = {}
var casts: Array = []
var projectiles: Array = []
var areas: Array = []
var buff_defs: Dictionary = {}
var events: Array = []

var bounds := Rect2(0, 0, 1280, 360)
var gravity := 1200.0
var jump_speed := 330.0
var sprint_multiplier := 1.5
var next_id := 1
## Optional level terrain (solids, stairs, one-way decks). When null the world
## is a single flat floor at each combatant's ground_y (arena, tests).
var terrain = null


func _init(combat_rules: CombatRules = null, seed_value: int = 20261221) -> void:
	rules = combat_rules if combat_rules != null else CombatRules.new()
	rng = RandomNumberGenerator.new()
	rng.seed = seed_value


# ---------------------------------------------------------------------------
# Setup
# ---------------------------------------------------------------------------

## Stores buff definitions from buffs.json keyed by id.
func load_buff_defs(buffs_data: Dictionary) -> void:
	buff_defs.clear()
	for entry in buffs_data.get("buffs", []):
		if entry is Dictionary:
			var def := buff_def_from_data(entry)
			buff_defs[str(def["id"])] = def


static func buff_def_from_data(entry: Dictionary) -> Dictionary:
	return {
		"id": str(entry.get("id", "buff")),
		"name": str(entry.get("name", entry.get("id", "buff"))),
		"description": str(entry.get("description", "")),
		"durationSeconds": float(entry.get("durationSeconds", 5.0)),
		"modifiers": (entry.get("modifiers", {}) as Dictionary).duplicate(true),
		"color": str(entry.get("color", "#e2b85b")),
		"icon": str(entry.get("icon", "")),
		"applyVfx": str(entry.get("applyVfx", "")),
		"expireVfx": str(entry.get("expireVfx", "")),
	}


func add_combatant(c: Combatant, pos: Vector2, face: int = 1) -> Combatant:
	c.position = pos
	c.ground_y = pos.y
	c.facing = face
	c.rng = rng
	c.dot_callback = Callable(self, "_on_dot_tick")
	c.damaged.connect(_on_damaged)
	c.healed.connect(_on_healed)
	c.died.connect(_on_died)
	c.went_down.connect(_on_downed)
	c.revived.connect(_on_revived)
	c.shield_changed.connect(_on_shield_changed)
	c.buffs_changed.connect(_on_buffs_changed)
	c.status_changed.connect(_on_status_changed)
	c.block_changed.connect(_on_block_changed)
	combatants.append(c)
	by_id[c.id] = c
	return c


func get_combatant(combatant_id: String) -> Combatant:
	if by_id.has(combatant_id):
		return by_id[combatant_id]
	return null


func remove_combatant(combatant_id: String) -> void:
	if not by_id.has(combatant_id):
		return
	var c: Combatant = by_id[combatant_id]
	by_id.erase(combatant_id)
	combatants.erase(c)
	cancel_casts(combatant_id, "removed")


func opposing(team: String) -> Array:
	var out: Array = []
	for entry in combatants:
		var c: Combatant = entry
		if c.team != team:
			out.append(c)
	return out


# ---------------------------------------------------------------------------
# Events
# ---------------------------------------------------------------------------

func _emit(sig: Signal, type: String, data: Dictionary) -> void:
	data["type"] = type
	# The queue keeps a shallow copy: the same info dictionary can be emitted
	# again under another event type (for example damage, then death).
	events.append(data.duplicate())
	if events.size() > EVENT_LIMIT:
		events = events.slice(events.size() - EVENT_LIMIT, events.size())
	sig.emit(data)
	combat_event.emit(data)


func _push(type: String, data: Dictionary) -> void:
	data["type"] = type
	events.append(data.duplicate())
	if events.size() > EVENT_LIMIT:
		events = events.slice(events.size() - EVENT_LIMIT, events.size())
	combat_event.emit(data)


## Returns and removes queued events of one type ("" = all queued events).
func drain_events(type: String = "") -> Array:
	if type == "":
		var all := events.duplicate()
		events.clear()
		return all
	var out: Array = []
	var keep: Array = []
	for ev in events:
		if str(ev.get("type", "")) == type:
			out.append(ev)
		else:
			keep.append(ev)
	events = keep
	return out


func events_of(type: String) -> Array:
	var out: Array = []
	for ev in events:
		if str(ev.get("type", "")) == type:
			out.append(ev)
	return out


# ---------------------------------------------------------------------------
# Combatant signal bridges
# ---------------------------------------------------------------------------

func _on_damaged(info: Dictionary) -> void:
	_push("damage", info)


func _on_healed(info: Dictionary) -> void:
	_push("heal", info)


func _on_died(info: Dictionary) -> void:
	_push("death", info)


func _on_downed(info: Dictionary) -> void:
	cancel_casts(str(info.get("target_id", "")), "downed")
	_push("downed", info)


func _on_revived(info: Dictionary) -> void:
	_push("revived", info)


func _on_shield_changed(info: Dictionary) -> void:
	var action := str(info.get("action", ""))
	_push("shield_" + action, info)


func _on_buffs_changed(info: Dictionary) -> void:
	var action := str(info.get("action", "applied"))
	if action == "applied":
		var def: Dictionary = buff_defs.get(str(info.get("buff_id", "")), {})
		var col := str(def.get("color", ""))
		info["color"] = col if col.begins_with("#") else "#e2b85b"
		info["apply_vfx"] = str(def.get("applyVfx", ""))
		info["expire_vfx"] = str(def.get("expireVfx", ""))
	elif action == "expired" or action == "removed":
		var def2: Dictionary = buff_defs.get(str(info.get("buff_id", "")), {})
		info["name"] = str(def2.get("name", info.get("buff_id", "")))
		var col2 := str(def2.get("color", ""))
		info["color"] = col2 if col2.begins_with("#") else "#e2b85b"
		info["expire_vfx"] = str(def2.get("expireVfx", ""))
	_push("buff_" + action, info)


func _on_status_changed(info: Dictionary) -> void:
	_push("status_" + str(info.get("action", "changed")), info)


func _on_block_changed(info: Dictionary) -> void:
	var action := str(info.get("action", "started"))
	if action == "ended":
		_push("block_ended", info)
	else:
		_push("block_started", info)


# ---------------------------------------------------------------------------
# Casting
# ---------------------------------------------------------------------------

func is_casting(combatant_id: String) -> bool:
	for entry in casts:
		if str(entry.get("caster_id", "")) == combatant_id:
			return true
	return false


func cast_progress(combatant_id: String) -> float:
	for entry in casts:
		if str(entry.get("caster_id", "")) == combatant_id:
			var total := float(entry.get("total", 0.0))
			if total <= 0.0:
				return 1.0
			return clampf(1.0 - float(entry.get("remaining", 0.0)) / total, 0.0, 1.0)
	return -1.0


func cancel_casts(combatant_id: String, reason: String = "cancelled") -> void:
	for i in range(casts.size() - 1, -1, -1):
		var entry: Dictionary = casts[i]
		if str(entry.get("caster_id", "")) == combatant_id:
			casts.remove_at(i)
			_push("cast_cancelled", {
				"caster_id": combatant_id,
				"ability_id": str(entry["ability"].get("id", "")),
				"ability_name": str(entry["ability"].get("name", "")),
				"reason": reason,
			})


## Attempts to start an ability in `slot` ("primary", "ability1", ...).
## `aim` keys (all optional): dir (Vector2, normalized direction), point
## (Vector2 world position for aimed/area abilities), target_id (ally target).
## Returns {ok: true, ...} or {ok: false, reason, ...} where reason is one of
## "no_ability", "downed", "frozen", "stunned", "blocking", "casting",
## "cooldown", "mana".
func try_cast(caster: Combatant, slot: String, aim: Dictionary = {}) -> Dictionary:
	if caster == null:
		return {"ok": false, "reason": "no_caster"}
	if not caster.is_targetable():
		return _cast_failed(caster, {}, "downed", slot)
	var ability: Dictionary = caster.ability_in_slot(slot)
	if ability.is_empty():
		return _cast_failed(caster, {}, "no_ability", slot)
	var ability_id := str(ability.get("id", ""))
	if caster.is_frozen():
		return _cast_failed(caster, ability, "frozen", slot)
	if caster.is_stunned():
		return _cast_failed(caster, ability, "stunned", slot)
	if caster.is_blocking():
		return _cast_failed(caster, ability, "blocking", slot)
	if is_casting(caster.id):
		return _cast_failed(caster, ability, "casting", slot)
	var cooldown_left := caster.cooldown_of(ability_id)
	if cooldown_left > 0.0:
		var fail_cd := _cast_failed(caster, ability, "cooldown", slot)
		fail_cd["remaining"] = snappedf(cooldown_left, 0.01)
		return fail_cd
	var cost := float(ability.get("manaCost", 0.0))
	if cost > 0.0 and caster.stats.mana < cost - 0.0001:
		return _cast_failed(caster, ability, "mana", slot)
	# Pay the mana cost when the cast starts.
	if cost > 0.0:
		caster.stats.mana = maxf(0.0, caster.stats.mana - cost)

	var resolved_aim := _normalize_aim(caster, ability, aim)
	resolved_aim["source_id"] = caster.id
	resolved_aim["ability_id"] = ability_id
	var cast_seconds := maxf(0.0, float(ability.get("castSeconds", 0.0)))
	if cast_seconds > 0.0:
		var cast_entry := {
			"id": next_id,
			"caster_id": caster.id,
			"ability": ability.duplicate(true),
			"aim": resolved_aim,
			"remaining": cast_seconds,
			"total": cast_seconds,
		}
		next_id += 1
		casts.append(cast_entry)
		var started := {
			"cast_id": int(cast_entry["id"]),
			"caster_id": caster.id,
			"team": caster.team,
			"ability_id": ability_id,
			"ability_name": str(ability.get("name", "")),
			"ability_kind": str(ability.get("kind", "")),
			"color": ability_color(ability).to_html(false),
			"vfx": str(ability.get("vfx", "")),
			"slot": slot,
			"cast_seconds": cast_seconds,
			"mana_cost": cost,
			"target_id": str(resolved_aim.get("target_id", "")),
			"position": caster.center(),
		}
		_emit(cast_started, "cast_started", started)
		return {"ok": true, "castId": int(cast_entry["id"]), "castSeconds": cast_seconds, "manaCost": cost, "abilityId": ability_id, "targetId": str(resolved_aim.get("target_id", ""))}

	var result := _complete_cast(caster, ability, resolved_aim)
	return {"ok": true, "castId": 0, "castSeconds": 0.0, "manaCost": cost, "abilityId": ability_id, "result": result}


func _cast_failed(caster: Combatant, ability: Dictionary, reason: String, slot: String) -> Dictionary:
	var info := {
		"caster_id": caster.id if caster != null else "",
		"ability_id": str(ability.get("id", "")),
		"ability_name": str(ability.get("name", "")),
		"slot": slot,
		"reason": reason,
		"position": caster.center() if caster != null else Vector2.ZERO,
	}
	var out := info.duplicate()
	out["ok"] = false
	out["reason"] = reason
	if reason == "cooldown" and caster != null:
		out["remaining"] = caster.cooldown_of(str(ability.get("id", "")))
	_emit(cast_failed, "cast_failed", info)
	return out


## Block ability definition for the held hero block (right mouse button).
## A block has no fixed duration: it lasts while the input is held, roots the
## hero, stops attacks and casts, and drains stamina each second.
func block_ability_def() -> Dictionary:
	return {
		"id": "block",
		"name": "Block",
		"kind": "block",
		"targeting": "self",
		"durationSeconds": 0.0,
		"blocksAttack": true,
		"blocksJump": true,
		"damageReduction": rules.block_damage_reduction,
		"staminaPerSecond": rules.block_stamina_per_second,
		"animation": "block",
		"vfx": "block",
	}


## Holds or releases the hero block. Blocking needs at least blockMinStamina
## stamina; the block ends when the input is released or the pool is empty.
## Returns {ok, blocking, reason?} where reason can be "downed", "frozen",
## "stunned", "casting" or "stamina".
func set_block(caster: Combatant, held: bool) -> Dictionary:
	if caster == null:
		return {"ok": false, "reason": "no_caster", "blocking": false}
	if caster.is_blocking():
		if not held:
			caster.stop_block("released")
		return {"ok": true, "blocking": caster.is_blocking()}
	if not held:
		return {"ok": true, "blocking": false}
	if not caster.is_targetable():
		return {"ok": false, "reason": "downed", "blocking": false}
	if caster.is_frozen():
		return {"ok": false, "reason": "frozen", "blocking": false}
	if caster.is_stunned():
		return {"ok": false, "reason": "stunned", "blocking": false}
	if is_casting(caster.id):
		return {"ok": false, "reason": "casting", "blocking": false}
	if caster.stats.max_stamina() <= 0.0:
		return {"ok": false, "reason": "no_stamina", "blocking": false}
	if caster.stats.stamina < rules.block_min_stamina - 0.0001:
		return {"ok": false, "reason": "stamina", "blocking": false}
	caster.start_block(block_ability_def())
	return {"ok": true, "blocking": caster.is_blocking()}


## Starts a short dash toward the cursor direction. The dash spends stamina,
## moves at a fixed speed for dashDurationSeconds (ignoring steering, jump and
## gravity) and has its own cooldown. `aim` uses the same "dir" as attacks:
## the horizontal sign of the direction picks the dash side.
## Returns {ok: true, ...} or {ok: false, reason} with reason "downed",
## "frozen", "stunned", "blocking", "casting", "dashing", "cooldown",
## "no_stamina" or "stamina".
func try_dash(caster: Combatant, aim: Dictionary = {}) -> Dictionary:
	if caster == null:
		return {"ok": false, "reason": "no_caster"}
	if not caster.is_targetable():
		return {"ok": false, "reason": "downed"}
	if caster.is_frozen():
		return {"ok": false, "reason": "frozen"}
	if caster.is_stunned():
		return {"ok": false, "reason": "stunned"}
	if caster.is_blocking():
		return {"ok": false, "reason": "blocking"}
	if is_casting(caster.id):
		return {"ok": false, "reason": "casting"}
	if caster.dash_time_left > 0.0:
		return {"ok": false, "reason": "dashing"}
	if caster.dash_cooldown > 0.0:
		return {"ok": false, "reason": "cooldown", "remaining": snappedf(caster.dash_cooldown, 0.01)}
	if caster.stats.max_stamina() <= 0.0:
		return {"ok": false, "reason": "no_stamina"}
	if caster.stats.stamina < rules.dash_stamina_cost - 0.0001:
		return {"ok": false, "reason": "stamina"}
	var dir: Vector2 = aim.get("dir", Vector2(float(caster.facing), 0.0))
	var dx := int(caster.facing)
	if dir.length_squared() > 0.0001 and absf(dir.x) > 0.01:
		dx = 1 if dir.x > 0.0 else -1
	caster.stats.stamina = maxf(0.0, caster.stats.stamina - rules.dash_stamina_cost)
	caster.stamina_regen_delay = rules.stamina_regen_delay_seconds
	caster.dash_dir_x = dx
	caster.dash_time_left = maxf(0.02, rules.dash_duration_seconds)
	caster.dash_speed = rules.dash_distance / maxf(0.02, rules.dash_duration_seconds)
	caster.dash_cooldown = rules.dash_cooldown_seconds
	caster.facing = dx
	_push("dash_started", {
		"caster_id": caster.id,
		"team": caster.team,
		"direction": Vector2(float(dx), 0.0),
		"distance": rules.dash_distance,
		"duration": rules.dash_duration_seconds,
		"stamina_cost": rules.dash_stamina_cost,
		"position": caster.center(),
	})
	return {
		"ok": true,
		"direction": Vector2(float(dx), 0.0),
		"distance": rules.dash_distance,
		"duration": caster.dash_time_left,
		"cooldown": rules.dash_cooldown_seconds,
		"staminaCost": rules.dash_stamina_cost,
	}


## Resolves aim data for an ability: clamps aimed points to the ability range,
## picks the ally nearest the cursor for cursor-ally shields and applies the
## cast time of the caller's slot.
func _normalize_aim(caster: Combatant, ability: Dictionary, aim: Dictionary) -> Dictionary:
	var out: Dictionary = aim.duplicate(true)
	var origin: Vector2 = caster.position
	var dir: Vector2 = out.get("dir", Vector2(caster.facing, -0.35))
	if dir.length_squared() < 0.0001:
		dir = Vector2(caster.facing, 0.0)
	dir = dir.normalized()
	out["dir"] = dir
	var range_max := float(ability.get("range", 0.0))
	var targeting := str(ability.get("targeting", ""))
	if targeting == "aimed_point" or targeting == "cursor_area":
		var point: Vector2 = out.get("point", origin + dir * (range_max if range_max > 0.0 else 200.0))
		if range_max > 0.0:
			var reach := point - origin
			if reach.length() > range_max:
				point = origin + reach.normalized() * range_max
		out["point"] = point
		if absf(dir.x) > 0.05:
			caster.facing = 1 if dir.x > 0.0 else -1
	elif targeting == "cursor_ally_or_self" or targeting == "cursor_ally":
		var cursor: Vector2 = out.get("point", origin + dir * minf(range_max, 160.0) if range_max > 0.0 else origin + dir * 120.0)
		if range_max > 0.0:
			var reach2 := cursor - origin
			if reach2.length() > range_max:
				cursor = origin + reach2.normalized() * range_max
		out["point"] = cursor
		out["target_id"] = _pick_ally(caster, cursor, float(ability.get("radius", 70.0)), range_max, str(out.get("target_id", "")))
		if absf(dir.x) > 0.05:
			caster.facing = 1 if dir.x > 0.0 else -1
	elif targeting == "aimed_direction":
		if absf(dir.x) > 0.05:
			caster.facing = 1 if dir.x > 0.0 else -1
	return out


## Preview helper for the aim UI: returns the ally id that Shield would pick
## for the given cursor point (never changes state).
func preview_ally_selector(caster: Combatant, cursor: Vector2, pick_radius: float, range_max: float) -> String:
	if caster == null:
		return ""
	return _pick_ally(caster, cursor, pick_radius, range_max, "")


## Picks the ally closest to the cursor within `pick_radius` and within range.
## Falls back to the caster (self) when no ally is close enough.
func _pick_ally(caster: Combatant, cursor: Vector2, pick_radius: float, range_max: float, requested_id: String = "") -> String:
	if requested_id != "" and by_id.has(requested_id):
		var requested: Combatant = by_id[requested_id]
		if requested.team == caster.team and requested.is_targetable() and _within_range(caster, requested, range_max):
			return requested.id
	var best_id := caster.id
	var best_dist := pick_radius
	for entry in combatants:
		var c: Combatant = entry
		if c == caster or c.team != caster.team or not c.is_targetable():
			continue
		if not _within_range(caster, c, range_max):
			continue
		var d: float = c.center().distance_to(cursor)
		if d <= best_dist:
			best_dist = d
			best_id = c.id
	return best_id


func _within_range(caster: Combatant, target: Combatant, range_max: float) -> bool:
	if range_max <= 0.0:
		return true
	return caster.center().distance_to(target.center()) <= range_max + 0.5


## Cooldown that starts when an ability completes. Weapon-like attacks divide
## their data cooldown by the caster's attack speed multiplier, so attack speed
## buffs make them faster; spells keep their fixed cooldown.
func effective_cooldown(caster: Combatant, ability: Dictionary) -> float:
	var base_cd := float(ability.get("cooldownSeconds", 0.0))
	if base_cd <= 0.0:
		return 0.0
	if caster != null and str(ability.get("kind", "")) in ATTACK_COOLDOWN_KINDS:
		return maxf(rules.min_attack_interval, base_cd / caster.stats.attack_speed_multiplier())
	return base_cd


func _complete_cast(caster: Combatant, ability: Dictionary, aim: Dictionary) -> Dictionary:
	var ability_id := str(ability.get("id", ""))
	caster.cooldowns[ability_id] = maxf(0.001, effective_cooldown(caster, ability))
	var result := _apply_effect(caster, ability, aim)
	_emit(cast_completed, "cast_completed", {
		"caster_id": caster.id,
		"team": caster.team,
		"ability_id": ability_id,
		"ability_name": str(ability.get("name", "")),
		"ability_kind": str(ability.get("kind", "")),
		"color": ability_color(ability).to_html(false),
		"vfx": str(ability.get("vfx", "")),
		"position": caster.center(),
		"aim_point": aim.get("point", caster.center()),
		"target_id": str(aim.get("target_id", "")),
		"result": result,
	})
	return result


func _update_casts(delta: float) -> void:
	var i := casts.size() - 1
	while i >= 0:
		var cast: Dictionary = casts[i]
		var caster: Combatant = by_id.get(cast["caster_id"])
		var ability: Dictionary = cast["ability"]
		if caster == null or not caster.is_targetable():
			casts.remove_at(i)
			_push("cast_cancelled", {"caster_id": str(cast["caster_id"]), "ability_id": str(ability.get("id", "")), "ability_name": str(ability.get("name", "")), "reason": "downed"})
			i -= 1
			continue
		if caster.is_frozen() or caster.is_stunned():
			casts.remove_at(i)
			# Interrupted casts do not start a cooldown and refund the mana cost.
			var cost := float(ability.get("manaCost", 0.0))
			if cost > 0.0:
				caster.stats.mana = minf(caster.stats.max_mana(), caster.stats.mana + cost)
			_push("cast_cancelled", {"caster_id": caster.id, "ability_id": str(ability.get("id", "")), "ability_name": str(ability.get("name", "")), "reason": "interrupted"})
			i -= 1
			continue
		cast["remaining"] = float(cast["remaining"]) - delta
		if float(cast["remaining"]) <= 0.000001:
			casts.remove_at(i)
			_complete_cast(caster, ability, cast["aim"])
		i -= 1


# ---------------------------------------------------------------------------
# Ability effects
# ---------------------------------------------------------------------------

func _apply_effect(caster: Combatant, ability: Dictionary, aim: Dictionary) -> Dictionary:
	var kind := str(ability.get("kind", ""))
	match kind:
		"projectile":
			return _spawn_projectile(caster, ability, aim)
		"melee_arc":
			return _resolve_melee(caster, ability, aim)
		"direct_damage":
			return _resolve_direct_damage(caster, ability, aim)
		"area_damage":
			return _resolve_area_damage(caster, ability, aim)
		"area_barrage":
			return _spawn_area(caster, ability, aim)
		"area_heal":
			return _resolve_area_heal(caster, ability, aim)
		"direct_heal":
			return _resolve_direct_heal(caster, ability, aim)
		"shield":
			return _resolve_shield(caster, ability, aim)
		"self_buff":
			return _resolve_self_buff(caster, ability)
		"area_freeze":
			return _resolve_area_freeze(caster, ability, aim)
		"damage_over_time":
			return _resolve_dot(caster, ability, aim)
		"aoe_self":
			return _resolve_aoe_self(caster, ability)
		"ally_buff":
			return _resolve_ally_buff(caster, ability)
		"block":
			caster.start_block(ability)
			return {"block": true, "duration": float(ability.get("durationSeconds", 0.0))}
	push_warning("CombatEngine: unsupported ability kind '%s' (%s)" % [kind, str(ability.get("id", ""))])
	return {"unsupported": kind}


func ability_color(ability: Dictionary) -> Color:
	if ability.has("color"):
		return Color(str(ability["color"]))
	var vfx := str(ability.get("vfx", ""))
	if VFX_COLORS.has(vfx):
		return Color(str(VFX_COLORS[vfx]))
	return Color(DEFAULT_PROJECTILE_COLOR)


func _attack_dir(caster: Combatant, aim: Dictionary) -> Vector2:
	var dir: Vector2 = aim.get("dir", Vector2(caster.facing, 0.0))
	if dir.length_squared() < 0.0001:
		dir = Vector2(caster.facing, 0.0)
	dir = dir.normalized()
	if absf(dir.x) > 0.05:
		caster.facing = 1 if dir.x > 0.0 else -1
	return dir


## Applies optional crowd control fields (slowPercent, slowDurationSeconds,
## stunSeconds) carried by an ability to one target.
func _apply_ability_cc(caster: Combatant, ability: Dictionary, target: Combatant) -> void:
	var slow_percent := float(ability.get("slowPercent", 0.0))
	var slow_seconds := float(ability.get("slowDurationSeconds", 0.0))
	if slow_percent > 0.0 and slow_seconds > 0.0:
		target.apply_slow(slow_percent, slow_seconds, str(ability.get("id", "ability")) + "_slow")
	var stun_seconds := float(ability.get("stunSeconds", 0.0))
	if stun_seconds > 0.0:
		target.apply_stun(stun_seconds, caster.id)


func _resolve_melee(caster: Combatant, ability: Dictionary, aim: Dictionary) -> Dictionary:
	var dir := _attack_dir(caster, aim)
	var reach := float(ability.get("range", 40.0))
	var half_arc := deg_to_rad(float(ability.get("arcDegrees", 120.0)) * 0.5)
	var attacker_stats := caster.stats.snapshot()
	var hits: Array = []
	var requested := str(aim.get("target_id", ""))
	var targeted: bool = requested != "" and by_id.has(requested) and (by_id[requested] as Combatant).team != caster.team
	for entry in _melee_targets(caster, aim):
		var target: Combatant = entry
		if not target.is_targetable():
			continue
		var to_target: Vector2 = target.center() - caster.center()
		var dist := to_target.length()
		if dist > reach + target.body_size.x * 0.4:
			continue
		# A directly selected target is hit without the arc check (target lock).
		if not targeted and dist > 6.0 and not _in_arc(dir, to_target / dist, half_arc):
			continue
		var knock_dir := to_target.normalized() if dist > 0.001 else dir
		var info := target.take_damage(attacker_stats, ability, {"knockback_dir": knock_dir, "source_id": caster.id})
		if not bool(info.get("ignored", false)):
			hits.append(info)
			_apply_ability_cc(caster, ability, target)
	return {"hits": hits, "hitCount": hits.size(), "direction": dir, "origin": caster.center(), "range": reach, "arcDegrees": float(ability.get("arcDegrees", 120.0)), "vfx": str(ability.get("vfx", "")), "color": ability_color(ability).to_html(false)}


func _melee_targets(caster: Combatant, aim: Dictionary) -> Array:
	var requested := str(aim.get("target_id", ""))
	if requested != "" and by_id.has(requested):
		var target: Combatant = by_id[requested]
		if target.team != caster.team:
			return [target]
	return opposing(caster.team)


static func _in_arc(dir: Vector2, to_target_dir: Vector2, half_arc: float) -> bool:
	if half_arc >= PI:
		return true
	return dir.dot(to_target_dir) >= cos(half_arc) - 0.0001


func _resolve_direct_damage(caster: Combatant, ability: Dictionary, aim: Dictionary) -> Dictionary:
	var target: Combatant = null
	var requested := str(aim.get("target_id", ""))
	if requested != "" and by_id.has(requested):
		target = by_id[requested]
	if target == null or target.team == caster.team or not target.is_targetable():
		return {"hits": [], "hitCount": 0}
	if float(ability.get("range", 0.0)) > 0.0 and not _within_range(caster, target, float(ability.get("range", 0.0))):
		return {"hits": [], "hitCount": 0}
	var dir := (target.center() - caster.center()).normalized()
	var info := target.take_damage(caster.stats.snapshot(), ability, {"knockback_dir": dir, "source_id": caster.id})
	var hits: Array = []
	if not bool(info.get("ignored", false)):
		hits.append(info)
		_apply_ability_cc(caster, ability, target)
	return {"hits": hits, "hitCount": hits.size()}


func _resolve_direct_heal(caster: Combatant, ability: Dictionary, aim: Dictionary) -> Dictionary:
	var target: Combatant = caster
	var requested := str(aim.get("target_id", ""))
	if requested != "" and by_id.has(requested):
		var cand: Combatant = by_id[requested]
		if cand.team == caster.team and cand.is_targetable() and _within_range(caster, cand, float(ability.get("range", 0.0))):
			target = cand
	var info := target.heal(float(ability.get("healing", 0.0)), caster.id, str(ability.get("id", "")))
	return {"target_id": target.id, "healed": [info] if not bool(info.get("ignored", false)) else []}


func _resolve_area_heal(caster: Combatant, ability: Dictionary, aim: Dictionary) -> Dictionary:
	var center: Vector2 = aim.get("point", caster.position)
	var radius := float(ability.get("radius", 100.0))
	var amount := float(ability.get("healing", 0.0))
	var healed: Array = []
	for entry in combatants:
		var c: Combatant = entry
		if c.team != caster.team or not c.is_targetable():
			continue
		if c.center().distance_to(center) > radius + c.body_size.x * 0.4:
			continue
		var info := c.heal(amount, caster.id, str(ability.get("id", "")))
		if not bool(info.get("ignored", false)):
			healed.append(info)
	var ev := {
		"area_id": 0,
		"owner_id": caster.id,
		"ability_id": str(ability.get("id", "")),
		"ability_name": str(ability.get("name", "")),
		"kind": "heal",
		"position": center,
		"radius": radius,
		"duration": 0.55,
		"color": ability_color(ability).to_html(false),
		"healed_count": healed.size(),
		"affected": _ids_of(healed),
	}
	_emit(area_pulse, "area_pulse", ev)
	return {"position": center, "radius": radius, "healed": healed, "healedCount": healed.size()}


func _resolve_area_damage(caster: Combatant, ability: Dictionary, aim: Dictionary) -> Dictionary:
	var center: Vector2 = aim.get("point", caster.center())
	var radius := float(ability.get("radius", 80.0))
	var attacker_stats := caster.stats.snapshot()
	var hits: Array = []
	for entry in opposing(caster.team):
		var c: Combatant = entry
		if not c.is_targetable():
			continue
		if c.center().distance_to(center) > radius + c.body_size.x * 0.4:
			continue
		var info := c.take_damage(attacker_stats, ability, {"knockback_dir": c.center() - center, "source_id": caster.id})
		if not bool(info.get("ignored", false)):
			hits.append(info)
			_apply_ability_cc(caster, ability, c)
	var ev := {
		"area_id": 0,
		"owner_id": caster.id,
		"ability_id": str(ability.get("id", "")),
		"ability_name": str(ability.get("name", "")),
		"kind": "damage",
		"position": center,
		"radius": radius,
		"duration": 0.45,
		"color": ability_color(ability).to_html(false),
		"hit_count": hits.size(),
		"affected": _ids_of(hits),
	}
	_emit(area_pulse, "area_pulse", ev)
	return {"position": center, "radius": radius, "hits": hits, "hitCount": hits.size()}


func _resolve_area_freeze(caster: Combatant, ability: Dictionary, aim: Dictionary) -> Dictionary:
	var center: Vector2 = aim.get("point", caster.center())
	var radius := float(ability.get("radius", 120.0))
	var freeze_seconds := float(ability.get("freezeSeconds", 3.0))
	var attacker_stats := caster.stats.snapshot()
	var affected: Array = []
	var hits: Array = []
	for entry in opposing(caster.team):
		var c: Combatant = entry
		if not c.is_targetable():
			continue
		if c.center().distance_to(center) > radius + c.body_size.x * 0.4:
			continue
		# Ice Blast deals its direct damage first, then tries to freeze.
		var info := c.take_damage(attacker_stats, ability, {"knockback_dir": Vector2.ZERO, "source_id": caster.id})
		if bool(info.get("ignored", false)):
			continue
		hits.append(info)
		if not c.is_targetable():
			affected.append({"target_id": c.id, "frozen": false, "dead": true})
			continue
		if c.is_boss:
			c.apply_slow(rules.boss_freeze_slow_percent, rules.boss_freeze_slow_seconds, "freeze_boss")
			affected.append({"target_id": c.id, "frozen": false, "slowed": true, "slowPercent": rules.boss_freeze_slow_percent})
		elif c.apply_freeze(freeze_seconds):
			affected.append({"target_id": c.id, "frozen": true, "seconds": freeze_seconds})
		else:
			_push("freeze_immune", {"target_id": c.id, "target": c, "position": c.center(), "ability_id": str(ability.get("id", ""))})
			affected.append({"target_id": c.id, "frozen": false, "immune": true})
		# Optional slow fields (Ice Blast: 30% for 2 s) stack as a separate slow entry.
		_apply_ability_cc(caster, ability, c)
	var ev := {
		"area_id": 0,
		"owner_id": caster.id,
		"ability_id": str(ability.get("id", "")),
		"ability_name": str(ability.get("name", "")),
		"kind": "freeze",
		"position": center,
		"radius": radius,
		"duration": 0.55,
		"color": ability_color(ability).to_html(false),
		"affected": affected,
		"hits": hits,
		"hit_count": hits.size(),
		"freeze_seconds": freeze_seconds,
	}
	_emit(area_pulse, "area_pulse", ev)
	return {"position": center, "radius": radius, "hits": hits, "affected": affected}


## Applies a damage-over-time effect to one enemy target (ability kind
## "damage_over_time"): per-tick damage = baseDamage + caster damage x
## damageScale, ticks every tickIntervalSeconds for durationSeconds.
func _resolve_dot(caster: Combatant, ability: Dictionary, aim: Dictionary) -> Dictionary:
	var target: Combatant = null
	var requested := str(aim.get("target_id", ""))
	if requested != "" and by_id.has(requested):
		target = by_id[requested]
	if target == null or target.team == caster.team or not target.is_targetable():
		return {"applied": false, "target_id": ""}
	if float(ability.get("range", 0.0)) > 0.0 and not _within_range(caster, target, float(ability.get("range", 0.0))):
		return {"applied": false, "target_id": ""}
	var duration := maxf(0.1, float(ability.get("durationSeconds", 4.0)))
	var interval := maxf(0.05, float(ability.get("tickIntervalSeconds", 1.0)))
	var dot_ability := ability.duplicate(true)
	if not dot_ability.has("knockback") or float(dot_ability.get("knockback", 0.0)) < 0.0:
		dot_ability["knockback"] = 0.0
	target.apply_dot(caster.stats.snapshot(), dot_ability, duration, interval, caster.id)
	return {"applied": true, "target_id": target.id, "duration": duration, "interval": interval}


## Self-centred ground area (Bandit Brute "Ground Slam"): hits every opposing
## combatant whose feet are within `radius` on the ground line. Works on the
## hero team only, so ropes and other enemies are never hurt by it.
func _resolve_aoe_self(caster: Combatant, ability: Dictionary) -> Dictionary:
	var center := Vector2(caster.position.x, caster.position.y - 2.0)
	var radius := float(ability.get("radius", 100.0))
	var attacker_stats := caster.stats.snapshot()
	var hits: Array = []
	for entry in opposing(caster.team):
		var c: Combatant = entry
		if not c.is_targetable():
			continue
		if absf(c.position.x - caster.position.x) > radius + c.body_size.x * 0.4:
			continue
		var dir := Vector2(c.position.x - caster.position.x, 0.0)
		var info := c.take_damage(attacker_stats, ability, {"knockback_dir": dir, "source_id": caster.id})
		if not bool(info.get("ignored", false)):
			hits.append(info)
			_apply_ability_cc(caster, ability, c)
	var ev := {
		"area_id": 0,
		"owner_id": caster.id,
		"ability_id": str(ability.get("id", "")),
		"ability_name": str(ability.get("name", "")),
		"kind": "damage",
		"position": center,
		"radius": radius,
		"duration": 0.5,
		"color": ability_color(ability).to_html(false),
		"vfx": str(ability.get("vfx", "")),
		"hit_count": hits.size(),
		"affected": _ids_of(hits),
	}
	_emit(area_pulse, "area_pulse", ev)
	return {"position": center, "radius": radius, "hits": hits, "hitCount": hits.size()}


## Temporary combat buff for nearby allies (Bandit Commander "Rallying Cry").
## Applies the ability's buffModifiers to every living ally inside `radius`,
## never to the caster and never to opposing combatants.
func _resolve_ally_buff(caster: Combatant, ability: Dictionary) -> Dictionary:
	var radius := float(ability.get("radius", 200.0))
	var def := buff_def_from_ability(ability)
	def["durationSeconds"] = float(ability.get("durationSeconds", 5.0))
	var buffed: Array = []
	for entry in combatants:
		var c: Combatant = entry
		# Same-team bandits only: never the caster, dummies or civilian ropes.
		if c == caster or c.team != caster.team or not c.is_targetable() or not c.is_ai_enemy:
			continue
		if absf(c.position.x - caster.position.x) > radius:
			continue
		var action := c.apply_buff(def, caster.id)
		if action != "ignored":
			buffed.append({"target_id": c.id, "action": action, "name": c.display_name})
	var ev := {
		"area_id": 0,
		"owner_id": caster.id,
		"ability_id": str(ability.get("id", "")),
		"ability_name": str(ability.get("name", "")),
		"kind": "rally",
		"position": caster.center(),
		"radius": radius,
		"duration": 0.6,
		"color": ability_color(ability).to_html(false),
		"vfx": str(ability.get("vfx", "")),
		"buffed": buffed,
		"buffed_count": buffed.size(),
	}
	_emit(area_pulse, "area_pulse", ev)
	return {"buff_id": str(def["id"]), "duration": float(def["durationSeconds"]), "buffed": buffed, "buffedCount": buffed.size()}


func _resolve_shield(caster: Combatant, ability: Dictionary, aim: Dictionary) -> Dictionary:
	var target: Combatant = caster
	var requested := str(aim.get("target_id", ""))
	if requested != "" and by_id.has(requested):
		var cand: Combatant = by_id[requested]
		if cand.team == caster.team and cand.is_targetable() and _within_range(caster, cand, float(ability.get("range", 0.0))):
			target = cand
	var pool := float(ability.get("shield", 0.0))
	var duration := float(ability.get("durationSeconds", 5.0))
	target.add_shield(pool, duration, caster.id, str(ability.get("name", "Shield")))
	return {"target_id": target.id, "shield": pool, "duration": duration}


## Builds a buff definition from a self-buff ability (buffModifiers use the same
## percent units as buffs.json modifiers).
static func buff_def_from_ability(ability: Dictionary) -> Dictionary:
	return {
		"id": str(ability.get("buffId", str(ability.get("id", "buff")) + "_buff")),
		"name": str(ability.get("name", "Buff")),
		"durationSeconds": float(ability.get("durationSeconds", 5.0)),
		"modifiers": (ability.get("buffModifiers", {}) as Dictionary).duplicate(true),
		"color": str(ability.get("color", "#e2b85b")),
		"applyVfx": str(ability.get("vfx", "")),
		"expireVfx": "buff_expire",
	}


func _resolve_self_buff(caster: Combatant, ability: Dictionary) -> Dictionary:
	var def := buff_def_from_ability(ability)
	var action := caster.apply_buff(def, caster.id)
	return {"buff_id": str(def["id"]), "action": action, "duration": float(def["durationSeconds"])}


# ---------------------------------------------------------------------------
# Projectiles
# ---------------------------------------------------------------------------

func _spawn_projectile(caster: Combatant, ability: Dictionary, aim: Dictionary) -> Dictionary:
	var dir := _attack_dir(caster, aim)
	# The shot leaves the weapon (bow, staff, hand), not the body centre.
	var origin: Vector2 = caster.projectile_origin(ability)
	var point: Variant = aim.get("point", null)
	var aim_point := Vector2.INF
	if point is Vector2:
		aim_point = point as Vector2
	elif point is Dictionary:
		aim_point = Vector2(float((point as Dictionary).get("x", origin.x)), float((point as Dictionary).get("y", origin.y)))
	if aim_point != Vector2.INF:
		# Aim from the weapon to the cursor point so the shot still flies
		# through the point the player aimed at.
		var to_point: Vector2 = aim_point - origin
		if to_point.length_squared() > 4.0:
			dir = to_point.normalized()
			if absf(dir.x) > 0.05:
				caster.facing = 1 if dir.x > 0.0 else -1
	var p := CombatProjectile.new()
	p.id = next_id
	next_id += 1
	p.owner_id = caster.id
	p.team = caster.team
	p.ability = ability.duplicate(true)
	p.owner_stats = caster.stats.snapshot()
	p.position = origin
	p.direction = dir
	p.speed = maxf(1.0, float(ability.get("projectileSpeed", 420.0)))
	p.radius = maxf(1.0, float(ability.get("projectileRadius", 6.0)))
	p.max_range = maxf(1.0, float(ability.get("range", 480.0)))
	if aim_point != Vector2.INF and bool(ability.get("lockAimPoint", false)):
		# Locked landing point (boss Blazing Flask): the shot stops at the marked
		# point when it hits nothing on the way, so the blast lands where shown.
		p.max_range = minf(p.max_range, maxf(1.0, origin.distance_to(aim_point)))
	p.splash_radius = float(ability.get("splashRadius", 0.0))
	p.splash_scale = float(ability.get("splashDamageScale", 0.0))
	p.vfx = str(ability.get("vfx", "projectile"))
	p.color = ability_color(ability)
	projectiles.append(p)
	_emit(projectile_spawned, "projectile_spawned", {
		"projectile": p,
		"projectile_id": p.id,
		"owner_id": caster.id,
		"ability_id": str(ability.get("id", "")),
		"position": p.position,
		"direction": dir,
		"speed": p.speed,
		"vfx": p.vfx,
		"color": p.color.to_html(false),
	})
	return {"projectile_id": p.id, "direction": dir, "speed": p.speed, "range": p.max_range}


func _splash_ability(ability: Dictionary) -> Dictionary:
	var splash := ability.duplicate(true)
	splash["damageScale"] = float(ability.get("splashDamageScale", 0.0))
	splash["baseDamage"] = 0.0
	splash["knockback"] = 0.0
	splash["slowPercent"] = 0.0
	splash["stunSeconds"] = 0.0
	return splash


func _apply_projectile_splash(p: CombatProjectile, center: Vector2, exclude_id: String) -> Array:
	var hits: Array = []
	if p.splash_radius <= 0.0:
		return hits
	var splash := _splash_ability(p.ability)
	for entry in opposing(p.team):
		var c: Combatant = entry
		if c.id == exclude_id or not c.is_targetable():
			continue
		if c.center().distance_to(center) > p.splash_radius + c.body_size.x * 0.4:
			continue
		var info := c.take_damage(p.owner_stats, splash, {"knockback_dir": c.center() - center, "source_id": p.owner_id, "ability_id": str(p.ability.get("id", ""))})
		if not bool(info.get("ignored", false)):
			hits.append(info)
			_emit(projectile_hit, "projectile_hit", {
				"projectile_id": p.id,
				"owner_id": p.owner_id,
				"ability_id": str(p.ability.get("id", "")),
				"target_id": c.id,
				"damage": info,
				"position": c.center(),
				"splash": true,
				"direction": p.direction,
			})
	_emit(area_pulse, "area_pulse", {
		"area_id": 0,
		"owner_id": p.owner_id,
		"ability_id": str(p.ability.get("id", "")),
		"kind": "splash",
		"position": center,
		"radius": p.splash_radius,
		"duration": 0.3,
		"color": p.color.to_html(false),
	})
	return hits


func _update_projectiles(delta: float) -> void:
	var i := projectiles.size() - 1
	while i >= 0:
		var p: CombatProjectile = projectiles[i]
		if p.alive:
			var step := p.speed * delta
			p.life += delta
			var hit_target: Combatant = null
			# Move in small sub-steps so a fast projectile cannot tunnel through a hurtbox.
			var sample_count := maxi(1, int(ceil(step / maxf(5.0, p.radius))))
			var sub_step := step / float(sample_count)
			for _sample in range(sample_count):
				var sub_len := sub_step
				if bool(p.ability.get("lockAimPoint", false)):
					# Locked landing point: stop exactly on the point, not one step past it.
					sub_len = minf(sub_step, maxf(0.0, p.max_range - p.traveled))
				if sub_len > 0.0:
					p.position += p.direction * sub_len
					p.traveled += sub_len
				var best := INF
				for entry in combatants:
					var c: Combatant = entry
					if c.team == p.team or not c.is_targetable():
						continue
					if c.hurtbox_rect().grow(p.radius).has_point(p.position):
						var d: float = p.position.distance_squared_to(c.center())
						if d < best:
							best = d
							hit_target = c
				if hit_target != null:
					break
			if hit_target != null:
				var info := hit_target.take_damage(p.owner_stats, p.ability, {"knockback_dir": p.direction, "source_id": p.owner_id})
				if not bool(info.get("ignored", false)):
					_emit(projectile_hit, "projectile_hit", {
						"projectile_id": p.id,
						"owner_id": p.owner_id,
						"ability_id": str(p.ability.get("id", "")),
						"target_id": hit_target.id,
						"damage": info,
						"position": p.position,
						"splash": false,
						"direction": p.direction,
					})
					if not bool(info.get("blocked", false)):
						_apply_projectile_cc(p, hit_target)
				_apply_projectile_splash(p, p.position, hit_target.id)
				p.alive = false
			elif p.traveled >= p.max_range:
				_apply_projectile_splash(p, p.position, "")
				p.alive = false
				_emit(projectile_expired, "projectile_expired", {"projectile_id": p.id, "owner_id": p.owner_id, "ability_id": str(p.ability.get("id", "")), "position": p.position, "reason": "range"})
			elif p.position.x < bounds.position.x - 32.0 or p.position.x > bounds.end.x + 32.0:
				p.alive = false
				_emit(projectile_expired, "projectile_expired", {"projectile_id": p.id, "owner_id": p.owner_id, "ability_id": str(p.ability.get("id", "")), "position": p.position, "reason": "bounds"})
		if not p.alive:
			projectiles.remove_at(i)
		i -= 1


func _apply_projectile_cc(p: CombatProjectile, target: Combatant) -> void:
	var slow_percent := float(p.ability.get("slowPercent", 0.0))
	var slow_seconds := float(p.ability.get("slowDurationSeconds", 0.0))
	if slow_percent > 0.0 and slow_seconds > 0.0:
		target.apply_slow(slow_percent, slow_seconds, str(p.ability.get("id", "projectile")) + "_slow")
	var stun_seconds := float(p.ability.get("stunSeconds", 0.0))
	if stun_seconds > 0.0:
		target.apply_stun(stun_seconds, p.owner_id)


# ---------------------------------------------------------------------------
# Area effects (area_barrage)
# ---------------------------------------------------------------------------

func _spawn_area(caster: Combatant, ability: Dictionary, aim: Dictionary) -> Dictionary:
	var center: Vector2 = aim.get("point", caster.center())
	var visible_y: float = aim.get("visible_y", center.y)
	var ticks := maxi(1, int(ability.get("ticks", 5)))
	var duration := maxf(0.1, float(ability.get("durationSeconds", 1.0)))
	var interval := float(ability.get("tickIntervalSeconds", duration / float(ticks)))
	if interval <= 0.0:
		interval = duration / float(ticks)
	var a := {
		"id": next_id,
		"owner_id": caster.id,
		"team": caster.team,
		"ability": ability.duplicate(true),
		"owner_stats": caster.stats.snapshot(),
		"position": center,
		"visible_y": visible_y,
		"radius": float(ability.get("radius", 120.0)),
		"remaining": duration,
		"duration": duration,
		"tick_interval": interval,
		"timer": interval,
		"ticks_total": ticks,
		"ticks_left": ticks,
		"ticks_done": 0,
		"vfx": str(ability.get("vfx", "area")),
		"color": ability_color(ability).to_html(false),
	}
	next_id += 1
	areas.append(a)
	_emit(area_spawned, "area_spawned", {
		"area": a,
		"area_id": int(a["id"]),
		"owner_id": caster.id,
		"ability_id": str(ability.get("id", "")),
		"ability_name": str(ability.get("name", "")),
		"position": center,
		"visible_y": visible_y,
		"radius": a["radius"],
		"duration": duration,
		"ticks": ticks,
		"tick_interval": interval,
		"vfx": a["vfx"],
		"color": a["color"],
	})
	return {"area_id": int(a["id"]), "position": center, "radius": a["radius"], "duration": duration, "ticks": ticks}


func _damage_area_tick(a: Dictionary) -> void:
	var ability: Dictionary = a["ability"]
	var origin: Vector2 = a["position"]
	var radius := float(a["radius"])
	var hits: Array = []
	for entry in opposing(str(a["team"])):
		var c: Combatant = entry
		if not c.is_targetable():
			continue
		if c.center().distance_to(origin) > radius + c.body_size.x * 0.4:
			continue
		var info := c.take_damage(a["owner_stats"], ability, {"knockback_dir": Vector2.ZERO, "source_id": str(a["owner_id"])})
		if not bool(info.get("ignored", false)):
			hits.append(info)
			var slow_percent := float(ability.get("slowPercent", 0.0))
			var slow_seconds := float(ability.get("slowDurationSeconds", 0.0))
			if slow_percent > 0.0 and slow_seconds > 0.0:
				c.apply_slow(slow_percent, slow_seconds, str(ability.get("id", "area")) + "_slow")
	_emit(area_tick, "area_tick", {
		"area_id": int(a["id"]),
		"owner_id": str(a["owner_id"]),
		"ability_id": str(ability.get("id", "")),
		"position": origin,
		"visible_y": a.get("visible_y", origin.y),
		"radius": radius,
		"tick": int(a["ticks_done"]),
		"ticks": int(a["ticks_total"]),
		"hits": hits,
		"hitCount": hits.size(),
	})


func _update_areas(delta: float) -> void:
	var i := areas.size() - 1
	while i >= 0:
		var a: Dictionary = areas[i]
		a["remaining"] = float(a["remaining"]) - delta
		a["timer"] = float(a["timer"]) - delta
		var guard := 0
		while float(a["timer"]) <= 0.0000001 and int(a["ticks_left"]) > 0 and guard < 16:
			guard += 1
			a["timer"] = float(a["timer"]) + float(a["tick_interval"])
			a["ticks_left"] = int(a["ticks_left"]) - 1
			a["ticks_done"] = int(a["ticks_done"]) + 1
			_damage_area_tick(a)
		if float(a["remaining"]) <= 0.0000001 or int(a["ticks_left"]) <= 0:
			areas.remove_at(i)
			_emit(area_expired, "area_expired", {
				"area_id": int(a["id"]),
				"owner_id": str(a["owner_id"]),
				"ability_id": str(a["ability"].get("id", "")),
				"position": a["position"],
				"visible_y": a.get("visible_y", a["position"]),
				"radius": a["radius"],
				"reason": "expired",
			})
		i -= 1


# ---------------------------------------------------------------------------
# Damage over time
# ---------------------------------------------------------------------------

func _on_dot_tick(target: Combatant, dot: Dictionary) -> void:
	if target == null or not target.is_targetable():
		return
	var ability: Dictionary = dot["ability"]
	target.take_damage(dot["snapshot"], ability, {"allow_crit": false, "is_dot": true, "source_id": str(dot.get("source_id", ""))})


# ---------------------------------------------------------------------------
# Movement and main update
# ---------------------------------------------------------------------------

## Moves one combatant horizontally and handles jumping. `axis` is -1..1,
## `jump` true on the frame the jump starts. Frozen or stunned combatants
## cannot move; blocking combatants with blocksAttack stand still, and
## blocksJump stops jumping.
func apply_movement(c: Combatant, delta: float, axis: float, jump: bool = false, sprint: bool = false, crouch: bool = false) -> void:
	if c == null or not c.is_targetable():
		return
	var can_move := true
	if c.is_frozen() or c.is_stunned():
		can_move = false
	if c.is_blocking() and c.blocks_attack():
		can_move = false
	# Dash (Shift): a fixed-speed burst in the dash direction. Steering, jump
	# and gravity wait until the burst ends.
	if c.dash_time_left > 0.0 and can_move:
		# Clamp the step to the remaining dash time so the total travel is exact.
		var dash_step := minf(delta, c.dash_time_left)
		c.dash_time_left = maxf(0.0, c.dash_time_left - delta)
		var dash_x := c.position.x + float(c.dash_dir_x) * c.dash_speed * dash_step
		if terrain != null:
			dash_x = terrain.block_x(c.position.x, dash_x, c.position.y, c.body_size.x * 0.5, c.on_ground)
		c.position.x = dash_x
		if c.on_ground and terrain != null:
			var dash_floor: float = terrain.walk_floor(c.position.x, c.position.y)
			if is_nan(dash_floor):
				c.on_ground = false
				c.jump_velocity = 0.0
				c.drop_ignore_y = -1.0e9
				var dash_below: float = terrain.floor_below(c.position.x, c.position.y)
				if not is_nan(dash_below):
					c.ground_y = dash_below
			else:
				c.position.y = dash_floor
				c.ground_y = dash_floor
				c.drop_ignore_y = -1.0e9
		return
	if absf(axis) < 0.01:
		axis = 0.0
	# Crouch (hold S): the hero stands still while crouched.
	if crouch:
		axis = 0.0
	var prev_x_before_move := c.position.x
	if can_move:
		if axis > 0.0:
			c.facing = 1
		elif axis < 0.0:
			c.facing = -1
		var speed := c.stats.move_speed()
		if sprint:
			speed *= sprint_multiplier
		if axis != 0.0:
			var old_x := c.position.x
			var new_x := old_x + axis * speed * delta
			if terrain != null:
				new_x = terrain.block_x(old_x, new_x, c.position.y, c.body_size.x * 0.5, c.on_ground)
			c.position.x = new_x
	if jump and c.on_ground and can_move and c.stats.move_speed() > 0.0:
		if not (c.is_blocking() and c.blocks_jump()):
			var dropped := false
			if crouch and terrain != null:
				var drop_y: float = terrain.drop_floor(c.position.x, c.position.y)
				if not is_nan(drop_y):
					# Crouch + Jump: drop through the one-way deck to the floor below.
					c.on_ground = false
					c.jump_velocity = 0.0
					c.drop_ignore_y = c.ground_y
					c.ground_y = drop_y
					dropped = true
			if not dropped:
				c.jump_velocity = -jump_speed
				c.on_ground = false
				c.drop_ignore_y = -1.0e9
	if not c.on_ground or c.jump_velocity != 0.0:
		var prev_y := c.position.y
		# Velocity Verlet: same jump apex at 60 Hz (client) and 30 Hz (server);
		# semi-implicit Euler gave 42.7 px here and 40.0 px on the server.
		c.jump_velocity += gravity * delta * 0.5
		c.position.y += c.jump_velocity * delta
		c.jump_velocity += gravity * delta * 0.5
		if terrain == null:
			if c.position.y >= c.ground_y:
				c.position.y = c.ground_y
				c.jump_velocity = 0.0
				c.on_ground = true
		elif c.jump_velocity > 0.0:
			var land: float = terrain.land_floor(c.position.x, prev_y, c.position.y, c.drop_ignore_y)
			if is_nan(land):
				# Low sweep over the low end of a stair ramp: land on the ramp
				# instead of passing into the wedge under the stairs.
				land = terrain.ramp_land(c.position.x, prev_x_before_move, prev_y, c.position.y, c.drop_ignore_y)
			if not is_nan(land):
				c.position.y = land
				c.jump_velocity = 0.0
				c.on_ground = true
				c.ground_y = land
				c.drop_ignore_y = -1.0e9
			else:
				var below: float = terrain.floor_below(c.position.x, prev_y)
				if not is_nan(below):
					c.ground_y = below
		else:
			var below_up: float = terrain.floor_below(c.position.x, prev_y)
			if not is_nan(below_up):
				c.ground_y = below_up
	elif c.on_ground and terrain != null:
		# Walking: follow stairs and small steps, or start falling off an edge.
		var floor_y: float = terrain.walk_floor(c.position.x, c.position.y)
		if is_nan(floor_y):
			c.on_ground = false
			c.jump_velocity = 0.0
			c.drop_ignore_y = -1.0e9
			var below_edge: float = terrain.floor_below(c.position.x, c.position.y)
			if not is_nan(below_edge):
				c.ground_y = below_edge
		else:
			c.position.y = floor_y
			c.ground_y = floor_y
			c.drop_ignore_y = -1.0e9


## Vertical hop physics for AI actors (enemies): the same Velocity Verlet gravity
## and landing rules as the hero in apply_movement. Call every step while the
## actor is airborne (see EnemyAI.update).
func step_actor_vertical(c: Combatant, delta: float) -> void:
	if delta <= 0.0 or (c.on_ground and c.jump_velocity == 0.0):
		return
	var prev_y := c.position.y
	c.jump_velocity += gravity * delta * 0.5
	c.position.y += c.jump_velocity * delta
	c.jump_velocity += gravity * delta * 0.5
	if terrain == null:
		if c.position.y >= c.ground_y:
			c.position.y = c.ground_y
			c.jump_velocity = 0.0
			c.on_ground = true
		return
	if c.jump_velocity > 0.0:
		var land: float = terrain.land_floor(c.position.x, prev_y, c.position.y, c.drop_ignore_y)
		if is_nan(land):
			land = terrain.ramp_land(c.position.x, c.position.x, prev_y, c.position.y, c.drop_ignore_y)
		if not is_nan(land):
			c.position.y = land
			c.jump_velocity = 0.0
			c.on_ground = true
			c.ground_y = land
			c.drop_ignore_y = -1.0e9
		else:
			var below: float = terrain.floor_below(c.position.x, prev_y)
			if not is_nan(below):
				c.ground_y = below
	else:
		var below_up: float = terrain.floor_below(c.position.x, prev_y)
		if not is_nan(below_up):
			c.ground_y = below_up


## Moves an AI actor horizontally with terrain blocking (solid blocks and the
## side of stairs) and settles it on the floor. It does not jump by itself: the
## AI hops over solid obstacles by setting jump_velocity before it walks (see
## EnemyAI._move).
func move_actor_x(c: Combatant, new_x: float) -> void:
	if terrain != null:
		new_x = terrain.block_x(c.position.x, new_x, c.position.y, c.body_size.x * 0.5, c.on_ground)
	c.position.x = new_x
	clamp_to_bounds(c)
	if terrain != null and c.on_ground:
		var floor_y: float = terrain.walk_floor(c.position.x, c.position.y)
		if is_nan(floor_y):
			floor_y = terrain.floor_below(c.position.x, c.position.y)
		if not is_nan(floor_y):
			c.position.y = floor_y
			c.ground_y = floor_y


func clamp_to_bounds(c: Combatant) -> void:
	var half_w := c.body_size.x * 0.5
	if c.position.x < bounds.position.x + half_w:
		c.position.x = bounds.position.x + half_w
		if c.knockback_velocity.x < 0.0:
			c.knockback_velocity.x = 0.0
	elif c.position.x > bounds.end.x - half_w:
		c.position.x = bounds.end.x - half_w
		if c.knockback_velocity.x > 0.0:
			c.knockback_velocity.x = 0.0
	if terrain == null and c.on_ground and c.position.y > c.ground_y:
		c.position.y = c.ground_y


## Advances the whole simulation by delta seconds.
func update(delta: float) -> void:
	if delta <= 0.0:
		return
	# Combatants tick first so timers that start when a cast completes in this
	# step (cooldown, shield, buff) begin at their full value.
	for entry in combatants:
		var c: Combatant = entry
		c.update(delta)
		clamp_to_bounds(c)
	_update_casts(delta)
	_update_areas(delta)
	_update_projectiles(delta)


func _ids_of(infos: Array) -> Array:
	var out: Array = []
	for info in infos:
		out.append(str(info.get("target_id", "")))
	return out


func debug_snapshot() -> Dictionary:
	var list: Array = []
	for entry in combatants:
		var c: Combatant = entry
		list.append(c.to_debug())
	return {
		"time": snappedf(float(Time.get_ticks_msec()), 1.0),
		"combatants": list,
		"projectiles": projectiles.size(),
		"areas": areas.size(),
		"casts": casts.size(),
	}
