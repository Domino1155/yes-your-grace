class_name CombatStats
extends RefCounted

## Configurable statistics for any combatant (hero, enemy or training dummy).
## Base values come from data; timed effects (buffs, slows, blocking) write the
## aggregated modifier fields below, so no generic script hardcodes hero or
## enemy numbers.

# --- Base configuration ---
var base_max_hp := 100.0
var base_damage := 10.0
var base_max_mana := 0.0
var base_mana_regen := 0.0
var base_max_stamina := 0.0
var base_move_speed := 0.0
var base_attack_interval := 1.0
var base_defense := 0.0
var base_crit_chance := 0.0
var flinch_resistance := 0.0

# --- Current pools ---
var hp := 100.0
var mana := 0.0
var stamina := 0.0

# --- Aggregated modifiers (recomputed by Combatant.apply_modifiers) ---
var damage_percent := 0.0
var attack_speed_percent := 0.0
var move_speed_percent := 0.0
var damage_reduction_percent := 0.0
var bonus_max_hp_percent := 0.0
var mana_regen_percent := 0.0

# --- Caps (set from CombatRules) ---
var max_defense_reduction := 0.75
var max_damage_reduction := 0.80
var move_speed_min_factor := 0.25
var move_speed_max_factor := 2.50
var min_attack_interval := 0.05


## Builds stats from a hero entry in heroes.json (stats block).
static func from_hero(hero: Dictionary, rules: CombatRules) -> CombatStats:
	var s := CombatStats.new()
	s.apply_block(hero.get("stats", {}), rules)
	s.hp = s.max_hp()
	s.mana = s.max_mana()
	s.stamina = s.max_stamina()
	return s


## Builds stats from a training dummy entry in training.json (stats block).
static func from_dummy(dummy: Dictionary, rules: CombatRules) -> CombatStats:
	var s := CombatStats.new()
	s.apply_block(dummy.get("stats", {}), rules)
	var body: Dictionary = dummy.get("body", {})
	s.flinch_resistance = clampf(float(body.get("flinchResistance", 0.0)), 0.0, 1.0)
	s.hp = s.max_hp()
	s.mana = s.max_mana()
	s.stamina = s.max_stamina()
	return s


## Builds stats from an enemy entry in enemies.json (stats block). `hp_scale`
## is the party-size HP multiplier from balance.json (1.0 for solo).
static func from_enemy(enemy: Dictionary, rules: CombatRules, hp_scale: float = 1.0) -> CombatStats:
	var s := CombatStats.new()
	var block: Dictionary = enemy.get("stats", {})
	s.apply_block(block, rules)
	var flinch := clampf(float(block.get("flinchResistance", 0.0)), 0.0, 1.0)
	s.flinch_resistance = flinch
	s.base_max_hp = maxf(1.0, s.base_max_hp * maxf(0.01, hp_scale))
	s.hp = s.max_hp()
	s.mana = s.max_mana()
	s.stamina = s.max_stamina()
	return s


## Reads the shared stat names used by heroes.json and training.json.
func apply_block(block: Dictionary, rules: CombatRules) -> void:
	base_max_hp = float(block.get("maxHp", block.get("hp", base_max_hp)))
	base_damage = float(block.get("damage", base_damage))
	base_max_mana = float(block.get("maxMana", base_max_mana))
	base_mana_regen = float(block.get("manaRegenPerSecond", base_mana_regen))
	base_max_stamina = float(block.get("maxStamina", base_max_stamina))
	base_move_speed = float(block.get("moveSpeed", base_move_speed))
	base_attack_interval = maxf(0.05, float(block.get("attackIntervalSeconds", base_attack_interval)))
	base_defense = float(block.get("defense", base_defense))
	base_crit_chance = float(block.get("critChance", base_crit_chance))
	if rules != null:
		max_defense_reduction = rules.max_defense_reduction
		max_damage_reduction = rules.max_damage_reduction
		move_speed_min_factor = rules.move_speed_min_factor
		move_speed_max_factor = rules.move_speed_max_factor
		min_attack_interval = rules.min_attack_interval


# --- Derived statistics ---

func max_hp() -> float:
	return maxf(1.0, base_max_hp * (1.0 + bonus_max_hp_percent / 100.0))


func bonus_hp() -> float:
	return maxf(0.0, max_hp() - base_max_hp)


## Effective outgoing damage after damagePercent modifiers (display value).
func damage() -> float:
	return maxf(0.0, base_damage) * (1.0 + damage_percent / 100.0)


func total_damage_percent() -> float:
	return damage_percent


func max_mana() -> float:
	return maxf(0.0, base_max_mana)


func mana_regen() -> float:
	return maxf(0.0, base_mana_regen * (1.0 + mana_regen_percent / 100.0))


func max_stamina() -> float:
	return maxf(0.0, base_max_stamina)


func move_speed() -> float:
	if base_move_speed <= 0.0:
		return 0.0
	var factor := clampf(1.0 + move_speed_percent / 100.0, move_speed_min_factor, move_speed_max_factor)
	return base_move_speed * factor


func attack_speed_multiplier() -> float:
	return maxf(0.1, 1.0 + attack_speed_percent / 100.0)


func attack_interval() -> float:
	return maxf(min_attack_interval, base_attack_interval / attack_speed_multiplier())


func defense() -> float:
	return clampf(base_defense, 0.0, max_defense_reduction)


func crit_chance() -> float:
	return clampf(base_crit_chance, 0.0, 1.0)


func damage_reduction() -> float:
	return clampf(damage_reduction_percent / 100.0, 0.0, max_damage_reduction)


func clamp_pools() -> void:
	hp = clampf(hp, 0.0, max_hp())
	mana = clampf(mana, 0.0, max_mana())
	stamina = clampf(stamina, 0.0, max_stamina())


## Copies the current configuration and derived values (used for damage over
## time snapshots and projectile owners so later buffs do not rewrite the hit).
func snapshot() -> CombatStats:
	var copy := CombatStats.new()
	copy.base_max_hp = base_max_hp
	copy.base_damage = base_damage
	copy.base_max_mana = base_max_mana
	copy.base_mana_regen = base_mana_regen
	copy.base_max_stamina = base_max_stamina
	copy.base_move_speed = base_move_speed
	copy.base_attack_interval = base_attack_interval
	copy.base_defense = base_defense
	copy.base_crit_chance = base_crit_chance
	copy.flinch_resistance = flinch_resistance
	copy.hp = hp
	copy.mana = mana
	copy.stamina = stamina
	copy.damage_percent = damage_percent
	copy.attack_speed_percent = attack_speed_percent
	copy.move_speed_percent = move_speed_percent
	copy.damage_reduction_percent = damage_reduction_percent
	copy.bonus_max_hp_percent = bonus_max_hp_percent
	copy.mana_regen_percent = mana_regen_percent
	copy.max_defense_reduction = max_defense_reduction
	copy.max_damage_reduction = max_damage_reduction
	copy.move_speed_min_factor = move_speed_min_factor
	copy.move_speed_max_factor = move_speed_max_factor
	copy.min_attack_interval = min_attack_interval
	return copy


func to_debug() -> Dictionary:
	return {
		"maxHp": snappedf(max_hp(), 0.01),
		"hp": snappedf(hp, 0.01),
		"bonusHp": snappedf(bonus_hp(), 0.01),
		"damage": snappedf(damage(), 0.01),
		"baseDamage": snappedf(base_damage, 0.01),
		"damagePercent": snappedf(damage_percent, 0.01),
		"maxMana": snappedf(max_mana(), 0.01),
		"mana": snappedf(mana, 0.01),
		"manaRegen": snappedf(mana_regen(), 0.01),
		"maxStamina": snappedf(max_stamina(), 0.01),
		"stamina": snappedf(stamina, 0.01),
		"moveSpeed": snappedf(move_speed(), 0.01),
		"attackInterval": snappedf(attack_interval(), 0.0001),
		"attackSpeedPercent": snappedf(attack_speed_percent, 0.01),
		"defense": snappedf(defense(), 0.0001),
		"critChance": snappedf(crit_chance(), 0.0001),
		"damageReduction": snappedf(damage_reduction(), 0.0001),
		"flinchResistance": snappedf(flinch_resistance, 0.0001),
	}
