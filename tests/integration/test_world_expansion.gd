extends EnemyTestCase
## Phase 6 integration tests: Eldoria <-> Ashen Valley modular region transitions, terrain safety,
## Stone Construct elemental resistances/vulnerability, mineable ResourceNodes (persistent vs
## renewable), Shattered Quarry Rift World Event, Scout Veyra faction-reactive dialogue & quest,
## and multi-region Save/Load persistence.

const MAIN_SCENE := preload("res://scenes/boot/main.tscn")
const CONSTRUCT_SCENE := preload("res://scenes/enemies/stone_construct.tscn")
const WORLD_SAVE := "user://vareth_world_test_save.json"
const WORLD_AUTO := "user://vareth_world_test_auto.json"


func after_each() -> void:
	tree.paused = false
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	SaveSystem.delete_save(WORLD_SAVE)
	SaveSystem.delete_save(WORLD_AUTO)
	await super.after_each()


func _boot_main() -> MainGame:
	var main := MAIN_SCENE.instantiate() as MainGame
	main.save_path = WORLD_SAVE
	main.autosave_path = WORLD_AUTO
	main.autosave_enabled = false
	main.load_settings_on_ready = false
	(main.get_node("Player/CameraRig") as CameraRig).capture_mouse_on_ready = false
	(main.get_node("Player/PlayerInput") as PlayerInput).scripted = true
	tree.root.add_child(main)
	return main


func test_eldoria_to_ashen_valley_portal_roundtrip_resource_persistence_and_terrain_safety() -> void:
	var main := _boot_main()
	await ticks(15)

	# 1. Travel from Eldoria to Ashen Valley via the western AshenValleyPortal.
	var eldoria_root := main.zone_container.get_child(0)
	var pass_portal := eldoria_root.get_node_or_null(^"AshenPassGate/AshenValleyPortal") as ZonePortal
	check(pass_portal != null, "AshenValleyPortal exists in Eldoria")
	pass_portal.interact(main.player)
	await ticks(15)
	check_eq(main.current_zone_id, &"ashen_valley", "portal transitioned to Ashen Valley")
	check(main.player.is_grounded() and main.player.global_position.y > -2.0,
			"player stands safely on Ashen Valley procedural terrain (y = %.2f)" % main.player.global_position.y)
	check(main.encounter.get_alive_count() >= 2,
			"Ashen Valley Encounter spawned Stone Constructs (%d)" % main.encounter.get_alive_count())

	# 2. Mine a persistent vein (AshenIronVein_1) and a renewable quarry vein (AshenIronVein_2).
	var ashen_root := main.zone_container.get_child(0)
	var vein_persist := ashen_root.get_node_or_null(^"AshenIronVein_1") as ResourceNode
	var vein_renew := ashen_root.get_node_or_null(^"AshenIronVein_2") as ResourceNode
	check(vein_persist != null and vein_renew != null, "mineable veins present in Ashen Valley")
	var xp_before := main.progression.xp
	vein_persist.interact(main.player)
	vein_renew.interact(main.player)
	check(vein_persist.is_depleted(), "persistent vein depleted after mining")
	check(not vein_persist.can_interact(), "depleted vein hides HUD interact prompt via can_interact()")
	check_eq(main.inventory.get_count(&"ashen_iron"), 2, "mined 2 Ashen Iron Ore")
	check_eq(main.progression.xp, xp_before + 20, "mining granted 10 XP per vein")
	check(main.world_state.has_flag("ore_ashen_iron_1"), "persistent vein flag recorded")

	# Full-pack guard on ResourceNode: must not deplete vein when stack is full.
	var vein_full := ashen_root.get_node_or_null(^"AshenIronVein_4") as ResourceNode
	main.inventory.add_item(&"ashen_iron", 20) # fills to max_stack (20)
	var full_msg := vein_full.interact(main.player)
	check(not vein_full.is_depleted() and full_msg.contains("Pack full"),
			"full-pack guard refuses mining without depleting vein")

	# Unsealed CrystalMineGate (Phase 8) enters the Crystal Mine dungeon and exits back cleanly.
	var mine_gate := ashen_root.get_node_or_null(^"CrystalMineGate") as ZonePortal
	check(mine_gate != null, "CrystalMineGate present at northern landmark")
	mine_gate.interact(main.player)
	await ticks(10)
	check_eq(main.current_zone_id, &"crystal_mine", "CrystalMineGate transitions into Crystal Mine")
	var mine_root := main.zone_container.get_child(0)
	var mine_exit := mine_root.get_node_or_null(^"MineExitPortal") as ZonePortal
	check(mine_exit != null, "MineExitPortal present inside Crystal Mine")
	mine_exit.interact(main.player)
	await ticks(10)
	check_eq(main.current_zone_id, &"ashen_valley", "MineExitPortal returns cleanly to Ashen Valley")
	ashen_root = main.zone_container.get_child(0)

	# 3. Return to Eldoria via EldoriaReturnPortal and verify Spawn_from_ashen placement.
	var ret_portal := ashen_root.get_node_or_null(^"EldoriaReturnPortal") as ZonePortal
	check(ret_portal != null, "EldoriaReturnPortal present in Ashen Valley")
	ret_portal.interact(main.player)
	await ticks(15)
	check_eq(main.current_zone_id, &"eldoria", "returned cleanly to Eldoria")
	check_near(main.player.global_position.x, -18.0, 0.5, "spawned at Eldoria's Spawn_from_ashen")
	check_near(main.player.global_position.z, -34.0, 0.5, "spawned at Eldoria's western pass Z")

	# 4. Re-enter Ashen Valley: persistent vein stays depleted, renewable vein regrew!
	check(main.load_zone(&"ashen_valley", &"default", false), "re-entered Ashen Valley")
	await ticks(10)
	var ashen_again := main.zone_container.get_child(0)
	var persist_again := ashen_again.get_node_or_null(^"AshenIronVein_1") as ResourceNode
	var renew_again := ashen_again.get_node_or_null(^"AshenIronVein_2") as ResourceNode
	check(persist_again.is_depleted(), "persistent AshenIronVein_1 stayed depleted across region transitions")
	check(not renew_again.is_depleted(), "renewable quarry AshenIronVein_2 regrew on re-entry")

	main.queue_free()
	await tree.process_frame


func test_stone_construct_elemental_resistances_flame_vulnerability_and_xp_reward() -> void:
	var player := await spawn_settled_player(Vector3(0, 0.05, 0))
	var construct := CONSTRUCT_SCENE.instantiate() as EnemyController
	construct.position = Vector3(0, 0.05, -2.5)
	construct.ai_enabled = false
	world.add_child(construct)
	await ticks(5)

	check_eq(construct.enemy_id, &"stone_construct", "construct enemy_id is stone_construct")
	check_eq(construct.drop_item_id, &"origin_crystal", "construct drops origin_crystal")
	check_eq(construct.definition.xp_reward, 60, "construct awards 60 XP")

	# Physical hit (base 20): 20 * (1 - 0.30) - 3 armor = 11 dmg.
	var hp0 := construct.health.current
	construct.hurtbox.receive_hit(make_attack(20.0), player, Vector3.FORWARD)
	var phys_dmg := hp0 - construct.health.current
	check_near(phys_dmg, 11.0, 0.1, "Stone Construct resists physical (30%% + 3 armor -> 11 dmg, got %.1f)" % phys_dmg)

	# Frost Bolt (base 14, frost): 14 * (1 - 0.40) - 3 armor = 5.4 -> 5 dmg.
	var frost := load("res://data/spells/frost_bolt.tres") as SpellDefinition
	var hp1 := construct.health.current
	construct.hurtbox.receive_hit(frost.get_attack(), player, Vector3.FORWARD)
	var frost_dmg := hp1 - construct.health.current
	check_near(frost_dmg, 5.0, 0.5, "Stone Construct resists Frost Bolt (40%% + 3 armor -> 5 dmg, got %.1f)" % frost_dmg)

	# Flame Burst (base 26, flame): 26 * (1 - (-0.35)) - 3 armor = 32.1 -> 32 dmg!
	var flame := load("res://data/spells/flame_burst.tres") as SpellDefinition
	var hp2 := construct.health.current
	construct.hurtbox.receive_hit(flame.get_attack(), player, Vector3.FORWARD)
	var flame_dmg := hp2 - construct.health.current
	check_near(flame_dmg, 32.0, 0.5, "Stone Construct is vulnerable to Flame Burst (+35%% -> 32 dmg, got %.1f)" % flame_dmg)
	check(flame_dmg > frost_dmg * 4.0, "Flame significantly outperforms Frost against Stone Construct")


func test_quarry_rift_world_event_forge_tier2_craft_and_ashen_save_load() -> void:
	var main := _boot_main()
	await ticks(15)
	check(main.load_zone(&"ashen_valley", &"default", false), "loaded Ashen Valley")
	await ticks(10)

	var ashen := main.zone_container.get_child(0)
	var rift := ashen.get_node_or_null(^"QuarryRiftEvent") as WorldEventZone
	check(rift != null, "QuarryRiftEvent present in Shattered Quarry")
	check_eq(rift.state, WorldEventZone.EventState.WAITING, "Rift event starts WAITING")
	check_eq(rift.get_alive_count(), 0, "no event enemies spawned before trigger")

	# Trigger Rift Surge via real player entry into Area3D (exercises deferred body_entered)!
	main.player.teleport_to(Transform3D(Basis.IDENTITY, rift.global_position + Vector3(0.0, 0.2, 6.0)))
	await ticks(6)
	check_eq(rift.state, WorldEventZone.EventState.ACTIVE, "player walking into Rift triggers ACTIVE via body_entered")
	check_eq(rift.get_alive_count(), 2, "Rift Surge spawned 2 Stone Constructs")

	# Player dying & retrying during active World Event must reset Rift cleanly back to WAITING!
	main.player.health.apply_damage(999.0)
	await ticks(3)
	main.retry_from_checkpoint()
	await ticks(6)
	check_eq(rift.state, WorldEventZone.EventState.WAITING, "retry resets active Rift event back to WAITING")
	check_eq(rift.get_alive_count(), 0, "retry clears active Rift wave enemies")

	# Re-trigger and defeat both spawned constructs -> seals Rift, grants XP + 2 Origin Crystals + sets flag!
	check(rift.trigger_event(), "Rift event re-triggers after retry")
	await ticks(3)
	for enemy in rift.get_wave_enemies():
		enemy.health.apply_damage(999.0)
	await ticks(3)
	check_eq(rift.state, WorldEventZone.EventState.COMPLETED, "Rift event COMPLETED after clearing wave")
	check(main.world_state.has_flag("event_ashen_quarry_cleared"), "event completion flag saved to WorldState")
	check_eq(main.inventory.get_count(&"origin_crystal"), 2, "Rift event rewarded 2 Origin Crystals")
	check(main.progression.level >= 2, "Construct + Rift XP leveled player up (Lv %d)" % main.progression.level)

	# Out-of-order check: accepting ashen_quarry_survey AFTER killing 2 Constructs immediately counts them!
	check(main.quests.start_quest(&"ashen_quarry_survey", main.inventory, main.world_state),
			"accepted ashen_quarry_survey after clearing Rift")
	check_eq(main.quests.get_objective_progress(&"ashen_quarry_survey", &"defeat_constructs"), 2,
			"prior Stone Construct kills reconciled via WorldState (no dead-valley soft-lock)")
	main.inventory.add_item(&"ashen_iron", 3)
	await ticks(2)
	check(main.quests.is_ready_to_turn_in(&"ashen_quarry_survey"), "quarry quest ready to turn in")
	var lv_before_turnin := main.progression.level
	var xp_before_turnin := main.progression.xp
	var q_def := main.quests.get_definition(&"ashen_quarry_survey")
	check_eq(q_def.xp_reward, 220, "ashen_quarry_survey xp_reward loaded properly as 220")
	check(main.quests.complete_quest(&"ashen_quarry_survey", main.inventory), "completed quarry quest")
	check(main.progression.level > lv_before_turnin or main.progression.xp > xp_before_turnin,
			"completing ashen_quarry_survey actually awarded quest XP")

	# Craft Tier-2 Ashen Greatsword at AshenFieldForge!
	main.inventory.add_item(&"ashen_iron", 3)
	var forge := ashen.get_node_or_null(^"AshenFieldForge") as CraftingStation
	check(forge != null, "AshenFieldForge present at Warden's Overlook")
	var gs_recipe: CraftingRecipe = null
	for r in main.crafting.get_recipes():
		if r.id == &"craft_ashen_greatsword":
			gs_recipe = r
	check(gs_recipe != null and main.crafting.craft(gs_recipe, main.inventory), "crafted Tier-2 Ashen Greatsword")
	check(main.inventory.equip_item(&"ashen_greatsword"), "equipped Ashen Greatsword")

	# Save v2 inside Ashen Valley -> destroy -> fresh boot -> Load -> everything restored!
	check_eq(main.save_game(WORLD_SAVE), OK, "saved inside Ashen Valley")
	main.queue_free()
	await ticks(5)

	var reloaded := _boot_main()
	await ticks(15)
	check(reloaded.load_game(WORLD_SAVE), "loaded Ashen Valley save")
	await ticks(10)
	check_eq(reloaded.current_zone_id, &"ashen_valley", "restored directly into Ashen Valley")
	check(reloaded.inventory.is_equipped(&"ashen_greatsword"), "restored equipped Ashen Greatsword")
	var rift_after := reloaded.zone_container.get_child(0).get_node_or_null(^"QuarryRiftEvent") as WorldEventZone
	check_eq(rift_after.state, WorldEventZone.EventState.COMPLETED, "Rift event stays COMPLETED after load")

	reloaded.queue_free()
	await tree.process_frame


func test_scout_veyra_faction_reactive_dialogue_and_ashen_quarry_quest() -> void:
	for faction_case in [
		{"flag": "", "expected": "intro_neutral"},
		{"flag": "restoration", "expected": "intro_restoration"},
		{"flag": "arcanists", "expected": "intro_arcanists"},
	]:
		var ws := WorldState.new()
		var inv := InventorySystem.new()
		inv.load_default_items()
		var quests := QuestSystem.new()
		quests.load_default_quests()
		if not String(faction_case["flag"]).is_empty():
			ws.set_flag("faction_choice", faction_case["flag"])
		var dlg := DialogueRunner.new()
		check(dlg.load_dialogue("res://data/dialogue/scout_veyra.json"), "Scout Veyra dialogue loads")
		dlg.bind_context(ws, quests, inv)
		var step := dlg.start()
		check_eq(step["id"], faction_case["expected"],
				"Veyra routes faction='%s' to '%s'" % [faction_case["flag"], faction_case["expected"]])
		if faction_case["flag"] == "arcanists":
			# Complete full Echoes of the Quarry quest flow!
			step = dlg.choose(step["choices"][0]) # accept ashen_quarry_survey
			check_eq(quests.get_state(&"ashen_quarry_survey"), QuestSystem.QuestState.ACTIVE,
					"ashen_quarry_survey accepted")
			inv.add_item(&"ashen_iron", 3)
			quests.sync_inventory(inv)
			quests.notify_enemy_killed(&"stone_construct")
			quests.notify_enemy_killed(&"stone_construct")
			check(quests.is_ready_to_turn_in(&"ashen_quarry_survey"), "quarry quest ready to turn in")
			step = dlg.start()
			check_eq(step["id"], "turn_in", "Veyra routes to turn_in")
			step = dlg.choose(step["choices"][0])
			check_eq(step["id"], "after", "Veyra advances to after")
			check_eq(quests.get_state(&"ashen_quarry_survey"), QuestSystem.QuestState.COMPLETED,
					"ashen_quarry_survey completed")
			check_eq(inv.get_count(&"ashen_iron"), 0, "3 Ashen Iron Ore consumed on turn-in")
			check_eq(inv.get_count(&"origin_crystal"), 2, "rewarded 2 Origin Crystals")
			check(ws.has_flag("ashen_survey_done"), "set ashen_survey_done flag")
		ws.free()
		inv.free()
		quests.free()
