class_name NpcInteractable
extends Interactable
## Hub / frontier NPC with a data-driven dialogue JSON path and an overhead quest marker (! / ?).

signal dialogue_requested(npc: NpcInteractable)

@export var npc_id: StringName = &"elder_rowan"
@export var display_name := "Elder Rowan"
@export_file("*.json") var dialogue_path := "res://data/dialogue/elder_rowan.json"
@export var cloak_color := Color(0.24, 0.36, 0.62, 1.0)

@onready var _cloak: MeshInstance3D = get_node_or_null(^"Body/Cloak") as MeshInstance3D
@onready var _marker: Label3D = get_node_or_null(^"QuestMarker") as Label3D


func _ready() -> void:
	super._ready()
	if prompt_text.is_empty() or prompt_text == "Interact" or prompt_text == "Talk":
		prompt_text = "Talk to " + display_name
	if _cloak != null and _cloak.material_override is StandardMaterial3D:
		var mat := (_cloak.material_override as StandardMaterial3D).duplicate() as StandardMaterial3D
		mat.albedo_color = cloak_color
		_cloak.material_override = mat
	set_marker("")


func set_marker(text: String) -> void:
	if _marker == null:
		return
	_marker.text = text
	_marker.visible = not text.is_empty()
	_marker.modulate = Color(1.0, 0.85, 0.2) if text == "?" else Color(1.0, 0.92, 0.35)


func _on_interact(_interactor: Node) -> String:
	dialogue_requested.emit(self)
	return ""
