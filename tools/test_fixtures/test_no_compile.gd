extends RefCounted
# expect: does not compile


func test_broken(t: TestContext) -> void:
	t.check(undefined_name, "never runs")
