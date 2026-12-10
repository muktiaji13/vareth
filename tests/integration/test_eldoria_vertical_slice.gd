extends EnemyTestCase
## Phase 4 integration tests: Boss phases & Crystal Barrier magic counterplay, equipped weapon &
## potions, full Eldoria -> Sunken Vault -> Boss -> Save -> Load -> Turn-in vertical slice,
## and UI modal/layout checks.

const MAIN_SCENE := preload("res://scenes/boot/main.tscn")
const BOSS_SCENE := preload("res://scenes/bosses/fractured_warden.tscn")
const SLICE_SAVE := "user://vareth_slice_test_save.json"
const SLICE_AUTO := "user://vareth_slice_test_auto.json"


func after_each() -> void:
	tree.paused = false
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	SaveSystem.delete_save(SLICE_SAVE)
	SaveSystem.delete_save(SLICE_AUTO)
	await super.after_each()


# --- Boss: phases, Crystal Barrier magic counterplay, shader safety, reset ---

func test_boss_phases_crystal_barrier_magic_shatter_and_no_shader_flag_flip() -> void:
	var player := await spawn_settled_player(Vector3(0, 0.05, 6))
	player.spell_caster.aim_override = Vector3(0, 0, -1)
	var boss := BOSS_SCENE.instantiate() as BossController
	boss.position = Vector3(0, 0.05, -2)
	boss.ai_enabled = false
	world.add_child(boss)
	await ticks(5)

	var body_mat := boss.body_mesh.material_override as StandardMaterial3D
	var flags_seen := {body_mat.emission_enabled: true}

	# Push boss below 65% HP (260 -> <= 169) with physical damage -> triggers Phase 2 + Crystal Barrier.
	boss.hurtbox.receive_hit(make_attack(100.0), player, Vector3.FORWARD)
	await ticks(3)
	flags_seen[body_mat.emission_enabled] = true
	check_eq(boss.phase, 2, "entered Phase 2 at <= 65% HP")
	check(boss.crystal_shield_active, "Crystal Barrier raised in Phase 2")
	check(boss.shield_visual.visible, "shield visual shown")

	# Physical damage is heavily reduced (75% resistance) while Crystal Barrier is active.
	var hp_before_melee := boss.health.current
	boss.hurtbox.receive_hit(make_attack(40.0), player, Vector3.FORWARD)
	var melee_dmg := hp_before_melee - boss.health.current
	check_near(melee_dmg, 10.0, 1.0, "Crystal Barrier reduces 40 physical damage to ~10 (got %.1f)" % melee_dmg)
	check(boss.crystal_shield_active, "physical hit does NOT break Crystal Barrier")

	# Hitting with Frost Bolt (magic) shatters the Crystal Barrier and staggers the boss!
	player.input.press_combat(PlayerInput.SPELL_ACTIONS[0])
	await ticks(40)
	flags_seen[body_mat.emission_enabled] = true
	check(not boss.crystal_shield_active, "Frost Bolt shattered Crystal Barrier")
	check(not boss.shield_visual.visible, "shield visual hidden after break")
	check_eq(boss.action_state, BossController.ActionState.STAGGER, "boss staggered after barrier shatter")

	# Push boss into Phase 3 (<= 30% HP = 78) and verify faster speed & reset_boss().
	boss.status.clear()
	boss.hurtbox.receive_hit(make_attack(90.0), player, Vector3.FORWARD)
	await ticks(3)
	flags_seen[body_mat.emission_enabled] = true
	check_eq(boss.phase, 3, "entered Phase 3 at <= 30% HP")
	check_near(boss.get_move_speed(), boss.definition.move_speed * boss.definition.phase3_speed_multiplier, 0.05,
			"Phase 3 speed scales by phase3_speed_multiplier (%.2f)" % boss.get_move_speed())

	boss.reset_boss()
	await ticks(3)
	flags_seen[body_mat.emission_enabled] = true
	check_eq(boss.phase, 1, "reset_boss restores Phase 1")
	check(not boss.crystal_shield_active, "reset_boss clears Crystal Barrier")
	check_near(boss.health.current, boss.health.max_health, 0.001, "reset_boss restores full HP")
	check_eq(flags_seen.size(), 1, "boss never flipped emission_enabled at runtime")


# --- Equipment bonus & consumables ---

func test_equipped_weapon_increases_melee_damage_and_potions_restore_only_when_needed() -> void:
	var player := await spawn_settled_player(Vector3(0, 0.05, 0))
	if player.saber_kit != null:
		player.saber_kit.auto_extra_attack = false
	var inv := InventorySystem.new()
	inv.load_default_items()
	world.add_child(inv)
	player.inventory = inv

	var dummy := spawn_dummy(Vector3(0, 0, -1.6))
	player.input.press_combat(&"attack_light")
	await ticks(20)
	var base_dmg := 100.0 - dummy_health(dummy).current
	check(base_dmg >= 10.0, "baseline light hit landed (%.1f)" % base_dmg)

	inv.add_item(&"warden_blade", 1)
	check(inv.equip_item(&"warden_blade"), "equipped Warden's Blade")
	dummy_health(dummy).reset()
	await ticks(35) # clear combo back to hit 1
	player.input.press_combat(&"attack_light")
	await ticks(20)
	var boosted_dmg := 100.0 - dummy_health(dummy).current
	check_near(boosted_dmg, base_dmg + 8.0, 0.5, "Warden's Blade adds +8 melee damage (%.1f vs %.1f)" % [boosted_dmg, base_dmg])

	# Potions refuse to waste when full, work when missing HP/Mana.
	inv.add_item(&"health_potion", 2)
	inv.add_item(&"mana_potion", 2)
	check(not inv.use_item(&"health_potion", player), "does not waste Health Potion at full HP")
	check(not inv.use_item(&"mana_potion", player), "does not waste Mana Potion at full Mana")
	player.health.apply_damage(50.0)
	player.mana.spend(60.0)
	check(inv.use_item(&"health_potion", player), "Health Potion heals damaged player")
	check_near(player.health.current, 95.0, 0.1, "healed +45 HP")
	check_eq(inv.get_count(&"health_potion"), 1, "consumed 1 Health Potion")
	check(inv.use_item(&"mana_potion", player), "Mana Potion restores spent mana")
	check_near(player.mana.current, 90.0, 0.1, "restored +50 Mana")
	check_eq(inv.get_count(&"mana_potion"), 1, "consumed 1 Mana Potion")


# --- Full End-to-End Vertical Slice Loop + Save/Load + Continue ---

func _boot_main() -> MainGame:
	var main := MAIN_SCENE.instantiate() as MainGame
	main.save_path = SLICE_SAVE
	main.autosave_path = SLICE_AUTO
	main.load_settings_on_ready = false
	(main.get_node("Player/CameraRig") as CameraRig).capture_mouse_on_ready = false
	(main.get_node("Player/PlayerInput") as PlayerInput).scripted = true
	tree.root.add_child(main)
	return main


func test_full_eldoria_vertical_slice_quest_dungeon_boss_save_load_and_turn_in() -> void:
	var main := _boot_main()
	await ticks(20)
	check_eq(main.current_zone_id, &"eldoria", "boots into Eldoria")
	check(main.player.is_on_floor(), "player settled on Eldoria square")

	# 1. Accept main quest from Elder Rowan via real DialogueRunner.
	var rowan := main.zone_container.get_child(0).get_node("ElderRowan") as NpcInteractable
	check(rowan != null, "Elder Rowan present in Eldoria Village")
	var runner := DialogueRunner.new()
	check(runner.load_dialogue(rowan.dialogue_path), "Rowan dialogue loads")
	runner.bind_context(main.world_state, main.quests, main.inventory)
	var step := runner.start()
	runner.choose(step["choices"][1]) # accept eldoria_shards
	check_eq(main.quests.get_state(&"eldoria_shards"), QuestSystem.QuestState.ACTIVE, "accepted main quest")
	check((main.hud.get_node("QuestTracker") as Control).visible, "HUD QuestTracker visible")

	# 2. Open Village Supply Chest and verify one-time loot.
	var village_chest := main.zone_container.get_child(0).get_node("VillageSupplyChest") as LootChest
	village_chest.interact(main.player)
	await ticks(3)
	check_eq(main.inventory.get_count(&"health_potion"), 1, "got Health Potion from Village Chest")
	check_eq(main.inventory.get_count(&"mana_potion"), 1, "got Mana Potion from Village Chest")
	check(main.world_state.has_flag("chest_village_supply"), "chest world flag persisted")
	check(not village_chest.can_interact(main.player), "chest cannot be opened twice")

	# 3. Kill a Woods enemy -> spawns LootPickup -> collect into inventory.
	var beasts := tree.get_nodes_in_group(&"enemies")
	check_eq(beasts.size(), 3, "3 Corrupted Beasts spawned in Whispering Woods")
	if not beasts.is_empty():
		var first_beast := beasts[0] as EnemyController
		first_beast.hurtbox.receive_hit(make_attack(999.0), main.player, Vector3.FORWARD)
		await ticks(5)
		var drop: LootPickup = null
		for child in main.zone_container.get_child(0).get_children():
			if child is LootPickup and (child as LootPickup).item_id == &"corrupted_fang":
				drop = child as LootPickup
				break
		check(drop != null, "defeated beast dropped Corrupted Fang pickup")
		if drop != null:
			drop.interact(main.player)
			await ticks(2)
			check_eq(main.inventory.get_count(&"corrupted_fang"), 1, "collected Corrupted Fang")

	# 4. Enter Sunken Vault via ZonePortal -> updates enter_vault objective.
	var portal := main.zone_container.get_child(0).get_node("VaultEntrance/SunkenVaultPortal") as ZonePortal
	portal.interact(main.player)
	await ticks(10)
	check_eq(main.current_zone_id, &"eldoria_vault", "transitioned to Sunken Vault")
	check_eq(main.quests.get_objective_progress(&"eldoria_shards", &"enter_vault"), 1, "enter_vault objective done")

	# 5. Burn the Vault Barricade with Flame Burst -> sets barrier_vault_passage flag.
	var vault := main.zone_container.get_child(0)
	var barrier := vault.get_node("VaultBarricade") as BurnableBarrier
	main.player.teleport_to(Transform3D(Basis.IDENTITY, Vector3(0, 0.05, -24.5)))
	main.player.spell_caster.aim_override = Vector3(0, 0, -1)
	await ticks(12)
	main.player.input.press_combat(PlayerInput.SPELL_ACTIONS[1]) # Flame Burst
	await ticks(110)
	check(main.world_state.has_flag("barrier_vault_passage"), "burned Vault Barricade flag persisted")
	check(not is_instance_valid(barrier), "Vault Barricade burned away")

	# 6. Rest at Pre-Boss Sanctum Waystone -> restores HP/Mana and autosaves.
	main.player.health.apply_damage(40.0)
	var waystone := vault.get_node("SanctumWaystone") as Waystone
	waystone.interact(main.player)
	await ticks(3)
	check_near(main.player.health.current, main.player.health.max_health, 0.1, "Waystone restored HP")
	check(SaveSystem.has_save(SLICE_AUTO), "Waystone triggered autosave")

	# 7. Defeat The Fractured Warden -> unlocks Sanctum Return Portal & updates quest.
	var boss := vault.get_node("FracturedWarden") as BossController
	boss.hurtbox.receive_hit(make_attack(999.0), main.player, Vector3.FORWARD)
	await ticks(5)
	check(main.world_state.has_flag("boss_warden_defeated"), "boss defeated flag set")
	check(main.quests.is_ready_to_turn_in(&"eldoria_shards"), "main quest ready to turn in")

	# 8. Open Sanctum Relic Chest -> receive Origin Shard.
	var relic_chest := vault.get_node("SanctumRelicChest") as LootChest
	relic_chest.interact(main.player)
	await ticks(3)
	check(main.inventory.has_item(&"origin_shard_eldoria", 1), "claimed Eldoria Origin Shard")

	# 9. Save to manual slot, destroy session, boot fresh MainGame, and LOAD!
	check_eq(main.save_game(SLICE_SAVE), OK, "manual save succeeded")
	main.queue_free()
	await ticks(5)

	var reloaded := _boot_main()
	await ticks(15)
	check(reloaded.load_game(SLICE_SAVE), "loaded saved game into fresh MainGame")
	await ticks(15)
	check_eq(reloaded.current_zone_id, &"eldoria_vault", "restored zone: eldoria_vault")
	check(reloaded.inventory.has_item(&"origin_shard_eldoria", 1), "restored Origin Shard")
	check(reloaded.quests.is_ready_to_turn_in(&"eldoria_shards"), "restored quest state")
	var reloaded_vault := reloaded.zone_container.get_child(0)
	check(reloaded_vault.get_node_or_null(^"VaultBarricade") == null, "burned barricade stayed gone after load")
	check(reloaded_vault.get_node_or_null(^"FracturedWarden") == null, "defeated boss did not respawn after load")
	var reloaded_relic := reloaded_vault.get_node("SanctumRelicChest") as LootChest
	check(reloaded_relic.is_opened, "opened relic chest stayed open after load")

	# 10. Take unsealed Sanctum Return Portal back to Eldoria Village & turn in quest!
	var ret_portal := reloaded_vault.get_node("SanctumReturnPortal") as ZonePortal
	ret_portal.interact(reloaded.player)
	await ticks(10)
	check_eq(reloaded.current_zone_id, &"eldoria", "returned to Eldoria Village")
	check_eq(reloaded.quests.get_npc_marker(&"elder_rowan"), "?", "Rowan shows '?' turn-in marker")
	var turnin_runner := DialogueRunner.new()
	turnin_runner.load_dialogue("res://data/dialogue/elder_rowan.json")
	turnin_runner.bind_context(reloaded.world_state, reloaded.quests, reloaded.inventory)
	var t_step := turnin_runner.start()
	check_eq(t_step["id"], "turn_in", "Rowan offers turn-in dialogue")
	turnin_runner.choose(t_step["choices"][0])
	check_eq(reloaded.quests.get_state(&"eldoria_shards"), QuestSystem.QuestState.COMPLETED, "vertical slice quest completed")
	check(reloaded.inventory.has_item(&"warden_blade", 1), "earned Warden's Blade reward")

	reloaded.queue_free()
	await tree.process_frame


# --- UI Menus & Focus Check ---

func test_modal_menus_open_focus_and_pause_cleanly() -> void:
	var main := _boot_main()
	await ticks(15)

	main.menus.open_inventory()
	await ticks(2)
	check(tree.paused, "Inventory pauses the game")
	check(main.menus.inventory_panel.visible, "Inventory panel visible")
	check(main.get_viewport().gui_get_focus_owner() != null, "Inventory focuses a control for keyboard/gamepad")

	main.menus.open_journal()
	await ticks(2)
	check(not main.menus.inventory_panel.visible and main.menus.journal_panel.visible, "Journal replaces Inventory")
	check(main.get_viewport().gui_get_focus_owner() != null, "Journal focuses a control")

	main.menus.open_pause()
	await ticks(2)
	check(main.menus.pause_menu.visible, "PauseMenu visible")
	check(main.get_viewport().gui_get_focus_owner() != null, "PauseMenu focuses Resume button")

	main.menus.close_all()
	await ticks(2)
	check(not tree.paused, "closing menus unpauses game")
	check(not main.menus.is_any_open(), "all menus closed")

	main.queue_free()
	await tree.process_frame


# --- Phase 4 review regression tests -----------------------------------------

func test_loading_a_save_while_dead_fully_revives_player_and_clears_death_ui() -> void:
	var main := _boot_main()
	await ticks(15)
	check_eq(main.save_game(SLICE_SAVE), OK, "saved healthy player")
	main.player.hurtbox.receive_hit(make_attack(500.0), spawn_dummy(Vector3(0, 0, 5)), Vector3.BACK)
	await ticks(3)
	check(main.player.is_dead(), "player is dead before load")
	check((main.hud.get_node("DeathLabel") as Label).visible, "DeathLabel shown")
	check(main.save_game(SLICE_SAVE) != OK, "saving while dead is refused")

	check(main.load_game(SLICE_SAVE), "loading save while dead succeeds")
	await ticks(10)
	check(not main.player.is_dead(), "player is alive after loading save (no zombie state)")
	check(main.player.mana.regen_enabled, "mana regen re-enabled after load")
	check(not (main.hud.get_node("DeathLabel") as Label).visible, "DeathLabel hidden after load")
	# Prove the loaded player can actually take damage and heal again.
	var hp_before := main.player.health.current
	main.player.health.apply_damage(10.0)
	check_near(main.player.health.current, hp_before - 10.0, 0.01, "loaded player can take damage normally")
	main.queue_free()
	await tree.process_frame


func test_out_of_order_boss_defeat_does_not_soft_lock_main_quest() -> void:
	var main := _boot_main()
	await ticks(15)
	# Walk straight into Sunken Vault and kill the boss BEFORE ever talking to Elder Rowan!
	main.load_zone(&"eldoria_vault", &"default", false)
	await ticks(5)
	var boss := main.zone_container.get_child(0).get_node("FracturedWarden") as BossController
	boss.hurtbox.receive_hit(make_attack(999.0), main.player, Vector3.FORWARD)
	await ticks(5)
	check(main.world_state.has_flag("boss_warden_defeated"), "boss flag set out of order")
	main.load_zone(&"eldoria", &"village_return", false)
	await ticks(5)

	# Now accept eldoria_shards from Rowan: already-completed objectives must reconcile!
	check(main.quests.start_quest(&"eldoria_shards", main.inventory, main.world_state), "accepted quest after boss kill")
	check(main.quests.is_ready_to_turn_in(&"eldoria_shards"), "retroactively ready to turn in (no soft-lock)")
	check(main.quests.complete_quest(&"eldoria_shards", main.inventory), "can turn in and earn reward")
	check(main.inventory.has_item(&"warden_blade", 1), "Warden's Blade earned")
	main.queue_free()
	await tree.process_frame


func test_checkpoint_retry_works_after_save_load_and_across_zones() -> void:
	var main := _boot_main()
	await ticks(15)
	main.load_zone(&"eldoria_vault", &"default", false)
	await ticks(5)
	var vault := main.zone_container.get_child(0)
	var waystone := vault.get_node("SanctumWaystone") as Waystone
	waystone.interact(main.player)
	await ticks(2)
	var expected_cp := main.checkpoint_position

	# Move deep into the boss arena, save, reload into a fresh session, die, and retry.
	main.player.teleport_to(Transform3D(Basis.IDENTITY, Vector3(0, 0.05, -52.0)))
	await ticks(5)
	check_eq(main.save_game(SLICE_SAVE), OK, "saved in boss arena")
	main.queue_free()
	await ticks(5)

	var reloaded := _boot_main()
	await ticks(15)
	check(reloaded.load_game(SLICE_SAVE), "loaded save")
	await ticks(5)
	reloaded.player.hurtbox.receive_hit(make_attack(500.0), spawn_dummy(Vector3(0, 0, -50)), Vector3.BACK)
	await ticks(3)
	reloaded.retry_from_checkpoint()
	await ticks(10)
	check(not reloaded.player.is_dead(), "revived on retry")
	check(reloaded.player.global_position.distance_to(expected_cp) < 0.6,
			"retried at SanctumWaystone checkpoint (got %s, expected %s)" % [reloaded.player.global_position, expected_cp])

	# Cross-zone checkpoint test: set checkpoint in eldoria while standing in eldoria_vault.
	reloaded.checkpoint_zone_id = &"eldoria"
	reloaded.checkpoint_position = Vector3(-7.0, 0.05, 7.3)
	reloaded.player.hurtbox.receive_hit(make_attack(500.0), spawn_dummy(Vector3(0, 0, -33)), Vector3.BACK)
	await ticks(3)
	reloaded.retry_from_checkpoint()
	await ticks(10)
	check_eq(reloaded.current_zone_id, &"eldoria", "cross-zone retry returned to checkpoint zone")
	check(reloaded.player.global_position.distance_to(Vector3(-7.0, 0.05, 7.3)) < 0.6,
			"cross-zone retry placed player at eldoria checkpoint")
	reloaded.queue_free()
	await tree.process_frame


func test_vault_exit_portal_keeps_player_root_unrotated_so_facing_and_melee_stay_correct() -> void:
	var main := _boot_main()
	await ticks(15)
	main.load_zone(&"eldoria", &"from_vault", false)
	await ticks(10)
	check_near(main.player.rotation.y, 0.0, 0.001, "Player root stays unrotated on 180-deg spawn")
	# Model faces +Z (away from vault door) and camera yaw matches +Z (~PI).
	var facing := main.player.get_facing_direction()
	check(facing.z > 0.9, "model faces +Z after exiting vault (got %s)" % facing)
	var dummy_ahead := spawn_dummy(main.player.global_position + Vector3(0, 0, 1.5))
	main.player.input.press_combat(&"attack_light")
	await ticks(20)
	check(dummy_health(dummy_ahead).current < 100.0, "melee swing hits in front (+Z), not behind the back")
	main.queue_free()
	await tree.process_frame


func test_boss_shockwave_is_blocked_by_solid_wall_and_respects_dodge_iframes() -> void:
	# Wall in PlayerTestCase sits at z = -15.5..-14.5.
	var player := await spawn_settled_player(Vector3(0, 0.05, -13.5))
	var boss := BOSS_SCENE.instantiate() as BossController
	boss.position = Vector3(0, 0.05, -16.5) # 3 m away, within 4.8 m radius, but across solid wall!
	boss.ai_enabled = false
	world.add_child(boss)
	await ticks(5)
	boss.target = player
	boss._trigger_shockwave_damage()
	check_near(player.health.current, 100.0, 0.001, "solid wall blocks boss shockwave")

	# Move player to the same side as the boss: shockwave hits when vulnerable, misses during i-frames.
	player.teleport_to(Transform3D(Basis.IDENTITY, Vector3(0, 0.05, -19.5)))
	await ticks(5)
	player.health.set_invulnerable(&"dodge", true)
	boss._trigger_shockwave_damage()
	check_near(player.health.current, 100.0, 0.001, "dodge i-frames absorb boss shockwave")
	player.health.set_invulnerable(&"dodge", false)
	boss._trigger_shockwave_damage()
	check(player.health.current < 100.0, "unobstructed shockwave damages vulnerable player")


func test_woods_barricade_seals_alcove_and_inventory_focus_survives_reopen() -> void:
	var main := _boot_main()
	await ticks(15)
	# Try walking around WoodsBarricade at x = 15.2, z = -23.0 (near SouthWall) -> must be blocked!
	main.player.teleport_to(Transform3D(Basis.IDENTITY, Vector3(13.0, 0.05, -23.1)))
	await ticks(5)
	main.player.input.move_vector = Vector2(1, 0) # walk +X toward alcove gap
	await ticks(80)
	check(main.player.global_position.x < 15.2,
			"cannot slip around WoodsBarricade into EasternBrushAlcove (x %.2f)" % main.player.global_position.x)
	main.player.input.move_vector = Vector2.ZERO

	# Re-opening InventoryPanel twice and clicking Use must keep keyboard/gamepad focus valid.
	main.inventory.add_item(&"health_potion", 2)
	main.player.health.apply_damage(30.0)
	main.menus.open_inventory()
	await ticks(2)
	main.menus.close_all()
	await ticks(2)
	main.menus.open_inventory()
	await ticks(3)
	var focused := main.get_viewport().gui_get_focus_owner()
	check(focused != null and not focused.is_queued_for_deletion(),
			"InventoryPanel focuses a live button on second open")
	main.menus.close_all()
	main.queue_free()
	await tree.process_frame
