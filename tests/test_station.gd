extends RefCounted
## The Station base class and the Finger helper, through a small probe station.


class Probe extends Station:
	var events: Array[String] = []
	var last: InputEvent
	var finish_at_once := false
	var params: Dictionary = {}
	var clock := 0.0

	func _station_begin(new_params: Dictionary) -> void:
		params = new_params
		clock = 0.0
		if finish_at_once:
			finish_at_once = false
			end(1.0)

	func _station_input(event: InputEvent) -> void:
		last = event
		events.append(event.get_class())

	func _station_advance(delta: float) -> void:
		clock += delta

	func _assist_values() -> Dictionary:
		return {"dose_g": 18.0}

	func end(quality: float) -> void:
		_finish(quality, {"dose_g": 17.0})


var _results: Array[StepResult] = []
var _cues: Array[StringName] = []


## A probe that fills the window, with its signals recorded.
func _probe(t: TestContext, assist: bool) -> Probe:
	var station := Probe.new()
	station.assist = assist
	station.set_anchors_preset(Control.PRESET_FULL_RECT)
	station.finished.connect(func(result: StepResult) -> void: _results.append(result))
	station.feedback.connect(func(kind: StringName) -> void: _cues.append(kind))
	t.tree.root.add_child(station)
	return station


func _touch(index: int, pressed: bool, at := Vector2(100, 100)) -> InputEventScreenTouch:
	var event := InputEventScreenTouch.new()
	event.index = index
	event.pressed = pressed
	event.position = at
	return event


func _drag(index: int, at := Vector2(120, 100)) -> InputEventScreenDrag:
	var event := InputEventScreenDrag.new()
	event.index = index
	event.position = at
	return event


func test_finishes_once_per_begin(t: TestContext) -> void:
	var station := _probe(t, false)
	t.check(not station.is_running(), "idle before begin")
	station.end(1.0)
	t.equal(_results.size(), 0, "an idle station cannot finish")
	station.begin({"dose": 18})
	t.equal(station.params, {"dose": 18}, "params reach the station")
	t.check(station.is_running(), "runs after begin")
	t.check(station.assist_button() == null, "no Assist button with Assist off")
	station.end(0.9)
	station.end(0.1)
	t.check(not station.is_running(), "stops after the finish")
	t.equal(_results.size(), 1, "finished is emitted once")
	t.near(_results[0].quality, 0.9, 0.0001, "quality of the first finish")
	t.equal(_results[0].values, {"dose_g": 17.0}, "values of the finish")
	station.begin({})
	station.end(0.2)
	t.equal(_results.size(), 2, "a second begin can finish again")
	t.equal(_cues, [&"station_success", &"station_sloppy"], "one cue per finish")
	station.free()


func test_clock_runs_only_while_running(t: TestContext) -> void:
	var station := _probe(t, false)
	station.set_process(false)
	station.advance(1.0)
	t.near(station.clock, 0.0, 0.0001, "no time before begin")
	station.begin({})
	station.advance(0.5)
	t.near(station.clock, 0.5, 0.0001, "advance moves the clock")
	station.set_process(true)
	await t.tree.process_frame
	await t.tree.process_frame
	t.check(station.clock > 0.5, "frames move the clock")
	station.end(1.0)
	var stopped := station.clock
	station.advance(1.0)
	t.near(station.clock, stopped, 0.0001, "no time after the finish")
	station.free()


func test_feed_follows_one_finger(t: TestContext) -> void:
	var station := _probe(t, false)
	station.feed(_touch(7, true))
	t.equal(station.events.size(), 0, "no input before begin")
	station.begin({})
	station.feed(_drag(1804289383))
	t.equal(station.events.size(), 0, "a drag without a press is ignored")
	station.feed(_touch(1804289383, true))
	station.feed(_drag(1804289383))
	station.feed(_drag(0))
	station.feed(_touch(0, false))
	station.feed(InputEventMouseButton.new())
	station.feed(_touch(1804289383, false))
	station.feed(_drag(1804289383))
	t.equal(station.events, ["InputEventScreenTouch", "InputEventScreenDrag", "InputEventScreenTouch"], "press, drag and release of the pressing finger only")
	station.feed(_touch(1, true))
	station.begin({})
	station.events.clear()
	station.feed(_drag(1))
	t.equal(station.events.size(), 0, "begin forgets the old finger")
	station.free()


func test_second_finger_cannot_end_a_hold(t: TestContext) -> void:
	var station := _probe(t, false)
	station.begin({})
	for held: int in [0, 1834729]:
		station.events.clear()
		station.feed(_touch(held, true))
		station.feed(_touch(2, true))
		station.feed(_touch(2, false))
		t.equal(station.events, ["InputEventScreenTouch"], "finger %d holds, a tap of finger 2 is ignored" % held)
		station.feed(_drag(held))
		station.feed(_touch(held, false))
		t.equal(station.events.size(), 3, "finger %d still drags and lifts" % held)
	station.free()


func test_second_finger_cannot_drag(t: TestContext) -> void:
	var station := _probe(t, false)
	station.begin({})
	station.feed(_touch(1834729, true))
	station.feed(_drag(1834729))
	station.feed(_touch(2, true))
	station.feed(_drag(2))
	station.feed(_drag(1834729))
	t.equal(station.events, ["InputEventScreenTouch", "InputEventScreenDrag", "InputEventScreenDrag"], "only the drags of the first finger")
	station.feed(_touch(1834729, false))
	station.feed(_drag(2))
	t.equal(station.events.size(), 4, "finger 2 does not inherit the station")
	station.feed(_touch(2, true))
	t.equal(station.events.size(), 5, "after the first finger lifts, a new press is accepted")
	station.free()


func test_lost_release_does_not_lock_the_station(t: TestContext) -> void:
	for what: int in [Node.NOTIFICATION_APPLICATION_FOCUS_OUT, Node.NOTIFICATION_WM_WINDOW_FOCUS_OUT]:
		var station := _probe(t, false)
		station.begin({})
		station.feed(_touch(1834729, true))
		station.feed(_drag(1834729, Vector2(300, 200)))
		t.tree.root.propagate_notification(what)
		t.equal(station.events.size(), 3, "the station sees a release at the focus loss")
		var release := station.last as InputEventScreenTouch
		t.check(release != null and not release.pressed, "it is a normal release event")
		t.equal(station.last.get("position"), Vector2(300, 200), "at the last position")
		t.tree.root.propagate_notification(what)
		station.feed(_touch(1834729, false))
		t.equal(station.events.size(), 3, "one release only")
		station.feed(_touch(4, true))
		station.feed(_drag(4))
		t.equal(station.events.size(), 5, "a new finger works")
		station.free()


func test_release_during_a_pause_does_not_lock_the_station(t: TestContext) -> void:
	var station := _probe(t, false)
	station.begin({})
	await t.tree.process_frame
	t.tree.root.push_input(_touch(1834729, true), true)
	t.equal(station.events.size(), 1, "the finger holds")
	t.tree.paused = true
	t.tree.root.push_input(_touch(1834729, false), true)
	t.tree.paused = false
	t.equal(station.events.size(), 2, "the station sees one release")
	var release := station.last as InputEventScreenTouch
	t.check(not release.pressed, "the hold has ended")
	t.tree.root.push_input(_touch(4, true), true)
	t.tree.root.push_input(_touch(4, false), true)
	t.equal(station.events.size(), 4, "a tap with a new index works after the pause")
	station.free()


func test_same_index_can_press_again(t: TestContext) -> void:
	var station := _probe(t, false)
	station.begin({})
	station.feed(_touch(0, true))
	station.feed(_touch(0, true))
	station.feed(_drag(0))
	station.feed(_touch(0, false))
	t.equal(station.events.size(), 4, "a second press of the same index after a lost release")
	station.free()


func test_window_touch_reaches_the_station(t: TestContext) -> void:
	var station := _probe(t, false)
	station.begin({})
	await t.tree.process_frame
	t.tree.root.push_input(_touch(3, true), true)
	t.tree.root.push_input(_touch(3, false), true)
	t.equal(station.events, ["InputEventScreenTouch", "InputEventScreenTouch"], "press and release arrive through the GUI")
	station.free()


func test_window_score(t: TestContext) -> void:
	var station := _probe(t, false)
	t.near(station.window_score(2.0, 2.0), 1.0, 0.0001, "edge of the window")
	t.near(station.window_score(4.0, 2.0), 0.5, 0.0001, "one window beyond")
	t.near(station.window_score(-4.0, 2.0), 0.5, 0.0001, "the sign of the error does not matter")
	t.near(station.window_score(6.0, 2.0), 0.0, 0.0001, "two windows beyond")
	t.near(station.window_score(60.0, 2.0), 0.0, 0.0001, "never negative")
	station.tolerance_scale = 2.0
	t.near(station.window_score(4.0, 2.0), 1.0, 0.0001, "tolerance_scale widens the window")
	station.free()


func test_assist_button_finishes_the_step(t: TestContext) -> void:
	var station := _probe(t, true)
	station.begin({})
	await t.tree.process_frame
	var button := station.assist_button()
	t.check(button.size.x >= 80.0 and button.size.y >= 80.0, "at least 80x80, got %s" % button.size)
	t.check(Rect2(Vector2.ZERO, station.size).encloses(button.get_rect()), "inside the station")
	t.equal(button.focus_mode, Control.FOCUS_ALL, "focusable")
	t.check(button.has_focus(), "has the focus at once")
	t.check(button.accessibility_name != "", "has an accessibility name")
	station.feed(_touch(0, true))
	station.advance(1.0)
	t.equal(station.events.size(), 0, "Assist has no gesture")
	t.near(station.clock, 0.0, 0.0001, "Assist has no clock")
	button.pressed.emit()
	t.equal(_results.size(), 1, "one press finishes")
	t.near(_results[0].quality, Station.ASSIST_QUALITY, 0.0001, "quality")
	t.equal(_results[0].values, {"dose_g": 18.0}, "values from _assist_values")
	t.check(station.assist_button() == null, "the button goes away")
	station.free()


func test_assist_works_with_the_keyboard_alone(t: TestContext) -> void:
	var station := _probe(t, true)
	station.begin({})
	await t.tree.process_frame
	for pressed: bool in [true, false]:
		var key := InputEventKey.new()
		key.keycode = KEY_ENTER
		key.pressed = pressed
		t.tree.root.push_input(key)
	t.equal(_results.size(), 1, "Enter finishes the step once")
	station.free()


func test_assist_works_with_a_tap(t: TestContext) -> void:
	var station := _probe(t, true)
	station.begin({})
	await t.tree.process_frame
	var at := station.assist_button().get_global_rect().get_center()
	t.tree.root.push_input(_touch(5, true, at), true)
	t.tree.root.push_input(_touch(5, false, at), true)
	t.equal(_results.size(), 1, "a tap finishes the step once")
	station.free()


func test_assist_can_be_switched_between_begins(t: TestContext) -> void:
	var station := _probe(t, true)
	station.begin({})
	station.begin({})
	await t.tree.process_frame
	t.equal(station.get_child_count(), 1, "a restart keeps one button")
	station.assist = false
	station.begin({})
	t.check(station.assist_button() == null, "no button after Assist is switched off")
	station.free()


func test_no_assist_button_after_a_finish_in_begin(t: TestContext) -> void:
	var station := _probe(t, true)
	station.finish_at_once = true
	station.begin({})
	t.check(not station.is_running(), "finished during begin")
	t.check(station.assist_button() == null, "no dead Assist button")
	t.equal(station.get_child_count(), 0, "nothing left on the screen")
	station.finish_at_once = true
	station.finished.connect(func(_result: StepResult) -> void: station.begin({}), CONNECT_ONE_SHOT)
	station.begin({})
	t.check(station.is_running(), "a begin from the finished signal runs")
	t.equal(station.get_child_count(), 1, "with one Assist button")
	station.free()


func test_station_scene_runs_alone(t: TestContext) -> void:
	var station := Probe.new()
	t.tree.root.add_child(station)
	t.check(not station.is_running(), "a station inside another scene waits for begin")
	station.free()
	var packed := PackedScene.new()
	var scene := Probe.new()
	packed.pack(scene)
	scene.free()
	t.tree.change_scene_to_packed(packed)
	await t.tree.scene_changed
	var current := t.tree.current_scene as Probe
	t.check(current.is_running(), "as the main scene (F6) it begins by itself")
	t.equal(current.params, {}, "with default params")
	current.free()
