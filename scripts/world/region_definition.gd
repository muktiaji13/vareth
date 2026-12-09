class_name RegionDefinition
extends Resource
## Data-driven region / dungeon metadata (data/regions/*.tres).

@export var id: StringName = &""
@export var display_name := ""
@export var subtitle := ""
@export var scene_path := ""
@export_range(1, 20, 1) var recommended_level := 1
@export var is_dungeon := false


func get_banner_title() -> String:
	if subtitle.is_empty():
		return display_name
	return "%s — %s" % [display_name, subtitle]


func validate() -> PackedStringArray:
	var problems := PackedStringArray()
	if id == &"":
		problems.append("RegionDefinition id is empty")
	if display_name.is_empty():
		problems.append("RegionDefinition '%s' has empty display_name" % id)
	if scene_path.is_empty() or not ResourceLoader.exists(scene_path):
		problems.append("RegionDefinition '%s' scene_path missing: %s" % [id, scene_path])
	if recommended_level < 1:
		problems.append("RegionDefinition '%s' recommended_level must be >= 1" % id)
	return problems
