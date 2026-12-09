extends PlayerTestCase
## Jump, fall and land behaviour including forgiveness windows.


func _track_states(player: PlayerController) -> Array:
	var visited: Array = []
	player.state_machine.state_changed.connect(
			func(_previous: StringName, current: StringName) -> void: visited.append(current))
	return visited


func test_jump_reaches_configured_height_and_lands() -> void:
	var player := spawn_player(Vector3(0, 0.05, 0))
	await ticks(10)
	var visited := _track_states(player)
	var landings: Array = []
	player.landed.connect(func(impact: float, hard: bool) -> void: landings.append([impact, hard]))
	var base_y := player.global_position.y
	release_jump_when_falling(player)
	player.input.jump_held = true
	player.input.press_jump()
	var apex := base_y
	for i in 60:
		await tree.physics_frame
		apex = maxf(apex, player.global_position.y)
	var height := apex - base_y
	check_near(height, player.movement.jump_height, 0.12, "jump apex height")
	check(visited.has(&"Jump") and visited.has(&"Fall") and visited.has(&"Land"),
			"visits Jump, Fall, Land (got %s)" % str(visited))
	check_eq(player.state_machine.current_name, &"Idle", "ends in Idle")
	check_eq(landings.size(), 1, "landed signal fired once")
	if landings.size() == 1:
		check(not landings[0][1], "a 1.5 m jump is a soft landing")
	check_near(player.global_position.y, base_y, 0.06, "returns to ground level")


func test_releasing_jump_early_makes_a_short_hop() -> void:
	var player := spawn_player(Vector3(0, 0.05, 0))
	await ticks(10)
	var base_y := player.global_position.y
	player.input.jump_held = true
	player.input.press_jump()
	await ticks(3)
	player.input.jump_held = false
	var apex := base_y
	for i in 60:
		await tree.physics_frame
		apex = maxf(apex, player.global_position.y)
	var height := apex - base_y
	check(height < player.movement.jump_height * 0.65, "short hop is lower (%.2f m)" % height)
	check(height > 0.2, "short hop still leaves the ground (%.2f m)" % height)


func test_jump_clears_one_metre_block_but_not_two() -> void:
	for case_data: Array in [[Vector3(-20, 0.05, -26.8), 1.0], [Vector3(-26, 0.05, -26.8), 0.0]]:
		var player := spawn_player(case_data[0])
		await ticks(10)
		player.input.move_vector = Vector2(0, -1)
		release_jump_when_falling(player)
		player.input.jump_held = true
		player.input.press_jump()
		await ticks(40) # after the jump, before walking off the far side of the block
		check_near(player.global_position.y, case_data[1], 0.1,
				"height after jumping at a block (expected %.1f)" % case_data[1])
		player.queue_free()
		await tree.physics_frame


func test_coyote_jump_is_allowed_just_after_leaving_a_ledge() -> void:
	var player := spawn_player(Vector3(-31.0, 3.05, 0))
	await ticks(10)
	player.input.move_vector = Vector2(1, 0) # toward the ledge edge at x = -30
	var left_ledge := await wait_until(func() -> bool: return not player.is_on_floor(), 120)
	check(left_ledge, "player walks off the ledge")
	await ticks(2)
	player.input.press_jump()
	player.input.jump_held = true
	await ticks(3)
	check_eq(player.state_machine.current_name, &"Jump", "jump just after the edge succeeds")


func test_late_jump_after_leaving_a_ledge_is_rejected() -> void:
	var player := spawn_player(Vector3(-31.0, 3.05, 0))
	await ticks(10)
	player.input.move_vector = Vector2(1, 0)
	await wait_until(func() -> bool: return not player.is_on_floor(), 120)
	await ticks(12) # 0.2 s: past the 0.1 s coyote window
	player.input.press_jump()
	player.input.jump_held = true
	await ticks(3)
	check(player.state_machine.current_name != &"Jump", "no mid-air jump after coyote time")
	check_eq(player.state_machine.current_name, &"Fall", "still falling")


func test_no_double_jump_after_a_real_jump() -> void:
	var player := spawn_player(Vector3(0, 0.05, 0))
	await ticks(10)
	player.input.jump_held = true
	player.input.press_jump()
	await ticks(8)
	var vy_before := player.velocity.y
	player.input.press_jump()
	await ticks(3)
	check(player.velocity.y < vy_before, "pressing jump in the air does not add upward speed")


func test_jump_pressed_just_before_landing_fires_on_landing() -> void:
	var player := spawn_player(Vector3(0, 1.0, 0))
	var pressed := false
	var visited := _track_states(player)
	player.input.jump_held = true
	for i in 120:
		await tree.physics_frame
		if not pressed and player.global_position.y < 0.35 and player.velocity.y < 0.0:
			player.input.press_jump()
			pressed = true
		if pressed and i > 40:
			break
	check(pressed, "reached the pre-landing window")
	await ticks(12)
	var jumps := visited.count(&"Jump")
	check_eq(jumps, 1, "buffered jump fired on landing (states %s)" % str(visited))


func test_terminal_fall_does_not_tunnel_and_lands_hard() -> void:
	var player := spawn_player(Vector3(0, 80.0, 0))
	var landings: Array = []
	player.landed.connect(func(impact: float, hard: bool) -> void: landings.append([impact, hard]))
	var lowest := player.global_position.y
	var max_fall_speed := 0.0
	for i in 400:
		await tree.physics_frame
		lowest = minf(lowest, player.global_position.y)
		max_fall_speed = maxf(max_fall_speed, -player.velocity.y)
	check(lowest > -0.05, "never sinks below the floor (lowest y %.3f)" % lowest)
	check_near(max_fall_speed, player.movement.terminal_speed, 0.01, "fall speed is capped")
	check_eq(landings.size(), 1, "one landing")
	if landings.size() == 1:
		check(landings[0][1], "terminal-speed landing is hard")
	check_eq(player.state_machine.current_name, &"Idle", "recovers to Idle")


func test_hard_landing_blocks_jump_until_recovered() -> void:
	var player := spawn_player(Vector3(0, 12.0, 0)) # ~15 m/s impact: hard
	var hard := [false]
	player.landed.connect(func(_impact: float, is_hard: bool) -> void: hard[0] = is_hard)
	await wait_until(func() -> bool: return player.state_machine.current_name == &"Land", 200)
	check(hard[0], "12 m drop is a hard landing")
	player.input.jump_held = true
	player.input.press_jump()
	await ticks(3)
	check_eq(player.state_machine.current_name, &"Land", "jump ignored during hard recovery")
	player.input.jump_held = false # let go: the buffered press has expired, so no hop follows
	await ticks(30)
	check_eq(player.state_machine.current_name, &"Idle", "recovery ends")


func _count_jumps(player: PlayerController) -> Array:
	var jumps := [0]
	player.jumped.connect(func() -> void: jumps[0] += 1)
	return jumps


func test_holding_jump_hops_repeatedly_on_landing() -> void:
	var player := spawn_player(Vector3(0, 0.05, 0))
	await ticks(10)
	var jumps := _count_jumps(player)
	player.input.jump_held = true # held only: no fresh press events
	var apex_heights: Array[float] = []
	var apex := 0.0
	for i in 240: # 4 s
		await tree.physics_frame
		apex = maxf(apex, player.global_position.y)
		if player.state_machine.current_name == &"Land":
			apex_heights.append(apex)
			apex = 0.0
	check(jumps[0] >= 4, "holding jump keeps hopping (%d jumps in 4 s)" % jumps[0])
	for height in apex_heights:
		check(height > 1.3, "every held hop reaches full height (%.2f m)" % height)


func test_releasing_jump_stops_hopping_after_landing() -> void:
	var player := spawn_player(Vector3(0, 0.05, 0))
	await ticks(10)
	var jumps := _count_jumps(player)
	player.input.jump_held = true
	await ticks(10) # first jump started, still ascending
	check_eq(jumps[0], 1, "first jump started")
	player.input.jump_held = false
	await ticks(120)
	check_eq(jumps[0], 1, "no further jump once released")
	check_eq(player.state_machine.current_name, &"Idle", "stands still after landing")


func test_auto_jump_when_held_can_be_disabled() -> void:
	var player := spawn_player(Vector3(0, 0.05, 0))
	player.movement = player.movement.duplicate()
	player.movement.auto_jump_when_held = false
	await ticks(10)
	var jumps := _count_jumps(player)
	player.input.jump_held = true
	player.input.press_jump()
	await ticks(150)
	check_eq(jumps[0], 1, "with auto jump off a held button jumps only once")


func test_held_jump_waits_out_a_hard_landing_then_hops() -> void:
	var player := spawn_player(Vector3(0, 12.0, 0))
	var jumps := _count_jumps(player)
	player.input.jump_held = true
	await wait_until(func() -> bool: return player.state_machine.current_name == &"Land", 200)
	check_eq(jumps[0], 0, "no jump during the fall or hard-landing recovery")
	await ticks(3)
	check_eq(player.state_machine.current_name, &"Land", "still recovering")
	await ticks(30)
	check(jumps[0] >= 1, "hops again once recovered")
