class_name ItemDefinition
extends Resource
## Data-only item definition (consumables, materials, key items, equipment).
## Items are referenced by stable `id` in saves, quests, loot tables, and chests.

enum Category { CONSUMABLE, MATERIAL, KEY_ITEM, EQUIPMENT }

@export var id: StringName = &""
@export var display_name := "Item"
@export_multiline var description := ""
@export var category: Category = Category.MATERIAL
@export_range(1, 99, 1) var max_stack := 10
@export_range(0.0, 500.0, 1.0) var heal_hp := 0.0
@export_range(0.0, 500.0, 1.0) var restore_mana := 0.0
@export_range(0.0, 100.0, 1.0) var attack_bonus := 0.0
@export var icon_color := Color(0.8, 0.82, 0.9, 1.0)


func validate() -> PackedStringArray:
	var problems := PackedStringArray()
	if id == &"":
		problems.append("id must not be empty")
	if display_name.strip_edges().is_empty():
		problems.append("display_name must not be empty")
	if max_stack < 1:
		problems.append("max_stack must be >= 1")
	if category == Category.CONSUMABLE and heal_hp <= 0.0 and restore_mana <= 0.0:
		problems.append("consumable must restore HP or mana")
	if category == Category.EQUIPMENT and attack_bonus <= 0.0:
		problems.append("equipment must provide a positive bonus")
	return problems
