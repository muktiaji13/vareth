extends VarethTestCase


func _tick(status: StatusEffects, seconds: float) -> void:
	for i in int(round(seconds * 60.0)):
		status._physics_process(1.0 / 60.0)


func test_chill_slows_and_expires() -> void:
	var status := StatusEffects.new()
	check_near(status.get_speed_multiplier(), 1.0, 0.0001, "no slow by default")
	status.apply(StatusEffects.CHILL, 2.0, 0.4)
	check(status.has(StatusEffects.CHILL), "chilled")
	check_near(status.get_speed_multiplier(), 0.6, 0.0001, "40 % slow")
	_tick(status, 1.9)
	check(status.has(StatusEffects.CHILL), "still chilled just before the end")
	_tick(status, 0.2)
	check(not status.has(StatusEffects.CHILL), "chill expired")
	check_near(status.get_speed_multiplier(), 1.0, 0.0001, "speed restored")
	status.free()


func test_reapplying_refreshes_duration_and_keeps_the_stronger_slow() -> void:
	var status := StatusEffects.new()
	status.apply(StatusEffects.CHILL, 2.0, 0.4)
	_tick(status, 1.5)
	status.apply(StatusEffects.CHILL, 2.0, 0.2) # weaker, but refreshes the timer
	check_near(status.get_time_left(StatusEffects.CHILL), 2.0, 0.05, "duration refreshed")
	check_near(status.get_speed_multiplier(), 0.6, 0.0001, "stronger slow kept (no stacking)")
	status.apply(StatusEffects.CHILL, 1.0, 0.6)
	check_near(status.get_speed_multiplier(), 0.4, 0.0001, "a stronger slow replaces it")
	check(status.get_time_left(StatusEffects.CHILL) >= 2.0 - 0.05, "a shorter reapply never shortens the timer")
	status.free()


func test_changed_signal_and_clear() -> void:
	var status := StatusEffects.new()
	var emissions := [0]
	status.changed.connect(func() -> void: emissions[0] += 1)
	status.apply(StatusEffects.CHILL, 0.5, 0.3)
	check_eq(emissions[0], 1, "apply emits")
	_tick(status, 0.6)
	check_eq(emissions[0], 2, "expiry emits")
	status.apply(StatusEffects.CHILL, 5.0, 0.3)
	status.clear()
	check(not status.has(StatusEffects.CHILL), "clear removes effects")
	status.free()


func test_invalid_duration_ignored_and_speed_multiplier_clamped() -> void:
	var status := StatusEffects.new()
	status.apply(StatusEffects.CHILL, 0.0, 0.5)
	status.apply(StatusEffects.CHILL, -1.0, 0.5)
	check(not status.has(StatusEffects.CHILL), "non-positive duration is ignored")
	status.apply(StatusEffects.CHILL, 2.0, 2.5)
	check(status.get_speed_multiplier() >= 0.0 and status.get_speed_multiplier() <= 1.0,
			"speed multiplier stays within [0, 1] (%.2f)" % status.get_speed_multiplier())
	status.free()
