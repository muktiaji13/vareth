extends PlayerTestCase
## Collision against world geometry: walls, slopes, stairs, and the respawn plane.


func test_sprinting_into_a_wall_is_blocked() -> void:
	var player := spawn_player(Vector3(0, 0.05, -8))
	await ticks(5)
	player.input.move_vector = Vector2(0, -1)
	player.input.sprint_held = true
	await ticks(180)
	var z := player.global_position.z
	check(z > -14.2, "does not pass through the wall (z %.2f)" % z)
	check(z < -13.5, "reaches the wall (z %.2f)" % z)


func test_walkable_slope_can_be_climbed_and_followed() -> void:
	var player := spawn_player(Vector3(20, 0.05, 1.5))
	await ticks(5)
	player.input.move_vector = Vector2(0, -1)
	await ticks(60) # about 5 m of travel: well inside the 9 m ramp
	var surface_height := -player.global_position.z * tan(deg_to_rad(25.0))
	check(player.global_position.y > 1.0, "climbed the 25 degree ramp (y %.2f)" % player.global_position.y)
	check_near(player.global_position.y, surface_height, 0.15, "stays on the ramp surface")
	check(player.is_on_floor(), "grounded on the slope")


func test_descending_a_slope_stays_grounded() -> void:
	var player := spawn_player(Vector3(20, 3.0, -7.5))
	await ticks(10)
	player.input.move_vector = Vector2(0, 1) # walk back down toward +Z
	var airborne_ticks := 0
	for i in 150:
		await tree.physics_frame
		if i > 20 and player.global_position.y > 0.3 and not player.is_on_floor():
			airborne_ticks += 1
	check(airborne_ticks <= 3, "walking down the ramp keeps the floor (%d airborne ticks)" % airborne_ticks)
	check(player.global_position.y < 0.3, "reached the bottom")


func test_steep_slope_blocks_movement() -> void:
	var player := spawn_player(Vector3(30, 0.05, 1.5))
	await ticks(5)
	player.input.move_vector = Vector2(0, -1)
	var highest := 0.0
	for i in 180:
		await tree.physics_frame
		highest = maxf(highest, player.global_position.y)
	check(highest < 0.7, "cannot climb a 55 degree ramp (highest y %.2f)" % highest)


func test_small_steps_are_climbable() -> void:
	var player := spawn_player(Vector3(40, 0.05, 1.5))
	await ticks(5)
	player.input.move_vector = Vector2(0, -1)
	var highest := 0.0
	for i in 150:
		await tree.physics_frame
		highest = maxf(highest, player.global_position.y)
	check(highest > 0.7, "climbed 0.1 m steps (highest y %.2f of 0.8 m)" % highest)


func test_falling_out_of_the_world_respawns() -> void:
	var player := spawn_player(Vector3(0, 0.05, 0))
	player.set_spawn(Transform3D(Basis.IDENTITY, Vector3(5, 0.05, 5)))
	await ticks(10)
	var respawn_count := [0]
	player.respawned.connect(func() -> void: respawn_count[0] += 1)
	player.input.move_vector = Vector2(0, -1)
	await ticks(10)
	player.global_position = Vector3(5, -31.0, 5)
	await ticks(3)
	check_eq(respawn_count[0], 1, "respawned exactly once")
	check(player.global_position.y > -1.0, "back above the floor")
	player.input.move_vector = Vector2.ZERO
	await ticks(40)
	var offset := Vector2(player.global_position.x - 5.0, player.global_position.z - 5.0).length()
	check(offset < 0.3, "back at the spawn point (offset %.2f)" % offset)
