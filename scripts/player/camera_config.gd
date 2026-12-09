class_name CameraConfig
extends Resource
## Third-person camera tuning (data/player/default_camera.tres).

@export_group("Framing")
@export_range(1.0, 12.0, 0.1) var distance := 4.5
## Height of the orbit pivot above the player's feet.
@export_range(0.5, 3.0, 0.05) var pivot_height := 1.5
## Right-shoulder lateral offset (metres). Positive shifts camera right so the character sits left
## of the center crosshair, keeping forward sightlines unobstructed.
@export_range(-2.0, 2.0, 0.05) var shoulder_offset := 0.85
## Exponential rate at which the shoulder offset recovers after pulling in from a side wall.
@export_range(1.0, 40.0, 0.5) var shoulder_recover_rate := 14.0
@export_range(30.0, 120.0, 1.0) var fov_degrees := 70.0

@export_group("Look")
## Radians of rotation per pixel of mouse motion.
@export_range(0.0002, 0.02, 0.0001) var mouse_sensitivity := 0.0025
## Radians per second at full right-stick/arrow-key deflection.
@export_range(0.5, 12.0, 0.1) var stick_sensitivity := 3.0
@export var invert_y := false
@export_range(-89.0, 0.0, 1.0) var pitch_min_degrees := -70.0
@export_range(0.0, 89.0, 1.0) var pitch_max_degrees := 40.0
@export_range(-89.0, 89.0, 1.0) var start_pitch_degrees := -15.0

@export_group("Follow smoothing")
## Exponential rates (1 - exp(-rate * dt)); frame-rate independent.
@export_range(1.0, 60.0, 0.5) var follow_rate_horizontal := 20.0
@export_range(1.0, 60.0, 0.5) var follow_rate_vertical := 9.0

@export_group("Shake")
## Player accessibility setting: 0 disables shake entirely.
@export_range(0.0, 1.0, 0.05) var shake_strength := 1.0
@export_range(0.1, 6.0, 0.1) var trauma_decay := 1.8
## Camera offset (metres) at full trauma.
@export_range(0.0, 1.0, 0.01) var shake_max_offset := 0.22

@export_group("Collision")
@export_range(0.05, 1.0, 0.01) var probe_radius := 0.25
@export_range(0.0, 0.5, 0.01) var collision_margin := 0.05


func validate() -> PackedStringArray:
	var problems := PackedStringArray()
	if distance <= probe_radius * 2.0:
		problems.append("distance must exceed twice the probe radius")
	if pitch_min_degrees >= pitch_max_degrees:
		problems.append("pitch_min_degrees must be below pitch_max_degrees")
	if start_pitch_degrees < pitch_min_degrees or start_pitch_degrees > pitch_max_degrees:
		problems.append("start_pitch_degrees must lie within the pitch range")
	if mouse_sensitivity <= 0.0 or stick_sensitivity <= 0.0:
		problems.append("sensitivities must be positive")
	if shoulder_recover_rate <= 0.0:
		problems.append("shoulder_recover_rate must be positive")
	return problems
