class_name StepResult
extends RefCounted
## The result of one step at one station.
##
## `values` holds the measured facts of the step. Taste reads the notes from them.
## VALUE_KEYS is the complete list for the core slice: a station must supply every
## key of its step, with these names and types. Name is a StringName, empty = nothing is wrong.
##
## | Step       | Key            | Type   | Meaning                                       |
## |------------|----------------|--------|-----------------------------------------------|
## | bean       | bean_id        | String | id of the bean that the player chose          |
## | weigh      | dose_g         | float  | dry coffee, grams                             |
## | grind      | setting        | int    | 1 (fine) to 20 (coarse)                       |
## | distribute | clumps_left    | int    | clumps that remain in the basket              |
## | tamp       | tilt_deg       | float  | angle of the tamper from level, degrees       |
## | tamp       | pressure       | float  | 0 to 1.4, 1.0 is the mark, more is too hard   |
## | extract    | seconds        | float  | shot time                                     |
## | extract    | yield_g        | float  | espresso in the cup, grams                    |
## | steam      | temp_c         | float  | final milk temperature, °C                    |
## | steam      | foam           | float  | 0 (none) to 1.3, 1.0 is the cappuccino line   |
## | steam      | fault          | Name   | main cause of the loss (SteamRules.fault())   |
## | latte_art  | pattern        | String | id of the pattern, empty = free pour          |
## | latte_art  | match          | float  | 0 to 1, how well the pour fits the pattern    |
## | latte_art  | fault          | Name   | why there is no pattern (CupAdvice)           |
## | v60        | water_g        | float  | total water poured, grams                     |
## | v60        | coverage       | float  | 0 to 1, part of the coffee bed that got wet   |
## | ice        | fill           | float  | 0 to 1, filled part under the ice line        |
## | build      | layers_correct | int    | layers in the correct position                |
## | build      | layers_total   | int    | layers in the drink                           |
const VALUE_KEYS: Dictionary[StringName, Dictionary] = {
	&"bean": {"bean_id": TYPE_STRING},
	&"weigh": {"dose_g": TYPE_FLOAT},
	&"grind": {"setting": TYPE_INT},
	&"distribute": {"clumps_left": TYPE_INT},
	&"tamp": {"tilt_deg": TYPE_FLOAT, "pressure": TYPE_FLOAT},
	&"extract": {"seconds": TYPE_FLOAT, "yield_g": TYPE_FLOAT},
	&"steam": {"temp_c": TYPE_FLOAT, "foam": TYPE_FLOAT, "fault": TYPE_STRING_NAME},
	&"latte_art": {"pattern": TYPE_STRING, "match": TYPE_FLOAT, "fault": TYPE_STRING_NAME},
	&"v60": {"water_g": TYPE_FLOAT, "coverage": TYPE_FLOAT},
	&"ice": {"fill": TYPE_FLOAT},
	&"build": {"layers_correct": TYPE_INT, "layers_total": TYPE_INT},
}

## The "Good" result of an Assist press.
const ASSIST_QUALITY := 0.75
## A score falls from 1 at the edge of its window to 0 at FALLOFF windows beyond it.
const FALLOFF := 2.0

## Always 0..1. NaN becomes 0.
var quality: float = 0.0:
	set(value):
		quality = 0.0 if is_nan(value) else clampf(value, 0.0, 1.0)
var values: Dictionary = {}


func _init(p_quality: float = 0.0, p_values: Dictionary = {}) -> void:
	quality = p_quality
	values = p_values


## 1.0 while `error` is within `window` (times `tolerance`), then falls linearly to 0.0.
static func window_score(error: float, window: float, tolerance := 1.0) -> float:
	var scaled := window * tolerance
	if absf(error) <= scaled:
		return 1.0
	return clampf(1.0 - (absf(error) - scaled) / (scaled * FALLOFF), 0.0, 1.0)
