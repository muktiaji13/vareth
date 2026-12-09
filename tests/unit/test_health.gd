extends VarethTestCase


func _make_health(maximum: float = 100.0) -> Health:
	var health := Health.new()
	health.max_health = maximum
	health.current = maximum
	return health


func test_damage_reduces_health_and_reports_dealt() -> void:
	var health := _make_health()
	var dealt := health.apply_damage(30.0)
	check_near(dealt, 30.0, 0.0001, "dealt amount")
	check_near(health.current, 70.0, 0.0001, "remaining health")
	check_near(health.get_fraction(), 0.7, 0.0001, "fraction")
	health.free()


func test_overkill_is_clamped_and_death_fires_once() -> void:
	var health := _make_health(50.0)
	var deaths := [0]
	health.died.connect(func() -> void: deaths[0] += 1)
	check_near(health.apply_damage(500.0), 50.0, 0.0001, "overkill clamps to remaining health")
	check(health.is_dead(), "dead at zero")
	check_near(health.apply_damage(10.0), 0.0, 0.0001, "no damage after death")
	check_eq(deaths[0], 1, "died emitted exactly once")
	health.free()


func test_invulnerability_sources_do_not_clear_each_other() -> void:
	var health := _make_health()
	health.set_invulnerable(&"dodge", true)
	health.set_invulnerable(&"hit", true)
	check_near(health.apply_damage(10.0), 0.0, 0.0001, "blocked while invulnerable")
	health.set_invulnerable(&"dodge", false)
	check(health.is_invulnerable(), "still invulnerable from the other source")
	health.set_invulnerable(&"hit", false)
	check(not health.is_invulnerable(), "vulnerable when all sources clear")
	check_near(health.apply_damage(10.0), 10.0, 0.0001, "damage applies again")
	health.free()


func test_heal_is_capped_and_blocked_when_dead() -> void:
	var health := _make_health()
	health.apply_damage(40.0)
	health.heal(1000.0)
	check_near(health.current, 100.0, 0.0001, "heal capped at max")
	health.apply_damage(1000.0)
	health.heal(50.0)
	check_near(health.current, 0.0, 0.0001, "dead actors are not healed")
	health.free()


func test_reset_revives_and_clears_invulnerability() -> void:
	var health := _make_health()
	health.apply_damage(1000.0)
	health.set_invulnerable(&"hit", true)
	health.reset()
	check(not health.is_dead(), "alive after reset")
	check(not health.is_invulnerable(), "invulnerability cleared")
	check_near(health.current, 100.0, 0.0001, "full health")
	health.free()


func test_changed_signal_reports_values() -> void:
	var health := _make_health()
	var seen := []
	health.changed.connect(func(current: float, maximum: float) -> void: seen.append([current, maximum]))
	health.apply_damage(25.0)
	check_eq(seen.size(), 1, "one change event")
	if seen.size() == 1:
		check_near(seen[0][0], 75.0, 0.0001, "current in event")
		check_near(seen[0][1], 100.0, 0.0001, "maximum in event")
	health.free()
