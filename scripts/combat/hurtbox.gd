class_name Hurtbox
extends Area3D
## Where an actor can be hurt. Child of the actor, which must have a sibling Health node.
## Resolves incoming attacks through DamageSystem using this actor's resistances and armor.

signal hit_received(info: DamageInfo)

## Damage-type -> resistance fraction, e.g. {&"fire": 0.5}. Set by the owning actor.
var resistances: Dictionary = {}
var armor := 0.0
var actor: Node
var target_health: Health


func _ready() -> void:
	monitoring = false
	monitorable = true
	actor = get_parent()
	target_health = actor.get_node_or_null(^"Health") as Health
	if target_health == null:
		push_error("Hurtbox on '%s' needs a sibling Health node" % actor.name)


## Returns the resolved DamageInfo if the hit landed, otherwise null (invulnerable or dead).
func receive_hit(attack: AttackDefinition, attacker: Node, direction: Vector3) -> DamageInfo:
	if target_health == null or target_health.is_dead() or target_health.is_invulnerable():
		return null
	var resistance: float = resistances.get(attack.damage_type, 0.0)
	var bonus := 0.0
	var dmg_mult := 1.0
	if attacker != null:
		if attack.damage_type == &"physical":
			if attacker.has_method(&"get_melee_bonus_damage"):
				bonus = float(attacker.call(&"get_melee_bonus_damage"))
			if attacker.has_method(&"get_melee_damage_multiplier"):
				dmg_mult = float(attacker.call(&"get_melee_damage_multiplier"))
		else:
			if attacker.has_method(&"get_spell_bonus_damage"):
				bonus = float(attacker.call(&"get_spell_bonus_damage"))
			if attacker.has_method(&"get_spell_damage_multiplier"):
				dmg_mult = float(attacker.call(&"get_spell_damage_multiplier"))
	var info := DamageSystem.create_info(attack, attacker, direction, resistance, armor, bonus, dmg_mult)
	var dealt := target_health.apply_damage(info.amount)
	var absorbed := target_health.last_absorbed
	if dealt <= 0.0 and absorbed <= 0.0:
		return null
	info.amount = dealt
	if dealt <= 0.0:
		# Hit fully absorbed by shield: still emits hit_received for grace frames & VFX, no stagger.
		info.stagger_time = 0.0
		info.knockback *= 0.25
	hit_received.emit(info)
	return info


## World position of the middle of the hurt volume (its first collision shape), for aiming.
func get_center() -> Vector3:
	for child in get_children():
		if child is CollisionShape3D:
			return (child as CollisionShape3D).global_position
	return global_position


func get_actor_name() -> String:
	var display = actor.get(&"display_name")
	return str(display) if display != null else String(actor.name)
