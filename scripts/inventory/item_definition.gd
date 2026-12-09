class_name ItemDefinition
extends Resource
## Data-only item definition (consumables, materials, key items, multi-slot equipment).
## Items are referenced by stable `id` in saves, quests, loot tables, recipes, and chests.

enum Category { CONSUMABLE, MATERIAL, KEY_ITEM, EQUIPMENT }
enum EquipSlot { NONE, WEAPON, ARMOR, ACCESSORY, CATALYST }

const SLOT_NAMES: Dictionary = {
	EquipSlot.WEAPON: "weapon",
	EquipSlot.ARMOR: "armor",
	EquipSlot.ACCESSORY: "accessory",
	EquipSlot.CATALYST: "catalyst",
}

@export var id: StringName = &""
@export var display_name := "Item"
@export_multiline var description := ""
@export var category: Category = Category.MATERIAL
@export var equip_slot: EquipSlot = EquipSlot.NONE
@export_range(1, 99, 1) var max_stack := 10
@export_range(0.0, 500.0, 1.0) var heal_hp := 0.0
@export_range(0.0, 500.0, 1.0) var restore_mana := 0.0
@export_range(0.0, 100.0, 1.0) var attack_bonus := 0.0
@export_range(0.0, 100.0, 1.0) var spell_bonus := 0.0
@export_range(0.0, 100.0, 1.0) var armor_bonus := 0.0
@export_range(0.0, 500.0, 1.0) var max_hp_bonus := 0.0
@export_range(0.0, 500.0, 1.0) var max_mana_bonus := 0.0
@export var icon_color := Color(0.8, 0.82, 0.9, 1.0)


func get_slot_key() -> String:
	return String(SLOT_NAMES.get(equip_slot, ""))


func validate() -> PackedStringArray:
	var problems := PackedStringArray()
	if id == &"":
		problems.append("id must not be empty")
	if display_name.strip_edges().is_empty():
		problems.append("display_name must not be empty")
	if max_stack < 1:
		problems.append("max_stack must be >= 1")
	if category == Category.CONSUMABLE and heal_hp <= 0.0 and restore_mana <= 0.0:
		problems.append("consumable must restore HP or mana")
	if category == Category.EQUIPMENT:
		if equip_slot == EquipSlot.NONE:
			problems.append("equipment must declare an equip_slot")
		if attack_bonus <= 0.0 and spell_bonus <= 0.0 and armor_bonus <= 0.0 \
				and max_hp_bonus <= 0.0 and max_mana_bonus <= 0.0:
			problems.append("equipment must provide at least one positive stat bonus")
	return problems
