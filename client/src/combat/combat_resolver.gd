class_name CombatResolver
extends RefCounted

## Pure damage math shared by every ability, projectile, area effect and damage
## over time. Formula (Game Design §5.1):
##   raw       = ability.baseDamage + attacker.damage x ability.damageScale
##   outgoing  = raw x (1 + attacker damagePercent / 100)
##   crit      = outgoing x critMultiplier  (chance = attacker critChance)
##   afterDef  = outgoing x (1 - min(defense, maxDefenseReduction))
##   afterDR   = afterDef x (1 - min(damageReduction, maxDamageReduction))
##   final     = max(minDamage, round(afterDR))


static func compute_damage(
		attacker: CombatStats,
		defender: CombatStats,
		ability: Dictionary,
		rules: CombatRules,
		rng: RandomNumberGenerator,
		allow_crit: bool = true) -> Dictionary:
	var base_damage := float(ability.get("baseDamage", 0.0))
	var scale := float(ability.get("damageScale", 0.0))
	var attacker_damage := 0.0
	var attacker_percent := 0.0
	var crit_chance := 0.0
	if attacker != null:
		# Raw base damage here: damagePercent is applied once below.
		attacker_damage = attacker.base_damage
		attacker_percent = attacker.total_damage_percent()
		crit_chance = attacker.crit_chance()
	var raw := base_damage + attacker_damage * scale
	var outgoing := raw * (1.0 + attacker_percent / 100.0)
	var crit := false
	if allow_crit and scale > 0.0 and attacker != null and crit_chance > 0.0 and rng != null:
		if rng.randf() < crit_chance:
			crit = true
			outgoing *= rules.crit_multiplier
	var used_defense := 0.0
	var used_dr := 0.0
	var after_def := outgoing
	var after_dr := outgoing
	if defender != null:
		used_defense = minf(defender.defense(), rules.max_defense_reduction)
		used_dr = minf(defender.damage_reduction(), rules.max_damage_reduction)
		after_def = outgoing * (1.0 - used_defense)
		after_dr = after_def * (1.0 - used_dr)
	var final_amount := maxi(rules.min_damage, int(round(after_dr)))
	return {
		"final": final_amount,
		"raw": raw,
		"outgoing": outgoing,
		"crit": crit,
		"afterDefense": after_def,
		"afterReduction": after_dr,
		"defenseReduction": used_defense,
		"damageReduction": used_dr,
	}
