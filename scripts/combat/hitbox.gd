class_name Hitbox
extends Area3D
## An attack volume owned by an actor. Inactive (and not even processing) until activated.
## While active it hits each Hurtbox at most once per activation.

signal activated
signal deactivated
signal hit_landed(hurtbox: Hurtbox, info: DamageInfo)

var attack: AttackDefinition
var attacker: Node
var _already_hit: Array[Hurtbox] = []


func _ready() -> void:
	monitoring = false
	monitorable = false
	set_physics_process(false)


func is_active() -> bool:
	return monitoring


func activate(attack_definition: AttackDefinition, owner_actor: Node) -> void:
	attack = attack_definition
	attacker = owner_actor
	_already_hit.clear()
	scale = Vector3.ONE * attack_definition.hitbox_scale
	monitoring = true
	set_physics_process(true)
	activated.emit()


func deactivate() -> void:
	if not monitoring:
		return
	monitoring = false
	set_physics_process(false)
	deactivated.emit()


func _physics_process(_delta: float) -> void:
	for area in get_overlapping_areas():
		var hurtbox := area as Hurtbox
		if hurtbox == null or _already_hit.has(hurtbox) or hurtbox.actor == attacker:
			continue
		_already_hit.append(hurtbox)
		var victim_position := (hurtbox.actor as Node3D).global_position
		var direction := victim_position - (attacker as Node3D).global_position
		direction.y = 0.0
		direction = direction.normalized() if direction.length_squared() > 0.0001 \
				else -(attacker as Node3D).global_transform.basis.z
		var info := hurtbox.receive_hit(attack, attacker, direction)
		if info != null:
			hit_landed.emit(hurtbox, info)
