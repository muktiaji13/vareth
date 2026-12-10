class_name CameraRig
extends Node3D
## Third-person orbit camera. Child of the player scene but `top_level`, so it never
## inherits the body's motion. Hierarchy:
##   CameraRig (yaw) -> PitchPivot (pitch) -> SpringArm3D (collision) -> Camera3D
## Follows the player's interpolated transform in _process (physics interpolation is on).

@export var config: CameraConfig
@export var capture_mouse_on_ready := true

var yaw := 0.0
var pitch := 0.0
var target: Node3D
## Shake energy 0..1; the visible shake is trauma squared (light hits barely move the view).
var trauma := 0.0
var _shake_time := 0.0
var _current_shoulder := 0.0
var _allowed_shoulder := 0.0
var _shoulder_probe := SphereShape3D.new()
var _cinematic_active := false
var _cinematic_pos := Vector3.ZERO
var _cinematic_look := Vector3.ZERO
var _cinematic_fov := 70.0
var _cinematic_roll := 0.0
var _cinematic_lerp := 8.0

@onready var _pitch_pivot: Node3D = $PitchPivot
@onready var _spring_arm: SpringArm3D = $PitchPivot/SpringArm3D
@onready var camera: Camera3D = $PitchPivot/SpringArm3D/Camera3D


func _ready() -> void:
	top_level = true
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	if config == null:
		push_warning("CameraRig: no CameraConfig assigned, using defaults")
		config = CameraConfig.new()
	# The .tres is a shared cached resource; runtime changes (sensitivity, invert) must not leak.
	config = config.duplicate() as CameraConfig
	var problems := config.validate()
	if not problems.is_empty():
		for problem in problems:
			push_error("CameraConfig: " + problem)
		config = CameraConfig.new()
	target = get_parent() as Node3D
	_spring_arm.spring_length = config.distance
	_spring_arm.margin = config.collision_margin
	_spring_arm.collision_mask = PhysicsLayers.WORLD
	(_spring_arm.shape as SphereShape3D).radius = config.probe_radius
	_shoulder_probe.radius = config.probe_radius + config.collision_margin
	camera.fov = config.fov_degrees
	pitch = deg_to_rad(config.start_pitch_degrees)
	_current_shoulder = config.shoulder_offset
	_allowed_shoulder = config.shoulder_offset
	_pitch_pivot.position.x = _current_shoulder
	camera.make_current()
	if capture_mouse_on_ready:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	snap_to_target()
	_apply_rotation()


func _unhandled_input(event: InputEvent) -> void:
	if _cinematic_active:
		return
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		# screen_relative is unscaled by stretch settings, so sensitivity is window-independent.
		var motion := (event as InputEventMouseMotion).screen_relative
		add_look_input(motion * config.mouse_sensitivity)


func _physics_process(_delta: float) -> void:
	if _cinematic_active:
		return
	_allowed_shoulder = _measure_shoulder_clearance()


func _process(delta: float) -> void:
	if _cinematic_active:
		_tick_cinematic(delta)
		_apply_shake(delta)
		return
	var stick := Input.get_vector(&"look_left", &"look_right", &"look_up", &"look_down")
	if stick != Vector2.ZERO:
		add_look_input(stick * config.stick_sensitivity * delta)
	_follow_target(delta)
	_apply_rotation()
	_allowed_shoulder = _measure_shoulder_clearance()
	_update_shoulder_offset(delta)
	_apply_shake(delta)


func begin_cinematic(world_pos: Vector3, look_target: Vector3, fov_deg: float = 55.0,
		roll_deg: float = 0.0) -> void:
	_cinematic_active = true
	process_mode = Node.PROCESS_MODE_ALWAYS
	camera.top_level = true
	_cinematic_pos = world_pos
	_cinematic_look = look_target
	_cinematic_fov = fov_deg
	_cinematic_roll = deg_to_rad(roll_deg)
	_cinematic_lerp = 0.0
	camera.global_position = world_pos
	camera.fov = fov_deg
	_orient_cinematic_camera(look_target, _cinematic_roll)


func set_cinematic_pose(world_pos: Vector3, look_target: Vector3, fov_deg: float,
		roll_deg: float = 0.0, lerp_rate: float = 6.0, cut: bool = false) -> void:
	var safe_pos := _clamp_cinematic_against_world(look_target, world_pos)
	_cinematic_pos = safe_pos
	_cinematic_look = look_target
	_cinematic_fov = fov_deg
	_cinematic_roll = deg_to_rad(roll_deg)
	_cinematic_lerp = lerp_rate
	if cut and _cinematic_active:
		camera.global_position = safe_pos
		camera.fov = fov_deg
		_orient_cinematic_camera(look_target, _cinematic_roll)


func end_cinematic() -> void:
	if not _cinematic_active:
		return
	_cinematic_active = false
	process_mode = Node.PROCESS_MODE_INHERIT
	camera.top_level = false
	camera.transform = Transform3D.IDENTITY
	camera.fov = config.fov_degrees if config != null else 70.0
	if is_inside_tree():
		snap_to_target()


func _clamp_cinematic_against_world(from_pos: Vector3, desired_pos: Vector3) -> Vector3:
	if not is_inside_tree() or get_world_3d() == null:
		return desired_pos
	var space := get_world_3d().direct_space_state
	if space == null:
		return desired_pos
	var query := PhysicsRayQueryParameters3D.create(from_pos, desired_pos, PhysicsLayers.WORLD)
	query.collide_with_areas = false
	var hit := space.intersect_ray(query)
	if hit.is_empty():
		return desired_pos
	var hit_pos: Vector3 = hit["position"]
	var back_dir := (from_pos - desired_pos).normalized()
	return hit_pos + back_dir * 0.35


func is_cinematic() -> bool:
	return _cinematic_active


func _tick_cinematic(delta: float) -> void:
	var w := 1.0 if _cinematic_lerp <= 0.0 else clampf(1.0 - exp(-_cinematic_lerp * delta), 0.0, 1.0)
	camera.global_position = camera.global_position.lerp(_cinematic_pos, w)
	camera.fov = lerpf(camera.fov, _cinematic_fov, w)
	_orient_cinematic_camera(_cinematic_look, _cinematic_roll)


func _orient_cinematic_camera(look_target: Vector3, roll_rad: float) -> void:
	if camera.global_position.distance_squared_to(look_target) < 0.0001:
		return
	camera.look_at(look_target, Vector3.UP)
	if absf(roll_rad) > 0.0001:
		camera.rotate_object_local(Vector3.BACK, roll_rad)


## `radians.x`: turn right (+) / left (-). `radians.y`: look down (+) / up (-).
func add_look_input(radians: Vector2) -> void:
	yaw -= radians.x
	var vertical := radians.y if config.invert_y else -radians.y
	pitch = clamp_pitch(pitch + vertical, config.pitch_min_degrees, config.pitch_max_degrees)


## Adds shake. Hits add to existing trauma; they do not reset it.
func add_trauma(amount: float) -> void:
	trauma = clampf(trauma + amount, 0.0, 1.0)


func snap_to_target() -> void:
	if target != null:
		global_position = _target_pivot_position()
	if _pitch_pivot != null:
		_apply_rotation()
	if config != null and is_inside_tree():
		_allowed_shoulder = _measure_shoulder_clearance()
		_current_shoulder = _allowed_shoulder
		if _pitch_pivot != null:
			_pitch_pivot.position.x = _current_shoulder


## Unit vector the camera looks along, flattened onto the XZ plane.
func get_forward_flat() -> Vector3:
	return Vector3(0.0, 0.0, -1.0).rotated(Vector3.UP, yaw)


## Distance from pivot to camera after collision push-in.
func get_current_distance() -> float:
	return camera.global_position.distance_to(_pitch_pivot.global_position)


## Current lateral shoulder offset in metres (pulls inward when a side wall blocks it).
func get_current_shoulder_offset() -> float:
	return _current_shoulder


func get_shoulder_pivot_position() -> Vector3:
	return _pitch_pivot.global_position


func set_mouse_sensitivity(value: float) -> void:
	config.mouse_sensitivity = maxf(value, 0.0001)


func _follow_target(delta: float) -> void:
	if target == null:
		return
	var goal := _target_pivot_position()
	var weight_xz := follow_weight(config.follow_rate_horizontal, delta)
	var weight_y := follow_weight(config.follow_rate_vertical, delta)
	var pos := global_position
	pos.x = lerpf(pos.x, goal.x, weight_xz)
	pos.z = lerpf(pos.z, goal.z, weight_xz)
	pos.y = lerpf(pos.y, goal.y, weight_y)
	global_position = pos


## Shake moves only the camera's view offset (visual), never the rig or the body.
## Decays with the (scaled) frame delta, so a hit-stop briefly freezes the pose and the
## shake then resumes; hit-stops are short and always restore time scale.
func _apply_shake(delta: float) -> void:
	if trauma <= 0.0:
		return
	trauma = maxf(trauma - config.trauma_decay * delta, 0.0)
	_shake_time += delta * 30.0
	var amount := trauma * trauma * config.shake_strength * config.shake_max_offset
	# Summed sines at unrelated rates: smooth motion, not per-frame random buzz.
	camera.h_offset = amount * sin(_shake_time * 1.7)
	camera.v_offset = amount * sin(_shake_time * 2.3)
	if trauma == 0.0:
		camera.h_offset = 0.0
		camera.v_offset = 0.0


func _target_pivot_position() -> Vector3:
	return target.get_global_transform_interpolated().origin + Vector3.UP * config.pivot_height


func _apply_rotation() -> void:
	rotation.y = yaw
	_pitch_pivot.rotation.x = pitch


func _measure_shoulder_clearance() -> float:
	if config == null or absf(config.shoulder_offset) < 0.001:
		return 0.0
	var desired := config.shoulder_offset
	var world := get_world_3d()
	if world == null:
		return desired
	var side_sign := signf(desired)
	var right := Vector3(1.0, 0.0, 0.0).rotated(Vector3.UP, yaw) * side_sign
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = _shoulder_probe
	query.transform = Transform3D(Basis.IDENTITY, global_position)
	query.motion = right * absf(desired)
	query.collision_mask = PhysicsLayers.WORLD
	var safe_fraction := world.direct_space_state.cast_motion(query)[0]
	return desired * clampf(safe_fraction, 0.0, 1.0)


func _update_shoulder_offset(delta: float) -> void:
	if absf(_allowed_shoulder) < absf(_current_shoulder):
		_current_shoulder = _allowed_shoulder # snap in immediately against walls
	else:
		_current_shoulder = lerpf(_current_shoulder, _allowed_shoulder,
				follow_weight(config.shoulder_recover_rate, delta))
	_pitch_pivot.position.x = _current_shoulder


## Frame-rate independent smoothing weight: same feel at 30 or 144 FPS.
static func follow_weight(rate: float, delta: float) -> float:
	return 1.0 - exp(-rate * delta)


static func clamp_pitch(value: float, min_degrees: float, max_degrees: float) -> float:
	return clampf(value, deg_to_rad(min_degrees), deg_to_rad(max_degrees))
