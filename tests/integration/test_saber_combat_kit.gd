extends EnemyTestCase
## Integration tests for Saber (Altria Pendragon) Solo Combat Kit, Energy & Ultimate Gauge,
## Skills 1-3, Auto Extra Attack (Invisible Air Thrust), Excalibur 3-Phase Ultimate + Global Stasis,
## Dual-Color Sword Trails, HUD indicators, and Saber OGG voice/SFX assets.

const MAIN_SCENE := preload("res://scenes/boot/main.tscn")


func after_each() -> void:
	tree.paused = false
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	await super.after_each()


func test_energy_starts_full_passive_regen_and_skill3_shining_path() -> void:
	var player := await spawn_settled_player(Vector3(0, 0.05, 0))
	var kit := player.saber_kit
	check(kit != null, "SaberCombatKit present on Player")
	check_near(kit.energy, 100.0, 0.001, "Ultimate Gauge starts at 100% Full immediately")
	check(kit.is_ultimate_ready(), "Excalibur ready immediately at session start")

	# Drain energy to 20% and verify passive regeneration = 1% per minute (1/60 per sec).
	kit.energy = 20.0
	kit._was_full = false
	kit.tick(60.0, true)
	check_near(kit.energy, 21.0, 0.01, "passive regen restores 1%% per minute (got %.3f)" % kit.energy)

	# Skill 3: Shining Path restores +50% instant Energy (21% -> 71%).
	player.input.press_combat(&"saber_skill_3")
	await ticks(18)
	check_near(kit.energy, 71.0, 0.2, "Shining Path restored +50%% instant Energy (got %.1f)" % kit.energy)
	check(not kit.is_skill_ready(2), "Skill 3 entered cooldown after use")


func test_skill1_command_of_king_and_skill2_dragons_core_self_buffs() -> void:
	var player := await spawn_settled_player(Vector3(0, 0.05, 0))
	player.saber_kit.auto_extra_attack = false
	var dummy := spawn_dummy(Vector3(0, 0, -1.3), 200.0)

	# Baseline light hit = 10 damage.
	player.input.press_combat(&"attack_light")
	await ticks(35)
	check_near(dummy_health(dummy).current, 190.0, 0.1, "baseline light hit deals 10 dmg")

	# Skill 1: Command of the King -> +35% Attack self-buff + rising aura active.
	player.input.press_combat(&"saber_skill_1")
	await ticks(40)
	check(player.saber_kit.is_attack_buff_active(), "Command of the King buff active")
	check(player.saber_vfx._atk_aura_active, "Command of the King rising golden aura active")
	player.input.press_combat(&"attack_light")
	await ticks(35)
	check_near(dummy_health(dummy).current, 176.0, 0.2, "buffed light hit deals 14 dmg (+35% rounded)")

	# Skill 2: Dragon's Core -> empowers Excalibur blade with persistent golden glow.
	player.input.press_combat(&"saber_skill_2")
	await ticks(48)
	check(player.saber_kit.dragons_core_active, "Dragon's Core buff active")
	check(player.saber_vfx._blade_empower_active, "Excalibur blade empowerment glow active")


func test_extra_attack_invisible_air_thrust_auto_triggers_after_basic_attack() -> void:
	var player := await spawn_settled_player(Vector3(0, 0.05, 0))
	player.saber_kit.energy = 50.0
	player.saber_kit._was_full = false
	var dummy := spawn_dummy(Vector3(0, 0, -1.5), 200.0)
	var hits: Array[DamageInfo] = []
	player.hit_landed.connect(func(_h: Hurtbox, info: DamageInfo) -> void: hits.append(info))

	# Single Basic Light Attack must AUTOMATICALLY flow into ExtraAttack (Invisible Air Thrust)!
	player.input.press_combat(&"attack_light")
	var saw_extra := false
	for i in 90:
		await tree.physics_frame
		if player.state_machine.current_name == &"ExtraAttack":
			saw_extra = true
	check(saw_extra, "Basic Attack automatically chained into ExtraAttack (Invisible Air Thrust)")
	check(hits.size() >= 2, "both Basic Attack and Extra Attack connected (%d hits)" % hits.size())
	var saw_wind := false
	for info in hits:
		if info.attack != null and info.attack.damage_type == &"wind":
			saw_wind = true
			check(info.stagger_time >= 0.8, "Invisible Air Thrust applies heavy stagger (%.2fs)" % info.stagger_time)
			check(info.knockback.length() >= 14.0, "Invisible Air Thrust applies strong knockback (%.1f)" % info.knockback.length())
	check(saw_wind, "Extra Attack dealt bonus Wind-type damage")
	check(player.saber_kit.energy >= 59.5, "combat + Extra hits generated active Ultimate Energy (%.1f%%)" % player.saber_kit.energy)


func test_excalibur_ultimate_global_time_freeze_camera_choreography_and_dragons_core_boost() -> void:
	var player := await spawn_settled_player(Vector3(0, 0.05, 0))
	# Activate Dragon's Core (+60% Ultimate Damage) before Excalibur!
	player.input.press_combat(&"saber_skill_2")
	await ticks(48)
	check(player.saber_kit.dragons_core_active, "Dragon's Core armed for Excalibur")

	# Spawn a dummy 8m in front (inside 18m Excalibur beam corridor) AND a live enemy to verify Stasis!
	var dummy := spawn_dummy(Vector3(0, 0, -8.0), 400.0)
	var enemy_scene := load("res://scenes/enemies/corrupted_beast.tscn") as PackedScene
	var enemy := enemy_scene.instantiate() as EnemyController
	enemy.position = Vector3(1.5, 0.05, -6.0)
	world.add_child(enemy)
	await ticks(6)

	var flash_count := [0]
	player.screen_flash_requested.connect(func(_c: Color, _d: float) -> void: flash_count[0] += 1)

	# Trigger Excalibur (starts at 100% Energy!)
	player.input.press_combat(&"saber_ultimate")
	await ticks(5)
	check_eq(player.state_machine.current_name, &"Ultimate", "entered Ultimate state")
	check(tree.paused, "Global Time Freeze (Stasis) active during Phase 1")
	check(player.camera_rig.is_cinematic(), "cinematic camera active during Phase 1")
	check(not player.saber_kit.dragons_core_active, "Dragon's Core buff consumed on Excalibur cast")
	check_near(player.saber_kit.energy, 0.0, 0.1, "Ultimate Energy consumed to 0%")

	# Verify enemy stays completely frozen in place during Phase 1 & Phase 2 Stasis!
	var frozen_pos := enemy.global_position
	await ticks(130) # ~2.16s -> inside Phase 2 (Slash)
	check_eq(player.state_machine.current_name, &"Ultimate", "still in Ultimate Phase 2")
	check(tree.paused, "Global Stasis still active during Phase 2 slash")
	check_near(enemy.global_position.distance_to(frozen_pos), 0.0, 0.001,
			"enemy remained completely frozen in time during Phases 1 & 2")
	check(player.camera_rig.camera.fov >= 75.0,
			"Phase 2 switched to widened dynamic FOV (%.1f)" % player.camera_rig.camera.fov)
	check(flash_count[0] >= 1, "Phase 2 triggered high-contrast screen flash")

	# Advance past Phase 2 -> Phase 3 impact (2.80s = 168 ticks total; wait 45 more ticks)
	await ticks(55)
	check(not tree.paused, "Global Time Freeze resumed immediately on Phase 3 Beam Impact")
	# Dragon's Core (+60%): 120 * 1.6 = 192 damage on 400 HP dummy -> 208 HP!
	check_near(dummy_health(dummy).current, 208.0, 1.0,
			"Excalibur + Dragon's Core dealt ~192 AoE damage at 8m (HP=%.1f)" % dummy_health(dummy).current)

	# Finish Phase 3 cleanly -> camera & gameplay restored!
	await ticks(145)
	check(not player.camera_rig.is_cinematic(), "cinematic camera ended cleanly after Phase 3")
	check(not player.saber_kit.ultimate_in_progress, "ultimate_in_progress cleared cleanly")
	check(not tree.paused, "tree remains unpaused after Ultimate")


func test_saber_audio_assets_and_hud_indicators_load_cleanly() -> void:
	for pool_name in SaberVoicePlayer.VOICE_POOLS.keys():
		for fname in SaberVoicePlayer.VOICE_POOLS[pool_name]:
			var p := SaberVoicePlayer.VOICE_DIR + String(fname)
			check(ResourceLoader.exists(p), "Saber voice exists: " + fname)
	for entry in SaberVoicePlayer.NP_CLIPS:
		var p := SaberVoicePlayer.VOICE_DIR + String(entry["file"])
		check(ResourceLoader.exists(p), "Saber NP voice exists: " + String(entry["file"]))
	for sfx in ["saber_wind_charge.wav", "saber_wind_thrust.wav", "saber_wind_burst.wav",
			"saber_buff_king.wav", "saber_mana_burst.wav", "saber_shining_path.wav",
			"saber_excalibur_charge.wav", "saber_excalibur_slash.wav", "saber_excalibur_beam.wav"]:
		check(ResourceLoader.exists(SaberVoicePlayer.SFX_DIR + sfx), "Saber SFX exists: " + sfx)

	# Verify Saber HUD panel displays 100% READY and updates Attack Up / Dragon's Core badges.
	var main := MAIN_SCENE.instantiate() as MainGame
	main.load_settings_on_ready = false
	main.autosave_enabled = false
	(main.get_node("Player/CameraRig") as CameraRig).capture_mouse_on_ready = false
	(main.get_node("Player/PlayerInput") as PlayerInput).scripted = true
	tree.root.add_child(main)
	await ticks(8)
	check(main.hud._saber_panel != null and main.hud._saber_panel.visible, "SaberKitPanel visible on HUD")
	check(main.hud._saber_ult_label.text.contains("100% READY"),
			"HUD shows Excalibur 100%% READY at start (%s)" % main.hud._saber_ult_label.text)
	main.player.saber_kit.activate_skill_1()
	main.player.saber_kit.activate_skill_2()
	await ticks(2)
	check(main.hud._saber_buff_label.text.contains("ATK +35%") \
			and main.hud._saber_buff_label.text.contains("CORE"),
			"HUD shows Attack Up + Dragon's Core badges (%s)" % main.hud._saber_buff_label.text)
	main.queue_free()
	await tree.process_frame
