class_name Waystone
extends Interactable
## Checkpoint rune stone: restores player HP/Mana, sets spawn checkpoint, and triggers autosave.

signal rested(waystone: Waystone)

@export var waystone_id: StringName = &"eldoria_village"


func _ready() -> void:
	super._ready()
	if prompt_text == "Interact":
		prompt_text = "Rest & Save at Waystone"


func _on_interact(_interactor: Node) -> String:
	rested.emit(self)
	return "Rested at Waystone — health, mana restored & progress saved"
