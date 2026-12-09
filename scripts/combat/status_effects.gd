class_name StatusEffects
extends Node
## Timed status effects on an actor (Phase 3 Chill + Phase 7 elemental statuses & buffs).
## Re-applying a status refreshes its duration and keeps the stronger magnitude (no stacking).

signal changed

const CHILL := &"chill"
const ROOTED := &"rooted"
const SHOCKED := &"shocked"
const VOID_MARKED := &"void_marked"
const VOID_BLINKED := &"void_blinked"
const AETHER_SURGE := &"aether_surge"

var _effects: Dictionary = {} # StringName -> {"time": float, "magnitude": float}


func apply(effect: StringName, duration: float, magnitude: float = 1.0) -> void:
	if effect == &"" or duration <= 0.0:
		return
	var clamped_magnitude := clampf(magnitude, 0.0, 1.0)
	var current: Dictionary = _effects.get(effect, {})
	_effects[effect] = {
		"time": maxf(duration, float(current.get("time", 0.0))),
		"magnitude": maxf(clamped_magnitude, float(current.get("magnitude", 0.0))),
	}
	changed.emit()


func has(effect: StringName) -> bool:
	return _effects.has(effect)


func get_magnitude(effect: StringName) -> float:
	return float(_effects.get(effect, {}).get("magnitude", 0.0))


func get_time_left(effect: StringName) -> float:
	return float(_effects.get(effect, {}).get("time", 0.0))


func consume(effect: StringName) -> bool:
	if not _effects.has(effect):
		return false
	_effects.erase(effect)
	changed.emit()
	return true


func clear() -> void:
	if not _effects.is_empty():
		_effects.clear()
		changed.emit()


## Removes negative debuffs (used by Aether Purify / Shield) while keeping positive caster buffs.
func clear_debuffs() -> void:
	var removed := false
	for debuff in [CHILL, ROOTED, SHOCKED, VOID_MARKED]:
		if _effects.erase(debuff):
			removed = true
	if removed:
		changed.emit()


## Multiplier for movement speed: 1 = normal, 0.6 = 40 % chill slow, 0 = rooted.
func get_speed_multiplier() -> float:
	if _effects.has(ROOTED):
		return clampf(1.0 - float(_effects[ROOTED].get("magnitude", 1.0)), 0.0, 1.0)
	return clampf(1.0 - float(_effects.get(CHILL, {}).get("magnitude", 0.0)), 0.0, 1.0)


func _physics_process(delta: float) -> void:
	if _effects.is_empty():
		return
	var expired := false
	for effect in _effects.keys():
		_effects[effect]["time"] = float(_effects[effect]["time"]) - delta
		if float(_effects[effect]["time"]) <= 0.0:
			_effects.erase(effect)
			expired = true
	if expired:
		changed.emit()
