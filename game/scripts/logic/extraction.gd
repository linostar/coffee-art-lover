class_name Extraction
extends RefCounted
## How grind and dose change the time of an espresso shot, and what the time does to the taste.

const SETTING_MIN := 1
const SETTING_MAX := 20
const SECONDS_MIN := 25.0
const SECONDS_MAX := 30.0


## A smaller setting is finer, so the shot is slower.
static func shot_seconds(setting: int, ideal: int, dose_g: float) -> float:
	return 27.5 * pow(1.15, ideal - setting) * dose_g / 18.0


static func taste(seconds: float) -> StringName:
	if seconds < SECONDS_MIN:
		return &"sour"
	if seconds > SECONDS_MAX:
		return &"bitter"
	return &"balanced"
