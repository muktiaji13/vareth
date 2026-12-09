extends EnemyState
## Defeated: no collision, no attacks; sinks away and is removed after `corpse_time`.

var _time := 0.0


func enter(_previous: StringName, _payload: Dictionary) -> void:
	_time = 0.0
	enemy.set_telegraph(0.0)
	enemy.collision_layer = 0
	enemy.collision_mask = PhysicsLayers.WORLD
	enemy.hurtbox.set_deferred(&"monitorable", false)
	enemy.velocity.x = 0.0
	enemy.velocity.z = 0.0


func exit() -> void:
	enemy.collision_layer = PhysicsLayers.ENEMY
	enemy.collision_mask = PhysicsLayers.WORLD | PhysicsLayers.PLAYER | PhysicsLayers.ENEMY
	enemy.hurtbox.set_deferred(&"monitorable", true)
	enemy.model.scale = Vector3.ONE


func physics_update(delta: float) -> void:
	_time += delta
	enemy.apply_gravity(delta)
	enemy.decelerate(delta)
	var shrink := clampf(1.0 - (_time - 0.4) / 0.8, 0.0, 1.0) # hold, then shrink away
	enemy.model.scale = Vector3.ONE * maxf(shrink, 0.001)
	if _time >= enemy.definition.corpse_time:
		enemy.queue_free()
