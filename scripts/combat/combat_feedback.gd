class_name CombatFeedback
extends Node
## Juice for combat events, kept apart from the simulation: it only shakes the camera and
## briefly slows time. Never moves bodies or changes damage. Child of the player.

## Accessibility / test switch.
@export var enabled := true

var _hit_stop_id := 0
var _camera_rig: CameraRig


func bind(player: PlayerController) -> void:
	_camera_rig = player.camera_rig
	player.hit_landed.connect(_on_hit_landed)
	player.damaged.connect(_on_player_damaged)


func hit_stop(duration: float, slow: float = 0.05) -> void:
	if not enabled or duration <= 0.0:
		return
	_hit_stop_id += 1
	var my_id := _hit_stop_id
	Engine.time_scale = slow
	# ignore_time_scale = true: the timer still fires in real time while the game is slowed.
	await get_tree().create_timer(duration, true, false, true).timeout
	if my_id == _hit_stop_id: # a newer hit-stop owns the restore
		Engine.time_scale = 1.0


func _exit_tree() -> void:
	Engine.time_scale = 1.0


func _on_hit_landed(_hurtbox: Hurtbox, info: DamageInfo) -> void:
	if not enabled:
		return
	_camera_rig.add_trauma(info.attack.shake)
	hit_stop(info.attack.hit_stop)


func _on_player_damaged(info: DamageInfo) -> void:
	if not enabled:
		return
	_camera_rig.add_trauma(maxf(info.attack.shake, 0.35))
	hit_stop(0.05)
