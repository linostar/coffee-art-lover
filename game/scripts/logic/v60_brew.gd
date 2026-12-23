class_name V60Brew
extends RefCounted
## The water and the coffee bed in the cone, and the score of the pour. Pure logic, no nodes.
##
## Positions are in bed units: the centre is (0, 0) and the edge of the coffee has radius 1.
## The bed is a coarse grid. Each cell has a wetness, a hole and a rest of gas that bubbles out
## after the bloom. A still stream washes a hole, and water that climbs the filter opens holes at
## the wall. A stream somewhere else fills them again. Water that is poured on bubbling coffee
## cuts channels at a few weak spots, and these stay.
##
## Quality = 0.3 x water + poured share x (0.5 x coverage + 0.2 x level control).
## The poured share (0 to 1 of the recipe) keeps an early "Done" honest.

const GRID := 32
## A little more than 1, so that the picture has no dry seam at the wall.
const GRID_RADIUS := 1.07

const BLOOM_FLOW := 12.0 # g/s, a gentle stream until the bloom mark
const FLOW := 24.0
const DRAIN := 13.0
## Water above the coffee, grams: the line that the player should not pass, and the rim. Water
## above the rim runs down the outside of the paper at once.
const LIMIT_G := 60.0
const RIM_G := 85.0
const GAS_SECONDS := 3.5
## Under this much bubbling() the bed is calm, and more water does no harm.
const CALM_GAS := 0.1
const WEAK_SPOTS := 16
const CHANNEL_G := 3.5 # g for each unit of area, on a bed full of gas

const STREAM_SIGMA := 0.15
const REACH_SQUARED := 0.36 # the stream is too thin to matter after this
const WET_G := 9.0 # g for each unit of area to wet a cell completely
const LUMP_G := 12.0 # extra for the middle of a dry lump
const LUMPS := 3
## Water after this part of the bloom mark is not bloom water.
const BLOOM_END := 1.2
## Coffee that the bloom missed takes later water this much slower: the water runs past it.
const LATE_WETTING := 0.4
const HOLE_G := 110.0
const HOLE_HEAL := 0.25 # per second of pouring somewhere else
const CLIMB_RADIUS := 0.8
const CLIMB_RATE := 1.0

const WEIGHT_WATER := 0.3
const WEIGHT_COVERAGE := 0.5
const WEIGHT_LEVEL := 0.2
const WATER_WINDOW_G := 15.0
## Water poured over the line that costs nothing.
const OVER_WINDOW_G := 12.0
## The share of lost coffee that costs nothing (a small dry spot is normal), and all.
const LOST_RANGE := Vector2(0.03, 0.5)
## From this share of the recipe, the cup is only a little short.
const SHORT_SHARE := 0.8

## On the scale: all water that left the kettle.
var water_g := 0.0
## Water above the coffee now.
var level_g := 0.0
## Water poured while the level was over the line.
var over_g := 0.0
var bloom_g: float
var kettle_g: float
## The water of the recipe.
var recipe_g: float
## False when picture() did not change in the last drain(): only water runs down.
var bed_changes := false

var _spots := PackedVector2Array() # the centre of each cell in the cone
var _index := PackedInt32Array() # its place in the picture
var _need := PackedFloat32Array()
var _grain := PackedFloat32Array()
var _wet := PackedFloat32Array()
var _hole := PackedFloat32Array()
var _by_wall := PackedByteArray() # 1 = high water made this hole, 0 = the stream
var _channel := PackedFloat32Array()
var _weak := PackedFloat32Array() # 1 = the middle of a weak spot
var _gas := PackedFloat32Array()
var _bubbling := 0.0
var _missed: Dictionary[StringName, float] = {} # empty after a pour, until missed() counts again


func _init(seed_value := 0, p_bloom_g := 45.0, p_kettle_g := 320.0, p_recipe_g := 240.0) -> void:
	bloom_g = p_bloom_g
	kettle_g = p_kettle_g
	recipe_g = p_recipe_g
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var lumps := PackedVector2Array()
	var turn := rng.randf() * TAU
	for i in LUMPS:
		lumps.append(Vector2.from_angle(turn + TAU * i / LUMPS + rng.randf_range(-0.5, 0.5)) * rng.randf_range(0.35, 0.8))
	var weak_spots := PackedVector2Array()
	for i in WEAK_SPOTS: # a sunflower: random, but never two in one place
		weak_spots.append(Vector2.from_angle(turn + i * 2.4 + rng.randf_range(-0.2, 0.2)) * 0.92 * sqrt((i + 0.5) / WEAK_SPOTS))
	for i in GRID * GRID:
		var spot := (Vector2(i % GRID, floorf(float(i) / GRID)) + Vector2(0.5, 0.5)) * 2.0 / GRID - Vector2.ONE
		if spot.length() > GRID_RADIUS:
			continue
		var lump := 0.0
		for at in lumps:
			lump = maxf(lump, 1.0 - smoothstep(0.08, 0.22, spot.distance_to(at)))
		var weak := 0.0
		for at in weak_spots:
			weak = maxf(weak, 1.0 - smoothstep(0.06, 0.14, spot.distance_to(at)))
		_weak.append(weak)
		_spots.append(spot)
		_index.append(i)
		_need.append(WET_G + LUMP_G * lump)
		_grain.append(rng.randf())
	_wet.resize(_spots.size())
	_hole.resize(_spots.size())
	_by_wall.resize(_spots.size())
	_channel.resize(_spots.size())
	_gas.resize(_spots.size())
	_gas.fill(1.0)


## Pours for `delta` seconds while the stream moves from `from` to `to`.
func pour(from: Vector2, to: Vector2, delta: float) -> void:
	var grams := minf((BLOOM_FLOW if water_g < bloom_g else FLOW) * delta, kettle_g - water_g)
	if grams <= 0.0:
		return
	bed_changes = true
	_missed.clear()
	water_g += grams
	level_g += grams
	var climbs := level_g > LIMIT_G
	if climbs:
		over_g += minf(grams, level_g - LIMIT_G)
	level_g = minf(level_g, RIM_G)

	# A round soft stream, drawn out along its path. All of its water stays the same.
	var path := to - from
	var path_squared := path.length_squared()
	var density := grams / (TAU * STREAM_SIGMA * STREAM_SIGMA + sqrt(path_squared * TAU) * STREAM_SIGMA)
	var sharpness := -0.5 / (STREAM_SIGMA * STREAM_SIGMA)
	var late := water_g > bloom_g * BLOOM_END
	var heal := HOLE_HEAL * delta
	for i in _spots.size():
		var away := _spots[i] - from
		if path_squared > 0.0:
			away -= path * clampf(away.dot(path) / path_squared, 0.0, 1.0)
		var far := away.length_squared()
		var water := density * exp(far * sharpness) if far < REACH_SQUARED else 0.0
		if late and _wet[i] < 0.5:
			_gas[i] = 0.0 # it never blooms
			_wet[i] += water / _need[i] * LATE_WETTING
		else:
			_wet[i] = minf(_wet[i] + water / _need[i], 1.0)
		if late and _bubbling > CALM_GAS and _wet[i] >= 0.5:
			_channel[i] = minf(_channel[i] + water * _bubbling * _weak[i] / CHANNEL_G, 1.0)
		var dig := water / HOLE_G - heal
		if climbs and _spots[i].length() > CLIMB_RADIUS:
			dig += CLIMB_RATE * _grain[i] * delta
			_by_wall[i] = 1
		elif _hole[i] < 0.5:
			_by_wall[i] = 0
		_hole[i] = clampf(_hole[i] + dig, 0.0, 1.0)


## Lets the water run through the coffee, and the gas out of it.
func drain(delta: float) -> void:
	level_g = maxf(level_g - DRAIN * delta, 0.0)
	if not bed_changes:
		return
	var wet_cells := 0
	var gas := 0.0
	for i in _spots.size():
		if _wet[i] >= 0.5:
			_gas[i] = maxf(_gas[i] - delta / GAS_SECONDS, 0.0)
			gas += _gas[i]
			wet_cells += 1
	_bubbling = gas / wet_cells if wet_cells > 0 else 0.0
	bed_changes = _bubbling > 0.0


## True when more drain() calls change nothing.
func is_quiet() -> bool:
	return level_g <= 0.0 and not bed_changes


## 0 = quiet, 1 = all the wet coffee is fresh and full of gas.
func bubbling() -> float:
	return _bubbling


## The share of the coffee that is wet and has no hole or channel.
func coverage() -> float:
	var good := 1.0
	for share: float in missed().values():
		good -= share
	return maxf(good, 0.0)


## The coffee that gives no taste, as shares of the bed, by cause: dry, a hole of a still stream,
## a hole of high water at the wall, a channel in bubbling coffee.
func missed() -> Dictionary[StringName, float]:
	if not _missed.is_empty():
		return _missed.duplicate()
	var dry := 0
	var hole := 0
	var wall := 0
	var channel := 0
	var all := 0
	for i in _spots.size():
		if _spots[i].length_squared() > 1.0:
			continue
		all += 1
		if _wet[i] < 0.5:
			dry += 1
		elif _channel[i] >= 0.5:
			channel += 1
		elif _hole[i] >= 0.5:
			hole += 1 - _by_wall[i]
			wall += _by_wall[i]
	_missed = {&"dry": float(dry) / all, &"hole": float(hole) / all, &"wall": float(wall) / all, &"channel": float(channel) / all}
	return _missed.duplicate()


## The quality of a "Done" now. `tolerance` over 1 is easier.
func quality(tolerance := 1.0) -> float:
	var result := 1.0
	for loss: float in losses(tolerance).values():
		result -= loss
	return maxf(result, 0.0)


## What each cause costs. The sum is 1 - quality.
func losses(tolerance := 1.0) -> Dictionary[StringName, float]:
	var costs := missed()
	var lost := 0.0
	for share: float in costs.values():
		lost += share
	var uncovered := coverage_loss(lost, water_g, recipe_g, tolerance)
	for cause in costs:
		costs[cause] *= uncovered / maxf(lost, 0.001)
	costs[&"wall"] += _poured_share(water_g, recipe_g) * WEIGHT_LEVEL * (1.0 - StepResult.window_score(over_g, OVER_WINDOW_G, tolerance))
	var amount := amount_loss(water_g, recipe_g, tolerance)
	costs[&"too_much"] = amount if water_g > recipe_g else 0.0
	costs[&"too_little"] = amount if water_g < recipe_g else 0.0
	return costs


## The key of the largest loss, or empty for a good cup: 3 stars are possible and no taste note.
func fault(tolerance := 1.0) -> StringName:
	var ratio := water_g / recipe_g / maxf(coverage(), 0.001)
	if quality(tolerance) >= Taste.THREE_STARS and coverage() >= Taste.WEAK_COVERAGE and ratio <= Taste.WEAK_RATIO and ratio >= Taste.STRONG_RATIO:
		return &""
	var costs := losses(tolerance)
	var largest := &"dry"
	for cause in costs:
		if costs[cause] > costs[largest]:
			largest = cause
	return largest


## What the wrong amount of water costs. Water that is missing also takes its share of the rest.
static func amount_loss(water: float, recipe: float, tolerance := 1.0) -> float:
	return WEIGHT_WATER * (1.0 - StepResult.window_score(water - recipe, WATER_WINDOW_G, tolerance)) + (1.0 - _poured_share(water, recipe)) * (WEIGHT_COVERAGE + WEIGHT_LEVEL)


## What the coffee without taste costs. `lost` is its share of the bed.
static func coverage_loss(lost: float, water: float, recipe: float, tolerance := 1.0) -> float:
	return _poured_share(water, recipe) * WEIGHT_COVERAGE * clampf(inverse_lerp(LOST_RANGE.x * tolerance, LOST_RANGE.y * tolerance, lost), 0.0, 1.0)


static func _poured_share(water: float, recipe: float) -> float:
	return minf(water / recipe, 1.0)


func wet_at(spot: Vector2) -> float:
	return _wet[_nearest(spot)]


## The hole of a still stream or of high water, not a channel.
func hole_at(spot: Vector2) -> float:
	return _hole[_nearest(spot)]


## The bed as GRID x GRID RGBA bytes: wetness, hole or channel, bubbles, dry lump.
func picture() -> PackedByteArray:
	var bytes := PackedByteArray()
	bytes.resize(GRID * GRID * 4)
	for i in _spots.size():
		var at := _index[i] * 4
		bytes[at] = roundi(_wet[i] * 255.0)
		bytes[at + 1] = roundi(maxf(_hole[i], _channel[i]) * 255.0)
		bytes[at + 2] = roundi(_gas[i] * 255.0) if _wet[i] >= 0.5 else 0
		bytes[at + 3] = roundi((_need[i] - WET_G) / LUMP_G * 255.0)
	return bytes


## The cell at a spot. _index is in grid order, so a binary search finds it.
func _nearest(spot: Vector2) -> int:
	var at := Vector2i((spot.limit_length() + Vector2.ONE) * GRID / 2.0).clampi(0, GRID - 1)
	return mini(_index.bsearch(at.y * GRID + at.x), _index.size() - 1)
