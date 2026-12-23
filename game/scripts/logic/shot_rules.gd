class_name ShotRules
extends RefCounted
## One espresso shot: how it runs, and why it is good or not. Pure logic, no nodes.
##
## The station plays it, and CupAdvice looks at the finished one (stopped_at). So the result says
## what the station said some seconds before.
##
## Grind, dose and stop each pull the shot time (log scale, 0 = as in the recipe). They are the
## causes: &"grind", &"dose" and &"stop".
##
## Time is compressed: a shot of `good_seconds` reaches the mark in REAL_SECONDS. A very fast or very
## slow shot stays between REAL_SECONDS_MIN and REAL_SECONDS_MAX, and only its clock runs differently.
## A shot that nobody stops ends at OVERFLOW times the yield. That is at most 23 real seconds.

## How the water runs through the coffee. The words, the shape and the colour of the stream all
## come from this one value, see _flow_of.
enum Flow { GUSH, FAST, EVEN, SLOW, DRIP }

## Wide enough for a player who reads the middle of the crema as the level, as the text says, and
## presses 0.4 s late. Not wider: with a good grind this is also the end of the good time.
const YIELD_WINDOW_G := 3.8
const REAL_SECONDS := 8.0
const REAL_SECONDS_MIN := 4.0
const REAL_SECONDS_MAX := 16.0
## The part of the shot before the first drops.
const FIRST_DROPS := 0.15
const OVERFLOW := 1.5
## From the ideal time to this many clicks away, a shot is only "a little" fast or slow.
const LITTLE_CLICKS := 1.5
## Added to the tone of the stream: more is paler.
const FLOW_TONE: Dictionary[Flow, float] = {
	Flow.GUSH: 0.8, Flow.FAST: 0.35, Flow.EVEN: 0.0, Flow.SLOW: -0.35, Flow.DRIP: -0.8,
}

var flow := Flow.EVEN
var yield_g := 0.0
## Simulated seconds since the start.
var seconds := 0.0
## 1.0 is the full yield.
var progress := 0.0

var target_g: float
var dose_g: float
var recipe_dose_g: float
## Clicks from the ideal setting, more is coarser.
var grind_off: float
## The limits of a good shot, from the drink, and their middle.
var seconds_min: float
var seconds_max: float
var good_seconds: float
## Simulated seconds for the full yield. NAN when the grind or the dose is not known.
var shot_seconds := NAN
## Multiplies the yield window; more than 1 is easier.
var tolerance: float

var _drink: Drink
## How long the full yield takes on the screen.
var _real_seconds := REAL_SECONDS


## A `p_grind_off` or `p_dose_g` that was not measured is NAN.
func _init(drink: Drink, p_grind_off: float, p_dose_g: float, p_tolerance := 1.0) -> void:
	_drink = drink
	target_g = drink.targets["yield_g"]
	recipe_dose_g = drink.targets["dose_g"]
	seconds_min = drink.targets["seconds_min"]
	seconds_max = drink.targets["seconds_max"]
	good_seconds = Extraction.good_seconds(drink)
	grind_off = p_grind_off
	dose_g = p_dose_g
	tolerance = p_tolerance
	if is_nan(grind_off) or is_nan(dose_g):
		return
	shot_seconds = Extraction.shot_seconds(drink, int(grind_off), 0, dose_g)
	flow = _flow_of()
	_real_seconds = clampf(shot_seconds * REAL_SECONDS / good_seconds, REAL_SECONDS_MIN, REAL_SECONDS_MAX)


## Runs the shot for `delta` real seconds, at most until the glass is full.
func advance(delta: float) -> void:
	progress = minf(progress + delta / _real_seconds, FIRST_DROPS + (1.0 - FIRST_DROPS) * OVERFLOW)
	seconds = progress * shot_seconds
	yield_g = target_g * maxf(0.0, (progress - FIRST_DROPS) / (1.0 - FIRST_DROPS))


## A shot that was measured before.
func stopped_at(p_seconds: float, p_yield_g: float) -> void:
	seconds = p_seconds
	yield_g = p_yield_g
	progress = maxf(seconds, 0.1) / shot_seconds


## At the rim: the glass runs over.
func is_full() -> bool:
	return yield_g >= target_g * OVERFLOW


## The score of a stop now.
func quality() -> float:
	return StepResult.window_score(yield_g - target_g, YIELD_WINDOW_G, tolerance)


## 0 is dark, 1 is golden, 2 is blond. The golden zone is 0.5 to 1.5. A shot that is good, or
## a little fast or slow, turns blond where the yield window ends.
func stream_tone() -> float:
	var part := yield_g / target_g
	var blond := 1.0 + YIELD_WINDOW_G / target_g
	var fade := smoothstep(blond - 0.2, blond + 0.2, part)
	var offset := FLOW_TONE[flow]
	if flow == Flow.FAST or flow == Flow.SLOW:
		offset *= maxf(0.0, 1.0 - 2.0 * fade)
	return clampf(smoothstep(0.1, 0.4, part) + fade + offset, 0.0, 2.0)


func _flow_of() -> Flow:
	var little := pow(Extraction.CLICK, LITTLE_CLICKS)
	match taste_at(shot_seconds):
		&"sour":
			return Flow.GUSH if shot_seconds < good_seconds / little else Flow.FAST
		&"bitter":
			return Flow.DRIP if shot_seconds > good_seconds * little else Flow.SLOW
	return Flow.EVEN


## An even stream can still leave the good time before the yield window ends, for example with 19 g.
## Then this is &"slow" or &"fast", else empty.
func hidden_pace() -> StringName:
	if flow == Flow.EVEN:
		if taste_at(_seconds_at(target_g + YIELD_WINDOW_G)) == &"bitter":
			return &"slow"
		if taste_at(_seconds_at(target_g - YIELD_WINDOW_G)) == &"sour":
			return &"fast"
	return &""


## The taste of a shot that stops at this time.
func taste_at(time: float) -> StringName:
	return Extraction.taste(_drink, time)


## The simulated time when the glass holds `grams`, and the other way round.
func _seconds_at(grams: float) -> float:
	return shot_seconds * (FIRST_DROPS + (1.0 - FIRST_DROPS) * grams / target_g)


func _grams_at(time: float) -> float:
	return target_g * (time / shot_seconds - FIRST_DROPS) / (1.0 - FIRST_DROPS)


## The strength of the cup, if the shot stops at `grams`: 1.0 is too thin, -1.0 is too strong, 0.0 is good.
func strength_side(grams: float) -> float:
	# Compared with the recipe: 1.0 is the same strength, more is thinner.
	var ratio := (grams / dose_g) / (target_g / recipe_dose_g)
	return 1.0 if ratio > Taste.WEAK_RATIO else -1.0 if ratio < Taste.STRONG_RATIO else 0.0


## A cup without a fault, if the shot stops at `grams`.
func is_good_at(grams: float) -> bool:
	return taste_at(_seconds_at(grams)) == &"balanced" and strength_side(grams) == 0.0


## The mark gives a sour or bitter cup, but a stop near it, at the edge of the good time, does not.
func stop_can_save() -> bool:
	if taste_at(shot_seconds) == &"balanced":
		return false
	var grams := rescue_g()
	return StepResult.window_score(grams - target_g, YIELD_WINDOW_G, tolerance) >= StepResult.ASSIST_QUALITY and strength_side(grams) == 0.0


## The first yield with a good time after a fast shot passes the mark, or the last one before it.
func rescue_g() -> float:
	return _grams_at(seconds_min if shot_seconds < good_seconds else seconds_max)


## A good shot that would have a fault at the mark.
func is_saved() -> bool:
	return taste_at(seconds) == &"balanced" and strength_side(yield_g) == 0.0 and not is_good_at(target_g) and quality() >= StepResult.ASSIST_QUALITY


# --- Causes ---


## How much the grind and the dose change the time of the shot, on a log scale. More is slower.
func grind_pull() -> float:
	return -grind_off * log(Extraction.CLICK)


func dose_pull() -> float:
	return log(maxf(dose_g, 0.1) / recipe_dose_g)


## What makes the full shot slow or fast: the grind or the dose.
func root_cause() -> StringName:
	var side := signf(shot_seconds - good_seconds)
	return _strongest({&"grind": grind_pull() * side, &"dose": dose_pull() * side})


## What to change to make the shot good at the mark: the grind or the dose.
func root_fix() -> StringName:
	return &"dose" if taste_at(shot_seconds) == &"balanced" else root_cause()


## The strongest pull towards the fault.
func main_cause() -> StringName:
	return _strongest(_fault_pulls())


## Another cause that is a real fault too: a stop outside the window, or one click or more. Else empty.
func second_cause() -> StringName:
	var pulls := _fault_pulls()
	var main := _strongest(pulls)
	pulls.erase(main)
	if main != &"stop" and quality() < 1.0:
		return &"stop"
	if main != &"dose" and -dose_pull() * strength_side(yield_g) >= log(Extraction.CLICK):
		return &"dose"
	if not pulls.is_empty():
		var next := _strongest(pulls)
		if next != &"stop" and pulls[next] >= log(Extraction.CLICK) - 0.001:
			return next
	return &""


## What to change for another shot. When no stop makes this shot good, what makes it slow, fast or
## strong comes first.
func fix() -> StringName:
	var main := main_cause()
	return main if main != &"stop" or is_good_at(target_g) or stop_can_save() else root_fix()


## The pulls towards the fault, by cause. With a good time, the dose and the stop pull the strength
## of the shot instead.
func _fault_pulls() -> Dictionary[StringName, float]:
	var taste := taste_at(seconds)
	if taste != &"balanced":
		var side := -1.0 if taste == &"sour" else 1.0
		return {&"grind": grind_pull() * side, &"dose": dose_pull() * side, &"stop": log(progress) * side}
	var strength := strength_side(yield_g)
	if strength != 0.0:
		return {&"dose": -dose_pull() * strength, &"stop": log(maxf(yield_g, 0.1) / target_g) * strength}
	return {&"stop": 1.0}


static func _strongest(pulls: Dictionary[StringName, float]) -> StringName:
	var best: StringName = pulls.keys()[0]
	for cause in pulls:
		if pulls[cause] > pulls[best]:
			best = cause
	return best
