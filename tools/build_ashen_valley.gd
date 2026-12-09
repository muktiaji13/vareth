extends SceneTree
## Generates res://scenes/regions/ashen_valley.tscn (Phase 6 Region 2: Ashen Valley — The Broken
## Mountains) using ProceduralTerrain for deterministic low-poly mountain geometry, plus authored
## landmarks, mineable resource veins, Stone Constructs, the Shattered Quarry Rift World Event,
## and Scout Veyra's faction outpost.
## Usage: godot --headless --path . --script res://tools/build_ashen_valley.gd

const OUTPUT := "res://scenes/regions/ashen_valley.tscn"
const TERRAIN_SEED := 202606
const BARRIER_SCENE := "res://scenes/interactables/burnable_barrier.tscn"
const CHEST_SCENE := "res://scenes/interactables/loot_chest.tscn"
const WAYSTONE_SCENE := "res://scenes/interactables/waystone.tscn"
const PORTAL_SCENE := "res://scenes/interactables/zone_portal.tscn"
const NPC_SCENE := "res://scenes/npc/npc.tscn"
const CRAFT_SCENE := "res://scenes/interactables/crafting_station.tscn"
const RESOURCE_SCENE := "res://scenes/interactables/resource_node.tscn"
const EVENT_SCENE := "res://scenes/world/world_event_zone.tscn"
const CONSTRUCT_SCENE := "res://scenes/enemies/stone_construct.tscn"
const PYLON_SCENE := "res://scenes/interactables/elemental_pylon.tscn"
const LORE_SCENE := "res://scenes/interactables/lore_plaque.tscn"

const ASH_LOW := Color(0.28, 0.26, 0.29)
const ASH_MID := Color(0.42, 0.33, 0.28)
const BASALT_RIDGE := Color(0.20, 0.19, 0.23)
const TRAIL_COLOR := Color(0.48, 0.40, 0.34)
const BASALT := Color(0.24, 0.23, 0.27)
const RUIN_STONE := Color(0.36, 0.34, 0.37)
const TIMBER := Color(0.34, 0.22, 0.14)
const CRYSTAL_CYAN := Color(0.28, 0.85, 0.95)
const CRYSTAL_AMBER := Color(0.95, 0.54, 0.22)

var _root: Node3D
var _terrain: ProceduralTerrain
var _materials: Dictionary = {}


func _initialize() -> void:
	_root = Node3D.new()
	_root.name = "AshenValley"

	_build_terrain_data()
	_add_environment()
	_add_terrain_mesh_and_bounds()
	_add_landmarks_and_props()
	_add_spawns_and_enemies()
	_add_interactables_and_events()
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


static func create_ashen_terrain(seed_val: int = TERRAIN_SEED) -> ProceduralTerrain:
	var t := ProceduralTerrain.new()
	t.setup(seed_val, 112.0, 120.0, 4.0, Vector2(0.0, -32.0))
	t.base_height = 0.5
	t.hill_amplitude = 3.8
	t.ridge_amplitude = 10.5
	t.perimeter_wall_height = 14.0
	t.perimeter_margin = 13.0

	# 5 authored playable landmarks blended smoothly into procedural mountain ridges.
	t.add_plateau(Vector2(0.0, 12.0), 8.5, 6.5, 0.0)       # South Pass (Eldoria Gate)
	t.add_plateau(Vector2(22.0, -10.0), 9.0, 7.0, 3.0)     # Warden's Overlook Outpost
	t.add_plateau(Vector2(0.0, -32.0), 13.5, 8.0, -1.0)    # Shattered Quarry Bowl
	t.add_plateau(Vector2(-24.0, -36.0), 8.5, 7.0, 3.5)    # Collapsed Bridge / West Ridge
	t.add_plateau(Vector2(0.0, -68.0), 10.0, 7.5, 2.0)     # Crystal Mine Entrance

	# Interconnecting smooth mountain roads / ramps.
	t.add_road(Vector2(0.0, 12.0), Vector2(0.0, -32.0), 4.2, 5.0, 0.0, -1.0)
	t.add_road(Vector2(0.0, 12.0), Vector2(22.0, -10.0), 3.6, 5.0, 0.0, 3.0)
	t.add_road(Vector2(22.0, -10.0), Vector2(0.0, -32.0), 3.6, 5.0, 3.0, -1.0)
	t.add_road(Vector2(0.0, -32.0), Vector2(-24.0, -36.0), 3.8, 5.0, -1.0, 3.5)
	t.add_road(Vector2(0.0, -32.0), Vector2(0.0, -68.0), 4.2, 5.0, -1.0, 2.0)
	t.build_height_grid()
	return t


func _build_terrain_data() -> void:
	_terrain = create_ashen_terrain(TERRAIN_SEED)


func _h(x: float, z: float) -> float:
	return _terrain.sample_mesh_height(x, z)


func _add_environment() -> void:
	var sky_mat := ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = Color(0.22, 0.24, 0.34)
	sky_mat.sky_horizon_color = Color(0.68, 0.48, 0.38)
	sky_mat.ground_horizon_color = Color(0.46, 0.34, 0.29)
	sky_mat.ground_bottom_color = Color(0.18, 0.16, 0.19)
	var sky := Sky.new()
	sky.sky_material = sky_mat
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.64, 0.54, 0.50)
	env.ambient_light_energy = 0.36
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.fog_enabled = true
	env.fog_light_color = Color(0.58, 0.44, 0.38)
	env.fog_density = 0.0052
	var we := WorldEnvironment.new()
	we.name = "WorldEnvironment"
	we.environment = env
	_root.add_child(we)

	var sun := DirectionalLight3D.new()
	sun.name = "Sun"
	sun.rotation_degrees = Vector3(-36.0, -42.0, 0.0)
	sun.light_color = Color(1.0, 0.85, 0.68)
	sun.light_energy = 0.72
	sun.shadow_enabled = true
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	sun.directional_shadow_max_distance = 75.0
	_root.add_child(sun)


func _add_terrain_mesh_and_bounds() -> void:
	var terrain_group := _group("Terrain")
	var body := StaticBody3D.new()
	body.name = "ValleyGround"
	body.collision_layer = PhysicsLayers.WORLD
	body.collision_mask = 0
	terrain_group.add_child(body)

	var mesh := _terrain.build_mesh(ASH_LOW, ASH_MID, BASALT_RIDGE, TRAIL_COLOR)
	var mi := MeshInstance3D.new()
	mi.name = "TerrainMesh"
	mi.mesh = mesh
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.roughness = 0.94
	mi.material_override = mat
	body.add_child(mi)

	var cs := CollisionShape3D.new()
	cs.name = "TerrainShape"
	cs.shape = _terrain.build_collision_shape()
	body.add_child(cs)

	# Invisible boundary walls at the outer canyon rim (top y = 34 m, well above 19.8 m peak).
	var bounds := _group("Borders")
	_add_collider_only(bounds, "WestWall", Vector3(2.0, 40.0, 120.0), Vector3(-54.0, 14.0, -32.0))
	_add_collider_only(bounds, "EastWall", Vector3(2.0, 40.0, 120.0), Vector3(54.0, 14.0, -32.0))
	_add_collider_only(bounds, "SouthWall", Vector3(112.0, 40.0, 2.0), Vector3(0.0, 14.0, 26.0))
	_add_collider_only(bounds, "NorthWall", Vector3(112.0, 40.0, 2.0), Vector3(0.0, 14.0, -90.0))


func _add_landmarks_and_props() -> void:
	# 1. South Pass Gate back to Eldoria
	var pass_grp := _group("EldoriaPass")
	var y_pass := _h(0.0, 17.5)
	_add_box(pass_grp, "PassPillarW", Vector3(2.0, 5.2, 2.0), Vector3(-3.8, y_pass + 2.6, 17.5), Vector3.ZERO, BASALT)
	_add_box(pass_grp, "PassPillarE", Vector3(2.0, 5.2, 2.0), Vector3(3.8, y_pass + 2.6, 17.5), Vector3.ZERO, BASALT)
	_add_box(pass_grp, "PassLintel", Vector3(10.0, 1.4, 2.4), Vector3(0.0, y_pass + 5.4, 17.5), Vector3.ZERO, BASALT)

	# 2. Warden's Overlook Outpost (East Terrace)
	var outpost := _group("WardensOutpost")
	var y_out := _h(22.0, -10.0)
	_add_box(outpost, "WatchWallN", Vector3(9.0, 2.8, 1.0), Vector3(24.5, y_out + 1.4, -15.5), Vector3.ZERO, RUIN_STONE)
	_add_box(outpost, "WatchWallE", Vector3(1.0, 3.6, 9.0), Vector3(28.5, y_out + 1.8, -11.0), Vector3.ZERO, RUIN_STONE)
	_add_box(outpost, "BannerPost", Vector3(0.35, 5.0, 0.35), Vector3(17.5, y_out + 2.5, -13.5), Vector3.ZERO, TIMBER)
	_add_visual_box(outpost, "BrazierFlame", Vector3(0.7, 0.7, 0.7), Vector3(19.5, y_out + 1.4, -7.2), Vector3.ZERO, CRYSTAL_AMBER, true)
	_add_box(outpost, "BrazierBase", Vector3(1.1, 1.0, 1.1), Vector3(19.5, y_out + 0.5, -7.2), Vector3.ZERO, BASALT)

	# 3. Shattered Quarry Ruins & Mining Timber Frames
	var quarry := _group("ShatteredQuarry")
	var beam_spots: Array[Vector2] = [Vector2(-11.0, -24.0), Vector2(11.5, -26.0), Vector2(12.0, -40.0)]
	for i in beam_spots.size():
		var bp := beam_spots[i]
		var by := _h(bp.x, bp.y)
		_add_box(quarry, "MinePost_%d" % i, Vector3(0.65, 3.8, 0.65), Vector3(bp.x, by + 1.9, bp.y), Vector3(0, 18 * i, 6), TIMBER)

	# 4. Collapsed Bridge & Western Ridge Alcove (burnable barrier guards high-tier chest)
	var ridge := _group("WesternRidge")
	var y_r := _h(-24.0, -36.0)
	_add_box(ridge, "BridgeAbutmentS", Vector3(2.4, 2.6, 1.4), Vector3(-16.5, _h(-16.5, -34.0) + 1.2, -33.0), Vector3.ZERO, RUIN_STONE)
	_add_box(ridge, "BridgeAbutmentN", Vector3(2.4, 2.6, 1.4), Vector3(-16.5, _h(-16.5, -38.0) + 1.2, -39.0), Vector3.ZERO, RUIN_STONE)
	# Sealed ridge niche at x = -32..-26.5, z = -39.5..-32.5 (opening faces +X at x = -26.5)
	_add_box(ridge, "AlcoveNorth", Vector3(6.2, 3.4, 0.8), Vector3(-29.2, y_r + 1.7, -39.5), Vector3.ZERO, BASALT)
	_add_box(ridge, "AlcoveSouth", Vector3(6.2, 3.4, 0.8), Vector3(-29.2, y_r + 1.7, -32.5), Vector3.ZERO, BASALT)
	_add_box(ridge, "AlcoveBack", Vector3(0.8, 3.4, 7.8), Vector3(-32.0, y_r + 1.7, -36.0), Vector3.ZERO, BASALT)
	_add_box(ridge, "AlcoveCheekN", Vector3(0.8, 3.4, 1.8), Vector3(-26.5, y_r + 1.7, -38.8), Vector3.ZERO, BASALT)
	_add_box(ridge, "AlcoveCheekS", Vector3(0.8, 3.4, 1.8), Vector3(-26.5, y_r + 1.7, -33.2), Vector3.ZERO, BASALT)

	# 5. Crystal Mine Entrance (Northern Landmark)
	var mine := _group("CrystalMineFacade")
	var y_m := _h(0.0, -74.0)
	_add_box(mine, "MineWallL", Vector3(8.0, 8.0, 3.0), Vector3(-7.0, y_m + 3.8, -74.5), Vector3.ZERO, BASALT)
	_add_box(mine, "MineWallR", Vector3(8.0, 8.0, 3.0), Vector3(7.0, y_m + 3.8, -74.5), Vector3.ZERO, BASALT)
	_add_box(mine, "MineCrown", Vector3(22.0, 2.8, 3.4), Vector3(0.0, y_m + 8.0, -74.5), Vector3.ZERO, BASALT)
	_add_visual_box(mine, "CrystalSpireL", Vector3(1.1, 4.4, 1.1), Vector3(-5.2, _h(-5.2, -71.0) + 2.0, -71.0), Vector3(8, 20, -10), CRYSTAL_CYAN, true)
	_add_visual_box(mine, "CrystalSpireR", Vector3(1.1, 4.8, 1.1), Vector3(5.2, _h(5.2, -71.0) + 2.2, -71.0), Vector3(-6, -24, 12), CRYSTAL_CYAN, true)

	# 6. Deterministic seeded environment props (basalt boulders & glowing crystal spires)
	var props := _group("EnvironmentProps")
	var rng := RandomNumberGenerator.new()
	rng.seed = TERRAIN_SEED ^ 0xBEEF
	var rock_spots: Array[Vector2] = [
		Vector2(-12, 4), Vector2(12, 5), Vector2(-15, -12), Vector2(-10, -18),
		Vector2(14, -22), Vector2(28, -26), Vector2(-14, -48), Vector2(15, -52),
		Vector2(-12, -62), Vector2(12, -62), Vector2(-32, -22), Vector2(30, 4),
	]
	for i in rock_spots.size():
		var rp := rock_spots[i]
		var ry := _h(rp.x, rp.y)
		var sx := rng.randf_range(1.8, 3.4)
		var sy := rng.randf_range(1.6, 3.6)
		var sz := rng.randf_range(1.8, 3.2)
		var yaw := rng.randf_range(-45.0, 45.0)
		_add_box(props, "BasaltRock_%02d" % i, Vector3(sx, sy, sz), Vector3(rp.x, ry + sy * 0.42, rp.y),
				Vector3(rng.randf_range(-8, 8), yaw, rng.randf_range(-8, 8)), BASALT)
		if i % 3 == 0:
			var col := CRYSTAL_CYAN if (i % 2 == 0) else CRYSTAL_AMBER
			_add_visual_box(props, "CrystalAccent_%02d" % i, Vector3(0.55, 1.9, 0.55),
					Vector3(rp.x + 0.9, ry + 0.95, rp.y - 0.5), Vector3(10, yaw, -12), col, true)


func _add_spawns_and_enemies() -> void:
	var default_spawn := Marker3D.new()
	default_spawn.name = "Spawn_default"
	default_spawn.position = Vector3(0.0, _h(0.0, 11.5) + 0.05, 11.5)
	default_spawn.add_to_group(&"player_spawn", true)
	_root.add_child(default_spawn)

	var from_mine := Marker3D.new()
	from_mine.name = "Spawn_from_mine"
	from_mine.position = Vector3(0.0, _h(0.0, -67.5) + 0.05, -67.5)
	from_mine.rotation_degrees = Vector3(0.0, 180.0, 0.0)
	_root.add_child(from_mine)

	var construct_spawns: Array[Dictionary] = [
		{"name": "Construct_PassRoad", "x": 11.0, "z": -19.0, "yaw": 160.0},
		{"name": "Construct_MineApproach", "x": 3.5, "z": -56.0, "yaw": 180.0},
	]
	for entry in construct_spawns:
		var marker := Marker3D.new()
		marker.name = entry["name"]
		var x := float(entry["x"])
		var z := float(entry["z"])
		marker.position = Vector3(x, _h(x, z) + 0.05, z)
		marker.rotation_degrees = Vector3(0.0, float(entry["yaw"]), 0.0)
		marker.set_meta(&"enemy_scene_path", CONSTRUCT_SCENE)
		marker.add_to_group(&"enemy_spawn", true)
		_root.add_child(marker)


func _add_interactables_and_events() -> void:
	# Portals: Return to Eldoria + Locked Crystal Mine teaser
	var portal_scene: PackedScene = load(PORTAL_SCENE)
	var ret_portal: Node3D = portal_scene.instantiate()
	ret_portal.name = "EldoriaReturnPortal"
	ret_portal.position = Vector3(0.0, _h(0.0, 16.5), 16.5)
	ret_portal.rotation_degrees = Vector3(0.0, 180.0, 0.0)
	ret_portal.set("prompt_text", "Return to Eldoria")
	ret_portal.set("target_zone_id", &"eldoria")
	ret_portal.set("target_spawn_name", &"from_ashen")
	_root.add_child(ret_portal)

	var mine_portal: Node3D = portal_scene.instantiate()
	mine_portal.name = "CrystalMineGate"
	mine_portal.position = Vector3(0.0, _h(0.0, -72.0), -72.0)
	mine_portal.set("prompt_text", "Enter Crystal Mine")
	mine_portal.set("target_zone_id", &"crystal_mine")
	mine_portal.set("target_spawn_name", &"default")
	mine_portal.set("required_flag", "")
	_root.add_child(mine_portal)

	# Waystones (South Pass + Crystal Mine Overlook)
	var waystone_scene: PackedScene = load(WAYSTONE_SCENE)
	var pass_ws: Node3D = waystone_scene.instantiate()
	pass_ws.name = "AshenPassWaystone"
	pass_ws.position = Vector3(-5.5, _h(-5.5, 10.5), 10.5)
	pass_ws.set("waystone_id", &"ashen_pass")
	_root.add_child(pass_ws)

	var mine_ws: Node3D = waystone_scene.instantiate()
	mine_ws.name = "CrystalMineWaystone"
	mine_ws.position = Vector3(-6.0, _h(-6.0, -64.5), -64.5)
	mine_ws.set("waystone_id", &"ashen_mine")
	_root.add_child(mine_ws)

	# Scout Veyra (Faction-reactive NPC at Warden's Overlook) + Field Forge
	var npc_scene: PackedScene = load(NPC_SCENE)
	var veyra: Node3D = npc_scene.instantiate()
	veyra.name = "ScoutVeyra"
	veyra.position = Vector3(22.0, _h(22.0, -10.5), -10.5)
	veyra.rotation_degrees = Vector3(0.0, -55.0, 0.0)
	veyra.set("npc_id", &"scout_veyra")
	veyra.set("display_name", "Scout Veyra")
	veyra.set("dialogue_path", "res://data/dialogue/scout_veyra.json")
	veyra.set("cloak_color", Color(0.68, 0.34, 0.2, 1.0))
	_root.add_child(veyra)

	# Veilbound Envoy Lyra near the Crystal Mine Approach (Main Story Chapter 2 & Veilbound lore)
	var lyra: Node3D = npc_scene.instantiate()
	lyra.name = "EnvoyLyra"
	lyra.position = Vector3(6.2, _h(6.2, -61.5), -61.5)
	lyra.rotation_degrees = Vector3(0.0, 210.0, 0.0)
	lyra.set("npc_id", &"envoy_lyra")
	lyra.set("display_name", "Veilbound Envoy Lyra")
	lyra.set("dialogue_path", "res://data/dialogue/envoy_lyra.json")
	lyra.set("cloak_color", Color(0.52, 0.26, 0.72, 1.0))
	_root.add_child(lyra)

	var lore_scene: PackedScene = load(LORE_SCENE)
	var ashen_lore: Node3D = lore_scene.instantiate()
	ashen_lore.name = "LorePlaque_AshenOath"
	ashen_lore.position = Vector3(18.5, _h(18.5, -13.0), -13.0)
	ashen_lore.rotation_degrees = Vector3(0.0, -35.0, 0.0)
	ashen_lore.set("lore_id", &"ashen_oath")
	ashen_lore.set("title", "Oath of the Quarry Wardens")
	ashen_lore.set("lore_text", "When the Broken Mountains cracked, we sealed the deep crystal shafts against The Hollow. Beware whoever claims the Origin Shard without understanding its cost.")
	_root.add_child(ashen_lore)

	var craft_scene: PackedScene = load(CRAFT_SCENE)
	var forge: Node3D = craft_scene.instantiate()
	forge.name = "AshenFieldForge"
	forge.position = Vector3(25.2, _h(25.2, -12.5), -12.5)
	forge.rotation_degrees = Vector3(0.0, -90.0, 0.0)
	forge.set("prompt_text", "Use Ashen Field Forge")
	_root.add_child(forge)

	# Burnable barrier + Chests
	var barrier_scene: PackedScene = load(BARRIER_SCENE)
	var ridge_barrier: Node3D = barrier_scene.instantiate()
	ridge_barrier.name = "RidgeBarricade"
	ridge_barrier.position = Vector3(-26.5, _h(-26.5, -36.0), -36.0)
	ridge_barrier.rotation_degrees = Vector3(0.0, 90.0, 0.0)
	ridge_barrier.set("world_flag", "barrier_ashen_ridge")
	_root.add_child(ridge_barrier)

	var chest_scene: PackedScene = load(CHEST_SCENE)
	var outpost_chest: Node3D = chest_scene.instantiate()
	outpost_chest.name = "AshenOutpostChest"
	outpost_chest.position = Vector3(25.5, _h(25.5, -7.2), -7.2)
	outpost_chest.rotation_degrees = Vector3(0.0, -120.0, 0.0)
	outpost_chest.set("world_flag", "chest_ashen_outpost")
	outpost_chest.set("contents", {"ashen_iron": 2, "health_potion": 1, "mana_potion": 1})
	outpost_chest.set("message", "Opened Outpost Cache: +2 Ashen Iron Ore, +1 Health Potion, +1 Mana Potion")
	_root.add_child(outpost_chest)

	var ridge_chest: Node3D = chest_scene.instantiate()
	ridge_chest.name = "AshenRidgeChest"
	ridge_chest.position = Vector3(-29.8, _h(-29.8, -36.0), -36.0)
	ridge_chest.rotation_degrees = Vector3(0.0, 90.0, 0.0)
	ridge_chest.set("world_flag", "chest_ashen_ridge")
	ridge_chest.set("contents", {"origin_crystal": 2, "health_potion": 2})
	ridge_chest.set("message", "Opened Ridge Relic Chest: +2 Origin Crystals, +2 Health Potions")
	_root.add_child(ridge_chest)

	# Mineable Resource Nodes (5 Ashen Iron Veins — 2 quarry veins renewable on re-entry to prevent
	# any crafting/quest soft-lock — + 3 persistent Origin Crystal Outcrops)
	var res_scene: PackedScene = load(RESOURCE_SCENE)
	var veins: Array[Dictionary] = [
		{"name": "AshenIronVein_1", "x": -7.5, "z": -16.5, "item": &"ashen_iron", "label": "Ashen Iron Vein", "flag": "ore_ashen_iron_1", "color": CRYSTAL_AMBER},
		{"name": "AshenIronVein_2", "x": 8.5, "z": -30.5, "item": &"ashen_iron", "label": "Ashen Iron Vein", "flag": "", "color": CRYSTAL_AMBER},
		{"name": "AshenIronVein_3", "x": -9.0, "z": -38.5, "item": &"ashen_iron", "label": "Ashen Iron Vein", "flag": "", "color": CRYSTAL_AMBER},
		{"name": "AshenIronVein_4", "x": -21.5, "z": -32.5, "item": &"ashen_iron", "label": "Ashen Iron Vein", "flag": "ore_ashen_iron_4", "color": CRYSTAL_AMBER},
		{"name": "AshenIronVein_5", "x": 7.5, "z": -64.0, "item": &"ashen_iron", "label": "Ashen Iron Vein", "flag": "ore_ashen_iron_5", "color": CRYSTAL_AMBER},
		{"name": "OriginCrystalNode_1", "x": -21.0, "z": -40.0, "item": &"origin_crystal", "label": "Origin Crystal Outcrop", "flag": "ore_origin_crystal_1", "color": CRYSTAL_CYAN},
		{"name": "OriginCrystalNode_2", "x": 6.5, "z": -69.0, "item": &"origin_crystal", "label": "Origin Crystal Outcrop", "flag": "ore_origin_crystal_2", "color": CRYSTAL_CYAN},
		{"name": "OriginCrystalNode_3", "x": -7.5, "z": -69.0, "item": &"origin_crystal", "label": "Origin Crystal Outcrop", "flag": "ore_origin_crystal_3", "color": CRYSTAL_CYAN},
	]
	for v in veins:
		var node: Node3D = res_scene.instantiate()
		node.name = v["name"]
		var vx := float(v["x"])
		var vz := float(v["z"])
		node.position = Vector3(vx, _h(vx, vz), vz)
		node.set("resource_name", v["label"])
		node.set("prompt_text", "Mine " + String(v["label"]))
		node.set("item_id", v["item"])
		node.set("yield_count", 1)
		node.set("xp_reward", 10)
		node.set("world_flag", v["flag"])
		node.set("accent_color", v["color"])
		_root.add_child(node)

	# World Event: Rift Surge in the Shattered Quarry
	var event_scene: PackedScene = load(EVENT_SCENE)
	var rift: Node3D = event_scene.instantiate()
	rift.name = "QuarryRiftEvent"
	var qy := _h(0.0, -32.0)
	rift.position = Vector3(0.0, qy, -32.0)
	rift.set("event_id", &"ashen_quarry_rift")
	rift.set("display_name", "Rift Surge: Shattered Quarry")
	rift.set("world_flag", "event_ashen_quarry_cleared")
	rift.set("enemy_scene_path", CONSTRUCT_SCENE)
	var off_a := Vector3(-6.0, _h(-6.0, -34.0) - qy + 0.05, -2.0)
	var off_b := Vector3(6.0, _h(6.0, -34.0) - qy + 0.05, -2.0)
	var offsets: Array[Vector3] = [off_a, off_b]
	rift.set("spawn_offsets", offsets)
	_root.add_child(rift)

	# Elemental Resonance Puzzle at Crystal Mine Approach: activate Storm + Aether pylons to
	# unseal the Ancient Elemental Vault Cache!
	var pylon_scene: PackedScene = load(PYLON_SCENE)
	var group := PackedStringArray(["pylon_ashen_storm", "pylon_ashen_aether"])
	var storm_pylon: Node3D = pylon_scene.instantiate()
	storm_pylon.name = "StormConduitPylon"
	storm_pylon.position = Vector3(-4.8, _h(-4.8, -66.5), -66.5)
	storm_pylon.set("required_element", &"storm")
	storm_pylon.set("display_name", "Storm Conduit Pylon")
	storm_pylon.set("world_flag", "pylon_ashen_storm")
	storm_pylon.set("element_color", Color(0.96, 0.88, 0.28, 1.0))
	storm_pylon.set("group_flags", group)
	storm_pylon.set("completion_flag", "puzzle_ashen_resonance_solved")
	storm_pylon.set("completion_xp", 100)
	_root.add_child(storm_pylon)

	var aether_pylon: Node3D = pylon_scene.instantiate()
	aether_pylon.name = "AetherResonancePylon"
	aether_pylon.position = Vector3(4.8, _h(4.8, -66.5), -66.5)
	aether_pylon.set("required_element", &"aether")
	aether_pylon.set("display_name", "Aether Resonance Pylon")
	aether_pylon.set("world_flag", "pylon_ashen_aether")
	aether_pylon.set("element_color", Color(0.98, 0.92, 0.62, 1.0))
	aether_pylon.set("group_flags", group)
	aether_pylon.set("completion_flag", "puzzle_ashen_resonance_solved")
	aether_pylon.set("completion_xp", 100)
	_root.add_child(aether_pylon)

	var elem_chest: Node3D = chest_scene.instantiate()
	elem_chest.name = "AshenElementalChest"
	elem_chest.position = Vector3(0.0, _h(0.0, -64.0), -64.0)
	elem_chest.set("world_flag", "chest_ashen_elemental")
	elem_chest.set("required_flag", "puzzle_ashen_resonance_solved")
	elem_chest.set("locked_message", "Sealed by Origin Resonance — activate the Storm (gold) and Aether (radiant) Pylons nearby!")
	elem_chest.set("contents", {"origin_crystal": 3, "mana_potion": 2, "health_potion": 2})
	elem_chest.set("message", "Opened Resonance Cache: +3 Origin Crystals, +2 Mana Potions, +2 Health Potions")
	_root.add_child(elem_chest)


func _add_navigation() -> void:
	var source := NavigationMeshSourceGeometryData3D.new()
	source.add_faces(_terrain.build_collision_shape().get_faces(), Transform3D.IDENTITY)
	_collect_static_meshes(_root, Transform3D.IDENTITY, source)
	var navmesh := NavigationMesh.new()
	navmesh.cell_size = 0.35
	navmesh.cell_height = 0.2
	navmesh.agent_radius = 0.7
	navmesh.agent_height = 2.2
	navmesh.agent_max_climb = 0.6
	navmesh.agent_max_slope = 45.0
	NavigationServer3D.bake_from_source_geometry_data(navmesh, source)
	print("Ashen Valley navigation: ", navmesh.get_polygon_count(), " polygons")
	var region := NavigationRegion3D.new()
	region.name = "NavigationRegion"
	region.navigation_mesh = navmesh
	_root.add_child(region)


func _collect_static_meshes(node: Node, parent_transform: Transform3D, source: NavigationMeshSourceGeometryData3D) -> void:
	var xform := parent_transform * (node as Node3D).transform if node is Node3D else parent_transform
	if node is StaticBody3D:
		if node.name == "ValleyGround":
			return # already added directly from CPU collision faces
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


func _add_collider_only(parent: Node, box_name: String, size: Vector3, pos: Vector3) -> void:
	var body := StaticBody3D.new()
	body.name = box_name
	body.position = pos
	body.collision_layer = PhysicsLayers.WORLD
	body.collision_mask = 0
	parent.add_child(body)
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
		mat.roughness = 0.35 if emissive else 0.92
		if emissive:
			mat.emission_enabled = true
			mat.emission = color
			mat.emission_energy_multiplier = 1.6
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
