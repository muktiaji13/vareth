class_name LootChest
extends Interactable
## Persistent treasure chest. Opens once, emits its item contents, and stays open via WorldState.
## Zero shader-flag toggles: glow animates emission_energy_multiplier only.

signal opened(contents: Dictionary, world_flag: String)

@export var world_flag := ""
## Item id (String) -> int count.
@export var contents: Dictionary = {}

var is_opened := false

@onready var _lid_pivot: Node3D = $LidPivot
@onready var _gem: MeshInstance3D = $Gem


func _ready() -> void:
	super._ready()
	if _gem != null and _gem.material_override is StandardMaterial3D:
		_gem.material_override = _gem.material_override.duplicate()


func apply_world_state(world_state: WorldState) -> void:
	if world_state != null and not world_flag.is_empty() and world_state.has_flag(world_flag):
		_snap_open()


func can_interact(_interactor: Node) -> bool:
	return not is_opened


func _on_interact(_interactor: Node) -> String:
	if is_opened:
		return ""
	is_opened = true
	if _lid_pivot != null:
		var tween := create_tween()
		tween.tween_property(_lid_pivot, "rotation:x", deg_to_rad(-105.0), 0.35) \
				.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	if _gem != null and _gem.material_override is StandardMaterial3D:
		(_gem.material_override as StandardMaterial3D).emission_energy_multiplier = 0.2
	opened.emit(contents.duplicate(), world_flag)
	return message


func _snap_open() -> void:
	is_opened = true
	if _lid_pivot != null:
		_lid_pivot.rotation.x = deg_to_rad(-105.0)
	if _gem != null and _gem.material_override is StandardMaterial3D:
		(_gem.material_override as StandardMaterial3D).emission_energy_multiplier = 0.2
