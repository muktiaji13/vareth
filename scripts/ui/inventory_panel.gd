class_name InventoryPanel
extends PanelContainer
## Compact modal inventory panel (Tab): shows stacks, descriptions, Use (consumables), Equip/Unequip.

signal closed
signal item_used_feedback(message: String)

var _inventory: InventorySystem
var _player: PlayerController
var _equipped_label := Label.new()
var _list_box := VBoxContainer.new()
var _close_btn := Button.new()


func _init() -> void:
	visible = false
	process_mode = Node.PROCESS_MODE_ALWAYS
	anchor_left = 0.22
	anchor_right = 0.78
	anchor_top = 0.14
	anchor_bottom = 0.86
	offset_left = 0.0
	offset_top = 0.0
	offset_right = 0.0
	offset_bottom = 0.0

	var bg := StyleBoxFlat.new()
	bg.bg_color = Color(0.08, 0.09, 0.13, 0.95)
	bg.border_color = Color(0.55, 0.65, 0.85, 0.85)
	bg.set_border_width_all(2)
	bg.set_corner_radius_all(8)
	bg.set_content_margin_all(18)
	add_theme_stylebox_override(&"panel", bg)

	var root := VBoxContainer.new()
	root.add_theme_constant_override(&"separation", 10)
	add_child(root)

	var header := HBoxContainer.new()
	root.add_child(header)
	var title := Label.new()
	title.text = "INVENTORY"
	title.add_theme_font_size_override(&"font_size", 22)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(title)
	_close_btn.text = "Close [Tab]"
	_close_btn.pressed.connect(func() -> void: closed.emit())
	header.add_child(_close_btn)

	_equipped_label.add_theme_font_size_override(&"font_size", 13)
	_equipped_label.add_theme_color_override(&"font_color", Color(1.0, 0.86, 0.45))
	_equipped_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	root.add_child(_equipped_label)

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.follow_focus = true
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	root.add_child(scroll)
	_list_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_list_box.add_theme_constant_override(&"separation", 8)
	scroll.add_child(_list_box)


func bind(inventory: InventorySystem, player: PlayerController) -> void:
	_inventory = inventory
	_player = player
	if _inventory != null and not _inventory.changed.is_connected(refresh):
		_inventory.changed.connect(refresh)


func open() -> void:
	visible = true
	refresh()
	_focus_first()


func close() -> void:
	visible = false


func refresh() -> void:
	if not visible or _inventory == null:
		return
	var slot_parts: Array[String] = []
	for pair in [
		["Weapon", ItemDefinition.EquipSlot.WEAPON],
		["Armor", ItemDefinition.EquipSlot.ARMOR],
		["Accessory", ItemDefinition.EquipSlot.ACCESSORY],
		["Catalyst", ItemDefinition.EquipSlot.CATALYST],
	]:
		var eq := _inventory.get_equipped_in_slot(pair[1])
		slot_parts.append("%s: %s" % [pair[0], eq.display_name if eq != null else "None"])
	_equipped_label.text = "  |  ".join(slot_parts)
	for child in _list_box.get_children():
		_list_box.remove_child(child)
		child.queue_free()
	var entries := _inventory.get_entries()
	if entries.is_empty():
		var empty := Label.new()
		empty.text = "Your pack is empty. Explore Eldoria, open chests, or defeat enemies."
		empty.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_list_box.add_child(empty)
		return
	for entry in entries:
		var item: ItemDefinition = entry["item"]
		var count: int = entry["count"]
		var row := HBoxContainer.new()
		row.add_theme_constant_override(&"separation", 10)
		_list_box.add_child(row)

		var swatch := ColorRect.new()
		swatch.color = item.icon_color
		swatch.custom_minimum_size = Vector2(18, 36)
		row.add_child(swatch)

		var info := VBoxContainer.new()
		info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(info)
		var name_lbl := Label.new()
		var eq_tag := " [EQUIPPED]" if _inventory.is_equipped(item.id) else ""
		name_lbl.text = "%s x%d%s" % [item.display_name, count, eq_tag]
		name_lbl.add_theme_font_size_override(&"font_size", 16)
		info.add_child(name_lbl)
		var desc_lbl := Label.new()
		desc_lbl.text = item.description
		desc_lbl.add_theme_font_size_override(&"font_size", 12)
		desc_lbl.add_theme_color_override(&"font_color", Color(0.78, 0.82, 0.9))
		desc_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		info.add_child(desc_lbl)

		if item.category == ItemDefinition.Category.CONSUMABLE:
			var use_btn := Button.new()
			use_btn.text = "Use"
			use_btn.custom_minimum_size = Vector2(90, 32)
			use_btn.pressed.connect(func() -> void:
				if _inventory.use_item(item.id, _player):
					item_used_feedback.emit("Used " + item.display_name)
				else:
					item_used_feedback.emit("Already full!")
			)
			row.add_child(use_btn)
		elif item.category == ItemDefinition.Category.EQUIPMENT:
			var eq_btn := Button.new()
			var equipped := _inventory.is_equipped(item.id)
			eq_btn.text = "Unequip" if equipped else "Equip"
			eq_btn.custom_minimum_size = Vector2(90, 32)
			eq_btn.pressed.connect(func() -> void:
				if _inventory.is_equipped(item.id):
					_inventory.unequip_slot(item.equip_slot)
					item_used_feedback.emit("Unequipped " + item.display_name)
				elif _inventory.equip_item(item.id):
					item_used_feedback.emit("Equipped " + item.display_name)
			)
			row.add_child(eq_btn)
	if visible:
		_focus_first()


func _focus_first() -> void:
	for row in _list_box.get_children():
		for child in row.get_children():
			if child is Button:
				(child as Button).grab_focus()
				return
	_close_btn.grab_focus()
