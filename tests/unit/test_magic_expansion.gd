extends VarethTestCase
## Unit tests for Phase 7 Magic Expansion: ElementalComboDefinition validation, StatusEffects
## root/buff/purify semantics, Health absorbing shield, and ProgressionSystem spell rank upgrades.


func test_shipped_combos_validate_and_invalid_combos_fail() -> void:
	var seen_ids := {}
	for path in ElementalComboSystem.DEFAULT_COMBO_PATHS:
		var combo := load(path) as ElementalComboDefinition
		check(combo != null, "combo loads: " + path)
		if combo != null:
			var problems := combo.validate()
			check_eq(problems.size(), 0, "combo '%s' valid (%s)" % [combo.id, ", ".join(problems)])
			seen_ids[combo.id] = true
	check_eq(seen_ids.size(), 6, "all 6 GDD elemental combinations shipped")

	var bad := ElementalComboDefinition.new()
	bad.id = &""
	bad.display_name = ""
	bad.trigger_element = &""
	bad.bonus_damage = -5.0
	bad.aoe_radius = -1.0
	bad.combo_cooldown = 0.0
	check(bad.validate().size() >= 5, "invalid combo caught by validate()")


func test_status_effects_root_consume_and_purify_preserves_caster_buffs() -> void:
	var st := StatusEffects.new()
	st.apply(StatusEffects.CHILL, 3.0, 0.4)
	check_near(st.get_speed_multiplier(), 0.6, 0.001, "chill slows to 60%")
	st.apply(StatusEffects.ROOTED, 2.0, 1.0)
	check_near(st.get_speed_multiplier(), 0.0, 0.001, "rooted immobilizes to 0% speed")
	st.apply(StatusEffects.AETHER_SURGE, 6.0, 0.25)
	st.apply(StatusEffects.VOID_BLINKED, 3.0, 1.0)
	st.clear_debuffs()
	check(not st.has(StatusEffects.CHILL) and not st.has(StatusEffects.ROOTED), "purify clears debuffs")
	check(st.has(StatusEffects.AETHER_SURGE) and st.has(StatusEffects.VOID_BLINKED),
			"purify preserves positive caster buffs")
	check(st.consume(StatusEffects.VOID_BLINKED), "consume removes existing status")
	check(not st.consume(StatusEffects.VOID_BLINKED), "second consume returns false")
	st.free()


func test_health_shield_absorbs_damage_and_overflows_cleanly() -> void:
	var hp := Health.new()
	hp.max_health = 100.0
	hp.reset()
	hp.apply_shield(40.0, 8.0)
	check_near(hp.shield, 40.0, 0.001, "40 HP shield active")

	# 25 damage fully absorbed -> 0 HP lost, 15 shield left.
	check_near(hp.apply_damage(25.0), 0.0, 0.001, "shield fully absorbed 25 dmg")
	check_near(hp.current, 100.0, 0.001, "HP untouched")
	check_near(hp.shield, 15.0, 0.001, "15 shield remaining")

	# Next 25 damage breaks shield (15) and overflows 10 HP.
	check_near(hp.apply_damage(25.0), 10.0, 0.001, "10 overflow dmg dealt after shield breaks")
	check_near(hp.current, 90.0, 0.001, "HP reduced to 90")
	check_near(hp.shield, 0.0, 0.001, "shield depleted to 0")

	hp.apply_shield(30.0, 5.0)
	hp.reset()
	check_near(hp.shield, 0.0, 0.001, "reset clears temporary shield")
	hp.free()


func test_progression_spell_rank_upgrades_and_serialization() -> void:
	var prog := ProgressionSystem.new()
	prog.load_defaults()
	check_eq(prog.get_spell_rank(&"frost_bolt"), 1, "spells start at Rank 1")
	check(not prog.can_upgrade_spell(&"frost_bolt"), "cannot upgrade without skill points")

	prog.add_xp(1000) # plenty of skill points
	check(prog.upgrade_spell(&"frost_bolt"), "upgraded Frost Bolt to Rank 2")
	check_eq(prog.get_spell_rank(&"frost_bolt"), 2, "Rank 2 recorded")
	check_near(prog.get_spell_power_multiplier(&"frost_bolt"), 1.18, 0.001, "Rank 2 grants +18% power")
	check_near(prog.get_spell_cooldown_multiplier(&"frost_bolt"), 0.92, 0.001, "Rank 2 reduces CD by 8%")
	check(prog.upgrade_spell(&"frost_bolt"), "upgraded Frost Bolt to Rank 3")
	check(not prog.upgrade_spell(&"frost_bolt"), "cannot upgrade past MAX_SPELL_RANK (3)")

	var snap := prog.to_dict()
	var restored := ProgressionSystem.new()
	restored.load_defaults()
	restored.from_dict(snap)
	check_eq(restored.get_spell_rank(&"frost_bolt"), 3, "Rank 3 persisted through to_dict/from_dict")
	check_eq(restored.get_spell_rank(&"flame_burst"), 1, "un-upgraded spells default cleanly to Rank 1")

	# Unknown spell IDs and non-numeric JSON ranks must be rejected cleanly.
	check(not prog.can_upgrade_spell(&"fake_spell"), "unknown spell_id rejected by can_upgrade_spell")
	restored.from_dict({
		"level": 3, "xp": 0, "attribute_points": 0, "skill_points": 0,
		"attributes": {}, "unlocked_skills": [],
		"spell_ranks": {"fake_spell": 3, "frost_bolt": {"bad": true}, "flame_burst": 2},
	})
	check_eq(restored.get_spell_rank(&"fake_spell"), 1, "unknown spell_id ignored by from_dict")
	check_eq(restored.get_spell_rank(&"frost_bolt"), 1, "non-numeric rank ignored by from_dict")
	check_eq(restored.get_spell_rank(&"flame_burst"), 2, "valid rank preserved alongside malformed entries")
	prog.free()
	restored.free()
