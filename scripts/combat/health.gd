class_name Health
extends Node
## Hit points for any actor. Invulnerability comes from named sources (dodge frames,
## post-hit grace, cutscenes...) so independent systems never clear each other's flag.

signal changed(current: float, maximum: float)
signal damaged(amount: float)
signal died

@export_range(1.0, 10000.0, 1.0) var max_health := 100.0

var current := 100.0
var _invulnerability_sources: Dictionary = {}
var _dead := false


func _ready() -> void:
	current = max_health


func is_dead() -> bool:
	return _dead


func is_invulnerable() -> bool:
	return not _invulnerability_sources.is_empty()


func set_invulnerable(source: StringName, value: bool) -> void:
	if value:
		_invulnerability_sources[source] = true
	else:
		_invulnerability_sources.erase(source)


func clear_invulnerability() -> void:
	_invulnerability_sources.clear()


## Returns the damage actually dealt (0 when invulnerable or already dead).
func apply_damage(amount: float) -> float:
	if _dead or is_invulnerable() or amount <= 0.0:
		return 0.0
	var dealt := minf(amount, current)
	current -= dealt
	damaged.emit(dealt)
	changed.emit(current, max_health)
	if current <= 0.0:
		_dead = true
		died.emit()
	return dealt


func heal(amount: float) -> void:
	if _dead or amount <= 0.0:
		return
	current = minf(current + amount, max_health)
	changed.emit(current, max_health)


## Full restore, used by retry/respawn. Also clears invulnerability.
func reset() -> void:
	_dead = false
	current = max_health
	clear_invulnerability()
	changed.emit(current, max_health)


func get_fraction() -> float:
	return current / max_health
