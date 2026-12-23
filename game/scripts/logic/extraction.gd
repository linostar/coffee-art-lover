class_name Extraction
extends RefCounted
## How grind and dose change the time of an espresso shot, and what the time does to the taste.
##
## The limits of a good shot are `seconds_min` and `seconds_max` in the targets of the drink
## (data/drinks.json). A drink without an espresso, like a V60, has none: do not ask for its time.

const SETTING_MIN := 1
const SETTING_MAX := 20
## One click of the grinder changes the shot time by this factor.
const CLICK := 1.15
## The dose that the ideal setting of a bean is made for.
const DOSE_G := 18.0


## The middle of the limits. The ideal setting is the one that gives this time with DOSE_G, so it is
## good for every drink, whatever its limits are.
static func good_seconds(drink: Drink) -> float:
	return (drink.targets["seconds_min"] + drink.targets["seconds_max"]) / 2.0


## A smaller setting is finer, so the shot is slower.
static func shot_seconds(drink: Drink, setting: int, ideal: int, dose_g: float) -> float:
	return good_seconds(drink) * pow(CLICK, ideal - setting) * dose_g / DOSE_G


static func taste(drink: Drink, seconds: float) -> StringName:
	if seconds < drink.targets["seconds_min"]:
		return &"sour"
	if seconds > drink.targets["seconds_max"]:
		return &"bitter"
	return &"balanced"


## The limits in words, for example "25 to 30 s".
static func limits_text(drink: Drink) -> String:
	return "%d to %d s" % [drink.targets["seconds_min"], drink.targets["seconds_max"]]
