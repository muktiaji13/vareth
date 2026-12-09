class_name BossDefinition
extends Resource
## Data-driven tuning for a multi-phase boss encounter.

@export var boss_id: StringName = &"fractured_warden"
@export var display_name := "The Fractured Warden"
@export var world_flag := "boss_warden_defeated"
@export_range(50.0, 2000.0, 10.0) var max_health := 260.0
@export_range(1.0, 10.0, 0.1) var move_speed := 3.4
@export_range(1.0, 30.0, 0.5) var acceleration := 14.0
@export_range(1.0, 20.0, 0.5) var turn_rate := 6.0
@export_range(4.0, 30.0, 0.5) var engage_range := 14.0
@export_range(12.0, 40.0, 0.5) var leash_range := 19.0
@export_range(1.5, 6.0, 0.1) var slam_range := 3.2
@export_range(2.0, 8.0, 0.1) var shockwave_radius := 4.8
@export_range(0.1, 1.0, 0.05) var phase2_threshold := 0.65
@export_range(0.05, 0.6, 0.05) var phase3_threshold := 0.30
@export_range(0.0, 0.95, 0.05) var shield_physical_resistance := 0.75
@export_range(0.5, 4.0, 0.1) var shield_break_stagger := 1.6
@export_range(0.5, 4.0, 0.1) var attack_cooldown := 1.45
@export_range(1.0, 2.0, 0.05) var phase3_speed_multiplier := 1.28
@export var slam_attack: AttackDefinition
@export var shockwave_attack: AttackDefinition
@export var slam_sound: AudioStream
@export var shield_break_sound: AudioStream


func validate() -> PackedStringArray:
	var problems := PackedStringArray()
	if boss_id == &"":
		problems.append("boss_id must not be empty")
	if max_health <= 0.0:
		problems.append("max_health must be positive")
	if phase3_threshold >= phase2_threshold:
		problems.append("phase3_threshold must be less than phase2_threshold")
	if slam_attack == null:
		problems.append("slam_attack is missing")
	else:
		for p in slam_attack.validate():
			problems.append("slam_attack: " + p)
	if shockwave_attack == null:
		problems.append("shockwave_attack is missing")
	else:
		for p in shockwave_attack.validate():
			problems.append("shockwave_attack: " + p)
	return problems
