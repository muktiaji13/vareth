class_name ElementalComboSystem
extends Node
## Evaluates and executes data-driven Elemental Combinations (GDD Section 8).
## Enforces per-target internal cooldowns so combos reward tactical setup without making base
## spells obsolete. Never triggers recursively on its own combo damage.

signal combo_triggered(combo: ElementalComboDefinition, world_pos: Vector3, dealt_damage: float)

const DEFAULT_COMBO_PATHS: Array[String] = [
	"res://data/combos/shatter_storm.tres",
	"res://data/combos/wildfire_bloom.tres",
	"res://data/combos/rift_strike.tres",
	"res://data/combos/permafrost_snare.tres",
	"res://data/combos/aether_nova.tres",
	"res://data/combos/spatial_freeze.tres",
]
const COMBO_SFX_PATH := "res://assets/audio/sfx/combo_trigger.wav"
const MAX_AOE_TARGETS := 24

var _combos: Array[ElementalComboDefinition] = []
## Key: "<actor_instance_id>:<combo_id>" -> remaining cooldown seconds.
var _cooldowns: Dictionary = {}
var _combo_sfx: AudioStream


func load_default_combos() -> void:
	_combos.clear()
	for path in DEFAULT_COMBO_PATHS:
		var combo := load(path) as ElementalComboDefinition
		if combo == null:
			push_error("ElementalComboSystem: failed to load combo at " + path)
			continue
		var problems := combo.validate()
		if not problems.is_empty():
			push_error("ElementalComboDefinition '%s' invalid: %s" % [combo.id, ", ".join(problems)])
			continue
		_combos.append(combo)
	if ResourceLoader.exists(COMBO_SFX_PATH):
		_combo_sfx = load(COMBO_SFX_PATH) as AudioStream


func get_combos() -> Array[ElementalComboDefinition]:
	return _combos


func reset_cooldowns() -> void:
	_cooldowns.clear()


func _physics_process(delta: float) -> void:
	if _cooldowns.is_empty():
		return
	for key in _cooldowns.keys():
		var left := float(_cooldowns[key]) - delta
		if left <= 0.0:
			_cooldowns.erase(key)
		else:
			_cooldowns[key] = left


## Evaluates whether `spell` hitting `hurtbox` triggers any configured elemental combo.
## AoE combos may still detonate when the base hit killed `hurtbox` so nearby enemies are hit.
func try_trigger(spell: SpellDefinition, hurtbox: Hurtbox, caster: PlayerController,
		spell_caster: SpellCaster) -> ElementalComboDefinition:
	if spell == null or hurtbox == null or not is_instance_valid(hurtbox.actor):
		return null
	var primary_dead := hurtbox.target_health != null and hurtbox.target_health.is_dead()
	var target_status := hurtbox.actor.get_node_or_null(^"StatusEffects") as StatusEffects
	var caster_status := caster.get_node_or_null(^"StatusEffects") as StatusEffects if is_instance_valid(caster) else null
	var actor_id := hurtbox.actor.get_instance_id()

	for combo in _combos:
		if combo.trigger_element != spell.element:
			continue
		if primary_dead and combo.aoe_radius <= 0.0:
			continue
		if combo.required_target_status != &"":
			if target_status == null or not target_status.has(combo.required_target_status):
				continue
		if combo.required_caster_status != &"":
			if caster_status == null or not caster_status.has(combo.required_caster_status):
				continue
		var cd_key := "%d:%s" % [actor_id, String(combo.id)]
		if _cooldowns.has(cd_key):
			continue
		_execute_combo(combo, cd_key, hurtbox, target_status, caster, caster_status, spell_caster)
		return combo
	return null


func _execute_combo(combo: ElementalComboDefinition, cd_key: String, primary: Hurtbox,
		target_status: StatusEffects, caster: PlayerController, caster_status: StatusEffects,
		spell_caster: SpellCaster) -> void:
	_cooldowns[cd_key] = combo.combo_cooldown
	if combo.consume_target_status and combo.required_target_status != &"" and target_status != null:
		target_status.consume(combo.required_target_status)
	if combo.consume_caster_status and combo.required_caster_status != &"" and caster_status != null:
		caster_status.consume(combo.required_caster_status)

	var center := primary.get_center()
	var atk := combo.build_attack()
	var targets: Array[Hurtbox] = []
	if primary.target_health == null or not primary.target_health.is_dead():
		targets.append(primary)

	if combo.aoe_radius > 0.0 and is_instance_valid(caster):
		var space := caster.get_world_3d().direct_space_state
		var sphere := SphereShape3D.new()
		sphere.radius = combo.aoe_radius
		var query := PhysicsShapeQueryParameters3D.new()
		query.shape = sphere
		query.transform = Transform3D(Basis.IDENTITY, center)
		query.collision_mask = PhysicsLayers.ENEMY_HURTBOX
		query.collide_with_areas = true
		query.collide_with_bodies = false
		for hit in space.intersect_shape(query, MAX_AOE_TARGETS):
			var hb := hit["collider"] as Hurtbox
			if hb == null or hb in targets:
				continue
			if hb.target_health != null and hb.target_health.is_dead():
				continue
			var target_c := hb.get_center()
			if center.distance_squared_to(target_c) >= 0.0001:
				var los := PhysicsRayQueryParameters3D.create(center, target_c, PhysicsLayers.WORLD)
				if not space.intersect_ray(los).is_empty():
					continue
			targets.append(hb)

	var feedback_emitted := false
	var primary_dealt := 0.0
	for hb in targets:
		var push_dir := (hb.get_center() - center)
		push_dir.y = 0.0
		var dir := push_dir.normalized() if push_dir.length_squared() > 0.0001 else Vector3.FORWARD
		var info := hb.receive_hit(atk, caster, dir)
		if info != null:
			if hb == primary or primary_dealt <= 0.0:
				primary_dealt = info.amount
			if not feedback_emitted and is_instance_valid(caster):
				feedback_emitted = true
				caster.hit_landed.emit(hb, info) # emit once per detonation (avoid stacking trauma/hit-stop)
			if combo.apply_status != &"" and (hb.target_health == null or not hb.target_health.is_dead()):
				var st := hb.actor.get_node_or_null(^"StatusEffects") as StatusEffects
				if st != null:
					st.apply(combo.apply_status, combo.apply_status_duration, combo.apply_status_magnitude)
			if hb.actor != null and hb.actor.has_method(&"on_elemental_combo"):
				hb.actor.call(&"on_elemental_combo", combo)

	if spell_caster != null:
		spell_caster.spawn_combo_vfx(center, combo.vfx_color, maxf(combo.aoe_radius, 1.8), _combo_sfx)
	combo_triggered.emit(combo, center, primary_dealt)
