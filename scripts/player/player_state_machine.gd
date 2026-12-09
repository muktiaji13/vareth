class_name PlayerStateMachine
extends Node
## Owns the active PlayerState. States are child nodes named after their key
## (Idle, Move, Jump, Fall, Land). Transitions are requested by states.

signal state_changed(previous: StringName, current: StringName)

## A state may hand off to another within one tick; this bounds ping-pong.
const MAX_HOPS_PER_TICK := 2

var current: PlayerState
var current_name: StringName = &""
var _states: Dictionary = {}


func setup(player: PlayerController) -> void:
	_states.clear()
	for child in get_children():
		var state := child as PlayerState
		if state == null:
			continue
		state.player = player
		state.machine = self
		_states[StringName(state.name)] = state


func has_state(state_name: StringName) -> bool:
	return _states.has(state_name)


func start(state_name: StringName, payload: Dictionary = {}) -> void:
	current = null
	current_name = &""
	transition_to(state_name, payload)


func transition_to(state_name: StringName, payload: Dictionary = {}) -> void:
	if not _states.has(state_name):
		push_error("PlayerStateMachine: unknown state '%s'" % state_name)
		return
	var previous := current_name
	if current != null:
		current.exit()
	current = _states[state_name]
	current_name = state_name
	current.enter(previous, payload)
	state_changed.emit(previous, state_name)


func physics_update(delta: float) -> void:
	if current == null:
		return
	# After a hand-off, run the new state immediately so no tick of input is lost.
	var hops := 0
	var state := current
	state.physics_update(delta)
	while current != state and hops < MAX_HOPS_PER_TICK:
		hops += 1
		state = current
		state.physics_update(delta)
