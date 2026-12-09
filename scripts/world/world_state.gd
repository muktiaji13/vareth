class_name WorldState
extends Node
## Persistent world flags (opened chests, burned barriers, met NPCs, defeated bosses).
## Plain String -> Variant dictionary so SaveSystem serializes it cleanly without objects.

signal flag_changed(key: String, value: Variant)

var _flags: Dictionary = {}


func set_flag(key: String, value: Variant = true) -> void:
	if key.is_empty():
		return
	_flags[key] = value
	flag_changed.emit(key, value)


func has_flag(key: String) -> bool:
	var val: Variant = _flags.get(key, false)
	if val is bool:
		return val
	if val is String:
		return not (val as String).is_empty()
	if val is int or val is float:
		return val != 0
	return val != null


func get_flag(key: String, default: Variant = null) -> Variant:
	return _flags.get(key, default)


func clear() -> void:
	_flags.clear()


func to_dict() -> Dictionary:
	return _flags.duplicate(true)


func from_dict(data: Dictionary) -> void:
	_flags.clear()
	for key in data.keys():
		_flags[String(key)] = data[key]
