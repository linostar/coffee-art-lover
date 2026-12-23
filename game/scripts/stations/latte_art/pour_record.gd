class_name PourRecord
extends RefCounted
## How the milk was poured, in a few numbers. PourRules fills it, PourPattern reads it next to the
## picture: a rosetta has many sideways turns on the way back, a tulip is two or more spots.
## Lengths are in cup units (see PourRules).

## White under this does not count: the jug is up, or the milk sinks.
const WHITE := 0.12
## Seconds without white that end a layer.
const PAUSE := 0.07
## A layer has at least this area of white. The whole cup is PI.
const LAYER := 0.03
## A spot of a tulip with less than this folds away: the jug was there for less than about 0.75 s.
const SPOT := 0.17
## The jug turns when it comes back this far.
const TURN := 0.12
## Milk is astray this far to the front of the last layer, or to the side of the middle line.
const AHEAD := 0.2
const ASIDE := 0.18
## Turns are leaves only when the jug moves this far back between them. A spot can shake in place.
const LEAVES := 0.1
## A pen stroke counts again when it bends more than this (cosine), over at least this length.
const PEN_BEND := 0.5
const PEN_STEP := 0.1
## Seconds over which a wiggle is averaged to find its middle.
const MIDDLE_LAG := 0.6

## All the white, in cup units, and its farthest place to the back.
var white := 0.0
var back := INF
## Separate white layers. A lifted jug ends a layer.
var layers := 0
## All separate places with white, also those that are too small for a layer, and those that are large
## enough for a spot. A drip of the press that cuts is not a try.
var tries := 0
var spots := 0
## All turns from side to side, and those that make leaves.
var wiggles := 0
var turns := 0
## Mean seconds between two turns, 0 without a wiggle.
var pace := 0.0
## How far the surface was pulled forward, by a cut or by the pen. A good cut gives 0.6 to 1.0.
var cut := 0.0
## How far it was pulled to the right (or left, below 0).
var lean := 0.0
## The part of the white that is off the straight way back, 0 to 1. Scribbles have much.
var astray := 0.0
## The parts of `astray` that are to the front: laid by a slow cut, and by all other moves.
var trail := 0.0
var ahead := 0.0
## Straight pieces of all pen strokes. A scribble has many.
var pen := 0

var _pause := INF
var _layer_area := 0.0
## False when the present place was only a drip.
var _is_try := false
var _layer_turns := 0
## Turns in the layers before this one, and where the first turn of this one was.
var _turns_before := 0
var _first_turn := 0.0
## For `pace`: the time since the last turn, and the times between turns so far.
var _since_turn := 0.0
var _between := 0.0
var _gaps := 0
## The last end of the sideways move, and its direction: -1, 0 or 1.
var _end := 0.0
var _way := 0
var _middle := 0.0
var _off := 0.0
var _off_trail := 0.0
var _off_ahead := 0.0
## Sum of the sideways place of the white, for its mean.
var _sideways := 0.0
var _pen_at := Vector2.ZERO
var _pen_way := Vector2.ZERO


## One frame of milk at a place: `flow` of white 0 to 1, and the area of white that it laid. `is_cut` is
## true when the jug goes straight to the front.
func lay(at: Vector2, flow: float, area: float, delta: float, is_cut: bool) -> void:
	if is_cut and _is_try and _pause <= PAUSE and _layer_area < LAYER:
		tries -= 1
		_is_try = false
	if flow <= WHITE:
		_pause += delta
		_since_turn += delta
		return
	if _pause > PAUSE:
		tries += 1
		_is_try = true
		_layer_area = 0.0
		_layer_turns = 0
		_turns_before = turns
		_end = at.x
		_way = 0
	_pause = 0.0
	if _layer_area < LAYER and _layer_area + area >= LAYER:
		layers += 1
	if _layer_area < SPOT and _layer_area + area >= SPOT:
		spots += 1
	_layer_area += area
	_since_turn += delta
	_count_turn(at)
	back = minf(back, at.y)
	_middle = at.x if white == 0.0 else lerpf(_middle, at.x, 1.0 - exp(-delta / MIDDLE_LAG))
	white += area
	_sideways += at.x * area
	if at.y > back + AHEAD:
		_off += area
		if is_cut:
			_off_trail += area
		else:
			_off_ahead += area
	elif absf(_middle - _sideways / white) > ASIDE:
		_off += area
	astray = _off / white
	trail = _off_trail / white
	ahead = _off_ahead / white


## The pen goes down at a place.
func pen_down(at: Vector2) -> void:
	_pen_at = at
	_pen_way = Vector2.ZERO


func draw(at: Vector2) -> void:
	if at.distance_to(_pen_at) < PEN_STEP:
		return
	var way := _pen_at.direction_to(at)
	_pen_at = at
	if _pen_way == Vector2.ZERO or way.dot(_pen_way) < PEN_BEND:
		_pen_way = way
		pen += 1


func _count_turn(at: Vector2) -> void:
	if _way == 0:
		if absf(at.x - _end) > TURN:
			_way = 1 if at.x > _end else -1
			_end = at.x
	elif (at.x - _end) * _way > 0.0:
		_end = at.x
	elif absf(at.x - _end) > TURN:
		_way = -_way
		_end = at.x
		wiggles += 1
		_layer_turns += 1
		if _layer_turns == 1:
			_first_turn = at.y
		else:
			_gaps += 1
			_between += _since_turn
			pace = _between / _gaps
		_since_turn = 0.0
		if _first_turn - at.y > LEAVES:
			turns = _turns_before + _layer_turns
