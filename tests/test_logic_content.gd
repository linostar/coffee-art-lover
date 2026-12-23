extends RefCounted
## The data files and the classes that hold them.

const SLICE_STEPS: Dictionary[String, Array] = {
	"espresso": [&"bean", &"weigh", &"grind", &"distribute", &"tamp", &"extract"],
	"americano": [&"bean", &"weigh", &"grind", &"distribute", &"tamp", &"extract", &"build"],
	"cappuccino": [&"bean", &"weigh", &"grind", &"distribute", &"tamp", &"extract", &"steam", &"latte_art"],
	"latte": [&"bean", &"weigh", &"grind", &"distribute", &"tamp", &"extract", &"steam", &"latte_art"],
	"v60": [&"bean", &"weigh", &"grind", &"v60"],
	"iced_latte": [&"bean", &"weigh", &"grind", &"distribute", &"tamp", &"extract", &"ice", &"build"],
}


func test_drinks_have_the_contract_steps(t: TestContext) -> void:
	t.equal(Content.drinks().size(), SLICE_STEPS.size(), "number of drinks")
	for id in SLICE_STEPS:
		var drink := Content.drink(id)
		t.equal(drink.id, id, "%s id" % id)
		t.equal(Array(drink.steps), SLICE_STEPS[id], "%s steps" % id)


func test_drink_weights(t: TestContext) -> void:
	for drink in Content.drinks():
		t.equal(drink.weights.size(), drink.steps.size(), "%s: one weight for each step" % drink.id)
		var sum := 0.0
		var lightest_taste := INF
		var heaviest_other := 0.0
		for step in drink.steps:
			t.check(StepResult.VALUE_KEYS.has(step), "%s: step %s is known" % [drink.id, step])
			var weight: float = drink.weights.get(step, 0.0)
			t.check(weight > 0.0, "%s: %s has a weight" % [drink.id, step])
			sum += weight
			if step in [&"grind", &"extract", &"steam", &"v60"]:
				lightest_taste = minf(lightest_taste, weight)
			else:
				heaviest_other = maxf(heaviest_other, weight)
		t.near(sum, 1.0, 0.000001, "%s: weight sum" % drink.id)
		t.check(lightest_taste > heaviest_other, "%s: taste steps weigh more than the others" % drink.id)


func test_uses_milk(t: TestContext) -> void:
	for drink in Content.drinks():
		t.equal(drink.uses_milk, drink.id in ["cappuccino", "latte", "iced_latte"], "%s uses milk" % drink.id)
		t.check(drink.uses_milk or &"steam" not in drink.steps, "%s: steamed milk is milk" % drink.id)


func test_drink_targets(t: TestContext) -> void:
	for drink in Content.drinks():
		if &"extract" in drink.steps:
			t.equal(drink.targets["dose_g"], 18.0, "%s dose" % drink.id)
			t.equal(drink.targets["yield_g"], 36.0, "%s yield" % drink.id)
			t.equal(drink.targets["seconds_min"], 25.0, "%s shortest shot" % drink.id)
			t.equal(drink.targets["seconds_max"], 30.0, "%s longest shot" % drink.id)
		if &"steam" in drink.steps:
			t.equal(drink.targets["temp_min_c"], 60.0, "%s lowest temperature" % drink.id)
			t.equal(drink.targets["temp_max_c"], 65.0, "%s highest temperature" % drink.id)
			t.equal(drink.targets["scald_c"], 70.0, "%s scald temperature" % drink.id)
			t.check(drink.targets.get("foam", 0.0) >= Content.drink("latte").targets["foam"], "%s: a foam line, not under that of a latte" % drink.id)
	t.equal(Content.drink("v60").targets, {"dose_g": 15.0, "water_g": 240.0}, "v60 targets")


func test_layers(t: TestContext) -> void:
	t.equal(Array(Content.drink("americano").layers), [&"water", &"espresso"], "americano: espresso last keeps the crema")
	t.equal(Array(Content.drink("iced_latte").layers), [&"milk", &"espresso"], "iced latte: espresso over the milk")
	for drink in Content.drinks():
		t.equal(drink.layers.is_empty(), &"build" not in drink.steps, "%s: layers are for the build step" % drink.id)
		t.equal(drink.riddles.is_empty(), &"build" not in drink.steps, "%s: riddles are for the build step" % drink.id)
		t.check("" not in drink.riddles, "%s: each riddle has words" % drink.id)


func test_beans(t: TestContext) -> void:
	t.equal(Content.beans().size(), 3, "number of beans")
	var expected: Dictionary[String, Array] = {
		"yirgacheffe": ["washed", "light", 3, 6, 13, ["floral", "citrus", "black tea"]],
		"brazil": ["natural", "medium", 1, 9, 15, ["brown sugar", "chocolate", "nutmeg"]],
		"house": ["blend", "medium-dark", 2, 8, 14, ["chocolate", "hazelnut", "caramel"]],
	}
	for id in expected:
		var bean := Content.bean(id)
		var actual := [bean.process, bean.roast, bean.grade, bean.grind_espresso, bean.grind_filter, Array(bean.notes)]
		t.equal(actual, expected[id], id)
		t.equal(typeof(actual[2]), TYPE_INT, "%s grade is an int" % id)
		t.check(bean.grind_espresso < bean.grind_filter, "%s: espresso is finer than filter" % id)
		t.check(bean.origin != "", "%s has an origin" % id)


func test_milks(t: TestContext) -> void:
	t.equal(Content.milks().size(), 2, "number of milks")
	t.equal(Content.milk("whole").foam, 1.0, "whole foam")
	t.equal(Content.milk("whole").dairy, true, "whole is dairy")
	t.equal(Content.milk("oat").foam, 0.8, "oat foam")
	t.equal(Content.milk("oat").dairy, false, "oat is not dairy")


func test_player_text_and_prices(t: TestContext) -> void:
	for drink in Content.drinks():
		_check_entry(t, drink.id, drink.name, drink.price)
		t.check(drink.description.ends_with("."), "%s has a description" % drink.id)
	for bean in Content.beans():
		_check_entry(t, bean.id, bean.name, bean.price)
		t.check(bean.description.ends_with("."), "%s has a description" % bean.id)
	for milk in Content.milks():
		_check_entry(t, milk.id, milk.name, milk.price)


func test_clues(t: TestContext) -> void:
	t.equal(Content.clues().size(), 21, "number of clues")
	for clue in Content.clues():
		var text: String = clue.get("text", "")
		t.check(text != "", "a clue has a text: %s" % clue)
		t.check(BeanClues.has_tags(clue), "'%s' has a tag" % text)
		for key: String in clue:
			t.check(key in ["text", "likes", "avoids"], "'%s': the field %s is known" % [text, key])
	t.equal(BeanClues.unknown_tags(Content.clues(), Content.beans()), [] as Array[String], "a bean has each tag")
	Content.clues().clear()
	t.equal(Content.clues().size(), 21, "a caller cannot empty the list")


func test_customer_lines(t: TestContext) -> void:
	var lines := Content.customer_lines()
	_check_lines(t, "greetings", lines.greetings, 0)
	_check_lines(t, "smells", lines.smells, 0)
	_check_lines(t, "sorry", [lines.sorry], 0)
	t.equal(lines.kind.size(), 3, "kind words for 1, 2 and 3 stars")
	for i in lines.kind.size():
		_check_lines(t, "kind, %d stars" % (i + 1), lines.kind[i], 0)
	t.equal(lines.order_advice.keys(), [&"wrong_drink", &"wrong_bean", &"wrong_milk", &"wrong_art"] as Array[StringName], "advice for each mistake of Order.check")
	for mistake in lines.order_advice:
		_check_lines(t, mistake, [lines.order_advice[mistake]], 1 if mistake == &"wrong_art" else 0)
	_check_lines(t, "hoped", lines.hoped, 2)
	for list: String in ["note_found", "note_missed", "fact_found", "fact_missed", "not_avoided", "avoided"]:
		_check_lines(t, list, lines.get(list) as Array, 1)


## A lookup table hides a duplicate id and an int field hides a fraction, so read the raw files.
func test_raw_files(t: TestContext) -> void:
	for file: String in ["drinks", "beans", "milks"]:
		var rows: Array = JSON.parse_string(FileAccess.get_file_as_string("res://data/%s.json" % file))
		var ids: Dictionary[String, bool] = {}
		for row: Dictionary in rows:
			var id: String = row["id"]
			t.check(not ids.has(id), "%s: id %s is unique" % [file, id])
			ids[id] = true
			for key: String in ["price", "grade", "grind_espresso", "grind_filter"]:
				var number: float = row.get(key, 0.0)
				t.equal(number, floorf(number), "%s: %s is a whole number" % [id, key])


func test_unknown_ids_give_null(t: TestContext) -> void:
	Engine.print_error_messages = false
	t.equal(Content.drink("tea"), null, "unknown drink")
	t.equal(Content.bean("tea"), null, "unknown bean")
	t.equal(Content.milk(""), null, "empty milk")
	Engine.print_error_messages = true


func test_data_loads_once(t: TestContext) -> void:
	t.check(Content.drink("latte") == Content.drink("latte"), "the same object each time")
	Content.drinks().clear()
	t.equal(Content.drinks().size(), 6, "a caller cannot empty the catalogue")


func _check_entry(t: TestContext, id: String, name: String, price: int) -> void:
	t.check(name != "", "%s has a name" % id)
	t.check(price > 0, "%s has a price" % id)


## `gaps` is how many %s each line has.
func _check_lines(t: TestContext, list: String, lines: Array, gaps: int) -> void:
	t.check(not lines.is_empty(), "%s has a line" % list)
	for line: String in lines:
		t.check(line != "", "%s: no empty line" % list)
		t.equal([line.count("%s"), line.count("%")], [gaps, gaps], "%s: the gaps in '%s'" % [list, line])
