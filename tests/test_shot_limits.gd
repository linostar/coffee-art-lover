extends RefCounted
## The limits of a good shot come only from the targets of the drink: a drink with other limits
## changes the grinder, the shot, the taste note and the advice.

const FRAME := 1.0 / 60.0


## An espresso with other limits, which Content knows until _forget().
func _drink(seconds_min: float, seconds_max: float) -> Drink:
	var espresso := Content.drink("espresso")
	var drink := Drink.new()
	drink.id = "other"
	drink.steps = espresso.steps
	drink.weights = espresso.weights
	drink.targets = espresso.targets.duplicate()
	drink.targets["seconds_min"] = seconds_min
	drink.targets["seconds_max"] = seconds_max
	Content._drinks[drink.id] = drink
	return drink


func _forget() -> void:
	Content._drinks.erase("other")


## A perfect cup up to the shot, with this grind (the ideal is 8).
func _cup(drink: Drink, setting: int) -> Cup:
	var cup := Cup.new(drink.id, "house")
	for step in drink.steps:
		cup.record(step, StepResult.new(1.0, {}))
	cup.record(&"weigh", StepResult.new(1.0, {"dose_g": 18.0}))
	cup.record(&"grind", StepResult.new(1.0, {"setting": setting}))
	return cup


func _text(station: Station, id: String) -> String:
	return station.get_node("%" + id).get("text")


## Plays the shot up to `stop_g`, records it in the cup and returns the line of the station.
func _play(station: ExtractStation, drink: Drink, cup: Cup, stop_g: float) -> String:
	station.begin({"drink": drink, "bean": Content.bean("house"), "cup": cup})
	station._on_action()
	while station.is_pouring() and station.rules.yield_g < stop_g:
		station.advance(FRAME)
	station._on_action()
	cup.record(&"extract", StepResult.new(station.rules.quality(), {"seconds": station.rules.seconds, "yield_g": station.rules.yield_g}))
	return _text(station, "Message")


func test_station_taste_and_advice_follow(t: TestContext) -> void:
	var station := (load("res://scenes/stations/extract.tscn") as PackedScene).instantiate() as ExtractStation
	station.set_process(false)
	t.tree.root.add_child(station)
	for limits: Vector2 in [Vector2(25, 30), Vector2(35, 40)]:
		var drink := _drink(limits.x, limits.y)
		var where := "%s s" % limits
		var good := _cup(drink, 8)
		var line := _play(station, drink, good, 36.0)
		t.equal(_text(station, "Good"), "Good: %d to %d s" % [limits.x, limits.y], where + ": the label")
		t.near(station.rules.seconds, (limits.x + limits.y) / 2.0, 0.5, where + ": the ideal shot is in the middle")
		t.check("balanced" in line, "%s: %s" % [where, line])
		t.equal(Taste.score(good).notes, [&"balanced"] as Array[StringName], where + ": the note")
		t.equal(CupAdvice.of(good, ""), {}, where + ": no advice")
		# One click too fine is too slow, and a stop at the upper limit saves it.
		var slow := _cup(drink, 7)
		line = _play(station, drink, slow, 36.0)
		t.check("bitter" in line and "just before %d s" % limits.y in line, "%s: %s" % [where, line])
		t.equal(Taste.score(slow).notes, [&"bitter"] as Array[StringName], where + ": the note of a slow shot")
		var early := _cup(drink, 9)
		line = _play(station, drink, early, 28.0)
		t.check("%d s" % limits.x in line, "%s: %s" % [where, line])
		var advice := CupAdvice.of(early, "")
		t.equal(advice.get("step"), &"extract", where + ": the stop")
		t.check("Let it run to %d s" % limits.x in advice.get("action", ""), "%s: %s" % [where, advice])
	station.free()
	_forget()


## Only the upper limit is other: the same 32 s are bitter, and then good.
func test_one_changed_limit_is_enough(t: TestContext) -> void:
	for row: Array in [[30.0, &"bitter"], [36.0, &"balanced"]]:
		var drink := _drink(25.0, row[0] as float)
		var cup := _cup(drink, 8)
		cup.record(&"extract", StepResult.new(1.0, {"seconds": 32.0, "yield_g": 36.0}))
		t.equal(Taste.score(cup).notes, [row[1]] as Array[StringName], "up to %s s" % row[0])
		t.equal(CupAdvice.of(cup, "").is_empty(), row[1] == &"balanced", "the advice up to %s s" % row[0])
	_forget()


## A marker is in the good zone when its test is balanced, also with wide and uneven limits.
func test_the_grinder_follows(t: TestContext) -> void:
	var station := (load("res://scenes/stations/grind.tscn") as PackedScene).instantiate() as GrindStation
	t.tree.root.add_child(station)
	for limits: Vector2 in [Vector2(25, 30), Vector2(35, 40), Vector2(20, 36)]:
		station.begin({"drink": _drink(limits.x, limits.y), "bean": Content.bean("house")})
		t.check("%d to %d s" % [limits.x, limits.y] in _text(station, "Instruction"), _text(station, "Instruction"))
		t.equal(station._taste(station._ideal), &"balanced", "%s: the ideal" % limits)
		station._pop = 1.0
		var zone := station.good_zone()
		for setting in range(3, 14):
			station._tests = [setting]
			var x := station._marker_tip(0).x
			t.equal(x > zone.position.x and x < zone.end.x, station._taste(setting) == &"balanced", "%s: setting %d" % [limits, setting])
	station.free()
	_forget()
