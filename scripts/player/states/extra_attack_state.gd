extends PlayerState
## Extra Attack (Auto Follow-Up): Invisible Air Thrust.
## Automatically triggers immediately after finishing a Basic Attack.
## - Wind-up (0.00..0.22s): hip-level piercing stance, cyan wind blade swirl, golden hilt star flare.
## - Thrust Lunge (0.22..0.40s): high-speed forward lunge, Wind Vortex Tunnel + Air Distortion shader,
##   ground cracks, rock debris, upward Wind Pillar detonation, bonus Wind damage + strong knockback/stagger,
##   hitstop + sharp camera shake on connect.
## - Recovery (0.40..0.64s): dodge-cancellable settle.

const WINDUP := 0.22
const THRUST_END := 0.40
const TOTAL := 0.64
const LUNGE_SPEED := 13.5

var phase := &"windup" # &"windup" | &"thrust" | &"recovery"
var _time := 0.0
var _thrust_fired := false
var _hit_hurtboxes: Dictionary = {}
var _attack_def: AttackDefinition


func _ready() -> void:
	_attack_def = AttackDefinition.new()
	_attack_def.id = &"invisible_air_thrust"
	_attack_def.base_damage = 26.0
	_attack_def.damage_type = &"wind"
	_attack_def.knockback_force = 15.0
	_attack_def.stagger_time = 0.85
	_attack_def.hit_stop = 0.055
	_attack_def.shake = 0.52


func enter(_previous: StringName, _payload: Dictionary) -> void:
	_time = 0.0
	phase = &"windup"
	_thrust_fired = false
	_hit_hurtboxes.clear()
	player.facing_locked = true
	player.hitbox.deactivate()
	if player.has_move_input():
		player.snap_facing(player.wish_direction)
	if player.saber_kit != null:
		player.saber_kit.start_extra_attack_cooldown()
		_attack_def.base_damage = player.saber_kit.extra_attack_damage
		_attack_def.knockback_force = player.saber_kit.extra_attack_knockback
		_attack_def.stagger_time = player.saber_kit.extra_attack_stagger
	if player.saber_vfx != null:
		player.saber_vfx.play_extra_windup()
	if player.saber_voice != null:
		player.saber_voice.play_voice(&"extra")
		player.saber_voice.play_sfx("saber_wind_charge.wav")


func exit() -> void:
	player.facing_locked = false
	if player.saber_vfx != null:
		player.saber_vfx.stop_extra_windup()
	if player.sword_trail != null:
		player.sword_trail.end_trail()


func get_progress() -> float:
	return clampf(_time / TOTAL, 0.0, 1.0)


func physics_update(delta: float) -> void:
	if not player.is_grounded():
		machine.transition_to(&"Fall")
		return
	_time += delta

	if _time < WINDUP:
		phase = &"windup"
		player.accelerate_ground(Vector3.ZERO, 0.0, delta)
	elif _time < THRUST_END:
		phase = &"thrust"
		if not _thrust_fired:
			_thrust_fired = true
			if player.sword_trail != null:
				player.sword_trail.begin_trail(SaberSwordTrail.Palette.CYAN_WIND)
			if player.saber_vfx != null:
				player.saber_vfx.play_extra_thrust_and_detonation(player.global_position, player.get_facing_direction())
			if player.saber_voice != null:
				player.saber_voice.play_sfx("saber_wind_thrust.wav")
				player.saber_voice.play_sfx("saber_wind_burst.wav", 0.03, -1.5)
		var dir := player.get_facing_direction()
		player.velocity.x = dir.x * LUNGE_SPEED
		player.velocity.z = dir.z * LUNGE_SPEED
		_sweep_wind_corridor()
	else:
		if phase != &"recovery":
			phase = &"recovery"
			if player.sword_trail != null:
				player.sword_trail.end_trail()
		if player.try_dodge():
			return
		player.accelerate_ground(Vector3.ZERO, 0.0, delta)

	if _time >= TOTAL:
		machine.transition_to(&"Move" if player.has_move_input() else &"Idle")
		return
	player.apply_gravity(delta)


func _sweep_wind_corridor() -> void:
	var space := player.get_world_3d().direct_space_state
	if space == null:
		return
	var dir := player.get_facing_direction()
	var center := player.global_position + Vector3(0.0, 1.0, 0.0) + dir * 2.2
	var box := BoxShape3D.new()
	box.size = Vector3(2.2, 1.9, 4.5)
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = box
	query.collision_mask = PhysicsLayers.ENEMY_HURTBOX
	query.collide_with_areas = true
	query.collide_with_bodies = false
	var yaw := atan2(-dir.x, -dir.z)
	query.transform = Transform3D(Basis(Vector3.UP, yaw), center)
	var hits := space.intersect_shape(query, 16)
	var any_connected := false
	for hit in hits:
		var area := hit.get("collider") as Hurtbox
		if area == null or _hit_hurtboxes.has(area.get_instance_id()):
			continue
		_hit_hurtboxes[area.get_instance_id()] = true
		var info := area.receive_hit(_attack_def, player, dir)
		if info != null:
			any_connected = true
			player.hit_landed.emit(area, info)
	if any_connected:
		# Sharp camera shake + brief hitstop right as the Invisible Air Thrust connects!
		player.camera_rig.add_trauma(0.55)
		if player.combat_feedback != null:
			player.combat_feedback.hit_stop(_attack_def.hit_stop)
		if player.saber_kit != null:
			player.saber_kit.add_energy(6.0)
