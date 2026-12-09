class_name ElementalPylon
extends SpellReceptor
## Ancient Origin obelisk that activates when struck by its matching magic element (GDD Section 15).
## Supports multi-pylon puzzles via `group_flags` + `completion_flag` with zero hardcoded puzzle IDs.
## Never toggles StandardMaterial3D feature flags at runtime (animates emission energy only).

signal activated_pylon(pylon: ElementalPylon)

@export var required_element: StringName = &"storm"
@export var display_name := "Storm Conduit Pylon"
@export var world_flag := ""
@export var element_color := Color(0.96, 0.88, 0.28, 1.0)
## Optional multi-pylon puzzle completion: once all flags in `group_flags` are set in WorldState,
## MainGame sets `completion_flag` and awards `completion_xp`.
@export var group_flags: PackedStringArray = PackedStringArray()
@export var completion_flag := ""
@export_range(0, 500, 10) var completion_xp := 100

var is_activated := false
var _orb_mat: StandardMaterial3D

@onready var _orb: MeshInstance3D = get_node_or_null(^"Orb") as MeshInstance3D


func _ready() -> void:
	super._ready()
	if _orb != null and _orb.material_override is StandardMaterial3D:
		_orb_mat = (_orb.material_override as StandardMaterial3D).duplicate() as StandardMaterial3D
		_orb_mat.albedo_color = element_color
		_orb_mat.emission = element_color
		_orb.material_override = _orb_mat
	_update_visual()


func accepts(spell: SpellDefinition) -> bool:
	return not is_activated and spell != null and spell.element == required_element


func apply_world_state(world_state: WorldState) -> void:
	if not world_flag.is_empty() and world_state != null and world_state.has_flag(world_flag):
		is_activated = true
		_update_visual()


func _on_spell(_spell: SpellDefinition, _caster: Node) -> void:
	is_activated = true
	_update_visual()
	activated_pylon.emit(self)


func _update_visual() -> void:
	if _orb != null:
		_orb.scale = Vector3(1.25, 1.25, 1.25) if is_activated else Vector3.ONE
	if _orb_mat != null:
		_orb_mat.emission_energy_multiplier = 3.0 if is_activated else 0.35
