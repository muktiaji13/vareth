class_name PlayerTestCase
extends VarethTestCase
## Shared setup for integration tests: a small deterministic physics world and helpers
## to spawn the real player scene with scripted input.
##
## World layout (ground top at y = 0):
##   Wall         20 x 6 x 1 centred (0, 3, -15)  -> south face at z = -14.5
##   Ramp 25 deg  x = 20, from z = 0 toward -Z, 10 m long, 4 m wide
##   Ramp 55 deg  x = 30, same footprint
##   Ledge        box x -50..-30, top y = 3
##   Block 1.0    4 x 1.0 x 4 centred (-20, 0.5, -30)
##   Block 2.0    4 x 2.0 x 4 centred (-26, 1.0, -30)
##   Stairs       x = 40, 8 steps of 0.1 m rise, 0.6 m tread, from z = 0 toward -Z

const PLAYER_SCENE := preload("res://scenes/player/player.tscn")
const PEDESTAL_SCENE := preload("res://scenes/interactables/interactable_pedestal.tscn")

var world: Node3D


func before_each() -> void:
	world = Node3D.new()
	world.name = "TestWorld"
	tree.root.add_child(world)
	_build_world()


func after_each() -> void:
	Engine.time_scale = 1.0
	tree.paused = false
	for action in InputMap.get_actions():
		Input.action_release(action)
	world.queue_free()
	await tree.process_frame


func spawn_player(position: Vector3, scripted: bool = true) -> PlayerController:
	var player := PLAYER_SCENE.instantiate() as PlayerController
	(player.get_node("CameraRig") as CameraRig).capture_mouse_on_ready = false
	(player.get_node("PlayerInput") as PlayerInput).scripted = scripted
	(player.get_node("CombatFeedback") as CombatFeedback).enabled = false # keeps tests deterministic
	player.position = position
	world.add_child(player)
	return player


## Simulates a player who holds jump through the ascent and lets go once falling.
func release_jump_when_falling(player: PlayerController) -> void:
	player.state_machine.state_changed.connect(func(_previous: StringName, current: StringName) -> void:
		if current == &"Fall":
			player.input.jump_held = false)


func horizontal_speed(player: PlayerController) -> float:
	return Vector2(player.velocity.x, player.velocity.z).length()


func _build_world() -> void:
	_add_box("Ground", Vector3(200, 2, 200), Vector3(0, -1, 0))
	_add_box("Wall", Vector3(20, 6, 1), Vector3(0, 3, -15))
	_add_ramp("Ramp25", Vector3(20, 0, 0), 25.0, 10.0, 4.0)
	_add_ramp("Ramp55", Vector3(30, 0, 0), 55.0, 10.0, 4.0)
	_add_box("Ledge", Vector3(20, 3, 20), Vector3(-40, 1.5, 0))
	_add_box("Block1", Vector3(4, 1.0, 4), Vector3(-20, 0.5, -30))
	_add_box("Block2", Vector3(4, 2.0, 4), Vector3(-26, 1.0, -30))
	for i in 8:
		var top := 0.1 * (i + 1)
		_add_box("Stair%d" % i, Vector3(3, top, 0.6), Vector3(40, top * 0.5, -(i + 0.5) * 0.6))


func _add_box(box_name: String, size: Vector3, position: Vector3,
		rotation_degrees: Vector3 = Vector3.ZERO) -> void:
	var body := StaticBody3D.new()
	body.name = box_name
	body.collision_layer = PhysicsLayers.WORLD
	body.collision_mask = 0
	body.position = position
	body.rotation_degrees = rotation_degrees
	var shape := BoxShape3D.new()
	shape.size = size
	var collision := CollisionShape3D.new()
	collision.shape = shape
	body.add_child(collision)
	world.add_child(body)


func _add_ramp(ramp_name: String, surface_start: Vector3, angle_degrees: float,
		length: float, width: float) -> void:
	var thickness := 0.6
	var angle := deg_to_rad(angle_degrees)
	var direction := Vector3(0.0, sin(angle), -cos(angle))
	var normal := Vector3(0.0, cos(angle), sin(angle))
	var center := surface_start + direction * (length * 0.5) - normal * (thickness * 0.5)
	_add_box(ramp_name, Vector3(width, thickness, length), center, Vector3(angle_degrees, 0, 0))
