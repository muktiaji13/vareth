class_name Hud
extends CanvasLayer
## Minimal HUD: interaction prompt, transient message, and a toggleable debug overlay (F3).
## Bound to a player with bind_player(); the player knows nothing about the HUD.

const MESSAGE_SECONDS := 3.5
const DEBUG_REFRESH_SECONDS := 0.25

var _player: PlayerController
var _message_time_left := 0.0
var _debug_accumulator := 0.0

@onready var _prompt_label: Label = $PromptLabel
@onready var _message_label: Label = $MessageLabel
@onready var _debug_label: Label = $DebugLabel


func _ready() -> void:
	_prompt_label.visible = false
	_message_label.visible = false
	_debug_label.visible = false


func bind_player(player: PlayerController) -> void:
	_player = player
	player.interaction_sensor.focus_changed.connect(_on_focus_changed)
	player.interaction_sensor.interaction_performed.connect(_on_interaction_performed)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed(&"toggle_debug_overlay"):
		_debug_label.visible = not _debug_label.visible
		_debug_accumulator = DEBUG_REFRESH_SECONDS # refresh immediately


func _process(delta: float) -> void:
	if _message_time_left > 0.0:
		_message_time_left -= delta
		if _message_time_left <= 0.0:
			_message_label.visible = false
	if _debug_label.visible and _player != null:
		_debug_accumulator += delta
		if _debug_accumulator >= DEBUG_REFRESH_SECONDS:
			_debug_accumulator = 0.0
			_debug_label.text = _build_debug_text()


func show_message(text: String) -> void:
	if text.is_empty():
		return
	_message_label.text = text
	_message_label.visible = true
	_message_time_left = MESSAGE_SECONDS


func _on_focus_changed(interactable: Interactable) -> void:
	if interactable == null:
		_prompt_label.visible = false
		return
	_prompt_label.text = "[%s] %s" % [get_action_label(&"interact"), interactable.prompt_text]
	_prompt_label.visible = true


func _on_interaction_performed(_interactable: Interactable, message: String) -> void:
	show_message(message)


func _build_debug_text() -> String:
	var horizontal_speed := Vector2(_player.velocity.x, _player.velocity.z).length()
	return "FPS %d (%.1f ms)\nState %s  speed %.2f m/s  vy %.2f  floor %s\n" % [
				Engine.get_frames_per_second(),
				Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0,
				_player.state_machine.current_name, horizontal_speed,
				_player.velocity.y, _player.is_on_floor()] \
			+ "Nodes %d  Objects %d  Draw calls %d\nStatic mem %.1f MiB  Camera dist %.2f" % [
				Performance.get_monitor(Performance.OBJECT_NODE_COUNT),
				Performance.get_monitor(Performance.OBJECT_COUNT),
				Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME),
				Performance.get_monitor(Performance.MEMORY_STATIC) / 1048576.0,
				_player.camera_rig.get_current_distance()]


## Human-readable label for the first binding of an action (keyboard first).
static func get_action_label(action: StringName) -> String:
	if not InputMap.has_action(action):
		return "?"
	var events := InputMap.action_get_events(action)
	for event in events:
		if event is InputEventKey:
			var key_event := event as InputEventKey
			if key_event.physical_keycode != KEY_NONE:
				return key_event.as_text_physical_keycode()
			return key_event.as_text_keycode()
	if not events.is_empty():
		return events[0].as_text()
	return "?"
