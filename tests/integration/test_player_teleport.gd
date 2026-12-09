extends PlayerTestCase
## teleport_to() and respawn() must fully reset grounded/coyote/buffer state and the camera.


func test_airborne_teleport_enters_fall_immediately_and_blocks_air_jump() -> void:
	var player := spawn_player(Vector3(0, 0.05, 0))
	await ticks(20)
	check(player.is_on_floor(), "starts grounded")
	player.teleport_to(Transform3D(Basis.IDENTITY, Vector3(0, 10, 0)))
	var seen: Array = []
	player.state_machine.state_changed.connect(
			func(_p: StringName, c: StringName) -> void: seen.append(c))
	await ticks(1)
	check_eq(player.state_machine.current_name, &"Fall", "airborne right after teleport (not Idle)")
	check(not seen.has(&"Idle") and not seen.has(&"Move"), "never passes through a grounded state mid-air")
	await ticks(2)
	player.input.jump_held = true
	player.input.press_jump()
	await ticks(3)
	check(player.state_machine.current_name != &"Jump", "no free coyote jump after teleporting into the air")
	check(player.global_position.y < 10.0, "still falling")


func test_teleport_resets_coyote_and_buffers() -> void:
	var player := spawn_player(Vector3(0, 0.05, 0))
	await ticks(20)
	check(player.coyote_available, "coyote available while grounded")
	player.input.press_jump()
	check(player.input.has_pending_jump(), "jump buffered before teleport")
	player.teleport_to(Transform3D(Basis.IDENTITY, Vector3(5, 0.05, 5)))
	check(not player.coyote_available, "coyote cleared by teleport")
	check(not player.can_coyote_jump(), "cannot coyote jump right after teleport")
	check(not player.input.has_pending_jump(), "buffered jump cleared by teleport")
	check_eq(player.velocity, Vector3.ZERO, "velocity cleared")


func test_grounded_teleport_settles_to_idle() -> void:
	var player := spawn_player(Vector3(0, 0.05, 0))
	await ticks(20)
	player.teleport_to(Transform3D(Basis.IDENTITY, Vector3(5, 0.05, 5)))
	await ticks(30)
	check_eq(player.state_machine.current_name, &"Idle", "settles to Idle after a grounded teleport")
	check(player.is_on_floor(), "grounded again")
	check(player.can_coyote_jump(), "coyote works again once grounded")


func test_teleport_snaps_camera_to_the_new_pivot() -> void:
	var player := spawn_player(Vector3(0, 0.05, 0))
	await ticks(20)
	player.teleport_to(Transform3D(Basis.IDENTITY, Vector3(40, 0.05, 40)))
	var pivot := Vector3(40, 0.05 + player.camera_rig.config.pivot_height, 40)
	check(player.camera_rig.global_position.distance_to(pivot) < 0.01, "camera rig snaps instantly")


func test_respawn_returns_to_spawn_in_fall_then_idle() -> void:
	var player := spawn_player(Vector3(0, 0.05, 0))
	player.set_spawn(Transform3D(Basis.IDENTITY, Vector3(5, 3.0, 5)))
	await ticks(60)
	var respawns := [0]
	player.respawned.connect(func() -> void: respawns[0] += 1)
	player.respawn()
	check_eq(respawns[0], 1, "respawned signal")
	await ticks(1)
	check_eq(player.state_machine.current_name, &"Fall", "respawn above ground starts in Fall")
	await ticks(60)
	check_eq(player.state_machine.current_name, &"Idle", "lands and idles after respawn")
	check(Vector2(player.global_position.x - 5.0, player.global_position.z - 5.0).length() < 0.2,
			"at the spawn point")
