extends PlayerState
## Ultimate: Excalibur (Sword of Promised Victory).
## - Global Time Freeze (Stasis): pauses the entire SceneTree during Phases 1 & 2 while Player,
##   Animator, CameraRig, SaberVfx, and SaberVoicePlayer run with PROCESS_MODE_ALWAYS.
## - Phase 1 (0.00..1.95s): Mana Gathering & Awakening Cut-In (low-angle hero shot -> dramatic close-up
##   on Saber's eyes & blazing golden Excalibur as Invisible Air shatters).
## - Phase 2 (1.95..2.80s): The Slash (tilted Dutch-angle side/OTS tracking shot, widened FOV,
##   radiant golden sword trail, white-gold flash & screen flash, synced to Saber's "EXCALIBUR!!").
## - Phase 3 (2.80..5.10s): Beam Impact & Towering Sky Pillar (TIME UNFREEZES, colossal 18m AoE damage
##   consuming Dragon's Core buff, hitstop + heavy shake, rapid pull-back wide panoramic camera framing
##   Saber + full 28m golden Sky Pillar + spinning shockwave halos + scorched cracks & embers).

const PHASE1_END := 1.95
const PHASE2_END := 2.80
const TOTAL := 5.10

var phase := 1 # 1, 2, or 3
var phase_time := 0.0
var _time := 0.0
var _stasis_owned := false
var _phase2_started := false
var _phase3_started := false
var _ult_damage_mult := 1.0
var _had_dragons_core := false
var _facing := Vector3.FORWARD
var _attack_def: AttackDefinition


func _ready() -> void:
	_attack_def = AttackDefinition.new()
	_attack_def.id = &"excalibur"
	_attack_def.base_damage = 120.0
	_attack_def.damage_type = &"aether"
	_attack_def.knockback_force = 18.0
	_attack_def.stagger_time = 1.6
	_attack_def.hit_stop = 0.065
	_attack_def.shake = 0.85


func _exit_tree() -> void:
	_release_stasis_and_camera()


func enter(_previous: StringName, _payload: Dictionary) -> void:
	_time = 0.0
	phase = 1
	phase_time = 0.0
	_phase2_started = false
	_phase3_started = false

	player.facing_locked = true
	player.hitbox.deactivate()
	player.velocity = Vector3.ZERO
	if player.has_move_input():
		player.snap_facing(player.wish_direction)
	else:
		# Aim toward the player's camera look direction so Excalibur fires straight down crosshair!
		player.snap_facing(player.camera_rig.get_forward_flat())
	_facing = player.get_facing_direction()

	if player.saber_kit != null:
		player.saber_kit.ultimate_in_progress = true
		var consumed := player.saber_kit.consume_ultimate()
		_had_dragons_core = bool(consumed.get("had_dragons_core", false))
		# Skill 1 Attack Buff is applied cleanly via Hurtbox -> get_spell_damage_multiplier();
		# apply Dragon's Core (+60%) here so buffs never double-stack.
		var core_mult := (1.0 + player.saber_kit.ult_buff_bonus) if _had_dragons_core else 1.0
		_ult_damage_mult = core_mult
		_attack_def.base_damage = player.saber_kit.ult_base_damage * core_mult
		_attack_def.knockback_force = player.saber_kit.ult_knockback
		_attack_def.stagger_time = player.saber_kit.ult_stagger
	else:
		_ult_damage_mult = 1.0
		_had_dragons_core = false
		_attack_def.base_damage = 120.0

	player.health.set_invulnerable(&"excalibur", true)

	# Engage Global Time Freeze (Stasis): entire world freezes while Player/VFX/Camera/Audio keep ticking!
	player.process_mode = Node.PROCESS_MODE_ALWAYS
	if get_tree() != null and not get_tree().paused:
		get_tree().paused = true
		_stasis_owned = true

	# Phase 1 Camera: Low-angle heroic medium shot looking slightly upward at Saber.
	var base := player.global_position
	var right := _facing.cross(Vector3.UP).normalized()
	var start_cam := base + _facing * 2.55 + right * 0.55 + Vector3(0.0, 0.85, 0.0)
	var start_look := base + Vector3(0.0, 1.28, 0.0)
	player.camera_rig.begin_cinematic(start_cam, start_look, 52.0, 0.0)

	if player.saber_vfx != null:
		player.saber_vfx.set_weapon_empower(false)
		player.saber_vfx.play_excalibur_phase1()
	if player.saber_voice != null:
		player.saber_voice.play_excalibur_voice()
		player.saber_voice.play_sfx("saber_excalibur_charge.wav", 0.0, -1.0)
	player.saber_status_message.emit("EXCALIBUR — Sword of Promised Victory!" + (" (Dragon's Core +60%!)" if _had_dragons_core else ""))


func exit() -> void:
	_release_stasis_and_camera()


func _release_stasis_and_camera() -> void:
	if _stasis_owned and get_tree() != null:
		get_tree().paused = false
	_stasis_owned = false
	if is_instance_valid(player):
		player.process_mode = Node.PROCESS_MODE_INHERIT
		player.facing_locked = false
		if player.health != null:
			player.health.set_invulnerable(&"excalibur", false)
		if player.camera_rig != null:
			player.camera_rig.end_cinematic()
		if player.saber_vfx != null:
			player.saber_vfx.finish_excalibur_vfx()
		if player.sword_trail != null:
			player.sword_trail.end_trail()
		if player.saber_kit != null:
			player.saber_kit.ultimate_in_progress = false


func physics_update(delta: float) -> void:
	_time += delta
	var base := player.global_position
	var right := _facing.cross(Vector3.UP).normalized()

	if _time < PHASE1_END:
		phase = 1
		phase_time = _time
		# At 0.85s smoothly push in to eye-level close-up on Saber's eyes & blazing golden Excalibur!
		if _time >= 0.85:
			var closeup_pos := base + _facing * 1.22 + right * 0.22 + Vector3(0.0, 1.36, 0.0)
			var closeup_look := base + Vector3(0.0, 1.44, 0.0)
			player.camera_rig.set_cinematic_pose(closeup_pos, closeup_look, 40.0, 0.0, 4.2, false)
	elif _time < PHASE2_END:
		phase = 2
		phase_time = _time - PHASE1_END
		if not _phase2_started:
			_phase2_started = true
			# Cut to dynamic Dutch-angle side/over-the-shoulder tracking shot with widened FOV!
			var slash_cam := base - _facing * 2.15 + right * 1.95 + Vector3(0.0, 1.65, 0.0)
			var slash_look := base + _facing * 1.4 + Vector3(0.0, 1.15, 0.0)
			player.camera_rig.set_cinematic_pose(slash_cam, slash_look, 82.0, -11.0, 8.0, true)
			if player.sword_trail != null:
				player.sword_trail.begin_trail(SaberSwordTrail.Palette.GOLDEN_EXCALIBUR)
			if player.saber_vfx != null:
				player.saber_vfx.play_excalibur_phase2(base, _facing)
			if player.saber_voice != null:
				player.saber_voice.play_sfx("saber_excalibur_slash.wav", 0.0, 1.0)
			player.screen_flash_requested.emit(Color(1.0, 0.96, 0.78, 0.85), 0.32)
		else:
			# Track slightly forward along the arc of the slash!
			var u := clampf(phase_time / (PHASE2_END - PHASE1_END), 0.0, 1.0)
			var track_cam := base - _facing * lerpf(2.15, 2.75, u) + right * lerpf(1.95, 1.45, u) + Vector3(0.0, lerpf(1.65, 1.25, u), 0.0)
			var track_look := base + _facing * lerpf(1.4, 3.5, u) + Vector3(0.0, 1.05, 0.0)
			player.camera_rig.set_cinematic_pose(track_cam, track_look, 84.0, -9.0, 9.0, false)
	else:
		phase = 3
		phase_time = _time - PHASE2_END
		if not _phase3_started:
			_phase3_started = true
			# TIME UNFREEZES ON IMPACT!
			if _stasis_owned and get_tree() != null:
				get_tree().paused = false
				_stasis_owned = false
			player.process_mode = Node.PROCESS_MODE_INHERIT
			if player.sword_trail != null:
				player.sword_trail.end_trail()

			# Rapidly pull back into wide panoramic shot tilted upward framing Saber + full 28m Sky Pillar!
			var pano_cam := base - _facing * 5.8 + right * 2.55 + Vector3(0.0, 1.35, 0.0)
			var pano_look := base + _facing * 8.5 + Vector3(0.0, 6.2, 0.0)
			player.camera_rig.set_cinematic_pose(pano_cam, pano_look, 76.0, 0.0, 7.5, false)

			if player.saber_vfx != null:
				player.saber_vfx.play_excalibur_phase3(base, _facing)
			if player.saber_voice != null:
				player.saber_voice.play_sfx("saber_excalibur_beam.wav", 0.0, 2.0)
			player.screen_flash_requested.emit(Color(1.0, 0.94, 0.65, 0.72), 0.36)
			player.camera_rig.add_trauma(0.90)
			_deliver_excalibur_aoe(base, _facing)
			if player.combat_feedback != null:
				player.combat_feedback.hit_stop(_attack_def.hit_stop)

	if _time >= TOTAL:
		machine.transition_to(&"Move" if player.has_move_input() else &"Idle")
		return
	if phase == 3:
		player.apply_gravity(delta)


func _deliver_excalibur_aoe(origin: Vector3, forward: Vector3) -> void:
	var space := player.get_world_3d().direct_space_state
	if space == null:
		return
	var length := player.saber_kit.ult_length if player.saber_kit != null else 18.0
	var half_w := player.saber_kit.ult_half_width if player.saber_kit != null else 3.2
	var center := origin + Vector3(0.0, 1.6, 0.0) + forward * (length * 0.5 + 0.5)
	var box := BoxShape3D.new()
	box.size = Vector3(half_w * 2.0, 5.5, length)
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = box
	query.collision_mask = PhysicsLayers.ENEMY_HURTBOX
	query.collide_with_areas = true
	query.collide_with_bodies = false
	var yaw := atan2(-forward.x, -forward.z)
	query.transform = Transform3D(Basis(Vector3.UP, yaw), center)
	var hits := space.intersect_shape(query, 32)
	var seen: Dictionary = {}
	for hit in hits:
		var area := hit.get("collider") as Hurtbox
		if area == null or seen.has(area.get_instance_id()):
			continue
		seen[area.get_instance_id()] = true
		var info := area.receive_hit(_attack_def, player, forward)
		if info != null:
			player.hit_landed.emit(area, info)
