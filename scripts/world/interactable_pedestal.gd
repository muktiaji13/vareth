extends Interactable
## A pedestal with a crystal. Interacting shows its message and optionally toggles the glow.

@export var toggle_glow := true
@export var glow_color := Color(0.4, 0.8, 1.0)
@export_range(0.0, 8.0, 0.1) var glow_energy := 3.0

var glow_on := false

@onready var _crystal := get_node_or_null(^"Crystal") as MeshInstance3D


func _ready() -> void:
	super._ready()
	# The material sub-resource is shared by every instance of the scene; give this one its own.
	if _crystal != null and _crystal.material_override != null:
		_crystal.material_override = _crystal.material_override.duplicate()


func _on_interact(_interactor: Node) -> String:
	if toggle_glow and _crystal != null:
		glow_on = not glow_on
		var mat := _crystal.material_override as StandardMaterial3D
		if mat != null:
			# Strength only: flipping emission_enabled at runtime recompiles the shader (a visible hitch).
			mat.emission = glow_color
			mat.emission_energy_multiplier = glow_energy if glow_on else 0.0
	return message
