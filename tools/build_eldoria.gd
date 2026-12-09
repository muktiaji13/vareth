extends SceneTree
## Generates res://scenes/regions/eldoria.tscn (Phase 4 vertical slice: Eldoria Village +
## Whispering Woods + Sunken Vault entrance).
## Usage: godot --headless --path . --script res://tools/build_eldoria.gd

const OUTPUT := "res://scenes/regions/eldoria.tscn"
const BARRIER_SCENE := "res://scenes/interactables/burnable_barrier.tscn"
const CHEST_SCENE := "res://scenes/interactables/loot_chest.tscn"
const PICKUP_SCENE := "res://scenes/interactables/loot_pickup.tscn"
const WAYSTONE_SCENE := "res://scenes/interactables/waystone.tscn"
const PORTAL_SCENE := "res://scenes/interactables/zone_portal.tscn"
const NPC_SCENE := "res://scenes/npc/npc.tscn"
const CRAFT_SCENE := "res://scenes/interactables/crafting_station.tscn"

const GRASS := Color(0.22, 0.4, 0.2)
const ROAD := Color(0.46, 0.37, 0.26)
const COBBLE := Color(0.36, 0.37, 0.41)
const STONE := Color(0.38, 0.4, 0.45)
const RUIN := Color(0.32, 0.34, 0.4)
const WOOD := Color(0.38, 0.24, 0.13)
const ROOF := Color(0.52, 0.22, 0.17)
const PLASTER := Color(0.72, 0.68, 0.6)
const TRUNK := Color(0.3, 0.19, 0.11)
const LEAF_A := Color(0.14, 0.34, 0.17)
const LEAF_B := Color(0.19, 0.42, 0.21)
const CLIFF := Color(0.28, 0.3, 0.3)

var _root: Node3D
var _materials: Dictionary = {}


func _initialize() -> void:
	_root = Node3D.new()
	_root.name = "Eldoria"

	_add_environment()
	_add_ground_and_road()
	_add_village()
	_add_woods()
	_add_alcove()
	_add_ashen_pass()
	_add_vault_entrance()
	_add_perimeter()
	_add_spawns_and_enemies()
	_add_npcs_and_interactables()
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
	var sky_mat := ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = Color(0.28, 0.52, 0.86)
	sky_mat.sky_horizon_color = Color(0.72, 0.82, 0.9)
	sky_mat.ground_horizon_color = Color(0.58, 0.66, 0.55)
	sky_mat.ground_bottom_color = Color(0.22, 0.32, 0.22)
	var sky := Sky.new()
	sky.sky_material = sky_mat
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.58, 0.65, 0.76)
	env.ambient_light_energy = 0.34
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.fog_enabled = true
	env.fog_light_color = Color(0.62, 0.72, 0.82)
	env.fog_density = 0.0045
	var we := WorldEnvironment.new()
	we.name = "WorldEnvironment"
	we.environment = env
	_root.add_child(we)

	var sun := DirectionalLight3D.new()
	sun.name = "Sun"
	sun.rotation_degrees = Vector3(-42.0, 28.0, 0.0)
	sun.light_color = Color(1.0, 0.95, 0.86)
	sun.light_energy = 0.68
	sun.shadow_enabled = true
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	sun.directional_shadow_max_distance = 65.0
	_root.add_child(sun)


func _add_ground_and_road() -> void:
	var terrain := _group("Terrain")
	# Main flat meadow ground: x in [-30, 30], z in [-66, 24]
	_add_box(terrain, "Ground", Vector3(64, 1.0, 94), Vector3(0, -0.5, -21), Vector3.ZERO, GRASS)
	# Village cobblestone plaza (visual layer flush at y = 0.01, no separate collision bump)
	_add_visual_box(terrain, "VillageSquare", Vector3(22, 0.04, 22), Vector3(0, 0.0, 4), Vector3.ZERO, COBBLE)
	# Dirt road north from village to Sunken Vault
	_add_visual_box(terrain, "NorthRoad", Vector3(5.2, 0.04, 52), Vector3(0, 0.0, -30), Vector3.ZERO, ROAD)
	# Side trail to eastern brush alcove
	_add_visual_box(terrain, "EastTrail", Vector3(13, 0.04, 3.6), Vector3(8.5, 0.0, -25.5), Vector3.ZERO, ROAD)
	# Mountain trail west toward Ashen Pass (Region 2)
	_add_visual_box(terrain, "WestPassTrail", Vector3(21, 0.04, 3.8), Vector3(-13.0, 0.0, -34.0), Vector3.ZERO, ROAD)


func _add_village() -> void:
	var village := _group("Village")
	# Three cozy low-poly cottages framing the square
	_add_cottage(village, "CottageWest", Vector3(-13, 0, 5), 90.0)
	_add_cottage(village, "CottageEast", Vector3(13, 0, 5), -90.0)
	_add_cottage(village, "CottageSouth", Vector3(0, 0, 17), 0.0)
	# Central carved village lantern/monument
	_add_box(village, "CenterPlinth", Vector3(2.4, 0.4, 2.4), Vector3(0, 0.2, -1.5), Vector3.ZERO, STONE)
	_add_cylinder(village, "CenterColumn", 0.45, 2.4, Vector3(0, 1.6, -1.5), STONE)
	_add_visual_box(village, "CenterLantern", Vector3(0.65, 0.65, 0.65), Vector3(0, 3.05, -1.5), Vector3.ZERO, Color(0.98, 0.8, 0.35), true)
	# Village north gate archway into Whispering Woods
	_add_box(village, "GateLeft", Vector3(1.1, 4.2, 1.1), Vector3(-3.4, 2.1, -8), Vector3.ZERO, STONE)
	_add_box(village, "GateRight", Vector3(1.1, 4.2, 1.1), Vector3(3.4, 2.1, -8), Vector3.ZERO, STONE)
	_add_box(village, "GateLintel", Vector3(8.2, 0.9, 1.3), Vector3(0, 4.4, -8), Vector3.ZERO, WOOD)
	# Low wooden fence sections flanking the gate
	_add_box(village, "FenceLeft", Vector3(8.0, 1.1, 0.4), Vector3(-8.2, 0.55, -8), Vector3.ZERO, WOOD)
	_add_box(village, "FenceRight", Vector3(8.0, 1.1, 0.4), Vector3(8.2, 0.55, -8), Vector3.ZERO, WOOD)


func _add_cottage(parent: Node, cottage_name: String, pos: Vector3, yaw_deg: float) -> void:
	var house := Node3D.new()
	house.name = cottage_name
	house.position = pos
	house.rotation_degrees = Vector3(0, yaw_deg, 0)
	parent.add_child(house)
	_add_box(house, "Walls", Vector3(6.0, 3.2, 4.8), Vector3(0, 1.6, 0), Vector3.ZERO, PLASTER)
	# Pitched prism roof (visual)
	var roof_mesh := PrismMesh.new()
	roof_mesh.size = Vector3(6.8, 2.0, 5.4)
	var roof := MeshInstance3D.new()
	roof.name = "Roof"
	roof.position = Vector3(0, 4.2, 0)
	roof.mesh = roof_mesh
	roof.material_override = _material(ROOF)
	house.add_child(roof)
	_add_visual_box(house, "Door", Vector3(1.1, 2.1, 0.12), Vector3(0, 1.05, -2.42), Vector3.ZERO, WOOD)


func _add_woods() -> void:
	var woods := _group("WhisperingWoods")
	# Stylized low-poly trees lining Whispering Woods (collision on trunks only).
	var tree_spots: Array[Vector3] = [
		Vector3(-9, 0, -14), Vector3(-16, 0, -17), Vector3(-11, 0, -21), Vector3(-18, 0, -27),
		Vector3(-9, 0, -31), Vector3(-15, 0, -37), Vector3(-11, 0, -44), Vector3(-17, 0, -49),
		Vector3(-8, 0, -51), Vector3(-21, 0, -12), Vector3(-22, 0, -29), Vector3(-20, 0, -43),
		Vector3(9, 0, -14), Vector3(15, 0, -16), Vector3(10, 0, -19), Vector3(11, 0, -33),
		Vector3(17, 0, -36), Vector3(14, 0, -43), Vector3(9, 0, -48), Vector3(19, 0, -47),
		Vector3(21, 0, -13), Vector3(22, 0, -39), Vector3(-13, 0, -55), Vector3(13, 0, -54),
	]
	for i in tree_spots.size():
		_add_tree(woods, "Tree_%02d" % i, tree_spots[i], 0.9 + float(i % 4) * 0.16, i % 2 == 0)

	# Mid-woods ruined archway landmark
	_add_box(woods, "RuinArchLeft", Vector3(1.2, 4.4, 1.2), Vector3(-4.0, 2.2, -31), Vector3.ZERO, RUIN)
	_add_box(woods, "RuinArchRight", Vector3(1.2, 4.4, 1.2), Vector3(4.0, 2.2, -31), Vector3.ZERO, RUIN)
	_add_box(woods, "RuinArchTop", Vector3(9.4, 0.9, 1.4), Vector3(0, 4.6, -31), Vector3.ZERO, RUIN)

	# Decorative boulders
	_add_box(woods, "RockWest", Vector3(2.4, 1.4, 2.0), Vector3(-12.5, 0.7, -26.5), Vector3(6, 22, 0), STONE)
	_add_box(woods, "RockEast", Vector3(2.2, 1.3, 2.2), Vector3(11.5, 0.65, -40.5), Vector3(0, -18, 5), STONE)


func _add_tree(parent: Node, tree_name: String, pos: Vector3, scale_val: float, alt_color: bool) -> void:
	var tree := Node3D.new()
	tree.name = tree_name
	tree.position = pos
	parent.add_child(tree)
	_add_cylinder(tree, "Trunk", 0.35 * scale_val, 2.6 * scale_val, Vector3(0, 1.3 * scale_val, 0), TRUNK)
	var leaf_color := LEAF_A if alt_color else LEAF_B
	for layer in 2:
		var cone := CylinderMesh.new()
		cone.top_radius = 0.05
		cone.bottom_radius = (2.0 - layer * 0.45) * scale_val
		cone.height = (2.4 - layer * 0.3) * scale_val
		cone.radial_segments = 7
		cone.rings = 1
		var mi := MeshInstance3D.new()
		mi.name = "Canopy_%d" % layer
		mi.position = Vector3(0, (3.1 + layer * 1.45) * scale_val, 0)
		mi.mesh = cone
		mi.material_override = _material(leaf_color)
		tree.add_child(mi)


func _add_alcove() -> void:
	var alcove := _group("EasternBrushAlcove")
	# Stone alcove at x = 15..22, z = -22..-29, cheek walls narrow the opening to 3.8 m so
	# the 4.0 m WoodsBarricade seals it completely until burned.
	_add_box(alcove, "NorthWall", Vector3(7.0, 3.2, 0.8), Vector3(18.5, 1.6, -29.0), Vector3.ZERO, RUIN)
	_add_box(alcove, "SouthWall", Vector3(7.0, 3.2, 0.8), Vector3(18.5, 1.6, -22.0), Vector3.ZERO, RUIN)
	_add_box(alcove, "BackWall", Vector3(0.8, 3.2, 7.8), Vector3(22.0, 1.6, -25.5), Vector3.ZERO, RUIN)
	_add_box(alcove, "NorthCheek", Vector3(0.8, 3.2, 1.8), Vector3(15.2, 1.6, -28.3), Vector3.ZERO, RUIN)
	_add_box(alcove, "SouthCheek", Vector3(0.8, 3.2, 1.8), Vector3(15.2, 1.6, -22.7), Vector3.ZERO, RUIN)
	var barrier_scene: PackedScene = load(BARRIER_SCENE)
	var barrier: Node3D = barrier_scene.instantiate()
	barrier.name = "WoodsBarricade"
	barrier.position = Vector3(15.2, 0, -25.5)
	barrier.rotation_degrees = Vector3(0, 90, 0)
	barrier.set("world_flag", "barrier_eldoria_alcove")
	alcove.add_child(barrier)


func _add_ashen_pass() -> void:
	var pass_gate := _group("AshenPassGate")
	# Dark basalt mountain-pass archway on Eldoria's western border leading to Ashen Valley.
	var basalt := Color(0.24, 0.23, 0.27)
	_add_box(pass_gate, "PillarNorth", Vector3(2.2, 5.2, 2.2), Vector3(-23.2, 2.6, -37.2), Vector3.ZERO, basalt)
	_add_box(pass_gate, "PillarSouth", Vector3(2.2, 5.2, 2.2), Vector3(-23.2, 2.6, -30.8), Vector3.ZERO, basalt)
	_add_box(pass_gate, "ArchLintel", Vector3(2.6, 1.4, 9.2), Vector3(-23.2, 5.5, -34.0), Vector3.ZERO, basalt)
	_add_visual_box(pass_gate, "CairnEmber", Vector3(0.55, 0.55, 0.55), Vector3(-21.8, 1.6, -37.2), Vector3.ZERO, Color(0.96, 0.52, 0.2), true)
	var portal_scene: PackedScene = load(PORTAL_SCENE)
	var portal: Node3D = portal_scene.instantiate()
	portal.name = "AshenValleyPortal"
	portal.position = Vector3(-21.6, 0, -34.0)
	portal.rotation_degrees = Vector3(0, 90, 0)
	portal.set("prompt_text", "Travel to Ashen Valley")
	portal.set("target_zone_id", &"ashen_valley")
	portal.set("target_spawn_name", &"default")
	pass_gate.add_child(portal)


func _add_vault_entrance() -> void:
	var vault := _group("VaultEntrance")
	_add_box(vault, "FacadeLeft", Vector3(7.0, 6.0, 2.2), Vector3(-5.8, 3.0, -58.5), Vector3.ZERO, RUIN)
	_add_box(vault, "FacadeRight", Vector3(7.0, 6.0, 2.2), Vector3(5.8, 3.0, -58.5), Vector3.ZERO, RUIN)
	_add_box(vault, "FacadeTop", Vector3(18.6, 2.2, 2.6), Vector3(0, 6.2, -58.5), Vector3.ZERO, RUIN)
	var portal_scene: PackedScene = load(PORTAL_SCENE)
	var portal: Node3D = portal_scene.instantiate()
	portal.name = "SunkenVaultPortal"
	portal.position = Vector3(0, 0, -56.2)
	portal.set("prompt_text", "Enter Sunken Vault")
	portal.set("target_zone_id", &"eldoria_vault")
	portal.set("target_spawn_name", &"default")
	vault.add_child(portal)


func _add_perimeter() -> void:
	var borders := _group("Borders")
	_add_box(borders, "WestCliff", Vector3(2.0, 5.0, 88), Vector3(-26, 2.5, -20), Vector3.ZERO, CLIFF)
	_add_box(borders, "EastCliff", Vector3(2.0, 5.0, 88), Vector3(26, 2.5, -20), Vector3.ZERO, CLIFF)
	_add_box(borders, "SouthCliff", Vector3(54, 5.0, 2.0), Vector3(0, 2.5, 22), Vector3.ZERO, CLIFF)
	_add_box(borders, "NorthCliff", Vector3(54, 5.0, 2.0), Vector3(0, 2.5, -62), Vector3.ZERO, CLIFF)


func _add_spawns_and_enemies() -> void:
	var default_spawn := Marker3D.new()
	default_spawn.name = "Spawn_default"
	default_spawn.position = Vector3(0, 0.05, 8)
	default_spawn.add_to_group(&"player_spawn", true)
	_root.add_child(default_spawn)

	var from_vault := Marker3D.new()
	from_vault.name = "Spawn_from_vault"
	from_vault.position = Vector3(0, 0.05, -52)
	from_vault.rotation_degrees = Vector3(0, 180, 0)
	_root.add_child(from_vault)

	var village_return := Marker3D.new()
	village_return.name = "Spawn_village_return"
	village_return.position = Vector3(-2, 0.05, 6)
	_root.add_child(village_return)

	var from_ashen := Marker3D.new()
	from_ashen.name = "Spawn_from_ashen"
	from_ashen.position = Vector3(-18.0, 0.05, -34.0)
	from_ashen.rotation_degrees = Vector3(0, -90, 0)
	_root.add_child(from_ashen)

	var spawns: Array[Dictionary] = [
		{"name": "WoodsBeast_1", "pos": Vector3(-4.5, 0.05, -21), "yaw": 180.0},
		{"name": "WoodsBeast_2", "pos": Vector3(5.0, 0.05, -37), "yaw": 180.0},
		{"name": "WoodsBeast_3", "pos": Vector3(-5.0, 0.05, -45), "yaw": 160.0},
	]
	for entry in spawns:
		var marker := Marker3D.new()
		marker.name = entry["name"]
		marker.position = entry["pos"]
		marker.rotation_degrees = Vector3(0, entry["yaw"], 0)
		marker.add_to_group(&"enemy_spawn", true)
		_root.add_child(marker)


func _add_npcs_and_interactables() -> void:
	var npc_scene: PackedScene = load(NPC_SCENE)
	var rowan: Node3D = npc_scene.instantiate()
	rowan.name = "ElderRowan"
	rowan.position = Vector3(-3.5, 0, 1.5)
	rowan.rotation_degrees = Vector3(0, 25, 0)
	rowan.set("npc_id", &"elder_rowan")
	rowan.set("display_name", "Elder Rowan")
	rowan.set("dialogue_path", "res://data/dialogue/elder_rowan.json")
	rowan.set("cloak_color", Color(0.22, 0.34, 0.64, 1.0))
	_root.add_child(rowan)

	var kael: Node3D = npc_scene.instantiate()
	kael.name = "KaelApothecary"
	kael.position = Vector3(4.2, 0, 2.0)
	kael.rotation_degrees = Vector3(0, -25, 0)
	kael.set("npc_id", &"kael_apothecary")
	kael.set("display_name", "Kael the Apothecary")
	kael.set("dialogue_path", "res://data/dialogue/kael_apothecary.json")
	kael.set("cloak_color", Color(0.2, 0.52, 0.36, 1.0))
	_root.add_child(kael)

	var waystone_scene: PackedScene = load(WAYSTONE_SCENE)
	var waystone: Node3D = waystone_scene.instantiate()
	waystone.name = "VillageWaystone"
	waystone.position = Vector3(-7.0, 0, 5.5)
	waystone.set("waystone_id", &"eldoria_village")
	_root.add_child(waystone)

	var craft_scene: PackedScene = load(CRAFT_SCENE)
	var forge: Node3D = craft_scene.instantiate()
	forge.name = "EldoriaForge"
	forge.position = Vector3(7.0, 0, -1.5)
	forge.rotation_degrees = Vector3(0, -25, 0)
	_root.add_child(forge)

	var chest_scene: PackedScene = load(CHEST_SCENE)
	var village_chest: Node3D = chest_scene.instantiate()
	village_chest.name = "VillageSupplyChest"
	village_chest.position = Vector3(7.0, 0, 5.5)
	village_chest.rotation_degrees = Vector3(0, -35, 0)
	village_chest.set("world_flag", "chest_village_supply")
	village_chest.set("contents", {"health_potion": 1, "mana_potion": 1})
	village_chest.set("message", "Opened Village Supply Chest: +1 Health Potion, +1 Mana Potion")
	_root.add_child(village_chest)

	var hidden_chest: Node3D = chest_scene.instantiate()
	hidden_chest.name = "WoodsHiddenChest"
	hidden_chest.position = Vector3(19.5, 0, -25.5)
	hidden_chest.rotation_degrees = Vector3(0, -90, 0)
	hidden_chest.set("world_flag", "chest_woods_hidden")
	hidden_chest.set("contents", {"health_potion": 2, "mana_potion": 2, "moonleaf_herb": 2})
	hidden_chest.set("message", "Opened Hidden Alcove Chest: +2 Health Potions, +2 Mana Potions, +2 Moonleaf Herbs")
	_root.add_child(hidden_chest)

	# Wild Moonleaf Herbs have no world_flag so they regrow on zone re-entry (preventing crafting/quest soft-locks).
	var pickup_scene: PackedScene = load(PICKUP_SCENE)
	for i in 3:
		var herb_positions: Array[Vector3] = [
			Vector3(-10.5, 0, -25.5),
			Vector3(9.5, 0, -39.5),
			Vector3(-8.5, 0, -49.0),
		]
		var herb: Node3D = pickup_scene.instantiate()
		herb.name = "MoonleafHerb_%d" % (i + 1)
		herb.position = herb_positions[i]
		herb.set("item_id", &"moonleaf_herb")
		herb.set("count", 1)
		herb.set("world_flag", "")
		herb.set("prompt_text", "Gather Moonleaf Herb")
		herb.set("message", "Gathered Moonleaf Herb")
		herb.set("tint", Color(0.35, 0.9, 0.56, 1.0))
		_root.add_child(herb)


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
	print("Eldoria navigation: ", navmesh.get_polygon_count(), " polygons")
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


# --- Builders ---------------------------------------------------------------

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


func _add_cylinder(parent: Node, node_name: String, radius: float, height: float, pos: Vector3, color: Color) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.name = node_name
	body.position = pos
	body.collision_layer = PhysicsLayers.WORLD
	body.collision_mask = 0
	var mesh := CylinderMesh.new()
	mesh.top_radius = radius
	mesh.bottom_radius = radius
	mesh.height = height
	mesh.radial_segments = 8
	mesh.rings = 1
	var mi := MeshInstance3D.new()
	mi.name = "Mesh"
	mi.mesh = mesh
	mi.material_override = _material(color)
	body.add_child(mi)
	var shape := CylinderShape3D.new()
	shape.radius = radius
	shape.height = height
	var col := CollisionShape3D.new()
	col.name = "Collision"
	col.shape = shape
	body.add_child(col)
	parent.add_child(body)
	return body


func _material(color: Color, emissive: bool = false) -> StandardMaterial3D:
	var key := "%s_%s" % [color.to_html(), str(emissive)]
	if _materials.has(key):
		return _materials[key]
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = 0.88 if not emissive else 0.3
	if emissive:
		mat.emission_enabled = true
		mat.emission = color
		mat.emission_energy_multiplier = 1.6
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
