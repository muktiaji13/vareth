class_name EnemyController
extends CharacterBody3D
## Enemy actor. Owns perception (facts on a timer), navigation/steering helpers and the
## combat plumbing. Decisions live in the states under scripts/ai/states/.
##
## Layers: perceive (this script, 5 Hz) -> decide (states) -> path (NavigationAgent3D,
## repathed on an interval) -> steer (move_toward on velocity).

signal died(enemy: EnemyController)

@export var definition: EnemyDefinition
## Tests and cutscenes can switch the brain off; gravity and knockback still apply.
@export var ai_enabled := true
## Hit flash and windup glow (the body's emission). Off = "reduce flashing" accessibility option.
@export var flash_enabled := true
## Stable archetype ID for quests and loot drops.
@export var enemy_id: StringName = &"corrupted_beast"
@export var drop_item_id: StringName = &"corrupted_fang"
@export_range(0, 10, 1) var drop_count := 1

var display_name := "Enemy"
var home_position := Vector3.ZERO
var target: PlayerController
## Perception facts, refreshed every `perception_interval` (never raycast from states).
var can_see_target := false
var last_known_position := Vector3.ZERO
var time_since_seen := INF
var seen_duration := 0.0
var attack_cooldown_left := 0.0
var stagger_immunity_left := 0.0
## Diagnostics: rays cast so far (tests check dormant enemies cast none).
var perception_ray_count := 0

var _perception_timer := 0.0
var _perception_elapsed := 0.0
var _repath_timer := 0.0
var _progress_timer := 0.0
var _progress_anchor := Vector3.ZERO
var _warned_no_navigation := false
var _nav_available := false
var _flash_left := 0.0
var _telegraph := 0.0
var _body_material: StandardMaterial3D

@onready var health: Health = $Health
@onready var hurtbox: Hurtbox = $Hurtbox
@onready var hitbox: Hitbox = $Model/Hitbox
@onready var nav_agent: NavigationAgent3D = $NavigationAgent3D
@onready var state_machine: StateMachine = $StateMachine
@onready var status: StatusEffects = $StatusEffects
@onready var model: Node3D = $Model
@onready var _body_mesh: MeshInstance3D = $Model/Body


func _ready() -> void:
	if definition == null:
		push_error("EnemyController '%s' has no EnemyDefinition" % name)
		definition = EnemyDefinition.new()
	for problem in definition.validate():
		push_error("EnemyDefinition: " + problem)
	display_name = definition.display_name
	home_position = global_position
	add_to_group(&"enemies")

	collision_layer = PhysicsLayers.ENEMY
	collision_mask = PhysicsLayers.WORLD | PhysicsLayers.PLAYER | PhysicsLayers.ENEMY
	hurtbox.collision_layer = PhysicsLayers.ENEMY_HURTBOX
	hurtbox.collision_mask = 0
	hurtbox.resistances = definition.resistances
	hurtbox.armor = definition.armor
	hitbox.collision_layer = 0
	hitbox.collision_mask = PhysicsLayers.PLAYER_HURTBOX
	health.max_health = definition.max_health
	health.reset()
	health.died.connect(_on_died)
	hurtbox.hit_received.connect(_on_hit_received)
	nav_agent.avoidance_enabled = false

	_body_material = (_body_mesh.material_override as StandardMaterial3D).duplicate()
	_body_mesh.material_override = _body_material
	_perception_timer = randf() * definition.perception_interval # stagger enemies' sensing

	state_machine.setup(self)
	state_machine.start(&"Idle")


func _physics_process(delta: float) -> void:
	if state_machine.current_name == &"Dead":
		state_machine.physics_update(delta)
		move_and_slide()
		_update_visuals(delta) # lets the final hit flash play and clears any telegraph glow
		return
	attack_cooldown_left = maxf(attack_cooldown_left - delta, 0.0)
	stagger_immunity_left = maxf(stagger_immunity_left - delta, 0.0)
	if ai_enabled:
		_update_perception(delta)
		state_machine.physics_update(delta)
	else:
		apply_gravity(delta)
		decelerate(delta)
	move_and_slide()
	_update_visuals(delta)


# --- Helpers used by states -------------------------------------------------

func apply_gravity(delta: float) -> void:
	if is_on_floor() and velocity.y <= 0.0:
		velocity.y = 0.0
	else:
		velocity.y -= definition.gravity * delta


func decelerate(delta: float, rate: float = -1.0) -> void:
	var horizontal := Vector3(velocity.x, 0.0, velocity.z)
	horizontal = horizontal.move_toward(Vector3.ZERO, (definition.acceleration if rate < 0.0 else rate) * delta)
	velocity.x = horizontal.x
	velocity.z = horizontal.z


func distance_to_flat(point: Vector3) -> float:
	return Vector2(point.x - global_position.x, point.z - global_position.z).length()


func get_facing_direction() -> Vector3:
	var forward := -global_transform.basis.z
	forward.y = 0.0
	return forward.normalized()


## Smoothly turns the whole body toward a world point (XZ only).
func face_toward(point: Vector3, delta: float) -> void:
	var direction := point - global_position
	direction.y = 0.0
	if direction.length_squared() < 0.0001:
		return
	var target_yaw := atan2(-direction.x, -direction.z)
	rotation.y = lerp_angle(rotation.y, target_yaw, 1.0 - exp(-definition.turn_rate * delta))


## Cosine of the angle between the facing and the direction to `point` (1 = dead ahead).
func facing_alignment(point: Vector3) -> float:
	var direction := point - global_position
	direction.y = 0.0
	if direction.length_squared() < 0.0001:
		return 1.0
	return get_facing_direction().dot(direction.normalized())


## Walk speed after status effects (chill slows it).
func get_move_speed() -> float:
	return definition.move_speed * status.get_speed_multiplier()


## Walks toward `point` along the navigation mesh. Returns true once close enough.
func move_toward_point(point: Vector3, speed: float, delta: float, stop_distance: float = 0.5) -> bool:
	if distance_to_flat(point) <= stop_distance:
		decelerate(delta)
		return true
	var direction := _next_path_direction(point, delta)
	var target_velocity := direction * speed
	var horizontal := Vector3(velocity.x, 0.0, velocity.z).move_toward(target_velocity, definition.acceleration * delta)
	velocity.x = horizontal.x
	velocity.z = horizontal.z
	if direction != Vector3.ZERO:
		face_toward(global_position + direction, delta)
	if speed > 0.01:
		_check_progress(delta)
	return false


func set_telegraph(amount: float) -> void:
	_telegraph = clampf(amount, 0.0, 1.0)


## Called by the Encounter to put a defeated or wandering enemy back to its start.
func reset_to_home() -> void:
	global_position = home_position
	velocity = Vector3.ZERO
	target = null
	can_see_target = false
	seen_duration = 0.0
	time_since_seen = INF
	health.reset()
	status.clear()
	state_machine.transition_to(&"Idle")


# --- Perception -------------------------------------------------------------

func _update_perception(delta: float) -> void:
	_perception_elapsed += delta
	_perception_timer -= delta
	if _perception_timer > 0.0:
		return
	var elapsed := _perception_elapsed
	_perception_elapsed = 0.0
	if target == null or not is_instance_valid(target):
		target = get_tree().get_first_node_in_group(&"player") as PlayerController
		if target == null:
			_perception_timer = 1.0
			return
	var dormant := global_position.distance_squared_to(target.global_position) \
			> definition.active_range * definition.active_range
	_perception_timer = 1.0 if dormant else definition.perception_interval
	var was_seeing := can_see_target
	can_see_target = false if (dormant or target.is_dead()) else _check_sight()
	if can_see_target:
		last_known_position = target.global_position
		time_since_seen = 0.0
		# Count visibility from the moment of first sight, not from the previous (blind) check.
		seen_duration = seen_duration + elapsed if was_seeing else 0.0
	else:
		time_since_seen += elapsed
		seen_duration = 0.0


## Cheap to expensive: distance, view cone, then at most two rays.
func _check_sight() -> bool:
	var eye := global_position + Vector3.UP * definition.eye_height
	var chest := target.global_position + Vector3.UP * 1.2
	var to_target := chest - eye
	var distance := to_target.length()
	if distance > definition.sight_range:
		return false
	var in_combat := state_machine.current_name in [&"Chase", &"Attack", &"Stagger"]
	if distance > definition.close_awareness_range and not in_combat:
		var flat := Vector3(to_target.x, 0.0, to_target.z).normalized()
		if get_facing_direction().dot(flat) < cos(deg_to_rad(definition.sight_fov_degrees * 0.5)):
			return false
	var space := get_world_3d().direct_space_state
	for point in [chest, target.global_position + Vector3.UP * 1.7]:
		perception_ray_count += 1
		var query := PhysicsRayQueryParameters3D.create(eye, point, PhysicsLayers.WORLD)
		if space.intersect_ray(query).is_empty():
			return true
	return false


# --- Navigation ---------------------------------------------------------------

func _next_path_direction(point: Vector3, delta: float) -> Vector3:
	_repath_timer -= delta
	if _repath_timer <= 0.0 or nav_agent.target_position.distance_to(point) > 1.0:
		_nav_available = _check_navigation_available() # re-checked per repath, not per tick
		nav_agent.target_position = point
		_repath_timer = definition.repath_interval
	var next := point
	if _nav_available:
		next = nav_agent.get_next_path_position()
		if nav_agent.is_navigation_finished() and distance_to_flat(point) > 1.0:
			next = point # path ended short of the goal (e.g. goal off the mesh): steer straight
	var direction := next - global_position
	direction.y = 0.0
	return direction.normalized() if direction.length_squared() > 0.0001 else Vector3.ZERO


func _check_navigation_available() -> bool:
	var map := nav_agent.get_navigation_map()
	if NavigationServer3D.map_get_regions(map).is_empty():
		if not _warned_no_navigation:
			push_warning("EnemyController '%s': no navigation region, steering straight at targets" % name)
			_warned_no_navigation = true
		return false
	return NavigationServer3D.map_get_iteration_id(map) > 0


## Stuck guard: little progress for a second while commanded to move forces a repath.
func _check_progress(delta: float) -> void:
	_progress_timer += delta
	if _progress_timer < 1.0:
		return
	if global_position.distance_to(_progress_anchor) < 0.25:
		_repath_timer = 0.0
		nav_agent.target_position = global_position # drop the stale path
	_progress_anchor = global_position
	_progress_timer = 0.0


# --- Combat -------------------------------------------------------------------

func _on_hit_received(info: DamageInfo) -> void:
	_flash_left = 0.12
	var player := info.attacker as PlayerController
	if player != null:
		target = player
		last_known_position = player.global_position
		can_see_target = true
		time_since_seen = 0.0
		seen_duration = definition.reaction_time # provoked: no reaction delay
	if health.is_dead():
		return
	if info.stagger_time > 0.0 and stagger_immunity_left <= 0.0:
		hitbox.deactivate()
		state_machine.transition_to(&"Stagger", {"time": info.stagger_time, "knockback": info.knockback})
	elif state_machine.current_name in [&"Idle", &"Return"]:
		state_machine.transition_to(&"Chase")


func _on_died() -> void:
	hitbox.deactivate()
	status.clear()
	state_machine.transition_to(&"Dead")
	died.emit(self)


## Glow = emission *strength and colour* only. The material ships with emission_enabled = true
## and strength 0; flipping the flag at runtime recompiles the shader (150-500 ms hitch).
func _update_visuals(delta: float) -> void:
	_flash_left = maxf(_flash_left - delta, 0.0)
	if not flash_enabled:
		if not is_equal_approx(0.0, _body_material.emission_energy_multiplier):
			_body_material.emission_energy_multiplier = 0.0
		return
	var energy := 0.0
	var color := Color(1.0, 0.15, 0.1)
	if _flash_left > 0.0:
		energy = 2.5
		color = Color(1, 1, 1)
	elif _telegraph > 0.0:
		energy = 0.5 + 3.0 * _telegraph
	elif status.has(StatusEffects.ROOTED):
		energy = 1.0
		color = Color(0.28, 0.88, 0.42) # emerald glow while rooted
	elif status.has(StatusEffects.SHOCKED):
		energy = 1.0
		color = Color(0.98, 0.88, 0.28) # gold electric glow while shocked
	elif status.has(StatusEffects.VOID_MARKED):
		energy = 0.95
		color = Color(0.68, 0.34, 1.0) # violet glow while void-marked
	elif status.has(StatusEffects.CHILL):
		energy = 0.9
		color = Color(0.35, 0.65, 1.0) # cold glow while chilled
	if not is_equal_approx(energy, _body_material.emission_energy_multiplier):
		_body_material.emission_energy_multiplier = energy
	if _body_material.emission != color:
		_body_material.emission = color
