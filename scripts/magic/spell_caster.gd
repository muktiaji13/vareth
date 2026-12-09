class_name SpellCaster
extends Node
## Player-side spell logic: 6-element spellbook, customizable 4-slot loadout (deduplicated),
## per-spell cooldowns, spell ranks, mana payment, aiming, all 5 delivery modes (Projectile,
## Burst, Chain, Blink, Self-Buff/Resonance), and data-driven Elemental Combinations.
##
## Flow: try_begin(slot) -> [Cast state windup] -> release(spell) -> delivery + combos.

signal spell_started(slot: int, spell: SpellDefinition)
signal spell_released(spell: SpellDefinition)
signal loadout_changed
signal combo_triggered(combo: ElementalComboDefinition, world_pos: Vector3, dealt_damage: float)
## reason: &"empty" | &"cooldown" | &"no_mana" | &"dead"
signal cast_failed(slot: int, reason: StringName)

const SFX_BUS := &"SFX"
const MAX_BURST_TARGETS := 32
const MAX_SWEEP_PASSES := 8
const ASSIST_MAX_VERTICAL_DEGREES := 30.0
const ASSIST_CLOSE_VERTICAL_METERS := 4.0
const ALL_SPELL_PATHS: Array[String] = [
	"res://data/spells/frost_bolt.tres",
	"res://data/spells/flame_burst.tres",
	"res://data/spells/root_snare.tres",
	"res://data/spells/chain_lightning.tres",
	"res://data/spells/void_blink.tres",
	"res://data/spells/aether_shield.tres",
]

## Exported (not `const preload`) so GDScript class references never pin scene RIDs past exit.
@export var projectile_scene: PackedScene
@export var impact_scene: PackedScene
@export var fizzle_sound: AudioStream

## Tests can force the aim direction instead of reading the camera.
var aim_override := Vector3.ZERO

var player: PlayerController
var mana: Mana
var config: PlayerMagicConfig
var combo_system: ElementalComboSystem
var _all_spells: Array[SpellDefinition] = []
var _spells_by_id: Dictionary = {} # StringName -> SpellDefinition
var _default_slot_ids: Array[String] = []
## Per-spell cooldowns (keyed by spell.id so slot swaps never reset active cooldowns).
var _spell_cooldowns: Dictionary = {}       # StringName -> float
var _spell_cooldown_totals: Dictionary = {} # StringName -> float
var _active_projectiles: Array[SpellProjectile] = []
var _cast_audio: AudioStreamPlayer
var _fizzle_audio: AudioStreamPlayer


func setup(owner_player: PlayerController, mana_pool: Mana, magic_config: PlayerMagicConfig) -> void:
	player = owner_player
	mana = mana_pool
	# Duplicate config and slots array so runtime loadout swaps never mutate the cached .tres.
	config = magic_config.duplicate() as PlayerMagicConfig
	config.slots = magic_config.slots.duplicate()
	_default_slot_ids.clear()
	for s in config.slots:
		_default_slot_ids.append(String(s.id) if s != null else "")
	_load_spellbook()
	if combo_system == null:
		combo_system = ElementalComboSystem.new()
		combo_system.name = &"ElementalComboSystem"
		add_child(combo_system)
		combo_system.load_default_combos()
		combo_system.combo_triggered.connect(func(c: ElementalComboDefinition, pos: Vector3, dmg: float) -> void:
				combo_triggered.emit(c, pos, dmg))
	if _cast_audio == null:
		_cast_audio = _make_audio_player(&"CastAudio")
	if _fizzle_audio == null:
		_fizzle_audio = _make_audio_player(&"FizzleAudio")
	_fizzle_audio.stream = fizzle_sound


func _load_spellbook() -> void:
	_all_spells.clear()
	_spells_by_id.clear()
	for path in ALL_SPELL_PATHS:
		var spell := load(path) as SpellDefinition
		if spell != null:
			_all_spells.append(spell)
			_spells_by_id[spell.id] = spell
		else:
			push_error("SpellCaster: failed to load spell at " + path)
	if config != null:
		for s in config.slots:
			if s != null and not _spells_by_id.has(s.id):
				_all_spells.append(s)
				_spells_by_id[s.id] = s


func _exit_tree() -> void:
	clear_active_projectiles()


func get_all_spells() -> Array[SpellDefinition]:
	return _all_spells


func get_spell_by_id(spell_id: StringName) -> SpellDefinition:
	return _spells_by_id.get(spell_id, null) as SpellDefinition


func get_spell(slot: int) -> SpellDefinition:
	if config == null:
		return null
	return config.slots[slot] if slot >= 0 and slot < config.slots.size() else null


## Assigns `spell` to `slot`, swapping with any other slot holding the same spell so no spell can
## occupy two slots at once. Active per-spell cooldowns are preserved across swaps.
func set_slot(slot: int, spell: SpellDefinition) -> void:
	if config == null or slot < 0 or slot >= config.slots.size():
		return
	var previous := config.slots[slot]
	if previous == spell:
		return
	if spell != null:
		for i in config.slots.size():
			if i != slot and config.slots[i] == spell:
				config.slots[i] = previous
				break
	config.slots[slot] = spell
	loadout_changed.emit()


func reset_slots_to_defaults() -> void:
	apply_slot_ids(_default_slot_ids)


func get_slot_ids() -> Array[String]:
	var out: Array[String] = []
	if config == null:
		return out
	for s in config.slots:
		out.append(String(s.id) if s != null else "")
	return out


## Restores a saved slot list with strict length, unknown-ID, and deduplication guards.
func apply_slot_ids(ids: Array) -> void:
	if config == null:
		return
	var seen: Dictionary = {}
	for i in config.slots.size():
		if i >= ids.size() or not (ids[i] is String or ids[i] is StringName):
			config.slots[i] = null
			continue
		var raw := String(ids[i])
		if raw.is_empty():
			config.slots[i] = null
			continue
		var sid := StringName(raw)
		if seen.has(sid):
			config.slots[i] = null
			continue
		var found := get_spell_by_id(sid)
		config.slots[i] = found
		if found != null:
			seen[sid] = true
	reset_cooldowns()
	loadout_changed.emit()


## Remaining cooldown as a fraction of the spell's effective cooldown (1 = just cast, 0 = ready).
func get_cooldown_fraction(slot: int) -> float:
	var spell := get_spell(slot)
	if spell == null:
		return 0.0
	var left := float(_spell_cooldowns.get(spell.id, 0.0))
	var total := float(_spell_cooldown_totals.get(spell.id, 0.0))
	if left <= 0.0 or total <= 0.0:
		return 0.0
	return clampf(left / total, 0.0, 1.0)


func is_ready(slot: int) -> bool:
	var spell := get_spell(slot)
	if spell == null:
		return false
	return float(_spell_cooldowns.get(spell.id, 0.0)) <= 0.0


func reset_cooldowns() -> void:
	_spell_cooldowns.clear()
	_spell_cooldown_totals.clear()
	if combo_system != null:
		combo_system.reset_cooldowns()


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


func get_effective_cooldown(spell: SpellDefinition) -> float:
	if spell == null:
		return 0.0
	var mult := 1.0
	if is_instance_valid(player) and player.progression != null:
		mult = player.progression.get_spell_cooldown_multiplier(spell.id)
	return spell.cooldown * mult


func get_spell_rank_multiplier(spell: SpellDefinition) -> float:
	if spell == null or not is_instance_valid(player) or player.progression == null:
		return 1.0
	return player.progression.get_spell_power_multiplier(spell.id)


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
	var cd := get_effective_cooldown(spell)
	_spell_cooldowns[spell.id] = cd
	_spell_cooldown_totals[spell.id] = maxf(cd, 0.001)
	_play(_cast_audio, spell.cast_sound)
	player.state_machine.transition_to(&"Cast", {"spell": spell, "slot": slot})
	spell_started.emit(slot, spell)
	return true


## Called by the Cast state when the windup ends: the spell leaves the caster.
func release(spell: SpellDefinition) -> void:
	var origin := player.global_position + Vector3.UP * config.cast_origin_height
	var direction := compute_aim_direction(origin)
	var rank_mult := get_spell_rank_multiplier(spell)
	if spell.purifies_debuffs and player.status != null:
		player.status.clear_debuffs()
	if spell.self_shield > 0.0 and spell.self_shield_duration > 0.0:
		player.health.apply_shield(spell.self_shield * rank_mult, spell.self_shield_duration)
	# Non-projectile spells with self_heal heal on release; projectile spells (Root Snare) heal on
	# landing a hit so casting into empty air cannot generate free infinite healing.
	if spell.self_heal > 0.0 and spell.kind != SpellDefinition.Kind.PROJECTILE:
		player.health.heal(spell.self_heal * rank_mult)

	match spell.kind:
		SpellDefinition.Kind.PROJECTILE:
			_release_projectile(spell, origin, direction)
		SpellDefinition.Kind.BURST:
			_release_burst(spell, origin, direction)
		SpellDefinition.Kind.CHAIN:
			_release_chain(spell, origin, direction)
		SpellDefinition.Kind.BLINK:
			_release_blink(spell, origin, direction)
		SpellDefinition.Kind.SELF_BUFF:
			_release_resonance(spell, origin, direction)

	# Apply positive caster buffs AFTER releasing this spell's own pulse so Aether Shield does not
	# buff its own Resonance pulse or consume Aether Surge on itself.
	if spell.caster_status != &"" and spell.caster_status_duration > 0.0 and player.status != null:
		player.status.apply(spell.caster_status, spell.caster_status_duration, spell.caster_status_magnitude)
	spell_released.emit(spell)


## Resolves a hit on a Hurtbox: damage through DamageSystem, evaluate elemental combos, then apply
## the spell's own status effect (so a spell never combos with the status it just applied).
func deliver_hit(hurtbox: Hurtbox, spell: SpellDefinition, direction: Vector3,
		evaluate_combos: bool = true) -> bool:
	var atk := _scaled_attack(spell)
	var info := hurtbox.receive_hit(atk, player, direction)
	if info == null:
		return false
	if spell.self_heal > 0.0 and spell.kind == SpellDefinition.Kind.PROJECTILE and is_instance_valid(player):
		player.health.heal(spell.self_heal * get_spell_rank_multiplier(spell))
	player.hit_landed.emit(hurtbox, info) # drives the HUD target bar and hit feedback
	if evaluate_combos and combo_system != null:
		combo_system.try_trigger(spell, hurtbox, player, self)
	if spell.status_effect != &"" and (hurtbox.target_health == null or not hurtbox.target_health.is_dead()):
		var status := hurtbox.actor.get_node_or_null(^"StatusEffects") as StatusEffects
		if status != null:
			status.apply(spell.status_effect, spell.status_duration, spell.status_magnitude)
	return true


func spawn_impact(world_pos: Vector3, spell: SpellDefinition, radius: float) -> void:
	spawn_combo_vfx(world_pos, spell.color, radius, spell.impact_sound)


func spawn_combo_vfx(world_pos: Vector3, color: Color, radius: float, sound: AudioStream) -> void:
	var parent := _spawn_parent()
	if parent == null or impact_scene == null:
		return
	var vfx := impact_scene.instantiate() as SpellImpactVfx
	vfx.position = parent.to_local(world_pos)
	parent.add_child(vfx)
	vfx.play(color, radius, sound)


## Aim priority: 1) a living enemy or SpellReceptor in front of the player under the crosshair ray,
## 2) soft aim assist (an enemy near the camera direction in line of sight), 3) ray hit or ahead.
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


func _scaled_attack(spell: SpellDefinition) -> AttackDefinition:
	var mult := get_spell_rank_multiplier(spell)
	if is_equal_approx(mult, 1.0):
		return spell.get_attack()
	var base := spell.get_attack()
	var scaled := AttackDefinition.new()
	scaled.id = base.id
	scaled.damage_type = base.damage_type
	scaled.base_damage = base.base_damage
	scaled.multiplier = base.multiplier * mult
	scaled.knockback_force = base.knockback_force
	scaled.stagger_time = base.stagger_time
	scaled.hit_stop = base.hit_stop
	scaled.shake = base.shake
	return scaled


func _direction_to(origin: Vector3, point: Vector3, fallback: Vector3) -> Vector3:
	var direction := point - origin
	if direction.length() < 0.25:
		return fallback
	var unit := direction.normalized()
	if unit.dot(fallback.normalized()) < 0.15:
		return fallback # target point is behind or far off to the side of the caster
	return unit


## Centre of the best enemy hurtbox inside the assist cone with a clear line of sight, or INF.
func _find_assist_target(origin: Vector3, forward_flat: Vector3, max_range: float = -1.0) -> Vector3:
	var hb := _find_assist_hurtbox(origin, forward_flat, max_range)
	return hb.get_center() if hb != null else Vector3.INF


func _find_assist_hurtbox(origin: Vector3, forward_flat: Vector3, max_range: float = -1.0) -> Hurtbox:
	if config.aim_assist_degrees <= 0.0:
		return null
	var sphere := SphereShape3D.new()
	sphere.radius = config.aim_assist_range if max_range <= 0.0 else max_range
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
	var best: Hurtbox = null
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
		best = hurtbox
	return best


func _check_castable(slot: int, spell: SpellDefinition) -> StringName:
	if player.is_dead():
		return &"dead"
	if spell == null or config == null or slot < 0 or slot >= config.slots.size():
		return &"empty"
	if float(_spell_cooldowns.get(spell.id, 0.0)) > 0.0:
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
	if spell.burst_forward_offset > 0.0:
		var wall_hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(chest, center, PhysicsLayers.WORLD))
		if not wall_hit.is_empty():
			var back_off := minf(0.25, chest.distance_to(wall_hit["position"]))
			center = wall_hit["position"] - flat * back_off
	_apply_aoe_pulse(spell, center, flat, spell.burst_radius)


func _release_chain(spell: SpellDefinition, origin: Vector3, direction: Vector3) -> void:
	var flat := Vector3(direction.x, 0.0, direction.z)
	flat = flat.normalized() if flat.length_squared() > 0.0001 else player.get_facing_direction()
	var space := player.get_world_3d().direct_space_state
	var mask := PhysicsLayers.WORLD | PhysicsLayers.ENEMY_HURTBOX | PhysicsLayers.SPELL_TARGET

	# Exclusion sweep so dead hurtboxes or non-accepting SpellReceptors never swallow the bolt.
	var primary_hb: Hurtbox = null
	var impact_point := origin + direction * minf(spell.chain_range, 10.0)
	var excluded: Array[RID] = []
	for _pass in MAX_SWEEP_PASSES:
		var query := PhysicsRayQueryParameters3D.create(origin, origin + direction * spell.chain_range, mask)
		query.collide_with_areas = true
		query.collide_with_bodies = true
		query.exclude = excluded
		var hit := space.intersect_ray(query)
		if hit.is_empty():
			break
		impact_point = hit["position"] as Vector3
		var col: Object = hit["collider"]
		if col is Hurtbox:
			var hb := col as Hurtbox
			if hb.target_health == null or not hb.target_health.is_dead():
				primary_hb = hb
				break
			excluded.append((col as CollisionObject3D).get_rid())
		elif col is SpellReceptor:
			var rec := col as SpellReceptor
			if rec.apply_spell(spell, player):
				spawn_impact(impact_point, spell, 2.0)
				return
			excluded.append((col as CollisionObject3D).get_rid())
		else:
			break # hit solid WORLD wall

	if primary_hb == null:
		primary_hb = _find_assist_hurtbox(origin, flat, spell.chain_range)

	if primary_hb == null:
		# Fallback forward cone check for Storm Pylons / accepting SpellReceptors.
		var sphere := SphereShape3D.new()
		sphere.radius = spell.chain_range
		var rq := PhysicsShapeQueryParameters3D.new()
		rq.shape = sphere
		rq.transform = Transform3D(Basis.IDENTITY, origin)
		rq.collision_mask = PhysicsLayers.SPELL_TARGET
		rq.collide_with_areas = true
		rq.collide_with_bodies = false
		var best_rec: SpellReceptor = null
		var best_dot := 0.82
		for res in space.intersect_shape(rq, MAX_BURST_TARGETS):
			var rec := res["collider"] as SpellReceptor
			if rec == null or not rec.accepts(spell):
				continue
			var rpos := _receptor_center(rec)
			var to_r := (rpos - origin).normalized()
			var d := to_r.dot(direction)
			if d > best_dot and _has_world_los(space, origin, rpos, _child_collision_rids(rec)):
				best_dot = d
				best_rec = rec
		if best_rec != null and best_rec.apply_spell(spell, player):
			spawn_impact(_receptor_center(best_rec), spell, 2.2)
			return
		spawn_impact(impact_point, spell, 1.5)
		return

	# Chain across up to chain_max_targets living enemies with clear LOS.
	var hit_list: Array[Hurtbox] = [primary_hb]
	var last_center := primary_hb.get_center()
	while hit_list.size() < spell.chain_max_targets:
		var next_hb := _find_next_chain_target(space, last_center, spell.chain_jump_radius, hit_list)
		if next_hb == null:
			break
		hit_list.append(next_hb)
		last_center = next_hb.get_center()

	for hb in hit_list:
		if not is_instance_valid(hb):
			continue
		if hb.target_health != null and hb.target_health.is_dead():
			continue
		var away := hb.get_center() - origin
		away.y = 0.0
		var dir := away.normalized() if away.length_squared() > 0.0001 else flat
		if deliver_hit(hb, spell, dir):
			spawn_impact(hb.get_center(), spell, 1.8)


func _find_next_chain_target(space: PhysicsDirectSpaceState3D, from_pos: Vector3,
		radius: float, already_hit: Array[Hurtbox]) -> Hurtbox:
	var sphere := SphereShape3D.new()
	sphere.radius = radius
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = sphere
	q.transform = Transform3D(Basis.IDENTITY, from_pos)
	q.collision_mask = PhysicsLayers.ENEMY_HURTBOX
	q.collide_with_areas = true
	q.collide_with_bodies = false
	var best: Hurtbox = null
	var best_dist := INF
	for res in space.intersect_shape(q, MAX_BURST_TARGETS):
		var hb := res["collider"] as Hurtbox
		if hb == null or hb in already_hit:
			continue
		if hb.target_health != null and hb.target_health.is_dead():
			continue
		var c := hb.get_center()
		var d := from_pos.distance_to(c)
		if d < best_dist and _has_world_los(space, from_pos, c, []):
			best_dist = d
			best = hb
	return best


func _release_blink(spell: SpellDefinition, origin: Vector3, direction: Vector3) -> void:
	var flat := Vector3(direction.x, 0.0, direction.z)
	flat = flat.normalized() if flat.length_squared() > 0.0001 else player.get_facing_direction()
	player.grant_blink_invulnerability(spell.blink_invuln_time)
	spawn_impact(origin, spell, 1.4)

	var space := player.get_world_3d().direct_space_state
	# Slightly inset capsule raised 0.45 m so wall-flush starts never return 0 and moderate uphill
	# mountain roads (Ashen Valley) do not prematurely truncate the blink.
	var sweep_capsule := CapsuleShape3D.new()
	sweep_capsule.radius = 0.36
	sweep_capsule.height = 1.55
	var motion_q := PhysicsShapeQueryParameters3D.new()
	motion_q.shape = sweep_capsule
	motion_q.transform = Transform3D(Basis.IDENTITY, player.global_position + Vector3.UP * 1.25)
	motion_q.motion = flat * spell.blink_distance
	motion_q.collision_mask = PhysicsLayers.WORLD | PhysicsLayers.ENEMY
	motion_q.exclude = [player.get_rid()]
	var safe_frac := space.cast_motion(motion_q)[0]
	var max_travel := maxf(safe_frac * spell.blink_distance - 0.18, 0.0)

	# Probe from farthest safe distance backward to guarantee solid floor and full 1.8 m headroom
	# (prevents blinking off cliffs or embedding inside low overhangs/ceilings).
	var headroom_capsule := CapsuleShape3D.new()
	headroom_capsule.radius = 0.38
	headroom_capsule.height = 1.72
	var dest := player.global_position
	for step_frac in [1.0, 0.75, 0.5, 0.25]:
		var dist := max_travel * float(step_frac)
		if dist < 0.2:
			continue
		var cand := player.global_position + flat * dist
		var floor_ray := PhysicsRayQueryParameters3D.create(
				cand + Vector3.UP * 1.25, cand - Vector3.UP * 3.5, PhysicsLayers.WORLD)
		var floor_hit := space.intersect_ray(floor_ray)
		if floor_hit.is_empty():
			continue # refuse to blink out over a cliff/void
		var landed := Vector3(cand.x, (floor_hit["position"] as Vector3).y + 0.05, cand.z)
		if landed.y - player.global_position.y > 1.35:
			continue # do not pop onto tall roofs/ledges
		var check_q := PhysicsShapeQueryParameters3D.new()
		check_q.shape = headroom_capsule
		check_q.transform = Transform3D(Basis.IDENTITY, landed + Vector3.UP * 0.92)
		check_q.collision_mask = PhysicsLayers.WORLD | PhysicsLayers.ENEMY
		check_q.exclude = [player.get_rid()]
		if space.intersect_shape(check_q, 1).is_empty():
			dest = landed
			break

	player.apply_blink_position(dest)
	var arrival_center := dest + Vector3.UP * 1.0
	_apply_aoe_pulse(spell, arrival_center, flat, spell.burst_radius)


func _release_resonance(spell: SpellDefinition, _origin: Vector3, direction: Vector3) -> void:
	var flat := Vector3(direction.x, 0.0, direction.z)
	flat = flat.normalized() if flat.length_squared() > 0.0001 else player.get_facing_direction()
	var center := player.global_position + Vector3.UP * 1.0
	_apply_aoe_pulse(spell, center, flat, spell.burst_radius)


func _apply_aoe_pulse(spell: SpellDefinition, center: Vector3, flat: Vector3, radius: float) -> void:
	var space := player.get_world_3d().direct_space_state
	var sphere := SphereShape3D.new()
	sphere.radius = radius
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = sphere
	query.transform = Transform3D(Basis.IDENTITY, center)
	query.collision_mask = PhysicsLayers.ENEMY_HURTBOX | PhysicsLayers.SPELL_TARGET
	query.collide_with_areas = true
	query.collide_with_bodies = false
	var seen: Array = []
	var hit_hurtboxes: Array[Hurtbox] = []
	# Pass 1: apply base spell damage to all AoE targets so caster buffs (e.g. Aether Surge) apply
	# consistently across every enemy caught in the same burst before a combo consumes the buff.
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
			if deliver_hit(hurtbox, spell, away.normalized() if away.length_squared() > 0.0001 else flat, false):
				hit_hurtboxes.append(hurtbox)
		elif collider is SpellReceptor:
			var receptor := collider as SpellReceptor
			var target_point := _receptor_center(receptor)
			if not _has_world_los(space, center, target_point, _child_collision_rids(receptor)):
				continue
			receptor.apply_spell(spell, player)
	# Pass 2: evaluate elemental combos on hit targets.
	if combo_system != null:
		for hb in hit_hurtboxes:
			if is_instance_valid(hb):
				combo_system.try_trigger(spell, hb, player, self)
	spawn_impact(center, spell, radius)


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
	if _spell_cooldowns.is_empty():
		return
	for sid in _spell_cooldowns.keys():
		var left := float(_spell_cooldowns[sid]) - delta
		if left <= 0.0:
			_spell_cooldowns.erase(sid)
		else:
			_spell_cooldowns[sid] = left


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
