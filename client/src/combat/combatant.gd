class_name Combatant
extends RefCounted

## One combat entity (hero, enemy, boss or training dummy): statistics, health,
## mana, shields, buffs, statuses, cooldowns and its ability list. All numbers
## come from the statistics block, so the same class serves every hero and
## every enemy archetype.

signal damaged(info: Dictionary)
signal healed(info: Dictionary)
signal died(info: Dictionary)
signal went_down(info: Dictionary)
signal revived(info: Dictionary)
signal shield_changed(info: Dictionary)
signal buffs_changed(info: Dictionary)
signal status_changed(info: Dictionary)
signal block_changed(info: Dictionary)

var id := ""
var display_name := ""
var team := "hero"              # "hero" or "enemy"
var actor_kind := ""            # hero id, enemy/dummy id or "civilian_rope" (presentation only)
var is_boss := false
var is_rope := false            # Phase 4: rope hurtbox of a captured civilian
var is_ai_enemy := false        # Phase 4: true for enemies built with from_enemy
var is_container := false       # Phase 6: loot container hurtbox (barrel, crate, chest, box)
var invulnerable := false       # Phase 6: boss intro / death cinematic protection
var hit_immunity := 0.0         # Phase 4: short rope-hit immunity window in seconds
var alive := true
var downed := false

var rules: CombatRules
var stats: CombatStats
var status: StatusSet

## Feet position in arena world coordinates (y grows downward).
var position := Vector2.ZERO
var facing := 1
var body_size := Vector2(20, 42)
var flinch_resistance := 0.0
var knockback_velocity := Vector2.ZERO
var jump_velocity := 0.0
var on_ground := true
var ground_y := 320.0
## Floors at or below this height are skipped while falling after a Crouch +
## Jump drop through a one-way deck (Terrain.NO_IGNORE when not dropping).
var drop_ignore_y := -1.0e9
## Dash state (Shift): a short burst of movement in one direction that spends
## stamina. dash_time_left counts down while the burst moves the combatant.
var dash_time_left := 0.0
var dash_cooldown := 0.0
var dash_dir_x := 1
var dash_speed := 0.0
## Stamina does not regenerate until this delay (seconds) reaches zero.
var stamina_regen_delay := 0.0

var abilities: Array = []
var ability_by_slot: Dictionary = {}
var primary_ability: Dictionary = {}
var cooldowns: Dictionary = {}
var potions := 0

var hit_flash := 0.0
var last_damage_taken := 0.0
var last_heal_received := 0.0
var hits_taken := 0
var rng: RandomNumberGenerator
var dot_callback := Callable()


static func from_hero(hero: Dictionary, combat_rules: CombatRules) -> Combatant:
	var c := Combatant.new()
	c.id = str(hero.get("id", "hero"))
	c.actor_kind = c.id
	c.display_name = str(hero.get("name", "Hero"))
	c.team = "hero"
	c.rules = combat_rules
	c.status = StatusSet.new()
	c.stats = CombatStats.from_hero(hero, combat_rules)
	c.body_size = Vector2(20, 42)
	c.set_abilities(hero.get("abilities", []))
	return c


static func from_dummy(instance_id: String, dummy: Dictionary, combat_rules: CombatRules) -> Combatant:
	var c := Combatant.new()
	c.id = instance_id
	c.actor_kind = str(dummy.get("id", "dummy"))
	c.display_name = str(dummy.get("name", "Dummy"))
	c.team = "enemy"
	c.rules = combat_rules
	c.status = StatusSet.new()
	c.is_boss = bool(dummy.get("isBoss", false))
	c.stats = CombatStats.from_dummy(dummy, combat_rules)
	var body: Dictionary = dummy.get("body", {})
	c.flinch_resistance = clampf(float(body.get("flinchResistance", 0.0)), 0.0, 1.0)
	c.body_size = Vector2(float(body.get("width", 20)), float(body.get("height", 42)))
	c.set_abilities(dummy.get("attacks", []))
	return c


## Builds a bandit (or any enemy archetype) from an entry in enemies.json.
## The ability list is the enemy's attacks followed by its behaviors, so
## ability slots are "attack0", "attack1", ... in that order.
static func from_enemy(instance_id: String, enemy: Dictionary, combat_rules: CombatRules, hp_scale: float = 1.0) -> Combatant:
	var c := Combatant.new()
	c.id = instance_id
	c.actor_kind = str(enemy.get("id", "enemy"))
	c.display_name = str(enemy.get("name", c.actor_kind))
	c.team = "enemy"
	c.rules = combat_rules
	c.status = StatusSet.new()
	c.is_boss = str(enemy.get("tier", "")) == "boss"
	c.is_ai_enemy = true
	c.stats = CombatStats.from_enemy(enemy, combat_rules, hp_scale)
	var sprite: Dictionary = enemy.get("sprite", {})
	c.body_size = Vector2(float(sprite.get("bodyWidth", 28.0)), float(sprite.get("bodyHeight", 52.0)))
	c.flinch_resistance = clampf(c.stats.flinch_resistance, 0.0, 1.0)
	var abilities: Array = []
	for entry in enemy.get("attacks", []):
		if entry is Dictionary:
			abilities.append(entry)
	for entry in enemy.get("behaviors", []):
		if entry is Dictionary:
			abilities.append(entry)
	c.set_abilities(abilities)
	return c


## Builds the separate rope hurtbox of a captured civilian (Game Design 9.1).
## The rope is a combatant so that hero attacks, arrows and areas hit it
## through the normal combat pipeline. The civilian itself is never a
## combatant and cannot take damage.
## Builds the breakable hurtbox of one loot container (Phase 6 solo mission,
## ported from the server Combatant.fromContainer). Containers are team
## "enemy" so hero attacks, arrows and areas break them. They are never AI
## enemies: enemy attacks, ally buffs and the enemy AI ignore them.
static func from_container(container_id: String, container_def: Dictionary, combat_rules: CombatRules) -> Combatant:
	var c := Combatant.new()
	c.id = container_id
	c.actor_kind = "loot_container"
	c.display_name = str(container_def.get("name", "Container"))
	c.team = "enemy"
	c.rules = combat_rules
	c.status = StatusSet.new()
	c.is_container = true
	var box: Dictionary = container_def.get("collision", {})
	c.body_size = Vector2(float(box.get("width", 32.0)), float(box.get("height", 32.0)))
	c.stats = CombatStats.new()
	c.stats.base_max_hp = maxf(1.0, float(container_def.get("hitPoints", 1.0)))
	c.stats.hp = c.stats.max_hp()
	c.stats.base_move_speed = 0.0
	c.stats.base_damage = 0.0
	c.stats.base_defense = 0.0
	return c


static func from_rope(rope_id: String, civilian_type: Dictionary, combat_rules: CombatRules) -> Combatant:
	var c := Combatant.new()
	c.id = rope_id
	c.actor_kind = "civilian_rope"
	c.display_name = str(civilian_type.get("name", "Rope"))
	c.team = "enemy"
	c.rules = combat_rules
	c.status = StatusSet.new()
	c.is_rope = true
	var box: Dictionary = civilian_type.get("ropeHurtbox", {})
	c.body_size = Vector2(float(box.get("width", 30.0)), float(box.get("height", 52.0)))
	c.stats = CombatStats.new()
	c.stats.base_max_hp = maxf(1.0, float(civilian_type.get("ropeHitPoints", 24.0)))
	c.stats.hp = c.stats.max_hp()
	c.stats.base_move_speed = 0.0
	c.stats.base_damage = 0.0
	c.stats.base_defense = 0.0
	return c


func set_abilities(list: Array) -> void:
	abilities = []
	ability_by_slot = {}
	primary_ability = {}
	for entry in list:
		if entry is Dictionary:
			var ability: Dictionary = entry
			abilities.append(ability)
			var slot := str(ability.get("inputSlot", ""))
			if slot != "":
				ability_by_slot[slot] = ability
			if slot == "primary" or (primary_ability.is_empty() and slot == "" and abilities.size() == 1):
				if slot == "primary":
					primary_ability = ability
	if primary_ability.is_empty():
		for entry in abilities:
			if str(entry.get("kind", "")) in ["projectile", "melee_arc", "direct_damage", "damage_over_time", "wand_bolt"]:
				primary_ability = entry
				break
	# Enemies without input slots use their first attack as the primary attack.
	if primary_ability.is_empty() and abilities.size() > 0:
		primary_ability = abilities[0]


## Looks up an ability by input slot ("primary", "ability1", ...). Combatants
## without input slots (enemies, dummy attacks) use their first attack as
## "primary" and "attack0", "attack1", ... for the rest.
func ability_in_slot(slot: String) -> Dictionary:
	if ability_by_slot.has(slot):
		return ability_by_slot[slot]
	if slot == "primary" and not primary_ability.is_empty():
		return primary_ability
	if slot.begins_with("attack"):
		var index := int(slot.substr(6))
		if index >= 0 and index < abilities.size():
			return abilities[index]
	return {}


func center() -> Vector2:
	return Vector2(position.x, position.y - body_size.y * 0.5)


## World point where this combatant's shots leave the weapon: the feet
## position raised by the ability's `originHeight` (pixels above the feet,
## taken from the bow / staff art). Abilities without it fall back to the
## body centre.
func projectile_origin(ability: Dictionary) -> Vector2:
	var height := float(ability.get("originHeight", body_size.y * 0.5))
	return Vector2(position.x, position.y - height)


func hurtbox_rect() -> Rect2:
	return Rect2(position.x - body_size.x * 0.5, position.y - body_size.y, body_size.x, body_size.y)


func is_targetable() -> bool:
	return alive and not downed


func is_frozen() -> bool:
	return status.freeze_remaining > 0.0


func is_stunned() -> bool:
	return status.stun_remaining > 0.0


func is_blocking() -> bool:
	return status.blocking


func blocks_attack() -> bool:
	return status.blocking and bool(status.block_ability.get("blocksAttack", false))


func blocks_jump() -> bool:
	return status.blocking and bool(status.block_ability.get("blocksJump", false))


func can_act() -> bool:
	return is_targetable() and not is_frozen() and not is_stunned() and not is_blocking()


func cooldown_of(ability_id: String) -> float:
	return float(cooldowns.get(ability_id, 0.0))


func buff_remaining(buff_id: String) -> float:
	return status.buff_remaining(buff_id)


func cooldown_ratio(ability_id: String, total: float) -> float:
	if total <= 0.0:
		return 0.0
	return clampf(cooldown_of(ability_id) / total, 0.0, 1.0)


## Recomputes the aggregated modifiers from buffs, slows and blocking, then
## clamps HP / mana (bonus health expiry lowers the maximum).
func apply_modifiers() -> void:
	var agg: Dictionary = status.aggregate_modifiers()
	stats.damage_percent = float(agg["damagePercent"])
	stats.attack_speed_percent = float(agg["attackSpeedPercent"])
	stats.move_speed_percent = float(agg["moveSpeedPercent"])
	stats.damage_reduction_percent = float(agg["damageReductionPercent"])
	stats.bonus_max_hp_percent = float(agg["bonusMaxHpPercent"])
	stats.mana_regen_percent = float(agg["manaRegenPercent"])
	stats.clamp_pools()


# ---------------------------------------------------------------------------
# Damage, healing, shields
# ---------------------------------------------------------------------------

## Applies one hit. `opts`: allow_crit (bool), source_id, knockback_dir (Vector2),
## is_dot (bool), ability_id override.
func take_damage(attacker_stats: CombatStats, ability: Dictionary, opts: Dictionary = {}) -> Dictionary:
	if not alive or downed:
		return {"ignored": true, "target_id": id}
	if invulnerable:
		return {"ignored": true, "target_id": id, "invulnerable": true}
	if is_rope and hit_immunity > 0.0:
		return {"ignored": true, "target_id": id, "immune": true}
	# A raised block (blocksAttack) negates the whole hit: melee, shots, splash,
	# area hits and damage over time. No HP or shield is lost and no knockback applies.
	if blocks_attack():
		var blocked_info := {
			"target": self,
			"target_id": id,
			"display_name": display_name,
			"amount": 0,
			"absorbed": 0.0,
			"hp_damage": 0.0,
			"hp_before": snappedf(stats.hp, 0.01),
			"hp_after": snappedf(stats.hp, 0.01),
			"crit": false,
			"damage_type": str(ability.get("damageType", "physical")),
			"ability_id": str(opts.get("ability_id", ability.get("id", ""))),
			"ability_name": str(ability.get("name", "")),
			"source_id": str(opts.get("source_id", "")),
			"position": center(),
			"is_dot": bool(opts.get("is_dot", false)),
			"shield_broken": false,
			"killed": false,
			"downed_now": false,
			"blocked": true,
		}
		damaged.emit(blocked_info)
		return blocked_info
	var allow_crit := bool(opts.get("allow_crit", true))
	var result: Dictionary = CombatResolver.compute_damage(attacker_stats, stats, ability, rules, rng, allow_crit)
	var final_amount := int(result["final"])
	var shield_broken := false
	var absorbed := 0.0
	if status.shield_pool > 0.0:
		absorbed = minf(status.shield_pool, float(final_amount))
		status.shield_pool -= absorbed
		if status.shield_pool <= 0.0001:
			status.shield_pool = 0.0
			status.shield_time = 0.0
			status.shield_source = ""
			status.shield_name = ""
			shield_broken = true
	var hp_damage := float(final_amount) - absorbed
	var hp_before := stats.hp
	stats.hp = maxf(0.0, stats.hp - hp_damage)
	hits_taken += 1
	last_damage_taken = hp_damage
	hit_flash = 0.14
	if is_rope and rules != null and rules.rope_hit_invulnerability_enabled:
		hit_immunity = rules.rope_hit_invulnerability

	var force := float(ability.get("knockback", 0.0))
	var dir: Vector2 = opts.get("knockback_dir", Vector2.ZERO)
	if force > 0.0 and dir.length_squared() > 0.0001:
		knockback_velocity += dir.normalized() * force * (1.0 - clampf(flinch_resistance, 0.0, 1.0))

	var info := {
		"target": self,
		"target_id": id,
		"display_name": display_name,
		"amount": final_amount,
		"absorbed": snappedf(absorbed, 0.01),
		"hp_damage": snappedf(hp_damage, 0.01),
		"hp_before": snappedf(hp_before, 0.01),
		"hp_after": snappedf(stats.hp, 0.01),
		"crit": bool(result["crit"]),
		"damage_type": str(ability.get("damageType", "physical")),
		"ability_id": str(opts.get("ability_id", ability.get("id", ""))),
		"ability_name": str(ability.get("name", "")),
		"source_id": str(opts.get("source_id", "")),
		"position": center(),
		"is_dot": bool(opts.get("is_dot", false)),
		"shield_broken": shield_broken,
		"killed": false,
		"downed_now": false,
	}
	if shield_broken:
		shield_changed.emit({"target": self, "target_id": id, "action": "broken", "pool": 0.0, "position": center()})

	if stats.hp <= 0.0:
		status.blocking = false
		status.block_ability = {}
		dash_time_left = 0.0
		if team == "hero":
			downed = true
			info["downed_now"] = true
		else:
			alive = false
			info["killed"] = true
	damaged.emit(info)
	if bool(info["downed_now"]):
		went_down.emit(info)
	elif bool(info["killed"]):
		died.emit(info)
	return info


## Restores HP up to the maximum. Downed or dead combatants are not healed.
func heal(amount: float, source_id: String = "", ability_id: String = "") -> Dictionary:
	if not alive or downed or amount <= 0.0:
		return {"ignored": true, "applied": 0.0, "target_id": id}
	var hp_before := stats.hp
	stats.hp = minf(stats.max_hp(), stats.hp + amount)
	var applied := stats.hp - hp_before
	last_heal_received = applied
	var info := {
		"target": self,
		"target_id": id,
		"display_name": display_name,
		"amount": snappedf(applied, 0.01),
		"requested": snappedf(amount, 0.01),
		"hp_before": snappedf(hp_before, 0.01),
		"hp_after": snappedf(stats.hp, 0.01),
		"source_id": source_id,
		"ability_id": ability_id,
		"position": center(),
		"ignored": applied <= 0.0,
	}
	if applied > 0.0:
		healed.emit(info)
	return info


func heal_percent(percent: float, source_id: String = "", ability_id: String = "") -> Dictionary:
	return heal(stats.max_hp() * percent / 100.0, source_id, ability_id)


## Revives a downed hero with a percentage of maximum HP (default from balance rules).
func revive(hp_percent: float = -1.0, source_id: String = "") -> Dictionary:
	if not downed:
		return {"ignored": true, "target_id": id}
	var pct := hp_percent if hp_percent >= 0.0 else rules.revive_hp_percent
	downed = false
	alive = true
	knockback_velocity = Vector2.ZERO
	jump_velocity = 0.0
	on_ground = true
	drop_ignore_y = -1.0e9
	position.y = ground_y
	status.freeze_remaining = 0.0
	status.stun_remaining = 0.0
	status.blocking = false
	status.block_ability = {}
	status.slows.clear()
	dash_time_left = 0.0
	dash_cooldown = 0.0
	stamina_regen_delay = 0.0
	stats.hp = maxf(1.0, round(stats.max_hp() * pct / 100.0))
	stats.stamina = stats.max_stamina()
	apply_modifiers()
	var info := {
		"target": self,
		"target_id": id,
		"hp_percent": pct,
		"hp_after": snappedf(stats.hp, 0.01),
		"source_id": source_id,
		"position": center(),
	}
	revived.emit(info)
	status_changed.emit({"target": self, "target_id": id, "action": "revived"})
	return info


## Resets a dead enemy / training dummy for another round.
func reset_for_respawn() -> void:
	alive = true
	downed = false
	knockback_velocity = Vector2.ZERO
	jump_velocity = 0.0
	on_ground = true
	drop_ignore_y = -1.0e9
	hit_flash = 0.0
	status = StatusSet.new()
	cooldowns.clear()
	stats = stats.snapshot()
	stats.hp = stats.max_hp()
	stats.mana = stats.max_mana()
	stats.stamina = stats.max_stamina()
	dash_time_left = 0.0
	dash_cooldown = 0.0
	stamina_regen_delay = 0.0
	apply_modifiers()


func add_shield(pool: float, duration: float, source_id: String = "", shield_name: String = "Shield") -> void:
	if pool <= 0.0 or duration <= 0.0:
		return
	# A new shield replaces the previous one; shields never stack.
	status.shield_pool = pool
	status.shield_time = duration
	status.shield_source = source_id
	status.shield_name = shield_name
	shield_changed.emit({
		"target": self,
		"target_id": id,
		"action": "applied",
		"pool": snappedf(pool, 0.01),
		"duration": snappedf(duration, 0.01),
		"source_id": source_id,
		"name": shield_name,
		"position": center(),
	})


# ---------------------------------------------------------------------------
# Buffs and crowd control
# ---------------------------------------------------------------------------

## Applies (or refreshes) a buff definition ({id, name, durationSeconds, modifiers}).
## Returns "applied", "refreshed" or "ignored".
func apply_buff(def: Dictionary, source_id: String = "") -> String:
	if not alive or downed:
		return "ignored"
	if def.is_empty() or float(def.get("durationSeconds", 0.0)) <= 0.0:
		return "ignored"
	var action := status.apply_buff(def)
	apply_modifiers()
	buffs_changed.emit({
		"target": self,
		"target_id": id,
		"action": action,
		"buff_id": str(def.get("id", "")),
		"name": str(def.get("name", "")),
		"remaining": snappedf(status.buff_remaining(str(def.get("id", ""))), 0.01),
		"duration": snappedf(float(def.get("durationSeconds", 0.0)), 0.01),
		"stacks": 1,
		"source_id": source_id,
		"position": center(),
	})
	return action


func remove_buff(buff_id: String, reason: String = "removed") -> void:
	if not status.has_buff(buff_id):
		return
	status.buffs.erase(buff_id)
	apply_modifiers()
	buffs_changed.emit({
		"target": self,
		"target_id": id,
		"action": "expired" if reason == "expired" else "removed",
		"buff_id": buff_id,
		"name": "",
		"remaining": 0.0,
		"stacks": 0,
		"position": center(),
	})


## Freezes the target. Returns true when the freeze lands. Bosses are slowed
## instead, and a target with freeze immunity cannot be frozen again yet.
func apply_freeze(seconds: float) -> bool:
	if not alive or downed or seconds <= 0.0:
		return false
	if status.freeze_immunity > 0.0:
		return false
	if is_boss:
		apply_slow(rules.boss_freeze_slow_percent, rules.boss_freeze_slow_seconds, "freeze_boss")
		return false
	status.freeze_remaining = maxf(status.freeze_remaining, seconds)
	dash_time_left = 0.0
	stop_block("frozen")
	status_changed.emit({"target": self, "target_id": id, "action": "frozen", "seconds": snappedf(seconds, 0.01), "position": center()})
	return true


func apply_slow(percent: float, seconds: float, key: String = "slow") -> void:
	if not alive or downed or percent <= 0.0 or seconds <= 0.0:
		return
	status.slows[key] = {"percent": percent, "remaining": seconds}
	apply_modifiers()
	status_changed.emit({"target": self, "target_id": id, "action": "slowed", "percent": percent, "seconds": snappedf(seconds, 0.01), "position": center()})


func apply_stun(seconds: float, source_id: String = "") -> void:
	if not alive or downed or seconds <= 0.0:
		return
	status.stun_remaining = maxf(status.stun_remaining, seconds)
	dash_time_left = 0.0
	stop_block("stunned")
	status_changed.emit({"target": self, "target_id": id, "action": "stunned", "seconds": snappedf(seconds, 0.01), "source_id": source_id, "position": center()})


## Adds a damage-over-time effect. Re-applying the same ability refreshes it.
func apply_dot(snapshot_stats: CombatStats, ability: Dictionary, duration: float, interval: float, source_id: String = "") -> void:
	if not alive or downed or duration <= 0.0 or interval <= 0.0:
		return
	var dot_id := str(ability.get("id", "dot"))
	for i in range(status.dots.size() - 1, -1, -1):
		if str(status.dots[i].get("id", "")) == dot_id and str(status.dots[i].get("source_id", "")) == source_id:
			status.dots.remove_at(i)
	status.dots.append({
		"id": dot_id,
		"name": str(ability.get("name", dot_id)),
		"remaining": duration,
		"interval": interval,
		"timer": interval,
		"snapshot": snapshot_stats,
		"ability": ability.duplicate(true),
		"source_id": source_id,
	})
	status_changed.emit({"target": self, "target_id": id, "action": "dot_applied", "dot_id": dot_id, "seconds": snappedf(duration, 0.01), "source_id": source_id, "position": center()})


func start_block(ability: Dictionary) -> void:
	if not alive or downed:
		return
	# A timed block ends after durationSeconds; 0 duration = channel until stopped.
	status.blocking = true
	status.block_ability = ability.duplicate(true)
	status.block_time = float(ability.get("durationSeconds", 0.0))
	apply_modifiers()
	block_changed.emit({"target": self, "target_id": id, "action": "started", "ability_id": str(ability.get("id", ""))})


func stop_block(reason: String = "released") -> void:
	if not status.blocking:
		return
	status.blocking = false
	status.block_ability = {}
	status.block_time = 0.0
	apply_modifiers()
	block_changed.emit({"target": self, "target_id": id, "action": "ended", "reason": reason})


# ---------------------------------------------------------------------------
# Per-frame update
# ---------------------------------------------------------------------------

func update(delta: float) -> void:
	hit_flash = maxf(0.0, hit_flash - delta)
	hit_immunity = maxf(0.0, hit_immunity - delta)
	if knockback_velocity.length_squared() > 1.0:
		position += knockback_velocity * delta
		knockback_velocity = knockback_velocity.move_toward(Vector2.ZERO, 420.0 * delta)
	else:
		knockback_velocity = Vector2.ZERO
	for ability_id in cooldowns.keys():
		cooldowns[ability_id] = maxf(0.0, float(cooldowns[ability_id]) - delta)
	dash_cooldown = maxf(0.0, dash_cooldown - delta)
	# dash_time_left counts down inside CombatEngine.apply_movement (the dash
	# burst itself), so the total travel distance equals dash_distance exactly.
	if not alive or downed:
		return

	var ev: Dictionary = status.tick(delta, rules.freeze_immunity_seconds)
	var needs_recompute := false
	for buff_id in ev["expired_buffs"]:
		buffs_changed.emit({
			"target": self,
			"target_id": id,
			"action": "expired",
			"buff_id": buff_id,
			"name": "",
			"remaining": 0.0,
			"stacks": 0,
			"position": center(),
		})
		needs_recompute = true
	if not ev["expired_slows"].is_empty():
		needs_recompute = true
	if bool(ev["freeze_ended"]):
		status_changed.emit({"target": self, "target_id": id, "action": "freeze_ended", "position": center()})
	if bool(ev["stun_ended"]):
		status_changed.emit({"target": self, "target_id": id, "action": "stun_ended", "position": center()})
	if bool(ev["shield_expired"]):
		shield_changed.emit({"target": self, "target_id": id, "action": "expired", "pool": 0.0, "position": center()})
	if bool(ev["block_ended"]):
		needs_recompute = true
		block_changed.emit({"target": self, "target_id": id, "action": "ended", "reason": "expired"})
	if needs_recompute:
		apply_modifiers()

	# Damage over time.
	for i in range(status.dots.size() - 1, -1, -1):
		var dot: Dictionary = status.dots[i]
		dot["remaining"] = float(dot["remaining"]) - delta
		dot["timer"] = float(dot["timer"]) - delta
		if float(dot["timer"]) <= 0.000001:
			dot["timer"] = float(dot["timer"]) + maxf(0.05, float(dot["interval"]))
			if dot_callback.is_valid():
				dot_callback.call(self, dot)
			if not alive or downed:
				return
		if float(dot["remaining"]) <= 0.000001:
			status.dots.remove_at(i)

	# Hero block: drains stamina while held and ends when the pool is empty.
	var block_stamina := float(status.block_ability.get("staminaPerSecond", 0.0))
	if status.blocking and block_stamina > 0.0:
		stamina_regen_delay = rules.stamina_regen_delay_seconds if rules != null else 0.6
		var drain := block_stamina * delta
		if stats.stamina <= drain + 0.000001:
			stats.stamina = 0.0
			stop_block("stamina")
		else:
			stats.stamina -= drain
	else:
		stamina_regen_delay = maxf(0.0, stamina_regen_delay - delta)
		if stamina_regen_delay <= 0.0 and rules != null and stats.stamina < stats.max_stamina():
			stats.stamina = minf(stats.max_stamina(), stats.stamina + rules.stamina_regen_per_second * delta)

	# Channeled block drains mana and ends when mana runs out.
	if status.blocking and float(status.block_ability.get("channelManaPerSecond", 0.0)) > 0.0 and status.block_time <= 0.0:
		var drain := float(status.block_ability.get("channelManaPerSecond", 0.0)) * delta
		if stats.mana <= drain:
			stats.mana = 0.0
			stop_block("mana")
		else:
			stats.mana -= drain

	if not status.blocking:
		stats.mana = minf(stats.max_mana(), stats.mana + stats.mana_regen() * delta)
	else:
		stats.clamp_pools()


# ---------------------------------------------------------------------------
# Debug / presentation helpers
# ---------------------------------------------------------------------------

func buffs_debug() -> Array:
	var out: Array = []
	for buff_id in status.buffs:
		var entry: Dictionary = status.buffs[buff_id]
		out.append({
			"id": buff_id,
			"name": str(entry.get("name", buff_id)),
			"remaining": snappedf(float(entry.get("remaining", 0.0)), 0.01),
			"duration": snappedf(float(entry.get("duration", 0.0)), 0.01),
			"stacks": 1,
			"color": str(entry.get("color", "#e2b85b")),
			"modifiers": entry.get("modifiers", {}),
		})
	return out


func status_summary() -> Dictionary:
	return {
		"frozen": is_frozen(),
		"freezeRemaining": snappedf(status.freeze_remaining, 0.01),
		"freezeImmunity": snappedf(status.freeze_immunity, 0.01),
		"stunned": is_stunned(),
		"stunRemaining": snappedf(status.stun_remaining, 0.01),
		"slowed": status.strongest_slow_percent() > 0.0,
		"slowPercent": snappedf(status.strongest_slow_percent(), 0.01),
		"blocking": status.blocking,
		"flags": status.status_flags(),
	}


func to_debug(include_abilities := false) -> Dictionary:
	var out := {
		"id": id,
		"kind": actor_kind,
		"name": display_name,
		"team": team,
		"alive": alive,
		"downed": downed,
		"hp": snappedf(stats.hp, 0.01),
		"maxHp": snappedf(stats.max_hp(), 0.01),
		"mana": snappedf(stats.mana, 0.01),
		"maxMana": snappedf(stats.max_mana(), 0.01),
		"stamina": snappedf(stats.stamina, 0.01),
		"maxStamina": snappedf(stats.max_stamina(), 0.01),
		"blocking": status.blocking,
		"dashCooldown": snappedf(dash_cooldown, 0.01),
		"dashing": dash_time_left > 0.0,
		"stats": stats.to_debug(),
		"shield": snappedf(status.shield_pool, 0.01),
		"shieldTime": snappedf(status.shield_time, 0.01),
		"buffs": buffs_debug(),
		"status": status_summary(),
		"potions": potions,
		"position": {"x": snappedf(position.x, 0.1), "y": snappedf(position.y, 0.1)},
		"facing": facing,
		"knockback": snappedf(knockback_velocity.x, 0.1),
		"cooldowns": {},
		"dots": [],
		"hitsTaken": hits_taken,
		"lastDamageTaken": snappedf(last_damage_taken, 0.01),
	}
	for key in cooldowns:
		out["cooldowns"][key] = snappedf(float(cooldowns[key]), 0.01)
	for dot in status.dots:
		out["dots"].append({"id": dot["id"], "remaining": snappedf(float(dot["remaining"]), 0.01), "interval": float(dot["interval"])})
	if include_abilities:
		out["abilities"] = abilities.duplicate(true)
	return out
