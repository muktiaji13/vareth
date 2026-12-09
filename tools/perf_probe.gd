extends SceneTree
## CPU-side performance probe for the movement prototype (headless: NO GPU numbers).
##
##   godot --headless --path . --fixed-fps 60 --script res://tools/perf_probe.gd
##
## Runs the boot scene while the player sprints, jumps and turns for 20 s of game time and
## prints node/object counts, memory and per-frame script + physics time. Headless uses a
## dummy renderer, so draw calls and frame time here say nothing about GPU cost: measure
## those on real hardware with the F3 overlay.

const SECONDS := 20


func _initialize() -> void:
	var main := load("res://scenes/boot/main.tscn").instantiate() as MainGame
	main.load_settings_on_ready = false
	main.autosave_enabled = false
	(main.get_node("Player/CameraRig") as CameraRig).capture_mouse_on_ready = false
	root.add_child(main)
	await _run(main.get_node("Player") as PlayerController)


func _run(player: PlayerController) -> void:
	await physics_frame # let the scene finish _ready before touching @onready members
	var rig := player.camera_rig
	var process_ms: Array[float] = []
	var physics_ms: Array[float] = []
	var started_usec := Time.get_ticks_usec()
	Input.action_press(&"move_forward")
	Input.action_press(&"sprint")
	for tick in Engine.physics_ticks_per_second * SECONDS:
		if tick % 90 == 0:
			Input.action_press(&"jump")
		elif tick % 90 == 5:
			Input.action_release(&"jump")
		rig.add_look_input(Vector2(0.4, 0.0)) # keep turning so the player roams
		await physics_frame
		process_ms.append(Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0)
		physics_ms.append(Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0)
	var wall_ms := (Time.get_ticks_usec() - started_usec) / 1000.0
	Input.action_release(&"move_forward")
	Input.action_release(&"sprint")
	print("PERF game_seconds=%d wall_ms=%.0f ms_per_tick_wall=%.3f" % [
			SECONDS, wall_ms, wall_ms / (Engine.physics_ticks_per_second * SECONDS)])
	print("PERF process_ms avg=%.3f max=%.3f | physics_ms avg=%.3f max=%.3f" % [
			_avg(process_ms), process_ms.max(), _avg(physics_ms), physics_ms.max()])
	print("PERF nodes=%d objects=%d static_mem_mib=%.1f orphan_nodes=%d" % [
			Performance.get_monitor(Performance.OBJECT_NODE_COUNT),
			Performance.get_monitor(Performance.OBJECT_COUNT),
			Performance.get_monitor(Performance.MEMORY_STATIC) / 1048576.0,
			Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)])
	print("PERF player_pos=%s state=%s" % [player.global_position.snappedf(0.01),
			player.state_machine.current_name])
	# Measure multi-region transitions (Eldoria -> Ashen Valley -> Eldoria).
	var main := player.get_parent() as MainGame
	if main != null:
		main.autosave_enabled = false
		var t0 := Time.get_ticks_usec()
		main.load_zone(&"ashen_valley", &"default", false)
		var load_ashen_ms := (Time.get_ticks_usec() - t0) / 1000.0
		await physics_frame
		await physics_frame
		var ashen_nodes := Performance.get_monitor(Performance.OBJECT_NODE_COUNT)
		var ashen_mem := Performance.get_monitor(Performance.MEMORY_STATIC) / 1048576.0
		var ashen_orphans := Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)
		var t_mine := Time.get_ticks_usec()
		main.load_zone(&"crystal_mine", &"default", false)
		var load_mine_ms := (Time.get_ticks_usec() - t_mine) / 1000.0
		await physics_frame
		await physics_frame
		var mine_nodes := Performance.get_monitor(Performance.OBJECT_NODE_COUNT)
		var mine_mem := Performance.get_monitor(Performance.MEMORY_STATIC) / 1048576.0
		var mine_orphans := Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)
		var t1 := Time.get_ticks_usec()
		main.load_zone(&"eldoria", &"from_ashen", false)
		var load_eldoria_ms := (Time.get_ticks_usec() - t1) / 1000.0
		await physics_frame
		await physics_frame
		var eldoria_return_orphans := int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
		print("PERF region_ashen load_ms=%.1f nodes=%d static_mem_mib=%.1f orphan_nodes=%d" % [
				load_ashen_ms, ashen_nodes, ashen_mem, ashen_orphans])
		print("PERF region_crystal_mine load_ms=%.1f nodes=%d static_mem_mib=%.1f orphan_nodes=%d" % [
				load_mine_ms, mine_nodes, mine_mem, mine_orphans])
		print("PERF region_eldoria_return load_ms=%.1f nodes=%d static_mem_mib=%.1f orphan_nodes=%d" % [
				load_eldoria_ms,
				Performance.get_monitor(Performance.OBJECT_NODE_COUNT),
				Performance.get_monitor(Performance.MEMORY_STATIC) / 1048576.0,
				eldoria_return_orphans])
		if ashen_orphans > 0 or mine_orphans > 0 or eldoria_return_orphans > 0:
			push_error("Orphan node leak detected across region transitions!")
			quit(1)
			return
	quit(0)


func _avg(values: Array[float]) -> float:
	var total := 0.0
	for value in values:
		total += value
	return total / maxf(values.size(), 1.0)
