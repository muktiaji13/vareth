extends VarethTestCase

const MAGIC_PATH := "res://data/magic/player_magic.tres"


func test_shipped_magic_config_and_spells_are_valid() -> void:
	var config := load(MAGIC_PATH) as PlayerMagicConfig
	check(config != null, "player_magic.tres loads")
	if config == null:
		return
	check_eq(config.validate().size(), 0, "no validation problems")
	check_eq(config.slots.size(), 4, "four slots")
	check(config.slots[0] != null and config.slots[1] != null, "frost and flame are loaded")
	check(config.slots[2] != null and config.slots[3] != null, "storm and void occupy slots 3 and 4")
	var elements := {}
	for path in SpellCaster.ALL_SPELL_PATHS:
		var spell := load(path) as SpellDefinition
		check(spell != null, "spell loads: " + path)
		if spell != null:
			check_eq(spell.validate().size(), 0, "spell '%s' valid" % spell.id)
			check(spell.cast_sound != null and spell.impact_sound != null, "spell '%s' has cast & impact SFX" % spell.id)
			elements[spell.element] = true
	check_eq(elements.size(), 6, "all 6 magic elements present across shipped spells")


func test_frost_and_flame_are_mechanically_different() -> void:
	var config := load(MAGIC_PATH) as PlayerMagicConfig
	var frost := config.slots[0]
	var flame := config.slots[1]
	check_eq(frost.element, &"frost", "frost element")
	check_eq(flame.element, &"flame", "flame element")
	check(frost.kind != flame.kind, "different delivery (projectile vs burst), not a recolour")
	check(frost.status_effect == &"chill" and flame.status_effect == &"", "only frost chills")
	check(flame.mana_cost > frost.mana_cost and flame.cooldown > frost.cooldown, "flame is the expensive, slower spell")
	check(flame.base_damage > frost.base_damage, "flame hits harder")
	check(frost.cast_sound != null and frost.impact_sound != null, "frost has sounds")
	check(flame.cast_sound != null and flame.impact_sound != null, "flame has sounds")


func test_mana_budget_allows_a_few_casts_but_not_unlimited() -> void:
	var config := load(MAGIC_PATH) as PlayerMagicConfig
	var frost := config.slots[0]
	var casts := int(config.max_mana / frost.mana_cost)
	check(casts >= 5 and casts <= 12, "a full bar is %d Frost Bolts" % casts)
	check(config.mana_regen_per_second * frost.cooldown < frost.mana_cost,
			"spamming the spell at its cooldown still drains mana faster than it regenerates")


func test_projectile_step_is_reasonable_relative_to_radius() -> void:
	var frost := (load(MAGIC_PATH) as PlayerMagicConfig).slots[0]
	var step := frost.projectile_speed / 60.0
	check(step < frost.projectile_radius * 2.0 + 0.5,
			"one tick of travel (%.2f m) stays visually readable alongside swept collision" % step)


func test_attack_built_from_a_spell_uses_its_element_and_numbers() -> void:
	var flame := (load(MAGIC_PATH) as PlayerMagicConfig).slots[1]
	var attack := flame.get_attack()
	check_eq(attack.damage_type, &"flame", "damage type is the element")
	check_near(attack.base_damage, flame.base_damage, 0.0001, "damage carried over")
	check(flame.get_attack() == attack, "the attack is cached")


func test_invalid_spells_are_rejected() -> void:
	var spell := SpellDefinition.new()
	spell.status_effect = &"chill" # without duration/magnitude
	check(spell.validate().size() > 0, "status effect without duration is rejected")
	spell = SpellDefinition.new()
	spell.element = &""
	check(spell.validate().size() > 0, "missing element is rejected")
	spell = SpellDefinition.new()
	spell.kind = SpellDefinition.Kind.BURST
	spell.burst_radius = 0.0
	check(spell.validate().size() > 0, "zero burst radius is rejected")
	spell = SpellDefinition.new()
	spell.kind = SpellDefinition.Kind.CHAIN
	spell.chain_range = 0.0
	check(spell.validate().size() > 0, "zero chain range is rejected")
	spell = SpellDefinition.new()
	spell.kind = SpellDefinition.Kind.BLINK
	spell.blink_distance = 0.0
	check(spell.validate().size() > 0, "zero blink distance is rejected")
	spell = SpellDefinition.new()
	spell.caster_status = &"aether_surge"
	spell.caster_status_duration = 0.0
	check(spell.validate().size() > 0, "caster_status without duration is rejected")
	var config := PlayerMagicConfig.new()
	config.slots = [null, null]
	check(config.validate().size() > 0, "wrong slot count is rejected")
	var pricey := SpellDefinition.new()
	pricey.mana_cost = 999.0
	config = PlayerMagicConfig.new()
	config.slots = [pricey, null, null, null]
	check(config.validate().size() > 0, "a spell costing more than max mana is rejected")
