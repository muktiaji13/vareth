extends SceneTree
## Writes the default input actions into project.godot.
## Usage: godot --headless --path . --script res://tools/generate_input_map.gd
##
## Bindings use physical keycodes so WASD stays in place on AZERTY/Dvorak layouts.
## Planned (not yet defined) bindings are listed in docs/TECHNICAL_ARCHITECTURE.md.

const DEADZONE := 0.2

# Each entry: action, keys (physical keycodes), buttons (joypad), axes ([axis, sign]),
# optional mouse (mouse button indices).
const BINDINGS: Array[Dictionary] = [
	{"action": "move_forward", "keys": [KEY_W], "buttons": [], "axes": [[JOY_AXIS_LEFT_Y, -1.0]]},
	{"action": "move_back", "keys": [KEY_S], "buttons": [], "axes": [[JOY_AXIS_LEFT_Y, 1.0]]},
	{"action": "move_left", "keys": [KEY_A], "buttons": [], "axes": [[JOY_AXIS_LEFT_X, -1.0]]},
	{"action": "move_right", "keys": [KEY_D], "buttons": [], "axes": [[JOY_AXIS_LEFT_X, 1.0]]},
	# Arrow keys are a keyboard alternative to the right stick (mouse look is raw motion).
	{"action": "look_left", "keys": [KEY_LEFT], "buttons": [], "axes": [[JOY_AXIS_RIGHT_X, -1.0]]},
	{"action": "look_right", "keys": [KEY_RIGHT], "buttons": [], "axes": [[JOY_AXIS_RIGHT_X, 1.0]]},
	{"action": "look_up", "keys": [KEY_UP], "buttons": [], "axes": [[JOY_AXIS_RIGHT_Y, -1.0]]},
	{"action": "look_down", "keys": [KEY_DOWN], "buttons": [], "axes": [[JOY_AXIS_RIGHT_Y, 1.0]]},
	{"action": "sprint", "keys": [KEY_SHIFT], "buttons": [JOY_BUTTON_LEFT_STICK], "axes": []},
	{"action": "jump", "keys": [KEY_SPACE], "buttons": [JOY_BUTTON_A], "axes": []},
	# Toggles walk speed on keyboard. Gamepad walks by tilting the stick lightly.
	{"action": "walk_toggle", "keys": [KEY_X], "buttons": [], "axes": []},
	{"action": "interact", "keys": [KEY_E], "buttons": [JOY_BUTTON_Y], "axes": []},
	{"action": "attack_light", "keys": [], "buttons": [JOY_BUTTON_X], "axes": [], "mouse": [MOUSE_BUTTON_LEFT]},
	{"action": "attack_heavy", "keys": [], "buttons": [], "axes": [[JOY_AXIS_TRIGGER_RIGHT, 1.0]], "mouse": [MOUSE_BUTTON_RIGHT]},
	{"action": "dodge", "keys": [KEY_CTRL], "buttons": [JOY_BUTTON_B], "axes": []},
	# Spell slots 1-4. `E` stays Interact (GDD conflict resolved in favour of Interact).
	{"action": "spell_1", "keys": [KEY_Q], "buttons": [JOY_BUTTON_LEFT_SHOULDER], "axes": []},
	{"action": "spell_2", "keys": [KEY_R], "buttons": [JOY_BUTTON_RIGHT_SHOULDER], "axes": []},
	{"action": "spell_3", "keys": [KEY_F], "buttons": [JOY_BUTTON_DPAD_UP], "axes": []},
	{"action": "spell_4", "keys": [KEY_C], "buttons": [JOY_BUTTON_DPAD_DOWN], "axes": []},
	# Quick potions & menus (Phase 4).
	{"action": "quick_heal", "keys": [KEY_1], "buttons": [JOY_BUTTON_DPAD_LEFT], "axes": []},
	{"action": "quick_mana", "keys": [KEY_2], "buttons": [JOY_BUTTON_DPAD_RIGHT], "axes": []},
	# Saber Combat Kit skills & Ultimate (Command of the King, Dragon's Core, Shining Path, Excalibur).
	{"action": "saber_skill_1", "keys": [KEY_3], "buttons": [], "axes": []},
	{"action": "saber_skill_2", "keys": [KEY_4], "buttons": [], "axes": []},
	{"action": "saber_skill_3", "keys": [KEY_5], "buttons": [], "axes": []},
	{"action": "saber_ultimate", "keys": [KEY_V], "buttons": [], "axes": []},
	{"action": "inventory", "keys": [KEY_TAB], "buttons": [], "axes": []},
	{"action": "journal", "keys": [KEY_J], "buttons": [], "axes": []},
	{"action": "character_sheet", "keys": [KEY_K], "buttons": [], "axes": []},
	{"action": "spellbook", "keys": [KEY_G], "buttons": [], "axes": []},
	# Retry after dying. Enter/Back so it does not collide with future spell keys (Q/E/R/F).
	{"action": "retry", "keys": [KEY_ENTER], "buttons": [JOY_BUTTON_BACK], "axes": []},
	{"action": "pause", "keys": [KEY_ESCAPE], "buttons": [JOY_BUTTON_START], "axes": []},
	{"action": "toggle_debug_overlay", "keys": [KEY_F3], "buttons": [], "axes": []},
]


func _initialize() -> void:
	for entry in BINDINGS:
		var events: Array = []
		for keycode: int in entry["keys"]:
			var key_event := InputEventKey.new()
			key_event.device = -1
			key_event.physical_keycode = keycode as Key
			events.append(key_event)
		for mouse_button: int in entry.get("mouse", []):
			var mouse_event := InputEventMouseButton.new()
			mouse_event.device = -1
			mouse_event.button_index = mouse_button as MouseButton
			events.append(mouse_event)
		for button: int in entry["buttons"]:
			var button_event := InputEventJoypadButton.new()
			button_event.device = -1 # all pads, not just pad 0
			button_event.button_index = button as JoyButton
			events.append(button_event)
		for axis_pair: Array in entry["axes"]:
			var motion_event := InputEventJoypadMotion.new()
			motion_event.device = -1 # all pads, not just pad 0
			motion_event.axis = int(axis_pair[0]) as JoyAxis
			motion_event.axis_value = float(axis_pair[1])
			events.append(motion_event)
		ProjectSettings.set_setting("input/" + String(entry["action"]),
				{"deadzone": DEADZONE, "events": events})
	var err := ProjectSettings.save()
	if err != OK:
		printerr("Failed to save project.godot: ", error_string(err))
		quit(1)
		return
	print("Wrote %d input actions to project.godot" % BINDINGS.size())
	quit(0)
