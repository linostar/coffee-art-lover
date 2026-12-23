extends SceneTree
## Runs every test_* method of tests/test_*.gd, each on a new instance.
## Usage (repo root): "$GODOT" --headless --path game --fixed-fps 60 --script "$PWD/tools/run_tests.gd" -- [filter]
## A new class_name in game/ is only visible after: "$GODOT" --headless --path game --import
## Prints "run_tests: OK (<n> tests)", or every failure and "run_tests: FAILED" (exit 1).
## TESTS_DIR (env, absolute) replaces tests/; validate.sh uses it for tools/test_fixtures/.
## A test fails on a failed check, no checks, any engine or script error, or when it takes
## longer than TEST_TIMEOUT seconds (env, default 30). A test that must cause an error can set
## Engine.print_error_messages to false around that call.

class ErrorCounter extends Logger:
	var errors: Array[String] = []

	func _log_error(_function: String, file: String, line: int, code: String, rationale: String, _editor_notify: bool, error_type: int, _backtraces: Array[ScriptBacktrace]) -> void:
		if error_type != ERROR_TYPE_WARNING:
			errors.append("%s (%s:%d)" % [rationale if rationale != "" else code, file.get_file(), line])

const HARD_LOOP_GRACE_MS := 3000

var _tools_dir: String = (get_script() as Script).resource_path.get_base_dir()
var _errors := ErrorCounter.new()
var _limit_ms := int(float(OS.get_environment("TEST_TIMEOUT")) * 1000.0) if OS.has_environment("TEST_TIMEOUT") else 30000
var _failed := false
var _count := 0
var _current := "startup"
var _started_ms := Time.get_ticks_msec()
var _ended := false
var _watchdog := Thread.new()


func _initialize() -> void:
	OS.add_logger(_errors)
	_watchdog.start(_watch_hard_loop)
	_run.call_deferred()


## A test stuck in an await: frames still run, so this ends the run cleanly.
func _process(_delta: float) -> bool:
	if not _ended and Time.get_ticks_msec() - _started_ms > _limit_ms:
		_fail("timed out after %.1f s" % (_limit_ms / 1000.0))
		_end()
	return false


## A test stuck in a loop without await blocks the main thread; only a kill ends it.
func _watch_hard_loop() -> void:
	while not _ended:
		OS.delay_msec(50)
		if not _ended and Time.get_ticks_msec() - _started_ms > _limit_ms + HARD_LOOP_GRACE_MS:
			printerr("run_tests: %s: blocked the main thread\nrun_tests: FAILED" % _current)
			OS.kill(OS.get_process_id())


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var filter := args[0] if args.size() > 0 else ""
	var tests_dir := OS.get_environment("TESTS_DIR") if OS.has_environment("TESTS_DIR") else _tools_dir.get_base_dir().path_join("tests")
	for file in DirAccess.get_files_at(tests_dir):
		if file.begins_with("test_") and file.ends_with(".gd") and (filter == "" or filter in file):
			await _run_file(tests_dir.path_join(file))
	if _count == 0:
		_fail("no tests found for filter '%s'" % filter)
	_end()


func _run_file(path: String) -> void:
	_current = path.get_file()
	_started_ms = Time.get_ticks_msec()
	# Files outside res:// cannot register a class_name, so TestContext is declared here, on
	# the `extends` line to keep the line numbers.
	var context_path := _tools_dir.path_join("test_context.gd")
	var script := GDScript.new()
	script.source_code = FileAccess.get_file_as_string(path).replace("extends RefCounted\n", "extends RefCounted; const TestContext = preload(\"%s\")\n" % context_path)
	script.resource_path = path
	if script.reload() != OK:
		_fail("does not compile")
		return
	var before := _count
	for method in script.get_script_method_list():
		var name: String = method["name"]
		if name.begins_with("test_"):
			await _run_test(script, name)
	if _count == before:
		_fail("has no test_ methods")


func _run_test(script: GDScript, method: String) -> void:
	_current = "%s %s" % [script.resource_path.get_file(), method]
	_started_ms = Time.get_ticks_msec()
	_errors.errors.clear()
	_count += 1
	var context: RefCounted = (load(_tools_dir.path_join("test_context.gd")) as GDScript).new()
	context.set("tree", self)
	var test: RefCounted = script.new()
	await test.call(method, context)
	if _ended:
		return
	var failures: Array[String] = context.get("failures")
	for failure in failures + _errors.errors:
		_fail(failure)
	if context.get("checks") == 0:
		_fail("made no checks")


func _fail(message: String) -> void:
	_failed = true
	print("run_tests: %s: %s" % [_current, message])


func _end() -> void:
	if _ended:
		return
	_ended = true
	_watchdog.wait_to_finish()
	OS.remove_logger(_errors)
	print("run_tests: FAILED" if _failed else "run_tests: OK (%d tests)" % _count)
	quit(1 if _failed else 0)
