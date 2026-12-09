class_name LootPickup
extends Interactable
## World item pickup (enemy drop or gatherable herb/resource). Press E to collect.
## Material ships with emission_enabled = true; only colour uniform changes per instance.

signal collected(item_id: StringName, count: int, world_flag: String)

@export var item_id: StringName = &"corrupted_fang"
@export_range(1, 20, 1) var count := 1
@export var world_flag := ""
@export var tint := Color(0.45, 0.9, 0.62, 1.0)

var _collected := false
var _time := 0.0
var _base_y := 0.45

@onready var _mesh: MeshInstance3D = $Mesh


func _ready() -> void:
	super._ready()
	if _mesh != null:
		_base_y = _mesh.position.y
		if _mesh.material_override is StandardMaterial3D:
			var mat := (_mesh.material_override as StandardMaterial3D).duplicate() as StandardMaterial3D
			mat.albedo_color = tint
			mat.emission = tint
			_mesh.material_override = mat


func apply_world_state(world_state: WorldState) -> void:
	if world_state != null and not world_flag.is_empty() and world_state.has_flag(world_flag):
		_collected = true
		process_mode = Node.PROCESS_MODE_DISABLED
		monitorable = false
		visible = false
		queue_free()


func can_interact(_interactor: Node) -> bool:
	return not _collected


func _on_interact(interactor: Node) -> String:
	if _collected:
		return ""
	if interactor is PlayerController:
		var inv := (interactor as PlayerController).inventory
		if inv != null:
			var def := inv.get_definition(item_id)
			if def != null and inv.get_count(item_id) >= def.max_stack:
				return "Pack full (%s)" % def.display_name
	_collected = true
	monitorable = false
	collected.emit(item_id, count, world_flag)
	queue_free()
	return message


func _process(delta: float) -> void:
	if _mesh == null:
		return
	_time += delta
	_mesh.position.y = _base_y + sin(_time * 2.6) * 0.08
	_mesh.rotation.y += delta * 1.4
