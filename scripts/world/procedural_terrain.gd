class_name ProceduralTerrain
extends RefCounted
## Deterministic, seeded low-poly mountain/valley terrain generator.
## Separates pure heightfield data from faceted ArrayMesh + ConcavePolygonShape3D output so
## tests can verify determinism, height bounds, and BFS walkability without rendering.
##
## Uses an owned integer lattice hash (SplitMix-style) rather than engine-internal RNG so the
## same seed reproduces bit-identical terrain across platforms and Godot versions.

var terrain_seed: int = 202606
var width: float = 112.0
var depth: float = 120.0
var cell_size: float = 4.0
var center := Vector2(0.0, -32.0)
var base_height: float = 0.0
var hill_amplitude: float = 4.5
var ridge_amplitude: float = 11.0
var perimeter_wall_height: float = 13.0
var perimeter_margin: float = 12.0

## Authored playable plateaus: Array of { "center": Vector2, "radius": float, "falloff": float, "height": float }
var plateaus: Array[Dictionary] = []
## Authored smooth corridors: Array of { "a": Vector2, "b": Vector2, "width": float, "falloff": float, "ha": float, "hb": float }
var roads: Array[Dictionary] = []

var _cols: int = 0
var _rows: int = 0
var _heights: PackedFloat32Array = PackedFloat32Array()


func setup(p_seed: int, p_width: float, p_depth: float, p_cell: float, p_center: Vector2) -> void:
	terrain_seed = p_seed
	width = maxf(p_width, p_cell * 2.0)
	depth = maxf(p_depth, p_cell * 2.0)
	cell_size = maxf(p_cell, 0.5)
	center = p_center
	_cols = int(roundf(width / cell_size)) + 1
	_rows = int(roundf(depth / cell_size)) + 1
	_heights = PackedFloat32Array()


func add_plateau(pos: Vector2, radius: float, falloff: float, height: float) -> void:
	plateaus.append({
		"center": pos,
		"radius": maxf(radius, 0.5),
		"falloff": maxf(falloff, 0.5),
		"height": height,
	})


func add_road(a: Vector2, b: Vector2, half_width: float, falloff: float, height_a: float, height_b: float) -> void:
	roads.append({
		"a": a,
		"b": b,
		"width": maxf(half_width, 0.5),
		"falloff": maxf(falloff, 0.5),
		"ha": height_a,
		"hb": height_b,
	})


func grid_columns() -> int:
	return _cols


func grid_rows() -> int:
	return _rows


func cell_to_world(col: int, row: int) -> Vector2:
	var min_x := center.x - width * 0.5
	var min_z := center.y - depth * 0.5
	return Vector2(min_x + float(col) * cell_size, min_z + float(row) * cell_size)


func world_to_cell(x: float, z: float) -> Vector2i:
	var min_x := center.x - width * 0.5
	var min_z := center.y - depth * 0.5
	var c := clampi(int(roundf((x - min_x) / cell_size)), 0, maxi(_cols - 1, 0))
	var r := clampi(int(roundf((z - min_z) / cell_size)), 0, maxi(_rows - 1, 0))
	return Vector2i(c, r)


## Continuous deterministic height at any world (x, z), blending procedural ridges with authored
## playable plateaus and roads so paths remain smooth and navigable.
func sample_height(x: float, z: float) -> float:
	var p := Vector2(x, z)
	# 1. Multi-octave procedural value + ridge noise (two independent seed offsets).
	var low := _fbm(x * 0.022, z * 0.022, 3, terrain_seed)
	var ridge := 1.0 - absf(_fbm(x * 0.038 + 31.7, z * 0.038 - 17.3, 3, terrain_seed ^ 0x5A3C91))
	var h := base_height + low * hill_amplitude + (ridge * ridge) * ridge_amplitude * 0.45

	# 2. Natural mountain rim rising around the region boundary (forms canyon walls).
	var dx := (width * 0.5) - absf(x - center.x)
	var dz := (depth * 0.5) - absf(z - center.y)
	var edge_dist := minf(dx, dz)
	if edge_dist < perimeter_margin:
		var rim_t := 1.0 - clampf(edge_dist / maxf(perimeter_margin, 0.1), 0.0, 1.0)
		h += _smoothstep(rim_t) * perimeter_wall_height

	# 3. Blend authored playable roads and plateaus (weighted smoothstep influence).
	var best_w := 0.0
	var target_h := h
	var total_w := 0.0
	var weighted_h := 0.0

	for road in roads:
		var a: Vector2 = road["a"]
		var b: Vector2 = road["b"]
		var ab := b - a
		var len_sq := ab.length_squared()
		var t := 0.0 if len_sq < 0.0001 else clampf((p - a).dot(ab) / len_sq, 0.0, 1.0)
		var closest := a + ab * t
		var dist := p.distance_to(closest)
		var w := _falloff_weight(dist, float(road["width"]), float(road["falloff"]))
		if w > 0.0:
			var rh := lerpf(float(road["ha"]), float(road["hb"]), _smoothstep(t))
			best_w = maxf(best_w, w)
			total_w += w
			weighted_h += rh * w

	for plat in plateaus:
		var c: Vector2 = plat["center"]
		var dist := p.distance_to(c)
		var w := _falloff_weight(dist, float(plat["radius"]), float(plat["falloff"]))
		if w > 0.0:
			var ph := float(plat["height"])
			best_w = maxf(best_w, w)
			total_w += w
			weighted_h += ph * w

	if total_w > 0.0:
		target_h = weighted_h / total_w
		h = lerpf(h, target_h, best_w)
	return h


## Returns 0..1 road proximity for vertex coloring (1 on road surface, 0 away from road).
func sample_road_mask(x: float, z: float) -> float:
	var p := Vector2(x, z)
	var best := 0.0
	for road in roads:
		var a: Vector2 = road["a"]
		var b: Vector2 = road["b"]
		var ab := b - a
		var len_sq := ab.length_squared()
		var t := 0.0 if len_sq < 0.0001 else clampf((p - a).dot(ab) / len_sq, 0.0, 1.0)
		var dist := p.distance_to(a + ab * t)
		best = maxf(best, _falloff_weight(dist, float(road["width"]) * 0.72, 1.8))
	return best


func build_height_grid() -> PackedFloat32Array:
	_heights.resize(_cols * _rows)
	for r in _rows:
		for c in _cols:
			var wp := cell_to_world(c, r)
			_heights[r * _cols + c] = sample_height(wp.x, wp.y)
	return _heights


func get_grid_height(col: int, row: int) -> float:
	if _heights.is_empty():
		build_height_grid()
	return _heights[clampi(row, 0, _rows - 1) * _cols + clampi(col, 0, _cols - 1)]


## Exact interpolated height on the triangulated mesh surface so props/spawns never float or sink.
func sample_mesh_height(x: float, z: float) -> float:
	if _heights.is_empty():
		build_height_grid()
	var min_x := center.x - width * 0.5
	var min_z := center.y - depth * 0.5
	var fx := clampf((x - min_x) / cell_size, 0.0, float(_cols - 1) - 0.0001)
	var fz := clampf((z - min_z) / cell_size, 0.0, float(_rows - 1) - 0.0001)
	var c := int(floor(fx))
	var r := int(floor(fz))
	var u := fx - float(c)
	var v := fz - float(r)
	var h00 := _heights[r * _cols + c]
	var h10 := _heights[r * _cols + (c + 1)]
	var h01 := _heights[(r + 1) * _cols + c]
	var h11 := _heights[(r + 1) * _cols + (c + 1)]
	# Matches build_mesh diagonal (00-10-11) and (00-11-01): u >= v is upper-right tri.
	if u >= v:
		return h00 + (h10 - h00) * u + (h11 - h10) * v
	return h00 + (h11 - h01) * u + (h01 - h00) * v


## Builds a faceted low-poly vertex-colored ArrayMesh (1 surface = 1 draw call).
func build_mesh(low_color: Color, mid_color: Color, ridge_color: Color, road_color: Color) -> ArrayMesh:
	if _heights.is_empty():
		build_height_grid()
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for r in _rows - 1:
		for c in _cols - 1:
			var p00 := _vertex(c, r)
			var p10 := _vertex(c + 1, r)
			var p01 := _vertex(c, r + 1)
			var p11 := _vertex(c + 1, r + 1)
			_emit_tri(st, p00, p10, p11, low_color, mid_color, ridge_color, road_color)
			_emit_tri(st, p00, p11, p01, low_color, mid_color, ridge_color, road_color)
	return st.commit()


func build_collision_shape() -> ConcavePolygonShape3D:
	if _heights.is_empty():
		build_height_grid()
	var faces := PackedVector3Array()
	faces.resize((_cols - 1) * (_rows - 1) * 6)
	var idx := 0
	for r in _rows - 1:
		for c in _cols - 1:
			var p00 := _vertex(c, r)
			var p10 := _vertex(c + 1, r)
			var p01 := _vertex(c, r + 1)
			var p11 := _vertex(c + 1, r + 1)
			faces[idx] = p00; faces[idx + 1] = p10; faces[idx + 2] = p11
			faces[idx + 3] = p00; faces[idx + 4] = p11; faces[idx + 5] = p01
			idx += 6
	var shape := ConcavePolygonShape3D.new()
	shape.set_faces(faces)
	return shape


## BFS connectivity check over the height grid: returns true if a walkable path with step slope
## <= `max_slope_deg` connects `start_world` to `goal_world`.
func check_walkable_path(start_world: Vector2, goal_world: Vector2, max_slope_deg: float = 38.0) -> bool:
	if _heights.is_empty():
		build_height_grid()
	var start := world_to_cell(start_world.x, start_world.y)
	var goal := world_to_cell(goal_world.x, goal_world.y)
	var max_dh := cell_size * tan(deg_to_rad(max_slope_deg))
	var visited := PackedByteArray()
	visited.resize(_cols * _rows)
	var queue: Array[Vector2i] = [start]
	visited[start.y * _cols + start.x] = 1
	var head := 0
	var dirs: Array[Vector2i] = [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]
	while head < queue.size():
		var cur := queue[head]
		head += 1
		if cur == goal:
			return true
		var h_cur := _heights[cur.y * _cols + cur.x]
		for d in dirs:
			var nxt := cur + d
			if nxt.x < 0 or nxt.x >= _cols or nxt.y < 0 or nxt.y >= _rows:
				continue
			var flat_idx := nxt.y * _cols + nxt.x
			if visited[flat_idx] != 0:
				continue
			var h_nxt := _heights[flat_idx]
			if absf(h_nxt - h_cur) <= max_dh:
				visited[flat_idx] = 1
				queue.append(nxt)
	return false


func _vertex(col: int, row: int) -> Vector3:
	var wp := cell_to_world(col, row)
	return Vector3(wp.x, _heights[row * _cols + col], wp.y)


func _emit_tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3,
		low_color: Color, mid_color: Color, ridge_color: Color, road_color: Color) -> void:
	# Winding order (a, b, c) with upward +Y normal: (c - a) x (b - a)
	var normal := (c - a).cross(b - a).normalized()
	var mid := (a + b + c) / 3.0
	var slope := 1.0 - clampf(normal.y, 0.0, 1.0)
	var elev_t := clampf((mid.y - (base_height - 1.0)) / 9.0, 0.0, 1.0)
	var col := low_color.lerp(mid_color, elev_t)
	col = col.lerp(ridge_color, clampf(slope * 2.2 + maxf(mid.y - 5.5, 0.0) * 0.08, 0.0, 1.0))
	var road_t := sample_road_mask(mid.x, mid.z)
	if road_t > 0.01:
		col = col.lerp(road_color, road_t)
	# Subtle per-triangle facet variation for crisp stylized low-poly look.
	var jitter := (_hash2(int(floor(mid.x * 1.7)), int(floor(mid.z * 1.7)), terrain_seed ^ 0x1337) - 0.5) * 0.06
	col = Color(clampf(col.r + jitter, 0.0, 1.0), clampf(col.g + jitter, 0.0, 1.0),
			clampf(col.b + jitter, 0.0, 1.0), 1.0)
	st.set_normal(normal)
	st.set_color(col)
	st.add_vertex(a)
	st.set_normal(normal)
	st.set_color(col)
	st.add_vertex(b)
	st.set_normal(normal)
	st.set_color(col)
	st.add_vertex(c)


static func _falloff_weight(dist: float, inner_radius: float, falloff: float) -> float:
	if dist <= inner_radius:
		return 1.0
	if dist >= inner_radius + falloff:
		return 0.0
	var t := 1.0 - (dist - inner_radius) / falloff
	return _smoothstep(t)


static func _smoothstep(t: float) -> float:
	var x := clampf(t, 0.0, 1.0)
	return x * x * (3.0 - 2.0 * x)


static func _fbm(x: float, z: float, octaves: int, seed_val: int) -> float:
	var sum := 0.0
	var amp := 1.0
	var freq := 1.0
	var norm := 0.0
	for i in octaves:
		sum += _value_noise(x * freq, z * freq, seed_val + i * 1013) * amp
		norm += amp
		amp *= 0.5
		freq *= 2.03
	return (sum / maxf(norm, 0.0001)) * 2.0 - 1.0


static func _value_noise(x: float, z: float, seed_val: int) -> float:
	var ix := int(floor(x))
	var iz := int(floor(z))
	var fx := _smoothstep(x - float(ix))
	var fz := _smoothstep(z - float(iz))
	var v00 := _hash2(ix, iz, seed_val)
	var v10 := _hash2(ix + 1, iz, seed_val)
	var v01 := _hash2(ix, iz + 1, seed_val)
	var v11 := _hash2(ix + 1, iz + 1, seed_val)
	return lerpf(lerpf(v00, v10, fx), lerpf(v01, v11, fx), fz)


static func _hash2(ix: int, iz: int, seed_val: int) -> float:
	var h := (ix * 374761393 + iz * 668265263 + seed_val * 1442695041) & 0x7FFFFFFF
	h = ((h ^ (h >> 13)) * 1274126177) & 0x7FFFFFFF
	h = h ^ (h >> 16)
	return float(h & 0xFFFF) / 65535.0
