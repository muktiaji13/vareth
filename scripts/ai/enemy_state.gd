class_name EnemyState
extends State
## Base class for enemy AI states. Layers: the controller perceives (facts), states decide,
## the controller's helpers path and steer.

var enemy: EnemyController


func bind(actor: Node) -> void:
	enemy = actor as EnemyController
