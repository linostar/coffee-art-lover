class_name TampRules
extends RefCounted
## The bubble, the pressure and the coffee bed under the tamper. Pure logic, no nodes.
##
## Dense coffee on one side of the bed holds the tamper up there, so each press moves the bubble
## to that side by `push` for the full pressure. Clumps from `distribute` make it stronger. The
## player presses in short steps and levels in between, or leans to the other side first.
##
## The bed takes the slope of the tamper only while the pressure grows. It is the mean slope
## over all the pressure so far, so an early correction helps and a late one leaves a slope.

## Degrees inside the ring.
const LEVEL_WINDOW := 1.0
const PRESSURE_WINDOW := 0.06
const MAX_TILT := 8.0
const MAX_PRESSURE := 1.4
## The bubble is a spring: it follows in about 0.3 s and swings a little past the goal.
const SPRING := 90.0
const DAMPING := 10.5
## Degrees that a clean bed moves the bubble on the way to the mark. Clumps add CLUMPY, and
## PER_CLUMP for each one, as a share of it.
const PUSH := 3.2
const CLUMPY := 0.3
const PER_CLUMP := 0.1
## Pressure for each second, in the loose bed and at the mark. The slow end makes the stop fair.
const PRESS_RATE_LOOSE := 0.7
const PRESS_RATE_FIRM := 0.32
const TIME_STEP := 1.0 / 120.0

## Degrees, towards the high side. The bubble floats there.
var tilt := Vector2.ZERO
var start_tilt := Vector2.ZERO
var bed_tilt := Vector2.ZERO
## 1.0 is the mark.
var pressure := 0.0
## Where the bed moves the bubble, in degrees at the mark.
var push := Vector2.ZERO
## In the bed, from `distribute`.
var clumps := 0

var _goal := Vector2.ZERO
var _speed := Vector2.ZERO
var _time_left := 0.0


func _init(seed_value := 0, p_clumps := 0) -> void:
	clumps = p_clumps
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(seed_value)
	start_tilt = Vector2.from_angle(rng.randf() * TAU) * rng.randf_range(4.6, 7.4)
	# Almost sideways, so that the side view shows it.
	push = Vector2.from_angle(rng.randf_range(-0.4, 0.4)) * PUSH * (-1.0 if rng.randf() < 0.5 else 1.0)
	if clumps > 0:
		push *= 1.0 + CLUMPY + PER_CLUMP * clumps
	tilt = start_tilt
	_goal = start_tilt


## The player moves the bubble by this many degrees.
func lean(by: Vector2) -> void:
	_goal = (_goal + by).limit_length(MAX_TILT)


## Fixed steps, so that a slow phone plays the same.
func advance(delta: float, is_pressing: bool) -> void:
	_time_left += delta
	while _time_left >= TIME_STEP:
		_time_left -= TIME_STEP
		_step(is_pressing)


func _step(is_pressing: bool) -> void:
	_speed += ((_goal - tilt) * SPRING - _speed * DAMPING) * TIME_STEP
	tilt = (tilt + _speed * TIME_STEP).limit_length(MAX_TILT)
	if not is_pressing or pressure >= MAX_PRESSURE:
		return
	var gain := minf(lerpf(PRESS_RATE_LOOSE, PRESS_RATE_FIRM, minf(pressure, 1.0)) * TIME_STEP, MAX_PRESSURE - pressure)
	pressure += gain
	_goal = (_goal + push * gain).limit_length(MAX_TILT)
	bed_tilt = bed_tilt.lerp(tilt, gain / pressure)


# --- The score. `tolerance` multiplies the windows. ---


## The bubble is in the ring.
func is_level(tolerance: float) -> bool:
	return tilt.length() <= LEVEL_WINDOW * tolerance


func is_uneven(tolerance: float) -> bool:
	return pressure > 0.1 and bed_tilt.length() > LEVEL_WINDOW * tolerance


func is_too_hard(tolerance: float) -> bool:
	return pressure > 1.0 + PRESSURE_WINDOW * tolerance


## At the mark, or over it.
func is_firm(tolerance: float) -> bool:
	return pressure >= 1.0 - PRESSURE_WINDOW * tolerance


func quality(tolerance: float) -> float:
	return (StepResult.window_score(bed_tilt.length(), LEVEL_WINDOW, tolerance) + StepResult.window_score(pressure - 1.0, PRESSURE_WINDOW, tolerance)) / 2.0
