extends VarethTestCase
## Unit tests for ProceduralTerrain (determinism, multi-seed sweep, BFS landmark connectivity,
## mesh/collision generation) and RegionDefinition validation.

const BUILD_ASHEN := preload("res://tools/build_ashen_valley.gd")


func test_procedural_terrain_is_deterministic_and_seed_sensitive() -> void:
	var a := BUILD_ASHEN.create_ashen_terrain(202606)
	var b := BUILD_ASHEN.create_ashen_terrain(202606)
	var c := BUILD_ASHEN.create_ashen_terrain(999111)

	var ga := a.build_height_grid()
	var gb := b.build_height_grid()
	var gc := c.build_height_grid()

	check_eq(ga.size(), gb.size(), "same seed produces equal grid length")
	var identical := true
	for i in ga.size():
		if not is_equal_approx(ga[i], gb[i]):
			identical = false
			break
	check(identical, "same seed produces bit-identical heightfield")

	var diffs := 0
	for i in ga.size():
		if absf(ga[i] - gc[i]) > 0.05:
			diffs += 1
	check(diffs > 100, "different seed alters non-flattened mountain heights (%d cells differed)" % diffs)


func test_procedural_terrain_seed_sweep_preserves_landmark_connectivity() -> void:
	var landmarks: Array[Vector2] = [
		Vector2(0.0, 12.0),     # South Pass
		Vector2(22.0, -10.0),   # Warden's Overlook
		Vector2(0.0, -32.0),    # Shattered Quarry
		Vector2(-24.0, -36.0),  # Western Ridge
		Vector2(0.0, -68.0),    # Crystal Mine Entrance
	]
	var failures := 0
	for seed_val in range(100, 130):
		var t := BUILD_ASHEN.create_ashen_terrain(seed_val)
		for i in range(1, landmarks.size()):
			if not t.check_walkable_path(landmarks[0], landmarks[i], 38.0):
				failures += 1
				break
	check_eq(failures, 0, "all 30 swept seeds keep every landmark walkable from South Pass")


func test_procedural_terrain_builds_valid_mesh_and_collision_faces() -> void:
	var t := BUILD_ASHEN.create_ashen_terrain(202606)
	var mesh := t.build_mesh(Color(0.28, 0.26, 0.29), Color(0.42, 0.33, 0.28),
			Color(0.20, 0.19, 0.23), Color(0.48, 0.40, 0.34))
	check(mesh != null and mesh.get_surface_count() == 1, "terrain mesh builds 1 batched surface (1 draw call)")
	var shape := t.build_collision_shape()
	var expected_faces := (t.grid_columns() - 1) * (t.grid_rows() - 1) * 6
	check_eq(shape.get_faces().size(), expected_faces, "collision shape face count matches grid triangles")

	# Verify mesh normals all face upward (+Y) for valid front-face winding.
	var arrays := mesh.surface_get_arrays(0)
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	check(normals.size() > 0, "terrain mesh generated vertex normals")
	var upward_ok := true
	for n in normals:
		if n.y <= 0.0:
			upward_ok = false
			break
	check(upward_ok, "all terrain triangle normals face upward (+Y)")

	# Negative control: steep outer mountain rim is rejected by tight walkable-slope check.
	check(not t.check_walkable_path(Vector2(0.0, 12.0), Vector2(54.0, -32.0), 18.0),
			"walkability negative control rejects steep rim climb at 18 deg limit")

	# Verify mesh height interpolation matches plateau heights at landmark centers.
	check_near(t.sample_mesh_height(0.0, 12.0), 0.0, 0.15, "South Pass plateau sits near y = 0.0")
	check_near(t.sample_mesh_height(22.0, -10.0), 3.0, 0.15, "Warden's Overlook sits near y = 3.0")
	check_near(t.sample_mesh_height(0.0, -32.0), -1.0, 0.15, "Shattered Quarry sits near y = -1.0")


func test_shipped_region_definitions_validate_cleanly() -> void:
	for path in MainGame.DEFAULT_REGION_PATHS:
		var reg := load(path) as RegionDefinition
		check(reg != null, "region loads: " + path)
		if reg != null:
			var problems := reg.validate()
			check_eq(problems.size(), 0, "region '%s' valid (%s)" % [reg.id, ", ".join(problems)])
	# Negative control: invalid RegionDefinition fails validation.
	var broken := RegionDefinition.new()
	broken.scene_path = "res://scenes/does_not_exist.tscn"
	check(broken.validate().size() >= 3, "invalid RegionDefinition reports empty id, name, and missing scene")
