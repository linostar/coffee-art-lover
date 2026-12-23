extends RefCounted
## The harness itself: checks count, awaits work. Its failure paths are proven by
## tools/validate.sh, which runs the harness on tools/test_fixtures/.


func test_context_records_failures(t: TestContext) -> void:
	var inner := TestContext.new()
	inner.check(false, "a")
	inner.equal(1, 2, "b")
	inner.near(1.0, 1.2, 0.1, "c")
	inner.check(true, "d")
	inner.equal(&"x", "x", "e")
	inner.near(1.0, 1.05, 0.1, "f")
	t.equal(inner.checks, 6, "every call counts as a check")
	t.equal(inner.failures.size(), 3, "failed checks: %s" % [inner.failures])


func test_can_await_frames(t: TestContext) -> void:
	var before := t.tree.get_frame()
	await t.tree.process_frame
	await t.tree.process_frame
	t.check(t.tree.get_frame() > before, "frames pass during an await")
