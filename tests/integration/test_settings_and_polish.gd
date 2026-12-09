extends EnemyTestCase
## Phase 9 integration tests: SettingsPanel UI & PauseMenu navigation, live AudioServer bus dB/mute
## updates, camera sensitivity/invert/shake accessibility, reduce_flashing enemy flag, live key
## rebinding updating HUD labels + persisting across sessions, and enemy elemental status glows
## (ROOTED / SHOCKED / VOID_MARKED) without toggling StandardMaterial3D emission_enabled.

const MAIN_SCENE := preload("res://scenes/boot/main.tscn")
const ENEMY_SCENE := preload("res://scenes/enemies/corrupted_beast.tscn")
const TEST_SETTINGS := "user://vareth_polish_test_settings.json"
const TEST_SAVE := "user://vareth_polish_test_save.json"
const TEST_AUTO := "user://vareth_polish_test_auto.json"


func after_each() -> void:
	tree.paused = false
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	var restore := SettingsManager.new()
	restore.reset_defaults()
	restore.apply_to_runtime(null, null, null)
	for path in [TEST_SETTINGS, TEST_SETTINGS + ".tmp"]:
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	SaveSystem.delete_save(TEST_SAVE)
	SaveSystem.delete_save(TEST_AUTO)
	await super.after_each()


func _boot_main(load_settings: bool = true) -> MainGame:
	var main := MAIN_SCENE.instantiate() as MainGame
	main.save_path = TEST_SAVE
	main.autosave_path = TEST_AUTO
	main.settings_path = TEST_SETTINGS
	main.load_settings_on_ready = load_settings
	main.autosave_enabled = false
	(main.get_node("Player/CameraRig") as CameraRig).capture_mouse_on_ready = false
	(main.get_node("Player/PlayerInput") as PlayerInput).scripted = true
	tree.root.add_child(main)
	return main


func test_settings_panel_audio_camera_accessibility_key_rebind_and_persistence() -> void:
	var main := _boot_main(true)
	await ticks(12)

	# 1. Open PauseMenu -> click Settings -> opens SettingsPanel with focus.
	main.menus.open_pause()
	await ticks(2)
	check_eq(main.menus.active_screen, GameMenus.Screen.PAUSE, "PauseMenu opened")
	main.menus.pause_menu.settings_requested.emit()
	await ticks(2)
	check_eq(main.menus.active_screen, GameMenus.Screen.SETTINGS, "SettingsPanel opened from PauseMenu")
	check(main.menus.settings_panel.visible, "SettingsPanel visible")
	check(main.get_viewport().gui_get_focus_owner() != null, "SettingsPanel holds keyboard focus")

	# 2. Audio bus dB & mute update live when volume adjusted.
	var sfx_idx := AudioServer.get_bus_index(&"SFX")
	check(sfx_idx >= 0, "SFX audio bus exists")
	main.settings.sfx_volume = 0.5
	main.settings.changed.emit()
	check(not AudioServer.is_bus_mute(sfx_idx), "SFX bus unmuted at 50%")
	check_near(AudioServer.get_bus_volume_db(sfx_idx), linear_to_db(0.5), 0.1,
			"SFX bus set to ~-6 dB at 50% linear")
	main.settings.sfx_volume = 0.0
	main.settings.changed.emit()
	check(AudioServer.is_bus_mute(sfx_idx), "SFX bus muted at 0%")

	# 3. Camera sensitivity, Invert Y, and Camera Shake = 0% apply to live CameraRig (tested UNPAUSED!).
	main.settings.mouse_sensitivity = 0.005
	main.settings.invert_y = true
	main.settings.shake_strength = 1.0
	main.settings.reduce_flashing = true
	main.settings.changed.emit()
	check_near(main.player.camera_rig.config.mouse_sensitivity, 0.005, 0.0001,
			"CameraRig mouse_sensitivity updated live")
	check(main.player.camera_rig.config.invert_y, "CameraRig invert_y updated live")

	# Unpause to verify real CameraRig._process() shake behavior at 100% vs 0%!
	main.menus.close_all()
	await ticks(2)
	main.player.camera_rig.add_trauma(1.0)
	await ticks(2)
	var shake_at_full := absf(main.player.camera_rig.camera.h_offset) + absf(main.player.camera_rig.camera.v_offset)
	check(shake_at_full > 0.0001, "shake_strength 100%% produces real camera trauma offset (%.4f)" % shake_at_full)

	main.settings.shake_strength = 0.0
	main.settings.changed.emit()
	main.player.camera_rig.add_trauma(1.0)
	await ticks(2)
	check(main.player.camera_rig.camera.h_offset == 0.0 and main.player.camera_rig.camera.v_offset == 0.0,
			"shake_strength 0% suppresses camera trauma offset while unpaused")

	# Reduce Flashing disables enemy hit-flash on active enemies, respawned enemies, AND bosses!
	var enemies := tree.get_nodes_in_group(&"enemies")
	check(not enemies.is_empty(), "Eldoria enemies active for reduce_flashing check")
	if not enemies.is_empty():
		check(not (enemies[0] as EnemyController).flash_enabled,
				"reduce_flashing disabled flash_enabled on active enemies")
	main.retry_from_checkpoint()
	await ticks(4)
	var respawned := tree.get_nodes_in_group(&"enemies")
	check(not respawned.is_empty() and not (respawned[0] as EnemyController).flash_enabled,
			"reduce_flashing persists onto respawned enemies after checkpoint retry")
	main.load_zone(&"crystal_mine", &"default", false)
	await ticks(6)
	var bosses := tree.get_nodes_in_group(&"boss")
	check(not bosses.is_empty() and not (bosses[0] as BossController).flash_enabled,
			"reduce_flashing applies to BossController (Hollow Guardian)")
	main.load_zone(&"eldoria", &"default", false)
	await ticks(6)

	# 4. Reopen SettingsPanel: verify focus preserved across refresh, reserved-key feedback,
	#    Esc cancels key capture cleanly, and rebinding spell_1 (Q -> Z) updates HUD + persists!
	main.menus.open_settings()
	await ticks(2)
	main.menus.settings_panel._adjust("master_volume", -0.1, "master_volume_minus")
	check(main.get_viewport().gui_get_focus_owner() != null,
			"SettingsPanel preserves keyboard focus after _adjust() refresh")

	main.menus.settings_panel._start_rebind(&"spell_1")
	check(main.menus.settings_panel.is_capturing_key(), "SettingsPanel entered key-capture mode")
	# Pressing reserved key W displays clear explanation without changing binding.
	var key_w := InputEventKey.new()
	key_w.pressed = true
	key_w.physical_keycode = KEY_W
	main.menus.settings_panel._input(key_w)
	check(main.menus.settings_panel._status_label.text.contains("reserved"),
			"reserved key W displays feedback: " + main.menus.settings_panel._status_label.text)
	check_eq(Hud.get_action_label(&"spell_1"), "Q", "spell_1 stayed Q after reserved W")

	# Pressing Escape during key capture cancels capture WITHOUT closing SettingsPanel!
	main.menus.settings_panel._start_rebind(&"spell_1")
	var key_esc := InputEventKey.new()
	key_esc.pressed = true
	key_esc.physical_keycode = KEY_ESCAPE
	main.menus.settings_panel._input(key_esc)
	check(not main.menus.settings_panel.is_capturing_key(), "Escape exited key-capture mode")
	check_eq(main.menus.active_screen, GameMenus.Screen.SETTINGS, "Escape cancel kept SettingsPanel open")

	main.menus.settings_panel._start_rebind(&"spell_1")
	var key_z := InputEventKey.new()
	key_z.pressed = true
	key_z.physical_keycode = KEY_Z
	main.menus.settings_panel._input(key_z)
	check(not main.menus.settings_panel.is_capturing_key(), "key-capture exited after pressing Z")
	check_eq(Hud.get_action_label(&"spell_1"), "Z", "spell_1 rebound to Z")
	check_eq(main.hud._slot_widgets[0]._key_label.text, "Z", "HUD slot 1 label refreshed live to Z")
	check(FileAccess.file_exists(TEST_SETTINGS), "settings auto-saved to disk")

	# Close Settings -> returns to PauseMenu.
	main.menus.settings_panel.closed.emit()
	await ticks(2)
	check_eq(main.menus.active_screen, GameMenus.Screen.PAUSE, "Back from Settings returns to PauseMenu")

	main.queue_free()
	await ticks(5)

	# 5. Boot a fresh MainGame and verify settings + keybind auto-loaded from TEST_SETTINGS!
	var fresh := _boot_main(true)
	await ticks(12)
	check_near(fresh.settings.mouse_sensitivity, 0.005, 0.0001, "sensitivity reloaded in fresh session")
	check(fresh.settings.invert_y, "invert_y reloaded in fresh session")
	check(fresh.settings.reduce_flashing, "reduce_flashing reloaded in fresh session")
	check_eq(Hud.get_action_label(&"spell_1"), "Z", "rebound spell_1 key Z persisted into fresh session")
	check_eq(fresh.hud._slot_widgets[0]._key_label.text, "Z", "fresh HUD displays persisted Z keybind")

	# Reset defaults restores everything cleanly.
	fresh.menus.open_settings()
	fresh.menus.settings_panel._on_reset_defaults()
	check_eq(Hud.get_action_label(&"spell_1"), "Q", "Reset Defaults restored Q")
	check(not fresh.settings.invert_y and not fresh.settings.reduce_flashing, "Reset Defaults restored booleans")

	fresh.queue_free()
	await tree.process_frame


func test_enemy_elemental_status_glows_animate_without_shader_flag_flip() -> void:
	await spawn_settled_player(Vector3(0, 0.05, 5))
	var beast := ENEMY_SCENE.instantiate() as EnemyController
	beast.position = Vector3(0, 0.05, 0)
	beast.ai_enabled = false
	world.add_child(beast)
	await ticks(3)

	var mat := beast._body_material
	check(mat != null and mat.emission_enabled, "enemy body material has emission_enabled pre-compiled")

	# ROOTED -> emerald glow (g > r and g > b)
	beast.status.apply(StatusEffects.ROOTED, 2.0, 1.0)
	await ticks(2)
	check(mat.emission_enabled, "emission_enabled stayed true under ROOTED")
	check(mat.emission.g > mat.emission.r and mat.emission_energy_multiplier > 0.5,
			"ROOTED animates emerald status glow")

	# SHOCKED -> gold glow (r > b and g > b)
	beast.status.clear()
	beast.status.apply(StatusEffects.SHOCKED, 2.0, 1.0)
	await ticks(2)
	check(mat.emission_enabled, "emission_enabled stayed true under SHOCKED")
	check(mat.emission.r > 0.8 and mat.emission.g > 0.7 and mat.emission.b < 0.5,
			"SHOCKED animates golden status glow")

	# VOID_MARKED -> violet glow (b > g and r > g)
	beast.status.clear()
	beast.status.apply(StatusEffects.VOID_MARKED, 2.0, 1.0)
	await ticks(2)
	check(mat.emission_enabled, "emission_enabled stayed true under VOID_MARKED")
	check(mat.emission.b > mat.emission.g and mat.emission.r > mat.emission.g,
			"VOID_MARKED animates violet status glow")
