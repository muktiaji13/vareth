extends VarethTestCase


func _make_mana(maximum: float = 100.0, regen: float = 10.0, delay: float = 1.0) -> Mana:
	var mana := Mana.new()
	mana.max_mana = maximum
	mana.regen_per_second = regen
	mana.regen_delay = delay
	mana.current = maximum
	return mana


func _tick(mana: Mana, seconds: float) -> void:
	var steps := int(round(seconds * 60.0))
	for i in steps:
		mana._physics_process(1.0 / 60.0)


func test_spend_succeeds_when_affordable_and_fails_without_changing_state_otherwise() -> void:
	var mana := _make_mana()
	check(mana.spend(30.0), "affordable spend succeeds")
	check_near(mana.current, 70.0, 0.0001, "mana reduced")
	check(not mana.spend(71.0), "unaffordable spend is refused")
	check_near(mana.current, 70.0, 0.0001, "refused spend costs nothing")
	check(mana.spend(70.0), "spending everything is allowed")
	check_near(mana.current, 0.0, 0.0001, "empty")
	mana.free()


func test_regeneration_waits_for_the_delay_then_runs() -> void:
	var mana := _make_mana(100.0, 10.0, 1.0)
	mana.spend(50.0)
	_tick(mana, 0.9)
	check_near(mana.current, 50.0, 0.0001, "no regeneration inside the delay")
	_tick(mana, 1.1) # 0.1 s past the delay + 1.0 s of regeneration
	check(mana.current > 58.0 and mana.current < 62.0, "regenerating afterwards (%.1f)" % mana.current)
	mana.free()


func test_spending_again_restarts_the_delay() -> void:
	var mana := _make_mana(100.0, 10.0, 1.0)
	mana.spend(20.0)
	_tick(mana, 1.5)
	var before := mana.current
	mana.spend(1.0)
	_tick(mana, 0.5)
	check_near(mana.current, before - 1.0, 0.0001, "the delay restarted after the second spend")
	mana.free()


func test_regeneration_caps_at_maximum_and_emits_changes() -> void:
	var mana := _make_mana(100.0, 50.0, 0.0)
	var emissions := [0]
	mana.changed.connect(func(_c: float, _m: float) -> void: emissions[0] += 1)
	mana.spend(10.0)
	_tick(mana, 2.0)
	check_near(mana.current, 100.0, 0.0001, "capped at max")
	var after_cap: int = emissions[0]
	_tick(mana, 1.0)
	check_eq(emissions[0], after_cap, "no change events once full")
	mana.free()


func test_zero_cost_spend_always_succeeds_and_does_not_reset_regen() -> void:
	var mana := _make_mana(100.0, 10.0, 1.0)
	mana.spend(10.0)
	_tick(mana, 1.2)
	var before := mana.current
	check(mana.spend(0.0), "free spells are castable")
	_tick(mana, 0.5)
	check(mana.current > before, "a free spell does not pause regeneration")
	mana.free()


func test_refill() -> void:
	var mana := _make_mana()
	mana.spend(90.0)
	mana.refill()
	check_near(mana.current, 100.0, 0.0001, "full again")
	mana.free()
