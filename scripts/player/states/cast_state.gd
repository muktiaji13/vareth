extends PlayerState
## Casting a spell: windup (the spell leaves at `cast_time`), then recovery. Facing locks to the
## camera direction; movement is slowed; dodge can cancel the recovery. Payload:
## {"spell": SpellDefinition, "slot": int}.

var _spell: SpellDefinition
var _time := 0.0
var _released := false


func enter(_previous: StringName, payload: Dictionary) -> void:
	_spell = payload["spell"]
	_time = 0.0
	_released = false
	player.facing_locked = true
	player.snap_facing(player.camera_rig.get_forward_flat())


func exit() -> void:
	player.facing_locked = false
	if not _released:
		player.spell_caster.stop_cast_audio()


func physics_update(delta: float) -> void:
	if not player.is_grounded():
		machine.transition_to(&"Fall") # leaving the ground interrupts the cast (mana is spent)
		return
	_time += delta
	if not _released and _time >= _spell.cast_time:
		_released = true
		player.snap_facing(player.camera_rig.get_forward_flat())
		player.spell_caster.release(_spell)
	if _released and player.try_dodge():
		return
	if _time >= _spell.cast_time + _spell.recovery:
		machine.transition_to(&"Move" if player.has_move_input() else &"Idle")
		return
	var speed := player.get_gait_speed() * _spell.move_multiplier
	player.accelerate_ground(player.wish_direction, speed, delta)
	player.apply_gravity(delta)
