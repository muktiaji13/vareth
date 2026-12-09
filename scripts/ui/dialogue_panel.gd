class_name DialoguePanel
extends PanelContainer
## Bottom-anchored branching dialogue UI. Works with mouse, keyboard, and gamepad focus.

signal dialogue_finished

var _runner: DialogueRunner
var _speaker_label := Label.new()
var _line_label := Label.new()
var _choices_box := VBoxContainer.new()


func _init() -> void:
	visible = false
	process_mode = Node.PROCESS_MODE_ALWAYS
	anchor_left = 0.16
	anchor_right = 0.84
	anchor_top = 0.50
	anchor_bottom = 0.85
	offset_left = 0.0
	offset_top = 0.0
	offset_right = 0.0
	offset_bottom = 0.0

	var bg := StyleBoxFlat.new()
	bg.bg_color = Color(0.08, 0.09, 0.14, 0.94)
	bg.border_color = Color(0.55, 0.62, 0.82, 0.85)
	bg.set_border_width_all(2)
	bg.set_corner_radius_all(8)
	bg.set_content_margin_all(18)
	add_theme_stylebox_override(&"panel", bg)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override(&"separation", 10)
	add_child(vbox)

	_speaker_label.add_theme_font_size_override(&"font_size", 20)
	_speaker_label.add_theme_color_override(&"font_color", Color(1.0, 0.86, 0.45))
	vbox.add_child(_speaker_label)

	_line_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_line_label.add_theme_font_size_override(&"font_size", 16)
	_line_label.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vbox.add_child(_line_label)

	_choices_box.add_theme_constant_override(&"separation", 6)
	vbox.add_child(_choices_box)


func open(runner: DialogueRunner) -> bool:
	_runner = runner
	var step := _runner.start()
	if bool(step.get("end", true)):
		visible = false
		return false
	visible = true
	_render(step)
	return true


func close() -> void:
	visible = false
	_runner = null
	_clear_choices()


func _render(step: Dictionary) -> void:
	if bool(step.get("end", true)):
		close()
		dialogue_finished.emit()
		return
	_speaker_label.text = String(step.get("speaker", ""))
	_line_label.text = String(step.get("line", ""))
	_clear_choices()
	var choices: Array = step.get("choices", [])
	if not choices.is_empty():
		for i in choices.size():
			var choice: Dictionary = choices[i]
			var btn := Button.new()
			btn.text = "%d. %s" % [i + 1, String(choice.get("text", ""))]
			btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
			btn.pressed.connect(func() -> void:
				if _runner != null:
					_render(_runner.choose(choice))
			)
			_choices_box.add_child(btn)
			if i == 0:
				btn.grab_focus()
	else:
		var cont := Button.new()
		cont.text = "Continue"
		cont.pressed.connect(func() -> void:
			if _runner != null:
				_render(_runner.advance())
		)
		_choices_box.add_child(cont)
		cont.grab_focus()


func _clear_choices() -> void:
	for child in _choices_box.get_children():
		child.queue_free()
