class_name PourRules
extends RefCounted
## How one finger pours milk: the fill of the cup, the height of the jug, and what the stream does
## to the surface. No nodes and no GPU, so tests can run it.
##
## All positions are in cup units: the surface of the drink is the unit disc, and +y is forward,
## away from the jug (down on the screen).
##
## The jug has no height control. Milk sinks while the cup is low. The jug lifts when it moves fast
## forward or back, and not when it moves sideways: so a wiggle lays leaves and a push cuts.

## What the stream does to the surface in one frame. PourSurface draws it.
class Stroke:
	var from := Vector2.ZERO
	var to := Vector2.ZERO
	var steps := 1
	## Per step: white surface laid (the whole cup is PI), forward push, stir.
	var area := 0.0
	var jet := 0.0
	var drag := Vector2.ZERO
	var drag_radius := CUT_RADIUS
	## Sinking milk makes the crema lighter.
	var lighten := 0.0


const FILL_START := 0.35
## Under x all the milk sinks, over y a low pour stays on top.
const FLOAT_FILL := Vector2(0.50, 0.58)
const FILL_RATE := 0.062
## A sinking pour fills the cup this much faster.
const SINK_BOOST := 1.5
const LAY_RATE := 0.34
const FLOW_DELAY := 0.12
const FLOW_RAMP := 0.25
## Seconds that the jug follows behind the finger.
const FOLLOW := 0.045
## Forward or back speed that lifts the jug.
const LIFT_SPEED := Vector2(0.45, 0.9)
## The jug lifts only when the forward speed is this many times the sideways speed.
const LIFT_STRAIGHT := Vector2(0.8, 1.4)
const LIFT_LAG := 0.07
## A straight move to the front is a cut from this speed, also when it is too slow to lift the jug.
const CUT_SPEED := 0.2
## The jug stays up through the turn between "pull back" and "push forward".
const LIFT_HOLD := 0.22
const LOWER_LAG := 0.12
## A fast stream lays this part of the milk.
const THIN := 0.5
## Forward push of a still stream, and of a moving or new stream.
const JET := Vector2(0.24, 0.50)
## Seconds after a press in which the push gets weaker.
const PUSH_TIME := Vector2(0.9, 1.6)
const CUT := 0.62
const CUT_RADIUS := 0.19
const PEN_RADIUS := 0.05
const SPEED_LAG := 0.15
const STEP_SECONDS := 1.0 / 120.0
const STEP_LENGTH := 0.03
const MAX_STEPS := 12
## The spots of the steps join to a line when there are this many steps for each square of the
## length and second. They only touch at PI / 4 / (LAY_RATE * THIN) = 4.6.
const JOIN := 8.0

var fill := FILL_START
var at := Vector2.ZERO
## All 0 to 1: how high the jug is, how much milk flows, how much of it stays on top.
var lift := 0.0
var flow := 0.0
var white := 0.0
## What was poured since the cup was empty.
var record := PourRecord.new()

var _held := 0.0
var _forward := 0.0
var _sideways := 0.0
var _speed := 0.0
var _up_for := 0.0


## Puts the jug or the pen down at a new place. `is_high` is for a press that only cuts: the jug
## stays up, so it lays no white, however long the finger waits.
func press(to: Vector2, is_high := false) -> void:
	at = to
	lift = 1.0 if is_high else 0.0
	_held = 0.0
	_forward = 0.0
	_sideways = 0.0
	_speed = 0.0
	_up_for = INF if is_high else 0.0
	record.pen_down(to)


func release() -> void:
	flow = 0.0
	white = 0.0


## 0 while the milk sinks, 1 when it stays on top.
func floats() -> float:
	return smoothstep(FLOAT_FILL.x, FLOAT_FILL.y, fill)


func is_full() -> bool:
	return fill >= 1.0


## Pours for one frame while the finger is down.
func pour(target: Vector2, delta: float) -> Stroke:
	var stroke := _move(target, delta)
	var velocity := (stroke.to - stroke.from) / delta
	_held += delta
	_forward = lerpf(_forward, velocity.y, _ease(delta, LIFT_LAG))
	_sideways = lerpf(_sideways, absf(velocity.x), _ease(delta, SPEED_LAG))
	_speed = lerpf(_speed, velocity.length(), _ease(delta, SPEED_LAG))
	_lift_jug(delta)
	flow = 0.0
	white = 0.0
	if not is_full():
		flow = smoothstep(FLOW_DELAY, FLOW_DELAY + FLOW_RAMP, _held)
		white = flow * (1.0 - lift) * floats() * lerpf(1.0, THIN, smoothstep(0.6, 2.4, velocity.length()))
		# A stream that is too fast for this breaks. It lays nothing, and not a row of dots.
		if _joined_steps(stroke, delta) > MAX_STEPS:
			white = 0.0
		fill = minf(1.0, fill + FILL_RATE * flow * (1.0 - 0.5 * lift) * lerpf(SINK_BOOST, 1.0, floats()) * delta)
	# Each press starts with a push, so a second spot folds the first one (tulip). A long hold
	# settles to a round spot.
	var push := maxf(smoothstep(0.1, 0.7, _speed), 1.0 - smoothstep(PUSH_TIME.x, PUSH_TIME.y, _held))
	stroke.area = LAY_RATE * white * delta / stroke.steps
	stroke.jet = lerpf(JET.x, JET.y, push) * white * delta / stroke.steps
	stroke.drag = (stroke.to - stroke.from) / stroke.steps * CUT * lift * smoothstep(0.0, 0.5, _forward)
	stroke.lighten = flow * (1.0 - white) * (1.0 - lift) * 0.25 * delta
	record.lay(at, white, stroke.area * stroke.steps, delta, _forward > maxf(CUT_SPEED, _sideways))
	record.cut += stroke.drag.y * stroke.steps
	record.lean += stroke.drag.x * stroke.steps
	return stroke


## Pulls the colours with the pen for one frame.
func etch(target: Vector2, delta: float) -> Stroke:
	var stroke := _move(target, delta)
	stroke.drag = (stroke.to - stroke.from) / stroke.steps
	stroke.drag_radius = PEN_RADIUS
	record.cut += maxf(0.0, stroke.drag.y) * stroke.steps
	record.draw(at)
	return stroke


func _move(target: Vector2, delta: float) -> Stroke:
	var stroke := Stroke.new()
	stroke.from = at
	at = at.lerp(target, _ease(delta, FOLLOW))
	stroke.to = at
	stroke.steps = clampi(ceili(maxf(maxf(delta / STEP_SECONDS, stroke.from.distance_to(at) / STEP_LENGTH), _joined_steps(stroke, delta))), 1, MAX_STEPS)
	return stroke


func _joined_steps(stroke: Stroke, delta: float) -> float:
	return JOIN * stroke.from.distance_squared_to(stroke.to) / delta


func _lift_jug(delta: float) -> void:
	var speed := absf(_forward)
	var want := smoothstep(LIFT_SPEED.x, LIFT_SPEED.y, speed) * smoothstep(LIFT_STRAIGHT.x, LIFT_STRAIGHT.y, speed / (_sideways + 0.001))
	_up_for -= delta
	if want >= lift:
		lift = want
		_up_for = maxf(_up_for, LIFT_HOLD)
	elif _up_for <= 0.0:
		lift = lerpf(lift, want, _ease(delta, LOWER_LAG))


static func _ease(delta: float, lag: float) -> float:
	return 1.0 - exp(-delta / lag)
