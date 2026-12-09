class_name ProgressionSystem
extends Node
## Owns player level, XP, 4 core attributes (Vitality, Intelligence, Agility, Strength),
## skill tree unlocks, and pure derived-stat recomputation (Base + Attributes + Skills + Equipment).
## Never mutates base stats directly, so unequipping/reloading always yields exact values.

signal changed
signal xp_gained(amount: int, total_xp: int)
signal leveled_up(new_level: int)
signal skill_unlocked(skill: SkillNodeDefinition)
signal spell_upgraded(spell_id: StringName, new_rank: int)

const CONFIG_PATH := "res://data/progression/default_progression.tres"
const MAX_SPELL_RANK := 3
const SPELL_RANK_POWER_BONUS := 0.18
const SPELL_RANK_CD_REDUCTION := 0.08
const DEFAULT_SKILL_PATHS: Array[String] = [
	"res://data/progression/skills/arcane_flow.tres",
	"res://data/progression/skills/elemental_surge.tres",
	"res://data/progression/skills/keen_edge.tres",
	"res://data/progression/skills/spellblade_tempo.tres",
	"res://data/progression/skills/swift_stride.tres",
	"res://data/progression/skills/nimble_step.tres",
	"res://data/progression/skills/iron_resolve.tres",
	"res://data/progression/skills/vital_surge.tres",
]
const ATTRIBUTE_KEYS: Array[StringName] = [&"vitality", &"intelligence", &"agility", &"strength"]
const VALID_SPELL_IDS: Array[StringName] = [
	&"frost_bolt", &"flame_burst", &"root_snare", &"chain_lightning", &"void_blink", &"aether_shield",
]

var config: ProgressionConfig
var level := 1
var xp := 0
var attribute_points := 0
var skill_points := 0
var attributes: Dictionary = {
	&"vitality": 0,
	&"intelligence": 0,
	&"agility": 0,
	&"strength": 0,
}
var unlocked_skills: Array[StringName] = []
## Per-spell upgrade rank (1..MAX_SPELL_RANK). Omitted spells default to Rank 1.
var spell_ranks: Dictionary = {} # StringName -> int

var _skills: Dictionary = {} # StringName -> SkillNodeDefinition
var _skill_order: Array[StringName] = []


func load_defaults() -> void:
	config = load(CONFIG_PATH) as ProgressionConfig
	if config == null or not config.validate().is_empty():
		config = ProgressionConfig.new()
	var loaded: Array[SkillNodeDefinition] = []
	for path in DEFAULT_SKILL_PATHS:
		var node := load(path) as SkillNodeDefinition
		if node != null:
			loaded.append(node)
		else:
			push_error("ProgressionSystem: failed to load skill at " + path)
	register_skills(loaded)


func register_skills(skills: Array[SkillNodeDefinition]) -> void:
	_skills.clear()
	_skill_order.clear()
	for skill in skills:
		if skill == null:
			continue
		var problems := skill.validate()
		if not problems.is_empty():
			push_error("SkillNodeDefinition '%s' invalid: %s" % [skill.id, ", ".join(problems)])
			continue
		_skills[skill.id] = skill
		_skill_order.append(skill.id)


func get_all_skills() -> Array[SkillNodeDefinition]:
	var out: Array[SkillNodeDefinition] = []
	for id in _skill_order:
		out.append(_skills[id])
	return out


func get_skill(skill_id: StringName) -> SkillNodeDefinition:
	return _skills.get(skill_id, null)


func has_skill(skill_id: StringName) -> bool:
	return skill_id in unlocked_skills


func get_xp_to_next() -> int:
	if config == null:
		return 100
	return config.xp_for_next_level(level)


## Grants XP and processes any resulting level-ups. Returns how many levels were gained.
func add_xp(amount: int) -> int:
	if amount <= 0 or config == null or level >= config.max_level:
		return 0
	xp += amount
	xp_gained.emit(amount, xp)
	var gained := 0
	while level < config.max_level:
		var needed := config.xp_for_next_level(level)
		if needed <= 0 or xp < needed:
			break
		xp -= needed
		level += 1
		attribute_points += config.attribute_points_per_level
		skill_points += config.skill_points_per_level
		gained += 1
		leveled_up.emit(level)
	if level >= config.max_level:
		xp = 0
	changed.emit()
	return gained


func spend_attribute(attr: StringName) -> bool:
	if attribute_points <= 0 or not (attr in ATTRIBUTE_KEYS):
		return false
	attribute_points -= 1
	attributes[attr] = int(attributes.get(attr, 0)) + 1
	changed.emit()
	return true


func can_unlock_skill(skill_id: StringName) -> bool:
	var skill := get_skill(skill_id)
	if skill == null or has_skill(skill_id) or skill_points < skill.cost:
		return false
	if skill.prerequisite_id != &"" and not has_skill(skill.prerequisite_id):
		return false
	return true


func unlock_skill(skill_id: StringName) -> bool:
	if not can_unlock_skill(skill_id):
		return false
	var skill := get_skill(skill_id)
	skill_points -= skill.cost
	unlocked_skills.append(skill_id)
	skill_unlocked.emit(skill)
	changed.emit()
	return true


func get_spell_rank(spell_id: StringName) -> int:
	return clampi(int(spell_ranks.get(spell_id, 1)), 1, MAX_SPELL_RANK)


func get_spell_power_multiplier(spell_id: StringName) -> float:
	return 1.0 + float(get_spell_rank(spell_id) - 1) * SPELL_RANK_POWER_BONUS


func get_spell_cooldown_multiplier(spell_id: StringName) -> float:
	return maxf(1.0 - float(get_spell_rank(spell_id) - 1) * SPELL_RANK_CD_REDUCTION, 0.5)


func can_upgrade_spell(spell_id: StringName) -> bool:
	return (spell_id in VALID_SPELL_IDS) and skill_points >= 1 and get_spell_rank(spell_id) < MAX_SPELL_RANK


func upgrade_spell(spell_id: StringName) -> bool:
	if not can_upgrade_spell(spell_id):
		return false
	skill_points -= 1
	var next_rank := get_spell_rank(spell_id) + 1
	spell_ranks[spell_id] = next_rank
	spell_upgraded.emit(spell_id, next_rank)
	changed.emit()
	return true


## Recomputes all derived gameplay stats purely from Base + Attributes + Skills + Equipped Gear.
func compute_stats(inventory: InventorySystem = null) -> Dictionary:
	var cfg := config if config != null else ProgressionConfig.new()
	var vit := int(attributes.get(&"vitality", 0))
	var intel := int(attributes.get(&"intelligence", 0))
	var agi := int(attributes.get(&"agility", 0))
	var str_val := int(attributes.get(&"strength", 0))

	var max_hp := cfg.base_max_health + vit * cfg.vitality_hp
	var max_mana := cfg.base_max_mana + intel * cfg.intelligence_mana
	var mana_regen := cfg.base_mana_regen + intel * cfg.intelligence_mana_regen
	var armor := vit * cfg.vitality_armor
	var melee_flat := str_val * cfg.strength_melee_damage + agi * cfg.agility_melee_damage
	var spell_flat := intel * cfg.intelligence_spell_damage
	var melee_pct := 0.0
	var spell_pct := 0.0
	var mana_cost_pct := 0.0
	var move_speed_pct := agi * cfg.agility_move_speed_pct
	var dodge_cd_pct := -agi * cfg.agility_dodge_cd_reduction
	var potion_pct := 0.0

	for skill_id in unlocked_skills:
		var s := get_skill(skill_id)
		if s == null:
			continue
		max_hp += s.flat_max_hp
		max_mana += s.flat_max_mana
		armor += s.flat_armor
		mana_regen += s.flat_mana_regen
		melee_flat += s.flat_melee_damage
		spell_flat += s.flat_spell_damage
		melee_pct += s.melee_damage_pct
		spell_pct += s.spell_damage_pct
		mana_cost_pct += s.mana_cost_pct
		move_speed_pct += s.move_speed_pct
		dodge_cd_pct += s.dodge_cooldown_pct
		potion_pct += s.potion_power_pct

	if inventory != null:
		for item in inventory.get_equipped_items():
			max_hp += item.max_hp_bonus
			max_mana += item.max_mana_bonus
			armor += item.armor_bonus
			melee_flat += item.attack_bonus
			spell_flat += item.spell_bonus

	return {
		"max_health": maxf(max_hp, 1.0),
		"max_mana": maxf(max_mana, 1.0),
		"mana_regen": maxf(mana_regen, 0.0),
		"armor": clampf(armor, 0.0, cfg.max_armor),
		"melee_flat": melee_flat,
		"melee_mult": maxf(1.0 + melee_pct, 0.1),
		"spell_flat": spell_flat,
		"spell_mult": maxf(1.0 + spell_pct, 0.1),
		"mana_cost_mult": maxf(1.0 + mana_cost_pct, cfg.min_mana_cost_multiplier),
		"move_speed_mult": 1.0 + clampf(move_speed_pct, -0.5, cfg.max_move_speed_bonus),
		"dodge_cd_mult": clampf(1.0 + dodge_cd_pct, 1.0 - cfg.max_dodge_cd_reduction, 2.0),
		"potion_mult": maxf(1.0 + potion_pct, 0.5),
	}


func reset() -> void:
	level = 1
	xp = 0
	attribute_points = 0
	skill_points = 0
	for k in ATTRIBUTE_KEYS:
		attributes[k] = 0
	unlocked_skills.clear()
	spell_ranks.clear()
	changed.emit()


func to_dict() -> Dictionary:
	var attr_out: Dictionary = {}
	for k in ATTRIBUTE_KEYS:
		attr_out[String(k)] = int(attributes.get(k, 0))
	var skills_out: Array[String] = []
	for s in unlocked_skills:
		skills_out.append(String(s))
	var ranks_out: Dictionary = {}
	for sid in spell_ranks.keys():
		var rank := clampi(int(spell_ranks[sid]), 1, MAX_SPELL_RANK)
		if rank > 1:
			ranks_out[String(sid)] = rank
	return {
		"level": level,
		"xp": xp,
		"attribute_points": attribute_points,
		"skill_points": skill_points,
		"attributes": attr_out,
		"unlocked_skills": skills_out,
		"spell_ranks": ranks_out,
	}


func from_dict(data: Dictionary) -> void:
	var max_lv := config.max_level if config != null else 20
	level = clampi(int(data.get("level", 1)), 1, max_lv)
	xp = 0 if level >= max_lv else maxi(int(data.get("xp", 0)), 0)
	attribute_points = maxi(int(data.get("attribute_points", 0)), 0)
	skill_points = maxi(int(data.get("skill_points", 0)), 0)
	var raw_attrs = data.get("attributes", {})
	for k in ATTRIBUTE_KEYS:
		attributes[k] = maxi(int(raw_attrs.get(String(k), 0)), 0) if raw_attrs is Dictionary else 0
	unlocked_skills.clear()
	var candidates: Array[StringName] = []
	var raw_skills = data.get("unlocked_skills", [])
	if raw_skills is Array:
		for raw_id in raw_skills:
			var id := StringName(String(raw_id))
			if _skills.has(id) and not (id in candidates):
				candidates.append(id)
	# Fixed-point pass: keep valid prerequisite chains regardless of array order, strip orphans.
	var progressed := true
	while progressed:
		progressed = false
		for id in candidates:
			if id in unlocked_skills:
				continue
			var s := get_skill(id)
			if s.prerequisite_id == &"" or (s.prerequisite_id in unlocked_skills):
				unlocked_skills.append(id)
				progressed = true
	spell_ranks.clear()
	var raw_ranks = data.get("spell_ranks", {})
	if raw_ranks is Dictionary:
		for raw_sid in (raw_ranks as Dictionary).keys():
			var sid := StringName(String(raw_sid))
			var raw_val = (raw_ranks as Dictionary)[raw_sid]
			if not (sid in VALID_SPELL_IDS) or not (raw_val is int or raw_val is float):
				continue
			var rank := clampi(int(raw_val), 1, MAX_SPELL_RANK)
			if rank > 1:
				spell_ranks[sid] = rank
	changed.emit()
