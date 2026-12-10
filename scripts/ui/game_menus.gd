class_name GameMenus
extends CanvasLayer
## Coordinates all modal Phase 4 UI screens (Pause, Dialogue, Inventory, Quest Journal) so only
## one screen is open at a time and pause/mouse-capture state stays consistent.

signal save_requested
signal load_requested
signal quit_requested
signal return_eldoria_requested
signal toast_requested(text: String)

enum Screen { NONE, PAUSE, DIALOGUE, INVENTORY, JOURNAL, CHARACTER, CRAFTING, SPELLBOOK, SETTINGS, ENDING }

var active_screen: Screen = Screen.NONE
var _hud: Hud
var _player: PlayerController
var _save_check_callable: Callable

var pause_menu := PauseMenu.new()
var dialogue_panel := DialoguePanel.new()
var inventory_panel := InventoryPanel.new()
var journal_panel := QuestJournalPanel.new()
var character_panel := CharacterPanel.new()
var crafting_panel := CraftingPanel.new()
var spellbook_panel := SpellbookPanel.new()
var settings_panel := SettingsPanel.new()
var ending_panel := EndingPanel.new()


func _ready() -> void:
	layer = 10
	process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(pause_menu)
	add_child(dialogue_panel)
	add_child(inventory_panel)
	add_child(journal_panel)
	add_child(character_panel)
	add_child(crafting_panel)
	add_child(spellbook_panel)
	add_child(settings_panel)
	add_child(ending_panel)

	pause_menu.resume_requested.connect(close_all)
	pause_menu.save_requested.connect(func() -> void: save_requested.emit())
	pause_menu.load_requested.connect(func() -> void: load_requested.emit())
	pause_menu.settings_requested.connect(open_settings)
	pause_menu.quit_requested.connect(func() -> void: quit_requested.emit())
	dialogue_panel.dialogue_finished.connect(close_all)
	inventory_panel.closed.connect(close_all)
	inventory_panel.item_used_feedback.connect(func(msg: String) -> void: toast_requested.emit(msg))
	journal_panel.closed.connect(close_all)
	character_panel.closed.connect(close_all)
	character_panel.feedback_requested.connect(func(msg: String) -> void: toast_requested.emit(msg))
	crafting_panel.closed.connect(close_all)
	crafting_panel.crafted_feedback.connect(func(msg: String) -> void: toast_requested.emit(msg))
	spellbook_panel.closed.connect(close_all)
	spellbook_panel.feedback_requested.connect(func(msg: String) -> void: toast_requested.emit(msg))
	settings_panel.closed.connect(open_pause)
	settings_panel.feedback_requested.connect(func(msg: String) -> void: toast_requested.emit(msg))
	ending_panel.continue_requested.connect(close_all)
	ending_panel.return_eldoria_requested.connect(func() -> void:
			close_all()
			return_eldoria_requested.emit())


func setup(hud: Hud, inventory: InventorySystem, quests: QuestSystem, player: PlayerController,
		has_save_fn: Callable, progression: ProgressionSystem = null,
		crafting: CraftingSystem = null, settings: SettingsManager = null) -> void:
	_hud = hud
	_player = player
	_save_check_callable = has_save_fn
	inventory_panel.bind(inventory, player)
	journal_panel.bind(quests)
	character_panel.bind(progression, inventory)
	crafting_panel.bind(crafting, inventory)
	spellbook_panel.bind(player.spell_caster if player != null else null, progression)
	settings_panel.bind(settings)


func _input(event: InputEvent) -> void:
	if event.is_echo():
		return
	if is_instance_valid(_player) and _player.saber_kit != null and _player.saber_kit.ultimate_in_progress:
		return # never allow modal menus to interrupt Excalibur Global Stasis
	if active_screen == Screen.SETTINGS and settings_panel.is_capturing_key():
		return # let SettingsPanel capture the new key (or Esc cancel) directly
	if event.is_action_pressed(&"pause"):
		if active_screen == Screen.NONE:
			open_pause()
		else:
			close_all()
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed(&"inventory"):
		if active_screen == Screen.INVENTORY:
			close_all()
		elif active_screen == Screen.NONE and not _is_player_dead():
			open_inventory()
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed(&"journal"):
		if active_screen == Screen.JOURNAL:
			close_all()
		elif active_screen == Screen.NONE and not _is_player_dead():
			open_journal()
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed(&"character_sheet"):
		if active_screen == Screen.CHARACTER:
			close_all()
		elif active_screen == Screen.NONE and not _is_player_dead():
			open_character()
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed(&"spellbook"):
		if active_screen == Screen.SPELLBOOK:
			close_all()
		elif active_screen == Screen.NONE and not _is_player_dead():
			open_spellbook()
		get_viewport().set_input_as_handled()


func open_pause() -> void:
	_close_panels_only()
	active_screen = Screen.PAUSE
	var has_save := bool(_save_check_callable.call()) if _save_check_callable.is_valid() else false
	pause_menu.open(has_save, not _is_player_dead())
	_apply_pause_state(true)


func open_dialogue(runner: DialogueRunner) -> bool:
	_close_panels_only()
	if not dialogue_panel.open(runner):
		close_all()
		return false
	active_screen = Screen.DIALOGUE
	_apply_pause_state(true)
	return true


func open_inventory() -> void:
	if _is_player_dead():
		return
	_close_panels_only()
	active_screen = Screen.INVENTORY
	inventory_panel.open()
	_apply_pause_state(true)


func open_journal() -> void:
	if _is_player_dead():
		return
	_close_panels_only()
	active_screen = Screen.JOURNAL
	journal_panel.open()
	_apply_pause_state(true)


func open_character() -> void:
	if _is_player_dead():
		return
	_close_panels_only()
	active_screen = Screen.CHARACTER
	character_panel.open()
	_apply_pause_state(true)


func open_crafting() -> void:
	if _is_player_dead():
		return
	_close_panels_only()
	active_screen = Screen.CRAFTING
	crafting_panel.open()
	_apply_pause_state(true)


func open_spellbook() -> void:
	if _is_player_dead():
		return
	_close_panels_only()
	active_screen = Screen.SPELLBOOK
	spellbook_panel.open()
	_apply_pause_state(true)


func open_settings() -> void:
	_close_panels_only()
	active_screen = Screen.SETTINGS
	settings_panel.open()
	_apply_pause_state(true)


func open_ending(ending_id: String, world_state: WorldState, quests: QuestSystem,
		progression: ProgressionSystem) -> void:
	_close_panels_only()
	active_screen = Screen.ENDING
	ending_panel.open(ending_id, world_state, quests, progression)
	_apply_pause_state(true)


func close_all() -> void:
	_close_panels_only()
	active_screen = Screen.NONE
	if is_instance_valid(_player):
		_player.input.clear_buffers()
		Input.action_release(&"jump") # prevent Space confirming a modal button from jumping
	_apply_pause_state(false)


func is_any_open() -> bool:
	return active_screen != Screen.NONE


func _is_player_dead() -> bool:
	return is_instance_valid(_player) and _player.is_dead()


func _close_panels_only() -> void:
	pause_menu.close()
	dialogue_panel.close()
	inventory_panel.close()
	journal_panel.close()
	character_panel.close()
	crafting_panel.close()
	spellbook_panel.close()
	settings_panel.close()
	ending_panel.close()


func _apply_pause_state(paused: bool) -> void:
	get_tree().paused = paused
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if paused else Input.MOUSE_MODE_CAPTURED
	if _hud != null:
		_hud.set_modal_open(paused)
		_hud.show_pause(false)
