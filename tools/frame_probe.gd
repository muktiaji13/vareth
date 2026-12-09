extends Node
## Real-time frame-spike probe: plays a scripted fight and logs every frame slower than
## SPIKE_MS together with the combat events around it.
##
##   xvfb-run -a godot --path . --rendering-driver opengl3 res://tools/frame_probe.tscn -- [nostop] [noflash]
##
## Run on the machine that stutters. Under software rendering (xvfb) only CPU-side costs
## such as shader compilation show up; GPU-bound stalls will not.

var SPIKE_MS := 33.0

var _player: PlayerController
var _tick := 0
var _last_usec := 0
var _events: Array[String] = []
var _dead_tick := -1
var _frame := 0
var _slow_since_usec := -1


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	if "strict" in args:
		SPIKE_MS = 6.0
	for arg in args:
		if arg.begins_with("spike="):
			SPIKE_MS = float(arg.get_slice("=", 1))
	var main: Node = load("res://scenes/boot/main.tscn").instantiate()
	(main.get_node("Player/CameraRig") as CameraRig).capture_mouse_on_ready = false
	(main.get_node("Player/PlayerInput") as PlayerInput).scripted = true
	if "nostop" in args:
		(main.get_node("Player/CombatFeedback") as CombatFeedback).enabled = false
		print("PROBE: hit-stop and shake disabled")
	add_child(main)
	await get_tree().process_frame
	_player = main.get_node("Player")
	_player.teleport_to(Transform3D(Basis.IDENTITY, Vector3(-14, 0.05, 16.5)))
	_player.snap_facing(Vector3.BACK)
	_player.camera_rig.yaw = PI
	_player.camera_rig.pitch = deg_to_rad(-18)
	_player.hit_landed.connect(func(_h: Hurtbox, info: DamageInfo) -> void:
		_events.append("hit(%d)" % info.amount))
	for enemy: EnemyController in get_tree().get_nodes_in_group(&"enemies"):
		enemy.died.connect(func(_e: EnemyController) -> void:
			_events.append("DIED")
			_dead_tick = _tick)
		if "noflash" in args:
			enemy.flash_enabled = false
			print("PROBE: enemy flash disabled")
	_last_usec = Time.get_ticks_usec()


func _process(_delta: float) -> void:
	if _player == null:
		return
	_frame += 1
	var now := Time.get_ticks_usec()
	var frame_ms := (now - _last_usec) / 1000.0
	_last_usec = now
	if Engine.time_scale < 1.0 and _slow_since_usec < 0:
		_slow_since_usec = now
	elif Engine.time_scale >= 1.0 and _slow_since_usec >= 0:
		print("HITSTOP lasted %.0f ms (wall clock)" % ((now - _slow_since_usec) / 1000.0))
		_slow_since_usec = -1
	if frame_ms > SPIKE_MS and _frame > 5:
		print("SPIKE frame=%d %.0f ms scale=%.2f events=%s" % [_frame, frame_ms, Engine.time_scale, str(_events)])
	if not _events.is_empty() and frame_ms <= SPIKE_MS:
		print("event frame=%d %.1f ms events=%s" % [_frame, frame_ms, str(_events)])
	_events.clear()


func _physics_process(_delta: float) -> void:
	if _player == null:
		return
	_tick += 1
	if _tick > 60 and _tick % 24 == 0 and _dead_tick < 0:
		_player.input.press_combat(&"attack_light")
	if _dead_tick >= 0 and _tick > _dead_tick + 120:
		print("PROBE done: frames=%d" % _frame)
		get_tree().quit()
	if _tick > 3000:
		print("PROBE timeout")
		get_tree().quit()
