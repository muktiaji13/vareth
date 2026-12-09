extends PlayerState
## Grounded locomotion. Walk, run and sprint are gaits of this state, picked by
## PlayerInput.get_gait(); speeds come from PlayerMovementConfig.


func physics_update(delta: float) -> void:
	if not player.is_grounded():
		machine.transition_to(&"Fall")
		return
	if player.try_combat_action():
		return
	if player.try_consume_jump():
		machine.transition_to(&"Jump")
		return
	if not player.has_move_input():
		machine.transition_to(&"Idle")
		return
	player.accelerate_ground(player.wish_direction, player.get_gait_speed(), delta)
	player.apply_gravity(delta)
