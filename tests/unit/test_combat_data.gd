extends VarethTestCase
## Shipped combat data sanity: valid, and tuned so the basics hold (heavy > light, fair telegraph).


func test_player_combat_config_is_valid() -> void:
	var config := load("res://data/combat/player_combat.tres") as PlayerCombatConfig
	check(config != null, "player_combat.tres loads as PlayerCombatConfig")
	if config == null:
		return
	check_eq(config.validate().size(), 0, "no validation problems")
	check_eq(config.light_combo.size(), 3, "three-hit light combo")
	check(config.heavy_attack.base_damage > config.light_combo[0].base_damage * 2.0,
			"heavy attack is worth more than two light hits")
	check(config.heavy_attack.windup > config.light_combo[0].windup,
			"heavy attack is slower to start")
	check(config.light_combo[2].base_damage > config.light_combo[0].base_damage, "combo finisher hits harder")


func test_combo_hits_are_strictly_linked_by_recovery_not_by_zero_gaps() -> void:
	var config := load("res://data/combat/player_combat.tres") as PlayerCombatConfig
	for attack in config.light_combo:
		check(attack.recovery > 0.1, "%s leaves a recovery window for chaining and dodge cancels" % attack.id)


func test_enemy_attack_gives_a_fair_telegraph() -> void:
	var definition := load("res://data/enemies/corrupted_beast.tres") as EnemyDefinition
	check(definition.attack.windup >= 0.4, "windup of at least 0.4 s is readable (%.2f)" % definition.attack.windup)
	var combat := load("res://data/combat/player_combat.tres") as PlayerCombatConfig
	check(definition.attack.windup > combat.dodge_iframe_start,
			"the player can start a dodge during the windup and still be covered")
	check(combat.dodge_iframe_end - combat.dodge_iframe_start >= definition.attack.active,
			"the i-frame window is at least as long as the enemy's active window")


func test_invalid_combat_configs_are_rejected() -> void:
	var config := PlayerCombatConfig.new()
	check(config.validate().size() > 0, "empty combo and missing heavy are rejected")
	config = load("res://data/combat/player_combat.tres").duplicate() as PlayerCombatConfig
	config.dodge_iframe_end = 0.01
	check(config.validate().size() > 0, "i-frame end before start is rejected")
	config = load("res://data/combat/player_combat.tres").duplicate() as PlayerCombatConfig
	config.dodge_iframe_end = 5.0
	check(config.validate().size() > 0, "i-frames beyond the dodge are rejected")
	var definition := EnemyDefinition.new()
	check(definition.validate().size() > 0, "enemy without an attack is rejected")
