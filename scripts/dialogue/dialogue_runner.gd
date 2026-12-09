class_name DialogueRunner
extends RefCounted
## Data-driven branching dialogue interpreter (no eval()).
## Graphs live in `data/dialogue/*.json`; localized lines live in `data/dialogue/strings_en.json`.
## Conditions and actions use a fixed whitelist evaluated against WorldState, QuestSystem, and
## InventorySystem.

const STRINGS_PATH := "res://data/dialogue/strings_en.json"

signal ending_triggered(ending_id: String)

var _graph: Dictionary = {}
var _strings: Dictionary = {}
var _current_id := ""
var _world_state: WorldState
var _quests: QuestSystem
var _inventory: InventorySystem


static func load_json(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		push_error("DialogueRunner: file not found: " + path)
		return {}
	var parser := JSON.new()
	var err := parser.parse(FileAccess.get_file_as_string(path))
	if err != OK or not (parser.data is Dictionary):
		push_error("DialogueRunner: invalid JSON in %s: %s" % [path, parser.get_error_message()])
		return {}
	return parser.data as Dictionary


func load_dialogue(graph_path: String, strings_path: String = STRINGS_PATH) -> bool:
	_graph = load_json(graph_path)
	_strings = load_json(strings_path)
	var problems := validate_graph(_graph, _strings)
	if not problems.is_empty():
		for p in problems:
			push_error("DialogueRunner (%s): %s" % [graph_path, p])
		return false
	return true


func bind_context(world_state: WorldState, quests: QuestSystem, inventory: InventorySystem) -> void:
	_world_state = world_state
	_quests = quests
	_inventory = inventory


func start() -> Dictionary:
	if _graph.is_empty():
		return {"end": true}
	var start_id := String(_graph.get("start", ""))
	if _graph.has("entry") and _graph["entry"] is Array:
		for branch in _graph["entry"]:
			if branch is Dictionary and eval_condition(branch.get("if", {})):
				start_id = String(branch.get("to", start_id))
				break
	return goto(start_id)


func goto(node_id: String) -> Dictionary:
	var nodes: Dictionary = _graph.get("nodes", {})
	if not nodes.has(node_id):
		_current_id = ""
		return {"end": true}
	_current_id = node_id
	var node: Dictionary = nodes[node_id]
	apply_actions(node.get("actions", []))
	if bool(node.get("end", false)):
		_current_id = ""
		return {"end": true}
	var shown_choices: Array[Dictionary] = []
	if node.has("choices") and node["choices"] is Array:
		for raw_choice in node["choices"]:
			if raw_choice is Dictionary and eval_condition(raw_choice.get("if", {})):
				shown_choices.append({
					"text": localize(String(raw_choice.get("text", ""))),
					"to": String(raw_choice.get("to", "")),
					"actions": raw_choice.get("actions", []),
				})
	return {
		"end": false,
		"id": node_id,
		"speaker": String(node.get("speaker", "")),
		"line": localize(String(node.get("line", ""))),
		"choices": shown_choices,
		"next": String(node.get("next", "")),
	}


func choose(choice: Dictionary) -> Dictionary:
	apply_actions(choice.get("actions", []))
	return goto(String(choice.get("to", "")))


func advance() -> Dictionary:
	var nodes: Dictionary = _graph.get("nodes", {})
	if not nodes.has(_current_id):
		return {"end": true}
	var node: Dictionary = nodes[_current_id]
	return goto(String(node.get("next", "")))


func localize(key: String) -> String:
	return String(_strings.get(key, key))


func eval_condition(cond: Variant) -> bool:
	if not (cond is Dictionary) or (cond as Dictionary).is_empty():
		return true
	var d := cond as Dictionary
	if d.has("all"):
		for sub in d["all"]:
			if not eval_condition(sub):
				return false
		return true
	if d.has("quest_state"):
		if not (d["quest_state"] is Array):
			return false
		var args: Array = d["quest_state"]
		if _quests == null or args.size() < 2:
			return false
		return _quests.get_state_name(StringName(String(args[0]))) == String(args[1])
	if d.has("flag"):
		if not (d["flag"] is Array):
			return false
		var args: Array = d["flag"]
		if _world_state == null or args.size() < 2:
			return false
		return _world_state.has_flag(String(args[0])) == bool(args[1])
	if d.has("flag_eq"):
		if not (d["flag_eq"] is Array):
			return false
		var args: Array = d["flag_eq"]
		if _world_state == null or args.size() < 2:
			return false
		return str(_world_state.get_flag(String(args[0]), "")) == str(args[1])
	if d.has("has_item"):
		if not (d["has_item"] is Array):
			return false
		var args: Array = d["has_item"]
		if _inventory == null or args.size() < 2:
			return false
		return _inventory.has_item(StringName(String(args[0])), int(args[1]))
	return false


func apply_actions(actions: Variant) -> void:
	if not (actions is Array):
		return
	for raw in actions:
		if not (raw is Dictionary):
			continue
		var act := raw as Dictionary
		if act.has("start_quest") and _quests != null:
			_quests.start_quest(StringName(String(act["start_quest"])), _inventory, _world_state)
		if act.has("complete_quest") and _quests != null:
			_quests.complete_quest(StringName(String(act["complete_quest"])), _inventory)
		if act.has("complete_quest_branch") and _quests != null and act["complete_quest_branch"] is Array:
			var b_args: Array = act["complete_quest_branch"]
			if b_args.size() >= 2:
				_quests.complete_quest(StringName(String(b_args[0])), _inventory, String(b_args[1]))
		if act.has("give_item") and _inventory != null and act["give_item"] is Array:
			var args: Array = act["give_item"]
			if args.size() >= 2:
				_inventory.add_item(StringName(String(args[0])), int(args[1]))
		if act.has("set_flag") and _world_state != null and act["set_flag"] is Array:
			var args: Array = act["set_flag"]
			if args.size() >= 2:
				_world_state.set_flag(String(args[0]), args[1])
		if act.has("trigger_ending"):
			var eid := String(act["trigger_ending"])
			if not eid.is_empty():
				ending_triggered.emit(eid)


## Validates a dialogue graph against its string table so broken links or dead ends fail tests.
static func validate_graph(graph: Dictionary, strings: Dictionary) -> PackedStringArray:
	var problems := PackedStringArray()
	if graph.is_empty():
		problems.append("graph is empty")
		return problems
	var nodes = graph.get("nodes", null)
	if not (nodes is Dictionary) or (nodes as Dictionary).is_empty():
		problems.append("graph has no nodes")
		return problems
	var node_map := nodes as Dictionary
	var start_id := String(graph.get("start", ""))
	if not start_id.is_empty() and not node_map.has(start_id):
		problems.append("start node '%s' does not exist" % start_id)
	if graph.has("entry") and graph["entry"] is Array:
		for branch in graph["entry"]:
			if branch is Dictionary:
				var target := String(branch.get("to", ""))
				if not node_map.has(target):
					problems.append("entry target '%s' does not exist" % target)
				_validate_cond(branch.get("if", {}), "entry", problems)
	for id_key in node_map.keys():
		var id := String(id_key)
		var node = node_map[id_key]
		if not (node is Dictionary):
			problems.append("node '%s' is not a Dictionary" % id)
			continue
		var d := node as Dictionary
		_validate_actions(d.get("actions", []), id, problems)
		if bool(d.get("end", false)):
			continue
		var line_key := String(d.get("line", ""))
		if not line_key.is_empty() and not strings.has(line_key):
			problems.append("node '%s' references missing string '%s'" % [id, line_key])
		var has_next := not String(d.get("next", "")).is_empty()
		var has_choices := d.has("choices") and d["choices"] is Array and not (d["choices"] as Array).is_empty()
		if not has_next and not has_choices:
			problems.append("node '%s' is a dead end (needs end, next, or choices)" % id)
		if has_next and not node_map.has(String(d["next"])):
			problems.append("node '%s' next '%s' does not exist" % [id, d["next"]])
		if has_choices:
			for c in d["choices"]:
				if not (c is Dictionary):
					continue
				var text_key := String(c.get("text", ""))
				if not strings.has(text_key):
					problems.append("node '%s' choice references missing string '%s'" % [id, text_key])
				var to_id := String(c.get("to", ""))
				if not node_map.has(to_id):
					problems.append("node '%s' choice target '%s' does not exist" % [id, to_id])
				_validate_cond(c.get("if", {}), id, problems)
				_validate_actions(c.get("actions", []), id, problems)
	return problems


static func _validate_actions(actions: Variant, owner_id: String, problems: PackedStringArray) -> void:
	if not (actions is Array):
		problems.append("node '%s' actions must be an Array" % owner_id)
		return
	for raw in actions:
		if not (raw is Dictionary):
			problems.append("node '%s' action must be a Dictionary" % owner_id)
			continue
		var act := raw as Dictionary
		for key in act.keys():
			var k := String(key)
			if k in ["start_quest", "complete_quest", "trigger_ending"]:
				if not (act[key] is String) or String(act[key]).is_empty():
					problems.append("node '%s' action '%s' expects non-empty String" % [owner_id, k])
			elif k in ["complete_quest_branch", "give_item", "set_flag"]:
				if not (act[key] is Array) or (act[key] as Array).size() < 2:
					problems.append("node '%s' action '%s' expects 2-element Array" % [owner_id, k])
			else:
				problems.append("node '%s' uses unknown action '%s'" % [owner_id, k])


static func _validate_cond(cond: Variant, owner_id: String, problems: PackedStringArray) -> void:
	if not (cond is Dictionary) or (cond as Dictionary).is_empty():
		return
	var d := cond as Dictionary
	for key in d.keys():
		if not (String(key) in ["all", "quest_state", "flag", "flag_eq", "has_item"]):
			problems.append("node '%s' uses unknown condition '%s'" % [owner_id, key])
		elif String(key) == "all" and d["all"] is Array:
			for sub in d["all"]:
				_validate_cond(sub, owner_id, problems)
