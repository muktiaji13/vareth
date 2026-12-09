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
	"res://data/recipes/craft_ashen_greatsword.tres",
	"res://data/recipes/craft_crystal_plate.tres",
	"res://data/recipes/craft_rift_band.tres",
	"res://data/recipes/craft_void_catalyst.tres",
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


func has_ingredients(recipe: CraftingRecipe, inventory: InventorySystem) -> bool:
	if recipe == null or inventory == null or recipe.ingredients.is_empty():
		return false
	for raw_id in recipe.ingredients.keys():
		var need := int(recipe.ingredients[raw_id])
		if need < 1 or not inventory.has_item(StringName(String(raw_id)), need):
			return false
	return true


func has_output_space(recipe: CraftingRecipe, inventory: InventorySystem) -> bool:
	if recipe == null or inventory == null or recipe.output_count < 1:
		return false
	var out_def := inventory.get_definition(recipe.output_item_id)
	if out_def == null:
		return false
	return inventory.get_count(recipe.output_item_id) + recipe.output_count <= out_def.max_stack


func can_craft(recipe: CraftingRecipe, inventory: InventorySystem) -> bool:
	return has_output_space(recipe, inventory) and has_ingredients(recipe, inventory)


func craft(recipe: CraftingRecipe, inventory: InventorySystem) -> bool:
	if not can_craft(recipe, inventory):
		return false
	for raw_id in recipe.ingredients.keys():
		inventory.remove_item(StringName(String(raw_id)), int(recipe.ingredients[raw_id]))
	inventory.add_item(recipe.output_item_id, recipe.output_count)
	item_crafted.emit(recipe)
	return true
