extends RefCounted
# expect: test_bad: sum: got 2, expected 3


func test_bad(t: TestContext) -> void:
	t.equal(1 + 1, 3, "sum")
