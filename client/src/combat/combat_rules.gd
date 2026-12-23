class_name CombatRules
extends RefCounted

## Global combat rules read from shared/data/balance.json (generated copy in
## res://data/balance.json). No hero or enemy numbers live here: this class only
## holds the shared caps and multipliers from the Game Design damage model.

var crit_multiplier := 1.5
var min_damage := 1
var max_defense_reduction := 0.75
var max_damage_reduction := 0.80
var freeze_immunity_seconds := 6.0
var boss_freeze_slow_percent := 30.0
var boss_freeze_slow_seconds := 1.5
var potion_heal_percent := 40.0
var revive_hp_percent := 35.0
var max_potions := 3

## Civilian rescue rules (Game Design 9.1): interaction reach from
## balance.rules.interactRange, and the short rope-hit immunity window that
## balance.rules.ropeHitInvulnerability switches on.
var interact_range := 80.0
var rope_hit_invulnerability_enabled := true
var rope_hit_invulnerability := 0.12

## Hero stamina, block and dash rules (balance.rules). A block drains stamina
## while it is held and stops when the pool is empty; a dash spends stamina.
var stamina_regen_per_second := 20.0
var stamina_regen_delay_seconds := 0.6
var block_stamina_per_second := 15.0
var block_min_stamina := 10.0
var block_damage_reduction := 1.0
var dash_stamina_cost := 20.0
var dash_distance := 110.0
var dash_duration_seconds := 0.14
var dash_cooldown_seconds := 0.5

## Movement limits from the Game Design: never below 25% or above 250% of base.
var move_speed_min_factor := 0.25
var move_speed_max_factor := 2.50
var min_attack_interval := 0.05


static func from_balance(balance: Dictionary) -> CombatRules:
	var rules_out := CombatRules.new()
	var rules: Dictionary = balance.get("rules", {})
	rules_out.crit_multiplier = float(rules.get("critMultiplier", rules_out.crit_multiplier))
	rules_out.min_damage = int(rules.get("minDamage", rules_out.min_damage))
	rules_out.max_defense_reduction = float(rules.get("maxDefenseReduction", rules_out.max_defense_reduction))
	rules_out.max_damage_reduction = float(rules.get("maxDamageReduction", rules_out.max_damage_reduction))
	rules_out.freeze_immunity_seconds = float(rules.get("freezeImmunitySeconds", rules_out.freeze_immunity_seconds))
	rules_out.boss_freeze_slow_percent = float(rules.get("bossFreezeSlowPercent", 0.3)) * 100.0
	rules_out.boss_freeze_slow_seconds = float(rules.get("bossFreezeSlowSeconds", rules_out.boss_freeze_slow_seconds))
	rules_out.potion_heal_percent = float(rules.get("potionHealPercent", 0.4)) * 100.0
	rules_out.revive_hp_percent = float(rules.get("reviveHpPercent", 0.35)) * 100.0
	rules_out.max_potions = int(rules.get("maxPotions", rules_out.max_potions))
	rules_out.interact_range = float(rules.get("interactRange", rules_out.interact_range))
	rules_out.rope_hit_invulnerability_enabled = bool(rules.get("ropeHitInvulnerability", true))
	rules_out.stamina_regen_per_second = float(rules.get("staminaRegenPerSecond", rules_out.stamina_regen_per_second))
	rules_out.stamina_regen_delay_seconds = float(rules.get("staminaRegenDelaySeconds", rules_out.stamina_regen_delay_seconds))
	rules_out.block_stamina_per_second = float(rules.get("blockStaminaPerSecond", rules_out.block_stamina_per_second))
	rules_out.block_min_stamina = float(rules.get("blockMinStamina", rules_out.block_min_stamina))
	rules_out.block_damage_reduction = float(rules.get("blockDamageReduction", rules_out.block_damage_reduction))
	rules_out.dash_stamina_cost = float(rules.get("dashStaminaCost", rules_out.dash_stamina_cost))
	rules_out.dash_distance = float(rules.get("dashDistance", rules_out.dash_distance))
	rules_out.dash_duration_seconds = maxf(0.01, float(rules.get("dashDurationSeconds", rules_out.dash_duration_seconds)))
	rules_out.dash_cooldown_seconds = float(rules.get("dashCooldownSeconds", rules_out.dash_cooldown_seconds))
	return rules_out
