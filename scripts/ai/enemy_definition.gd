class_name EnemyDefinition
extends Resource
## Everything that distinguishes one enemy type from another (data/enemies/*.tres).
## The EnemyController and its states contain no per-enemy numbers.

@export var id: StringName = &"enemy"
@export var display_name := "Enemy"

@export_group("Durability")
@export_range(1.0, 5000.0, 1.0) var max_health := 60.0
@export_range(0.0, 100.0, 0.5) var armor := 0.0
## Damage-type -> resistance fraction (0.5 = takes half). Negative = vulnerable.
@export var resistances: Dictionary = {}
## After a stagger ends the enemy cannot be staggered again for this long (no stun-lock).
@export_range(0.0, 5.0, 0.05) var stagger_immunity := 0.8

@export_group("Movement")
@export_range(0.5, 15.0, 0.1) var move_speed := 3.6
@export_range(1.0, 60.0, 0.5) var acceleration := 25.0
## Exponential turn rate toward the desired facing.
@export_range(1.0, 30.0, 0.5) var turn_rate := 8.0
@export_range(1.0, 100.0, 0.5) var gravity := 24.0
@export_range(1.0, 100.0, 0.5) var knockback_friction := 20.0

@export_group("Perception")
@export_range(1.0, 100.0, 0.5) var sight_range := 14.0
@export_range(10.0, 360.0, 1.0) var sight_fov_degrees := 110.0
## Anything this close is noticed even from behind.
@export_range(0.0, 20.0, 0.5) var close_awareness_range := 3.0
@export_range(0.2, 3.0, 0.05) var eye_height := 1.5
## How often sight is evaluated (cheap checks first, then up to two rays).
@export_range(0.05, 1.0, 0.01) var perception_interval := 0.2
## The target must stay visible this long before the enemy reacts (fair warning).
@export_range(0.0, 2.0, 0.05) var reaction_time := 0.35
## Chase continues to the last known position this long after losing sight.
@export_range(0.5, 20.0, 0.1) var lose_target_time := 4.0
## Gives up and returns home when farther than this from home.
@export_range(5.0, 200.0, 1.0) var leash_range := 30.0
## A returning enemy only re-engages while within this fraction of the leash from home,
## so it cannot flip between Chase and Return at the leash boundary.
@export_range(0.1, 1.0, 0.05) var rechase_leash_fraction := 0.8
## Beyond this distance from the player the enemy only wakes once per second.
@export_range(10.0, 300.0, 1.0) var active_range := 45.0

@export_group("Attack")
@export var attack: AttackDefinition
@export_range(0.5, 6.0, 0.1) var attack_range := 1.9
@export_range(0.0, 10.0, 0.05) var attack_cooldown := 1.2
## Fraction of the windup during which the enemy still turns toward the player.
@export_range(0.0, 1.0, 0.05) var windup_tracking_fraction := 0.6

@export_group("Navigation")
@export_range(0.1, 2.0, 0.05) var repath_interval := 0.35

@export_group("Death")
@export_range(0.0, 30.0, 0.5) var corpse_time := 3.0
@export_range(0, 2000, 5) var xp_reward := 35


func validate() -> PackedStringArray:
	var problems := PackedStringArray()
	if attack == null:
		problems.append("%s: attack is not set" % id)
	else:
		problems.append_array(attack.validate())
	if max_health <= 0.0:
		problems.append("%s: max_health must be positive" % id)
	if close_awareness_range > sight_range:
		problems.append("%s: close_awareness_range exceeds sight_range" % id)
	if leash_range < sight_range:
		problems.append("%s: leash_range should not be smaller than sight_range" % id)
	if active_range < sight_range:
		problems.append("%s: active_range must be at least sight_range" % id)
	if attack_range <= 0.0:
		problems.append("%s: attack_range must be positive" % id)
	return problems
