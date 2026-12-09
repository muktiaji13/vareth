class_name CraftingRecipe
extends Resource
## Data-only crafting recipe mapping ingredient counts to an output item.

@export var id: StringName = &""
@export var display_name := "Recipe"
@export_multiline var description := ""
## Item ID (String) -> int required count.
@export var ingredients: Dictionary = {}
@export var output_item_id: StringName = &""
@export_range(1, 20, 1) var output_count := 1


func validate(inventory: InventorySystem = null) -> PackedStringArray:
	var problems := PackedStringArray()
	if id == &"":
		problems.append("recipe id must not be empty")
	if ingredients.is_empty():
		problems.append("recipe must require at least one ingredient")
	if output_item_id == &"":
		problems.append("output_item_id must not be empty")
	if output_count < 1:
		problems.append("output_count must be >= 1")
	if inventory != null:
		if inventory.get_definition(output_item_id) == null:
			problems.append("unknown output_item_id '%s'" % output_item_id)
		for raw_id in ingredients.keys():
			if inventory.get_definition(StringName(String(raw_id))) == null:
				problems.append("unknown ingredient '%s'" % raw_id)
			if int(ingredients[raw_id]) < 1:
				problems.append("ingredient '%s' count must be >= 1" % raw_id)
	return problems
