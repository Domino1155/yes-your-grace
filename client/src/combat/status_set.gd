class_name StatusSet
extends RefCounted

## Timed combat state for one Combatant: temporary buffs, slows, freeze with
## immunity, stun, shield pool, blocking state and damage-over-time entries.
## Buffs never stack: one entry per buff id, re-applying refreshes its timer.

var buffs: Dictionary = {}      # buff id -> {id, name, remaining, duration, modifiers, color, max_stacks, icon}
var slows: Dictionary = {}      # key -> {percent, remaining}
var dots: Array = []            # {id, name, remaining, interval, timer, snapshot, ability, source_id}

var shield_pool := 0.0
var shield_time := 0.0
var shield_source := ""
var shield_name := ""

var freeze_remaining := 0.0
var freeze_immunity := 0.0
var stun_remaining := 0.0

var blocking := false
var block_ability: Dictionary = {}
var block_time := 0.0           # remaining seconds; 0 with blocking = channel until stopped

var total_time := 0.0


func has_buff(buff_id: String) -> bool:
	return buffs.has(buff_id)


func buff_remaining(buff_id: String) -> float:
	if not buffs.has(buff_id):
		return 0.0
	return float(buffs[buff_id].get("remaining", 0.0))


## Adds a buff or refreshes it when already present (maxStacks is treated as 1
## for every buff: the combat framework never stacks a buff on itself).
## Returns "applied" or "refreshed".
func apply_buff(def: Dictionary) -> String:
	var buff_id := str(def.get("id", "buff"))
	var duration := maxf(0.05, float(def.get("durationSeconds", 5.0)))
	var existed := buffs.has(buff_id)
	var entry := {
		"id": buff_id,
		"name": str(def.get("name", buff_id)),
		"remaining": duration,
		"duration": duration,
		"modifiers": def.get("modifiers", {}).duplicate(true),
		"color": str(def.get("color", "#e2b85b")),
		"max_stacks": 1,
		"icon": str(def.get("icon", "")),
	}
	buffs[buff_id] = entry
	return "refreshed" if existed else "applied"


func strongest_slow_percent() -> float:
	var strongest := 0.0
	for entry in slows.values():
		strongest = maxf(strongest, float(entry.get("percent", 0.0)))
	return strongest


## Sums every active modifier into one dictionary of percent / ratio values.
## Negative move speed from slows and blocking is included here.
func aggregate_modifiers() -> Dictionary:
	var out := {
		"damagePercent": 0.0,
		"attackSpeedPercent": 0.0,
		"moveSpeedPercent": 0.0,
		"damageReductionPercent": 0.0,
		"bonusMaxHpPercent": 0.0,
		"manaRegenPercent": 0.0,
	}
	for entry in buffs.values():
		var mods: Dictionary = entry.get("modifiers", {})
		out["damagePercent"] += float(mods.get("damagePercent", 0.0))
		out["attackSpeedPercent"] += float(mods.get("attackSpeedPercent", 0.0))
		out["moveSpeedPercent"] += float(mods.get("moveSpeedPercent", 0.0))
		out["damageReductionPercent"] += float(mods.get("damageReduction", 0.0))
		out["bonusMaxHpPercent"] += float(mods.get("bonusMaxHpPercent", 0.0))
		out["manaRegenPercent"] += float(mods.get("manaRegenPercent", 0.0))
	out["moveSpeedPercent"] -= strongest_slow_percent()
	if blocking:
		# A guard block (blocksAttack) negates the whole hit in Combatant.take_damage;
		# the capped damage reduction stat is only for partial wards.
		if not bool(block_ability.get("blocksAttack", false)):
			out["damageReductionPercent"] += float(block_ability.get("damageReduction", 0.0)) * 100.0
		out["moveSpeedPercent"] += float(block_ability.get("moveSpeedPercent", 0.0))
	return out


## Advances every timer by delta and returns what changed this step.
func tick(delta: float, immunity_seconds: float) -> Dictionary:
	total_time += delta
	var events := {
		"expired_buffs": [],
		"expired_slows": [],
		"buff_changed": false,
		"freeze_ended": false,
		"stun_ended": false,
		"shield_expired": false,
		"block_ended": false,
	}
	if freeze_immunity > 0.0:
		freeze_immunity = maxf(0.0, freeze_immunity - delta)
	if freeze_remaining > 0.0:
		freeze_remaining -= delta
		if freeze_remaining <= 0.000001:
			freeze_remaining = 0.0
			freeze_immunity = maxf(freeze_immunity, immunity_seconds)
			events["freeze_ended"] = true
	if stun_remaining > 0.0:
		stun_remaining -= delta
		if stun_remaining <= 0.000001:
			stun_remaining = 0.0
			events["stun_ended"] = true

	var expired_slows: Array = []
	for key in slows.keys():
		var entry: Dictionary = slows[key]
		entry["remaining"] = float(entry.get("remaining", 0.0)) - delta
		if float(entry["remaining"]) <= 0.000001:
			expired_slows.append(key)
	for key in expired_slows:
		slows.erase(key)
		events["expired_slows"] = expired_slows

	for buff_id in buffs.keys():
		var entry: Dictionary = buffs[buff_id]
		entry["remaining"] = float(entry.get("remaining", 0.0)) - delta
		if float(entry["remaining"]) <= 0.000001:
			buffs.erase(buff_id)
			events["expired_buffs"].append(buff_id)
			events["buff_changed"] = true

	if shield_pool > 0.0:
		shield_time -= delta
		if shield_time <= 0.000001:
			shield_pool = 0.0
			shield_time = 0.0
			shield_source = ""
			shield_name = ""
			events["shield_expired"] = true

	if blocking and block_time > 0.0:
		block_time -= delta
		if block_time <= 0.000001:
			block_time = 0.0
			blocking = false
			block_ability = {}
			events["block_ended"] = true
	return events


func status_flags() -> Array:
	var flags: Array = []
	if freeze_remaining > 0.0:
		flags.append("frozen")
	if stun_remaining > 0.0:
		flags.append("stunned")
	if blocking:
		flags.append("blocking")
	if strongest_slow_percent() > 0.0:
		flags.append("slowed")
	return flags
