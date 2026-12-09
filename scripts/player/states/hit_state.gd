extends PlayerState
## Flinch after taking damage: knocked back, no control until the stun ends.
## Payload: {"knockback": Vector3, "time": float}.

var _remaining := 0.0


func enter(_previous: StringName, payload: Dictionary) -> void:
	var knockback: Vector3 = payload.get("knockback", Vector3.ZERO)
	_remaining = payload.get("time", player.combat.min_hit_stun)
	player.velocity.x = knockback.x
	player.velocity.z = knockback.z


func physics_update(delta: float) -> void:
	_remaining -= delta
	var horizontal := Vector3(player.velocity.x, 0.0, player.velocity.z)
	horizontal = horizontal.move_toward(Vector3.ZERO, player.combat.knockback_friction * delta)
	player.velocity.x = horizontal.x
	player.velocity.z = horizontal.z
	player.apply_gravity(delta)
	if _remaining <= 0.0 and player.is_grounded():
		machine.transition_to(&"Move" if player.has_move_input() else &"Idle")
