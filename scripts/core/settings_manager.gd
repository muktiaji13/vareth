class_name SettingsManager
extends RefCounted
## Persistent user settings & accessibility preferences (user://vareth_settings.json):
## Audio bus volumes (dB), camera sensitivity/invert, screen shake accessibility, reduce flashing,
## and conflict-safe key rebinding for core actions.

signal changed

const SETTINGS_PATH := "user://vareth_settings.json"
const REBINDABLE_ACTIONS: Array[StringName] = [
	&"interact", &"dodge",
	&"spell_1", &"spell_2", &"spell_3", &"spell_4",
	&"inventory", &"journal", &"character_sheet", &"spellbook",
]
const RESERVED_ACTIONS: Array[StringName] = [
	&"move_forward", &"move_backward", &"move_left", &"move_right",
	&"sprint", &"jump", &"walk_toggle", &"pause",
	&"toggle_debug_overlay", &"retry", &"quick_heal", &"quick_mana",
	&"saber_skill_1", &"saber_skill_2", &"saber_skill_3", &"saber_ultimate",
	&"look_left", &"look_right", &"look_up", &"look_down",
]
const RESERVED_KEYS: Array[int] = [
	KEY_ESCAPE, KEY_ENTER, KEY_KP_ENTER, KEY_ALT, KEY_META,
]
const ACTION_LABELS: Dictionary = {
	&"interact": "Interact",
	&"dodge": "Dodge Roll",
	&"spell_1": "Spell Slot 1",
	&"spell_2": "Spell Slot 2",
	&"spell_3": "Spell Slot 3",
	&"spell_4": "Spell Slot 4",
	&"inventory": "Inventory",
	&"journal": "Quest Journal",
	&"character_sheet": "Character & Skills",
	&"spellbook": "Magic & Spellbook",
}
const DEFAULT_KEYS: Dictionary = {
	&"interact": KEY_E,
	&"dodge": KEY_CTRL,
	&"spell_1": KEY_Q,
	&"spell_2": KEY_R,
	&"spell_3": KEY_F,
	&"spell_4": KEY_C,
	&"inventory": KEY_TAB,
	&"journal": KEY_J,
	&"character_sheet": KEY_K,
	&"spellbook": KEY_G,
}

var settings_path := SETTINGS_PATH
var master_volume := 1.0
var sfx_volume := 1.0
var mouse_sensitivity := 0.0025
var invert_y := false
var shake_strength := 1.0
var reduce_flashing := false
var key_bindings: Dictionary = {} # StringName -> int (Key)


func _init() -> void:
	_reset_fields_only()


func _reset_fields_only() -> void:
	master_volume = 1.0
	sfx_volume = 1.0
	mouse_sensitivity = 0.0025
	invert_y = false
	shake_strength = 1.0
	reduce_flashing = false
	key_bindings = DEFAULT_KEYS.duplicate()


func reset_defaults() -> void:
	_reset_fields_only()
	_apply_key_bindings()
	changed.emit()


## Returns an empty string if `physical_keycode` is safe to bind, or a human-readable reason if reserved.
func get_reserved_reason(physical_keycode: int) -> String:
	if physical_keycode <= 0:
		return "Invalid Key"
	if physical_keycode in RESERVED_KEYS:
		return "System Reserved"
	for act in RESERVED_ACTIONS:
		if not InputMap.has_action(act):
			continue
		for ev in InputMap.action_get_events(act):
			if ev is InputEventKey:
				var kev := ev as InputEventKey
				var code := int(kev.physical_keycode if kev.physical_keycode != KEY_NONE else kev.keycode)
				if code == physical_keycode:
					return String(act).replace("_", " ").capitalize()
	return ""


func to_dict() -> Dictionary:
	var keys_out: Dictionary = {}
	for act in REBINDABLE_ACTIONS:
		keys_out[String(act)] = int(key_bindings.get(act, DEFAULT_KEYS[act]))
	return {
		"version": 1,
		"master_volume": master_volume,
		"sfx_volume": sfx_volume,
		"mouse_sensitivity": mouse_sensitivity,
		"invert_y": invert_y,
		"shake_strength": shake_strength,
		"reduce_flashing": reduce_flashing,
		"key_bindings": keys_out,
	}


func from_dict(data: Dictionary) -> void:
	_reset_fields_only()
	if data.get("master_volume") is int or data.get("master_volume") is float:
		master_volume = clampf(float(data["master_volume"]), 0.0, 1.0)
	if data.get("sfx_volume") is int or data.get("sfx_volume") is float:
		sfx_volume = clampf(float(data["sfx_volume"]), 0.0, 1.0)
	if data.get("mouse_sensitivity") is int or data.get("mouse_sensitivity") is float:
		mouse_sensitivity = clampf(float(data["mouse_sensitivity"]), 0.0005, 0.01)
	if data.get("invert_y") is bool:
		invert_y = bool(data["invert_y"])
	if data.get("shake_strength") is int or data.get("shake_strength") is float:
		shake_strength = clampf(float(data["shake_strength"]), 0.0, 1.0)
	if data.get("reduce_flashing") is bool:
		reduce_flashing = bool(data["reduce_flashing"])
	var raw_keys = data.get("key_bindings", {})
	if raw_keys is Dictionary:
		var explicit_codes: Dictionary = {}
		for act in REBINDABLE_ACTIONS:
			var raw_val = (raw_keys as Dictionary).get(String(act), null)
			if raw_val is int or raw_val is float:
				var code := int(raw_val)
				if get_reserved_reason(code).is_empty() and not explicit_codes.has(code):
					_assign_key_with_swap(act, code)
					explicit_codes[code] = act
	_apply_key_bindings()
	changed.emit()


func save_to_disk(path: String = "") -> Error:
	var target := settings_path if path.is_empty() else path
	var tmp := target + ".tmp"
	var f := FileAccess.open(tmp, FileAccess.WRITE)
	if f == null:
		return FileAccess.get_open_error()
	f.store_string(JSON.stringify(to_dict(), "\t"))
	f.flush()
	f.close()
	var abs_tmp := ProjectSettings.globalize_path(tmp)
	var abs_target := ProjectSettings.globalize_path(target)
	if FileAccess.file_exists(target):
		DirAccess.remove_absolute(abs_target)
	return DirAccess.rename_absolute(abs_tmp, abs_target)


func load_from_disk(path: String = "") -> bool:
	var target := settings_path if path.is_empty() else path
	if not FileAccess.file_exists(target):
		return false
	var parser := JSON.new()
	if parser.parse(FileAccess.get_file_as_string(target)) != OK or not (parser.data is Dictionary):
		return false
	from_dict(parser.data as Dictionary)
	return true


## Rebinds `action` to `physical_keycode`, swapping cleanly on conflict. Refuses reserved keys.
func rebind_key(action: StringName, physical_keycode: int) -> String:
	if not (action in REBINDABLE_ACTIONS) or not get_reserved_reason(physical_keycode).is_empty():
		return ""
	var swapped_with := _assign_key_with_swap(action, physical_keycode)
	_apply_key_bindings()
	changed.emit()
	var key_name := OS.get_keycode_string(physical_keycode as Key)
	if not swapped_with.is_empty():
		return "%s -> [%s] (swapped with %s)" % [ACTION_LABELS[action], key_name, swapped_with]
	return "%s -> [%s]" % [ACTION_LABELS[action], key_name]


func _assign_key_with_swap(action: StringName, physical_keycode: int) -> String:
	var prev_code := int(key_bindings.get(action, DEFAULT_KEYS[action]))
	var swapped_with := ""
	for other in REBINDABLE_ACTIONS:
		if other != action and int(key_bindings.get(other, 0)) == physical_keycode:
			key_bindings[other] = prev_code
			swapped_with = String(ACTION_LABELS.get(other, String(other)))
			break
	key_bindings[action] = physical_keycode
	return swapped_with


func apply_to_runtime(player: PlayerController, hud: Hud, tree: SceneTree) -> void:
	_apply_bus_volume(&"Master", master_volume)
	_apply_bus_volume(&"SFX", sfx_volume)
	if is_instance_valid(player) and player.camera_rig != null and player.camera_rig.config != null:
		player.camera_rig.set_mouse_sensitivity(mouse_sensitivity)
		player.camera_rig.config.invert_y = invert_y
		player.camera_rig.config.shake_strength = shake_strength
	if tree != null:
		for node in tree.get_nodes_in_group(&"enemies"):
			if node is EnemyController:
				(node as EnemyController).flash_enabled = not reduce_flashing
		for node in tree.get_nodes_in_group(&"boss"):
			if node is BossController:
				(node as BossController).flash_enabled = not reduce_flashing
	if is_instance_valid(hud):
		hud.reduce_flashing = reduce_flashing
		hud.refresh_key_labels()
		hud._refresh_quick_bar()


func _apply_bus_volume(bus_name: StringName, linear: float) -> void:
	var idx := AudioServer.get_bus_index(bus_name)
	if idx < 0:
		return
	AudioServer.set_bus_mute(idx, linear <= 0.001)
	if linear > 0.001:
		AudioServer.set_bus_volume_db(idx, linear_to_db(clampf(linear, 0.001, 1.0)))


func _apply_key_bindings() -> void:
	for act in REBINDABLE_ACTIONS:
		if not InputMap.has_action(act):
			continue
		var code := int(key_bindings.get(act, DEFAULT_KEYS[act]))
		var non_key_events: Array[InputEvent] = []
		for ev in InputMap.action_get_events(act):
			if not (ev is InputEventKey):
				non_key_events.append(ev)
		InputMap.action_erase_events(act)
		var key_ev := InputEventKey.new()
		key_ev.device = -1
		key_ev.physical_keycode = code as Key
		InputMap.action_add_event(act, key_ev)
		for ev in non_key_events:
			InputMap.action_add_event(act, ev)
