extends PlayerTestCase
## Interaction sensor and interactables, plus a smoke test of the real boot scene.

const MAIN_SCENE := preload("res://scenes/boot/main.tscn")


func _spawn_pedestal(position: Vector3, message: String) -> Interactable:
	var pedestal := PEDESTAL_SCENE.instantiate() as Interactable
	pedestal.position = position
	pedestal.message = message
	pedestal.prompt_text = "Test prompt"
	world.add_child(pedestal)
	return pedestal


func test_interaction_focus_perform_and_release() -> void:
	var pedestal := _spawn_pedestal(Vector3(0, 0, -4), "hello")
	var player := spawn_player(Vector3(0, 0.05, -2.2))
	var focus_events: Array = []
	var performed: Array = []
	player.interaction_sensor.focus_changed.connect(func(i: Interactable) -> void: focus_events.append(i))
	player.interaction_sensor.interaction_performed.connect(
			func(i: Interactable, msg: String) -> void: performed.append([i, msg]))
	await ticks(15)
	check(player.interaction_sensor.current == pedestal, "pedestal in range gains focus")

	player.input.request_interact()
	await ticks(2)
	check_eq(performed.size(), 1, "interaction performed once")
	if performed.size() == 1:
		check(performed[0][0] == pedestal and performed[0][1] == "hello", "message delivered")
	check((pedestal as Node).get("glow_on"), "pedestal toggled its glow")

	player.global_position = Vector3(0, 0.05, 10)
	player.reset_physics_interpolation()
	await ticks(15)
	check(player.interaction_sensor.current == null, "focus released when out of range")
	check(focus_events.size() >= 2 and focus_events.back() == null, "focus_changed(null) emitted")
	player.input.request_interact()
	await ticks(2)
	check_eq(performed.size(), 1, "interact does nothing with no focus")


func test_nearest_interactable_wins() -> void:
	var near := _spawn_pedestal(Vector3(1.0, 0, -1.5), "near")
	var far := _spawn_pedestal(Vector3(-1.8, 0, -1.5), "far")
	var player := spawn_player(Vector3(0, 0.05, 0))
	await ticks(15)
	check(player.interaction_sensor.current == near, "closest interactable is focused")
	check(far != null, "second interactable exists")


func test_pedestals_do_not_share_glow_state() -> void:
	var first := _spawn_pedestal(Vector3(0, 0, -4), "a")
	var second := _spawn_pedestal(Vector3(6, 0, -4), "b")
	first.interact(null)
	var first_material := first.get_node("Crystal").material_override as StandardMaterial3D
	var second_material := second.get_node("Crystal").material_override as StandardMaterial3D
	check(first_material.emission_energy_multiplier > 0.0, "first glows")
	check_near(second_material.emission_energy_multiplier, 0.0, 0.0001, "second does not glow (materials not shared)")
	check_eq(first_material.emission_enabled, second_material.emission_enabled,
			"the emission flag itself never changes at runtime (that recompiles the shader)")
	await ticks(1)


func test_main_scene_boots_and_player_settles_at_spawn() -> void:
	var main := MAIN_SCENE.instantiate() as MainGame
	main.load_settings_on_ready = false
	main.autosave_enabled = false
	(main.get_node("Player/CameraRig") as CameraRig).capture_mouse_on_ready = false
	(main.get_node("Player/PlayerInput") as PlayerInput).scripted = true
	tree.root.add_child(main)
	await ticks(90)
	var player := main.get_node("Player") as PlayerController
	var spawn := tree.get_nodes_in_group(&"player_spawn")
	check_eq(spawn.size(), 1, "arena provides exactly one player_spawn")
	check(player.is_on_floor(), "player stands on the arena floor")
	check_eq(player.state_machine.current_name, &"Idle", "player idle at spawn")
	check(player.global_position.distance_to((spawn[0] as Node3D).global_position) < 0.3,
			"player is at the spawn marker")
	check(player.camera_rig.camera.current, "gameplay camera is current")
	check(main.get_node("HUD") != null, "HUD exists")
	main.queue_free()
	await tree.process_frame
