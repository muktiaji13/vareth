class_name StatusEffects
extends Node
## Timed status effects on an actor. Phase 3 has one: &"chill" (movement slow). Re-applying a
## status refreshes its duration and keeps the stronger magnitude (no stacking).

signal changed

const CHILL := &"chill"

var _effects: Dictionary = {} # name -> {"time": float, "magnitude": float}


func apply(effect: StringName, duration: float, magnitude: float) -> void:
	if duration <= 0.0:
		return
	var clamped_magnitude := clampf(magnitude, 0.0, 1.0)
	var current: Dictionary = _effects.get(effect, {})
	_effects[effect] = {
		"time": maxf(duration, current.get("time", 0.0)),
		"magnitude": maxf(clamped_magnitude, current.get("magnitude", 0.0)),
	}
	changed.emit()


func has(effect: StringName) -> bool:
	return _effects.has(effect)


func get_time_left(effect: StringName) -> float:
	return _effects.get(effect, {}).get("time", 0.0)


func clear() -> void:
	if not _effects.is_empty():
		_effects.clear()
		changed.emit()


## Multiplier for movement speed: 1 = normal, 0.6 = 40 % slow.
func get_speed_multiplier() -> float:
	return clampf(1.0 - _effects.get(CHILL, {}).get("magnitude", 0.0), 0.0, 1.0)


func _physics_process(delta: float) -> void:
	if _effects.is_empty():
		return
	var expired := false
	for effect in _effects.keys():
		_effects[effect]["time"] -= delta
		if _effects[effect]["time"] <= 0.0:
			_effects.erase(effect)
			expired = true
	if expired:
		changed.emit()
