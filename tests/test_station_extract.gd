extends RefCounted
## The extract station: start the shot, read the stream and stop at the yield.

const FRAME := 1.0 / 60.0

var _results: Array[StepResult] = []


func _open(t: TestContext, params: Dictionary = {}, assist := false) -> ExtractStation:
	var station := (load("res://scenes/stations/extract.tscn") as PackedScene).instantiate() as ExtractStation
	station.assist = assist
	station.set_process(false)
	station.finished.connect(func(result: StepResult) -> void: _results.append(result))
	t.tree.root.add_child(station)
	station.begin(params)
	return station


## A house blend (ideal 8) that was ground and weighed like this.
func _cup(setting: int, dose_g := 18.0) -> Dictionary:
	var cup := Cup.new("latte", "house")
	cup.record(&"grind", StepResult.new(1.0, {"setting": setting}))
	cup.record(&"weigh", StepResult.new(1.0, {"dose_g": dose_g}))
	return {"cup": cup, "bean": Content.bean("house"), "drink": Content.drink("latte")}


func _action(station: ExtractStation) -> Button:
	return station.get_node("%Action") as Button


func _message(station: ExtractStation) -> String:
	return (station.get_node("%Message") as Label).text


## Frames until the glass holds `yield_g` or the shot stops. Returns the real seconds.
func _run_to(station: ExtractStation, yield_g: float) -> float:
	var real := 0.0
	while station.rules.yield_g < yield_g and station.is_pouring() and real < 60.0:
		station.advance(FRAME)
		real += FRAME
	return real


## Starts, stops at `yield_g`, reads the line and continues.
func _play(station: ExtractStation, params: Dictionary, yield_g: float) -> StepResult:
	station.begin(params)
	_action(station).pressed.emit()
	_run_to(station, yield_g)
	if station.is_pouring():
		_action(station).pressed.emit()
	for i in 60:
		station.advance(FRAME)
	_action(station).pressed.emit()
	return _results[-1] if not _results.is_empty() else null


func test_perfect_play(t: TestContext) -> void:
	var station := _open(t)
	var result := _play(station, {}, 36.0)
	t.equal(_results.size(), 1, "finished once")
	t.near(result.quality, 1.0, 0.0001, "stopped at the mark")
	t.near(result.values["yield_g"], 36.0, 0.5, "yield")
	t.near(result.values["seconds"], 27.5, 0.5, "seconds, with the default grind and dose")
	var keys := StepResult.VALUE_KEYS[&"extract"]
	t.equal(result.values.keys(), keys.keys(), "value keys")
	for key: String in keys:
		t.equal(typeof(result.values[key]), keys[key], "type of %s" % key)
	t.check("balanced" in _message(station), "the line: %s" % _message(station))
	station.free()


func test_waiting_before_the_start_costs_nothing(t: TestContext) -> void:
	var station := _open(t)
	for i in 600:
		station.advance(0.1)
	t.near(station.rules.yield_g, 0.0, 0.0001, "nothing in the glass")
	t.check(not _action(station).disabled, "the shot can still start")
	t.equal(_results.size(), 0, "not finished")
	station.free()


func test_a_shot_that_nobody_stops_ends_by_itself(t: TestContext) -> void:
	var station := _open(t)
	for setting: int in [1, 8, 20]:
		station.begin(_cup(setting))
		_action(station).pressed.emit()
		var real := _run_to(station, INF)
		t.check(not station.is_pouring(), "grind %d stops" % setting)
		t.check(real > 5.0 and real < 24.0, "grind %d stops after %.1f real seconds" % [setting, real])
		t.check("ran over" in _message(station), "the line: %s" % _message(station))
		t.near(station.rules.yield_g, 54.0, 0.0001, "at the rim, whatever the frame length")
		for i in 60:
			station.advance(FRAME)
		_action(station).pressed.emit()
		t.near(_results[-1].quality, 0.0, 0.0001, "poor")
		t.near(_results[-1].values["yield_g"], 54.0, 0.0001, "valid yield")
		t.check(_results[-1].values["seconds"] > 0.0, "valid seconds")
	station.free()


func test_grind_and_dose_set_the_flow(t: TestContext) -> void:
	var station := _open(t)
	var last := INF
	for setting in range(1, 21):
		station.begin(_cup(setting))
		_action(station).pressed.emit()
		var real := _run_to(station, 36.0)
		var full := Extraction.shot_seconds(Content.drink("latte"), setting, 8, 18.0)
		t.near(station.rules.seconds, full, full * 0.02, "grind %d: simulated seconds at the full yield" % setting)
		t.check(real > 3.9 and real < 16.1, "grind %d: %.1f real seconds to the mark" % [setting, real])
		t.check(real <= last + 0.001, "grind %d is not slower than a finer one" % setting)
		last = real
	station.begin(_cup(8, 14.0))
	_action(station).pressed.emit()
	_run_to(station, 36.0)
	t.near(station.rules.seconds, 21.4, 0.4, "a small dose runs faster")
	station.free()


## A player who presses 0.15 s after the scale shows 1 g less than the mark.
func test_every_grind_can_be_stopped_in_the_window(t: TestContext) -> void:
	var station := _open(t)
	for setting in range(1, 21):
		station.begin(_cup(setting))
		_action(station).pressed.emit()
		_run_to(station, 35.0)
		for i in 9:
			station.advance(FRAME)
		_action(station).pressed.emit()
		for i in 60:
			station.advance(FRAME)
		_action(station).pressed.emit()
		t.near(_results[-1].quality, 1.0, 0.0001, "grind %d, %s" % [setting, _results[-1].values])
	station.free()


## 0 is dark, 1 is golden, 2 is blond. The golden zone is 0.5 to 1.5.
func test_a_good_stream_is_golden_at_the_mark(t: TestContext) -> void:
	var station := _open(t)
	_action(station).pressed.emit()
	_run_to(station, 1.0)
	t.check(station.rules.stream_tone() < 0.5, "dark first drops")
	for yield_g: float in [18.0, 33.0, 36.0, 39.0]:
		_run_to(station, yield_g)
		t.check(station.rules.stream_tone() > 0.5 and station.rules.stream_tone() < 1.5, "golden at %d g: %.2f" % [yield_g, station.rules.stream_tone()])
	_run_to(station, 45.0)
	t.check(station.rules.stream_tone() > 1.5, "blond when it is too late")
	station.free()


## Words, shape and colour have one source: the flow.
func test_words_agree_with_the_stream(t: TestContext) -> void:
	var station := _open(t)
	var flows: Dictionary[int, ShotRules.Flow] = {
		3: ShotRules.Flow.DRIP, 6: ShotRules.Flow.DRIP, 7: ShotRules.Flow.SLOW, 8: ShotRules.Flow.EVEN,
		9: ShotRules.Flow.FAST, 10: ShotRules.Flow.GUSH, 14: ShotRules.Flow.GUSH,
	}
	var words: Dictionary[int, String] = {
		3: "only drips", 6: "only drips", 7: "A little slow", 8: "even", 9: "A little fast", 10: "gushes", 14: "gushes",
	}
	for setting: int in flows:
		station.begin(_cup(setting))
		_action(station).pressed.emit()
		_run_to(station, 18.0)
		t.equal(station.rules.flow, flows[setting], "the flow at grind %d" % setting)
		t.check(words[setting] in _message(station), "grind %d: '%s' in: %s" % [setting, words[setting], _message(station)])
	for yield_g: float in [18.0, 36.0]:
		var last := -1.0
		for setting: int in [6, 7, 8, 9, 10]:
			station.begin(_cup(setting))
			_action(station).pressed.emit()
			_run_to(station, yield_g)
			t.check(station.rules.stream_tone() > last + 0.15, "grind %d is visibly paler than a finer one at %d g" % [setting, yield_g])
			last = station.rules.stream_tone()
	station.free()


func test_the_line_names_the_main_cause(t: TestContext) -> void:
	var station := _open(t)
	# The cup, the stop in grams, the first words, other words in the line, words that are wrong.
	var cases: Array[Array] = [
		[_cup(8), 36.0, "28 s", ["balanced", "golden"], []],
		[_cup(9), 36.0, "A little too coarse", ["sour", "Grind finer"], ["Stopped"]],
		[_cup(7), 36.0, "A little too fine", ["bitter", "Grind coarser"], ["Stopped"]],
		[_cup(11), 36.0, "Too coarse", ["sour", "Grind finer"], ["little"]],
		[_cup(5), 36.0, "Too fine", ["bitter", "Grind coarser"], ["little"]],
		[_cup(9, 23.0), 36.0, "Too much coffee", ["strong", "bitter", "Weigh 18 g"], ["coarse", "fine"]],
		[_cup(7, 14.0), 36.0, "Too little coffee", ["thin", "sour", "Weigh 18 g"], ["coarse", "fine"]],
		[_cup(8), 30.0, "Stopped early", ["small", "sour", "36 g mark"], ["Grind", "Weigh"]],
		[_cup(8), 46.0, "Stopped late", ["thin", "bitter", "36 g mark"], ["Grind", "Weigh"]],
		[_cup(13), 30.0, "Too coarse, and stopped early", ["small", "sour", "Grind finer"], []],
		[_cup(7), 30.0, "Stopped early", ["small but balanced"], ["fine"]],
		[_cup(4, 14.0), 36.0, "Too fine, and too little coffee", ["thin", "bitter", "Grind coarser"], []],
		[_cup(10, 23.0), 36.0, "Too much coffee", ["strong", "Weigh 18 g"], ["sour", "bitter", "balanced"]],
		[_cup(1), INF, "Too fine, and the glass ran over", ["thin", "bitter"], ["Stopped"]],
	]
	for case in cases:
		_play(station, case[0], case[1])
		var line := _message(station)
		t.check(line.begins_with(case[2] as String), "'%s' first in: %s" % [case[2], line])
		for word: String in case[3]:
			t.check(word in line, "'%s' in: %s" % [word, line])
		for word: String in case[4]:
			t.check(not word in line, "no '%s' in: %s" % [word, line])
	station.free()


## Each taste word in the line is a note of the finished cup, and each note is in the line.
func test_the_line_agrees_with_the_taste_rules(t: TestContext) -> void:
	var station := _open(t)
	var words: Dictionary[StringName, String] = {&"sour": "sour", &"bitter": "bitter", &"weak": "thin", &"strong": "strong"}
	for setting: int in [3, 6, 7, 8, 9, 10, 13]:
		for dose_g: float in [13.0, 16.5, 18.0, 19.5, 24.0]:
			for stop_g: float in [15.0, 30.0, 33.5, 36.0, 38.5, 42.0, 50.0]:
				var params := _cup(setting, dose_g)
				var result := _play(station, params, stop_g)
				var cup: Cup = params["cup"]
				cup.record(&"extract", result)
				var notes := Taste.score(cup).notes
				var line := _message(station)
				var at := "grind %d, %.1f g, stop at %.1f g: %s" % [setting, dose_g, stop_g, line]
				for note in words:
					if (note in notes) != (words[note] in line):
						t.check(false, "%s does not agree with %s" % [notes, at])
				if ("balanced" in line) != notes.is_empty():
					t.check(false, "balanced is wrong for %s" % at)
				if ("Stopped" in line) and result.quality == 1.0 or result.quality < 1.0 and not ("topped" in line or "saved" in line):
					t.check(false, "quality %.2f does not agree with %s" % [result.quality, at])
				var label := station.get_node("%Message") as Label
				if label.get_line_count() * label.get_line_height() > label.size.y:
					t.check(false, "no room for %s" % at)
				if line.count(". ") + 1 > 2:
					t.check(false, "more than two sentences: %s" % at)
	t.equal(_results.size(), 245, "all played")
	station.free()


func test_the_yield_window(t: TestContext) -> void:
	var station := _open(t)
	for stop_g: float in [32.3, 39.6]:
		t.near(_play(station, {}, stop_g).quality, 1.0, 0.0001, "%.1f g is in the window" % stop_g)
	t.near(_play(station, {}, 43.6).quality, 0.5, 0.02, "one window beyond")
	station.tolerance_scale = 2.0
	for stop_g: float in [28.6, 43.3]:
		t.near(_play(station, {}, stop_g).quality, 1.0, 0.0001, "%.1f g is in a double window" % stop_g)
		t.check(not "topped" in _message(station), "a full score is not blamed: %s" % _message(station))
	station.free()


## A sour shot under 25 s must not show "25 s" next to "Good: 25 to 30 s".
func test_the_shown_time_agrees_with_the_judgement(t: TestContext) -> void:
	var station := _open(t)
	var seen := {}
	for tenth in range(155, 215):
		var result := _play(station, _cup(8, tenth / 10.0), 36.0)
		var taste := Extraction.taste(Content.drink("latte"), result.values["seconds"])
		seen[taste] = true
		var shown := (station.get_node("%Time") as Label).text
		if Extraction.taste(Content.drink("latte"), shown.to_float()) != taste:
			t.check(false, "%.2f s is %s but shows as %s" % [result.values["seconds"], taste, shown])
		if not shown in _message(station):
			t.check(false, "%s is not in: %s" % [shown, _message(station)])
	t.equal(seen.size(), 3, "sour, balanced and bitter shots were played")
	station.free()


func test_a_long_time_has_room(t: TestContext) -> void:
	var station := _open(t)
	_play(station, _cup(1), INF)
	await t.tree.process_frame
	var time := station.get_node("%Time") as Label
	var good := station.get_node("%Good") as Label
	t.check(time.text.length() >= 5, "three digits: %s" % time.text)
	t.check(not time.get_global_rect().intersects(good.get_global_rect()), "the two texts do not overlap")
	station.free()


func test_the_line_stays_for_a_moment(t: TestContext) -> void:
	var station := _open(t)
	_action(station).pressed.emit()
	t.near(_run_to(station, 36.0), 8.0, 0.1, "a good shot takes 8 real seconds to the mark")
	_action(station).pressed.emit()
	for i in 42:
		station.advance(FRAME)
	t.check(_action(station).disabled, "Continue waits after 0.7 s")
	for i in 12:
		station.advance(FRAME)
	t.check(not _action(station).disabled, "Continue is ready after 0.9 s")
	station.free()


func test_the_weight_is_hidden_until_the_stop(t: TestContext) -> void:
	var station := _open(t)
	var weight := station.get_node("%Weight") as Label
	t.equal(weight.text, "0.0 g", "an empty glass")
	_action(station).pressed.emit()
	for yield_g: float in [1.0, 20.0, 36.0]:
		_run_to(station, yield_g)
		t.equal(weight.text, "-- g", "hidden at %d g" % roundi(yield_g))
	_action(station).pressed.emit()
	for i in 12:
		station.advance(FRAME)
	t.check(weight.text != "-- g" and weight.text.to_float() > 0.0 and weight.text.to_float() < station.rules.yield_g, "the scale settles: %s" % weight.text)
	for i in 42:
		station.advance(FRAME)
	t.equal(weight.text, "%.1f g" % station.rules.yield_g, "exact when Continue is ready")
	station.free()


func test_the_text_gives_the_task(t: TestContext) -> void:
	var station := _open(t)
	var instruction := (station.get_node("%Instruction") as Label).text
	t.check("36 g mark" in instruction and "golden" in instruction, "the glass and the stream: %s" % instruction)
	t.check("middle of the crema" in instruction, "which part of the crema counts: %s" % instruction)
	var ready := station.get_node("%Message") as Label
	t.check("golden foam" in ready.text, "what crema is: %s" % ready.text)
	t.check(ready.get_line_count() * ready.get_line_height() <= ready.size.y, "and it fits")
	_play(station, {}, 43.0)
	t.check("middle of the crema" in _message(station), "a late stop says it again: %s" % _message(station))
	var label := station.get_node("%Instruction") as Label
	var width := label.get_theme_font(&"font").get_string_size(instruction, HORIZONTAL_ALIGNMENT_LEFT, -1, label.get_theme_font_size(&"font_size")).x
	t.check(width <= label.size.x, "the task fits its line: %d of %d" % [width, label.size.x])
	for setting: int in [7, 9]:
		station.begin(_cup(setting))
		_action(station).pressed.emit()
		_run_to(station, 5.0)
		t.check("Watch the time" in _message(station), "grind %d can be saved: %s" % [setting, _message(station)])
	station.free()


## The player sees the time and the stream, and stops a little later or earlier.
func test_the_stop_can_save_a_slightly_wrong_grind(t: TestContext) -> void:
	var station := _open(t)
	var cases: Array[Array] = [[9, 38.9, "A little longer saved a fast shot"], [7, 33.0, "A little earlier saved a slow shot"]]
	for case in cases:
		var result := _play(station, _cup(case[0] as int), case[1] as float)
		t.near(result.quality, 1.0, 0.0001, "grind %d" % case[0])
		t.check("balanced" in _message(station) and (case[2] as String) in _message(station), "the line: %s" % _message(station))
		_play(station, _cup(case[0] as int), 36.0)
		t.check(not "saved" in _message(station) and not "balanced" in _message(station), "at the mark it is not saved: %s" % _message(station))
	_play(station, {}, 38.0)
	t.check(not "saved" in _message(station), "nothing to save with the right grind")
	# A little past the window the cup is still saved, so the line does not blame the player.
	for case: Array in [[9, 40.1, "a little less"], [7, 31.7, "a little more"]]:
		var result := _play(station, _cup(case[0] as int), case[1] as float)
		t.check(result.quality > 0.75 and result.quality < 1.0, "grind %d: %.2f" % [case[0], result.quality])
		t.check("saved" in _message(station) and (case[2] as String) in _message(station) and not "Stopped" in _message(station), "the line: %s" % _message(station))
	station.free()


## The stars of an espresso with this extraction, and all other steps perfect.
func _stars(setting: int, dose_g: float, yield_g: float, seconds: float) -> int:
	var cup := Cup.new("espresso", "house")
	for step in Content.drink("espresso").steps:
		cup.record(step, StepResult.new(1.0, {}))
	cup.record(&"grind", StepResult.new(1.0, {"setting": setting}))
	cup.record(&"weigh", StepResult.new(1.0, {"dose_g": dose_g}))
	var quality := clampf(1.0 - (absf(yield_g - 36.0) - 3.8) / 7.6, 0.0, 1.0)
	cup.record(&"extract", StepResult.new(quality, {"yield_g": yield_g, "seconds": seconds}))
	return Taste.score(cup).stars


## The same, for a player who stops at a weight or at a time (the other one is INF). 15 % of the
## time goes by before the first drops.
func _stars_at(setting: int, dose_g: float, stop_g: float, stop_seconds := INF) -> int:
	var full := Extraction.shot_seconds(Content.drink("latte"), setting, 8, dose_g)
	var progress := minf(0.15 + 0.85 * stop_g / 36.0, stop_seconds / full)
	return _stars(setting, dose_g, 36.0 * (progress - 0.15) / 0.85, full * progress)


## Reads the second sentence as a player does, obeys each part of it, and counts the stars.
func test_the_advice_never_costs_a_star(t: TestContext) -> void:
	var station := _open(t)
	var seen := {}
	for setting in range(4, 14):
		for dose_g: float in [14.0, 16.0, 17.0, 18.0, 19.0, 20.0, 23.0]:
			for stop_g: float in [20.0, 26.0, 29.0, 30.2, 31.0, 32.0, 34.0, 36.0, 38.0, 39.5, 40.1, 41.0, 41.8, 43.0, 45.0, 50.0]:
				var result := _play(station, _cup(setting, dose_g), stop_g)
				var before := _stars(setting, dose_g, result.values["yield_g"], result.values["seconds"])
				var line := _message(station)
				var advice := line.substr(line.find(". ")).to_lower()
				var label := station.get_node("%Message") as Label
				if label.get_line_count() * label.get_line_height() > label.size.y or line.count(". ") > 1:
					t.check(false, "too long: %s" % line)
				var after: Dictionary[String, int] = {}
				if "36 g mark" in advice:
					after["mark"] = _stars_at(setting, dose_g, 36.0)
				if "25 s" in advice:
					after["25 s"] = _stars_at(setting, dose_g, INF, 25.3)
				if "before 30 s" in advice:
					after["30 s"] = _stars_at(setting, dose_g, INF, 29.3)
				if "a little less" in advice:
					after["less"] = _stars_at(setting, dose_g, 39.8)
				if "a little more" in advice:
					after["more"] = _stars_at(setting, dose_g, 32.2)
				if "grind finer" in advice:
					after["finer"] = _stars_at(maxi(setting - 1, 1), dose_g, 36.0)
				if "grind coarser" in advice:
					after["coarser"] = _stars_at(setting + 1, dose_g, 36.0)
				if "weigh 18 g" in advice:
					after["dose"] = _stars_at(setting, 18.0, 36.0)
				if after.is_empty() and (result.quality < 1.0 or before < 3):
					t.check(false, "no advice for grind %d, %.0f g, stop at %.1f g: %s" % [setting, dose_g, stop_g, line])
				for part in after:
					seen[part] = true
					if after[part] < before:
						t.check(false, "'%s' costs a star (%d to %d) at grind %d, %.0f g, stop at %.1f g: %s" % [part, before, after[part], setting, dose_g, stop_g, line])
	t.equal(seen.size(), 8, "each kind of advice was given: %s" % [seen.keys()])
	station.free()


func test_a_failed_shot_tells_about_the_save(t: TestContext) -> void:
	var station := _open(t)
	# The grind, the dose, the words that must be there.
	for case: Array in [[9, 18.0, "or let it run to 25 s"], [7, 18.0, "or stop it just before 30 s"], [8, 16.0, "or let it run to 25 s"]]:
		_play(station, _cup(case[0] as int, case[1] as float), 36.0)
		t.check((case[2] as String) in _message(station), "grind %d, %.0f g: %s" % [case[0], case[1], _message(station)])
	for setting: int in [6, 10]:
		_play(station, _cup(setting), 36.0)
		t.check(not " or " in _message(station), "grind %d cannot be saved: %s" % [setting, _message(station)])
	station.free()


## 19 g looks perfect, but it turns bitter inside the yield window.
func test_a_dose_that_is_a_little_off_warns(t: TestContext) -> void:
	var station := _open(t)
	# The dose, words that must be there.
	for case: Array in [[19.0, "slow from the extra coffee"], [17.0, "fast, with less coffee"]]:
		station.begin(_cup(8, case[0] as float))
		_action(station).pressed.emit()
		_run_to(station, 5.0)
		t.equal(station.rules.flow, ShotRules.Flow.EVEN, "%.0f g still runs evenly" % case[0])
		t.check((case[1] as String) in _message(station) and "Watch the time" in _message(station), "%.0f g: %s" % [case[0], _message(station)])
	station.begin(_cup(8))
	_action(station).pressed.emit()
	_run_to(station, 5.0)
	t.check(not "Watch the time" in _message(station), "nothing to watch at 18 g: %s" % _message(station))
	station.free()


func test_the_middle_of_the_crema_is_the_level(t: TestContext) -> void:
	var station := _open(t)
	for setting: int in [8, 9, 12]:
		station.begin(_cup(setting))
		_action(station).pressed.emit()
		for grams: float in [20.0, 36.0, 44.0]:
			_run_to(station, grams)
			var crema := station.crema_span()
			t.check(crema.y - crema.x > 4.0, "the crema is visible: %s" % crema)
			t.near((crema.x + crema.y) / 2.0, station.level_y(station.rules.yield_g), 0.01, "grind %d at %.0f g" % [setting, grams])
	t.check(station.level_y(36.0) < station.level_y(20.0), "a higher level is higher on the screen")
	station.free()


## A player who sees the mark go through any part of the crema and presses 0.2 to 0.4 s later.
## The instruction says "still golden", so a shot that can be saved must not be blond in the window.
func test_a_shot_that_can_be_saved_stays_golden(t: TestContext) -> void:
	var station := _open(t)
	for setting: int in [7, 9]:
		station.begin(_cup(setting))
		_action(station).pressed.emit()
		_run_to(station, 39.5)
		t.check(station.rules.stream_tone() < 1.5, "grind %d is golden at 39.5 g: %.2f" % [setting, station.rules.stream_tone()])
		_run_to(station, 40.5)
		t.check(station.rules.stream_tone() > 1.5, "grind %d is blond at 40.5 g: %.2f" % [setting, station.rules.stream_tone()])
	station.free()


func test_an_attentive_player_does_well(t: TestContext) -> void:
	var station := _open(t)
	var crema: float = ExtractStation.FLOW_CREMA[ShotRules.Flow.EVEN]
	for reading: float in [-0.5, -0.25, 0.0, 0.25, 0.5]:
		for frames: int in [12, 18, 24]:
			station.begin({})
			_action(station).pressed.emit()
			_run_to(station, 36.0 + reading * crema)
			for i in frames:
				station.advance(FRAME)
			_action(station).pressed.emit()
			for i in 60:
				station.advance(FRAME)
			_action(station).pressed.emit()
			var at := "level read %.1f g off, %.1f s late, stopped at %.1f g" % [reading * crema, frames * FRAME, station.rules.yield_g]
			t.check(_results[-1].quality >= (1.0 if absf(reading) < 0.3 else 0.75), "%.2f for %s" % [_results[-1].quality, at])
	station.free()


## With the right grind and dose, a full score, a balanced taste and a golden stream are one thing.
func test_score_taste_and_colour_have_the_same_limits(t: TestContext) -> void:
	var station := _open(t)
	for tenth in range(300, 430, 2):
		var result := _play(station, {}, tenth / 10.0)
		var is_full := result.quality == 1.0
		var seconds: float = result.values["seconds"]
		var yield_g: float = result.values["yield_g"]
		if is_full and Extraction.taste(Content.drink("latte"), seconds) != &"balanced":
			t.check(false, "%.1f g has a full score but is %s" % [yield_g, Extraction.taste(Content.drink("latte"), seconds)])
		if yield_g > 36.0 and is_full != (station.rules.stream_tone() < 1.5):
			t.check(false, "%.1f g: score %.2f, tone %.2f" % [yield_g, result.quality, station.rules.stream_tone()])
	t.equal(_results.size(), 65, "all played")
	station.free()


func test_a_double_tap_does_not_skip(t: TestContext) -> void:
	var station := _open(t)
	_action(station).pressed.emit()
	_action(station).pressed.emit()
	t.check(station.is_pouring(), "a double tap on Start does not stop the shot")
	t.check(_action(station).disabled, "Stop waits for the first drops")
	_run_to(station, 36.0)
	t.check(not _action(station).disabled, "Stop is ready")
	_action(station).pressed.emit()
	_action(station).pressed.emit()
	t.equal(_results.size(), 0, "a double tap on Stop does not skip the line")
	station.free()


func test_keyboard_alone(t: TestContext) -> void:
	var station := _open(t)
	await t.tree.process_frame
	for yield_g: float in [36.0, 0.0, 0.0]:
		for pressed: bool in [true, false]:
			var key := InputEventKey.new()
			key.keycode = KEY_ENTER
			key.pressed = pressed
			t.tree.root.push_input(key)
		_run_to(station, yield_g)
		if not station.is_pouring():
			for i in 60:
				station.advance(FRAME)
	t.equal(_results.size(), 1, "Enter starts, stops and continues")
	t.near(_results[0].quality, 1.0, 0.0001, "quality")
	station.free()


func test_touches_do_not_break_it(t: TestContext) -> void:
	var station := _open(t)
	_action(station).pressed.emit()
	for index: int in [1834729, 2]:
		for pressed: bool in [true, false]:
			var event := InputEventScreenTouch.new()
			event.index = index
			event.pressed = pressed
			event.position = Vector2(300, 300)
			station.feed(event)
	t.tree.root.propagate_notification(Node.NOTIFICATION_WM_WINDOW_FOCUS_OUT)
	t.check(station.is_pouring(), "only the button stops the shot")
	station.advance(30.0)
	t.check(station.is_pouring() and station.rules.yield_g < 36.0, "a long pause of the browser does not spill the shot")
	station.free()


func test_a_restart_is_clean_and_repeats(t: TestContext) -> void:
	var station := _open(t)
	var first := _play(station, _cup(10), 30.0)
	station.begin(_cup(10))
	t.near(station.rules.yield_g, 0.0, 0.0001, "an empty glass")
	t.check("Start" in _action(station).text, "ready to start")
	var second := _play(station, _cup(10), 30.0)
	t.equal(second.values, first.values, "the same params give the same shot")
	station.free()


func test_odd_cups(t: TestContext) -> void:
	var station := _open(t)
	var result := _play(station, {"cup": Cup.new("latte", "house"), "bean": Content.bean("yirgacheffe")}, 36.0)
	t.near(result.values["seconds"], 27.5, 0.5, "a cup without results gets the ideal shot")
	result = _play(station, _cup(8, 0.0), 36.0)
	t.near(result.values["seconds"], 0.0, 0.0001, "no coffee: only water, but no crash")
	station.free()


func test_assist(t: TestContext) -> void:
	var station := _open(t, _cup(20), true)
	t.check(not _action(station).visible, "the own button is hidden")
	station.assist_button().pressed.emit()
	t.near(_results[0].quality, Station.ASSIST_QUALITY, 0.0001, "quality")
	t.equal(_results[0].values, {"seconds": 27.5, "yield_g": 36.0}, "values without a fault note")
	station.assist = false
	station.begin({})
	t.check(_action(station).visible, "the button comes back")
	station.free()


func test_sizes(t: TestContext) -> void:
	for window: Vector2i in [Vector2i(1280, 720), Vector2i(844, 390)]:
		t.tree.root.size = window
		var station := _open(t)
		await t.tree.process_frame
		var button := _action(station)
		t.check(button.size.x >= 80.0 and button.size.y >= 80.0, "the button is %s" % button.size)
		t.check(station.get_global_rect().encloses(button.get_global_rect()), "on the screen at %s" % window)
		for label in station.find_children("*", "Label", true, false):
			t.check((label as Label).get_theme_font_size(&"font_size") >= 24, "%s has readable text" % label.name)
		station.free()
	t.tree.root.size = Vector2i(1280, 720)


## The player reads this line: it must be where an even shot leaves the good yield.
func test_the_zone_lines_are_at_the_limits_of_the_score(t: TestContext) -> void:
	var station := _open(t)
	var lines: PackedFloat32Array = station.zone_lines()
	t.equal(lines.size(), 2, "dark | golden | blond")
	station.rules.yield_g = 36.0 + ShotRules.YIELD_WINDOW_G
	t.near(station.rules.stream_tone(), 1.5, 0.0001, "the end of the yield window")
	t.near(station.strip_x(station.rules.stream_tone()), lines[1], 0.001, "golden | blond")
	t.near(station.strip_x(0.5), lines[0], 0.001, "dark | golden")
	t.near(lines[1], ExtractStation.STRIP.position.x + ExtractStation.STRIP.size.x * 0.75, 0.001, "on the paper card")
	station.free()


## The middle of the crema is at the mark when the yield is the target.
func test_the_marks_agree_with_the_rules(t: TestContext) -> void:
	var station := _open(t)
	station.rules.yield_g = 36.0
	t.near(station.window_score(station.rules.yield_g - station.rules.target_g, 0.001), 1.0, 0.0001, "the best yield")
	var crema := station.crema_span()
	t.near(station.mark_y(), (crema.x + crema.y) / 2.0, 0.01, "the mark on the glass")
	t.near(station.scale_mark_x(), station._scale_x(station.rules.yield_g), 0.01, "the mark on the scale")
	station.free()
