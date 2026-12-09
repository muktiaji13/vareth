extends VarethTestCase

const CFG := PlayerMovementConfig.Gait


func test_gait_classification() -> void:
	check_eq(PlayerInput.classify_gait(1.0, false, false, 0.55), CFG.RUN, "full tilt runs")
	check_eq(PlayerInput.classify_gait(1.0, true, false, 0.55), CFG.SPRINT, "sprint held sprints")
	check_eq(PlayerInput.classify_gait(0.3, false, false, 0.55), CFG.WALK, "light stick walks")
	check_eq(PlayerInput.classify_gait(1.0, false, true, 0.55), CFG.WALK, "walk toggle walks")
	check_eq(PlayerInput.classify_gait(0.0, true, false, 0.55), CFG.RUN, "sprint without input is not sprint")
	check_eq(PlayerInput.classify_gait(0.3, true, false, 0.55), CFG.SPRINT, "sprint overrides light stick")


func test_walk_threshold_boundary() -> void:
	check_eq(PlayerInput.classify_gait(0.55, false, false, 0.55), CFG.RUN, "at threshold runs")
	check_eq(PlayerInput.classify_gait(0.549, false, false, 0.55), CFG.WALK, "just below threshold walks")


func test_wish_direction_is_camera_relative() -> void:
	# Forward input is y = -1; at yaw 0 that is -Z.
	var forward := PlayerController.compute_wish_direction(Vector2(0, -1), 0.0)
	check_near(forward.z, -1.0, 0.001, "forward at yaw 0 moves -Z")
	check_near(forward.x, 0.0, 0.001, "forward at yaw 0 has no X")
	# Turning the camera 90 degrees left (yaw +90) makes forward point to -X.
	var rotated := PlayerController.compute_wish_direction(Vector2(0, -1), PI * 0.5)
	check_near(rotated.x, -1.0, 0.001, "forward at yaw +90 moves -X")
	check_near(rotated.z, 0.0, 0.001, "forward at yaw +90 has no Z")
	var right := PlayerController.compute_wish_direction(Vector2(1, 0), 0.0)
	check_near(right.x, 1.0, 0.001, "right at yaw 0 moves +X")


func test_wish_direction_diagonal_is_normalized() -> void:
	var diagonal := PlayerController.compute_wish_direction(Vector2(1, -1), 0.3)
	check_near(diagonal.length(), 1.0, 0.001, "diagonals are not faster")
	check_eq(PlayerController.compute_wish_direction(Vector2.ZERO, 1.0), Vector3.ZERO, "no input, no direction")
	check_eq(PlayerController.compute_wish_direction(Vector2(0.00001, 0), 0.0), Vector3.ZERO, "tiny input ignored")


func test_follow_weight_is_frame_rate_independent() -> void:
	# Following a target moving at 6 m/s for 2 s: the remaining lag must be about
	# the same at 30 and 144 FPS (a fixed lerp factor would differ ~5x).
	var rate := 20.0
	var lag_30 := _simulate_lag(rate, 1.0 / 30.0)
	var lag_144 := _simulate_lag(rate, 1.0 / 144.0)
	check_near(lag_30, lag_144, 0.12, "follow lag at 30 and 144 FPS")
	check(lag_30 < 0.5 and lag_144 < 0.5, "follow lag stays small")


func test_pitch_clamp() -> void:
	check_near(CameraRig.clamp_pitch(10.0, -70.0, 40.0), deg_to_rad(40.0), 0.0001, "clamps up")
	check_near(CameraRig.clamp_pitch(-10.0, -70.0, 40.0), deg_to_rad(-70.0), 0.0001, "clamps down")
	check_near(CameraRig.clamp_pitch(0.2, -70.0, 40.0), 0.2, 0.0001, "inside range unchanged")


func _simulate_lag(rate: float, dt: float) -> float:
	var camera := 0.0
	var target := 0.0
	var steps := int(round(2.0 / dt))
	for i in steps:
		target += 6.0 * dt
		camera = lerpf(camera, target, CameraRig.follow_weight(rate, dt))
	return target - camera
