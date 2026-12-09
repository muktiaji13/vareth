class_name PlayerState
extends Node
## Base class for player locomotion states. Child nodes of PlayerStateMachine.
## States own their transition rules; shared physics helpers live on PlayerController.

var player: PlayerController
var machine: PlayerStateMachine


## `payload` carries data from the previous state (e.g. {"impact_speed": 12.0}).
func enter(_previous: StringName, _payload: Dictionary) -> void:
	pass


func exit() -> void:
	pass


func physics_update(_delta: float) -> void:
	pass
