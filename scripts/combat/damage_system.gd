class_name DamageSystem
extends RefCounted
## Central damage formula. Every hit in the game resolves through here.
##
##   raw   = base_damage * attack_multiplier * (1 - resistance)
##   final = max(raw - armor, MIN_DAMAGE)       rounded to a whole number
##
## Attribute scaling, weapon multipliers, criticals and status modifiers (GDD section 9)
## slot into `compute()` when those systems exist.

const MIN_DAMAGE := 1.0
const MAX_RESISTANCE := 0.95


## `resistance`: fraction removed (0.25 = 25 % less, negative = vulnerable). `armor`: flat.
static func compute(base_damage: float, multiplier: float, resistance: float, armor: float) -> float:
	var raw := base_damage * multiplier * (1.0 - minf(resistance, MAX_RESISTANCE))
	return roundf(maxf(raw - armor, MIN_DAMAGE))


static func create_info(attack: AttackDefinition, attacker: Node, direction: Vector3,
		resistance: float, armor: float, bonus_damage: float = 0.0,
		damage_multiplier: float = 1.0) -> DamageInfo:
	var info := DamageInfo.new()
	info.attack = attack
	info.attacker = attacker
	info.direction = direction
	info.amount = compute(attack.base_damage + bonus_damage,
			attack.multiplier * damage_multiplier, resistance, armor)
	info.knockback = direction * attack.knockback_force
	info.stagger_time = attack.stagger_time
	return info
