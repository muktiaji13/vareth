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

const SFX_BUS := &"SFX"
const MAX_BURST_TARGETS := 32
const MAX_SWEEP_PASSES := 8
const ASSIST_MAX_VERTICAL_DEGREES := 30.0
const ASSIST_CLOSE_VERTICAL_METERS := 4.0

## Exported (not `const preload`) so GDScript class references never pin scene RIDs past exit.
@export var projectile_scene: PackedScene
@export var impact_scene: PackedScene
@export var fizzle_sound: AudioStream

## Tests can force the aim direction instead of reading the camera.
var aim_override := Vector3.ZERO

var player: PlayerController
var mana: Mana
var config: PlayerMagicConfig
var _cooldowns: Array[float] = [0.0, 0.0, 0.0, 0.0]
var _active_projectiles: Array[SpellProjectile] = []
var _cast_audio: AudioStreamPlayer
var _fizzle_audio: AudioStreamPlayer


func setup(owner_player: PlayerController, mana_pool: Mana, magic_config: PlayerMagicConfig) -> void:
	player = owner_player
	mana = mana_pool
	config = magic_config
	if _cast_audio == null:
		_cast_audio = _make_audio_player(&"CastAudio")
	if _fizzle_audio == null:
		_fizzle_audio = _make_audio_player(&"FizzleAudio")
	_fizzle_audio.stream = fizzle_sound


func _exit_tree() -> void:
	clear_active_projectiles()


func get_spell(slot: int) -> SpellDefinition:
	if config == null:
		return null
	return config.slots[slot] if slot >= 0 and slot < config.slots.size() else null


## Remaining cooldown as a fraction of the spell's cooldown (1 = just cast, 0 = ready).
func get_cooldown_fraction(slot: int) -> float:
	if slot < 0 or slot >= _cooldowns.size():
		return 0.0
	var spell := get_spell(slot)
	if spell == null or spell.cooldown <= 0.0:
		return 0.0
	return clampf(_cooldowns[slot] / spell.cooldown, 0.0, 1.0)


func is_ready(slot: int) -> bool:
	return slot >= 0 and slot < _cooldowns.size() and _cooldowns[slot] <= 0.0


func reset_cooldowns() -> void:
	_cooldowns = [0.0, 0.0, 0.0, 0.0]


func stop_cast_audio() -> void:
	if _cast_audio != null and _cast_audio.playing:
		_cast_audio.stop()


func clear_active_projectiles() -> void:
	for projectile in _active_projectiles:
		if is_instance_valid(projectile) and not projectile.is_queued_for_deletion():
			projectile.queue_free()
	_active_projectiles.clear()


func unregister_projectile(projectile: SpellProjectile) -> void:
	_active_projectiles.erase(projectile)


func get_effective_mana_cost(spell: SpellDefinition) -> float:
	if spell == null:
		return 0.0
	var mult := player.get_mana_cost_multiplier() if is_instance_valid(player) else 1.0
	return roundf(spell.mana_cost * mult * 10.0) / 10.0


## Validates, pays mana, starts the cooldown and enters the Cast state. Returns true on success.
func try_begin(slot: int) -> bool:
	var spell := get_spell(slot)
	var reason := _check_castable(slot, spell)
	if reason != &"":
		cast_failed.emit(slot, reason)
		if reason == &"no_mana":
			_play(_fizzle_audio, fizzle_sound)
		return false
	mana.spend(get_effective_mana_cost(spell))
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
	if spell.status_effect != &"" and (hurtbox.target_health == null or not hurtbox.target_health.is_dead()):
		var status := hurtbox.actor.get_node_or_null(^"StatusEffects") as StatusEffects
		if status != null:
			status.apply(spell.status_effect, spell.status_duration, spell.status_magnitude)
	player.hit_landed.emit(hurtbox, info) # drives the HUD target bar and hit feedback
	return true


func spawn_impact(world_pos: Vector3, spell: SpellDefinition, radius: float) -> void:
	var parent := _spawn_parent()
	if parent == null or impact_scene == null:
		return
	var vfx := impact_scene.instantiate() as SpellImpactVfx
	vfx.position = parent.to_local(world_pos)
	parent.add_child(vfx)
	vfx.play(spell.color, radius, spell.impact_sound)


## Aim priority: 1) a living enemy in front of the player under the crosshair ray, 2) soft aim
## assist (an enemy near the camera direction in line of sight), 3) the point the ray hits or ahead.
func compute_aim_direction(origin: Vector3) -> Vector3:
	if aim_override != Vector3.ZERO:
		return aim_override.normalized()
	var camera := player.camera_rig.camera
	var from := camera.global_position
	var forward := -camera.global_transform.basis.z
	var to := from + forward * config.aim_distance
	var space := player.get_world_3d().direct_space_state
	var mask := PhysicsLayers.WORLD | PhysicsLayers.ENEMY_HURTBOX | PhysicsLayers.SPELL_TARGET
	var query := PhysicsRayQueryParameters3D.create(from, to, mask)
	query.collide_with_areas = true
	var hit := space.intersect_ray(query)
	if not hit.is_empty() and hit["collider"] is Hurtbox:
		var hurtbox := hit["collider"] as Hurtbox
		var hit_pos: Vector3 = hit["position"]
		var ahead := (hit_pos - origin).dot(forward) > 0.0
		var alive := hurtbox.target_health == null or not hurtbox.target_health.is_dead()
		if ahead and alive:
			return _direction_to(origin, hit_pos, forward)
	if not hit.is_empty() and hit["collider"] is SpellReceptor:
		var hit_pos: Vector3 = hit["position"]
		if (hit_pos - origin).dot(forward) > 0.0:
			return _direction_to(origin, hit_pos, forward)
	var assist := _find_assist_target(origin, player.camera_rig.get_forward_flat())
	if assist != Vector3.INF:
		return _direction_to(origin, assist, forward)
	return _direction_to(origin, hit.get("position", to), forward)


func _direction_to(origin: Vector3, point: Vector3, fallback: Vector3) -> Vector3:
	var direction := point - origin
	if direction.length() < 0.25:
		return fallback
	var unit := direction.normalized()
	if unit.dot(fallback.normalized()) < 0.15:
		return fallback # target point is behind or far off to the side of the caster
	return unit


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
	var max_vert_slope := tan(deg_to_rad(ASSIST_MAX_VERTICAL_DEGREES))
	var best_alignment := cos_limit
	var best := Vector3.INF
	for result in space.intersect_shape(query, MAX_BURST_TARGETS):
		var hurtbox := result["collider"] as Hurtbox
		if hurtbox == null or hurtbox.target_health == null or hurtbox.target_health.is_dead():
			continue
		var center := hurtbox.get_center()
		var flat := Vector3(center.x - origin.x, 0.0, center.z - origin.z)
		var flat_dist := flat.length()
		if flat_dist < 0.01:
			continue
		if absf(center.y - origin.y) > maxf(ASSIST_CLOSE_VERTICAL_METERS, flat_dist * max_vert_slope):
			continue # too far above or below the caster
		var alignment := forward_flat.dot(flat / flat_dist)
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
	if spell == null or slot < 0 or slot >= _cooldowns.size():
		return &"empty"
	if _cooldowns[slot] > 0.0:
		return &"cooldown"
	if not mana.can_afford(get_effective_mana_cost(spell)):
		return &"no_mana"
	return &""


func _release_projectile(spell: SpellDefinition, origin: Vector3, direction: Vector3) -> void:
	# Sweep from caster origin to muzzle: point-blank enemies, receptors, or walls resolve in order.
	var muzzle_distance := 0.6 + spell.projectile_radius
	var flat := Vector3(direction.x, 0.0, direction.z)
	flat = flat.normalized() if flat.length_squared() > 0.0001 else player.get_facing_direction()
	var space := player.get_world_3d().direct_space_state
	var mask := PhysicsLayers.WORLD | PhysicsLayers.ENEMY_HURTBOX | PhysicsLayers.SPELL_TARGET
	var excluded: Array[RID] = []
	for _pass in MAX_SWEEP_PASSES:
		var query := PhysicsRayQueryParameters3D.create(origin, origin + direction * muzzle_distance, mask)
		query.collide_with_areas = true
		query.collide_with_bodies = true
		query.exclude = excluded
		var hit := space.intersect_ray(query)
		if hit.is_empty():
			break
		var collider: Object = hit["collider"]
		if collider is Hurtbox:
			if deliver_hit(collider, spell, flat):
				spawn_impact(hit["position"], spell, spell.projectile_radius * 5.0)
				return
			excluded.append((collider as CollisionObject3D).get_rid())
		elif collider is SpellReceptor:
			if (collider as SpellReceptor).apply_spell(spell, player):
				spawn_impact(hit["position"], spell, spell.projectile_radius * 5.0)
				return
			excluded.append((collider as CollisionObject3D).get_rid())
		else:
			spawn_impact(hit["position"], spell, spell.projectile_radius * 5.0)
			return
	var parent := _spawn_parent()
	if parent == null or projectile_scene == null:
		return
	var projectile := projectile_scene.instantiate() as SpellProjectile
	projectile.setup(self, spell, direction)
	projectile.position = parent.to_local(origin + direction * 0.6) # clear of the caster's own body
	parent.add_child(projectile)
	_active_projectiles.append(projectile)


func _release_burst(spell: SpellDefinition, origin: Vector3, direction: Vector3) -> void:
	var flat := Vector3(direction.x, 0.0, direction.z)
	flat = flat.normalized() if flat.length_squared() > 0.0001 else player.get_facing_direction()
	var chest := Vector3(origin.x, player.global_position.y + 1.0, origin.z)
	var center := chest + flat * spell.burst_forward_offset
	var space := player.get_world_3d().direct_space_state
	# Clamp the burst center to the player's side of any solid wall.
	var wall_hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(chest, center, PhysicsLayers.WORLD))
	if not wall_hit.is_empty():
		var back_off := minf(0.25, chest.distance_to(wall_hit["position"]))
		center = wall_hit["position"] - flat * back_off
	var sphere := SphereShape3D.new()
	sphere.radius = spell.burst_radius
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = sphere
	query.transform = Transform3D(Basis.IDENTITY, center)
	query.collision_mask = PhysicsLayers.ENEMY_HURTBOX | PhysicsLayers.SPELL_TARGET
	query.collide_with_areas = true
	query.collide_with_bodies = false
	var seen: Array = []
	for result in space.intersect_shape(query, MAX_BURST_TARGETS):
		var collider: Object = result["collider"]
		if collider in seen:
			continue
		seen.append(collider)
		if collider is Hurtbox:
			var hurtbox := collider as Hurtbox
			if not _has_world_los(space, center, hurtbox.get_center(), []):
				continue
			var away := (hurtbox.actor as Node3D).global_position - player.global_position
			away.y = 0.0
			deliver_hit(hurtbox, spell, away.normalized() if away.length_squared() > 0.0001 else flat)
		elif collider is SpellReceptor:
			var receptor := collider as SpellReceptor
			var target_point := _receptor_center(receptor)
			if not _has_world_los(space, center, target_point, _child_collision_rids(receptor)):
				continue
			receptor.apply_spell(spell, player)
	spawn_impact(center, spell, spell.burst_radius)


func _has_world_los(space: PhysicsDirectSpaceState3D, from: Vector3, to: Vector3, exclude: Array[RID]) -> bool:
	if from.distance_squared_to(to) < 0.0001:
		return true
	var ray := PhysicsRayQueryParameters3D.create(from, to, PhysicsLayers.WORLD)
	ray.exclude = exclude
	return space.intersect_ray(ray).is_empty()


func _receptor_center(receptor: SpellReceptor) -> Vector3:
	for child in receptor.get_children():
		if child is CollisionShape3D:
			return (child as CollisionShape3D).global_position
	return receptor.global_position


func _child_collision_rids(root: Node) -> Array[RID]:
	var rids: Array[RID] = []
	for child in root.get_children():
		if child is CollisionObject3D:
			rids.append((child as CollisionObject3D).get_rid())
	return rids


func _spawn_parent() -> Node3D:
	if not is_instance_valid(player):
		return null
	return player.get_parent() as Node3D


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
	if stream == null or audio == null:
		return
	audio.stream = stream
	audio.pitch_scale = randf_range(0.96, 1.04) # small variation so repeats do not machine-gun
	audio.play()
