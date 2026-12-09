extends PlayerState
## Airborne and descending (or walked off a ledge). Handles coyote jumps and landing.

var _air_time := 0.0


func enter(_previous: StringName, _payload: Dictionary) -> void:
	_air_time = 0.0


func physics_update(delta: float) -> void:
	_air_time += delta
	if player.is_on_floor():
		_land()
		return
	if player.can_coyote_jump() and player.try_consume_jump():
		machine.transition_to(&"Jump")
		return
	player.accelerate_air(player.wish_direction, player.get_gait_speed(), delta)
	player.apply_gravity(delta)


func _land() -> void:
	# velocity.y was zeroed by move_and_slide; use the speed recorded before that move.
	var impact := maxf(0.0, -player.last_vertical_speed)
	if _air_time >= player.movement.min_fall_time_for_land:
		machine.transition_to(&"Land", {"impact_speed": impact})
	elif player.has_move_input():
		machine.transition_to(&"Move")
	else:
		machine.transition_to(&"Idle")
