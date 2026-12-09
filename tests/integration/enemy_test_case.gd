class_name EnemyTestCase
extends CombatTestCase
## Adds a baked navigation mesh to the shared test world (ground + the 20 m wall at z = -15)
## and helpers for spawning real enemies.

const BEAST_SCENE := preload("res://scenes/enemies/corrupted_beast.tscn")

## Baked once per test run: baking is by far the slowest step.
static var _navmesh: NavigationMesh


func before_each() -> void:
	super.before_each()
	var region := NavigationRegion3D.new()
	region.name = "NavRegion"
	region.navigation_mesh = _get_navmesh()
	world.add_child(region)


func spawn_enemy(position: Vector3, facing_yaw: float = 0.0, ai_enabled: bool = true) -> EnemyController:
	var enemy := BEAST_SCENE.instantiate() as EnemyController
	enemy.position = position
	enemy.rotation.y = facing_yaw
	enemy.ai_enabled = ai_enabled
	world.add_child(enemy)
	return enemy


## Spawns the player and waits for it and the navigation map to settle.
func spawn_settled_player(position: Vector3) -> PlayerController:
	var player := spawn_player(position)
	await ticks(15)
	return player


func enemy_state(enemy: EnemyController) -> StringName:
	return enemy.state_machine.current_name


static func _get_navmesh() -> NavigationMesh:
	if _navmesh != null:
		return _navmesh
	var source := NavigationMeshSourceGeometryData3D.new()
	var ground := BoxMesh.new()
	ground.size = Vector3(80, 2, 80)
	source.add_mesh(ground, Transform3D(Basis.IDENTITY, Vector3(0, -1, 0)))
	var wall := BoxMesh.new()
	wall.size = Vector3(20, 6, 1)
	source.add_mesh(wall, Transform3D(Basis.IDENTITY, Vector3(0, 3, -15)))
	var navmesh := NavigationMesh.new()
	navmesh.cell_size = 0.25
	navmesh.cell_height = 0.2
	navmesh.agent_radius = 0.5
	navmesh.agent_height = 1.8
	navmesh.agent_max_climb = 0.4
	navmesh.agent_max_slope = 45.0
	NavigationServer3D.bake_from_source_geometry_data(navmesh, source)
	_navmesh = navmesh
	return navmesh
