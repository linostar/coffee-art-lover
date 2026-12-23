class_name CupAdvice
extends RefCounted
## Why a cup has fewer than 3 stars, and what to do next. It reads the results of the steps, never
## the taste word alone, because one taste can have several causes.
##
## A cup with a taste fault gets the step that made the fault, a cup without one its weakest step.
## For a shot, the rules are those of ExtractStation._cause(), so that the result says what the
## station said some seconds before. tests/test_counter_advice.gd compares the two.

const ASSIST := {
	"step": &"", "cause": "Assist makes a good cup.",
	"action": "Switch it off and try: your own hands can make a great one.",
}
const OWN_SHAPE := {
	"step": &"latte_art", "cause": "The shape on top is your own.",
	"action": "For a heart: hold still, pull back, then push forward fast.",
}


## {step: StringName, cause: String, action: String}, or {} for 3 stars, and for a good pattern that
## is not the one of the order: that reason is in the order (Counter.ORDER_ADVICE). `art` is the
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
				if _quality(cup, step) > Station.ASSIST_QUALITY + 0.0001:
					return OWN_SHAPE
		if _is_by_assist(cup, drink, step):
			return ASSIST
		if step == &"extract":
			step = _shot_step(cup, drink)
	if cup.result(step) == null or cup.result(step).values.is_empty():
		return _advice(step, "One step is missing: %s." % ProgressRow.NAMES[step].to_lower(), "Do every step next time.")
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
	if step == &"bean" or not is_equal_approx(_quality(cup, step), Station.ASSIST_QUALITY):
		return false
	var values := cup.result(step).values
	var total: float = drink.targets.get("water_g", 0.0)
	return is_equal_approx(values.get("water_g", total), total) and values.get("fill", 1.0) >= 1.0


## The step to change for another shot: grind, weigh or extract. Grind, dose and stop each pull the
## time of the shot (log scale, 0 = as in the recipe). The strongest pull towards the fault is the
## cause. With a good time, the dose and the stop pull the strength.
static func _shot_step(cup: Cup, drink: Drink) -> StringName:
	var shot := _shot_seconds(cup, drink)
	var seconds := _value(cup, &"extract", "seconds")
	var grams := _value(cup, &"extract", "yield_g")
	if is_nan(shot) or is_nan(seconds) or is_nan(grams):
		return &"extract"
	var grind := _grind_off(cup, drink) * -log(ExtractStation.CLICK)
	var dose := log(maxf(_value(cup, &"weigh", "dose_g"), 0.1) / drink.targets["dose_g"])
	var ratio := _ratio(cup, drink, grams)
	var time := Extraction.taste(seconds)
	var main := &"extract"
	if time != &"balanced":
		var side := -1.0 if time == &"sour" else 1.0
		main = _strongest({&"grind": grind * side, &"weigh": dose * side, &"extract": log(maxf(seconds, 0.1) / shot) * side})
	elif ratio > Taste.WEAK_RATIO or ratio < Taste.STRONG_RATIO:
		var side := 1.0 if ratio > Taste.WEAK_RATIO else -1.0
		main = _strongest({&"weigh": -dose * side, &"extract": log(maxf(grams, 0.1) / drink.targets["yield_g"]) * side})
	if main != &"extract" or _is_good_at(cup, drink, drink.targets["yield_g"]) or _stop_can_save(cup, drink):
		return main
	# No stop makes this shot good, so what makes it slow, fast or strong comes first.
	if Extraction.taste(shot) == &"balanced":
		return &"weigh"
	var pull := signf(shot - ExtractStation.GOOD_SECONDS)
	return _strongest({&"grind": grind * pull, &"weigh": dose * pull})


static func _strongest(pulls: Dictionary[StringName, float]) -> StringName:
	var best: StringName = pulls.keys()[0]
	for step in pulls:
		if pulls[step] > pulls[best]:
			best = step
	return best


## The time of the full shot, with this grind and dose.
static func _shot_seconds(cup: Cup, drink: Drink) -> float:
	var off := _grind_off(cup, drink)
	var dose := _value(cup, &"weigh", "dose_g")
	return NAN if is_nan(off) or is_nan(dose) else Extraction.shot_seconds(int(off), 0, dose)


## Clicks from the ideal setting, more is coarser.
static func _grind_off(cup: Cup, drink: Drink) -> float:
	if cup.bean_id == "":
		return NAN
	var bean := Content.bean(cup.bean_id)
	return _value(cup, &"grind", "setting") - (bean.grind_filter if &"v60" in drink.steps else bean.grind_espresso)


## Compared with the recipe: 1.0 is the same strength, more is thinner.
static func _ratio(cup: Cup, drink: Drink, grams: float) -> float:
	return (grams / _value(cup, &"weigh", "dose_g")) / (drink.targets["yield_g"] / drink.targets["dose_g"])


static func _is_good_at(cup: Cup, drink: Drink, grams: float) -> bool:
	var part: float = ExtractStation.FIRST_DROPS + (1.0 - ExtractStation.FIRST_DROPS) * grams / drink.targets["yield_g"]
	return Extraction.taste(_shot_seconds(cup, drink) * part) == &"balanced" and _has_strength(cup, drink, grams)


static func _has_strength(cup: Cup, drink: Drink, grams: float) -> bool:
	var ratio := _ratio(cup, drink, grams)
	return ratio >= Taste.STRONG_RATIO and ratio <= Taste.WEAK_RATIO


## The mark gives a sour or bitter cup, but a stop near it, at the edge of the good time, does not.
static func _stop_can_save(cup: Cup, drink: Drink) -> bool:
	if Extraction.taste(_shot_seconds(cup, drink)) == &"balanced":
		return false
	var grams := _rescue_g(cup, drink)
	# At this distance from the mark, the quality of the stop falls to that of an Assist press.
	var window := ExtractStation.YIELD_WINDOW_G * (1.0 + (1.0 - Station.ASSIST_QUALITY) * Station.FALLOFF)
	return absf(grams - drink.targets["yield_g"]) <= window and _has_strength(cup, drink, grams)


## The first yield with a good time in a fast shot, or the last one in a slow shot.
static func _rescue_g(cup: Cup, drink: Drink) -> float:
	var shot := _shot_seconds(cup, drink)
	var edge := Extraction.SECONDS_MIN if shot < ExtractStation.GOOD_SECONDS else Extraction.SECONDS_MAX
	return drink.targets["yield_g"] * (edge / shot - ExtractStation.FIRST_DROPS) / (1.0 - ExtractStation.FIRST_DROPS)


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
	if _value(cup, &"tamp", "tilt_deg") / TampStation.LEVEL_WINDOW >= absf(pressure - 1.0) / TampStation.PRESSURE_WINDOW:
		return _advice(&"tamp", "The coffee was tilted, and water runs to one side.", "Keep the bubble in the ring while you press.")
	if pressure > 1.0:
		return _advice(&"tamp", "The coffee was pressed too hard.", "Let go at the mark next time.")
	return _advice(&"tamp", "The coffee was still soft.", "Press down to the mark next time.")


static func _stop(cup: Cup, drink: Drink) -> Dictionary:
	var grams := _value(cup, &"extract", "yield_g")
	var mark: float = drink.targets["yield_g"]
	var goal := mark
	var limit := "the %d g mark" % roundi(mark)
	if _stop_can_save(cup, drink):
		goal = _rescue_g(cup, drink)
		limit = "%d s" % roundi(Extraction.SECONDS_MIN) if goal > mark else "just before %d s" % roundi(Extraction.SECONDS_MAX)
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
			return _advice(&"steam", "Warm milk at the surface made big bubbles.", "Go deeper at %d °C, and stay there." % SteamStation.AIR_END_C)
		&"no_roll":
			return _advice(&"steam", "The foam still had big bubbles.", "Roll longer, deep and to the side.")
		&"much":
			return _advice(&"steam", "The milk had too much foam.", "Add a little less air next time.")
	return _advice(&"steam", "The foam was thin.", "Add more air while the milk is cool.")


## The words of the station, for a pour without a pattern.
static func _art(cup: Cup) -> Dictionary:
	var fault: StringName = cup.result(&"latte_art").values.get("fault", &"")
	if LatteArtStation.CAUSES.has(fault):
		var words := LatteArtStation.CAUSES[fault]
		var action: String = words[1]
		return _advice(&"latte_art", words[0] as String, action.left(1).to_upper() + action.substr(1) + ".")
	if fault != &"":
		return _advice(&"latte_art", "The art was not finished.", "Follow the numbers of the guide, up to the cut.")
	return _advice(&"latte_art", "The foam had no clear pattern.", "Try a new pour next time: it is free.")


## The largest loss, with the weights of the station.
static func _pour(cup: Cup, drink: Drink) -> Dictionary:
	var water := _value(cup, &"v60", "water_g")
	var total: float = drink.targets["water_g"]
	var poured := minf(water / total, 1.0)
	var off := (absf(water - total) - V60Station.WATER_WINDOW_G) / (V60Station.WATER_WINDOW_G * Station.FALLOFF)
	var amount := V60Station.WEIGHT_WATER * clampf(off, 0.0, 1.0) + (1.0 - poured) * (V60Station.WEIGHT_COVERAGE + V60Station.WEIGHT_LEVEL)
	var dry := inverse_lerp(V60Station.LOST_RANGE.x, V60Station.LOST_RANGE.y, 1.0 - _value(cup, &"v60", "coverage"))
	dry = poured * V60Station.WEIGHT_COVERAGE * clampf(dry, 0.0, 1.0)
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
