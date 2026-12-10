class_name MainGame
extends Node3D
## Session coordinator: manages modular region loading (Eldoria, Sunken Vault, Ashen Valley),
## Player, Inventory, Crafting, Progression, Quests, WorldState, World Events, Dialogue,
## Boss/Encounters, Save/Load, HUD & Menus.

signal zone_loaded(zone_id: StringName)

const DEFAULT_REGION_PATHS: Array[String] = [
	"res://data/regions/eldoria.tres",
	"res://data/regions/eldoria_vault.tres",
	"res://data/regions/ashen_valley.tres",
	"res://data/regions/crystal_mine.tres",
]
const LOOT_PICKUP_PATH := "res://scenes/interactables/loot_pickup.tscn"
const SFX_PICKUP := "res://assets/audio/sfx/pickup.wav"
const SFX_CHEST := "res://assets/audio/sfx/chest_open.wav"
const SFX_POTION := "res://assets/audio/sfx/potion.wav"
const SFX_QUEST := "res://assets/audio/sfx/quest_update.wav"
const XP_PER_ENEMY := 35
const XP_PER_BOSS := 150
const XP_PER_CHEST := 20

## Configurable paths so headless tests never touch the player's real user:// saves/settings.
var save_path := SaveSystem.MANUAL_SLOT_PATH
var autosave_path := SaveSystem.AUTOSAVE_PATH
var settings_path := SettingsManager.SETTINGS_PATH
var load_settings_on_ready := true
var autosave_enabled := true

var settings := SettingsManager.new()
var regions: Dictionary = {} # StringName -> RegionDefinition
var current_zone_id: StringName = &"eldoria"
var checkpoint_zone_id: StringName = &"eldoria"
var checkpoint_position := Vector3(0, 0.05, 8)
var _current_zone: Node3D
var _active_boss: BossController
var _zone_events: Array[WorldEventZone] = []
var _ui_audio: AudioStreamPlayer
var _loading_save := false

@onready var zone_container: Node3D = $ZoneContainer
@onready var player: PlayerController = $Player
@onready var hud: Hud = $HUD
@onready var encounter: Encounter = $Encounter
@onready var world_state: WorldState = $WorldState
@onready var inventory: InventorySystem = $InventorySystem
@onready var quests: QuestSystem = $QuestSystem
@onready var progression: ProgressionSystem = $ProgressionSystem
@onready var crafting: CraftingSystem = $CraftingSystem
@onready var menus: GameMenus = $GameMenus


func _ready() -> void:
	_ui_audio = AudioStreamPlayer.new()
	_ui_audio.name = &"UiAudio"
	_ui_audio.bus = &"SFX"
	_ui_audio.max_polyphony = 4
	_ui_audio.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(_ui_audio)

	_load_regions()
	inventory.load_default_items()
	quests.load_default_quests()
	progression.load_defaults()
	crafting.load_default_recipes(inventory)
	player.inventory = inventory
	player.progression = progression
	player.refresh_rpg_stats()

	hud.bind_player(player)
	hud.bind_session(inventory, quests, progression)
	settings.settings_path = settings_path
	if load_settings_on_ready:
		settings.load_from_disk(settings_path)
	settings.changed.connect(_apply_settings)
	menus.setup(hud, inventory, quests, player, _has_any_save, progression, crafting, settings)
	menus.save_requested.connect(_on_manual_save_requested)
	menus.load_requested.connect(_on_manual_load_requested)
	menus.quit_requested.connect(func() -> void: get_tree().quit())
	menus.return_eldoria_requested.connect(func() -> void:
			load_zone(&"eldoria", &"village_return", true)
			hud.show_message("Returned to Eldoria — The Living Frontier"))
	menus.toast_requested.connect(hud.show_message)

	inventory.changed.connect(_on_inventory_changed)
	inventory.equipment_changed.connect(func(_w: ItemDefinition) -> void: player.refresh_rpg_stats())
	inventory.item_used.connect(func(_item: ItemDefinition) -> void: _play_sfx(SFX_POTION))
	progression.changed.connect(player.refresh_rpg_stats)
	progression.leveled_up.connect(_on_leveled_up)
	crafting.item_crafted.connect(func(_r: CraftingRecipe) -> void: _play_sfx(SFX_CHEST))
	quests.quest_started.connect(_on_quest_started)
	quests.quest_updated.connect(_on_quest_updated)
	quests.quest_completed.connect(_on_quest_completed)

	encounter.handle_retry_input = false
	encounter.setup(player)
	encounter.enemy_died.connect(_on_enemy_died)
	encounter.cleared.connect(_on_encounter_cleared)
	player.revived.connect(_on_player_revived)
	player.spell_caster.combo_triggered.connect(_on_combo_triggered)

	load_zone(&"eldoria", &"default", false)
	if player.saber_voice != null:
		player.saber_voice.play_voice(&"start", false)


func _unhandled_input(event: InputEvent) -> void:
	if menus.is_any_open():
		return
	if player.is_dead():
		if event.is_action_pressed(&"retry"):
			retry_from_checkpoint()
		return
	if event.is_action_pressed(&"quick_heal"):
		_use_quick_potion(&"health_potion", "Health Potion")
	elif event.is_action_pressed(&"quick_mana"):
		_use_quick_potion(&"mana_potion", "Mana Potion")


func retry_from_checkpoint() -> void:
	if checkpoint_zone_id != current_zone_id:
		load_zone(checkpoint_zone_id, &"default", false, checkpoint_position, null, false)
		player.restore_vitals(player.health.max_health, player.mana.max_mana)
		player.spawn_transform = Transform3D(Basis.IDENTITY, checkpoint_position)
		return
	player.spawn_transform = Transform3D(Basis.IDENTITY, checkpoint_position)
	player.revive()
	encounter.reset()
	_apply_settings()


func _load_regions() -> void:
	regions.clear()
	for path in DEFAULT_REGION_PATHS:
		var reg := load(path) as RegionDefinition
		if reg == null:
			push_error("MainGame: failed to load region at " + path)
			continue
		var problems := reg.validate()
		if not problems.is_empty():
			push_error("RegionDefinition '%s' invalid: %s" % [reg.id, ", ".join(problems)])
			continue
		regions[reg.id] = reg


func get_region(zone_id: StringName) -> RegionDefinition:
	return regions.get(zone_id, null) as RegionDefinition


func load_zone(zone_id: StringName, spawn_name: StringName = &"default", do_autosave: bool = false,
		explicit_position: Variant = null, explicit_yaw: Variant = null,
		update_checkpoint: bool = true) -> bool:
	var region := get_region(zone_id)
	var scene_path := region.scene_path if region != null else ""
	if scene_path.is_empty():
		push_error("MainGame: unknown zone_id '%s'" % zone_id)
		return false
	var packed := load(scene_path) as PackedScene
	if packed == null:
		push_error("MainGame: failed to load zone scene " + scene_path)
		return false

	# Clean up previous zone, enemies, world events, projectiles, and boss bar.
	player.spell_caster.clear_active_projectiles()
	encounter.clear_enemies()
	_zone_events.clear()
	hud.unbind_boss()
	_active_boss = null
	if _current_zone != null and is_instance_valid(_current_zone):
		zone_container.remove_child(_current_zone)
		_current_zone.queue_free()
		_current_zone = null

	current_zone_id = zone_id
	world_state.set_flag("visited_zone_" + String(zone_id), true)
	_current_zone = packed.instantiate() as Node3D
	zone_container.add_child(_current_zone)
	_wire_zone(_current_zone)

	var spawn_xform := _resolve_spawn(_current_zone, spawn_name)
	var spawn_yaw := spawn_xform.basis.get_euler().y
	if explicit_position is Vector3:
		spawn_xform = Transform3D(Basis.IDENTITY, explicit_position as Vector3)
		spawn_yaw = 0.0
	player.set_spawn(spawn_xform)
	player.camera_rig.yaw = float(explicit_yaw) if explicit_yaw is float else spawn_yaw
	player.camera_rig.snap_to_target()
	if update_checkpoint:
		checkpoint_zone_id = zone_id
		checkpoint_position = spawn_xform.origin

	encounter.zone_root = _current_zone
	encounter.start()
	_apply_settings()
	quests.notify_zone_entered(zone_id)
	_refresh_npc_markers()
	zone_loaded.emit(zone_id)
	if do_autosave and autosave_enabled:
		save_game(autosave_path)
	return true


func capture_save_data() -> Dictionary:
	return {
		"version": SaveSystem.SAVE_VERSION,
		"zone_id": String(current_zone_id),
		"player": {
			"pos": [player.global_position.x, player.global_position.y, player.global_position.z],
			"yaw": player.camera_rig.yaw,
			"hp": player.health.current,
			"mana": player.mana.current,
		},
		"checkpoint": {
			"zone_id": String(checkpoint_zone_id),
			"pos": [checkpoint_position.x, checkpoint_position.y, checkpoint_position.z],
		},
		"inventory": inventory.to_dict(),
		"quests": quests.to_dict(),
		"world_flags": world_state.to_dict(),
		"progression": progression.to_dict(),
		"spell_slots": player.spell_caster.get_slot_ids(),
	}


func save_game(path: String = "") -> Error:
	if player.is_dead():
		return ERR_UNAVAILABLE
	var target := save_path if path.is_empty() else path
	return SaveSystem.save_atomic(target, capture_save_data())


func load_game(path: String = "") -> bool:
	var target := path
	if target.is_empty():
		target = save_path if SaveSystem.has_save(save_path) else autosave_path
	var result := SaveSystem.load_validated(target)
	if not bool(result.get("ok", false)):
		return false
	apply_save_data(result["data"] as Dictionary)
	return true


func apply_save_data(data: Dictionary) -> void:
	_loading_save = true
	world_state.from_dict(data["world_flags"] as Dictionary)
	quests.from_dict(data["quests"] as Dictionary)
	inventory.from_dict(data["inventory"] as Dictionary)
	progression.from_dict(data["progression"] as Dictionary)
	if data.has("spell_slots") and data["spell_slots"] is Array:
		player.spell_caster.apply_slot_ids(data["spell_slots"] as Array)
	else:
		player.spell_caster.reset_slots_to_defaults()
	player.refresh_rpg_stats()
	var p: Dictionary = data["player"]
	var pos_arr: Array = p["pos"]
	var pos := Vector3(float(pos_arr[0]), float(pos_arr[1]), float(pos_arr[2]))
	var yaw := float(p.get("yaw", 0.0))
	var target_zone := StringName(String(data["zone_id"]))
	load_zone(target_zone, &"default", false, pos, yaw, false)
	player.restore_vitals(float(p["hp"]), float(p["mana"]))
	checkpoint_zone_id = target_zone
	checkpoint_position = pos
	if data.has("checkpoint") and data["checkpoint"] is Dictionary:
		var cp: Dictionary = data["checkpoint"]
		checkpoint_zone_id = StringName(String(cp.get("zone_id", String(target_zone))))
		var cp_pos = cp.get("pos", pos_arr)
		if cp_pos is Array and (cp_pos as Array).size() == 3:
			checkpoint_position = Vector3(float(cp_pos[0]), float(cp_pos[1]), float(cp_pos[2]))
	if checkpoint_zone_id == current_zone_id:
		player.spawn_transform = Transform3D(Basis.IDENTITY, checkpoint_position)
	_loading_save = false
	quests.sync_inventory(inventory)
	quests.sync_world_state(world_state)
	_refresh_npc_markers()


# --- Zone wiring ------------------------------------------------------------

func _wire_zone(zone: Node3D) -> void:
	for node in _all_descendants(zone):
		if node is BurnableBarrier:
			var barrier := node as BurnableBarrier
			barrier.apply_world_state(world_state)
			if not barrier.is_queued_for_deletion() and not barrier.world_flag.is_empty():
				barrier.burned.connect(_on_barrier_burned.bind(barrier.world_flag))
		elif node is ElementalPylon:
			var pylon := node as ElementalPylon
			pylon.apply_world_state(world_state)
			pylon.activated_pylon.connect(_on_pylon_activated)
		elif node is LootPickup:
			var pickup := node as LootPickup
			pickup.apply_world_state(world_state)
			if not pickup.is_queued_for_deletion():
				pickup.collected.connect(_on_loot_collected)
		elif node is LootChest:
			var chest := node as LootChest
			chest.apply_world_state(world_state)
			chest.opened.connect(_on_chest_opened)
		elif node is Waystone:
			var waystone := node as Waystone
			waystone.rested.connect(_on_waystone_rested)
		elif node is ZonePortal:
			var portal := node as ZonePortal
			portal.apply_world_state(world_state)
			portal.portal_entered.connect(_on_portal_entered)
		elif node is NpcInteractable:
			var npc := node as NpcInteractable
			npc.dialogue_requested.connect(_on_npc_dialogue_requested)
		elif node is CraftingStation:
			var station := node as CraftingStation
			station.crafting_requested.connect(func(_s: CraftingStation) -> void: menus.open_crafting())
		elif node is ResourceNode:
			var res_node := node as ResourceNode
			res_node.apply_world_state(world_state)
			res_node.harvested.connect(_on_resource_harvested)
		elif node is LorePlaque:
			var plaque := node as LorePlaque
			plaque.apply_world_state(world_state)
			plaque.lore_read.connect(_on_lore_read)
		elif node is WorldEventZone:
			var evt := node as WorldEventZone
			evt.apply_world_state(world_state)
			evt.event_started.connect(_on_world_event_started)
			evt.event_enemy_died.connect(_on_enemy_died)
			evt.event_completed.connect(_on_world_event_completed)
			_zone_events.append(evt)
		elif node is BossController:
			var boss := node as BossController
			boss.apply_world_state(world_state)
			if not boss.is_queued_for_deletion():
				_active_boss = boss
				boss.engaged.connect(_on_boss_engaged)
				boss.disengaged.connect(func(_b: BossController) -> void: hud.unbind_boss())
				boss.defeated.connect(_on_boss_defeated)


func _resolve_spawn(zone: Node3D, spawn_name: StringName) -> Transform3D:
	var named := zone.get_node_or_null("Spawn_" + String(spawn_name)) as Node3D
	if named != null:
		return named.global_transform
	for node in get_tree().get_nodes_in_group(&"player_spawn"):
		if zone.is_ancestor_of(node):
			return (node as Node3D).global_transform
	return Transform3D(Basis.IDENTITY, Vector3(0, 0.05, 0))


func _refresh_npc_markers() -> void:
	if _current_zone == null or not is_instance_valid(_current_zone):
		return
	for node in _all_descendants(_current_zone):
		if node is NpcInteractable:
			var npc := node as NpcInteractable
			npc.set_marker(quests.get_npc_marker(npc.npc_id))


func _refresh_zone_locks() -> void:
	if _current_zone == null or not is_instance_valid(_current_zone):
		return
	for node in _all_descendants(_current_zone):
		if node is ZonePortal:
			(node as ZonePortal).apply_world_state(world_state)
		elif node is LootChest:
			(node as LootChest).apply_world_state(world_state)


# --- Gameplay event handlers ------------------------------------------------

func _on_barrier_burned(flag: String) -> void:
	world_state.set_flag(flag, true)


func _on_pylon_activated(pylon: ElementalPylon) -> void:
	if not pylon.world_flag.is_empty():
		world_state.set_flag(pylon.world_flag, true)
	_play_sfx(SFX_QUEST)
	hud.show_message("Activated %s!" % pylon.display_name)
	if not pylon.completion_flag.is_empty() and not world_state.has_flag(pylon.completion_flag):
		var all_done := true
		for f in pylon.group_flags:
			if not world_state.has_flag(f):
				all_done = false
				break
		if all_done:
			world_state.set_flag(pylon.completion_flag, true)
			if pylon.completion_xp > 0:
				progression.add_xp(pylon.completion_xp)
			_refresh_zone_locks()
			hud.show_message("Elemental Resonance Solved! Sealed cache unlocked (+%d XP)." % pylon.completion_xp)
			if autosave_enabled:
				save_game(autosave_path)


func _on_loot_collected(item_id: StringName, count: int, flag: String) -> void:
	if not flag.is_empty():
		world_state.set_flag(flag, true)
	var added := inventory.add_item(item_id, count)
	_play_sfx(SFX_PICKUP)
	if added > 0:
		var def := inventory.get_definition(item_id)
		var label := def.display_name if def != null else String(item_id)
		hud.show_message("Collected %s x%d" % [label, added])


func _on_chest_opened(contents: Dictionary, flag: String) -> void:
	if not flag.is_empty():
		world_state.set_flag(flag, true)
	for raw_id in contents.keys():
		inventory.add_item(StringName(String(raw_id)), int(contents[raw_id]))
	progression.add_xp(XP_PER_CHEST)
	_play_sfx(SFX_CHEST)
	if autosave_enabled:
		save_game(autosave_path)


func _on_waystone_rested(waystone: Waystone) -> void:
	player.health.heal(player.health.max_health)
	player.mana.refill()
	var rest_pos := waystone.global_position + Vector3(0, 0.05, 1.8)
	player.spawn_transform = Transform3D(Basis.IDENTITY, rest_pos)
	checkpoint_zone_id = current_zone_id
	checkpoint_position = rest_pos
	_play_sfx(SFX_QUEST)
	if autosave_enabled:
		save_game(autosave_path)


func _on_portal_entered(target_zone_id: StringName, target_spawn_name: StringName) -> void:
	load_zone(target_zone_id, target_spawn_name, true)
	var reg := get_region(target_zone_id)
	var banner := reg.get_banner_title() if reg != null else String(target_zone_id)
	hud.show_message("Entered " + banner)


func _on_resource_harvested(item_id: StringName, count: int, xp: int, flag: String) -> void:
	if not flag.is_empty():
		world_state.set_flag(flag, true)
	var added := inventory.add_item(item_id, count)
	if xp > 0:
		progression.add_xp(xp)
	_play_sfx(SFX_PICKUP)
	if added > 0:
		var def := inventory.get_definition(item_id)
		var label := def.display_name if def != null else String(item_id)
		hud.show_message("Mined %s x%d" % [label, added])


func _on_world_event_started(evt: WorldEventZone) -> void:
	_apply_settings()
	_play_sfx(SFX_QUEST)
	hud.show_message("World Event: %s!" % evt.display_name)


func _on_world_event_completed(evt: WorldEventZone) -> void:
	if not evt.world_flag.is_empty():
		world_state.set_flag(evt.world_flag, true)
	var item_note := ""
	if evt.reward_item_id != &"" and evt.reward_item_count > 0:
		var added := inventory.add_item(evt.reward_item_id, evt.reward_item_count)
		if added > 0:
			var def := inventory.get_definition(evt.reward_item_id)
			var label := def.display_name if def != null else String(evt.reward_item_id)
			item_note = ", +%d %s" % [added, label]
	if evt.reward_xp > 0:
		progression.add_xp(evt.reward_xp)
	_refresh_zone_locks()
	_refresh_npc_markers()
	_play_sfx(SFX_QUEST)
	hud.show_message("%s Cleared! (+%d XP%s)" % [evt.display_name, evt.reward_xp, item_note])
	if autosave_enabled:
		save_game(autosave_path)


func _on_npc_dialogue_requested(npc: NpcInteractable) -> void:
	var runner := DialogueRunner.new()
	if not runner.load_dialogue(npc.dialogue_path):
		return
	runner.bind_context(world_state, quests, inventory)
	runner.ending_triggered.connect(_on_ending_triggered)
	menus.open_dialogue(runner)


func _on_lore_read(lore_id: StringName, _title: String, xp_reward: int, first_time: bool) -> void:
	world_state.set_flag("lore_discovered_" + String(lore_id), true)
	if first_time and xp_reward > 0:
		progression.add_xp(xp_reward)
		_play_sfx(SFX_QUEST)


func _on_ending_triggered(ending_id: String) -> void:
	var is_replay := (ending_id == "current")
	var resolved := ending_id
	if is_replay:
		resolved = str(world_state.get_flag("ending_reached", "restoration"))
	if not world_state.has_flag("ending_reached"):
		world_state.set_flag("ending_reached", resolved)
	_play_sfx(SFX_QUEST)
	if autosave_enabled and not is_replay:
		save_game(autosave_path)
	# Defer so DialoguePanel finishes closing first, then EndingPanel opens cleanly.
	call_deferred(&"_show_ending_deferred", resolved)


func _show_ending_deferred(ending_id: String) -> void:
	menus.open_ending(ending_id, world_state, quests, progression)


func _apply_settings() -> void:
	settings.apply_to_runtime(player, hud, get_tree())


func _on_enemy_died(enemy: EnemyController) -> void:
	var kill_key := "kills_" + String(enemy.enemy_id)
	world_state.set_flag(kill_key, int(world_state.get_flag(kill_key, 0)) + 1)
	quests.notify_enemy_killed(enemy.enemy_id)
	var xp := enemy.definition.xp_reward if enemy.definition != null else XP_PER_ENEMY
	progression.add_xp(xp)
	if enemy.drop_item_id == &"" or enemy.drop_count <= 0 or _current_zone == null:
		return
	var pickup_scene := load(LOOT_PICKUP_PATH) as PackedScene
	if pickup_scene == null:
		return
	var pickup := pickup_scene.instantiate() as LootPickup
	pickup.item_id = enemy.drop_item_id
	pickup.count = enemy.drop_count
	var def := inventory.get_definition(enemy.drop_item_id)
	if def != null:
		pickup.prompt_text = "Pick up " + def.display_name
		pickup.tint = def.icon_color
	pickup.position = _current_zone.to_local(enemy.global_position + Vector3(0, 0.05, 0))
	_current_zone.add_child(pickup)
	pickup.collected.connect(_on_loot_collected)


func _on_encounter_cleared() -> void:
	if current_zone_id == &"eldoria":
		hud.show_message("Whispering Woods cleared of beasts.")
	elif current_zone_id == &"ashen_valley":
		hud.show_message("Ashen Valley patrols cleared.")
	elif current_zone_id == &"crystal_mine":
		hud.show_message("Crystal Mine guardians cleared.")


func _on_boss_engaged(boss: BossController) -> void:
	hud.bind_boss(boss)


func _on_boss_defeated(boss: BossController) -> void:
	if not boss.definition.world_flag.is_empty():
		world_state.set_flag(boss.definition.world_flag, true)
	world_state.set_flag("boss_defeated_" + String(boss.get_boss_id()), true)
	quests.notify_boss_defeated(boss.get_boss_id())
	progression.add_xp(XP_PER_BOSS)
	_refresh_zone_locks()
	_refresh_npc_markers()
	_play_sfx(SFX_QUEST)
	if player.saber_voice != null:
		player.saber_voice.play_voice(&"finish")
	hud.show_message("%s defeated! Claim the Relic Chest or take the Return Portal." % boss.display_name)
	if autosave_enabled:
		save_game(autosave_path)


func _on_player_revived() -> void:
	hud.unbind_boss()
	if _active_boss != null and is_instance_valid(_active_boss) and not _active_boss.health.is_dead():
		_active_boss.reset_boss()
	for evt in _zone_events:
		if is_instance_valid(evt):
			evt.reset_event()


func _on_combo_triggered(combo: ElementalComboDefinition, _pos: Vector3, dealt: float) -> void:
	if dealt > 0.0:
		hud.show_message("Elemental Combo: %s! (+%d)" % [combo.display_name, roundi(dealt)])
	else:
		hud.show_message("Elemental Combo: %s!" % combo.display_name)


func _on_inventory_changed() -> void:
	if _loading_save:
		return
	quests.sync_inventory(inventory)
	_refresh_npc_markers()


func _on_quest_started(quest: QuestDefinition) -> void:
	_play_sfx(SFX_QUEST)
	hud.show_message("Quest Accepted: " + quest.title)
	_refresh_npc_markers()
	if autosave_enabled:
		save_game(autosave_path)


func _on_quest_updated(quest: QuestDefinition) -> void:
	hud.show_message("Quest Updated: " + quests.get_current_objective_text(quest.id))
	_refresh_npc_markers()


func _on_quest_completed(quest: QuestDefinition) -> void:
	if quest.xp_reward > 0:
		progression.add_xp(quest.xp_reward)
	_play_sfx(SFX_QUEST)
	hud.show_message("Quest Completed: " + quest.title)
	_refresh_npc_markers()
	if autosave_enabled:
		save_game(autosave_path)


func _on_leveled_up(new_level: int) -> void:
	player.refresh_rpg_stats()
	if not player.is_dead():
		player.health.heal(player.health.max_health)
		player.mana.refill()
	_play_sfx(SFX_QUEST)
	if player.saber_voice != null:
		player.saber_voice.play_voice(&"level_up")
	hud.show_message("Level Up! Level %d (+%d Attr, +%d Skill — press %s)" % [
		new_level,
		progression.config.attribute_points_per_level,
		progression.config.skill_points_per_level,
		Hud.get_action_label(&"character_sheet"),
	])


func _use_quick_potion(item_id: StringName, fallback_name: String) -> void:
	if not inventory.has_item(item_id):
		hud.show_message("No %s left" % fallback_name)
		return
	if inventory.use_item(item_id, player):
		hud.show_message("Used " + fallback_name)
	else:
		hud.show_message("Already full")


func _on_manual_save_requested() -> void:
	var err := save_game(save_path)
	if err == OK:
		menus.pause_menu.set_status("Game saved.", _has_any_save())
		hud.show_message("Game saved.")
	else:
		menus.pause_menu.set_status("Save failed: " + error_string(err), _has_any_save())


func _on_manual_load_requested() -> void:
	if load_game(save_path if SaveSystem.has_save(save_path) else autosave_path):
		menus.close_all()
		hud.show_message("Save loaded.")
	else:
		menus.pause_menu.set_status("No valid save found.", _has_any_save())


func _has_any_save() -> bool:
	return SaveSystem.has_save(save_path) or SaveSystem.has_save(autosave_path)


func _play_sfx(path: String) -> void:
	if _ui_audio == null:
		return
	var stream := load(path) as AudioStream
	if stream != null:
		_ui_audio.stream = stream
		_ui_audio.pitch_scale = randf_range(0.97, 1.03)
		_ui_audio.play()


func _all_descendants(node: Node) -> Array[Node]:
	var result: Array[Node] = []
	for child in node.get_children():
		result.append(child)
		result.append_array(_all_descendants(child))
	return result
