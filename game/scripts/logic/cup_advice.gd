class_name CupAdvice
extends RefCounted
## Why a cup has fewer than 3 stars, and what to do next. It reads the results of the steps, never
## the taste word alone, because one taste can have several causes.
##
## A cup with a taste fault gets the step that made the fault, a cup without one its weakest step.
## For a shot, the rules are ShotRules, as in the station, so that the result says what the station
## said some seconds before. tests/test_counter_advice.gd compares the two.

const ASSIST := {
	"step": &"", "cause": "Assist makes a good cup.",
	"action": "Switch it off and try: your own hands can make a great one.",
}
const OWN_SHAPE := {
	"step": &"latte_art", "cause": "The shape on top is your own.",
	"action": "For a heart: hold still, pull back, then push forward fast.",
}


## {step: StringName, cause: String, action: String}, or {} for 3 stars, and for a good pattern that
## is not the one of the order: that reason is in the order (CustomerLines.order_advice). `art` is the
## pattern of the order, "" for a free pour.
static func of(cup: Cup, art: String) -> Dictionary:
	var drink := Content.drink(cup.drink_id)
	var taste := Taste.score(cup)
	if drink == null or taste.stars == 3:
		return {}
	var step := &""
	for one in _fault_steps(cup, drink, taste.notes):
		if step == &"" or _loss(cup, drink, one) > _loss(cup, drink, step):
			step = one
	if step == &"":
		step = _weakest(cup, drink)
		if step == &"latte_art" and cup.result(step) != null:
			var pattern: String = cup.result(step).values.get("pattern", "")
			if pattern != "" and art not in ["", pattern]:
				return {}
			if pattern == "" and art == "":
				# Nobody asked for a pattern.
				step = _weakest(cup, drink, step)
				if _quality(cup, step) > StepResult.ASSIST_QUALITY + 0.0001:
					return OWN_SHAPE
		if _is_by_assist(cup, drink, step):
			return ASSIST
		if step == &"extract":
			step = _shot_step(cup, drink)
	if cup.result(step) == null or cup.result(step).values.is_empty():
		return _advice(step, "One step is missing: %s." % Drink.STEP_NAMES[step].to_lower(), "Do every step next time.")
	return _advice_for(step, cup, drink)


## The steps that made the taste faults.
static func _fault_steps(cup: Cup, drink: Drink, notes: Array[StringName]) -> Array[StringName]:
	var steps: Array[StringName] = []
	var is_shot := &"extract" in drink.steps
	for note in notes:
		match note:
			&"scalded", &"cold", &"flat_foam":
				steps.append(&"steam")
			&"sour", &"bitter":
				steps.append(_shot_step(cup, drink) if is_shot else &"grind")
			&"weak", &"strong":
				if is_shot:
					steps.append(_shot_step(cup, drink))
					continue
				steps.append(&"v60")
				var dose := _value(cup, &"weigh", "dose_g")
				var recipe: float = drink.targets["dose_g"]
				if dose < recipe if note == &"weak" else dose > recipe:
					steps.append(&"weigh")
	return steps


## The lowest quality. Of two equal steps, the one that counts more.
static func _weakest(cup: Cup, drink: Drink, without := &"") -> StringName:
	var weakest := drink.steps[0]
	for step in drink.steps:
		if step == without:
			continue
		var more := _quality(cup, step) - _quality(cup, weakest)
		if is_zero_approx(more) and drink.weights[step] > drink.weights[weakest] or more < -0.0001:
			weakest = step
	return weakest


## An Assist press: its quality, and no fault in the values. By hand, some steps can get the same
## quality with too much water or with gaps in the ice, and a wrong bean can get it too.
static func _is_by_assist(cup: Cup, drink: Drink, step: StringName) -> bool:
	if step == &"bean" or not is_equal_approx(_quality(cup, step), StepResult.ASSIST_QUALITY):
		return false
	var values := cup.result(step).values
	var total: float = drink.targets.get("water_g", 0.0)
	return is_equal_approx(values.get("water_g", total), total) and values.get("fill", 1.0) >= 1.0


## The step to change for another shot: grind, weigh or extract.
static func _shot_step(cup: Cup, drink: Drink) -> StringName:
	var shot := _shot(cup, drink)
	if is_nan(shot.shot_seconds) or is_nan(shot.seconds) or is_nan(shot.yield_g):
		return &"extract"
	var steps: Dictionary[StringName, StringName] = {&"grind": &"grind", &"dose": &"weigh", &"stop": &"extract"}
	return steps[shot.fix()]


## The shot in the cup, with the normal tolerance. A value that is missing is NAN.
static func _shot(cup: Cup, drink: Drink) -> ShotRules:
	var shot := ShotRules.new(drink, _grind_off(cup, drink), _value(cup, &"weigh", "dose_g"))
	shot.stopped_at(_value(cup, &"extract", "seconds"), _value(cup, &"extract", "yield_g"))
	return shot


## Clicks from the ideal setting, more is coarser.
static func _grind_off(cup: Cup, drink: Drink) -> float:
	if cup.bean_id == "":
		return NAN
	var bean := Content.bean(cup.bean_id)
	return _value(cup, &"grind", "setting") - (bean.grind_filter if &"v60" in drink.steps else bean.grind_espresso)


# --- Words ---


static func _advice_for(step: StringName, cup: Cup, drink: Drink) -> Dictionary:
	match step:
		&"bean":
			return _advice(step, "This bean did not fit the wish.", "Compare the words with the cards again.")
		&"weigh":
			var dose := _value(cup, step, "dose_g")
			var recipe: float = drink.targets["dose_g"]
			return _advice(step, "Too %s coffee: %s g." % ["little" if dose < recipe else "much", String.num(dose, 1).trim_suffix(".0")], "Weigh %d g next time." % roundi(recipe))
		&"grind":
			var off := _grind_off(cup, drink)
			var close := "a little " if absf(off) < 2.0 else ""
			if off < 0.0:
				return _advice(step, "The grind was %stoo fine: the water ran slowly." % close, "Grind coarser next time.")
			return _advice(step, "The grind was %stoo coarse: the water ran fast." % close, "Grind finer next time.")
		&"distribute":
			return _advice(step, "Clumps stayed in the coffee.", "Comb through all of them next time.")
		&"tamp":
			return _tamp(cup)
		&"extract":
			return _stop(cup, drink)
		&"steam":
			return _milk(cup, drink)
		&"latte_art":
			var pattern: String = cup.result(step).values.get("pattern", "")
			if pattern != "":
				return _advice(step, "The %s could be a little clearer." % pattern, "Try a new pour next time: it is free.")
			return _art(cup)
		&"v60":
			return _pour(cup, drink)
		&"ice":
			if _value(cup, step, "fill") < 1.0:
				return _advice(step, "There were gaps in the ice.", "Fill the glass up to the ice line.")
			return _advice(step, "Ice above the line took the place of the drink.", "Keep the ice under the line.")
	# Build, and a step that is new.
	return _advice(step, "One layer was not right.", "Pour each one to its mark, in the order of the recipe book.")


static func _tamp(cup: Cup) -> Dictionary:
	var pressure := _value(cup, &"tamp", "pressure")
	if _value(cup, &"tamp", "tilt_deg") / TampRules.LEVEL_WINDOW >= absf(pressure - 1.0) / TampRules.PRESSURE_WINDOW:
		return _advice(&"tamp", "The coffee was tilted, and water runs to one side.", "Keep the bubble in the ring while you press.")
	if pressure > 1.0:
		return _advice(&"tamp", "The coffee was pressed too hard.", "Let go at the mark next time.")
	return _advice(&"tamp", "The coffee was still soft.", "Press down to the mark next time.")


static func _stop(cup: Cup, drink: Drink) -> Dictionary:
	var shot := _shot(cup, drink)
	var grams := shot.yield_g
	var goal := shot.target_g
	var limit := "the %d g mark" % roundi(goal)
	if shot.stop_can_save():
		goal = shot.rescue_g()
		limit = "%d s" % roundi(shot.seconds_min) if goal > shot.target_g else "just before %d s" % roundi(shot.seconds_max)
	if grams < goal:
		return _advice(&"extract", "The shot stopped early, at %d g." % roundi(grams), "Let it run to %s." % limit)
	return _advice(&"extract", "The shot ran too long, to %d g." % roundi(grams), ("Stop it %s." if limit.begins_with("just") else "Stop it at %s.") % limit)


## The cause is the one that the station found, because the cup does not show why foam has big bubbles.
static func _milk(cup: Cup, drink: Drink) -> Dictionary:
	var heat := _value(cup, &"steam", "temp_c")
	var stop := "Stop the steam at %d to %d °C." % [drink.targets["temp_min_c"], drink.targets["temp_max_c"]]
	match cup.result(&"steam").values.get("fault", &""):
		&"scalded":
			return _advice(&"steam", "The milk got too hot: %d °C." % ceili(heat), stop)
		&"hot":
			return _advice(&"steam", "The milk was a little too hot: %d °C." % ceili(heat), stop)
		&"cold", &"cool":
			return _advice(&"steam", "The milk was not hot yet: %d °C." % floori(heat), "Keep the steam on until %d °C." % drink.targets["temp_min_c"])
		&"splutter":
			return _advice(&"steam", "Splutter at the surface left big bubbles.", "Keep the tip a little under the surface.")
		&"torn":
			return _advice(&"steam", "Warm milk at the surface made big bubbles.", "Go deeper at %d °C, and stay there." % SteamRules.AIR_END_C)
		&"no_roll":
			return _advice(&"steam", "The foam still had big bubbles.", "Roll longer, deep and to the side.")
		&"much":
			return _advice(&"steam", "The milk had too much foam.", "Add a little less air next time.")
	return _advice(&"steam", "The foam was thin.", "Add more air while the milk is cool.")


## What went wrong and what to change in a new pour, for each fault that a cut pour can have.
const ART_CAUSES: Dictionary[StringName, Array] = {
	&"thin": ["There is little white.", "pour for longer before the cut"],
	&"off_centre": ["The art is far from the middle.", "begin at the ring"],
	&"one_layer": ["There is only one spot.", "lift your finger between the spots"],
	&"few_spots": ["The two spots flowed together.", "pour three spots"],
	&"short_spots": ["Some spots are too small.", "hold each spot a little longer"],
	&"no_wiggle": ["There are no leaves.", "wiggle from side to side"],
	&"few_leaves": ["There are too few leaves.", "wiggle faster, and for longer"],
	&"slow_wiggle": ["The wiggle was too slow.", "wiggle faster from side to side"],
	&"short_cut": ["The cut stopped too early.", "cut to the front edge"],
	&"slow_cut": ["The slow cut left white behind it.", "push forward faster"],
	&"no_pull_back": ["The cut began inside the white.", "pull back behind it first"],
	&"wrong_way": ["The art grew to the front.", "move only back before you cut"],
	&"crooked": ["The art leans to one side.", "stay on the middle line"],
	&"too_much": ["The white fills the cup.", "cut earlier"],
	&"no_lines": ["The layers flowed together.", "move back a little more"],
	&"wiggled": ["There are leaves, not spots.", "hold still on each spot"],
	&"drop": ["White fell in the dent.", "push forward right after you pull back"],
	&"layers": ["There are lines in the white.", "hold the jug still on one place"],
	&"scribble": ["The pen mixed the art.", "use only a few strokes of the pen"],
}


## The words of the station, for a pour without a pattern.
static func _art(cup: Cup) -> Dictionary:
	var fault: StringName = cup.result(&"latte_art").values.get("fault", &"")
	if ART_CAUSES.has(fault):
		var words := ART_CAUSES[fault]
		var action: String = words[1]
		return _advice(&"latte_art", words[0] as String, action.left(1).to_upper() + action.substr(1) + ".")
	if fault != &"":
		return _advice(&"latte_art", "The art was not finished.", "Follow the numbers of the guide, up to the cut.")
	return _advice(&"latte_art", "The foam had no clear pattern.", "Try a new pour next time: it is free.")


## The largest loss, with the rules of V60Brew.
static func _pour(cup: Cup, drink: Drink) -> Dictionary:
	var water := _value(cup, &"v60", "water_g")
	var total: float = drink.targets["water_g"]
	var amount := V60Brew.amount_loss(water, total)
	var dry := V60Brew.coverage_loss(1.0 - _value(cup, &"v60", "coverage"), water, total)
	var high := 1.0 - _quality(cup, &"v60") - amount - dry
	if high > 0.01:
		# High water also opens holes at the wall, and that is the coffee that is lost.
		high += dry
		dry = 0.0
	if high > maxf(amount, dry):
		return _advice(&"v60", "The water stood too high, and ran past the coffee.", "Lift sooner, and let it drain.")
	if dry >= amount:
		return _advice(&"v60", "Part of the coffee gave no taste.", "Pour a slow spiral over all of it.")
	if water < total:
		return _advice(&"v60", "Only %d g of water: a small cup." % roundi(water), "Pour up to %d g." % roundi(total))
	return _advice(&"v60", "Too much water: %d g." % roundi(water), "Stop at %d g." % roundi(total))


static func _advice(step: StringName, cause: String, action: String) -> Dictionary:
	return {"step": step, "cause": cause, "action": action}


static func _quality(cup: Cup, step: StringName) -> float:
	return cup.result(step).quality if cup.result(step) != null else 0.0


static func _loss(cup: Cup, drink: Drink, step: StringName) -> float:
	return drink.weights[step] * (1.0 - _quality(cup, step))


## A measured number, or NAN when it is missing.
static func _value(cup: Cup, step: StringName, key: String) -> float:
	var result := cup.result(step)
	return result.values.get(key, NAN) if result != null else NAN
