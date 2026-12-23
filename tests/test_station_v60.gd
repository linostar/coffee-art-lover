extends RefCounted
## The V60 station: a bloom and two or three spiral pours, played through feed() and advance().

const FRAME := 1.0 / 60.0
const FINGER := 1834729

var _results: Array[StepResult] = []
var _cues: Array[StringName] = []


func _station(t: TestContext, params: Dictionary = {}, assist := false) -> V60Station:
	var station := (load("res://scenes/stations/v60.tscn") as PackedScene).instantiate() as V60Station
	station.assist = assist
	station.finished.connect(func(result: StepResult) -> void: _results.append(result))
	station.feedback.connect(func(kind: StringName) -> void: _cues.append(kind))
	t.tree.root.add_child(station)
	station.set_process(false)
	station.begin(params)
	return station


func _touch(at: Vector2, pressed: bool, index := FINGER) -> InputEventScreenTouch:
	var event := InputEventScreenTouch.new()
	event.index = index
	event.pressed = pressed
	event.position = at
	return event


func _drag(at: Vector2, index := FINGER) -> InputEventScreenDrag:
	var event := InputEventScreenDrag.new()
	event.index = index
	event.position = at
	return event


func _wait(station: V60Station, seconds: float, frame := FRAME) -> void:
	for i in roundi(seconds / frame):
		station.advance(frame)


## Pours up to `grams` on the scale, like a person: an unsteady hand on a spiral out and back at
## a constant speed, and 0.2 s late to lift. `radius` 0 keeps the stream in the centre.
func _pour_to(station: V60Station, grams: float, radius := 0.88, frame := FRAME) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = roundi(grams)
	var angle := 0.0
	var travel := 0.0
	var wobble := Vector2.ZERO
	var late := 0.2
	station.feed(_touch(station.finger_at(Vector2.ZERO), true))
	for i in 3000:
		if station.brew.water_g >= grams:
			late -= frame
			if late <= 0.0:
				break
		var out := 0.1 + pingpong(travel, 0.9)
		angle += 2.4 * frame / maxf(out * radius, 0.15)
		travel += 0.045 * 2.4 * frame / out
		wobble = wobble.lerp(Vector2(rng.randf_range(-0.12, 0.12), rng.randf_range(-0.12, 0.12)), 0.2)
		station.feed(_drag(station.finger_at(Vector2.from_angle(angle) * out * radius + wobble)))
		station.advance(frame)
	station.feed(_touch(station.finger_at(Vector2.ZERO), false))


## Plays each pour, and waits in between until the water is down. Returns the seconds it took.
func _play(station: V60Station, radius := 0.88, patient := true, frame := FRAME) -> float:
	var seconds := 0.0
	for mark in station.marks:
		seconds += (mark - station.brew.water_g) / 20.0
		_pour_to(station, mark, radius, frame)
		while patient and (station.brew.level_g > 10.0 or station.brew.bubbling() > 0.2) and seconds < 100.0:
			station.advance(frame)
			seconds += frame
	return seconds


## Presses Done, and Continue when the station shows a fault.
func _done(station: V60Station) -> StepResult:
	var button := station.get_node("%Done") as Button
	button.pressed.emit()
	if station.is_running():
		_wait(station, V60Station.READ_SECONDS + 0.1)
		button.pressed.emit()
	return _results.back()


func _hint(station: V60Station) -> String:
	return (station.get_node("%Hint") as Label).text


## Holds a still stream until the scale shows `grams`, and gives each hint on the way.
func _hold_to(station: V60Station, grams: float, spot := Vector2.ZERO) -> Array[String]:
	var seen: Array[String] = []
	station.feed(_touch(station.finger_at(spot), true))
	while station.brew.water_g < grams:
		station.advance(FRAME)
		if not _hint(station) in seen:
			seen.append(_hint(station))
	return seen


func _brew_step(brew: V60Brew, spot: Vector2, seconds: float) -> void:
	for i in roundi(seconds * 30.0):
		brew.pour(spot, spot, 1.0 / 30.0)
		brew.drain(1.0 / 30.0)


func _full_cup(v60: StepResult) -> Cup:
	var cup := Cup.new("v60", "house")
	cup.record(&"bean", StepResult.new(1.0, {"bean_id": "house"}))
	cup.record(&"weigh", StepResult.new(1.0, {"dose_g": 15.0}))
	cup.record(&"grind", StepResult.new(1.0, {"setting": 14}))
	cup.record(&"v60", v60)
	return cup


func _check_values(t: TestContext, result: StepResult) -> void:
	var keys: Dictionary = StepResult.VALUE_KEYS[&"v60"]
	t.equal(result.values.keys(), keys.keys(), "exactly the keys of the step")
	for key: String in keys:
		t.equal(typeof(result.values.get(key)), keys[key], "type of %s" % key)


## Three tests, so that a busy machine stays far below the time limit of one test.
func test_a_human_spiral_is_very_good_for_seeds_0_to_16(t: TestContext) -> void:
	_check_seeds(t, 0, 17)


func test_a_human_spiral_is_very_good_for_seeds_17_to_33(t: TestContext) -> void:
	_check_seeds(t, 17, 34)


func test_a_human_spiral_is_very_good_for_seeds_34_to_50(t: TestContext) -> void:
	_check_seeds(t, 34, 51)


func _check_seeds(t: TestContext, first: int, end: int) -> void:
	for puzzle in range(first, end):
		var station := _station(t, {"seed": puzzle})
		var seconds := _play(station, 0.88, true, 1.0 / 30.0)
		var result := _done(station)
		t.check(result.quality >= 0.85, "seed %d: quality %.3f %s" % [puzzle, result.quality, result.values])
		t.check(seconds <= 24.0, "seed %d takes %.1f s" % [puzzle, seconds])
		if puzzle == first:
			_check_values(t, result)
			t.equal(Taste.score(_full_cup(result)).notes, [&"balanced"], "a balanced cup")
		station.free()
	t.equal(_results.size(), end - first, "finished once for each begin")


func test_a_lazy_centre_pour_is_clearly_lower(t: TestContext) -> void:
	for puzzle in 5:
		for patient: bool in [true, false]:
			var station := _station(t, {"seed": puzzle})
			_play(station, 0.0, patient)
			_wait(station, 8.0)
			t.check("Dry" in _hint(station), "the hint gives the cause: %s" % _hint(station))
			var result := _done(station)
			t.check(result.quality <= 0.65, "patient %s: quality %.3f" % [patient, result.quality])
			t.check(result.quality >= 0.25, "still a cup: %.3f" % result.quality)
			t.check(float(result.values["coverage"]) < 0.5, "dry coffee stays: %s" % result.values)
			t.check(Taste.score(_full_cup(result)).total >= 0.6, "drinkable")
			t.check(&"weak" in Taste.score(_full_cup(result)).notes, "weak: dry coffee gives no taste")
			station.free()


func test_a_flood_climbs_the_filter(t: TestContext) -> void:
	var calm := _station(t)
	_play(calm)
	var good := _done(calm)
	calm.free()
	var station := _station(t)
	_play(station, 0.88, false)
	t.check(station.brew.over_g > 20.0, "water went over the line: %.1f g" % station.brew.over_g)
	t.check(&"water_high" in _cues, "a cue for the high water")
	var result := _done(station)
	t.check(result.quality < good.quality - 0.15, "flood %.3f, calm %.3f" % [result.quality, good.quality])
	t.check(float(result.values["coverage"]) < float(good.values["coverage"]) - 0.03, "channels at the wall: %s" % result.values)
	station.free()


func test_a_hole_can_be_repaired(t: TestContext) -> void:
	var station := _station(t)
	_pour_to(station, 45.0)
	_wait(station, 6.0)
	_pour_to(station, 90.0, 0.0)
	var holed := station.brew.coverage()
	t.check(station.brew.hole_at(Vector2.ZERO) > 0.5, "a still stream digs a hole")
	t.check(holed < 0.97, "the hole is not covered: %.3f" % holed)
	_wait(station, 4.0)
	_pour_to(station, 170.0)
	t.check(station.brew.coverage() > holed, "a spiral fills it: %.3f, was %.3f" % [station.brew.coverage(), holed])
	t.check(station.brew.hole_at(Vector2.ZERO) < 0.5, "the hole is gone")
	station.free()


func test_the_pours_matter_after_a_good_bloom(t: TestContext) -> void:
	var station := _station(t)
	for mark in station.marks:
		_pour_to(station, mark, 0.88 if mark < 50.0 else 0.0)
		_wait(station, 6.0)
	t.check(station.brew.quality() < 0.82, "centre pours after a good bloom: %.3f" % station.brew.quality())
	station.free()


## Coffee that the bloom missed takes the later water slowly.
func test_the_bloom_matters(t: TestContext) -> void:
	var qualities: Array[float] = []
	for bloom_radius: float in [0.88, 0.0]:
		var station := _station(t)
		for mark in station.marks:
			_pour_to(station, mark, bloom_radius if mark < 50.0 else 0.75)
			_wait(station, 6.0)
		qualities.append(station.brew.quality())
		station.free()
	t.check(qualities[1] < qualities[0] - 0.05, "a bad bloom %.3f, a good one %.3f" % [qualities[1], qualities[0]])


func test_the_bloom_bubbles(t: TestContext) -> void:
	var station := _station(t)
	t.near(station.brew.bubbling(), 0.0, 0.001, "dry coffee is quiet")
	_pour_to(station, 45.0)
	t.check(station.brew.bubbling() > 0.3, "wet coffee bubbles: %.2f" % station.brew.bubbling())
	_wait(station, 5.0)
	t.near(station.brew.bubbling(), 0.0, 0.05, "and becomes quiet")
	station.free()


## Water on coffee that still bubbles cuts channels: a mild fault that the picture shows.
func test_pouring_on_the_bubbles_cuts_channels(t: TestContext) -> void:
	for puzzle in 4:
		var qualities: Array[float] = []
		for pause: float in [5.0, 0.2]:
			var station := _station(t, {"seed": puzzle})
			_pour_to(station, station.marks[0])
			_wait(station, pause)
			_pour_to(station, station.marks[1])
			var channels: float = station.brew.missed()[&"channel"]
			var picture := station.brew.picture()
			var drawn := 0
			for i in range(1, picture.size(), 4):
				drawn += int(picture[i] >= 128)
			if pause > 1.0:
				t.near(channels, 0.0, 0.0001, "no channels after a wait")
				t.equal(drawn, 0, "a clean picture")
			else:
				t.check(drawn > 20, "the picture shows them: %d cells" % drawn)
				t.check(channels > 0.03 and channels < 0.2, "channels: %.3f" % channels)
			for mark: float in station.marks.slice(2):
				_wait(station, 6.0)
				_pour_to(station, mark)
			qualities.append(station.brew.quality())
			station.free()
		var loss := qualities[0] - qualities[1]
		t.check(loss > 0.03 and loss < 0.2, "seed %d: mild, %.3f (waits) and %.3f" % [puzzle, qualities[0], qualities[1]])


func test_a_warning_for_a_pour_on_the_bubbles(t: TestContext) -> void:
	var station := _station(t)
	_pour_to(station, 45.0)
	station.advance(FRAME)
	t.check("moment" in _hint(station), "first a request to wait: %s" % _hint(station))
	station.feed(_touch(station.finger_at(Vector2(0.5, 0)), true))
	_wait(station, 0.2)
	t.check("bubbl" in _hint(station) and "channels" in _hint(station), "then the reason: %s" % _hint(station))
	station.free()


## A moving stream over a channel is not a still stream.
func test_a_channel_is_not_called_a_hole(t: TestContext) -> void:
	var station := _station(t, {"seed": 1})
	_pour_to(station, 45.0)
	_wait(station, 0.2)
	var seen := {}
	station.feed(_touch(station.finger_at(Vector2.ZERO), true))
	for i in 150:
		station.feed(_drag(station.finger_at(Vector2.from_angle(i * 0.08) * (0.2 + i * 0.004))))
		station.advance(FRAME)
		seen[_hint(station)] = true
	t.check(station.brew.missed()[&"channel"] > 0.02, "there are channels: %s" % station.brew.missed())
	t.check(not seen.keys().any(func(text: String) -> bool: return "hole" in text), "no word about a hole: %s" % [seen.keys()])
	station.free()


# --- The rules one by one, on the bed alone. ---


func test_a_stroke_wets_its_whole_path(t: TestContext) -> void:
	var brew := V60Brew.new(0, 1000.0, 1000.0)
	for i in 12:
		brew.pour(Vector2(-0.8, 0), Vector2(0.8, 0), 0.1)
	for x: float in [-0.7, -0.35, 0.0, 0.35, 0.7]:
		t.near(brew.wet_at(Vector2(x, 0)), brew.wet_at(Vector2(0.1, 0)), 0.35, "wet at %.2f: %.2f" % [x, brew.wet_at(Vector2(x, 0))])
		t.check(brew.wet_at(Vector2(x, 0)) > 0.3, "no gap at %.2f" % x)


func test_late_water_wets_dry_coffee_slowly(t: TestContext) -> void:
	var wet: Array[float] = []
	for bloom_g: float in [1000.0, 0.0]:
		var brew := V60Brew.new(0, bloom_g, 1000.0)
		var spot := Vector2(0.0, 0.1)
		while brew.water_g < 1.0:
			brew.pour(spot, spot, 0.01)
		wet.append(brew.wet_at(Vector2(0.25, 0.1)) + brew.wet_at(Vector2(-0.25, 0.1)))
	t.check(wet[1] < wet[0] * 0.6, "in the bloom %.3f, later %.3f" % [wet[0], wet[1]])


func test_the_level_stops_at_the_rim_and_drains(t: TestContext) -> void:
	var brew := V60Brew.new(0, 45.0, 400.0)
	_brew_step(brew, Vector2.ZERO, 14.0)
	t.near(brew.level_g, V60Brew.RIM_G, V60Brew.DRAIN / 30.0 + 0.001, "the rest runs over the rim")
	var before := brew.level_g
	for i in 30:
		brew.drain(1.0 / 30.0)
	t.near(before - brew.level_g, V60Brew.DRAIN, 0.01, "one second of drain")


func test_level_control_counts(t: TestContext) -> void:
	var station := _station(t)
	_play(station)
	var good := station.brew.quality()
	station.brew.over_g = V60Brew.OVER_WINDOW_G
	t.near(station.brew.quality(), good, 0.0001, "a little over the line is free")
	station.brew.over_g = 100.0
	t.near(station.brew.quality(), good - V60Brew.WEIGHT_LEVEL, 0.0001, "a flood costs the whole weight")
	station.free()


func test_tolerance_helps_every_part(t: TestContext) -> void:
	var qualities: Array[float] = []
	for scale: float in [1.0, 1.5]:
		var station := _station(t)
		station.tolerance_scale = scale
		for mark in station.marks:
			_pour_to(station, mark, 0.6)
			_wait(station, 6.0)
		t.near(station.brew.over_g, 0.0, 0.001, "only the coverage has a fault")
		qualities.append(station.brew.quality(scale))
		station.free()
	t.check(qualities[1] > qualities[0] + 0.05, "wider tolerance %.3f, normal %.3f" % [qualities[1], qualities[0]])


# --- What the player reads. ---


func test_a_still_stream_also_sees_the_marks(t: TestContext) -> void:
	var station := _station(t)
	var seen := _hold_to(station, 250.0)
	for words: String in ["45 g. Lift", "hole", "240 g. Lift"]:
		t.check(seen.any(func(text: String) -> bool: return words in text), "'%s' in %s" % [words, seen])
	_hold_to(station, 264.0)
	station.feed(_touch(station.finger_at(Vector2.ZERO), false))
	_wait(station, 8.0)
	t.check("Dry" in _hint(station), "dry coffee cost more than 24 g of water: %s" % _hint(station))
	station.free()


## Each row: the fault, and the word that must be in the line after Done.
func test_the_line_after_done_names_the_largest_cause(t: TestContext) -> void:
	for fault: String in ["Dry", "hole", "High", "channels", "Too much", "Only"]:
		var station := _station(t)
		match fault:
			"Dry":
				_play(station, 0.4)
			"hole":
				for mark: float in [45.0, 120.0, 190.0]:
					_pour_to(station, mark, 1.0)
					_wait(station, 6.0)
				_hold_to(station, 215.0, Vector2(-0.4, 0))
				_hold_to(station, 240.0, Vector2(0.4, 0))
				station.tolerance_scale = 0.25 # two holes on a wet bed are too mild for a fault
			"High":
				_play(station, 0.88, false)
			"channels":
				_pour_to(station, 90.0)
				_wait(station, 5.0)
				_pour_to(station, 165.0)
				_wait(station, 5.0)
				_pour_to(station, 240.0)
				station.tolerance_scale = 0.4 # alone it is too mild for a fault
			"Too much":
				_play(station)
				_wait(station, 5.0)
				_pour_to(station, 285.0)
			"Only":
				_pour_to(station, 45.0)
		var button := station.get_node("%Done") as Button
		button.pressed.emit()
		t.check(station.is_running(), "%s: the station waits" % fault)
		t.check(fault in _hint(station), "%s: '%s' %s" % [fault, _hint(station), station.brew.missed()])
		station.free()


func test_a_fault_shows_before_continue(t: TestContext) -> void:
	var station := _station(t)
	await t.tree.process_frame
	_hold_to(station, 60.0)
	var button := station.get_node("%Done") as Button
	button.pressed.emit()
	var words := _hint(station)
	var water := station.brew.water_g
	t.equal(_results.size(), 0, "not finished yet")
	t.equal(button.text, "Continue", "the button")
	t.equal(button.accessibility_name, "Continue", "its accessible name")
	t.check(button.disabled, "a double tap does not skip the words")
	t.near((station._bed.material as ShaderMaterial).get_shader_parameter("reveal"), 1.0, 0.001, "the picture shows the dry spots")
	t.check(Rect2(Vector2.ZERO, station.size).encloses(button.get_global_rect()), "Continue is inside: %s" % button.get_global_rect())
	station.feed(_drag(station.finger_at(Vector2(0.5, 0)))) # the finger is still down
	_wait(station, 0.3)
	station.feed(_touch(station.finger_at(Vector2.ZERO), false))
	station.feed(_touch(station.finger_at(Vector2(0.5, 0)), true, 9))
	_wait(station, 0.4)
	t.check(button.disabled, "still closed after 0.7 s")
	_wait(station, 0.2)
	t.near(station.brew.water_g, water, 0.0001, "nothing pours after Done")
	t.check(not button.disabled, "open after 0.8 s")
	t.equal(_hint(station), words, "the words stay")
	button.pressed.emit()
	t.equal(_results.size(), 1, "Continue finishes")
	t.near(_results[0].values["water_g"], water, 0.0001, "with the values at Done")
	station.begin({})
	t.equal(button.text, "Done", "a new begin starts clean")
	t.near((station._bed.material as ShaderMaterial).get_shader_parameter("reveal"), 0.0, 0.001, "and shows no fault")
	station.free()


func test_a_good_cup_finishes_with_one_press(t: TestContext) -> void:
	var station := _station(t)
	_play(station)
	(station.get_node("%Done") as Button).pressed.emit()
	t.equal(_results.size(), 1, "one press")
	station.free()


func test_a_fault_works_with_the_keyboard(t: TestContext) -> void:
	var station := _station(t)
	await t.tree.process_frame
	_hold_to(station, 60.0)
	(station.get_node("%Done") as Button).grab_focus()
	for press in 2:
		for pressed: bool in [true, false]:
			var key := InputEventKey.new()
			key.keycode = KEY_ENTER
			key.pressed = pressed
			t.tree.root.push_input(key)
		t.equal(_results.size(), press, "press %d" % press)
		_wait(station, 1.0)
	station.free()


func test_waiting_costs_nothing(t: TestContext) -> void:
	var qualities: Array[float] = []
	for pause: float in [0.0, 90.0]:
		var station := _station(t)
		_wait(station, pause)
		for mark in station.marks:
			_pour_to(station, mark)
			_wait(station, 6.0 + pause)
		t.near(station.brew.level_g, 0.0, 0.001, "the water is down after 6 s")
		qualities.append(_done(station).quality)
		station.free()
	t.near(qualities[1], qualities[0], 0.0001, "90 s of rest before, between and after the pours")


func test_done_at_any_time_is_honest(t: TestContext) -> void:
	var station := _station(t)
	var nothing := _done(station)
	t.near(nothing.quality, 0.0, 0.0001, "no water, no quality")
	_check_values(t, nothing)
	t.check(Taste.score(_full_cup(nothing)).total >= 0.3, "no crash in the score")
	station.begin({})
	_pour_to(station, 45.0)
	var bloom_only := _done(station)
	t.check(bloom_only.quality < 0.3, "a bloom is not a coffee: %.3f" % bloom_only.quality)
	t.near(bloom_only.values["water_g"], 45.0, 5.0, "the real grams")
	station.begin({})
	t.near(station.brew.water_g, 0.0, 0.0001, "a new begin starts with a dry bed")
	station.feed(_touch(station.finger_at(Vector2.ZERO), true))
	_wait(station, 1.0)
	_done(station)
	t.equal(_results.size(), 3, "Done works while the water flows")
	station.free()


func test_the_kettle_runs_dry_and_done_still_works(t: TestContext) -> void:
	var station := _station(t)
	station.feed(_touch(station.finger_at(Vector2.ZERO), true))
	_wait(station, 60.0)
	t.near(station.brew.water_g, station.brew.kettle_g, 0.001, "the kettle is empty")
	t.check(station.is_running(), "the step waits for Done")
	t.check(_done(station).quality < 0.4, "honest result")
	station.free()


func test_too_much_water_costs_quality(t: TestContext) -> void:
	var station := _station(t)
	_play(station)
	var good := station.brew.quality()
	_wait(station, 5.0)
	_pour_to(station, 285.0)
	t.check(station.brew.quality() < good - 0.2, "%.3f after 285 g, was %.3f" % [station.brew.quality(), good])
	station.free()


func test_assist(t: TestContext) -> void:
	var station := _station(t, {}, true)
	t.check(not (station.get_node("%Done") as Button).visible, "one button only")
	t.check(not (station.get_node("%Hint") as Label).visible, "no gesture hint")
	station.assist_button().pressed.emit()
	t.near(_results[0].quality, Station.ASSIST_QUALITY, 0.0001, "quality")
	_check_values(t, _results[0])
	t.equal(Taste.score(_full_cup(_results[0])).notes, [&"balanced"], "no fault note")
	station.free()


func test_the_seed_makes_the_puzzle(t: TestContext) -> void:
	var a := _station(t, {"seed": 7})
	var b := _station(t, {"seed": 7})
	t.equal(a.marks, b.marks, "same marks")
	t.equal(a.brew.picture(), b.brew.picture(), "same bed")
	t.near(a.marks[0], 45.0, 0.001, "the bloom is three times the dose")
	var beds := {}
	var counts := {}
	for puzzle in 20:
		b.begin({"seed": puzzle})
		beds[b.brew.picture()] = true
		counts[b.marks.size()] = true
		t.near(b.marks.back(), 240.0, 0.001, "the last mark is the recipe")
	t.equal(beds.size(), 20, "each seed has its own bed")
	t.check(counts.has(3) and counts.has(4) and counts.size() == 2, "two or three pours after the bloom: %s" % counts)
	a.free()
	b.free()


func test_the_recipe_comes_from_the_drink(t: TestContext) -> void:
	var drink := Drink.new()
	drink.targets = {"dose_g": 20.0, "water_g": 320.0}
	var station := _station(t, {"drink": drink, "bean": Content.bean("yirgacheffe"), "cup": Cup.new("v60")})
	t.near(station.marks[0], 60.0, 0.001, "bloom")
	t.near(station.marks.back(), 320.0, 0.001, "total")
	t.check(station.brew.kettle_g > 350.0, "the kettle holds enough: %.0f" % station.brew.kettle_g)
	station.free()


func test_the_stream_is_away_from_the_finger(t: TestContext) -> void:
	var station := _station(t)
	var spot := Vector2(0.5, 0.2)
	var finger := station.finger_at(spot)
	t.check(finger.distance_to(station.finger_at(spot, Vector2.ZERO)) >= 80.0, "the finger does not hide the stream")
	t.check(Rect2(Vector2.ZERO, station.size).grow(-10.0).has_point(station.finger_at(Vector2(0, 1))), "the near edge of the bed is in reach")
	station.feed(_touch(finger, true))
	_wait(station, 1.0)
	t.check(station.brew.wet_at(spot) > 0.5, "wet under the stream")
	t.near(station.brew.wet_at(Vector2(-0.6, -0.4)), 0.0, 0.05, "dry far away")
	station.free()


func test_a_press_outside_the_cone_pours_nothing(t: TestContext) -> void:
	var station := _station(t)
	var outside := station.finger_at(Vector2(2.2, 0))
	station.feed(_touch(outside, true))
	_wait(station, 1.0)
	t.near(station.brew.water_g, 0.0, 0.001, "no water")
	station.feed(_drag(station.finger_at(Vector2(0.5, 0))))
	_wait(station, 0.5)
	t.check(station.brew.water_g > 1.0, "a drag into the cone starts the stream")
	station.feed(_drag(outside))
	_wait(station, 0.5)
	t.check(station.brew.wet_at(Vector2(0.95, 0)) > 0.5, "the stream stops at the edge of the coffee")
	station.free()


func test_second_finger_and_lost_touch(t: TestContext) -> void:
	var station := _station(t)
	station.feed(_touch(station.finger_at(Vector2(0.5, 0)), true))
	_wait(station, 0.5)
	station.feed(_touch(station.finger_at(Vector2(-0.6, 0)), true, 2))
	station.feed(_drag(station.finger_at(Vector2(-0.6, 0)), 2))
	_wait(station, 0.5)
	station.feed(_touch(Vector2.ZERO, false, 2))
	t.near(station.brew.wet_at(Vector2(-0.6, 0)), 0.0, 0.05, "a second finger does not move the stream")
	var water := station.brew.water_g
	_wait(station, 0.5)
	t.check(station.brew.water_g > water, "and does not stop it")
	t.tree.root.propagate_notification(Node.NOTIFICATION_WM_WINDOW_FOCUS_OUT)
	water = station.brew.water_g
	_wait(station, 1.0)
	t.near(station.brew.water_g, water, 0.001, "a focus loss stops the water")
	t.check(station.is_running(), "but not the step")
	station.feed(_touch(station.finger_at(Vector2.ZERO), true, 0))
	_wait(station, 0.5)
	t.check(station.brew.water_g > water, "a new finger continues")
	station.free()


func test_a_slow_phone_plays_the_same_puzzle(t: TestContext) -> void:
	var station := _station(t)
	_play(station, 0.88, true, 1.0 / 15.0)
	var slow := _done(station).quality
	t.check(slow >= 0.85, "quality at 15 fps: %.3f" % slow)
	station.begin({})
	station.feed(_touch(station.finger_at(Vector2.ZERO), true))
	station.advance(5.0)
	t.check(station.brew.water_g < 10.0, "a long hitch does not pour: %.1f g" % station.brew.water_g)
	station.free()


func test_touches_reach_the_station_and_the_button(t: TestContext) -> void:
	var station := _station(t)
	await t.tree.process_frame
	t.tree.root.push_input(_touch(station.finger_at(Vector2.ZERO), true), true)
	_wait(station, 0.5)
	t.check(station.brew.water_g > 1.0, "no visual child takes the touch")
	t.tree.root.push_input(_touch(station.finger_at(Vector2.ZERO), false), true)
	var at := (station.get_node("%Done") as Button).get_global_rect().get_center()
	t.tree.root.push_input(_touch(at, true, 4), true)
	t.tree.root.push_input(_touch(at, false, 4), true)
	t.equal((station.get_node("%Done") as Button).text, "Continue", "a tap on Done works")
	station.free()


func test_layout(t: TestContext) -> void:
	for window: Vector2i in [Vector2i(1280, 720), Vector2i(844, 390), Vector2i(1024, 768)]:
		t.tree.root.size = window
		var station := _station(t)
		await t.tree.process_frame
		var view := Rect2(Vector2.ZERO, station.size)
		var done := station.get_node("%Done") as Button
		t.check(done.size.x >= 80.0 and done.size.y >= 80.0, "Done is %s" % done.size)
		t.check(view.encloses(done.get_global_rect()), "Done is inside %s" % window)
		t.check(done.accessibility_name != "" and done.focus_mode == Control.FOCUS_ALL, "Done works with the keyboard")
		var hint := station.get_node("%Hint") as Label
		t.check(hint.get_theme_font_size("font_size") >= 24, "hint text size")
		t.check(view.encloses(hint.get_global_rect()), "the hint is inside")
		t.check(V60Station.TEXT_SIZE >= 24, "drawn text size")
		for node in station.find_children("*", "Control", true, false):
			var control := node as Control
			t.check(control is BaseButton or control.mouse_filter == Control.MOUSE_FILTER_IGNORE, "%s ignores the touch" % control.name)
		station.free()
	t.tree.root.size = Vector2i(1280, 720)
	await t.tree.process_frame


## Each hint fits on one line, so the text never jumps.
func test_hints_guide_the_player(t: TestContext) -> void:
	var station := _station(t)
	var hint := station.get_node("%Hint") as Label
	var seen := {}
	var watch := func() -> void:
		station.advance(FRAME)
		seen[hint.text] = true
		var width := hint.get_theme_font("font").get_string_size(hint.text, HORIZONTAL_ALIGNMENT_LEFT, -1, hint.get_theme_font_size("font_size")).x
		t.check(width <= hint.size.x, "'%s' fits" % hint.text)
	await t.tree.process_frame
	watch.call()
	t.check("45 g" in hint.text and "all the coffee" in hint.text, "the first hint gives the bloom: %s" % hint.text)
	_pour_to(station, 45.0)
	watch.call()
	_wait(station, 5.0)
	watch.call()
	t.check("%d g" % roundi(station.marks[1]) in hint.text, "then the next mark: %s" % hint.text)
	_pour_to(station, 120.0, 0.0)
	station.feed(_touch(station.finger_at(Vector2.ZERO), true))
	watch.call()
	t.check("hole" in hint.text, "a hole: %s" % hint.text)
	_wait(station, 4.0)
	watch.call()
	t.check("high" in hint.text, "high water: %s" % hint.text)
	station.feed(_touch(station.finger_at(Vector2.ZERO), false))
	watch.call()
	_wait(station, 10.0)
	_pour_to(station, 235.0)
	_wait(station, 8.0)
	watch.call()
	t.check("Done" in hint.text, "the end: %s" % hint.text)
	_pour_to(station, 300.0)
	watch.call()
	t.check(seen.size() >= 6, "the hint follows the play: %s" % [seen.keys()])
	station.free()


# --- The line agrees with Taste. ---


func _press_done(station: V60Station) -> void:
	(station.get_node("%Done") as Button).pressed.emit()


func _fits(t: TestContext, station: V60Station) -> void:
	var hint := station.get_node("%Hint") as Label
	var width := hint.get_theme_font("font").get_string_size(hint.text, HORIZONTAL_ALIGNMENT_LEFT, -1, hint.get_theme_font_size("font_size")).x
	t.check(width <= hint.size.x, "'%s' fits" % hint.text)


## The station and Taste must use the same word. A larger weighed dose takes more water.
func test_weak_is_said_only_when_taste_says_weak(t: TestContext) -> void:
	for row: Array in [[15.0, 280.0, false], [15.0, 315.0, true], [17.0, 312.0, false], [13.0, 280.0, true]]:
		var cup := Cup.new("v60", "house")
		cup.record(&"weigh", StepResult.new(1.0, {"dose_g": row[0]}))
		var station := _station(t, {"cup": cup})
		await t.tree.process_frame
		_play(station)
		_wait(station, 5.0)
		_pour_to(station, row[1])
		_press_done(station)
		var words := _hint(station)
		_fits(t, station)
		_wait(station, 1.0)
		_press_done(station)
		var full := _full_cup(_results.back())
		full.record(&"weigh", StepResult.new(1.0, {"dose_g": row[0]}))
		var weak: bool = &"weak" in Taste.score(full).notes
		t.equal(weak, row[2], "dose %s, %s g: Taste" % [row[0], row[1]])
		t.check("too much water" in words.to_lower(), "names the cause: %s" % words)
		t.equal("weak" in words, weak, "dose %s, %s g: %s" % [row[0], row[1], words])
		station.free()


## Each row: the grams at Done, and the words for that amount.
func test_the_words_for_little_water_fit_the_amount(t: TestContext) -> void:
	for row: Array in [[200.0, "A little short of 240 g"], [205.0, "A little short of 240 g"], [120.0, "very small cup"]]:
		var station := _station(t)
		await t.tree.process_frame
		_pour_to(station, 45.0)
		_wait(station, 6.0)
		if row[0] > station.marks[1]:
			_pour_to(station, station.marks[1])
			_wait(station, 6.0)
		_pour_to(station, row[0])
		_wait(station, 6.0)
		_press_done(station)
		t.check(station.is_running() and row[1] in _hint(station), "%s g: %s" % [row[0], _hint(station)])
		_fits(t, station)
		station.free()


## A slow beginner reads only the hints: between the pours they must say that dry coffee is left.
func test_a_hint_for_dry_coffee_between_the_pours(t: TestContext) -> void:
	var station := _station(t)
	await t.tree.process_frame
	_pour_to(station, 45.0, 0.4)
	station.advance(FRAME)
	t.check("moment" in _hint(station), "first the wait: %s" % _hint(station))
	_wait(station, 6.0)
	var goal := "%d g" % roundi(station.marks[1])
	t.check("still dry" in _hint(station) and "Pour" in _hint(station) and goal in _hint(station), "then the dry coffee and the mark: %s" % _hint(station))
	_fits(t, station)
	station.feed(_touch(station.finger_at(Vector2.ZERO), true))
	station.advance(FRAME)
	t.check(not "still dry" in _hint(station), "not during a pour: %s" % _hint(station))
	station.free()
	station = _station(t)
	_pour_to(station, 45.0)
	_wait(station, 6.0)
	t.check(not "still dry" in _hint(station), "not after a good bloom: %s" % _hint(station))
	station.free()


# --- Rules that can break unseen. ---


func test_a_fast_stroke_in_the_station_leaves_no_gap(t: TestContext) -> void:
	var station := _station(t)
	station.feed(_touch(station.finger_at(Vector2(-0.8, 0)), true))
	for i in 60:
		station.feed(_drag(station.finger_at(Vector2(0.8 if i % 2 == 0 else -0.8, 0))))
		station.advance(V60Station.STEP)
	t.check(station.brew.wet_at(Vector2.ZERO) > 0.3, "wet in the middle of the stroke: %.2f" % station.brew.wet_at(Vector2.ZERO))
	station.free()


## A moving stream and high water: the holes are at the wall, and they are not those of a still stream.
func test_high_water_opens_holes_at_the_wall(t: TestContext) -> void:
	var brew := V60Brew.new(0, 45.0, 1000.0)
	for i in 300:
		brew.pour(Vector2.from_angle(i * 0.4) * 0.7, Vector2.from_angle((i + 1) * 0.4) * 0.7, 1.0 / 30.0)
	var missed := brew.missed()
	t.check(missed[&"wall"] > 0.1, "holes at the wall: %s" % missed)
	t.near(missed[&"hole"], 0.0, 0.0001, "none from a still stream")


## With a wide tolerance the quality is high, but Taste still says `weak`: the station says why.
func test_a_weak_cup_is_explained_with_a_wide_tolerance(t: TestContext) -> void:
	var station := _station(t)
	station.tolerance_scale = 4.0
	station.brew.water_g = 232.0
	station.brew._missed = {&"dry": 0.22, &"hole": 0.0, &"wall": 0.0, &"channel": 0.0}
	t.check(station.brew.quality(station.tolerance_scale) >= Taste.THREE_STARS, "quality %.3f" % station.brew.quality(station.tolerance_scale))
	_press_done(station)
	t.check(station.is_running() and "Dry" in _hint(station), "the station explains: %s" % _hint(station))
	station.free()


# --- The picture agrees with the rules. ---


func test_the_side_view_shows_the_real_levels(t: TestContext) -> void:
	var station := _station(t)
	var view := station._view.material as ShaderMaterial
	station.brew.level_g = V60Brew.LIMIT_G
	station._show()
	var water_y := V60Station.CONE.end.y - (view.get_shader_parameter("water_top") as float) * V60Station.CONE.size.y
	t.near(water_y, station._limit_end().y, 0.01, "water at the limit is at the 'too high' line")
	station.brew.level_g = 0.0
	station._show()
	t.equal(view.get_shader_parameter("water_top"), view.get_shader_parameter("bed_top"), "no water, no level")
	t.equal(view.get_shader_parameter("cone"), Vector4(705, 118, 310, 230), "the cone of the rules")
	station.brew.water_g = station.marks[1]
	t.near(V60Station.METER.end.y - 8.0 - station._meter_height(station.brew.water_g), station._mark_y(1), 0.01, "the tube is full to the mark")
	station.free()


## run_tests.gd fails on an engine error, so this only has to draw.
func test_a_missing_picture_gives_no_error(t: TestContext) -> void:
	var station := _station(t)
	station._kettle_picture = null
	station._kettle.queue_redraw()
	await t.tree.process_frame
	t.check(station._kettle.is_visible_in_tree(), "the kettle is a plain shape")
	station.free()


func test_calm_motion_stops_the_hint(t: TestContext) -> void:
	for calm: bool in [false, true]:
		Art.set_calm(t.tree, calm)
		var station := _station(t)
		var start := station.hint_pulse()
		station.advance(0.3)
		t.equal(station.hint_pulse() == start, calm, "calm %s" % calm)
		station.free()
	Art.set_calm(t.tree, false)
