extends EnemyTestCase
## Phase 7 integration tests: all 6 distinct elemental spells (Frost, Flame, Nature, Storm, Void,
## Aether), all 6 data-driven Elemental Combinations + per-target cooldowns, Spell Rank upgrades,
## SpellbookPanel loadout customization + Save/Load persistence, Ashen Valley Elemental Pylon
## puzzle, and Boss Elemental Combo Break / Phase 3 Shockwave disruption.

const MAIN_SCENE := preload("res://scenes/boot/main.tscn")
const BOSS_SCENE := preload("res://scenes/bosses/fractured_warden.tscn")
const MAGIC_SAVE := "user://vareth_magic7_test_save.json"
const MAGIC_AUTO := "user://vareth_magic7_test_auto.json"


func after_each() -> void:
	tree.paused = false
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	SaveSystem.delete_save(MAGIC_SAVE)
	SaveSystem.delete_save(MAGIC_AUTO)
	await super.after_each()


func _boot_main() -> MainGame:
	var main := MAIN_SCENE.instantiate() as MainGame
	main.save_path = MAGIC_SAVE
	main.autosave_path = MAGIC_AUTO
	main.autosave_enabled = false
	main.load_settings_on_ready = false
	(main.get_node("Player/CameraRig") as CameraRig).capture_mouse_on_ready = false
	(main.get_node("Player/PlayerInput") as PlayerInput).scripted = true
	tree.root.add_child(main)
	return main


func _cast(player: PlayerController, slot: int) -> void:
	player.input.press_combat(PlayerInput.SPELL_ACTIONS[slot])


func _dummy_status(dummy: Node3D) -> StatusEffects:
	var st := dummy.get_node_or_null(^"StatusEffects") as StatusEffects
	if st == null:
		st = StatusEffects.new()
		st.name = &"StatusEffects"
		dummy.add_child(st)
	return st


func _dummy_hurtbox(dummy: Node3D) -> Hurtbox:
	return dummy.get_node(^"Hurtbox") as Hurtbox


func test_all_four_new_elements_deliver_distinct_mechanics() -> void:
	var player := await spawn_settled_player(Vector3(0, 0.05, 4))
	player.spell_caster.aim_override = Vector3(0, 0, -1)

	# 1. NATURE (Root Snare): heals on HIT (not empty air!), immobilizes target (speed_mult == 0)!
	var nature := player.spell_caster.get_spell_by_id(&"root_snare")
	player.spell_caster.set_slot(2, nature)
	player.health.apply_damage(30.0) # 70 HP
	# Casting into empty air (looking +Z away from targets) must NOT grant free healing.
	player.spell_caster.aim_override = Vector3(0, 0, 1)
	_cast(player, 2)
	await ticks(25)
	check_near(player.health.current, 70.0, 0.1, "Root Snare into empty air grants 0 free heal")
	player.spell_caster.reset_cooldowns()
	player.mana.refill()
	player.spell_caster.aim_override = Vector3(0, 0, -1)
	var dummy_a := spawn_dummy(Vector3(0, 0, -2))
	var st_a := _dummy_status(dummy_a)
	_cast(player, 2)
	await ticks(40)
	check_near(player.health.current, 82.0, 0.5, "Root Snare healed caster by +12 HP on hit (70 -> 82)")
	check(st_a.has(StatusEffects.ROOTED), "Root Snare applied ROOTED status")
	check_near(st_a.get_speed_multiplier(), 0.0, 0.001, "ROOTED immobilizes target to 0 speed")

	# 2. STORM (Chain Lightning): instant arc hits primary + leaps to 2 nearby enemies (3 total)!
	var storm := player.spell_caster.get_spell_by_id(&"chain_lightning")
	player.spell_caster.set_slot(2, storm)
	player.mana.refill()
	dummy_health(dummy_a).reset()
	st_a.clear()
	var dummy_b := spawn_dummy(Vector3(3.5, 0, -3.5))
	var st_b := _dummy_status(dummy_b)
	var dummy_c := spawn_dummy(Vector3(-3.5, 0, -3.5))
	_dummy_status(dummy_c)
	_cast(player, 2)
	await ticks(25)
	check(dummy_health(dummy_a).current < 100.0 and dummy_health(dummy_b).current < 100.0 and dummy_health(dummy_c).current < 100.0,
			"Chain Lightning jumped across all 3 enemies (HP: %.0f, %.0f, %.0f)" % [
				dummy_health(dummy_a).current, dummy_health(dummy_b).current, dummy_health(dummy_c).current])
	check(st_b.has(StatusEffects.SHOCKED), "chained targets receive SHOCKED")

	# 3. VOID (Void Blink): teleports forward safely, stops before walls, grants void_blinked!
	var void_spell := player.spell_caster.get_spell_by_id(&"void_blink")
	player.spell_caster.set_slot(3, void_spell)
	player.mana.refill()
	var z_before := player.global_position.z
	_cast(player, 3)
	await ticks(20)
	check(z_before - player.global_position.z > 5.0,
			"Void Blink teleported player forward (dz = %.2f)" % (z_before - player.global_position.z))
	check(player.status.has(StatusEffects.VOID_BLINKED), "Void Blink applied void_blinked buff on caster")
	# Blinking directly into the north wall (z = -14.5) must NEVER clip past the wall!
	player.teleport_to(Transform3D(Basis.IDENTITY, Vector3(0, 0.05, -12.0)))
	await ticks(5)
	player.spell_caster.reset_cooldowns()
	player.mana.refill()
	_cast(player, 3)
	await ticks(20)
	check(player.global_position.z > -14.4,
			"Void Blink stopped safely in front of north wall (z = %.2f)" % player.global_position.z)
	# Standing flush at the north wall and blinking AWAY (+Z) must still travel cleanly!
	var z_wall := player.global_position.z
	player.spell_caster.aim_override = Vector3(0, 0, 1)
	player.spell_caster.reset_cooldowns()
	player.mana.refill()
	_cast(player, 3)
	await ticks(20)
	check(player.global_position.z - z_wall > 5.0,
			"Void Blink away from wall-flush position still travels cleanly (dz = %.2f)" % (player.global_position.z - z_wall))
	player.spell_caster.aim_override = Vector3(0, 0, -1)

	# 4. AETHER (Aether Shield): 40 HP absorbing barrier, purifies debuffs, grants Aether Surge (+25% spell dmg),
	# AND absorbed hits still grant post-hit grace i-frames without interrupting into Hit stagger!
	var aether := player.spell_caster.get_spell_by_id(&"aether_shield")
	player.spell_caster.set_slot(3, aether)
	player.teleport_to(Transform3D(Basis.IDENTITY, Vector3(0, 0.05, 4.0)))
	await ticks(5)
	player.status.apply(StatusEffects.CHILL, 5.0, 0.4)
	player.health.reset()
	player.mana.refill()
	_cast(player, 3)
	await ticks(25)
	check_near(player.health.shield, 40.0, 0.1, "Aether Shield raised 40 HP barrier")
	check(not player.status.has(StatusEffects.CHILL), "Aether Shield purified CHILL debuff on caster")
	check(player.status.has(StatusEffects.AETHER_SURGE), "Aether Shield granted AETHER_SURGE buff")
	check(player.get_spell_damage_multiplier() >= 1.24, "AETHER_SURGE boosted spell damage multiplier (+25%)")
	var first_hit := player.hurtbox.receive_hit(make_attack(25.0), dummy_a, Vector3.BACK)
	check(first_hit != null and is_equal_approx(first_hit.amount, 0.0), "shielded hit returns 0 HP damage DamageInfo")
	check_near(player.health.current, 100.0, 0.01, "Aether Shield absorbed full 25 dmg hit with 0 HP lost")
	check_near(player.health.shield, 15.0, 0.1, "15 shield remaining after 25 dmg")
	check(player.state_machine.current_name != &"Hit", "100% shielded hit did NOT stagger player")
	# Immediate second hit on same frame must be blocked by post-hit grace i-frames!
	var second_hit := player.hurtbox.receive_hit(make_attack(25.0), dummy_a, Vector3.BACK)
	check(second_hit == null and is_equal_approx(player.health.shield, 15.0),
			"grace i-frames protected remaining shield from same-frame follow-up hit")


func test_all_six_elemental_combinations_and_per_target_cooldown() -> void:
	var player := await spawn_settled_player(Vector3(0, 0.05, 0))
	player.spell_caster.aim_override = Vector3(0, 0, -1)
	var seen_combos: Array[StringName] = []
	player.spell_caster.combo_triggered.connect(
			func(c: ElementalComboDefinition, _p: Vector3, _d: float) -> void: seen_combos.append(c.id))

	var dummy := spawn_dummy(Vector3(0, 0, -2.5))
	var d_hp := dummy_health(dummy)
	var d_st := _dummy_status(dummy)
	var d_hb := _dummy_hurtbox(dummy)
	var frost := player.spell_caster.get_spell_by_id(&"frost_bolt")
	var flame := player.spell_caster.get_spell_by_id(&"flame_burst")
	var storm := player.spell_caster.get_spell_by_id(&"chain_lightning")

	# 1) Frost + Storm -> Shatter Storm (and test per-target cooldown blocks immediate repeat!)
	d_st.apply(StatusEffects.CHILL, 3.0, 0.4)
	var hp_pre := d_hp.current
	player.spell_caster.deliver_hit(d_hb, storm, Vector3.FORWARD)
	check(seen_combos.has(&"shatter_storm"), "Frost + Storm triggered Shatter Storm")
	check(not d_st.has(StatusEffects.CHILL), "Shatter Storm consumed CHILL")
	check_near(hp_pre - d_hp.current, 18.0 + 16.0, 0.5, "Shatter Storm dealt 18 base + 16 combo dmg")
	# Immediate re-attempt within 2.5s cooldown must NOT trigger again.
	var count_before := seen_combos.size()
	d_st.apply(StatusEffects.CHILL, 3.0, 0.4)
	player.spell_caster.deliver_hit(d_hb, storm, Vector3.FORWARD)
	check_eq(seen_combos.size(), count_before, "per-target combo cooldown blocked immediate Shatter Storm spam")

	# 2) Flame + Nature -> Wildfire Bloom
	d_hp.reset()
	d_st.clear()
	d_st.apply(StatusEffects.ROOTED, 3.0, 1.0)
	player.spell_caster.deliver_hit(d_hb, flame, Vector3.FORWARD)
	check(seen_combos.has(&"wildfire_bloom"), "Flame + Nature triggered Wildfire Bloom")

	# 3) Void + Storm -> Rift Strike (caster void_blinked)
	d_hp.reset()
	d_st.clear()
	player.status.apply(StatusEffects.VOID_BLINKED, 3.0, 1.0)
	player.spell_caster.deliver_hit(d_hb, storm, Vector3.FORWARD)
	check(seen_combos.has(&"rift_strike"), "Void + Storm triggered Rift Strike")
	check(not player.status.has(StatusEffects.VOID_BLINKED), "Rift Strike consumed void_blinked")

	# 4) Frost + Nature -> Permafrost Snare (consumes ROOTED into heavy 65% Chill; no infinite root lock!)
	d_hp.reset()
	d_st.clear()
	d_st.apply(StatusEffects.ROOTED, 2.0, 1.0)
	player.spell_caster.deliver_hit(d_hb, frost, Vector3.FORWARD)
	check(seen_combos.has(&"permafrost_snare"), "Frost + Nature triggered Permafrost Snare")
	check(not d_st.has(StatusEffects.ROOTED), "Permafrost Snare consumed ROOTED (no infinite root lock)")
	check_near(d_st.get_magnitude(StatusEffects.CHILL), 0.65, 0.01, "Permafrost Snare applied 65% Permafrost Chill")

	# 5) Aether + Flame -> Aether Nova (caster aether_surge)
	d_hp.reset()
	d_st.clear()
	player.status.apply(StatusEffects.AETHER_SURGE, 6.0, 0.25)
	player.spell_caster.deliver_hit(d_hb, flame, Vector3.FORWARD)
	check(seen_combos.has(&"aether_nova"), "Aether + Flame triggered Aether Nova")
	check(not player.status.has(StatusEffects.AETHER_SURGE), "Aether Nova consumed aether_surge")

	# 6) Void + Frost -> Spatial Freeze (target void_marked -> 65% Chill!)
	d_hp.reset()
	d_st.clear()
	d_st.apply(StatusEffects.VOID_MARKED, 4.0, 0.2)
	player.spell_caster.deliver_hit(d_hb, frost, Vector3.FORWARD)
	check(seen_combos.has(&"spatial_freeze"), "Void + Frost triggered Spatial Freeze")
	check_near(d_st.get_magnitude(StatusEffects.CHILL), 0.65, 0.01,
			"Spatial Freeze applied stronger 65% Chill")

	# 7) Killing-blow AoE combo: Shatter Storm still splashes onto adjacent enemy when base hit kills primary!
	var victim := spawn_dummy(Vector3(3.0, 0, -2.5))
	var neighbor := spawn_dummy(Vector3(4.5, 0, -2.5))
	var v_hp := dummy_health(victim)
	var n_hp := dummy_health(neighbor)
	_dummy_status(victim).apply(StatusEffects.CHILL, 3.0, 0.4)
	v_hp.apply_damage(95.0) # 5 HP left -> Storm base hit (18) kills it!
	player.spell_caster.deliver_hit(_dummy_hurtbox(victim), storm, Vector3.FORWARD)
	check(v_hp.is_dead(), "primary victim killed by base Storm hit")
	check(n_hp.current < 100.0, "killing-blow Shatter Storm AoE still splashed adjacent enemy (HP: %.0f)" % n_hp.current)


func test_spellbook_ui_rank_upgrade_loadout_customization_and_save_persistence() -> void:
	var main := _boot_main()
	await ticks(15)
	main.progression.add_xp(500) # grants skill points

	# Open SpellbookPanel via G ('spellbook') action!
	var g_ev := InputEventAction.new()
	g_ev.action = &"spellbook"
	g_ev.pressed = true
	Input.parse_input_event(g_ev)
	await ticks(3)
	check(main.menus.spellbook_panel.visible, "G key opens SpellbookPanel")
	check(main.get_viewport().gui_get_focus_owner() != null, "SpellbookPanel grabs focus")
	main.menus.close_all()

	# Upgrade Frost Bolt to Rank 2 and customize slots F & C to Root Snare & Aether Shield.
	var base_cd := main.player.spell_caster.get_effective_cooldown(main.player.spell_caster.get_spell(0))
	check(main.progression.upgrade_spell(&"frost_bolt"), "upgraded Frost Bolt to Rank 2")
	var r2_cd := main.player.spell_caster.get_effective_cooldown(main.player.spell_caster.get_spell(0))
	check(r2_cd < base_cd - 0.04, "Rank 2 shortened Frost Bolt cooldown (%.2f < %.2f)" % [r2_cd, base_cd])

	var root_spell := main.player.spell_caster.get_spell_by_id(&"root_snare")
	var aether_spell := main.player.spell_caster.get_spell_by_id(&"aether_shield")
	var frost_spell := main.player.spell_caster.get_spell_by_id(&"frost_bolt")
	main.player.spell_caster.set_slot(2, root_spell)
	main.player.spell_caster.set_slot(3, aether_spell)
	await ticks(2)
	check_eq(main.hud._slot_widgets[2]._name_label.text, "Root Snare", "HUD slot 3 updated to Root Snare")
	check_eq(main.hud._slot_widgets[3]._name_label.text, "Aether Shield", "HUD slot 4 updated to Aether Shield")

	# Duplicate-slot guard & per-spell cooldown preservation: assigning Frost Bolt to slot 1 swaps
	# slots 0 and 1 instead of duplicating it, and keeps its active cooldown intact!
	main.player.spell_caster.try_begin(0) # puts frost_bolt on cooldown
	await ticks(2)
	check(main.player.spell_caster.get_cooldown_fraction(0) > 0.5, "Frost Bolt entered cooldown in slot 0")
	main.player.spell_caster.set_slot(1, frost_spell)
	check_eq(main.player.spell_caster.get_spell(1).id, &"frost_bolt", "Frost Bolt moved to slot 1")
	check_eq(main.player.spell_caster.get_spell(0).id, &"flame_burst", "Flame Burst swapped to slot 0 (no duplicate)")
	check(main.player.spell_caster.get_cooldown_fraction(1) > 0.4,
			"per-spell cooldown preserved across slot swap (no mid-combat CD reset)")
	main.player.spell_caster.set_slot(0, frost_spell) # swap back to canonical order for save test

	# Save v2, reboot fresh MainGame, Load -> verify spell ranks AND customized spell slots persist!
	check_eq(main.save_game(MAGIC_SAVE), OK, "saved customized spellbook & ranks")
	main.queue_free()
	await ticks(5)

	var reloaded := _boot_main()
	await ticks(15)
	check(reloaded.load_game(MAGIC_SAVE), "loaded save with customized spellbook")
	await ticks(5)
	check_eq(reloaded.progression.get_spell_rank(&"frost_bolt"), 2, "Frost Bolt Rank 2 persisted across save/load")
	check_eq(reloaded.player.spell_caster.get_spell(2).id, &"root_snare", "slot 3 Root Snare persisted")
	check_eq(reloaded.player.spell_caster.get_spell(3).id, &"aether_shield", "slot 4 Aether Shield persisted")

	# Loading a pre-Phase-7 save without "spell_slots" must restore default slots (not leak previous session).
	var old_v2 := reloaded.capture_save_data()
	old_v2.erase("spell_slots")
	reloaded.apply_save_data(old_v2)
	check_eq(reloaded.player.spell_caster.get_spell(2).id, &"chain_lightning",
			"old save without spell_slots restores default slot 3 (Chain Lightning)")
	check_eq(reloaded.player.spell_caster.get_spell(3).id, &"void_blink",
			"old save without spell_slots restores default slot 4 (Void Blink)")

	reloaded.queue_free()
	await tree.process_frame


func test_ashen_elemental_pylon_puzzle_and_boss_magic_combo_break() -> void:
	var main := _boot_main()
	await ticks(15)
	check(main.load_zone(&"ashen_valley", &"default", false), "loaded Ashen Valley")
	await ticks(10)

	var ashen := main.zone_container.get_child(0)
	var storm_pylon := ashen.get_node_or_null(^"StormConduitPylon") as ElementalPylon
	var aether_pylon := ashen.get_node_or_null(^"AetherResonancePylon") as ElementalPylon
	var elem_chest := ashen.get_node_or_null(^"AshenElementalChest") as LootChest
	check(storm_pylon != null and aether_pylon != null and elem_chest != null,
			"Elemental Resonance Puzzle pylons and sealed chest exist in Ashen Valley")

	# Chest starts sealed; Frost Bolt rejected by Storm Pylon!
	var locked_msg := elem_chest.interact(main.player)
	check(locked_msg.contains("Resonance"), "AshenElementalChest starts locked before puzzle solved")
	var frost := main.player.spell_caster.get_spell_by_id(&"frost_bolt")
	var storm := main.player.spell_caster.get_spell_by_id(&"chain_lightning")
	var aether := main.player.spell_caster.get_spell_by_id(&"aether_shield")
	# Activate both pylons using REAL SpellCaster casts (Chain Lightning & Aether Shield)!
	var storm_spell := main.player.spell_caster.get_spell_by_id(&"chain_lightning")
	var aether_spell := main.player.spell_caster.get_spell_by_id(&"aether_shield")
	main.player.spell_caster.set_slot(2, storm_spell)
	main.player.spell_caster.set_slot(3, aether_spell)
	# Stand in front of StormConduitPylon and cast Chain Lightning directly at it!
	main.player.teleport_to(Transform3D(Basis.IDENTITY, storm_pylon.global_position + Vector3(0.0, 0.1, 4.5)))
	await ticks(5)
	var pylon_center := storm_pylon.global_position + Vector3(0.0, 1.6, 0.0)
	var cast_origin := main.player.global_position + Vector3.UP * main.player.magic.cast_origin_height
	main.player.spell_caster.aim_override = (pylon_center - cast_origin).normalized()
	_cast(main.player, 2)
	await ticks(25)
	check(storm_pylon.is_activated, "live Chain Lightning cast activated StormConduitPylon")
	check(not main.world_state.has_flag("puzzle_ashen_resonance_solved"), "puzzle needs both pylons")

	# Stand near AetherResonancePylon and cast Aether Shield -> Resonance pulse activates it!
	var xp_before := main.progression.xp
	var lv_before := main.progression.level
	main.player.teleport_to(Transform3D(Basis.IDENTITY, aether_pylon.global_position + Vector3(0.0, 0.1, 3.0)))
	await ticks(5)
	main.player.mana.refill()
	_cast(main.player, 3)
	await ticks(25)
	check(aether_pylon.is_activated, "live Aether Shield Resonance pulse activated AetherResonancePylon")
	check(main.world_state.has_flag("puzzle_ashen_resonance_solved"), "both pylons solved puzzle flag")
	check(main.progression.level > lv_before or main.progression.xp >= xp_before + 100,
			"solving Elemental Resonance Puzzle granted +100 XP")
	elem_chest.interact(main.player)
	check_eq(main.inventory.get_count(&"origin_crystal"), 3, "unsealed chest rewarded 3 Origin Crystals")

	# Re-entering Ashen Valley preserves activated pylons and opened chest!
	check(main.load_zone(&"eldoria", &"from_ashen", false), "left to Eldoria")
	await ticks(5)
	check(main.load_zone(&"ashen_valley", &"default", false), "returned to Ashen Valley")
	await ticks(5)
	var storm_again := main.zone_container.get_child(0).get_node_or_null(^"StormConduitPylon") as ElementalPylon
	check(storm_again.is_activated, "activated Storm Pylon persisted across region transition")

	main.queue_free()
	await ticks(5)

	# Boss Magic Mechanics: Crystal Barrier + Combo keeps full 1.6s break stagger, Boss resists
	# full root immobilization (>= 35% speed), Elemental Combo Break staggers, and Aether disrupts Phase 3!
	var player := await spawn_settled_player(Vector3(0, 0.05, 4))
	var boss := BOSS_SCENE.instantiate() as BossController
	boss.position = Vector3(0, 0.05, -2)
	boss.ai_enabled = false
	world.add_child(boss)
	await ticks(5)
	boss.status.apply(StatusEffects.ROOTED, 3.0, 1.0)
	check(boss.get_move_speed() >= boss.definition.move_speed * 0.34,
			"boss resists full immobilization (keeps >= 35% move speed when rooted)")
	boss.status.clear()

	# Crystal Barrier + Combo must keep full 1.6s shield_break_stagger (not shortened to 1.2s).
	boss._set_crystal_shield(true)
	boss.status.apply(StatusEffects.CHILL, 3.0, 0.4)
	player.spell_caster.deliver_hit(boss.hurtbox, player.spell_caster.get_spell_by_id(&"chain_lightning"), Vector3.FORWARD)
	check(not boss.crystal_shield_active, "Crystal Barrier shattered by Storm combo")
	check_eq(boss.action_state, BossController.ActionState.STAGGER, "boss staggered by shield break")
	check_near(boss._state_timer, boss.definition.shield_break_stagger, 0.05,
			"same-hit combo preserved full 1.6s shield break stagger")

	# Standalone Elemental Combo Break outside shield phase triggers 1.2s STAGGER once cooldown expires!
	boss.action_state = BossController.ActionState.CHASE
	boss._combo_break_cooldown = 0.0
	player.spell_caster.combo_system.reset_cooldowns()
	boss.status.apply(StatusEffects.CHILL, 3.0, 0.4)
	player.spell_caster.deliver_hit(boss.hurtbox, player.spell_caster.get_spell_by_id(&"chain_lightning"), Vector3.FORWARD)
	check_eq(boss.action_state, BossController.ActionState.STAGGER,
			"Elemental Combo (Shatter Storm) triggered Elemental Break stagger on boss")
	check_near(boss._state_timer, 1.2, 0.05, "Elemental Break stagger lasts 1.2s")

	# Phase 3 Arcane Shockwave windup disrupted by Aether!
	boss.phase = 3
	boss.action_state = BossController.ActionState.WINDUP
	boss._current_attack_kind = &"shockwave"
	boss._combo_break_cooldown = 0.0
	boss.hurtbox.receive_hit(player.spell_caster.get_spell_by_id(&"aether_shield").get_attack(), player, Vector3.FORWARD)
	check_eq(boss.action_state, BossController.ActionState.STAGGER,
			"Aether spell disrupted Boss Phase 3 Shockwave windup into STAGGER")
