extends RefCounted
## The WDT station: one comb stroke of limited length through all clumps.

const SCENE := "res://scenes/stations/distribute.tscn"
const SEEDS := 51

var _results: Array[StepResult] = []


func _station(t: TestContext, puzzle: int, assist := false) -> DistributeStation:
	var station: DistributeStation = (load(SCENE) as PackedScene).instantiate()
	station.assist = assist
	station.set_process(false)
	station.finished.connect(func(result: StepResult) -> void: _results.append(result))
	t.tree.root.add_child(station)
	station.set_anchors_preset(Control.PRESET_TOP_LEFT)
	station.size = Vector2(1280, 720)
	station.begin({"seed": puzzle})
	return station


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


## The stroke that the tests play: the finger takes the end of the handle at the entry and moves
## with a fixed distance to the needles.
func _grab(station: DistributeStation, index := 7) -> void:
	_touch(station, true, _finger(station, station.rules.entry), index)


func _finger(station: DistributeStation, needles: Vector2) -> Vector2:
	return station.basket_center() + needles + DistributeStation.HANDLE


## Drags the needles along the points.
func _pull(station: DistributeStation, from: Vector2, to: Vector2, index := 7) -> void:
	var steps := ceili(from.distance_to(to) / 8.0)
	for step in range(1, steps + 1):
		_drag(station, _finger(station, from.lerp(to, float(step) / steps)), index)
		station.advance(1.0 / 60.0)


## Combs the clumps of `route` in this order. With `leave`, also goes out at the exit.
func _comb(station: DistributeStation, route: Array[int], leave := true) -> void:
	_grab(station)
	var at := station.rules.entry
	for clump in route:
		_pull(station, at, station.rules.clumps[clump])
		at = station.rules.clumps[clump]
	if leave:
		_pull(station, at, station.rules.exit)


func _best(station: DistributeStation) -> Array[int]:
	return DistributeRules.shortest_route(station.rules.clumps, station.rules.entry, station.rules.exit)


func _length(station: DistributeStation, route: Array[int]) -> float:
	return DistributeRules.route_length(station.rules.clumps, route, station.rules.entry, station.rules.exit)


func _buttons(station: DistributeStation) -> Array[bool]:
	return [(station.get_node("Retry") as Button).visible, (station.get_node("Done") as Button).visible]


func _press_done(station: DistributeStation) -> StepResult:
	(station.get_node("Done") as Button).pressed.emit()
	return _results[-1] if not _results.is_empty() else StepResult.new()


func test_the_best_route_clears_every_seed(t: TestContext) -> void:
	for puzzle in SEEDS:
		_results.clear()
		var station := _station(t, puzzle)
		_comb(station, _best(station))
		_touch(station, false, Vector2.ZERO)
		var result := _press_done(station)
		t.equal(result.values, {"clumps_left": 0}, "seed %d" % puzzle)
		t.near(result.quality, 1.0, 0.0001, "seed %d quality" % puzzle)
		t.equal(_results.size(), 1, "seed %d finishes once" % puzzle)
		station.free()


## The hand model of the independent review: a smooth sideways wobble (three waves, 15 units RMS)
## and an aim error of 7 to 15 units at each clump.
func test_a_shaky_hand_in_the_right_order_is_good_enough(t: TestContext) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 4
	var good := 0
	for i in 200:
		var station := _station(t, i % SEEDS)
		var points: Array[Vector2] = [station.rules.entry]
		for clump in _best(station):
			points.append(station.rules.clumps[clump] + Vector2.from_angle(rng.randf() * TAU) * 15.0 * rng.randf_range(0.5, 1.0))
		points.append(station.rules.exit)
		_grab(station)
		var phases := [rng.randf() * TAU, rng.randf() * TAU, rng.randf() * TAU]
		var travelled := 0.0
		for p in range(1, points.size()):
			var way := points[p] - points[p - 1]
			var steps := ceili(way.length() / 8.0)
			for step in range(1, steps + 1):
				travelled += way.length() / steps
				var wave: float = (sin(travelled / 41.0 + phases[0]) + sin(travelled / 27.0 + phases[1]) + sin(travelled / 16.0 + phases[2])) / sqrt(1.5)
				var wobble := way.normalized().orthogonal() * wave * 15.0 * minf(travelled / 40.0, 1.0)
				_drag(station, _finger(station, points[p - 1] + way * step / steps + wobble))
		_touch(station, false, Vector2.ZERO)
		good += int(station.rules.clumps_left() == 0)
		station.free()
	t.check(good >= 180, "%d of 200 strokes clear all" % good)


func test_no_simple_rule_solves_the_puzzles(t: TestContext) -> void:
	var fits: Array[int] = []
	for puzzle in 200:
		var station := _station(t, puzzle)
		var routes := DistributeRules.simple_routes(station.rules.clumps, station.rules.entry)
		fits.resize(routes.size())
		var at_once := 0
		for i in routes.size():
			if _length(station, routes[i]) <= station.rules.stroke_left:
				fits[i] += 1
				at_once += 1
		t.check(at_once <= 1, "seed %d: %d simple rules fit" % [puzzle, at_once])
		station.free()
	for i in fits.size():
		t.check(fits[i] <= 100, "rule %d fits in %d of 200 seeds" % [i, fits[i]])


func test_a_route_that_is_too_long_leaves_clumps(t: TestContext) -> void:
	var failed := 0
	for puzzle in SEEDS:
		_results.clear()
		var station := _station(t, puzzle)
		var route := _best(station)
		for other: Array[int] in DistributeRules.simple_routes(station.rules.clumps, station.rules.entry):
			if _length(station, other) > _length(station, route):
				route = other
		_comb(station, route)
		_touch(station, false, Vector2.ZERO)
		var result := _press_done(station)
		if result.values["clumps_left"] >= 1:
			failed += 1
			t.check(result.quality < 1.0, "seed %d costs quality" % puzzle)
		station.free()
	t.check(failed >= 45, "the longest simple rule fails in %d of %d seeds" % [failed, SEEDS])


func test_the_shortest_route_is_the_shortest(t: TestContext) -> void:
	var line := PackedVector2Array([Vector2(10, 0), Vector2(0, 0), Vector2(30, 0), Vector2(20, 0)])
	var route := DistributeRules.shortest_route(line, Vector2(-10, 0), Vector2(40, 0))
	t.equal(route, [1, 0, 3, 2] as Array[int], "in the order of the line")
	t.near(DistributeRules.route_length(line, route, Vector2(-10, 0), Vector2(40, 0)), 50.0, 0.001, "from the entry to the exit")


func test_same_seed_same_puzzle(t: TestContext) -> void:
	var seen := {}
	for puzzle in SEEDS:
		var a := _station(t, puzzle)
		var clumps := a.rules.clumps
		var first := [a.rules.entry, a.rules.exit, a.rules.stroke_left]
		a.begin({"seed": puzzle})
		t.equal(a.rules.clumps, clumps, "seed %d again" % puzzle)
		t.equal([a.rules.entry, a.rules.exit, a.rules.stroke_left], first, "seed %d notches and stroke" % puzzle)
		t.check(a.rules.entry.x < -140.0 and a.rules.exit.x > 140.0, "seed %d: in at the left, out at the right" % puzzle)
		t.check(clumps.size() >= 5 and clumps.size() <= 7, "seed %d has %d clumps" % [puzzle, clumps.size()])
		for i in clumps.size():
			t.check(clumps[i].length() <= DistributeRules.NEEDLE_REACH, "seed %d: the needles reach clump %d" % [puzzle, i])
			for j in i:
				t.check(clumps[i].distance_to(clumps[j]) > DistributeRules.HIT_RADIUS * 2.0, "seed %d: clumps %d and %d are apart" % [puzzle, i, j])
		seen[clumps] = true
		a.free()
	t.equal(seen.size(), SEEDS, "every seed is a different puzzle")


func test_release_keeps_the_work_and_retry_is_free(t: TestContext) -> void:
	var station := _station(t, 3)
	var total := station.rules.clumps.size()
	var limit := station.rules.stroke_left
	t.equal(_buttons(station), [false, false] as Array[bool], "no buttons before the first stroke")
	var route := _best(station)
	_comb(station, route.slice(0, 2), false)
	t.equal(station.rules.clumps_left(), total - 2, "two clumps are gone")
	_touch(station, false, Vector2.ZERO)
	t.equal(station.rules.clumps_left(), total - 1, "needles that leave in the middle lift a new clump")
	t.check(station.is_running(), "a release does not finish")
	t.equal(_buttons(station), [true, true] as Array[bool], "both choices show")
	_comb(station, route)
	_touch(station, false, Vector2.ZERO)
	t.equal(station.rules.clumps_left(), total - 1, "a second stroke is not possible")
	(station.get_node("Retry") as Button).pressed.emit()
	t.equal(station.rules.clumps_left(), total, "retry brings the clumps back")
	t.near(station.rules.stroke_left, limit, 0.001, "and the whole stroke")
	t.equal(_buttons(station), [false, false] as Array[bool], "and hides the buttons")
	_comb(station, route)
	_touch(station, false, Vector2.ZERO)
	t.equal(station.rules.clumps_left(), 0, "the second try can clear all")
	t.equal(_buttons(station), [false, true] as Array[bool], "then only Done is left")
	station.free()


func test_done_accepts_a_part_and_is_final(t: TestContext) -> void:
	var station := _station(t, 4)
	var total := station.rules.clumps.size()
	_comb(station, _best(station).slice(0, 3), false)
	_touch(station, false, Vector2.ZERO)
	var result := _press_done(station)
	t.equal(result.values, {"clumps_left": total - 2}, "three gone, one new")
	t.near(result.quality, 2.0 / total, 0.0001, "the share of cleared clumps")
	t.equal(_buttons(station), [false, false] as Array[bool], "no Try again after Done")
	station.free()


func test_leaving_at_the_exit_makes_no_new_clump(t: TestContext) -> void:
	var station := _station(t, 4)
	var total := station.rules.clumps.size()
	_grab(station)
	# Round the rim, far from most clumps, to the exit.
	_drag(station, _finger(station, station.rules.exit))
	var left := station.rules.clumps_left()
	_touch(station, false, Vector2.ZERO)
	t.equal(station.rules.clumps_left(), left, "the needles left through the notch")
	t.check(left >= 1 and left <= total, "some clumps are still there")
	station.free()


func test_a_stroke_that_touched_nothing_is_free(t: TestContext) -> void:
	var station := _station(t, 12)
	var limit := station.rules.stroke_left
	_grab(station)
	_drag(station, _finger(station, station.rules.entry + Vector2(-60, 0)) + Vector2(0, 25))
	_drag(station, _finger(station, station.rules.entry) + Vector2(0, 25))
	t.equal(station.rules.clumps_left(), station.rules.clumps.size(), "nothing broke")
	t.check(station.rules.stroke_left < limit, "but the needles moved")
	_touch(station, false, Vector2.ZERO)
	t.near(station.rules.stroke_left, limit, 0.001, "the player starts again without a button")
	t.equal(station.rules.clumps_left(), station.rules.clumps.size(), "never more clumps than at the start")
	t.equal(_buttons(station), [false, false] as Array[bool], "no buttons")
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
			t.equal(_results[0].values, {"clumps_left": 0}, "Assist values")
		else:
			_comb(station, _best(station))
			_touch(station, false, Vector2.ZERO)
			_press_done(station)
		var keys: Dictionary = StepResult.VALUE_KEYS[&"distribute"]
		t.equal(_results[0].values.keys(), keys.keys(), "keys")
		for key: String in keys:
			t.equal(typeof(_results[0].values[key]), keys[key], "type of %s" % key)
		station.free()


func test_only_the_tool_starts_a_stroke(t: TestContext) -> void:
	var station := _station(t, 5)
	var limit := station.rules.stroke_left
	_touch(station, true, station.basket_center() + station.rules.clumps[0])
	_drag(station, station.basket_center() + station.rules.clumps[1])
	_touch(station, false, Vector2.ZERO)
	t.near(station.rules.stroke_left, limit, 0.001, "a press on a clump does nothing")
	t.equal(station.rules.clumps_left(), station.rules.clumps.size(), "and breaks nothing")
	# A finger 60 units beside the end of the handle still takes the tool, without a jump.
	var beside := _finger(station, station.rules.entry) + Vector2(0, 60)
	_touch(station, true, beside)
	t.near(station.rules.combed_length(), 0.0, 0.001, "taking the tool costs nothing")
	_touch(station, false, beside)
	t.equal(_buttons(station), [false, false] as Array[bool], "a tap is not a stroke")
	_touch(station, true, beside)
	_drag(station, beside + Vector2(4, 0))
	t.near(station.rules.combed_length(), 0.0, 0.001, "the needles do not jump to the finger")
	_drag(station, beside + Vector2(100, 0))
	t.near(station.rules.combed_length(), 100.0, 16.0, "the needles move as far as the finger")
	station.free()


func test_the_finger_stays_away_from_the_needles(t: TestContext) -> void:
	t.check(DistributeStation.HANDLE.length() >= 100.0, "the handle is long enough")
	t.check(DistributeStation.HANDLE.x < 0.0 and DistributeStation.HANDLE.y > 0.0, "and points back to the combed side")


func test_the_comb_forgives_a_small_miss(t: TestContext) -> void:
	var station := _station(t, 6)
	var clump := station.rules.clumps[0]
	var side := clump.normalized().orthogonal() if clump.length() > 1.0 else Vector2.RIGHT
	station.rules.break_clumps(clump + side * 36.0, clump + side * 36.0)
	t.equal(station.rules.clumps_left(), station.rules.clumps.size() - 1, "36 units beside a clump still breaks it")
	station.rules.break_clumps(station.rules.clumps[1] * 1.0 + side * 47.0, station.rules.clumps[1] + side * 47.0)
	t.equal(station.rules.clumps_left(), station.rules.clumps.size() - 1, "47 units do not")
	station.free()


func test_a_resting_finger_costs_no_stroke(t: TestContext) -> void:
	var station := _station(t, 7)
	_grab(station)
	var at := _finger(station, station.rules.entry + Vector2(60, 0))
	_drag(station, at)
	var before := station.rules.stroke_left
	for i in 240:
		_drag(station, at + Vector2.from_angle(i * 2.4) * 4.0)
	t.near(station.rules.stroke_left, before, 5.0, "a tremor of 4 units for 4 s")
	station.free()


func test_a_fast_flick_cannot_be_longer_than_the_stroke(t: TestContext) -> void:
	var station := _station(t, 6)
	var limit := station.rules.stroke_left
	_grab(station)
	for i in 12:
		_drag(station, _finger(station, Vector2(9000 if i % 2 == 0 else -9000, 0)))
	t.check(station.rules.stroke_left >= 0.0, "never negative")
	var drawn := 0.0
	for i in range(1, station.rules.path.size()):
		drawn += station.rules.path[i - 1].distance_to(station.rules.path[i])
	t.check(drawn <= limit + 0.01, "drawn %s of %s" % [drawn, limit])
	t.equal(_buttons(station), [false, false] as Array[bool], "no button appears under a finger that is still down")
	_touch(station, false, Vector2.ZERO)
	t.equal(_buttons(station)[1], true, "Done shows after the release")
	station.free()


func test_a_rotation_does_not_draw_a_line(t: TestContext) -> void:
	var station := _station(t, 7)
	_comb(station, _best(station).slice(0, 1), false)
	var before := station.rules.stroke_left
	station.size = Vector2(1280, 2000)
	# The scale changes too, so the same finger is suddenly at another place.
	var finger := Vector2(300, 1700)
	_drag(station, finger + Vector2(1, 0))
	t.near(station.rules.stroke_left, before, 0.001, "the first move after the turn is free")
	_drag(station, finger + Vector2(61, 0))
	t.near(station.rules.stroke_left, before - 60.0, 16.0, "then the needles follow again")
	station.free()


func test_other_fingers_and_a_cancel(t: TestContext) -> void:
	var station := _station(t, 7)
	var total := station.rules.clumps.size()
	var route := _best(station)
	_comb(station, route.slice(0, 2), false)
	_touch(station, true, _finger(station, station.rules.clumps[route[4]]), 8)
	_drag(station, _finger(station, station.rules.clumps[route[3]]), 8)
	_touch(station, false, Vector2.ZERO, 8)
	t.equal(station.rules.clumps_left(), total - 2, "a second finger does nothing")
	_pull(station, station.rules.clumps[route[1]], station.rules.clumps[route[2]])
	t.equal(station.rules.clumps_left(), total - 3, "the first finger goes on")
	t.tree.root.propagate_notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	t.equal(station.rules.clumps_left(), total - 2, "a cancel is a release")
	t.equal(_buttons(station)[0], true, "and the player can try again")
	(station.get_node("Retry") as Button).pressed.emit()
	_comb(station, route.slice(0, 1), false)
	# The release is lost: the same finger presses again.
	_grab(station)
	t.equal(_buttons(station), [false, false] as Array[bool], "no button under the new finger")
	_touch(station, false, Vector2.ZERO)
	t.equal(_buttons(station)[0], true, "a lost release ends the stroke")
	station.free()


func test_a_new_begin_resets_everything(t: TestContext) -> void:
	var station := _station(t, 8)
	_comb(station, _best(station))
	station.begin({})
	t.equal(station.rules.clumps_left(), station.rules.clumps.size(), "all clumps are back")
	t.equal(_buttons(station), [false, false] as Array[bool], "no old button")
	station.free()


func test_tolerance_scale_makes_the_stroke_longer(t: TestContext) -> void:
	var station := _station(t, 10)
	var best := _length(station, _best(station))
	t.near(station.rules.stroke_left, best * (1.0 + DistributeRules.SPARE), 0.01, "the shortest route and the spare part")
	station.tolerance_scale = 2.0
	station.begin({"seed": 10})
	t.near(station.rules.stroke_left, best * (1.0 + 2.0 * DistributeRules.SPARE), 0.01, "twice the spare part")
	station.free()


## A mouse button or a real touch through the window, as the browser sends it.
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


func test_no_press_and_release_reaches_a_new_button(t: TestContext) -> void:
	for kind: String in ["mouse", "touch"]:
		_results.clear()
		var station := _station(t, 9)
		await t.tree.process_frame
		var done := (station.get_node("Done") as Button).get_global_rect().get_center()
		_window(t, kind, true, _finger(station, station.rules.entry))
		station.rules.stroke_left = 100.0
		_drag(station, done, 0 if kind == "mouse" else 11)
		t.check(station.rules.clumps_left() > 0, "%s: the stroke is used up over Done" % kind)
		_window(t, kind, false, done)
		t.check(station.is_running(), "%s: the release does not finish" % kind)
		t.equal(_buttons(station)[1], true, "%s: Done shows after it" % kind)
		_window(t, kind, true, done)
		_window(t, kind, false, done)
		t.equal(_results.size(), 1, "%s: a new tap finishes" % kind)
		station.free()


func test_controls_are_large_and_on_the_screen(t: TestContext) -> void:
	for width: float in [1280.0, 1558.0]:
		var station := _station(t, 9)
		station.size = Vector2(width, 720)
		_comb(station, _best(station).slice(0, 3), false)
		_touch(station, false, Vector2.ZERO)
		await t.tree.process_frame
		for label: Label in [station.get_node("Instruction"), station.get_node("Stroke"), station.get_node("ClumpsLeft")]:
			t.check(label.get_theme_font_size("font_size") >= 24, "%s is large enough" % label.name)
			t.check(Rect2(Vector2.ZERO, station.size).encloses(label.get_rect()), "%s is on the screen" % label.name)
		for way: Vector2 in [Vector2.UP, Vector2.DOWN, Vector2.LEFT, Vector2.RIGHT]:
			t.check(Rect2(Vector2.ZERO, station.size).grow(-20.0).has_point(_finger(station, way * DistributeRules.NEEDLE_REACH)), "the finger can move the needles to %s" % way)
		for button: Button in [station.get_node("Retry"), station.get_node("Done")]:
			t.check(button.size.x >= 80.0 and button.size.y >= 80.0, "%s is %s" % [button.name, button.size])
			t.check(Rect2(Vector2.ZERO, station.size).encloses(button.get_rect()), "%s is on the screen" % button.name)
		station.free()


func _text(station: DistributeStation, label: String) -> String:
	return (station.get_node(label) as Label).text


## Grabs the tool and moves it in one go. The needles stop SLACK short of `to`.
func _stroke(station: DistributeStation, to: Vector2) -> void:
	_grab(station)
	_drag(station, _finger(station, to))
	_touch(station, false, Vector2.ZERO)


func test_the_counters_show_what_is_left(t: TestContext) -> void:
	var station := _station(t, 3)
	var total := station.rules.clumps.size()
	var limit := station.rules.stroke_left
	t.equal(_text(station, "Stroke"), "Stroke left\n100 %", "a full stroke")
	t.equal(_text(station, "ClumpsLeft"), "Clumps left\n%d" % total, "all clumps")
	_comb(station, _best(station).slice(0, 2), false)
	t.equal(_text(station, "Stroke"), "Stroke left\n%d %%" % ceili(100.0 * station.rules.stroke_left / limit), "a part of the stroke")
	t.equal(_text(station, "ClumpsLeft"), "Clumps left\n%d" % (total - 2), "two are gone")
	station.free()


func test_a_full_stroke_is_never_more_than_100_percent(t: TestContext) -> void:
	for puzzle in SEEDS:
		var station := _station(t, puzzle)
		t.equal(_text(station, "Stroke"), "Stroke left\n100 %", "seed %d" % puzzle)
		station.free()


func test_a_used_up_stroke_shows_zero(t: TestContext) -> void:
	var station := _station(t, 3)
	# Half a unit stays, as a rounding rest does.
	station.rules.stroke_left = 60.0 - DistributeRules.SLACK + 0.5
	_stroke(station, station.rules.entry + Vector2(60, 0))
	t.equal(_buttons(station)[1], true, "the stroke is over")
	t.equal(_text(station, "Stroke"), "Stroke left\n0 %", "nothing is left")
	station.free()


func test_the_result_line_tells_why(t: TestContext) -> void:
	var station := _station(t, 3)
	var line: Label = station.get_node("Instruction")
	_comb(station, _best(station))
	_touch(station, false, Vector2.ZERO)
	t.equal(line.text, "Even bed: the water will flow through all the coffee", "all clear")

	station.begin({"seed": 3})
	_comb(station, _best(station).slice(0, 2), false)
	_touch(station, false, Vector2.ZERO)
	t.equal(line.text, "The needles came out in the middle and left a new clump", "lifted early")

	station.begin({"seed": 3})
	station.rules.stroke_left = 150.0
	_comb(station, _best(station))
	_touch(station, false, Vector2.ZERO)
	t.equal(line.text, "The stroke ended in the middle and left a new clump. Plan a shorter way.", "used up in the middle")
	t.check(line.get_minimum_size().x <= 1200.0, "the line fits: %s" % line.get_minimum_size().x)

	station.begin({"seed": 3})
	_stroke(station, station.rules.exit)
	t.check(station.rules.clumps_left() > 0, "a straight line misses some")
	t.equal(line.text, "Water runs around clumps. Try again, or keep it like this", "out at the exit")

	station.begin({"seed": 3})
	station.rules.stroke_left = station.rules.entry.distance_to(station.rules.exit) - DistributeRules.SLACK
	_stroke(station, station.rules.exit)
	t.check(station.rules.clumps_left() > 0, "a straight line misses some")
	t.equal(line.text, "The stroke is used up. Can you find a shorter way?", "used up at the exit")
	station.free()


# --- The painted look ---


func test_the_backdrop_is_behind_all_and_nothing_painted_takes_a_touch(t: TestContext) -> void:
	for assist: bool in [false, true]:
		var station := _station(t, 3, assist)
		var backdrop := station.get_node_or_null("Backdrop") as Control
		t.check(backdrop != null and Art.picture(&"distribute") != null, "there is a painted backdrop")
		if backdrop != null:
			t.equal(backdrop.get_index(), 0, "it is behind the rest")
		for part: Control in station.find_children("*", "Control", true, false):
			if not part is Button:
				t.equal(part.mouse_filter, Control.MOUSE_FILTER_IGNORE, "%s takes no touches" % part.name)
		station.free()


## run_tests.gd fails on an engine error, so this only has to draw and play.
func test_missing_pictures_give_no_error(t: TestContext) -> void:
	var station: DistributeStation = (load(SCENE) as PackedScene).instantiate()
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
	for text: String in DistributeStation.INSTRUCTIONS.values():
		line.text = text
		t.check(line.get_minimum_size().x <= 1100.0, "%s units: %s" % [line.get_minimum_size().x, text])
	for part: Control in station.find_children("*", "Control", false, false):
		if part is Label or part is Button:
			var area := part.get_rect()
			t.check(area.position.y >= 32.0, "%s leaves the header free" % part.name)
			for corner: Rect2 in [Rect2(0, 0, 80, 80), Rect2(1200, 0, 80, 80)]:
				t.check(not area.intersects(corner), "%s leaves the corners free" % part.name)
	station.free()


# --- The picture agrees with the rules, and the hint is quiet with "Calm motion". ---


## From every side, a clump breaks at the same distance from where it is drawn.
func test_the_marks_agree_with_the_rules(t: TestContext) -> void:
	for puzzle in 5:
		var station := _station(t, puzzle)
		for i in station.rules.clumps.size():
			var middle := station.clump_rect(i).get_center()
			for side in 8:
				for row: Array in [[1.0, false], [-1.0, true]]:
					station.rules.cleared.fill(false)
					var needles := middle + Vector2.from_angle(TAU * side / 8.0) * (DistributeRules.HIT_RADIUS + (row[0] as float))
					station.rules.break_clumps(needles, needles)
					t.equal(station.rules.cleared[i], row[1], "seed %d, clump %d, side %d" % [puzzle, i, side])
		for at: Vector2 in [station.rules.entry, station.rules.exit]:
			var middle := Vector2.ZERO
			for corner in station.notch_gap(at):
				middle += corner / 4.0
			station.rules.needle = middle.normalized() * DistributeRules.NEEDLE_REACH
			t.check(station.rules.needle.distance_to(at) < 1.0, "seed %d: the needles stand in the middle of the gap" % puzzle)
			t.equal(station.rules.is_at_exit(), at == station.rules.exit, "seed %d: the way out" % puzzle)
		station.free()


## The comb went visibly through the edge of a clump, and the clump stayed.
func test_the_comb_touches_a_clump_only_when_it_breaks(t: TestContext) -> void:
	t.near(DistributeStation.TRAIL_WIDTH / 2.0 + DistributeStation.CLUMP_RADIUS, DistributeRules.HIT_RADIUS, 2.0, "half the track and the clump")
	for needle in DistributeStation.NEEDLES:
		t.check(needle.length() + DistributeStation.GROOVE_WIDTH / 2.0 <= DistributeStation.TRAIL_WIDTH / 2.0, "the needle at %s is in the track" % needle)


func test_the_tool_at_rest_covers_no_tag(t: TestContext) -> void:
	for puzzle in SEEDS:
		var station := _station(t, puzzle)
		_comb(station, _best(station))
		_touch(station, false, Vector2.ZERO)
		for i in 120:
			station.advance(1.0 / 60.0)
		var tool := station._handle.get_rect()
		t.check(not tool.grow(8).intersects(station.tag_rect(station.rules.exit)), "seed %d: tool %s, tag %s" % [puzzle, tool, station.tag_rect(station.rules.exit)])
		t.check(Rect2(-640, -384, 1280, 720).encloses(tool.grow(20)), "it is on the screen")
		for part: String in ["ClumpsLeft", "Done"]:
			var area := (station.get_node(part) as Control).get_rect()
			area.position -= station.basket_center()
			t.check(not tool.intersects(area.grow(8)), "it does not cover %s" % part)
		station.free()


func test_calm_motion_stops_the_hint(t: TestContext) -> void:
	for calm: bool in [false, true]:
		Art.set_calm(t.tree, calm)
		var station := _station(t, 3)
		var start := station.hint_pulse()
		station.advance(0.3)
		t.equal(station.hint_pulse() == start, calm, "calm %s" % calm)
		station.free()
	Art.set_calm(t.tree, false)
