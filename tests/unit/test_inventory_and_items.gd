extends VarethTestCase
## Unit tests for ItemDefinition and InventorySystem.


func test_all_shipped_items_load_and_validate() -> void:
	var inv := InventorySystem.new()
	inv.load_default_items()
	for path in InventorySystem.DEFAULT_ITEM_PATHS:
		var item := load(path) as ItemDefinition
		check(item != null, "item loads: " + path)
		if item != null:
			check_eq(item.validate().size(), 0, "item '%s' valid" % item.id)
			check(inv.get_definition(item.id) == item, "registered in InventorySystem: " + String(item.id))
	inv.free()


func test_add_remove_stack_limits_and_unknown_ids() -> void:
	var inv := InventorySystem.new()
	inv.load_default_items()
	check_eq(inv.add_item(&"health_potion", 3), 3, "added 3 potions")
	check_eq(inv.get_count(&"health_potion"), 3, "count is 3")
	check_eq(inv.add_item(&"health_potion", 99), 7, "clamped to max_stack 10")
	check_eq(inv.get_count(&"health_potion"), 10, "capped at 10")
	check_eq(inv.add_item(&"does_not_exist", 1), 0, "unknown item rejected")
	check(not inv.remove_item(&"health_potion", 11), "cannot remove more than owned")
	check(inv.remove_item(&"health_potion", 10), "removed exact stack")
	check_eq(inv.get_count(&"health_potion"), 0, "stack cleared")
	check_eq(inv.get_entries().size(), 0, "empty inventory has 0 entries")
	inv.free()


func test_equip_unequip_and_serialization_roundtrip() -> void:
	var inv := InventorySystem.new()
	inv.load_default_items()
	check(not inv.equip_item(&"warden_blade"), "cannot equip unowned weapon")
	inv.add_item(&"warden_blade", 1)
	inv.add_item(&"mana_potion", 4)
	check(not inv.equip_item(&"mana_potion"), "cannot equip a consumable")
	check(inv.equip_item(&"warden_blade"), "equipped Warden's Blade")
	check_near(inv.get_attack_bonus(), 8.0, 0.001, "+8 melee bonus")

	var snapshot := inv.to_dict()
	var restored := InventorySystem.new()
	restored.load_default_items()
	restored.from_dict(snapshot)
	check_eq(restored.get_count(&"mana_potion"), 4, "restored potion stack")
	check_eq(restored.get_count(&"warden_blade"), 1, "restored weapon")
	check_eq(restored.equipped_weapon_id, &"warden_blade", "restored equipped weapon")
	check_near(restored.get_attack_bonus(), 8.0, 0.001, "restored attack bonus")

	check(restored.remove_item(&"warden_blade", 1), "removing equipped weapon succeeds")
	check_eq(restored.equipped_weapon_id, &"", "removing equipped weapon auto-unequips")
	check_near(restored.get_attack_bonus(), 0.0, 0.001, "bonus cleared")
	inv.free()
	restored.free()
