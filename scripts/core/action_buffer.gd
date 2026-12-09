class_name ActionBuffer
extends RefCounted
## Remembers discrete presses briefly so an early press still fires when it becomes legal.
## Time is caller-supplied game time (advance it in _physics_process), never wall-clock,
## so the window freezes during pause and hit-stop.

var window := 0.15
var _pressed_at: Dictionary = {}


func _init(window_seconds: float = 0.15) -> void:
	window = window_seconds


func press(action: StringName, now: float) -> void:
	_pressed_at[action] = now


## True at most once per press: consuming erases the press.
func consume(action: StringName, now: float) -> bool:
	if not _pressed_at.has(action) or now - float(_pressed_at[action]) > window:
		return false
	_pressed_at.erase(action)
	return true


func has_pending(action: StringName, now: float) -> bool:
	return _pressed_at.has(action) and now - float(_pressed_at[action]) <= window


## Call on death, pause, cutscene and scene change.
func clear() -> void:
	_pressed_at.clear()
