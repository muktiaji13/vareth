class_name QuestJournalPanel
extends PanelContainer
## Quest Journal panel (J): shows active quests with objective checkmarks and completed quests.

signal closed

var _quests: QuestSystem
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
	bg.border_color = Color(0.75, 0.66, 0.42, 0.85)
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
	title.text = "QUEST JOURNAL"
	title.add_theme_font_size_override(&"font_size", 22)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(title)
	_close_btn.text = "Close [J]"
	_close_btn.pressed.connect(func() -> void: closed.emit())
	header.add_child(_close_btn)

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.follow_focus = true
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	root.add_child(scroll)
	_list_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_list_box.add_theme_constant_override(&"separation", 12)
	scroll.add_child(_list_box)


func bind(quests: QuestSystem) -> void:
	_quests = quests
	if _quests != null and not _quests.changed.is_connected(refresh):
		_quests.changed.connect(refresh)


func open() -> void:
	visible = true
	refresh()
	_close_btn.grab_focus()


func close() -> void:
	visible = false


func refresh() -> void:
	if not visible or _quests == null:
		return
	for child in _list_box.get_children():
		child.queue_free()
	var active := _quests.get_active_quests()
	var completed := _quests.get_completed_quests()
	if active.is_empty() and completed.is_empty():
		var empty := Label.new()
		empty.text = "No quests yet. Speak with Elder Rowan or Kael in Eldoria Village."
		empty.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_list_box.add_child(empty)
		return
	if not active.is_empty():
		_add_section("Active Quests", active, false)
	if not completed.is_empty():
		_add_section("Completed Quests", completed, true)


func _add_section(heading: String, quests: Array[QuestDefinition], done: bool) -> void:
	var h := Label.new()
	h.text = heading
	h.add_theme_font_size_override(&"font_size", 17)
	h.add_theme_color_override(&"font_color", Color(0.65, 0.9, 0.65) if done else Color(1.0, 0.86, 0.42))
	_list_box.add_child(h)
	for quest in quests:
		var box := VBoxContainer.new()
		box.add_theme_constant_override(&"separation", 4)
		_list_box.add_child(box)
		var q_title := Label.new()
		var branch := _quests.get_completed_branch(quest.id)
		var branch_tag := ""
		if done and not branch.is_empty():
			branch_tag = " — [%s]" % ("Restoration Order" if branch == "restoration" else "Free Arcanists" if branch == "arcanists" else branch.capitalize())
		q_title.text = ("• [Main] " if quest.is_main else "• [Side] ") + quest.title + branch_tag
		q_title.add_theme_font_size_override(&"font_size", 16)
		box.add_child(q_title)
		var desc := Label.new()
		desc.text = quest.description
		desc.add_theme_font_size_override(&"font_size", 13)
		desc.add_theme_color_override(&"font_color", Color(0.78, 0.82, 0.9))
		desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		box.add_child(desc)
		for obj in quest.objectives:
			var is_done := _quests.is_objective_done(quest.id, obj)
			var progress := _quests.get_objective_progress(quest.id, obj.id)
			var count_str := " (%d/%d)" % [progress, obj.required_count] if obj.required_count > 1 else ""
			var line := Label.new()
			line.text = "   [%s] %s%s" % ["x" if is_done else " ", obj.description, count_str]
			line.add_theme_font_size_override(&"font_size", 13)
			line.add_theme_color_override(&"font_color", Color(0.6, 0.92, 0.65) if is_done else Color(0.95, 0.95, 0.95))
			box.add_child(line)
