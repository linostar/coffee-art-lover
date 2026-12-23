extends RefCounted
## The grind station: a higher-or-lower puzzle on a dial from 1 (fine) to 20 (coarse).

var _results: Array[StepResult] = []


func _open(t: TestContext, params: Dictionary = {}, assist := false) -> GrindStation:
	var station := (load("res://scenes/stations/grind.tscn") as PackedScene).instantiate() as GrindStation
	station.assist = assist
	station.finished.connect(func(result: StepResult) -> void: _results.append(result))
	t.tree.root.add_child(station)
	station.begin(params)
	return station


func _params(drink: String, bean: String, seed_value := 0) -> Dictionary:
	return {"drink": Content.drink(drink), "bean": Content.bean(bean), "seed": seed_value}


func _button(station: GrindStation, id: String) -> Button:
	return station.get_node("%" + id) as Button


func _row(station: GrindStation, index: int) -> String:
	return (station.get_node("%%Result%d" % (index + 1)) as Label).text


func _touch(station: GrindStation, index: int, pressed: bool, degrees: float) -> void:
	var event := InputEventScreenTouch.new()
	event.index = index
	event.pressed = pressed
	event.position = station.dial_center() + Vector2.from_angle(deg_to_rad(degrees)) * 150.0
	station.feed(event)


func _drag(station: GrindStation, index: int, degrees: float) -> void:
	var event := InputEventScreenDrag.new()
	event.index = index
	event.position = station.dial_center() + Vector2.from_angle(deg_to_rad(degrees)) * 150.0
	station.feed(event)


## Turns the dial by hand, 5 degrees at a time, until it shows `setting`.
func _turn_to(station: GrindStation, setting: int, index := 7) -> void:
	var degrees := 170.0
	_touch(station, index, true, degrees)
	for i in 100:
		if station.setting == setting:
			break
		degrees += 5.0 * signi(setting - station.setting)
		_drag(station, index, degrees)
	_touch(station, index, false, degrees)


## The time in a result row, in seconds: "9: 19 s, sour" or "9: 2:44 min, balanced".
func _shown_seconds(row: String) -> float:
	var time := row.get_slice(": ", 1).get_slice(" ", 0)
	return time.to_float() if not ":" in time else time.get_slice(":", 0).to_float() * 60.0 + time.get_slice(":", 1).to_float()


func test_perfect_play(t: TestContext) -> void:
	var station := _open(t)
	_turn_to(station, 8)
	t.equal(station.setting, 8, "a drag around the dial turns it")
	_button(station, "Test").pressed.emit()
	t.check("balanced" in _row(station, 0), "the test shows a balanced shot: %s" % _row(station, 0))
	t.equal(_results.size(), 0, "a test does not finish the step")
	_button(station, "Confirm").pressed.emit()
	t.equal(_results.size(), 1, "Confirm finishes the step")
	t.near(_results[0].quality, 1.0, 0.0001, "the ideal setting")
	var keys := StepResult.VALUE_KEYS[&"grind"]
	t.equal(_results[0].values.keys(), keys.keys(), "value keys")
	t.equal(typeof(_results[0].values["setting"]), keys["setting"], "value type")
	t.equal(_results[0].values["setting"], 8, "value")
	station.free()


func test_quality_falls_with_the_distance(t: TestContext) -> void:
	var station := _open(t)
	var expected: Array[float] = [1.0, 0.8, 0.55, 0.3, 0.1, 0.1]
	for distance in expected.size():
		for side: int in [-1, 1]:
			station.begin({})
			_turn_to(station, 8 + side * distance)
			_button(station, "Confirm").pressed.emit()
			t.near(_results[-1].quality, expected[distance], 0.0001, "%d clicks away, side %d, without a test" % [distance, side])
	station.free()


func test_tolerance_forgives_clicks(t: TestContext) -> void:
	var station := _open(t)
	station.tolerance_scale = 2.0
	var expected: Array[float] = [1.0, 1.0, 0.8, 0.8, 0.55]
	for distance in expected.size():
		station.begin({})
		_turn_to(station, 8 + distance)
		_button(station, "Confirm").pressed.emit()
		t.near(_results[-1].quality, expected[distance], 0.0001, "%d clicks away with double tolerance" % distance)
	station.free()


func test_seed_sets_the_start(t: TestContext) -> void:
	var station := _open(t)
	var starts := {}
	for drink: String in ["latte", "v60"]:
		for bean in Content.beans():
			var ideal := bean.grind_filter if drink == "v60" else bean.grind_espresso
			for seed_value in 51:
				station.begin(_params(drink, bean.id, seed_value))
				var start := station.setting
				starts[start] = true
				var distance := absi(start - ideal)
				if distance < 3 or distance > 6 or start < 1 or start > 20:
					t.check(false, "%s %s seed %d starts at %d" % [drink, bean.id, seed_value, start])
				station.begin(_params(drink, bean.id, seed_value))
				if station.setting != start:
					t.check(false, "%s %s seed %d is not the same twice" % [drink, bean.id, seed_value])
	t.check(starts.size() > 6, "the seeds give different starts, got %d" % starts.size())
	station.free()


## Plays only with what the screen shows: the time, and that one click changes it by a fixed share.
func test_each_seed_can_be_solved_with_two_tests(t: TestContext) -> void:
	var station := _open(t)
	for drink: String in ["latte", "v60"]:
		var goal := 180.0 if drink == "v60" else 27.5
		var click := 1.1 if drink == "v60" else 1.15
		for bean in Content.beans():
			for seed_value in 51:
				station.begin(_params(drink, bean.id, seed_value))
				for i in 2:
					_button(station, "Test").pressed.emit()
					var clicks := roundi(log(_shown_seconds(_row(station, i)) / goal) / log(click))
					if clicks == 0:
						break
					_turn_to(station, station.setting + clicks)
				_button(station, "Confirm").pressed.emit()
				if _results[-1].quality < 1.0:
					t.check(false, "%s %s seed %d ended at %s" % [drink, bean.id, seed_value, _results[-1].values])
	t.equal(_results.size(), 306, "all played")
	station.free()


func test_three_tests_that_stay_visible(t: TestContext) -> void:
	var station := _open(t)
	var test := _button(station, "Test")
	_turn_to(station, 12)
	test.pressed.emit()
	t.check(test.disabled, "a second test of the same setting tells nothing new")
	test.pressed.emit()
	t.check("3" not in test.text, "one test is used: %s" % test.text)
	t.check(_row(station, 0).begins_with("12: 16 s, sour"), "too coarse is fast and sour: %s" % _row(station, 0))
	t.check("finer" in _row(station, 0), "and says what to do")
	_turn_to(station, 5)
	t.check(not test.disabled, "a new setting can be tested")
	test.pressed.emit()
	t.check(_row(station, 1).begins_with("5: 42 s, bitter"), "too fine is slow and bitter: %s" % _row(station, 1))
	t.check("coarser" in _row(station, 1), "and says what to do")
	_turn_to(station, 8)
	test.pressed.emit()
	t.check(_row(station, 0).begins_with("12:") and _row(station, 1).begins_with("5:") and _row(station, 2).begins_with("8:"), "all three stay")
	_turn_to(station, 9)
	t.check(test.disabled, "no fourth test")
	t.check(not _button(station, "Confirm").disabled, "Confirm stays available")
	station.begin({})
	t.check(not test.disabled and not _row(station, 0).begins_with("12:"), "a restart clears the tests")
	station.free()


## The words on the screen must be the note that the finished cup gets.
func test_taste_agrees_with_the_taste_rules(t: TestContext) -> void:
	var station := _open(t)
	for drink: String in ["espresso", "v60"]:
		for bean in Content.beans():
			var last := INF
			for setting in range(1, 21):
				station.begin(_params(drink, bean.id))
				_turn_to(station, setting)
				_button(station, "Test").pressed.emit()
				var cup := Cup.new(drink, bean.id)
				cup.record(&"grind", StepResult.new(1.0, {"setting": setting}))
				cup.record(&"extract", StepResult.new(1.0, {"seconds": Extraction.shot_seconds(Content.drink("espresso"), setting, bean.grind_espresso, 18.0)}))
				var notes := Taste.score(cup).notes
				var taste := "sour" if &"sour" in notes else "bitter" if &"bitter" in notes else "balanced"
				var row := _row(station, 0)
				var seconds := _shown_seconds(row)
				if not taste in row:
					t.check(false, "%s %s at %d must be %s: %s" % [drink, bean.id, setting, taste, row])
				if seconds > last:
					t.check(false, "%s %s at %d: coarser cannot be slower" % [drink, bean.id, setting])
				if drink == "v60" and (taste == "balanced") != (seconds >= 160.0 and seconds <= 200.0):
					t.check(false, "%s at %d: %s s does not fit %s" % [bean.id, setting, seconds, taste])
				last = seconds
			t.check(last < INF, "%s %s checked" % [drink, bean.id])
	station.free()


func test_dialed_grind_is_one_press(t: TestContext) -> void:
	var params := _params("latte", "brazil")
	params["dialed"] = 9
	var station := _open(t, params)
	t.equal(station.setting, 9, "preselected")
	t.check(_button(station, "Confirm").has_focus(), "Confirm has the focus")
	for pressed: bool in [true, false]:
		var key := InputEventKey.new()
		key.keycode = KEY_ENTER
		key.pressed = pressed
		t.tree.root.push_input(key)
	t.equal(_results.size(), 1, "one press")
	t.near(_results[0].quality, 1.0, 0.0001, "quality")
	params["dialed"] = 99
	station.begin(params)
	t.equal(station.setting, 20, "a wrong value stays on the dial")
	station.free()


func test_buttons_turn_the_dial_and_it_has_two_ends(t: TestContext) -> void:
	var station := _open(t)
	var start := station.setting
	_button(station, "Finer").pressed.emit()
	t.equal(station.setting, start - 1, "Finer is a smaller number")
	_button(station, "Coarser").pressed.emit()
	t.equal(station.setting, start, "Coarser is a larger number")
	for i in 25:
		_button(station, "Finer").pressed.emit()
	t.equal(station.setting, 1, "the fine end")
	_turn_to(station, 20)
	_turn_to(station, 25)
	t.equal(station.setting, 20, "the coarse end")
	_turn_to(station, 19)
	t.equal(station.setting, 19, "and back")
	station.free()


func test_other_fingers_and_a_cancelled_touch(t: TestContext) -> void:
	var station := _open(t)
	_turn_to(station, 10)
	_touch(station, 1834729, true, 0.0)
	_touch(station, 2, true, 90.0)
	_drag(station, 2, 180.0)
	_touch(station, 2, false, 180.0)
	t.equal(station.setting, 10, "a second finger does not turn the dial")
	_drag(station, 1834729, 16.0)
	t.equal(station.setting, 11, "the first finger still turns it")
	t.tree.root.propagate_notification(Node.NOTIFICATION_WM_WINDOW_FOCUS_OUT)
	t.equal(station.setting, 11, "a cancelled touch keeps the setting")
	t.check(station.is_running(), "and does not finish")
	_touch(station, 3, true, 180.0)
	t.equal(station.setting, 11, "a press alone does not make the dial jump")
	_drag(station, 3, 164.0)
	t.equal(station.setting, 10, "a new finger continues")
	station.free()


func test_a_press_beside_the_dial_does_not_turn_it(t: TestContext) -> void:
	var station := _open(t)
	_turn_to(station, 10)
	for radius: float in [230.0, 320.0]:
		var press := InputEventScreenTouch.new()
		press.index = 1
		press.pressed = true
		press.position = station.dial_center() + Vector2(radius, 0)
		station.feed(press)
		_drag(station, 1, 16.0)
		t.equal(station.setting, 11, "after a press %d units from the centre" % roundi(radius))
		_touch(station, 1, false, 16.0)
	station.free()


func test_window_touch_reaches_the_dial(t: TestContext) -> void:
	var station := _open(t)
	await t.tree.process_frame
	var start := station.setting
	var press := InputEventScreenTouch.new()
	press.index = 4
	press.pressed = true
	press.position = station.dial_center() + Vector2(0, -150)
	t.tree.root.push_input(press, true)
	var drag := InputEventScreenDrag.new()
	drag.index = 4
	drag.position = station.dial_center() + Vector2(150, -20)
	t.tree.root.push_input(drag, true)
	t.check(station.setting > start, "no child takes the touch")
	station.free()


func test_assist(t: TestContext) -> void:
	for drink: String in ["latte", "v60"]:
		var station := _open(t, _params(drink, "yirgacheffe"), true)
		for id: String in ["Finer", "Coarser", "Test", "Confirm"]:
			t.check(not _button(station, id).visible, "%s is hidden" % id)
		station.assist_button().pressed.emit()
		t.near(_results[-1].quality, Station.ASSIST_QUALITY, 0.0001, "quality")
		t.equal(_results[-1].values, {"setting": 13 if drink == "v60" else 6}, "the ideal gives no fault note")
		station.assist = false
		station.begin({})
		t.check(_button(station, "Confirm").visible, "the buttons come back")
		station.free()


func test_sizes(t: TestContext) -> void:
	for window: Vector2i in [Vector2i(1280, 720), Vector2i(844, 390)]:
		t.tree.root.size = window
		var station := _open(t)
		await t.tree.process_frame
		for node in station.find_children("*", "Control", true, false):
			var control := node as Control
			var button := control as Button
			if button != null:
				t.check(button.size.x >= 80.0 and button.size.y >= 80.0, "%s is %s" % [button.name, button.size])
				t.check(station.get_global_rect().encloses(button.get_global_rect()), "%s is on the screen at %s" % [button.name, window])
			if button != null or control is Label:
				t.check(control.get_theme_font_size(&"font_size") >= 24, "%s has readable text" % control.name)
		station.free()
	t.tree.root.size = Vector2i(1280, 720)


## Near the centre a small move is a large angle, so the dial does not follow it. It turns on
## from the new angle when the finger comes out.
func test_the_middle_of_the_dial_does_not_turn_it(t: TestContext) -> void:
	var station := _open(t)
	var start := station.setting
	_touch(station, 7, true, 0.0)
	var drag := InputEventScreenDrag.new()
	drag.index = 7
	for degrees: float in [0.0, 60.0, 120.0, 180.0]:
		drag.position = station.dial_center() + Vector2.from_angle(deg_to_rad(degrees)) * 20.0
		station.feed(drag)
	t.equal(station.setting, start, "a finger that crosses the middle")
	_drag(station, 7, 180.0)
	t.equal(station.setting, start, "and comes out on the other side")
	_drag(station, 7, 200.0)
	t.equal(station.setting, start + 1, "then the dial turns again")
	station.free()


## The painted picture lies behind everything and takes no touches.
func test_the_painted_look(t: TestContext) -> void:
	for window: Vector2i in [Vector2i(1280, 720), Vector2i(844, 390), Vector2i(1024, 768)]:
		t.tree.root.size = window
		var station := _open(t)
		await t.tree.process_frame
		var backdrop := station.get_node_or_null("Backdrop") as Control
		t.check(backdrop != null and backdrop.get_index() == 0, "%s: a backdrop behind the rest" % window)
		t.check(backdrop != null and backdrop.get_global_rect().encloses(station.get_global_rect()), "%s: it fills the screen" % window)
		for node in station.find_children("*", "Control", true, false):
			t.check(node is Button or (node as Control).mouse_filter == Control.MOUSE_FILTER_IGNORE, "%s takes no touches" % node.name)
		station.free()
	t.check(Art.picture(&"grind") != null, "the picture is painted")
	t.tree.root.size = Vector2i(1280, 720)


## A test in the good zone is a balanced test, and the pointer stands at the number of the setting.
func test_the_marks_agree_with_the_rules(t: TestContext) -> void:
	for params: Dictionary in [_params("latte", "house"), _params("v60", "yirgacheffe")]:
		var station := _open(t, params)
		station._pop = 1.0
		var zone := station.good_zone()
		for setting in range(Extraction.SETTING_MIN, Extraction.SETTING_MAX + 1):
			station._tests = [setting]
			var x := station._marker_tip(0).x
			t.equal(x > zone.position.x and x < zone.end.x, station._taste(setting) == &"balanced", "setting %d" % setting)
			if setting == station._ideal:
				t.near(x, zone.get_center().x, 0.01, "the ideal is in the middle of the zone")
			station._shown = setting
			var number := station._number_at(setting) - GrindStation.DIAL_CENTER
			t.near((station.pointer_tip() - GrindStation.DIAL_CENTER).angle_to(number), 0.0, 0.0001, "the pointer at %d" % setting)
			t.near(station.pointer_tip().distance_to(GrindStation.DIAL_CENTER), GrindStation.DIAL_RADIUS, 8.0, "on the ring")
		station.free()
