extends VarethTestCase


func test_press_then_consume_once() -> void:
	var buffer := ActionBuffer.new(0.15)
	buffer.press(&"jump", 1.0)
	check(buffer.consume(&"jump", 1.05), "press within the window is consumed")
	check(not buffer.consume(&"jump", 1.06), "a press fires only once")


func test_press_expires_after_window() -> void:
	var buffer := ActionBuffer.new(0.15)
	buffer.press(&"jump", 1.0)
	check(not buffer.consume(&"jump", 1.2), "press older than the window is rejected")


func test_window_edge_is_inclusive() -> void:
	var buffer := ActionBuffer.new(0.5)
	buffer.press(&"jump", 2.0)
	check(buffer.consume(&"jump", 2.5), "press exactly at the window edge still fires")


func test_has_pending_does_not_consume() -> void:
	var buffer := ActionBuffer.new(0.2)
	buffer.press(&"jump", 0.0)
	check(buffer.has_pending(&"jump", 0.1), "pending inside window")
	check(buffer.has_pending(&"jump", 0.1), "has_pending does not consume")
	check(not buffer.has_pending(&"jump", 0.5), "not pending after window")


func test_clear_drops_pending_presses() -> void:
	var buffer := ActionBuffer.new(0.5)
	buffer.press(&"jump", 0.0)
	buffer.press(&"dodge", 0.0)
	buffer.clear()
	check(not buffer.consume(&"jump", 0.1), "clear drops jump")
	check(not buffer.consume(&"dodge", 0.1), "clear drops dodge")


func test_actions_are_independent() -> void:
	var buffer := ActionBuffer.new(0.5)
	buffer.press(&"jump", 0.0)
	check(not buffer.consume(&"dodge", 0.1), "other action not buffered")
	check(buffer.consume(&"jump", 0.1), "jump still buffered")
