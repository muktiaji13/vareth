extends PlayerTestCase
## Esc pauses the whole game; pressing it again resumes.
## The mouse release/recapture that goes with it is NOT checked: the headless display server
## ignores mouse-mode changes, so it needs a manual check (see docs/TEST_PLAN.md).

const MAIN_SCENE := preload("res://scenes/boot/main.tscn")


func after_each() -> void:
	tree.paused = false
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	await super.after_each()


func _press_pause() -> void:
	var event := InputEventAction.new()
	event.action = &"pause"
	event.pressed = true
	Input.parse_input_event(event)


func test_pause_freezes_the_game_and_resume_restores_it() -> void:
	var main := MAIN_SCENE.instantiate() as MainGame
	main.load_settings_on_ready = false
	main.autosave_enabled = false
	(main.get_node("Player/CameraRig") as CameraRig).capture_mouse_on_ready = false
	var player_input := main.get_node("Player/PlayerInput") as PlayerInput
	player_input.scripted = true
	tree.root.add_child(main)
	await ticks(60)
	var player := main.get_node("Player") as PlayerController
	var start_z := player.global_position.z
	player_input.move_vector = Vector2(0, -1)
	await ticks(20)
	var z_before := player.global_position.z
	check(z_before < start_z - 1.0, "player is walking")

	_press_pause()
	await ticks(5)
	check(tree.paused, "tree is paused")
	var z_paused := player.global_position.z
	await ticks(30)
	check_near(player.global_position.z, z_paused, 0.0001, "player does not move while paused")
	var enemies := tree.get_nodes_in_group(&"enemies")
	check(enemies.size() > 0, "enemies exist")
	check((main as MainGame).menus.pause_menu.visible, "pause menu shown")

	_press_pause()
	await ticks(5)
	check(not tree.paused, "tree resumed")
	await ticks(20)
	check(player.global_position.z < z_paused - 0.5, "player moves again")
	check(not (main as MainGame).menus.pause_menu.visible, "pause menu hidden")
	main.queue_free()
	await tree.process_frame
