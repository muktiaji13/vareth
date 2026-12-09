class_name QuestDefinition
extends Resource
## Data-only quest definition with ordered objectives and item rewards.

@export var id: StringName = &""
@export var title := "Quest"
@export_multiline var description := ""
@export var is_main := false
@export var giver_npc_id: StringName = &""
@export var turn_in_npc_id: StringName = &""
@export var objectives: Array[QuestObjective] = []
## Item ID (String) -> int count granted on completion.
@export var reward_items: Dictionary = {}


func validate() -> PackedStringArray:
	var problems := PackedStringArray()
	if id == &"":
		problems.append("quest id must not be empty")
	if title.strip_edges().is_empty():
		problems.append("quest title must not be empty")
	if objectives.is_empty():
		problems.append("quest must have at least one objective")
	var seen_ids := {}
	for obj in objectives:
		if obj == null:
			problems.append("quest contains a null objective")
			continue
		if seen_ids.has(obj.id):
			problems.append("duplicate objective id '%s'" % obj.id)
		seen_ids[obj.id] = true
		for p in obj.validate():
			problems.append("%s: %s" % [obj.id, p])
	return problems
