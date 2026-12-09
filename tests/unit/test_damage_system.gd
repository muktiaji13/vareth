extends VarethTestCase


func test_damage_formula_basic() -> void:
	check_near(DamageSystem.compute(10.0, 1.0, 0.0, 0.0), 10.0, 0.0001, "base only")
	check_near(DamageSystem.compute(10.0, 1.5, 0.0, 0.0), 15.0, 0.0001, "multiplier")
	check_near(DamageSystem.compute(20.0, 1.0, 0.25, 0.0), 15.0, 0.0001, "25 % resistance")
	check_near(DamageSystem.compute(10.0, 1.0, 0.0, 3.0), 7.0, 0.0001, "flat armor")


func test_damage_has_a_floor_and_resistance_cap() -> void:
	check_near(DamageSystem.compute(5.0, 1.0, 0.0, 50.0), DamageSystem.MIN_DAMAGE, 0.0001,
			"armor cannot reduce a hit below the minimum")
	check_near(DamageSystem.compute(100.0, 1.0, 5.0, 0.0), 5.0, 0.0001,
			"resistance is capped at 95 %")
	check_near(DamageSystem.compute(10.0, 1.0, -0.5, 0.0), 15.0, 0.0001,
			"negative resistance means vulnerable")


func test_damage_rounds_to_whole_numbers() -> void:
	check_near(DamageSystem.compute(10.0, 1.0, 0.333, 0.0), 7.0, 0.0001, "rounded")


func test_create_info_fills_every_field() -> void:
	var attack := AttackDefinition.new()
	attack.base_damage = 12.0
	attack.knockback_force = 5.0
	attack.stagger_time = 0.4
	var info := DamageSystem.create_info(attack, null, Vector3.RIGHT, 0.0, 0.0)
	check_near(info.amount, 12.0, 0.0001, "amount")
	check_eq(info.knockback, Vector3.RIGHT * 5.0, "knockback follows direction and force")
	check_near(info.stagger_time, 0.4, 0.0001, "stagger carried through")
	check(info.attack == attack, "attack carried through")


func test_attack_definition_validation() -> void:
	check_eq(AttackDefinition.new().validate().size(), 0, "defaults are valid")
	var attack := AttackDefinition.new()
	attack.active = 0.0
	check(attack.validate().size() > 0, "zero active window rejected")
	check_near(AttackDefinition.new().get_total_time(), 0.12 + 0.12 + 0.25, 0.0001, "total time")
