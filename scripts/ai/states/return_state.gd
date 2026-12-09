extends EnemyState
## Lost the target or strayed too far: walk home, notice the player again if they show up,
## and recover health on arrival.


func physics_update(delta: float) -> void:
	enemy.apply_gravity(delta)
	if enemy.can_see_target and enemy.seen_duration >= enemy.definition.reaction_time \
			and enemy.distance_to_flat(enemy.home_position) \
			<= enemy.definition.leash_range * enemy.definition.rechase_leash_fraction:
		machine.transition_to(&"Chase")
		return
	if enemy.move_toward_point(enemy.home_position, enemy.get_move_speed(), delta, 0.6):
		enemy.health.heal(enemy.health.max_health)
		enemy.status.clear()
		machine.transition_to(&"Idle")
