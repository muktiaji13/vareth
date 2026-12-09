class_name VarethTestCase
extends RefCounted
## Base class for test suites. Subclass it, add `test_*` methods (may `await`), and the
## runner (tests/run_tests.gd) will discover and run them.

var tree: SceneTree
var assertions := 0
var failures: PackedStringArray = []


func check(condition: bool, message: String) -> void:
	assertions += 1
	if not condition:
		failures.append(message)


func check_near(actual: float, expected: float, tolerance: float, message: String) -> void:
	assertions += 1
	if absf(actual - expected) > tolerance:
		failures.append("%s (expected %.4f +/- %.4f, got %.4f)" % [message, expected, tolerance, actual])


func check_eq(actual: Variant, expected: Variant, message: String) -> void:
	assertions += 1
	if actual != expected:
		failures.append("%s (expected %s, got %s)" % [message, str(expected), str(actual)])


## Waits `count` physics ticks (use with --fixed-fps 60 so ticks run as fast as possible).
func ticks(count: int) -> void:
	for i in count:
		await tree.physics_frame


## Waits until `condition` is true or `max_ticks` pass. Returns whether it became true.
func wait_until(condition: Callable, max_ticks: int) -> bool:
	for i in max_ticks:
		if condition.call():
			return true
		await tree.physics_frame
	return condition.call()
