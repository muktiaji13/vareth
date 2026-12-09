class_name QuestSystem
extends Node
## Tracks quest states (LOCKED / AVAILABLE / ACTIVE / COMPLETED) and objective progress.
## Pure data serialization via to_dict()/from_dict().

enum QuestState { LOCKED, AVAILABLE, ACTIVE, COMPLETED }

signal quest_started(quest: QuestDefinition)
signal quest_updated(quest: QuestDefinition)
signal quest_completed(quest: QuestDefinition)
signal changed

const DEFAULT_QUEST_PATHS: Array[String] = [
	"res://data/quests/eldoria_shards.tres",
	"res://data/quests/woods_herbs.tres",
	"res://data/quests/fate_of_the_shard.tres",
	"res://data/quests/ashen_quarry_survey.tres",
	"res://data/quests/heart_of_the_fracture.tres",
]

var _definitions: Dictionary = {}        # StringName -> QuestDefinition
var _order: Array[StringName] = []
var _states: Dictionary = {}             # StringName -> QuestState
var _progress: Dictionary = {}           # StringName -> Dictionary(obj_id: StringName -> int)
var _completed_branches: Dictionary = {} # StringName -> String


func load_default_quests() -> void:
	var loaded: Array[QuestDefinition] = []
	for path in DEFAULT_QUEST_PATHS:
		var quest := load(path) as QuestDefinition
		if quest != null:
			loaded.append(quest)
		else:
			push_error("QuestSystem: failed to load quest at " + path)
	register_quests(loaded)


func register_quests(quests: Array[QuestDefinition]) -> void:
	for quest in quests:
		if quest == null:
			continue
		var problems := quest.validate()
		if not problems.is_empty():
			push_error("QuestDefinition '%s' invalid: %s" % [quest.id, ", ".join(problems)])
			continue
		_definitions[quest.id] = quest
		if not (quest.id in _order):
			_order.append(quest.id)
		if not _states.has(quest.id):
			_states[quest.id] = QuestState.LOCKED if quest.prerequisite_quest_id != &"" else QuestState.AVAILABLE
			_progress[quest.id] = {}


func get_definition(quest_id: StringName) -> QuestDefinition:
	return _definitions.get(quest_id, null)


func get_state(quest_id: StringName) -> QuestState:
	return _states.get(quest_id, QuestState.LOCKED)


func get_state_name(quest_id: StringName) -> String:
	match get_state(quest_id):
		QuestState.AVAILABLE:
			return "available"
		QuestState.ACTIVE:
			return "ready_to_turn_in" if is_ready_to_turn_in(quest_id) else "active"
		QuestState.COMPLETED:
			return "completed"
		_:
			return "locked"


func start_quest(quest_id: StringName, inventory: InventorySystem = null,
		world_state: WorldState = null) -> bool:
	var quest := get_definition(quest_id)
	if quest == null or get_state(quest_id) != QuestState.AVAILABLE:
		return false
	_states[quest_id] = QuestState.ACTIVE
	var prog: Dictionary = {}
	for obj in quest.objectives:
		prog[obj.id] = 0
	_progress[quest_id] = prog
	if inventory != null:
		_sync_quest_inventory(quest, inventory)
	if world_state != null:
		_sync_quest_world_state(quest, world_state)
	quest_started.emit(quest)
	changed.emit()
	return true


func get_objective_progress(quest_id: StringName, objective_id: StringName) -> int:
	var prog: Dictionary = _progress.get(quest_id, {})
	return int(prog.get(objective_id, 0))


func is_objective_done(quest_id: StringName, objective: QuestObjective) -> bool:
	return get_objective_progress(quest_id, objective.id) >= objective.required_count


## True when an ACTIVE quest has finished every non-TALK_NPC objective (ready to turn in).
func is_ready_to_turn_in(quest_id: StringName) -> bool:
	if get_state(quest_id) != QuestState.ACTIVE:
		return false
	var quest := get_definition(quest_id)
	if quest == null:
		return false
	for obj in quest.objectives:
		if obj.kind == QuestObjective.Kind.TALK_NPC:
			continue
		if not is_objective_done(quest_id, obj):
			return false
	return true


func get_completed_branch(quest_id: StringName) -> String:
	return String(_completed_branches.get(quest_id, ""))


func complete_quest(quest_id: StringName, inventory: InventorySystem = null, branch: String = "") -> bool:
	if not is_ready_to_turn_in(quest_id):
		return false
	var quest := get_definition(quest_id)
	if inventory != null:
		for obj in quest.objectives:
			if obj.kind == QuestObjective.Kind.COLLECT_ITEM and obj.consume_on_turn_in:
				if not inventory.has_item(obj.target_id, obj.required_count):
					return false
		for obj in quest.objectives:
			if obj.kind == QuestObjective.Kind.COLLECT_ITEM and obj.consume_on_turn_in:
				inventory.remove_item(obj.target_id, obj.required_count)
	var prog: Dictionary = _progress.get(quest_id, {})
	for obj in quest.objectives:
		prog[obj.id] = obj.required_count
	_states[quest_id] = QuestState.COMPLETED
	if not branch.is_empty():
		_completed_branches[quest_id] = branch
	if inventory != null:
		for raw_id in quest.reward_items.keys():
			inventory.add_item(StringName(String(raw_id)), int(quest.reward_items[raw_id]))
		if not branch.is_empty() and quest.branch_rewards.has(branch):
			var extra = quest.branch_rewards[branch]
			if extra is Dictionary:
				for raw_id in (extra as Dictionary).keys():
					inventory.add_item(StringName(String(raw_id)), int((extra as Dictionary)[raw_id]))
	_unlock_dependents(quest_id)
	quest_completed.emit(quest)
	changed.emit()
	return true


func _unlock_dependents(completed_id: StringName) -> void:
	for other_id in _order:
		var other := get_definition(other_id)
		if other != null and other.prerequisite_quest_id == completed_id \
				and get_state(other_id) == QuestState.LOCKED:
			_states[other_id] = QuestState.AVAILABLE


func notify_zone_entered(zone_id: StringName) -> void:
	_advance(QuestObjective.Kind.VISIT_ZONE, zone_id, 1)


func notify_enemy_killed(enemy_id: StringName) -> void:
	_advance(QuestObjective.Kind.KILL_ENEMY, enemy_id, 1)


func notify_boss_defeated(boss_id: StringName) -> void:
	_advance(QuestObjective.Kind.DEFEAT_BOSS, boss_id, 1)


func sync_inventory(inventory: InventorySystem) -> void:
	if inventory == null:
		return
	var any_changed := false
	for quest_id in _order:
		if get_state(quest_id) != QuestState.ACTIVE:
			continue
		var quest := get_definition(quest_id)
		if _sync_quest_inventory(quest, inventory):
			any_changed = true
			quest_updated.emit(quest)
	if any_changed:
		changed.emit()


## Reconciles active VISIT_ZONE / DEFEAT_BOSS objectives against WorldState (prevents soft-locks
## when the player enters a dungeon or defeats a boss before accepting the quest).
func sync_world_state(world_state: WorldState) -> void:
	if world_state == null:
		return
	var any_changed := false
	for quest_id in _order:
		if get_state(quest_id) != QuestState.ACTIVE:
			continue
		var quest := get_definition(quest_id)
		if _sync_quest_world_state(quest, world_state):
			any_changed = true
			quest_updated.emit(quest)
	if any_changed:
		changed.emit()


func get_active_quests() -> Array[QuestDefinition]:
	var result: Array[QuestDefinition] = []
	for quest_id in _order:
		if get_state(quest_id) == QuestState.ACTIVE:
			result.append(_definitions[quest_id])
	return result


func get_completed_quests() -> Array[QuestDefinition]:
	var result: Array[QuestDefinition] = []
	for quest_id in _order:
		if get_state(quest_id) == QuestState.COMPLETED:
			result.append(_definitions[quest_id])
	return result


## First incomplete objective line for HUD tracker.
func get_current_objective_text(quest_id: StringName) -> String:
	var quest := get_definition(quest_id)
	if quest == null:
		return ""
	for obj in quest.objectives:
		if not is_objective_done(quest_id, obj):
			if obj.required_count > 1:
				return "%s (%d/%d)" % [obj.description, get_objective_progress(quest_id, obj.id), obj.required_count]
			return obj.description
	return "Completed"


## Overhead marker for an NPC: "?" if ready to turn in, "!" if offering a quest, "" otherwise.
func get_npc_marker(npc_id: StringName) -> String:
	for quest_id in _order:
		var quest := get_definition(quest_id)
		var is_turn_in := quest.turn_in_npc_id == npc_id or quest.alternate_turn_in_npc_id == npc_id
		if is_turn_in and is_ready_to_turn_in(quest_id):
			return "?"
	for quest_id in _order:
		var quest := get_definition(quest_id)
		if quest.giver_npc_id == npc_id and get_state(quest_id) == QuestState.AVAILABLE:
			return "!"
	return ""


func reset() -> void:
	_completed_branches.clear()
	for quest_id in _order:
		var q := get_definition(quest_id)
		_states[quest_id] = QuestState.LOCKED if q.prerequisite_quest_id != &"" else QuestState.AVAILABLE
		_progress[quest_id] = {}
	changed.emit()


func to_dict() -> Dictionary:
	var out: Dictionary = {}
	for quest_id in _order:
		var prog_out: Dictionary = {}
		var prog: Dictionary = _progress.get(quest_id, {})
		for obj_id in prog.keys():
			prog_out[String(obj_id)] = int(prog[obj_id])
		out[String(quest_id)] = {
			"state": int(_states.get(quest_id, QuestState.AVAILABLE)),
			"progress": prog_out,
			"branch": String(_completed_branches.get(quest_id, "")),
		}
	return out


func from_dict(data: Dictionary) -> void:
	_completed_branches.clear()
	for quest_id in _order:
		var q := get_definition(quest_id)
		var default_state := QuestState.LOCKED if q.prerequisite_quest_id != &"" else QuestState.AVAILABLE
		var entry = data.get(String(quest_id), null)
		if entry is Dictionary:
			var raw_state := clampi(int(entry.get("state", default_state)), QuestState.LOCKED, QuestState.COMPLETED)
			_states[quest_id] = raw_state as QuestState
			var prog: Dictionary = {}
			var raw_prog = entry.get("progress", {})
			if raw_prog is Dictionary:
				for obj in q.objectives:
					prog[obj.id] = clampi(int(raw_prog.get(String(obj.id), 0)), 0, obj.required_count)
			_progress[quest_id] = prog
			var br := String(entry.get("branch", ""))
			if not br.is_empty():
				_completed_branches[quest_id] = br
		else:
			_states[quest_id] = default_state
			_progress[quest_id] = {}
	# Unlock any newly added dependent quests whose prerequisite is already completed (v1 -> v2 saves!).
	for quest_id in _order:
		if get_state(quest_id) == QuestState.COMPLETED:
			_unlock_dependents(quest_id)
	changed.emit()


func _advance(kind: QuestObjective.Kind, target_id: StringName, amount: int) -> void:
	var any_changed := false
	for quest_id in _order:
		if get_state(quest_id) != QuestState.ACTIVE:
			continue
		var quest := get_definition(quest_id)
		var prog: Dictionary = _progress[quest_id]
		var quest_changed := false
		for obj in quest.objectives:
			if obj.kind == kind and obj.target_id == target_id:
				var prev := int(prog.get(obj.id, 0))
				var next := mini(prev + amount, obj.required_count)
				if next != prev:
					prog[obj.id] = next
					quest_changed = true
		if quest_changed:
			any_changed = true
			quest_updated.emit(quest)
	if any_changed:
		changed.emit()


func _sync_quest_inventory(quest: QuestDefinition, inventory: InventorySystem) -> bool:
	var prog: Dictionary = _progress[quest.id]
	var quest_changed := false
	for obj in quest.objectives:
		if obj.kind == QuestObjective.Kind.COLLECT_ITEM:
			var prev := int(prog.get(obj.id, 0))
			var next := mini(inventory.get_count(obj.target_id), obj.required_count)
			if next != prev:
				prog[obj.id] = next
				quest_changed = true
	return quest_changed


func _sync_quest_world_state(quest: QuestDefinition, world_state: WorldState) -> bool:
	var prog: Dictionary = _progress[quest.id]
	var quest_changed := false
	for obj in quest.objectives:
		var flag := ""
		if obj.kind == QuestObjective.Kind.VISIT_ZONE:
			flag = "visited_zone_" + String(obj.target_id)
		elif obj.kind == QuestObjective.Kind.DEFEAT_BOSS:
			flag = "boss_defeated_" + String(obj.target_id)
		elif obj.kind == QuestObjective.Kind.KILL_ENEMY:
			var kills := int(world_state.get_flag("kills_" + String(obj.target_id), 0))
			var capped := mini(kills, obj.required_count)
			if capped > int(prog.get(obj.id, 0)):
				prog[obj.id] = capped
				quest_changed = true
		if not flag.is_empty() and world_state.has_flag(flag):
			if int(prog.get(obj.id, 0)) < obj.required_count:
				prog[obj.id] = obj.required_count
				quest_changed = true
	return quest_changed
