extends SceneTree
## Frame-rate independence probe. Runs the real boot scene with real input actions for 2 s of
## game time and prints where the player and camera end up.
##
##   godot --headless --path . --fixed-fps 30  --script res://tools/rate_probe.gd
##   godot --headless --path . --fixed-fps 144 --script res://tools/rate_probe.gd
##
## Simulation lives in _physics_process, so player positions must match across frame rates.
## The camera follows in _process and may differ by its (small) smoothing lag.


func _initialize() -> void:
	var main: Node = load("res://scenes/boot/main.tscn").instantiate()
	(main.get_node("Player/CameraRig") as CameraRig).capture_mouse_on_ready = false
	root.add_child(main)
	await _run(main.get_node("Player") as PlayerController)


func _run(player: PlayerController) -> void:
	var ticks_per_second := Engine.physics_ticks_per_second
	for i in ticks_per_second / 2: # settle on the ground first
		await physics_frame
	Input.action_press(&"move_forward")
	Input.action_press(&"sprint")
	for i in ticks_per_second * 2:
		await physics_frame
	Input.action_release(&"move_forward")
	Input.action_release(&"sprint")
	var camera_pivot := player.camera_rig.global_position
	print("RATE fps=%s player=%s camera_pivot=%s state=%s" % [
			Engine.max_fps if Engine.max_fps > 0 else "fixed",
			player.global_position.snappedf(0.001), camera_pivot.snappedf(0.001),
			player.state_machine.current_name])
	quit(0)
