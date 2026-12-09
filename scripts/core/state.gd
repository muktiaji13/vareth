class_name State
extends Node
## Base class for states of any actor (player, enemy). Child nodes of a StateMachine.
## Subclasses override bind() to keep a typed reference to their actor.

var machine: StateMachine


## Called once by StateMachine.setup().
func bind(_actor: Node) -> void:
	pass


## `payload` carries data from the previous state (e.g. {"impact_speed": 12.0}).
func enter(_previous: StringName, _payload: Dictionary) -> void:
	pass


func exit() -> void:
	pass


func physics_update(_delta: float) -> void:
	pass
