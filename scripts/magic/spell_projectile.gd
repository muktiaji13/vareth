class_name SpellProjectile
extends Area3D
## A travelling spell. Stops on the first living enemy hurtbox, matching spell receptor or world
## surface, or fizzles at the end of its range.

const MAX_SWEEP_PASSES := 8

var _caster: SpellCaster
var _spell: SpellDefinition
var _direction := Vector3.FORWARD
var _travelled := 0.0
var _done := false
var _ignored_rids: Array[RID] = []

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
	var shape := (_shape.shape as SphereShape3D).duplicate() as SphereShape3D
	shape.radius = _spell.projectile_radius
	_shape.shape = shape
	# Colour and strength are uniforms; the material flags are fixed in the scene (no recompiles).
	var core_material := (_core.material_override as StandardMaterial3D).duplicate() as StandardMaterial3D
	core_material.albedo_color = _spell.color.lightened(0.5)
	_core.material_override = core_material
	var halo_material := (_halo.material_override as StandardMaterial3D).duplicate() as StandardMaterial3D
	halo_material.albedo_color = Color(_spell.color, 0.35)
	_halo.material_override = halo_material
	_core.scale = Vector3.ONE * _spell.projectile_radius * 2.0
	_halo.scale = Vector3.ONE * _spell.projectile_radius * 4.0
	if _direction.cross(Vector3.UP).length_squared() > 0.001:
		look_at(global_position + _direction)


func _exit_tree() -> void:
	if is_instance_valid(_caster):
		_caster.unregister_projectile(self)


## Resolves hits in two stages without physics-callback re-entrancy:
## 1) Current Area3D overlaps (preserves full `projectile_radius` thickness against Hurtboxes/Receptors).
## 2) Swept ray across WORLD | ENEMY_HURTBOX | SPELL_TARGET so fast projectiles never tunnel and
##    targets in front of a wall resolve before the wall. Rejected targets (dead/invulnerable
##    hurtboxes or receptors that ignore this element) are skipped.
func _physics_process(delta: float) -> void:
	if _done:
		return
	if not is_instance_valid(_caster) or not is_instance_valid(_caster.player):
		_finish(false)
		return
	if _resolve_area_overlaps():
		return
	var step := _spell.projectile_speed * delta
	var start := global_position
	var end := start + _direction * (step + _spell.projectile_radius)
	if _sweep_step(start, end):
		return
	global_position = start + _direction * step
	_travelled += step
	if _travelled >= _spell.projectile_range:
		_finish(false)


## Returns true if the projectile hit something and is finished.
func _resolve_area_overlaps() -> bool:
	var flat := _flat_direction()
	var areas := get_overlapping_areas()
	for area in areas:
		if area is Hurtbox and not (area.get_rid() in _ignored_rids):
			if _caster.deliver_hit(area, _spell, flat):
				_finish(true)
				return true
			_ignored_rids.append(area.get_rid())
	for area in areas:
		if area is SpellReceptor and not (area.get_rid() in _ignored_rids):
			if area.apply_spell(_spell, _caster.player):
				_finish(true)
				return true
			_ignored_rids.append(area.get_rid())
	return false


func _sweep_step(start: Vector3, end: Vector3) -> bool:
	var space := get_world_3d().direct_space_state
	var mask := PhysicsLayers.WORLD | PhysicsLayers.ENEMY_HURTBOX | PhysicsLayers.SPELL_TARGET
	var flat := _flat_direction()
	for _pass in MAX_SWEEP_PASSES:
		var query := PhysicsRayQueryParameters3D.create(start, end, mask)
		query.collide_with_areas = true
		query.collide_with_bodies = true
		query.exclude = _ignored_rids
		var hit := space.intersect_ray(query)
		if hit.is_empty():
			return false
		var collider: Object = hit["collider"]
		if collider is Hurtbox:
			if _caster.deliver_hit(collider, _spell, flat):
				global_position = hit["position"]
				_finish(true)
				return true
			_ignored_rids.append((collider as CollisionObject3D).get_rid())
		elif collider is SpellReceptor:
			if (collider as SpellReceptor).apply_spell(_spell, _caster.player):
				global_position = hit["position"]
				_finish(true)
				return true
			_ignored_rids.append((collider as CollisionObject3D).get_rid())
		else:
			global_position = hit["position"]
			_finish(true)
			return true
	return false


func _flat_direction() -> Vector3:
	var flat := Vector3(_direction.x, 0.0, _direction.z)
	return flat.normalized() if flat.length_squared() > 0.0001 else Vector3.FORWARD


func _finish(impact: bool) -> void:
	_done = true
	if impact and is_instance_valid(_caster):
		_caster.spawn_impact(global_position, _spell, _spell.projectile_radius * 5.0)
	queue_free()
