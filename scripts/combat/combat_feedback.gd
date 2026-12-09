class_name CombatFeedback
extends Node
## Juice for combat events, kept apart from the simulation: it only shakes the camera and
## briefly slows time. Never moves bodies or changes damage. Child of the player.
## Per-hit strength comes from the AttackDefinition (shake, hit_stop); the knobs below are
## feedback-wide.

## Accessibility / test switch.
@export var enabled := true
## Time scale during a hit-stop (1 = no slowdown).
@export_range(0.0, 1.0, 0.01) var hit_stop_time_scale := 0.05

var _stop_id := 0
var _stop_active := false
var _scale_before_stop := 1.0
var _camera_rig: CameraRig


func bind(player: PlayerController) -> void:
	_camera_rig = player.camera_rig
	player.hit_landed.connect(_on_hit_landed)
	player.damaged.connect(_on_player_damaged)


func hit_stop(duration: float) -> void:
	if not enabled or duration <= 0.0:
		return
	_stop_id += 1
	var my_id := _stop_id
	if not _stop_active:
		_stop_active = true
		_scale_before_stop = Engine.time_scale
	Engine.time_scale = hit_stop_time_scale
	# ignore_time_scale = true: the timer still fires in real time while the game is slowed.
	await get_tree().create_timer(duration, true, false, true).timeout
	if my_id == _stop_id: # a newer hit-stop owns the restore
		Engine.time_scale = _scale_before_stop
		_stop_active = false


func _exit_tree() -> void:
	if _stop_active:
		Engine.time_scale = _scale_before_stop
		_stop_active = false


func _on_hit_landed(_hurtbox: Hurtbox, info: DamageInfo) -> void:
	_apply(info)


func _on_player_damaged(info: DamageInfo) -> void:
	_apply(info)


func _apply(info: DamageInfo) -> void:
	if not enabled:
		return
	_camera_rig.add_trauma(info.attack.shake)
	hit_stop(info.attack.hit_stop)
