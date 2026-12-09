extends EnemyTestCase
## Phase 5 integration tests: attributes & skills affecting live combat/magic/movement/armor,
## no free-heal on gear swap, Eldoria Forge crafting, branching faction quest (Restoration vs
## Free Arcanists), and v2 Save/Load persistence of progression & branching quest state.

const MAIN_SCENE := preload("res://scenes/boot/main.tscn")
const RPG_SAVE := "user://vareth_rpg_test_save.json"
const RPG_AUTO := "user://vareth_rpg_test_auto.json"


func after_each() -> void:
	tree.paused = false
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	SaveSystem.delete_save(RPG_SAVE)
	SaveSystem.delete_save(RPG_AUTO)
	await super.after_each()


func _boot_main() -> MainGame:
	var main := MAIN_SCENE.instantiate() as MainGame
	main.save_path = RPG_SAVE
	main.autosave_path = RPG_AUTO
	main.autosave_enabled = false
	main.load_settings_on_ready = false
	(main.get_node("Player/CameraRig") as CameraRig).capture_mouse_on_ready = false
	(main.get_node("Player/PlayerInput") as PlayerInput).scripted = true
	tree.root.add_child(main)
	return main


func test_attributes_skills_and_equipment_affect_live_combat_spells_armor_and_no_free_heal() -> void:
	var player := await spawn_settled_player(Vector3(0, 0.05, 0))
	player.spell_caster.aim_override = Vector3(0, 0, -1)
	var inv := InventorySystem.new()
	inv.load_default_items()
	var prog := ProgressionSystem.new()
	prog.load_defaults()
	world.add_child(inv)
	world.add_child(prog)
	player.inventory = inv
	player.progression = prog
	player.refresh_rpg_stats()

	# Baseline Frost Bolt (14 dmg, 12 mana) and physical incoming hit (20 dmg, 0 armor).
	var dummy := spawn_dummy(Vector3(0, 0, -6))
	player.input.press_combat(PlayerInput.SPELL_ACTIONS[0])
	await ticks(40)
	check_near(dummy_health(dummy).current, 86.0, 0.01, "baseline Frost Bolt deals 14 dmg")
	check_near(player.mana.current, 88.0, 0.01, "baseline Frost Bolt costs 12 mana")

	# Level up -> invest Intelligence (+1.5 spell dmg, +10 mana) + Arcane Flow (-15% mana cost)
	# + Elemental Surge (+20% spell dmg) + equip Aether Catalyst (+7 spell dmg, +25 mana).
	prog.add_xp(400) # reaches Level 3: 6 attr pts, 2 skill pts
	prog.spend_attribute(&"intelligence")
	prog.spend_attribute(&"intelligence") # +3 spell dmg, +20 mana
	prog.unlock_skill(&"arcane_flow")
	prog.unlock_skill(&"elemental_surge")
	inv.add_item(&"aether_catalyst", 1)
	inv.equip_item(&"aether_catalyst") # +7 spell dmg, +25 mana
	player.refresh_rpg_stats()
	player.mana.refill()
	player.spell_caster.reset_cooldowns()
	dummy_health(dummy).reset()

	var mana_before := player.mana.current
	check_near(mana_before, 145.0, 0.1, "Max Mana grew to 145 (100 + 20 INT + 25 Catalyst)")
	player.input.press_combat(PlayerInput.SPELL_ACTIONS[0])
	await ticks(40)
	# (14 + 3 + 7) * 1.2 = 28.8 -> rounded 29 dmg! Mana cost 12 * 0.85 = 10.2!
	var spell_dmg := 100.0 - dummy_health(dummy).current
	check_near(spell_dmg, 29.0, 0.5, "scaled Frost Bolt deals 29 dmg (got %.1f)" % spell_dmg)
	check_near(mana_before - player.mana.current, 10.2, 0.2, "Arcane Flow reduced Frost Bolt cost to 10.2 mana")

	# Equipping armor while damaged must NOT give a free heal, and armor reduces incoming damage.
	player.health.apply_damage(40.0) # 60 / 100
	var hp_damaged := player.health.current
	inv.add_item(&"warden_aegis", 1)
	inv.equip_item(&"warden_aegis") # +5 armor, +45 max HP
	player.refresh_rpg_stats()
	check_near(player.health.max_health, 145.0, 0.1, "Warden's Aegis raised max HP to 145")
	check_near(player.health.current, hp_damaged, 0.1, "equipping armor did NOT free-heal damaged HP")
	player.hurtbox.receive_hit(make_attack(20.0), dummy, Vector3.BACK)
	check_near(hp_damaged - player.health.current, 15.0, 0.1, "5 armor reduced 20 incoming hit to 15")


func test_branching_faction_quest_forge_crafting_and_v2_save_load_persistence() -> void:
	var main := _boot_main()
	await ticks(15)

	# 1. Verify EldoriaForge exists and can craft Frontier Mail from looted materials.
	var forge := main.zone_container.get_child(0).get_node_or_null(^"EldoriaForge") as CraftingStation
	check(forge != null, "EldoriaForge present in Eldoria Village")
	main.inventory.add_item(&"corrupted_fang", 2)
	main.inventory.add_item(&"moonleaf_herb", 1)
	forge.interact(main.player)
	await ticks(2)
	check(main.menus.crafting_panel.visible, "interacting with Forge opens CraftingPanel")
	main.menus.close_all()
	var mail_recipe: CraftingRecipe = null
	for r in main.crafting.get_recipes():
		if r.id == &"craft_frontier_mail":
			mail_recipe = r
	check(main.crafting.craft(mail_recipe, main.inventory), "crafted Frontier Mail")
	check(main.inventory.equip_item(&"frontier_mail"), "equipped Frontier Mail")

	# 2. Complete eldoria_shards -> unlocks fate_of_the_shard & grants 160 XP (Level 2!).
	check_eq(main.quests.get_state(&"fate_of_the_shard"), QuestSystem.QuestState.LOCKED, "branching quest starts LOCKED")
	main.quests.start_quest(&"eldoria_shards", main.inventory, main.world_state)
	main.quests.notify_zone_entered(&"eldoria_vault")
	main.quests.notify_boss_defeated(&"fractured_warden")
	main.quests.complete_quest(&"eldoria_shards", main.inventory)
	check_eq(main.quests.get_state(&"fate_of_the_shard"), QuestSystem.QuestState.AVAILABLE,
			"completing eldoria_shards unlocks fate_of_the_shard")
	check(main.progression.level >= 2, "quest XP leveled player up (Lv %d)" % main.progression.level)
	check(main.progression.attribute_points >= 3 and main.progression.skill_points >= 1,
			"level up granted attribute and skill points")

	# Spend points & unlock a skill.
	check(main.progression.spend_attribute(&"strength"), "spent 1 Strength")
	check(main.progression.unlock_skill(&"keen_edge"), "unlocked Keen Edge")

	# 3. Accept fate_of_the_shard from Elder Rowan; without origin_shard_eldoria it must NOT be turn-in ready!
	var rowan_dlg := DialogueRunner.new()
	check(rowan_dlg.load_dialogue("res://data/dialogue/elder_rowan.json"), "Rowan dialogue loads")
	rowan_dlg.bind_context(main.world_state, main.quests, main.inventory)
	var step := rowan_dlg.start()
	check_eq(step["id"], "after", "Rowan offers Fate of the Shard from 'after'")
	rowan_dlg.choose(step["choices"][0]) # accept fate_of_the_shard
	check_eq(main.quests.get_state(&"fate_of_the_shard"), QuestSystem.QuestState.ACTIVE, "Fate of the Shard active")
	check(not main.quests.is_ready_to_turn_in(&"fate_of_the_shard"),
			"Fate of the Shard is NOT ready to turn in without Origin Shard")
	var need_step := rowan_dlg.start()
	check_eq(need_step["id"], "shard_need_item", "Rowan reminds player to bring Origin Shard when missing")

	# Acquire the Origin Shard (normally looted from the Fractured Warden) -> both NPCs offer turn-in!
	main.inventory.add_item(&"origin_shard_eldoria", 1)
	await ticks(2)
	check(main.quests.is_ready_to_turn_in(&"fate_of_the_shard"), "ready to turn in with Origin Shard")
	check_eq(main.quests.get_npc_marker(&"elder_rowan"), "?", "Rowan shows '?' for Restoration branch")
	check_eq(main.quests.get_npc_marker(&"kael_apothecary"), "?", "Kael shows '?' for Arcanists branch")

	var kael_dlg := DialogueRunner.new()
	check(kael_dlg.load_dialogue("res://data/dialogue/kael_apothecary.json"), "Kael dialogue loads")
	kael_dlg.bind_context(main.world_state, main.quests, main.inventory)
	var k_step := kael_dlg.start()
	check_eq(k_step["id"], "shard_decide", "Kael routes to shard_decide branch")
	k_step = kael_dlg.choose(k_step["choices"][0]) # Side with Free Arcanists!
	check_eq(k_step["id"], "chose_arcanists", "Kael reacts to Arcanists choice")
	check_eq(main.quests.get_state(&"fate_of_the_shard"), QuestSystem.QuestState.COMPLETED, "branching quest completed")
	check_eq(main.quests.get_completed_branch(&"fate_of_the_shard"), "arcanists", "recorded arcanists branch")
	check_eq(main.inventory.get_count(&"origin_shard_eldoria"), 0, "Origin Shard consumed on Arcanists turn-in")
	check(main.inventory.has_item(&"aether_catalyst", 1), "earned Aether Catalyst branch reward")
	check(not main.inventory.has_item(&"warden_aegis", 1), "did not receive alternate branch reward")
	check(main.inventory.equip_item(&"aether_catalyst"), "equipped Aether Catalyst")

	# Elder Rowan now reacts to the Arcanists choice!
	var r_react := rowan_dlg.start()
	check_eq(r_react["id"], "chose_arcanists", "Rowan reacts to player siding with Free Arcanists")

	# 4. Save v2 at full elevated HP (>100 from Frontier Mail), destroy MainGame, Load -> verify ALL state!
	main.player.health.reset()
	var saved_lv := main.progression.level
	var saved_xp := main.progression.xp
	var saved_max_hp := main.player.health.max_health
	check(saved_max_hp > 100.0, "Frontier Mail raised max HP above 100 (%.1f)" % saved_max_hp)
	check_eq(main.save_game(RPG_SAVE), OK, "saved v2 RPG state")
	main.queue_free()
	await ticks(5)

	var reloaded := _boot_main()
	await ticks(15)
	check(reloaded.load_game(RPG_SAVE), "loaded v2 save")
	await ticks(10)
	check_eq(reloaded.progression.level, saved_lv, "restored player level")
	check_eq(reloaded.progression.xp, saved_xp, "restored player XP")
	check_eq(int(reloaded.progression.attributes[&"strength"]), 1, "restored Strength attribute")
	check(reloaded.progression.has_skill(&"keen_edge"), "restored unlocked skill Keen Edge")
	check(reloaded.inventory.is_equipped(&"frontier_mail"), "restored equipped Armor slot")
	check(reloaded.inventory.is_equipped(&"aether_catalyst"), "restored equipped Catalyst slot")
	check_near(reloaded.player.health.max_health, saved_max_hp, 0.1, "restored derived Max HP from gear")
	check_near(reloaded.player.health.current, saved_max_hp, 0.1,
			"current HP above 100 preserved on v2 load without premature clamping")
	check_eq(reloaded.quests.get_completed_branch(&"fate_of_the_shard"), "arcanists", "restored branching quest choice")
	check_eq(str(reloaded.world_state.get_flag("faction_choice", "")), "arcanists", "restored faction flag")

	# CharacterPanel opens, focuses a live button, and closes cleanly.
	reloaded.menus.open_character()
	await ticks(2)
	check(reloaded.menus.character_panel.visible, "CharacterPanel opens")
	check(reloaded.get_viewport().gui_get_focus_owner() != null, "CharacterPanel focuses a control")
	reloaded.menus.close_all()

	# Tab (`inventory` action) must close InventoryPanel even when a child button has GUI focus!
	reloaded.menus.open_inventory()
	await ticks(2)
	check(reloaded.menus.inventory_panel.visible, "InventoryPanel opens")
	check(reloaded.get_viewport().gui_get_focus_owner() != null, "InventoryPanel focuses a button")
	var tab_ev := InputEventAction.new()
	tab_ev.action = &"inventory"
	tab_ev.pressed = true
	Input.parse_input_event(tab_ev)
	await ticks(2)
	check(not reloaded.menus.inventory_panel.visible,
			"pressing Tab ('inventory') closes InventoryPanel instead of being eaten by ui_focus_next")

	reloaded.queue_free()
	await tree.process_frame


func test_v1_save_loads_end_to_end_into_main_game_and_restoration_branch_works() -> void:
	# Write a Phase 4 (v1) save file to disk and load it directly via MainGame.load_game().
	var v1_save := {
		"version": 1,
		"zone_id": "eldoria",
		"player": {"pos": [0.0, 0.05, 8.0], "yaw": 0.0, "hp": 80.0, "mana": 75.0},
		"checkpoint": {"zone_id": "eldoria", "pos": [0.0, 0.05, 8.0]},
		"inventory": {
			"items": [
				{"id": "warden_blade", "count": 1},
				{"id": "origin_shard_eldoria", "count": 1},
				{"id": "health_potion", "count": 2},
			],
			"equipped_weapon": "warden_blade",
		},
		"quests": {
			"eldoria_shards": {
				"state": 3,
				"progress": {"enter_vault": 1, "defeat_warden": 1, "return_rowan": 1},
			},
		},
		"world_flags": {"eldoria_saved": true},
	}
	var f := FileAccess.open(RPG_SAVE, FileAccess.WRITE)
	f.store_string(JSON.stringify(v1_save))
	f.close()

	var main := _boot_main()
	await ticks(15)
	check(main.load_game(RPG_SAVE), "MainGame loads and migrates v1 save cleanly")
	await ticks(10)
	check(main.inventory.is_equipped(&"warden_blade"), "v1 equipped_weapon migrated and equipped in MainGame")
	check_near(main.player.get_melee_bonus_damage(), 8.0, 0.01, "migrated Warden's Blade grants +8 melee bonus")
	check_eq(main.quests.get_state(&"fate_of_the_shard"), QuestSystem.QuestState.AVAILABLE,
			"completing eldoria_shards in v1 save unlocks fate_of_the_shard on load")
	check_eq(main.quests.get_npc_marker(&"elder_rowan"), "!", "Elder Rowan offers fate_of_the_shard after v1 load")

	# Play out the Restoration Order branch via Elder Rowan!
	var rowan_dlg := DialogueRunner.new()
	check(rowan_dlg.load_dialogue("res://data/dialogue/elder_rowan.json"), "Rowan dialogue loads")
	rowan_dlg.bind_context(main.world_state, main.quests, main.inventory)
	var step := rowan_dlg.start()
	check_eq(step["id"], "after", "Rowan greets at 'after' post-eldoria_shards")
	rowan_dlg.choose(step["choices"][0]) # accept fate_of_the_shard (Origin Shard already in pack!)
	check(main.quests.is_ready_to_turn_in(&"fate_of_the_shard"),
			"pre-held Origin Shard makes fate_of_the_shard immediately ready")
	step = rowan_dlg.start()
	check_eq(step["id"], "shard_decide", "Rowan routes directly to shard_decide")
	step = rowan_dlg.choose(step["choices"][0]) # OPT_SIDE_RESTORATION
	check_eq(step["id"], "chose_restoration", "Rowan transitions to chose_restoration")
	check_eq(main.quests.get_completed_branch(&"fate_of_the_shard"), "restoration", "recorded restoration branch")
	check_eq(main.inventory.get_count(&"origin_shard_eldoria"), 0, "Origin Shard consumed by Restoration branch")
	check(main.inventory.has_item(&"warden_aegis", 1), "Restoration branch rewarded Warden's Aegis")
	check(not main.inventory.has_item(&"aether_catalyst", 1), "did not receive Arcanists reward")

	# Kael still gives his welcome gift first, then reacts to the Restoration choice!
	var kael_dlg := DialogueRunner.new()
	check(kael_dlg.load_dialogue("res://data/dialogue/kael_apothecary.json"), "Kael dialogue loads")
	kael_dlg.bind_context(main.world_state, main.quests, main.inventory)
	var k_step := kael_dlg.start()
	check_eq(k_step["id"], "intro_gift", "Kael welcome gift still reachable after Restoration choice")
	k_step = kael_dlg.advance()
	k_step = kael_dlg.choose(k_step["choices"][1]) # defer herbs
	k_step = kael_dlg.start()
	check_eq(k_step["id"], "chose_restoration", "Kael reacts to Restoration choice after gift")

	main.queue_free()
	await tree.process_frame


func test_movement_dodge_potion_melee_skills_and_hud_dynamic_mana_cost() -> void:
	var main := _boot_main()
	await ticks(15)
	var player := main.player
	var prog := main.progression
	var inv := main.inventory

	# Baseline values before skills/attributes.
	var base_move_mult := player.get_move_speed_multiplier()
	var base_dodge_cd := player.combat.dodge_cooldown
	var frost_slot: SpellSlotWidget = main.hud._slot_widgets[0]
	check_eq(frost_slot._cost_label.text, "12 mana", "HUD Frost Bolt slot shows baseline '12 mana'")

	# Unlock Swift Stride (+12% speed), Nimble Step (-20% dodge CD), Vital Surge (+25% potion),
	# Arcane Flow (-15% mana cost), Keen Edge (+15% melee) + 2 Strength (+4 melee flat).
	prog.add_xp(5000) # reaches >= Level 7 -> >= 6 skill points
	check(prog.unlock_skill(&"swift_stride"), "unlocked Swift Stride")
	check(prog.unlock_skill(&"nimble_step"), "unlocked Nimble Step")
	check(prog.unlock_skill(&"iron_resolve"), "unlocked Iron Resolve")
	check(prog.unlock_skill(&"vital_surge"), "unlocked Vital Surge")
	check(prog.unlock_skill(&"arcane_flow"), "unlocked Arcane Flow")
	check(prog.unlock_skill(&"keen_edge"), "unlocked Keen Edge")
	prog.spend_attribute(&"strength")
	prog.spend_attribute(&"strength")
	await ticks(3)

	# Verify Swift Stride actually raises live top run velocity!
	check_near(player.get_move_speed_multiplier(), base_move_mult * 1.12, 0.01,
			"Swift Stride raised move_speed_mult by +12%")
	player.input.move_vector = Vector2(0.0, -1.0)
	await ticks(25)
	var live_speed := Vector2(player.velocity.x, player.velocity.z).length()
	player.input.move_vector = Vector2.ZERO
	check(live_speed > player.movement.run_speed * 1.08,
			"Swift Stride raised live run speed above baseline (%.2f > %.2f)" % [live_speed, player.movement.run_speed])
	await ticks(10)

	# Verify Nimble Step actually shortens live dodge cooldown after a dodge finishes!
	check_near(player.get_dodge_cooldown_multiplier(), 0.80, 0.01, "Nimble Step set dodge_cd_mult to 0.80")
	player.input.press_combat(&"dodge")
	await ticks(3)
	# Wait until dodge ends and cooldown starts ticking.
	var saw_cd := 0.0
	for _i in 40:
		await ticks(1)
		if player.dodge_cooldown_left > 0.0:
			saw_cd = player.dodge_cooldown_left
			break
	check(saw_cd > 0.0 and saw_cd <= base_dodge_cd * 0.82,
			"Nimble Step shortened live dodge cooldown (%.2fs vs base %.2fs)" % [saw_cd, base_dodge_cd])

	check_eq(frost_slot._cost_label.text, "10.2 mana",
			"HUD Frost Bolt slot dynamically updated to '10.2 mana' after Arcane Flow")

	# Vital Surge: Health Potion (base 45 HP) heals 56.25 HP!
	player.health.apply_damage(80.0)
	var hp_before := player.health.current
	inv.add_item(&"health_potion", 1)
	check(inv.use_item(&"health_potion", player), "used Health Potion")
	check_near(player.health.current - hp_before, 56.25, 0.1,
			"Vital Surge boosted Health Potion heal from 45 to 56.25 HP")

	# Strength (+4) + Keen Edge (*1.15) on melee DamageSystem calculation: (12 + 4) * 1.15 = 18.4 -> 18.
	var melee_info := DamageSystem.create_info(make_attack(12.0), player, Vector3.FORWARD, 0.0, 0.0,
			player.get_melee_bonus_damage(), player.get_melee_damage_multiplier())
	check_near(melee_info.amount, 18.0, 0.1,
			"Strength + Keen Edge scaled 12 base melee to 18 (got %.1f)" % melee_info.amount)

	main.queue_free()
	await tree.process_frame
