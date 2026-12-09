class_name Health
extends Node
## Hit points for any actor, plus optional timed absorbing barrier (e.g. Aether Shield).
## Invulnerability comes from named sources (dodge frames, post-hit grace, blink, cutscenes...)
## so independent systems never clear each other's flag.

signal changed(current: float, maximum: float)
signal shield_changed(current: float, maximum: float)
signal damaged(amount: float)
signal died

@export_range(1.0, 10000.0, 1.0) var max_health := 100.0

var current := 100.0
var shield := 0.0
var max_shield := 0.0
var last_absorbed := 0.0
var _shield_time_left := 0.0
var _invulnerability_sources: Dictionary = {}
var _dead := false


func _ready() -> void:
	current = max_health
	set_physics_process(false)


func _physics_process(delta: float) -> void:
	if shield <= 0.0:
		set_physics_process(false)
		return
	_shield_time_left -= delta
	if _shield_time_left <= 0.0:
		clear_shield()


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


func apply_shield(amount: float, duration: float) -> void:
	if _dead or amount <= 0.0 or duration <= 0.0:
		return
	shield = maxf(shield, amount)
	max_shield = maxf(max_shield, shield)
	_shield_time_left = maxf(_shield_time_left, duration)
	set_physics_process(true)
	shield_changed.emit(shield, max_shield)


func clear_shield() -> void:
	if shield > 0.0 or max_shield > 0.0:
		shield = 0.0
		max_shield = 0.0
		_shield_time_left = 0.0
		set_physics_process(false)
		shield_changed.emit(0.0, 0.0)


## Returns the HP damage actually dealt (0 when invulnerable, already dead, or fully absorbed).
## `last_absorbed` records how much of the hit was absorbed by the temporary shield.
func apply_damage(amount: float) -> float:
	last_absorbed = 0.0
	if _dead or is_invulnerable() or amount <= 0.0:
		return 0.0
	var remaining := amount
	if shield > 0.0:
		var absorbed := minf(shield, remaining)
		last_absorbed = absorbed
		shield -= absorbed
		remaining -= absorbed
		if shield <= 0.0:
			clear_shield()
		else:
			shield_changed.emit(shield, max_shield)
		if remaining <= 0.0:
			return 0.0
	var dealt := minf(remaining, current)
	current -= dealt
	damaged.emit(dealt)
	changed.emit(current, max_health)
	if current <= 0.0:
		_dead = true
		clear_shield()
		died.emit()
	return dealt


func heal(amount: float) -> void:
	if _dead or amount <= 0.0:
		return
	current = minf(current + amount, max_health)
	changed.emit(current, max_health)


## Full restore, used by retry/respawn. Also clears invulnerability and temporary shields.
func reset() -> void:
	_dead = false
	current = max_health
	clear_invulnerability()
	clear_shield()
	changed.emit(current, max_health)


func get_fraction() -> float:
	return current / max_health
