class_name Encounter
extends Node
## Spawns enemies at every node in `spawn_group`, tracks them, and resets the fight on retry.
## Child of the level scene (Main); enemies are added as its siblings.

signal started
signal cleared
signal reset_done
signal enemy_died(enemy: EnemyController)

@export var enemy_scene: PackedScene
@export var spawn_group: StringName = &"enemy_spawn"
@export var handle_retry_input := true

var player: PlayerController
## Optional root node to restrict spawn lookup (used when swapping zones cleanly).
var zone_root: Node
var _enemies: Array[EnemyController] = []
var _alive := 0


func setup(target_player: PlayerController) -> void:
	player = target_player


func start() -> void:
	if enemy_scene == null:
		push_error("Encounter: enemy_scene is not set")
		return
	if not _enemies.is_empty():
		push_warning("Encounter.start() called while enemies exist; use reset() to restart")
		return
	for marker in get_tree().get_nodes_in_group(spawn_group):
		if zone_root != null and not zone_root.is_ancestor_of(marker):
			continue
		_spawn_at(marker as Node3D)
	started.emit()


func get_alive_count() -> int:
	return _alive


## Removes every enemy (alive or not) without respawning.
func clear_enemies() -> void:
	for enemy in _enemies:
		if is_instance_valid(enemy):
			enemy.process_mode = Node.PROCESS_MODE_DISABLED
			enemy.collision_layer = 0
			enemy.remove_from_group(&"enemies")
			enemy.queue_free()
	_enemies.clear()
	_alive = 0


## Removes every enemy (alive or not) and spawns a fresh set at the markers.
func reset() -> void:
	clear_enemies()
	start()
	reset_done.emit()


## Retry after dying: full-health player back at the spawn, enemies restored.
func retry() -> void:
	if player != null:
		player.revive()
	reset()


func _unhandled_input(event: InputEvent) -> void:
	if handle_retry_input and event.is_action_pressed(&"retry") and player != null and player.is_dead():
		retry()


func _spawn_at(marker: Node3D) -> void:
	var scene := enemy_scene
	if marker.has_meta(&"enemy_scene_path"):
		var custom_path := String(marker.get_meta(&"enemy_scene_path"))
		var loaded := load(custom_path) as PackedScene
		if loaded != null:
			scene = loaded
		else:
			push_error("Encounter: failed to load custom enemy_scene_path '%s' on '%s'" % [custom_path, marker.name])
	var enemy := scene.instantiate() as EnemyController
	if enemy == null:
		push_error("Encounter: enemy_scene root is not an EnemyController")
		return
	# Set the transform before entering the tree (no frame overlapping something at the origin),
	# converted through the parent so it is right under any parent transform.
	var level := get_parent() as Node3D
	enemy.position = level.to_local(marker.global_position)
	enemy.rotation.y = marker.global_rotation.y - level.global_rotation.y
	level.add_child(enemy)
	enemy.died.connect(_on_enemy_died)
	_enemies.append(enemy)
	_alive += 1


func _on_enemy_died(enemy: EnemyController) -> void:
	enemy_died.emit(enemy)
	_alive = maxi(_alive - 1, 0)
	if _alive == 0:
		cleared.emit()
