extends PlayerState
## Down. No control until PlayerController.revive() teleports the player out of this state.


func enter(_previous: StringName, _payload: Dictionary) -> void:
	player.facing_locked = true
	player.model.rotation_degrees.x = -80.0 # placeholder "lying down" until real animation exists


func exit() -> void:
	player.model.rotation_degrees.x = 0.0
	player.facing_locked = false


func physics_update(delta: float) -> void:
	var horizontal := Vector3(player.velocity.x, 0.0, player.velocity.z)
	horizontal = horizontal.move_toward(Vector3.ZERO, player.combat.knockback_friction * delta)
	player.velocity.x = horizontal.x
	player.velocity.z = horizontal.z
	player.apply_gravity(delta)
