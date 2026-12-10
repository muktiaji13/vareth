class_name SaberSwordTrail
extends MeshInstance3D
## Dual-color dynamic ribbon trail tracking Excalibur's hilt and blade tip during slashes.
## Cyan-blue for wind-infused Light Attacks & Extra Attack; radiant gold for Heavy Attacks & Excalibur.
## Uses a single pre-compiled additive material (zero runtime shader-flag toggles).

enum Palette { CYAN_WIND, GOLDEN_EXCALIBUR }

const MAX_SAMPLES := 14
const SAMPLE_LIFETIME := 0.16

var _mesh := ImmediateMesh.new()
var _mat := StandardMaterial3D.new()
var _emitting := false
var _hilt_anchor: Node3D
var _tip_anchor: Node3D
var _samples: Array[Dictionary] = [] # {hilt: Vector3, tip: Vector3, age: float, c_hilt: Color, c_tip: Color}
var _color_hilt := Color(0.28, 0.82, 1.0, 0.68)
var _color_tip := Color(0.86, 0.98, 1.0, 0.94)


func _ready() -> void:
	top_level = true
	process_mode = Node.PROCESS_MODE_ALWAYS
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mesh = _mesh
	_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_mat.vertex_color_use_as_albedo = true
	_mat.no_depth_test = false
	material_override = _mat


func bind_blade(hilt_anchor: Node3D, tip_anchor: Node3D) -> void:
	_hilt_anchor = hilt_anchor
	_tip_anchor = tip_anchor


func begin_trail(palette: Palette) -> void:
	if palette == Palette.GOLDEN_EXCALIBUR:
		_color_hilt = Color(1.0, 0.68, 0.12, 0.82)
		_color_tip = Color(1.0, 0.97, 0.72, 1.0)
	else:
		_color_hilt = Color(0.22, 0.78, 1.0, 0.65)
		_color_tip = Color(0.85, 0.97, 1.0, 0.92)
	_emitting = true


func end_trail() -> void:
	_emitting = false


func clear_trail() -> void:
	_emitting = false
	_samples.clear()
	_mesh.clear_surfaces()


func _process(delta: float) -> void:
	if delta <= 0.0:
		return
	var i := _samples.size() - 1
	while i >= 0:
		_samples[i]["age"] = float(_samples[i]["age"]) + delta
		if float(_samples[i]["age"]) >= SAMPLE_LIFETIME:
			_samples.remove_at(i)
		i -= 1

	if _emitting and is_instance_valid(_hilt_anchor) and is_instance_valid(_tip_anchor):
		var h_pos := _hilt_anchor.global_position
		var t_pos := _tip_anchor.global_position
		var should_add := _samples.is_empty() \
				or (_samples[0]["tip"] as Vector3).distance_squared_to(t_pos) > 0.002
		if should_add:
			_samples.push_front({
				"hilt": h_pos,
				"tip": t_pos,
				"age": 0.0,
				"c_hilt": _color_hilt,
				"c_tip": _color_tip,
			})
			if _samples.size() > MAX_SAMPLES:
				_samples.pop_back()

	_rebuild_ribbon()


func _rebuild_ribbon() -> void:
	_mesh.clear_surfaces()
	if _samples.size() < 2:
		return
	_mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP, _mat)
	for s in _samples:
		var life := clampf(1.0 - float(s["age"]) / SAMPLE_LIFETIME, 0.0, 1.0)
		var ch: Color = s["c_hilt"]
		var ct: Color = s["c_tip"]
		ch.a *= life * life
		ct.a *= life
		_mesh.surface_set_color(ch)
		_mesh.surface_add_vertex(s["hilt"] as Vector3)
		_mesh.surface_set_color(ct)
		_mesh.surface_add_vertex(s["tip"] as Vector3)
	_mesh.surface_end()
