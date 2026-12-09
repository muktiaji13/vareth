class_name CraftingStation
extends Interactable
## Village forge & alchemy workbench. Press E to open the CraftingPanel.

signal crafting_requested(station: CraftingStation)


func _ready() -> void:
	super._ready()
	if prompt_text == "Interact":
		prompt_text = "Craft Equipment & Potions"


func _on_interact(_interactor: Node) -> String:
	crafting_requested.emit(self)
	return ""
