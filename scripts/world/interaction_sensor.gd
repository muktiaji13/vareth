class_name InteractionSensor
extends Area3D
## Child of the player. Tracks overlapping Interactables, focuses the nearest usable one
## and performs the interaction on request.

signal focus_changed(interactable: Interactable)
signal interaction_performed(interactable: Interactable, message: String)

var current: Interactable
var _candidates: Array[Interactable] = []
var _interactor: Node


func setup(interactor: Node) -> void:
	_interactor = interactor


func _ready() -> void:
	collision_layer = 0
	collision_mask = PhysicsLayers.INTERACTABLE
	monitoring = true
	monitorable = false
	area_entered.connect(_on_area_entered)
	area_exited.connect(_on_area_exited)


func _physics_process(_delta: float) -> void:
	# Only does work while something is in range.
	if _candidates.is_empty() and current == null:
		return
	_refresh_focus()


## Returns true if an interaction happened.
func try_interact() -> bool:
	_refresh_focus()
	if current == null:
		return false
	var target := current
	var text := target.interact(_interactor)
	interaction_performed.emit(target, text)
	return true


func _on_area_entered(area: Area3D) -> void:
	var interactable := area as Interactable
	if interactable != null and not _candidates.has(interactable):
		_candidates.append(interactable)


func _on_area_exited(area: Area3D) -> void:
	var interactable := area as Interactable
	if interactable != null:
		_candidates.erase(interactable)


func _refresh_focus() -> void:
	var best: Interactable = null
	var best_distance := INF
	for candidate in _candidates:
		if not is_instance_valid(candidate) or not candidate.can_interact(_interactor):
			continue
		var distance := global_position.distance_squared_to(candidate.global_position)
		if distance < best_distance:
			best_distance = distance
			best = candidate
	if best != current:
		current = best
		focus_changed.emit(current)
