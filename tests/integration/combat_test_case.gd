class_name CombatTestCase
extends PlayerTestCase
## Adds combat helpers: training dummies (Health + Hurtbox, no AI) and attack factories.


## A stationary target: a Node3D with Health and an enemy Hurtbox. Not an enemy AI.
func spawn_dummy(position: Vector3, hit_points: float = 100.0) -> Node3D:
	var dummy := Node3D.new()
	dummy.name = "Dummy"
	dummy.position = position
	var health := Health.new()
	health.name = "Health"
	health.max_health = hit_points
	dummy.add_child(health)
	var hurtbox := Hurtbox.new()
	hurtbox.name = "Hurtbox"
	hurtbox.collision_layer = PhysicsLayers.ENEMY_HURTBOX
	hurtbox.collision_mask = 0
	var shape := CollisionShape3D.new()
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.45
	capsule.height = 1.9
	shape.shape = capsule
	shape.position = Vector3(0, 0.95, 0)
	hurtbox.add_child(shape)
	dummy.add_child(hurtbox)
	world.add_child(dummy)
	return dummy


func dummy_health(dummy: Node3D) -> Health:
	return dummy.get_node("Health") as Health


func dummy_hurtbox(dummy: Node3D) -> Hurtbox:
	return dummy.get_node("Hurtbox") as Hurtbox


func make_attack(damage: float, knockback: float = 0.0, stagger: float = 0.0) -> AttackDefinition:
	var attack := AttackDefinition.new()
	attack.id = &"test_attack"
	attack.base_damage = damage
	attack.knockback_force = knockback
	attack.stagger_time = stagger
	return attack


## `actor` is a PlayerController or EnemyController (anything with a `state_machine`).
func count_state_entries(actor: Node, state_name: StringName) -> Array:
	var count := [0]
	(actor.get(&"state_machine") as StateMachine).state_changed.connect(func(_previous: StringName, current: StringName) -> void:
		if current == state_name:
			count[0] += 1)
	return count


## Counts emissions of a signal; the returned one-element array is updated in place.
func count_signal(emitted: Signal) -> Array:
	var count := [0]
	emitted.connect(func(_a = null, _b = null) -> void: count[0] += 1)
	return count
