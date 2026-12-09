extends EnemyState
## Telegraphed attack: windup (visible warning, still tracking early on) -> active (hitbox)
## -> recovery (vulnerable). All timings come from the enemy's AttackDefinition.

var _attack: AttackDefinition
var _time := 0.0
var _hit_live := false


func enter(_previous: StringName, _payload: Dictionary) -> void:
	_attack = enemy.definition.attack
	_time = 0.0
	_hit_live = false


func exit() -> void:
	enemy.hitbox.deactivate()
	enemy.set_telegraph(0.0)
	enemy.attack_cooldown_left = enemy.definition.attack_cooldown


func physics_update(delta: float) -> void:
	_time += delta
	enemy.apply_gravity(delta)
	var windup := _attack.windup
	var active_end := windup + _attack.active

	if _time < windup:
		enemy.set_telegraph(_time / windup)
		if _time < windup * enemy.definition.windup_tracking_fraction and enemy.target != null:
			enemy.face_toward(enemy.target.global_position, delta)
		enemy.decelerate(delta)
		return

	enemy.set_telegraph(0.0)
	if _time < active_end:
		if not _hit_live:
			_hit_live = true
			enemy.hitbox.activate(_attack, enemy)
		var forward := enemy.get_facing_direction() * (_attack.lunge_speed * enemy.status.get_speed_multiplier())
		enemy.velocity.x = forward.x
		enemy.velocity.z = forward.z
		return

	if _hit_live:
		_hit_live = false
		enemy.hitbox.deactivate()
	enemy.decelerate(delta)
	if _time >= _attack.get_total_time():
		machine.transition_to(&"Chase")
