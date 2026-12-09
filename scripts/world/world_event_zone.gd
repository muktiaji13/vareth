class_name WorldEventZone
extends Area3D
## Lightweight, state-driven World Event trigger (GDD Section 17).
## Uses Area3D proximity instead of per-frame polling; sleeps when unloaded or completed.
## Cleans up wave enemies cleanly on player retry or zone unload.

signal event_started(event: WorldEventZone)
signal event_enemy_died(enemy: EnemyController)
signal event_completed(event: WorldEventZone)

enum EventState { WAITING, ACTIVE, COMPLETED }

@export var event_id: StringName = &"ashen_quarry_rift"
@export var display_name := "Rift Surge: Shattered Quarry"
@export var world_flag := "event_ashen_quarry_cleared"
@export var enemy_scene_path := "res://scenes/enemies/stone_construct.tscn"
@export var spawn_offsets: Array[Vector3] = [Vector3(-5.5, 0.05, -2.0), Vector3(5.5, 0.05, -2.0)]
@export_range(0, 1000, 10) var reward_xp := 120
@export var reward_item_id: StringName = &"origin_crystal"
@export_range(0, 10, 1) var reward_item_count := 2

var state: EventState = EventState.WAITING
var _wave_enemies: Array[EnemyController] = []
var _alive := 0
var _rift_mat: StandardMaterial3D

@onready var _rift_mesh: MeshInstance3D = get_node_or_null(^"RiftSpire") as MeshInstance3D


func _ready() -> void:
	collision_layer = 0
	collision_mask = PhysicsLayers.PLAYER
	monitoring = true
	monitorable = false
	body_entered.connect(_on_body_entered)
	if _rift_mesh != null and _rift_mesh.material_override is StandardMaterial3D:
		_rift_mat = (_rift_mesh.material_override as StandardMaterial3D).duplicate() as StandardMaterial3D
		_rift_mesh.material_override = _rift_mat
	_update_visual()


func _exit_tree() -> void:
	_clear_wave_enemies()


func apply_world_state(world_state: WorldState) -> void:
	if not world_flag.is_empty() and world_state != null and world_state.has_flag(world_flag):
		state = EventState.COMPLETED
		set_deferred(&"monitoring", false)
		_clear_wave_enemies()
		_update_visual()


func get_alive_count() -> int:
	return _alive


func get_wave_enemies() -> Array[EnemyController]:
	return _wave_enemies.duplicate()


func trigger_event() -> bool:
	if state != EventState.WAITING or not is_inside_tree():
		return false
	var packed := load(enemy_scene_path) as PackedScene
	if packed == null:
		push_error("WorldEventZone '%s': failed to load %s" % [event_id, enemy_scene_path])
		return false
	var host := get_parent() as Node3D
	if host == null:
		return false
	state = EventState.ACTIVE
	set_deferred(&"monitoring", false)
	_alive = 0
	for offset in spawn_offsets:
		var enemy := packed.instantiate() as EnemyController
		if enemy == null:
			continue
		var world_pos := global_position + offset
		enemy.position = host.to_local(world_pos)
		host.add_child(enemy)
		enemy.died.connect(_on_wave_enemy_died)
		_wave_enemies.append(enemy)
		_alive += 1
	_update_visual()
	event_started.emit(self)
	if _alive == 0:
		_complete_event()
	return true


## Called if the player dies and retries while the event is active.
func reset_event() -> void:
	if state != EventState.ACTIVE:
		return
	_clear_wave_enemies()
	state = EventState.WAITING
	set_deferred(&"monitoring", true)
	_update_visual()


func _on_body_entered(body: Node3D) -> void:
	if state != EventState.WAITING:
		return
	if body is PlayerController and not (body as PlayerController).is_dead():
		# Guard against stale physics broadphase overlaps on the exact frame a player teleports away.
		var max_dist := _get_trigger_radius() + 1.0
		if body.global_position.distance_to(global_position) > max_dist:
			return
		# Defer out of Godot's physics query flush so add_child() and monitoring changes are safe.
		trigger_event.call_deferred()


func _get_trigger_radius() -> float:
	var shape_node := get_node_or_null(^"CollisionShape3D") as CollisionShape3D
	if shape_node != null and shape_node.shape is SphereShape3D:
		return (shape_node.shape as SphereShape3D).radius
	return 12.0


func _on_wave_enemy_died(enemy: EnemyController) -> void:
	event_enemy_died.emit(enemy)
	_alive = maxi(_alive - 1, 0)
	if state == EventState.ACTIVE and _alive == 0:
		_complete_event()


func _complete_event() -> void:
	state = EventState.COMPLETED
	set_deferred(&"monitoring", false)
	_update_visual()
	event_completed.emit(self)


func _clear_wave_enemies() -> void:
	for enemy in _wave_enemies:
		if is_instance_valid(enemy):
			if enemy.died.is_connected(_on_wave_enemy_died):
				enemy.died.disconnect(_on_wave_enemy_died)
			if enemy.hurtbox != null:
				enemy.hurtbox.set_deferred(&"monitorable", false)
				enemy.hurtbox.collision_layer = 0
			enemy.process_mode = Node.PROCESS_MODE_DISABLED
			enemy.collision_layer = 0
			enemy.remove_from_group(&"enemies")
			enemy.queue_free()
	_wave_enemies.clear()
	_alive = 0


func _update_visual() -> void:
	if _rift_mesh != null:
		match state:
			EventState.WAITING:
				_rift_mesh.scale = Vector3.ONE
			EventState.ACTIVE:
				_rift_mesh.scale = Vector3(1.25, 1.35, 1.25)
			EventState.COMPLETED:
				_rift_mesh.scale = Vector3(0.45, 0.25, 0.45)
	if _rift_mat != null:
		match state:
			EventState.WAITING:
				_rift_mat.emission_energy_multiplier = 1.6
			EventState.ACTIVE:
				_rift_mat.emission_energy_multiplier = 3.2
			EventState.COMPLETED:
				_rift_mat.emission_energy_multiplier = 0.08
