class_name SaberVfx
extends Node3D
## Complete procedural 3D VFX system for Saber (Altria Pendragon) Combat Kit:
## - Skill 1 (Command of the King): blade wind wisps, ground command ring, rising golden buff aura.
## - Skill 2 (Dragon's Core / Mana Burst): ground burst shockwave, vertical golden pillars, persistent blade glow.
## - Skill 3 (Shining Path): descending cyan sky beam, ground wind swirl, converging golden orbs & sparkles.
## - Extra Attack (Invisible Air Thrust): blade wind spiral, hilt golden star flare, wind vortex tunnel
##   + air distortion shader, ground cracks, rock debris, upward wind detonation column.
## - Ultimate (Excalibur): Phase 1 golden vortex + rising orbs + wind shatter + air distortion;
##   Phase 2 white-gold slash flash & crescent wave; Phase 3 towering 28m golden Sky Pillar + spinning
##   shockwave halos + scorched glowing ground cracks + slow drifting embers.
##
## Low-end safe: Compatibility renderer friendly, zero runtime StandardMaterial3D feature-flag flips,
## all spawned temporary nodes self-free cleanly (zero orphan leaks).

const AIR_DISTORTION_SHADER_PATH := "res://assets/materials/air_distortion.gdshader"

var _player: PlayerController
var _air_distortion_shader: Shader
var _blade_glow: MeshInstance3D
var _blade_glow_mat: StandardMaterial3D
var _blade_wind_swirl: Node3D
var _hilt_flare: Node3D
var _atk_aura_root: Node3D
var _atk_motes: Array[MeshInstance3D] = []
var _ult_charge_root: Node3D
var _ult_vortex_ring: MeshInstance3D
var _ult_distortion: MeshInstance3D
var _ult_orbs: Array[MeshInstance3D] = []
var _time := 0.0
var _blade_empower_active := false
var _blade_excalibur_blaze := false
var _atk_aura_active := false
var _ult_charge_active := false
var _active_world_fx: Array[Node] = []


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_player = get_parent() as PlayerController
	_air_distortion_shader = load(AIR_DISTORTION_SHADER_PATH) as Shader
	_build_persistent_player_auras()


func _exit_tree() -> void:
	for fx in _active_world_fx:
		if is_instance_valid(fx):
			fx.queue_free()
	_active_world_fx.clear()


func attach_blade_effects(sword_attachment: Node3D) -> void:
	if sword_attachment == null or not is_instance_valid(sword_attachment):
		return
	# Persistent warm golden empowerment sheath along Excalibur's blade (Skill 2 & Excalibur).
	_blade_glow = MeshInstance3D.new()
	_blade_glow.name = &"BladeEmpowerGlow"
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.025
	cyl.bottom_radius = 0.055
	cyl.height = 0.98
	cyl.radial_segments = 8
	_blade_glow.mesh = cyl
	_blade_glow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# Positioned along Excalibur's blade (+X in wrist_r after sword's +68° Y rotation, let's attach inside Excalibur!)
	_blade_glow.position = Vector3(0.0, 0.0, 0.56)
	_blade_glow.rotation_degrees = Vector3(90.0, 0.0, 0.0)
	_blade_glow_mat = _make_add_mat(Color(1.0, 0.78, 0.22, 0.55))
	_blade_glow.material_override = _blade_glow_mat
	_blade_glow.visible = false
	sword_attachment.add_child(_blade_glow)

	# Spiraling cyan wind wisps wrapped tightly around the blade (Skill 1 & Extra Attack wind-up).
	_blade_wind_swirl = Node3D.new()
	_blade_wind_swirl.name = &"BladeWindSwirl"
	_blade_wind_swirl.visible = false
	for i in 3:
		var ring := MeshInstance3D.new()
		var torus := TorusMesh.new()
		torus.inner_radius = 0.07 + i * 0.02
		torus.outer_radius = 0.11 + i * 0.025
		torus.rings = 10
		torus.ring_segments = 6
		ring.mesh = torus
		ring.position = Vector3(0.0, 0.0, 0.24 + i * 0.28)
		ring.rotation_degrees = Vector3(72.0, i * 45.0, 18.0)
		ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		ring.material_override = _make_add_mat(Color(0.55, 0.92, 1.0, 0.72))
		_blade_wind_swirl.add_child(ring)
	sword_attachment.add_child(_blade_wind_swirl)

	# Sharp 4-point golden anticipation star-flare at the sword's hilt!
	_hilt_flare = Node3D.new()
	_hilt_flare.name = &"HiltAnticipationFlare"
	_hilt_flare.position = Vector3(0.0, 0.0, 0.05)
	_hilt_flare.visible = false
	var flare_mat := _make_add_mat(Color(1.0, 0.92, 0.45, 0.95))
	for rot_z in [0.0, 90.0, 45.0, -45.0]:
		var spike := MeshInstance3D.new()
		var box := BoxMesh.new()
		box.size = Vector3(0.52 if absf(rot_z) < 50.0 else 0.34, 0.035, 0.035)
		spike.mesh = box
		spike.rotation_degrees = Vector3(0.0, 0.0, rot_z)
		spike.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		spike.material_override = flare_mat
		_hilt_flare.add_child(spike)
	sword_attachment.add_child(_hilt_flare)


func set_attack_buff_aura(active: bool) -> void:
	_atk_aura_active = active
	if _atk_aura_root != null:
		_atk_aura_root.visible = active


func set_weapon_empower(active: bool) -> void:
	_blade_empower_active = active
	_refresh_blade_glow_state()


func set_excalibur_blaze(active: bool) -> void:
	_blade_excalibur_blaze = active
	_refresh_blade_glow_state()


func _refresh_blade_glow_state() -> void:
	if _blade_glow == null:
		return
	_blade_glow.visible = _blade_empower_active or _blade_excalibur_blaze
	if _blade_excalibur_blaze:
		_blade_glow.scale = Vector3(1.85, 1.15, 1.85)
		_blade_glow_mat.albedo_color = Color(1.0, 0.96, 0.65, 0.92)
	elif _blade_empower_active:
		_blade_glow.scale = Vector3(1.1, 1.0, 1.1)
		_blade_glow_mat.albedo_color = Color(1.0, 0.74, 0.18, 0.58)


func _process(delta: float) -> void:
	_time += delta
	if _blade_glow != null and _blade_glow.visible:
		var pulse := 0.85 + 0.25 * sin(_time * (14.0 if _blade_excalibur_blaze else 6.5))
		if _blade_excalibur_blaze:
			_blade_glow.scale = Vector3(1.75 * pulse, 1.18, 1.75 * pulse)
		else:
			_blade_glow.scale = Vector3(1.05 * pulse, 1.0, 1.05 * pulse)
	if _blade_wind_swirl != null and _blade_wind_swirl.visible:
		_blade_wind_swirl.rotation.z += delta * 14.0
	if _atk_aura_active and _atk_aura_root != null:
		_atk_aura_root.rotation.y += delta * 1.4
		for i in _atk_motes.size():
			var m := _atk_motes[i]
			var phase := fmod(_time * 1.15 + float(i) * 0.21, 1.0)
			var ang := float(i) * 1.05 + _time * 1.2
			var rad := 0.45 + 0.18 * sin(phase * PI)
			m.position = Vector3(cos(ang) * rad, 0.15 + phase * 1.65, sin(ang) * rad)
			var s := sin(phase * PI) * 0.95
			m.scale = Vector3(s, s * 1.6, s)
	if _ult_charge_active and _ult_charge_root != null:
		if _ult_vortex_ring != null:
			_ult_vortex_ring.rotation.y -= delta * 5.2
		if _ult_distortion != null:
			_ult_distortion.rotation.y += delta * 2.6
		for i in _ult_orbs.size():
			var orb := _ult_orbs[i]
			var phase := fmod(_time * 1.45 + float(i) * 0.13, 1.0)
			var ang := float(i) * 0.785 - _time * 2.8
			var rad := lerpf(2.3, 0.55, phase)
			orb.position = Vector3(cos(ang) * rad, 0.1 + phase * 2.5, sin(ang) * rad)
			var sc := sin(phase * PI) * 1.15
			orb.scale = Vector3.ONE * maxf(sc, 0.05)


# --- Skill 1: Command of the King -------------------------------------------

func play_command_of_the_king() -> void:
	# 1. Brief white-blue wind wisps swirling around blade as raised.
	if _blade_wind_swirl != null:
		_blade_wind_swirl.visible = true
		var tw_w := create_tween()
		tw_w.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
		tw_w.tween_interval(0.45)
		tw_w.tween_callback(func() -> void:
			if is_instance_valid(_blade_wind_swirl):
				_blade_wind_swirl.visible = false)

	# 2. Thin translucent golden-white command ring expanding along the ground.
	var fx := _spawn_world_fx(_player.global_position + Vector3(0.0, 0.08, 0.0), 0.75)
	var ring := _add_torus(fx, 0.35, 0.44, Color(1.0, 0.92, 0.62, 0.85))
	var inner_wind := _add_torus(fx, 0.25, 0.34, Color(0.65, 0.92, 1.0, 0.65))
	var tw := fx.create_tween().set_parallel(true)
	tw.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	tw.tween_property(ring, "scale", Vector3(6.5, 0.5, 6.5), 0.55).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)
	tw.tween_property(ring.material_override, "albedo_color:a", 0.0, 0.65)
	tw.tween_property(inner_wind, "scale", Vector3(4.2, 1.4, 4.2), 0.45).set_ease(Tween.EASE_OUT)
	tw.tween_property(inner_wind.material_override, "albedo_color:a", 0.0, 0.50)


# --- Skill 2: Dragon's Core / Mana Burst ------------------------------------

func play_dragons_core() -> void:
	var fx := _spawn_world_fx(_player.global_position + Vector3(0.0, 0.08, 0.0), 1.0)
	# 1. High-impact golden-orange ground shockwave expanding rapidly across the floor.
	var wave := _add_torus(fx, 0.3, 0.52, Color(1.0, 0.58, 0.12, 0.92))
	var core_flash := _add_sphere(fx, 0.5, Color(1.0, 0.78, 0.28, 0.80))
	core_flash.position.y = 0.9
	var tw := fx.create_tween().set_parallel(true)
	tw.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	tw.tween_property(wave, "scale", Vector3(7.8, 0.4, 7.8), 0.48).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_EXPO)
	tw.tween_property(wave.material_override, "albedo_color:a", 0.0, 0.62)
	tw.tween_property(core_flash, "scale", Vector3(3.4, 3.4, 3.4), 0.38).set_ease(Tween.EASE_OUT)
	tw.tween_property(core_flash.material_override, "albedo_color:a", 0.0, 0.42)

	# 2. Sharp vertical golden energy streaks & thin pillars shooting upward around Saber.
	for i in 8:
		var ang := float(i) * TAU / 8.0
		var r := 0.85 + (0.35 if i % 2 == 0 else 0.0)
		var pillar := _add_cylinder(fx, 0.04, 0.10, 0.8, Color(1.0, 0.74, 0.18, 0.88))
		pillar.position = Vector3(cos(ang) * r, 0.35, sin(ang) * r)
		var delay := float(i % 3) * 0.04
		var pt := fx.create_tween().set_parallel(true)
		pt.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
		pt.tween_property(pillar, "scale", Vector3(0.6, 5.2 + float(i % 3), 0.6), 0.45).set_delay(delay).set_ease(Tween.EASE_OUT)
		pt.tween_property(pillar, "position:y", 2.4 + float(i % 2) * 0.7, 0.55).set_delay(delay)
		pt.tween_property(pillar.material_override, "albedo_color:a", 0.0, 0.65).set_delay(delay + 0.12)


# --- Skill 3: Shining Path --------------------------------------------------

func play_shining_path() -> void:
	var fx := _spawn_world_fx(_player.global_position, 1.35)
	# 1. Bright cyan-blue vertical sky light pillar descending from above.
	var sky_beam := _add_cylinder(fx, 0.85, 1.15, 16.0, Color(0.32, 0.86, 1.0, 0.62))
	sky_beam.position.y = 14.0
	var inner_beam := _add_cylinder(fx, 0.32, 0.45, 16.0, Color(0.85, 0.98, 1.0, 0.85))
	inner_beam.position.y = 14.0

	# 2. Rotating ground wind swirl ring circulating around her feet.
	var wind_ring := _add_torus(fx, 0.95, 1.28, Color(0.45, 0.90, 1.0, 0.78))
	wind_ring.position.y = 0.12

	var tw := fx.create_tween().set_parallel(true)
	tw.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	tw.tween_property(sky_beam, "position:y", 8.0, 0.22).set_ease(Tween.EASE_OUT)
	tw.tween_property(inner_beam, "position:y", 8.0, 0.22).set_ease(Tween.EASE_OUT)
	tw.tween_property(sky_beam, "scale", Vector3(0.25, 1.0, 0.25), 0.75).set_delay(0.35)
	tw.tween_property(sky_beam.material_override, "albedo_color:a", 0.0, 0.85).set_delay(0.32)
	tw.tween_property(inner_beam.material_override, "albedo_color:a", 0.0, 0.75).set_delay(0.28)
	tw.tween_property(wind_ring, "rotation:y", TAU * 2.2, 0.95)
	tw.tween_property(wind_ring, "scale", Vector3(1.65, 1.0, 1.65), 0.65)
	tw.tween_property(wind_ring.material_override, "albedo_color:a", 0.0, 0.75).set_delay(0.30)

	# 3. Cyan light transitions into golden energy orbs absorbed into chest & lingering sparkles!
	for i in 10:
		var ang := float(i) * TAU / 10.0
		var orb := _add_sphere(fx, 0.11, Color(1.0, 0.86, 0.32, 0.95))
		orb.position = Vector3(cos(ang) * 1.9, 0.4 + float(i % 4) * 0.55, sin(ang) * 1.9)
		var ot := fx.create_tween().set_parallel(true)
		ot.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
		ot.tween_property(orb, "position", Vector3(0.0, 1.15, 0.0), 0.48).set_delay(0.22 + float(i % 3) * 0.05).set_ease(Tween.EASE_IN)
		ot.tween_property(orb, "scale", Vector3.ONE * 0.15, 0.50).set_delay(0.26 + float(i % 3) * 0.05)
		ot.tween_property(orb.material_override, "albedo_color:a", 0.0, 0.25).set_delay(0.62)

	for i in 6:
		var ang := float(i) * TAU / 6.0 + 0.35
		var spark := _add_box(fx, Vector3(0.08, 0.08, 0.08), Color(1.0, 0.95, 0.68, 0.9))
		spark.position = Vector3(cos(ang) * 1.1, 0.9 + float(i % 3) * 0.45, sin(ang) * 1.1)
		spark.rotation_degrees = Vector3(45, 45, 45)
		var st := fx.create_tween().set_parallel(true)
		st.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
		st.tween_property(spark, "position:y", spark.position.y + 0.85, 0.85).set_delay(0.35)
		st.tween_property(spark.material_override, "albedo_color:a", 0.0, 0.65).set_delay(0.60)


# --- Extra Attack: Invisible Air Thrust -------------------------------------

func play_extra_windup() -> void:
	if _blade_wind_swirl != null:
		_blade_wind_swirl.visible = true
	if _hilt_flare != null:
		_hilt_flare.visible = true
		_hilt_flare.scale = Vector3.ONE * 0.25
		var tw := _hilt_flare.create_tween()
		tw.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
		tw.tween_property(_hilt_flare, "scale", Vector3.ONE * 1.65, 0.12).set_ease(Tween.EASE_OUT)
		tw.tween_property(_hilt_flare, "scale", Vector3.ONE * 0.1, 0.10)
		tw.tween_callback(func() -> void:
			if is_instance_valid(_hilt_flare):
				_hilt_flare.visible = false)


func stop_extra_windup() -> void:
	if _blade_wind_swirl != null:
		_blade_wind_swirl.visible = false
	if _hilt_flare != null:
		_hilt_flare.visible = false


func play_extra_thrust_and_detonation(origin: Vector3, forward: Vector3) -> void:
	stop_extra_windup()
	var dir := Vector3(forward.x, 0.0, forward.z).normalized()
	if dir.length_squared() < 0.01:
		dir = Vector3.FORWARD
	var yaw := atan2(-dir.x, -dir.z)
	var fx := _spawn_world_fx(origin, 1.15)
	fx.rotation.y = yaw

	# 1. Conical spiraling white-blue Wind Vortex Tunnel + Air Distortion refraction cone!
	var tunnel := _add_cylinder(fx, 0.95, 0.18, 4.6, Color(0.55, 0.92, 1.0, 0.68))
	tunnel.position = Vector3(0.0, 1.05, -2.4)
	tunnel.rotation_degrees = Vector3(90.0, 0.0, 0.0)

	var inner_lance := _add_cylinder(fx, 0.35, 0.06, 4.8, Color(0.92, 0.99, 1.0, 0.92))
	inner_lance.position = Vector3(0.0, 1.05, -2.5)
	inner_lance.rotation_degrees = Vector3(90.0, 0.0, 0.0)

	var dist_cone := MeshInstance3D.new()
	var dc_mesh := CylinderMesh.new()
	dc_mesh.top_radius = 1.15
	dc_mesh.bottom_radius = 0.28
	dc_mesh.height = 4.6
	dc_mesh.radial_segments = 14
	dist_cone.mesh = dc_mesh
	dist_cone.position = Vector3(0.0, 1.05, -2.4)
	dist_cone.rotation_degrees = Vector3(90.0, 0.0, 0.0)
	dist_cone.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var d_mat := ShaderMaterial.new()
	d_mat.shader = _air_distortion_shader
	d_mat.set_shader_parameter(&"distortion_strength", 0.026)
	d_mat.set_shader_parameter(&"tint_color", Color(0.62, 0.92, 1.0, 0.22))
	dist_cone.material_override = d_mat
	fx.add_child(dist_cone)

	# 2. Ground cracks along lunge path + small flying rock debris chunks!
	for i in 3:
		var crack := _add_box(fx, Vector3(0.28 + i * 0.08, 0.03, 1.15), Color(0.18, 0.26, 0.34, 0.85), false)
		crack.position = Vector3((float(i % 2) - 0.5) * 0.35, 0.02, -1.0 - i * 1.15)
		crack.rotation_degrees.y = (i - 1) * 14.0
		var ct := fx.create_tween()
		ct.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
		ct.tween_property(crack.material_override, "albedo_color:a", 0.0, 0.55).set_delay(0.55)

	for i in 7:
		var rock := _add_box(fx, Vector3(0.16, 0.14, 0.16), Color(0.45, 0.48, 0.52, 1.0), false)
		var side := -1.0 if i % 2 == 0 else 1.0
		rock.position = Vector3(side * (0.3 + float(i % 3) * 0.2), 0.12, -1.6 - float(i) * 0.35)
		var rt := fx.create_tween().set_parallel(true)
		rt.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
		rt.tween_property(rock, "position", rock.position + Vector3(side * 1.35, 1.45 + float(i % 3) * 0.45, -0.8), 0.48).set_ease(Tween.EASE_OUT)
		rt.tween_property(rock, "rotation_degrees", Vector3(240, 310, 180), 0.65)
		rt.tween_property(rock, "scale", Vector3.ONE * 0.05, 0.35).set_delay(0.35)

	# 3. Violent vertical white-blue wind column erupting upward on detonation!
	var pillar := _add_cylinder(fx, 1.35, 0.72, 7.5, Color(0.52, 0.90, 1.0, 0.82))
	pillar.position = Vector3(0.0, 0.2, -3.6)
	pillar.scale = Vector3(0.4, 0.05, 0.4)
	var blast_ring := _add_torus(fx, 0.5, 0.85, Color(0.82, 0.96, 1.0, 0.88))
	blast_ring.position = Vector3(0.0, 0.18, -3.6)

	var tw := fx.create_tween().set_parallel(true)
	tw.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	tw.tween_property(tunnel, "rotation:z", TAU * 1.5, 0.40)
	tw.tween_property(tunnel, "scale", Vector3(1.5, 1.1, 1.5), 0.35)
	tw.tween_property(tunnel.material_override, "albedo_color:a", 0.0, 0.42)
	tw.tween_property(inner_lance.material_override, "albedo_color:a", 0.0, 0.32)
	tw.tween_method(func(v: float) -> void: d_mat.set_shader_parameter(&"intensity", v), 1.0, 0.0, 0.45)
	# Upward detonation column bursts right after lunge reaches peak (~0.10s)
	tw.tween_property(pillar, "scale", Vector3(1.25, 1.35, 1.25), 0.26).set_delay(0.08).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_EXPO)
	tw.tween_property(pillar, "position:y", 4.2, 0.30).set_delay(0.08).set_ease(Tween.EASE_OUT)
	tw.tween_property(pillar, "rotation:y", TAU, 0.65).set_delay(0.08)
	tw.tween_property(pillar.material_override, "albedo_color:a", 0.0, 0.55).set_delay(0.32)
	tw.tween_property(blast_ring, "scale", Vector3(4.2, 0.8, 4.2), 0.42).set_delay(0.08).set_ease(Tween.EASE_OUT)
	tw.tween_property(blast_ring.material_override, "albedo_color:a", 0.0, 0.48).set_delay(0.14)


# --- Ultimate: Excalibur (Sword of Promised Victory) ------------------------

func play_excalibur_phase1() -> void:
	set_excalibur_blaze(true)
	_ult_charge_active = true
	if _ult_charge_root != null:
		_ult_charge_root.visible = true

	# Shatter cyan Invisible Air wind seal shards dispersing outward!
	var fx := _spawn_world_fx(_player.global_position + Vector3(0.0, 1.2, 0.0), 1.4)
	for i in 12:
		var ang := float(i) * TAU / 12.0
		var shard := _add_box(fx, Vector3(0.09, 0.35, 0.04), Color(0.52, 0.92, 1.0, 0.9))
		shard.position = Vector3(cos(ang) * 0.45, (float(i % 3) - 1.0) * 0.35, sin(ang) * 0.45)
		shard.rotation_degrees = Vector3(float(i) * 28.0, float(i) * 35.0, 15.0)
		var st := fx.create_tween().set_parallel(true)
		st.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
		st.tween_property(shard, "position", shard.position * 5.8 + Vector3(0.0, 0.9, 0.0), 0.85).set_delay(0.45).set_ease(Tween.EASE_OUT)
		st.tween_property(shard.material_override, "albedo_color:a", 0.0, 0.55).set_delay(0.75)


func play_excalibur_phase2(origin: Vector3, forward: Vector3) -> void:
	_ult_charge_active = false
	if _ult_charge_root != null:
		_ult_charge_root.visible = false
	var dir := Vector3(forward.x, 0.0, forward.z).normalized()
	if dir.length_squared() < 0.01:
		dir = Vector3.FORWARD
	var yaw := atan2(-dir.x, -dir.z)
	var fx := _spawn_world_fx(origin + Vector3(0.0, 1.25, 0.0), 0.85)
	fx.rotation.y = yaw

	# Blinding white-gold flash & thick golden crescent slash arc!
	var flash := _add_sphere(fx, 0.7, Color(1.0, 0.98, 0.78, 0.95))
	var crescent := _add_torus(fx, 1.2, 1.85, Color(1.0, 0.86, 0.30, 0.95))
	crescent.position = Vector3(0.0, 0.1, -1.6)
	crescent.rotation_degrees = Vector3(0.0, 90.0, 90.0)
	var tw := fx.create_tween().set_parallel(true)
	tw.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	tw.tween_property(flash, "scale", Vector3(4.2, 4.2, 4.2), 0.25).set_ease(Tween.EASE_OUT)
	tw.tween_property(flash.material_override, "albedo_color:a", 0.0, 0.40)
	tw.tween_property(crescent, "position:z", -7.5, 0.38).set_ease(Tween.EASE_OUT)
	tw.tween_property(crescent, "scale", Vector3(2.4, 2.4, 1.8), 0.38)
	tw.tween_property(crescent.material_override, "albedo_color:a", 0.0, 0.55).set_delay(0.18)


func play_excalibur_phase3(origin: Vector3, forward: Vector3) -> void:
	var dir := Vector3(forward.x, 0.0, forward.z).normalized()
	if dir.length_squared() < 0.01:
		dir = Vector3.FORWARD
	var yaw := atan2(-dir.x, -dir.z)
	var fx := _spawn_world_fx(origin, 3.6)
	fx.rotation.y = yaw

	# 1. Surging golden energy wave blasting along the ground corridor (18m forward).
	var ground_wave := _add_cylinder(fx, 2.2, 1.6, 17.5, Color(1.0, 0.72, 0.12, 0.70), false)
	ground_wave.position = Vector3(0.0, 1.35, -9.2)
	ground_wave.rotation_degrees = Vector3(90.0, 0.0, 0.0)
	var wave_core := _add_cylinder(fx, 0.85, 0.65, 18.0, Color(1.0, 0.97, 0.78, 0.92), true)
	wave_core.position = Vector3(0.0, 1.35, -9.2)
	wave_core.rotation_degrees = Vector3(90.0, 0.0, 0.0)

	# 2. Colossal towering 28m Sky Pillar: rich golden outer sheath + blazing white-gold inner core!
	var pillar_z := -9.5
	var outer_pillar := _add_cylinder(fx, 3.0, 3.7, 30.0, Color(1.0, 0.68, 0.08, 0.66), false)
	outer_pillar.position = Vector3(0.0, 15.0, pillar_z)
	outer_pillar.scale = Vector3(0.2, 1.0, 0.2)
	var inner_pillar := _add_cylinder(fx, 1.25, 1.55, 30.0, Color(1.0, 0.96, 0.72, 0.95), true)
	inner_pillar.position = Vector3(0.0, 15.0, pillar_z)
	inner_pillar.scale = Vector3(0.2, 1.0, 0.2)

	var tw := fx.create_tween().set_parallel(true)
	tw.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	tw.tween_property(outer_pillar, "scale", Vector3(1.25, 1.0, 1.25), 0.28).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_EXPO)
	tw.tween_property(inner_pillar, "scale", Vector3(1.15, 1.0, 1.15), 0.24).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_EXPO)
	tw.tween_property(outer_pillar, "scale", Vector3(0.15, 1.0, 0.15), 1.4).set_delay(1.15)
	tw.tween_property(inner_pillar, "scale", Vector3(0.05, 1.0, 0.05), 1.2).set_delay(1.05)
	tw.tween_property(outer_pillar.material_override, "albedo_color:a", 0.0, 1.45).set_delay(1.05)
	tw.tween_property(inner_pillar.material_override, "albedo_color:a", 0.0, 1.25).set_delay(0.95)
	tw.tween_property(ground_wave.material_override, "albedo_color:a", 0.0, 1.1).set_delay(0.45)
	tw.tween_property(wave_core.material_override, "albedo_color:a", 0.0, 0.85).set_delay(0.35)

	# 3. Multiple spinning & expanding horizontal golden shockwave halos (base + upper shaft)!
	var ring_heights: Array[float] = [0.45, 2.2, 6.8, 12.5, 19.0]
	for i in ring_heights.size():
		var halo := _add_torus(fx, 1.6 + i * 0.25, 2.15 + i * 0.30, Color(1.0, 0.76, 0.14, 0.82), false)
		halo.position = Vector3(0.0, ring_heights[i], pillar_z)
		var delay := float(i) * 0.08
		var target_s := 4.4 if i == 0 else (3.6 - float(i) * 0.25)
		var rt := fx.create_tween().set_parallel(true)
		rt.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
		rt.tween_property(halo, "scale", Vector3(target_s, 1.2, target_s), 1.05).set_delay(delay).set_ease(Tween.EASE_OUT)
		rt.tween_property(halo, "rotation:y", TAU * (1.5 if i % 2 == 0 else -1.5), 1.5).set_delay(delay)
		rt.tween_property(halo.material_override, "albedo_color:a", 0.0, 1.15).set_delay(delay + 0.55)

	# 4. Aftermath: scorched glowing golden floor cracks & slowly drifting golden embers!
	for i in 6:
		var crack := _add_box(fx, Vector3(0.45, 0.04, 3.2), Color(1.0, 0.62, 0.12, 0.85))
		var side := (float(i % 3) - 1.0) * 1.4
		crack.position = Vector3(side, 0.03, -3.5 - float(i) * 2.2)
		crack.rotation_degrees.y = (float(i) - 2.5) * 12.0
		var ct := fx.create_tween()
		ct.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
		ct.tween_property(crack.material_override, "albedo_color:a", 0.0, 1.4).set_delay(1.8)

	for i in 14:
		var ember := _add_box(fx, Vector3(0.11, 0.11, 0.11), Color(1.0, 0.90, 0.42, 0.92))
		var ang := float(i) * TAU / 14.0
		var rad := 1.2 + float(i % 4) * 1.35
		ember.position = Vector3(cos(ang) * rad, 3.5 + float(i % 5) * 1.6, pillar_z + sin(ang) * rad)
		ember.rotation_degrees = Vector3(30, 45, 60)
		var et := fx.create_tween().set_parallel(true)
		et.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
		et.tween_property(ember, "position:y", 0.15, 2.8).set_delay(0.45)
		et.tween_property(ember.material_override, "albedo_color:a", 0.0, 1.1).set_delay(2.1)


func finish_excalibur_vfx() -> void:
	_ult_charge_active = false
	if _ult_charge_root != null:
		_ult_charge_root.visible = false
	set_excalibur_blaze(false)


# --- Internal Builders ------------------------------------------------------

func _build_persistent_player_auras() -> void:
	# Skill 1 Attack Buff rising golden-orange motes
	_atk_aura_root = Node3D.new()
	_atk_aura_root.name = &"AttackBuffAura"
	_atk_aura_root.visible = false
	add_child(_atk_aura_root)
	var mote_mat := _make_add_mat(Color(1.0, 0.68, 0.18, 0.85))
	var mote_mesh := BoxMesh.new()
	mote_mesh.size = Vector3(0.06, 0.12, 0.06)
	for i in 6:
		var m := MeshInstance3D.new()
		m.mesh = mote_mesh
		m.material_override = mote_mat
		m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_atk_aura_root.add_child(m)
		_atk_motes.append(m)

	# Excalibur Phase 1 charging vortex + rising golden mana orbs + Air Distortion shell
	_ult_charge_root = Node3D.new()
	_ult_charge_root.name = &"ExcaliburChargeAura"
	_ult_charge_root.visible = false
	add_child(_ult_charge_root)
	_ult_vortex_ring = _add_torus(_ult_charge_root, 1.35, 2.15, Color(1.0, 0.80, 0.22, 0.85))
	_ult_vortex_ring.position.y = 0.12

	_ult_distortion = MeshInstance3D.new()
	var sph := SphereMesh.new()
	sph.radius = 1.85
	sph.height = 3.2
	sph.radial_segments = 14
	sph.rings = 8
	_ult_distortion.mesh = sph
	_ult_distortion.position.y = 1.25
	_ult_distortion.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var d_mat := ShaderMaterial.new()
	d_mat.shader = _air_distortion_shader
	d_mat.set_shader_parameter(&"distortion_strength", 0.024)
	d_mat.set_shader_parameter(&"tint_color", Color(1.0, 0.88, 0.42, 0.22))
	_ult_distortion.material_override = d_mat
	_ult_charge_root.add_child(_ult_distortion)

	var orb_mat := _make_add_mat(Color(1.0, 0.88, 0.35, 0.92))
	var orb_mesh := SphereMesh.new()
	orb_mesh.radius = 0.08
	orb_mesh.height = 0.16
	orb_mesh.radial_segments = 8
	orb_mesh.rings = 4
	for i in 8:
		var orb := MeshInstance3D.new()
		orb.mesh = orb_mesh
		orb.material_override = orb_mat
		orb.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_ult_charge_root.add_child(orb)
		_ult_orbs.append(orb)


func _spawn_world_fx(world_pos: Vector3, lifetime: float) -> Node3D:
	var fx := Node3D.new()
	fx.top_level = true
	fx.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(fx)
	fx.global_position = world_pos
	_active_world_fx.append(fx)
	var tw := fx.create_tween()
	tw.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	tw.tween_interval(lifetime)
	tw.tween_callback(func() -> void:
		_active_world_fx.erase(fx)
		if is_instance_valid(fx):
			fx.queue_free())
	return fx


func _make_add_mat(color: Color, additive: bool = true) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD if additive else BaseMaterial3D.BLEND_MODE_MIX
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.albedo_color = color
	return mat


func _add_torus(parent: Node3D, inner_r: float, outer_r: float, color: Color, additive: bool = true) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var t := TorusMesh.new()
	t.inner_radius = inner_r
	t.outer_radius = outer_r
	t.rings = 18
	t.ring_segments = 8
	mi.mesh = t
	mi.material_override = _make_add_mat(color, additive)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	return mi


func _add_cylinder(parent: Node3D, top_r: float, bot_r: float, h: float, color: Color, additive: bool = true) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var c := CylinderMesh.new()
	c.top_radius = top_r
	c.bottom_radius = bot_r
	c.height = h
	c.radial_segments = 14
	mi.mesh = c
	mi.material_override = _make_add_mat(color, additive)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	return mi


func _add_sphere(parent: Node3D, r: float, color: Color) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var s := SphereMesh.new()
	s.radius = r
	s.height = r * 2.0
	s.radial_segments = 12
	s.rings = 6
	mi.mesh = s
	mi.material_override = _make_add_mat(color)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	return mi


func _add_box(parent: Node3D, sz: Vector3, color: Color, additive: bool = true) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var b := BoxMesh.new()
	b.size = sz
	mi.mesh = b
	mi.material_override = _make_add_mat(color, additive)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	return mi
