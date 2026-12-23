extends RefCounted
## The build station: pour the layers in the correct order, each one up to its mark.

const SCENE := "res://scenes/stations/build.tscn"
const STEP := 1.0 / 60.0
## The wall behind the empty glass, as liquid.gdshader shows it.
const EMPTY_GLASS := Color("dad0be")

var _results: Array[StepResult] = []


func _station(t: TestContext, params: Dictionary = {}, assist := false) -> BuildStation:
	var station := (load(SCENE) as PackedScene).instantiate() as BuildStation
	station.assist = assist
	station.finished.connect(func(result: StepResult) -> void: _results.append(result))
	t.tree.root.add_child(station)
	station.set_process(false)
	station.begin(params)
	return station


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


func _pour_spot(station: BuildStation) -> Vector2:
	return station._stage.position + BuildStation.POUR_ZONE.get_center()


func _pick(station: BuildStation, liquid: StringName) -> void:
	var at := station._stage.position + station.jug_rect(liquid).get_center()
	station.feed(_touch(true, at))
	station.feed(_touch(false, at))


## Holds until the top layer reaches `share` of its mark, then lets go.
func _pour(station: BuildStation, liquid: StringName, share := 1.0) -> void:
	_pick(station, liquid)
	station.feed(_touch(true, _pour_spot(station)))
	for frame in 1200:
		station.advance(STEP)
		if station.rules.level() >= station.rules.mark_level(share):
			break
	station.feed(_touch(false, _pour_spot(station)))
	for frame in 30:
		station.advance(STEP)


func _press(station: BuildStation, button: String) -> void:
	(station.get_node("%" + button) as Button).pressed.emit()


## Presses Done, and Continue when the station shows a mistake.
func _serve(station: BuildStation) -> void:
	_press(station, "Done")
	if station.is_running():
		station.advance(BuildStation.READ_SECONDS + STEP)
		_press(station, "Done")


func _drink(id: String) -> Dictionary:
	return {"drink": Content.drink(id)}


func test_perfect_play(t: TestContext) -> void:
	for id: String in ["americano", "iced_latte"]:
		var station := _station(t, _drink(id))
		for liquid in Content.drink(id).layers:
			_pour(station, liquid)
		t.equal(_results.size(), 0, "%s: a release does not finish the step" % id)
		_serve(station)
		var result: StepResult = _results.pop_back()
		t.near(result.quality, 1.0, 0.0001, "%s quality" % id)
		t.equal(result.values, {"layers_correct": 2, "layers_total": 2}, "%s values" % id)
		for key: String in result.values:
			t.equal(typeof(result.values[key]), TYPE_INT, "%s is an int" % key)
		station.free()


func test_poor_play(t: TestContext) -> void:
	for row: Array in [
		[[&"espresso", &"milk"], 1.0, 0, 0.0, "wrong order"],
		[[&"milk"], 1.0, 1, 0.0, "one layer is missing"],
		[[&"milk", &"espresso", &"water"], 1.0, 2, 0.0, "one layer too many"],
		[[&"water", &"espresso"], 1.0, 1, 0.0, "a wrong first layer"],
		[[&"milk", &"espresso"], 0.5, 0, 0.0, "far under the marks"],
		[[&"milk", &"espresso"], 1.5, 0, 0.0, "far over the marks"],
	]:
		var station := _station(t)
		for liquid: StringName in row[0]:
			_pour(station, liquid, row[1] as float)
		_serve(station)
		var result: StepResult = _results.pop_back()
		t.equal(result.values, {"layers_correct": row[2], "layers_total": 2}, "%s: values" % row[4])
		t.near(result.quality, row[3] as float, 0.05, "%s: quality" % row[4])
		station.free()


func test_quality_is_the_worst_layer(t: TestContext) -> void:
	var station := _station(t)
	_pour(station, &"milk")
	_pour(station, &"espresso")
	station.rules.layers[1].amount = station.rules.amount_of(&"espresso") - BuildRules.MARK_WINDOW * 2.0
	_serve(station)
	t.near(_results[0].quality, 0.5, 0.05, "a perfect layer does not hide a poor one")
	t.equal(_results[0].values["layers_correct"], 1, "layers_correct")
	station.free()


func test_a_wrong_drink_never_gets_three_stars(t: TestContext) -> void:
	for id: String in ["americano", "iced_latte"]:
		var wanted := Content.drink(id).layers
		var stranger := &"milk" if id == "americano" else &"water"
		for poured: Array in [
			[stranger, wanted[1]], [wanted[0], stranger], [wanted[1], wanted[0]],
			[wanted[0]], [wanted[1]], [wanted[0], wanted[1], stranger], [stranger, wanted[0], wanted[1]], wanted,
		]:
			var station := _station(t, _drink(id))
			for liquid: StringName in poured:
				_pour(station, liquid)
			_serve(station)
			var cup := Cup.new(id, "house")
			for step in Content.drink(id).steps:
				cup.record(step, StepResult.new(1.0))
			cup.record(&"build", _results.pop_back() as StepResult)
			t.equal(Taste.score(cup).stars == 3, poured == Array(wanted), "%s with %s: %d stars" % [id, poured, Taste.score(cup).stars])
			station.free()


func test_tolerance_scale(t: TestContext) -> void:
	for scale_and_correct: Array in [[1.0, 0], [2.0, 2]]:
		var station := _station(t)
		station.tolerance_scale = scale_and_correct[0]
		for liquid: StringName in [&"milk", &"espresso"]:
			_pour(station, liquid)
			station.rules.layers[-1].amount = station.rules.amount_of(liquid) + BuildRules.MARK_WINDOW * 1.5
		_serve(station)
		var result: StepResult = _results.pop_back()
		t.equal(result.values["layers_correct"], scale_and_correct[1], "correct layers at scale %s" % scale_and_correct[0])
		t.near(result.quality, 0.75 if scale_and_correct[1] == 0 else 1.0, 0.0001, "quality at scale %s" % scale_and_correct[0])
		station.free()


## Before Done the words are only what the eye sees, the same for a right and a wrong glass.
func test_words_while_pouring(t: TestContext) -> void:
	for row: Array in [
		[[&"milk"], 1.0, "Filled to the mark."],
		[[&"milk"], 0.5, ""],
		[[&"milk"], 1.5, "That is over the mark. You can empty the glass and start again."],
		[[&"milk", &"espresso"], 1.0, "The coffee floats on the milk. Filled to the mark."],
		[[&"water", &"espresso"], 1.0, "The coffee floats on the water. Filled to the mark."],
		[[&"espresso", &"milk"], 1.0, "The milk falls through the coffee and they mix. Filled to the mark."],
		[[&"espresso", &"water"], 1.0, "The water falls through the coffee and they mix. Filled to the mark."],
		[[&"water", &"milk"], 1.0, "The milk and the water mix. Filled to the mark."],
		[[&"milk", &"water"], 1.0, "The milk and the water mix. Filled to the mark."],
	]:
		for id: String in ["americano", "iced_latte"]:
			var station := _station(t, _drink(id))
			for liquid: StringName in row[0]:
				_pour(station, liquid, row[1] as float)
			t.equal(station._message.text, row[2], "%s: %s" % [id, row[0]])
			station.free()


func test_done_names_the_mistake(t: TestContext) -> void:
	for row: Array in [
		["iced_latte", [&"water", &"espresso"], 1.0, "There is water where milk should be."],
		["americano", [&"milk", &"espresso"], 1.0, "There is milk where water should be."],
		["iced_latte", [&"espresso", &"milk"], 1.0, "There is espresso where milk should be."],
		["iced_latte", [&"milk"], 1.0, "The espresso is missing."],
		["iced_latte", [&"milk", &"espresso", &"water"], 1.0, "The water does not belong in this drink."],
		["iced_latte", [&"milk", &"espresso", &"milk"], 1.0, "There is too much milk in this drink."],
		["iced_latte", [&"milk", &"espresso", &"water", &"espresso"], 1.0, "The water does not belong in this drink."],
		["americano", [&"espresso", &"water"], 1.0, "There is espresso where water should be."],
		["iced_latte", [&"milk", &"espresso"], 0.5, "The milk stops under its mark."],
		["iced_latte", [&"milk", &"espresso"], 1.5, "The milk goes over its mark."],
	]:
		var station := _station(t, _drink(row[0] as String))
		for liquid: StringName in row[1]:
			_pour(station, liquid, row[2] as float)
		t.check(not (row[3] as String) in station._hint.text, "%s: no answer before Done" % [row[1]])
		_press(station, "Done")
		t.check(station.is_running(), "%s: the station waits for the reader" % [row[1]])
		t.check((row[3] as String) in station._hint.text, "%s: '%s'" % [row[1], station._hint.text])
		t.equal(station._hint.get_line_count(), 2, "one line for the drink, one for the mistake: '%s'" % station._hint.text)
		var button := station.get_node("%Done") as Button
		t.equal(button.text, "Continue", "the button")
		t.check(button.disabled, "a double tap does not skip the words")
		station.advance(BuildStation.READ_SECONDS - 0.1)
		t.check(button.disabled, "and the lock lasts")
		t.check(not (station.get_node("%Empty") as Button).visible, "the result is fixed")
		var level := station.rules.level()
		_pick(station, &"espresso")
		station.feed(_touch(true, _pour_spot(station)))
		station.advance(1.0)
		station.feed(_touch(false, _pour_spot(station)))
		t.equal(station.rules.level(), level, "nothing pours after Done")
		t.check(not button.disabled, "Continue opens after a moment")
		button.pressed.emit()
		t.equal(_results.size(), 1, "Continue finishes")
		_results.clear()
		station.begin({})
		t.equal(button.text, "Done", "a new begin starts clean")
		_pour(station, &"milk")
		t.check(station.rules.level() > 0.0, "and pours")
		station.free()


func test_a_small_error_finishes_with_one_press(t: TestContext) -> void:
	for row: Array in [[0.001, true], [0.014, true], [0.016, false]]:
		var station := _station(t)
		_pour(station, &"milk")
		_pour(station, &"espresso")
		station.rules.layers[0].amount = station.rules.amount_of(&"milk") + BuildRules.MARK_WINDOW + (row[0] as float)
		_press(station, "Done")
		t.equal(not station.is_running(), row[1], "%s over the window" % row[0])
		station.free()


## Touches the glass for 70 ms.
func _drip(station: BuildStation, liquid: StringName) -> void:
	_pick(station, liquid)
	station.feed(_touch(true, _pour_spot(station)))
	for frame in 4:
		station.advance(STEP)
	station.feed(_touch(false, _pour_spot(station)))


func test_a_drop_that_nobody_sees_does_not_count(t: TestContext) -> void:
	for wait: int in [0, 60]:
		for place in 3:
			var station := _station(t)
			var clean := _station(t)
			for index in 3:
				if index == place:
					_drip(station, &"water")
					for frame in wait:
						station.advance(STEP)
				if index < 2:
					_pour(station, Content.drink("iced_latte").layers[index])
					_pour(clean, Content.drink("iced_latte").layers[index])
			var where := "a drop at place %d, %d frames of rest" % [place, wait]
			for index in 2:
				t.check(station.rules.layers[index].tint.is_equal_approx(clean.rules.layers[index].tint), "%s: the colours stay" % where)
			_press(station, "Done")
			t.check(not station.is_running(), "%s: one press finishes" % where)
			t.near((_results.pop_back() as StepResult).quality if not station.is_running() else 0.0, 1.0, 0.0001, where)
			station.free()
			clean.free()


func test_a_drop_leaves_the_picture(t: TestContext) -> void:
	var station := _station(t)
	_pour(station, &"milk")
	_pour(station, &"espresso")
	var level := station.rules.level()
	var words := station._message.text
	var paint := station._liquid.material as ShaderMaterial
	_drip(station, &"water")
	t.near(paint.get_shader_parameter("crema") as float, 1.0, 0.0001, "the crema stays during the drop")
	t.equal(station._message.text, words, "and so do the words")
	for frame in 30:
		station.advance(STEP)
	t.equal(station.rules.level(), level, "the drop is gone")
	t.equal(paint.get_shader_parameter("count"), 2, "from the picture too")
	station.free()


func test_a_glass_with_only_a_drop_is_empty(t: TestContext) -> void:
	var station := _station(t)
	_drip(station, &"milk")
	t.check(not (station.get_node("%Done") as Button).visible, "no Done for a drop")
	_pour(station, &"milk")
	t.check((station.get_node("%Done") as Button).visible, "Done for a layer")
	station.free()


func test_a_drop_that_can_be_seen_counts(t: TestContext) -> void:
	var station := _station(t)
	_pour(station, &"milk")
	_pour(station, &"espresso")
	_pour(station, &"water", 0.06)
	t.check(station.rules.layers.size() == 3 and station.rules.layers[2].amount < 0.05, "a small third layer")
	_serve(station)
	t.equal(_results[0].quality, 0.0, "spoils the drink")
	station.free()


func test_each_drink_has_a_riddle(t: TestContext) -> void:
	for drink in Content.drinks():
		t.equal(not drink.riddles.is_empty(), &"build" in drink.steps, drink.id)


func test_the_riddle_comes_from_the_drink(t: TestContext) -> void:
	var drink := Drink.new()
	drink.name = "Cloud"
	drink.layers = [&"espresso", &"milk"]
	drink.riddles = ["The night comes first."]
	var station := _station(t, {"drink": drink})
	t.equal(station._hint.text, "Cloud\nThe night comes first.", "the card")
	drink.riddles = []
	station.begin({"drink": drink})
	t.equal(station._hint.text, "Cloud", "a drink without riddles has only its name")
	for liquid in drink.layers:
		_pour(station, liquid)
	_serve(station)
	t.near(_results[0].quality, 1.0, 0.0001, "and can be built")
	station.free()


func test_drag_a_jug_to_the_glass(t: TestContext) -> void:
	var station := _station(t)
	var jug := station._stage.position + station.jug_rect(&"milk").get_center()
	station.feed(_touch(true, jug))
	station.advance(0.5)
	station.feed(_drag(jug + Vector2(-20, -30)))
	station.advance(0.5)
	t.equal(station.rules.level(), 0.0, "nothing pours over the shelf")
	station.feed(_drag(_pour_spot(station)))
	station.advance(0.5)
	t.check(station.rules.level() > 0.0, "press, drag and hold pours")
	t.equal(station.rules.layers[0].liquid, &"milk", "from the pressed jug")
	station.feed(_drag(jug))
	station.advance(0.5)
	var level := station.rules.level()
	station.advance(0.5)
	t.equal(station.rules.level(), level, "a drag back to the shelf stops the pour")
	station.feed(_drag(_pour_spot(station)))
	station.feed(_touch(false, _pour_spot(station)))
	station.advance(0.5)
	level = station.rules.level()
	station.advance(0.5)
	t.equal(station.rules.level(), level, "a release stops it")
	station.feed(_drag(_pour_spot(station)))
	station.advance(0.5)
	t.equal(station.rules.level(), level, "a drag without a press does not pour")
	station.free()


func test_a_short_layer_can_be_topped_up(t: TestContext) -> void:
	var station := _station(t)
	_pour(station, &"milk", 0.5)
	_pour(station, &"milk")
	t.equal(station.rules.layers.size(), 1, "the same jug continues the same layer")
	_pour(station, &"espresso", 0.4)
	_pour(station, &"espresso")
	_serve(station)
	t.near(_results[0].quality, 1.0, 0.0001, "quality")
	station.free()


func test_empty_and_start_again(t: TestContext) -> void:
	var station := _station(t)
	var empty := station.get_node("%Empty") as Button
	t.check(not empty.visible, "nothing to empty at the start")
	_pour(station, &"espresso")
	_pour(station, &"milk")
	t.check(empty.visible, "a used glass can be emptied")
	_press(station, "Empty")
	t.equal(station.rules.level(), 0.0, "the glass is empty")
	_pour(station, &"milk")
	_pour(station, &"espresso")
	_serve(station)
	t.near(_results[0].quality, 1.0, 0.0001, "starting again costs nothing")
	station.free()


func test_every_seed_is_solvable(t: TestContext) -> void:
	var setups: Dictionary[String, bool] = {}
	for id: String in ["americano", "iced_latte"]:
		var station := _station(t)
		for seed_value in 51:
			var params := _drink(id)
			params["seed"] = seed_value
			station.begin(params)
			var setup := [station.rules.shelf.duplicate(), station.rules.glass_size, station._hint.text]
			setups[str(setup)] = true
			for liquid in Content.drink(id).layers:
				_pour(station, liquid)
			_serve(station)
			t.near((_results.pop_back() as StepResult).quality, 1.0, 0.0001, "%s, seed %d" % [id, seed_value])
			station.begin(params)
			t.equal([station.rules.shelf, station.rules.glass_size, station._hint.text], setup, "%s, seed %d is the same again" % [id, seed_value])
		station.free()
	t.check(setups.size() > 90, "the seeds give different puzzles (%d)" % setups.size())


func test_second_finger_and_lost_touch(t: TestContext) -> void:
	var station := _station(t)
	station.feed(_touch(true, _pour_spot(station)))
	station.advance(0.5)
	station.feed(_touch(false, _pour_spot(station)))
	t.equal(station.rules.level(), 0.0, "nothing pours without a jug")
	_pick(station, &"milk")
	station.feed(_touch(true, _pour_spot(station)))
	station.advance(0.5)
	var espresso := station._stage.position + station.jug_rect(&"espresso").get_center()
	station.feed(_touch(true, espresso, 2))
	station.feed(_touch(false, espresso, 2))
	t.equal(station.rules.jug, &"milk", "a second finger does not change the jug")
	var before := station.rules.level()
	station.advance(0.2)
	t.check(station.rules.level() > before, "and does not stop the pour")
	t.tree.root.propagate_notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	station.advance(0.5)
	before = station.rules.level()
	station.advance(5.0)
	t.equal(station.rules.level(), before, "a focus loss stops the pour")
	station.feed(_touch(true, _pour_spot(station)))
	station.feed(_touch(true, espresso))
	station.advance(5.0)
	t.equal(station.rules.level(), before, "a new press after a lost release ends the hold")
	t.equal(station.rules.jug, &"espresso", "and picks the jug")
	station.free()


func test_the_glass_has_limits(t: TestContext) -> void:
	var station := _station(t)
	for round_number in 5:
		for liquid: StringName in [&"milk", &"water"]:
			_pick(station, liquid)
			station.feed(_touch(true, _pour_spot(station)))
			for frame in 30:
				station.advance(STEP)
			station.feed(_touch(false, _pour_spot(station)))
	t.equal(station.rules.layers.size(), BuildRules.MAX_LAYERS, "no more layers than the shader can show")
	station.feed(_touch(true, _pour_spot(station)))
	_pick(station, station.rules.layers[-1].liquid)
	station.feed(_touch(true, _pour_spot(station)))
	for frame in 1200:
		station.advance(STEP)
	t.near(station.rules.level(), 1.0, 0.0001, "a full glass does not overflow")
	_serve(station)
	t.check(_results[0].quality < 0.2, "and it is still a result")
	station.free()


func test_shows_the_milk_and_the_drink(t: TestContext) -> void:
	var station := _station(t, {"milk": Content.milk("oat")})
	t.equal(station.jug_name(&"milk"), "Oat milk", "name on the milk jug")
	t.check(station._hint.text.begins_with("Iced latte"), "the card names the drink")
	station.begin(_drink("americano"))
	t.equal(station.jug_name(&"milk"), "Whole milk", "default milk")
	t.check(station._hint.text.begins_with("Americano"), "the card names the new drink")
	station.free()


func test_ice_comes_from_the_cup(t: TestContext) -> void:
	var cup := Cup.new("iced_latte")
	cup.record(&"ice", StepResult.new(0.5, {"fill": 0.5}))
	var station := _station(t, {"cup": cup})
	var half := station._ice.size()
	station.begin({})
	t.check(half > 0 and half < station._ice.size(), "half the ice: %d of %d" % [half, station._ice.size()])
	station.begin(_drink("americano"))
	t.equal(station._ice.size(), 0, "an americano has no ice")
	station.free()


func test_assist(t: TestContext) -> void:
	var station := _station(t, _drink("americano"), true)
	t.check(not (station.get_node("%Done") as Button).visible, "only the Assist button shows")
	station.assist_button().pressed.emit()
	t.near(_results[0].quality, Station.ASSIST_QUALITY, 0.0001, "quality")
	t.equal(_results[0].values, {"layers_correct": 2, "layers_total": 2}, "values")
	station.free()


func test_touch_sizes(t: TestContext) -> void:
	var station := _station(t)
	for liquid: StringName in BuildRules.LIQUIDS:
		var jug := station.jug_rect(liquid)
		t.check(jug.size.x >= 80.0 and jug.size.y >= 80.0, "%s jug" % liquid)
		t.check(not jug.intersects(BuildStation.POUR_ZONE), "%s jug is not in the pour zone" % liquid)
	_pour(station, &"milk")
	await t.tree.process_frame
	for button: String in ["Done", "Empty"]:
		var control := station.get_node("%" + button) as Button
		t.check(control.visible and control.size.x >= 80.0 and control.size.y >= 80.0, button)
	station.free()


func test_the_picture_shows_the_real_levels(t: TestContext) -> void:
	var station := _station(t)
	_pour(station, &"milk")
	_pour(station, &"espresso", 0.5)
	var paint := station._liquid.material as ShaderMaterial
	var tops: PackedFloat32Array = paint.get_shader_parameter("tops")
	t.near(tops[0], station.rules.layers[0].amount, 0.0001, "the top of the milk")
	t.near(tops[1], station.rules.level(), 0.0001, "the top of the drink")
	t.equal(paint.get_shader_parameter("glass"), Vector4(230, 250, 460, 630), "the glass of the rules")
	t.equal(paint.get_shader_parameter("cube_count"), station._ice.size(), "all the ice")
	station.free()


## run_tests.gd fails on an engine error, so this only has to draw.
func test_a_missing_picture_gives_no_error(t: TestContext) -> void:
	var station := _station(t)
	for liquid: StringName in BuildRules.LIQUIDS:
		station._jug_pictures[liquid] = null
	station._front.queue_redraw()
	await t.tree.process_frame
	t.check(station._front.is_visible_in_tree(), "the jugs are plain shapes")
	station.free()


## The two lines are the limits of a full score, and the drink stands between them.
func test_the_marks_are_at_the_limits_of_the_score(t: TestContext) -> void:
	for scale: float in [1.0, 1.5]:
		for liquid: StringName in BuildRules.LIQUIDS:
			var station := _station(t)
			station.tolerance_scale = scale
			station.rules.jug = liquid
			station.rules.add(station.rules.amount_of(liquid))
			var band := station.mark_band()
			var window := BuildRules.MARK_WINDOW * scale
			for row: Array in [[0.0, band.get_center().y], [window, band.position.y], [-window, band.end.y]]:
				station.rules.layers[0].amount = station.rules.amount_of(liquid) + (row[0] as float) * 0.9999
				t.near(station._glass_y(station.rules.level()), row[1] as float, 0.02, "%s, %.3f from the mark" % [liquid, row[0]])
				t.check(station.rules.is_on_mark(station.rules.layers[0], scale), "it is on its mark")
			station.rules.layers[0].amount = station.rules.amount_of(liquid) + window + 0.001
			t.check(not station.rules.is_on_mark(station.rules.layers[0], scale), "more is not")
			t.equal(Vector2(band.position.x, band.end.x), Vector2(BuildStation.GLASS.position.x, BuildStation.GLASS.end.x), "from wall to wall")
			station.free()


## The player stops at the surface, so its line needs 3:1 against the empty glass and the drink.
func test_the_surface_line_is_clear(t: TestContext) -> void:
	for layers: Array in [[&"water"], [&"milk"], [&"milk", &"espresso"], [&"water", &"milk"], [&"espresso", &"milk"]]:
		var station := _station(t)
		for liquid: StringName in layers:
			_pour(station, liquid)
		for frame in 300:
			station.advance(STEP)
		var top := station.rules.layers[-1]
		var drink := Art.CREMA if top.liquid == &"espresso" else EMPTY_GLASS.lerp(Color(top.tint, 1.0), top.tint.a)
		var line: Color = (station._liquid.material as ShaderMaterial).get_shader_parameter("surface")
		for around: Color in [EMPTY_GLASS, drink]:
			t.check(_contrast(line, around) >= 3.0, "%s: %.1f:1 against %s" % [layers, _contrast(line, around), around.to_html(false)])
		t.check("uniform vec4 surface" in (station._liquid.material as ShaderMaterial).shader.code, "the shader draws it")
		t.check(line != Art.INK and line != Art.BERRY, "it has not the colour of a mark")
		station.free()


func _contrast(a: Color, b: Color) -> float:
	var light := [a, b].map(func(c: Color) -> float: return c.srgb_to_linear().get_luminance() + 0.05)
	return maxf(light[0] as float, light[1] as float) / minf(light[0] as float, light[1] as float)


## Coffee with water stays coffee. Only milk makes it pale.
func test_only_milk_makes_coffee_pale(t: TestContext) -> void:
	var light: Array[float] = []
	for liquid: StringName in [&"water", &"milk"]:
		var station := _station(t, _drink("americano"))
		_pour(station, &"espresso")
		_pour(station, liquid)
		for frame in 600:
			station.advance(STEP)
		light.append(station.rules.layers[-1].tint.get_luminance())
		t.check(station.rules.layers[-1].tint.a > 0.85, "nobody sees the wall through coffee")
		station.free()
	t.check(light[0] < 0.3 and light[1] > light[0] * 1.8, "with water %.2f, with milk %.2f" % light)


func test_calm_motion_stops_the_ice(t: TestContext) -> void:
	for calm: bool in [false, true]:
		Art.set_calm(t.tree, calm)
		var station := _station(t)
		_pour(station, &"milk")
		var paint := station._liquid.material as ShaderMaterial
		var before: PackedVector3Array = paint.get_shader_parameter("cubes")
		station.advance(0.5)
		t.equal(before == paint.get_shader_parameter("cubes"), calm, "calm %s" % calm)
		station.free()
	Art.set_calm(t.tree, false)
