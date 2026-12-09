class_name PlayerController
extends CharacterBody3D
## Third-person player body. Owns shared movement helpers; per-state rules live in
## scripts/player/states/. Tuning comes from PlayerMovementConfig (no magic numbers here).
## Origin is at the player's feet. The model faces -Z at yaw 0.

signal jumped
signal landed(impact_speed: float, is_hard: bool)
signal respawned

@export var movement: PlayerMovementConfig
## Falling below this world Y teleports the player back to the spawn point.
@export var respawn_height := -30.0

## Camera-relative desired move direction on the XZ plane (unit length or zero).
var wish_direction := Vector3.ZERO
var coyote_available := false
var time_since_grounded := 0.0
## Vertical speed recorded just before the last move_and_slide (used for landing impact).
var last_vertical_speed := 0.0
## Scales ground speed; hard landings lower it.
var movement_multiplier := 1.0
var spawn_transform := Transform3D.IDENTITY

## True after a teleport until the next move_and_slide: is_on_floor() describes the old position.
var _floor_state_stale := false

@onready var input: PlayerInput = $PlayerInput
@onready var state_machine: PlayerStateMachine = $StateMachine
@onready var model: Node3D = $Model
@onready var camera_rig: CameraRig = $CameraRig
@onready var interaction_sensor: InteractionSensor = $InteractionSensor


func _ready() -> void:
	if movement == null:
		push_warning("PlayerController: no PlayerMovementConfig assigned, using defaults")
		movement = PlayerMovementConfig.new()
	var problems := movement.validate()
	if not problems.is_empty():
		for problem in problems:
			push_error("PlayerMovementConfig: " + problem)
		movement = PlayerMovementConfig.new()

	collision_layer = PhysicsLayers.PLAYER
	collision_mask = PhysicsLayers.WORLD
	floor_snap_length = movement.floor_snap_length
	floor_max_angle = deg_to_rad(movement.floor_max_angle_degrees)
	floor_stop_on_slope = true
	floor_constant_speed = true
	floor_block_on_wall = true

	spawn_transform = global_transform
	input.configure(movement.jump_buffer_time)
	input.interact_requested.connect(_on_interact_requested)
	interaction_sensor.setup(self)
	state_machine.setup(self)
	state_machine.start(&"Fall") # settles into Idle/Move on the first grounded tick


func _physics_process(delta: float) -> void:
	if global_position.y < respawn_height:
		respawn()
	input.poll(delta)
	_update_grounded(delta)
	wish_direction = compute_wish_direction(input.move_vector, camera_rig.yaw)
	state_machine.physics_update(delta)
	last_vertical_speed = velocity.y
	move_and_slide()
	_floor_state_stale = false
	_update_facing(delta)


# --- Helpers used by states -------------------------------------------------

## Floor contact that states should trust. Unlike is_on_floor(), it is false right after a
## teleport, when the engine's floor flag still describes the previous position.
func is_grounded() -> bool:
	return is_on_floor() and not _floor_state_stale


func has_move_input() -> bool:
	return wish_direction != Vector3.ZERO


func get_gait_speed() -> float:
	return movement.get_speed_for_gait(input.get_gait(movement)) * movement_multiplier


## A fresh (buffered) press, or the button still held while grounded (hold-to-hop).
func try_consume_jump() -> bool:
	if input.consume_jump():
		return true
	return movement.auto_jump_when_held and input.jump_held and is_grounded()


func can_coyote_jump() -> bool:
	return coyote_available and time_since_grounded <= movement.coyote_time


func accelerate_ground(direction: Vector3, speed: float, delta: float) -> void:
	var rate := movement.ground_acceleration if direction != Vector3.ZERO \
			else movement.ground_deceleration
	_accelerate_horizontal(direction * speed, rate, delta)


func accelerate_air(direction: Vector3, speed: float, delta: float) -> void:
	var rate := movement.air_acceleration if direction != Vector3.ZERO \
			else movement.air_deceleration
	_accelerate_horizontal(direction * speed, rate, delta)


func apply_gravity(delta: float) -> void:
	if is_grounded() and velocity.y <= 0.0:
		velocity.y = 0.0
		return
	var gravity_scale := movement.fall_gravity_multiplier if velocity.y < 0.0 else 1.0
	velocity.y = maxf(velocity.y - movement.gravity * gravity_scale * delta,
			-movement.terminal_speed)


# --- World interaction ------------------------------------------------------

## Sets the point respawns return to and moves the player there.
func set_spawn(spawn: Transform3D) -> void:
	spawn_transform = spawn
	teleport_to(spawn)


func teleport_to(destination: Transform3D) -> void:
	global_transform = destination
	velocity = Vector3.ZERO
	last_vertical_speed = 0.0
	coyote_available = false
	time_since_grounded = INF
	_floor_state_stale = true
	reset_physics_interpolation()
	camera_rig.snap_to_target()
	input.clear_buffers()
	state_machine.transition_to(&"Fall")


func respawn() -> void:
	teleport_to(spawn_transform)
	respawned.emit()


## Camera-relative direction on the XZ plane. `move_vector.y` > 0 means backwards.
static func compute_wish_direction(move_vector: Vector2, yaw: float) -> Vector3:
	var direction := Vector3(move_vector.x, 0.0, move_vector.y).rotated(Vector3.UP, yaw)
	if direction.length_squared() < 0.0001:
		return Vector3.ZERO
	return direction.normalized()


# --- Internals --------------------------------------------------------------

func _accelerate_horizontal(target_velocity: Vector3, rate: float, delta: float) -> void:
	var horizontal := Vector3(velocity.x, 0.0, velocity.z)
	horizontal = horizontal.move_toward(target_velocity, rate * delta)
	velocity.x = horizontal.x
	velocity.z = horizontal.z


func _update_grounded(delta: float) -> void:
	if is_grounded() and velocity.y <= 0.01:
		time_since_grounded = 0.0
		coyote_available = true
	else:
		time_since_grounded += delta


func _update_facing(delta: float) -> void:
	if wish_direction == Vector3.ZERO:
		return
	var target_yaw := atan2(-wish_direction.x, -wish_direction.z)
	var weight := 1.0 - exp(-movement.turn_rate * delta)
	model.rotation.y = lerp_angle(model.rotation.y, target_yaw, weight)


func _on_interact_requested() -> void:
	interaction_sensor.try_interact()
