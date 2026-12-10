extends VarethTestCase
## Phase 8 & 9 unit tests: SettingsManager persistence/validation/conflict-safe key rebinding,
## DialogueRunner trigger_ending validation & emission, Hollow Guardian BossDefinition,
## Origin items/quest validation, and EndingPanel ending registry.

const TEST_SETTINGS := "user://vareth_unit_settings.json"


func after_each() -> void:
	var restore := SettingsManager.new()
	restore.reset_defaults()
	restore.apply_to_runtime(null, null, null)
	if FileAccess.file_exists(TEST_SETTINGS):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(TEST_SETTINGS))
	if FileAccess.file_exists(TEST_SETTINGS + ".tmp"):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(TEST_SETTINGS + ".tmp"))


func test_settings_manager_roundtrip_clamping_and_malformed_json_fallback() -> void:
	var sm := SettingsManager.new()
	sm.settings_path = TEST_SETTINGS
	sm.master_volume = 0.65
	sm.sfx_volume = 0.40
	sm.mouse_sensitivity = 0.0045
	sm.invert_y = true
	sm.shake_strength = 0.25
	sm.reduce_flashing = true
	check(not sm.rebind_key(&"spell_1", KEY_Z).is_empty(), "rebound spell_1 to Z")
	check_eq(sm.save_to_disk(), OK, "atomic save_to_disk succeeded")

	var loaded := SettingsManager.new()
	loaded.settings_path = TEST_SETTINGS
	check(loaded.load_from_disk(), "load_from_disk succeeded")
	check_near(loaded.master_volume, 0.65, 0.001, "master_volume persisted")
	check_near(loaded.sfx_volume, 0.40, 0.001, "sfx_volume persisted")
	check_near(loaded.mouse_sensitivity, 0.0045, 0.0001, "mouse_sensitivity persisted")
	check(loaded.invert_y, "invert_y persisted")
	check_near(loaded.shake_strength, 0.25, 0.001, "shake_strength persisted")
	check(loaded.reduce_flashing, "reduce_flashing persisted")
	check_eq(int(loaded.key_bindings[&"spell_1"]), int(KEY_Z), "spell_1 key persisted")

	# Out-of-range values clamp safely and ESC/duplicate keycodes are rejected.
	loaded.from_dict({
		"master_volume": 99.0,
		"sfx_volume": -5.0,
		"mouse_sensitivity": 12.0,
		"shake_strength": -2.0,
		"key_bindings": {
			"spell_1": KEY_ESCAPE,
			"spell_2": KEY_B,
			"spell_3": KEY_B,
		},
	})
	check_near(loaded.master_volume, 1.0, 0.001, "master_volume clamped to 1.0")
	check_near(loaded.sfx_volume, 0.0, 0.001, "sfx_volume clamped to 0.0")
	check_near(loaded.mouse_sensitivity, 0.01, 0.0001, "mouse_sensitivity clamped to max")
	check_near(loaded.shake_strength, 0.0, 0.001, "shake_strength clamped to 0.0")
	check_eq(int(loaded.key_bindings[&"spell_1"]), int(KEY_Q), "KEY_ESCAPE rejected; default Q kept")
	check_eq(int(loaded.key_bindings[&"spell_2"]), int(KEY_B), "first B binding accepted")
	check_eq(int(loaded.key_bindings[&"spell_3"]), int(KEY_F), "duplicate B binding rejected; default F kept")

	# Malformed JSON returns false cleanly without crashing.
	var f := FileAccess.open(TEST_SETTINGS, FileAccess.WRITE)
	f.store_string("{not valid json")
	f.close()
	check(not loaded.load_from_disk(), "malformed JSON returns false safely")


func test_settings_rebind_swaps_conflicts_refuses_escape_and_preserves_gamepad() -> void:
	var sm := SettingsManager.new()
	# Count non-keyboard (gamepad) events on interact before rebinding.
	var non_key_before := 0
	for ev in InputMap.action_get_events(&"interact"):
		if not (ev is InputEventKey):
			non_key_before += 1

	# Escape and reserved gameplay keys (W, Space, 1, Enter) must never be bound.
	for reserved in [KEY_ESCAPE, KEY_W, KEY_SPACE, KEY_1, KEY_ENTER]:
		check(not sm.get_reserved_reason(reserved).is_empty(),
				"reserved key %s reported reason" % OS.get_keycode_string(reserved as Key))
		check_eq(sm.rebind_key(&"interact", reserved), "",
				"reserved key %s refused for rebind" % OS.get_keycode_string(reserved as Key))
	check_eq(int(sm.key_bindings[&"interact"]), int(KEY_E), "interact stayed E")

	# Partial JSON binding spell_1 -> KEY_R (default of spell_2) must stay duplicate-free!
	sm.from_dict({"key_bindings": {"spell_1": KEY_R}})
	check_eq(int(sm.key_bindings[&"spell_1"]), int(KEY_R), "partial JSON set spell_1 to R")
	check_eq(int(sm.key_bindings[&"spell_2"]), int(KEY_Q), "partial JSON swapped spell_2 to Q (no duplicates)")
	sm.reset_defaults()

	# Binding spell_1 (default Q) to R (default spell_2) must swap spell_2 to Q.
	var msg := sm.rebind_key(&"spell_1", KEY_R)
	check(msg.contains("swapped"), "conflict swap reported: " + msg)
	check_eq(int(sm.key_bindings[&"spell_1"]), int(KEY_R), "spell_1 now R")
	check_eq(int(sm.key_bindings[&"spell_2"]), int(KEY_Q), "spell_2 swapped to Q")
	check_eq(Hud.get_action_label(&"spell_1"), "R", "InputMap updated spell_1 label to R")
	check_eq(Hud.get_action_label(&"spell_2"), "Q", "InputMap updated spell_2 label to Q")

	# Rebinding interact must preserve any gamepad events.
	sm.rebind_key(&"interact", KEY_H)
	var non_key_after := 0
	for ev in InputMap.action_get_events(&"interact"):
		if not (ev is InputEventKey):
			non_key_after += 1
	check_eq(non_key_after, non_key_before, "gamepad bindings preserved across key rebind")

	# Resetting defaults restores InputMap cleanly.
	sm.reset_defaults()
	check_eq(Hud.get_action_label(&"spell_1"), "Q", "reset_defaults restored spell_1 -> Q")
	check_eq(Hud.get_action_label(&"spell_2"), "R", "reset_defaults restored spell_2 -> R")
	check_eq(Hud.get_action_label(&"interact"), "E", "reset_defaults restored interact -> E")


func test_story_resources_endings_and_trigger_ending_action() -> void:
	var boss_def := load("res://data/enemies/hollow_guardian.tres") as BossDefinition
	check(boss_def != null, "hollow_guardian.tres loads")
	if boss_def != null:
		check_eq(boss_def.boss_id, &"hollow_guardian", "boss_id is hollow_guardian")
		check_near(boss_def.max_health, 340.0, 0.1, "Hollow Guardian has 340 HP")
		check_eq(boss_def.world_flag, "boss_hollow_guardian_defeated", "world_flag matches Crystal Mine")

	var region_def := load("res://data/regions/crystal_mine.tres") as RegionDefinition
	check(region_def != null, "crystal_mine.tres loads")
	if region_def != null:
		check_eq(region_def.validate().size(), 0, "crystal_mine.tres validates cleanly")

	var inv := InventorySystem.new()
	inv.load_default_items()
	check(inv.get_definition(&"origin_shard_ashen") != null, "origin_shard_ashen registered")
	check(inv.get_definition(&"origin_codex") != null, "origin_codex registered")
	inv.free()

	for eid in ["restoration", "liberation", "severance", "hidden_synthesis"]:
		check(EndingPanel.ENDINGS.has(eid), "EndingPanel defines ending '%s'" % eid)

	# DialogueRunner validates malformed trigger_ending and emits valid trigger_ending.
	var strings := DialogueRunner.load_json(DialogueRunner.STRINGS_PATH)
	var bad_graph := {
		"start": "a",
		"nodes": {
			"a": {
				"speaker": "Test",
				"line": "NEXUS_CONVERGE",
				"choices": [
					{"text": "OPT_FAREWELL", "to": "end", "actions": [{"trigger_ending": ""}]},
				],
			},
			"end": {"end": true},
		},
	}
	check(not DialogueRunner.validate_graph(bad_graph, strings).is_empty(),
			"empty trigger_ending string flagged by validator")

	var runner := DialogueRunner.new()
	var seen: Array[String] = []
	runner.ending_triggered.connect(func(eid: String) -> void: seen.append(eid))
	runner.apply_actions([{"trigger_ending": "liberation"}])
	check_eq(seen.size(), 1, "ending_triggered emitted once")
	if seen.size() == 1:
		check_eq(seen[0], "liberation", "ending_triggered carried ending_id 'liberation'")
