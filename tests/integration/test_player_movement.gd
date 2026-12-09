extends PlayerTestCase
## Ground locomotion: landing, gaits, acceleration, stopping, camera-relative direction, facing.

const GAIT := PlayerMovementConfig.Gait


func test_player_lands_and_stands_still() -> void:
	var player := spawn_player(Vector3(0, 3.0, 0))
	var landed := await wait_until(func() -> bool: return player.is_on_floor(), 120)
	check(landed, "player reaches the floor")
	await ticks(40)
	check_eq(player.state_machine.current_name, &"Idle", "settles into Idle")
	check_near(player.global_position.y, 0.0, 0.05, "rests on the ground surface")
	check(player.velocity.length() < 0.05, "no residual velocity at rest")


func test_gait_speeds_reach_configured_values() -> void:
	var cases := [
		{"name": "walk", "walk": true, "sprint": false, "speed": 2.2},
		{"name": "run", "walk": false, "sprint": false, "speed": 5.0},
		{"name": "sprint", "walk": false, "sprint": true, "speed": 8.0},
	]
	for entry: Dictionary in cases:
		var player := spawn_player(Vector3(0, 0.05, 0))
		await ticks(5)
		player.input.move_vector = Vector2(0, -1)
		player.input.walk_toggled = entry["walk"]
		player.input.sprint_held = entry["sprint"]
		await ticks(60)
		check_near(horizontal_speed(player), entry["speed"], 0.05, "%s speed" % entry["name"])
		check_eq(player.state_machine.current_name, &"Move", "%s uses Move state" % entry["name"])
		check(player.velocity.z < 0.0, "%s moves toward -Z" % entry["name"])
		player.queue_free()
		await tree.physics_frame


func test_acceleration_is_responsive_but_not_instant() -> void:
	var player := spawn_player(Vector3(0, 0.05, 0))
	await ticks(5)
	player.input.move_vector = Vector2(0, -1)
	await ticks(2)
	var early := horizontal_speed(player)
	check(early > 1.0, "responds within two ticks (speed %.2f)" % early)
	check(early < player.movement.run_speed, "does not snap to full speed")
	await ticks(12)
	check_near(horizontal_speed(player), player.movement.run_speed, 0.05, "full run speed within 0.2 s")


func test_stops_quickly_without_sliding() -> void:
	var player := spawn_player(Vector3(0, 0.05, 0))
	await ticks(5)
	player.input.move_vector = Vector2(0, -1)
	await ticks(60)
	var release_z := player.global_position.z
	player.input.move_vector = Vector2.ZERO
	await ticks(18)
	check(horizontal_speed(player) < 0.05, "stopped within 0.3 s")
	var stop_distance := release_z - player.global_position.z
	check(stop_distance < 0.5, "stop distance %.2f m is small" % stop_distance)
	check_eq(player.state_machine.current_name, &"Idle", "returns to Idle")


func test_movement_is_camera_relative() -> void:
	var player := spawn_player(Vector3(0, 0.05, 0))
	await ticks(5)
	player.camera_rig.yaw = PI * 0.5 # camera turned left: "forward" is now -X
	player.input.move_vector = Vector2(0, -1)
	await ticks(60)
	check(player.velocity.x < -4.0, "forward follows camera yaw (vx %.2f)" % player.velocity.x)
	check(absf(player.velocity.z) < 0.1, "no sideways drift (vz %.2f)" % player.velocity.z)


func test_diagonal_input_is_not_faster() -> void:
	var player := spawn_player(Vector3(0, 0.05, 0))
	await ticks(5)
	player.input.move_vector = Vector2(1, -1).normalized()
	await ticks(60)
	check_near(horizontal_speed(player), player.movement.run_speed, 0.05, "diagonal run speed")


func test_model_turns_toward_movement() -> void:
	var player := spawn_player(Vector3(0, 0.05, 0))
	await ticks(5)
	player.input.move_vector = Vector2(1, 0) # +X
	await ticks(45)
	check_near(wrapf(player.model.rotation.y, -PI, PI), -PI * 0.5, 0.1, "model faces +X")


func test_real_input_actions_drive_the_player() -> void:
	var player := spawn_player(Vector3(0, 0.05, 0), false)
	await ticks(5)
	Input.action_press(&"move_forward")
	await ticks(45)
	check(player.velocity.z < -4.5, "move_forward action moves the player (vz %.2f)" % player.velocity.z)
	Input.action_press(&"sprint")
	await ticks(45)
	check_near(horizontal_speed(player), player.movement.sprint_speed, 0.1, "sprint action sprints")
	Input.action_release(&"sprint")
	Input.action_release(&"move_forward")
	await ticks(30)
	check(horizontal_speed(player) < 0.05, "releasing actions stops the player")
	Input.action_press(&"jump")
	await ticks(3)
	Input.action_release(&"jump")
	check(player.global_position.y > 0.1 or player.state_machine.current_name == &"Jump",
			"jump action makes the player leave the ground")
