extends RefCounted
## Taste: total, stars and notes.

## A perfect result for each step (grind is set from the bean).
const PERFECT: Dictionary[StringName, Dictionary] = {
	&"weigh": {"dose_g": 18.0},
	&"distribute": {"clumps_left": 0},
	&"tamp": {"tilt_deg": 0.0, "pressure": 1.0},
	&"extract": {"seconds": 27.5, "yield_g": 36.0},
	&"steam": {"temp_c": 62.0, "foam": 1.0},
	&"latte_art": {"pattern": "heart", "match": 1.0},
	&"v60": {"water_g": 240.0, "coverage": 1.0},
	&"ice": {"fill": 0.5},
	&"build": {"layers_correct": 2, "layers_total": 2},
}


func test_perfect_cups(t: TestContext) -> void:
	for drink in Content.drinks():
		for bean in Content.beans():
			var taste := Taste.score(_cup(drink.id, 1.0, {}, bean.id))
			t.near(taste.total, 1.0, 0.000001, "%s total" % drink.id)
			t.equal(taste.stars, 3, "%s stars" % drink.id)
			_notes(t, taste, [&"balanced"], "%s with %s" % [drink.id, bean.id])


func test_star_thresholds(t: TestContext) -> void:
	for drink in Content.drinks():
		for row: Array in [[0.85, 3], [0.849, 2], [0.75, 2], [0.6, 2], [0.599, 1], [0.0, 1]]:
			var quality: float = row[0]
			t.equal(Taste.score(_cup(drink.id, quality)).stars, row[1], "%s stars at %s" % [drink.id, quality])


func test_three_stars_need_every_step(t: TestContext) -> void:
	for row: Array in [
		["latte", &"latte_art", 0.0, 2], ["v60", &"weigh", 0.0, 2],
		["latte", &"latte_art", 0.49, 2], ["latte", &"latte_art", 0.5, 3],
	]:
		var drink_id: String = row[0]
		var step: StringName = row[1]
		var quality: float = row[2]
		var cup := _cup(drink_id, 1.0)
		cup.record(step, StepResult.new(quality))
		t.equal(Taste.score(cup).stars, row[3], "%s with %s at %s" % [drink_id, step, quality])
	var no_art := _cup("latte", 1.0)
	no_art.record(&"latte_art", null)
	t.equal(Taste.score(no_art).stars, 2, "a missing step also prevents 3 stars")


func test_a_fault_note_prevents_three_stars(t: TestContext) -> void:
	for row: Array in [
		["espresso", {&"extract": {"seconds": 20.0, "yield_g": 36.0}}, &"sour"],
		["espresso", {&"extract": {"seconds": 35.0, "yield_g": 36.0}}, &"bitter"],
		["espresso", {&"extract": {"seconds": 27.5, "yield_g": 50.0}}, &"weak"],
		["espresso", {&"extract": {"seconds": 27.5, "yield_g": 25.0}}, &"strong"],
		["latte", {&"steam": {"temp_c": 75.0, "foam": 1.0}}, &"scalded"],
		["latte", {&"steam": {"temp_c": 40.0, "foam": 1.0}}, &"cold"],
		["latte", {&"steam": {"temp_c": 62.0, "foam": 0.2}}, &"flat_foam"],
	]:
		var drink_id: String = row[0]
		for quality: float in [0.85, 1.0]:
			var taste := Taste.score(_cup(drink_id, quality, row[1] as Dictionary))
			_notes(t, taste, [row[2]], drink_id)
			t.equal(taste.stars, 2, "%s stars at %s with the note %s" % [drink_id, quality, row[2]])


func test_no_notes_do_not_cost_a_star(t: TestContext) -> void:
	var cup := Cup.new("latte", "house")
	for step in Content.drink("latte").steps:
		cup.record(step, StepResult.new(1.0))
	var taste := Taste.score(cup)
	_notes(t, taste, [], "nothing measured")
	t.equal(taste.stars, 3, "stars without notes")


## House blend, one click too coarse: 23.9 s at the mark. A later stop brings it to 25.5 s.
func test_a_saved_shot_can_get_three_stars(t: TestContext) -> void:
	for row: Array in [[23.9, 36.0, &"sour", 2], [25.5, 38.9, &"balanced", 3]]:
		var cup := _cup("espresso", 1.0, {&"extract": {"seconds": row[0], "yield_g": row[1]}})
		cup.record(&"grind", StepResult.new(0.8, {"setting": 9}))
		var taste := Taste.score(cup)
		_notes(t, taste, [row[2]], "stopped at %s g" % row[1])
		t.equal(taste.stars, row[3], "stars, stopped at %s g" % row[1])


func test_assist_cups_get_two_stars(t: TestContext) -> void:
	for drink in Content.drinks():
		for bean in Content.beans():
			var taste := Taste.score(_cup(drink.id, Station.ASSIST_QUALITY, {}, bean.id))
			t.equal(taste.stars, 2, "%s with %s" % [drink.id, bean.id])


func test_weighted_total(t: TestContext) -> void:
	var cup := _cup("espresso", 1.0)
	cup.record(&"extract", StepResult.new(0.0, PERFECT[&"extract"]))
	t.near(Taste.score(cup).total, 1.0 - Content.drink("espresso").weights[&"extract"], 0.000001, "a bad shot costs its weight")


func test_floor(t: TestContext) -> void:
	t.equal(Taste.score(_cup("latte", 0.0)).total, 0.3, "all steps at zero")
	t.equal(Taste.score(_cup("latte", 0.2)).total, 0.3, "all steps below the floor")
	t.near(Taste.score(_cup("latte", 0.31)).total, 0.31, 0.000001, "just over the floor")


func test_missing_steps(t: TestContext) -> void:
	var empty := Taste.score(Cup.new("latte"))
	t.equal(empty.total, 0.3, "empty cup total")
	t.equal(empty.stars, 1, "empty cup stars")
	_notes(t, empty, [], "empty cup")
	var cup := Cup.new("espresso", "house")
	for step: StringName in [&"bean", &"weigh", &"grind", &"distribute", &"tamp"]:
		cup.record(step, StepResult.new(1.0, PERFECT.get(step, {}) as Dictionary))
	var taste := Taste.score(cup)
	t.near(taste.total, 1.0 - Content.drink("espresso").weights[&"extract"], 0.000001, "a missing step counts as zero")
	_notes(t, taste, [], "no shot, so no taste")
	var no_tamp := _cup("espresso", 1.0)
	no_tamp.record(&"tamp", null)
	_notes(t, Taste.score(no_tamp), [], "an incomplete cup is not balanced")


func test_unknown_drink(t: TestContext) -> void:
	Engine.print_error_messages = false
	var taste := Taste.score(Cup.new("tea"))
	Engine.print_error_messages = true
	t.equal(taste.total, 0.3, "total")
	t.equal(taste.stars, 1, "stars")
	_notes(t, taste, [], "notes")


func test_missing_or_bad_values(t: TestContext) -> void:
	for id: String in ["latte", "v60"]:
		var cup := Cup.new(id, "house")
		for step in Content.drink(id).steps:
			cup.record(step, StepResult.new(0.75))
		_notes(t, Taste.score(cup), [], "%s without values" % id)
	_notes(t, Taste.score(_cup("latte", 1.0, {&"extract": {"seconds": NAN, "yield_g": 36.0}})), [], "NaN seconds")
	_notes(t, Taste.score(_cup("latte", 1.0, {&"extract": {"seconds": "fast", "yield_g": 36.0}})), [], "text seconds")
	_notes(t, Taste.score(_cup("v60", 1.0, {}, "")), [], "v60 without a bean")


func test_unreal_brew_ratio_gives_no_note(t: TestContext) -> void:
	for row: Array in [
		["v60", {&"weigh": {"dose_g": 15.0}, &"v60": {"water_g": 0.0, "coverage": 0.0}}, "no water, dry bed"],
		["v60", {&"v60": {"water_g": 0.0, "coverage": 0.1}}, "no water"],
		["v60", {&"v60": {"water_g": 500.0}}, "no coverage value"],
		["espresso", {&"weigh": {"dose_g": 0.0}, &"extract": {"seconds": 27.5, "yield_g": 0.0}}, "no coffee, no yield"],
		["espresso", {&"extract": {"seconds": 27.5, "yield_g": 0.0}}, "no yield"],
		["espresso", {&"weigh": {}}, "no dose value"],
		["espresso", {&"extract": {"seconds": 27.5}}, "no yield value"],
		["latte", {&"steam": {"foam": 1.0}}, "no temperature value"],
		["latte", {&"steam": {"temp_c": 62.0}}, "no foam value"],
	]:
		var drink_id: String = row[0]
		_notes(t, Taste.score(_cup(drink_id, 1.0, row[1] as Dictionary)), [], "%s: %s" % [drink_id, row[2]])


func test_nothing_poured_is_not_sour_or_bitter(t: TestContext) -> void:
	for seconds: float in [0.0, 10.0, 50.0]:
		_notes(t, Taste.score(_cup("espresso", 1.0, {&"extract": {"seconds": seconds, "yield_g": 0.0}})), [], "no espresso after %s s" % seconds)
	for setting: int in [1, 20]:
		var dry := {&"grind": {"setting": setting}, &"v60": {"water_g": 0.0, "coverage": 0.0}}
		_notes(t, Taste.score(_cup("v60", 1.0, dry)), [], "no water at setting %d" % setting)
	# The grind station predicts the taste before the pour, so an unknown amount keeps the note.
	_notes(t, Taste.score(_cup("espresso", 1.0, {&"extract": {"seconds": 20.0}})), [&"sour"], "yield not measured")
	var not_brewed := _cup("v60", 1.0, {&"grind": {"setting": 20}})
	not_brewed.record(&"v60", null)
	_notes(t, Taste.score(not_brewed), [&"sour"], "water not measured")


func test_espresso_notes(t: TestContext) -> void:
	for row: Array in [
		[25.0, 36.0, [&"balanced"]], [30.0, 36.0, [&"balanced"]],
		[24.9, 36.0, [&"sour"]], [30.1, 36.0, [&"bitter"]],
		[27.5, 45.0, [&"balanced"]], [27.5, 45.1, [&"weak"]],
		[27.5, 28.8, [&"balanced"]], [27.5, 28.7, [&"strong"]],
		[20.0, 50.0, [&"sour", &"weak"]], [35.0, 20.0, [&"bitter", &"strong"]],
	]:
		var cup := _cup("espresso", 1.0, {&"extract": {"seconds": row[0], "yield_g": row[1]}})
		_notes(t, Taste.score(cup), row[2], "%s s, %s g" % [row[0], row[1]])
	_notes(t, Taste.score(_cup("espresso", 1.0, {&"weigh": {"dose_g": 14.0}})), [&"weak"], "low dose")
	_notes(t, Taste.score(_cup("espresso", 1.0, {&"weigh": {"dose_g": 24.0}})), [&"strong"], "high dose")
	_notes(t, Taste.score(_cup("espresso", 1.0, {&"weigh": {"dose_g": 0.0}})), [&"weak"], "no coffee")


func test_milk_notes(t: TestContext) -> void:
	for row: Array in [
		[70.0, 1.0, [&"balanced"]], [70.1, 1.0, [&"scalded"]],
		[62.0, 0.5, [&"balanced"]], [62.0, 0.49, [&"flat_foam"]],
		[75.0, 0.1, [&"scalded", &"flat_foam"]],
		[55.0, 1.0, [&"balanced"]], [54.9, 1.0, [&"cold"]], [20.0, 0.1, [&"cold", &"flat_foam"]],
	]:
		var cup := _cup("cappuccino", 1.0, {&"steam": {"temp_c": row[0], "foam": row[1]}})
		_notes(t, Taste.score(cup), row[2], "%s °C, foam %s" % [row[0], row[1]])


func test_v60_notes(t: TestContext) -> void:
	for row: Array in [
		[14, 240.0, 1.0, [&"balanced"]], [15, 240.0, 1.0, [&"balanced"]], [13, 240.0, 1.0, [&"balanced"]],
		[16, 240.0, 1.0, [&"sour"]], [12, 240.0, 1.0, [&"bitter"]],
		[14, 301.0, 1.0, [&"weak"]], [14, 190.0, 1.0, [&"strong"]],
		[14, 240.0, 0.81, [&"balanced"]], [14, 240.0, 0.79, [&"weak"]], [14, 240.0, 0.0, [&"weak"]],
	]:
		var cup := _cup("v60", 1.0, {&"grind": {"setting": row[0]}, &"v60": {"water_g": row[1], "coverage": row[2]}})
		_notes(t, Taste.score(cup), row[3], "setting %s, %s g, coverage %s" % [row[0], row[1], row[2]])


## Little water divided by little wet coffee is a normal ratio, but it is not a normal cup.
func test_v60_dry_coffee_is_always_weak(t: TestContext) -> void:
	for row: Array in [
		[41.0, 0.17, [&"weak"]], [120.0, 0.5, [&"weak"]], [120.0, 0.79, [&"weak"]], [190.0, 0.79, [&"weak"]], [240.0, 0.17, [&"weak"]],
		[120.0, 0.8, [&"strong"]], [240.0, 0.8, [&"balanced"]], [0.0, 0.0, []], [0.0, 0.5, []],
	]:
		var cup := _cup("v60", 1.0, {&"v60": {"water_g": row[0], "coverage": row[1]}})
		_notes(t, Taste.score(cup), row[2], "%s g, coverage %s" % [row[0], row[1]])
	var sour := _cup("v60", 1.0, {&"grind": {"setting": 20}, &"v60": {"water_g": 41.0, "coverage": 0.17}})
	_notes(t, Taste.score(sour), [&"sour", &"weak"], "a coarse grind as well")


func test_notes_are_consistent(t: TestContext) -> void:
	for seconds: float in [10.0, 25.0, 27.5, 30.0, 50.0]:
		for yield_g: float in [0.0, 20.0, 36.0, 60.0]:
			for temp_c: float in [40.0, 62.0, 80.0]:
				var notes := Taste.score(_cup("latte", 0.5, {
					&"extract": {"seconds": seconds, "yield_g": yield_g},
					&"steam": {"temp_c": temp_c, "foam": 0.6},
				})).notes
				t.check(not (&"sour" in notes and &"bitter" in notes), "not sour and bitter: %s" % [notes])
				t.check(not (&"weak" in notes and &"strong" in notes), "not weak and strong: %s" % [notes])
				t.equal(&"balanced" in notes, notes.size() == 1 and notes[0] == &"balanced", "balanced is alone: %s" % [notes])
				t.check(not (&"cold" in notes and &"scalded" in notes), "not cold and scalded: %s" % [notes])
				t.check(yield_g == 0.0 or not notes.is_empty(), "a complete cup with coffee in it has a note")


func _cup(drink_id: String, quality: float, changes: Dictionary = {}, bean_id := "house") -> Cup:
	var cup := Cup.new(drink_id, bean_id)
	var drink := Content.drink(drink_id)
	for step in drink.steps:
		var values: Dictionary = PERFECT.get(step, {})
		if step == &"weigh":
			values = {"dose_g": drink.targets["dose_g"]}
		elif step == &"grind" and bean_id != "":
			var bean := Content.bean(bean_id)
			values = {"setting": bean.grind_filter if drink_id == "v60" else bean.grind_espresso}
		cup.record(step, StepResult.new(quality, changes.get(step, values) as Dictionary))
	return cup


func _notes(t: TestContext, taste: TasteResult, expected: Array, message: String) -> void:
	t.equal(Array(taste.notes), expected, "%s: notes" % message)
