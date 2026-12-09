class_name ElementalComboDefinition
extends Resource
## Data-driven elemental combination rule (GDD Section 8, data/combos/*.tres).
## Triggered when `trigger_element` hits a valid target meeting target/caster status conditions
## and outside the per-target internal cooldown.

@export var id: StringName = &"combo"
@export var display_name := "Elemental Combo"
@export_multiline var description := ""
@export var trigger_element: StringName = &"storm"
## Status required on the hit enemy (&"" if driven by caster status alone).
@export var required_target_status: StringName = &""
## Status required on the caster (&"" if driven by target status alone).
@export var required_caster_status: StringName = &""
@export var consume_target_status := true
@export var consume_caster_status := true

@export_group("Effect")
@export var result_element: StringName = &"storm"
@export_range(0.0, 200.0, 1.0) var bonus_damage := 14.0
## 0 = single target only; > 0 splashes to nearby enemies with clear LOS.
@export_range(0.0, 12.0, 0.25) var aoe_radius := 3.5
@export_range(0.0, 2.0, 0.05) var stagger_time := 0.5
@export var apply_status: StringName = &""
@export_range(0.0, 20.0, 0.1) var apply_status_duration := 0.0
@export_range(0.0, 1.0, 0.05) var apply_status_magnitude := 0.0
@export_range(0.5, 20.0, 0.25) var combo_cooldown := 2.5

@export_group("Presentation")
@export var vfx_color := Color(1.0, 0.85, 0.35, 1.0)


func build_attack() -> AttackDefinition:
	var atk := AttackDefinition.new()
	atk.id = id
	atk.damage_type = result_element
	atk.base_damage = bonus_damage
	atk.multiplier = 1.0
	atk.knockback_force = 3.5
	atk.stagger_time = stagger_time
	atk.hit_stop = 0.03
	atk.shake = 0.32
	return atk


func validate() -> PackedStringArray:
	var problems := PackedStringArray()
	if id == &"":
		problems.append("ElementalComboDefinition id is empty")
	if display_name.is_empty():
		problems.append("%s: display_name is empty" % id)
	if trigger_element == &"" or result_element == &"":
		problems.append("%s: trigger_element and result_element must be set" % id)
	if required_target_status == &"" and required_caster_status == &"":
		problems.append("%s: must require at least a target or caster status" % id)
	if combo_cooldown <= 0.0:
		problems.append("%s: combo_cooldown must be positive" % id)
	if bonus_damage < 0.0 or aoe_radius < 0.0 or stagger_time < 0.0:
		problems.append("%s: bonus_damage, aoe_radius, and stagger_time must be >= 0" % id)
	if apply_status != &"" and (apply_status_duration <= 0.0 or apply_status_magnitude <= 0.0):
		problems.append("%s: apply_status requires positive duration and magnitude" % id)
	return problems
