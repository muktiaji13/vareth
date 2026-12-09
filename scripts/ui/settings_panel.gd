class_name SettingsPanel
extends PanelContainer
## Phase 9 Settings & Accessibility modal screen: audio volumes (dB), camera sensitivity/invert,
## screen shake & reduce-flashing accessibility toggles, and conflict-safe key rebinding.

signal closed
signal feedback_requested(message: String)

var _settings: SettingsManager
var _waiting_action: StringName = &""
var _list := VBoxContainer.new()
var _status_label := Label.new()
var _back_btn := Button.new()
var _reset_btn := Button.new()
var _tagged_controls: Dictionary = {} # String -> Control
var _pending_focus_tag := ""


func _init() -> void:
	visible = false
	process_mode = Node.PROCESS_MODE_ALWAYS
	anchor_left = 0.18
	anchor_top = 0.08
	anchor_right = 0.82
	anchor_bottom = 0.84
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.06, 0.08, 0.14, 0.96)
	style.border_color = Color(0.55, 0.7, 0.9, 0.85)
	style.set_border_width_all(2)
	style.set_corner_radius_all(8)
	style.set_content_margin_all(18)
	add_theme_stylebox_override(&"panel", style)

	var root := VBoxContainer.new()
	root.add_theme_constant_override(&"separation", 10)
	add_child(root)

	var top := HBoxContainer.new()
	root.add_child(top)
	var title := Label.new()
	title.text = "SETTINGS & ACCESSIBILITY"
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.add_theme_font_size_override(&"font_size", 22)
	top.add_child(title)
	_reset_btn.text = "Reset Defaults"
	_reset_btn.custom_minimum_size = Vector2(130, 32)
	_reset_btn.pressed.connect(_on_reset_defaults)
	top.add_child(_reset_btn)
	_back_btn.text = "Back"
	_back_btn.custom_minimum_size = Vector2(88, 32)
	_back_btn.pressed.connect(func() -> void: closed.emit())
	top.add_child(_back_btn)

	_status_label.add_theme_font_size_override(&"font_size", 13)
	_status_label.add_theme_color_override(&"font_color", Color(0.96, 0.86, 0.45))
	_status_label.text = "Changes save automatically."
	root.add_child(_status_label)

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.follow_focus = true
	root.add_child(scroll)

	_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_list.add_theme_constant_override(&"separation", 8)
	scroll.add_child(_list)


func bind(settings: SettingsManager) -> void:
	_settings = settings


func is_capturing_key() -> bool:
	return _waiting_action != &""


func open() -> void:
	_waiting_action = &""
	_pending_focus_tag = ""
	visible = true
	refresh()
	_back_btn.grab_focus()


func close() -> void:
	_waiting_action = &""
	visible = false


func _input(event: InputEvent) -> void:
	if not visible or _waiting_action == &"":
		return
	if event is InputEventKey and (event as InputEventKey).pressed and not event.is_echo():
		var kev := event as InputEventKey
		var code := kev.physical_keycode if kev.physical_keycode != KEY_NONE else kev.keycode
		get_viewport().set_input_as_handled()
		var target_act := _waiting_action
		_waiting_action = &""
		_pending_focus_tag = "rebind_" + String(target_act)
		if code == KEY_ESCAPE:
			_status_label.text = "Rebind cancelled."
			refresh()
			return
		var reason := _settings.get_reserved_reason(int(code))
		if not reason.is_empty():
			var key_name := OS.get_keycode_string(code as Key)
			_status_label.text = "Key [%s] is reserved for %s." % [key_name, reason]
			refresh()
			return
		var msg := _settings.rebind_key(target_act, int(code))
		if not msg.is_empty():
			_settings.save_to_disk()
			_status_label.text = msg
			feedback_requested.emit(msg)
		refresh()


func refresh() -> void:
	if not visible or _settings == null:
		return
	var focus_tag := _pending_focus_tag
	if focus_tag.is_empty() and get_viewport() != null:
		var owner := get_viewport().gui_get_focus_owner()
		if owner != null and owner.has_meta(&"focus_tag"):
			focus_tag = String(owner.get_meta(&"focus_tag"))
	_pending_focus_tag = ""

	_tagged_controls.clear()
	for child in _list.get_children():
		_list.remove_child(child)
		child.queue_free()

	_add_section("AUDIO & CAMERA")
	_add_step_row("master_volume", "Master Volume", "%d%%" % roundi(_settings.master_volume * 100.0),
			func() -> void: _adjust("master_volume", -0.1, "master_volume_minus"),
			func() -> void: _adjust("master_volume", 0.1, "master_volume_plus"))
	_add_step_row("sfx_volume", "SFX Volume", "%d%%" % roundi(_settings.sfx_volume * 100.0),
			func() -> void: _adjust("sfx_volume", -0.1, "sfx_volume_minus"),
			func() -> void: _adjust("sfx_volume", 0.1, "sfx_volume_plus"))
	_add_step_row("mouse_sensitivity", "Mouse Sensitivity", "%.4f" % _settings.mouse_sensitivity,
			func() -> void: _adjust("mouse_sensitivity", -0.0005, "mouse_sensitivity_minus"),
			func() -> void: _adjust("mouse_sensitivity", 0.0005, "mouse_sensitivity_plus"))
	_add_toggle_row("invert_y", "Invert Camera Y", _settings.invert_y, func() -> void:
			_pending_focus_tag = "invert_y"
			_settings.invert_y = not _settings.invert_y
			_commit("Invert Y: %s" % ("On" if _settings.invert_y else "Off")))

	_add_section("ACCESSIBILITY")
	_add_step_row("shake_strength", "Camera Shake", "%d%%" % roundi(_settings.shake_strength * 100.0),
			func() -> void: _adjust("shake_strength", -0.25, "shake_strength_minus"),
			func() -> void: _adjust("shake_strength", 0.25, "shake_strength_plus"))
	_add_toggle_row("reduce_flashing", "Reduce Enemy Hit Flashing", _settings.reduce_flashing, func() -> void:
			_pending_focus_tag = "reduce_flashing"
			_settings.reduce_flashing = not _settings.reduce_flashing
			_commit("Reduce Flashing: %s" % ("On" if _settings.reduce_flashing else "Off")))

	_add_section("CONTROLS (Click to Rebind)")
	for act in SettingsManager.REBINDABLE_ACTIONS:
		var row := HBoxContainer.new()
		row.add_theme_constant_override(&"separation", 8)
		var lbl := Label.new()
		lbl.text = String(SettingsManager.ACTION_LABELS.get(act, String(act)))
		lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(lbl)
		var btn := Button.new()
		btn.custom_minimum_size = Vector2(180, 28)
		if _waiting_action == act:
			btn.text = "Press key (Esc cancel)..."
		else:
			btn.text = "[%s]" % Hud.get_action_label(act)
		var tag := "rebind_" + String(act)
		btn.set_meta(&"focus_tag", tag)
		_tagged_controls[tag] = btn
		btn.pressed.connect(_start_rebind.bind(act))
		row.add_child(btn)
		_list.add_child(row)

	if not focus_tag.is_empty() and _tagged_controls.has(focus_tag):
		(_tagged_controls[focus_tag] as Control).grab_focus()
	elif get_viewport() != null and get_viewport().gui_get_focus_owner() == null:
		_back_btn.grab_focus()


func _add_section(text: String) -> void:
	var lbl := Label.new()
	lbl.text = text
	lbl.add_theme_font_size_override(&"font_size", 15)
	lbl.add_theme_color_override(&"font_color", Color(0.75, 0.88, 1.0))
	_list.add_child(lbl)


func _add_step_row(tag_prefix: String, label: String, value_str: String,
		on_minus: Callable, on_plus: Callable) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override(&"separation", 8)
	var lbl := Label.new()
	lbl.text = label
	lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(lbl)
	var minus := Button.new()
	minus.text = " - "
	minus.custom_minimum_size = Vector2(40, 28)
	minus.set_meta(&"focus_tag", tag_prefix + "_minus")
	_tagged_controls[tag_prefix + "_minus"] = minus
	minus.pressed.connect(on_minus)
	row.add_child(minus)
	var val := Label.new()
	val.text = value_str
	val.custom_minimum_size = Vector2(72, 28)
	val.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	val.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	row.add_child(val)
	var plus := Button.new()
	plus.text = " + "
	plus.custom_minimum_size = Vector2(40, 28)
	plus.set_meta(&"focus_tag", tag_prefix + "_plus")
	_tagged_controls[tag_prefix + "_plus"] = plus
	plus.pressed.connect(on_plus)
	row.add_child(plus)
	_list.add_child(row)


func _add_toggle_row(tag: String, label: String, state: bool, on_toggle: Callable) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override(&"separation", 8)
	var lbl := Label.new()
	lbl.text = label
	lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(lbl)
	var btn := Button.new()
	btn.text = "ON" if state else "OFF"
	btn.custom_minimum_size = Vector2(96, 28)
	btn.set_meta(&"focus_tag", tag)
	_tagged_controls[tag] = btn
	btn.pressed.connect(on_toggle)
	row.add_child(btn)
	_list.add_child(row)


func _adjust(prop: String, delta: float, focus_tag: String) -> void:
	_pending_focus_tag = focus_tag
	match prop:
		"master_volume":
			_settings.master_volume = clampf(snappedf(_settings.master_volume + delta, 0.05), 0.0, 1.0)
		"sfx_volume":
			_settings.sfx_volume = clampf(snappedf(_settings.sfx_volume + delta, 0.05), 0.0, 1.0)
		"mouse_sensitivity":
			_settings.mouse_sensitivity = clampf(snappedf(_settings.mouse_sensitivity + delta, 0.0005), 0.0005, 0.01)
		"shake_strength":
			_settings.shake_strength = clampf(snappedf(_settings.shake_strength + delta, 0.05), 0.0, 1.0)
	_commit("Settings updated.")


func _start_rebind(action: StringName) -> void:
	_waiting_action = action
	_pending_focus_tag = "rebind_" + String(action)
	_status_label.text = "Press a new key for %s (Esc to cancel)..." % SettingsManager.ACTION_LABELS[action]
	refresh()


func _on_reset_defaults() -> void:
	_waiting_action = &""
	_settings.reset_defaults()
	_commit("Settings reset to defaults.")
	_reset_btn.grab_focus()


func _commit(msg: String) -> void:
	_settings.changed.emit()
	_settings.save_to_disk()
	_status_label.text = msg
	refresh()
