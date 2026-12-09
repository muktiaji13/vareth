class_name AttackDefinition
extends Resource
## One attack's data: damage, timing, movement and impact feedback. Used by the player's
## combo and by enemies. Tunables live in .tres files, not in state scripts.

## Shortest reliable active window: the hitbox reads overlaps once per physics tick and sees
## them one tick late, so anything under ~3 ticks at 60 Hz can miss entirely.
const MIN_ACTIVE := 0.05

@export var id: StringName = &"attack"
@export var damage_type: StringName = &"physical"

@export_group("Damage")
@export_range(0.0, 500.0, 0.5) var base_damage := 10.0
## Attack-specific multiplier (heavy hits, spell multipliers later).
@export_range(0.0, 10.0, 0.05) var multiplier := 1.0

@export_group("Timing (seconds)")
## Telegraph / anticipation: no damage yet. Enemies show their warning here.
@export_range(0.0, 3.0, 0.01) var windup := 0.12
## Hitbox is live for this long.
@export_range(0.05, 2.0, 0.01) var active := 0.12
## Cannot act (except combo/dodge cancel for the player) for this long afterwards.
@export_range(0.0, 3.0, 0.01) var recovery := 0.25

@export_group("Movement")
## Fraction of normal move speed while this attack plays (0 = rooted).
@export_range(0.0, 1.0, 0.05) var move_multiplier := 0.35
## Forward speed (m/s) applied during the active window.
@export_range(0.0, 30.0, 0.5) var lunge_speed := 3.0

@export_group("Impact")
@export_range(0.0, 30.0, 0.5) var knockback_force := 4.0
## Stagger applied to the victim (seconds). 0 = no flinch.
@export_range(0.0, 3.0, 0.05) var stagger_time := 0.25
## Real-time freeze on hit (seconds), felt by both sides.
@export_range(0.0, 0.3, 0.01) var hit_stop := 0.05
## Camera trauma added on hit (0..1).
@export_range(0.0, 1.0, 0.05) var shake := 0.25
## Uniform scale of the owner's hitbox for this attack.
@export_range(0.5, 3.0, 0.05) var hitbox_scale := 1.0


func get_total_time() -> float:
	return windup + active + recovery


func validate() -> PackedStringArray:
	var problems := PackedStringArray()
	if base_damage < 0.0 or multiplier < 0.0:
		problems.append("%s: damage values must be >= 0" % id)
	if active < MIN_ACTIVE:
		problems.append("%s: active window must be at least %.2f s (3 physics ticks)" % [id, MIN_ACTIVE])
	if windup < 0.0 or recovery < 0.0:
		problems.append("%s: windup and recovery must be >= 0" % id)
	if hitbox_scale <= 0.0:
		problems.append("%s: hitbox_scale must be > 0" % id)
	return problems
