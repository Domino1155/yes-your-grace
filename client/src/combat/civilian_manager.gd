class_name CivilianManager
extends RefCounted

## Phase 4 - captured civilian rescue system (Game Design 9.1 / 9.2).
##
## Pure logic on top of CombatEngine; no scene nodes. One manager owns the
## captured civilians of the running mission:
##
##   Captured            tied, rope intact          state "tied"
##   Rope damaged        rope HP below maximum      state "tied"
##   Freed               rope_break + rescue_stand  state "freed"
##   Waiting for interact indicator on, freed_idle  state "freed"
##   Rewarded            thank_you + rescued_idle   state "rescued"
##
## The civilian itself is never a combatant and never takes damage. Only its
## separate rope hurtbox is a Combatant (Combatant.from_rope), so hero
## attacks, arrows and areas damage the rope through the normal combat
## pipeline. When the rope reaches 0 HP the rope combatant dies and the
## civilian is freed.
##
## Everything comes from shared/data/civilians.json: types (sprite set, rope
## HP, hurtbox, animations, reward table), reward tables and the allow-
## multiple-claims flag. New civilian types or reward tables are data only.
##
## Multiplayer: every state change is emitted as a plain event and the whole
## state can be saved / restored with snapshot() / apply_snapshot(); remote
## outcomes arrive through apply_remote_state(). The manager never rolls a
## reward twice for the same civilian (claim-once).

signal event(ev: Dictionary)

const STATE_TIED := "tied"
const STATE_FREED := "freed"
const STATE_RESCUED := "rescued"

const PHASE_CAPTURED := "captured"
const PHASE_ROPE_DAMAGED := "rope_damaged"
const PHASE_FREED := "freed"
const PHASE_WAITING := "waiting"
const PHASE_REWARDED := "rewarded"

const DEFAULT_WAITING_ANIM := "freed_idle"
const DEFAULT_REST_ANIM := "rescued_idle"

var rules: CombatRules
var engine: CombatEngine
var rng: RandomNumberGenerator
var types: Dictionary = {}
var reward_tables: Dictionary = {}
var buff_defs: Dictionary = {}      # "buff:<id>" -> buff definition
var civilians: Array = []
var by_id: Dictionary = {}
var by_rope: Dictionary = {}
var reward_log: Array = []
var anim_lengths: Dictionary = {}   # animation name -> seconds (from the sprite sets; defaults below)

var rope_hit_reaction := 0.25
var freed_stand_seconds := 0.9
var rewarded_thanks_seconds := 1.0


func setup(civ_data: Dictionary, buffs_data: Dictionary, combat_rules: CombatRules, rng_: RandomNumberGenerator = null, eng: CombatEngine = null) -> void:
	rules = combat_rules
	rng = rng_ if rng_ != null else RandomNumberGenerator.new()
	engine = null
	types.clear()
	for entry in civ_data.get("types", []):
		if entry is Dictionary:
			types[str(entry.get("id", ""))] = entry
	reward_tables.clear()
	for entry in civ_data.get("rewardTables", []):
		if entry is Dictionary:
			reward_tables[str(entry.get("id", ""))] = entry
	buff_defs.clear()
	for entry in buffs_data.get("buffs", []):
		if entry is Dictionary:
			buff_defs["buff:" + str(entry.get("id", ""))] = CombatEngine.buff_def_from_data(entry)
	civilians.clear()
	by_id.clear()
	by_rope.clear()
	reward_log.clear()
	if eng != null:
		bind_engine(eng)


## Connects the manager to an engine: rope damage / rope break arrive as
## normal engine events.
func bind_engine(eng: CombatEngine) -> void:
	engine = eng
	if engine != null and not engine.combat_event.is_connected(on_engine_event):
		engine.combat_event.connect(on_engine_event)


func configure_anim_lengths(lengths: Dictionary) -> void:
	anim_lengths = lengths.duplicate()


func anim_length(name: String, fallback: float) -> float:
	return maxf(0.05, float(anim_lengths.get(name, fallback)))


# ---------------------------------------------------------------------------
# Placement
# ---------------------------------------------------------------------------

## Adds one captured civilian to the mission. `placement` comes from an
## encounter layout: id, name, civilianTypeId, role, x, rewardTableId (optional).
func add_civilian(placement: Dictionary, pos: Vector2, face: int = 1) -> Dictionary:
	var type_id := str(placement.get("civilianTypeId", ""))
	var ctype: Dictionary = types.get(type_id, {})
	if ctype.is_empty() and not types.is_empty():
		type_id = str(types.keys()[0])
		ctype = types[type_id]
	var id := str(placement.get("id", "civilian_%d" % (civilians.size() + 1)))
	var table_id := str(placement.get("rewardTableId", ctype.get("rewardTableId", "")))
	var rope_id := "rope_" + id
	var rope := Combatant.from_rope(rope_id, ctype, rules)
	if engine != null:
		engine.add_combatant(rope, pos, face)
	else:
		rope.position = pos
		rope.ground_y = pos.y
		rope.facing = face
	rope.body_size = Vector2(float((ctype.get("ropeHurtbox", {}) as Dictionary).get("width", 30.0)), float((ctype.get("ropeHurtbox", {}) as Dictionary).get("height", 52.0)))
	var rec := {
		"id": id,
		"name": str(placement.get("name", ctype.get("name", "Captive"))),
		"role": str(placement.get("role", "villager")),
		"type_id": type_id,
		"type": ctype,
		"x": pos.x,
		"y": pos.y,
		"facing": 1 if face >= 0 else -1,
		"state": STATE_TIED,
		"phase": PHASE_CAPTURED,
		"rope_id": rope_id,
		"rope": rope,
		"rope_max": maxf(1.0, float(ctype.get("ropeHitPoints", 24.0))),
		"reward_table_id": table_id,
		"reward_table": reward_tables.get(table_id, {}),
		"allow_multiple": bool(ctype.get("allowMultipleClaims", false)),
		"invulnerable": bool(ctype.get("civilianInvulnerable", true)),
		"claimed_by": "",
		"reward": {},
		"anim": "",
		"anim_time": 0.0,
		"hit_time": 0.0,
		"indicator": false,
		"waiting_for_stand": false,
		"claims": 0,
	}
	_set_anim(rec, _type_anim(ctype, "ropeState", "idleAnimation", "tied_idle"))
	civilians.append(rec)
	by_id[id] = rec
	by_rope[rope_id] = rec
	return rec


# ---------------------------------------------------------------------------
# Engine events (rope hit / rope break)
# ---------------------------------------------------------------------------

func on_engine_event(ev: Dictionary) -> void:
	var target: Variant = ev.get("target", null)
	if not (target is Combatant):
		return
	var c: Combatant = target
	if not c.is_rope:
		return
	var rec: Variant = by_rope.get(c.id, null)
	if rec == null:
		return
	var type := str(ev.get("type", ""))
	if type == "damage":
		if str(rec["state"]) != STATE_TIED:
			return
		rec["hit_time"] = rope_hit_reaction
		_sync_rope_phase(rec)
		_set_anim(rec, _type_anim(rec["type"], "ropeState", "hitAnimation", "rope_hit"))
		emit_event({
			"type": "rope_hit",
			"civilianId": rec["id"],
			"ropeId": c.id,
			"ropeHp": snappedf(c.stats.hp, 0.01),
			"ropeMax": float(rec["rope_max"]),
			"amount": float(ev.get("amount", 0.0)),
			"sourceId": str(ev.get("source_id", "")),
			"position": c.center(),
		})
	elif type == "death":
		_break_rope(rec, str(ev.get("source_id", "")), false)


func _sync_rope_phase(rec: Dictionary) -> void:
	var rope: Combatant = rec["rope"]
	if str(rec["state"]) != STATE_TIED:
		return
	if rope.stats.hp < float(rec["rope_max"]) - 0.001:
		rec["phase"] = PHASE_ROPE_DAMAGED


func _break_rope(rec: Dictionary, source_id: String, remote: bool) -> void:
	if str(rec["state"]) != STATE_TIED:
		return
	var rope: Combatant = rec["rope"]
	if rope.alive:
		rope.stats.hp = 0.0
		rope.alive = false
	var ctype: Dictionary = rec["type"]
	rec["state"] = STATE_FREED
	rec["phase"] = PHASE_FREED
	rec["indicator"] = false
	rec["hit_time"] = 0.0
	rec["waiting_for_stand"] = false
	var break_anim := _type_anim(ctype, "ropeState", "breakAnimation", "rope_break")
	_set_anim(rec, break_anim)
	emit_event({
		"type": "rope_broken",
		"civilianId": rec["id"],
		"ropeId": rope.id,
		"ropeHp": 0.0,
		"ropeMax": float(rec["rope_max"]),
		"sourceId": source_id,
		"remote": remote,
		"position": _center(rec),
	})
	emit_event({
		"type": "civilian_freed",
		"civilianId": rec["id"],
		"state": STATE_FREED,
		"phase": PHASE_FREED,
		"remote": remote,
		"position": _center(rec),
	})
	_emit_state(rec, remote)


# ---------------------------------------------------------------------------
# Interaction: claim the reward
# ---------------------------------------------------------------------------

## The hero presses Interact. Finds the civilian to interact with, checks
## range, freed state and claim state, rolls one reward from the civilian's
## reward table and grants it to `player` only. Returns
## {ok, reason, civilianId, reward} with reason in "none", "too_far",
## "not_ready", "already_claimed".
func try_claim(player: Combatant, player_id: String = "") -> Dictionary:
	var pid := player_id if player_id != "" else (player.id if player != null else "")
	if player == null:
		return {"ok": false, "reason": "no_player", "civilianId": ""}
	var reach := rules.interact_range if rules != null else 80.0
	# 1) nearest civilian that is waiting inside interaction range
	var best: Variant = null
	var best_d := INF
	for rec in civilians:
		if str(rec["phase"]) != PHASE_WAITING:
			continue
		var d := absf(float(rec["x"]) - player.position.x)
		if d <= reach and d < best_d:
			best_d = d
			best = rec
	if best != null:
		return _claim(best, player, pid)
	# 2) inside range but not claimable
	best = null
	best_d = INF
	for rec in civilians:
		var d2 := absf(float(rec["x"]) - player.position.x)
		if d2 <= reach and d2 < best_d:
			best_d = d2
			best = rec
	if best != null:
		var ph := str(best["phase"])
		if ph == PHASE_REWARDED:
			return {"ok": false, "reason": "already_claimed", "civilianId": best["id"]}
		return {"ok": false, "reason": "not_ready", "civilianId": best["id"]}
	# 3) nothing in range: report a freed civilian that is too far away
	best = null
	best_d = INF
	for rec in civilians:
		var ph2 := str(rec["phase"])
		if ph2 != PHASE_WAITING and ph2 != PHASE_FREED:
			continue
		var d3 := absf(float(rec["x"]) - player.position.x)
		if d3 < best_d:
			best_d = d3
			best = rec
	if best != null:
		return {"ok": false, "reason": "too_far", "civilianId": best["id"], "distance": snappedf(best_d, 0.1)}
	return {"ok": false, "reason": "none", "civilianId": ""}


func _claim(rec: Dictionary, player: Combatant, pid: String) -> Dictionary:
	if str(rec["phase"]) == PHASE_REWARDED:
		return {"ok": false, "reason": "already_claimed", "civilianId": rec["id"]}
	if str(rec["phase"]) != PHASE_WAITING:
		return {"ok": false, "reason": "not_ready", "civilianId": rec["id"]}
	var reward := roll_reward(rec["reward_table"], player)
	var ctype: Dictionary = rec["type"]
	rec["claimed_by"] = pid
	rec["reward"] = reward
	rec["claims"] = int(rec["claims"]) + 1
	rec["state"] = STATE_RESCUED
	rec["phase"] = PHASE_REWARDED
	rec["indicator"] = false
	rec["anim_time"] = 0.0
	_set_anim(rec, _type_anim(ctype, "rewardState", "animation", "thank_you"))
	# Grant the reward to the interacting player only.
	var applied := {}
	if str(reward.get("kind", "")) == "potion":
		player.potions = mini(rules.max_potions if rules != null else 3, player.potions + 1)
		applied = {"kind": "potion", "potions": player.potions}
	elif str(reward.get("kind", "")) == "buff":
		var def: Dictionary = buff_defs.get(str(reward.get("id", "")), {})
		if not def.is_empty():
			var action := player.apply_buff(def, "civilian:" + str(rec["id"]))
			applied = {"kind": "buff", "buffId": str(reward.get("buffId", "")), "action": action, "name": str(def.get("name", ""))}
	var entry := {
		"civilianId": rec["id"],
		"playerId": pid,
		"reward": reward,
		"applied": applied,
	}
	reward_log.append(entry)
	emit_event({
		"type": "reward_granted",
		"civilianId": rec["id"],
		"playerId": pid,
		"reward": reward,
		"applied": applied,
		"position": Vector2(float(rec["x"]), float(rec["y"]) - 34.0),
	})
	emit_event({
		"type": "civilian_rescued",
		"civilianId": rec["id"],
		"playerId": pid,
		"state": STATE_RESCUED,
		"phase": PHASE_REWARDED,
		"reward": reward,
		"remote": false,
		"position": _center(rec),
	})
	_emit_state(rec, false)
	return {"ok": true, "reason": "", "civilianId": rec["id"], "reward": reward, "playerId": pid}


## Weighted roll on a reward table. When the player already carries the
## maximum number of potions and the table says "reroll_among_buffs", potion
## entries are dropped before the roll, so the claim is never wasted.
func roll_reward(table: Dictionary, player: Combatant) -> Dictionary:
	var entries: Array = []
	for entry in table.get("entries", []):
		if entry is Dictionary:
			entries.append(entry)
	if entries.is_empty():
		return {"kind": "none", "id": "nothing", "name": "Nothing", "color": "#9aa9c2"}
	var at_capacity: bool = player != null and rules != null and player.potions >= rules.max_potions
	var picks: Array = entries
	var rerolled := false
	if at_capacity and str(table.get("potionAtCapacity", "")) == "reroll_among_buffs":
		var buff_entries: Array = []
		for entry in entries:
			if str(entry.get("reward", "")).begins_with("buff:"):
				buff_entries.append(entry)
		if not buff_entries.is_empty():
			picks = buff_entries
			rerolled = true
	var total := 0.0
	for entry in picks:
		total += maxf(0.0, float(entry.get("weight", 0.0)))
	if total <= 0.0:
		return {"kind": "none", "id": "nothing", "name": "Nothing", "color": "#9aa9c2"}
	var roll := rng.randf() * total
	var acc := 0.0
	var chosen := str(picks[picks.size() - 1].get("reward", ""))
	for entry in picks:
		acc += maxf(0.0, float(entry.get("weight", 0.0)))
		if roll < acc:
			chosen = str(entry.get("reward", ""))
			break
	var reward := describe_reward(chosen)
	reward["rerolled"] = rerolled
	return reward


## Turns a raw reward key ("potion", "buff:damage_up") into a reward record
## using buffs.json for names, colours and durations.
func describe_reward(raw: String) -> Dictionary:
	if raw == "potion":
		return {"kind": "potion", "id": "potion", "name": "Health Potion", "color": "#e05a5a", "durationSeconds": 0.0}
	if raw.begins_with("buff:"):
		var buff_id := raw.substr(5)
		var def: Dictionary = buff_defs.get(raw, {})
		return {
			"kind": "buff", "id": raw, "buffId": buff_id,
			"name": str(def.get("name", buff_id)),
			"color": str(def.get("color", "#e2b85b")),
			"durationSeconds": float(def.get("durationSeconds", 0.0)),
		}
	return {"kind": "none", "id": raw, "name": "Nothing", "color": "#9aa9c2"}


# ---------------------------------------------------------------------------
# Per-frame update
# ---------------------------------------------------------------------------

func update(delta: float) -> void:
	for rec in civilians:
		rec["anim_time"] = float(rec["anim_time"]) + delta
		if float(rec["hit_time"]) > 0.0:
			rec["hit_time"] = maxf(0.0, float(rec["hit_time"]) - delta)
		var ctype: Dictionary = rec["type"]
		var phase := str(rec["phase"])
		if str(rec["state"]) == STATE_TIED:
			if float(rec["hit_time"]) > 0.0:
				_set_anim(rec, _type_anim(ctype, "ropeState", "hitAnimation", "rope_hit"), false)
			else:
				_set_anim(rec, _type_anim(ctype, "ropeState", "idleAnimation", "tied_idle"), false)
		elif phase == PHASE_FREED:
			var break_anim := _type_anim(ctype, "ropeState", "breakAnimation", "rope_break")
			var stand_anim := _type_anim(ctype, "freedState", "animation", "rescue_stand")
			var break_len := anim_length(break_anim, 0.5)
			var stand_len := anim_length(stand_anim, freed_stand_seconds)
			if float(rec["anim_time"]) >= break_len + stand_len:
				rec["phase"] = PHASE_WAITING
				rec["indicator"] = bool((ctype.get("freedState", {}) as Dictionary).get("interactionIndicator", true))
				_set_anim(rec, _type_anim(ctype, "freedState", "waitingAnimation", DEFAULT_WAITING_ANIM))
				emit_event({
					"type": "civilian_waiting",
					"civilianId": rec["id"],
					"state": STATE_FREED,
					"phase": PHASE_WAITING,
					"indicator": bool(rec["indicator"]),
					"position": _center(rec),
				})
				_emit_state(rec, false)
			elif float(rec["anim_time"]) >= break_len:
				_set_anim(rec, stand_anim, false)
		elif phase == PHASE_WAITING:
			_set_anim(rec, _type_anim(ctype, "freedState", "waitingAnimation", DEFAULT_WAITING_ANIM), false)
			rec["indicator"] = bool((ctype.get("freedState", {}) as Dictionary).get("interactionIndicator", true))
		elif phase == PHASE_REWARDED:
			var thanks := _type_anim(ctype, "rewardState", "animation", "thank_you")
			var thanks_len := anim_length(thanks, rewarded_thanks_seconds)
			if float(rec["anim_time"]) >= thanks_len:
				_set_anim(rec, _type_anim(ctype, "rewardState", "restAnimation", DEFAULT_REST_ANIM), false)


func _set_anim(rec: Dictionary, anim: String, reset_time: bool = true) -> void:
	if str(rec["anim"]) != anim:
		rec["anim"] = anim
		if reset_time:
			rec["anim_time"] = 0.0


func _type_anim(ctype: Dictionary, block: String, key: String, fallback: String) -> String:
	var b: Dictionary = ctype.get(block, {})
	var name := str(b.get(key, ""))
	return name if name != "" else fallback


# ---------------------------------------------------------------------------
# Events and read-only helpers
# ---------------------------------------------------------------------------

func emit_event(ev: Dictionary) -> void:
	event.emit(ev)


func _emit_state(rec: Dictionary, remote: bool) -> void:
	emit_event({
		"type": "civilian_state",
		"civilianId": rec["id"],
		"state": rec["state"],
		"phase": rec["phase"],
		"ropeHp": snappedf((rec["rope"] as Combatant).stats.hp, 0.01),
		"ropeMax": float(rec["rope_max"]),
		"claimedBy": rec["claimed_by"],
		"reward": rec["reward"],
		"remote": remote,
	})


func _center(rec: Dictionary) -> Vector2:
	return Vector2(float(rec["x"]), float(rec["y"]) - 26.0)


func get_civilian(id: String) -> Variant:
	return by_id.get(id, null)


func rope_hp(rec: Dictionary) -> float:
	return (rec["rope"] as Combatant).stats.hp


func rope_hp_ratio(rec: Dictionary) -> float:
	return clampf(rope_hp(rec) / maxf(1.0, float(rec["rope_max"])), 0.0, 1.0)


## Nearest civilian in the waiting state inside `reach` (for the F prompt).
func nearest_interactable(pos_x: float, reach: float = -1.0) -> Variant:
	var r := reach if reach >= 0.0 else (rules.interact_range if rules != null else 80.0)
	var best: Variant = null
	var best_d := INF
	for rec in civilians:
		if str(rec["phase"]) != PHASE_WAITING:
			continue
		var d := absf(float(rec["x"]) - pos_x)
		if d <= r and d < best_d:
			best_d = d
			best = rec
	return best


func count_by_state(state: String) -> int:
	var n := 0
	for rec in civilians:
		if str(rec["state"]) == state:
			n += 1
	return n


func rescued_count() -> int:
	return count_by_state(STATE_RESCUED)


func all_rescued() -> bool:
	return civilians.size() > 0 and rescued_count() == civilians.size()


func state_label(rec: Dictionary) -> String:
	match str(rec["phase"]):
		PHASE_CAPTURED:
			return "Captured"
		PHASE_ROPE_DAMAGED:
			return "Rope damaged"
		PHASE_FREED:
			return "Freed"
		PHASE_WAITING:
			return "Waiting for interaction"
		PHASE_REWARDED:
			return "Rewarded"
	return ""


func to_debug(hero_x: float = INF) -> Array:
	var out: Array = []
	for rec in civilians:
		var rope: Combatant = rec["rope"]
		out.append({
			"id": rec["id"],
			"name": rec["name"],
			"role": rec["role"],
			"typeId": rec["type_id"],
			"x": snappedf(float(rec["x"]), 0.1),
			"state": rec["state"],
			"phase": rec["phase"],
			"stateLabel": state_label(rec),
			"ropeId": rec["rope_id"],
			"ropeHp": snappedf(rope.stats.hp, 0.01),
			"ropeMax": float(rec["rope_max"]),
			"ropeAlive": rope.alive,
			"indicator": bool(rec["indicator"]),
			"claimedBy": rec["claimed_by"],
			"reward": rec["reward"],
			"claims": int(rec["claims"]),
			"anim": rec["anim"],
			"animTime": snappedf(float(rec["anim_time"]), 0.01),
			"rewardTableId": rec["reward_table_id"],
			"allowMultiple": bool(rec["allow_multiple"]),
			"invulnerable": bool(rec["invulnerable"]),
			"distanceToHero": snappedf(absf(float(rec["x"]) - hero_x), 0.1) if hero_x != INF else -1.0,
		})
	return out


# ---------------------------------------------------------------------------
# Multiplayer compatibility: snapshot / restore / remote outcomes
# ---------------------------------------------------------------------------

## Complete authoritative state of the rescue system as plain JSON-ready data.
func snapshot() -> Dictionary:
	var list: Array = []
	for rec in civilians:
		list.append({
			"id": rec["id"],
			"state": rec["state"],
			"phase": rec["phase"],
			"ropeHp": snappedf((rec["rope"] as Combatant).stats.hp, 0.01),
			"claimedBy": rec["claimed_by"],
			"reward": (rec["reward"] as Dictionary).duplicate(true),
			"indicator": bool(rec["indicator"]),
			"claims": int(rec["claims"]),
		})
	return {"civilians": list, "rewardLog": reward_log.duplicate(true)}


## Restores an authoritative state snapshot (for example on a joining client).
func apply_snapshot(snap: Dictionary) -> void:
	var saved: Dictionary = {}
	for entry in snap.get("civilians", []):
		if entry is Dictionary:
			saved[str(entry.get("id", ""))] = entry
	for rec in civilians:
		var s: Variant = saved.get(rec["id"], null)
		if s == null:
			continue
		var rope: Combatant = rec["rope"]
		var hp := float(s.get("ropeHp", rope.stats.hp))
		var state := str(s.get("state", rec["state"]))
		var phase := str(s.get("phase", rec["phase"]))
		rec["state"] = state
		rec["phase"] = phase
		rec["claimed_by"] = str(s.get("claimedBy", ""))
		rec["reward"] = (s.get("reward", {}) as Dictionary).duplicate(true)
		rec["indicator"] = bool(s.get("indicator", phase == PHASE_WAITING))
		rec["claims"] = int(s.get("claims", 1 if state == STATE_RESCUED else 0))
		rope.stats.hp = clampf(hp, 0.0, float(rec["rope_max"]))
		if state == STATE_TIED:
			rope.alive = true
		else:
			rope.alive = false
			if rope.stats.hp > 0.0:
				rope.stats.hp = 0.0
			if rope.id in engine.by_id:
				cancel_rope_cast(rope.id)
		var ctype: Dictionary = rec["type"]
		rec["anim_time"] = 0.0
		if phase == PHASE_REWARDED:
			_set_anim(rec, _type_anim(ctype, "rewardState", "restAnimation", DEFAULT_REST_ANIM))
		elif phase == PHASE_WAITING:
			_set_anim(rec, _type_anim(ctype, "freedState", "waitingAnimation", DEFAULT_WAITING_ANIM))
		elif phase == PHASE_FREED:
			_set_anim(rec, _type_anim(ctype, "ropeState", "breakAnimation", "rope_break"))
		else:
			_set_anim(rec, _type_anim(ctype, "ropeState", "idleAnimation", "tied_idle"))
	if snap.has("rewardLog"):
		reward_log = (snap["rewardLog"] as Array).duplicate(true)


func cancel_rope_cast(rope_id: String) -> void:
	if engine != null:
		engine.cancel_casts(rope_id, "rope_broken")


## Applies a remote outcome received from the authority (server) without
## rolling anything locally. Accepts the event records emitted by this
## manager: civilian_rope_hit (or rope_hit), civilian_freed (or rope_broken),
## civilian_rescued, civilian_state / snapshot.
func apply_remote_state(ev: Dictionary) -> bool:
	var type := str(ev.get("type", ""))
	if type == "snapshot":
		apply_snapshot(ev)
		return true
	var rec: Variant = by_id.get(str(ev.get("civilianId", "")), null)
	if rec == null:
		return false
	if type == "rope_hit" or type == "civilian_rope_hit":
		if str(rec["state"]) != STATE_TIED:
			return false
		var rope: Combatant = rec["rope"]
		rope.stats.hp = clampf(float(ev.get("ropeHp", rope.stats.hp)), 0.0, float(rec["rope_max"]))
		rec["hit_time"] = rope_hit_reaction
		_sync_rope_phase(rec)
		_set_anim(rec, _type_anim(rec["type"], "ropeState", "hitAnimation", "rope_hit"))
		emit_event({"type": "rope_hit", "civilianId": rec["id"], "ropeHp": rope.stats.hp, "ropeMax": float(rec["rope_max"]), "amount": float(ev.get("amount", 0.0)), "remote": true, "position": rope.center(), "sourceId": str(ev.get("sourceId", ""))})
		return true
	if type == "rope_broken" or type == "civilian_freed":
		if str(rec["state"]) != STATE_TIED:
			return false
		_break_rope(rec, str(ev.get("sourceId", "")), true)
		return true
	if type == "civilian_rescued" or type == "civilian_state":
		if str(rec["state"]) == STATE_RESCUED:
			return true
		if str(ev.get("state", "")) != STATE_RESCUED and type == "civilian_state":
			return false
		# The authority decided the reward: record it, never re-roll.
		rec["claimed_by"] = str(ev.get("playerId", ev.get("claimedBy", "")))
		rec["reward"] = (ev.get("reward", {}) as Dictionary).duplicate(true)
		rec["claims"] = int(rec["claims"]) + 1
		rec["state"] = STATE_RESCUED
		rec["phase"] = PHASE_REWARDED
		rec["indicator"] = false
		rec["anim_time"] = 0.0
		var rope2: Combatant = rec["rope"]
		rope2.alive = false
		rope2.stats.hp = 0.0
		_set_anim(rec, _type_anim(rec["type"], "rewardState", "animation", "thank_you"))
		reward_log.append({"civilianId": rec["id"], "playerId": rec["claimed_by"], "reward": rec["reward"], "applied": {}, "remote": true})
		emit_event({"type": "civilian_rescued", "civilianId": rec["id"], "playerId": rec["claimed_by"], "state": STATE_RESCUED, "phase": PHASE_REWARDED, "reward": rec["reward"], "remote": true, "position": _center(rec)})
		_emit_state(rec, true)
		return true
	return false
