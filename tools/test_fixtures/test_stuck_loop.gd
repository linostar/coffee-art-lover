extends RefCounted
# expect: blocked the main thread


func test_loops(t: TestContext) -> void:
	t.check(true, "passes before the loop")
	while true:
		pass
