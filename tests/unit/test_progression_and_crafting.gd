extends VarethTestCase
## Unit tests for Phase 5: ProgressionSystem, Skill Tree prerequisites, Multi-Slot Equipment
## exact-roundtrip stat recomputation, and CraftingSystem recipes.


func test_progression_config_and_all_skills_validate_and_level_up() -> void:
	var prog := ProgressionSystem.new()
	prog.load_defaults()
	check_eq(prog.config.validate().size(), 0, "default_progression.tres valid")
	check_eq(prog.get_all_skills().size(), 8, "8 skills across 4 branches loaded")

	# Level 1 -> 2 costs 100 XP, 2 -> 3 costs 225 XP.
	check_eq(prog.get_xp_to_next(), 100, "L1 -> L2 needs 100 XP")
	check_eq(prog.add_xp(50), 0, "50 XP not enough yet")
	check_eq(prog.level, 1, "still level 1")
	check_eq(prog.add_xp(275), 2, "325 total XP reaches level 3 (100 + 225)")
	check_eq(prog.level, 3, "reached level 3")
	check_eq(prog.attribute_points, 6, "3 attribute points per level")
	check_eq(prog.skill_points, 2, "1 skill point per level")

	# Skill tree prerequisite enforcement.
	check(not prog.can_unlock_skill(&"elemental_surge"), "tier-2 skill blocked without prerequisite")
	check(prog.unlock_skill(&"arcane_flow"), "unlocked tier-1 Arcane Flow")
	check(prog.can_unlock_skill(&"elemental_surge"), "tier-2 unlocked once prerequisite learned")
	check(prog.unlock_skill(&"elemental_surge"), "unlocked Elemental Surge")
	check_eq(prog.skill_points, 0, "all skill points spent")
	check(not prog.unlock_skill(&"keen_edge"), "cannot unlock without points")

	# Serialization round-trip.
	check(prog.spend_attribute(&"vitality"), "spent 1 vitality")
	check(prog.spend_attribute(&"intelligence"), "spent 1 intelligence")
	var snap := prog.to_dict()
	var restored := ProgressionSystem.new()
	restored.load_defaults()
	restored.from_dict(snap)
	check_eq(restored.level, 3, "level restored")
	check_eq(restored.attribute_points, 4, "unspent attribute points restored")
	check_eq(int(restored.attributes[&"vitality"]), 1, "vitality restored")
	check_eq(int(restored.attributes[&"intelligence"]), 1, "intelligence restored")
	check(restored.has_skill(&"arcane_flow") and restored.has_skill(&"elemental_surge"), "skills restored")

	prog.free()
	restored.free()


func test_equip_and_unequip_every_item_restores_exact_derived_stats() -> void:
	# Per RPG skill rule: equipping and unequipping every equipment item must return derived
	# stats to their exact baseline with zero drift.
	var inv := InventorySystem.new()
	inv.load_default_items()
	var prog := ProgressionSystem.new()
	prog.load_defaults()
	var baseline := prog.compute_stats(inv)

	var equip_ids: Array[StringName] = [
		&"warden_blade", &"fang_blade", &"frontier_mail",
		&"wayfarer_ring", &"origin_catalyst", &"warden_aegis", &"aether_catalyst",
	]
	for id in equip_ids:
		inv.add_item(id, 1)
		var def := inv.get_definition(id)
		check(inv.equip_item(id), "equipped " + String(id))
		var with_gear := prog.compute_stats(inv)
		check(with_gear != baseline, "equipping '%s' changes derived stats" % id)
		inv.unequip_slot(def.equip_slot)
		var after := prog.compute_stats(inv)
		for key in baseline.keys():
			check_near(float(after[key]), float(baseline[key]), 0.0001,
					"unequipping '%s' restores exact '%s'" % [id, key])

	# Equipping all 4 slots simultaneously stacks cleanly.
	inv.equip_item(&"warden_blade")
	inv.equip_item(&"warden_aegis")
	inv.equip_item(&"wayfarer_ring")
	inv.equip_item(&"aether_catalyst")
	var full := prog.compute_stats(inv)
	check_near(float(full["max_health"]), 100.0 + 45.0 + 15.0, 0.01, "armor + ring max HP stacks")
	check_near(float(full["max_mana"]), 100.0 + 15.0 + 25.0, 0.01, "ring + catalyst max Mana stacks")
	check_near(float(full["armor"]), 5.0, 0.01, "armor bonus applied")
	check_near(float(full["melee_flat"]), 8.0, 0.01, "weapon melee bonus applied")
	check_near(float(full["spell_flat"]), 7.0, 0.01, "catalyst spell bonus applied")

	inv.free()
	prog.free()


func test_all_crafting_recipes_validate_and_craft_consumes_ingredients() -> void:
	var inv := InventorySystem.new()
	inv.load_default_items()
	var craft := CraftingSystem.new()
	craft.load_default_recipes(inv)
	check_eq(craft.get_recipes().size(), 6, "all 6 recipes loaded and validated")

	# Missing ingredients rejected.
	var mail_recipe: CraftingRecipe = null
	for r in craft.get_recipes():
		if r.id == &"craft_frontier_mail":
			mail_recipe = r
	check(mail_recipe != null, "found Frontier Mail recipe")
	check(not craft.can_craft(mail_recipe, inv), "cannot craft without ingredients")
	check(not craft.craft(mail_recipe, inv), "craft returns false when missing ingredients")

	# Add exact ingredients: 2 Corrupted Fangs + 1 Moonleaf Herb -> crafts 1 Frontier Mail.
	inv.add_item(&"corrupted_fang", 2)
	inv.add_item(&"moonleaf_herb", 1)
	check(craft.can_craft(mail_recipe, inv), "craftable with ingredients")
	check(craft.craft(mail_recipe, inv), "crafted Frontier Mail")
	check_eq(inv.get_count(&"corrupted_fang"), 0, "consumed 2 fangs")
	check_eq(inv.get_count(&"moonleaf_herb"), 0, "consumed 1 herb")
	check_eq(inv.get_count(&"frontier_mail"), 1, "received 1 Frontier Mail")
	check(not craft.can_craft(mail_recipe, inv), "cannot craft duplicate unique armor past max_stack 1")

	inv.free()
	craft.free()
