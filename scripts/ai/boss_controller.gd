class_name BossController
extends CharacterBody3D
## Multi-phase boss (The Fractured Warden):
## - Phase 1 (> 65% HP): Obsidian Slam melee combo.
## - Phase 2 (65%..30% HP): Raises a golden Crystal Barrier (75% physical resistance) + Arcane
##   Shockwave. Any magic spell (Frost Bolt / Flame Burst) shatters the barrier and staggers it.
## - Phase 3 (<= 30% HP): Enraged tempo alternating Slam and Shockwave.
##
## Never toggles StandardMaterial3D feature flags at runtime (avoids shader-recompile hitches).

signal engaged(boss: BossController)
signal disengaged(boss: BossController)
signal phase_changed(phase: int)
signal shield_changed(active: bool)
signal defeated(boss: BossController)

enum ActionState { IDLE, CHASE, WINDUP, ACTIVE, RECOVERY, STAGGER, DEAD }

@export var definition: BossDefinition
@export var ai_enabled := true
@export var flash_enabled := true

var display_name := "The Fractured Warden"
var home_position := Vector3.ZERO
var _home_rotation := Vector3.ZERO
var target: PlayerController
var phase := 1
var crystal_shield_active := false
var is_engaged := false
var action_state: ActionState = ActionState.IDLE

var _phase2_triggered := false
var _state_timer := 0.0
var _cooldown_left := 0.0
var _current_attack_kind := &"slam" # &"slam" | &"shockwave"
var _attack_counter := 0
var _flash_left := 0.0
var _telegraph := 0.0
var _corpse_timer := 0.0
var _body_material: StandardMaterial3D
var _core_material: StandardMaterial3D
var _shockwave_hit_done := false
var _repath_timer := 0.0
var _nav_available := false
var _combo_break_cooldown := 0.0

@onready var health: Health = $Health
@onready var hurtbox: Hurtbox = $Hurtbox
@onready var slam_hitbox: Hitbox = $Model/SlamHitbox
@onready var status: StatusEffects = $StatusEffects
@onready var model: Node3D = $Model
@onready var body_mesh: MeshInstance3D = $Model/Body
@onready var core_mesh: MeshInstance3D = $Model/Core
@onready var shield_visual: MeshInstance3D = $Model/ShieldVisual
@onready var slam_visual: MeshInstance3D = $Model/SlamHitbox/SwingVisual
@onready var shockwave_ring: MeshInstance3D = $Model/ShockwaveRing
@onready var audio: AudioStreamPlayer3D = $Audio
@onready var nav_agent: NavigationAgent3D = get_node_or_null(^"NavigationAgent3D") as NavigationAgent3D


func _ready() -> void:
	if definition == null:
		push_error("BossController '%s': no BossDefinition assigned" % name)
		definition = BossDefinition.new()
	for p in definition.validate():
		push_error("BossDefinition: " + p)
	display_name = definition.display_name
	home_position = global_position
	_home_rotation = rotation
	add_to_group(&"boss")

	collision_layer = PhysicsLayers.ENEMY
	collision_mask = PhysicsLayers.WORLD | PhysicsLayers.PLAYER
	hurtbox.collision_layer = PhysicsLayers.ENEMY_HURTBOX
	hurtbox.collision_mask = 0
	slam_hitbox.collision_layer = 0
	slam_hitbox.collision_mask = PhysicsLayers.PLAYER_HURTBOX

	health.max_health = definition.max_health
	health.reset()
	health.died.connect(_on_died)
	hurtbox.hit_received.connect(_on_hit_received)

	_body_material = (body_mesh.material_override as StandardMaterial3D).duplicate() as StandardMaterial3D
	body_mesh.material_override = _body_material
	_core_material = (core_mesh.material_override as StandardMaterial3D).duplicate() as StandardMaterial3D
	core_mesh.material_override = _core_material
	shield_visual.visible = false
	slam_visual.visible = false
	shockwave_ring.visible = false


func apply_world_state(world_state: WorldState) -> void:
	if world_state != null and not definition.world_flag.is_empty() and world_state.has_flag(definition.world_flag):
		process_mode = Node.PROCESS_MODE_DISABLED
		collision_layer = 0
		if hurtbox != null:
			hurtbox.monitorable = false
		visible = false
		queue_free()


func get_boss_id() -> StringName:
	return definition.boss_id


func get_move_speed() -> float:
	var base := definition.move_speed
	if phase >= 3:
		base *= definition.phase3_speed_multiplier
	# Bosses resist full immobilization (never slowed below 35% speed).
	return base * maxf(status.get_speed_multiplier(), 0.35)


func reset_boss() -> void:
	var was_engaged := is_engaged
	global_position = home_position
	rotation = _home_rotation
	velocity = Vector3.ZERO
	phase = 1
	_phase2_triggered = false
	_set_crystal_shield(false)
	is_engaged = false
	action_state = ActionState.IDLE
	_state_timer = 0.0
	_cooldown_left = 0.0
	_combo_break_cooldown = 0.0
	_repath_timer = 0.0
	_attack_counter = 0
	_telegraph = 0.0
	_flash_left = 0.0
	_corpse_timer = 0.0
	model.scale = Vector3.ONE
	model.rotation = Vector3.ZERO
	slam_hitbox.deactivate()
	slam_visual.visible = false
	shockwave_ring.visible = false
	collision_layer = PhysicsLayers.ENEMY
	hurtbox.monitorable = true
	status.clear()
	health.reset()
	visible = true
	set_physics_process(true)
	if was_engaged:
		disengaged.emit(self)


func _physics_process(delta: float) -> void:
	if action_state == ActionState.DEAD:
		_tick_dead(delta)
		return
	_cooldown_left = maxf(_cooldown_left - delta, 0.0)
	_combo_break_cooldown = maxf(_combo_break_cooldown - delta, 0.0)
	_apply_gravity(delta)
	if ai_enabled:
		_tick_ai(delta)
	move_and_slide()
	_update_visuals(delta)


func _tick_ai(delta: float) -> void:
	if target == null or not is_instance_valid(target):
		target = get_tree().get_first_node_in_group(&"player") as PlayerController
	if target == null or target.is_dead():
		if action_state != ActionState.IDLE:
			slam_hitbox.deactivate()
			slam_visual.visible = false
			shockwave_ring.visible = false
			_telegraph = 0.0
			action_state = ActionState.IDLE
		_damp_horizontal(delta)
		return

	var dist := _flat_distance_to(target.global_position)
	# Leash to the boss arena so the boss cannot be dragged into the Waystone room.
	if is_engaged:
		var leash := definition.leash_range if definition != null else 19.0
		var target_from_home := Vector2(target.global_position.x - home_position.x,
				target.global_position.z - home_position.z).length()
		if _flat_distance_to(home_position) > leash or target_from_home > leash + 0.5:
			reset_boss()
			return
	match action_state:
		ActionState.IDLE:
			_damp_horizontal(delta)
			if dist <= definition.engage_range:
				_engage()
		ActionState.CHASE:
			var move_dir := _next_chase_direction(target.global_position, delta)
			_face_toward(target.global_position, delta)
			var use_shockwave := phase >= 2 and (_attack_counter % 2 == 1)
			var desired_range := definition.shockwave_radius * 0.85 if use_shockwave else definition.slam_range
			if _cooldown_left <= 0.0 and dist <= desired_range:
				_begin_attack(&"shockwave" if use_shockwave else &"slam")
			else:
				var vel := move_dir * get_move_speed()
				var h := Vector3(velocity.x, 0.0, velocity.z).move_toward(vel, definition.acceleration * delta)
				velocity.x = h.x
				velocity.z = h.z
		ActionState.WINDUP:
			_damp_horizontal(delta)
			_face_toward(target.global_position, delta * 0.6)
			_state_timer -= delta
			var atk := _current_attack()
			var windup := _effective_windup(atk)
			_telegraph = clampf(1.0 - _state_timer / maxf(windup, 0.01), 0.0, 1.0)
			if _current_attack_kind == &"shockwave":
				shockwave_ring.visible = true
				var s := lerpf(0.5, definition.shockwave_radius * 2.0, _telegraph)
				shockwave_ring.scale = Vector3(s, 1.0, s)
			if _state_timer <= 0.0:
				_enter_active()
		ActionState.ACTIVE:
			_damp_horizontal(delta)
			_state_timer -= delta
			if _current_attack_kind == &"shockwave" and not _shockwave_hit_done:
				_shockwave_hit_done = true
				_trigger_shockwave_damage()
			if _state_timer <= 0.0:
				slam_hitbox.deactivate()
				slam_visual.visible = false
				shockwave_ring.visible = false
				_telegraph = 0.0
				action_state = ActionState.RECOVERY
				_state_timer = _current_attack().recovery
		ActionState.RECOVERY:
			_damp_horizontal(delta)
			_state_timer -= delta
			if _state_timer <= 0.0:
				_cooldown_left = definition.attack_cooldown * (0.7 if phase >= 3 else 1.0)
				action_state = ActionState.CHASE
		ActionState.STAGGER:
			_damp_horizontal(delta)
			_state_timer -= delta
			if _state_timer <= 0.0:
				action_state = ActionState.CHASE


func _engage() -> void:
	if not is_engaged:
		is_engaged = true
		engaged.emit(self)
	action_state = ActionState.CHASE


func _begin_attack(kind: StringName) -> void:
	_current_attack_kind = kind
	_attack_counter += 1
	_shockwave_hit_done = false
	action_state = ActionState.WINDUP
	_state_timer = _effective_windup(_current_attack())


func _enter_active() -> void:
	action_state = ActionState.ACTIVE
	var atk := _current_attack()
	_state_timer = atk.active
	_play_sound(definition.slam_sound)
	if _current_attack_kind == &"slam":
		slam_hitbox.activate(atk, self)
		slam_visual.visible = true
	else:
		shockwave_ring.visible = true
		var s := definition.shockwave_radius * 2.0
		shockwave_ring.scale = Vector3(s, 1.0, s)


func _trigger_shockwave_damage() -> void:
	if target == null or not is_instance_valid(target) or target.is_dead():
		return
	if _flat_distance_to(target.global_position) > definition.shockwave_radius:
		return
	# Shockwave does not penetrate solid monoliths or Sanctum walls.
	var from := global_position + Vector3.UP * 0.9
	var to := target.hurtbox.get_center()
	var los := PhysicsRayQueryParameters3D.create(from, to, PhysicsLayers.WORLD)
	if not get_world_3d().direct_space_state.intersect_ray(los).is_empty():
		return
	var away := target.global_position - global_position
	away.y = 0.0
	var dir := away.normalized() if away.length_squared() > 0.001 else _facing_direction()
	target.hurtbox.receive_hit(definition.shockwave_attack, self, dir)


func _next_chase_direction(point: Vector3, delta: float) -> Vector3:
	var next := point
	if nav_agent != null:
		_repath_timer -= delta
		if _repath_timer <= 0.0 or nav_agent.target_position.distance_to(point) > 1.0:
			var map := nav_agent.get_navigation_map()
			_nav_available = not NavigationServer3D.map_get_regions(map).is_empty() \
					and NavigationServer3D.map_get_iteration_id(map) > 0
			nav_agent.target_position = point
			_repath_timer = 0.35
		if _nav_available:
			next = nav_agent.get_next_path_position()
			if nav_agent.is_navigation_finished() and _flat_distance_to(point) > 1.2:
				next = point
	var dir := next - global_position
	dir.y = 0.0
	return dir.normalized() if dir.length_squared() > 0.0001 else Vector3.ZERO


func _current_attack() -> AttackDefinition:
	return definition.shockwave_attack if _current_attack_kind == &"shockwave" else definition.slam_attack


func _effective_windup(atk: AttackDefinition) -> float:
	return atk.windup * (0.85 if phase >= 3 else 1.0)


func _on_hit_received(info: DamageInfo) -> void:
	_flash_left = 0.12
	if not is_engaged and info.attacker is PlayerController:
		target = info.attacker as PlayerController
		_engage()
	if health.is_dead():
		return
	# Any non-physical spell shatters the Phase 2 Crystal Barrier and opens a punish window!
	if crystal_shield_active and info.attack != null and info.attack.damage_type != &"physical":
		_shatter_crystal_shield()
		return
	# Phase 3 magic counterplay: Aether or Storm disrupts the Arcane Shockwave during windup!
	if phase >= 3 and action_state == ActionState.WINDUP and _current_attack_kind == &"shockwave" \
			and info.attack != null and (info.attack.damage_type == &"aether" or info.attack.damage_type == &"storm"):
		_trigger_magic_stagger(0.9)
		return
	_check_phase_transitions()


## Called by ElementalComboSystem when any Elemental Combination detonates on the boss.
func on_elemental_combo(_combo: ElementalComboDefinition) -> void:
	if health.is_dead() or _combo_break_cooldown > 0.0:
		return
	_combo_break_cooldown = 4.0
	if crystal_shield_active:
		_shatter_crystal_shield()
	else:
		_trigger_magic_stagger(1.2)


func _trigger_magic_stagger(duration: float) -> void:
	_combo_break_cooldown = 4.0
	_play_sound(definition.shield_break_sound)
	slam_hitbox.deactivate()
	slam_visual.visible = false
	shockwave_ring.visible = false
	_telegraph = 0.0
	action_state = ActionState.STAGGER
	_state_timer = duration
	_check_phase_transitions()


func _check_phase_transitions() -> void:
	var frac := health.get_fraction()
	if phase < 2 and frac <= definition.phase2_threshold:
		phase = 2
		phase_changed.emit(phase)
		if not _phase2_triggered:
			_phase2_triggered = true
			_set_crystal_shield(true)
	if phase < 3 and frac <= definition.phase3_threshold:
		phase = 3
		phase_changed.emit(phase)


func _set_crystal_shield(active: bool) -> void:
	if crystal_shield_active == active:
		return
	crystal_shield_active = active
	hurtbox.resistances[&"physical"] = definition.shield_physical_resistance if active else 0.0
	if shield_visual != null:
		shield_visual.visible = active
	shield_changed.emit(active)


func _shatter_crystal_shield() -> void:
	_set_crystal_shield(false)
	_combo_break_cooldown = 4.0 # prevent same-hit combo from shortening 1.6s break stagger to 1.2s
	_play_sound(definition.shield_break_sound)
	slam_hitbox.deactivate()
	slam_visual.visible = false
	shockwave_ring.visible = false
	_telegraph = 0.0
	action_state = ActionState.STAGGER
	_state_timer = definition.shield_break_stagger
	_check_phase_transitions()


func _on_died() -> void:
	_set_crystal_shield(false)
	slam_hitbox.deactivate()
	slam_visual.visible = false
	shockwave_ring.visible = false
	_telegraph = 0.0
	status.clear()
	collision_layer = 0
	hurtbox.set_deferred(&"monitorable", false)
	action_state = ActionState.DEAD
	_corpse_timer = 1.6
	defeated.emit(self)


func _tick_dead(delta: float) -> void:
	_corpse_timer -= delta
	var t := clampf(1.0 - _corpse_timer / 1.6, 0.0, 1.0)
	model.scale = Vector3.ONE * maxf(1.0 - t * 0.9, 0.05)
	_body_material.emission_energy_multiplier = 0.0
	_core_material.emission_energy_multiplier = 0.0
	if _corpse_timer <= 0.0:
		queue_free()


func _update_visuals(delta: float) -> void:
	_flash_left = maxf(_flash_left - delta, 0.0)
	var energy := 0.0
	var color := Color(0.75, 0.35, 1.0)
	if _flash_left > 0.0 and flash_enabled:
		energy = 2.6
		color = Color(1, 1, 1)
	elif _telegraph > 0.0:
		energy = 0.6 + 3.2 * _telegraph
		color = Color(1.0, 0.28, 0.16) if _current_attack_kind == &"slam" else Color(0.85, 0.32, 1.0)
	elif status.has(StatusEffects.CHILL):
		energy = 1.0
		color = Color(0.35, 0.65, 1.0)
	elif crystal_shield_active:
		energy = 1.1
		color = Color(1.0, 0.82, 0.25)
	if not is_equal_approx(energy, _body_material.emission_energy_multiplier):
		_body_material.emission_energy_multiplier = energy
	if _body_material.emission != color:
		_body_material.emission = color
	var core_energy := 3.0 if phase >= 3 else 1.8
	if not is_equal_approx(core_energy, _core_material.emission_energy_multiplier):
		_core_material.emission_energy_multiplier = core_energy


func _apply_gravity(delta: float) -> void:
	if is_on_floor() and velocity.y <= 0.0:
		velocity.y = 0.0
	else:
		velocity.y = maxf(velocity.y - 24.0 * delta, -40.0)


func _damp_horizontal(delta: float) -> void:
	var h := Vector3(velocity.x, 0.0, velocity.z).move_toward(Vector3.ZERO, definition.acceleration * delta)
	velocity.x = h.x
	velocity.z = h.z


func _face_toward(point: Vector3, delta: float) -> void:
	var delta_pos := point - global_position
	if Vector2(delta_pos.x, delta_pos.z).length_squared() < 0.0001:
		return
	var target_yaw := atan2(-delta_pos.x, -delta_pos.z)
	rotation.y = lerp_angle(rotation.y, target_yaw, 1.0 - exp(-definition.turn_rate * delta))


func _facing_direction() -> Vector3:
	var f := -global_transform.basis.z
	f.y = 0.0
	return f.normalized() if f.length_squared() > 0.0001 else Vector3.FORWARD


func _flat_distance_to(point: Vector3) -> float:
	return Vector2(point.x - global_position.x, point.z - global_position.z).length()


func _play_sound(stream: AudioStream) -> void:
	if stream == null or audio == null:
		return
	audio.stream = stream
	audio.pitch_scale = randf_range(0.95, 1.05)
	audio.play()
