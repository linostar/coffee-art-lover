extends RefCounted
## The steam station: air first, then a roll, then stop in the green zone.

const SCENE := "res://scenes/stations/steam.tscn"
const FINGER := 1834729
const FRAME := 1.0 / 60.0
## Coarse frames for the long searches. test_frame_rate shows that they give the same result.
const LONG_FRAME := 1.0 / 20.0
## Depths of the wand under the surface, in jug heights.
const IN_HISS := 0.05
const IN_ROLL := 0.2
const SIDE := 0.5
## Enough players for a stable share, and still fast.
const HUMANS := 40
const HUMAN_FRAME := 1.0 / 30.0

var _results: Array[StepResult] = []
var _finger := Vector2.ZERO


func _station(t: TestContext, params: Dictionary = {}, assist := false) -> SteamStation:
	var station := (load(SCENE) as PackedScene).instantiate() as SteamStation
	station.assist = assist
	station.finished.connect(func(result: StepResult) -> void: _results.append(result))
	t.tree.root.add_child(station)
	station.set_process(false)
	station.begin(params)
	return station


func _order(drink: String, milk: String) -> Dictionary:
	return {"drink": Content.drink(drink), "milk": Content.milk(milk)}


func _orders() -> Array[Dictionary]:
	return [_order("latte", "whole"), _order("latte", "oat"), _order("cappuccino", "whole"), _order("cappuccino", "oat")]


func _name(params: Dictionary) -> String:
	return "%s, %s" % [(params["drink"] as Drink).id, (params["milk"] as Milk).id]


func _touch(pressed: bool, at: Vector2, index := FINGER) -> InputEventScreenTouch:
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


func _press(station: SteamStation) -> void:
	_finger = Vector2(700, 400)
	station.feed(_touch(true, _finger))


func _release(station: SteamStation) -> void:
	station.feed(_touch(false, _finger))


## Drags the wand by a distance in jug coordinates (x -1..1, y 0..1 from the bottom).
func _move_by(station: SteamStation, by: Vector2) -> void:
	_finger += Vector2(by.x * SteamStation.JUG.size.x / 2.0, -by.y * SteamStation.JUG.size.y)
	station.feed(_drag(_finger))


func _depth(station: SteamStation) -> float:
	return station.rules.level() - station.rules.tip.y


func _hold_at(station: SteamStation, depth: float, side: float) -> void:
	_move_by(station, Vector2(side - station.rules.tip.x, _depth(station) - depth))


## Keeps the wand at one depth under the rising surface until `until` is true.
func _steam(station: SteamStation, depth: float, side: float, until: Callable, frame := FRAME) -> void:
	for i in int(60.0 / frame):
		if until.call():
			return
		_hold_at(station, depth, side)
		station.advance(frame)


func _is_hot(station: SteamStation, celsius := 62.5) -> Callable:
	return func() -> bool: return station.rules.temp_c >= celsius


## The correct technique.
func _play_well(station: SteamStation, frame := FRAME) -> void:
	_press(station)
	_steam(station, IN_HISS, 0.0, func() -> bool: return station.rules.foam >= station.rules.target - 0.03, frame)
	_steam(station, IN_ROLL, SIDE, _is_hot(station), frame)
	_release(station)


func _button(station: SteamStation, button: String) -> Button:
	return station.get_node("%" + button) as Button


func _done(station: SteamStation) -> StepResult:
	_button(station, "Done").pressed.emit()
	return _results[-1] if not _results.is_empty() else StepResult.new()


func _message(station: SteamStation) -> String:
	return (station.get_node("%Message") as Label).text


## The taste notes of a cup in which only the steam result can cause a fault.
func _notes(params: Dictionary, result: StepResult) -> Array[StringName]:
	var cup := Cup.new()
	cup.drink_id = (params["drink"] as Drink).id
	cup.bean_id = "house"
	cup.milk_id = (params["milk"] as Milk).id
	cup.record(&"weigh", StepResult.new(1.0, {"dose_g": 18.0}))
	cup.record(&"extract", StepResult.new(1.0, {"seconds": 27.5, "yield_g": 36.0}))
	cup.record(&"steam", result)
	return Taste.score(cup).notes


func test_perfect_play(t: TestContext) -> void:
	for params in _orders():
		var station := _station(t, params)
		_play_well(station)
		var line := _message(station)
		t.equal(_results.size(), 0, "a release does not finish the step")
		var result := _done(station)
		t.equal(_results.size(), 1, "Done finishes the step")
		t.check(result.quality >= 0.95, "%s: quality %.3f" % [_name(params), result.quality])
		t.near(result.values.get("temp_c", 0.0) as float, 62.5, 0.5, "%s: temperature" % _name(params))
		t.equal(_notes(params, result), [] as Array[StringName], "%s: no fault note" % _name(params))
		t.check("silky" in line, "%s: the last line praises: %s" % [_name(params), line])
		var keys: Dictionary = StepResult.VALUE_KEYS[&"steam"]
		t.equal(result.values.keys(), keys.keys(), "the keys")
		for key: String in keys:
			t.equal(typeof(result.values.get(key)), keys[key], "the type of %s" % key)
		_results.clear()
		station.free()


func test_foam_targets(t: TestContext) -> void:
	var station := _station(t, _order("latte", "whole"))
	var latte := station.rules.target
	for milk: String in ["whole", "oat"]:
		station.begin(_order("cappuccino", milk))
		t.check(station.rules.target >= latte + 0.2, "the line of a cappuccino with %s milk is clearly higher" % milk)
	for id: String in ["latte", "cappuccino"]:
		var recipe := Content.drink(id).targets
		station.begin(_order(id, "whole"))
		t.equal([recipe["temp_min_c"], recipe["temp_max_c"], recipe["scald_c"]], [station.rules.good_c.x, station.rules.good_c.y, station.rules.scald_c], "%s: the station has the temperatures of the recipe" % id)
		for milk in Content.milks():
			t.check((recipe["foam"] as float) * milk.foam > Taste.FLAT_FOAM, "%s with %s is not flat" % [id, milk.id])
	for params in _orders():
		station.begin(params)
		var low := (station.rules.target - SteamRules.FOAM_WINDOW) * (1.0 - SteamRules.COLLAPSE * SteamRules.COARSE_WINDOW)
		t.check(low > Taste.FLAT_FOAM, "%s: the lowest foam of a perfect jug is not flat (%.2f)" % [_name(params), low])
	station.free()


## Another recipe: the score, the thermometer, the words and the foam line all follow the drink.
func test_the_recipe_comes_from_the_drink(t: TestContext) -> void:
	var latte := _station(t)
	var drink := Drink.new()
	drink.id = "flat_white"
	drink.name = "Flat white"
	drink.targets = {"temp_min_c": 50.0, "temp_max_c": 56.0, "scald_c": 60.0, "foam": 0.8}
	var station := _station(t, {"drink": drink})
	t.near(station.rules.target, 0.8, 0.0001, "the foam line")
	t.check(station.foam_line_y() < latte.foam_line_y(), "is higher in the picture than that of a latte")
	t.equal(station.good_zone(), Vector2(station._tube_y(56.0), station._tube_y(50.0)), "the good zone of the thermometer")
	t.equal(station._assist_values()["temp_c"], 53.0, "Assist stops in the middle of it")
	# temperature, fault, the words while the steam is on
	for row: Array in [[55.5, &"", "Hot enough"], [57.5, &"hot", "Too hot!"], [61.0, &"scalded", "Too hot!"]]:
		station.begin({"drink": drink})
		station.rules.temp_c = row[0]
		station.rules.foam = 0.8
		_press(station)
		station._refresh()
		t.check((row[2] as String) in _message(station), "%.1f °C says '%s'" % [row[0], _message(station)])
		_release(station)
		var result := _done(station)
		t.equal(result.values["fault"], row[1], "%.1f °C" % row[0])
		t.equal(result.quality == 1.0, row[1] == &"", "%.1f °C gives %.2f" % [row[0], result.quality])
	drink.targets["foam"] = 0.3
	station.begin({"drink": drink})
	t.equal(station.rules.target, latte.rules.target, "no line is under a latte")
	station.free()
	latte.free()


func test_no_roll_is_poor(t: TestContext) -> void:
	for params in _orders():
		var station := _station(t, params)
		_press(station)
		_steam(station, IN_HISS, SIDE, _is_hot(station))
		_release(station)
		var result := _done(station)
		t.check(result.quality <= 0.5, "%s: only the surface gives %.3f" % [_name(params), result.quality])
		station.free()


## The fault of the spike: one wand position must not be enough. Two kinds of lazy player: the
## hand never moves, or it follows the surface at one depth. Both release at the best moment.
func test_no_constant_wand_is_good(t: TestContext) -> void:
	var station := _station(t)
	var best := 0.0
	var worst_case := ""
	for params in _orders():
		for follows: bool in [false, true]:
			for depth_step in 24:
				for side: float in [0.0, 0.5]:
					var depth := -0.03 + depth_step * 0.01
					station.begin(params)
					_press(station)
					_hold_at(station, depth, side)
					while station.rules.temp_c < 62.5 and station.rules.temp_c > 0.0:
						var before := station.rules.temp_c
						if follows:
							_hold_at(station, depth, side)
						station.advance(LONG_FRAME)
						if station.rules.temp_c == before:
							break
					_release(station)
					var quality := _done(station).quality
					if quality > best:
						best = quality
						worst_case = "%s, depth %.2f, side %.1f, follows %s" % [_name(params), depth, side, follows]
	print("[test] best constant wand: %.3f (%s)" % [best, worst_case])
	t.check(best > 0.0 and best <= 0.6, "the best constant wand gives %.3f (%s)" % [best, worst_case])
	station.free()


## The same with an unsteady hand, which can cross the border between air and roll all the time.
func test_no_unsteady_hover_is_good(t: TestContext) -> void:
	var station := _station(t)
	var best := 0.0
	var best_case := ""
	for params in _orders():
		for depth_step in 9:
			var rng := RandomNumberGenerator.new()
			var sum := 0.0
			for player in 8:
				rng.seed = player
				station.begin(params)
				_press(station)
				_steam(station, 0.045 + depth_step * 0.01, SIDE, func() -> bool:
					_move_by(station, Vector2(0.0, rng.randfn(0.0, 0.02)))
					station.advance(LONG_FRAME)
					return station.rules.temp_c >= 62.5, 0.0001)
				_release(station)
				sum += _done(station).quality / 8.0
			if sum > best:
				best = sum
				best_case = "%s, depth %.3f" % [_name(params), 0.045 + depth_step * 0.01]
	print("[test] best unsteady hover: %.3f (%s)" % [best, best_case])
	t.check(best > 0.0 and best <= 0.65, "a hover at one depth gives %.3f (%s)" % [best, best_case])
	station.free()


func test_warm_milk_takes_no_air(t: TestContext) -> void:
	var station := _station(t)
	for depth: float in [IN_HISS, 0.0]:
		station.begin({})
		station.rules.foam = 0.4
		station.rules.temp_c = SteamRules.AIR_END_C
		_press(station)
		_steam(station, depth, SIDE, _is_hot(station, 50.0))
		t.equal(station.rules.foam, 0.4, "warm milk, depth %.2f: no new foam" % depth)
		t.check(station.rules.coarse() > 0.3, "and 3 s at the surface tear it (%.2f)" % station.rules.coarse())
	station.begin({})
	_press(station)
	_steam(station, IN_HISS, SIDE, func() -> bool: return station.rules.foam >= station.rules.target)
	t.check(station.rules.coarse() >= 0.6, "early air starts coarse (%.2f)" % station.rules.coarse())
	_steam(station, IN_ROLL, SIDE, _is_hot(station, 60.0))
	t.check(station.rules.coarse() <= 0.1, "but a roll makes it silky (%.2f)" % station.rules.coarse())
	station.free()


func test_oat_foams_less(t: TestContext) -> void:
	var foam: Array[float] = []
	for milk: String in ["whole", "oat"]:
		var station := _station(t, _order("latte", milk))
		_press(station)
		_steam(station, IN_HISS, 0.0, _is_hot(station, 14.0))
		foam.append(station.rules.foam)
		station.free()
	t.check(foam[0] > 0.2, "whole milk foams")
	t.near(foam[1], foam[0] * Content.milk("oat").foam, 0.01, "the same time gives less foam with oat milk")


func test_release_stops_the_heat(t: TestContext) -> void:
	var station := _station(t)
	_press(station)
	_steam(station, IN_ROLL, SIDE, _is_hot(station, 40.0))
	_release(station)
	var heat := station.rules.temp_c
	for i in 600:
		station.advance(FRAME)
	t.check(heat >= 40.0, "the milk is warm")
	t.equal(station.rules.temp_c, heat, "a pause does not cost or heat anything")
	t.equal(station.rules.zone, SteamRules.Zone.OFF, "the steam is off")
	var tip := station.rules.tip
	_press(station)
	t.equal(station.rules.tip, tip, "a new press does not move the wand, the drag is relative")
	station.advance(FRAME)
	t.check(station.rules.temp_c > heat, "a new press goes on")
	station.free()


func test_too_hot_and_fresh_milk(t: TestContext) -> void:
	var station := _station(t)
	t.check(not _button(station, "Done").visible and not _button(station, "Fresh").visible, "nothing to finish yet")
	_press(station)
	_steam(station, IN_ROLL, SIDE, _is_hot(station, 74.0))
	_release(station)
	t.check("Too hot" in _message(station), "the line says it: %s" % _message(station))
	t.check(_button(station, "Fresh").visible, "Fresh milk is there")
	_button(station, "Fresh").pressed.emit()
	t.equal(station.rules.foam, 0.0, "fresh milk has no foam")
	t.check(station.rules.temp_c < 10.0, "and is cold")
	_play_well(station)
	t.check(_done(station).quality >= 0.95, "and costs nothing")
	_results.clear()
	station.begin({})
	_press(station)
	_steam(station, IN_ROLL, SIDE, _is_hot(station, 74.0))
	_release(station)
	var result := _done(station)
	t.check(result.quality < 0.4, "too hot and no foam: %.3f" % result.quality)
	t.check(&"scalded" in _notes(_order("latte", "whole"), result), "the taste says scalded")
	station.free()


func test_the_words_match_the_wand(t: TestContext) -> void:
	var station := _station(t)
	var seen: Dictionary[String, bool] = {}
	# depth, side, zone, word
	var spots: Array[Array] = [
		[-0.1, 0.0, SteamRules.Zone.MISS, "Too high"], [0.0, 0.0, SteamRules.Zone.SPLUTTER, "Splutter"],
		[0.05, 0.0, SteamRules.Zone.HISS, "Hiss"], [0.2, 0.5, SteamRules.Zone.ROLL, "Roll"], [0.2, -0.5, SteamRules.Zone.ROLL, "Roll"],
		[0.2, 0.0, SteamRules.Zone.MIDDLE, "side"], [0.2, 0.9, SteamRules.Zone.WALL, "wall"], [0.4, 0.5, SteamRules.Zone.DEEP, "deep"],
	]
	for spot in spots:
		station.begin({})
		_press(station)
		if spot[0] as float > SteamRules.ROLL_DEPTH:
			station.rules.foam = station.rules.target
		for i in 20:
			_hold_at(station, spot[0] as float, spot[1] as float)
			station.advance(FRAME)
		t.equal(station.shown_zone, spot[2], "the zone at depth %s, side %s" % [spot[0], spot[1]])
		t.check((spot[3] as String) in _message(station), "'%s' says '%s'" % [_message(station), spot[3]])
		seen[_message(station)] = true
	t.equal(seen.size(), spots.size() - 1, "each zone has its own words")
	station.free()


## The wand at a depth and side in milk of some state. Returns the station with its words shown.
func _state(station: SteamStation, params: Dictionary, celsius: float, foam: float, spot: Array) -> void:
	station.begin(params)
	station.rules.foam = foam
	station.rules.temp_c = celsius
	_press(station)
	for i in 10:
		_hold_at(station, spot[1] as float, spot[2] as float)
		station.advance(FRAME)


const SPOTS: Array[Array] = [["miss", -0.1, 0.0], ["splutter", -0.01, 0.0], ["hiss", 0.05, 0.5], ["roll", 0.2, 0.5],
	["roll", 0.2, -0.5], ["middle", 0.12, 0.0], ["middle", 0.3, 0.0], ["wall", 0.2, 0.9], ["wall", 0.2, -0.9],
	["deep", 0.4, 0.0], ["deep", 0.4, 0.5]]
## Each word that tells the hand to move.
const MOVES: Array[String] = ["go up", "deeper", "down", "to the side", "away from the wall", "Let go", "let go", "ollow the milk"]


## The next useful move for each state of the milk and each place of the wand, and no other move.
func test_the_words_give_the_next_useful_move(t: TestContext) -> void:
	var station := _station(t)
	for params in _orders():
		station.begin(params)
		var line := station.rules.target
		for foam: float in [0.0, line * 0.5, line - 0.15, line, line + 0.2]:
			for celsius: float in [8.0, 25.0, SteamRules.AIR_END_C - 5.0, SteamRules.AIR_END_C + 2.0, 57.0, 62.0, 68.0, 80.0]:
				for spot in SPOTS:
					_state(station, params, celsius, foam, spot)
					var place := spot[0] as String
					var needs_air := foam < line - 0.1 and celsius < SteamRules.AIR_END_C
					var move := ""
					if celsius >= 60.0:
						move = "et go"
					elif place == "miss":
						move = "down"
					elif place == "splutter":
						move = "deeper"
					elif place == "hiss":
						move = "ollow the milk" if needs_air else "deeper"
					elif needs_air:
						move = "go up"
					else:
						move = {"roll": "", "middle": "to the side", "wall": "away from the wall", "deep": "go up"}[place]
					var words := _message(station)
					var state := "%s, foam %.2f, %d °C, %s: '%s'" % [_name(params), foam, celsius, place, words]
					t.check(words != "" and (move == "" or move in words), "%s has the move '%s'" % [state, move])
					for other in MOVES:
						t.check(other not in words or (move != "" and move in other), "%s also says '%s'" % [state, other])
	station.free()


## Plays on from a state. The hand does what the words say (`obeys` 1), nothing (0) or the opposite (-1).
func _play_on(station: SteamStation, obeys: int) -> float:
	for i in 1200:
		var words := _message(station)
		if station.rules.temp_c >= 62.0 or station.rules.zone == SteamRules.Zone.MISS and obeys < 1:
			break
		var move := Vector2.ZERO
		if "go up" in words:
			move.y = 0.3
		elif "ollow the milk" in words:
			move.y = 0.04
		elif "deeper" in words or "down" in words:
			move.y = -0.3
		elif "to the side" in words:
			move.x = 1.0
		elif "away from the wall" in words:
			move.x = -signf(station.rules.tip.x)
		_move_by(station, move * obeys * LONG_FRAME)
		station.advance(LONG_FRAME)
	_release(station)
	return _done(station).quality


## The advice is judged by its result, not by the list above: a hand that obeys the words is never
## worse than one that does the opposite, and from cold milk the words alone make a very good jug.
func test_obeying_the_words_helps(t: TestContext) -> void:
	var station := _station(t)
	for params in _orders():
		station.begin(params)
		var line := station.rules.target
		for spot: Array in [SPOTS[0], SPOTS[1], SPOTS[2], SPOTS[3], SPOTS[5], SPOTS[7], SPOTS[10]]:
			for milk: Array in [[4.5, 0.0], [20.0, line * 0.5], [SteamRules.AIR_END_C - 3.0, line - 0.2], [SteamRules.AIR_END_C + 3.0, line], [45.0, line * 0.5]]:
				var qualities: Array[float] = []
				for obeys: int in [1, -1, 0]:
					_state(station, params, milk[0] as float, milk[1] as float, spot)
					qualities.append(_play_on(station, obeys))
				var state := "%s, %s, %d °C, foam %.2f" % [_name(params), spot[0], milk[0], milk[1]]
				t.check(qualities[0] >= qualities[1], "%s: obeying gives %.2f, the opposite %.2f" % [state, qualities[0], qualities[1]])
				if (milk[0] as float) < SteamRules.AIR_END_C:
					t.check(qualities[0] >= qualities[2], "%s: obeying gives %.2f, staying %.2f" % [state, qualities[0], qualities[2]])
				if milk[1] == 0.0:
					t.check(qualities[0] >= 0.9, "%s: the words alone lead to %.2f" % [state, qualities[0]])
	station.free()


## A press shows the words of the place where the wand is, and not first another line.
func test_a_press_says_the_true_place(t: TestContext) -> void:
	var station := _station(t)
	for spot in SPOTS:
		var texts: Array[String] = []
		for wait: int in [10, 0]:
			station.begin({})
			station.rules.tip = Vector2(spot[2] as float, station.rules.level() - (spot[1] as float))
			_press(station)
			for i in 1 + wait:
				station.advance(FRAME)
			texts.append(_message(station))
		t.equal(texts[1], texts[0], "%s: the first frame of a press says the same as later" % spot[0])
	station.free()


## The mark, the words and the milk change at the same temperature.
func test_one_number_ends_the_air(t: TestContext) -> void:
	for params in _orders():
		var station := _station(t, params)
		station.begin(params)
		station.rules.temp_c = 30.0
		_press(station)
		var words_end := 0.0
		var air_end := 0.0
		while station.rules.temp_c < 45.0:
			var before := station.rules.foam
			# Too little foam all the time, so that only the heat can end the air.
			station.rules.foam = minf(before, 0.3)
			before = station.rules.foam
			_hold_at(station, IN_HISS, SIDE)
			station.advance(FRAME)
			if "ollow the milk" in _message(station):
				words_end = station.rules.temp_c
			if station.rules.foam > before:
				air_end = station.rules.temp_c
		t.near(words_end, SteamRules.AIR_END_C, 0.1, _name(params) + ": the words end the air")
		t.near(air_end, SteamRules.AIR_END_C, 0.1, _name(params) + ": the milk ends the air")
		station.free()


## In each state, no other plan is clearly better than what the words say: 1 or 2 s of air first
## (also over the mark), or a roll at once. So the words, the mark and the score agree.
func test_words_mark_and_score_agree(t: TestContext) -> void:
	var station := _station(t)
	var worst := 0.0
	for params in _orders():
		station.begin(params)
		var line := station.rules.target
		for part: float in [0.3, 0.5, 0.75, 0.85, 1.0]:
			for celsius: float in [15.0, 30.0, 36.0, 41.0, 43.0, 46.0, 50.0]:
				for spot: Array in [SPOTS[1], SPOTS[2], SPOTS[3], SPOTS[5]]:
					_state(station, params, celsius - 0.6, line * part, spot)
					var wants_air := "ollow the milk" in _message(station) or "go up" in _message(station)
					var state := "%s, %s, %d °C, %d %% foam: '%s'" % [_name(params), spot[0], celsius, roundi(part * 100.0), _message(station)]
					t.check(not wants_air or station.rules.temp_c < SteamRules.AIR_END_C, state + " asks for air over the mark")
					var obeys := _play_on(station, 1)
					for air: float in [0.0, 1.0, 2.0]:
						if air > 0.0 and wants_air and spot[0] not in ["splutter", "hiss"]:
							# The same plan, without the time for the way up.
							continue
						_state(station, params, celsius - 0.6, line * part, spot)
						_steam(station, IN_HISS, SIDE, _is_hot(station, minf(station.rules.temp_c + air * SteamRules.HEAT, 62.0)), LONG_FRAME)
						_steam(station, IN_ROLL, SIDE, _is_hot(station, 62.0), LONG_FRAME)
						_release(station)
						var other := _done(station).quality
						worst = maxf(worst, other - obeys)
						t.check(obeys >= other - 0.05, "%s gives %.2f, %.0f s of air and a roll %.2f" % [state, obeys, air, other])
	print("[test] a better plan than the words: %.2f at most" % worst)
	station.free()


func test_the_last_line_names_the_worst_fault(t: TestContext) -> void:
	var station := _station(t)
	# temperature, silky foam, big bubbles, words
	for case: Array in [[30.0, 0.65, 0.0, "Not hot yet"], [58.0, 0.65, 0.0, "Almost"], [67.5, 0.65, 0.0, "little too hot"],
			[72.0, 0.65, 0.0, "loses its sweetness"], [62.0, 0.2, 0.0, "Thin foam"], [62.0, 1.1, 0.0, "Too much foam"],
			[62.0, 0.2, 0.45, "Big bubbles"], [62.0, 0.65, 0.0, "silky"]]:
		var line := station.verdict(case[0] as float, (case[1] as float) + (case[2] as float), (case[2] as float) / ((case[1] as float) + (case[2] as float)))
		t.check((case[3] as String) in line, "%s gives '%s'" % [case, line])
	station.free()


## Rough foam has three causes, and each one has another cure.
func test_big_bubbles_name_their_cause(t: TestContext) -> void:
	var station := _station(t)
	var has_air := func() -> bool: return station.rules.foam >= station.rules.target
	for case: String in ["roll", "warm", "splutter"]:
		station.begin({})
		_press(station)
		match case:
			"roll":
				_steam(station, IN_HISS, SIDE, has_air)
				_steam(station, 0.2, 0.0, _is_hot(station))
			"warm":
				_steam(station, IN_HISS, SIDE, has_air)
				_steam(station, IN_ROLL, SIDE, _is_hot(station, SteamRules.AIR_END_C))
				_steam(station, IN_HISS, SIDE, _is_hot(station, 56.0))
				_steam(station, IN_ROLL, SIDE, _is_hot(station))
			"splutter":
				_steam(station, 0.0, SIDE, has_air)
				_steam(station, IN_ROLL, SIDE, _is_hot(station))
		_release(station)
		var line := _message(station)
		t.check("Big bubbles" in line and case in line, "%s: '%s'" % [case, line])
		for other: String in ["roll", "warm", "splutter"]:
			t.check(other == case or other not in line, "%s: '%s' also blames '%s'" % [case, line, other])
	station.free()


## The finger can start low on the screen, and the milk is still in reach before the edge.
func test_a_low_press_reaches_the_milk(t: TestContext) -> void:
	var station := _station(t)
	_finger = Vector2(700, 660)
	station.feed(_touch(true, _finger))
	t.equal(station.rules.zone, SteamRules.Zone.MISS, "the steam starts above the milk")
	_finger.y = 710
	station.feed(_drag(_finger))
	station.advance(FRAME)
	t.equal(station.rules.zone, SteamRules.Zone.HISS, "50 units down reach the place for air")
	station.free()


func test_done_while_the_steam_is_on(t: TestContext) -> void:
	var station := _station(t)
	_press(station)
	_steam(station, IN_ROLL, SIDE, _is_hot(station, 50.0))
	_button(station, "Done").pressed.emit()
	t.equal(_results.size(), 0, "the first press only stops the steam, so the player sees the last line")
	t.equal(station.rules.zone, SteamRules.Zone.OFF, "the steam is off")
	t.check("Not hot yet" in _message(station), "the last line shows: %s" % _message(station))
	var heat := station.rules.temp_c
	_move_by(station, Vector2(0.1, 0.1))
	station.advance(1.0)
	t.equal(station.rules.temp_c, heat, "the finger that is still down does not start it again")
	_done(station)
	t.equal(_results.size(), 1, "the second press finishes")
	station.free()


func test_second_finger_and_lost_touch(t: TestContext) -> void:
	var station := _station(t)
	_press(station)
	_hold_at(station, IN_ROLL, SIDE)
	station.advance(FRAME)
	var tip := station.rules.tip
	station.feed(_touch(true, Vector2(100, 100), 2))
	station.feed(_drag(Vector2(300, 300), 2))
	station.feed(_touch(false, Vector2(300, 300), 2))
	t.equal(station.rules.tip, tip, "a second finger does not move the wand")
	t.check(station.rules.zone != SteamRules.Zone.OFF, "and does not stop the steam")
	t.tree.root.propagate_notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	t.equal(station.rules.zone, SteamRules.Zone.OFF, "a focus loss stops the steam")
	_press(station)
	_finger = Vector2(200, 500)
	station.feed(_touch(true, _finger))
	t.equal(station.rules.tip, tip, "a new press after a lost release does not make the wand jump")
	station.advance(5.0)
	t.check(station.rules.temp_c < 10.0, "one very long frame does not boil the milk")
	_release(station)
	t.equal(_results.size(), 0, "no release finishes the step")
	station.free()


func test_assist(t: TestContext) -> void:
	for params in _orders():
		var station := _station(t, params, true)
		for button: String in ["Done", "Fresh"]:
			t.check(not _button(station, button).visible, "%s is hidden" % button)
		t.check(not (station.get_node("%Instruction") as Label).visible, "no gesture hint")
		station.assist_button().pressed.emit()
		var result: StepResult = _results.pop_back()
		t.near(result.quality, Station.ASSIST_QUALITY, 0.0001, "quality")
		t.equal(_notes(params, result), [] as Array[StringName], "%s: no fault note" % _name(params))
		for key: String in StepResult.VALUE_KEYS[&"steam"]:
			t.equal(typeof(result.values.get(key)), StepResult.VALUE_KEYS[&"steam"][key], "the type of %s" % key)
		station.free()


func test_every_seed(t: TestContext) -> void:
	var station := _station(t)
	for seed_value in 51:
		station.begin({"seed": seed_value})
		_play_well(station, LONG_FRAME)
		var quality := _done(station).quality
		t.check(quality >= 0.95, "seed %d: %.3f" % [seed_value, quality])
		station.begin({"seed": seed_value})
		_play_well(station, LONG_FRAME)
		t.equal(_done(station).quality, quality, "seed %d gives the same puzzle again" % seed_value)
	station.free()


func test_frame_rate(t: TestContext) -> void:
	var ends: Array[Vector3] = []
	for frame: float in [1.0 / 120.0, FRAME, 1.0 / 14.0]:
		var station := _station(t)
		_press(station)
		_hold_at(station, 0.02, SIDE)
		for i in roundi(10.0 / frame):
			station.advance(frame)
		ends.append(Vector3(station.rules.temp_c, station.rules.foam, station.rules.coarse()))
		station.free()
	t.check(ends[0].y > 0.1, "the wand adds air")
	for end: Vector3 in ends:
		t.near(end.x, ends[0].x, 0.2, "temperature")
		t.near(end.y, ends[0].y, 0.02, "foam")
		t.near(end.z, ends[0].z, 0.03, "bubbles")


func test_sizes(t: TestContext) -> void:
	var station := _station(t)
	await t.tree.process_frame
	for button: String in ["Done", "Fresh"]:
		var area := _button(station, button).size
		t.check(area.x >= 80.0 and area.y >= 80.0, "%s: %s" % [button, area])
	for node in station.find_children("*", "Control", true, false):
		if node is not Button:
			t.equal((node as Control).mouse_filter, Control.MOUSE_FILTER_IGNORE, "%s lets the touches through" % node.name)
		if node is Label:
			t.check((node as Label).get_theme_font_size("font_size") >= 24, "%s is readable" % node.name)
	station.free()


func test_a_frame_before_begin(t: TestContext) -> void:
	var station := (load(SCENE) as PackedScene).instantiate() as SteamStation
	t.tree.root.add_child(station)
	# An error in _process or _draw fails the test.
	for i in 3:
		await t.tree.process_frame
	t.check(not station.is_running(), "it waits for begin()")
	station.free()


# --- Human-like players ---

## Sees the screen late, moves with a slow and unsteady hand, and knows only what the station
## shows: the words, the foam line and the thermometer.
class Human:
	var rng := RandomNumberGenerator.new()
	var delay := 0.3
	## The size of the slow, random movement of the hand, in jug heights (0.01 is 4 units).
	var shake := 0.012
	## How well it reads the line (foam) and the thermometer (°C).
	var line_error := 0.0
	var heat_error := 0.0
	## Seconds before it understands that the air is enough, on top of the delay.
	var hesitation := 0.0
	## Seconds of a blind move down at the start, before it reads anything.
	var explores := 0.0
	var _seen: Array[Dictionary] = []
	var _drift := Vector2.ZERO
	var _goal_speed := Vector2.ZERO
	var _rolls := false

	func _init(player_seed: int, kind: String) -> void:
		rng.seed = player_seed
		delay = rng.randf_range(0.2, 0.4)
		shake = rng.randf_range(0.008, 0.02)
		line_error = rng.randfn(0.0, 0.03)
		heat_error = rng.randfn(0.0, 0.7)
		match kind:
			"practised":
				hesitation = rng.randf_range(0.0, 0.5)
			"first time":
				hesitation = rng.randf_range(0.3, 1.5)
				explores = rng.randf_range(0.5, 2.0)
			"distracted":
				hesitation = rng.randf_range(1.5, 3.0)
				explores = rng.randf_range(0.5, 2.0)
				heat_error -= rng.randf_range(0.0, 3.0)

	## One frame. Returns the movement of the wand, or null when it lets go.
	func move(station: SteamStation, frame: float) -> Variant:
		_seen.append({"zone": station.shown_zone, "foam": station.rules.foam, "temp": station.rules.temp_c, "x": station.rules.tip.x})
		if _seen.size() <= delay / frame:
			return Vector2.ZERO
		var now: Dictionary = _seen.pop_front()
		if (now["temp"] as float) + heat_error >= 61.0:
			return null
		if (now["foam"] as float) + line_error >= station.rules.target - 0.04:
			hesitation -= frame
			_rolls = _rolls or hesitation <= 0.0
		var speed := Vector2.ZERO
		explores -= frame
		if explores > 0.0:
			now["zone"] = SteamRules.Zone.MISS
		match now["zone"] as SteamRules.Zone:
			SteamRules.Zone.OFF, SteamRules.Zone.MISS:
				speed.y = -0.25
			SteamRules.Zone.SPLUTTER:
				speed.y = -0.1
			SteamRules.Zone.HISS:
				speed.y = -0.25 if _rolls else 0.03
			SteamRules.Zone.ROLL:
				speed.y = 0.0 if _rolls else 0.12
			SteamRules.Zone.MIDDLE:
				speed = Vector2(0.8, 0.0) if _rolls else Vector2(0.0, 0.12)
			SteamRules.Zone.WALL:
				speed = Vector2(-0.8, 0.0) if _rolls else Vector2(0.0, 0.12)
			SteamRules.Zone.DEEP:
				speed.y = 0.2
		_goal_speed = _goal_speed.lerp(speed, 1.0 - exp(-frame / 0.1))
		# The hand drifts around the point where it wants to be.
		var pull := frame / 0.5
		var next := _drift * (1.0 - pull) + Vector2(rng.randfn(), rng.randfn()) * shake * sqrt(2.0 * pull)
		var step := next - _drift
		_drift = next
		return _goal_speed * frame + step


func _human_run(t: TestContext, params: Dictionary, kind: String, players: int) -> Array[float]:
	var station := _station(t, params)
	var qualities: Array[float] = []
	for player in players:
		station.begin(params)
		var human := Human.new(player, kind)
		_press(station)
		for i in int(40.0 / HUMAN_FRAME):
			var by: Variant = human.move(station, HUMAN_FRAME)
			if by == null:
				break
			_move_by(station, by as Vector2)
			station.advance(HUMAN_FRAME)
		_release(station)
		qualities.append(_done(station).quality)
	station.free()
	qualities.sort()
	return qualities


func test_human_like_players(t: TestContext) -> void:
	# kind, lowest median, lowest share of 0.75 or more, players (more where the share matters:
	# with 40 players it is wrong by about 7 %)
	for group: Array in [["practised", 0.95, 0.9, HUMANS], ["first time", 0.8, 0.7, 160], ["distracted", 0.4, 0.0, HUMANS]]:
		for params in _orders():
			var q := _human_run(t, params, group[0] as String, group[3] as int)
			var good := q.filter(func(value: float) -> bool: return value >= 0.75).size() / float(q.size())
			var middle := q[floori(q.size() / 2.0)]
			print("[test] %s, %s: median %.2f, worst tenth %.2f, 0.75 or more: %d %%" % [
				group[0], _name(params), middle, q[floori(q.size() / 10.0)], roundi(good * 100.0)])
			t.check(middle >= (group[1] as float), "%s, %s: median %.2f" % [group[0], _name(params), middle])
			t.check(good >= (group[2] as float), "%s, %s: %d %% reach 0.75" % [group[0], _name(params), roundi(good * 100.0)])


## The first-time player : reads each new line before it obeys
## it, sees all late, and has an unsteady hand. Unlike Human, it does what the words say.
class Reader:
	var rng := RandomNumberGenerator.new()
	var react := 0.0
	## Units per second of a careful drag.
	var speed := 0.0
	var line_error := 0.0
	var stop_at := 0.0
	var reading := 0.0
	var enough := false
	var _known: Dictionary[String, bool] = {}
	var _seen: Array[Dictionary] = []
	var _drift := Vector2.ZERO

	func _init(player_seed: int) -> void:
		rng.seed = player_seed
		react = clampf(rng.randfn(0.45, 0.1), 0.18, 0.9)
		speed = clampf(rng.randfn(110, 35), 50, 220)
		line_error = rng.randfn(0, 7)
		stop_at = rng.randf_range(60, 62.5)

	## One frame. Returns the drag in units, or null when it lets go.
	func move(station: SteamStation, words: String, read_time: float, frame: float) -> Variant:
		_seen.append({"words": words, "zone": station.shown_zone, "temp": station.rules.temp_c,
			"gap": (station.rules.foam - station.rules.target) * SteamRules.FOAM_RISE * SteamStation.JUG.size.y})
		var now: Dictionary = _seen[maxi(0, _seen.size() - 1 - int(react / frame))]
		if (now["temp"] as float) >= stop_at:
			return null
		_drift = _drift.lerp(Vector2(rng.randfn(0, 14), rng.randfn(0, 14)), frame * 2.0)
		var line := now["words"] as String
		if not _known.has(line):
			_known[line] = true
			reading = read_time
		if reading > 0.0:
			reading -= frame
			return _drift * frame
		enough = enough or (now["gap"] as float) + line_error >= 0.0
		return (_drift + _told(line, now["zone"] as SteamRules.Zone)) * frame

	func _told(line: String, zone: SteamRules.Zone) -> Vector2:
		if "ollow the milk" in line and not enough:
			return Vector2(0, -17)
		if "go up" in line:
			return Vector2(0, -speed * (1.0 if zone == SteamRules.Zone.DEEP else 0.4))
		if "little deeper" in line:
			return Vector2(0, speed * 0.4)
		if "deeper" in line or "down" in line or zone == SteamRules.Zone.HISS and enough:
			return Vector2(0, speed)
		if "to the side" in line:
			return Vector2(speed, 0)
		if "wall" in line:
			return Vector2(-speed, 0)
		return Vector2(0, -speed * 0.4) if zone == SteamRules.Zone.ROLL and not enough else Vector2.ZERO


func test_first_time_readers(t: TestContext) -> void:
	for params in _orders():
		var goal := 0.5 if _name(params) == "cappuccino, oat" else 0.75
		var station := _station(t, params)
		var good := 0
		for player in HUMANS:
			station.begin(params)
			var reader := Reader.new(player)
			_press(station)
			for i in int(60.0 / HUMAN_FRAME):
				var by: Variant = reader.move(station, _message(station), 1.0, HUMAN_FRAME)
				if by == null:
					break
				_finger += by as Vector2
				station.feed(_drag(_finger))
				station.advance(HUMAN_FRAME)
			_release(station)
			good += int(_done(station).quality >= 0.75)
		station.free()
		var share := good / float(HUMANS)
		print("[test] first-time reader, %s: 0.75 or more: %d %%" % [_name(params), roundi(share * 100.0)])
		t.check(share >= goal, "%s: %d %% reach 0.75" % [_name(params), roundi(share * 100.0)])


# --- The painted look ---

## The layout: the header and the corners are free, the main button is at the lower right.
func test_the_layout_of_every_station(t: TestContext) -> void:
	var station := _station(t)
	var instruction := station.get_node("%Instruction") as Label
	t.equal(instruction.get_rect(), Rect2(90, 34, 1100, 44), "the place of the instruction")
	t.equal(instruction.get_theme_font_size("font_size"), 28, "the size of the instruction")
	t.equal(_button(station, "Done").get_rect().end, Vector2(1240, 684), "the corner of the main button")
	var jug := SteamStation.JUG.grow_individual(30, 20, 40, 24)
	for button: String in ["Done", "Fresh"]:
		t.check(not jug.intersects(_button(station, button).get_rect()), "%s does not cover the jug" % button)
	var font := instruction.get_theme_font("font")
	for line: String in _every_line(station):
		var width := font.get_string_size(line, HORIZONTAL_ALIGNMENT_LEFT, -1, (station.get_node("%Message") as Label).get_theme_font_size("font_size")).x
		t.check(width <= 1100.0, "%d units: %s" % [width, line])
	station.free()


func _every_line(station: SteamStation) -> Array[String]:
	var lines: Array[String] = []
	lines.assign(SteamStation.WORDS.values())
	for celsius: float in [20.0, 57.0, 62.0, 67.0, 75.0]:
		for amount: float in [0.2, station.rules.target, 1.3]:
			for roughness: float in [0.0, 0.6]:
				lines.append(station.verdict(celsius, amount, roughness))
	return lines


## The milk, its line and the thermometer come from the numbers of the rules.
func test_the_picture_shows_the_rules(t: TestContext) -> void:
	var station := _station(t)
	var milk := station.get_node("%Milk") as ColorRect
	t.equal(milk.get_rect(), SteamStation.JUG, "the milk fills the jug")
	station.rules.foam = station.rules.target
	station._refresh()
	var shown := (milk.material as ShaderMaterial).get_shader_parameter("level") as float
	var surface := milk.position.y + milk.size.y * (1.0 - shown)
	t.near(surface, station.foam_line_y(), 0.01, "with the right foam, the surface is at the line")
	t.near(station._tube_y(0.0), SteamStation.TUBE.end.y, 0.01, "0 °C is at the end of the tube")
	t.check(station._tube_y(station.rules.good_c.y) < station._tube_y(station.rules.good_c.x) and station._tube_y(station.rules.good_c.x) < station._tube_y(SteamRules.AIR_END_C), "warmer is higher")
	station.free()


func test_the_thermometer_marks_are_at_the_limits_of_the_score(t: TestContext) -> void:
	var station := _station(t)
	var zone := station.good_zone()
	for row: Array in [[station.rules.good_c.x, zone.y], [station.rules.good_c.y, zone.x], [SteamRules.AIR_END_C, station.air_mark_y()]]:
		station.rules.temp_c = row[0]
		t.near(station.fluid_y(), row[1] as float, 0.01, "the red line at %.0f °C" % row[0])
	station.free()


## The round top of the red line is at the same height as its pointer.
func test_the_red_line_ends_at_the_heat(t: TestContext) -> void:
	var station := _station(t)
	for celsius: float in [20.0, 40.0, 59.0, 65.0]:
		station.rules.temp_c = celsius
		t.near(station.column().position.y, station._tube_y(celsius), 0.01, "%.0f °C" % celsius)
	station.free()


# --- The words and the causes ---

func _foam_words(station: SteamStation) -> String:
	return (station.get_node("%Texture") as Label).text


## New bubbles are no fault. Only a splutter, or steam at the surface of warm milk, makes "big bubbles".
func test_big_bubbles_are_a_fault(t: TestContext) -> void:
	for params in _orders():
		for is_clean: bool in [true, false]:
			var station := _station(t, params)
			var seen := {}
			_press(station)
			_steam(station, IN_HISS if is_clean else 0.0, SIDE, func() -> bool:
				seen[_foam_words(station)] = true
				return station.rules.foam >= station.rules.target)
			t.equal(seen.has("Foam: big bubbles"), not is_clean, "%s, clean hiss %s: %s" % [_name(params), is_clean, seen.keys()])
			t.equal(seen.has("Foam: fresh bubbles"), is_clean, "%s, clean hiss %s has fresh bubbles" % [_name(params), is_clean])
			var label := station.get_node("%Texture") as Label
			for words: String in seen:
				var width := label.get_theme_font("font").get_string_size(words, HORIZONTAL_ALIGNMENT_LEFT, -1, label.get_theme_font_size("font_size")).x
				t.check(width <= 270.0, "%.0f units: %s" % [width, words])
			station.free()


## One jug by a hand with chosen faults: `depth` of the air, `more` foam than the line, air again in warm
## milk (`late`), a real roll or not, and the heat at the end.
func _plan(station: SteamStation, params: Dictionary, plan: Dictionary) -> StepResult:
	station.begin(params)
	_press(station)
	var enough := func() -> bool: return station.rules.foam >= station.rules.target + (plan["more"] as float) or station.rules.temp_c >= SteamRules.AIR_END_C
	_steam(station, plan["depth"] as float, SIDE, enough, LONG_FRAME)
	var side := SIDE if plan["roll"] else 0.0
	if plan["late"]:
		_steam(station, IN_ROLL, side, _is_hot(station, SteamRules.AIR_END_C), LONG_FRAME)
		_steam(station, IN_HISS, side, _is_hot(station, minf(54.0, plan["stop"] as float)), LONG_FRAME)
	_steam(station, IN_ROLL, side, _is_hot(station, plan["stop"] as float), LONG_FRAME)
	_release(station)
	return _done(station)


## What the cause tells the player to change, and nothing else.
const REPAIRS: Dictionary[StringName, Array] = {
	&"splutter": ["depth", IN_HISS], &"torn": ["late", false], &"no_roll": ["roll", true], &"thin": ["more", 0.0], &"much": ["more", 0.0],
	&"cold": ["stop", 62.5], &"cool": ["stop", 62.5], &"hot": ["stop", 62.5], &"scalded": ["stop", 62.5],
}


## The named cause is a real fault of the jug. The same jug without it is better, or another fault of the
## foam is just as large. The next causes then lead to a very good jug. The result card says the same.
func test_the_named_cause_is_true(t: TestContext) -> void:
	var seen := {}
	for gentle: float in [1.0, 1.5]:
		for params in _orders():
			var station := _station(t, params)
			station.tolerance_scale = gentle
			for depth: float in [IN_HISS, 0.0]:
				for more: float in [0.0, -0.35, 0.28]:
					for late: bool in [false, true]:
						for roll: bool in [true, false]:
							for stop: float in [50.0, 59.0, 62.5, 65.9, 67.5, 74.0]:
								_check_repairs(t, station, params, {"depth": depth, "more": more, "late": late, "roll": roll, "stop": stop}, seen)
			station.free()
	t.equal(seen.size(), REPAIRS.size(), "all causes were there: %s" % [seen.keys()])


func _check_repairs(t: TestContext, station: SteamStation, params: Dictionary, plan: Dictionary, seen: Dictionary) -> void:
	var start := "%s, tolerance %.1f, %s" % [_name(params), station.tolerance_scale, plan]
	var result := _plan(station, params, plan)
	for i in REPAIRS.size():
		var cause: StringName = result.values["fault"]
		if cause == &"":
			break
		seen[cause] = true
		var repair := REPAIRS[cause]
		var state := "%s: '%s' %.2f" % [start, cause, result.quality]
		if plan[repair[0]] == repair[1]:
			t.check(false, state + " is not a fault of this hand")
			return
		plan[repair[0]] = repair[1]
		var next := _plan(station, params, plan)
		var is_foam_next: bool = next.values["fault"] in [&"splutter", &"torn", &"no_roll", &"thin", &"much"]
		t.check(next.quality > result.quality + 0.02 or is_foam_next and next.quality >= result.quality - 0.001, "%s, repaired %.2f '%s'" % [state, next.quality, next.values["fault"]])
		result = next
	t.check(result.quality >= 0.95, "%s ends with %.2f '%s'" % [start, result.quality, result.values["fault"]])


## A little too much or too little heat costs less than spoiled foam, so it is not the first thing to say.
func test_a_little_heat_is_not_the_main_cause(t: TestContext) -> void:
	var station := _station(t)
	for stop: float in [58.5, 65.9]:
		var result := _plan(station, _order("latte", "whole"), {"depth": 0.0, "more": 0.0, "late": false, "roll": true, "stop": stop})
		t.check("splutter" in station.verdict(result.values["temp_c"] as float, station.rules.foam, station.rules.coarse()), "%.1f °C: '%s'" % [stop, _message(station)])
	station.free()


## The customer calls foam under Taste.FLAT_FOAM flat, so the station does not praise it, also with Gentle.
func test_flat_foam_is_never_praised(t: TestContext) -> void:
	for gentle: float in [1.0, 1.5]:
		for params in _orders():
			var station := _station(t, params)
			station.tolerance_scale = gentle
			for foam_step in 100:
				for rough: float in [0.0, 0.1, 0.18]:
					station.rules.foam = 0.3 + foam_step * 0.01
					station.rules.temp_c = 62.5
					var in_cup := station.rules.foam * (1.0 - SteamRules.COLLAPSE * rough)
					t.check(in_cup >= Taste.FLAT_FOAM or "Lovely" not in station.verdict(62.5, station.rules.foam, rough), "tolerance %.1f, foam %.2f in the cup" % [gentle, in_cup])
			station.free()
