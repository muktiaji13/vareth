class_name PlayerController
extends CharacterBody3D
## Third-person player body. Owns shared movement helpers; per-state rules live in
## scripts/player/states/. Tuning comes from PlayerMovementConfig (no magic numbers here).
## Origin is at the player's feet. The model faces -Z at yaw 0.

signal jumped
signal landed(impact_speed: float, is_hard: bool)
signal respawned
signal hit_landed(hurtbox: Hurtbox, info: DamageInfo)
signal damaged(info: DamageInfo)
signal died
signal revived
signal saber_status_message(text: String)
signal screen_flash_requested(color: Color, duration: float)

@export var movement: PlayerMovementConfig
@export var combat: PlayerCombatConfig
@export var magic: PlayerMagicConfig
## Falling below this world Y teleports the player back to the spawn point.
@export var respawn_height := -30.0

## Camera-relative desired move direction on the XZ plane (unit length or zero).
var wish_direction := Vector3.ZERO
var coyote_available := false
var time_since_grounded := 0.0
## Vertical speed recorded just before the last move_and_slide (used for landing impact).
var last_vertical_speed := 0.0
## Scales ground speed; hard landings lower it.
var movement_multiplier := 1.0
var spawn_transform := Transform3D.IDENTITY
var dodge_cooldown_left := 0.0
## States that must control facing themselves (attacks, dodge) set this.
var facing_locked := false
var inventory: InventorySystem
var progression: ProgressionSystem
var _derived_stats: Dictionary = {}
var _hit_invulnerability_left := 0.0
var _blink_invulnerability_left := 0.0

## True after a teleport until the next move_and_slide: is_on_floor() describes the old position.
var _floor_state_stale := false

@onready var input: PlayerInput = $PlayerInput
@onready var state_machine: StateMachine = $StateMachine
@onready var model: Node3D = $Model
@onready var camera_rig: CameraRig = $CameraRig
@onready var interaction_sensor: InteractionSensor = $InteractionSensor
@onready var health: Health = $Health
@onready var hurtbox: Hurtbox = $Hurtbox
@onready var hitbox: Hitbox = $Model/Hitbox
@onready var swing_visual: Node3D = $Model/Hitbox/SwingVisual
@onready var combat_feedback: CombatFeedback = $CombatFeedback
@onready var mana: Mana = $Mana
@onready var spell_caster: SpellCaster = $SpellCaster
@onready var status: StatusEffects = get_node_or_null(^"StatusEffects") as StatusEffects
@onready var saber_kit: SaberCombatKit = get_node_or_null(^"SaberCombatKit") as SaberCombatKit
@onready var saber_voice: SaberVoicePlayer = get_node_or_null(^"SaberVoicePlayer") as SaberVoicePlayer
@onready var saber_vfx: SaberVfx = get_node_or_null(^"SaberVfx") as SaberVfx
@onready var sword_trail: SaberSwordTrail = get_node_or_null(^"SwordTrail") as SaberSwordTrail


func _ready() -> void:
	if movement == null:
		push_warning("PlayerController: no PlayerMovementConfig assigned, using defaults")
		movement = PlayerMovementConfig.new()
	var problems := movement.validate()
	if not problems.is_empty():
		for problem in problems:
			push_error("PlayerMovementConfig: " + problem)
		movement = PlayerMovementConfig.new()

	if combat == null:
		push_warning("PlayerController: no PlayerCombatConfig assigned, using empty defaults")
		combat = PlayerCombatConfig.new()
	var combat_problems := combat.validate()
	if not combat_problems.is_empty():
		for problem in combat_problems:
			push_error("PlayerCombatConfig: " + problem)

	if magic == null:
		push_warning("PlayerController: no PlayerMagicConfig assigned, using empty defaults")
		magic = PlayerMagicConfig.new()
	var magic_problems := magic.validate()
	if not magic_problems.is_empty():
		for problem in magic_problems:
			push_error("PlayerMagicConfig: " + problem)
		magic = PlayerMagicConfig.new()
	mana.configure(magic)
	spell_caster.setup(self, mana, magic)

	add_to_group(&"player")
	collision_layer = PhysicsLayers.PLAYER
	collision_mask = PhysicsLayers.WORLD | PhysicsLayers.ENEMY
	hurtbox.collision_layer = PhysicsLayers.PLAYER_HURTBOX
	hurtbox.collision_mask = 0
	hitbox.collision_layer = 0
	hitbox.collision_mask = PhysicsLayers.ENEMY_HURTBOX
	health.max_health = combat.max_health
	health.reset()
	health.died.connect(_on_died)
	hurtbox.hit_received.connect(_on_hit_received)
	hitbox.hit_landed.connect(_on_melee_hit_landed)
	hitbox.activated.connect(func() -> void: swing_visual.visible = true)
	hitbox.deactivated.connect(func() -> void: swing_visual.visible = false)
	swing_visual.visible = false
	combat_feedback.bind(self)
	floor_snap_length = movement.floor_snap_length
	floor_max_angle = deg_to_rad(movement.floor_max_angle_degrees)
	floor_stop_on_slope = true
	floor_constant_speed = true
	floor_block_on_wall = true

	spawn_transform = global_transform
	input.configure(movement.jump_buffer_time, combat.input_buffer_time)
	input.interact_requested.connect(_on_interact_requested)
	interaction_sensor.setup(self)
	state_machine.setup(self)
	state_machine.start(&"Fall") # settles into Idle/Move on the first grounded tick


func _physics_process(delta: float) -> void:
	if global_position.y < respawn_height:
		respawn()
	input.poll(delta)
	_tick_combat_timers(delta)
	_update_grounded(delta)
	wish_direction = compute_wish_direction(input.move_vector, camera_rig.yaw)
	state_machine.physics_update(delta)
	last_vertical_speed = velocity.y
	move_and_slide()
	_floor_state_stale = false
	_update_facing(delta)


# --- Helpers used by states -------------------------------------------------

## Floor contact that states should trust. Unlike is_on_floor(), it is false right after a
## teleport, when the engine's floor flag still describes the previous position.
func is_grounded() -> bool:
	return is_on_floor() and not _floor_state_stale


func has_move_input() -> bool:
	return wish_direction != Vector3.ZERO


func get_gait_speed() -> float:
	return movement.get_speed_for_gait(input.get_gait(movement)) * movement_multiplier * get_move_speed_multiplier()


## A fresh (buffered) press, or the button still held while grounded (hold-to-hop).
func try_consume_jump() -> bool:
	if input.consume_jump():
		return true
	return movement.auto_jump_when_held and input.jump_held and is_grounded()


func can_coyote_jump() -> bool:
	return coyote_available and time_since_grounded <= movement.coyote_time


func accelerate_ground(direction: Vector3, speed: float, delta: float) -> void:
	var rate := movement.ground_acceleration if direction != Vector3.ZERO \
			else movement.ground_deceleration
	_accelerate_horizontal(direction * speed, rate, delta)


func accelerate_air(direction: Vector3, speed: float, delta: float) -> void:
	var rate := movement.air_acceleration if direction != Vector3.ZERO \
			else movement.air_deceleration
	_accelerate_horizontal(direction * speed, rate, delta)


func apply_gravity(delta: float) -> void:
	if is_grounded() and velocity.y <= 0.0:
		velocity.y = 0.0
		return
	var gravity_scale := movement.fall_gravity_multiplier if velocity.y < 0.0 else 1.0
	velocity.y = maxf(velocity.y - movement.gravity * gravity_scale * delta,
			-movement.terminal_speed)


# --- Combat -------------------------------------------------------------------

func is_dead() -> bool:
	return health.is_dead()


func can_dodge() -> bool:
	return dodge_cooldown_left <= 0.0


## Recomputes derived stats from ProgressionSystem + InventorySystem. Clamps current HP/Mana
## without free-healing so swapping gear never restores lost health or mana.
func refresh_rpg_stats() -> void:
	if progression == null:
		_derived_stats.clear()
		return
	_derived_stats = progression.compute_stats(inventory)
	var new_max_hp := float(_derived_stats["max_health"])
	health.max_health = new_max_hp
	if not health.is_dead():
		health.current = minf(health.current, new_max_hp)
	health.changed.emit(health.current, health.max_health)
	var new_max_mana := float(_derived_stats["max_mana"])
	mana.max_mana = new_max_mana
	mana.regen_per_second = float(_derived_stats["mana_regen"])
	mana.current = minf(mana.current, new_max_mana)
	mana.changed.emit(mana.current, mana.max_mana)
	hurtbox.armor = float(_derived_stats["armor"])


func get_melee_bonus_damage() -> float:
	if not _derived_stats.is_empty():
		return float(_derived_stats.get("melee_flat", 0.0))
	return inventory.get_attack_bonus() if inventory != null else 0.0


func get_melee_damage_multiplier() -> float:
	var base := float(_derived_stats.get("melee_mult", 1.0))
	if saber_kit != null:
		base *= saber_kit.get_attack_multiplier()
	return base


func get_spell_bonus_damage() -> float:
	return float(_derived_stats.get("spell_flat", 0.0))


func get_spell_damage_multiplier() -> float:
	var base := float(_derived_stats.get("spell_mult", 1.0))
	if status != null and status.has(StatusEffects.AETHER_SURGE):
		base *= (1.0 + status.get_magnitude(StatusEffects.AETHER_SURGE))
	if saber_kit != null:
		base *= saber_kit.get_attack_multiplier()
	return base


func grant_blink_invulnerability(duration: float) -> void:
	if duration <= 0.0 or is_dead():
		return
	health.set_invulnerable(&"blink", true)
	_blink_invulnerability_left = maxf(_blink_invulnerability_left, duration)


func get_mana_cost_multiplier() -> float:
	return float(_derived_stats.get("mana_cost_mult", 1.0))


func get_move_speed_multiplier() -> float:
	return float(_derived_stats.get("move_speed_mult", 1.0))


func get_dodge_cooldown_multiplier() -> float:
	return float(_derived_stats.get("dodge_cd_mult", 1.0))


func get_potion_multiplier() -> float:
	return float(_derived_stats.get("potion_mult", 1.0))


## Starts a buffered dodge, heavy or light attack if one is pending. Returns true if it did.
## Called by states that allow combat actions (grounded, not recovering from a hard landing).
func try_combat_action() -> bool:
	if is_dead():
		return false
	if saber_kit != null and saber_kit.ultimate_in_progress:
		return false
	if try_dodge():
		return true
	if input.consume_combat(&"saber_ultimate"):
		if saber_kit != null and saber_kit.is_ultimate_ready():
			state_machine.transition_to(&"Ultimate")
			return true
		elif saber_kit != null:
			saber_status_message.emit("Excalibur charging (%d%% / 100%%)" % floori(saber_kit.energy))
	for i in PlayerInput.SABER_SKILL_ACTIONS.size():
		if input.consume_combat(PlayerInput.SABER_SKILL_ACTIONS[i]):
			if saber_kit != null and saber_kit.is_skill_ready(i):
				state_machine.transition_to(&"SaberSkill", {"skill_index": i + 1})
				return true
			elif saber_kit != null:
				saber_status_message.emit("Skill %d on cooldown (%.1fs)" % [i + 1, saber_kit.get_skill_cooldown(i)])
	for slot in PlayerInput.SPELL_ACTIONS.size():
		if input.consume_combat(PlayerInput.SPELL_ACTIONS[slot]) and spell_caster.try_begin(slot):
			return true
	if input.consume_combat(&"attack_heavy"):
		state_machine.transition_to(&"Attack", {"attack": combat.heavy_attack, "combo_index": 0, "kind": &"heavy"})
		return true
	if input.consume_combat(&"attack_light"):
		start_light_attack(0)
		return true
	return false


func try_dodge() -> bool:
	if not can_dodge() or not input.consume_combat(&"dodge"):
		return false
	state_machine.transition_to(&"Dodge")
	return true


func start_light_attack(combo_index: int) -> void:
	if combo_index >= combat.light_combo.size():
		return
	state_machine.transition_to(&"Attack", {"attack": combat.light_combo[combo_index],
			"combo_index": combo_index, "kind": &"light"})


## Brings the player back to full health at the spawn point (retry after death).
func revive() -> void:
	health.reset()
	_hit_invulnerability_left = 0.0
	_blink_invulnerability_left = 0.0
	dodge_cooldown_left = 0.0
	if status != null:
		status.clear()
	mana.regen_enabled = true
	mana.refill()
	spell_caster.reset_cooldowns()
	spell_caster.clear_active_projectiles()
	camera_rig.trauma = 0.0
	hitbox.deactivate()
	teleport_to(spawn_transform)
	revived.emit()


## Restores HP/Mana from a save file cleanly (clears Dead state, resets cooldowns & timers).
func restore_vitals(hp: float, mana_val: float) -> void:
	var was_dead := is_dead()
	health.reset()
	health.current = clampf(hp, 1.0, health.max_health)
	health.changed.emit(health.current, health.max_health)
	_hit_invulnerability_left = 0.0
	_blink_invulnerability_left = 0.0
	dodge_cooldown_left = 0.0
	if status != null:
		status.clear()
	mana.regen_enabled = true
	mana.current = clampf(mana_val, 0.0, mana.max_mana)
	mana.changed.emit(mana.current, mana.max_mana)
	spell_caster.reset_cooldowns()
	spell_caster.clear_active_projectiles()
	camera_rig.trauma = 0.0
	hitbox.deactivate()
	if was_dead:
		revived.emit()


func _tick_combat_timers(delta: float) -> void:
	dodge_cooldown_left = maxf(dodge_cooldown_left - delta, 0.0)
	if saber_kit != null:
		saber_kit.tick(delta, not is_dead())
		if saber_vfx != null:
			saber_vfx.set_attack_buff_aura(saber_kit.is_attack_buff_active())
			saber_vfx.set_weapon_empower(saber_kit.dragons_core_active)
	if _hit_invulnerability_left > 0.0:
		_hit_invulnerability_left -= delta
		if _hit_invulnerability_left <= 0.0:
			health.set_invulnerable(&"hit", false)
	if _blink_invulnerability_left > 0.0:
		_blink_invulnerability_left -= delta
		if _blink_invulnerability_left <= 0.0:
			health.set_invulnerable(&"blink", false)


func _on_melee_hit_landed(area: Hurtbox, info: DamageInfo) -> void:
	if saber_kit != null and info != null and info.attack != null:
		var gain := 8.0 if info.attack == combat.heavy_attack else 4.0
		saber_kit.add_energy(gain)
	hit_landed.emit(area, info)


func _on_hit_received(info: DamageInfo) -> void:
	damaged.emit(info)
	if health.is_dead():
		return # _on_died moves to Dead
	if combat.hit_invulnerability > 0.0:
		health.set_invulnerable(&"hit", true)
		_hit_invulnerability_left = combat.hit_invulnerability
	if info.amount <= 0.0:
		return # fully absorbed by Aether Shield: keep grace i-frames without interrupting action
	if saber_voice != null:
		saber_voice.play_voice(&"damage", false)
	hitbox.deactivate()
	state_machine.transition_to(&"Hit", {"knockback": info.knockback,
			"time": maxf(info.stagger_time, combat.min_hit_stun)})


func _on_died() -> void:
	mana.regen_enabled = false
	_blink_invulnerability_left = 0.0
	if status != null:
		status.clear()
	if saber_voice != null:
		saber_voice.play_voice(&"defeated")
	hitbox.deactivate()
	state_machine.transition_to(&"Dead")
	died.emit()


## Used by Void Blink to relocate safely without forcing a Fall state transition.
func apply_blink_position(destination: Vector3) -> void:
	global_position = destination
	velocity.y = 0.0
	coyote_available = false
	time_since_grounded = INF
	_floor_state_stale = true
	reset_physics_interpolation()
	camera_rig.snap_to_target()


# --- World interaction ------------------------------------------------------

## Sets the point respawns return to and moves the player there.
func set_spawn(spawn: Transform3D) -> void:
	spawn_transform = Transform3D(Basis.IDENTITY, spawn.origin)
	teleport_to(spawn)


## `restore_control` = false moves the body but leaves the state machine alone (a corpse
## returning from outside the world must stay dead). Keeps Player root unrotated so local
## model yaw always matches world yaw.
func teleport_to(destination: Transform3D, restore_control: bool = true) -> void:
	var spawn_yaw := destination.basis.get_euler().y
	global_transform = Transform3D(Basis.IDENTITY, destination.origin)
	if absf(spawn_yaw) > 0.0001:
		model.rotation.y = spawn_yaw
	velocity = Vector3.ZERO
	last_vertical_speed = 0.0
	coyote_available = false
	time_since_grounded = INF
	_floor_state_stale = true
	reset_physics_interpolation()
	camera_rig.snap_to_target()
	input.clear_buffers()
	if restore_control:
		state_machine.transition_to(&"Fall")


func respawn() -> void:
	teleport_to(spawn_transform, not is_dead())
	respawned.emit()


## Camera-relative direction on the XZ plane. `move_vector.y` > 0 means backwards.
static func compute_wish_direction(move_vector: Vector2, yaw: float) -> Vector3:
	var direction := Vector3(move_vector.x, 0.0, move_vector.y).rotated(Vector3.UP, yaw)
	if direction.length_squared() < 0.0001:
		return Vector3.ZERO
	return direction.normalized()


# --- Internals --------------------------------------------------------------

func _accelerate_horizontal(target_velocity: Vector3, rate: float, delta: float) -> void:
	var horizontal := Vector3(velocity.x, 0.0, velocity.z)
	horizontal = horizontal.move_toward(target_velocity, rate * delta)
	velocity.x = horizontal.x
	velocity.z = horizontal.z


func _update_grounded(delta: float) -> void:
	if is_grounded() and velocity.y <= 0.01:
		time_since_grounded = 0.0
		coyote_available = true
	else:
		time_since_grounded += delta


## Instantly turns the model toward `direction` (XZ). No-op for a zero vector.
func snap_facing(direction: Vector3) -> void:
	if Vector2(direction.x, direction.z).length_squared() > 0.0001:
		model.rotation.y = atan2(-direction.x, -direction.z)


## Unit vector the model is facing on the XZ plane.
func get_facing_direction() -> Vector3:
	var forward := -model.global_transform.basis.z
	forward.y = 0.0
	return forward.normalized()


func _update_facing(delta: float) -> void:
	if wish_direction == Vector3.ZERO or facing_locked:
		return
	var target_yaw := atan2(-wish_direction.x, -wish_direction.z)
	var weight := 1.0 - exp(-movement.turn_rate * delta)
	model.rotation.y = lerp_angle(model.rotation.y, target_yaw, weight)


func _on_interact_requested() -> void:
	if not is_dead():
		interaction_sensor.try_interact()
