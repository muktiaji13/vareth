extends PlayerTestCase
## Third-person camera: collision push-in, follow, look limits, orientation.


func test_camera_keeps_full_distance_in_open_space() -> void:
	var player := spawn_player(Vector3(0, 0.05, 5))
	await ticks(30)
	check_near(player.camera_rig.get_current_distance(), player.camera_rig.config.distance, 0.05,
			"camera sits at full distance in the open")


func test_camera_pushes_in_against_a_wall_behind_it() -> void:
	# Wall south face is at z = -14.5. Looking toward +Z puts the camera on the wall side.
	var player := spawn_player(Vector3(0, 0.05, -12.0))
	player.camera_rig.yaw = PI
	await ticks(30)
	var rig := player.camera_rig
	var distance := rig.get_current_distance()
	check(distance < rig.config.distance - 0.5, "camera pulled in (distance %.2f)" % distance)
	var camera_z := rig.camera.global_position.z
	check(camera_z > -14.5, "camera is not inside the wall (z %.2f)" % camera_z)
	check(camera_z - (-14.5) > 0.05, "camera keeps a margin from the wall (%.2f m)" % (camera_z + 14.5))


func test_camera_recovers_after_leaving_the_wall() -> void:
	var player := spawn_player(Vector3(0, 0.05, -12.0))
	player.camera_rig.yaw = PI
	await ticks(20)
	player.global_position = Vector3(0, 0.05, 6.0)
	player.reset_physics_interpolation()
	player.camera_rig.snap_to_target()
	await ticks(30)
	check_near(player.camera_rig.get_current_distance(), player.camera_rig.config.distance, 0.1,
			"camera returns to full distance")


func test_camera_looks_over_right_shoulder_with_character_left_of_crosshair() -> void:
	var player := spawn_player(Vector3(0, 0.05, 5))
	await ticks(30)
	var rig := player.camera_rig
	var camera := rig.camera
	var shoulder_pivot := rig.get_shoulder_pivot_position()
	var player_pivot := player.global_position + Vector3.UP * rig.config.pivot_height
	var to_shoulder := (shoulder_pivot - camera.global_position).normalized()
	var forward := -camera.global_transform.basis.z
	check(forward.dot(to_shoulder) > 0.99,
			"camera looks straight through the shoulder aim pivot (dot %.3f)" % forward.dot(to_shoulder))
	check(camera.global_position.z > player_pivot.z, "camera starts behind the player (+Z)")
	check(camera.current, "camera is the current camera")
	var player_in_cam := camera.to_local(player_pivot)
	check(player_in_cam.x < -0.5,
			"player body sits clearly left of the center '+' crosshair (local x = %.2f)" % player_in_cam.x)


func test_camera_shoulder_offset_pulls_in_against_right_wall() -> void:
	# North wall south face is at z = -14.5. Standing at z = -14.0 facing west (yaw = PI/2)
	# places the wall directly to the player's right shoulder (-Z), so the offset must pull in.
	var player := spawn_player(Vector3(0.0, 0.05, -14.0))
	player.camera_rig.yaw = PI * 0.5
	await ticks(15)
	var rig := player.camera_rig
	check(rig.get_current_shoulder_offset() < rig.config.shoulder_offset - 0.3,
			"shoulder offset pulled inward against right wall (%.2f vs %.2f)" % [
				rig.get_current_shoulder_offset(), rig.config.shoulder_offset])
	check(rig.get_shoulder_pivot_position().z > -14.45,
			"shoulder pivot stayed outside the wall (z = %.2f)" % rig.get_shoulder_pivot_position().z)

	# Facing EAST (yaw = -PI/2) puts the wall on the player's LEFT, so the right shoulder recovers!
	rig.yaw = -PI * 0.5
	await ticks(30)
	check_near(rig.get_current_shoulder_offset(), rig.config.shoulder_offset, 0.08,
			"shoulder offset recovers to full width when wall is on the left")

	# snap_to_target() immediately aligns rig rotation to yaw (no 1-frame stale yaw on teleport).
	rig.yaw = 1.2
	rig.snap_to_target()
	check_near(rig.rotation.y, 1.2, 0.0001, "snap_to_target aligns rig rotation immediately")


func test_over_the_shoulder_crosshair_converges_spell_aim_on_center_target() -> void:
	var player := spawn_player(Vector3(0.0, 0.05, 5.0))
	player.camera_rig.yaw = 0.0
	player.camera_rig.pitch = 0.0
	player.camera_rig.snap_to_target()
	await ticks(10)
	# Place a SpellReceptor directly along the camera's center '+' ray (offset +0.85 on X!).
	var cam := player.camera_rig.camera
	var target_pos := cam.global_position + (-cam.global_transform.basis.z) * 10.0
	var receptor := SpellReceptor.new()
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(1.2, 1.2, 1.2)
	cs.shape = box
	receptor.add_child(cs)
	receptor.position = target_pos
	world.add_child(receptor)
	await ticks(3)
	var origin := player.global_position + Vector3.UP * player.magic.cast_origin_height
	var aim_dir := player.spell_caster.compute_aim_direction(origin)
	var expected_dir := (target_pos - origin).normalized()
	check(aim_dir.dot(expected_dir) > 0.99,
			"over-the-shoulder '+' ray converges spell aim onto SpellReceptor (dot %.3f)" % aim_dir.dot(expected_dir))


func test_look_input_directions_and_pitch_limits() -> void:
	var player := spawn_player(Vector3(0, 0.05, 5))
	await ticks(2)
	var rig := player.camera_rig
	var start_yaw := rig.yaw
	rig.add_look_input(Vector2(0.1, 0.0))
	check_near(rig.yaw, start_yaw - 0.1, 0.0001, "mouse right turns the view right (yaw decreases)")
	rig.add_look_input(Vector2(0.0, 1000.0))
	check_near(rig.pitch, deg_to_rad(rig.config.pitch_min_degrees), 0.0001, "pitch clamped looking down")
	rig.add_look_input(Vector2(0.0, -1000.0))
	check_near(rig.pitch, deg_to_rad(rig.config.pitch_max_degrees), 0.0001, "pitch clamped looking up")
	rig.config.invert_y = true
	rig.add_look_input(Vector2(0.0, 1000.0))
	check_near(rig.pitch, deg_to_rad(rig.config.pitch_max_degrees), 0.0001, "invert_y flips vertical look")
	rig.config.invert_y = false


func test_camera_follows_a_sprinting_player_and_settles() -> void:
	var player := spawn_player(Vector3(0, 0.05, 10))
	await ticks(10)
	player.input.move_vector = Vector2(0, -1)
	player.input.sprint_held = true
	var max_lag := 0.0
	for i in 60:
		await tree.physics_frame
		await tree.process_frame
		var pivot := player.global_position + Vector3.UP * player.camera_rig.config.pivot_height
		max_lag = maxf(max_lag, Vector2(pivot.x - player.camera_rig.global_position.x,
				pivot.z - player.camera_rig.global_position.z).length())
	check(max_lag < 1.0, "camera lag while sprinting stays under 1 m (%.2f)" % max_lag)
	player.input.move_vector = Vector2.ZERO
	await ticks(60)
	var pivot_now := player.global_position + Vector3.UP * player.camera_rig.config.pivot_height
	check(pivot_now.distance_to(player.camera_rig.global_position) < 0.05, "camera settles on the pivot")


func test_camera_does_not_inherit_player_rotation() -> void:
	var player := spawn_player(Vector3(0, 0.05, 5))
	await ticks(5)
	var yaw_before := player.camera_rig.global_rotation.y
	player.rotate_y(1.0)
	await ticks(3)
	check_near(player.camera_rig.global_rotation.y, yaw_before, 0.0001, "camera rig is independent of body rotation")
