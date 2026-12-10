extends EnemyTestCase
## Encounter spawn/clear/retry, HUD bindings and game-feel hooks.

const HUD_SCENE := preload("res://scenes/ui/hud.tscn")


func _add_marker(position: Vector3) -> Marker3D:
	var marker := Marker3D.new()
	marker.position = position
	marker.add_to_group(&"enemy_spawn")
	world.add_child(marker)
	return marker


func _make_encounter(player: PlayerController) -> Encounter:
	var encounter := Encounter.new()
	encounter.enemy_scene = BEAST_SCENE
	world.add_child(encounter)
	encounter.setup(player)
	return encounter


func _enemy_count() -> int:
	return tree.get_nodes_in_group(&"enemies").size()


# --- Encounter ----------------------------------------------------------------

func test_encounter_spawns_one_enemy_per_marker_and_reports_clear() -> void:
	var player := await spawn_settled_player(Vector3(0, 0.05, 80))
	_add_marker(Vector3(-5, 0.05, -5))
	_add_marker(Vector3(5, 0.05, -5))
	var encounter := _make_encounter(player)
	var cleared := [0]
	encounter.cleared.connect(func() -> void: cleared[0] += 1)
	encounter.start()
	await ticks(5)
	check_eq(_enemy_count(), 2, "one enemy per marker")
	check_eq(encounter.get_alive_count(), 2, "both alive")
	for enemy: EnemyController in tree.get_nodes_in_group(&"enemies"):
		enemy.hurtbox.receive_hit(make_attack(500.0), player, Vector3.FORWARD)
	await ticks(3)
	check_eq(encounter.get_alive_count(), 0, "all defeated")
	check_eq(cleared[0], 1, "cleared emitted exactly once")


func test_retry_after_death_restores_the_player_and_the_fight() -> void:
	var player := await spawn_settled_player(Vector3(0, 0.05, 80))
	player.set_spawn(Transform3D(Basis.IDENTITY, Vector3(0, 0.05, 80)))
	_add_marker(Vector3(-5, 0.05, -5))
	_add_marker(Vector3(5, 0.05, -5))
	var encounter := _make_encounter(player)
	encounter.start()
	await ticks(5)
	var enemies := tree.get_nodes_in_group(&"enemies")
	(enemies[0] as EnemyController).hurtbox.receive_hit(make_attack(500.0), player, Vector3.FORWARD)
	(enemies[1] as EnemyController).hurtbox.receive_hit(make_attack(20.0), player, Vector3.FORWARD)
	player.hurtbox.receive_hit(make_attack(500.0), enemies[1] as Node, Vector3.BACK)
	await ticks(5)
	check(player.is_dead(), "player is dead")
	player.global_position = Vector3(40, 0.05, 40) # wherever the corpse ended up

	encounter.retry()
	await ticks(60)
	check(not player.is_dead(), "player revived")
	check_near(player.health.current, player.health.max_health, 0.001, "full health")
	check(Vector2(player.global_position.x, player.global_position.z - 80.0).length() < 0.5, "back at the spawn point")
	check_eq(_enemy_count(), 2, "exactly two fresh enemies, no leftovers")
	for enemy: EnemyController in tree.get_nodes_in_group(&"enemies"):
		check_near(enemy.health.current, enemy.health.max_health, 0.001, "fresh enemy at full health")
	check_eq(encounter.get_alive_count(), 2, "alive count restored")


func test_retry_key_only_works_while_dead() -> void:
	var player := await spawn_settled_player(Vector3(0, 0.05, 80))
	_add_marker(Vector3(-5, 0.05, -5))
	var encounter := _make_encounter(player)
	encounter.start()
	await ticks(3)
	var first_enemy := tree.get_nodes_in_group(&"enemies")[0]
	var press := InputEventAction.new()
	press.action = &"retry"
	press.pressed = true
	Input.parse_input_event(press)
	await ticks(5)
	check(is_instance_valid(first_enemy) and tree.get_nodes_in_group(&"enemies")[0] == first_enemy,
			"retry while alive does nothing")
	player.hurtbox.receive_hit(make_attack(500.0), first_enemy, Vector3.BACK)
	await ticks(3)
	check(player.is_dead(), "dead")
	var press_again := InputEventAction.new()
	press_again.action = &"retry"
	press_again.pressed = true
	Input.parse_input_event(press_again)
	await ticks(10)
	check(not player.is_dead(), "retry key revived the player")


func test_arena_scene_spawns_the_expected_enemies_and_navigation() -> void:
	var main := preload("res://scenes/boot/main.tscn").instantiate() as MainGame
	main.load_settings_on_ready = false
	main.autosave_enabled = false
	(main.get_node("Player/CameraRig") as CameraRig).capture_mouse_on_ready = false
	(main.get_node("Player/PlayerInput") as PlayerInput).scripted = true
	tree.root.add_child(main)
	await ticks(30)
	var markers := tree.get_nodes_in_group(&"enemy_spawn")
	check_eq(markers.size(), 3, "arena defines three enemy spawn markers")
	check_eq(tree.get_nodes_in_group(&"enemies").size(), 3, "one enemy per marker")
	var regions := NavigationServer3D.map_get_regions(main.get_world_3d().navigation_map)
	check(regions.size() >= 1, "arena registers a navigation region")
	main.queue_free()
	await tree.process_frame


# --- HUD ----------------------------------------------------------------------

func test_hud_tracks_health_target_and_death() -> void:
	var player := await spawn_settled_player(Vector3(0, 0.05, 0))
	var hud := HUD_SCENE.instantiate() as Hud
	world.add_child(hud)
	hud.bind_player(player)
	var dummy := spawn_dummy(Vector3(0, 0, -1.3))
	await ticks(2)

	var health_bar := hud.get_node("PlayerHealthBar") as ProgressBar
	check_near(health_bar.value, 100.0, 0.001, "bar starts full")
	player.hurtbox.receive_hit(make_attack(15.0), dummy, Vector3.BACK)
	check_near(health_bar.value, 85.0, 0.001, "bar follows damage")
	check_eq((hud.get_node("PlayerHealthBar/HealthLabel") as Label).text, "85 / 100", "label text")
	player.health.clear_invulnerability()

	var target_bar := hud.get_node("TargetBar") as ProgressBar
	check(not target_bar.visible, "no target bar before hitting anything")
	await ticks(40) # let the flinch end
	player.input.press_combat(&"attack_light")
	await ticks(40)
	check(target_bar.visible, "target bar appears after landing a hit")
	check_near(target_bar.value, 90.0, 0.001, "target bar shows the dummy's health")
	check_eq((hud.get_node("TargetBar/TargetLabel") as Label).text, "Dummy", "target name")

	player.hurtbox.receive_hit(make_attack(500.0), dummy, Vector3.BACK)
	await ticks(2)
	var death_label := hud.get_node("DeathLabel") as Label
	check(death_label.visible, "death message shown")
	check(death_label.text.contains("retry"), "death message explains how to retry")
	player.revive()
	await ticks(2)
	check(not death_label.visible, "death message hidden after revive")
	check_near(health_bar.value, 100.0, 0.001, "bar restored")


# --- Game feel ----------------------------------------------------------------

func test_hit_feedback_shakes_the_camera_and_restores_time() -> void:
	var player := await spawn_settled_player(Vector3(0, 0.05, 0))
	if player.saber_kit != null:
		player.saber_kit.auto_extra_attack = false
	player.combat_feedback.enabled = true
	var dummy := spawn_dummy(Vector3(0, 0, -1.3))
	check_near(player.camera_rig.trauma, 0.0, 0.0001, "calm before the hit")
	player.input.press_combat(&"attack_light")
	var peak_trauma := 0.0
	var min_time_scale := 1.0
	var peak_offset := 0.0
	for i in 40:
		await tree.physics_frame
		peak_trauma = maxf(peak_trauma, player.camera_rig.trauma)
		min_time_scale = minf(min_time_scale, Engine.time_scale)
		peak_offset = maxf(peak_offset, absf(player.camera_rig.camera.h_offset) + absf(player.camera_rig.camera.v_offset))
	check(peak_trauma >= 0.15, "hit adds camera trauma (peak %.2f)" % peak_trauma)
	check(min_time_scale < 0.5, "hit-stop slowed time (min %.2f)" % min_time_scale)
	check_near(Engine.time_scale, 1.0, 0.0001, "time scale is back to normal")
	check(peak_offset > 0.0, "camera view offset moved during the shake")
	await ticks(90)
	check_near(player.camera_rig.trauma, 0.0, 0.0001, "trauma decayed to zero")
	check_near(player.camera_rig.camera.h_offset, 0.0, 0.0001, "camera offset recentred")
	check_near(dummy_health(dummy).current, 90.0, 0.001, "feedback did not change the damage")


func test_overlapping_hit_stops_always_restore_normal_time() -> void:
	var player := await spawn_settled_player(Vector3(0, 0.05, 0))
	player.combat_feedback.enabled = true
	player.combat_feedback.hit_stop(0.05)
	await ticks(1)
	player.combat_feedback.hit_stop(0.12)
	await ticks(60)
	check_near(Engine.time_scale, 1.0, 0.0001, "time restored after overlapping hit-stops")


func test_shake_strength_zero_disables_the_shake() -> void:
	var player := await spawn_settled_player(Vector3(0, 0.05, 0))
	player.camera_rig.config.shake_strength = 0.0
	player.camera_rig.add_trauma(1.0)
	await ticks(5)
	check_near(player.camera_rig.camera.h_offset, 0.0, 0.0001, "no horizontal shake")
	check_near(player.camera_rig.camera.v_offset, 0.0, 0.0001, "no vertical shake")
