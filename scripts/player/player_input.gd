class_name PlayerInput
extends Node
## Translates InputMap actions into gameplay intent for the player.
## Gameplay never reads raw keys. Tests set `scripted = true` and drive the fields directly.

signal interact_requested

const SPELL_ACTIONS: Array[StringName] = [&"spell_1", &"spell_2", &"spell_3", &"spell_4"]
const SABER_SKILL_ACTIONS: Array[StringName] = [&"saber_skill_1", &"saber_skill_2", &"saber_skill_3"]
const COMBAT_ACTIONS: Array[StringName] = [&"attack_light", &"attack_heavy", &"dodge",
		&"spell_1", &"spell_2", &"spell_3", &"spell_4",
		&"saber_skill_1", &"saber_skill_2", &"saber_skill_3", &"saber_ultimate"]

## x: right (+) / left (-), y: back (+) / forward (-). Radial deadzone applied by Input.get_vector.
var move_vector := Vector2.ZERO
var sprint_held := false
var jump_held := false
var walk_toggled := false
var scripted := false

var _clock := 0.0
var _buffer := ActionBuffer.new()
## Light/heavy/dodge presses: remembered briefly so a press during recovery still fires.
var _combat_buffer := ActionBuffer.new()


func configure(jump_buffer_seconds: float, combat_buffer_seconds: float) -> void:
	_buffer.window = jump_buffer_seconds
	_combat_buffer.window = combat_buffer_seconds


## Call once per physics tick before any state logic runs.
func poll(delta: float) -> void:
	_clock += delta
	if scripted:
		return
	move_vector = Input.get_vector(&"move_left", &"move_right", &"move_forward", &"move_back")
	sprint_held = Input.is_action_pressed(&"sprint")
	jump_held = Input.is_action_pressed(&"jump")
	if Input.is_action_just_pressed(&"sprint"):
		walk_toggled = false
	if Input.is_action_just_pressed(&"walk_toggle"):
		walk_toggled = not walk_toggled
	if Input.is_action_just_pressed(&"jump"):
		press_jump()
	if Input.is_action_just_pressed(&"interact"):
		request_interact()
	for action: StringName in COMBAT_ACTIONS:
		if Input.is_action_just_pressed(action):
			press_combat(action)


func press_jump() -> void:
	_buffer.press(&"jump", _clock)


func consume_jump() -> bool:
	return _buffer.consume(&"jump", _clock)


func has_pending_jump() -> bool:
	return _buffer.has_pending(&"jump", _clock)


## `action` is one of COMBAT_ACTIONS.
func press_combat(action: StringName) -> void:
	_combat_buffer.press(action, _clock)


func consume_combat(action: StringName) -> bool:
	return _combat_buffer.consume(action, _clock)


func has_pending_combat(action: StringName) -> bool:
	return _combat_buffer.has_pending(action, _clock)


func request_interact() -> void:
	interact_requested.emit()


## Drop buffered presses on death, pause, cutscene and scene change.
func clear_buffers() -> void:
	_buffer.clear()
	_combat_buffer.clear()


func get_gait(config: PlayerMovementConfig) -> PlayerMovementConfig.Gait:
	return classify_gait(move_vector.length(), sprint_held, walk_toggled, config.walk_stick_threshold)


static func classify_gait(magnitude: float, sprint: bool, walk_mode: bool,
		walk_threshold: float) -> PlayerMovementConfig.Gait:
	if sprint and magnitude > 0.0:
		return PlayerMovementConfig.Gait.SPRINT
	if walk_mode or (magnitude > 0.0 and magnitude < walk_threshold):
		return PlayerMovementConfig.Gait.WALK
	return PlayerMovementConfig.Gait.RUN
