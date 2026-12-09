extends VarethTestCase

const MOVEMENT_PATH := "res://data/player/default_movement.tres"
const CAMERA_PATH := "res://data/player/default_camera.tres"


func test_shipped_movement_config_is_valid() -> void:
	var config := load(MOVEMENT_PATH) as PlayerMovementConfig
	check(config != null, "default_movement.tres loads as PlayerMovementConfig")
	if config != null:
		check_eq(config.validate().size(), 0, "shipped movement config has no problems")


func test_shipped_camera_config_is_valid() -> void:
	var config := load(CAMERA_PATH) as CameraConfig
	check(config != null, "default_camera.tres loads as CameraConfig")
	if config != null:
		check_eq(config.validate().size(), 0, "shipped camera config has no problems")


func test_jump_velocity_reaches_configured_height() -> void:
	var config := PlayerMovementConfig.new()
	var v := config.get_jump_velocity()
	var apex := v * v / (2.0 * config.gravity)
	check_near(apex, config.jump_height, 0.0001, "v^2 / 2g equals jump_height")


func test_speed_for_gait() -> void:
	var config := PlayerMovementConfig.new()
	check_near(config.get_speed_for_gait(PlayerMovementConfig.Gait.WALK), config.walk_speed, 0.0, "walk")
	check_near(config.get_speed_for_gait(PlayerMovementConfig.Gait.RUN), config.run_speed, 0.0, "run")
	check_near(config.get_speed_for_gait(PlayerMovementConfig.Gait.SPRINT), config.sprint_speed, 0.0, "sprint")


func test_invalid_movement_config_is_rejected() -> void:
	var config := PlayerMovementConfig.new()
	config.walk_speed = 10.0
	check(config.validate().size() > 0, "walk faster than run is rejected")
	config = PlayerMovementConfig.new()
	config.gravity = 0.0
	check(config.validate().size() > 0, "zero gravity is rejected")
	config = PlayerMovementConfig.new()
	config.jump_cut_multiplier = 0.0
	check(config.validate().size() > 0, "zero jump cut is rejected")
	config = PlayerMovementConfig.new()
	config.fall_gravity_multiplier = 0.5
	check(config.validate().size() > 0, "fall multiplier below 1 is rejected")


func test_invalid_camera_config_is_rejected() -> void:
	var config := CameraConfig.new()
	config.pitch_min_degrees = 10.0
	check(config.validate().size() > 0, "inverted pitch range is rejected")
	config = CameraConfig.new()
	config.distance = 0.2
	check(config.validate().size() > 0, "distance below probe size is rejected")
	config = CameraConfig.new()
	config.start_pitch_degrees = 60.0
	check(config.validate().size() > 0, "start pitch outside range is rejected")
