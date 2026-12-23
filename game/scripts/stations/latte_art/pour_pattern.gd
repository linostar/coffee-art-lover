class_name PourPattern
extends RefCounted
## Reads a poured surface: which pattern it is, how good it is, and what went wrong. A pure
## function of the 64x64 mask of PourSurface.mask() (0 = coffee, 255 = foam, rows from the top)
## and of the PourRecord.
##
## The record tells what the player tried: many turns in one layer can be a rosetta, two or more
## layers can be a tulip, one still layer can be a heart. The picture decides if it worked. The
## limits come from pours with different hands, named by eye: docs/reviews/3D2-build.md.

const HEART := "heart"
const TULIP := "tulip"
const ROSETTA := "rosetta"
const IDS: Array[String] = [HEART, TULIP, ROSETTA]
const SIZE := 64
## From this likeness, a pour counts as the pattern.
const RECOGNISED := 0.5
const GOOD := 0.75
## The part of its quality that a pour keeps when it is not the wanted pattern. Under 0.5, because
## a drink with a step under 0.5 never gets three stars (Taste).
const NOT_WANTED := 0.49
## Likeness of a pour with many turns to a tulip, when its leaves are few and wide.
const NEARLY := 0.6
## An art needs this much of the cup, and a rosetta this many turns.
const LITTLE := 0.12
## More white than this leaves no room to pull back.
const MUCH := 0.4
const LEAVES := 5
## With more seconds than this between two turns (about one wiggle per second), the leaves are few and fat.
const SLOW := 0.48
const FOAM := 128
## A line is a dip of the white value that is at least this deep.
const LINE_DEPTH := 15
## The lines are counted where they are most numerous: in this many columns and rows.
const LINE_SAMPLES := 6
const ROW_WEIGHT := 0.15
## The columns this near to the axis (part of the width) do not count: a drip of milk in the dent
## of a heart is not a layer.
const CORE := 0.14
## Drips smaller than this part of the white do not change the outline.
const DRIP := 0.06
## Leaves with a gap up to this between them are one shape.
const GAP := 1

var pattern := ""
## Likeness of `pattern`, or of the wanted pattern when none is recognised. 0 to 1.
var likeness := 0.0
var quality := 0.0

# The measured shape. Lengths are parts of the shape's own size, except where noted.
var _coverage := 0.0
## Distance of the middle of the shape from the middle of the cup, in cup radii.
var _offset := Vector2.ZERO
## 1 when the left and right halves are the same.
var _symmetry := 0.0
## Width near the front end.
var _tip := 1.0
## Sideways distance of the front end from the middle.
var _tip_offset := 0.0
## Depth of the dent in the back edge.
var _notch := 0.0
## How far the middle of the back edge stands above both sides of it: a line, not a dent.
var _mast := 0.0
var _lines := 0.0
var _pour: PourRecord


## `wanted` is a pattern id, or "" for a free pour. `tolerance` over 1 is easier.
static func read(mask: PackedByteArray, pour: PourRecord, wanted := "", tolerance := 1.0) -> PourPattern:
	var result := PourPattern.new()
	result._pour = pour
	if mask.size() == SIZE * SIZE:
		result._measure(mask)
		result._judge(wanted, RECOGNISED / tolerance)
	return result


## 0 to 1 for each id.
func likenesses() -> Dictionary[String, float]:
	var all: Dictionary[String, float] = {}
	for id in IDS:
		all[id] = 1.0
		for part: float in _parts(id).values():
			all[id] *= part
	return all


## The likeness to a pattern is the product of these parts. Each part has the name of the fault
## that makes it small, so the smallest part is what a new pour must change.
func _parts(id: String) -> Dictionary[StringName, float]:
	var straight := _ramp(_pour.astray, 0.20, 0.10)
	var even := _ramp(_tip_offset, 0.32, 0.20)
	var turned := _ramp(_pour.turns, 3.0, 7.0)
	var parts: Dictionary[StringName, float] = {
		&"thin": _ramp(_coverage, 0.04, 0.10),
		&"off_centre": _ramp(absf(_offset.x), 0.45, 0.20),
		&"no_cut": _ramp(_pour.cut, 0.10, 0.30),
		&"scribble": _ramp(_pour.pen, 14.0, 6.0),
	}
	if id == HEART:
		# A heart of two spots side by side is astray, but it is a heart when it is a clear one.
		straight = maxf(straight, _ramp(_symmetry, 0.66, 0.74) * _ramp(_notch, 0.05, 0.12) * _ramp(_lines, 0.9, 0.5) * _ramp(_tip, 0.36, 0.28))
		parts[&"crooked"] = even * _ramp(_symmetry, 0.34, 0.50)
		parts[&"short_cut"] = _ramp(_tip, 0.48, 0.40)
		parts[&"no_pull_back"] = _ramp(_notch, 0.0, 0.06)
		parts[&"drop"] = _ramp(_mast, 0.13, 0.07)
		# Two spots can flow together to a heart. A single one has only thin lines at its edge.
		parts[&"layers"] = _ramp(_lines, 2.5, 1.4) if _pour.layers <= 2 else _ramp(_lines, 1.5, 0.9)
		# The fat leaves of a slow rosetta have few lines too.
		parts[&"layers"] *= 1.0 - turned * _ramp(_lines, 0.5, 1.0)
	else:
		# Leaves and layers show the pattern, so a front end that is a little round is no problem.
		parts[&"short_cut"] = _ramp(_tip, 0.62, 0.52)
		if id == ROSETTA:
			# The leaves of a rosetta alternate. With few leaves, it must be more even.
			parts[&"crooked"] = even * _ramp(_symmetry + 0.08 * _lines, 0.70, 0.76)
			parts[&"no_lines"] = _ramp(_lines, 0.8, 1.6) * turned
		else:
			parts[&"crooked"] = even * _ramp(_symmetry, 0.50, 0.64)
			if _pour.layers < 2 or turned > 0.0:
				parts[&"wiggled"] = NEARLY * turned * _ramp(_lines, 1.2, 1.5) * _ramp(_lines, 2.6, 2.2)
			else:
				parts[&"no_lines"] = _ramp(_lines, 1.2, 1.6) if _pour.layers == 2 else _ramp(_lines, 0.6, 1.1)
	parts[&"crooked"] *= straight
	return parts


## The first thing to change when the pour has no name, or not the wanted one. `wanted` is what
## the player tries to pour. LatteArtStation has a text for each. The first checks are causes that
## spoil more than one part of the picture. After them, the smallest part tells the cause.
func fault(wanted: String) -> StringName:
	var is_cut := _pour.cut >= 0.2
	if _coverage < (LITTLE if is_cut or wanted == HEART else 0.06):
		return &"thin" if is_cut else &"little"
	if _pour.trail > 0.1:
		return &"slow_cut"
	var is_aslant := absf(_pour.lean) > 0.2 * _pour.cut
	if _pour.ahead > 0.1:
		return &"crooked" if is_aslant else &"wrong_way"
	if _offset.length() > 0.28:
		return &"off_centre"
	if wanted == ROSETTA and _pour.wiggles < LEAVES and not is_cut:
		return &"more_leaves"
	if wanted == ROSETTA and _pour.wiggles < 3:
		return &"no_wiggle"
	# A slow wiggle also fills the cup, and its fat leaves flow together: the time is not the cause.
	if wanted == ROSETTA and is_cut and _pour.pace > SLOW:
		return &"slow_wiggle"
	if wanted == ROSETTA and _pour.wiggles < LEAVES:
		return &"few_leaves"
	if wanted == TULIP and not is_cut and _pour.layers < 3:
		return &"next_spot"
	var is_short := _pour.tries > 2 and _pour.spots < 3
	if wanted == TULIP and _pour.layers < 2:
		return &"short_spots" if is_short else &"few_spots" if _pour.tries == 2 else &"one_layer"
	if not is_cut:
		return &"no_cut"
	if wanted == HEART and _pour.layers > 2 and _lines > 0.9:
		return &"layers"
	if _coverage > MUCH:
		return &"too_much"
	if wanted == "":
		return &""
	var parts := _parts(wanted)
	var worst: StringName = parts.keys()[0]
	for id in parts:
		if parts[id] < parts[worst]:
			worst = id
	# A cut to the side makes a wide front end too.
	if worst == &"short_cut" and is_aslant:
		return &"crooked"
	# A drop is a second layer, and a large one fills the dent.
	if worst in [&"no_pull_back", &"drop"]:
		return &"drop" if _pour.layers > 1 and parts[&"drop"] < 0.5 else &"no_pull_back"
	if worst == &"no_lines" and wanted == TULIP and is_short:
		return &"short_spots"
	if worst == &"no_lines" and wanted == TULIP and _pour.layers == 2:
		return &"few_spots"
	if worst == &"no_lines" and wanted == ROSETTA and _pour.wiggles < 7:
		return &"few_leaves"
	return worst


func _judge(wanted: String, limit: float) -> void:
	var all := likenesses()
	var best := HEART
	for id in IDS:
		if all[id] > all[best]:
			best = id
	# A shape with two possible names gets the one that the customer wants.
	if all.get(wanted, 0.0) >= limit:
		best = wanted
	if all[best] >= limit:
		pattern = best
		likeness = all[best]
		quality = lerpf(GOOD, 1.0, _ramp(likeness, limit, 1.0))
	else:
		likeness = all.get(wanted, 0.0)
		quality = _tidiness()
	if wanted not in ["", pattern]:
		quality *= NOT_WANTED


## The quality of a shape that has no name: enough white, in the middle, and even.
func _tidiness() -> float:
	var even := _ramp(_symmetry, 0.35, 0.80) * _ramp(_offset.length(), 0.50, 0.20) * _ramp(_coverage, 0.75, 0.60)
	return _ramp(_coverage, 0.02, 0.12) * lerpf(0.35, 0.85, even)


func _measure(mask: PackedByteArray) -> void:
	var foam := _without_drips(mask)
	var count := 0
	var sum := Vector2.ZERO
	var inside := 0
	var left := PackedInt32Array()
	var right := PackedInt32Array()
	var tops := PackedInt32Array()
	left.resize(SIZE)
	left.fill(SIZE)
	right.resize(SIZE)
	right.fill(-1)
	tops.resize(SIZE)
	tops.fill(SIZE)
	var top := SIZE
	var bottom := -1
	var middle := Vector2.ONE * (SIZE - 1) / 2.0
	for y in SIZE:
		for x in SIZE:
			inside += int(Vector2(x, y).distance_to(middle) < SIZE / 2.0)
			if foam[y * SIZE + x] == 0:
				continue
			count += 1
			sum += Vector2(x, y)
			left[y] = mini(left[y], x)
			right[y] = maxi(right[y], x)
			tops[x] = mini(tops[x], y)
			top = mini(top, y)
			bottom = y
	if count == 0:
		return
	var centre := sum / count
	var length := bottom - top + 1
	var width := 0
	for y in SIZE:
		width = maxi(width, right[y] - left[y] + 1)
	var tip_row := mini(bottom, top + roundi(length * 0.92))
	_coverage = count / float(inside)
	_offset = (centre - middle) / (SIZE / 2.0)
	_tip = maxf(0.0, right[tip_row] - left[tip_row] + 1) / width
	_tip_offset = absf((left[tip_row] + right[tip_row]) / 2.0 - centre.x) / width
	_symmetry = _mirror_overlap(foam, centre.x)
	_notch = _dent(tops, roundi(centre.x), width) / float(length)
	_mast = _rise(tops, centre.x, width) / float(length)
	_lines = _count_lines(mask, centre.x, width * CORE)


## The foam pixels as 1, without the small separate spots.
static func _without_drips(mask: PackedByteArray) -> PackedByteArray:
	var foam := PackedByteArray()
	foam.resize(mask.size())
	var spots: Array[PackedInt32Array] = []
	var total := 0
	var seen := PackedByteArray()
	seen.resize(mask.size())
	for start in mask.size():
		if seen[start] == 1 or mask[start] < FOAM:
			continue
		var spot := PackedInt32Array([start])
		seen[start] = 1
		var next := 0
		while next < spot.size():
			var at := spot[next]
			next += 1
			var x := at % SIZE
			var y := floori(at / float(SIZE))
			for near_y in range(maxi(0, y - GAP), mini(SIZE, y + GAP + 1)):
				for near_x in range(maxi(0, x - GAP), mini(SIZE, x + GAP + 1)):
					var near := near_y * SIZE + near_x
					if seen[near] == 0 and mask[near] >= FOAM:
						seen[near] = 1
						spot.append(near)
		total += spot.size()
		spots.append(spot)
	for spot in spots:
		if spot.size() >= total * DRIP:
			for at in spot:
				foam[at] = 1
	return foam


static func _mirror_overlap(foam: PackedByteArray, axis: float) -> float:
	var both := 0
	var any := 0
	for y in SIZE:
		for x in SIZE:
			var here := foam[y * SIZE + x]
			var mirror := roundi(2.0 * axis - x)
			var there := foam[y * SIZE + mirror] if mirror >= 0 and mirror < SIZE else 0
			both += here & there
			# A pixel without a partner counts from both sides.
			any += here + there - (here & there)
	return both / float(any)


## How far the back edge dips near the axis, under the shoulders on both sides of it.
static func _dent(tops: PackedInt32Array, axis: int, width: int) -> int:
	var reach := roundi(width * 0.4)
	var deepest := 0
	for x in range(maxi(1, axis - roundi(width * 0.18)), mini(SIZE - 1, axis + roundi(width * 0.18) + 1)):
		var before := SIZE
		var after := SIZE
		for near in range(maxi(0, x - reach), x):
			before = mini(before, tops[near])
		for near in range(x + 1, mini(SIZE, x + reach + 1)):
			after = mini(after, tops[near])
		deepest = maxi(deepest, tops[x] - maxi(before, after))
	return deepest


static func _rise(tops: PackedInt32Array, axis: float, width: int) -> int:
	var middle := SIZE
	var sides := SIZE
	for x in SIZE:
		var out := absf(x - axis) / width
		if out < 0.14:
			middle = mini(middle, tops[x])
		elif out > 0.18:
			sides = mini(sides, tops[x])
	return maxi(0, sides - middle)


static func _count_lines(mask: PackedByteArray, axis: float, core: float) -> float:
	var columns: Array[int] = []
	var rows: Array[int] = []
	for i in SIZE:
		if absf(i - axis) > core:
			columns.append(_lines_along(mask, i, SIZE))
		rows.append(_lines_along(mask, i * SIZE, 1))
	return _top_mean(columns) + ROW_WEIGHT * _top_mean(rows)


## The number of dark lines between white parts, along one row or column. A thin line is only a
## small dip here, because each value is the mean of 8x8 points of the surface.
static func _lines_along(mask: PackedByteArray, start: int, step: int) -> int:
	var lines := 0
	var in_line := false
	var high := 0
	var low := 255
	for i in SIZE:
		var value := mask[start + i * step]
		if in_line:
			low = mini(low, value)
			if value > low + LINE_DEPTH and value >= 110:
				lines += 1
				in_line = false
				high = value
		else:
			high = maxi(high, value)
			if high >= FOAM and value < high - LINE_DEPTH:
				in_line = true
				low = value
	return lines


static func _top_mean(counts: Array[int]) -> float:
	counts.sort()
	var sum := 0
	for count: int in counts.slice(-LINE_SAMPLES):
		sum += count
	return sum / float(LINE_SAMPLES)


## 0 at `zero`, 1 at `one`, straight between them. `zero` can be the larger one.
static func _ramp(value: float, zero: float, one: float) -> float:
	return clampf((value - zero) / (one - zero), 0.0, 1.0)
