extends RefCounted
## The tamp station: level the bubble, then hold to press down to the mark.

const SCENE := "res://scenes/stations/tamp.tscn"
const FRAME := 1.0 / 60.0

var _results: Array[StepResult] = []


func _station(t: TestContext, puzzle: int, assist := false, clumps := 0) -> TampStation:
	var station: TampStation = (load(SCENE) as PackedScene).instantiate()
	station.assist = assist
	station.set_process(false)
	station.finished.connect(func(result: StepResult) -> void: _results.append(result))
	t.tree.root.add_child(station)
	station.set_anchors_preset(Control.PRESET_TOP_LEFT)
	station.size = Vector2(1280, 720)
	station.begin({"seed": puzzle, "cup": _cup(clumps)})
	return station


## A cup after `distribute`, with this many clumps in the bed.
func _cup(clumps: int) -> Cup:
	var cup := Cup.new("latte", "house")
	cup.record(&"distribute", StepResult.new(1.0, {"clumps_left": clumps}))
	return cup


func _touch(station: Station, pressed: bool, at: Vector2, index := 7) -> void:
	var event := InputEventScreenTouch.new()
	event.index = index
	event.pressed = pressed
	event.position = at
	station.feed(event)


func _drag(station: Station, at: Vector2, index := 7) -> void:
	var event := InputEventScreenDrag.new()
	event.index = index
	event.position = at
	station.feed(event)


func _wait(station: Station, seconds: float, frame := FRAME) -> void:
	for i in roundi(seconds / frame):
		station.advance(frame)


## Drags the bubble by the distance it is away from `goal` (degrees), in 10 steps.
func _level(station: TampStation, goal := Vector2.ZERO, frame := FRAME) -> void:
	var from := station.level_center() + Vector2(30, 60)
	var way := (goal - station.rules.tilt) * TampStation.UNITS_PER_DEGREE
	_touch(station, true, from)
	for i in range(1, 11):
		_drag(station, from + way * i / 10.0)
		_wait(station, 0.02, frame)
	_touch(station, false, from + way)
	_wait(station, 1.5, frame)


func _hold(station: TampStation, until: float, frame := FRAME) -> void:
	_touch(station, true, station.tamper_center())
	for i in 2000:
		if station.rules.pressure >= until:
			break
		station.advance(frame)
	_touch(station, false, station.tamper_center())


## Presses to the mark in steps of `step`, and levels the bubble before each one.
func _in_stages(station: TampStation, step := 0.2) -> void:
	while station.rules.pressure < 1.0:
		_level(station)
		_hold(station, minf(station.rules.pressure + step, 1.0))


func _text(station: TampStation, label: String) -> String:
	return (station.get_node(label) as Label).text


func _press_done(station: TampStation) -> StepResult:
	(station.get_node("Done") as Button).pressed.emit()
	return _results[-1] if not _results.is_empty() else StepResult.new()


func test_levelling_alone_does_not_change_a_pressed_bed(t: TestContext) -> void:
	var station := _station(t, 2)
	_hold(station, 0.6)
	var bed := station.rules.bed_tilt
	_level(station)
	t.equal(station.rules.bed_tilt, bed, "the bed keeps its slope until the next press")
	station.free()


func test_pressure_has_an_end(t: TestContext) -> void:
	var station := _station(t, 3)
	_touch(station, true, station.tamper_center())
	_wait(station, 30.0)
	t.near(station.rules.pressure, TampRules.MAX_PRESSURE, 0.0001, "the bed is solid")
	t.check(station.rules.tilt.length() <= TampRules.MAX_TILT + 0.001, "the tilt has an end too")
	station.free()


func test_the_bubble_has_a_slight_inertia(t: TestContext) -> void:
	var station := _station(t, 5)
	var start := station.rules.tilt
	var from := station.level_center()
	_touch(station, true, from)
	_drag(station, from - start * TampStation.UNITS_PER_DEGREE)
	station.advance(FRAME)
	t.check(station.rules.tilt.length() > start.length() * 0.8, "it does not jump")
	var past := 0.0
	for i in 60:
		station.advance(FRAME)
		past = maxf(past, -station.rules.tilt.dot(start.normalized()))
	t.check(past > 0.1 and past < start.length() * 0.25, "it swings a little past the goal: %s" % past)
	_wait(station, 1.0)
	t.near(station.rules.tilt.length(), 0.0, 0.05, "and comes to rest")
	station.free()


func test_a_slow_phone_plays_the_same(t: TestContext) -> void:
	var ends: Array[Vector2] = []
	for frame: float in [1.0 / 120.0, 1.0 / 20.0]:
		var station := _station(t, 8)
		_level(station, Vector2(2.5, 0.0), frame)
		_touch(station, true, station.tamper_center())
		_wait(station, 1.0, frame)
		ends.append(Vector2(station.rules.pressure, station.rules.bed_tilt.length()))
		station.free()
	t.near(ends[1].x, ends[0].x, 0.02, "pressure at 20 and 120 fps")
	t.near(ends[1].y, ends[0].y, 0.1, "slope at 20 and 120 fps")


func test_same_seed_same_puzzle(t: TestContext) -> void:
	var seen := {}
	for puzzle in 51:
		var station := _station(t, puzzle)
		var start := station.rules.start_tilt
		station.begin({"seed": puzzle})
		t.equal(station.rules.start_tilt, start, "seed %d again" % puzzle)
		t.check(start.length() >= 4.5 and start.length() <= TampRules.MAX_TILT, "seed %d starts tilted by %s" % [puzzle, start.length()])
		seen[start] = true
		station.free()
	t.equal(seen.size(), 51, "every seed is a different start")


func test_controls_are_large_and_get_their_taps(t: TestContext) -> void:
	for width: float in [1280.0, 1558.0]:
		_results.clear()
		var station := _station(t, 9)
		station.size = Vector2(width, 720)
		_level(station)
		_hold(station, 1.0)
		await t.tree.process_frame
		for label: Label in [station.get_node("Instruction"), station.get_node("LevelStatus"), station.get_node("PressStatus")]:
			t.check(label.get_theme_font_size("font_size") >= 24, "%s is large enough" % label.name)
			t.check(Rect2(Vector2.ZERO, station.size).encloses(label.get_rect()), "%s is on the screen" % label.name)
		var done: Button = station.get_node("Done")
		t.check(done.size.x >= 80.0 and done.size.y >= 80.0, "Done is %s" % done.size)
		t.check(Rect2(Vector2.ZERO, station.size).encloses(done.get_rect()), "Done is on the screen")
		if width == 1280.0:
			for pressed: bool in [true, false]:
				var tap := InputEventScreenTouch.new()
				tap.index = 11
				tap.pressed = pressed
				tap.position = done.get_global_rect().get_center()
				t.tree.root.push_input(tap, true)
			t.equal(_results.size(), 1, "a tap on Done finishes")
		station.free()


func test_pressing_in_stages_is_perfect_for_every_seed(t: TestContext) -> void:
	for puzzle in 51:
		for clumps: int in [0, 6]:
			_results.clear()
			var station := _station(t, puzzle, false, clumps)
			_in_stages(station)
			var result := _press_done(station)
			t.near(result.quality, 1.0, 0.0001, "seed %d, %d clumps" % [puzzle, clumps])
			t.near(result.values["pressure"], 1.0, 0.03, "seed %d pressure" % puzzle)
			t.check(result.values["tilt_deg"] < TampRules.LEVEL_WINDOW, "seed %d tilt %s" % [puzzle, result.values["tilt_deg"]])
			t.equal(_results.size(), 1, "seed %d finishes once" % puzzle)
			station.free()


func test_the_bed_pushes_the_bubble_during_the_press(t: TestContext) -> void:
	var sides := {}
	for puzzle in 51:
		_results.clear()
		var station := _station(t, puzzle)
		_level(station)
		_hold(station, 1.0)
		t.check(station.rules.tilt.length() > 1.5, "seed %d: the bubble left the ring: %s" % [puzzle, station.rules.tilt.length()])
		t.check(station.rules.tilt.normalized().dot(station.rules.push.normalized()) > 0.95, "seed %d: to the marked side" % puzzle)
		sides[signf(station.rules.push.x)] = true
		t.near(_press_done(station).quality, 0.85, 0.12, "seed %d: one press without a correction is not perfect" % puzzle)
		station.free()
	t.equal(sides.size(), 2, "some seeds push left, some right")


func test_leaning_against_the_push_also_works(t: TestContext) -> void:
	var station := _station(t, 11)
	_level(station, -station.rules.push * 0.5)
	_hold(station, 1.0)
	t.near(_press_done(station).quality, 1.0, 0.0001, "one press from the other side")
	station.free()


## Someone who reads the screen, but aims 0.6 degrees off, presses in only three stages and lets
## go a little late.
func test_an_attentive_first_try_is_good(t: TestContext) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	for puzzle in 51:
		_results.clear()
		var station := _station(t, puzzle)
		for until: float in [0.35, 0.7, 1.05]:
			_level(station, Vector2.from_angle(rng.randf() * TAU) * 0.6)
			_hold(station, until)
		t.check(_press_done(station).quality >= 0.75, "seed %d: %s" % [puzzle, _results[-1].quality])
		station.free()


func test_clumps_push_harder_and_say_so(t: TestContext) -> void:
	var drift: Array[float] = []
	for clumps: int in [0, 1, 6]:
		var station := _station(t, 12, false, clumps)
		_level(station)
		t.check("push" not in _text(station, "Instruction"), "no word about the push before the first press")
		_hold(station, 0.9)
		station.advance(FRAME)
		drift.append(station.rules.tilt.length())
		t.equal("clumps push back" in _text(station, "Instruction"), clumps > 0, "%d clumps: %s" % [clumps, _text(station, "Instruction")])
		t.check("push" in _text(station, "Instruction"), "the line explains the push")
		t.check((station.get_node("Instruction") as Label).get_minimum_size().x <= 1200.0, "the line fits")
		_hold(station, 1.0)
		station.advance(FRAME)
		t.check("Done" in _text(station, "Instruction") and "push" not in _text(station, "Instruction"), "at the mark the line does not ask for more pressure")
		station.free()
	t.check(drift[1] > drift[0] * 1.3, "one clump is stronger than none: %s" % str(drift))
	t.check(drift[2] > drift[1], "many clumps are stronger than one")
	# Without a cup, the bed is clean.
	var alone := _station(t, 12)
	alone.begin({"seed": 12})
	_level(alone)
	_hold(alone, 0.9)
	alone.advance(FRAME)
	t.near(alone.rules.tilt.length(), drift[0], 0.05, "no cup means no clumps")
	alone.free()


func test_the_bubble_rests_between_the_presses(t: TestContext) -> void:
	var station := _station(t, 13, false, 6)
	_level(station)
	_wait(station, 5.0)
	t.near(station.rules.tilt.length(), 0.0, 0.05, "nothing pushes while the hand is off")
	station.free()


func test_pressing_tilted_makes_the_bed_uneven(t: TestContext) -> void:
	for puzzle in 51:
		_results.clear()
		var station := _station(t, puzzle)
		_level(station, station.rules.push.normalized() * 5.0)
		_hold(station, 1.0)
		var result := _press_done(station)
		t.near(result.quality, 0.5, 0.0001, "seed %d: only the pressure counts" % puzzle)
		t.near(result.values["tilt_deg"], station.rules.bed_tilt.length(), 0.001, "seed %d: the slope of the bed" % puzzle)
		station.free()


func test_an_uneven_start_can_be_corrected_in_part(t: TestContext) -> void:
	var slopes: Array[float] = []
	for first: float in [0.15, 0.7]:
		var station := _station(t, 1)
		_level(station, station.rules.push.normalized() * 6.0)
		_hold(station, first)
		_in_stages(station)
		slopes.append(station.rules.bed_tilt.length())
		station.free()
	t.check(slopes[0] < 1.3, "an early correction repairs almost all: %s" % slopes[0])
	t.check(slopes[1] > 2.5, "a late one leaves a slope: %s" % slopes[1])


func test_pressure_stays_and_too_much_cannot_be_undone(t: TestContext) -> void:
	var station := _station(t, 3)
	var done: Button = station.get_node("Done")
	_level(station)
	t.check(not done.visible, "no Done before the first press")
	_hold(station, 0.5)
	t.check(done.visible and station.is_running(), "a release shows Done and does not finish")
	var kept := station.rules.pressure
	_wait(station, 1.0)
	t.near(station.rules.pressure, kept, 0.0001, "the pressure stays")
	_in_stages(station)
	_level(station)
	_hold(station, 1.3)
	var too_much := station.rules.pressure
	_level(station)
	_hold(station, 1.0)
	t.near(station.rules.pressure, too_much, 0.02, "nothing takes it back")
	var result := _press_done(station)
	t.near(result.quality, 0.5, 0.0001, "only the level counts")
	t.near(result.values["pressure"], too_much, 0.0001, "the result tells the real pressure")
	t.check(result.values["pressure"] > 1.2, "over the mark")
	t.check(not done.visible, "Done is final")
	station.free()


func test_a_light_press_is_a_poor_press(t: TestContext) -> void:
	var station := _station(t, 4)
	_level(station)
	_hold(station, 0.3)
	var result := _press_done(station)
	t.near(result.quality, 0.5, 0.0001, "level but soft")
	t.near(result.values["pressure"], 0.3, 0.03, "measured pressure")
	station.free()


func test_a_person_can_stop_at_the_mark(t: TestContext) -> void:
	var station := _station(t, 4)
	_hold(station, 1.0 - TampRules.PRESSURE_WINDOW)
	_touch(station, true, station.tamper_center())
	_wait(station, 0.3)
	t.check(station.rules.pressure <= 1.0 + TampRules.PRESSURE_WINDOW, "the mark lasts 0.3 s, longer than a reaction: %s" % station.rules.pressure)
	station.free()


func test_the_words_tell_every_fault(t: TestContext) -> void:
	var station := _station(t, 14)
	var side := station.rules.push.normalized()
	station.advance(FRAME)
	t.check("Tilted" in _text(station, "LevelStatus"), "the start is tilted")
	t.equal(_text(station, "PressStatus"), "Loose coffee", "not pressed")
	_level(station)
	t.equal(_text(station, "LevelStatus"), "Level", "in the ring")
	_hold(station, 0.4)
	_wait(station, 0.1)
	t.check("soft" in _text(station, "PressStatus"), "under the mark")
	_in_stages(station)
	_wait(station, 0.1)
	t.equal(_text(station, "PressStatus"), "Firm and even", "at the mark")
	_level(station)
	_hold(station, 1.12)
	_wait(station, 0.1)
	t.check("Too hard" in _text(station, "PressStatus") and "neven" not in _text(station, "PressStatus"), "over the mark: %s" % _text(station, "PressStatus"))
	station.begin({"seed": 14})
	_level(station, side * 6.0)
	_hold(station, 0.5)
	_wait(station, 0.1)
	t.check("Uneven" in _text(station, "PressStatus"), "tilted")
	_hold(station, 1.3)
	_wait(station, 0.1)
	t.check("Too hard" in _text(station, "PressStatus") and "uneven" in _text(station, "PressStatus"), "both faults: %s" % _text(station, "PressStatus"))
	station.free()


func test_the_place_of_the_press_chooses_the_action(t: TestContext) -> void:
	var station := _station(t, 6)
	var start := station.rules.tilt
	_touch(station, true, station.level_center())
	_wait(station, 1.0)
	t.near(station.rules.pressure, 0.0, 0.0001, "holding the level does not press")
	_drag(station, station.tamper_center())
	_wait(station, 0.5)
	t.near(station.rules.pressure, 0.0, 0.0001, "not even when the finger slides over the tamper")
	_touch(station, false, Vector2.ZERO)
	station.begin({"seed": 6})
	t.equal(station.rules.tilt, start, "begin resets the bubble")
	_touch(station, true, station.tamper_center())
	_wait(station, 0.2)
	var before := station.rules.tilt
	_drag(station, station.level_center())
	station.advance(FRAME)
	t.check(station.rules.pressure > 0.1, "a press stays a press")
	t.check(station.rules.tilt.distance_to(before) < 0.2, "and its drag does not move the bubble")
	station.free()


func test_a_rotation_does_not_throw_the_bubble(t: TestContext) -> void:
	var station := _station(t, 6)
	var from := station.level_center()
	_touch(station, true, from)
	station.size = Vector2(1558, 720)
	_drag(station, from + Vector2(70, 0))
	_wait(station, 1.0)
	t.near(station.rules.tilt.distance_to(station.rules.start_tilt), 0.0, 0.05, "the first move after the turn only finds the finger")
	_drag(station, from + Vector2(50, 0))
	_wait(station, 1.0)
	t.near(station.rules.tilt.distance_to(station.rules.start_tilt), 1.0, 0.05, "then the bubble follows again")
	station.free()


func test_other_fingers_and_a_cancel(t: TestContext) -> void:
	var station := _station(t, 7)
	_level(station)
	_touch(station, true, station.tamper_center())
	_wait(station, 0.3)
	_touch(station, true, station.level_center(), 8)
	_drag(station, station.level_center() - station.rules.push.normalized() * 90.0, 8)
	_touch(station, false, station.level_center(), 8)
	var before := station.rules.pressure
	_wait(station, 0.3)
	t.check(station.rules.pressure > before, "a second finger does not end the hold")
	t.check(station.rules.tilt.dot(station.rules.push) > 0.0, "and does not move the bubble")
	t.check(not (station.get_node("Done") as Button).visible, "no button appears while a finger is down")
	t.tree.root.propagate_notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	before = station.rules.pressure
	_wait(station, 0.5)
	t.near(station.rules.pressure, before, 0.0001, "a cancel ends the hold and keeps the pressure")
	t.check(station.is_running(), "and does not finish")
	_in_stages(station)
	t.near(_press_done(station).quality, 1.0, 0.0001, "the player can go on")
	station.free()


func test_values_follow_the_contract(t: TestContext) -> void:
	for assist: bool in [false, true]:
		_results.clear()
		var station := _station(t, 0, assist)
		if assist:
			t.check(not (station.get_node("Done") as Button).visible, "Assist hides Done")
			t.check(not (station.get_node("Instruction") as Label).visible, "and the hint")
			station.assist_button().pressed.emit()
			t.near(_results[0].quality, Station.ASSIST_QUALITY, 0.0001, "Assist quality")
			t.check(_results[0].values["tilt_deg"] <= TampRules.LEVEL_WINDOW, "Assist is level")
			t.near(_results[0].values["pressure"], 1.0, 0.0001, "Assist is at the mark")
		else:
			_hold(station, 0.5)
			_press_done(station)
		var keys: Dictionary = StepResult.VALUE_KEYS[&"tamp"]
		t.equal(_results[0].values.keys(), keys.keys(), "keys")
		for key: String in keys:
			t.equal(typeof(_results[0].values[key]), keys[key], "type of %s" % key)
		station.free()


func test_tolerance_scale_makes_it_easier(t: TestContext) -> void:
	for scale: float in [1.0, 2.0]:
		_results.clear()
		var station := _station(t, 10)
		station.tolerance_scale = scale
		_level(station, station.rules.push.normalized() * 0.4)
		_hold(station, 0.9)
		var quality := _press_done(station).quality
		t.check(quality == 1.0 if scale == 2.0 else quality < 0.9, "scale %s gives %s" % [scale, quality])
		station.free()


func _window(t: TestContext, kind: String, pressed: bool, place: Vector2) -> void:
	var at := t.tree.root.get_final_transform() * place
	if kind == "mouse":
		var click := InputEventMouseButton.new()
		click.button_index = MOUSE_BUTTON_LEFT
		click.pressed = pressed
		click.position = at
		click.global_position = at
		Input.parse_input_event(click)
	else:
		var touch := InputEventScreenTouch.new()
		touch.index = 11
		touch.pressed = pressed
		touch.position = at
		Input.parse_input_event(touch)
	Input.flush_buffered_events()


## The place of "Done" was once a part of the press area, and a release there pressed it.
func test_a_hold_at_the_place_of_done_never_finishes(t: TestContext) -> void:
	for kind: String in ["mouse", "touch"]:
		for x: float in [1110.0, 988.0, 970.0]:
			_results.clear()
			var station := _station(t, 9)
			await t.tree.process_frame
			for i in 2:
				_window(t, kind, true, Vector2(x, 632))
				_wait(station, 0.4)
				_window(t, kind, false, Vector2(x, 632))
			t.equal(_results.size(), 0, "%s at %s does not finish" % [kind, x])
			t.equal(station.rules.pressure > 0.0, x < 980.0, "%s at %s: only the tamper can be pressed" % [kind, x])
			station.free()


func test_a_press_that_slides_to_done_does_not_finish(t: TestContext) -> void:
	_results.clear()
	var station := _station(t, 9)
	await t.tree.process_frame
	var done: Button = station.get_node("Done")
	_hold(station, 0.3)
	_window(t, "mouse", true, station.tamper_center())
	t.check(not done.visible, "Done hides while the hand presses again")
	_drag(station, done.get_global_rect().get_center(), 0)
	_window(t, "mouse", false, done.get_global_rect().get_center())
	t.equal(_results.size(), 0, "a release over Done does not finish")
	t.check(done.visible, "Done is back after the release")
	station.free()


func test_lumps_show_only_clumps_on_the_dense_side(t: TestContext) -> void:
	for puzzle in 8:
		for clumps: int in [0, 1, 6]:
			var station := _station(t, puzzle, false, clumps)
			var lumps := station.lumps()
			t.equal(lumps.size(), mini(clumps, 5), "seed %d, %d clumps" % [puzzle, clumps])
			for lump in lumps:
				t.check(lump.x * station.rules.push.x > 0.0, "seed %d: the lump is on the side of the push" % puzzle)
			station.free()


# --- The painted look ---


func test_the_backdrop_is_behind_all_and_nothing_painted_takes_a_touch(t: TestContext) -> void:
	for assist: bool in [false, true]:
		var station := _station(t, 3, assist)
		var backdrop := station.get_node_or_null("Backdrop") as Control
		t.check(backdrop != null and Art.picture(&"tamp") != null, "there is a painted backdrop")
		if backdrop != null:
			t.equal(backdrop.get_index(), 0, "it is behind the rest")
		for part: Control in station.find_children("*", "Control", true, false):
			if not part is Button:
				t.equal(part.mouse_filter, Control.MOUSE_FILTER_IGNORE, "%s takes no touches" % part.name)
		station.free()


## run_tests.gd fails on an engine error, so this only has to draw and play.
func test_missing_pictures_give_no_error(t: TestContext) -> void:
	var station: TampStation = (load(SCENE) as PackedScene).instantiate()
	station.pictures = &"no_such_picture"
	t.tree.root.add_child(station)
	station.begin({"seed": 3, "cup": null})
	await t.tree.process_frame
	t.check(station.is_running() and station.get_node_or_null("Backdrop") != null, "it runs on a plain colour")
	station.free()


func test_the_layout_leaves_the_header_and_the_corners_free(t: TestContext) -> void:
	var station := _station(t, 9)
	await t.tree.process_frame
	var line: Label = station.get_node("Instruction")
	t.equal(line.get_theme_font_size("font_size"), 28, "the size of every instruction")
	for text: String in TampStation.INSTRUCTIONS.values():
		line.text = text
		t.check(line.get_minimum_size().x <= 1100.0, "%s units: %s" % [line.get_minimum_size().x, text])
	for part: Control in station.find_children("*", "Control", false, false):
		if part is Label or part is Button:
			var area := part.get_rect()
			t.check(area.position.y >= 32.0, "%s leaves the header free" % part.name)
			for corner: Rect2 in [Rect2(0, 0, 80, 80), Rect2(1200, 0, 80, 80)]:
				t.check(not area.intersects(corner), "%s leaves the corners free" % part.name)
	station.free()


# --- The marks agree with the rules, and the hints are quiet with "Calm motion". ---


func test_the_marks_are_at_the_limits_of_the_score(t: TestContext) -> void:
	var station := _station(t, 3)
	station._rest = 100.0
	for scale: float in [1.0, 1.5]:
		station.tolerance_scale = scale
		var margin := TampRules.PRESSURE_WINDOW * scale
		station.rules.tilt = Vector2.ZERO
		for row: Array in [[1.0, 0.0], [1.0 - margin, -0.5], [1.0 + margin, 0.5]]:
			station.rules.pressure = row[0]
			t.near(station.window_score(station.rules.pressure - 1.0, TampRules.PRESSURE_WINDOW), 1.0, 0.0001, "%s is a full score" % row[0])
			var edge := station.edge_arc()
			var mark := station.mark_arc()
			t.equal(edge.size(), mark.size(), "the same curve")
			for i in edge.size():
				t.near(edge[i].y - mark[i].y, station.mark_thick() * (row[1] as float), 0.01, "pressure %s: the edge of the tamper on the mark" % row[0])
				t.near(edge[i].x, mark[i].x, 0.01, "in the same place")
		station.rules.tilt = Vector2.from_angle(0.7) * TampRules.LEVEL_WINDOW * scale
		t.near(station.bubble_at().length() + TampStation.BUBBLE_RADIUS, station.ring_radius(), 0.01, "at the limit the bubble touches the ring from the inside")
	station.free()


func test_calm_motion_stops_the_hint(t: TestContext) -> void:
	for calm: bool in [false, true]:
		Art.set_calm(t.tree, calm)
		var station := _station(t, 3)
		var start := station.hint_pulse()
		_wait(station, 0.4)
		t.equal(station.hint_pulse() == start, calm, "calm %s" % calm)
		station.free()
	Art.set_calm(t.tree, false)
