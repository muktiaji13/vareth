class_name CraftingPanel
extends PanelContainer
## Eldoria Forge & Alchemy crafting modal panel.

signal closed
signal crafted_feedback(text: String)

var _crafting: CraftingSystem
var _inventory: InventorySystem
var _list_box := VBoxContainer.new()
var _close_btn := Button.new()


func _init() -> void:
	visible = false
	process_mode = Node.PROCESS_MODE_ALWAYS
	anchor_left = 0.20
	anchor_right = 0.80
	anchor_top = 0.14
	anchor_bottom = 0.86
	offset_left = 0.0
	offset_top = 0.0
	offset_right = 0.0
	offset_bottom = 0.0

	var bg := StyleBoxFlat.new()
	bg.bg_color = Color(0.09, 0.08, 0.12, 0.96)
	bg.border_color = Color(0.95, 0.62, 0.28, 0.88)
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
	title.text = "ELDORIA FORGE & ALCHEMY"
	title.add_theme_font_size_override(&"font_size", 21)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(title)
	_close_btn.text = "Close [Esc]"
	_close_btn.pressed.connect(func() -> void: closed.emit())
	header.add_child(_close_btn)

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.follow_focus = true
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	root.add_child(scroll)
	_list_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_list_box.add_theme_constant_override(&"separation", 10)
	scroll.add_child(_list_box)


func bind(crafting: CraftingSystem, inventory: InventorySystem) -> void:
	_crafting = crafting
	_inventory = inventory
	if _inventory != null and not _inventory.changed.is_connected(refresh):
		_inventory.changed.connect(refresh)


func open() -> void:
	visible = true
	refresh()
	_focus_first()


func close() -> void:
	visible = false


func refresh() -> void:
	if not visible or _crafting == null or _inventory == null:
		return
	for child in _list_box.get_children():
		_list_box.remove_child(child)
		child.queue_free()
	for recipe in _crafting.get_recipes():
		var row := HBoxContainer.new()
		row.add_theme_constant_override(&"separation", 10)
		_list_box.add_child(row)

		var out_def := _inventory.get_definition(recipe.output_item_id)
		var swatch := ColorRect.new()
		swatch.color = out_def.icon_color if out_def != null else Color.WHITE
		swatch.custom_minimum_size = Vector2(18, 44)
		row.add_child(swatch)

		var info := VBoxContainer.new()
		info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(info)
		var name_lbl := Label.new()
		name_lbl.text = recipe.display_name
		name_lbl.add_theme_font_size_override(&"font_size", 15)
		info.add_child(name_lbl)
		var desc_lbl := Label.new()
		desc_lbl.text = recipe.description
		desc_lbl.add_theme_font_size_override(&"font_size", 12)
		desc_lbl.add_theme_color_override(&"font_color", Color(0.78, 0.82, 0.9))
		desc_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		info.add_child(desc_lbl)

		var parts: Array[String] = []
		for raw_id in recipe.ingredients.keys():
			var ing_id := StringName(String(raw_id))
			var need := int(recipe.ingredients[raw_id])
			var have := _inventory.get_count(ing_id)
			var ing_def := _inventory.get_definition(ing_id)
			var ing_name := ing_def.display_name if ing_def != null else String(ing_id)
			parts.append("%s %d/%d" % [ing_name, have, need])
		var req_lbl := Label.new()
		req_lbl.text = "Needs: " + ", ".join(parts)
		req_lbl.add_theme_font_size_override(&"font_size", 12)
		var has_mats := _crafting.has_ingredients(recipe, _inventory)
		var has_space := _crafting.has_output_space(recipe, _inventory)
		var craftable := has_mats and has_space
		req_lbl.add_theme_color_override(&"font_color", Color(0.58, 0.92, 0.62) if has_mats else Color(0.92, 0.52, 0.48))
		info.add_child(req_lbl)

		var btn := Button.new()
		if not has_space:
			btn.text = "Owned" if out_def != null and out_def.max_stack == 1 else "Pack Full"
		else:
			btn.text = "Craft"
		btn.custom_minimum_size = Vector2(92, 34)
		btn.disabled = not craftable
		btn.pressed.connect(func() -> void:
			if _crafting.craft(recipe, _inventory):
				crafted_feedback.emit("Crafted: " + recipe.display_name)
		)
		row.add_child(btn)
	if visible:
		_focus_first()


func _focus_first() -> void:
	for row in _list_box.get_children():
		for child in row.get_children():
			if child is Button and not (child as Button).disabled:
				(child as Button).grab_focus()
				return
	_close_btn.grab_focus()
