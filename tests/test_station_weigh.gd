extends RefCounted
## The weigh station: the portion puzzle and its play through real touches on its buttons.

const SCENE := preload("res://scenes/stations/weigh.tscn")
const MIN_TEXT := 24

var _results: Array[StepResult] = []


func _station(t: TestContext, params := {}, assist := false, window := Vector2i(1280, 720)) -> WeighStation:
	t.tree.root.size = window
	var station: WeighStation = SCENE.instantiate()
	station.assist = assist
	station.finished.connect(func(result: StepResult) -> void: _results.append(result))
	t.tree.root.add_child(station)
	station.begin(params)
	await t.tree.process_frame
	await t.tree.process_frame
	return station


func _touch(index: int, pressed: bool, at: Vector2) -> InputEventScreenTouch:
	var event := InputEventScreenTouch.new()
	event.index = index
	event.pressed = pressed
	event.position = at
	return event


func _drag(index: int, at: Vector2) -> InputEventScreenDrag:
	var event := InputEventScreenDrag.new()
	event.index = index
	event.position = at
	return event


func _tap(t: TestContext, button: Button, index := 1834729) -> void:
	var at := button.get_global_rect().get_center()
	t.tree.root.push_input(_touch(index, true, at), true)
	t.tree.root.push_input(_touch(index, false, at), true)


func _key(t: TestContext, code: Key) -> void:
	for pressed: bool in [true, false]:
		var key := InputEventKey.new()
		key.keycode = code
		key.pressed = pressed
		t.tree.root.push_input(key)


func _button(station: WeighStation, unique_name: String) -> Button:
	return station.get_node("%" + unique_name) as Button


func _portions(station: WeighStation) -> Array[Button]:
	var out: Array[Button] = []
	out.assign(station.get_node("%Portions").get_children())
	return out


## The number that the player reads on a portion.
func _label_g(portion: Button) -> int:
	return portion.text.trim_suffix(" g").to_int()


func _status(station: WeighStation) -> String:
	return (station.get_node("%Status") as Label).text


## Every choice of portions (as indices) that weighs exactly `target`, found without the station.
func _answers(grams: Array[int], target: int) -> Array[Array]:
	var out: Array[Array] = []
	for mask in 1 << grams.size():
		var picks: Array[int] = []
		var sum := 0
		for i in grams.size():
			if mask & (1 << i):
				picks.append(i)
				sum += grams[i]
		if sum == target:
			out.append(picks)
	return out


## Always adds the largest portion that still fits.
func _largest_first(grams: Array[int], target: int) -> int:
	var sum := 0
	for i in range(grams.size() - 1, -1, -1):
		if sum + grams[i] <= target:
			sum += grams[i]
	return sum


## A drink that needs `dose_g`.
func _drink(dose_g: float) -> Drink:
	var drink := Drink.new()
	drink.name = "Test"
	drink.targets = {"dose_g": dose_g}
	return drink


## Fills the basket to `dose` and presses Done.
func _finish_at(t: TestContext, station: WeighStation, dose: int) -> StepResult:
	_results.clear()
	var labels: Array[int] = []
	labels.assign(_portions(station).map(_label_g))
	for index: int in _answers(labels, dose)[0]:
		_tap(t, _portions(station)[index])
	_tap(t, _button(station, "Done"))
	t.equal(_results.size(), 1, "Done finishes once")
	return _results[0]


func test_every_seed_has_one_or_two_answers(t: TestContext) -> void:
	for target: int in [18, 15]:
		var sets: Dictionary = {}
		for puzzle_seed in 200:
			var grams := WeighStation.portions_for(puzzle_seed, target)
			sets[grams] = true
			t.equal(grams.size(), 5, "seed %d: five portions" % puzzle_seed)
			for i in grams.size():
				t.check(grams[i] >= 2 and grams[i] <= 9, "seed %d: 2 to 9 g, got %s" % [puzzle_seed, grams])
				t.equal(grams.count(grams[i]), 1, "seed %d: all portions differ, %s" % [puzzle_seed, grams])
			t.check(_answers(grams, target).size() in [1, 2], "seed %d, %d g: %s has 1 or 2 answers" % [puzzle_seed, target, grams])
			t.check(_largest_first(grams, target) != target, "seed %d, %d g: 'largest first' solves %s" % [puzzle_seed, target, grams])
		t.check(sets.size() >= 15, "%d g: the seeds give many sets, got %d" % [target, sets.size()])


## A target can have no set that beats "largest first". It still gets a puzzle with an answer.
func test_other_targets_have_an_answer(t: TestContext) -> void:
	for target in range(5, 36):
		for puzzle_seed in 5:
			t.check(_answers(WeighStation.portions_for(puzzle_seed, target), target).size() in [1, 2], "%d g, seed %d" % [target, puzzle_seed])


func test_the_goal_shows_the_dose(t: TestContext) -> void:
	var station := await _station(t)
	for case: Array in [[Content.drink("latte"), "needs 18 g"], [Content.drink("v60"), "needs 15 g"], [_drink(18.5), "needs 18.5 g"]]:
		station.begin({"drink": case[0]})
		var goal := (station.get_node("%Goal") as Label).text
		t.check((case[1] as String) in goal, "'%s' in '%s'" % [case[1], goal])
	station.free()


func test_just_right_is_only_for_the_dose(t: TestContext) -> void:
	var station := await _station(t)
	station.set_process(false)
	var seen: Dictionary = {}
	for puzzle_seed in 20:
		var grams := WeighStation.portions_for(puzzle_seed, 18)
		for dose: int in [17, 18, 19]:
			if _answers(grams, dose).is_empty():
				continue
			seen[dose] = true
			station.begin({"seed": puzzle_seed})
			await t.tree.process_frame
			for index: int in _answers(grams, dose)[0]:
				_tap(t, _portions(station)[index])
			station.advance(5.0)
			var words: String = {17: "Not enough", 18: "Just right!", 19: "Too much"}[dose]
			t.check(_status(station).begins_with(words), "%d g for 18 g, got '%s'" % [dose, _status(station)])
	t.equal(seen.size(), 3, "all three doses were weighed")
	station.free()


func test_same_seed_same_puzzle(t: TestContext) -> void:
	var station := await _station(t, {"seed": 5})
	var first := _portions(station).map(_label_g)
	station.begin({"seed": 6})
	t.equal(_portions(station).size(), 5, "a restart keeps five portions")
	t.check(_portions(station).map(_label_g) != first, "another seed gives another set")
	station.begin({"seed": 5})
	t.equal(_portions(station).map(_label_g), first, "the same seed gives the same portions")
	station.free()


func test_each_label_is_the_real_weight(t: TestContext) -> void:
	for puzzle_seed: int in [0, 1, 2, 3]:
		var station := await _station(t, {"seed": puzzle_seed})
		t.equal(_portions(station).map(_label_g), Array(WeighStation.portions_for(puzzle_seed, 18)), "seed %d: the labels" % puzzle_seed)
		for portion in _portions(station):
			var grams := _label_g(portion)
			t.check(("%d grams" % grams) in portion.accessibility_name, "the accessible name has the same number, got '%s'" % portion.accessibility_name)
			_tap(t, portion)
			t.near(station.dose_g(), grams, 0.0001, "'%s' adds what its label says" % portion.text)
			_tap(t, portion)
		station.free()


func test_perfect_play_on_every_seed(t: TestContext) -> void:
	for drink_id: String in ["latte", "v60"]:
		var target := 18 if drink_id == "latte" else 15
		var station := await _station(t)
		for puzzle_seed in 51:
			station.begin({"drink": Content.drink(drink_id), "seed": puzzle_seed})
			await t.tree.process_frame
			var result := _finish_at(t, station, target)
			t.near(result.quality, 1.0, 0.0001, "%s seed %d quality" % [drink_id, puzzle_seed])
			t.equal(result.values, {"dose_g": float(target)}, "%s seed %d values" % [drink_id, puzzle_seed])
		station.free()


func test_the_window_is_half_a_gram(t: TestContext) -> void:
	var station := await _station(t)
	# Portions are whole grams, so a target of 18.5 g is half a gram away from the best answers.
	for puzzle_seed in 5:
		station.begin({"drink": _drink(18.5), "seed": puzzle_seed})
		await t.tree.process_frame
		var near := _finish_at(t, station, 19)
		t.near(near.quality, 1.0, 0.0001, "seed %d: 0.5 g away is still perfect" % puzzle_seed)
	var tested := 0
	for puzzle_seed in 20:
		var grams := WeighStation.portions_for(puzzle_seed, 18)
		for dose: int in [17, 19, 16, 20]:
			if _answers(grams, dose).is_empty():
				continue
			tested += 1
			station.begin({"seed": puzzle_seed})
			await t.tree.process_frame
			t.near(_finish_at(t, station, dose).quality, 0.5 if dose in [17, 19] else 0.0, 0.0001, "seed %d: %d g for 18 g" % [puzzle_seed, dose])
	t.check(tested >= 20, "enough near misses, got %d" % tested)
	station.free()


func test_poor_play_and_value_types(t: TestContext) -> void:
	var station := await _station(t)
	_tap(t, _portions(station)[0])
	_tap(t, _button(station, "Done"))
	t.near(_results[0].quality, 0.0, 0.0001, "one small portion is far from the dose")
	var keys: Dictionary = StepResult.VALUE_KEYS[&"weigh"]
	t.equal(_results[0].values.keys(), keys.keys(), "keys")
	t.equal(typeof(_results[0].values["dose_g"]), keys["dose_g"], "type")
	t.near(_results[0].values["dose_g"] as float, WeighStation.portions_for(0, 18)[0], 0.0001, "the real dose is reported")
	station.free()


func test_a_portion_is_used_once_and_comes_back(t: TestContext) -> void:
	var station := await _station(t)
	var grams := WeighStation.portions_for(0, 18)
	var portions := _portions(station)
	_tap(t, _button(station, "TakeBack"))
	t.near(station.dose_g(), 0.0, 0.0001, "nothing to take back at the start")
	for index: int in [3, 0, 1]:
		_tap(t, portions[index])
	t.near(station.dose_g(), grams[3] + grams[0] + grams[1], 0.0001, "three portions")
	t.check((portions[3] as PortionButton).shows_tick() and not (portions[2] as PortionButton).shows_tick(), "a used portion has a tick")
	t.check("basket" in portions[3].accessibility_name and not "basket" in portions[2].accessibility_name, "a used portion says so")
	_tap(t, portions[3])
	t.near(station.dose_g(), grams[0] + grams[1], 0.0001, "a press on a used portion returns it")
	_tap(t, _button(station, "TakeBack"))
	t.near(station.dose_g(), grams[0], 0.0001, "Take back returns the last portion, not the first")
	t.check(not portions[1].button_pressed and portions[0].button_pressed, "the buttons show it")
	t.check(not (portions[1] as PortionButton).shows_tick(), "and the tick goes away")
	_tap(t, _button(station, "TakeBack"))
	t.near(station.dose_g(), 0.0, 0.0001, "and then the first")
	_tap(t, _button(station, "Done"))
	t.equal(_results.size(), 0, "an empty basket does not finish")
	t.check("empty" in _status(station), "it says why, got '%s'" % _status(station))
	station.free()


func test_everything_in_the_basket(t: TestContext) -> void:
	var station := await _station(t)
	station.set_process(false)
	var sum := 0
	for portion in _portions(station):
		sum += _label_g(portion)
		_tap(t, portion)
	station.advance(5.0)
	t.near(station.reading_g(), sum, 0.05, "the scale can weigh all portions")
	_tap(t, _button(station, "Done"))
	t.near(_results[0].quality, 0.0, 0.0001, "far too much")
	station.free()


func test_needle_and_words_follow_the_beans(t: TestContext) -> void:
	var station := await _station(t)
	station.set_process(false)
	var grams := WeighStation.portions_for(0, 18)
	var answer := _answers(grams, 18)[0]
	for i in answer.size():
		_tap(t, _portions(station)[answer[i] as int])
		if i < answer.size() - 1:
			station.advance(5.0)
			var words := _status(station).to_lower()
			t.check("not enough" in words, "less than the target, got '%s'" % words)
			for fault: String in ["sour", "thin", "weak", "bitter"]:
				t.check(not fault in words, "no warning while the player fills, got '%s'" % words)
	t.check(station.reading_g() < 17.0, "the last beans are still in the air")
	for i in 240:
		station.advance(1.0 / 60.0)
	t.near(station.reading_g(), 18.0, 0.05, "the needle settles on the dose")
	t.check("right" in _status(station).to_lower(), "the words say it, got '%s'" % _status(station))
	for i in grams.size():
		if not i in answer:
			_tap(t, _portions(station)[i])
			break
	station.advance(5.0)
	t.near(station.reading_g(), station.dose_g(), 0.05, "one long frame settles too")
	t.check("too much" in _status(station).to_lower(), "over the mark, got '%s'" % _status(station))
	_tap(t, _button(station, "TakeBack"))
	station.advance(5.0)
	t.near(station.reading_g(), 18.0, 0.05, "the needle comes back")
	station.free()


func test_the_needle_never_covers_a_number(t: TestContext) -> void:
	# Half the diagonal of "30" at 24 units.
	t.check(WeighStation.NEEDLE_LENGTH + 18.0 <= WeighStation.NUMBER_RADIUS, "the needle ends before the numbers")
	t.check(WeighStation.NUMBER_RADIUS + 18.0 <= WeighStation.DIAL_RADIUS, "the numbers are on the dial")


func test_tolerance_scale_widens_the_window(t: TestContext) -> void:
	var station := await _station(t)
	station.tolerance_scale = 100.0
	_tap(t, _portions(station)[0])
	_tap(t, _button(station, "Done"))
	t.near(_results[0].quality, 1.0, 0.0001, "a very wide window accepts one portion")
	station.free()


func test_second_finger_and_cancelled_touch(t: TestContext) -> void:
	var station := await _station(t)
	var background := Vector2(station.size.x / 2.0, 300)
	var portion := _portions(station)[1]
	var once := float(WeighStation.portions_for(0, 18)[1])
	t.tree.root.push_input(_touch(1, true, background), true)
	_tap(t, portion, 2)
	t.near(station.dose_g(), once, 0.0001, "a resting finger does not block a portion")
	t.tree.root.propagate_notification(Node.NOTIFICATION_WM_WINDOW_FOCUS_OUT)
	t.tree.root.push_input(_touch(1, false, background), true)
	t.tree.root.push_input(_touch(3, true, portion.get_global_rect().get_center()), true)
	t.tree.root.push_input(_drag(3, background), true)
	t.tree.root.push_input(_touch(3, false, background), true)
	t.near(station.dose_g(), once, 0.0001, "a press that slides off changes nothing")
	t.check(station.is_running(), "and nothing finishes the step")
	_tap(t, _portions(station)[2], 0)
	t.near(station.dose_g(), once + WeighStation.portions_for(0, 18)[2], 0.0001, "the next tap works")
	station.free()


func test_assist(t: TestContext) -> void:
	var station := await _station(t, {"drink": Content.drink("v60")}, true)
	for node in station.find_children("*", "Button", true, false):
		t.check(node == station.assist_button() or not (node as Button).is_visible_in_tree(), "%s is hidden" % node.name)
	t.equal((station.get_node("%Status") as Label).is_visible_in_tree(), true, "no empty paper card")
	_tap(t, station.assist_button())
	t.equal(_results.size(), 1, "one press finishes")
	t.near(_results[0].quality, Station.ASSIST_QUALITY, 0.0001, "quality")
	t.equal(_results[0].values, {"dose_g": 15.0}, "the target dose")
	station.free()


func test_keyboard_and_focus_ring(t: TestContext) -> void:
	var station := await _station(t)
	var portions := _portions(station)
	t.check(portions[0].has_focus() and not portions[0].has_focus(true), "the first portion has the focus, without a ring")
	_key(t, KEY_ENTER)
	t.near(station.dose_g(), WeighStation.portions_for(0, 18)[0], 0.0001, "Enter adds a portion")
	_key(t, KEY_RIGHT)
	t.check(portions[1].has_focus(true), "an arrow key moves the focus and shows the ring")
	_tap(t, portions[3])
	t.check(portions[3].has_focus() and not portions[1].has_focus(), "a tap moves the focus")
	station.free()


func test_layout_on_each_screen(t: TestContext) -> void:
	for window: Vector2i in [Vector2i(1280, 720), Vector2i(844, 390), Vector2i(1024, 768)]:
		var station := await _station(t, {}, false, window)
		var rects: Array[Rect2] = []
		for node in station.find_children("*", "Button", true, false):
			var button := node as Button
			var rect := button.get_global_rect()
			t.check(rect.size.x >= 80.0 and rect.size.y >= 80.0, "%s: %s is 80x80 or more, got %s" % [window, button.name, rect.size])
			t.check(station.get_global_rect().encloses(rect), "%s: %s is on the screen, got %s" % [window, button.name, rect])
			t.check(button.get_theme_font_size(&"font_size") >= MIN_TEXT, "%s: the text of %s is large enough" % [window, button.name])
			for other in rects:
				t.check(not rect.intersects(other), "%s: %s overlaps another button" % [window, button.name])
			rects.append(rect)
		t.equal(rects.size(), 7, "five portions, Take back and Done")
		for node in station.find_children("*", "Label", true, false):
			var label := node as Label
			t.check(label.get_theme_font_size(&"font_size") >= MIN_TEXT, "%s: the text of %s is large enough" % [window, label.name])
			for rect in rects:
				t.check(not rect.intersects(label.get_global_rect()), "%s: %s overlaps a button" % [window, label.name])
		station.free()
	t.tree.root.size = Vector2i(1280, 720)


## The painted picture lies behind everything and takes no touches. Without its pictures the station
## still works in plain colours (run_tests.gd fails on an engine error).
func test_the_painted_look(t: TestContext) -> void:
	for pictures: String in ["", "no_such_"]:
		BeanArt.pictures = pictures
		for window: Vector2i in [Vector2i(1280, 720), Vector2i(844, 390), Vector2i(1024, 768)]:
			var station := await _station(t, {}, false, window)
			var backdrop := station.get_node_or_null("Backdrop") as Control
			t.check(backdrop != null and backdrop.get_index() == 0, "%s%s: a backdrop behind the rest" % [pictures, window])
			t.check(backdrop != null and backdrop.get_global_rect().encloses(station.get_global_rect()), "%s%s: it fills the screen" % [pictures, window])
			for node in station.find_children("*", "Control", true, false):
				t.check(node is Button or (node as Control).mouse_filter == Control.MOUSE_FILTER_IGNORE, "%s takes no touches" % node.name)
			for portion in _portions(station):
				_tap(t, portion)
			_tap(t, _button(station, "TakeBack"))
			await t.tree.process_frame
			station.advance(2.0)
			await t.tree.process_frame
			t.check(station.reading_g() > 0.0, "it plays")
			station.free()
	BeanArt.pictures = ""
	for name: StringName in [&"weigh", &"weigh_basket", &"bean_bowl", &"bean_bowl_front", &"bean_sprites"]:
		t.check(Art.picture(name) != null, "%s is painted" % name)
	t.tree.root.size = Vector2i(1280, 720)


## The needle, the triangle and the golden band use one scale, and the band is the full score.
func test_the_marks_are_at_the_limits_of_the_score(t: TestContext) -> void:
	for row: Array in [["latte", 18.0, 1.0], ["v60", 15.0, 1.0], ["v60", 15.0, 1.6]]:
		var station := await _station(t, {"drink": Content.drink(row[0] as String)})
		station.tolerance_scale = row[2]
		var window := WeighStation.WINDOW_G * station.tolerance_scale
		t.near(station.window_score(window, WeighStation.WINDOW_G), 1.0, 0.0001, "the limit is a full score")
		t.check(station.window_score(window + 0.1, WeighStation.WINDOW_G) < 1.0, "and more is not")
		for mark: Array in [[0.0, station.mark_angle()], [-window, station.zone_angles().x], [window, station.zone_angles().y]]:
			station._needle = (row[1] as float) + (mark[0] as float)
			t.near(station.needle_angle(), mark[1] as float, 0.0001, "%s: the needle at %.1f g" % [row[0], station._needle])
		station.free()
