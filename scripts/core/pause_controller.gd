class_name PauseController
extends Node
## Esc / Start pauses the whole game and frees the mouse; pressing it again resumes and
## recaptures. Lives under Main with process_mode ALWAYS so it still hears the key while paused.
## Everything else under Main stays pausable. This is a minimal pause: a real pause menu
## (settings, save/load, quit) replaces the label later.

signal pause_changed(paused: bool)

@export var hud: Hud


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed(&"pause"):
		set_paused(not get_tree().paused)


func set_paused(value: bool) -> void:
	get_tree().paused = value
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if value else Input.MOUSE_MODE_CAPTURED
	if hud != null:
		hud.show_pause(value)
	pause_changed.emit(value)
