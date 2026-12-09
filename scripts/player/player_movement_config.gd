class_name PlayerMovementConfig
extends Resource
## All player locomotion tuning lives here (data/player/default_movement.tres).
## Scripts read these values; no movement magic numbers in controller or states.

enum Gait { WALK, RUN, SPRINT }

@export_group("Ground speed (m/s)")
@export_range(0.1, 20.0, 0.1) var walk_speed := 2.2
@export_range(0.1, 20.0, 0.1) var run_speed := 5.0
@export_range(0.1, 30.0, 0.1) var sprint_speed := 8.0

@export_group("Acceleration (m/s^2)")
@export_range(1.0, 200.0, 0.5) var ground_acceleration := 45.0
@export_range(1.0, 200.0, 0.5) var ground_deceleration := 55.0
@export_range(0.5, 100.0, 0.5) var air_acceleration := 14.0
## Applied when there is no input in the air; low so jumps keep momentum.
@export_range(0.0, 100.0, 0.5) var air_deceleration := 3.0

@export_group("Turning")
## Exponential smoothing rate for the visual model's facing (higher = snappier).
@export_range(1.0, 60.0, 0.5) var turn_rate := 14.0

@export_group("Jump and gravity")
@export_range(0.1, 6.0, 0.05) var jump_height := 1.5
@export_range(1.0, 100.0, 0.5) var gravity := 24.0
## Gravity multiplier while falling (>1 makes jumps snappier, not floaty).
@export_range(1.0, 3.0, 0.05) var fall_gravity_multiplier := 1.35
@export_range(1.0, 100.0, 0.5) var terminal_speed := 40.0
## Releasing jump early multiplies upward speed by this (1 = no variable height).
@export_range(0.1, 1.0, 0.05) var jump_cut_multiplier := 0.5

@export_group("Forgiveness (seconds)")
@export_range(0.0, 0.5, 0.01) var coyote_time := 0.1
@export_range(0.0, 0.5, 0.01) var jump_buffer_time := 0.12

@export_group("Hold to hop")
## While jump is held, the player jumps again every time they are grounded (bunny hop).
## Releasing the button stops it. Jump is still blocked during hard-landing recovery.
@export var auto_jump_when_held := true

@export_group("Landing")
## Downward impact speed (m/s) at or above which a landing is "hard".
@export_range(1.0, 60.0, 0.5) var hard_land_speed := 14.0
## Falls shorter than this skip the Land state entirely (stairs, tiny drops).
@export_range(0.0, 1.0, 0.01) var min_fall_time_for_land := 0.12
@export_range(0.0, 1.0, 0.01) var soft_land_time := 0.05
@export_range(0.0, 2.0, 0.01) var hard_land_time := 0.3
@export_range(0.0, 1.0, 0.05) var hard_land_speed_multiplier := 0.25

@export_group("Input interpretation")
## Stick deflection below this walks instead of runs.
@export_range(0.05, 0.95, 0.05) var walk_stick_threshold := 0.55

@export_group("Body")
@export_range(0.0, 1.0, 0.05) var floor_snap_length := 0.35
@export_range(10.0, 80.0, 1.0) var floor_max_angle_degrees := 46.0


func get_jump_velocity() -> float:
	return sqrt(2.0 * gravity * jump_height)


func get_speed_for_gait(gait: Gait) -> float:
	match gait:
		Gait.WALK:
			return walk_speed
		Gait.SPRINT:
			return sprint_speed
		_:
			return run_speed


## Returns human-readable problems; an empty array means the config is usable.
func validate() -> PackedStringArray:
	var problems := PackedStringArray()
	if not (walk_speed > 0.0 and walk_speed < run_speed and run_speed < sprint_speed):
		problems.append("speeds must satisfy 0 < walk < run < sprint")
	if ground_acceleration <= 0.0 or ground_deceleration <= 0.0 or air_acceleration <= 0.0:
		problems.append("accelerations must be positive")
	if air_deceleration < 0.0:
		problems.append("air_deceleration must be >= 0")
	if jump_height <= 0.0 or gravity <= 0.0:
		problems.append("jump_height and gravity must be positive")
	if fall_gravity_multiplier < 1.0:
		problems.append("fall_gravity_multiplier must be >= 1")
	if terminal_speed <= 0.0:
		problems.append("terminal_speed must be positive")
	if jump_cut_multiplier <= 0.0 or jump_cut_multiplier > 1.0:
		problems.append("jump_cut_multiplier must be in (0, 1]")
	if coyote_time < 0.0 or jump_buffer_time < 0.0:
		problems.append("coyote_time and jump_buffer_time must be >= 0")
	if hard_land_speed <= 0.0 or hard_land_time < 0.0 or soft_land_time < 0.0:
		problems.append("landing values must be non-negative (hard_land_speed positive)")
	if walk_stick_threshold <= 0.0 or walk_stick_threshold >= 1.0:
		problems.append("walk_stick_threshold must be in (0, 1)")
	return problems
