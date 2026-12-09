class_name QuestObjective
extends Resource
## One step inside a QuestDefinition.

enum Kind { VISIT_ZONE, KILL_ENEMY, COLLECT_ITEM, DEFEAT_BOSS, TALK_NPC }

@export var id: StringName = &""
@export var description := ""
@export var kind: Kind = Kind.KILL_ENEMY
@export var target_id: StringName = &""
@export_range(1, 99, 1) var required_count := 1
## For COLLECT_ITEM objectives: whether turning in the quest consumes the items from inventory.
@export var consume_on_turn_in := false


func validate() -> PackedStringArray:
	var problems := PackedStringArray()
	if id == &"":
		problems.append("objective id must not be empty")
	if description.strip_edges().is_empty():
		problems.append("objective description must not be empty")
	if target_id == &"":
		problems.append("objective target_id must not be empty")
	if required_count < 1:
		problems.append("objective required_count must be >= 1")
	return problems
