class_name PlayerState
extends State
## Base class for player states. States own their transition rules; shared physics
## helpers live on PlayerController.

var player: PlayerController


func bind(actor: Node) -> void:
	player = actor as PlayerController
