class_name PlayerCombatConfig
extends Resource
## Player combat tuning (data/combat/player_combat.tres): health, combo, heavy attack,
## dodge and hit reaction. Attack numbers live in AttackDefinition sub-resources.

@export_range(1.0, 1000.0, 1.0) var max_health := 100.0

@export_group("Attacks")
@export var light_combo: Array[AttackDefinition] = []
@export var heavy_attack: AttackDefinition
## A press this early before an attack becomes legal still counts.
@export_range(0.0, 0.6, 0.01) var input_buffer_time := 0.2

@export_group("Dodge")
@export_range(0.1, 2.0, 0.01) var dodge_duration := 0.45
@export_range(1.0, 30.0, 0.5) var dodge_speed := 9.0
## Invulnerability window inside the dodge, seconds from its start.
@export_range(0.0, 2.0, 0.01) var dodge_iframe_start := 0.04
@export_range(0.0, 2.0, 0.01) var dodge_iframe_end := 0.30
@export_range(0.0, 3.0, 0.01) var dodge_cooldown := 0.35

@export_group("Taking hits")
## Grace period after being hit, so one swing cannot chain-hit the player.
@export_range(0.0, 3.0, 0.01) var hit_invulnerability := 0.5
@export_range(0.0, 2.0, 0.01) var min_hit_stun := 0.2
## Knockback speed decays at this rate (m/s^2).
@export_range(1.0, 100.0, 0.5) var knockback_friction := 22.0


func validate() -> PackedStringArray:
	var problems := PackedStringArray()
	if light_combo.is_empty():
		problems.append("light_combo needs at least one attack")
	for attack in light_combo:
		if attack == null:
			problems.append("light_combo contains an empty slot")
		else:
			problems.append_array(attack.validate())
	if heavy_attack == null:
		problems.append("heavy_attack is not set")
	else:
		problems.append_array(heavy_attack.validate())
	if dodge_iframe_start >= dodge_iframe_end:
		problems.append("dodge_iframe_start must be before dodge_iframe_end")
	if dodge_iframe_end > dodge_duration:
		problems.append("dodge i-frames must end within the dodge duration")
	if max_health <= 0.0:
		problems.append("max_health must be positive")
	return problems
