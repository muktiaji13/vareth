extends SceneTree
## Generates res://scenes/dungeon/crystal_mine.tscn (Phase 8 Dungeon 2: Crystal Mine — Heart of
## the Fracture): Shattered Drift, Resonant Gallery (Frost/Flame & Aether Codex puzzles),
## Sanctum Waystone, The Hollow Guardian boss arena, and The Origin Nexus convergence altar.
## Usage: godot --headless --path . --script res://tools/build_crystal_mine.gd

const OUTPUT := "res://scenes/dungeon/crystal_mine.tscn"
const BARRIER_SCENE := "res://scenes/interactables/burnable_barrier.tscn"
const CHEST_SCENE := "res://scenes/interactables/loot_chest.tscn"
const WAYSTONE_SCENE := "res://scenes/interactables/waystone.tscn"
const PORTAL_SCENE := "res://scenes/interactables/zone_portal.tscn"
const RESOURCE_SCENE := "res://scenes/interactables/resource_node.tscn"
const PYLON_SCENE := "res://scenes/interactables/elemental_pylon.tscn"
const LORE_SCENE := "res://scenes/interactables/lore_plaque.tscn"
const NPC_SCENE := "res://scenes/npc/npc.tscn"
const BOSS_SCENE := "res://scenes/bosses/hollow_guardian.tscn"
const CONSTRUCT_SCENE := "res://scenes/enemies/stone_construct.tscn"

const FLOOR_DARK := Color(0.16, 0.16, 0.21)
const WALL_OBSIDIAN := Color(0.19, 0.18, 0.25)
const PILLAR_STONE := Color(0.26, 0.25, 0.33)
const CRYSTAL_CYAN := Color(0.28, 0.88, 0.98)
const CRYSTAL_VIOLET := Color(0.7, 0.35, 1.0)
const CRYSTAL_GOLD := Color(0.98, 0.86, 0.42)

var _root: Node3D
var _materials: Dictionary = {}


func _initialize() -> void:
	_root = Node3D.new()
	_root.name = "CrystalMine"

	_add_environment()
	_add_geometry()
	_add_spawns_and_enemies()
	_add_interactables_and_boss()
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
	env.background_color = Color(0.06, 0.06, 0.11)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.48, 0.56, 0.72)
	env.ambient_light_energy = 0.42
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.fog_enabled = true
	env.fog_light_color = Color(0.14, 0.14, 0.24)
	env.fog_density = 0.008
	var we := WorldEnvironment.new()
	we.name = "WorldEnvironment"
	we.environment = env
	_root.add_child(we)

	var light := DirectionalLight3D.new()
	light.name = "MineLight"
	light.rotation_degrees = Vector3(-58.0, 22.0, 0.0)
	light.light_color = Color(0.76, 0.86, 1.0)
	light.light_energy = 0.55
	light.shadow_enabled = true
	light.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	light.directional_shadow_max_distance = 55.0
	_root.add_child(light)


func _add_geometry() -> void:
	var geo := _group("Architecture")
	# Continuous dungeon floor covering all 3 chambers (z in [-74, 14], x in [-19, 19])
	_add_box(geo, "MainFloor", Vector3(38.0, 1.0, 88.0), Vector3(0.0, -0.5, -30.0), Vector3.ZERO, FLOOR_DARK)
	# Subtle illuminated center crystal strip leading from entrance to the Origin Nexus
	_add_visual_box(geo, "CenterVein", Vector3(2.4, 0.04, 76.0), Vector3(0.0, 0.0, -30.0), Vector3.ZERO, Color(0.24, 0.34, 0.46))

	# Chamber 1: Shattered Drift (x = -11..11, z = 12..-12)
	_add_box(geo, "DriftSouthWall", Vector3(24.0, 7.0, 1.5), Vector3(0.0, 3.5, 12.2), Vector3.ZERO, WALL_OBSIDIAN)
	_add_box(geo, "DriftWestWall", Vector3(1.5, 7.0, 25.0), Vector3(-11.5, 3.5, 0.0), Vector3.ZERO, WALL_OBSIDIAN)
	_add_box(geo, "DriftEastWall", Vector3(1.5, 7.0, 25.0), Vector3(11.5, 3.5, 0.0), Vector3.ZERO, WALL_OBSIDIAN)
	_add_box(geo, "DriftNorthL", Vector3(12.6, 7.0, 1.5), Vector3(-9.25, 3.5, -12.0), Vector3.ZERO, WALL_OBSIDIAN)
	_add_box(geo, "DriftNorthR", Vector3(12.6, 7.0, 1.5), Vector3(9.25, 3.5, -12.0), Vector3.ZERO, WALL_OBSIDIAN)

	# Chamber 2: Resonant Gallery (x = -14..14, z = -12..-39)
	_add_box(geo, "GalleryWestWall", Vector3(1.5, 7.0, 28.0), Vector3(-14.2, 3.5, -25.5), Vector3.ZERO, WALL_OBSIDIAN)
	_add_box(geo, "GalleryEastWall", Vector3(1.5, 7.0, 28.0), Vector3(14.2, 3.5, -25.5), Vector3.ZERO, WALL_OBSIDIAN)
	# Narrowed passage at z = -39 sealed by MineSealedPassage BurnableBarrier (4m wide opening: x = -2..2)
	_add_box(geo, "SanctumGateL", Vector3(16.6, 7.0, 1.6), Vector3(-10.3, 3.5, -39.0), Vector3.ZERO, WALL_OBSIDIAN)
	_add_box(geo, "SanctumGateR", Vector3(16.6, 7.0, 1.6), Vector3(10.3, 3.5, -39.0), Vector3.ZERO, WALL_OBSIDIAN)
	_add_box(geo, "SanctumGateTop", Vector3(6.0, 2.2, 1.8), Vector3(0.0, 5.9, -39.0), Vector3.ZERO, WALL_OBSIDIAN)

	# Chamber 3: The Hollow Heart — Boss Arena & Origin Nexus (x = -17..17, z = -40..-73)
	_add_box(geo, "BossWestWall", Vector3(1.5, 8.5, 34.0), Vector3(-17.2, 4.25, -56.0), Vector3.ZERO, WALL_OBSIDIAN)
	_add_box(geo, "BossEastWall", Vector3(1.5, 8.5, 34.0), Vector3(17.2, 4.25, -56.0), Vector3.ZERO, WALL_OBSIDIAN)
	_add_box(geo, "BossNorthWall", Vector3(36.0, 8.5, 1.5), Vector3(0.0, 4.25, -73.0), Vector3.ZERO, WALL_OBSIDIAN)

	# Tactical crystal cover pillars in the boss arena
	var pillars: Array[Vector3] = [
		Vector3(-9.5, 0.0, -49.0), Vector3(9.5, 0.0, -49.0),
		Vector3(-9.5, 0.0, -62.0), Vector3(9.5, 0.0, -62.0),
	]
	for i in pillars.size():
		var p := pillars[i]
		_add_box(geo, "ArenaPillar_%d" % i, Vector3(2.2, 6.5, 2.2), Vector3(p.x, 3.25, p.z), Vector3.ZERO, PILLAR_STONE)
		_add_visual_box(geo, "PillarCrystal_%d" % i, Vector3(0.7, 2.8, 0.7), Vector3(p.x, 7.4, p.z),
				Vector3(8, 25 * i, -8), CRYSTAL_CYAN if i % 2 == 0 else CRYSTAL_VIOLET, true)

	# Radiant Origin Nexus frame behind the boss
	_add_box(geo, "NexusDais", Vector3(6.5, 0.35, 5.0), Vector3(0.0, 0.175, -69.5), Vector3.ZERO, PILLAR_STONE)
	_add_visual_box(geo, "NexusSpireL", Vector3(0.9, 5.4, 0.9), Vector3(-3.4, 2.7, -70.5), Vector3(0, 15, 10), CRYSTAL_GOLD, true)
	_add_visual_box(geo, "NexusSpireR", Vector3(0.9, 5.4, 0.9), Vector3(3.4, 2.7, -70.5), Vector3(0, -15, -10), CRYSTAL_GOLD, true)


func _add_spawns_and_enemies() -> void:
	var spawn := Marker3D.new()
	spawn.name = "Spawn_default"
	spawn.position = Vector3(0.0, 0.05, 8.0)
	spawn.add_to_group(&"player_spawn", true)
	_root.add_child(spawn)

	var spawns: Array[Dictionary] = [
		{"name": "Construct_Drift", "pos": Vector3(-3.5, 0.05, -4.0), "yaw": 165.0},
		{"name": "Construct_Gallery", "pos": Vector3(4.5, 0.05, -29.0), "yaw": 195.0},
	]
	for entry in spawns:
		var marker := Marker3D.new()
		marker.name = entry["name"]
		marker.position = entry["pos"]
		marker.rotation_degrees = Vector3(0.0, float(entry["yaw"]), 0.0)
		marker.set_meta(&"enemy_scene_path", CONSTRUCT_SCENE)
		marker.add_to_group(&"enemy_spawn", true)
		_root.add_child(marker)


func _add_interactables_and_boss() -> void:
	# Exit back to Ashen Valley + Post-Boss quick return to Eldoria
	var portal_scene: PackedScene = load(PORTAL_SCENE)
	var exit_portal: Node3D = portal_scene.instantiate()
	exit_portal.name = "MineExitPortal"
	exit_portal.position = Vector3(0.0, 0.0, 10.6)
	exit_portal.rotation_degrees = Vector3(0.0, 180.0, 0.0)
	exit_portal.set("prompt_text", "Exit to Ashen Valley")
	exit_portal.set("target_zone_id", &"ashen_valley")
	exit_portal.set("target_spawn_name", &"from_mine")
	_root.add_child(exit_portal)

	var ret_portal: Node3D = portal_scene.instantiate()
	ret_portal.name = "MineReturnPortal"
	ret_portal.position = Vector3(11.5, 0.0, -68.0)
	ret_portal.set("prompt_text", "Return to Eldoria Village")
	ret_portal.set("target_zone_id", &"eldoria")
	ret_portal.set("target_spawn_name", &"village_return")
	ret_portal.set("required_flag", "boss_hollow_guardian_defeated")
	ret_portal.set("locked_message", "Sealed until The Hollow Guardian is defeated.")
	_root.add_child(ret_portal)

	# Sanctum Waystone before Boss
	var ws_scene: PackedScene = load(WAYSTONE_SCENE)
	var ws: Node3D = ws_scene.instantiate()
	ws.name = "MineSanctumWaystone"
	ws.position = Vector3(-6.8, 0.0, -34.5)
	ws.set("waystone_id", &"crystal_mine_sanctum")
	_root.add_child(ws)

	# Burnable barrier sealing the Sanctum entrance
	var barrier_scene: PackedScene = load(BARRIER_SCENE)
	var barrier: Node3D = barrier_scene.instantiate()
	barrier.name = "MineSealedPassage"
	barrier.position = Vector3(0.0, 0.0, -39.0)
	barrier.set("world_flag", "barrier_mine_sanctum")
	_root.add_child(barrier)

	# Gallery Puzzle (Frost + Flame -> MineGalleryChest) + Codex Aether Pylon (-> MineCodexChest)
	var pylon_scene: PackedScene = load(PYLON_SCENE)
	var gallery_group := PackedStringArray(["pylon_mine_frost", "pylon_mine_flame"])
	var frost_pylon: Node3D = pylon_scene.instantiate()
	frost_pylon.name = "MineFrostPylon"
	frost_pylon.position = Vector3(-6.0, 0.0, -23.0)
	frost_pylon.set("required_element", &"frost")
	frost_pylon.set("display_name", "Frost Conduit Pylon")
	frost_pylon.set("world_flag", "pylon_mine_frost")
	frost_pylon.set("element_color", Color(0.45, 0.85, 1.0, 1.0))
	frost_pylon.set("group_flags", gallery_group)
	frost_pylon.set("completion_flag", "puzzle_mine_gallery_solved")
	frost_pylon.set("completion_xp", 100)
	_root.add_child(frost_pylon)

	var flame_pylon: Node3D = pylon_scene.instantiate()
	flame_pylon.name = "MineFlamePylon"
	flame_pylon.position = Vector3(6.0, 0.0, -23.0)
	flame_pylon.set("required_element", &"flame")
	flame_pylon.set("display_name", "Flame Conduit Pylon")
	flame_pylon.set("world_flag", "pylon_mine_flame")
	flame_pylon.set("element_color", Color(1.0, 0.52, 0.16, 1.0))
	flame_pylon.set("group_flags", gallery_group)
	flame_pylon.set("completion_flag", "puzzle_mine_gallery_solved")
	flame_pylon.set("completion_xp", 100)
	_root.add_child(flame_pylon)

	var codex_pylon: Node3D = pylon_scene.instantiate()
	codex_pylon.name = "MineCodexPylon"
	codex_pylon.position = Vector3(11.0, 0.0, -26.5)
	codex_pylon.set("required_element", &"aether")
	codex_pylon.set("display_name", "Ancient Codex Pylon")
	codex_pylon.set("world_flag", "pylon_mine_codex")
	codex_pylon.set("element_color", CRYSTAL_GOLD)
	codex_pylon.set("group_flags", PackedStringArray(["pylon_mine_codex"]))
	codex_pylon.set("completion_flag", "puzzle_mine_codex_solved")
	codex_pylon.set("completion_xp", 80)
	_root.add_child(codex_pylon)

	# Chests: Gallery Cache, Hidden Codex Reliquary, and Core Origin Shard Chest
	var chest_scene: PackedScene = load(CHEST_SCENE)
	var gal_chest: Node3D = chest_scene.instantiate()
	gal_chest.name = "MineGalleryChest"
	gal_chest.position = Vector3(0.0, 0.0, -20.5)
	gal_chest.set("world_flag", "chest_mine_gallery")
	gal_chest.set("required_flag", "puzzle_mine_gallery_solved")
	gal_chest.set("locked_message", "Sealed — strike both the Frost (blue) and Flame (orange) Pylons nearby!")
	gal_chest.set("contents", {"health_potion": 2, "mana_potion": 2, "origin_crystal": 2})
	gal_chest.set("message", "Opened Gallery Supply Chest: +2 Health Potions, +2 Mana Potions, +2 Origin Crystals")
	_root.add_child(gal_chest)

	var codex_chest: Node3D = chest_scene.instantiate()
	codex_chest.name = "MineCodexChest"
	codex_chest.position = Vector3(11.0, 0.0, -22.0)
	codex_chest.rotation_degrees = Vector3(0.0, -90.0, 0.0)
	codex_chest.set("world_flag", "chest_mine_codex")
	codex_chest.set("required_flag", "puzzle_mine_codex_solved")
	codex_chest.set("locked_message", "Sealed by ancient Aether — resonate the golden Codex Pylon nearby with Aether Shield!")
	codex_chest.set("contents", {"origin_codex": 1, "mana_potion": 1})
	codex_chest.set("message", "Claimed Codex of the First Fracture! Its pages reveal Harmonic Synthesis.")
	_root.add_child(codex_chest)

	var core_chest: Node3D = chest_scene.instantiate()
	core_chest.name = "MineCoreRelicChest"
	core_chest.position = Vector3(-6.0, 0.0, -68.0)
	core_chest.set("world_flag", "chest_mine_core")
	core_chest.set("required_flag", "boss_hollow_guardian_defeated")
	core_chest.set("locked_message", "Sealed while The Hollow Guardian stands.")
	core_chest.set("contents", {"origin_shard_ashen": 1, "origin_crystal": 3})
	core_chest.set("message", "Claimed Origin Shard (Ashen Core)! Approach The Origin Nexus to decide Vareth's fate.")
	_root.add_child(core_chest)

	# Mineable Crystal Outcrop in Shattered Drift
	var res_scene: PackedScene = load(RESOURCE_SCENE)
	var vein: Node3D = res_scene.instantiate()
	vein.name = "MineCrystalVein_1"
	vein.position = Vector3(7.5, 0.0, -2.5)
	vein.set("resource_name", "Origin Crystal Outcrop")
	vein.set("prompt_text", "Mine Origin Crystal Outcrop")
	vein.set("item_id", &"origin_crystal")
	vein.set("yield_count", 1)
	vein.set("xp_reward", 15)
	vein.set("world_flag", "ore_mine_crystal_1")
	vein.set("accent_color", CRYSTAL_CYAN)
	_root.add_child(vein)

	# Lore Plaques revealing the true cause of The Fracture and The Hollow
	var lore_scene: PackedScene = load(LORE_SCENE)
	var lore1: Node3D = lore_scene.instantiate()
	lore1.name = "LorePlaque_FractureDecree"
	lore1.position = Vector3(-7.5, 0.0, 3.5)
	lore1.rotation_degrees = Vector3(0.0, 45.0, 0.0)
	lore1.set("lore_id", &"fracture_decree")
	lore1.set("title", "Decree of the Arch-Mages")
	lore1.set("lore_text", "Three centuries ago the Council tried to shackle The Origin for endless power. The Fracture was no accident — it was hubris breaking the sky.")
	_root.add_child(lore1)

	var lore2: Node3D = lore_scene.instantiate()
	lore2.name = "LorePlaque_HollowTruth"
	lore2.position = Vector3(-11.0, 0.0, -26.0)
	lore2.rotation_degrees = Vector3(0.0, 90.0, 0.0)
	lore2.set("lore_id", &"hollow_truth")
	lore2.set("title", "Chronicle of The Hollow")
	lore2.set("lore_text", "The Hollow Guardian was once the Mine's keeper, twisted by Rift anomalies. Only Harmonic Synthesis — balancing the shards without cages — can heal Vareth cleanly.")
	_root.add_child(lore2)

	# Boss: The Hollow Guardian (faces south toward entering player)
	var boss_scene: PackedScene = load(BOSS_SCENE)
	var boss: Node3D = boss_scene.instantiate()
	boss.name = "HollowGuardian"
	boss.position = Vector3(0.0, 0.05, -56.0)
	boss.rotation_degrees = Vector3(0.0, 180.0, 0.0)
	_root.add_child(boss)

	# The Origin Nexus (final story convergence altar)
	var npc_scene: PackedScene = load(NPC_SCENE)
	var nexus: Node3D = npc_scene.instantiate()
	nexus.name = "OriginNexus"
	nexus.position = Vector3(0.0, 0.35, -69.5)
	nexus.set("npc_id", &"origin_nexus")
	nexus.set("display_name", "The Origin Nexus")
	nexus.set("prompt_text", "Commune with The Origin Nexus")
	nexus.set("dialogue_path", "res://data/dialogue/origin_nexus.json")
	nexus.set("cloak_color", CRYSTAL_GOLD)
	_root.add_child(nexus)


func _add_navigation() -> void:
	var source := NavigationMeshSourceGeometryData3D.new()
	_collect_static_meshes(_root, Transform3D.IDENTITY, source)
	var navmesh := NavigationMesh.new()
	navmesh.cell_size = 0.3
	navmesh.cell_height = 0.2
	navmesh.agent_radius = 0.95
	navmesh.agent_height = 3.1
	navmesh.agent_max_climb = 0.4
	navmesh.agent_max_slope = 45.0
	NavigationServer3D.bake_from_source_geometry_data(navmesh, source)
	print("Crystal Mine navigation: ", navmesh.get_polygon_count(), " polygons")
	var region := NavigationRegion3D.new()
	region.name = "NavigationRegion"
	region.navigation_mesh = navmesh
	_root.add_child(region)


func _collect_static_meshes(node: Node, parent_transform: Transform3D, source: NavigationMeshSourceGeometryData3D) -> void:
	if node is BurnableBarrier:
		return # removable barrier must not permanently carve out the navmesh
	var xform := parent_transform * (node as Node3D).transform if node is Node3D else parent_transform
	if node is StaticBody3D:
		for child in node.get_children():
			if child is MeshInstance3D and (child as MeshInstance3D).mesh != null:
				source.add_mesh((child as MeshInstance3D).mesh, xform * (child as MeshInstance3D).transform)
		return
	for child in node.get_children():
		_collect_static_meshes(child, xform, source)


func _group(group_name: String) -> Node3D:
	var g := Node3D.new()
	g.name = group_name
	_root.add_child(g)
	return g


func _add_box(parent: Node, box_name: String, size: Vector3, pos: Vector3, rot_deg: Vector3, color: Color) -> void:
	var body := StaticBody3D.new()
	body.name = box_name
	body.position = pos
	body.rotation_degrees = rot_deg
	body.collision_layer = PhysicsLayers.WORLD
	body.collision_mask = 0
	parent.add_child(body)
	var mi := MeshInstance3D.new()
	mi.name = "Mesh"
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.material_override = _material(color)
	body.add_child(mi)
	var cs := CollisionShape3D.new()
	cs.name = "Shape"
	var bs := BoxShape3D.new()
	bs.size = size
	cs.shape = bs
	body.add_child(cs)


func _add_visual_box(parent: Node, box_name: String, size: Vector3, pos: Vector3, rot_deg: Vector3,
		color: Color, emissive: bool = false) -> void:
	var mi := MeshInstance3D.new()
	mi.name = box_name
	mi.position = pos
	mi.rotation_degrees = rot_deg
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.material_override = _material(color, emissive)
	parent.add_child(mi)


func _material(color: Color, emissive: bool = false) -> StandardMaterial3D:
	var key := "%s_%s" % [color.to_html(), str(emissive)]
	if not _materials.has(key):
		var mat := StandardMaterial3D.new()
		mat.albedo_color = color
		mat.roughness = 0.35 if emissive else 0.9
		if emissive:
			mat.emission_enabled = true
			mat.emission = color
			mat.emission_energy_multiplier = 1.8
		_materials[key] = mat
	return _materials[key]


func _set_owner_recursive(node: Node, owner_root: Node) -> void:
	for child in node.get_children():
		child.owner = owner_root
		if child.scene_file_path.is_empty():
			_set_owner_recursive(child, owner_root)


func _count_nodes(node: Node) -> int:
	var n := 1
	for child in node.get_children():
		n += _count_nodes(child)
	return n
