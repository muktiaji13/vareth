class_name SpellbookPanel
extends PanelContainer
## Phase 7 Magic & Spellbook modal screen (G): inspect all 6 elemental spells, customize slots
## Q/R/F/C, upgrade spell ranks (1 -> 3) using Skill Points, and browse Elemental Combinations.

signal closed
signal feedback_requested(message: String)

var _caster: SpellCaster
var _progression: ProgressionSystem
var _focused_spell_id: StringName = &""
var _header_label := Label.new()
var _loadout_label := Label.new()
var _list := VBoxContainer.new()
var _close_btn := Button.new()


func _init() -> void:
	visible = false
	process_mode = Node.PROCESS_MODE_ALWAYS
	anchor_left = 0.14
	anchor_top = 0.10
	anchor_right = 0.86
	anchor_bottom = 0.86
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.06, 0.08, 0.14, 0.96)
	style.border_color = Color(0.42, 0.62, 0.9, 0.85)
	style.set_border_width_all(2)
	style.set_corner_radius_all(8)
	style.set_content_margin_all(18)
	add_theme_stylebox_override(&"panel", style)

	var root := VBoxContainer.new()
	root.add_theme_constant_override(&"separation", 10)
	add_child(root)

	var top := HBoxContainer.new()
	root.add_child(top)
	_header_label.text = "MAGIC & SPELLBOOK"
	_header_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_header_label.add_theme_font_size_override(&"font_size", 22)
	top.add_child(_header_label)
	_close_btn.text = "Close"
	_close_btn.custom_minimum_size = Vector2(96, 32)
	_close_btn.pressed.connect(func() -> void: closed.emit())
	top.add_child(_close_btn)

	_loadout_label.add_theme_font_size_override(&"font_size", 14)
	_loadout_label.add_theme_color_override(&"font_color", Color(0.75, 0.88, 1.0))
	_loadout_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	root.add_child(_loadout_label)

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.follow_focus = true
	root.add_child(scroll)

	_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_list.add_theme_constant_override(&"separation", 8)
	scroll.add_child(_list)


func bind(caster: SpellCaster, progression: ProgressionSystem) -> void:
	if _caster != null and is_instance_valid(_caster) and _caster.loadout_changed.is_connected(refresh):
		_caster.loadout_changed.disconnect(refresh)
	if _progression != null and is_instance_valid(_progression) and _progression.changed.is_connected(refresh):
		_progression.changed.disconnect(refresh)
	_caster = caster
	_progression = progression
	if _caster != null:
		_caster.loadout_changed.connect(refresh)
	if _progression != null:
		_progression.changed.connect(refresh)


func open() -> void:
	visible = true
	_focused_spell_id = &""
	refresh()
	_focus_target_control()


func close() -> void:
	visible = false


func refresh() -> void:
	if not visible or _caster == null:
		return
	var sp := _progression.skill_points if _progression != null else 0
	_header_label.text = "MAGIC & SPELLBOOK  —  Skill Points: %d" % sp

	var slot_keys: Array[String] = []
	var slot_parts: Array[String] = []
	for i in PlayerInput.SPELL_ACTIONS.size():
		var k := Hud.get_action_label(PlayerInput.SPELL_ACTIONS[i])
		slot_keys.append(k)
		var s := _caster.get_spell(i)
		slot_parts.append("[%s] %s" % [k, s.display_name if s != null else "Empty"])
	_loadout_label.text = "Active Loadout:  " + "   |   ".join(slot_parts)

	for child in _list.get_children():
		_list.remove_child(child)
		child.queue_free()

	var spells_hdr := Label.new()
	spells_hdr.text = "SPELLS (6 Elements — Assign to Slots or Upgrade Rank 1 -> 3)"
	spells_hdr.add_theme_font_size_override(&"font_size", 15)
	spells_hdr.add_theme_color_override(&"font_color", Color(0.95, 0.85, 0.45))
	_list.add_child(spells_hdr)

	for spell in _caster.get_all_spells():
		var row := _build_spell_row(spell, slot_keys)
		row.set_meta(&"spell_id", spell.id)
		_list.add_child(row)

	if _caster.combo_system != null:
		var combo_hdr := Label.new()
		combo_hdr.text = "ELEMENTAL COMBINATIONS (Data-Driven Reactions)"
		combo_hdr.add_theme_font_size_override(&"font_size", 15)
		combo_hdr.add_theme_color_override(&"font_color", Color(0.7, 0.92, 1.0))
		_list.add_child(combo_hdr)
		for combo in _caster.combo_system.get_combos():
			var lbl := Label.new()
			lbl.text = "• %s — %s (+%d bonus dmg, %.1fs CD)" % [
					combo.display_name, combo.description, int(combo.bonus_damage), combo.combo_cooldown]
			lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			lbl.add_theme_font_size_override(&"font_size", 13)
			lbl.add_theme_color_override(&"font_color", combo.vfx_color.lerp(Color.WHITE, 0.4))
			_list.add_child(lbl)
	_focus_target_control()


func _build_spell_row(spell: SpellDefinition, slot_keys: Array[String]) -> Control:
	var panel := PanelContainer.new()
	var st := StyleBoxFlat.new()
	st.bg_color = Color(0.11, 0.14, 0.22, 0.92)
	st.border_color = spell.color.lerp(Color(0.3, 0.35, 0.45), 0.35)
	st.set_border_width_all(1)
	st.set_corner_radius_all(5)
	st.set_content_margin_all(10)
	panel.add_theme_stylebox_override(&"panel", st)

	var hbox := HBoxContainer.new()
	hbox.add_theme_constant_override(&"separation", 10)
	panel.add_child(hbox)

	var info := VBoxContainer.new()
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hbox.add_child(info)

	var rank := _progression.get_spell_rank(spell.id) if _progression != null else 1
	var cost := _caster.get_effective_mana_cost(spell)
	var cd := _caster.get_effective_cooldown(spell)
	var title := Label.new()
	title.text = "[%s] %s  (Rank %d/%d • %s • %.1f Mana • %.1fs CD)" % [
		String(spell.element).to_upper(), spell.display_name, rank, ProgressionSystem.MAX_SPELL_RANK,
		spell.get_kind_label(), cost, cd,
	]
	title.add_theme_font_size_override(&"font_size", 15)
	title.add_theme_color_override(&"font_color", spell.color.lerp(Color.WHITE, 0.35))
	title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	info.add_child(title)

	var desc := Label.new()
	desc.text = spell.description
	desc.add_theme_font_size_override(&"font_size", 13)
	desc.add_theme_color_override(&"font_color", Color(0.84, 0.87, 0.93))
	desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	info.add_child(desc)

	var actions := VBoxContainer.new()
	actions.add_theme_constant_override(&"separation", 4)
	hbox.add_child(actions)

	var slots_row := HBoxContainer.new()
	slots_row.add_theme_constant_override(&"separation", 4)
	actions.add_child(slots_row)
	for i in slot_keys.size():
		var equipped_here := _caster.get_spell(i) == spell
		var btn := Button.new()
		btn.text = ("[%s]" % slot_keys[i]) if equipped_here else slot_keys[i]
		btn.custom_minimum_size = Vector2(40, 28)
		btn.disabled = equipped_here
		btn.pressed.connect(_on_assign_slot.bind(i, spell))
		slots_row.add_child(btn)

	var up_btn := Button.new()
	up_btn.custom_minimum_size = Vector2(168, 28)
	if rank >= ProgressionSystem.MAX_SPELL_RANK:
		up_btn.text = "Max Rank"
		up_btn.disabled = true
	else:
		up_btn.text = "Upgrade -> R%d (1 SP)" % (rank + 1)
		up_btn.disabled = _progression == null or not _progression.can_upgrade_spell(spell.id)
		up_btn.pressed.connect(_on_upgrade_spell.bind(spell))
	actions.add_child(up_btn)
	return panel


func _on_assign_slot(slot: int, spell: SpellDefinition) -> void:
	if _caster == null:
		return
	_focused_spell_id = spell.id
	_caster.set_slot(slot, spell) # loadout_changed triggers refresh() once
	var key := Hud.get_action_label(PlayerInput.SPELL_ACTIONS[slot])
	feedback_requested.emit("Assigned %s to [%s]" % [spell.display_name, key])


func _on_upgrade_spell(spell: SpellDefinition) -> void:
	if _progression != null:
		_focused_spell_id = spell.id
		if _progression.upgrade_spell(spell.id): # progression.changed triggers refresh() once
			var new_rank := _progression.get_spell_rank(spell.id)
			feedback_requested.emit("%s upgraded to Rank %d!" % [spell.display_name, new_rank])


func _focus_target_control() -> void:
	if _focused_spell_id != &"":
		for row in _list.get_children():
			if row.get_meta(&"spell_id", &"") == _focused_spell_id:
				for btn in _find_buttons(row):
					if not btn.disabled:
						btn.grab_focus()
						return
	for row in _list.get_children():
		for btn in _find_buttons(row):
			if not btn.disabled:
				btn.grab_focus()
				return
	_close_btn.grab_focus()


func _find_buttons(node: Node) -> Array[Button]:
	var out: Array[Button] = []
	for child in node.get_children():
		if child is Button:
			out.append(child as Button)
		else:
			out.append_array(_find_buttons(child))
	return out
