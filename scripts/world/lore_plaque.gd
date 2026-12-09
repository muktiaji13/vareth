class_name LorePlaque
extends Interactable
## Readable inscribed stone tablet revealing the history of Vareth and The Fracture.
## Awards exploration XP once via WorldState (`lore_discovered_<lore_id>`).

signal lore_read(lore_id: StringName, title: String, xp_reward: int, first_time: bool)

@export var lore_id: StringName = &"fracture_decree"
@export var title := "Inscribed Monolith"
@export_multiline var lore_text := "Carved words from before The Fracture."
@export_range(0, 200, 5) var xp_reward := 25

var _discovered := false
var _rune_mat: StandardMaterial3D

@onready var _rune_mesh: MeshInstance3D = get_node_or_null(^"RuneBand") as MeshInstance3D


func _ready() -> void:
	super._ready()
	if prompt_text.is_empty() or prompt_text == "Interact" or prompt_text == "Read Inscribed Monolith":
		prompt_text = "Read " + title
	if _rune_mesh != null and _rune_mesh.material_override is StandardMaterial3D:
		_rune_mat = (_rune_mesh.material_override as StandardMaterial3D).duplicate() as StandardMaterial3D
		_rune_mesh.material_override = _rune_mat
	_update_visual()


func get_flag_name() -> String:
	return "lore_discovered_" + String(lore_id)


func is_discovered() -> bool:
	return _discovered


func apply_world_state(world_state: WorldState) -> void:
	if world_state != null and world_state.has_flag(get_flag_name()):
		_discovered = true
		_update_visual()


func _on_interact(_interactor: Node) -> String:
	var first := not _discovered
	_discovered = true
	_update_visual()
	lore_read.emit(lore_id, title, xp_reward if first else 0, first)
	return "%s: %s" % [title, lore_text]


func _update_visual() -> void:
	if _rune_mat != null:
		_rune_mat.emission_energy_multiplier = 0.35 if _discovered else 1.8
