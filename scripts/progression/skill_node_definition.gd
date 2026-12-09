class_name SkillNodeDefinition
extends Resource
## Data-only skill tree node across the 4 GDD branches (Magic, Combat, Exploration, Survival).

enum Branch { MAGIC, COMBAT, EXPLORATION, SURVIVAL }

@export var id: StringName = &""
@export var display_name := "Skill"
@export_multiline var description := ""
@export var branch: Branch = Branch.MAGIC
@export var prerequisite_id: StringName = &""
@export_range(1, 5, 1) var cost := 1

@export_group("Stat Modifiers")
@export var flat_max_hp := 0.0
@export var flat_max_mana := 0.0
@export var flat_armor := 0.0
@export var flat_mana_regen := 0.0
@export var flat_melee_damage := 0.0
@export var flat_spell_damage := 0.0
## Fractional additive modifiers (e.g. 0.15 = +15%, -0.15 = -15%).
@export var melee_damage_pct := 0.0
@export var spell_damage_pct := 0.0
@export var mana_cost_pct := 0.0
@export var move_speed_pct := 0.0
@export var dodge_cooldown_pct := 0.0
@export var potion_power_pct := 0.0


func validate() -> PackedStringArray:
	var problems := PackedStringArray()
	if id == &"":
		problems.append("skill id must not be empty")
	if display_name.strip_edges().is_empty():
		problems.append("skill display_name must not be empty")
	if cost < 1:
		problems.append("skill cost must be >= 1")
	if prerequisite_id == id and id != &"":
		problems.append("skill cannot require itself")
	return problems
