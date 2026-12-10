class_name PlayerAnimator
extends Node
## Lightweight procedural Skeleton3D animator for the low-poly Saber player rig.
## Converts intuitive model-space rotations (+Z forward, +Y up, +X left, -X right in rig rest space)
## into each bone's local rest frame, caching all bone indices and inverse rest bases once at _ready().

@export var blend_speed := 15.0
@export var sword_scene: PackedScene
@export var sword_bone := &"wrist_r"
@export var sword_offset := Vector3(0.0, 0.068, 0.025)
@export var sword_rotation_degrees := Vector3(-16.0, 68.0, 0.0)

var _player: PlayerController
var _skel: Skeleton3D
var _rig_root: Node3D
var _sword_attachment: BoneAttachment3D
var _bones: Dictionary = {} # StringName -> int
var _rest_rot: Dictionary = {} # int -> Quaternion
var _inv_global_rest: Dictionary = {} # int -> Basis
var _pose_rot: Dictionary = {} # int -> Quaternion
var _time := 0.0
var _walk_phase := 0.0
var _base_rig_y := 0.0


func _ready() -> void:
	_player = get_parent().get_parent() as PlayerController
	_rig_root = get_parent().get_node_or_null(^"SaberRig") as Node3D
	if _rig_root != null:
		_base_rig_y = _rig_root.position.y
		_skel = _find_skeleton(_rig_root)
	if _skel == null:
		set_process(false)
		return
	for bname in [
		&"root", &"lowerbody_jo", &"upperbody_jo", &"waist", &"chest", &"neck", &"head",
		&"shoulder_l_jo", &"arm_l", &"forearm_l", &"wrist_l",
		&"shoulder_r_jo", &"arm_r", &"forearm_r", &"wrist_r",
		&"thigh_l", &"leg_l", &"foot_l", &"thigh_r", &"leg_r", &"foot_r",
	]:
		var idx := _skel.find_bone(String(bname))
		if idx >= 0:
			_bones[bname] = idx
			var rest_q := _skel.get_bone_rest(idx).basis.get_rotation_quaternion()
			_rest_rot[idx] = rest_q
			_pose_rot[idx] = rest_q
			_inv_global_rest[idx] = _skel.get_bone_global_rest(idx).basis.orthonormalized().inverse()
	# Mount Excalibur natively onto Saber's right gauntlet via BoneAttachment3D.
	if sword_scene != null and _skel.find_bone(String(sword_bone)) >= 0:
		_sword_attachment = BoneAttachment3D.new()
		_sword_attachment.name = &"RightHandWeapon"
		_sword_attachment.bone_name = String(sword_bone)
		_skel.add_child(_sword_attachment)
		var sword_node := sword_scene.instantiate() as Node3D
		if sword_node != null:
			sword_node.name = &"Excalibur"
			sword_node.position = sword_offset
			sword_node.rotation_degrees = sword_rotation_degrees
			_sword_attachment.add_child(sword_node)
			var hilt := Marker3D.new()
			hilt.name = &"TrailHilt"
			hilt.position = Vector3(0.0, 0.0, 0.14)
			sword_node.add_child(hilt)
			var tip := Marker3D.new()
			tip.name = &"TrailTip"
			tip.position = Vector3(0.0, 0.0, 1.08)
			sword_node.add_child(tip)
			if _player != null:
				if _player.sword_trail != null:
					_player.sword_trail.bind_blade(hilt, tip)
				if _player.saber_vfx != null:
					_player.saber_vfx.attach_blade_effects(sword_node)
	# Apply initial combat idle pose immediately so frame 0 is never T-pose.
	_update_pose(0.0, true)


func _process(delta: float) -> void:
	if _player == null or _skel == null:
		return
	_update_pose(delta, false)


func _update_pose(delta: float, instant: bool) -> void:
	_time += delta
	var state_name: StringName = _player.state_machine.current_name if _player.state_machine != null else &"Idle"
	var hspeed := Vector2(_player.velocity.x, _player.velocity.z).length()
	var targets: Dictionary = {} # StringName -> Quaternion (delta in model space)
	var bob_y := 0.0

	match state_name:
		&"Move":
			var run_ref := maxf(_player.movement.run_speed, 1.0)
			var norm_spd := clampf(hspeed / run_ref, 0.25, 1.55)
			_walk_phase += delta * (6.2 + norm_spd * 3.8)
			var s := sin(_walk_phase)
			var c := cos(_walk_phase)
			var stride := clampf(0.45 + norm_spd * 0.28, 0.4, 0.85)
			var knee_amp := clampf(0.55 + norm_spd * 0.35, 0.45, 1.05)

			bob_y = absf(c) * 0.045 * clampf(norm_spd, 0.4, 1.2) - 0.02
			targets[&"waist"] = _mrot(Vector3.RIGHT, 0.10 + norm_spd * 0.08) * _mrot(Vector3.UP, -s * 0.08)
			targets[&"chest"] = _mrot(Vector3.UP, s * 0.14)
			targets[&"head"] = _mrot(Vector3.RIGHT, -0.06)

			# Legs: -X rotation swings thigh forward (+Z), +X bends knee back (-Z).
			targets[&"thigh_l"] = _mrot(Vector3.RIGHT, -s * stride)
			targets[&"leg_l"] = _mrot(Vector3.RIGHT, maxf(0.0, -c) * knee_amp + 0.08)
			targets[&"foot_l"] = _mrot(Vector3.RIGHT, -maxf(0.0, -c) * 0.22)
			targets[&"thigh_r"] = _mrot(Vector3.RIGHT, s * stride)
			targets[&"leg_r"] = _mrot(Vector3.RIGHT, maxf(0.0, c) * knee_amp + 0.08)
			targets[&"foot_r"] = _mrot(Vector3.RIGHT, -maxf(0.0, c) * 0.22)

			# Left arm swings naturally opposite left leg; right arm carries Excalibur angled back-right.
			targets[&"arm_l"] = _mrot(Vector3.BACK, -1.16) * _mrot(Vector3.RIGHT, s * stride * 0.65)
			targets[&"forearm_l"] = _mrot(Vector3.UP, -0.35 - maxf(0.0, s) * 0.35)
			targets[&"arm_r"] = _mrot(Vector3.BACK, 1.08) * _mrot(Vector3.RIGHT, 0.32 - s * 0.18)
			targets[&"forearm_r"] = _mrot(Vector3.UP, 0.42)
			targets[&"wrist_r"] = _mrot(Vector3.RIGHT, 0.22)

		&"Jump":
			bob_y = 0.05
			targets[&"waist"] = _mrot(Vector3.RIGHT, 0.12)
			targets[&"thigh_l"] = _mrot(Vector3.RIGHT, -0.62)
			targets[&"leg_l"] = _mrot(Vector3.RIGHT, 0.92)
			targets[&"thigh_r"] = _mrot(Vector3.RIGHT, -0.25)
			targets[&"leg_r"] = _mrot(Vector3.RIGHT, 0.48)
			targets[&"arm_l"] = _mrot(Vector3.BACK, -0.78) * _mrot(Vector3.RIGHT, -0.35)
			targets[&"forearm_l"] = _mrot(Vector3.UP, -0.55)
			targets[&"arm_r"] = _mrot(Vector3.BACK, 0.86) * _mrot(Vector3.RIGHT, 0.28)
			targets[&"forearm_r"] = _mrot(Vector3.UP, 0.45)

		&"Fall":
			targets[&"waist"] = _mrot(Vector3.RIGHT, 0.08)
			targets[&"thigh_l"] = _mrot(Vector3.RIGHT, -0.32)
			targets[&"leg_l"] = _mrot(Vector3.RIGHT, 0.55)
			targets[&"thigh_r"] = _mrot(Vector3.RIGHT, 0.14)
			targets[&"leg_r"] = _mrot(Vector3.RIGHT, 0.38)
			targets[&"arm_l"] = _mrot(Vector3.BACK, -0.58)
			targets[&"forearm_l"] = _mrot(Vector3.UP, -0.38)
			targets[&"arm_r"] = _mrot(Vector3.BACK, 0.72) * _mrot(Vector3.RIGHT, 0.25)
			targets[&"forearm_r"] = _mrot(Vector3.UP, 0.35)

		&"Land":
			bob_y = -0.10
			targets[&"waist"] = _mrot(Vector3.RIGHT, 0.22)
			targets[&"thigh_l"] = _mrot(Vector3.RIGHT, -0.42)
			targets[&"leg_l"] = _mrot(Vector3.RIGHT, 0.78)
			targets[&"thigh_r"] = _mrot(Vector3.RIGHT, -0.36)
			targets[&"leg_r"] = _mrot(Vector3.RIGHT, 0.70)
			targets[&"arm_l"] = _mrot(Vector3.BACK, -0.95)
			targets[&"arm_r"] = _mrot(Vector3.BACK, 0.95) * _mrot(Vector3.RIGHT, 0.25)

		&"Attack":
			_pose_attack(targets)

		&"SaberSkill":
			_pose_saber_skill(targets)

		&"ExtraAttack":
			bob_y = _pose_extra_attack(targets)

		&"Ultimate":
			bob_y = _pose_ultimate(targets)

		&"Cast":
			var pulse := sin(_time * 14.0) * 0.06
			targets[&"waist"] = _mrot(Vector3.UP, 0.26) * _mrot(Vector3.RIGHT, 0.08)
			targets[&"chest"] = _mrot(Vector3.UP, 0.18)
			targets[&"arm_l"] = _mrot(Vector3.BACK, -0.18) * _mrot(Vector3.UP, -1.25) * _mrot(Vector3.RIGHT, -0.15 + pulse)
			targets[&"forearm_l"] = _mrot(Vector3.UP, -0.22)
			targets[&"arm_r"] = _mrot(Vector3.BACK, 0.95) * _mrot(Vector3.RIGHT, 0.40)
			targets[&"forearm_r"] = _mrot(Vector3.UP, 0.55)
			targets[&"thigh_l"] = _mrot(Vector3.RIGHT, -0.22)
			targets[&"leg_l"] = _mrot(Vector3.RIGHT, 0.28)
			targets[&"thigh_r"] = _mrot(Vector3.RIGHT, 0.20)
			targets[&"leg_r"] = _mrot(Vector3.RIGHT, 0.22)

		&"Dodge":
			bob_y = -0.26
			targets[&"waist"] = _mrot(Vector3.RIGHT, 0.52)
			targets[&"chest"] = _mrot(Vector3.RIGHT, 0.22)
			targets[&"head"] = _mrot(Vector3.RIGHT, -0.35)
			targets[&"thigh_l"] = _mrot(Vector3.RIGHT, -0.68)
			targets[&"leg_l"] = _mrot(Vector3.RIGHT, 1.18)
			targets[&"thigh_r"] = _mrot(Vector3.RIGHT, 0.35)
			targets[&"leg_r"] = _mrot(Vector3.RIGHT, 0.85)
			targets[&"arm_l"] = _mrot(Vector3.BACK, -1.05) * _mrot(Vector3.RIGHT, 0.45)
			targets[&"arm_r"] = _mrot(Vector3.BACK, 1.05) * _mrot(Vector3.RIGHT, 0.55)
			targets[&"forearm_r"] = _mrot(Vector3.UP, 0.50)

		&"Hit":
			targets[&"waist"] = _mrot(Vector3.RIGHT, -0.26) * _mrot(Vector3.UP, -0.18)
			targets[&"head"] = _mrot(Vector3.RIGHT, -0.20)
			targets[&"arm_l"] = _mrot(Vector3.BACK, -0.78) * _mrot(Vector3.RIGHT, -0.30)
			targets[&"arm_r"] = _mrot(Vector3.BACK, 0.85) * _mrot(Vector3.RIGHT, -0.20)

		&"Dead":
			targets[&"waist"] = _mrot(Vector3.RIGHT, 0.18)
			targets[&"arm_l"] = _mrot(Vector3.BACK, -1.15)
			targets[&"arm_r"] = _mrot(Vector3.BACK, 1.15)

		_: # Idle
			var breath := sin(_time * 2.3)
			targets[&"waist"] = _mrot(Vector3.UP, 0.14)
			targets[&"chest"] = _mrot(Vector3.RIGHT, breath * 0.025)
			targets[&"head"] = _mrot(Vector3.UP, -0.10) * _mrot(Vector3.RIGHT, -breath * 0.015)
			targets[&"thigh_l"] = _mrot(Vector3.RIGHT, -0.06)
			targets[&"leg_l"] = _mrot(Vector3.RIGHT, 0.08)
			targets[&"thigh_r"] = _mrot(Vector3.RIGHT, 0.08)
			targets[&"leg_r"] = _mrot(Vector3.RIGHT, 0.06)
			# Graceful relaxed arms-down knight stance with Excalibur held clear at right side.
			targets[&"arm_l"] = _mrot(Vector3.BACK, -1.16 + breath * 0.02) * _mrot(Vector3.RIGHT, 0.06)
			targets[&"forearm_l"] = _mrot(Vector3.UP, -0.24)
			targets[&"arm_r"] = _mrot(Vector3.BACK, 0.96 - breath * 0.02) * _mrot(Vector3.RIGHT, 0.14)
			targets[&"forearm_r"] = _mrot(Vector3.UP, 0.22)
			targets[&"wrist_r"] = _mrot(Vector3.RIGHT, 0.28)

	if _rig_root != null:
		var ty := _base_rig_y + bob_y
		_rig_root.position.y = ty if instant else lerpf(_rig_root.position.y, ty, clampf(14.0 * delta, 0.0, 1.0))

	var alpha := 1.0 if instant else clampf(blend_speed * delta, 0.0, 1.0)
	for bname in _bones.keys():
		var idx: int = _bones[bname]
		var target_q: Quaternion = _rest_rot[idx]
		if targets.has(bname):
			var model_q: Quaternion = targets[bname]
			var local_q := _model_quat_to_bone_local(idx, model_q)
			target_q = (_rest_rot[idx] as Quaternion) * local_q
		var cur_q: Quaternion = _pose_rot[idx]
		var next_q := target_q if instant else cur_q.slerp(target_q, alpha)
		_pose_rot[idx] = next_q
		_skel.set_bone_pose_rotation(idx, next_q)


func _pose_attack(targets: Dictionary) -> void:
	var atk_state := _player.state_machine.get_node_or_null(^"Attack")
	var combo_idx := int(atk_state.get("_combo_index")) if atk_state != null else 0
	var kind: StringName = atk_state.get("_kind") if atk_state != null else &"light"
	var atk: AttackDefinition = atk_state.get("_attack") if atk_state != null else null
	var elapsed := float(atk_state.get("_time")) if atk_state != null else 0.0
	var windup := atk.windup if atk != null else 0.15
	var active := atk.active if atk != null else 0.12
	var total := atk.get_total_time() if atk != null else 0.45

	# Normalized swing progress: -1 (peak windup) -> 0 (mid strike) -> +1 (follow-through)
	var swing_t := 0.0
	if elapsed < windup:
		swing_t = -clampf(elapsed / maxf(windup, 0.01), 0.0, 1.0)
	elif elapsed < windup + active:
		var u := (elapsed - windup) / maxf(active, 0.01)
		swing_t = lerpf(-1.0, 1.0, clampf(u, 0.0, 1.0))
	else:
		var r := (elapsed - windup - active) / maxf(total - windup - active, 0.01)
		swing_t = lerpf(1.0, 0.55, clampf(r, 0.0, 1.0))

	if kind == &"heavy" or combo_idx == 2:
		# Overhead vertical Excalibur cleave!
		var pitch := lerpf(-1.65, 1.05, (swing_t + 1.0) * 0.5)
		targets[&"waist"] = _mrot(Vector3.RIGHT, lerpf(-0.18, 0.34, (swing_t + 1.0) * 0.5))
		targets[&"arm_r"] = _mrot(Vector3.BACK, 0.35) * _mrot(Vector3.RIGHT, pitch)
		targets[&"forearm_r"] = _mrot(Vector3.UP, 0.55)
		targets[&"arm_l"] = _mrot(Vector3.BACK, -0.55) * _mrot(Vector3.RIGHT, pitch * 0.65)
		targets[&"forearm_l"] = _mrot(Vector3.UP, -0.65)
		targets[&"thigh_l"] = _mrot(Vector3.RIGHT, -0.35)
		targets[&"leg_l"] = _mrot(Vector3.RIGHT, 0.42)
		targets[&"thigh_r"] = _mrot(Vector3.RIGHT, 0.28)
	elif combo_idx == 1:
		# Backhand left-to-right slash!
		var yaw := lerpf(1.15, -1.15, (swing_t + 1.0) * 0.5)
		targets[&"waist"] = _mrot(Vector3.UP, yaw * 0.45) * _mrot(Vector3.RIGHT, 0.14)
		targets[&"chest"] = _mrot(Vector3.UP, yaw * 0.35)
		targets[&"arm_r"] = _mrot(Vector3.BACK, 0.30) * _mrot(Vector3.UP, yaw)
		targets[&"forearm_r"] = _mrot(Vector3.UP, 0.40)
		targets[&"arm_l"] = _mrot(Vector3.BACK, -1.05) * _mrot(Vector3.RIGHT, 0.25)
		targets[&"thigh_l"] = _mrot(Vector3.RIGHT, -0.25)
		targets[&"thigh_r"] = _mrot(Vector3.RIGHT, 0.25)
	else:
		# Opening right-to-left horizontal Excalibur slash!
		var yaw := lerpf(-1.05, 1.35, (swing_t + 1.0) * 0.5)
		targets[&"waist"] = _mrot(Vector3.UP, yaw * 0.45) * _mrot(Vector3.RIGHT, 0.14)
		targets[&"chest"] = _mrot(Vector3.UP, yaw * 0.35)
		targets[&"arm_r"] = _mrot(Vector3.BACK, 0.32) * _mrot(Vector3.UP, yaw)
		targets[&"forearm_r"] = _mrot(Vector3.UP, 0.38)
		targets[&"arm_l"] = _mrot(Vector3.BACK, -1.05) * _mrot(Vector3.RIGHT, 0.20)
		targets[&"thigh_l"] = _mrot(Vector3.RIGHT, -0.28)
		targets[&"thigh_r"] = _mrot(Vector3.RIGHT, 0.24)


func _pose_saber_skill(targets: Dictionary) -> void:
	var st := _player.state_machine.get_node_or_null(^"SaberSkill")
	var s_idx := int(st.get("skill_index")) if st != null else 1
	var p := float(st.call("get_progress")) if st != null else 0.5
	match s_idx:
		1:
			# Skill 1 — Command of the King: royal upright posture, raises sword forward, snaps to side!
			var snap := clampf((p - 0.35) / 0.30, 0.0, 1.0)
			targets[&"waist"] = _mrot(Vector3.UP, lerpf(0.18, -0.24, snap)) * _mrot(Vector3.RIGHT, -0.06)
			targets[&"chest"] = _mrot(Vector3.UP, lerpf(0.12, -0.18, snap))
			targets[&"head"] = _mrot(Vector3.UP, lerpf(-0.10, 0.16, snap))
			targets[&"arm_r"] = _mrot(Vector3.BACK, lerpf(0.12, 0.42, snap)) * _mrot(Vector3.UP, lerpf(1.25, 0.45, snap))
			targets[&"forearm_r"] = _mrot(Vector3.UP, lerpf(0.35, 0.15, snap))
			targets[&"wrist_r"] = _mrot(Vector3.RIGHT, -0.25)
			targets[&"arm_l"] = _mrot(Vector3.BACK, -1.18) * _mrot(Vector3.RIGHT, 0.14)
		2:
			# Skill 2 — Dragon's Core: two-handed gather downward -> forceful skyward thrust!
			var surge := clampf((p - 0.32) / 0.25, 0.0, 1.0)
			var pitch := lerpf(0.75, -1.35, surge)
			targets[&"waist"] = _mrot(Vector3.RIGHT, lerpf(0.24, -0.14, surge))
			targets[&"chest"] = _mrot(Vector3.RIGHT, lerpf(0.15, -0.12, surge))
			targets[&"arm_r"] = _mrot(Vector3.BACK, lerpf(0.85, 0.22, surge)) * _mrot(Vector3.RIGHT, pitch)
			targets[&"forearm_r"] = _mrot(Vector3.UP, 0.45)
			targets[&"arm_l"] = _mrot(Vector3.BACK, lerpf(-0.78, -0.26, surge)) * _mrot(Vector3.RIGHT, pitch * 0.9)
			targets[&"forearm_l"] = _mrot(Vector3.UP, -0.55)
			targets[&"thigh_l"] = _mrot(Vector3.RIGHT, lerpf(-0.32, -0.14, surge))
			targets[&"leg_l"] = _mrot(Vector3.RIGHT, lerpf(0.50, 0.18, surge))
			targets[&"thigh_r"] = _mrot(Vector3.RIGHT, lerpf(0.22, 0.12, surge))
		_:
			# Skill 3 — Shining Path: points Excalibur straight toward the sky, then lowers smoothly!
			var lift := sin(clampf(p, 0.0, 1.0) * PI)
			targets[&"waist"] = _mrot(Vector3.RIGHT, -0.10 * lift)
			targets[&"head"] = _mrot(Vector3.RIGHT, -0.22 * lift)
			targets[&"arm_r"] = _mrot(Vector3.BACK, lerpf(0.95, -0.85, lift)) * _mrot(Vector3.RIGHT, -0.35 * lift)
			targets[&"forearm_r"] = _mrot(Vector3.UP, lerpf(0.28, 0.10, lift))
			targets[&"wrist_r"] = _mrot(Vector3.UP, -0.85 * lift)
			targets[&"arm_l"] = _mrot(Vector3.BACK, -1.12) * _mrot(Vector3.RIGHT, -0.20 * lift)


func _pose_extra_attack(targets: Dictionary) -> float:
	var st := _player.state_machine.get_node_or_null(^"ExtraAttack")
	var ph: StringName = st.get("phase") if st != null else &"thrust"
	if ph == &"windup":
		# Hip-level coiled piercing stance pulling Excalibur back to right hip!
		targets[&"waist"] = _mrot(Vector3.UP, -0.68) * _mrot(Vector3.RIGHT, 0.28)
		targets[&"chest"] = _mrot(Vector3.UP, -0.35)
		targets[&"head"] = _mrot(Vector3.UP, 0.85) * _mrot(Vector3.RIGHT, -0.18)
		targets[&"arm_r"] = _mrot(Vector3.BACK, 0.85) * _mrot(Vector3.RIGHT, 0.65)
		targets[&"forearm_r"] = _mrot(Vector3.UP, 0.95)
		targets[&"arm_l"] = _mrot(Vector3.BACK, -0.42) * _mrot(Vector3.UP, -0.95)
		targets[&"thigh_l"] = _mrot(Vector3.RIGHT, -0.52)
		targets[&"leg_l"] = _mrot(Vector3.RIGHT, 0.82)
		targets[&"thigh_r"] = _mrot(Vector3.RIGHT, 0.42)
		targets[&"leg_r"] = _mrot(Vector3.RIGHT, 0.45)
		return -0.14
	elif ph == &"thrust":
		# High-speed one-handed straight piercing lunge forward!
		targets[&"waist"] = _mrot(Vector3.UP, 0.58) * _mrot(Vector3.RIGHT, 0.36)
		targets[&"chest"] = _mrot(Vector3.UP, 0.34)
		targets[&"head"] = _mrot(Vector3.UP, -0.68) * _mrot(Vector3.RIGHT, -0.22)
		targets[&"arm_r"] = _mrot(Vector3.BACK, 0.08) * _mrot(Vector3.UP, 1.48)
		targets[&"forearm_r"] = _mrot(Vector3.UP, 0.05)
		targets[&"wrist_r"] = _mrot(Vector3.UP, -0.28)
		targets[&"arm_l"] = _mrot(Vector3.BACK, -0.78) * _mrot(Vector3.RIGHT, 0.55)
		targets[&"thigh_l"] = _mrot(Vector3.RIGHT, -0.65)
		targets[&"leg_l"] = _mrot(Vector3.RIGHT, 0.72)
		targets[&"thigh_r"] = _mrot(Vector3.RIGHT, 0.62)
		return -0.18
	else:
		targets[&"waist"] = _mrot(Vector3.UP, 0.25) * _mrot(Vector3.RIGHT, 0.15)
		targets[&"arm_r"] = _mrot(Vector3.BACK, 0.35) * _mrot(Vector3.UP, 1.05)
		targets[&"arm_l"] = _mrot(Vector3.BACK, -1.05)
		return -0.05


func _pose_ultimate(targets: Dictionary) -> float:
	var st := _player.state_machine.get_node_or_null(^"Ultimate")
	var ph := int(st.get("phase")) if st != null else 1
	var pt := float(st.get("phase_time")) if st != null else 0.0
	if ph == 1:
		# Phase 1: Iconic two-handed vertical Excalibur held squarely in front of Saber's face!
		var rise := clampf(pt / 0.55, 0.0, 1.0)
		var tremor := sin(_time * 22.0) * 0.015 * rise
		targets[&"waist"] = _mrot(Vector3.RIGHT, -0.04)
		targets[&"chest"] = _mrot(Vector3.RIGHT, -0.04 + tremor)
		targets[&"head"] = _mrot(Vector3.RIGHT, lerpf(0.18, -0.04, clampf((pt - 0.65) / 0.4, 0.0, 1.0)))
		targets[&"arm_r"] = _mrot(Vector3.BACK, 0.45) * _mrot(Vector3.UP, 1.08) * _mrot(Vector3.RIGHT, -0.35 * rise)
		targets[&"forearm_r"] = _mrot(Vector3.UP, 1.12)
		targets[&"wrist_r"] = _mrot(Vector3.RIGHT, -1.10) * _mrot(Vector3.UP, -0.45)
		targets[&"arm_l"] = _mrot(Vector3.BACK, -0.45) * _mrot(Vector3.UP, -1.08) * _mrot(Vector3.RIGHT, -0.35 * rise)
		targets[&"forearm_l"] = _mrot(Vector3.UP, -1.12)
		targets[&"thigh_l"] = _mrot(Vector3.RIGHT, -0.10)
		targets[&"thigh_r"] = _mrot(Vector3.RIGHT, 0.10)
		return 0.0
	elif ph == 2:
		# Phase 2: Pulls radiant Excalibur high overhead/back -> full-force downward forward slash!
		var u := clampf(pt / 0.85, 0.0, 1.0)
		var swing := clampf((u - 0.35) / 0.45, 0.0, 1.0)
		var pitch := lerpf(-1.85, 1.12, swing)
		targets[&"waist"] = _mrot(Vector3.RIGHT, lerpf(-0.28, 0.42, swing)) * _mrot(Vector3.UP, lerpf(-0.25, 0.35, swing))
		targets[&"chest"] = _mrot(Vector3.RIGHT, lerpf(-0.18, 0.24, swing))
		targets[&"arm_r"] = _mrot(Vector3.BACK, 0.25) * _mrot(Vector3.RIGHT, pitch)
		targets[&"forearm_r"] = _mrot(Vector3.UP, lerpf(0.65, 0.18, swing))
		targets[&"arm_l"] = _mrot(Vector3.BACK, -0.35) * _mrot(Vector3.RIGHT, pitch * 0.85)
		targets[&"forearm_l"] = _mrot(Vector3.UP, -0.55)
		targets[&"thigh_l"] = _mrot(Vector3.RIGHT, lerpf(-0.20, -0.58, swing))
		targets[&"leg_l"] = _mrot(Vector3.RIGHT, lerpf(0.25, 0.72, swing))
		targets[&"thigh_r"] = _mrot(Vector3.RIGHT, lerpf(0.18, 0.48, swing))
		return lerpf(0.02, -0.15, swing)
	else:
		# Phase 3: Heroic follow-through lunge stance as the 28m golden Sky Pillar erupts!
		targets[&"waist"] = _mrot(Vector3.RIGHT, 0.28) * _mrot(Vector3.UP, 0.28)
		targets[&"chest"] = _mrot(Vector3.RIGHT, 0.14)
		targets[&"head"] = _mrot(Vector3.RIGHT, -0.22) * _mrot(Vector3.UP, -0.22)
		targets[&"arm_r"] = _mrot(Vector3.BACK, 0.28) * _mrot(Vector3.RIGHT, 0.92)
		targets[&"forearm_r"] = _mrot(Vector3.UP, 0.18)
		targets[&"arm_l"] = _mrot(Vector3.BACK, -0.88) * _mrot(Vector3.RIGHT, 0.45)
		targets[&"thigh_l"] = _mrot(Vector3.RIGHT, -0.48)
		targets[&"leg_l"] = _mrot(Vector3.RIGHT, 0.58)
		targets[&"thigh_r"] = _mrot(Vector3.RIGHT, 0.42)
		return -0.10


func _mrot(axis: Vector3, angle: float) -> Quaternion:
	return Quaternion(axis.normalized(), angle)


func _model_quat_to_bone_local(bone_idx: int, model_q: Quaternion) -> Quaternion:
	var angle := model_q.get_angle()
	if absf(angle) < 0.0001:
		return Quaternion.IDENTITY
	var inv_b: Basis = _inv_global_rest[bone_idx]
	var local_axis := (inv_b * model_q.get_axis()).normalized()
	return Quaternion(local_axis, angle)


func _find_skeleton(node: Node) -> Skeleton3D:
	if node is Skeleton3D:
		return node as Skeleton3D
	for child in node.get_children():
		var found := _find_skeleton(child)
		if found != null:
			return found
	return null
