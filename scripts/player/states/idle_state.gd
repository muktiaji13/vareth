extends PlayerState
## Standing on the ground with no movement input.


func physics_update(delta: float) -> void:
	if not player.is_grounded():
		machine.transition_to(&"Fall")
		return
	if player.try_combat_action():
		return
	if player.try_consume_jump():
		machine.transition_to(&"Jump")
		return
	if player.has_move_input():
		machine.transition_to(&"Move")
		return
	player.accelerate_ground(Vector3.ZERO, 0.0, delta)
	player.apply_gravity(delta)
