extends RefCounted
# expect: Invalid access to property or key


func test_stops_half_way(t: TestContext) -> void:
	t.check(true, "passes before the error")
	var data := {}
	t.check(data["missing"] == 1, "never runs")
