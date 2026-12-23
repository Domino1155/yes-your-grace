class_name EnemyAI
extends RefCounted

## Phase 4 - reusable, profile-driven enemy AI (Game Design 6.3).
##
## One state machine runs every bandit archetype; the numbers and the profile
## name come from enemies.json (`ai`, `attacks`, `behaviors`). No bandit
## numbers live in this file. The AI is pure logic on top of CombatEngine and
## Combatant, so the same code runs in the mission, in headless tests and
## later on the multiplayer server.
##
## States: idle / patrol -> alert -> pursue -> windup -> recover -> pursue ...
## plus return (back to post), hurt (damage reaction) and dead.
##
## Profiles:
##   melee_chaser  - Bandit Swordsman: chases and slashes when close.
##   ranged_kiter  - Bandit Archer: holds ~preferredRange, shoots arrows,
##                   retreats when a player comes inside retreatRange.
##   heavy_melee   - Bandit Brute: slow chase, cleave, and a telegraphed
##                   self-centred ground slam when the target is inside
##                   triggerRange.
##   commander     - Bandit Commander: Officer's Cut, throwing knife at mid
##                   range, Rallying Cry when a nearby ally is in range.
##   boss          - Bandit Captain (Phase 6): stays scripted during the intro
##                   cinematic until engage() is called, then picks attacks
##                   from the current phase's attackWeights when their range,
##                   cooldown and maxUses allow it, waits attackGapSeconds
##                   between attacks, charges (charge kind), calls summons
##                   (summon_allies: sets summon_request for the mission),
##                   builds poise damage -> stagger, and flinches on heavy
##                   hits (hurtReactionDamage). At a phase's HP threshold
##                   (phases[].hpAtOrBelowPercent) he roars into the enraged
##                   phase: new attack behaviour, faster gaps and movement.
##   anything else - falls back to a melee chaser using attacks[0].

const STATE_IDLE := "idle"
const STATE_PATROL := "patrol"
const STATE_ALERT := "alert"
const STATE_PURSUE := "pursue"
const STATE_WINDUP := "windup"
const STATE_RECOVER := "recover"
const STATE_RETURN := "return"
const STATE_HURT := "hurt"
const STATE_DEAD := "dead"
const STATE_CHARGE := "charge"
const STATE_STAGGER := "stagger"
const BOSS_HURT_REACTION_SECONDS := 0.3
const BOSS_ROAR_SECONDS := 0.9

const ALERT_SECONDS := 0.35
const PATROL_SPEED_FACTOR := 0.45
const RETURN_SPEED_FACTOR := 0.85
const FLINCH_SECONDS := 0.24


## Builds the AI state for one spawned enemy. `spawn` may carry x,
## patrolFromX and patrolToX; `hp_scale` is the party-size HP multiplier.
static func make_state(instance_id: String, enemy_def: Dictionary, spawn: Dictionary, rules: CombatRules, hp_scale: float = 1.0, wave_id: String = "") -> Dictionary:
	var c := Combatant.from_enemy(instance_id, enemy_def, rules, hp_scale)
	var ai: Dictionary = enemy_def.get("ai", {})
	var is_boss_profile := str(ai.get("profile", "melee_chaser")) == "boss"
	var attacks: Array = []
	for entry in enemy_def.get("attacks", []):
		if not (entry is Dictionary):
			continue
		# Phase-gated attacks (minPhase > 1) stay in the boss list; the boss
		# picker filters them by the current phase. Other profiles only ever
		# see their phase-1 attacks.
		if is_boss_profile or int(entry.get("minPhase", 1)) <= 1:
			attacks.append(entry)
	var phases: Array = []
	for entry in enemy_def.get("phases", []):
		if entry is Dictionary:
			phases.append(entry)
	var gap_base := 0.0
	var move_bonus := 1.0
	if is_boss_profile and not phases.is_empty():
		gap_base = float((phases[0] as Dictionary).get("attackGapSeconds", 0.0))
		move_bonus = 1.0 + float((phases[0] as Dictionary).get("moveSpeedPercent", 0.0)) / 100.0
	var poise: Dictionary = enemy_def.get("poise", {})
	var ai_rng := RandomNumberGenerator.new()
	ai_rng.seed = hash(instance_id) + 7919
	var behaviors: Array = []
	for entry in enemy_def.get("behaviors", []):
		if entry is Dictionary:
			behaviors.append(entry)
	var x := float(spawn.get("x", 0.0))
	var from_x := float(spawn.get("patrolFromX", x - 60.0))
	var to_x := float(spawn.get("patrolToX", x + 60.0))
	if to_x < from_x:
		var tmp := from_x
		from_x = to_x
		to_x = tmp
	return {
		"id": instance_id,
		"wave": wave_id,
		"enemyId": c.actor_kind,
		"tier": str(enemy_def.get("tier", "regular")),
		"def": enemy_def,
		"c": c,
		"ai": ai,
		"profile": str(ai.get("profile", "melee_chaser")),
		"attacks": attacks,
		"behaviors": behaviors,
		"state": STATE_PATROL,
		"state_time": 0.0,
		"state_total": 0.0,
		"home_x": x,
		"patrol_from": from_x,
		"patrol_to": to_x,
		"patrol_dir": -1,
		"alerted": false,
		"provoked": false,
		"target_id": "",
		"slot_index": -1,
		"attack": {},
		"anim": "idle",
		"casts": 0,
		"hits": 0,
		"flinches": 0,
		"last_attack_id": "",
		"last_reason": "",
		# Phase 6: boss scripting, phases, poise, charge and summon state.
		"clock": 0.0,
		"scripted": false,
		"engaged": false,
		"phases": phases,
		"phase_index": 0,
		"phase_id": str((phases[0] as Dictionary).get("id", "phase_1")) if not phases.is_empty() else "phase_1",
		"phase_changed": 0,
		"phase_enter_vfx": "",
		"phase_log": [],
		"gap_base": gap_base,
		"gap_left": 0.0,
		"phase_move_bonus": move_bonus,
		"roar_left": 0.0,
		"max_poise": float(poise.get("maxPoise", 0.0)),
		"poise_damage": 0.0,
		"poise_regen": float(poise.get("recoveryPerSecond", 0.0)),
		"poise_scale": float(poise.get("poiseDamageScale", 1.0)),
		"poise_break_seconds": float(poise.get("breakSeconds", 0.0)),
		"poise_immunity_seconds": float(poise.get("breakImmunitySeconds", 0.0)),
		"poise_immune_until": 0.0,
		"hurt_reaction_damage": float(poise.get("hurtReactionDamage", 0.0)),
		"stagger_count": 0,
		"hurt_count": 0,
		"wall_impact": 0,
		"uses": {},
		"summon_request": {},
		"summons_done": 0,
		"charge_dir": 0,
		"charge_hit": false,
		"charge_ability": {},
		"aim_point": Vector2.INF,
		"rng": ai_rng,
	}


# ---------------------------------------------------------------------------
# Per-frame update
# ---------------------------------------------------------------------------

static func update(st: Dictionary, engine: CombatEngine, delta: float) -> void:
	var c: Combatant = st["c"]
	if st["state"] == STATE_DEAD or not c.alive:
		st["state"] = STATE_DEAD
		st["anim"] = "die"
		return
	st["state_time"] = float(st["state_time"]) + delta
	st["clock"] = float(st["clock"]) + delta
	# Scripted boss (intro cinematic): holds completely until engage() is called.
	if bool(st["scripted"]):
		return
	# Hop physics: an enemy that hopped over an obstacle keeps its jump arc even
	# while it is not walking (wind-up, recovery, hurt, frozen).
	engine.step_actor_vertical(c, delta)
	# Frozen or stunned enemies hold position and cannot act.
	if c.is_frozen() or c.is_stunned():
		st["anim"] = "idle"
		return
	_update_poise(st, delta)
	_update_phase(st)
	if float(st["roar_left"]) > 0.0:
		st["roar_left"] = maxf(0.0, float(st["roar_left"]) - delta)
		st["anim"] = "attack_rage"
		return
	if st["state"] == STATE_STAGGER:
		st["anim"] = "stagger"
		if float(st["state_time"]) >= float(st["state_total"]):
			st["state"] = STATE_PURSUE
			st["state_time"] = 0.0
			st["gap_left"] = maxf(float(st["gap_left"]), 0.35)
		return
	if st["state"] == STATE_HURT:
		if float(st["state_time"]) < float(st["state_total"]):
			st["anim"] = "hurt"
			return
		st["state"] = STATE_PURSUE
		st["state_time"] = 0.0

	var target := nearest_hero(st, engine)
	var detect := float(st["ai"].get("detectRange", 480.0))
	var disengage := float(st["ai"].get("disengageRange", 760.0))
	# A provoked enemy (attacked on purpose) keeps chasing beyond its normal leash.
	if bool(st["provoked"]):
		disengage = maxf(disengage, float(st["ai"].get("provokedDisengageRange", 900.0)))
	var dist := INF
	if target != null:
		dist = absf(target.position.x - c.position.x)
	var dt := float(st["state_time"])
	# No living player: a pending attack is cancelled (no cast, no cooldown).
	if target == null and (st["state"] == STATE_WINDUP or st["state"] == STATE_RECOVER):
		st["state"] = STATE_PURSUE
		st["state_time"] = 0.0
		st["anim"] = "idle"

	match str(st["state"]):
		STATE_CHARGE:
			_update_charge(st, engine, delta)
			return
		STATE_WINDUP:
			_face_windup(st, target)
			st["anim"] = str(st["attack"].get("animation", "attack"))
			if dt >= float(st["state_total"]):
				_execute(st, engine, target)
			return
		STATE_RECOVER:
			st["anim"] = str(st["attack"].get("animation", "attack"))
			if dt >= float(st["state_total"]):
				st["state"] = STATE_PURSUE
				st["state_time"] = 0.0
				if float(st["gap_base"]) > 0.0:
					st["gap_left"] = float(st["gap_base"])
			return
		STATE_ALERT:
			if target != null:
				c.facing = 1 if target.position.x >= c.position.x else -1
			st["anim"] = "alert"
			if dt >= float(st["state_total"]):
				st["state"] = STATE_PURSUE if target != null else STATE_RETURN
				st["state_time"] = 0.0
			return

	# No living player: pause, or walk back to the post when the enemy was engaged.
	if target == null or st["state"] == STATE_RETURN:
		if str(st["profile"]) == "boss":
			# The boss holds the arena while the player is downed.
			st["anim"] = "idle"
			return
		if bool(st["alerted"]) or st["state"] == STATE_RETURN:
			var back := float(st["home_x"]) - c.position.x
			if target != null and dist <= detect:
				_begin_alert(st, target)
				return
			if absf(back) > 5.0:
				_move(st, engine, signf(back), delta, RETURN_SPEED_FACTOR, "walk")
				st["state"] = STATE_RETURN
				return
			c.position.x = float(st["home_x"])
			st["alerted"] = false
			st["provoked"] = false
			st["target_id"] = ""
			st["state"] = STATE_PATROL
			st["state_time"] = 0.0
			st["anim"] = "idle"
			return
		_patrol(st, engine, delta)
		return

	# A living player is on the field.
	match str(st["state"]):
		STATE_IDLE, STATE_PATROL:
			if dist <= detect:
				_begin_alert(st, target)
			else:
				_patrol(st, engine, delta)
		STATE_PURSUE:
			if bool(st["alerted"]) and dist > disengage:
				st["alerted"] = false
				st["provoked"] = false
				st["state"] = STATE_RETURN
				st["state_time"] = 0.0
				return
			if not bool(st["alerted"]):
				if dist <= detect:
					_begin_alert(st, target)
				else:
					_patrol(st, engine, delta)
				return
			st["target_id"] = target.id
			_think(st, engine, target, dist, delta)
		_:
			_think(st, engine, target, dist, delta)


static func _begin_alert(st: Dictionary, target: Combatant) -> void:
	var c: Combatant = st["c"]
	st["alerted"] = true
	st["target_id"] = target.id
	st["state"] = STATE_ALERT
	st["state_time"] = 0.0
	st["state_total"] = ALERT_SECONDS
	st["anim"] = "alert"
	c.facing = 1 if target.position.x >= c.position.x else -1


static func _patrol(st: Dictionary, engine: CombatEngine, delta: float) -> void:
	var c: Combatant = st["c"]
	var from_x := float(st["patrol_from"])
	var to_x := float(st["patrol_to"])
	st["state"] = STATE_PATROL
	if to_x - from_x < 4.0:
		st["anim"] = "idle"
		return
	var dir := float(st["patrol_dir"])
	if dir == 0.0:
		dir = -1.0
	if c.position.x <= from_x + 1.0 and dir < 0.0:
		dir = 1.0
	elif c.position.x >= to_x - 1.0 and dir > 0.0:
		dir = -1.0
	st["patrol_dir"] = dir
	_move(st, engine, dir, delta, PATROL_SPEED_FACTOR, "walk")


static func _think(st: Dictionary, engine: CombatEngine, target: Combatant, dist: float, delta: float) -> void:
	var c: Combatant = st["c"]
	var dx := target.position.x - c.position.x
	var dir_x := signf(dx) if absf(dx) > 0.001 else float(c.facing)
	var ai: Dictionary = st["ai"]
	var profile := str(st["profile"])
	match profile:
		"boss":
			_think_boss(st, engine, target, dist, delta)
		"ranged_kiter":
			var preferred := float(ai.get("preferredRange", 300.0))
			var retreat_range := float(ai.get("retreatRange", 170.0))
			var retreat_pct := float(ai.get("retreatSpeedPercent", 15.0))
			var shot_range := float(_attack_at(st, 0).get("range", 500.0))
			if _can_use(st, c, 0) and dist <= shot_range:
				_start_windup(st, 0, target)
				return
			if dist < retreat_range:
				# Reposition: back away from the player, a little faster than normal.
				_move(st, engine, -dir_x, delta, 1.0 + retreat_pct / 100.0, "retreat")
			elif dist > preferred + 60.0:
				_move(st, engine, dir_x, delta, 1.0, "walk")
			elif dist < preferred - 40.0:
				_move(st, engine, -dir_x, delta, 0.85, "retreat")
			else:
				_hold(st, c, dir_x)
		"heavy_melee":
			# Special: Ground Slam when the target is inside its trigger range.
			var slam := _first_index_of_kind(st, "aoe_self")
			if slam >= 0 and _can_use(st, c, slam):
				var trigger := float(_ability_at(st, slam).get("triggerRange", 140.0))
				if dist <= trigger:
					_start_windup(st, slam, target)
					return
			if _can_use(st, c, 0) and dist <= float(_attack_at(st, 0).get("range", 80.0)) * 0.92:
				_start_windup(st, 0, target)
				return
			var preferred := float(ai.get("preferredRange", 70.0))
			if dist > preferred * 0.8:
				_move(st, engine, dir_x, delta, 1.0, "walk")
			else:
				_hold(st, c, dir_x)
		"commander":
			# Special: Rallying Cry when at least minNearbyAllies allies stand inside the radius.
			var rally := _first_index_of_kind(st, "ally_buff")
			if rally >= 0 and _can_use(st, c, rally):
				var beacon: Dictionary = _ability_at(st, rally)
				var radius := float(beacon.get("radius", 280.0))
				if count_nearby_allies(st, engine, radius) >= int(beacon.get("minNearbyAllies", 1)):
					_start_windup(st, rally, target)
					return
			# Throwing knife at mid range.
			var knife := _first_index_of_kind(st, "projectile")
			if knife >= 0 and _can_use(st, c, knife):
				var rmin := float(ai.get("rangedMinRange", 180.0))
				var rmax := minf(float(ai.get("rangedMaxRange", 380.0)), float(_attack_at(st, knife).get("range", 360.0)))
				if dist >= rmin and dist <= rmax:
					_start_windup(st, knife, target)
					return
			if _can_use(st, c, 0) and dist <= float(_attack_at(st, 0).get("range", 78.0)) * 0.92:
				_start_windup(st, 0, target)
				return
			var preferred := float(ai.get("preferredRange", 150.0))
			if dist > preferred:
				_move(st, engine, dir_x, delta, 1.0, "walk")
			elif dist < preferred * 0.62:
				_move(st, engine, -dir_x, delta, 0.85, "walk")
			else:
				_hold(st, c, dir_x)
		_:
			# melee_chaser and any unknown profile: close in, then use attack 0.
			if _can_use(st, c, 0) and dist <= float(_attack_at(st, 0).get("range", 56.0)) * 0.9:
				_start_windup(st, 0, target)
				return
			var preferred := float(ai.get("preferredRange", 56.0))
			if dist > preferred - 6.0:
				_move(st, engine, dir_x, delta, 1.0, "walk")
			else:
				_hold(st, c, dir_x)


# ---------------------------------------------------------------------------
# Actions
# ---------------------------------------------------------------------------

static func _start_windup(st: Dictionary, slot: int, target: Combatant) -> void:
	var c: Combatant = st["c"]
	var ability := _ability_at(st, slot)
	st["slot_index"] = slot
	st["attack"] = ability
	st["state"] = STATE_WINDUP
	st["state_time"] = 0.0
	st["state_total"] = maxf(0.0, float(ability.get("telegraphSeconds", 0.3)))
	st["anim"] = str(ability.get("animation", "attack"))
	st["last_attack_id"] = str(ability.get("id", ""))
	# Locked landing point (boss Blazing Flask): the target point is fixed when the
	# telegraph starts, so the marked zone stays put and can be dodged.
	st["aim_point"] = Vector2.INF
	if str(ability.get("kind", "")) == "projectile" and bool(ability.get("lockAimPoint", false)) and target != null:
		st["aim_point"] = target.center()
	if target != null:
		c.facing = 1 if target.position.x >= c.position.x else -1


static func _face_windup(st: Dictionary, target: Combatant) -> void:
	var c: Combatant = st["c"]
	# The enemy tracks the player during the first 60% of the telegraph, then commits.
	if target != null and float(st["state_time"]) < float(st["state_total"]) * 0.6:
		c.facing = 1 if target.position.x >= c.position.x else -1


static func _execute(st: Dictionary, engine: CombatEngine, target: Combatant) -> void:
	var c: Combatant = st["c"]
	var ability: Dictionary = st["attack"]
	var slot := int(st["slot_index"])
	var aim: Dictionary = {}
	var kind := str(ability.get("kind", ""))
	if kind == "charge":
		_start_charge(st, engine, ability)
		return
	if kind == "summon_allies":
		_finish_summon(st, engine, ability)
		return
	if kind == "melee_arc" or kind == "projectile" or kind == "direct_damage":
		var dir := Vector2(float(c.facing), 0.0)
		var locked_point: Vector2 = st.get("aim_point", Vector2.INF)
		if kind == "projectile" and locked_point != Vector2.INF:
			# Locked landing point: the shot flies to the marked point, not to where
			# the target stands now.
			var from_locked: Vector2 = c.projectile_origin(ability)
			var to_locked: Vector2 = locked_point - from_locked
			if to_locked.length_squared() > 0.01:
				dir = to_locked.normalized()
			aim["point"] = locked_point
		elif target != null:
			# Shots are aimed from the weapon (bow, hand) to the target centre.
			var from: Vector2 = c.projectile_origin(ability) if kind == "projectile" else c.center()
			var to_target: Vector2 = target.center() - from
			if to_target.length_squared() > 0.01:
				dir = to_target.normalized()
		aim["dir"] = dir
	var result: Dictionary = engine.try_cast(c, "attack%d" % slot, aim)
	var ok := bool(result.get("ok", false))
	st["last_ok"] = ok
	st["last_reason"] = str(result.get("reason", ""))
	if ok:
		st["casts"] = int(st["casts"]) + 1
	st["state"] = STATE_RECOVER
	st["state_time"] = 0.0
	st["state_total"] = maxf(0.05, float(ability.get("activeSeconds", 0.0)) + float(ability.get("recoverySeconds", 0.3)))


static func _move(st: Dictionary, engine: CombatEngine, axis: float, delta: float, speed_factor: float, anim: String) -> void:
	var c: Combatant = st["c"]
	if absf(axis) < 0.001 or c.stats.move_speed() <= 0.0:
		st["anim"] = "idle"
		return
	var dir := 1.0 if axis > 0.0 else -1.0
	var want_x := c.position.x + dir * c.stats.move_speed() * speed_factor * delta
	# A solid obstacle in the way: hop over it instead of standing against it.
	if c.on_ground and engine.terrain != null:
		var allowed: float = engine.terrain.block_x(c.position.x, want_x, c.position.y, c.body_size.x * 0.5, true)
		if absf(allowed - want_x) > 0.001:
			c.jump_velocity = -engine.jump_speed
			c.on_ground = false
			c.drop_ignore_y = -1.0e9
	engine.move_actor_x(c, want_x)
	c.facing = 1 if dir > 0.0 else -1
	# Keep a patrolling enemy inside its own post range while not engaged.
	if not bool(st["alerted"]) and st["state"] == STATE_PATROL:
		c.position.x = clampf(c.position.x, float(st["patrol_from"]), float(st["patrol_to"]))
	st["anim"] = anim


static func _hold(st: Dictionary, c: Combatant, dir_x: float) -> void:
	if absf(dir_x) > 0.001:
		c.facing = 1 if dir_x > 0.0 else -1
	st["anim"] = "idle"


## Called for every engine event. Damage reactions are scaled by
## flinchResistance; a death event ends the AI at once.
static func notify_event(st: Dictionary, ev: Dictionary) -> void:
	var c: Combatant = st["c"]
	if ev.get("target", null) != c:
		return
	var type := str(ev.get("type", ""))
	if type == "death":
		st["state"] = STATE_DEAD
		st["anim"] = "die"
		return
	if type == "damage" and st["state"] != STATE_DEAD:
		st["hits"] = int(st["hits"]) + 1
		# Being attacked always aggroes the enemy, even from outside detectRange.
		provoke(st, str(ev.get("source_id", "")))
		if float(st["max_poise"]) > 0.0:
			_notify_boss_damage(st, float(ev.get("amount", 0.0)))
		if st["state"] == STATE_HURT:
			return
		var busy: bool = st["state"] == STATE_WINDUP or st["state"] == STATE_RECOVER
		var flinch := FLINCH_SECONDS * (1.0 - clampf(c.flinch_resistance, 0.0, 1.0))
		if flinch >= 0.04 and not busy:
			st["state"] = STATE_HURT
			st["state_time"] = 0.0
			st["state_total"] = flinch
			st["anim"] = "hurt"
			st["flinches"] = int(st["flinches"]) + 1


## Aggro from being attacked: the enemy leaves its patrol and goes after the
## attacker, even when the attacker is outside its detectRange. It stays
## provoked (longer leash, ai.provokedDisengageRange) until it gives up.
static func provoke(st: Dictionary, attacker_id: String = "") -> void:
	var c: Combatant = st["c"]
	if st["state"] == STATE_DEAD or not c.alive:
		return
	if bool(st["scripted"]) or str(st["profile"]) == "boss":
		return
	st["alerted"] = true
	st["provoked"] = true
	if attacker_id != "":
		st["target_id"] = attacker_id
	var state := str(st["state"])
	if state == STATE_IDLE or state == STATE_PATROL or state == STATE_RETURN:
		st["state"] = STATE_ALERT
		st["state_time"] = 0.0
		st["state_total"] = ALERT_SECONDS
		st["anim"] = "alert"


## Shared aggro: when one enemy is attacked, every unaware living ally within
## `radius` (the attacked enemy's ai.helpRadius) is provoked too and joins.
static func call_for_help(enemies: Array, attacked_st: Dictionary, attacker_id: String = "", radius: float = 0.0) -> int:
	if radius <= 0.0:
		return 0
	var c: Combatant = attacked_st["c"]
	var n := 0
	for entry in enemies:
		if not (entry is Dictionary) or entry == attacked_st:
			continue
		var other: Dictionary = entry
		if EnemyAI.is_dead(other) or bool(other["scripted"]) or bool(other["alerted"]):
			continue
		var oc: Combatant = other["c"]
		if absf(oc.position.x - c.position.x) <= radius:
			provoke(other, attacker_id)
			n += 1
	return n


# ---------------------------------------------------------------------------
# Boss profile (Phase 6): phases, poise, charge, summons
# ---------------------------------------------------------------------------

## Called by the mission when the intro cinematic ends (or a test starts the
## fight directly): the boss stops holding and begins to fight.
static func engage(st: Dictionary) -> void:
	st["scripted"] = false
	st["engaged"] = true
	st["alerted"] = true
	if str(st["state"]) == STATE_PATROL or str(st["state"]) == STATE_IDLE or str(st["state"]) == STATE_HURT:
		st["state"] = STATE_PURSUE
	st["state_time"] = 0.0
	st["gap_left"] = maxf(float(st["gap_left"]), 0.4)


## Phase transitions: the highest phase whose hpAtOrBelowPercent is reached.
static func _update_phase(st: Dictionary) -> void:
	var phases: Array = st["phases"]
	if phases.is_empty():
		return
	var c: Combatant = st["c"]
	var pct := 100.0 * c.stats.hp / maxf(1.0, c.stats.max_hp())
	var want := 0
	for i in phases.size():
		if pct <= float((phases[i] as Dictionary).get("hpAtOrBelowPercent", 100.0)) + 0.0001:
			want = i
	if want <= int(st["phase_index"]):
		return
	var ph: Dictionary = phases[want]
	st["phase_index"] = want
	st["phase_id"] = str(ph.get("id", "phase_%d" % (want + 1)))
	st["gap_base"] = float(ph.get("attackGapSeconds", 0.0))
	st["phase_move_bonus"] = 1.0 + float(ph.get("moveSpeedPercent", 0.0)) / 100.0
	st["phase_changed"] = int(st["phase_changed"]) + 1
	st["phase_enter_vfx"] = str(ph.get("enterVfx", ""))
	st["roar_left"] = BOSS_ROAR_SECONDS
	# A pending wind-up is cancelled: the roar comes first.
	if str(st["state"]) == STATE_WINDUP or str(st["state"]) == STATE_RECOVER:
		st["state"] = STATE_PURSUE
		st["state_time"] = 0.0
	st["gap_left"] = maxf(float(st["gap_left"]), 0.5)
	(st["phase_log"] as Array).append({"phase": st["phase_id"], "at": snappedf(float(st["clock"]), 0.01), "hp": snappedf(c.stats.hp, 0.01)})


static func _update_poise(st: Dictionary, delta: float) -> void:
	if float(st["max_poise"]) <= 0.0:
		return
	if str(st["state"]) == STATE_STAGGER:
		return
	# Poise recovers while the boss is not staggered.
	st["poise_damage"] = maxf(0.0, float(st["poise_damage"]) - float(st["poise_regen"]) * delta)


static func _notify_boss_damage(st: Dictionary, dmg: float) -> void:
	var state := str(st["state"])
	if state == STATE_CHARGE or state == STATE_STAGGER:
		return
	st["poise_damage"] = float(st["poise_damage"]) + maxf(0.0, dmg) * float(st["poise_scale"])
	if float(st["poise_damage"]) >= float(st["max_poise"]) and float(st["clock"]) >= float(st["poise_immune_until"]):
		_enter_stagger(st, float(st["poise_break_seconds"]), true)
		return
	var hurt_dmg := float(st["hurt_reaction_damage"])
	if hurt_dmg > 0.0 and dmg >= hurt_dmg and state != STATE_WINDUP and state != STATE_RECOVER and state != STATE_HURT:
		st["state"] = STATE_HURT
		st["state_time"] = 0.0
		st["state_total"] = BOSS_HURT_REACTION_SECONDS
		st["anim"] = "hurt"
		st["hurt_count"] = int(st["hurt_count"]) + 1


static func _enter_stagger(st: Dictionary, seconds: float, from_poise_break: bool) -> void:
	st["state"] = STATE_STAGGER
	st["state_time"] = 0.0
	st["state_total"] = maxf(0.1, seconds)
	st["anim"] = "stagger"
	st["attack"] = {}
	if from_poise_break:
		st["stagger_count"] = int(st["stagger_count"]) + 1
		st["poise_damage"] = 0.0
		st["poise_immune_until"] = float(st["clock"]) + float(st["poise_immunity_seconds"])


static func _enter_recover(st: Dictionary, ability: Dictionary) -> void:
	st["state"] = STATE_RECOVER
	st["state_time"] = 0.0
	st["state_total"] = maxf(0.05, float(ability.get("activeSeconds", 0.0)) + float(ability.get("recoverySeconds", 0.3)))


static func _think_boss(st: Dictionary, engine: CombatEngine, target: Combatant, dist: float, delta: float) -> void:
	var c: Combatant = st["c"]
	var dx := target.position.x - c.position.x
	var dir_x := signf(dx) if absf(dx) > 0.001 else float(c.facing)
	var ai: Dictionary = st["ai"]
	var speed_factor := float(st["phase_move_bonus"])
	var preferred := float(ai.get("preferredRange", 100.0))
	# Breathing room between attacks: close the distance, but do not attack yet.
	if float(st["gap_left"]) > 0.0:
		st["gap_left"] = maxf(0.0, float(st["gap_left"]) - delta)
		if dist > preferred:
			_move(st, engine, dir_x, delta, speed_factor, "walk")
		else:
			_hold(st, c, dir_x)
		return
	var slot := _boss_choose_attack(st, engine, dist)
	if slot >= 0:
		_start_windup(st, slot, target)
		return
	if dist > preferred:
		_move(st, engine, dir_x, delta, speed_factor, "walk")
	else:
		_hold(st, c, dir_x)


## Weighted pick among the boss attacks that are ready in the current phase
## (range, cooldown, minPhase, maxUses and the phase's attackWeights).
static func _boss_choose_attack(st: Dictionary, engine: CombatEngine, dist: float) -> int:
	var attacks: Array = st["attacks"]
	var phase_num := int(st["phase_index"]) + 1
	var phases: Array = st["phases"]
	var weights: Dictionary = {}
	if int(st["phase_index"]) < phases.size():
		var w: Variant = (phases[int(st["phase_index"])] as Dictionary).get("attackWeights", {})
		if w is Dictionary:
			weights = w
	var options: Array = []
	var total := 0.0
	for i in attacks.size():
		var a: Dictionary = attacks[i]
		if not _boss_attack_ready(st, engine, a, dist, phase_num, weights):
			continue
		options.append(i)
		total += _boss_weight(a, weights)
	if options.is_empty() or total <= 0.0:
		return -1
	var rng: RandomNumberGenerator = st["rng"]
	var roll := rng.randf() * total
	var acc := 0.0
	for i in options:
		acc += _boss_weight(attacks[i], weights)
		if roll < acc:
			return int(i)
	return int(options[options.size() - 1])


static func _boss_weight(a: Dictionary, weights: Dictionary) -> float:
	var id := str(a.get("id", ""))
	if weights.is_empty():
		return 1.0
	return maxf(0.0, float(weights.get(id, 0.0)))


static func _boss_attack_ready(st: Dictionary, engine: CombatEngine, a: Dictionary, dist: float, phase_num: int, weights: Dictionary) -> bool:
	var c: Combatant = st["c"]
	if int(a.get("minPhase", 1)) > phase_num:
		return false
	if _boss_weight(a, weights) <= 0.0:
		return false
	if not c.can_act():
		return false
	var id := str(a.get("id", ""))
	if c.cooldown_of(id) > 0.0:
		return false
	if a.has("maxUses") and int((st["uses"] as Dictionary).get(id, 0)) >= int(a.get("maxUses", 0)):
		return false
	match str(a.get("kind", "")):
		"melee_arc":
			return dist <= float(a.get("range", 100.0)) * 0.92
		"aoe_self":
			return dist <= float(a.get("triggerRange", a.get("radius", 150.0)))
		"charge":
			return dist >= float(a.get("triggerMinRange", 180.0)) and dist <= float(a.get("triggerMaxRange", 600.0))
		"projectile":
			return dist >= float(a.get("triggerMinRange", 0.0)) and dist <= float(a.get("triggerMaxRange", a.get("range", 500.0)))
		"self_buff":
			return c.buff_remaining(str(a.get("buffId", id + "_buff"))) <= 0.0
		"summon_allies":
			return count_nearby_allies(st, engine, 5000.0) < int(a.get("maxActiveAllies", 4))
	return false


## Charge (Shoulder Charge): runs in the facing direction at chargeSpeed for
## activeSeconds. The first opposing combatant in the lane takes the hit and
## is knocked back. Hitting a wall / the arena edge ends the charge with the
## wallImpactStaggerSeconds stagger.
static func _start_charge(st: Dictionary, engine: CombatEngine, ability: Dictionary) -> void:
	var c: Combatant = st["c"]
	var id := str(ability.get("id", "charge"))
	c.cooldowns[id] = maxf(0.001, engine.effective_cooldown(c, ability))
	st["casts"] = int(st["casts"]) + 1
	st["state"] = STATE_CHARGE
	st["state_time"] = 0.0
	st["state_total"] = maxf(0.1, float(ability.get("activeSeconds", 0.8)))
	st["charge_dir"] = 1 if c.facing >= 0 else -1
	st["charge_hit"] = false
	st["charge_ability"] = ability
	st["attack"] = ability
	st["last_ok"] = true
	st["anim"] = str(ability.get("animation", "attack_charge"))


static func _update_charge(st: Dictionary, engine: CombatEngine, delta: float) -> void:
	var c: Combatant = st["c"]
	var ability: Dictionary = st["charge_ability"]
	if ability.is_empty():
		st["state"] = STATE_PURSUE
		return
	var dir := int(st["charge_dir"])
	c.facing = dir
	st["anim"] = str(ability.get("animation", "attack_charge"))
	var speed := float(ability.get("chargeSpeed", 480.0))
	var old_x := c.position.x
	var expected := speed * delta
	engine.move_actor_x(c, c.position.x + float(dir) * expected)
	var moved := absf(c.position.x - old_x)
	# Contact damage: the first living opposing combatant in the charge lane.
	if not bool(st["charge_hit"]):
		var width := float(ability.get("chargeWidth", 80.0))
		for entry in engine.combatants:
			if not (entry is Combatant):
				continue
			var h: Combatant = entry
			if h == c or h.team == c.team or not h.is_targetable():
				continue
			if absf(h.position.x - c.position.x) > width * 0.5 + h.body_size.x * 0.5:
				continue
			if absf(h.position.y - c.position.y) > 56.0:
				continue
			var info := h.take_damage(c.stats.snapshot(), ability, {"knockback_dir": Vector2(float(dir), 0.0), "source_id": c.id, "allow_crit": false})
			if not bool(info.get("ignored", false)):
				st["charge_hit"] = true
				st["hits"] = int(st["hits"]) + 1
			break
	# Wall / arena edge: stopped far short of the expected step.
	if expected > 0.0001 and moved < expected * 0.35:
		st["wall_impact"] = int(st["wall_impact"]) + 1
		var wall_stagger := float(ability.get("wallImpactStaggerSeconds", 0.0))
		if wall_stagger > 0.0:
			_enter_stagger(st, wall_stagger, false)
		else:
			_enter_recover(st, ability)
		return
	if float(st["state_time"]) >= float(st["state_total"]):
		_enter_recover(st, ability)


## Reinforcements: starts the cooldown, counts the use and leaves a
## summon_request the mission turns into real bandit spawns.
static func _finish_summon(st: Dictionary, engine: CombatEngine, ability: Dictionary) -> void:
	var c: Combatant = st["c"]
	var id := str(ability.get("id", "summon"))
	c.cooldowns[id] = maxf(0.001, engine.effective_cooldown(c, ability))
	st["casts"] = int(st["casts"]) + 1
	st["uses"][id] = int((st["uses"] as Dictionary).get(id, 0)) + 1
	st["summons_done"] = int(st["summons_done"]) + 1
	st["summon_request"] = {
		"abilityId": id,
		"name": str(ability.get("name", "Reinforcements")),
		"summons": (ability.get("summons", []) as Array).duplicate(true),
		"x": c.position.x,
		"facing": c.facing,
	}
	st["last_ok"] = true
	st["last_attack_id"] = id
	st["attack"] = ability
	st["state"] = STATE_RECOVER
	st["state_time"] = 0.0
	st["state_total"] = maxf(0.05, float(ability.get("activeSeconds", 0.0)) + float(ability.get("recoverySeconds", 0.3)))
	st["anim"] = str(ability.get("animation", "attack_summon"))


# ---------------------------------------------------------------------------
# Helpers
# ---------------------------------------------------------------------------

## Nearest living hero on the field (any hero team combatant).
static func nearest_hero(st: Dictionary, engine: CombatEngine) -> Combatant:
	var c: Combatant = st["c"]
	var best: Combatant = null
	var best_d := INF
	for entry in engine.combatants:
		if not (entry is Combatant):
			continue
		var h: Combatant = entry
		if h == c or h.team == c.team or not h.is_targetable():
			continue
		var d := absf(h.position.x - c.position.x)
		if d < best_d:
			best_d = d
			best = h
	return best


## Number of living allies (same team, not this enemy) within `radius` on the ground line.
static func count_nearby_allies(st: Dictionary, engine: CombatEngine, radius: float) -> int:
	var c: Combatant = st["c"]
	var n := 0
	for entry in engine.combatants:
		if not (entry is Combatant):
			continue
		var a: Combatant = entry
		if a == c or a.team != c.team or not a.is_targetable() or not a.is_ai_enemy:
			continue
		if absf(a.position.x - c.position.x) <= radius:
			n += 1
	return n


## Ability at a flat slot: attacks first, then behaviors.
static func _ability_at(st: Dictionary, slot: int) -> Dictionary:
	var attacks: Array = st["attacks"]
	if slot >= 0 and slot < attacks.size():
		return attacks[slot]
	var b := slot - attacks.size()
	var behaviors: Array = st["behaviors"]
	if b >= 0 and b < behaviors.size():
		return behaviors[b]
	return {}


static func _attack_at(st: Dictionary, index: int) -> Dictionary:
	var attacks: Array = st["attacks"]
	if index >= 0 and index < attacks.size():
		return attacks[index]
	return {}


static func _first_index_of_kind(st: Dictionary, kind: String) -> int:
	var attacks: Array = st["attacks"]
	for i in attacks.size():
		if str((attacks[i] as Dictionary).get("kind", "")) == kind:
			return i
	var behaviors: Array = st["behaviors"]
	for i in behaviors.size():
		if str((behaviors[i] as Dictionary).get("kind", "")) == kind:
			return attacks.size() + i
	return -1


static func _can_use(st: Dictionary, c: Combatant, slot: int) -> bool:
	var ability := _ability_at(st, slot)
	if ability.is_empty():
		return false
	if not c.can_act():
		return false
	return c.cooldown_of(str(ability.get("id", ""))) <= 0.0


# ---------------------------------------------------------------------------
# Read-only helpers (views, HUD, tests)
# ---------------------------------------------------------------------------

static func is_dead(st: Dictionary) -> bool:
	return str(st["state"]) == STATE_DEAD


## Telegraph progress 0..1 while winding up, else 0.
static func telegraph_progress(st: Dictionary) -> float:
	if str(st["state"]) != STATE_WINDUP:
		return 0.0
	var total := float(st["state_total"])
	if total <= 0.0001:
		return 1.0
	return clampf(float(st["state_time"]) / total, 0.0, 1.0)


## Pending attack name while winding up or recovering, else "".
static func pending_attack(st: Dictionary) -> String:
	if str(st["state"]) == STATE_WINDUP or str(st["state"]) == STATE_RECOVER:
		return str(st["attack"].get("name", ""))
	return ""


## Animation name the view should play for the current AI state.
static func current_anim(st: Dictionary) -> String:
	if str(st["state"]) == STATE_DEAD or not (st["c"] as Combatant).alive:
		return "die"
	if str(st["state"]) == STATE_HURT:
		return "hurt"
	if str(st["state"]) == STATE_STAGGER:
		return "stagger"
	if str(st["state"]) == STATE_CHARGE:
		return str(st["attack"].get("animation", "attack_charge"))
	if str(st["state"]) == STATE_ALERT:
		return "alert"
	if str(st["state"]) == STATE_WINDUP or str(st["state"]) == STATE_RECOVER:
		return str(st["attack"].get("animation", "attack"))
	return str(st["anim"])


static func to_debug(st: Dictionary) -> Dictionary:
	var c: Combatant = st["c"]
	var ap: Vector2 = st.get("aim_point", Vector2.INF)
	var aim_x := -99999.0
	if ap != Vector2.INF:
		aim_x = snappedf(ap.x, 0.1)
	return {
		"id": st["id"],
		"enemyId": st["enemyId"],
		"name": c.display_name,
		"tier": st["tier"],
		"profile": st["profile"],
		"wave": st["wave"],
		"alive": c.alive,
		"state": st["state"],
		"alerted": bool(st["alerted"]),
		"provoked": bool(st.get("provoked", false)),
		"anim": current_anim(st),
		"x": snappedf(c.position.x, 0.1),
		"y": snappedf(c.position.y, 0.1),
		"facing": c.facing,
		"hp": snappedf(c.stats.hp, 0.01),
		"maxHp": snappedf(c.stats.max_hp(), 0.01),
		"moveSpeed": snappedf(c.stats.move_speed(), 0.01),
		"damage": snappedf(c.stats.damage(), 0.01),
		"damagePercent": snappedf(c.stats.damage_percent, 0.01),
		"attackSpeedPercent": snappedf(c.stats.attack_speed_percent, 0.01),
		"frozen": c.is_frozen(),
		"stunned": c.is_stunned(),
		"telegraph": snappedf(telegraph_progress(st), 0.01),
		"pendingAttack": pending_attack(st),
		"aimPointX": aim_x,
		"lastAttack": st["last_attack_id"],
		"casts": int(st["casts"]),
		"hits": int(st["hits"]),
		"flinches": int(st["flinches"]),
		"buffs": c.buffs_debug(),
		"cooldowns": c.cooldowns.duplicate(),
		"boss": c.is_boss,
		"scripted": bool(st.get("scripted", false)),
		"phase": str(st.get("phase_id", "")),
		"phaseIndex": int(st.get("phase_index", 0)),
		"phaseChanges": int(st.get("phase_changed", 0)),
		"poise": snappedf(float(st.get("poise_damage", 0.0)), 0.01),
		"maxPoise": snappedf(float(st.get("max_poise", 0.0)), 0.01),
		"gapLeft": snappedf(float(st.get("gap_left", 0.0)), 0.01),
		"roarLeft": snappedf(float(st.get("roar_left", 0.0)), 0.01),
		"staggerCount": int(st.get("stagger_count", 0)),
		"hurtCount": int(st.get("hurt_count", 0)),
		"wallImpacts": int(st.get("wall_impact", 0)),
		"uses": (st.get("uses", {}) as Dictionary).duplicate(),
		"summonsDone": int(st.get("summons_done", 0)),
		"invulnerable": c.invulnerable,
	}
