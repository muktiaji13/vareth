extends SceneTree
## Headless test runner. Exits non-zero if any test fails.
##
##   godot --headless --path . --fixed-fps 60 --script res://tests/run_tests.gd
##   godot --headless --path . --fixed-fps 60 --script res://tests/run_tests.gd -- jump   # filter by file or test name
##
## Godot exits 0 after script errors and a runtime error aborts a test function silently, so:
##  - a test that records zero checks is reported as a failure (it probably aborted), and
##  - use tools/run_tests.sh, which also fails the run on any "SCRIPT ERROR" line.

const SUITE_DIRECTORIES := ["res://tests/unit", "res://tests/integration"]


func _initialize() -> void:
	await _run()


func _run() -> void:
	await process_frame # the tree must be running before tests add nodes to it
	var filter := ""
	var user_args := OS.get_cmdline_user_args()
	if not user_args.is_empty():
		filter = user_args[0]

	var total_tests := 0
	var total_assertions := 0
	var failed: PackedStringArray = []

	for directory in SUITE_DIRECTORIES:
		for file_name in _list_test_files(directory):
			var path := "%s/%s" % [directory, file_name]
			var script := load(path) as GDScript
			if script == null:
				failed.append("%s: failed to load script" % path)
				continue
			for method in script.get_script_method_list():
				var method_name: String = method["name"]
				if not method_name.begins_with("test_"):
					continue
				if not filter.is_empty() and not (path.contains(filter) or method_name.contains(filter)):
					continue
				var suite := script.new() as VarethTestCase
				suite.tree = self
				total_tests += 1
				if suite.has_method("before_each"):
					await suite.call("before_each")
				await suite.call(method_name)
				if suite.has_method("after_each"):
					await suite.call("after_each")
				total_assertions += suite.assertions
				if suite.assertions == 0:
					failed.append("%s::%s: recorded no checks (aborted by a runtime error?)" % [file_name, method_name])
					print("FAIL  %s::%s" % [file_name, method_name])
				elif suite.failures.is_empty():
					print("PASS  %s::%s (%d checks)" % [file_name, method_name, suite.assertions])
				else:
					for message in suite.failures:
						failed.append("%s::%s: %s" % [file_name, method_name, message])
					print("FAIL  %s::%s" % [file_name, method_name])

	print("")
	for message in failed:
		printerr("  FAILURE: ", message)
	print("Ran %d tests, %d checks, %d failures" % [total_tests, total_assertions, failed.size()])
	quit(1 if (not failed.is_empty() or total_tests == 0) else 0)


func _list_test_files(directory: String) -> PackedStringArray:
	var files := PackedStringArray()
	for file_name in DirAccess.get_files_at(directory):
		if file_name.begins_with("test_") and file_name.ends_with(".gd"):
			files.append(file_name)
	files.sort()
	return files
