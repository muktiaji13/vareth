class_name SpellCaster
extends Node
## Player-side spell logic: slots, cooldowns, mana payment, aiming and delivery. The Cast state
## owns the timing (windup/recovery); this node validates, pays, and spawns the effect.
##
## Flow: try_begin(slot) -> [Cast state windup] -> release(spell) -> projectile or burst.

signal spell_started(slot: int, spell: SpellDefinition)
signal spell_released(spell: SpellDefinition)
## reason: &"empty" | &"cooldown" | &"no_mana" | &"dead"
signal cast_failed(slot: int, reason: StringName)

const PROJECTILE_SCENE := preload("res://scenes/magic/spell_projectile.tscn")
const IMPACT_SCENE := preload("res://scenes/magic/spell_impact_vfx.tscn")
const FIZZLE_SOUND := preload("res://assets/audio/sfx/fizzle.wav")
const SFX_BUS := &"SFX"
const MAX_BURST_TARGETS := 32

## Tests can force the aim direction instead of reading the camera.
var aim_override := Vector3.ZERO

var player: PlayerController
var mana: Mana
var config: PlayerMagicConfig
var _cooldowns: Array[float] = [0.0, 0.0, 0.0, 0.0]
var _cast_audio: AudioStreamPlayer
var _fizzle_audio: AudioStreamPlayer


func setup(owner_player: PlayerController, mana_pool: Mana, magic_config: PlayerMagicConfig) -> void:
	player = owner_player
	mana = mana_pool
	config = magic_config
	_cast_audio = _make_audio_player(&"CastAudio")
	_fizzle_audio = _make_audio_player(&"FizzleAudio")
	_fizzle_audio.stream = FIZZLE_SOUND


func get_spell(slot: int) -> SpellDefinition:
	return config.slots[slot] if slot >= 0 and slot < config.slots.size() else null


## Remaining cooldown as a fraction of the spell's cooldown (1 = just cast, 0 = ready).
func get_cooldown_fraction(slot: int) -> float:
	var spell := get_spell(slot)
	if spell == null or spell.cooldown <= 0.0:
		return 0.0
	return clampf(_cooldowns[slot] / spell.cooldown, 0.0, 1.0)


func is_ready(slot: int) -> bool:
	return _cooldowns[slot] <= 0.0


func reset_cooldowns() -> void:
	_cooldowns = [0.0, 0.0, 0.0, 0.0]


## Validates, pays mana, starts the cooldown and enters the Cast state. Returns true on success.
func try_begin(slot: int) -> bool:
	var spell := get_spell(slot)
	var reason := _check_castable(slot, spell)
	if reason != &"":
		cast_failed.emit(slot, reason)
		if reason == &"no_mana":
			_play(_fizzle_audio, FIZZLE_SOUND)
		return false
	mana.spend(spell.mana_cost)
	_cooldowns[slot] = spell.cooldown
	_play(_cast_audio, spell.cast_sound)
	player.state_machine.transition_to(&"Cast", {"spell": spell, "slot": slot})
	spell_started.emit(slot, spell)
	return true


## Called by the Cast state when the windup ends: the spell leaves the caster.
func release(spell: SpellDefinition) -> void:
	var origin := player.global_position + Vector3.UP * config.cast_origin_height
	var direction := compute_aim_direction(origin)
	match spell.kind:
		SpellDefinition.Kind.PROJECTILE:
			_release_projectile(spell, origin, direction)
		SpellDefinition.Kind.BURST:
			_release_burst(spell, origin, direction)
	spell_released.emit(spell)


## Resolves a hit on a Hurtbox: damage through the normal path, then the spell's status effect.
func deliver_hit(hurtbox: Hurtbox, spell: SpellDefinition, direction: Vector3) -> bool:
	var info := hurtbox.receive_hit(spell.get_attack(), player, direction)
	if info == null:
		return false
	if spell.status_effect != &"":
		var status := hurtbox.actor.get_node_or_null(^"StatusEffects") as StatusEffects
		if status != null:
			status.apply(spell.status_effect, spell.status_duration, spell.status_magnitude)
	player.hit_landed.emit(hurtbox, info) # drives the HUD target bar and hit feedback
	return true


func spawn_impact(position: Vector3, spell: SpellDefinition, radius: float) -> void:
	var vfx := IMPACT_SCENE.instantiate() as SpellImpactVfx
	vfx.position = position
	player.get_parent().add_child(vfx)
	vfx.play(spell.color, radius, spell.impact_sound)


## Aim priority: 1) an enemy under the crosshair ray, 2) soft aim assist (an enemy near the
## camera direction in line of sight), 3) the point the ray hits (ground, wall) or straight ahead.
func compute_aim_direction(origin: Vector3) -> Vector3:
	if aim_override != Vector3.ZERO:
		return aim_override.normalized()
	var camera := player.camera_rig.camera
	var from := camera.global_position
	var forward := -camera.global_transform.basis.z
	var to := from + forward * config.aim_distance
	var space := player.get_world_3d().direct_space_state
	var query := PhysicsRayQueryParameters3D.create(from, to, PhysicsLayers.WORLD | PhysicsLayers.ENEMY_HURTBOX)
	query.collide_with_areas = true
	var hit := space.intersect_ray(query)
	if not hit.is_empty() and hit["collider"] is Hurtbox:
		return _direction_to(origin, hit["position"], forward)
	var assist := _find_assist_target(origin, player.camera_rig.get_forward_flat())
	if assist != Vector3.INF:
		return _direction_to(origin, assist, forward)
	return _direction_to(origin, hit.get("position", to), forward)


func _direction_to(origin: Vector3, point: Vector3, fallback: Vector3) -> Vector3:
	var direction := point - origin
	if direction.length() < 1.0 or direction.dot(fallback) < 0.2:
		return fallback # target point too close or behind the caster: fire straight ahead
	return direction.normalized()


## Centre of the best enemy hurtbox inside the assist cone with a clear line of sight, or INF.
func _find_assist_target(origin: Vector3, forward_flat: Vector3) -> Vector3:
	if config.aim_assist_degrees <= 0.0:
		return Vector3.INF
	var sphere := SphereShape3D.new()
	sphere.radius = config.aim_assist_range
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = sphere
	query.transform = Transform3D(Basis.IDENTITY, origin)
	query.collision_mask = PhysicsLayers.ENEMY_HURTBOX
	query.collide_with_areas = true
	query.collide_with_bodies = false
	var space := player.get_world_3d().direct_space_state
	var cos_limit := cos(deg_to_rad(config.aim_assist_degrees))
	var best_alignment := cos_limit
	var best := Vector3.INF
	for result in space.intersect_shape(query, MAX_BURST_TARGETS):
		var hurtbox := result["collider"] as Hurtbox
		if hurtbox == null or hurtbox.target_health == null or hurtbox.target_health.is_dead():
			continue
		var center := hurtbox.get_center()
		var flat := Vector3(center.x - origin.x, 0.0, center.z - origin.z)
		if flat.length_squared() < 0.0001:
			continue
		var alignment := forward_flat.dot(flat.normalized())
		if alignment < best_alignment:
			continue
		var los := PhysicsRayQueryParameters3D.create(origin, center, PhysicsLayers.WORLD)
		if not space.intersect_ray(los).is_empty():
			continue # a wall is in the way
		best_alignment = alignment
		best = center
	return best


func _check_castable(slot: int, spell: SpellDefinition) -> StringName:
	if player.is_dead():
		return &"dead"
	if spell == null:
		return &"empty"
	if _cooldowns[slot] > 0.0:
		return &"cooldown"
	if not mana.can_afford(spell.mana_cost):
		return &"no_mana"
	return &""


func _release_projectile(spell: SpellDefinition, origin: Vector3, direction: Vector3) -> void:
	# Casting at point-blank range into a wall: the bolt would start inside it, so fizzle on the spot.
	var muzzle_distance := 0.6 + spell.projectile_radius
	var blocked := player.get_world_3d().direct_space_state.intersect_ray(
			PhysicsRayQueryParameters3D.create(origin, origin + direction * muzzle_distance, PhysicsLayers.WORLD))
	if not blocked.is_empty():
		spawn_impact(blocked["position"], spell, spell.projectile_radius * 5.0)
		return
	var projectile := PROJECTILE_SCENE.instantiate() as SpellProjectile
	projectile.setup(self, spell, direction)
	projectile.position = origin + direction * 0.6 # clear of the caster's own body
	player.get_parent().add_child(projectile)


func _release_burst(spell: SpellDefinition, origin: Vector3, direction: Vector3) -> void:
	var flat := Vector3(direction.x, 0.0, direction.z)
	flat = flat.normalized() if flat.length_squared() > 0.0001 else player.get_facing_direction()
	var center := Vector3(origin.x, player.global_position.y + 1.0, origin.z) + flat * spell.burst_forward_offset
	var sphere := SphereShape3D.new()
	sphere.radius = spell.burst_radius
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = sphere
	query.transform = Transform3D(Basis.IDENTITY, center)
	query.collision_mask = PhysicsLayers.ENEMY_HURTBOX | PhysicsLayers.SPELL_TARGET
	query.collide_with_areas = true
	query.collide_with_bodies = false
	var seen: Array = []
	for result in player.get_world_3d().direct_space_state.intersect_shape(query, MAX_BURST_TARGETS):
		var collider: Object = result["collider"]
		if collider in seen:
			continue
		seen.append(collider)
		if collider is Hurtbox:
			var away := (collider.actor as Node3D).global_position - player.global_position
			away.y = 0.0
			deliver_hit(collider, spell, away.normalized() if away.length_squared() > 0.0001 else flat)
		elif collider is SpellReceptor:
			collider.apply_spell(spell, player)
	spawn_impact(center, spell, spell.burst_radius)


func _physics_process(delta: float) -> void:
	for slot in _cooldowns.size():
		if _cooldowns[slot] > 0.0:
			_cooldowns[slot] = maxf(_cooldowns[slot] - delta, 0.0)


func _make_audio_player(player_name: StringName) -> AudioStreamPlayer:
	var audio := AudioStreamPlayer.new()
	audio.name = player_name
	audio.bus = SFX_BUS
	audio.max_polyphony = 4
	add_child(audio)
	return audio


func _play(audio: AudioStreamPlayer, stream: AudioStream) -> void:
	if stream == null:
		return
	audio.stream = stream
	audio.pitch_scale = randf_range(0.96, 1.04) # small variation so repeats do not machine-gun
	audio.play()
