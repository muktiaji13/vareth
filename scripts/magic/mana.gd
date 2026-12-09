class_name Mana
extends Node
## Mana pool with delayed regeneration. Regeneration only starts after `regen_delay` seconds
## without spending, so casting stays a resource decision.

signal changed(current: float, maximum: float)

@export_range(1.0, 1000.0, 1.0) var max_mana := 100.0
@export_range(0.0, 100.0, 0.1) var regen_per_second := 8.0
@export_range(0.0, 10.0, 0.1) var regen_delay := 1.5

var current := 100.0
var regen_enabled := true
var _since_spent := 999.0


func _ready() -> void:
	current = max_mana


func configure(config: PlayerMagicConfig) -> void:
	max_mana = config.max_mana
	regen_per_second = config.mana_regen_per_second
	regen_delay = config.mana_regen_delay
	refill()


func can_afford(cost: float) -> bool:
	return current >= cost


## Spends mana. Returns false (and spends nothing) if there is not enough.
func spend(cost: float) -> bool:
	if cost > current:
		return false
	if cost > 0.0:
		current -= cost
		_since_spent = 0.0
		changed.emit(current, max_mana)
	return true


func refill() -> void:
	current = max_mana
	_since_spent = 999.0
	changed.emit(current, max_mana)


func restore(amount: float) -> void:
	if amount <= 0.0:
		return
	var next := minf(current + amount, max_mana)
	if not is_equal_approx(next, current):
		current = next
		changed.emit(current, max_mana)


func get_fraction() -> float:
	return current / max_mana


func _physics_process(delta: float) -> void:
	if not regen_enabled or current >= max_mana:
		return
	_since_spent += delta
	if _since_spent < regen_delay:
		return
	current = minf(current + regen_per_second * delta, max_mana)
	changed.emit(current, max_mana)
