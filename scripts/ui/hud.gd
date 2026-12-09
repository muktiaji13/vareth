class_name Hud
extends CanvasLayer
## Minimal HUD: interaction prompt, transient message, and a toggleable debug overlay (F3).
## Bound to a player with bind_player(); the player knows nothing about the HUD.

const MESSAGE_SECONDS := 3.5
const DEBUG_REFRESH_SECONDS := 0.25
const TARGET_BAR_SECONDS := 4.0

var _player: PlayerController
var _inventory: InventorySystem
var _quests: QuestSystem
var _progression: ProgressionSystem
var _boss: BossController
var _message_time_left := 0.0
var _debug_accumulator := 0.0
var _target_health: Health
var _target_time_left := 0.0
var _modal_open := false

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
@onready var _boss_bar: ProgressBar = $BossBar
@onready var _boss_label: Label = $BossBar/BossLabel
@onready var _boss_status_label: Label = $BossStatusLabel
@onready var _quest_tracker: PanelContainer = $QuestTracker
@onready var _quest_tracker_label: Label = $QuestTracker/QuestTrackerLabel
@onready var _quick_bar_label: Label = $QuickBarLabel

var _slot_widgets: Array[SpellSlotWidget] = []


func _ready() -> void:
	_prompt_label.visible = false
	_message_label.visible = false
	_debug_label.visible = false
	_target_bar.visible = false
	_death_label.visible = false
	_pause_label.visible = false
	_boss_bar.visible = false
	_boss_status_label.visible = false
	_quest_tracker.visible = false
	_update_crosshair()


func bind_session(inventory: InventorySystem, quests: QuestSystem,
		progression: ProgressionSystem = null) -> void:
	if _inventory != null and is_instance_valid(_inventory) and _inventory.changed.is_connected(_refresh_quick_bar):
		_inventory.changed.disconnect(_refresh_quick_bar)
	if _quests != null and is_instance_valid(_quests) and _quests.changed.is_connected(_refresh_quest_tracker):
		_quests.changed.disconnect(_refresh_quest_tracker)
	if _progression != null and is_instance_valid(_progression) and _progression.changed.is_connected(_refresh_quick_bar):
		_progression.changed.disconnect(_refresh_quick_bar)
	_inventory = inventory
	_quests = quests
	_progression = progression
	if _inventory != null:
		_inventory.changed.connect(_refresh_quick_bar)
	if _progression != null:
		_progression.changed.connect(_refresh_quick_bar)
	_refresh_quick_bar()
	if _quests != null:
		_quests.changed.connect(_refresh_quest_tracker)
		_refresh_quest_tracker()


func bind_boss(boss: BossController) -> void:
	unbind_boss()
	if boss == null or not is_instance_valid(boss):
		return
	_boss = boss
	_hide_target()
	_boss.health.changed.connect(_on_boss_health_changed)
	_boss.phase_changed.connect(_on_boss_phase_changed)
	_boss.shield_changed.connect(_on_boss_shield_changed)
	_boss.defeated.connect(_on_boss_defeated)
	_boss_bar.visible = true
	_on_boss_health_changed(_boss.health.current, _boss.health.max_health)
	_on_boss_shield_changed(_boss.crystal_shield_active)


func unbind_boss() -> void:
	if _boss != null and is_instance_valid(_boss):
		if _boss.health.changed.is_connected(_on_boss_health_changed):
			_boss.health.changed.disconnect(_on_boss_health_changed)
		if _boss.phase_changed.is_connected(_on_boss_phase_changed):
			_boss.phase_changed.disconnect(_on_boss_phase_changed)
		if _boss.shield_changed.is_connected(_on_boss_shield_changed):
			_boss.shield_changed.disconnect(_on_boss_shield_changed)
		if _boss.defeated.is_connected(_on_boss_defeated):
			_boss.defeated.disconnect(_on_boss_defeated)
	_boss = null
	_boss_bar.visible = false
	_boss_status_label.visible = false


func bind_player(player: PlayerController) -> void:
	_unbind_player()
	_player = player
	player.health.changed.connect(_on_player_health_changed)
	player.health.shield_changed.connect(_on_player_shield_changed)
	player.died.connect(_on_player_died)
	player.revived.connect(_on_player_revived)
	player.hit_landed.connect(_on_player_hit_landed)
	_on_player_health_changed(player.health.current, player.health.max_health)
	player.mana.changed.connect(_on_player_mana_changed)
	_on_player_mana_changed(player.mana.current, player.mana.max_mana)
	player.spell_caster.cast_failed.connect(_on_cast_failed)
	player.spell_caster.loadout_changed.connect(_refresh_spell_bar)
	_build_spell_bar()
	player.interaction_sensor.focus_changed.connect(_on_focus_changed)
	player.interaction_sensor.interaction_performed.connect(_on_interaction_performed)


func _unbind_player() -> void:
	if _player == null or not is_instance_valid(_player):
		_player = null
		return
	if _player.health.changed.is_connected(_on_player_health_changed):
		_player.health.changed.disconnect(_on_player_health_changed)
	if _player.health.shield_changed.is_connected(_on_player_shield_changed):
		_player.health.shield_changed.disconnect(_on_player_shield_changed)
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
	if _player.spell_caster.loadout_changed.is_connected(_refresh_spell_bar):
		_player.spell_caster.loadout_changed.disconnect(_refresh_spell_bar)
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


func set_modal_open(open: bool) -> void:
	_modal_open = open
	if open:
		_prompt_label.visible = false
	elif is_instance_valid(_player):
		_on_focus_changed(_player.interaction_sensor.current)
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
	var shield_val := _player.health.shield if is_instance_valid(_player) else 0.0
	if shield_val > 0.0:
		_health_label.text = "%d / %d  (+%d Shield)" % [ceili(current), int(maximum), ceili(shield_val)]
	else:
		_health_label.text = "%d / %d" % [ceili(current), int(maximum)]


func _on_player_shield_changed(_current: float, _maximum: float) -> void:
	if is_instance_valid(_player):
		_on_player_health_changed(_player.health.current, _player.health.max_health)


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
		var cost := _player.spell_caster.get_effective_mana_cost(spell)
		var affordable := spell == null or _player.mana.can_afford(cost)
		_slot_widgets[slot].show_state(spell, _player.spell_caster.get_cooldown_fraction(slot), affordable, cost)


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
	_crosshair.visible = not _death_label.visible and not _pause_label.visible and not _modal_open


func _on_player_hit_landed(hurtbox: Hurtbox, _info: DamageInfo) -> void:
	if _boss != null and is_instance_valid(_boss) and hurtbox.actor == _boss:
		return # boss uses the dedicated BossBar
	_hide_target()
	if hurtbox.target_health == null:
		return
	_target_health = hurtbox.target_health
	_target_health.changed.connect(_on_target_health_changed)
	_target_label.text = hurtbox.get_actor_name()
	_target_bar.visible = true
	_target_time_left = TARGET_BAR_SECONDS # set first: a killing blow shortens it below
	_on_target_health_changed(_target_health.current, _target_health.max_health)


func _on_boss_health_changed(current: float, maximum: float) -> void:
	_boss_bar.max_value = maximum
	_boss_bar.value = current
	var phase_num := _boss.phase if is_instance_valid(_boss) else 1
	var boss_name := _boss.display_name if is_instance_valid(_boss) else "Boss"
	_boss_label.text = "%s  —  Phase %d  (%d / %d)" % [boss_name, phase_num, ceili(current), int(maximum)]


func _on_boss_phase_changed(new_phase: int) -> void:
	var boss_name := _boss.display_name if is_instance_valid(_boss) else "The Boss"
	if is_instance_valid(_boss):
		_on_boss_health_changed(_boss.health.current, _boss.health.max_health)
	if new_phase == 3:
		show_message("%s enters Phase 3!" % boss_name)


func _on_boss_shield_changed(active: bool) -> void:
	_boss_status_label.visible = active
	if active:
		var boss_name := _boss.display_name if is_instance_valid(_boss) else "the boss"
		_boss_status_label.text = "CRYSTAL BARRIER — Break with Magic!"
		show_message("Crystal Barrier raised! Hit %s with a spell to shatter it." % boss_name)


func _on_boss_defeated(_boss_node: BossController) -> void:
	unbind_boss()


func _refresh_quick_bar() -> void:
	var hp_n := _inventory.get_count(&"health_potion") if _inventory != null else 0
	var mp_n := _inventory.get_count(&"mana_potion") if _inventory != null else 0
	var lv_line := ""
	if _progression != null:
		var next_xp := _progression.get_xp_to_next()
		var xp_s := "MAX" if next_xp <= 0 else "%d/%d XP" % [_progression.xp, next_xp]
		var pts := _progression.attribute_points + _progression.skill_points
		var badge := " (+%d!)" % pts if pts > 0 else ""
		lv_line = "Lv %d (%s)%s  [%s] Magic\n" % [
				_progression.level, xp_s, badge, get_action_label(&"spellbook")]
	_quick_bar_label.text = "%s[%s] HP:%d  [%s] MP:%d  [%s] Pack  [%s] Quest  [%s] Skills" % [
		lv_line,
		get_action_label(&"quick_heal"), hp_n,
		get_action_label(&"quick_mana"), mp_n,
		get_action_label(&"inventory"),
		get_action_label(&"journal"),
		get_action_label(&"character_sheet"),
	]


func _refresh_quest_tracker() -> void:
	if _quests == null:
		_quest_tracker.visible = false
		return
	var active := _quests.get_active_quests()
	if active.is_empty():
		_quest_tracker.visible = false
		return
	var lines: Array[String] = []
	for quest in active:
		lines.append("%s\n  • %s" % [quest.title, _quests.get_current_objective_text(quest.id)])
	_quest_tracker_label.text = "\n".join(lines)
	_quest_tracker.visible = true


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
