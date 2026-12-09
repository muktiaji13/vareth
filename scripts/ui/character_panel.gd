class_name CharacterPanel
extends PanelContainer
## Character Sheet, Attributes & 4-Branch Skill Tree modal panel (K).

signal closed
signal feedback_requested(text: String)

const BRANCH_TITLES: Dictionary = {
	SkillNodeDefinition.Branch.MAGIC: "Magic Mastery",
	SkillNodeDefinition.Branch.COMBAT: "Combat Mastery",
	SkillNodeDefinition.Branch.EXPLORATION: "Exploration",
	SkillNodeDefinition.Branch.SURVIVAL: "Survival",
}
const ATTR_LABELS: Dictionary = {
	&"vitality": "Vitality (+12 HP, +0.5 Armor)",
	&"intelligence": "Intelligence (+10 Mana, +1.5 Spell Dmg)",
	&"agility": "Agility (+2.5% Speed, Dodge CD, +0.8 Melee)",
	&"strength": "Strength (+2.0 Melee Dmg)",
}

var _progression: ProgressionSystem
var _inventory: InventorySystem
var _header_label := Label.new()
var _attr_points_label := Label.new()
var _skill_points_label := Label.new()
var _stats_label := Label.new()
var _attr_box := VBoxContainer.new()
var _skill_box := VBoxContainer.new()
var _close_btn := Button.new()


func _init() -> void:
	visible = false
	process_mode = Node.PROCESS_MODE_ALWAYS
	anchor_left = 0.10
	anchor_right = 0.90
	anchor_top = 0.14
	anchor_bottom = 0.86
	offset_left = 0.0
	offset_top = 0.0
	offset_right = 0.0
	offset_bottom = 0.0

	var bg := StyleBoxFlat.new()
	bg.bg_color = Color(0.08, 0.09, 0.13, 0.96)
	bg.border_color = Color(0.55, 0.72, 0.92, 0.85)
	bg.set_border_width_all(2)
	bg.set_corner_radius_all(8)
	bg.set_content_margin_all(18)
	add_theme_stylebox_override(&"panel", bg)

	var root := VBoxContainer.new()
	root.add_theme_constant_override(&"separation", 10)
	add_child(root)

	var top := HBoxContainer.new()
	root.add_child(top)
	_header_label.text = "CHARACTER & SKILLS"
	_header_label.add_theme_font_size_override(&"font_size", 21)
	_header_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(_header_label)
	_close_btn.text = "Close [K]"
	_close_btn.pressed.connect(func() -> void: closed.emit())
	top.add_child(_close_btn)

	var cols := HBoxContainer.new()
	cols.size_flags_vertical = Control.SIZE_EXPAND_FILL
	cols.add_theme_constant_override(&"separation", 18)
	root.add_child(cols)

	# Left column: Attributes + Derived Stats
	var left := VBoxContainer.new()
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left.size_flags_stretch_ratio = 0.95
	left.add_theme_constant_override(&"separation", 8)
	cols.add_child(left)

	_attr_points_label.add_theme_font_size_override(&"font_size", 15)
	_attr_points_label.add_theme_color_override(&"font_color", Color(1.0, 0.86, 0.42))
	left.add_child(_attr_points_label)

	_attr_box.add_theme_constant_override(&"separation", 6)
	left.add_child(_attr_box)

	var stats_heading := Label.new()
	stats_heading.text = "Derived Stats"
	stats_heading.add_theme_font_size_override(&"font_size", 16)
	stats_heading.add_theme_color_override(&"font_color", Color(0.7, 0.86, 1.0))
	left.add_child(stats_heading)

	_stats_label.add_theme_font_size_override(&"font_size", 13)
	_stats_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	left.add_child(_stats_label)

	# Right column: 4-Branch Skill Tree
	var right := VBoxContainer.new()
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right.size_flags_stretch_ratio = 1.25
	right.add_theme_constant_override(&"separation", 8)
	cols.add_child(right)

	_skill_points_label.add_theme_font_size_override(&"font_size", 15)
	_skill_points_label.add_theme_color_override(&"font_color", Color(0.62, 0.92, 0.72))
	right.add_child(_skill_points_label)

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.follow_focus = true
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	right.add_child(scroll)
	_skill_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_skill_box.add_theme_constant_override(&"separation", 8)
	scroll.add_child(_skill_box)


func bind(progression: ProgressionSystem, inventory: InventorySystem) -> void:
	_progression = progression
	_inventory = inventory
	if _progression != null and not _progression.changed.is_connected(refresh):
		_progression.changed.connect(refresh)
	if _inventory != null and not _inventory.changed.is_connected(refresh):
		_inventory.changed.connect(refresh)


func open() -> void:
	visible = true
	refresh()
	_focus_first()


func close() -> void:
	visible = false


func refresh() -> void:
	if not visible or _progression == null:
		return
	var next_xp := _progression.get_xp_to_next()
	var xp_str := "MAX" if next_xp <= 0 else "%d / %d XP" % [_progression.xp, next_xp]
	_header_label.text = "CHARACTER — Level %d (%s)" % [_progression.level, xp_str]
	_attr_points_label.text = "Attributes — %d point(s) available" % _progression.attribute_points
	_skill_points_label.text = "Skill Tree — %d skill point(s) available" % _progression.skill_points

	_clear_box(_attr_box)
	for attr in ProgressionSystem.ATTRIBUTE_KEYS:
		var row := HBoxContainer.new()
		row.add_theme_constant_override(&"separation", 8)
		_attr_box.add_child(row)
		var lbl := Label.new()
		lbl.text = "%s: %d" % [String(ATTR_LABELS[attr]), int(_progression.attributes.get(attr, 0))]
		lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		lbl.add_theme_font_size_override(&"font_size", 13)
		row.add_child(lbl)
		var btn := Button.new()
		btn.text = "+1"
		btn.custom_minimum_size = Vector2(46, 28)
		btn.disabled = _progression.attribute_points <= 0
		btn.pressed.connect(func() -> void:
			if _progression.spend_attribute(attr):
				feedback_requested.emit("Increased " + String(attr).capitalize())
		)
		row.add_child(btn)

	var stats := _progression.compute_stats(_inventory)
	_stats_label.text = "Max HP: %d   |   Max Mana: %d (%.1f/s)\nArmor: %.1f   |   Potion Power: %d%%\nMelee Bonus: +%.1f (x%.2f)\nSpell Bonus: +%.1f (x%.2f)   |   Mana Cost: %d%%\nMove Speed: %d%%   |   Dodge CD: %d%%" % [
		int(round(float(stats["max_health"]))),
		int(round(float(stats["max_mana"]))),
		float(stats["mana_regen"]),
		float(stats["armor"]),
		int(round(float(stats["potion_mult"]) * 100.0)),
		float(stats["melee_flat"]),
		float(stats["melee_mult"]),
		float(stats["spell_flat"]),
		float(stats["spell_mult"]),
		int(round(float(stats["mana_cost_mult"]) * 100.0)),
		int(round(float(stats["move_speed_mult"]) * 100.0)),
		int(round(float(stats["dodge_cd_mult"]) * 100.0)),
	]

	_clear_box(_skill_box)
	for branch_enum in [SkillNodeDefinition.Branch.MAGIC, SkillNodeDefinition.Branch.COMBAT,
			SkillNodeDefinition.Branch.EXPLORATION, SkillNodeDefinition.Branch.SURVIVAL]:
		var heading := Label.new()
		heading.text = String(BRANCH_TITLES[branch_enum])
		heading.add_theme_font_size_override(&"font_size", 14)
		heading.add_theme_color_override(&"font_color", Color(0.95, 0.85, 0.45))
		_skill_box.add_child(heading)
		for skill in _progression.get_all_skills():
			if skill.branch != branch_enum:
				continue
			var row := HBoxContainer.new()
			row.add_theme_constant_override(&"separation", 8)
			_skill_box.add_child(row)
			var info := VBoxContainer.new()
			info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			row.add_child(info)
			var title := Label.new()
			var owned := _progression.has_skill(skill.id)
			title.text = skill.display_name + (" [UNLOCKED]" if owned else " (%d pt)" % skill.cost)
			title.add_theme_font_size_override(&"font_size", 14)
			if owned:
				title.add_theme_color_override(&"font_color", Color(0.55, 0.95, 0.62))
			info.add_child(title)
			var desc := Label.new()
			desc.text = skill.description
			desc.add_theme_font_size_override(&"font_size", 12)
			desc.add_theme_color_override(&"font_color", Color(0.78, 0.82, 0.9))
			desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			info.add_child(desc)
			var btn := Button.new()
			btn.custom_minimum_size = Vector2(96, 30)
			if owned:
				btn.text = "Learned"
				btn.disabled = true
			elif _progression.can_unlock_skill(skill.id):
				btn.text = "Unlock"
				btn.pressed.connect(func() -> void:
					if _progression.unlock_skill(skill.id):
						feedback_requested.emit("Learned skill: " + skill.display_name)
				)
			else:
				var prereq := _progression.get_skill(skill.prerequisite_id)
				btn.text = "Locked" if prereq != null and not _progression.has_skill(skill.prerequisite_id) else "Need pt"
				btn.disabled = true
			row.add_child(btn)
	if visible:
		_focus_first()


func _clear_box(box: VBoxContainer) -> void:
	for child in box.get_children():
		box.remove_child(child)
		child.queue_free()


func _focus_first() -> void:
	for box in [_attr_box, _skill_box]:
		for row in box.get_children():
			for child in row.get_children():
				if child is Button and not (child as Button).disabled:
					(child as Button).grab_focus()
					return
	_close_btn.grab_focus()
