class_name InventorySystem
extends Node
## Holds item stacks by stable ID plus the currently equipped weapon/relic.
## Plain-data serialization (IDs + counts) via to_dict()/from_dict().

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
]

var _registry: Dictionary = {} # StringName -> ItemDefinition
var _counts: Dictionary = {}   # StringName -> int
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
	if remaining <= 0:
		_counts.erase(item_id)
		if equipped_weapon_id == item_id:
			equipped_weapon_id = &""
			equipment_changed.emit(null)
	else:
		_counts[item_id] = remaining
	changed.emit()
	return true


## Uses a consumable item on the player. Refuses if the player is dead or already full.
func use_item(item_id: StringName, player: PlayerController) -> bool:
	if player == null or player.is_dead():
		return false
	var item := get_definition(item_id)
	if item == null or item.category != ItemDefinition.Category.CONSUMABLE or not has_item(item_id):
		return false
	var applied := false
	if item.heal_hp > 0.0 and player.health.current < player.health.max_health:
		player.health.heal(item.heal_hp)
		applied = true
	if item.restore_mana > 0.0 and player.mana.current < player.mana.max_mana:
		player.mana.restore(item.restore_mana)
		applied = true
	if not applied:
		return false
	remove_item(item_id, 1)
	item_used.emit(item)
	return true


func equip_item(item_id: StringName) -> bool:
	var item := get_definition(item_id)
	if item == null or item.category != ItemDefinition.Category.EQUIPMENT or not has_item(item_id):
		return false
	equipped_weapon_id = item_id
	equipment_changed.emit(item)
	changed.emit()
	return true


func unequip_weapon() -> void:
	if equipped_weapon_id == &"":
		return
	equipped_weapon_id = &""
	equipment_changed.emit(null)
	changed.emit()


func get_equipped_weapon() -> ItemDefinition:
	return get_definition(equipped_weapon_id) if equipped_weapon_id != &"" else null


func get_attack_bonus() -> float:
	var weapon := get_equipped_weapon()
	return weapon.attack_bonus if weapon != null else 0.0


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
	equipped_weapon_id = &""
	equipment_changed.emit(null)
	changed.emit()


func to_dict() -> Dictionary:
	var items_array: Array[Dictionary] = []
	for id: StringName in _counts.keys():
		items_array.append({"id": String(id), "count": int(_counts[id])})
	return {
		"items": items_array,
		"equipped_weapon": String(equipped_weapon_id),
	}


func from_dict(data: Dictionary) -> void:
	_counts.clear()
	equipped_weapon_id = &""
	var raw_items = data.get("items", [])
	if raw_items is Array:
		for entry in raw_items:
			if entry is Dictionary:
				var id := StringName(String(entry.get("id", "")))
				var count := int(entry.get("count", 0))
				var item := get_definition(id)
				if item != null and count > 0:
					_counts[id] = mini(count, item.max_stack)
	var eq := StringName(String(data.get("equipped_weapon", "")))
	if eq != &"" and has_item(eq) and get_definition(eq).category == ItemDefinition.Category.EQUIPMENT:
		equipped_weapon_id = eq
	equipment_changed.emit(get_equipped_weapon())
	changed.emit()
