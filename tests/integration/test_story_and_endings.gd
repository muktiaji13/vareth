extends EnemyTestCase
## Phase 8 integration tests: full Crystal Mine dungeon walkthrough (LorePlaques, Frost+Flame
## Gallery Pylon puzzle, Aether Codex alcove, Burnable Sanctum Passage, The Hollow Guardian
## 3-phase boss with Crystal Barrier & shader safety), Veilbound Envoy Lyra quest flow,
## Origin Nexus 4-ending gating (standard 3 vs Hidden Ending: Harmonic Synthesis),
## EndingPanel epilogue + Return to Eldoria, and Save/Load v2 persistence.

const MAIN_SCENE := preload("res://scenes/boot/main.tscn")
const HOLLOW_BOSS_SCENE := preload("res://scenes/bosses/hollow_guardian.tscn")
const STORY_SAVE := "user://vareth_story_test_save.json"
const STORY_AUTO := "user://vareth_story_test_auto.json"


func after_each() -> void:
	tree.paused = false
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	SaveSystem.delete_save(STORY_SAVE)
	SaveSystem.delete_save(STORY_AUTO)
	await super.after_each()


func _boot_main() -> MainGame:
	var main := MAIN_SCENE.instantiate() as MainGame
	main.save_path = STORY_SAVE
	main.autosave_path = STORY_AUTO
	main.autosave_enabled = false
	main.load_settings_on_ready = false
	(main.get_node("Player/CameraRig") as CameraRig).capture_mouse_on_ready = false
	(main.get_node("Player/PlayerInput") as PlayerInput).scripted = true
	tree.root.add_child(main)
	return main


func test_hollow_guardian_boss_phases_crystal_barrier_and_no_shader_flag_flip() -> void:
	var player := await spawn_settled_player(Vector3(0, 0.05, 6))
	player.spell_caster.aim_override = Vector3(0, 0, -1)
	var boss := HOLLOW_BOSS_SCENE.instantiate() as BossController
	boss.position = Vector3(0, 0.05, -2)
	boss.ai_enabled = false
	world.add_child(boss)
	await ticks(5)

	check_eq(boss.get_boss_id(), &"hollow_guardian", "boss_id is hollow_guardian")
	check_near(boss.health.max_health, 340.0, 0.1, "Hollow Guardian starts with 340 HP")
	var body_mat := boss.body_mesh.material_override as StandardMaterial3D
	var flags_seen := {body_mat.emission_enabled: true}

	# Push below 65% HP (340 -> <= 221): enters Phase 2 and raises Crystal Barrier.
	boss.hurtbox.receive_hit(make_attack(130.0), player, Vector3.FORWARD)
	await ticks(3)
	flags_seen[body_mat.emission_enabled] = true
	check_eq(boss.phase, 2, "Hollow Guardian entered Phase 2")
	check(boss.crystal_shield_active, "Crystal Barrier active in Phase 2")

	# Frost Bolt (magic) shatters Crystal Barrier & staggers boss without flipping emission_enabled.
	player.input.press_combat(PlayerInput.SPELL_ACTIONS[0])
	await ticks(40)
	flags_seen[body_mat.emission_enabled] = true
	check(not boss.crystal_shield_active, "magic shattered Hollow Guardian's Crystal Barrier")
	check_eq(boss.action_state, BossController.ActionState.STAGGER, "boss staggered after barrier break")
	check_eq(flags_seen.size(), 1, "emission_enabled flag never toggled at runtime")


func test_crystal_mine_lore_puzzles_boss_four_endings_hidden_gating_and_save_persistence() -> void:
	var main := _boot_main()
	await ticks(15)

	# 1. Travel to Ashen Valley and accept Heart of the Fracture from Veilbound Envoy Lyra.
	check(main.load_zone(&"ashen_valley", &"default", false), "entered Ashen Valley")
	await ticks(10)
	var ashen := main.zone_container.get_child(0)
	var lyra := ashen.get_node_or_null(^"EnvoyLyra") as NpcInteractable
	check(lyra != null, "Veilbound Envoy Lyra stands near Crystal Mine approach")
	var lyra_runner := DialogueRunner.new()
	check(lyra_runner.load_dialogue(lyra.dialogue_path), "Envoy Lyra dialogue loads")
	lyra_runner.bind_context(main.world_state, main.quests, main.inventory)
	var l_step := lyra_runner.start()
	check_eq(l_step["id"], "intro", "Lyra opens with intro before quest acceptance")
	lyra_runner.choose(l_step["choices"][1]) # Accept Heart of the Fracture
	check_eq(main.quests.get_state(&"heart_of_the_fracture"), QuestSystem.QuestState.ACTIVE,
			"Heart of the Fracture accepted")

	# Read Ashen Valley lore plaque once (+25 XP) and confirm second read grants 0 XP.
	var ashen_lore := ashen.get_node_or_null(^"LorePlaque_AshenOath") as LorePlaque
	check(ashen_lore != null, "LorePlaque_AshenOath present in Ashen Valley")
	var xp0 := main.progression.xp
	ashen_lore.interact(main.player)
	check(main.world_state.has_flag("lore_discovered_ashen_oath"), "lore flag set on first read")
	check_eq(main.progression.xp, xp0 + 25, "first lore read granted +25 XP")
	ashen_lore.interact(main.player)
	check_eq(main.progression.xp, xp0 + 25, "second lore read granted 0 duplicate XP")

	# 2. Enter Crystal Mine via CrystalMineGate -> updates enter_crystal_mine objective.
	var gate := ashen.get_node_or_null(^"CrystalMineGate") as ZonePortal
	gate.interact(main.player)
	await ticks(12)
	check_eq(main.current_zone_id, &"crystal_mine", "entered Crystal Mine dungeon")
	check(main.player.is_grounded(), "player grounded inside Crystal Mine")
	check_eq(main.quests.get_objective_progress(&"heart_of_the_fracture", &"enter_crystal_mine"), 1,
			"enter_crystal_mine objective progressed")

	var mine := main.zone_container.get_child(0)

	# 3. Read Fracture Decree lore plaque in Shattered Drift + verify custom prompts & wall seals.
	var mine_lore := mine.get_node_or_null(^"LorePlaque_FractureDecree") as LorePlaque
	check(mine_lore != null, "LorePlaque_FractureDecree present in Crystal Mine")
	check_eq(mine_lore.prompt_text, "Read Decree of the Arch-Mages",
			"LorePlaque sets specific title prompt")
	mine_lore.interact(main.player)
	check(main.world_state.has_flag("lore_discovered_fracture_decree"), "Crystal Mine lore persisted")

	# Verify Crystal Mine partition walls overlap adjacent chamber walls (no out-of-bounds gap).
	var arch := mine.get_node_or_null(^"Architecture")
	var drift_n_l := arch.get_node(^"DriftNorthL") as Node3D
	var sanctum_l := arch.get_node(^"SanctumGateL") as Node3D
	check(absf(drift_n_l.position.x) + 6.3 > 14.2, "DriftNorthL overlaps GalleryWestWall cleanly")
	check(absf(sanctum_l.position.x) + 8.3 > 17.2, "SanctumGateL overlaps BossWestWall cleanly")

	# Burn MineSealedPassage with Flame Burst -> persists barrier_mine_sanctum.
	var mine_barrier := mine.get_node_or_null(^"MineSealedPassage") as BurnableBarrier
	check(mine_barrier != null, "MineSealedPassage present at Sanctum gate")
	var flame_b := main.player.spell_caster.get_spell_by_id(&"flame_burst")
	check(mine_barrier.apply_spell(flame_b, main.player), "Flame Burst ignited MineSealedPassage")
	await ticks(110)
	check(main.world_state.has_flag("barrier_mine_sanctum"), "burned MineSealedPassage flag persisted")

	# 4. Solve Gallery Frost + Flame Pylon puzzle -> unseals MineGalleryChest.
	var frost_pylon := mine.get_node_or_null(^"MineFrostPylon") as ElementalPylon
	var flame_pylon := mine.get_node_or_null(^"MineFlamePylon") as ElementalPylon
	var gal_chest := mine.get_node_or_null(^"MineGalleryChest") as LootChest
	check(frost_pylon != null and flame_pylon != null and gal_chest != null,
			"Gallery pylons & chest present")
	var locked_gal := gal_chest.interact(main.player)
	check(locked_gal.contains("Sealed"), "MineGalleryChest sealed before pylons activated")

	var frost_spell := main.player.spell_caster.get_spell_by_id(&"frost_bolt")
	var flame_spell := main.player.spell_caster.get_spell_by_id(&"flame_burst")
	check(frost_pylon.apply_spell(frost_spell, main.player), "Frost Pylon activated by Frost Bolt")
	check(flame_pylon.apply_spell(flame_spell, main.player), "Flame Pylon activated by Flame Burst")
	await ticks(3)
	check(main.world_state.has_flag("puzzle_mine_gallery_solved"), "Gallery puzzle solved flag set")
	gal_chest.interact(main.player)
	check(gal_chest.is_opened, "MineGalleryChest opened cleanly after puzzle")

	# 5. Solve Aether Codex Pylon -> unseals MineCodexChest -> claims Origin Codex.
	var codex_pylon := mine.get_node_or_null(^"MineCodexPylon") as ElementalPylon
	var codex_chest := mine.get_node_or_null(^"MineCodexChest") as LootChest
	var aether_spell := main.player.spell_caster.get_spell_by_id(&"aether_shield")
	check(codex_pylon.apply_spell(aether_spell, main.player), "Codex Pylon resonated by Aether Shield")
	await ticks(3)
	check(main.world_state.has_flag("puzzle_mine_codex_solved"), "Codex Aether puzzle solved")
	codex_chest.interact(main.player)
	check(main.inventory.has_item(&"origin_codex", 1), "claimed Codex of the First Fracture")

	# 6. Verify OriginNexus is sealed before defeating Hollow Guardian, and MineReturnPortal locked.
	var nexus := mine.get_node_or_null(^"OriginNexus") as NpcInteractable
	var ret_portal := mine.get_node_or_null(^"MineReturnPortal") as ZonePortal
	check(nexus != null and ret_portal != null, "OriginNexus and MineReturnPortal present")
	check_eq(nexus.prompt_text, "Commune with The Origin Nexus", "OriginNexus preserves custom prompt")
	var locked_ret := ret_portal.interact(main.player)
	check(locked_ret.contains("Sealed") and main.current_zone_id == &"crystal_mine",
			"MineReturnPortal stays sealed before boss defeat")
	var check_runner := DialogueRunner.new()
	check_runner.load_dialogue(nexus.dialogue_path)
	check_runner.bind_context(main.world_state, main.quests, main.inventory)
	check_eq(check_runner.start()["id"], "sealed", "OriginNexus sealed before Hollow Guardian falls")

	# 7. Verify Hollow Guardian facing, boss arena leash safety, HUD boss name, and disengage!
	var boss := mine.get_node_or_null(^"HollowGuardian") as BossController
	check(boss != null, "HollowGuardian spawned in Hollow Heart")
	check_near(absf(boss.rotation_degrees.y), 180.0, 1.0, "HollowGuardian faces entering player (+Z)")
	check_near(boss.definition.leash_range, 25.0, 0.1, "HollowGuardian leash covers full 33m arena")
	# Engage boss and move player to far arena corner (-14.5, 0.05, -70.0) (~20.1m): must NOT leash!
	main.player.teleport_to(Transform3D(Basis.IDENTITY, Vector3(0.0, 0.05, -48.0)))
	await ticks(6)
	check(boss.is_engaged, "HollowGuardian engaged player")
	main.player.teleport_to(Transform3D(Basis.IDENTITY, Vector3(-14.5, 0.05, -70.0)))
	await ticks(6)
	check(boss.is_engaged, "HollowGuardian stays engaged when player kites into far boss corner")
	# Trigger Phase 2 shield & verify HUD toast names The Hollow Guardian (NOT Fractured Warden).
	boss.hurtbox.receive_hit(make_attack(130.0), main.player, Vector3.FORWARD)
	await ticks(2)
	check(main.hud._message_label.text.contains("The Hollow Guardian") \
			and not main.hud._message_label.text.contains("Warden"),
			"HUD Crystal Barrier toast names The Hollow Guardian (%s)" % main.hud._message_label.text)
	# Pulling player far outside arena (z = 0) leashes boss & unbinds HUD boss bar cleanly.
	main.player.teleport_to(Transform3D(Basis.IDENTITY, Vector3(0.0, 0.05, 0.0)))
	await ticks(6)
	check(not boss.is_engaged, "boss leashed cleanly outside arena")
	check(not main.hud._boss_bar.visible, "HUD boss bar hidden on boss disengage")
	# Defeat The Hollow Guardian -> OriginNexus asks for Shard until Relic Chest opened.
	boss.hurtbox.receive_hit(make_attack(999.0), main.player, Vector3.FORWARD)
	await ticks(5)
	check(main.world_state.has_flag("boss_hollow_guardian_defeated"), "boss world flag set")
	check(main.world_state.has_flag("boss_defeated_hollow_guardian"), "boss quest sync flag set")
	check_eq(check_runner.start()["id"], "need_shard",
			"OriginNexus prompts player to claim Relic Chest shard before ending")

	# Open MineCoreRelicChest -> receive Origin Shard (Ashen Core).
	var core_chest := mine.get_node_or_null(^"MineCoreRelicChest") as LootChest
	core_chest.interact(main.player)
	await ticks(3)
	check(main.inventory.has_item(&"origin_shard_ashen", 1), "claimed Origin Shard (Ashen Core)")
	check(main.quests.is_ready_to_turn_in(&"heart_of_the_fracture"),
			"Heart of the Fracture ready to turn in at Origin Nexus")

	# 8. Hidden Ending gating check: WITH origin_codex, WITHOUT fate_of_the_shard & quarry rift,
	#    OriginNexus must show ONLY 3 endings + Later (4 choices total, NO Hidden Ending!).
	var c_step := check_runner.start()
	check_eq(c_step["id"], "converge", "OriginNexus enters converge choice screen")
	check_eq((c_step["choices"] as Array).size(), 4,
			"without all 3 hidden prerequisites, only 3 standard endings + Later appear (%d)" % (c_step["choices"] as Array).size())

	# 9. Satisfy remaining Hidden Ending prerequisites (fate_of_the_shard completed + quarry rift calmed).
	main.world_state.set_flag("event_ashen_quarry_cleared", true)
	main.world_state.set_flag("faction_choice", "arcanists")
	main.quests.start_quest(&"eldoria_shards", main.inventory, main.world_state)
	main.quests.notify_zone_entered(&"eldoria_vault")
	main.quests.notify_boss_defeated(&"fractured_warden")
	main.quests.complete_quest(&"eldoria_shards", main.inventory)
	main.inventory.add_item(&"origin_shard_eldoria", 1)
	main.quests.start_quest(&"fate_of_the_shard", main.inventory, main.world_state)
	check(main.quests.complete_quest(&"fate_of_the_shard", main.inventory, "arcanists"),
			"completed fate_of_the_shard")

	# Now interact with OriginNexus through the LIVE MainGame NPC/DialoguePanel -> EndingPanel flow!
	nexus.interact(main.player)
	await ticks(3)
	check_eq(main.menus.active_screen, GameMenus.Screen.DIALOGUE, "OriginNexus opened DialoguePanel")
	var choice_buttons := main.menus.dialogue_panel._choices_box.get_children()
	check_eq(choice_buttons.size(), 5,
			"with all 3 prerequisites met, Hidden Ending + 3 standard endings + Later appear (%d)" % choice_buttons.size())
	# Click the first button (Hidden Ending — Harmonic Synthesis) via live DialoguePanel UI!
	(choice_buttons[0] as Button).pressed.emit()
	await ticks(3) # allow call_deferred("_show_ending_deferred") to run after DialoguePanel closes

	check_eq(main.menus.active_screen, GameMenus.Screen.ENDING, "EndingPanel opened cleanly after DialoguePanel")
	check(main.menus.ending_panel.visible, "EndingPanel visible")
	check(main.menus.ending_panel._title_label.text.contains("HARMONIC SYNTHESIS"),
			"EndingPanel displays Hidden Ending title")
	check(main.menus.ending_panel._summary_label.text.contains("Free Arcanists") \
			and main.menus.ending_panel._summary_label.text.contains("Calmed"),
			"EndingPanel Journey Summary reflects live faction & Rift state")
	check_eq(str(main.world_state.get_flag("ending_reached", "")), "hidden_synthesis",
			"ending_reached persisted as hidden_synthesis")
	check_eq(main.quests.get_state(&"heart_of_the_fracture"), QuestSystem.QuestState.COMPLETED,
			"Heart of the Fracture marked COMPLETED")
	check_eq(main.quests.get_completed_branch(&"heart_of_the_fracture"), "hidden_synthesis",
			"completed branch recorded as hidden_synthesis")

	# 10. Click Return to Eldoria on EndingPanel -> transitions cleanly back to Eldoria Village!
	main.menus.ending_panel.return_eldoria_requested.emit()
	await ticks(12)
	check_eq(main.menus.active_screen, GameMenus.Screen.NONE, "EndingPanel closed")
	check_eq(main.current_zone_id, &"eldoria", "Return to Eldoria button loaded Eldoria Village")

	# 11. Save -> reload into fresh MainGame -> verify ending flag & post-ending Lyra/Nexus states!
	check_eq(main.save_game(STORY_SAVE), OK, "saved post-ending state")
	main.queue_free()
	await ticks(5)

	var reloaded := _boot_main()
	await ticks(12)
	check(reloaded.load_game(STORY_SAVE), "reloaded post-ending save")
	await ticks(10)
	check_eq(str(reloaded.world_state.get_flag("ending_reached", "")), "hidden_synthesis",
			"ending_reached survived Save/Load")
	check_eq(reloaded.quests.get_state(&"heart_of_the_fracture"), QuestSystem.QuestState.COMPLETED,
			"completed main quest survived Save/Load")
	check(reloaded.world_state.has_flag("lore_discovered_ashen_oath") \
			and reloaded.world_state.has_flag("lore_discovered_fracture_decree"),
			"discovered lore flags survived Save/Load")

	# Envoy Lyra now greets with post_ending dialogue; OriginNexus offers epilogue replay.
	var post_lyra := DialogueRunner.new()
	post_lyra.load_dialogue("res://data/dialogue/envoy_lyra.json")
	post_lyra.bind_context(reloaded.world_state, reloaded.quests, reloaded.inventory)
	check_eq(post_lyra.start()["id"], "post_ending", "Lyra reflects post-ending world state")

	var post_nexus := DialogueRunner.new()
	post_nexus.load_dialogue("res://data/dialogue/origin_nexus.json")
	post_nexus.bind_context(reloaded.world_state, reloaded.quests, reloaded.inventory)
	check_eq(post_nexus.start()["id"], "already_decided", "OriginNexus offers epilogue replay")

	reloaded.queue_free()
	await tree.process_frame


func test_origin_nexus_completes_quest_cleanly_even_if_lyra_was_skipped() -> void:
	var main := _boot_main()
	await ticks(12)
	check(main.load_zone(&"crystal_mine", &"default", false), "entered Crystal Mine without talking to Lyra")
	await ticks(10)
	var mine := main.zone_container.get_child(0)
	var boss := mine.get_node(^"HollowGuardian") as BossController
	boss.hurtbox.receive_hit(make_attack(999.0), main.player, Vector3.FORWARD)
	await ticks(5)
	(mine.get_node(^"MineCoreRelicChest") as LootChest).interact(main.player)
	await ticks(3)

	# Heart of the Fracture is still AVAILABLE (never accepted from Lyra).
	check_eq(main.quests.get_state(&"heart_of_the_fracture"), QuestSystem.QuestState.AVAILABLE,
			"quest still AVAILABLE when Lyra skipped")
	var nexus := mine.get_node(^"OriginNexus") as NpcInteractable
	nexus.interact(main.player)
	await ticks(3)
	var btns := main.menus.dialogue_panel._choices_box.get_children()
	check_eq(btns.size(), 4, "3 standard endings + Later shown")
	(btns[2] as Button).pressed.emit() # Severance
	await ticks(3)
	check_eq(main.quests.get_state(&"heart_of_the_fracture"), QuestSystem.QuestState.COMPLETED,
			"OriginNexus auto-started & completed heart_of_the_fracture cleanly")
	check_eq(main.quests.get_npc_marker(&"envoy_lyra"), "",
			"Lyra has no stale '!' marker after skipping straight to the Nexus")
	check_eq(main.menus.active_screen, GameMenus.Screen.ENDING, "EndingPanel opened for Severance")
	check(main.menus.ending_panel._title_label.text.contains("SEVERANCE"), "Severance epilogue displayed")

	main.queue_free()
	await tree.process_frame
