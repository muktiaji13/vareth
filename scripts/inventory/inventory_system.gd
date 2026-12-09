class_name InventorySystem
extends Node
## Holds item stacks by stable ID plus multi-slot equipment (Weapon, Armor, Accessory, Catalyst).
## Plain-data serialization (IDs + counts + slot->id map) via to_dict()/from_dict().

signal changed
signal item_added(item: ItemDefinition, added_count: int)
signal item_used(item: ItemDefinition)
signal equipment_changed(weapon: ItemDefinition)

const DEFAULT_ITEM_PATHS: Array[String] = [
	"res://data/items/health_potion.tres",
	"res://data/items/mana_potion.tres",
	"res://data/items/corrupted_fang.tres",
	"res://data/items/moonleaf_herb.tres",
	"res://data/items/origin_shard_eldoria.tres",
	"res://data/items/warden_blade.tres",
	"res://data/items/fang_blade.tres",
	"res://data/items/frontier_mail.tres",
	"res://data/items/wayfarer_ring.tres",
	"res://data/items/origin_catalyst.tres",
	"res://data/items/warden_aegis.tres",
	"res://data/items/aether_catalyst.tres",
	"res://data/items/ashen_iron.tres",
	"res://data/items/origin_crystal.tres",
	"res://data/items/ashen_greatsword.tres",
	"res://data/items/crystal_plate.tres",
	"res://data/items/rift_band.tres",
	"res://data/items/void_catalyst.tres",
	"res://data/items/origin_shard_ashen.tres",
	"res://data/items/origin_codex.tres",
]

var _registry: Dictionary = {} # StringName -> ItemDefinition
var _counts: Dictionary = {}   # StringName -> int
var _equipped: Dictionary = {} # ItemDefinition.EquipSlot -> StringName

## Backwards-compatible mirror of the WEAPON slot ID (kept in sync automatically).
var equipped_weapon_id: StringName = &""


func load_default_items() -> void:
	var loaded: Array[ItemDefinition] = []
	for path in DEFAULT_ITEM_PATHS:
		var item := load(path) as ItemDefinition
		if item != null:
			loaded.append(item)
		else:
			push_error("InventorySystem: failed to load item at " + path)
	register_items(loaded)


func register_items(items: Array[ItemDefinition]) -> void:
	for item in items:
		if item == null:
			continue
		var problems := item.validate()
		if not problems.is_empty():
			push_error("ItemDefinition '%s' invalid: %s" % [item.id, ", ".join(problems)])
			continue
		_registry[item.id] = item


func get_definition(item_id: StringName) -> ItemDefinition:
	return _registry.get(item_id, null)


func get_count(item_id: StringName) -> int:
	return int(_counts.get(item_id, 0))


func has_item(item_id: StringName, count: int = 1) -> bool:
	return get_count(item_id) >= count


## Adds up to `count` items respecting `max_stack`. Returns the number actually added.
func add_item(item_id: StringName, count: int = 1) -> int:
	if count <= 0:
		return 0
	var item := get_definition(item_id)
	if item == null:
		push_warning("InventorySystem: unknown item id '%s'" % item_id)
		return 0
	var current := get_count(item_id)
	var space := maxi(item.max_stack - current, 0)
	var added := mini(count, space)
	if added <= 0:
		return 0
	_counts[item_id] = current + added
	item_added.emit(item, added)
	changed.emit()
	return added


func remove_item(item_id: StringName, count: int = 1) -> bool:
	if count <= 0 or get_count(item_id) < count:
		return false
	var remaining := get_count(item_id) - count
	var unequipped_any := false
	if remaining <= 0:
		_counts.erase(item_id)
		for slot in _equipped.keys():
			if _equipped[slot] == item_id:
				_equipped.erase(slot)
				unequipped_any = true
		_sync_weapon_mirror()
	else:
		_counts[item_id] = remaining
	if unequipped_any:
		equipment_changed.emit(get_equipped_weapon())
	changed.emit()
	return true


## Uses a consumable item on the player. Scales restoration by player's potion multiplier.
func use_item(item_id: StringName, player: PlayerController) -> bool:
	if player == null or player.is_dead():
		return false
	var item := get_definition(item_id)
	if item == null or item.category != ItemDefinition.Category.CONSUMABLE or not has_item(item_id):
		return false
	var mult := player.get_potion_multiplier() if player.has_method(&"get_potion_multiplier") else 1.0
	var applied := false
	if item.heal_hp > 0.0 and player.health.current < player.health.max_health:
		player.health.heal(item.heal_hp * mult)
		applied = true
	if item.restore_mana > 0.0 and player.mana.current < player.mana.max_mana:
		player.mana.restore(item.restore_mana * mult)
		applied = true
	if not applied:
		return false
	remove_item(item_id, 1)
	item_used.emit(item)
	return true


func equip_item(item_id: StringName) -> bool:
	var item := get_definition(item_id)
	if item == null or item.category != ItemDefinition.Category.EQUIPMENT \
			or item.equip_slot == ItemDefinition.EquipSlot.NONE or not has_item(item_id):
		return false
	_equipped[item.equip_slot] = item_id
	_sync_weapon_mirror()
	equipment_changed.emit(get_equipped_weapon())
	changed.emit()
	return true


func unequip_slot(slot: ItemDefinition.EquipSlot) -> void:
	if not _equipped.has(slot):
		return
	_equipped.erase(slot)
	_sync_weapon_mirror()
	equipment_changed.emit(get_equipped_weapon())
	changed.emit()


func unequip_weapon() -> void:
	unequip_slot(ItemDefinition.EquipSlot.WEAPON)


func is_equipped(item_id: StringName) -> bool:
	for id: StringName in _equipped.values():
		if id == item_id:
			return true
	return false


func get_equipped_in_slot(slot: ItemDefinition.EquipSlot) -> ItemDefinition:
	var id: StringName = _equipped.get(slot, &"")
	return get_definition(id) if id != &"" else null


func get_equipped_weapon() -> ItemDefinition:
	return get_equipped_in_slot(ItemDefinition.EquipSlot.WEAPON)


func get_equipped_items() -> Array[ItemDefinition]:
	var out: Array[ItemDefinition] = []
	for slot in [ItemDefinition.EquipSlot.WEAPON, ItemDefinition.EquipSlot.ARMOR,
			ItemDefinition.EquipSlot.ACCESSORY, ItemDefinition.EquipSlot.CATALYST]:
		var item := get_equipped_in_slot(slot)
		if item != null:
			out.append(item)
	return out


func get_attack_bonus() -> float:
	var total := 0.0
	for item in get_equipped_items():
		total += item.attack_bonus
	return total


## Sorted list of `{"item": ItemDefinition, "count": int}` for HUD/Inventory display.
func get_entries() -> Array[Dictionary]:
	var entries: Array[Dictionary] = []
	for id: StringName in _counts.keys():
		var item := get_definition(id)
		if item != null and int(_counts[id]) > 0:
			entries.append({"item": item, "count": int(_counts[id])})
	entries.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var ia: ItemDefinition = a["item"]
		var ib: ItemDefinition = b["item"]
		if ia.category != ib.category:
			return ia.category < ib.category
		return ia.display_name < ib.display_name
	)
	return entries


func clear() -> void:
	_counts.clear()
	_equipped.clear()
	_sync_weapon_mirror()
	equipment_changed.emit(null)
	changed.emit()


func to_dict() -> Dictionary:
	var items_array: Array[Dictionary] = []
	for id: StringName in _counts.keys():
		items_array.append({"id": String(id), "count": int(_counts[id])})
	var eq_map: Dictionary = {}
	for slot in _equipped.keys():
		var key := String(ItemDefinition.SLOT_NAMES.get(slot, ""))
		if not key.is_empty():
			eq_map[key] = String(_equipped[slot])
	return {
		"items": items_array,
		"equipped_weapon": String(equipped_weapon_id),
		"equipment": eq_map,
	}


func from_dict(data: Dictionary) -> void:
	_counts.clear()
	_equipped.clear()
	var raw_items = data.get("items", [])
	if raw_items is Array:
		for entry in raw_items:
			if entry is Dictionary:
				var id := StringName(String(entry.get("id", "")))
				var count := int(entry.get("count", 0))
				var item := get_definition(id)
				if item != null and count > 0:
					_counts[id] = mini(count, item.max_stack)
	var raw_eq = data.get("equipment", null)
	if raw_eq is Dictionary:
		for slot_enum in ItemDefinition.SLOT_NAMES.keys():
			var slot_key: String = ItemDefinition.SLOT_NAMES[slot_enum]
			var raw_id := String(raw_eq.get(slot_key, ""))
			if raw_id.is_empty():
				continue
			var id := StringName(raw_id)
			var def := get_definition(id)
			if def != null and has_item(id) and def.category == ItemDefinition.Category.EQUIPMENT \
					and def.equip_slot == slot_enum:
				_equipped[slot_enum] = id
	else:
		# Fallback for v1 dicts that only had `equipped_weapon`.
		var eq := StringName(String(data.get("equipped_weapon", "")))
		var def := get_definition(eq)
		if eq != &"" and def != null and has_item(eq) and def.category == ItemDefinition.Category.EQUIPMENT:
			_equipped[def.equip_slot] = eq
	_sync_weapon_mirror()
	equipment_changed.emit(get_equipped_weapon())
	changed.emit()


func _sync_weapon_mirror() -> void:
	equipped_weapon_id = _equipped.get(ItemDefinition.EquipSlot.WEAPON, &"")
