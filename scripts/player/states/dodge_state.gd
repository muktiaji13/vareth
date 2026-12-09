extends PlayerState
## Roll in the move direction (or the facing direction without input). A configurable
## window inside the roll makes the player invulnerable; a cooldown follows it.

const SOURCE := &"dodge"

var _time := 0.0
var _direction := Vector3.FORWARD


func enter(_previous: StringName, _payload: Dictionary) -> void:
	_time = 0.0
	_direction = player.wish_direction if player.has_move_input() else player.get_facing_direction()
	player.snap_facing(_direction)
	player.facing_locked = true
	player.hitbox.deactivate()
	player.model.scale.y = 0.65 # placeholder squash until real animation exists


func exit() -> void:
	player.health.set_invulnerable(SOURCE, false)
	player.dodge_cooldown_left = player.combat.dodge_cooldown * player.get_dodge_cooldown_multiplier()
	player.facing_locked = false
	player.model.scale.y = 1.0


func physics_update(delta: float) -> void:
	var cfg := player.combat
	_time += delta
	player.health.set_invulnerable(SOURCE, _time >= cfg.dodge_iframe_start and _time < cfg.dodge_iframe_end)
	if _time >= cfg.dodge_duration:
		machine.transition_to(&"Move" if player.has_move_input() else &"Idle")
		return
	# Fast start, slowing toward the end so the roll has weight.
	var speed := cfg.dodge_speed * lerpf(1.0, 0.35, _time / cfg.dodge_duration)
	player.velocity.x = _direction.x * speed
	player.velocity.z = _direction.z * speed
	player.apply_gravity(delta)
