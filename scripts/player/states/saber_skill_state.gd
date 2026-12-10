extends PlayerState
## Executes Saber's 3 solo Active Skills with distinct choreography, voice lines, SFX, and VFX:
## - 1: Command of the King (Self Attack Buff +35% for 18s)
## - 2: Dragon's Core / Mana Burst (Next Ultimate Damage +60% + pulsing golden blade empowerment)
## - 3: Shining Path (+50% Instant Ultimate Energy)
## Payload: {"skill_index": 1 | 2 | 3}

var skill_index := 1
var _time := 0.0
var _duration := 0.55
var _applied := false


func enter(_previous: StringName, payload: Dictionary) -> void:
	skill_index = int(payload.get("skill_index", 1))
	_time = 0.0
	_applied = false
	match skill_index:
		1: _duration = 0.55
		2: _duration = 0.68
		3: _duration = 0.72
		_: _duration = 0.55
	player.facing_locked = true
	player.hitbox.deactivate()
	if player.saber_voice != null:
		player.saber_voice.play_voice(StringName("skill_%d" % skill_index))


func exit() -> void:
	player.facing_locked = false


func get_progress() -> float:
	return clampf(_time / maxf(_duration, 0.01), 0.0, 1.0)


func physics_update(delta: float) -> void:
	if not player.is_grounded():
		machine.transition_to(&"Fall")
		return
	_time += delta
	if not _applied and _time >= 0.14:
		_applied = true
		_apply_skill_effect()
	if _time >= _duration * 0.72 and player.try_dodge():
		return
	if _time >= _duration:
		machine.transition_to(&"Move" if player.has_move_input() else &"Idle")
		return
	player.accelerate_ground(Vector3.ZERO, 0.0, delta)
	player.apply_gravity(delta)


func _apply_skill_effect() -> void:
	match skill_index:
		1:
			if player.saber_kit != null and player.saber_kit.activate_skill_1():
				if player.saber_vfx != null:
					player.saber_vfx.play_command_of_the_king()
					player.saber_vfx.set_attack_buff_aura(true)
				if player.saber_voice != null:
					player.saber_voice.play_sfx("saber_buff_king.wav")
				player.saber_status_message.emit("Command of the King! Attack +35% (18s)")
		2:
			if player.saber_kit != null and player.saber_kit.activate_skill_2():
				if player.saber_vfx != null:
					player.saber_vfx.play_dragons_core()
					player.saber_vfx.set_weapon_empower(true)
				if player.saber_voice != null:
					player.saber_voice.play_sfx("saber_mana_burst.wav")
				player.camera_rig.add_trauma(0.28)
				player.saber_status_message.emit("Dragon's Core! Next Excalibur Damage +60%")
		3:
			if player.saber_kit != null and player.saber_kit.activate_skill_3():
				if player.saber_vfx != null:
					player.saber_vfx.play_shining_path()
				if player.saber_voice != null:
					player.saber_voice.play_sfx("saber_shining_path.wav")
				player.saber_status_message.emit("Shining Path! Ultimate Energy +50%% (%d%%)" % roundi(player.saber_kit.energy))
