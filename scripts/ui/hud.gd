class_name Hud
extends CanvasLayer
## Minimal HUD: interaction prompt, transient message, and a toggleable debug overlay (F3).
## Bound to a player with bind_player(); the player knows nothing about the HUD.

const MESSAGE_SECONDS := 3.5
const DEBUG_REFRESH_SECONDS := 0.25
const TARGET_BAR_SECONDS := 4.0

var _player: PlayerController
var _message_time_left := 0.0
var _debug_accumulator := 0.0
var _target_health: Health
var _target_time_left := 0.0

@onready var _prompt_label: Label = $PromptLabel
@onready var _message_label: Label = $MessageLabel
@onready var _debug_label: Label = $DebugLabel
@onready var _health_bar: ProgressBar = $PlayerHealthBar
@onready var _health_label: Label = $PlayerHealthBar/HealthLabel
@onready var _target_bar: ProgressBar = $TargetBar
@onready var _target_label: Label = $TargetBar/TargetLabel
@onready var _death_label: Label = $DeathLabel
@onready var _pause_label: Label = $PauseLabel
@onready var _mana_bar: ProgressBar = $ManaBar
@onready var _mana_label: Label = $ManaBar/ManaLabel
@onready var _spell_bar: HBoxContainer = $SpellBar
@onready var _crosshair: Control = $Crosshair

var _slot_widgets: Array[SpellSlotWidget] = []


func _ready() -> void:
	_prompt_label.visible = false
	_message_label.visible = false
	_debug_label.visible = false
	_target_bar.visible = false
	_death_label.visible = false
	_pause_label.visible = false
	_update_crosshair()


func bind_player(player: PlayerController) -> void:
	_unbind_player()
	_player = player
	player.health.changed.connect(_on_player_health_changed)
	player.died.connect(_on_player_died)
	player.revived.connect(_on_player_revived)
	player.hit_landed.connect(_on_player_hit_landed)
	_on_player_health_changed(player.health.current, player.health.max_health)
	player.mana.changed.connect(_on_player_mana_changed)
	_on_player_mana_changed(player.mana.current, player.mana.max_mana)
	player.spell_caster.cast_failed.connect(_on_cast_failed)
	_build_spell_bar()
	player.interaction_sensor.focus_changed.connect(_on_focus_changed)
	player.interaction_sensor.interaction_performed.connect(_on_interaction_performed)


func _unbind_player() -> void:
	if _player == null or not is_instance_valid(_player):
		_player = null
		return
	if _player.health.changed.is_connected(_on_player_health_changed):
		_player.health.changed.disconnect(_on_player_health_changed)
	if _player.died.is_connected(_on_player_died):
		_player.died.disconnect(_on_player_died)
	if _player.revived.is_connected(_on_player_revived):
		_player.revived.disconnect(_on_player_revived)
	if _player.hit_landed.is_connected(_on_player_hit_landed):
		_player.hit_landed.disconnect(_on_player_hit_landed)
	if _player.mana.changed.is_connected(_on_player_mana_changed):
		_player.mana.changed.disconnect(_on_player_mana_changed)
	if _player.spell_caster.cast_failed.is_connected(_on_cast_failed):
		_player.spell_caster.cast_failed.disconnect(_on_cast_failed)
	if _player.interaction_sensor.focus_changed.is_connected(_on_focus_changed):
		_player.interaction_sensor.focus_changed.disconnect(_on_focus_changed)
	if _player.interaction_sensor.interaction_performed.is_connected(_on_interaction_performed):
		_player.interaction_sensor.interaction_performed.disconnect(_on_interaction_performed)
	_player = null


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed(&"toggle_debug_overlay"):
		_debug_label.visible = not _debug_label.visible
		_debug_accumulator = DEBUG_REFRESH_SECONDS # refresh immediately


func _process(delta: float) -> void:
	_refresh_spell_bar()
	if _target_time_left > 0.0:
		_target_time_left -= delta
		if _target_time_left <= 0.0:
			_hide_target()
	if _message_time_left > 0.0:
		_message_time_left -= delta
		if _message_time_left <= 0.0:
			_message_label.visible = false
	if _debug_label.visible and is_instance_valid(_player):
		_debug_accumulator += delta
		if _debug_accumulator >= DEBUG_REFRESH_SECONDS:
			_debug_accumulator = 0.0
			_debug_label.text = _build_debug_text()


func show_pause(paused: bool) -> void:
	_pause_label.text = "PAUSED\nPress %s to resume" % get_action_label(&"pause")
	_pause_label.visible = paused
	_update_crosshair()


func refresh_key_labels() -> void:
	for slot in mini(_slot_widgets.size(), PlayerInput.SPELL_ACTIONS.size()):
		_slot_widgets[slot].set_key_text(get_action_label(PlayerInput.SPELL_ACTIONS[slot]))


func show_message(text: String) -> void:
	if text.is_empty():
		return
	_message_label.text = text
	_message_label.visible = true
	_message_time_left = MESSAGE_SECONDS


func _on_player_health_changed(current: float, maximum: float) -> void:
	_health_bar.max_value = maximum
	_health_bar.value = current
	_health_label.text = "%d / %d" % [ceili(current), int(maximum)]


func _on_player_mana_changed(current: float, maximum: float) -> void:
	_mana_bar.max_value = maximum
	_mana_bar.value = current
	_mana_label.text = "%d / %d" % [floori(current), int(maximum)]


func _build_spell_bar() -> void:
	for widget in _slot_widgets:
		widget.queue_free()
	_slot_widgets.clear()
	for slot in PlayerInput.SPELL_ACTIONS.size():
		var widget := SpellSlotWidget.new()
		widget.set_key_text(get_action_label(PlayerInput.SPELL_ACTIONS[slot]))
		_spell_bar.add_child(widget)
		_slot_widgets.append(widget)
	_refresh_spell_bar()


func _refresh_spell_bar() -> void:
	if not is_instance_valid(_player):
		return
	for slot in _slot_widgets.size():
		var spell := _player.spell_caster.get_spell(slot)
		var affordable := spell == null or _player.mana.can_afford(spell.mana_cost)
		_slot_widgets[slot].show_state(spell, _player.spell_caster.get_cooldown_fraction(slot), affordable)


func _on_cast_failed(_slot: int, reason: StringName) -> void:
	match reason:
		&"no_mana":
			show_message("Not enough mana")
		&"empty":
			show_message("No spell in this slot")


func _on_player_died() -> void:
	_death_label.text = "YOU DIED\nPress %s to retry" % get_action_label(&"retry")
	_death_label.visible = true
	_update_crosshair()


func _on_player_revived() -> void:
	_death_label.visible = false
	_update_crosshair()


func _update_crosshair() -> void:
	_crosshair.visible = not _death_label.visible and not _pause_label.visible


func _on_player_hit_landed(hurtbox: Hurtbox, _info: DamageInfo) -> void:
	_hide_target()
	if hurtbox.target_health == null:
		return
	_target_health = hurtbox.target_health
	_target_health.changed.connect(_on_target_health_changed)
	_target_label.text = hurtbox.get_actor_name()
	_target_bar.visible = true
	_target_time_left = TARGET_BAR_SECONDS # set first: a killing blow shortens it below
	_on_target_health_changed(_target_health.current, _target_health.max_health)


func _on_target_health_changed(current: float, maximum: float) -> void:
	_target_bar.max_value = maximum
	_target_bar.value = current
	if current <= 0.0:
		_target_time_left = minf(_target_time_left, 1.0) # linger briefly after the kill


func _hide_target() -> void:
	if _target_health != null and is_instance_valid(_target_health) \
			and _target_health.changed.is_connected(_on_target_health_changed):
		_target_health.changed.disconnect(_on_target_health_changed)
	_target_health = null
	_target_time_left = 0.0
	_target_bar.visible = false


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
