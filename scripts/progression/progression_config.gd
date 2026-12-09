class_name ProgressionConfig
extends Resource
## Data-driven leveling curve and attribute scaling rules (no magic numbers in scripts).

@export_range(2, 100, 1) var max_level := 20
@export_range(10, 1000, 10) var xp_linear := 100
@export_range(0, 500, 5) var xp_quadratic := 25
@export_range(1, 10, 1) var attribute_points_per_level := 3
@export_range(1, 5, 1) var skill_points_per_level := 1

@export_group("Base Vitals")
@export var base_max_health := 100.0
@export var base_max_mana := 100.0
@export var base_mana_regen := 8.0

@export_group("Per-Attribute Point Scaling")
@export var vitality_hp := 12.0
@export var vitality_armor := 0.5
@export var intelligence_mana := 10.0
@export var intelligence_spell_damage := 1.5
@export var intelligence_mana_regen := 0.4
@export var strength_melee_damage := 2.0
@export var agility_melee_damage := 0.8
@export var agility_move_speed_pct := 0.025
@export var agility_dodge_cd_reduction := 0.015

@export_group("Caps")
@export var max_armor := 10.0
@export var max_move_speed_bonus := 0.35
@export var max_dodge_cd_reduction := 0.40
@export var min_mana_cost_multiplier := 0.50


## XP needed to advance from `level` to `level + 1`.
func xp_for_next_level(level: int) -> int:
	if level >= max_level:
		return 0
	var step := maxi(level - 1, 0)
	return xp_linear * level + xp_quadratic * step * step


func validate() -> PackedStringArray:
	var problems := PackedStringArray()
	if max_level < 2:
		problems.append("max_level must be >= 2")
	if xp_linear <= 0:
		problems.append("xp_linear must be positive")
	if base_max_health <= 0.0 or base_max_mana <= 0.0:
		problems.append("base vitals must be positive")
	return problems
