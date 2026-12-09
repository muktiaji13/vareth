class_name EndingPanel
extends PanelContainer
## Phase 8 Story Epilogue screen: displays the player's chosen ending (Restoration, Liberation,
## Severance, or Hidden Ending: Harmonic Synthesis) alongside a live summary of actual world flags,
## faction choices, quests completed, and lore uncovered.

signal continue_requested
signal return_eldoria_requested

const ENDINGS: Dictionary = {
	"restoration": {
		"title": "ENDING I — THE RESTORATION",
		"accent": Color(0.95, 0.82, 0.4, 1.0),
		"body": "You rebound the fractured shards at The Origin Nexus. Across Eldoria and the Broken Mountains, ancient wards ignited once more and the wild rifts sealed shut.\n\nPeace returned to Vareth — though the old orders swiftly reclaimed the thrones of power that first tested The Origin. Whether wisdom endures where hubris once failed rests in the hands of the living.",
	},
	"liberation": {
		"title": "ENDING II — AGE OF LIBERATION",
		"accent": Color(0.42, 0.88, 1.0, 1.0),
		"body": "You shattered the cage around The Origin Nexus and released its currents across the skies of Vareth. Unbound magic swept down from Ashen Valley into every frontier village.\n\nNo council or empire can ever monopolize The Origin again. The world grows wilder and more uncertain — yet for the first time in three centuries, every soul shapes its own future.",
	},
	"severance": {
		"title": "ENDING III — THE FINAL SEVERANCE",
		"accent": Color(0.76, 0.56, 0.98, 1.0),
		"body": "Heeding The Veilbound's warning, you severed Vareth's tether to The Origin forever. The Hollow anomalies dissolved into ash, and the great crystal veins faded into quiet stone.\n\nMagic recedes from the realm into legend, yet no Fracture can ever scar Vareth again. Humanity rebuilds on steel, craft, and its own unborrowed strength.",
	},
	"hidden_synthesis": {
		"title": "HIDDEN ENDING — HARMONIC SYNTHESIS",
		"accent": Color(0.45, 0.98, 0.72, 1.0),
		"body": "Guided by the Codex of the First Fracture, the calm you brought to Ashen Valley's Rift, and the lesson of Eldoria's Shard, you rejected both cages and severance.\n\nAt The Origin Nexus you wove a living harmonic balance — returning magic to the land without any throne able to bind it. The Fractured Realm heals as a new world, neither enslaved to its past nor adrift in chaos.",
	},
}

var _title_label := Label.new()
var _body_label := Label.new()
var _summary_label := Label.new()
var _continue_btn := Button.new()
var _eldoria_btn := Button.new()


func _init() -> void:
	visible = false
	process_mode = Node.PROCESS_MODE_ALWAYS
	anchor_left = 0.16
	anchor_top = 0.09
	anchor_right = 0.84
	anchor_bottom = 0.83
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.05, 0.06, 0.11, 0.97)
	style.border_color = Color(0.88, 0.78, 0.44, 0.9)
	style.set_border_width_all(2)
	style.set_corner_radius_all(10)
	style.set_content_margin_all(24)
	add_theme_stylebox_override(&"panel", style)

	var root := VBoxContainer.new()
	root.add_theme_constant_override(&"separation", 14)
	add_child(root)

	_title_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_title_label.add_theme_font_size_override(&"font_size", 26)
	root.add_child(_title_label)

	var sep := HSeparator.new()
	root.add_child(sep)

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.follow_focus = true
	root.add_child(scroll)

	var content := VBoxContainer.new()
	content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	content.add_theme_constant_override(&"separation", 14)
	scroll.add_child(content)

	_body_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_body_label.add_theme_font_size_override(&"font_size", 16)
	_body_label.add_theme_color_override(&"font_color", Color(0.92, 0.94, 0.98))
	content.add_child(_body_label)

	_summary_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_summary_label.add_theme_font_size_override(&"font_size", 14)
	_summary_label.add_theme_color_override(&"font_color", Color(0.76, 0.84, 0.94))
	content.add_child(_summary_label)

	var buttons := HBoxContainer.new()
	buttons.alignment = BoxContainer.ALIGNMENT_CENTER
	buttons.add_theme_constant_override(&"separation", 16)
	root.add_child(buttons)

	_continue_btn.text = "Continue Exploring"
	_continue_btn.custom_minimum_size = Vector2(200, 38)
	_continue_btn.pressed.connect(func() -> void: continue_requested.emit())
	buttons.add_child(_continue_btn)

	_eldoria_btn.text = "Return to Eldoria Village"
	_eldoria_btn.custom_minimum_size = Vector2(220, 38)
	_eldoria_btn.pressed.connect(func() -> void: return_eldoria_requested.emit())
	buttons.add_child(_eldoria_btn)


func open(ending_id: String, world_state: WorldState, quests: QuestSystem,
		progression: ProgressionSystem) -> void:
	var entry: Dictionary = ENDINGS.get(ending_id, ENDINGS["restoration"])
	var accent: Color = entry["accent"]
	_title_label.text = String(entry["title"])
	_title_label.add_theme_color_override(&"font_color", accent)
	_body_label.text = String(entry["body"])

	var faction := str(world_state.get_flag("faction_choice", "")) if world_state != null else ""
	var faction_line := "Undecided"
	if faction == "restoration":
		faction_line = "The Restoration Order"
	elif faction == "arcanists":
		faction_line = "The Free Arcanists"

	var lore_count := 0
	if world_state != null:
		for key in world_state.to_dict().keys():
			if String(key).begins_with("lore_discovered_") and world_state.has_flag(String(key)):
				lore_count += 1
	var completed_q := quests.get_completed_quests().size() if quests != null else 0
	var lv := progression.level if progression != null else 1
	var rift_status := "Calmed" if (world_state != null and world_state.has_flag("event_ashen_quarry_cleared")) else "Unresolved"
	_summary_label.text = "— CHRONICLE OF YOUR JOURNEY —\nLevel Reached: %d   |   Quests Completed: %d   |   Lore Monoliths Read: %d\nEldoria Shard Allegiance: %s   |   Ashen Quarry Rift: %s" % [
		lv, completed_q, lore_count, faction_line, rift_status,
	]
	visible = true
	_continue_btn.grab_focus()


func close() -> void:
	visible = false
