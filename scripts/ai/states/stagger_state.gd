extends EnemyState
## Flinch after a hit: knocked back, no actions. Afterwards a short immunity prevents
## stun-locking. Payload: {"time": float, "knockback": Vector3}.

var _remaining := 0.0


func enter(_previous: StringName, payload: Dictionary) -> void:
	_remaining = payload.get("time", 0.3)
	var knockback: Vector3 = payload.get("knockback", Vector3.ZERO)
	enemy.velocity.x = knockback.x
	enemy.velocity.z = knockback.z
	enemy.set_telegraph(0.0)


func exit() -> void:
	enemy.stagger_immunity_left = enemy.definition.stagger_immunity


func physics_update(delta: float) -> void:
	_remaining -= delta
	enemy.apply_gravity(delta)
	enemy.decelerate(delta, enemy.definition.knockback_friction)
	if _remaining <= 0.0:
		machine.transition_to(&"Chase")
