extends EnemyState
## Standing at home, watching. Reacts only after the player has been visible for a short,
## fair reaction time.


func physics_update(delta: float) -> void:
	enemy.apply_gravity(delta)
	enemy.decelerate(delta)
	if enemy.can_see_target and enemy.seen_duration >= enemy.definition.reaction_time:
		machine.transition_to(&"Chase")
