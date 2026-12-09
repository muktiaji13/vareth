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
	camera.fov = config.fov_degrees
	pitch = deg_to_rad(config.start_pitch_degrees)
	camera.make_current()
	if capture_mouse_on_ready:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	snap_to_target()
	_apply_rotation()


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		# screen_relative is unscaled by stretch settings, so sensitivity is window-independent.
		var motion := (event as InputEventMouseMotion).screen_relative
		add_look_input(motion * config.mouse_sensitivity)
	elif event.is_action_pressed(&"pause"):
		# Temporary until the pause menu exists: Esc releases the mouse.
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	elif event is InputEventMouseButton and event.pressed \
			and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _process(delta: float) -> void:
	var stick := Input.get_vector(&"look_left", &"look_right", &"look_up", &"look_down")
	if stick != Vector2.ZERO:
		add_look_input(stick * config.stick_sensitivity * delta)
	_follow_target(delta)
	_apply_rotation()
	_apply_shake(delta)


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


## Distance from pivot to camera after collision push-in.
func get_current_distance() -> float:
	return camera.global_position.distance_to(_pitch_pivot.global_position)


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


## Frame-rate independent smoothing weight: same feel at 30 or 144 FPS.
static func follow_weight(rate: float, delta: float) -> float:
	return 1.0 - exp(-rate * delta)


static func clamp_pitch(value: float, min_degrees: float, max_degrees: float) -> float:
	return clampf(value, deg_to_rad(min_degrees), deg_to_rad(max_degrees))
