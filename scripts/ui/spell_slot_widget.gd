class_name SpellSlotWidget
extends PanelContainer
## One spell slot on the HUD: key, spell name, mana cost, a cooldown sweep and an
## "unaffordable" tint. Built in code because it is identical for all four slots.

const SIZE := Vector2(76, 64)
const READY_TINT := Color(1, 1, 1, 1)
const NO_MANA_TINT := Color(0.55, 0.55, 0.7, 1)
const EMPTY_TINT := Color(1, 1, 1, 0.45)

var _key_label := Label.new()
var _name_label := Label.new()
var _cost_label := Label.new()
var _cooldown := ProgressBar.new()
var _shown_spell: SpellDefinition
var _initialized := false
var _last_cooldown := -1.0
var _last_affordable := true
var _last_cost := -1.0


func _init() -> void:
	custom_minimum_size = SIZE
	var overlay := Control.new()
	add_child(overlay)

	_cooldown.fill_mode = ProgressBar.FILL_BOTTOM_TO_TOP
	_cooldown.show_percentage = false
	_cooldown.max_value = 100.0
	_cooldown.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_cooldown.set_anchors_preset(Control.PRESET_FULL_RECT)
	_cooldown.add_theme_stylebox_override(&"background", StyleBoxEmpty.new())
	var fill := StyleBoxFlat.new()
	fill.bg_color = Color(0.04, 0.08, 0.16, 0.72)
	_cooldown.add_theme_stylebox_override(&"fill", fill)
	overlay.add_child(_cooldown)

	var box := VBoxContainer.new()
	box.set_anchors_preset(Control.PRESET_FULL_RECT)
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.alignment = BoxContainer.ALIGNMENT_CENTER
	overlay.add_child(box)
	for label in [_key_label, _name_label, _cost_label]:
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		label.clip_text = true
		label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		label.add_theme_color_override(&"font_outline_color", Color.BLACK)
		label.add_theme_constant_override(&"outline_size", 4)
		box.add_child(label)
	_key_label.add_theme_font_size_override(&"font_size", 18)
	_name_label.add_theme_font_size_override(&"font_size", 11)
	_cost_label.add_theme_font_size_override(&"font_size", 11)
	_name_label.text = "-"


func set_key_text(text: String) -> void:
	_key_label.text = text


## `cooldown_fraction`: 1 = just cast, 0 = ready.
func show_state(spell: SpellDefinition, cooldown_fraction: float, affordable: bool,
		effective_cost: float = -1.0) -> void:
	var spell_changed := (not _initialized) or spell != _shown_spell
	if spell_changed:
		_initialized = true
		_shown_spell = spell
		if spell == null:
			_name_label.text = "-"
			_cost_label.text = ""
			_cooldown.value = 0.0
			_last_cooldown = 0.0
			_last_cost = -1.0
			modulate = EMPTY_TINT
			return
		_name_label.text = spell.display_name
	if spell == null:
		return
	var display_cost := spell.mana_cost if effective_cost < 0.0 else effective_cost
	if spell_changed or not is_equal_approx(display_cost, _last_cost):
		_last_cost = display_cost
		var whole := is_equal_approx(display_cost, roundf(display_cost))
		_cost_label.text = ("%d mana" % int(roundf(display_cost))) if whole else ("%.1f mana" % display_cost)
	var cooldown_value := cooldown_fraction * 100.0
	if spell_changed or not is_equal_approx(cooldown_value, _last_cooldown):
		_cooldown.value = cooldown_value
		_last_cooldown = cooldown_value
	if spell_changed or affordable != _last_affordable:
		_last_affordable = affordable
		modulate = READY_TINT if affordable else NO_MANA_TINT
