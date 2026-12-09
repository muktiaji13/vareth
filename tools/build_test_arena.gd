extends SceneTree
## Generates res://scenes/world/test_arena.tscn (greybox movement test arena).
## Usage: godot --headless --path . --script res://tools/build_test_arena.gd
##
## Layout (player spawns at origin facing -Z; +Z is behind the spawn):
##   Ramps        x = -6..-18, z = -4 -> -12   slopes 15, 30, 40 (walkable) and 50 degrees (blocked)
##   Jump course  x = +8, z = -6 -> -21        heights 0.5, 1.0, 1.4 (reachable), 2.0 (too high)
##   Stairs       x = +14, from z = 0          10 steps of 0.1 m rise
##   Corridor     x = +22, z = -5 -> -19       2.5 m wide, 3 m tall (camera squeeze test)
##   Back wall    z = +14                      camera push-in against a wall
##   Pillars      x = -3, 0, 3 ; z = -15, -20  weaving and camera occlusion
##   Tower        centre (0, -43.4), 6 m high  reached by a 30 degree ramp; jump off = hard landing
##   Combat zone  around (-32, 28)             pillar ring + low wall; two enemies. A third waits at (-14, 22).
##   Ember alcove walls around (30, -34.5); a wooden barricade seals the opening at z = -30.5.
##                A flame spell burns it; the pedestal inside is the reward (magic utility).
##   Navigation   baked from all static meshes (cell 0.3, agent radius 0.5, max slope 45, max climb 0.4)
## Jump height is 1.5 m (data/player/default_movement.tres); keep course heights in sync.

const OUTPUT := "res://scenes/world/test_arena.tscn"
const GRID_SHADER := "res://assets/materials/grid_greybox.gdshader"
const PEDESTAL_SCENE := "res://scenes/interactables/interactable_pedestal.tscn"
const BARRIER_SCENE := "res://scenes/interactables/burnable_barrier.tscn"

const GREEN := Color(0.42, 0.62, 0.38)
const YELLOW := Color(0.85, 0.75, 0.3)
const RED := Color(0.75, 0.3, 0.28)
const STONE := Color(0.55, 0.57, 0.62)
const GROUND := Color(0.36, 0.5, 0.33)

var _root: Node3D
var _shader: Shader
var _materials: Dictionary = {}


func _initialize() -> void:
	_shader = load(GRID_SHADER)
	_root = Node3D.new()
	_root.name = "TestArena"

	_add_environment()
	_add_ground()
	_add_spawn()
	_add_ramps()
	_add_jump_course()
	_add_stairs()
	_add_corridor_and_wall()
	_add_pillars()
	_add_tower()
	_add_landmarks()
	_add_combat_zone()
	_add_ember_alcove()
	_add_interactables()
	_add_navigation()

	_set_owner_recursive(_root, _root)
	var packed := PackedScene.new()
	var pack_err := packed.pack(_root)
	if pack_err != OK:
		printerr("pack failed: ", error_string(pack_err))
		quit(1)
		return
	var save_err := ResourceSaver.save(packed, OUTPUT)
	if save_err != OK:
		printerr("save failed: ", error_string(save_err))
		quit(1)
		return
	print("Wrote ", OUTPUT, " with ", _count_nodes(_root), " nodes")
	_root.free()
	quit(0)


func _add_environment() -> void:
	var sky_material := ProceduralSkyMaterial.new()
	sky_material.sky_top_color = Color(0.35, 0.55, 0.85)
	sky_material.sky_horizon_color = Color(0.7, 0.8, 0.9)
	sky_material.ground_horizon_color = Color(0.7, 0.8, 0.9)
	sky_material.ground_bottom_color = Color(0.3, 0.38, 0.3)
	var sky := Sky.new()
	sky.sky_material = sky_material
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	# Flat ambient colour keeps the greybox readable and is the cheapest option.
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.62, 0.68, 0.78)
	env.ambient_light_energy = 0.45
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	var world_env := WorldEnvironment.new()
	world_env.name = "WorldEnvironment"
	world_env.environment = env
	_root.add_child(world_env)

	var sun := DirectionalLight3D.new()
	sun.name = "Sun"
	sun.rotation_degrees = Vector3(-50.0, -30.0, 0.0)
	sun.light_energy = 0.8
	sun.shadow_enabled = true
	# Cheapest shadow mode with a limited distance for low-end hardware.
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	sun.directional_shadow_max_distance = 60.0
	_root.add_child(sun)


func _add_ground() -> void:
	_add_box(_root, "Ground", Vector3(160, 2, 160), Vector3(0, -1, 0), Vector3.ZERO, GROUND, 4.0)


func _add_spawn() -> void:
	var spawn := Marker3D.new()
	spawn.name = "PlayerSpawn"
	spawn.position = Vector3(0, 0.1, 0)
	spawn.add_to_group(&"player_spawn", true)
	_root.add_child(spawn)


func _add_ramps() -> void:
	var group := _group("Ramps")
	var angles := [15.0, 30.0, 40.0, 50.0]
	var colors := [GREEN, GREEN, YELLOW, RED]
	for i in angles.size():
		_add_ramp(group, "Ramp%d" % int(angles[i]), Vector3(-6.0 - 4.0 * i, 0.0, -4.0),
				angles[i], 8.0, 3.0, colors[i])


func _add_jump_course() -> void:
	var group := _group("JumpCourse")
	var heights := [0.5, 1.0, 1.4, 2.0]
	var colors := [GREEN, GREEN, YELLOW, RED]
	for i in heights.size():
		var height: float = heights[i]
		_add_box(group, "Step%s" % str(height).replace(".", "_"), Vector3(3, height, 3),
				Vector3(8, height * 0.5, -6.0 - 5.0 * i), Vector3.ZERO, colors[i])


func _add_stairs() -> void:
	var group := _group("Stairs")
	var rise := 0.1
	var tread := 0.6
	for i in 10:
		var top := rise * (i + 1)
		_add_box(group, "Stair%d" % i, Vector3(3, top, tread),
				Vector3(14, top * 0.5, -(i + 0.5) * tread), Vector3.ZERO, STONE)
	_add_box(group, "Landing", Vector3(3, 1.0, 4), Vector3(14, 0.5, -6.0 - 2.0), Vector3.ZERO, STONE)


func _add_corridor_and_wall() -> void:
	var group := _group("Corridor")
	_add_box(group, "WallWest", Vector3(0.5, 3, 14), Vector3(20.75, 1.5, -12), Vector3.ZERO, STONE)
	_add_box(group, "WallEast", Vector3(0.5, 3, 14), Vector3(24.25, 1.5, -12), Vector3.ZERO, STONE)
	_add_box(group, "Ceiling", Vector3(4.5, 0.4, 14), Vector3(22.5, 3.2, -12), Vector3.ZERO, STONE)
	_add_box(_root, "BackWall", Vector3(24, 5, 1), Vector3(0, 2.5, 14), Vector3.ZERO, STONE)


func _add_pillars() -> void:
	var group := _group("Pillars")
	for x in [-3.0, 0.0, 3.0]:
		for z in [-15.0, -20.0]:
			_add_cylinder(group, "Pillar_%d_%d" % [int(x), int(-z)], 0.5, 3.0,
					Vector3(x, 1.5, z), STONE)


func _add_tower() -> void:
	var group := _group("Tower")
	_add_box(group, "Platform", Vector3(10, 6, 10), Vector3(0, 3, -43.4), Vector3.ZERO, STONE)
	_add_ramp(group, "TowerRamp", Vector3(0, 0, -28), 30.0, 12.0, 4.0, YELLOW)


func _add_landmarks() -> void:
	var group := _group("Landmarks")
	var corners := {
		"NorthEast": [Vector3(50, 6, -50), Color(0.9, 0.35, 0.3)],
		"NorthWest": [Vector3(-50, 6, -50), Color(0.3, 0.55, 0.9)],
		"SouthEast": [Vector3(50, 6, 50), Color(0.9, 0.8, 0.3)],
		"SouthWest": [Vector3(-50, 6, 50), Color(0.6, 0.35, 0.85)],
	}
	for corner_name: String in corners:
		_add_cylinder(group, "Tower" + corner_name, 1.5, 12.0, corners[corner_name][0],
				corners[corner_name][1])


func _add_combat_zone() -> void:
	var group := _group("CombatZone")
	var center := Vector3(-32, 0, 28)
	for i in 6:
		var angle := TAU * i / 6.0
		_add_cylinder(group, "Pillar%d" % i, 0.6, 3.5,
				center + Vector3(cos(angle) * 7.0, 1.75, sin(angle) * 7.0), STONE)
	_add_box(group, "LowWall", Vector3(8, 1.2, 0.8), center + Vector3(-1, 0.6, -3), Vector3.ZERO, STONE)
	# Enemies spawn at these markers (group "enemy_spawn"); the Encounter reads them.
	_add_enemy_spawn("EnemySpawnLone", Vector3(-14, 0.05, 22), 0.0)
	_add_enemy_spawn("EnemySpawnA", center + Vector3(0, 0.05, 2), 0.0)
	_add_enemy_spawn("EnemySpawnB", center + Vector3(-4, 0.05, 6), 0.0)


func _add_ember_alcove() -> void:
	var group := _group("EmberAlcove")
	_add_box(group, "BackWall", Vector3(6, 3.5, 1), Vector3(30, 1.75, -38.5), Vector3.ZERO, STONE)
	_add_box(group, "WestWall", Vector3(1, 3.5, 8), Vector3(27.5, 1.75, -34.5), Vector3.ZERO, STONE)
	_add_box(group, "EastWall", Vector3(1, 3.5, 8), Vector3(32.5, 1.75, -34.5), Vector3.ZERO, STONE)
	_add_box(group, "Roof", Vector3(6, 0.5, 8), Vector3(30, 3.75, -34.5), Vector3.ZERO, STONE)
	var barrier: Node3D = (load(BARRIER_SCENE) as PackedScene).instantiate()
	barrier.name = "Barricade"
	barrier.position = Vector3(30, 0, -30.5)
	_root.add_child(barrier)
	var cache: Node = (load(PEDESTAL_SCENE) as PackedScene).instantiate()
	cache.name = "EmberCache"
	cache.position = Vector3(30, 0, -35.5)
	cache.set("prompt_text", "Examine the cache")
	cache.set("message", "An ember cache, sealed long ago. Fire opened the way.")
	cache.set("glow_color", Color(1.0, 0.5, 0.15))
	_root.add_child(cache)


func _add_enemy_spawn(marker_name: String, position: Vector3, yaw_degrees: float) -> void:
	var marker := Marker3D.new()
	marker.name = marker_name
	marker.position = position
	marker.rotation_degrees.y = yaw_degrees
	marker.add_to_group(&"enemy_spawn", true)
	_root.add_child(marker)


func _add_navigation() -> void:
	var source := NavigationMeshSourceGeometryData3D.new()
	_collect_static_meshes(_root, Transform3D.IDENTITY, source)
	var navmesh := NavigationMesh.new()
	navmesh.cell_size = 0.3
	navmesh.cell_height = 0.2
	navmesh.agent_radius = 0.5
	navmesh.agent_height = 1.8
	navmesh.agent_max_climb = 0.4
	navmesh.agent_max_slope = 45.0
	NavigationServer3D.bake_from_source_geometry_data(navmesh, source)
	print("Navigation: ", navmesh.get_polygon_count(), " polygons, ", navmesh.get_vertices().size(), " vertices")
	var region := NavigationRegion3D.new()
	region.name = "NavigationRegion"
	region.navigation_mesh = navmesh
	_root.add_child(region)


## Gathers the meshes of every StaticBody3D (walkable and blocking geometry) with world transforms.
func _collect_static_meshes(node: Node, parent_transform: Transform3D, source: NavigationMeshSourceGeometryData3D) -> void:
	for child in node.get_children():
		var node_3d := child as Node3D
		if node_3d == null or not child.scene_file_path.is_empty():
			continue # skip instanced scenes (pedestals are tiny obstacles)
		var world_transform := parent_transform * node_3d.transform
		var mesh_instance := child as MeshInstance3D
		if mesh_instance != null and mesh_instance.mesh != null and node is StaticBody3D:
			source.add_faces(mesh_instance.mesh.get_faces(), world_transform)
		_collect_static_meshes(child, world_transform, source)


func _add_interactables() -> void:
	var pedestal: PackedScene = load(PEDESTAL_SCENE)
	var crystal: Node = pedestal.instantiate()
	crystal.name = "OriginShard"
	crystal.position = Vector3(-3, 0, -4)
	crystal.set("prompt_text", "Touch the shard")
	crystal.set("message", "The shard hums and its glow shifts.")
	_root.add_child(crystal)

	var sign_post: Node = pedestal.instantiate()
	sign_post.name = "ArenaSign"
	sign_post.position = Vector3(3, 0, -4)
	sign_post.set("prompt_text", "Read the sign")
	sign_post.set("message", "Ramps left, jump course right, stairs and corridor further right, tower ahead. Enemies lurk to the south-west. LMB/RMB attack, Ctrl dodge, Q Frost Bolt, R Flame Burst: burn the barricade at the far east alcove.")
	sign_post.set("toggle_glow", false)
	_root.add_child(sign_post)


# --- Builders ---------------------------------------------------------------

func _group(group_name: String) -> Node3D:
	var node := Node3D.new()
	node.name = group_name
	_root.add_child(node)
	return node


## `surface_start` is where the ramp's top surface meets the ground; it climbs toward -Z.
func _add_ramp(parent: Node, ramp_name: String, surface_start: Vector3, angle_degrees: float,
		length: float, width: float, color: Color) -> void:
	var thickness := 0.6
	var angle := deg_to_rad(angle_degrees)
	var direction := Vector3(0.0, sin(angle), -cos(angle))
	var normal := Vector3(0.0, cos(angle), sin(angle))
	var center := surface_start + direction * (length * 0.5) - normal * (thickness * 0.5)
	_add_box(parent, ramp_name, Vector3(width, thickness, length), center,
			Vector3(angle_degrees, 0.0, 0.0), color)


func _add_box(parent: Node, node_name: String, size: Vector3, position: Vector3,
		rotation_degrees: Vector3, color: Color, cell_size: float = 2.0) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.name = node_name
	body.position = position
	body.rotation_degrees = rotation_degrees
	body.collision_layer = PhysicsLayers.WORLD
	body.collision_mask = 0

	var box_mesh := BoxMesh.new()
	box_mesh.size = size
	var mesh_instance := MeshInstance3D.new()
	mesh_instance.name = "Mesh"
	mesh_instance.mesh = box_mesh
	mesh_instance.material_override = _material(color, cell_size)
	body.add_child(mesh_instance)

	var box_shape := BoxShape3D.new()
	box_shape.size = size
	var collision := CollisionShape3D.new()
	collision.name = "Collision"
	collision.shape = box_shape
	body.add_child(collision)

	parent.add_child(body)
	return body


func _add_cylinder(parent: Node, node_name: String, radius: float, height: float,
		position: Vector3, color: Color) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.name = node_name
	body.position = position
	body.collision_layer = PhysicsLayers.WORLD
	body.collision_mask = 0

	var cylinder_mesh := CylinderMesh.new()
	cylinder_mesh.top_radius = radius
	cylinder_mesh.bottom_radius = radius
	cylinder_mesh.height = height
	cylinder_mesh.radial_segments = 8
	cylinder_mesh.rings = 1
	var mesh_instance := MeshInstance3D.new()
	mesh_instance.name = "Mesh"
	mesh_instance.mesh = cylinder_mesh
	mesh_instance.material_override = _material(color, 2.0)
	body.add_child(mesh_instance)

	var cylinder_shape := CylinderShape3D.new()
	cylinder_shape.radius = radius
	cylinder_shape.height = height
	var collision := CollisionShape3D.new()
	collision.name = "Collision"
	collision.shape = cylinder_shape
	body.add_child(collision)

	parent.add_child(body)
	return body


func _material(color: Color, cell_size: float) -> ShaderMaterial:
	var key := "%s_%s" % [color.to_html(), cell_size]
	if _materials.has(key):
		return _materials[key]
	var material := ShaderMaterial.new()
	material.shader = _shader
	material.set_shader_parameter("base_color", color)
	material.set_shader_parameter("cell_size", cell_size)
	_materials[key] = material
	return material


func _set_owner_recursive(node: Node, owner_node: Node) -> void:
	for child in node.get_children():
		child.owner = owner_node
		if child.scene_file_path.is_empty():
			_set_owner_recursive(child, owner_node)


func _count_nodes(node: Node) -> int:
	var count := 1
	for child in node.get_children():
		count += _count_nodes(child)
	return count
