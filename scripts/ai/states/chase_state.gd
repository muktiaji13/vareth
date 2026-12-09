extends EnemyState
## Hunt the target: path to it while visible, to its last known position once lost, attack
## when in range and ready. Gives up after `lose_target_time` or past the leash range.

const FACING_TO_ATTACK := 0.85 # cos(~32 degrees)


func physics_update(delta: float) -> void:
	var def := enemy.definition
	enemy.apply_gravity(delta)
	if not is_instance_valid(enemy.target) or enemy.target.is_dead():
		machine.transition_to(&"Return")
		return
	if enemy.distance_to_flat(enemy.home_position) > def.leash_range \
			or (not enemy.can_see_target and enemy.time_since_seen > def.lose_target_time):
		machine.transition_to(&"Return")
		return

	var goal := enemy.target.global_position if enemy.can_see_target else enemy.last_known_position
	var in_range := enemy.can_see_target and enemy.distance_to_flat(goal) <= def.attack_range
	if in_range:
		enemy.decelerate(delta)
		enemy.face_toward(goal, delta)
		if enemy.attack_cooldown_left <= 0.0 and enemy.facing_alignment(goal) >= FACING_TO_ATTACK:
			machine.transition_to(&"Attack")
		return
	# Close to a stale last-known position: stand and look around until sight returns or time runs out.
	enemy.move_toward_point(goal, enemy.get_move_speed(), delta, def.attack_range * 0.8)
