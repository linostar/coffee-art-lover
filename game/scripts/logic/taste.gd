class_name Taste
extends RefCounted
## Turns a cup into a score, stars and taste notes.
##
## 3 stars need a high total, no weak step (THREE_STARS_STEP_QUALITY) and no fault note. Each note
## but `balanced` is a fault. No notes at all is not a fault.
##
## Notes come only from the measured step values, never from the quality:
##
## | Note      | Rule                                                                      |
## |-----------|---------------------------------------------------------------------------|
## | sour      | Espresso: under seconds_min of the drink. V60: grind 2+ steps too coarse. |
## | bitter    | Espresso: over seconds_max of the drink. V60: grind 2+ steps too fine.    |
## | weak      | Water for each gram of coffee is over 1.25 x the recipe. V60: also when   |
## |           | the coverage is under 0.8, whatever the ratio.                            |
## | strong    | Water for each gram of coffee is under 0.8 x the recipe.                  |
## | scalded   | Milk over 70 °C.                                                          |
## | cold      | Milk under 55 °C.                                                         |
## | flat_foam | Foam under 0.5.                                                           |
## | balanced  | All steps are done, the extraction is good and there is no other note.    |
##
## "Water" is the espresso yield (recipe 2.0) or the V60 water (recipe 16). In a V60, dry
## coffee gives no taste, so only the wet part of the dose counts (dose x coverage).
## Sour and bitter exclude each other, and so do weak and strong. Sour and weak can come
## together (a fast, long shot), as in a real cup.
## A missing value gives no note of its own, and it also prevents "balanced". A cup with nothing
## poured (0 g) has no coffee to taste: it can only have the milk notes.

const FLOOR := 0.3
const THREE_STARS := 0.85
const TWO_STARS := 0.6
## 3 stars also need this quality in every step, so one skipped step costs a star.
const THREE_STARS_STEP_QUALITY := 0.5
const V60_GRIND_TOLERANCE := 1
const WEAK_RATIO := 1.25
const STRONG_RATIO := 0.8
## A V60 with less wet coffee than this is weak. Little water on a little wet coffee has a normal
## ratio, but the cup does not taste normal.
const WEAK_COVERAGE := 0.8
const COLD_C := 55.0
const FLAT_FOAM := 0.5


static func score(cup: Cup) -> TasteResult:
	var taste := TasteResult.new()
	var drink := Content.drink(cup.drink_id)
	if drink == null:
		return taste
	var sum := 0.0
	var worst := 1.0
	for step in drink.steps:
		var result := cup.result(step)
		var quality := result.quality if result != null else 0.0
		sum += drink.weights[step] * quality
		worst = minf(worst, quality)
	taste.total = clampf(sum, FLOOR, 1.0)
	taste.notes = _notes(cup, drink)
	var has_fault := not taste.notes.is_empty() and not &"balanced" in taste.notes
	if _reaches(taste.total, THREE_STARS) and worst >= THREE_STARS_STEP_QUALITY and not has_fault:
		taste.stars = 3
	elif _reaches(taste.total, TWO_STARS):
		taste.stars = 2
	return taste


## The sum of the weights has a float error, so 0.85 can arrive as 0.8499999.
static func _reaches(total: float, threshold: float) -> bool:
	return total >= threshold or is_equal_approx(total, threshold)


static func _notes(cup: Cup, drink: Drink) -> Array[StringName]:
	var notes: Array[StringName] = []
	var is_v60 := &"v60" in drink.steps
	var dose_g := _value(cup, &"weigh", "dose_g")
	var water_g := _value(cup, &"extract", "yield_g")
	var recipe_water_g: float = drink.targets["water_g"] if is_v60 else drink.targets["yield_g"]
	var recipe_dose_g: float = drink.targets["dose_g"]
	var coverage := 1.0
	if is_v60:
		water_g = _value(cup, &"v60", "water_g")
		coverage = _value(cup, &"v60", "coverage")
		dose_g *= coverage
	# False for NAN: an amount that is not measured is not an empty cup.
	var is_empty := water_g <= 0.0
	var extraction := &""
	if not is_empty:
		extraction = _v60_extraction(cup) if is_v60 else _espresso_extraction(cup, drink)
	if extraction in [&"sour", &"bitter"]:
		notes.append(extraction)
	var ratio := (water_g / dose_g) / (recipe_water_g / recipe_dose_g) if not is_empty else NAN
	if ratio > WEAK_RATIO or coverage < WEAK_COVERAGE and not is_empty:
		notes.append(&"weak")
	elif ratio < STRONG_RATIO:
		notes.append(&"strong")

	var all_known := not is_nan(ratio)
	if &"steam" in drink.steps:
		var temp_c := _value(cup, &"steam", "temp_c")
		var foam := _value(cup, &"steam", "foam")
		all_known = all_known and not is_nan(temp_c) and not is_nan(foam)
		if temp_c > drink.targets["scald_c"]:
			notes.append(&"scalded")
		elif temp_c < COLD_C:
			notes.append(&"cold")
		if foam < FLAT_FOAM:
			notes.append(&"flat_foam")

	if notes.is_empty() and all_known and extraction == &"balanced" and cup.is_complete():
		notes.append(&"balanced")
	return notes


static func _espresso_extraction(cup: Cup, drink: Drink) -> StringName:
	var seconds := _value(cup, &"extract", "seconds")
	return &"" if is_nan(seconds) else Extraction.taste(drink, seconds)


static func _v60_extraction(cup: Cup) -> StringName:
	var setting := _value(cup, &"grind", "setting")
	if is_nan(setting) or cup.bean_id == "":
		return &""
	var bean := Content.bean(cup.bean_id)
	if bean == null:
		return &""
	if setting > bean.grind_filter + V60_GRIND_TOLERANCE:
		return &"sour"
	if setting < bean.grind_filter - V60_GRIND_TOLERANCE:
		return &"bitter"
	return &"balanced"


## A measured number, or NAN when it is missing. Each comparison with NAN is false, so a
## missing value gives no note.
static func _value(cup: Cup, step: StringName, key: String) -> float:
	var result := cup.result(step)
	var value: Variant = result.values.get(key) if result != null else null
	return value if value is float or value is int else NAN
