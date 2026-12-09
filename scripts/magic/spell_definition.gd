class_name SpellDefinition
extends Resource
## One spell's data (data/spells/*.tres): cost, timing, delivery, damage, utility and status.
## Spells deal damage through the same DamageSystem/Hurtbox path as weapon attacks:
## `get_attack()` builds the AttackDefinition for it, with the element as the damage type.

enum Kind { PROJECTILE, BURST, CHAIN, BLINK, SELF_BUFF }

@export var id: StringName = &"spell"
@export var display_name := "Spell"
@export_multiline var description := ""
## Element = damage type: &"frost", &"flame", &"nature", &"storm", &"void", &"aether".
@export var element: StringName = &"frost"
## &"combat" or &"utility" (HUD hint; both kinds can also react with the world).
@export var category: StringName = &"combat"
@export var kind: Kind = Kind.PROJECTILE

@export_group("Cost and timing")
@export_range(0.0, 500.0, 0.5) var mana_cost := 10.0
@export_range(0.0, 60.0, 0.05) var cooldown := 1.0
## Time from pressing the key to the spell leaving the caster.
@export_range(0.0, 3.0, 0.01) var cast_time := 0.2
## Time after release before the caster can act again (dodge can cancel it).
@export_range(0.0, 3.0, 0.01) var recovery := 0.2
## Fraction of normal move speed while casting.
@export_range(0.0, 1.0, 0.05) var move_multiplier := 0.4

@export_group("Projectile")
@export_range(1.0, 80.0, 0.5) var projectile_speed := 20.0
## Distance after which the projectile fizzles out.
@export_range(1.0, 100.0, 0.5) var projectile_range := 25.0
@export_range(0.05, 2.0, 0.05) var projectile_radius := 0.3

@export_group("Burst / Resonance")
@export_range(0.5, 15.0, 0.1) var burst_radius := 3.0
## Burst centre, metres in front of the caster (0 = centered on caster).
@export_range(0.0, 10.0, 0.1) var burst_forward_offset := 2.0

@export_group("Chain Lightning")
@export_range(2.0, 40.0, 0.5) var chain_range := 18.0
@export_range(1.0, 20.0, 0.5) var chain_jump_radius := 8.5
@export_range(1, 8, 1) var chain_max_targets := 3

@export_group("Void Blink")
@export_range(1.0, 20.0, 0.5) var blink_distance := 7.5
@export_range(0.0, 1.5, 0.05) var blink_invuln_time := 0.25

@export_group("Damage")
@export_range(0.0, 500.0, 0.5) var base_damage := 10.0
@export_range(0.0, 10.0, 0.05) var multiplier := 1.0
@export_range(0.0, 30.0, 0.5) var knockback_force := 2.0
@export_range(0.0, 3.0, 0.05) var stagger_time := 0.2
@export_range(0.0, 0.3, 0.01) var hit_stop := 0.0
@export_range(0.0, 1.0, 0.05) var shake := 0.15

@export_group("Support & Buffs")
@export_range(0.0, 300.0, 1.0) var self_heal := 0.0
@export_range(0.0, 300.0, 1.0) var self_shield := 0.0
@export_range(0.0, 30.0, 0.5) var self_shield_duration := 0.0
@export var purifies_debuffs := false
## Status applied to the caster upon releasing the spell (e.g. &"void_blinked", &"aether_surge").
@export var caster_status: StringName = &""
@export_range(0.0, 30.0, 0.1) var caster_status_duration := 0.0
@export_range(0.0, 1.0, 0.05) var caster_status_magnitude := 0.0

@export_group("Status effect")
## Applied to enemies hit (&"" for none). e.g. &"chill", &"rooted", &"shocked", &"void_marked".
@export var status_effect: StringName = &""
@export_range(0.0, 30.0, 0.1) var status_duration := 0.0
## For chill/rooted: fraction of speed removed (0.4 = 40% slower, 1.0 = immobilized).
@export_range(0.0, 1.0, 0.05) var status_magnitude := 0.0

@export_group("Presentation")
@export var color := Color(0.5, 0.8, 1.0)
@export var cast_sound: AudioStream
@export var impact_sound: AudioStream

var _attack: AttackDefinition


## The attack used for Hurtbox.receive_hit (cached).
func get_attack() -> AttackDefinition:
	if _attack == null:
		_attack = AttackDefinition.new()
		_attack.id = id
		_attack.damage_type = element
		_attack.base_damage = base_damage
		_attack.multiplier = multiplier
		_attack.knockback_force = knockback_force
		_attack.stagger_time = stagger_time
		_attack.hit_stop = hit_stop
		_attack.shake = shake
	return _attack


func get_kind_label() -> String:
	match kind:
		Kind.PROJECTILE: return "Projectile"
		Kind.BURST: return "Area Burst"
		Kind.CHAIN: return "Chain Arc"
		Kind.BLINK: return "Teleport"
		Kind.SELF_BUFF: return "Shield / Resonance"
		_: return "Spell"


func validate() -> PackedStringArray:
	var problems := PackedStringArray()
	if mana_cost < 0.0 or cooldown < 0.0:
		problems.append("%s: mana_cost and cooldown must be >= 0" % id)
	if cast_time < 0.0 or recovery < 0.0:
		problems.append("%s: cast_time and recovery must be >= 0" % id)
	if kind == Kind.PROJECTILE and (projectile_speed <= 0.0 or projectile_range <= 0.0):
		problems.append("%s: projectile speed and range must be positive" % id)
	if kind == Kind.BURST and burst_radius <= 0.0:
		problems.append("%s: burst_radius must be positive" % id)
	if kind == Kind.CHAIN and (chain_range <= 0.0 or chain_max_targets < 1):
		problems.append("%s: chain_range and chain_max_targets must be positive" % id)
	if kind == Kind.BLINK and blink_distance <= 0.0:
		problems.append("%s: blink_distance must be positive" % id)
	if element == &"":
		problems.append("%s: element is not set" % id)
	if status_effect != &"" and (status_duration <= 0.0 or status_magnitude <= 0.0):
		problems.append("%s: a status effect needs a duration and magnitude" % id)
	if caster_status != &"" and caster_status_duration <= 0.0:
		problems.append("%s: caster_status needs a positive duration" % id)
	return problems
