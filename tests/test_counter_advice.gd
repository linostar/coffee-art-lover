extends RefCounted
## CupAdvice over a grid of cups: the action that the result names really helps, and it is the
## action that the station named.

const EXTRACT := preload("res://scenes/stations/extract.tscn")
const V60 := preload("res://scenes/stations/v60.tscn")
const STEAM := preload("res://scenes/stations/steam.tscn")
const IDEAL_SECONDS := 27.5


func _window(error: float, window: float) -> float:
	return clampf(1.0 - (absf(error) - window) / (window * 2.0), 0.0, 1.0)


func _seconds(cup: Cup, grams: float) -> float:
	return _full(cup) * (0.15 + 0.85 * grams / 36.0)


## The time of the shot up to the mark.
func _full(cup: Cup) -> float:
	return Extraction.shot_seconds(cup.result(&"grind").values["setting"], Content.bean(cup.bean_id).grind_espresso, cup.result(&"weigh").values["dose_g"])


func _weigh(cup: Cup, grams: float) -> void:
	var recipe: float = Content.drink(cup.drink_id).targets["dose_g"]
	cup.record(&"weigh", StepResult.new(_window(grams - recipe, 0.5), {"dose_g": grams}))


func _grind(cup: Cup, setting: int) -> void:
	var bean := Content.bean(cup.bean_id)
	var ideal := bean.grind_filter if cup.drink_id == "v60" else bean.grind_espresso
	cup.record(&"grind", StepResult.new(GrindStation.QUALITY[mini(absi(setting - ideal), 4)], {"setting": setting}))


func _stop(cup: Cup, grams: float) -> void:
	cup.record(&"extract", StepResult.new(_window(grams - 36.0, 3.8), {"seconds": _seconds(cup, grams), "yield_g": grams}))


func _pour(cup: Cup, water: float, coverage: float, quality := -1.0) -> void:
	cup.record(&"v60", StepResult.new(_pour_quality(water, coverage) if quality < 0.0 else quality, {"water_g": water, "coverage": coverage}))


## The rule of the v60 station, for a pour without high water.
func _pour_quality(water: float, coverage: float) -> float:
	var poured := minf(water / 240.0, 1.0)
	var lost := 0.3 * (1.0 - _window(water - 240.0, 15.0)) + (1.0 - poured) * 0.7
	return maxf(1.0 - lost - poured * 0.5 * clampf(inverse_lerp(0.03, 0.5, 1.0 - coverage), 0.0, 1.0), 0.0)


## A perfect cup.
func _cup(drink_id: String, bean_id := "house") -> Cup:
	var drink := Content.drink(drink_id)
	var bean := Content.bean(bean_id)
	var cup := Cup.new(drink_id, bean_id, "whole" if drink.uses_milk else "")
	cup.record(&"bean", StepResult.new(1.0, {"bean_id": bean_id}))
	_weigh(cup, drink.targets["dose_g"])
	_grind(cup, bean.grind_filter if drink_id == "v60" else bean.grind_espresso)
	if drink_id == "v60":
		_pour(cup, 240.0, 1.0)
		return cup
	cup.record(&"distribute", StepResult.new(1.0, {"clumps_left": 0}))
	cup.record(&"tamp", StepResult.new(1.0, {"tilt_deg": 0.0, "pressure": 1.0}))
	_stop(cup, 36.0)
	if &"steam" in drink.steps:
		cup.record(&"steam", StepResult.new(1.0, {"temp_c": 62.5, "foam": 0.65 if drink_id == "latte" else 1.0}))
		cup.record(&"latte_art", StepResult.new(1.0, {"pattern": "heart", "match": 1.0}))
	if &"ice" in drink.steps:
		cup.record(&"ice", StepResult.new(1.0, {"fill": 1.0}))
	if &"build" in drink.steps:
		cup.record(&"build", StepResult.new(1.0, {"layers_correct": 2, "layers_total": 2}))
	return cup


func _copy(cup: Cup) -> Cup:
	var copy := Cup.new(cup.drink_id, cup.bean_id, cup.milk_id)
	for step in Content.drink(cup.drink_id).steps:
		if cup.result(step) != null:
			copy.record(step, cup.result(step))
	return copy


## The same cup again, by a player who does what the words say, and nothing else.
func _obey(t: TestContext, cup: Cup, advice: Dictionary) -> Cup:
	var next := _copy(cup)
	var action: String = advice["action"]
	var is_v60 := cup.drink_id == "v60"
	var bean := Content.bean(cup.bean_id)
	var grams: float = cup.result(&"extract").values.get("yield_g", 0.0) if not is_v60 else 0.0
	if "Grind" in action:
		var ideal := bean.grind_filter if is_v60 else bean.grind_espresso
		var setting: int = cup.result(&"grind").values["setting"]
		t.equal("finer" in action, setting > ideal, "'%s' with setting %d for %d" % [action, setting, ideal])
		_grind(next, ideal)
	elif "Weigh" in action:
		var recipe: float = Content.drink(cup.drink_id).targets["dose_g"]
		t.check("%d g" % roundi(recipe) in action, "'%s' names the dose" % action)
		_weigh(next, recipe)
	elif " mark" in action and advice["step"] == &"extract":
		t.equal("Let it run" in action, grams < 36.0, "'%s' at %.1f g" % [action, grams])
		grams = 36.0
	elif advice["step"] == &"extract":
		var goal := 25.0 if "25 s" in action else 29.99
		t.check("25 s" in action or "30 s" in action, "'%s' says when to stop" % action)
		grams = 36.0 * (goal / _full(cup) - 0.15) / 0.85
	elif "Pour up to" in action or "Stop at 240 g" in action:
		var water: float = cup.result(&"v60").values["water_g"]
		t.equal("up to" in action, water < 240.0, "'%s' at %.0f g" % [action, water])
		_pour(next, 240.0, cup.result(&"v60").values["coverage"])
	elif "spiral" in action:
		_pour(next, cup.result(&"v60").values["water_g"], 1.0)
	else:
		next.record(advice["step"], _cup(cup.drink_id, cup.bean_id).result(advice["step"]))
	if not is_v60:
		_stop(next, grams)
	return next


func _faults(taste: TasteResult) -> int:
	return taste.notes.filter(func(note: StringName) -> bool: return note != &"balanced").size()


## Checks one cup. Returns the advice.
func _check(t: TestContext, cup: Cup, where: String) -> Dictionary:
	var before := Taste.score(cup)
	var advice := CupAdvice.of(cup, "heart")
	if before.stars == 3:
		t.equal(advice, {}, where + ": nothing to say about 3 stars")
		return advice
	if not advice.has_all(["step", "cause", "action"]):
		t.check(false, "%s: %d stars, %s, but no reason" % [where, before.stars, before.notes])
		return {"step": &"", "cause": "", "action": ""}
	where += ": '%s %s'" % [advice["cause"], advice["action"]]
	t.check(advice["cause"] != "" and advice["action"] != "", where)
	t.check("%" not in advice["cause"] + advice["action"], where + ": no open format")
	var after := Taste.score(_obey(t, cup, advice))
	t.check(after.stars >= before.stars and after.total >= before.total - 0.0001, "%s makes it worse: %.3f to %.3f" % [where, before.total, after.total])
	t.check(after.total > before.total + 0.0001 or _faults(after) < _faults(before), "%s does not help: %.3f %s to %.3f %s" % [where, before.total, before.notes, after.total, after.notes])
	return advice


func test_the_examples_of_the_review(t: TestContext) -> void:
	var early := _cup("espresso")
	_stop(early, 26.0)
	var light := _cup("espresso")
	_weigh(light, 13.0)
	_stop(light, 36.0)
	var late := _cup("espresso")
	_stop(late, 42.0)
	var heavy := _cup("espresso")
	_weigh(heavy, 23.0)
	_stop(heavy, 36.0)
	var thin := _cup("v60")
	_weigh(thin, 12.0)
	_pour(thin, 238.0, 0.98)
	var short := _cup("v60")
	_pour(short, 170.0, 0.7)
	for case: Array in [
		[early, "early", "Let it run to the 36 g mark"], [light, "Too little coffee: 13 g", "Weigh 18 g"],
		[late, "too long", "36 g mark"], [heavy, "Too much coffee: 23 g", "Weigh 18 g"],
		[thin, "Too little coffee: 12 g", "Weigh 15 g"], [short, "170 g", "Pour up to 240 g"],
	]:
		var advice := _check(t, case[0] as Cup, case[1] as String)
		t.check(case[1] as String in advice["cause"], "the cause '%s', got '%s'" % [case[1], advice["cause"]])
		t.check(case[2] as String in advice["action"], "the action '%s', got '%s'" % [case[2], advice["action"]])


## Every shot from every grind, dose and stop. The station speaks about the same shot.
func test_every_espresso(t: TestContext) -> void:
	var station: ExtractStation = EXTRACT.instantiate()
	t.tree.root.add_child(station)
	var spoken := 0
	for bean in Content.beans():
		for off in range(-5, 6):
			for dose in range(12, 25):
				var cup := _cup("espresso", bean.id)
				_weigh(cup, dose)
				_grind(cup, bean.grind_espresso + off)
				station.begin({"cup": cup, "bean": bean, "drink": Content.drink("espresso")})
				for half_grams in range(20, 109, 3):
					var grams := half_grams / 2.0
					_stop(cup, grams)
					var where := "%s, grind %+d, %d g, stop at %.1f g" % [bean.id, off, dose, grams]
					var advice := _check(t, cup, where)
					if advice.is_empty():
						continue
					var action: String = advice["action"]
					station.seconds = cup.result(&"extract").values["seconds"]
					station.yield_g = grams
					station._progress = station.seconds / _full(cup)
					var line := station._cause()
					for pair: Array in [["finer", "coarser"], ["coarser", "finer"]]:
						t.check(not (pair[0] as String in action and "rind %s" % pair[1] in line), "%s: '%s' against the station: '%s'" % [where, action, line])
					if _faults(Taste.score(cup)) > 0:
						spoken += 1
						var key := "rind finer" if "finer" in action else "rind coarser" if "coarser" in action else "eigh 18 g" if "Weigh" in action else action.trim_suffix(".").right(9)
						t.check(key in line, "%s: '%s', but the station says '%s'" % [where, action, line])
	t.check(spoken > 1000, "many shots with a fault: %d" % spoken)
	station.free()


func test_every_v60(t: TestContext) -> void:
	for off in range(-5, 6):
		for dose in range(9, 22):
			for water in range(60, 321, 20):
				for wet in range(2, 11):
					var cup := _cup("v60")
					_grind(cup, Content.bean("house").grind_filter + off)
					_weigh(cup, dose)
					_pour(cup, water, wet / 10.0)
					var where := "grind %+d, %d g, %d g of water, coverage %.1f" % [off, dose, water, wet / 10.0]
					var advice := _check(t, cup, where)
					var notes := Taste.score(cup).notes
					if &"weak" in notes and not advice.is_empty():
						t.check("Too much coffee" not in advice["cause"], "%s: thin, but '%s'" % [where, advice["cause"]])
					if &"strong" in notes and not advice.is_empty():
						t.check("Too little coffee" not in advice["cause"], "%s: strong, but '%s'" % [where, advice["cause"]])


## With a good dose and grind, the result says what the station said about the pour.
func test_v60_agrees_with_the_station(t: TestContext) -> void:
	var station: V60Station = V60.instantiate()
	t.tree.root.add_child(station)
	station.begin({"drink": Content.drink("v60")})
	var seen := {}
	for water in range(60, 321, 13):
		for lost in range(0, 9):
			for cause: StringName in [&"dry", &"hole", &"wall", &"channel"]:
				# High water always makes holes at the wall, and nothing else does.
				for over: float in [60.0] if cause == &"wall" else [0.0]:
					station.brew.water_g = water
					station.brew.over_g = over
					var missed: Dictionary[StringName, float] = {&"dry": 0.0, &"hole": 0.0, &"wall": 0.0, &"channel": 0.0}
					missed[cause] = lost / 10.0
					station.brew._missed = missed
					var fault := station._fault()
					if fault == &"":
						continue
					var cup := _cup("v60")
					_pour(cup, water, station.brew.coverage(), station.quality())
					if Taste.score(cup).stars == 3:
						continue
					var action: String = CupAdvice.of(cup, "heart").get("action", "")
					var words: Array = {&"too_much": ["Stop at"], &"too_little": ["Pour up to"], &"wall": ["Lift"]}.get(fault, ["spiral"])
					seen[fault] = true
					t.check(words.any(func(word: String) -> bool: return word in action), "%d g, %s %d, over %d: '%s', but the station says %s" % [water, cause, lost, over, action, fault])
	t.equal(seen.size(), 6, "all causes of the station: %s" % [seen.keys()])
	station.free()


func test_every_milk(t: TestContext) -> void:
	var station := _steam_station(t)
	for drink_id: String in ["latte", "cappuccino"]:
		for temp in range(20, 96, 3):
			for tenth in range(0, 11):
				for grams: float in [26.0, 36.0]:
					var cup := _cup(drink_id)
					_stop(cup, grams)
					var foam := tenth / 10.0
					_jug(station, cup, temp, foam, &"_bubbles", 0.0)
					var advice := _check(t, cup, "%s, %d °C, foam %.1f, %.0f g" % [drink_id, temp, foam, grams])
					if advice.get("step", &"") == &"steam":
						if temp > 70:
							t.check("hot" in advice["cause"], "%d °C: %s" % [temp, advice["cause"]])
						if temp < 55:
							t.check("60 °C" in advice["action"], "%d °C: %s" % [temp, advice["action"]])
	station.free()


func _steam_station(t: TestContext, tolerance := 1.0) -> SteamStation:
	var station: SteamStation = STEAM.instantiate()
	station.tolerance_scale = tolerance
	t.tree.root.add_child(station)
	return station


## A real jug from the station into the cup. `part` of the foam is `rough`: _bubbles, _torn or _splashed.
## Returns the last line of the station.
func _jug(station: SteamStation, cup: Cup, celsius: float, foam: float, rough: StringName, part: float) -> String:
	station.begin({"drink": Content.drink(cup.drink_id), "milk": Content.milk(cup.milk_id)})
	station.temp_c = celsius
	station.foam = foam
	station.set(rough, foam * part)
	var line := station.verdict(celsius, foam, station.coarse())
	station.finished.connect(func(result: StepResult) -> void: cup.record(&"steam", result), CONNECT_ONE_SHOT)
	station._on_done()
	return line


## A balanced cup without 3 stars has a reason too: the weakest step.
func test_the_weakest_step_gives_the_reason(t: TestContext) -> void:
	var cases := {
		&"bean": [0.0, {"bean_id": "house"}, "bean"],
		&"weigh": [0.0, {"dose_g": 17.0}, "Too little coffee: 17 g"],
		&"distribute": [0.2, {"clumps_left": 4}, "lumps"],
		&"tamp": [0.3, {"tilt_deg": 6.0, "pressure": 1.0}, "tilted"],
		&"latte_art": [0.1, {"pattern": "", "match": 0.1}, "pattern"],
		&"ice": [0.4, {"fill": 0.4}, "gaps"],
		&"build": [0.0, {"layers_correct": 0, "layers_total": 2}, "layer"],
	}
	for step: StringName in cases:
		for drink in Content.drinks():
			if step not in drink.steps or drink.id == "v60":
				continue
			var cup := _cup(drink.id)
			cup.record(step, StepResult.new(cases[step][0], cases[step][1]))
			var where := "%s, bad %s" % [drink.id, step]
			t.equal(Taste.score(cup).notes, [&"balanced"] as Array[StringName], where)
			var advice := _check(t, cup, where)
			t.equal(advice.get("step"), step, where + ": the step")
			t.check(cases[step][2] as String in advice.get("cause", ""), "%s: '%s'" % [where, advice.get("cause")])
	var pressed := _cup("espresso")
	pressed.record(&"tamp", StepResult.new(0.4, {"tilt_deg": 0.0, "pressure": 1.4}))
	t.check("too hard" in CupAdvice.of(pressed, "heart").get("cause", ""), "a hard tamp")
	pressed.record(&"tamp", StepResult.new(0.4, {"tilt_deg": 0.0, "pressure": 0.5}))
	t.check("soft" in CupAdvice.of(pressed, "heart").get("cause", ""), "a soft tamp")
	var ice := _cup("iced_latte")
	ice.record(&"ice", StepResult.new(0.3, {"fill": 1.0}))
	t.check("above the line" in CupAdvice.of(ice, "heart").get("cause", ""), "too much ice")
	var two := _cup("espresso")
	two.record(&"distribute", StepResult.new(0.2, {"clumps_left": 4}))
	two.record(&"tamp", StepResult.new(0.45, {"tilt_deg": 3.0, "pressure": 1.0}))
	t.equal(CupAdvice.of(two, "heart").get("step"), &"distribute", "the weaker of two")


func test_assist_is_praised(t: TestContext) -> void:
	for drink in Content.drinks():
		var cup := _cup(drink.id)
		for step in drink.steps:
			cup.record(step, StepResult.new(Station.ASSIST_QUALITY, cup.result(step).values))
		var advice := CupAdvice.of(cup, "heart")
		t.equal(Taste.score(cup).stars, 2, drink.id)
		t.check("Assist makes a good cup" in advice.get("cause", "") and "own hands" in advice.get("action", ""), "%s: %s" % [drink.id, advice])
		# One bad step by hand is a better reason.
		_weigh(cup, 5.0)
		t.check("Assist" not in CupAdvice.of(cup, "heart").get("cause", "Assist"), "%s: a real mistake comes first" % drink.id)


func test_a_step_that_is_missing_is_no_crash(t: TestContext) -> void:
	for drink in Content.drinks():
		for step in drink.steps:
			var cup := Cup.new(drink.id, "house")
			for other in drink.steps:
				if other != step:
					cup.record(other, _cup(drink.id).result(other))
			t.check(CupAdvice.of(cup, "heart").get("cause", "") != "", "%s without %s" % [drink.id, step])
		t.check(CupAdvice.of(Cup.new(drink.id), "heart").get("cause", "") != "", "an empty " + drink.id)


## By hand, the quality of an Assist press can also come from a real mistake.
func test_a_mistake_with_the_quality_of_assist(t: TestContext) -> void:
	var cup := _cup("v60")
	_grind(cup, 15)
	_pour(cup, 280.0, 1.0)
	t.near(cup.result(&"v60").quality, Station.ASSIST_QUALITY, 0.0001, "280 g of water")
	t.check("Too much water: 280 g" in CupAdvice.of(cup, "heart").get("cause", ""), "the water, not Assist")


## A pattern that is there is never called missing. For a wrong one, the counter names the order.
func test_a_pattern_in_the_cup_is_not_missing(t: TestContext) -> void:
	for drink_id: String in ["latte", "cappuccino"]:
		for pattern: String in PourPattern.IDS:
			var cup := _cup(drink_id)
			cup.record(&"latte_art", StepResult.new(PourPattern.NOT_WANTED, {"pattern": pattern, "match": 1.0}))
			t.equal(Taste.score(cup).stars, 2, "the wrong pattern costs a star")
			var art := "tulip" if pattern != "tulip" else "heart"
			t.equal(CupAdvice.of(cup, art), {}, "a %s for a %s: no reason in the cup itself" % [pattern, art])
		# The right one, but not a very good one, in a cup that is a little weak in all steps.
		var plain := _cup(drink_id)
		for step in Content.drink(drink_id).steps:
			plain.record(step, StepResult.new(0.8, plain.result(step).values))
		plain.record(&"latte_art", StepResult.new(0.77, {"pattern": "heart", "match": 0.55}))
		var advice := CupAdvice.of(plain, "heart")
		t.equal(advice.get("step"), &"latte_art", "the weakest step")
		t.check("heart" in advice.get("cause", "") and "no clear" not in advice["cause"], "it names the heart: %s" % advice)
		plain.record(&"latte_art", StepResult.new(0.4, {"pattern": "", "match": 0.0}))
		t.check("no clear pattern" in CupAdvice.of(plain, "tulip").get("cause", ""), "a tulip ordered, and no pattern")


## Nobody asked for a pattern, so its absence is no reason.
func test_a_free_pour_is_never_blamed(t: TestContext) -> void:
	for quality: float in [0.0, 0.35, 0.49, 0.6]:
		var cup := _cup("latte")
		cup.record(&"latte_art", StepResult.new(quality, {"pattern": "", "match": 0.0}))
		if quality < 0.5:
			var tip := CupAdvice.of(cup, "")
			t.check("your own" in tip.get("cause", "") and tip.get("action", "") != "", "%.2f: a friendly tip, got %s" % [quality, tip])
			t.check("no clear" not in tip.get("cause", "no clear"), "%.2f: no blame, got %s" % [quality, tip])
		_weigh(cup, 17.0)
		cup.record(&"tamp", StepResult.new(0.1, {"tilt_deg": 6.0, "pressure": 1.0}))
		if quality <= 0.1 or Taste.score(cup).stars < 3:
			var advice := CupAdvice.of(cup, "")
			t.equal(advice.get("step"), &"tamp", "%.2f: the next weakest step, got %s" % [quality, advice])


## Each line of the station, and the words that the card then has: in the cause, and in the action.
const MILK_WORDS := {
	"Too hot": ["got too hot", "60 to 65 °C"], "A little too hot": ["a little too hot", "60 to 65 °C"],
	"Not hot yet": ["not hot yet", "until 60 °C"], "Almost": ["not hot yet", "until 60 °C"],
	"Big bubbles: splutter": ["Splutter", "under the surface"], "Big bubbles: warm milk": ["Warm milk", "Go deeper at 40 °C"],
	"Big bubbles: roll": ["big bubbles", "Roll longer"], "Thin foam": ["thin", "more air"], "Too much foam": ["too much foam", "less air"],
}


## The card and the steam station speak about the same jug, and name the same main cause.
func test_milk_agrees_with_the_station(t: TestContext) -> void:
	var seen := {}
	for tolerance: float in [1.0, 1.5]:
		var station := _steam_station(t, tolerance)
		for drink_id: String in ["latte", "cappuccino"]:
			for milk: String in ["whole", "oat"]:
				for foam_step in 14:
					for rough: StringName in [&"_bubbles", &"_torn", &"_splashed"]:
						for part: float in [0.0, 0.2, 0.5]:
							for celsius: float in [50.0, 57.0, 59.0, 62.5, 65.9, 67.0, 75.0]:
								var cup := _cup(drink_id)
								cup.milk_id = milk
								# A second weak step, so that a middle jug costs a star too.
								cup.record(&"weigh", StepResult.new(0.45, {"dose_g": 17.0}))
								var line := _jug(station, cup, celsius, foam_step * 0.1, rough, part)
								var advice := CupAdvice.of(cup, "heart")
								if advice.get("step") != &"steam":
									continue
								var where := "%s, %s, tolerance %.1f, foam %.1f, %s %.1f, %.1f °C: '%s %s', the station says '%s'" % [
									drink_id, milk, tolerance, foam_step * 0.1, rough, part, celsius, advice["cause"], advice["action"], line]
								var starts := MILK_WORDS.keys().filter(func(start: String) -> bool: return line.begins_with(start))
								t.equal(starts.size(), 1, where + ": a known line")
								if starts.size() == 1:
									seen[starts[0]] = true
									var words: Array = MILK_WORDS[starts[0]]
									t.check((words[0] as String) in advice["cause"] and (words[1] as String) in advice["action"], where)
		station.free()
	t.equal(seen.size(), MILK_WORDS.size(), "all lines are in the grid: %s" % [seen.keys()])


## The two cups of the review: a splutter and a good roll, stopped in the green zone or just over it.
func test_a_splutter_is_named_on_the_card(t: TestContext) -> void:
	var station := _steam_station(t)
	for milk: String in ["whole", "oat"]:
		for celsius: float in [59.0, 62.0, 65.9]:
			var cup := _cup("latte")
			cup.milk_id = milk
			_jug(station, cup, celsius, 0.65, &"_splashed", 0.5)
			var advice := CupAdvice.of(cup, "heart")
			t.check("Splutter" in advice.get("cause", ""), "%s, %.1f °C: the cause is '%s'" % [milk, celsius, advice.get("cause")])
			t.check("under the surface" in advice.get("action", "") and "Add" not in advice.get("action", "Add"), "how to avoid it: '%s'" % advice.get("action"))
	station.free()


## The card knows why there is no pattern, in the words of the station.
func test_art_agrees_with_the_station(t: TestContext) -> void:
	for fault: StringName in LatteArtStation.CAUSES.keys() + LatteArtStation.NEXT.keys():
		var cup := _cup("latte")
		cup.record(&"latte_art", StepResult.new(0.3, {"pattern": "", "match": 0.0, "fault": fault}))
		var advice := CupAdvice.of(cup, "tulip")
		t.equal(advice.get("step"), &"latte_art", "the step for %s" % fault)
		if LatteArtStation.CAUSES.has(fault):
			t.equal(advice.get("cause"), LatteArtStation.CAUSES[fault][0], "%s: the cause" % fault)
			t.equal((advice.get("action", "") as String).to_lower(), (LatteArtStation.CAUSES[fault][1] as String).to_lower() + ".", "%s: the action" % fault)
		else:
			t.check("not finished" in advice.get("cause", ""), "%s: %s" % [fault, advice])
		t.check("your own" in CupAdvice.of(cup, "").get("cause", ""), "%s: nobody asked for a pattern" % fault)


## What the reviewer did: a cappuccino with air up to the top, then a good roll.
func test_the_reported_foam_is_not_cut(t: TestContext) -> void:
	var station: SteamStation = STEAM.instantiate()
	var results: Array[StepResult] = []
	station.finished.connect(func(result: StepResult) -> void: results.append(result))
	t.tree.root.add_child(station)
	for foam: float in [0.65, 1.0, 1.3]:
		station.begin({"drink": Content.drink("cappuccino")})
		station.temp_c = 62.5
		station.foam = foam
		station._on_done()
		t.near(results[-1].values["foam"] as float, foam, 0.001, "silky foam")
	t.equal(Taste.score(_with_steam(results[-1])).notes, [&"balanced"] as Array[StringName], "much foam is no taste fault")
	station.free()


func _with_steam(result: StepResult) -> Cup:
	var cup := _cup("cappuccino")
	cup.record(&"steam", result)
	return cup


func test_a_wrong_bean_has_more_than_one_sentence(t: TestContext) -> void:
	var wish := Order.new()
	wish.drink_id = "latte"
	wish.bean_id = "yirgacheffe"
	wish.clues = [{"text": "I put lemon in everything.", "likes": ["citrus"]}]
	for art: String in ["", "tulip"]:
		wish.art = art
		var lines := {}
		for number in 6:
			var line := Counter.reaction(wish, _cup("latte"), 2, number)
			lines[line] = true
			t.check("citrus" in line and (art != "" or "Thank you" in line), line)
			t.check(art == "" or "this heart" in line, "the pattern in the cup: " + line)
		t.check(lines.size() >= 2 if art == "" else lines.size() >= 1, "%d sentences" % lines.size())


## A wrong pattern on the card: the text of the counter, and not a false reason.
func test_the_card_names_a_wrong_pattern(t: TestContext) -> void:
	var counter: Counter = (load("res://scenes/counter/counter.tscn") as PackedScene).instantiate()
	t.tree.root.add_child(counter)
	counter.start()
	var card := func(wish: Order, served: Cup) -> String:
		counter._order = wish
		counter._cup = served
		counter._show_result()
		return (counter.get_node("%Advice") as Label).text
	var order := Order.new()
	order.drink_id = "latte"
	order.art = "tulip"
	var cup := _cup("latte")
	cup.record(&"latte_art", StepResult.new(PourPattern.NOT_WANTED, {"pattern": "heart", "match": 1.0}))
	var words: String = card.call(order, cup)
	t.check("The order was a tulip" in words and "no clear pattern" not in words, "a heart for a tulip: '%s'" % words)
	# Shapes without a name, from almost nothing to a tidy one, with a second weak step and without.
	for quality: float in [0.0, 0.3, 0.45, 0.6]:
		for dose: float in [18.0, 17.0]:
			for art: String in ["", "tulip"]:
				order.art = art
				_weigh(cup, dose)
				cup.record(&"latte_art", StepResult.new(quality, {"pattern": "", "match": 0.0}))
				words = card.call(order, cup)
				var where := "'%s' ordered, no pattern of quality %.2f, %.0f g: '%s'" % [art, quality, dose, words]
				var is_dose := quality > cup.result(&"weigh").quality
				t.equal("no clear pattern" in words, art != "" and quality < 0.5 and not is_dose, where)
				t.check(words != "" or (counter.get_node("%Stars") as Control).accessibility_name.begins_with("3"), where + ": a reason")
	counter.free()
