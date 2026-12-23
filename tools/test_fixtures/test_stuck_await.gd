extends RefCounted
# expect: timed out after


signal never


func test_waits(t: TestContext) -> void:
	t.check(true, "passes before the wait")
	await never
