extends SceneTree
## Generates res://scenes/dungeon/eldoria_vault.tscn (Phase 4 mini-dungeon: Sunken Vault).
## Rooms (south -> north along -Z):
##   1. Entry Chamber (z = 10..-6): safe arrival + exit portal back to Whispering Woods
##   2. Guardian Hall (z = -6..-26): 2 Corrupted Beasts + Vault Supply Chest
##   3. Sealed Passage (z = -26..-40): Burnable Barricade + Pre-boss Waystone checkpoint
##   4. Vault Sanctum (z = -40..-68): The Fractured Warden boss + Relic Chest + Return Portal
##
## Usage: godot --headless --path . --script res://tools/build_eldoria_vault.gd

const OUTPUT := "res://scenes/dungeon/eldoria_vault.tscn"
const BARRIER_SCENE := "res://scenes/interactables/burnable_barrier.tscn"
const CHEST_SCENE := "res://scenes/interactables/loot_chest.tscn"
const WAYSTONE_SCENE := "res://scenes/interactables/waystone.tscn"
const PORTAL_SCENE := "res://scenes/interactables/zone_portal.tscn"
const BOSS_SCENE := "res://scenes/bosses/fractured_warden.tscn"

const FLOOR_STONE := Color(0.24, 0.25, 0.31)
const FLOOR_RUNE := Color(0.3, 0.28, 0.4)
const WALL_STONE := Color(0.19, 0.2, 0.26)
const PILLAR := Color(0.32, 0.34, 0.42)
const CRYSTAL := Color(0.62, 0.38, 0.96)

var _root: Node3D
var _materials: Dictionary = {}


func _initialize() -> void:
	_root = Node3D.new()
	_root.name = "EldoriaVault"

	_add_environment()
	_add_rooms()
	_add_spawns_and_boss()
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
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.07, 0.08, 0.13)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.45, 0.5, 0.68)
	env.ambient_light_energy = 0.6
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.fog_enabled = true
	env.fog_light_color = Color(0.12, 0.14, 0.22)
	env.fog_density = 0.009
	var we := WorldEnvironment.new()
	we.name = "WorldEnvironment"
	we.environment = env
	_root.add_child(we)

	var light := DirectionalLight3D.new()
	light.name = "VaultLight"
	light.rotation_degrees = Vector3(-55.0, 20.0, 0.0)
	light.light_color = Color(0.76, 0.82, 1.0)
	light.light_energy = 0.72
	light.shadow_enabled = true
	light.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	light.directional_shadow_max_distance = 70.0
	_root.add_child(light)


func _add_rooms() -> void:
	var geo := _group("VaultGeometry")
	# Continuous stone floor from z = 12 to z = -70
	_add_box(geo, "Floor", Vector3(32, 1.0, 84), Vector3(0, -0.5, -29), Vector3.ZERO, FLOOR_STONE)
	# Glowing rune runner carpet guiding sightlines north toward the Sanctum
	_add_visual_box(geo, "RunePath", Vector3(2.8, 0.04, 56), Vector3(0, 0.0, -21), Vector3.ZERO, FLOOR_RUNE)
	# Sanctum central dais ring (visual)
	_add_visual_box(geo, "SanctumDais", Vector3(14, 0.05, 14), Vector3(0, 0.0, -54), Vector3.ZERO, FLOOR_RUNE)

	# Room 1: Entry Chamber (x = -7..7, z = 11..-6)
	_add_box(geo, "EntrySouth", Vector3(16, 5.5, 1.0), Vector3(0, 2.75, 11.0), Vector3.ZERO, WALL_STONE)
	_add_box(geo, "EntryWest", Vector3(1.0, 5.5, 17.0), Vector3(-7.5, 2.75, 2.5), Vector3.ZERO, WALL_STONE)
	_add_box(geo, "EntryEast", Vector3(1.0, 5.5, 17.0), Vector3(7.5, 2.75, 2.5), Vector3.ZERO, WALL_STONE)

	# Room 2: Guardian Hall (x = -9.5..9.5, z = -6..-26)
	_add_box(geo, "HallStepW", Vector3(3.0, 5.5, 1.0), Vector3(-8.5, 2.75, -6.0), Vector3.ZERO, WALL_STONE)
	_add_box(geo, "HallStepE", Vector3(3.0, 5.5, 1.0), Vector3(8.5, 2.75, -6.0), Vector3.ZERO, WALL_STONE)
	_add_box(geo, "HallWest", Vector3(1.0, 5.5, 21.0), Vector3(-9.5, 2.75, -16.0), Vector3.ZERO, WALL_STONE)
	_add_box(geo, "HallEast", Vector3(1.0, 5.5, 21.0), Vector3(9.5, 2.75, -16.0), Vector3.ZERO, WALL_STONE)
	for pos in [Vector3(-4.5, 2.4, -12), Vector3(4.5, 2.4, -12), Vector3(-4.5, 2.4, -20), Vector3(4.5, 2.4, -20)]:
		_add_box(geo, "HallPillar_%d_%d" % [int(pos.x), int(pos.z)], Vector3(1.2, 4.8, 1.2), pos, Vector3.ZERO, PILLAR)
		_add_visual_box(geo, "Crystal_%d_%d" % [int(pos.x), int(pos.z)], Vector3(0.45, 0.7, 0.45),
				Vector3(pos.x, 5.1, pos.z), Vector3.ZERO, CRYSTAL, true)

	# Room 3: Sealed Passage (x = -5.5..5.5, z = -26..-40) with narrow chokepoint at z = -28 for barricade
	_add_box(geo, "ChokeW", Vector3(7.2, 5.5, 1.2), Vector3(-5.9, 2.75, -27.5), Vector3.ZERO, WALL_STONE)
	_add_box(geo, "ChokeE", Vector3(7.2, 5.5, 1.2), Vector3(5.9, 2.75, -27.5), Vector3.ZERO, WALL_STONE)
	_add_box(geo, "PassWest", Vector3(1.0, 5.5, 14.0), Vector3(-6.0, 2.75, -34.0), Vector3.ZERO, WALL_STONE)
	_add_box(geo, "PassEast", Vector3(1.0, 5.5, 14.0), Vector3(6.0, 2.75, -34.0), Vector3.ZERO, WALL_STONE)

	# Room 4: Vault Sanctum (Boss Arena: x = -14..14, z = -40..-68)
	_add_box(geo, "SanctumEntryW", Vector3(9.0, 6.0, 1.2), Vector3(-10.0, 3.0, -40.5), Vector3.ZERO, WALL_STONE)
	_add_box(geo, "SanctumEntryE", Vector3(9.0, 6.0, 1.2), Vector3(10.0, 3.0, -40.5), Vector3.ZERO, WALL_STONE)
	_add_box(geo, "SanctumWest", Vector3(1.2, 6.0, 29.0), Vector3(-14.5, 3.0, -54.5), Vector3.ZERO, WALL_STONE)
	_add_box(geo, "SanctumEast", Vector3(1.2, 6.0, 29.0), Vector3(14.5, 3.0, -54.5), Vector3.ZERO, WALL_STONE)
	_add_box(geo, "SanctumNorth", Vector3(30.0, 6.0, 1.2), Vector3(0, 3.0, -68.5), Vector3.ZERO, WALL_STONE)
	# Four arena corner monoliths with glowing Origin crystals
	for pos in [Vector3(-9.5, 2.8, -46.5), Vector3(9.5, 2.8, -46.5), Vector3(-9.5, 2.8, -62.0), Vector3(9.5, 2.8, -62.0)]:
		_add_box(geo, "Monolith_%d_%d" % [int(pos.x), int(pos.z)], Vector3(1.6, 5.6, 1.6), pos, Vector3.ZERO, PILLAR)
		_add_visual_box(geo, "MonolithCrystal_%d_%d" % [int(pos.x), int(pos.z)], Vector3(0.7, 1.2, 0.7),
				Vector3(pos.x, 6.2, pos.z), Vector3.ZERO, CRYSTAL, true)


func _add_spawns_and_boss() -> void:
	var spawn := Marker3D.new()
	spawn.name = "Spawn_default"
	spawn.position = Vector3(0, 0.05, 5.5)
	spawn.add_to_group(&"player_spawn", true)
	_root.add_child(spawn)

	var enemy_1 := Marker3D.new()
	enemy_1.name = "VaultBeast_1"
	enemy_1.position = Vector3(-3.0, 0.05, -15.5)
	enemy_1.rotation_degrees = Vector3(0, 180, 0)
	enemy_1.add_to_group(&"enemy_spawn", true)
	_root.add_child(enemy_1)

	var enemy_2 := Marker3D.new()
	enemy_2.name = "VaultBeast_2"
	enemy_2.position = Vector3(3.0, 0.05, -21.5)
	enemy_2.rotation_degrees = Vector3(0, 180, 0)
	enemy_2.add_to_group(&"enemy_spawn", true)
	_root.add_child(enemy_2)

	var boss_scene: PackedScene = load(BOSS_SCENE)
	var boss: Node3D = boss_scene.instantiate()
	boss.name = "FracturedWarden"
	boss.position = Vector3(0, 0.05, -56.0)
	boss.rotation_degrees = Vector3(0, 180, 0)
	_root.add_child(boss)


func _add_interactables() -> void:
	var portal_scene: PackedScene = load(PORTAL_SCENE)
	var exit_portal: Node3D = portal_scene.instantiate()
	exit_portal.name = "VaultExitPortal"
	exit_portal.position = Vector3(0, 0, 9.2)
	exit_portal.set("prompt_text", "Exit to Whispering Woods")
	exit_portal.set("target_zone_id", &"eldoria")
	exit_portal.set("target_spawn_name", &"from_vault")
	_root.add_child(exit_portal)

	var return_portal: Node3D = portal_scene.instantiate()
	return_portal.name = "SanctumReturnPortal"
	return_portal.position = Vector3(7.5, 0, -64.5)
	return_portal.set("prompt_text", "Return to Eldoria Village")
	return_portal.set("target_zone_id", &"eldoria")
	return_portal.set("target_spawn_name", &"village_return")
	return_portal.set("required_flag", "boss_warden_defeated")
	return_portal.set("locked_message", "Defeat The Fractured Warden to unseal the return portal.")
	_root.add_child(return_portal)

	var barrier_scene: PackedScene = load(BARRIER_SCENE)
	var barrier: Node3D = barrier_scene.instantiate()
	barrier.name = "VaultBarricade"
	barrier.position = Vector3(0, 0, -27.5)
	barrier.set("world_flag", "barrier_vault_passage")
	_root.add_child(barrier)

	var waystone_scene: PackedScene = load(WAYSTONE_SCENE)
	var checkpoint: Node3D = waystone_scene.instantiate()
	checkpoint.name = "SanctumWaystone"
	checkpoint.position = Vector3(-3.8, 0, -35.0)
	checkpoint.set("waystone_id", &"vault_sanctum")
	_root.add_child(checkpoint)

	var chest_scene: PackedScene = load(CHEST_SCENE)
	var hall_chest: Node3D = chest_scene.instantiate()
	hall_chest.name = "VaultHallChest"
	hall_chest.position = Vector3(-7.6, 0, -17.5)
	hall_chest.rotation_degrees = Vector3(0, 90, 0)
	hall_chest.set("world_flag", "chest_vault_hall")
	hall_chest.set("contents", {"health_potion": 1, "mana_potion": 1})
	hall_chest.set("message", "Opened Vault Supply Chest: +1 Health Potion, +1 Mana Potion")
	_root.add_child(hall_chest)

	var relic_chest: Node3D = chest_scene.instantiate()
	relic_chest.name = "SanctumRelicChest"
	relic_chest.position = Vector3(0, 0, -65.5)
	relic_chest.set("world_flag", "chest_vault_sanctum")
	relic_chest.set("required_flag", "boss_warden_defeated")
	relic_chest.set("locked_message", "Defeat The Fractured Warden to unseal the Relic Chest.")
	relic_chest.set("contents", {"origin_shard_eldoria": 1, "health_potion": 1, "mana_potion": 1})
	relic_chest.set("message", "Claimed Eldoria Origin Shard + potions!")
	_root.add_child(relic_chest)


func _add_navigation() -> void:
	var source := NavigationMeshSourceGeometryData3D.new()
	_collect_static_meshes(_root, Transform3D.IDENTITY, source)
	var navmesh := NavigationMesh.new()
	navmesh.cell_size = 0.3
	navmesh.cell_height = 0.2
	navmesh.agent_radius = 0.6
	navmesh.agent_height = 1.8
	navmesh.agent_max_climb = 0.4
	navmesh.agent_max_slope = 45.0
	NavigationServer3D.bake_from_source_geometry_data(navmesh, source)
	print("EldoriaVault navigation: ", navmesh.get_polygon_count(), " polygons")
	var region := NavigationRegion3D.new()
	region.name = "NavigationRegion"
	region.navigation_mesh = navmesh
	_root.add_child(region)


func _collect_static_meshes(node: Node, parent_transform: Transform3D, source: NavigationMeshSourceGeometryData3D) -> void:
	for child in node.get_children():
		var node_3d := child as Node3D
		if node_3d == null or not child.scene_file_path.is_empty():
			continue
		var world_transform := parent_transform * node_3d.transform
		var mi := child as MeshInstance3D
		if mi != null and mi.mesh != null and node is StaticBody3D:
			source.add_faces(mi.mesh.get_faces(), world_transform)
		_collect_static_meshes(child, world_transform, source)


func _group(group_name: String) -> Node3D:
	var node := Node3D.new()
	node.name = group_name
	_root.add_child(node)
	return node


func _add_box(parent: Node, node_name: String, size: Vector3, pos: Vector3, rot_deg: Vector3, color: Color) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.name = node_name
	body.position = pos
	body.rotation_degrees = rot_deg
	body.collision_layer = PhysicsLayers.WORLD
	body.collision_mask = 0
	var mesh := BoxMesh.new()
	mesh.size = size
	var mi := MeshInstance3D.new()
	mi.name = "Mesh"
	mi.mesh = mesh
	mi.material_override = _material(color)
	body.add_child(mi)
	var shape := BoxShape3D.new()
	shape.size = size
	var col := CollisionShape3D.new()
	col.name = "Collision"
	col.shape = shape
	body.add_child(col)
	parent.add_child(body)
	return body


func _add_visual_box(parent: Node, node_name: String, size: Vector3, pos: Vector3, rot_deg: Vector3,
		color: Color, emissive: bool = false) -> MeshInstance3D:
	var mesh := BoxMesh.new()
	mesh.size = size
	var mi := MeshInstance3D.new()
	mi.name = node_name
	mi.position = pos
	mi.rotation_degrees = rot_deg
	mi.mesh = mesh
	mi.material_override = _material(color, emissive)
	parent.add_child(mi)
	return mi


func _material(color: Color, emissive: bool = false) -> StandardMaterial3D:
	var key := "%s_%s" % [color.to_html(), str(emissive)]
	if _materials.has(key):
		return _materials[key]
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = 0.88 if not emissive else 0.25
	if emissive:
		mat.emission_enabled = true
		mat.emission = color
		mat.emission_energy_multiplier = 1.8
	_materials[key] = mat
	return mat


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
