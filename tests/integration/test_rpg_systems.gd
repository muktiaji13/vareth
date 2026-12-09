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

	# 3. Accept fate_of_the_shard from Elder Rowan, then side with Kael (Free Arcanists branch)!
	var rowan_dlg := DialogueRunner.new()
	check(rowan_dlg.load_dialogue("res://data/dialogue/elder_rowan.json"), "Rowan dialogue loads")
	rowan_dlg.bind_context(main.world_state, main.quests, main.inventory)
	var step := rowan_dlg.start()
	check_eq(step["id"], "after", "Rowan offers Fate of the Shard from 'after'")
	rowan_dlg.choose(step["choices"][0]) # accept fate_of_the_shard
	check_eq(main.quests.get_state(&"fate_of_the_shard"), QuestSystem.QuestState.ACTIVE, "Fate of the Shard active")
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
	check(main.inventory.has_item(&"aether_catalyst", 1), "earned Aether Catalyst branch reward")
	check(not main.inventory.has_item(&"warden_aegis", 1), "did not receive alternate branch reward")
	check(main.inventory.equip_item(&"aether_catalyst"), "equipped Aether Catalyst")

	# Elder Rowan now reacts to the Arcanists choice!
	var r_react := rowan_dlg.start()
	check_eq(r_react["id"], "chose_arcanists", "Rowan reacts to player siding with Free Arcanists")

	# 4. Save v2, destroy MainGame, boot fresh MainGame, Load -> verify ALL RPG progression & quests!
	var saved_lv := main.progression.level
	var saved_xp := main.progression.xp
	var saved_max_hp := main.player.health.max_health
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
	check_eq(reloaded.quests.get_completed_branch(&"fate_of_the_shard"), "arcanists", "restored branching quest choice")
	check_eq(str(reloaded.world_state.get_flag("faction_choice", "")), "arcanists", "restored faction flag")

	# CharacterPanel opens, focuses a live button, and closes cleanly.
	reloaded.menus.open_character()
	await ticks(2)
	check(reloaded.menus.character_panel.visible, "CharacterPanel opens")
	check(reloaded.get_viewport().gui_get_focus_owner() != null, "CharacterPanel focuses a control")
	reloaded.menus.close_all()
	reloaded.queue_free()
	await tree.process_frame
