extends RefCounted
## The latte art station. Headless Godot has no picture of the surface, so there are three parts:
## the pour rules, the pattern reader on saved masks, and the station with a saved surface.
## The masks in fixtures/latte_art/ are real pours in Chrome, with errors like those of a hand.
## The new ones have their own record in records.json, and causes.json has pairs: a pour with one
## fault, and the same pour without that fault. The old ones ("human", "good", "shaky",
## "none", "wrong") have no record: they get a typical one of the pattern that is asked for, so the
## picture alone must refuse the wrong ones. The real pour is tested in the browser.

const SCENE := "res://scenes/stations/latte_art.tscn"
const FRAME := 1.0 / 60.0
const BASE := Vector2(1280, 720)
const PHONE := Vector2(1558, 720)

var _results: Array[StepResult] = []


## Shows a saved mask in place of the GPU, and remembers what the station asked for.
class SavedSurface extends PourSurface:
	var saved := PackedByteArray()
	var seeds: Array[int] = []
	var strokes: Array[PourRules.Stroke] = []

	func reset(crema_seed: int) -> void:
		seeds.append(crema_seed)

	func apply(stroke: PourRules.Stroke) -> void:
		strokes.append(stroke)

	func mask() -> PackedByteArray:
		return saved


func _mask(fixture: String) -> PackedByteArray:
	var image := Image.load_from_file(ProjectSettings.globalize_path("res://").path_join("../tests/fixtures/latte_art/" + fixture + ".png"))
	image.convert(Image.FORMAT_L8)
	return image.get_data()


func _record(layers: int, turns: int, cut: float, astray := 0.0) -> PourRecord:
	var pour := PourRecord.new()
	pour.layers = layers
	pour.wiggles = turns
	pour.turns = turns
	pour.cut = cut
	pour.astray = astray
	return pour


## The record of a good pour of a pattern.
func _typical(id: String) -> PourRecord:
	return {"heart": _record(1, 0, 0.8), "tulip": _record(3, 0, 0.8), "rosetta": _record(1, 14, 0.8)}[id]


func _json(file: String) -> Dictionary:
	return JSON.parse_string(FileAccess.get_file_as_string(ProjectSettings.globalize_path("res://").path_join("../tests/fixtures/latte_art/" + file)))


func _saved_record(numbers: Dictionary) -> PourRecord:
	var pour := PourRecord.new()
	for key: String in numbers:
		pour.set(key, numbers[key])
	return pour


## Follows the guide with the finger, after the cup is filled to the mark.
func _follow_guide(station: LatteArtStation, id: String) -> void:
	var way := PourGuide.WAYS[id]
	_hold(station, way[0]["from"] as Vector2, 3.0)
	for i in way.size():
		var step := way[i] as Dictionary
		if i > 0 and step["from"] == step["to"]:
			_lift(station)
			_hold(station, step["from"] as Vector2, 0.1)
		var frames := roundi((step["seconds"] as float) / FRAME)
		for k in frames:
			station.feed(_drag(station.finger_for(PourGuide._point(step, (k + 1.0) / frames))))
			station.advance(FRAME)
	_lift(station)


func _names(start: String) -> Array[String]:
	var names: Array[String] = []
	for file in DirAccess.get_files_at(ProjectSettings.globalize_path("res://").path_join("../tests/fixtures/latte_art")):
		if file.begins_with(start) and file.ends_with(".png"):
			names.append(file.get_basename())
	return names


func _station(t: TestContext, params: Dictionary = {}, fixture := "none-empty", assist := false, size := BASE) -> LatteArtStation:
	var station := (load(SCENE) as PackedScene).instantiate() as LatteArtStation
	station.assist = assist
	station.finished.connect(func(result: StepResult) -> void: _results.append(result))
	t.tree.root.add_child(station)
	station.set_anchors_preset(Control.PRESET_TOP_LEFT)
	station.size = size
	station.set_process(false)
	var surface := SavedSurface.new()
	surface.saved = _mask(fixture)
	station.add_child(surface)
	station._surface = surface
	station.begin(params)
	return station


func _surface(station: LatteArtStation) -> SavedSurface:
	return station._surface as SavedSurface


func _touch(pressed: bool, at: Vector2, index := 1834729) -> InputEventScreenTouch:
	var event := InputEventScreenTouch.new()
	event.index = index
	event.pressed = pressed
	event.position = at
	return event


func _drag(at: Vector2, index := 1834729) -> InputEventScreenDrag:
	var event := InputEventScreenDrag.new()
	event.index = index
	event.position = at
	return event


func _button(station: LatteArtStation, id: String) -> Button:
	return station.get_node("%" + id) as Button


## Holds the finger at a place in the cup.
func _hold(station: LatteArtStation, at: Vector2, seconds: float, index := 1834729) -> void:
	station.feed(_touch(true, station.finger_for(at), index))
	_wait(station, seconds)


func _wait(station: LatteArtStation, seconds: float) -> void:
	for i in roundi(seconds / FRAME):
		station.advance(FRAME)


func _lift(station: LatteArtStation) -> void:
	station.feed(_touch(false, station.size / 2.0))
	_wait(station, 0.2)


## Pours along path(seconds). Returns the white, the highest lift and the length of the cut.
func _pour(rules: PourRules, seconds: float, path: Callable, frame := FRAME) -> Dictionary:
	var white := 0.0
	var lift := 0.0
	var cut := 0.0
	rules.press(path.call(0.0) as Vector2)
	for i in roundi(seconds / frame):
		var stroke := rules.pour(path.call((i + 1) * frame) as Vector2, frame)
		white += stroke.area * stroke.steps
		lift = maxf(lift, rules.lift)
		cut += stroke.drag.y * stroke.steps
	rules.release()
	return {"white": white, "lift": lift, "cut": cut}


func _full_enough() -> PourRules:
	var rules := PourRules.new()
	rules.fill = 0.6
	return rules


# --- The pour rules ---

func test_milk_sinks_in_a_low_cup(t: TestContext) -> void:
	var rules := PourRules.new()
	var still := func(_s: float) -> Vector2: return Vector2.ZERO
	t.near(_pour(rules, 1.0, still)["white"] as float, 0.0, 0.0001, "white in a low cup")
	t.check(rules.fill > PourRules.FILL_START, "the cup fills")
	_pour(rules, 2.0, still)
	t.check(rules.floats() > 0.9, "3 s of milk bring the cup to the line, fill %.2f" % rules.fill)
	t.near(_pour(rules, 2.0, still)["white"] as float, 0.61, 0.05, "white of 2 s in a cup over the line")


func test_a_full_cup_takes_no_milk(t: TestContext) -> void:
	var rules := PourRules.new()
	_pour(rules, 20.0, func(_s: float) -> Vector2: return Vector2.ZERO)
	t.near(rules.fill, 1.0, 0.0001, "fill")
	t.equal(_pour(rules, 1.0, func(_s: float) -> Vector2: return Vector2.ZERO)["white"], 0.0, "white in a full cup")


func test_a_wiggle_keeps_the_jug_low(t: TestContext) -> void:
	for slant: float in [0.0, 0.3, 0.6]:
		for speed: float in [1.4, 2.2, 3.0]:
			var wiggle := func(s: float) -> Vector2:
				var side := 0.3 * sin(s * speed * TAU)
				return Vector2(side, side * slant - 0.2 * s)
			var poured := _pour(_full_enough(), 2.0, wiggle)
			t.check(poured["lift"] as float < 0.35, "slant %.1f, %.1f per second: lift %.2f" % [slant, speed, poured["lift"]])
			t.check(poured["white"] as float > 0.25, "slant %.1f, %.1f per second: white %.2f" % [slant, speed, poured["white"]])


func test_a_push_forward_cuts(t: TestContext) -> void:
	for speed: float in [0.9, 1.0, 1.5, 3.0]:
		var push := func(s: float) -> Vector2: return Vector2(0, minf(0.85, -0.6 + speed * s))
		var poured := _pour(_full_enough(), 1.45 / speed, push)
		t.check(poured["lift"] as float > 0.9, "%.1f per second: lift %.2f" % [speed, poured["lift"]])
		t.check(poured["cut"] as float > 0.5, "%.1f per second: cut %.2f" % [speed, poured["cut"]])
		t.check(poured["white"] as float < 0.09, "%.1f per second: white %.2f" % [speed, poured["white"]])


func test_a_pull_back_lifts_and_does_not_cut(t: TestContext) -> void:
	var poured := _pour(_full_enough(), 0.4, func(s: float) -> Vector2: return Vector2(0, -1.5 * s))
	t.check(poured["lift"] as float > 0.9, "lift %.2f" % poured["lift"])
	t.near(poured["cut"] as float, 0.0, 0.0001, "cut")


func test_a_slow_frame_rate_pours_the_same(t: TestContext) -> void:
	var still := func(_s: float) -> Vector2: return Vector2.ZERO
	var fast := PourRules.new()
	var slow := PourRules.new()
	var fast_white := _pour(fast, 5.0, still)["white"] as float
	var slow_white := _pour(slow, 5.0, still, 1.0 / 20.0)["white"] as float
	t.near(slow.fill, fast.fill, 0.01, "fill at 20 and 60 frames per second")
	t.near(slow_white, fast_white, 0.03, "white at 20 and 60 frames per second")


func test_the_pen_adds_no_milk(t: TestContext) -> void:
	var rules := _full_enough()
	rules.press(Vector2.ZERO)
	var stroke := rules.etch(Vector2(0.3, 0), FRAME)
	t.equal(stroke.area, 0.0, "white")
	t.check(stroke.drag.x > 0.0, "the pen pulls")
	t.near(rules.fill, 0.6, 0.0001, "fill")


# --- The pattern reader ---

func test_good_and_shaky_patterns(t: TestContext) -> void:
	for id in PourPattern.IDS:
		var names := _names(id)
		t.check(names.size() == 20, "%d fixtures of %s" % [names.size(), id])
		var free := 0
		for fixture in names:
			var read := PourPattern.read(_mask(fixture), _typical(id), id)
			t.equal(read.pattern, id, "%s, wanted" % fixture)
			t.check(read.quality >= 0.75 and read.quality <= 1.0, "%s, wanted: quality %.2f" % [fixture, read.quality])
			free += int(PourPattern.read(_mask(fixture), _typical(id)).pattern == id)
		t.check(free >= 19, "%d of 20 free pours are read as %s" % [free, id])
		t.near(PourPattern.read(_mask(id + "-good"), _typical(id), id).quality, 1.0, 0.0001, "quality of the good " + id)


func test_a_good_pattern_is_not_another_one(t: TestContext) -> void:
	for id in PourPattern.IDS:
		for wanted in PourPattern.IDS:
			if wanted != id:
				var read := PourPattern.read(_mask(id + "-good"), _typical(id), wanted)
				t.equal(read.pattern, id, "a good %s when a %s is wanted" % [id, wanted])
				t.check(read.quality < 0.5, "a good %s when a %s is wanted: quality %.2f" % [id, wanted, read.quality])


func test_wrong_shapes(t: TestContext) -> void:
	for fixture in _names("none") + _names("wrong"):
		for id in PourPattern.IDS:
			for wanted in PourPattern.IDS + ([""] as Array[String]):
				var read := PourPattern.read(_mask(fixture), _typical(id), wanted)
				t.equal(read.pattern, "", "%s, poured like a %s, '%s' wanted" % [fixture, id, wanted])
				t.check(wanted == "" or read.quality < 0.5, "%s, %s wanted: quality %.2f" % [fixture, wanted, read.quality])


## Pours with their own record, named by eye. "<eye>-<name>", and eye can be two names: "tulip+rosetta".
func test_pours_with_a_record(t: TestContext) -> void:
	var records := _json("records.json")
	t.check(records.size() >= 60, "%d records" % records.size())
	for fixture: String in records:
		var pour := _saved_record(records[fixture] as Dictionary)
		var eye := fixture.get_slice("-", 1).split("+")
		var free := PourPattern.read(_mask(fixture), pour).pattern
		t.check(free in eye or (eye[0] == "none" and free == ""), "%s, free: '%s'" % [fixture, free])
		for wanted in PourPattern.IDS:
			var read := PourPattern.read(_mask(fixture), pour, wanted)
			t.equal(read.pattern == wanted, wanted in eye, "%s, %s wanted: '%s'" % [fixture, wanted, read.pattern])
			t.check(read.quality >= 0.75 if wanted in eye else read.quality < 0.5, "%s, %s wanted: quality %.2f" % [fixture, wanted, read.quality])


func test_the_record_and_the_picture_must_agree(t: TestContext) -> void:
	for id in PourPattern.IDS:
		var pour := _typical(id)
		pour.astray = 0.5
		# A heart can also be two spots side by side, so its picture decides.
		t.equal(PourPattern.read(_mask(id + "-good"), pour, id).pattern, "heart" if id == "heart" else "", id + ", poured as a scribble")
		pour = _typical(id)
		pour.cut = 0.0
		t.equal(PourPattern.read(_mask(id + "-good"), pour, id).pattern, "", id + " without a cut")
		t.equal(PourPattern.read(_mask(id + "-good"), pour, id).fault(id), &"no_cut", id + " without a cut")
	t.check(PourPattern.read(_mask("rosetta-good"), _typical("tulip"), "rosetta").pattern != "rosetta", "a rosetta needs turns")
	t.check(PourPattern.read(_mask("tulip-good"), _typical("heart"), "tulip").pattern != "tulip", "a tulip needs layers")


## The record as PourRules fills it.
func test_the_record_counts(t: TestContext) -> void:
	var rules: PourRules
	for turns: int in [0, 6, 14]:
		rules = _full_enough()
		_pour(rules, 4.0, func(s: float) -> Vector2: return Vector2(0.3 * sin(s * turns / 8.0 * TAU), -0.1 * s))
		t.check(absi(rules.record.turns - turns) <= 1, "%d turns are counted as %d" % [turns, rules.record.turns])
		t.equal(rules.record.layers, 1, "one long pour")
		t.check(rules.record.astray < 0.1, "a wiggle is not astray: %.2f" % rules.record.astray)
	rules = _full_enough()
	for i in 3:
		_pour(rules, 1.2, func(_s: float) -> Vector2: return Vector2(0, -0.3 * i))
	t.equal(rules.record.layers, 3, "three spots")
	t.near(rules.record.cut, 0.0, 0.0001, "no cut yet")
	_pour(rules, 1.0, func(s: float) -> Vector2: return Vector2(0, minf(0.85, -0.7 + 2.0 * s)))
	t.equal(rules.record.layers, 3, "a fast cut is no layer")
	t.check(rules.record.cut > 0.6, "the cut: %.2f" % rules.record.cut)
	for path: Callable in [func(s: float) -> Vector2: return Vector2(-0.5 + 0.35 * s, 0), func(s: float) -> Vector2: return Vector2(0, -0.5 + 0.35 * s)]:
		rules = _full_enough()
		_pour(rules, 3.0, path)
		t.check(rules.record.astray > 0.2, "a line to the side or to the front: %.2f" % rules.record.astray)


func test_free_pour_quality(t: TestContext) -> void:
	var still := _typical("heart")
	t.check(PourPattern.read(_mask("none-circle"), still).quality >= 0.75, "a clean circle is good")
	t.check(PourPattern.read(_mask("none-scribble"), still).quality <= 0.5, "a scribble is poor")
	t.check(PourPattern.read(_mask("none-empty"), still).quality < 0.05, "an empty surface is not good")
	t.check(PourPattern.read(_mask("none-small-circle"), still).quality < 0.6, "a small spot is not good")


func test_a_missing_picture(t: TestContext) -> void:
	var white := PackedByteArray()
	white.resize(64 * 64)
	white.fill(255)
	for mask: PackedByteArray in [PackedByteArray(), PackedByteArray([255])]:
		t.equal(PourPattern.read(mask, _typical("heart"), "heart").quality, 0.0, "quality of a mask with %d values" % mask.size())
	t.equal(PourPattern.read(white, _typical("heart"), "heart").pattern, "", "a white cup has no pattern")


# --- The station ---

func test_perfect_play(t: TestContext) -> void:
	for id in PourPattern.IDS:
		_results.clear()
		var station := _station(t, {"art": id}, id + "-good")
		_follow_guide(station, id)
		t.check(id in station.message() and "Lovely" in station.message(), station.message())
		t.equal(_results.size(), 0, "a release does not finish the step")
		_button(station, "Done").pressed.emit()
		t.equal(_results.size(), 1, "Done finishes the step")
		t.near(_results[0].quality, 1.0, 0.0001, id + " quality")
		t.equal(_results[0].values, {"pattern": id, "match": 1.0, "fault": &""}, id + " values")
		for key: String in StepResult.VALUE_KEYS[&"latte_art"]:
			t.equal(typeof(_results[0].values[key]), StepResult.VALUE_KEYS[&"latte_art"][key], "type of " + key)
		station.free()


func test_poor_play(t: TestContext) -> void:
	var station := _station(t, {"art": "heart"}, "tulip-good")
	_follow_guide(station, "tulip")
	_button(station, "Done").pressed.emit()
	t.equal(_results[0].values["pattern"], "tulip", "the pattern is what the player made")
	t.check(_results[0].quality < 0.5, "a tulip for a heart: %.2f" % _results[0].quality)
	_surface(station).saved = _mask("none-empty")
	station.begin({})
	for i in 2:
		_button(station, "Done").pressed.emit()
	t.check(_results[1].quality < 0.05, "no milk: %.2f" % _results[1].quality)
	t.equal(_results[1].values, {"pattern": "", "match": 0.0, "fault": &"little"}, "values without a pattern")
	station.free()


func test_assist(t: TestContext) -> void:
	for art: String in ["", "heart", "tulip", "rosetta"]:
		_results.clear()
		var station := _station(t, {"art": art}, "none-empty", true)
		for id: String in ["Done", "NewPour", "Pen", "Guide"]:
			t.check(not _button(station, id).visible, "%s is hidden with Assist" % id)
		station.assist_button().pressed.emit()
		t.near(_results[0].quality, Station.ASSIST_QUALITY, 0.0001, "quality")
		t.equal(_results[0].values["pattern"], art, "the pattern is the wanted one")
		t.equal(typeof(_results[0].values["match"]), TYPE_FLOAT, "match is a float")
		station.free()


func test_no_picture_is_no_error(t: TestContext) -> void:
	var station := (load(SCENE) as PackedScene).instantiate() as LatteArtStation
	station.finished.connect(func(result: StepResult) -> void: _results.append(result))
	t.tree.root.add_child(station)
	station.set_process(false)
	station.begin({"art": "heart"})
	_hold(station, Vector2.ZERO, 4.0)
	_lift(station)
	_button(station, "Done").pressed.emit()
	t.equal(_results[0].values, {"pattern": "", "match": 0.0, "fault": &"little"}, "values without a GPU")
	station.free()


func test_low_cup_tells_why(t: TestContext) -> void:
	var station := _station(t, {"art": "heart"})
	_hold(station, Vector2.ZERO, 0.8)
	t.check("still low: the milk sinks" in station.message(), "while the milk sinks: " + station.message())
	_lift(station)
	t.check("still low: the milk sinks" in station.message(), "after the release: " + station.message())
	_hold(station, Vector2.ZERO, 3.0)
	t.check("sinks" not in station.message(), "over the line: " + station.message())
	station.free()


func test_hint_for_the_cut(t: TestContext) -> void:
	for id in PourPattern.IDS:
		var station := _station(t, {"art": id})
		var text := (station.get_node("%Instruction") as Label).text
		t.check("Pull back, then push forward fast" in text, text)
		station.free()


func test_the_station_names_the_pattern(t: TestContext) -> void:
	var station := _station(t, {"art": "heart"}, "heart-good")
	_follow_guide(station, "heart")
	t.check("heart" in station.message(), station.message())
	_button(station, "NewPour").pressed.emit()
	_surface(station).saved = _mask("tulip-good")
	_follow_guide(station, "tulip")
	t.check("tulip" in station.message() and "heart" in station.message(), station.message())
	station.free()


func test_new_pour_is_free(t: TestContext) -> void:
	var station := _station(t, {"art": "heart", "seed": 7}, "heart-good")
	for i in 4:
		_follow_guide(station, "heart")
		t.check(station.fill() > 0.5, "the cup fills")
		_button(station, "NewPour").pressed.emit()
		t.near(station.fill(), PourRules.FILL_START, 0.0001, "New pour empties the cup")
	t.equal(_surface(station).seeds.size(), 5, "each pour has a new surface")
	_follow_guide(station, "heart")
	_button(station, "Done").pressed.emit()
	t.near(_results[0].quality, 1.0, 0.0001, "earlier pours cost nothing")
	station.free()


func test_pen(t: TestContext) -> void:
	var station := _station(t, {"art": "heart"}, "heart-good")
	_follow_guide(station, "heart")
	var fill := station.fill()
	_button(station, "Pen").pressed.emit()
	t.check("Drag the pen" in station.message() , station.message())
	_hold(station, Vector2.ZERO, 0.1)
	station.feed(_drag(station.finger_for(Vector2(0.4, 0))))
	_wait(station, 0.5)
	t.near(station.fill(), fill, 0.0001, "the pen pours no milk")
	t.check(_surface(station).strokes.any(func(s: PourRules.Stroke) -> bool: return s.drag.x > 0.0), "the pen pulls")
	_lift(station)
	t.check("Still a heart." in station.message(), station.message())
	_surface(station).saved = _mask("none-scribble")
	_hold(station, Vector2.ZERO, 0.1)
	_lift(station)
	t.check("broke the heart" in station.message(), station.message())
	_button(station, "Pen").pressed.emit()
	_hold(station, Vector2.ZERO, 1.0)
	t.check(station.fill() > fill, "the second press gives the jug back")
	station.free()


func test_guide(t: TestContext) -> void:
	var station := _station(t)
	t.check(not _button(station, "Guide").visible, "a free pour has no guide")
	station.begin({"art": "rosetta"})
	t.check(_button(station, "Guide").visible, "a wanted pattern has a guide button")
	t.check(station.is_guide_on(), "the guide starts on")
	_button(station, "Guide").pressed.emit()
	t.check(not station.is_guide_on(), "the button switches it off")
	_button(station, "NewPour").pressed.emit()
	t.check(not station.is_guide_on(), "it stays off for a new pour")
	_button(station, "Guide").pressed.emit()
	t.check(station.is_guide_on(), "the button switches it on")
	station.free()


func test_buttons_do_nothing_during_a_pour(t: TestContext) -> void:
	var station := _station(t, {"art": "heart"}, "heart-good")
	_hold(station, Vector2.ZERO, 3.0)
	var fill := station.fill()
	for id: String in ["NewPour", "Pen", "Guide", "Done"]:
		_button(station, id).pressed.emit()
	t.near(station.fill(), fill, 0.0001, "New pour with a second finger")
	t.check(station.is_guide_on(), "Guide with a second finger")
	t.equal(_results.size(), 0, "Done with a second finger")
	_wait(station, 0.5)
	t.check(station.fill() > fill, "Pen with a second finger: the jug pours on")
	_lift(station)
	_button(station, "Done").pressed.emit()
	t.equal(_results.size(), 1, "Done after the release")
	station.free()


func test_second_finger_and_lost_touch(t: TestContext) -> void:
	var station := _station(t)
	_hold(station, Vector2.ZERO, 3.0)
	station.feed(_touch(true, station.finger_for(Vector2(0.8, 0)), 5))
	station.feed(_drag(station.finger_for(Vector2(0.8, 0)), 5))
	_wait(station, 0.3)
	t.check(_surface(station).strokes[-1].to.length() < 0.01, "a second finger does not move the jug")
	station.feed(_touch(false, station.finger_for(Vector2(0.8, 0)), 5))
	var fill := station.fill()
	_wait(station, 0.3)
	t.check(station.fill() > fill, "the pour goes on after the second finger lifts")
	station.notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	fill = station.fill()
	_wait(station, 0.5)
	t.near(station.fill(), fill, 0.0001, "a lost focus stops the milk")
	_hold(station, Vector2.ZERO, 0.5, 99)
	t.check(station.fill() > fill, "a new finger pours on")
	station.feed(_touch(true, station.finger_for(Vector2(0.3, 0)), 99))
	_wait(station, 0.3)
	t.check(_surface(station).strokes[-1].to.x > 0.29, "a second press of the same finger moves the jug")
	station.free()


func test_milk_only_flows_over_the_cup(t: TestContext) -> void:
	var station := _station(t)
	_hold(station, Vector2(1.6, 0), 1.0)
	t.near(station.fill(), PourRules.FILL_START, 0.0001, "beside the cup")
	station.feed(_drag(station.finger_for(Vector2.ZERO)))
	_wait(station, 1.0)
	t.check(station.fill() > PourRules.FILL_START, "the same finger over the cup")
	station.free()


func test_finger_stays_away_from_the_screen_edge(t: TestContext) -> void:
	for size: Vector2 in [BASE, PHONE]:
		for left_handed: bool in [false, true]:
			var station := _station(t, {"left_handed": left_handed}, "none-empty", false, size)
			var screen := Rect2(Vector2.ZERO, size).grow(-40)
			var worst := INF
			for i in 32:
				var finger := station.finger_for(Vector2.from_angle(i * TAU / 32) * LatteArtStation.REACH)
				worst = minf(worst, minf(finger.y - screen.position.y, screen.end.y - finger.y))
				t.check(screen.has_point(finger), "finger at %s on %s, left-handed %s" % [finger, size, left_handed])
			station.free()


func test_left_handed_is_mirrored(t: TestContext) -> void:
	var right := _station(t)
	var left := _station(t, {"left_handed": true})
	var middle := BASE.x / 2.0
	var at := Vector2(0.2, 0.3)
	var mirrored := left.finger_for(Vector2(-at.x, at.y))
	t.check(right.finger_for(at).x > middle + at.x * LatteArtStation.CUP, "right hand: the finger is right of the stream")
	t.near(mirrored.x - middle, middle - right.finger_for(at).x, 0.01, "the finger is mirrored")
	for id: String in ["Done", "NewPour", "Pen", "Guide"]:
		var a := _button(right, id).get_rect()
		var b := _button(left, id).get_rect()
		t.near(b.position.x, BASE.x - a.end.x, 0.01, "%s is on the other side" % id)
	_hold(left, at, 3.0)
	t.near(_surface(left).strokes[-1].to.x, at.x, 0.01, "the milk lands where the finger points")
	left.begin({})
	t.near(_button(left, "Done").position.x, _button(right, "Done").position.x, 0.01, "begin puts the buttons back")
	right.free()
	left.free()


func test_controls_are_large_and_apart(t: TestContext) -> void:
	for left_handed: bool in [false, true]:
		var station := _station(t, {"art": "tulip", "left_handed": left_handed})
		var cup := Rect2(LatteArtStation.CENTRE - Vector2.ONE * LatteArtStation.CUP * 1.13, Vector2.ONE * LatteArtStation.CUP * 2.26)
		var rects: Array[Rect2] = []
		for id: String in ["Done", "NewPour", "Pen", "Guide"]:
			var rect := _button(station, id).get_rect()
			t.check(rect.size.x >= 80 and rect.size.y >= 80, "%s is %s" % [id, rect.size])
			t.check(Rect2(Vector2.ZERO, BASE).encloses(rect), "%s is on the screen: %s" % [id, rect])
			t.check(not cup.intersects(rect), "%s is not over the cup: %s" % [id, rect])
			for other in rects:
				t.check(not other.intersects(rect), "%s does not touch another button" % id)
			rects.append(rect)
		station.free()


func test_same_seed_same_cup(t: TestContext) -> void:
	var station := _station(t, {"seed": 0})
	for cup_seed in 51:
		var id := PourPattern.IDS[cup_seed % 3]
		station.begin({"seed": cup_seed, "art": id})
		_surface(station).saved = _mask(id + "-good")
		_follow_guide(station, id)
		_button(station, "Done").pressed.emit()
		t.near(_results[cup_seed].quality, 1.0, 0.0001, "seed %d can be solved" % cup_seed)
	station.begin({"seed": 12})
	station.begin({"seed": 12})
	var seeds := _surface(station).seeds
	t.equal(seeds[-1], seeds[-2], "the same seed gives the same crema")
	t.check(seeds[1] != seeds[2], "another seed gives another crema")
	station.free()


func test_milk_colour(t: TestContext) -> void:
	var station := _station(t, {"milk": Content.milk("whole")})
	var whole: Color = station.foam_color()
	station.begin({"milk": Content.milk("oat")})
	t.check(station.foam_color().get_luminance() < whole.get_luminance(), "oat foam is a little darker")
	t.check(station.foam_color().get_luminance() > whole.get_luminance() - 0.15, "but still light")
	station.free()


# --- Fix round 1 ---

## A real button press in two parts, so that a finger can hold it.
func _press_button(button: Button, down: bool) -> void:
	if down:
		button.button_down.emit()
	else:
		button.pressed.emit()


func test_a_button_held_during_a_pour_does_nothing(t: TestContext) -> void:
	for id: String in ["NewPour", "Done", "Pen", "Guide"]:
		_results.clear()
		var station := _station(t, {"art": "heart"}, "heart-good")
		_hold(station, Vector2.ZERO, 4.0)
		var fill := station.fill()
		_press_button(_button(station, id), true)
		_lift(station)
		_press_button(_button(station, id), false)
		t.near(station.fill(), fill, 0.0001, id + ": the art stays")
		t.equal(_results.size(), 0, id + ": the step goes on")
		t.check(station.is_guide_on(), id + ": the guide stays")
		t.check("pen" not in _button(station, "Pen").text.replace("Use the pen", ""), id + ": still the jug")
		_press_button(_button(station, "Done"), true)
		_press_button(_button(station, "Done"), false)
		t.equal(_results.size(), 1, id + ": a new press of Done works")
		station.free()


func test_a_button_held_before_a_pour_does_nothing(t: TestContext) -> void:
	var station := _station(t, {"art": "heart"}, "heart-good")
	_hold(station, Vector2.ZERO, 4.0)
	_lift(station)
	var fill := station.fill()
	_press_button(_button(station, "NewPour"), true)
	_hold(station, Vector2.ZERO, 0.5)
	_lift(station)
	_press_button(_button(station, "NewPour"), false)
	t.check(station.fill() > fill, "a thumb that rested on New pour keeps the art")
	station.free()


func test_done_on_an_empty_cup_asks_first(t: TestContext) -> void:
	var station := _station(t, {"art": "heart"})
	_button(station, "Done").pressed.emit()
	t.equal(_results.size(), 0, "the first Done does not end the step")
	t.check("Done again" in station.message(), station.message())
	_hold(station, Vector2.ZERO, 0.2)
	_lift(station)
	_button(station, "Done").pressed.emit()
	t.equal(_results.size(), 0, "a pour takes the question back")
	_button(station, "Done").pressed.emit()
	t.equal(_results.size(), 1, "the second Done serves it: nothing blocks the player")
	station.free()


func test_the_pen_needs_foam(t: TestContext) -> void:
	var station := _station(t, {"art": "heart"})
	_button(station, "Pen").pressed.emit()
	t.check("first" in station.message(), station.message())
	_hold(station, Vector2.ZERO, 1.0)
	t.check(station.fill() > PourRules.FILL_START, "the jug still pours")
	station.free()


func test_first_press_lands_on_the_start(t: TestContext) -> void:
	for id in PourPattern.IDS:
		for left_handed: bool in [false, true]:
			var station := _station(t, {"art": id, "left_handed": left_handed})
			var start: Vector2 = PourGuide.WAYS[id][0]["from"]
			var ring := station.finger_for(start)
			var spot := station._stage.position + station._place(start)
			for press: Array in [["on the ring", ring], ["beside the ring", ring + Vector2(40, 30)], ["on the start in the cup", spot]]:
				station.begin({"art": id, "left_handed": left_handed})
				station.feed(_touch(true, press[1] as Vector2))
				_wait(station, 1.0)
				var milk := _surface(station).strokes[-1].to
				t.check(milk.distance_to(start) < 0.01, "%s, %s: the milk lands at %s" % [id, press[0], milk])
				station.feed(_drag(press[1] as Vector2 + Vector2(0, 0.5 * LatteArtStation.CUP)))
				_wait(station, 0.5)
				milk = _surface(station).strokes[-1].to
				t.check(milk.distance_to(start + Vector2(0, 0.5)) < 0.01, "%s, %s: the milk follows the finger, %s" % [id, press[0], milk])
				_lift(station)
			station.free()


func test_a_free_press_is_exact(t: TestContext) -> void:
	var station := _station(t)
	_hold(station, Vector2(0.1, 0.1), 0.5)
	t.near(_surface(station).strokes[-1].to.x, 0.1, 0.01, "no guide, no help")
	station.free()


func test_a_very_fast_stream_breaks(t: TestContext) -> void:
	var rules := _full_enough()
	rules.press(Vector2(-0.85, 0))
	for i in 30:
		rules.pour(Vector2(-0.85, 0), FRAME)
	var laid := 0
	for i in 60:
		var stroke := rules.pour(Vector2(0.85 * sin((i - 15) * FRAME * 4.0 * TAU), 0), FRAME)
		var step := stroke.from.distance_to(stroke.to) / stroke.steps
		laid += int(stroke.area > 0.0)
		t.check(stroke.area == 0.0 or 2.0 * sqrt(stroke.area / PI) > step, "the spots touch: %.3f wide, %.3f apart" % [2.0 * sqrt(stroke.area / PI), step])
	t.check(laid > 5 and laid < 55, "the stream breaks in the fast parts only: %d of 60 frames" % laid)


func test_a_fast_stream_lays_less(t: TestContext) -> void:
	var slow := _pour(_full_enough(), 2.0, func(s: float) -> Vector2: return Vector2(0.1 * sin(s * 0.5 * TAU), 0))
	var fast := _pour(_full_enough(), 2.0, func(s: float) -> Vector2: return Vector2(0.35 * sin(s * 1.6 * TAU), 0))
	var part := (fast["white"] as float) / (slow["white"] as float)
	t.check(part > 0.5 and part < 0.75, "a wiggle lays %.2f of the white of a still jug" % part)


func test_the_push_gets_weaker_in_a_long_hold(t: TestContext) -> void:
	var rules := _full_enough()
	var pushes: Array[float] = []
	rules.press(Vector2.ZERO)
	for i in 180:
		var stroke := rules.pour(Vector2.ZERO, FRAME)
		pushes.append(stroke.jet * stroke.steps / FRAME)
	t.near(pushes[40], 0.5, 0.02, "a new spot pushes the last one away")
	t.near(pushes[-1], 0.24, 0.02, "a long hold makes a round spot")


func test_the_jug_stays_up_in_the_turn(t: TestContext) -> void:
	var rules := _full_enough()
	var turn := func(s: float) -> Vector2:
		return Vector2(0, -2.0 * s if s < 0.3 else (-0.6 if s < 0.42 else minf(0.85, -0.6 + 2.0 * (s - 0.42))))
	rules.press(Vector2.ZERO)
	rules.fill = 0.6
	var lowest := 1.0
	for i in 60:
		rules.pour(turn.call((i + 1) * FRAME) as Vector2, FRAME)
		if i > 18 and i < 45:
			lowest = minf(lowest, rules.lift)
	t.check(lowest > 0.9, "lift in the turn from back to forward: %.2f" % lowest)


func test_a_release_stops_the_milk(t: TestContext) -> void:
	var rules := _full_enough()
	_pour(rules, 1.0, func(_s: float) -> Vector2: return Vector2.ZERO)
	t.equal([rules.flow, rules.white], [0.0, 0.0], "flow and white after the release")


func test_new_pour_gives_the_jug_back(t: TestContext) -> void:
	var station := _station(t, {}, "heart-good")
	_follow_guide(station, "heart")
	_button(station, "Pen").pressed.emit()
	t.equal(_button(station, "Pen").text, "Use the jug", "the pen is on")
	_button(station, "NewPour").pressed.emit()
	t.equal(_button(station, "Pen").text, "Use the pen", "New pour puts the pen away")
	_hold(station, Vector2.ZERO, 1.0)
	t.check(station.fill() > PourRules.FILL_START, "and the jug pours")
	station.free()


func test_the_guide_hides_after_success(t: TestContext) -> void:
	var station := _station(t, {"art": "heart"}, "none-line")
	var layer := station.get_node("%GuideLayer") as Control
	t.check(layer.visible, "the guide shows at the start")
	_follow_guide(station, "heart")
	t.check(layer.visible, "it stays when there is no pattern")
	_surface(station).saved = _mask("heart-good")
	_button(station, "NewPour").pressed.emit()
	_follow_guide(station, "heart")
	t.check(not layer.visible, "it hides when the pattern is there")
	station.free()


## Each failure has its own next step.
func test_a_failure_says_why(t: TestContext) -> void:
	var still := func(station: LatteArtStation) -> void:
		_hold(station, Vector2.ZERO, 6.0)
		_lift(station)
	var cut := func(station: LatteArtStation, from: float) -> void:
		_hold(station, Vector2.ZERO, 6.0)
		for i in 60:
			station.feed(_drag(station.finger_for(Vector2(0, minf(0.85, from + i / 60.0 * 2.0)))))
			station.advance(FRAME)
		_lift(station)
	var cases: Array[Array] = [
		["heart", "none-circle", still, "Pull back behind the white"],
		["heart", "none-circle", cut.bind(0.0), "Push forward again"],
		["heart", "wrong-thin-heart", cut.bind(-0.6), "little white"],
		["tulip", "none-circle", still, "start again behind"],
		["tulip", "none-circle", cut.bind(-0.6), "lift your finger between"],
		["rosetta", "none-circle", still, "wiggle"],
		["", "none-circle", still, "your own"],
	]
	var texts := {}
	for case in cases:
		var station := _station(t, {"art": case[0]}, case[1] as String)
		(case[2] as Callable).call(station)
		t.check(case[3] as String in station.message(), "%s, %s: %s" % [case[0], case[1], station.message()])
		t.check(station.message().length() <= 95, "it fits on one line: " + station.message())
		texts[station.message()] = true
		station.free()
	t.check(texts.size() >= 6, "%d different texts" % texts.size())


func test_art_beside_the_middle(t: TestContext) -> void:
	var mask := PackedByteArray()
	mask.resize(64 * 64)
	for y in 64:
		for x in 64:
			mask[y * 64 + x] = 255 if Vector2(x, y).distance_to(Vector2(50, 32)) < 12.0 else 0
	for id in PourPattern.IDS:
		t.equal(PourPattern.read(mask, _typical(id), id).fault(id), &"off_centre", id)
	var heart := _mask("heart-good")
	var aside := heart.duplicate()
	for i in aside.size():
		aside[i] = heart[i - 14] if i % 64 >= 14 else 0
	var read := PourPattern.read(aside, _typical("heart"), "heart")
	t.equal([read.pattern, read.fault("heart")], ["", &"off_centre"], "a heart at the side")


func test_each_fault_has_a_text(t: TestContext) -> void:
	# Each part of a likeness is a fault too.
	for id in PourPattern.IDS:
		for layers: int in [1, 3]:
			for turns: int in [0, 14]:
				var parts := PourPattern.read(_mask(id + "-good"), _record(layers, turns, 0.8), id)._parts(id)
				for fault in parts:
					t.check(LatteArtStation.CAUSES.has(fault) or fault == &"no_cut", "a text for %s" % fault)


func test_the_ring_moves_to_the_next_stop(t: TestContext) -> void:
	var station := _station(t, {"art": "tulip"}, "none-circle")
	for stop: Vector2 in [Vector2(0, 0.15), Vector2(0, -0.15), Vector2(0, -0.45), Vector2(0, -0.78)]:
		t.equal(station._stop(), stop, "the next stop")
		_hold(station, stop, 3.5 if stop.y > 0.0 else 1.0)
		t.check(not station._stop().is_finite(), "no ring under a finger")
		_lift(station)
	station.free()


func test_a_tiny_heart_needs_more_milk(t: TestContext) -> void:
	var small := Image.create_from_data(64, 64, false, Image.FORMAT_L8, _mask("heart-good"))
	small.resize(24, 24)
	var image := Image.create_empty(64, 64, false, Image.FORMAT_L8)
	image.blit_rect(small, Rect2i(0, 0, 24, 24), Vector2i(20, 20))
	var read := PourPattern.read(image.get_data(), _typical("heart"), "heart")
	t.equal([read.pattern, read.fault("heart")], ["", &"thin"], "a heart of a few drops")


# --- Fix round 2 ---

## A pour with one fault, and the same pour in which only the named cause is repaired. The second
## one must be the pattern, else the text sent the player the wrong way.
func test_the_named_cause_is_true(t: TestContext) -> void:
	var pairs := _json("causes.json")
	var seen := {}
	for name: String in pairs:
		var pair := pairs[name] as Dictionary
		var art := pair["art"] as String
		var before := PourPattern.read(_mask(name + "-before"), _saved_record(pair["before"] as Dictionary), art)
		var after := PourPattern.read(_mask(name + "-after"), _saved_record(pair["after"] as Dictionary), art)
		t.check(before.pattern != art and before.quality < 0.5, "%s: the faulty pour gets '%s' %.2f" % [name, before.pattern, before.quality])
		t.equal(String(before.fault(art)), pair["cause"], name + ": the cause")
		t.equal(after.pattern, art, name + ": repaired")
		t.check(after.quality >= 0.75, "%s: repaired, quality %.2f" % [name, after.quality])
		seen[pair["cause"]] = true
	for cause in LatteArtStation.CAUSES:
		# The pen has its own test.
		t.check(seen.has(String(cause)) or cause == &"scribble", "a pour for the cause %s" % cause)


## The same with a record alone: the picture is good, and one number of the record is not.
func test_a_repaired_record_gets_better(t: TestContext) -> void:
	for id in PourPattern.IDS:
		for case: Array in [["cut", 0.0, &"no_cut"], ["trail", 0.4, &"slow_cut"], ["ahead", 0.4, &"wrong_way"], ["pen", 20, &"scribble"]]:
			var pour := _typical(id)
			pour.set(case[0] as String, case[1])
			if case[2] in [&"slow_cut", &"wrong_way"]:
				pour.astray = 0.4
			var read := PourPattern.read(_mask(id + "-good"), pour, id)
			# A clear heart keeps its name, however it was poured.
			if id == "heart" and pour.astray > 0.0:
				continue
			t.equal([read.pattern, read.fault(id)], ["", case[2]], "%s, %s" % [id, case[0]])
			t.equal(PourPattern.read(_mask(id + "-good"), _typical(id), id).pattern, id, id + ", repaired")


## A finger that waits on the last stop of the guide lays no drop in the dent.
func test_a_wait_on_the_last_stop_lays_no_white(t: TestContext) -> void:
	for id in PourPattern.IDS:
		var station := _station(t, {"art": id}, "none-circle")
		var stops := PourGuide.WAYS[id].filter(func(step: Dictionary) -> bool: return step.has("name"))
		var record: PourRecord = station._rules.record
		_hold(station, stops[0]["from"] as Vector2, 5.0)
		_lift(station)
		record.layers = maxi(record.layers, stops.size() - 1)
		record.wiggles = 14
		var white := record.white
		_hold(station, stops[-1]["from"] as Vector2, 1.5)
		t.near(record.white, white, 0.0001, id + ": no white while the finger waits")
		t.equal(station.message(), LatteArtStation.CUT_NOW, id + ": what to do")
		for i in 60:
			station.feed(_drag(station.finger_for(Vector2(0, minf(0.85, -0.7 + i / 60.0 * 2.0)))))
			station.advance(FRAME)
		_lift(station)
		t.check(record.cut > 0.6, "%s: the cut is %.2f" % [id, record.cut])
		t.near(record.white, white, 0.01, id + ": and none in the cut")
		station.free()


## A wiggle makes leaves only on the way back, and a lift does not end the rosetta.
func test_leaves_need_a_move_back(t: TestContext) -> void:
	var shake := func(s: float) -> Vector2: return Vector2(0.18 * sin(s * 2.2 * TAU), 0)
	var rules := _full_enough()
	_pour(rules, 3.0, shake)
	t.check(rules.record.wiggles > 8, "%d wiggles" % rules.record.wiggles)
	t.equal(rules.record.turns, 0, "leaves of a spot that shakes")
	rules = _full_enough()
	for part in 3:
		_pour(rules, 1.4, func(s: float) -> Vector2: return Vector2(0.3 * sin(s * 1.9 * TAU), 0.1 - 0.25 * part - 0.17 * s))
	t.check(rules.record.turns >= 7, "a rosetta in three presses has %d turns" % rules.record.turns)


## Straight pieces: a few clean strokes are art, a scribble is not.
func test_the_pen_counts_its_strokes(t: TestContext) -> void:
	var rules := _full_enough()
	for i in 3:
		rules.press(Vector2(-0.3 + 0.3 * i, -0.6))
		for k in 60:
			rules.etch(Vector2(-0.3 + 0.3 * i, -0.6 + k / 50.0), FRAME)
	t.equal(rules.record.pen, 3, "three strokes")
	rules = _full_enough()
	rules.press(Vector2(-0.5, -0.5))
	for i in 12:
		for k in 18:
			rules.etch(Vector2(0.5 if i % 2 == 0 else -0.5, -0.5 + i * 0.09), FRAME)
	t.check(rules.record.pen >= 10, "a zigzag of 12 strokes counts %d" % rules.record.pen)


func test_a_scribble_with_the_pen_breaks_the_art(t: TestContext) -> void:
	for id in PourPattern.IDS:
		var station := _station(t, {"art": id}, id + "-good")
		_follow_guide(station, id)
		_button(station, "Pen").pressed.emit()
		_hold(station, Vector2(0, -0.6), 0.1)
		station.feed(_drag(station.finger_for(Vector2(0, 0.6))))
		_wait(station, 0.4)
		_lift(station)
		t.check("Still a " + id in station.message(), "one stroke: " + station.message())
		_hold(station, Vector2(-0.5, -0.5), 0.1)
		for i in 28:
			station.feed(_drag(station.finger_for(Vector2(0.5 if i % 2 == 0 else -0.5, -0.5 + i * 0.04))))
			_wait(station, 0.3)
		_lift(station)
		t.check("broke the " + id in station.message(), "a scribble: " + station.message())
		station.free()


## "That looks like a heart" is not enough: the wanted pattern needs its next step too.
func test_a_wrong_name_tells_the_cause(t: TestContext) -> void:
	var station := _station(t, {"art": "tulip"}, "heart-good")
	_follow_guide(station, "heart")
	t.check("heart" in station.message() and "lift your finger between the spots" in station.message(), station.message())
	station.free()


## A rosetta that stops after a few leaves can go on, also with the ring.
func test_a_short_wiggle_goes_on(t: TestContext) -> void:
	var station := _station(t, {"art": "rosetta"}, "none-circle")
	_hold(station, Vector2(0, 0.1), 3.0)
	for i in 60:
		station.feed(_drag(station.finger_for(Vector2(0.38 * sin(i / 60.0 * 1.9 * TAU), 0.1 - 0.1 * i / 60.0))))
		station.advance(FRAME)
	_lift(station)
	t.check("Go on" in station.message() and "new pour" not in station.message(), station.message())
	t.near(station._stop().y, 0.0, 0.05, "the ring waits where the leaves end")
	station.free()


func test_too_little_for_a_heart(t: TestContext) -> void:
	var station := _station(t, {"art": "heart"}, "none-small-circle")
	_hold(station, Vector2.ZERO, 3.0)
	_lift(station)
	t.check("little white" in station.message(), station.message())
	t.equal(station._stop(), Vector2.ZERO, "the ring stays on the start")
	station.free()


## Without the guide, the dot of the stop still invites a press: then the milk is under the finger.
func test_a_press_on_the_dot_without_the_guide(t: TestContext) -> void:
	for art: String in ["", "heart"]:
		var station := _station(t, {"art": art})
		if art != "":
			_button(station, "Guide").pressed.emit()
		var under := func(at: Vector2) -> Vector2: return station._stage.position + LatteArtStation.CENTRE + at * LatteArtStation.CUP
		for at: Vector2 in [Vector2(0.1, 0.05), Vector2(-0.1, -0.7)]:
			station.feed(_touch(true, under.call(at) as Vector2))
			_wait(station, 4.0 if at.y > 0.0 else 0.5)
			t.check(_surface(station).strokes[-1].to.distance_to(at) < 0.01, "'%s': the milk lands at %s, the finger is at %s" % [art, _surface(station).strokes[-1].to, at])
			_lift(station)
		_button(station, "NewPour").pressed.emit()
		_hold(station, Vector2(0.4, 0.0), 0.5)
		t.near(_surface(station).strokes[-1].to.x, 0.4, 0.01, "a new pour holds the jug beside the stream again")
		station.free()


## The round buttons of the counter cover both ends of the top lines.
func test_lines_fit_between_the_corner_buttons(t: TestContext) -> void:
	var station := _station(t)
	var lines: Dictionary[String, Array] = {"Instruction": LatteArtStation.INSTRUCTIONS.values(), "Message": [LatteArtStation.CUT_NOW]}
	lines["Message"] += LatteArtStation.TECHNIQUES.values() + LatteArtStation.NEXT.values()
	for cause: Array in LatteArtStation.CAUSES.values():
		lines["Message"].append(LatteArtStation.RESTART % cause)
		lines["Message"].append(LatteArtStation.WRONG % ["rosetta", "tulip", cause[1]])
	for id in lines:
		var label := station.get_node("%" + id) as Label
		t.check(label.position.x >= 90.0 and label.position.x + label.size.x <= 1190.0, "%s: %s" % [id, label.get_rect()])
		for line: String in lines[id]:
			var width := label.get_theme_font("font").get_string_size(line, HORIZONTAL_ALIGNMENT_LEFT, -1, label.get_theme_font_size("font_size")).x
			t.check(width <= 1100.0, "%d units: %s" % [width, line])
	t.check((station.get_node("%Instruction") as Label).position.y >= 14.0, "as low as in the other stations")
	station.free()


## No picture, record, wish or tolerance is without a line.
func test_there_is_always_a_line(t: TestContext) -> void:
	var station := _station(t, {"art": "heart"})
	_hold(station, Vector2.ZERO, 3.0)
	_lift(station)
	var records := _json("records.json")
	for fixture: String in records:
		for cut: float in [0.0, 0.15, 0.25, 0.8]:
			var pour := _saved_record(records[fixture] as Dictionary)
			pour.cut = cut
			for art in PourPattern.IDS + ([""] as Array[String]):
				station._art = art
				station._seen = PourPattern.read(_mask(fixture), pour, art, 1.5)
				t.check(station.message() != "", "%s, cut %.2f, '%s' wanted" % [fixture, cut, art])
	station.free()


## Two causes that look alike in one number, and differ in another one.
func test_causes_that_look_alike(t: TestContext) -> void:
	var pour := _typical("tulip")
	pour.ahead = 0.4
	pour.astray = 0.4
	var read := PourPattern.read(_mask("tulip-good"), pour, "tulip")
	t.equal(read.fault("tulip"), &"wrong_way", "spots to the front")
	pour.lean = -0.3
	t.equal(read.fault("tulip"), &"crooked", "a cut to the side lays white in front too")
	pour = _typical("heart")
	read = PourPattern.read(_mask("heart-good"), pour, "heart")
	read._mast = 0.2
	t.equal(read.fault("heart"), &"no_pull_back", "a hump of the same white")
	pour.layers = 2
	t.equal(read.fault("heart"), &"drop", "a hump of a second press")


# --- The painted look ---

## Section 7 of docs/art-direction.md: the header and the corners are free, the main button is at the lower right.
func test_the_layout_of_every_station(t: TestContext) -> void:
	var station := _station(t, {"art": "heart"})
	var instruction := station.get_node("%Instruction") as Label
	t.equal(instruction.position, Vector2(90, 34), "the place of the instruction")
	t.equal(instruction.get_theme_font_size("font_size"), 28, "the size of the instruction")
	t.check((station.get_node("%Message") as Label).position.y >= 70.0, "the second line is under it")
	t.equal(_button(station, "Done").get_rect().end, Vector2(1240, 684), "the corner of the main button")
	for id: String in ["Done", "NewPour", "Pen", "Guide"]:
		t.check(_button(station, id).position.y >= 80.0, "%s is under the corner buttons" % id)
	station.free()


## The fill bar shows the numbers of the rules, for both hands.
func test_the_bar_shows_the_rules(t: TestContext) -> void:
	for left_handed: bool in [false, true]:
		var station := _station(t, {"left_handed": left_handed})
		var bar := station.bar()
		t.near(station.bar_y(PourRules.FLOAT_FILL.y), bar.end.y - bar.size.y * PourRules.FLOAT_FILL.y, 0.01, "the mark")
		t.near(station.bar_y(1.0), bar.position.y, 0.01, "a full cup")
		for id: String in ["Done", "NewPour", "Pen", "Guide"]:
			t.check(not bar.grow(18).intersects(_button(station, id).get_rect()), "%s does not cover the bar, left-handed %s" % [id, left_handed])
		t.check(absf(bar.get_center().x - LatteArtStation.CENTRE.x) > LatteArtStation.CUP * 1.13 + 28.0, "the bar is beside the cup")
		station.free()


## run_tests.gd fails on an engine error, so this only has to draw: all tools, for both hands.
func test_a_missing_picture_gives_no_error(t: TestContext) -> void:
	for left_handed: bool in [false, true]:
		var station := _station(t, {"art": "heart", "left_handed": left_handed})
		t.check(station.pictures.size() >= 4, "%d pictures" % station.pictures.size())
		for id: StringName in station.pictures:
			t.check(station.pictures[id] != null, "%s was baked" % id)
			station.pictures[id] = null
		await t.tree.process_frame
		station._is_pen = true
		station._refresh()
		await t.tree.process_frame
		t.check(station.is_running(), "it still runs")
		station.free()


## At the mark on the bar the foam stays on top, and just under it not yet.
func test_the_mark_on_the_bar_is_where_the_foam_floats(t: TestContext) -> void:
	var station := _station(t)
	for row: Array in [[0.0, true], [-0.01, false]]:
		station._rules.fill = PourRules.FLOAT_FILL.y + (row[0] as float)
		t.equal(station._rules.floats() >= 1.0, row[1], "fill %.2f" % station.fill())
		t.equal(is_equal_approx(station.bar_y(station.fill()), station.foam_mark_y()), row[1], "the mark")
	station.free()


func test_calm_motion_stops_the_hints(t: TestContext) -> void:
	for calm: bool in [false, true]:
		Art.set_calm(t.tree, calm)
		var station := _station(t, {"art": "heart"})
		var ring := PourGuide.ring_beat(station._clock)
		var swell := station.mark_swell()
		station.advance(0.1)
		t.equal(PourGuide.ring_beat(station._clock) == ring, calm, "the ring, calm %s" % calm)
		t.equal(station.mark_swell() == swell, calm, "the mark, calm %s" % calm)
		station.free()
	Art.set_calm(t.tree, false)


# --- The ring, slow wiggles and short spots ---

## The ring and its waves stay away from both lines of text, for each stop that a pattern can have, and
## a press on it still pours exactly on the stop.
func test_the_ring_never_covers_the_text(t: TestContext) -> void:
	for size: Vector2 in [BASE, PHONE]:
		for left_handed: bool in [false, true]:
			for id in PourPattern.IDS:
				var stops: Array[Vector2] = []
				for step: Dictionary in PourGuide.WAYS[id]:
					if step.has("name"):
						stops.append(step["from"])
				if id == "rosetta":
					# The ring waits where the leaves end.
					stops += [Vector2(0, -0.2), Vector2(0, -0.5), Vector2(0, -0.6)] as Array[Vector2]
				var station := _station(t, {"art": id, "left_handed": left_handed}, "none-circle", false, size)
				await t.tree.process_frame
				for stop in stops:
					var where := "%s, stop %s, left-handed %s, %s" % [id, stop, left_handed, size]
					var ring := Rect2(station.ring_at(stop), Vector2.ZERO).grow(PourGuide.RING)
					t.check(Rect2(Vector2.ZERO, BASE).encloses(ring), "%s: on the stage" % where)
					for line: String in ["Instruction", "Message"]:
						var text := (station.get_node("%" + line) as Label).get_rect()
						t.check(not ring.intersects(text), "%s: the ring %s is on the %s %s" % [where, ring, line, text])
					for button: String in ["Done", "NewPour", "Pen", "Guide"]:
						t.check(not ring.intersects(_button(station, button).get_rect()), "%s: the ring is on %s" % [where, button])
					var is_last: bool = stop == PourGuide.last_stop(id)
					for beside: Vector2 in [Vector2.ZERO, Vector2(30, 25)]:
						station.begin({"art": id, "left_handed": left_handed})
						if stop != stops[0]:
							station._rules.fill = 0.7
							station._rules.record.layers = stops.find(stop) if id == "tulip" else 1
							station._rules.record.wiggles = 14 if is_last else 0
							station._rules.record.white = 1.0
							station._rules.record.back = stop.y
						t.equal(station._stop(), stop, where + ": the ring waits there")
						var finger := station._stage.position + station.ring_at(stop) + beside
						station.feed(_touch(true, finger))
						_wait(station, 0.5)
						t.check(_surface(station).strokes[-1].to.distance_to(stop) < 0.01, "%s: the milk lands at %s" % [where, _surface(station).strokes[-1].to])
						t.equal(station.message() == LatteArtStation.CUT_NOW, is_last, where + ": only the last stop cuts")
						var push := Vector2(0, 0.85 - stop.y)
						station.feed(_drag(finger + push * LatteArtStation.CUP))
						_wait(station, 0.6)
						t.check(finger.y + push.y * LatteArtStation.CUP < BASE.y - 40.0, where + ": the finger has room for the push")
						t.check(_surface(station).strokes[-1].to.distance_to(stop + push) < 0.02, where + ": the milk follows the finger")
						_lift(station)
				station.free()


## The words "push forward fast" show while the jug waits at the back edge.
func test_the_jug_never_covers_the_text(t: TestContext) -> void:
	for left_handed: bool in [false, true]:
		for id in PourPattern.IDS:
			var station := _station(t, {"art": id, "left_handed": left_handed}, "none-circle")
			station._rules.fill = 0.7
			var side := -1.0 if left_handed else 1.0
			for y: float in [0.8, 0.2, -0.3, -0.6, -0.78, -0.82, -0.9]:
				_hold(station, Vector2(0, y), 0.4)
				for lift: float in [0.0, 0.5, 1.0]:
					station._rules.lift = lift
					var top := station._spout().y + station.jug_arm().y - LatteArtStation.JUG_RADIUS * (1.0 + 0.1 * lift)
					t.check(top >= (station.get_node("%Message") as Label).get_rect().end.y - 0.01, "%s, at %.2f, lift %.1f: the top of the jug is at %.0f" % [id, y, lift, top])
					t.near(station.jug_arm().length(), 100.0 * (1.0 + 0.1 * lift), 0.01, "the jug keeps its size")
					t.check(station.jug_arm().x * side > 0.0, "it stays on the side of the hand")
				_lift(station)
			station.free()


## The waves of the ring are never wider than the space that ring_at() keeps free.
func test_the_ring_keeps_its_size(t: TestContext) -> void:
	for i in 100:
		t.check(PourGuide.ring_radius(PourGuide.ring_beat(i * 0.017)) + 4.5 <= PourGuide.RING, "the wave at %.2f s" % (i * 0.017))


## Seconds between the turns: the pace of a wiggle does not depend on how long it is.
func test_the_record_knows_the_pace(t: TestContext) -> void:
	for speed: float in [0.6, 0.8, 1.2, 1.9]:
		for seconds: float in [3.0, 5.0]:
			var rules := _full_enough()
			# A still spot between two wiggles does not make them slow.
			for i in 2:
				_pour(rules, seconds, func(s: float) -> Vector2: return Vector2(0.35 * sin(s * speed * TAU), -0.1 * s))
				rules.fill = 0.6
				_pour(rules, 2.0, func(_s: float) -> Vector2: return Vector2.ZERO)
			t.near(rules.record.pace, 0.5 / speed, 0.08, "%.1f per second for %.0f s" % [speed, seconds])
	var still := _full_enough()
	_pour(still, 3.0, func(_s: float) -> Vector2: return Vector2.ZERO)
	t.equal(still.record.pace, 0.0, "a still jug has no pace")


## A spot counts from about 0.75 s, and a try from the first white. A drip of the press that cuts is no try.
func test_the_record_counts_the_tries(t: TestContext) -> void:
	for case: Array in [[0.25, 3, 1], [0.5, 3, 1], [0.65, 3, 1], [0.9, 3, 3]]:
		var rules := _full_enough()
		for i in 3:
			_pour(rules, 1.5 if i == 0 else case[0] as float, func(_s: float) -> Vector2: return Vector2(0, 0.15 - 0.3 * i))
		_pour(rules, 1.0, func(s: float) -> Vector2: return Vector2(0, minf(0.85, -0.78 + 2.4 * maxf(0.0, s - 0.2))))
		t.equal([rules.record.tries, rules.record.spots], [case[1], case[2]], "spots of %.2f s" % case[0])


## The numbers of the record decide between causes that look the same in the picture.
func test_slow_and_short_are_named(t: TestContext) -> void:
	var saved := _json("causes.json")
	for case: Array in [
		["cause-slow-wiggle-full-rosetta", "pace", 0.27, &"too_much"], ["cause-slow-wiggle-rosetta", "pace", 0.27, &"too_much"],
		["cause-short-spots-tulip", "spots", 3, &"no_lines"], ["cause-tiny-spots-tulip", "tries", 1, &"one_layer"],
		["cause-tiny-spots-tulip", "tries", 2, &"few_spots"],
	]:
		var pair := saved[case[0]] as Dictionary
		var record := _saved_record(pair["before"] as Dictionary)
		var art: String = pair["art"]
		t.equal(String(PourPattern.read(_mask(case[0] as String + "-before"), record, art).fault(art)), pair["cause"], case[0] as String)
		record.set(case[1] as String, case[2])
		t.equal(PourPattern.read(_mask(case[0] as String + "-before"), record, art).fault(art), case[3], "%s with %s %s" % case.slice(0, 3))
