class_name SteamRules
extends RefCounted
## One jug of milk under the steam: the zones of the wand, the foam and its bubbles, the heat and the
## scores. Pure logic, no nodes. A new jug is a new object.
##
## The foam is new bubbles, large bubbles and silk. HISS adds new bubbles, and a ROLL turns them into silk.
## Half of a SPLUTTER stays large for ever. Warm milk takes no new air, and steam at its surface
## tears the silk. So the air must come early, and only as much as the foam line of the drink asks
## for. The milk rises while it takes air, so the hand must follow the surface.
##
## Heights are 0 to 1 from the bottom of the jug, x is -1 to 1 from its middle.
## The temperatures and the foam line come from Drink.targets. `tolerance` multiplies the windows of
## the scores.

enum Zone { OFF, MISS, SPLUTTER, HISS, ROLL, MIDDLE, WALL, DEEP }

## Just above the milk, so that a press low on the screen has enough way down to it.
const START_TIP := Vector2(0.0, 0.49)
const TIP_MIN := Vector2(-0.92, 0.05)
const TIP_MAX := Vector2(0.92, 0.95)
const TIME_STEP := 1.0 / 120.0

const START_C := 4.0
const HEAT := 3.0
const MAX_C := 95.0
## Warmer milk takes no new air. The mark on the thermometer and the words use the same number, so
## that the player never hears two things.
const AIR_END_C := 40.0
## The part of the good foam that steam at the surface of warm milk tears for each second.
const TEARING := 0.2

## Milk height without foam, and what foam 1.0 adds.
const MILK_LEVEL := 0.45
const FOAM_RISE := 0.30
const MAX_FOAM := 1.3
## The lowest depth of the tip for each zone.
const SPLUTTER_DEPTH := -0.03
const HISS_DEPTH := 0.015
const ROLL_DEPTH := 0.085
const DEEP_DEPTH := 0.36
## How far from the middle the milk can turn.
const ROLL_SIDE := Vector2(0.22, 0.82)
## Foam for each second, with whole milk.
const AIR_RATE := 0.16
const SPLUTTER_RATE := 0.21
const SPLUTTER_LARGE := 0.5
## The part of the bubbles that a roll breaks for each second.
const SMOOTHING := 0.6
## Large bubbles fall flat in the cup: all coarse foam loses this part.
const COLLAPSE := 0.35

const FOAM_WINDOW := 0.1
const COARSE_WINDOW := 0.12
const HEAT_WEIGHT := 0.4
const FOAM_WEIGHT := 0.6

## The good temperatures, from x to y.
var good_c: Vector2
var scald_c: float
## The foam line in the jug.
var target: float

var temp_c := START_C
## All the foam: 1.0 is the line of a cappuccino.
var foam := 0.0
## The parts of `foam` that are not silk: a roll can break the first, but not the other two.
var bubbles := 0.0
var torn := 0.0
var splashed := 0.0
var tip := START_TIP
var zone := Zone.OFF

var _milk: Milk
var _time_left := 0.0


func _init(drink: Drink, milk: Milk) -> void:
	_milk = milk
	good_c = Vector2(drink.targets["temp_min_c"] as float, drink.targets["temp_max_c"] as float)
	scald_c = drink.targets["scald_c"]
	target = line_for(drink, milk)


## The foam that a drink asks for. Milk that foams less gets half of its loss back as a lower line,
## but no line is under a latte.
static func line_for(drink: Drink, milk: Milk) -> float:
	var line: float = drink.targets["foam"]
	var lowest: float = Content.drink("latte").targets["foam"]
	return maxf(line * (1.0 + milk.foam) / 2.0, lowest)


## The height of the surface in the jug.
func level() -> float:
	return MILK_LEVEL + foam * FOAM_RISE


## The part of the foam that is not silky, 0 to 1.
func coarse() -> float:
	return (bubbles + torn + splashed) / foam if foam > 0.0 else 0.0


func zone_at_tip() -> Zone:
	var depth := level() - tip.y
	var side := absf(tip.x)
	if depth < SPLUTTER_DEPTH:
		return Zone.MISS
	if depth < HISS_DEPTH:
		return Zone.SPLUTTER
	if depth < ROLL_DEPTH:
		return Zone.HISS
	if depth > DEEP_DEPTH:
		return Zone.DEEP
	if side < ROLL_SIDE.x:
		return Zone.MIDDLE
	return Zone.WALL if side > ROLL_SIDE.y else Zone.ROLL


## Fixed steps, so that a slow phone plays the same.
func advance(delta: float) -> void:
	_time_left += delta
	while _time_left >= TIME_STEP:
		_time_left -= TIME_STEP
		if zone != Zone.OFF:
			_step()


func _step() -> void:
	zone = zone_at_tip()
	if zone == Zone.MISS:
		return
	temp_c = minf(temp_c + HEAT * TIME_STEP, MAX_C)
	if zone == Zone.ROLL:
		bubbles -= bubbles * SMOOTHING * TIME_STEP
	elif zone in [Zone.HISS, Zone.SPLUTTER] and temp_c >= AIR_END_C:
		var part := TEARING * TIME_STEP
		torn += (foam - torn - splashed) * part
		bubbles -= bubbles * part
	elif zone in [Zone.HISS, Zone.SPLUTTER]:
		var is_splutter := zone == Zone.SPLUTTER
		var air := (SPLUTTER_RATE if is_splutter else AIR_RATE) * _milk.foam * TIME_STEP
		air = minf(air, MAX_FOAM - foam)
		var large := SPLUTTER_LARGE if is_splutter else 0.0
		foam += air
		splashed += air * large
		bubbles += air * (1.0 - large)


func quality(tolerance: float) -> float:
	return HEAT_WEIGHT * _heat_score(temp_c, tolerance) + FOAM_WEIGHT * minf(_amount_score(foam, tolerance), _silk_score(coarse(), tolerance))


func _heat_score(celsius: float, tolerance: float) -> float:
	var window := (good_c.y - good_c.x) / 2.0
	return StepResult.window_score(celsius - good_c.x - window, window, tolerance)


## The foam is as good as the weaker of the two: the amount and the silk.
func _amount_score(amount: float, tolerance: float) -> float:
	return StepResult.window_score(amount - target, FOAM_WINDOW, tolerance)


func _silk_score(roughness: float, tolerance: float) -> float:
	return StepResult.window_score(roughness, COARSE_WINDOW, tolerance)


## The main cause of a jug that is not good, or "" for a good one. The last line of the station and the
## result card (CupAdvice) say the same. Cold and scalded milk come first, then the largest loss of quality.
func fault(celsius: float, amount: float, roughness: float, tolerance: float) -> StringName:
	if celsius > scald_c:
		return &"scalded"
	if celsius < Taste.COLD_C:
		return &"cold"
	var heat := _heat_score(celsius, tolerance)
	var enough := _amount_score(amount, tolerance)
	var silk := _silk_score(roughness, tolerance)
	if heat < 1.0 and HEAT_WEIGHT * (1.0 - heat) >= FOAM_WEIGHT * (1.0 - minf(enough, silk)):
		return &"cool" if celsius < good_c.x else &"hot"
	if silk < 1.0 and silk <= enough:
		if torn > maxf(bubbles, splashed):
			return &"torn"
		return &"splutter" if splashed > bubbles else &"no_roll"
	if enough < 1.0 or foam_in_cup(amount, roughness) < Taste.FLAT_FOAM:
		return &"thin" if amount < target else &"much"
	return &""


static func foam_in_cup(amount: float, roughness: float) -> float:
	return amount * (1.0 - COLLAPSE * roughness)
