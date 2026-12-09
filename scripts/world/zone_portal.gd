class_name ZonePortal
extends Interactable
## Interactable archway / portal that transitions between connected zones (e.g. Eldoria <-> Vault).

signal portal_entered(target_zone_id: StringName, target_spawn_name: StringName)

@export var target_zone_id: StringName = &"eldoria_vault"
@export var target_spawn_name: StringName = &"default"
## If non-empty, this portal is locked until WorldState has this flag.
@export var required_flag := ""
@export var locked_message := "The way is sealed."

var _unlocked := true

@onready var _glow_mesh: MeshInstance3D = get_node_or_null(^"Glow") as MeshInstance3D


func _ready() -> void:
	super._ready()
	if _glow_mesh != null and _glow_mesh.material_override is StandardMaterial3D:
		_glow_mesh.material_override = _glow_mesh.material_override.duplicate()
	_unlocked = required_flag.is_empty()
	_update_visual()


func apply_world_state(world_state: WorldState) -> void:
	_unlocked = required_flag.is_empty() or (world_state != null and world_state.has_flag(required_flag))
	_update_visual()


func _on_interact(_interactor: Node) -> String:
	if not _unlocked:
		return locked_message
	portal_entered.emit(target_zone_id, target_spawn_name)
	return ""


func _update_visual() -> void:
	if _glow_mesh != null and _glow_mesh.material_override is StandardMaterial3D:
		(_glow_mesh.material_override as StandardMaterial3D).emission_energy_multiplier = 2.0 if _unlocked else 0.1
