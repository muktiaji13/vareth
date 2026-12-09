extends VarethTestCase
## Checks that every action gameplay needs exists with keyboard and gamepad bindings,
## and that no two gameplay actions share an exact binding.

const REQUIRED_ACTIONS: Array[StringName] = [
	&"move_forward", &"move_back", &"move_left", &"move_right",
	&"look_left", &"look_right", &"look_up", &"look_down",
	&"sprint", &"jump", &"walk_toggle", &"interact", &"pause", &"toggle_debug_overlay",
	&"attack_light", &"attack_heavy", &"dodge", &"retry",
	&"spell_1", &"spell_2", &"spell_3", &"spell_4",
	&"quick_heal", &"quick_mana", &"inventory", &"journal", &"character_sheet", &"spellbook",
]
const KEYBOARD_ONLY: Array[StringName] = [
	&"walk_toggle", &"toggle_debug_overlay", &"inventory", &"journal", &"character_sheet", &"spellbook",
]


func test_required_actions_exist() -> void:
	for action in REQUIRED_ACTIONS:
		check(InputMap.has_action(action), "action '%s' exists" % action)


func test_actions_have_keyboard_and_gamepad_bindings() -> void:
	for action in REQUIRED_ACTIONS:
		if not InputMap.has_action(action):
			continue
		var events := InputMap.action_get_events(action)
		check(events.any(func(e: InputEvent) -> bool:
				return e is InputEventKey or e is InputEventMouseButton),
				"'%s' has a keyboard or mouse binding" % action)
		if action not in KEYBOARD_ONLY:
			check(events.any(func(e: InputEvent) -> bool:
					return e is InputEventJoypadButton or e is InputEventJoypadMotion),
					"'%s' has a gamepad binding" % action)


func test_keyboard_bindings_use_physical_keys() -> void:
	for action in REQUIRED_ACTIONS:
		for event in InputMap.action_get_events(action):
			if event is InputEventKey:
				var key_event := event as InputEventKey
				check(key_event.physical_keycode != KEY_NONE and key_event.keycode == KEY_NONE,
						"'%s' key binding is layout-independent (physical)" % action)


func test_gamepad_bindings_apply_to_all_devices() -> void:
	for action in REQUIRED_ACTIONS:
		for event in InputMap.action_get_events(action):
			if event is InputEventJoypadButton or event is InputEventJoypadMotion \
					or event is InputEventMouseButton:
				check_eq(event.device, -1, "'%s' pad binding is not tied to pad 0" % action)


func test_no_duplicate_bindings() -> void:
	for i in REQUIRED_ACTIONS.size():
		for j in range(i + 1, REQUIRED_ACTIONS.size()):
			for a in InputMap.action_get_events(REQUIRED_ACTIONS[i]):
				for b in InputMap.action_get_events(REQUIRED_ACTIONS[j]):
					check(not a.is_match(b, true), "'%s' and '%s' share binding %s" % [
							REQUIRED_ACTIONS[i], REQUIRED_ACTIONS[j], a.as_text()])
