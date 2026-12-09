class_name CraftingSystem
extends Node
## Evaluates and executes data-driven CraftingRecipes against an InventorySystem.

signal item_crafted(recipe: CraftingRecipe)

const DEFAULT_RECIPE_PATHS: Array[String] = [
	"res://data/recipes/craft_health_potion.tres",
	"res://data/recipes/craft_mana_potion.tres",
	"res://data/recipes/craft_fang_blade.tres",
	"res://data/recipes/craft_frontier_mail.tres",
	"res://data/recipes/craft_wayfarer_ring.tres",
	"res://data/recipes/craft_origin_catalyst.tres",
]

var _recipes: Array[CraftingRecipe] = []


func load_default_recipes(inventory: InventorySystem = null) -> void:
	_recipes.clear()
	for path in DEFAULT_RECIPE_PATHS:
		var recipe := load(path) as CraftingRecipe
		if recipe == null:
			push_error("CraftingSystem: failed to load recipe at " + path)
			continue
		var problems := recipe.validate(inventory)
		if not problems.is_empty():
			push_error("CraftingRecipe '%s' invalid: %s" % [recipe.id, ", ".join(problems)])
			continue
		_recipes.append(recipe)


func get_recipes() -> Array[CraftingRecipe]:
	return _recipes


func can_craft(recipe: CraftingRecipe, inventory: InventorySystem) -> bool:
	if recipe == null or inventory == null:
		return false
	var out_def := inventory.get_definition(recipe.output_item_id)
	if out_def == null:
		return false
	if inventory.get_count(recipe.output_item_id) + recipe.output_count > out_def.max_stack:
		return false
	for raw_id in recipe.ingredients.keys():
		if not inventory.has_item(StringName(String(raw_id)), int(recipe.ingredients[raw_id])):
			return false
	return true


func craft(recipe: CraftingRecipe, inventory: InventorySystem) -> bool:
	if not can_craft(recipe, inventory):
		return false
	for raw_id in recipe.ingredients.keys():
		inventory.remove_item(StringName(String(raw_id)), int(recipe.ingredients[raw_id]))
	inventory.add_item(recipe.output_item_id, recipe.output_count)
	item_crafted.emit(recipe)
	return true
