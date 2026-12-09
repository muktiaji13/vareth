class_name SpellProjectile
extends Area3D
## A travelling spell. Stops on the first enemy hurtbox, spell receptor or world surface, or
## fizzles at the end of its range.

var _caster: SpellCaster
var _spell: SpellDefinition
var _direction := Vector3.FORWARD
var _travelled := 0.0
var _done := false

@onready var _core: MeshInstance3D = $Core
@onready var _halo: MeshInstance3D = $Halo
@onready var _shape: CollisionShape3D = $CollisionShape3D


## Call before add_child().
func setup(caster: SpellCaster, spell: SpellDefinition, direction: Vector3) -> void:
	_caster = caster
	_spell = spell
	_direction = direction.normalized()


func _ready() -> void:
	collision_layer = 0
	collision_mask = PhysicsLayers.WORLD | PhysicsLayers.ENEMY_HURTBOX | PhysicsLayers.SPELL_TARGET
	monitoring = true
	monitorable = false
	(_shape.shape as SphereShape3D).radius = _spell.projectile_radius
	# Colour and strength are uniforms; the material flags are fixed in the scene (no recompiles).
	var core_material := (_core.material_override as StandardMaterial3D).duplicate() as StandardMaterial3D
	core_material.albedo_color = _spell.color.lightened(0.5)
	core_material.emission = _spell.color
	_core.material_override = core_material
	var halo_material := (_halo.material_override as StandardMaterial3D).duplicate() as StandardMaterial3D
	halo_material.albedo_color = Color(_spell.color, 0.35)
	_halo.material_override = halo_material
	_core.scale = Vector3.ONE * _spell.projectile_radius * 2.0
	_halo.scale = Vector3.ONE * _spell.projectile_radius * 4.0
	if _direction.cross(Vector3.UP).length_squared() > 0.001:
		look_at(global_position + _direction)


## Hurtboxes and receptors (Areas) are found by polling overlaps here rather than in
## area_entered signals: reacting to a hit can toggle other areas' monitoring, which Godot
## forbids during physics callbacks. World geometry is found with a swept ray instead,
## because Jolt Areas do not detect static bodies by default, and a sweep cannot tunnel.
func _physics_process(delta: float) -> void:
	if _done:
		return
	if _resolve_area_overlaps():
		return
	var step := _spell.projectile_speed * delta
	var start := global_position
	var query := PhysicsRayQueryParameters3D.create(start,
			start + _direction * (step + _spell.projectile_radius), PhysicsLayers.WORLD)
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	if not hit.is_empty():
		global_position = hit["position"]
		_finish(true)
		return
	global_position = start + _direction * step
	_travelled += step
	if _travelled >= _spell.projectile_range:
		_finish(false)


## Returns true if the projectile hit something and is finished.
func _resolve_area_overlaps() -> bool:
	var flat := Vector3(_direction.x, 0.0, _direction.z).normalized()
	var areas := get_overlapping_areas()
	for area in areas:
		if area is Hurtbox:
			_caster.deliver_hit(area, _spell, flat)
			_finish(true)
			return true
	for area in areas:
		if area is SpellReceptor and area.apply_spell(_spell, _caster.player):
			_finish(true)
			return true
	return false


func _finish(impact: bool) -> void:
	_done = true
	if impact:
		_caster.spawn_impact(global_position, _spell, _spell.projectile_radius * 5.0)
	queue_free()
