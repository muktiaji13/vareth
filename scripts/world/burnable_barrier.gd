class_name BurnableBarrier
extends SpellReceptor
## A wooden barricade (tangled roots, planks) that blocks a path until a flame spell burns it.
## Burning is visible: it glows, shrinks, then the collision disappears. Glow uses emission
## strength only (never the emission flag: that recompiles the shader).

signal burned

@export var required_element: StringName = &"flame"
@export_range(0.2, 6.0, 0.1) var burn_time := 1.2
@export_range(0.0, 8.0, 0.1) var peak_glow := 3.5
## Optional WorldState flag set when burned; if already true on load, the barrier removes itself.
@export var world_flag := ""

var is_burning := false
var is_burned := false
var _progress := 0.0
var _base_mesh_y := 0.0

@onready var _mesh: MeshInstance3D = $Body/Mesh
@onready var _collision: CollisionShape3D = $Body/CollisionShape3D


func _ready() -> void:
	super._ready()
	_mesh.material_override = _mesh.material_override.duplicate() # per-instance glow
	_base_mesh_y = _mesh.position.y
	set_physics_process(false)


func accepts(spell: SpellDefinition) -> bool:
	return not is_burning and not is_burned and spell.element == required_element


func _on_spell(_spell: SpellDefinition, _caster: Node) -> void:
	is_burning = true
	set_physics_process(true)


func _physics_process(delta: float) -> void:
	_progress = minf(_progress + delta / burn_time, 1.0)
	var material := _mesh.material_override as StandardMaterial3D
	material.emission_energy_multiplier = peak_glow * sin(_progress * PI) # up, then down
	_mesh.scale.y = maxf(1.0 - _progress * _progress, 0.02)
	_mesh.position.y = _base_mesh_y - 0.5 * (1.0 - _mesh.scale.y) * _mesh_height() # shrink toward the ground
	if _progress >= 0.5 and not _collision.disabled:
		_collision.set_deferred(&"disabled", true) # passable from the halfway point
	if _progress >= 1.0:
		is_burning = false
		is_burned = true
		burned.emit()
		queue_free()


func _mesh_height() -> float:
	return _mesh.get_aabb().size.y


func apply_world_state(world_state: WorldState) -> void:
	if world_state == null or world_flag.is_empty():
		return
	if world_state.has_flag(world_flag):
		is_burned = true
		process_mode = Node.PROCESS_MODE_DISABLED
		monitorable = false
		if _collision != null:
			_collision.disabled = true
		visible = false
		queue_free()
