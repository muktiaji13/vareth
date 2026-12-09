class_name ResourceNode
extends Interactable
## Gatherable world resource vein (Ashen Iron Ore, Origin Crystal Outcrop, etc.).
## Tracks depletion in WorldState when `world_flag` is set; dims/shrinks shards without flipping
## shader feature flags so harvesting never causes a GPU shader recompile hitch.

signal harvested(item_id: StringName, count: int, xp: int, flag: String)

@export var resource_name := "Ashen Iron Vein"
@export var item_id: StringName = &"ashen_iron"
@export_range(1, 10, 1) var yield_count := 1
@export_range(0, 100, 5) var xp_reward := 10
@export var world_flag := ""
@export var accent_color := Color(0.86, 0.48, 0.22, 1.0)

var _depleted := false
var _shard_mat: StandardMaterial3D

@onready var _shards: Node3D = get_node_or_null(^"Shards") as Node3D


func _ready() -> void:
	super._ready()
	if prompt_text.is_empty() or prompt_text == "Interact":
		prompt_text = "Mine " + resource_name
	if _shards != null:
		for child in _shards.get_children():
			if child is MeshInstance3D:
				var mi := child as MeshInstance3D
				if _shard_mat == null and mi.material_override is StandardMaterial3D:
					_shard_mat = (mi.material_override as StandardMaterial3D).duplicate() as StandardMaterial3D
					_shard_mat.albedo_color = accent_color
					_shard_mat.emission = accent_color
					_shard_mat.emission_energy_multiplier = 1.15
				if _shard_mat != null:
					mi.material_override = _shard_mat
	_update_visual()


func is_depleted() -> bool:
	return _depleted


func can_interact(_interactor: Node = null) -> bool:
	return not _depleted


func apply_world_state(world_state: WorldState) -> void:
	if not world_flag.is_empty() and world_state != null and world_state.has_flag(world_flag):
		_depleted = true
		_update_visual()


func _on_interact(interactor: Node) -> String:
	if _depleted:
		return resource_name + " has already been mined."
	if interactor != null and interactor.get(&"inventory") is InventorySystem:
		var inv := interactor.get(&"inventory") as InventorySystem
		var def := inv.get_definition(item_id)
		if def != null and inv.get_count(item_id) + yield_count > def.max_stack:
			return "Pack full — cannot carry more %s." % def.display_name
	_depleted = true
	_update_visual()
	harvested.emit(item_id, yield_count, xp_reward, world_flag)
	return ""


func _update_visual() -> void:
	if _shards != null:
		_shards.scale = Vector3(0.22, 0.16, 0.22) if _depleted else Vector3.ONE
	if _shard_mat != null:
		_shard_mat.emission_energy_multiplier = 0.05 if _depleted else 1.15
