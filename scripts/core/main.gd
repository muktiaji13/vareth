extends Node3D
## Boot scene for the movement prototype: arena + player + HUD.
## Phase 0/1 only. A real boot flow (menu, loading, save select) comes later.

@onready var _player: PlayerController = $Player
@onready var _hud: Hud = $HUD


func _ready() -> void:
	var spawns := get_tree().get_nodes_in_group(&"player_spawn")
	if spawns.is_empty():
		push_warning("Main: no node in group 'player_spawn'; player stays at its scene position")
	else:
		_player.set_spawn((spawns[0] as Node3D).global_transform)
	_hud.bind_player(_player)
