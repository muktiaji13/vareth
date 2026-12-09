class_name Interactable
extends Area3D
## Something the player can interact with. Detected by the player's InteractionSensor.
## Subclass and override _on_interact() for custom behaviour; return the message to show.

signal interacted(interactor: Node)

@export var prompt_text := "Interact"
@export_multiline var message := ""


func _ready() -> void:
	collision_layer = PhysicsLayers.INTERACTABLE
	collision_mask = 0
	monitoring = false
	monitorable = true


func can_interact(_interactor: Node) -> bool:
	return true


func interact(interactor: Node) -> String:
	interacted.emit(interactor)
	return _on_interact(interactor)


func _on_interact(_interactor: Node) -> String:
	return message
