extends PlayerState
## Ascending after a jump. Releasing the jump button early cuts the rise (variable height).

var _cut_applied := false


func enter(_previous: StringName, _payload: Dictionary) -> void:
	_cut_applied = false
	player.velocity.y = player.movement.get_jump_velocity()
	player.coyote_available = false
	player.jumped.emit()


func physics_update(delta: float) -> void:
	if not _cut_applied and not player.input.jump_held and player.velocity.y > 0.0:
		player.velocity.y *= player.movement.jump_cut_multiplier
		_cut_applied = true
	if player.velocity.y <= 0.0:
		machine.transition_to(&"Fall")
		return
	player.accelerate_air(player.wish_direction, player.get_gait_speed(), delta)
	player.apply_gravity(delta)
