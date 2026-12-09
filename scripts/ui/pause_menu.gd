class_name PauseMenu
extends PanelContainer
## Pause menu (Esc / Start): Resume, Save Game, Load Game, Quit.

signal resume_requested
signal save_requested
signal load_requested
signal settings_requested
signal quit_requested

var _resume_btn := Button.new()
var _save_btn := Button.new()
var _load_btn := Button.new()
var _settings_btn := Button.new()
var _quit_btn := Button.new()
var _status_label := Label.new()


func _init() -> void:
	visible = false
	process_mode = Node.PROCESS_MODE_ALWAYS
	anchor_left = 0.36
	anchor_right = 0.64
	anchor_top = 0.28
	anchor_bottom = 0.74
	offset_left = 0.0
	offset_top = 0.0
	offset_right = 0.0
	offset_bottom = 0.0

	var bg := StyleBoxFlat.new()
	bg.bg_color = Color(0.07, 0.08, 0.12, 0.95)
	bg.border_color = Color(0.55, 0.62, 0.8, 0.85)
	bg.set_border_width_all(2)
	bg.set_corner_radius_all(8)
	bg.set_content_margin_all(20)
	add_theme_stylebox_override(&"panel", bg)

	var vbox := VBoxContainer.new()
	vbox.alignment = BoxContainer.ALIGNMENT_CENTER
	vbox.add_theme_constant_override(&"separation", 10)
	add_child(vbox)

	var title := Label.new()
	title.text = "PAUSED"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override(&"font_size", 24)
	vbox.add_child(title)

	_resume_btn.text = "Resume"
	_resume_btn.pressed.connect(func() -> void: resume_requested.emit())
	vbox.add_child(_resume_btn)

	_save_btn.text = "Save Game"
	_save_btn.pressed.connect(func() -> void: save_requested.emit())
	vbox.add_child(_save_btn)

	_load_btn.text = "Load Game"
	_load_btn.pressed.connect(func() -> void: load_requested.emit())
	vbox.add_child(_load_btn)

	_settings_btn.text = "Settings"
	_settings_btn.pressed.connect(func() -> void: settings_requested.emit())
	vbox.add_child(_settings_btn)

	_quit_btn.text = "Quit"
	_quit_btn.pressed.connect(func() -> void: quit_requested.emit())
	vbox.add_child(_quit_btn)

	_status_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_status_label.add_theme_font_size_override(&"font_size", 13)
	_status_label.add_theme_color_override(&"font_color", Color(0.75, 0.92, 0.78))
	vbox.add_child(_status_label)


func open(has_save_file: bool, can_save: bool = true) -> void:
	visible = true
	_save_btn.disabled = not can_save
	_load_btn.disabled = not has_save_file
	_status_label.text = ""
	_resume_btn.grab_focus()


func close() -> void:
	visible = false


func set_status(text: String, has_save_file: bool) -> void:
	_status_label.text = text
	_load_btn.disabled = not has_save_file
