extends PlayerState
## Short recovery after a real fall. Soft landings barely interrupt movement;
## hard landings slow the player and block jumping until recovery ends.

var _remaining := 0.0
var _hard := false


func enter(_previous: StringName, payload: Dictionary) -> void:
	var impact: float = payload.get("impact_speed", 0.0)
	var cfg := player.movement
	_hard = impact >= cfg.hard_land_speed
	_remaining = cfg.hard_land_time if _hard else cfg.soft_land_time
	player.movement_multiplier = cfg.hard_land_speed_multiplier if _hard else 1.0
	player.landed.emit(impact, _hard)


func exit() -> void:
	player.movement_multiplier = 1.0


func physics_update(delta: float) -> void:
	if not player.is_grounded():
		machine.transition_to(&"Fall")
		return
	_remaining -= delta
	# Soft landings stay responsive: a buffered jump fires immediately. Hard landings commit.
	if not _hard:
		if player.try_combat_action():
			return
		if player.try_consume_jump():
			machine.transition_to(&"Jump")
			return
	if _remaining <= 0.0:
		if player.has_move_input():
			machine.transition_to(&"Move")
		else:
			machine.transition_to(&"Idle")
		return
	var speed := player.get_gait_speed() if player.has_move_input() else 0.0
	player.accelerate_ground(player.wish_direction, speed, delta)
	player.apply_gravity(delta)
