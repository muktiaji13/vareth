extends Node3D
## Does toggling StandardMaterial3D.emission_enabled at runtime hitch? Compares two ways of
## flashing a mesh and prints the frame time right after each change.
##
##   xvfb-run -a godot --path . --rendering-driver opengl3 --resolution 320x180 res://tools/material_toggle_probe.tscn -- toggle
##   xvfb-run -a godot --path . --rendering-driver opengl3 --resolution 320x180 res://tools/material_toggle_probe.tscn -- constant
##
## `toggle`   flips emission_enabled on and off (what the enemy flash used to do).
## `constant` keeps emission_enabled on and only changes emission_energy_multiplier.

var _material := StandardMaterial3D.new()
var _mode := "toggle"
var _frame := 0
var _last_usec := 0
var _log: Array[String] = []


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	if "constant" in args:
		_mode = "constant"
	var camera := Camera3D.new()
	camera.position = Vector3(0, 0, 3)
	add_child(camera)
	add_child(DirectionalLight3D.new())
	var mesh := MeshInstance3D.new()
	mesh.mesh = SphereMesh.new()
	_material.albedo_color = Color(0.5, 0.2, 0.2)
	_material.emission = Color(1, 0.2, 0.1)
	if _mode == "constant":
		_material.emission_enabled = true
		_material.emission_energy_multiplier = 0.0
	mesh.material_override = _material
	add_child(mesh)
	_last_usec = Time.get_ticks_usec()


func _process(_delta: float) -> void:
	_frame += 1
	var now := Time.get_ticks_usec()
	var frame_ms := (now - _last_usec) / 1000.0
	_last_usec = now
	var phase := (_frame / 20) % 2 # on for 20 frames, off for 20
	if _frame % 20 == 0:
		if _mode == "toggle":
			_material.emission_enabled = phase == 1
		else:
			_material.emission_energy_multiplier = 3.0 if phase == 1 else 0.0
	elif _frame % 20 == 1 and _frame > 40:
		_log.append("%.0f" % frame_ms)
	elif _frame > 5 and _frame % 20 == 10:
		_log.append("(steady %.0f)" % frame_ms)
	if _frame >= 241:
		print("PROBE mode=%s frame ms after each change (and steady frames): %s" % [_mode, " ".join(_log)])
		get_tree().quit()
