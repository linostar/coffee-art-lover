extends RefCounted
## Passed to every test as `t: TestContext` (run_tests.gd makes the name visible to test files).

var tree: SceneTree
var checks := 0
var failures: Array[String] = []


func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures.append(message)


func equal(actual: Variant, expected: Variant, message: String) -> void:
	check(actual == expected, "%s: got %s, expected %s" % [message, var_to_str(actual), var_to_str(expected)])


func near(actual: float, expected: float, tolerance: float, message: String) -> void:
	check(absf(actual - expected) <= tolerance, "%s: got %s, expected %s +/- %s" % [message, actual, expected, tolerance])
