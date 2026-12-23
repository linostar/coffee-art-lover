class_name DistributeRules
extends RefCounted
## The clumps in the basket and one stroke of the needles through them. Pure logic, no nodes.
##
## The needles go in at `entry` and must come out at `exit`. Needles that come out in the middle
## leave a new clump, so the way out counts. The needles trail the finger by SLACK, which smooths
## a shaking hand and makes a resting finger free.
##
## The limit is the shortest route from notch to notch plus SPARE. begin() keeps only beds
## where at most one simple rule (simple_routes) fits, so the player must plan.
## All points are relative to the basket centre, in base units.

## The needles stop here, so that the comb stays inside the wall.
const NEEDLE_REACH := 209.0
const HIT_RADIUS := 42.0
const EXIT_RADIUS := 45.0
const SPARE := 0.2
const SLACK := 10.0
const MIN_STEP := 3.0
const NOTCH_HEIGHT := 150.0
const CLUMP_REACH := 178.0
const CLUMP_GAP := 98.0
const NOTCH_GAP := 60.0

var clumps := PackedVector2Array()
## Where the needles go in and out.
var entry := Vector2.ZERO
var exit := Vector2.ZERO
## The length of the whole stroke.
var limit := 1.0
var stroke_left := 0.0
## For each clump: the needles broke it.
var cleared: Array[bool] = []
var needle := Vector2.ZERO
var path := PackedVector2Array()
## The needles came out in the middle and left a clump at the end of the path.
var new_clump := false


## A new bed. `tolerance` multiplies the spare part of the stroke.
func begin(seed_value: int, tolerance: float) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(seed_value)
	var count := rng.randi_range(5, 7)
	var best := 0.0
	# About one bed in eight is good. If none is, the last one can still be solved.
	for attempt in 100:
		entry = _notch(rng, -1.0)
		exit = _notch(rng, 1.0)
		clumps = _scatter(rng, count)
		best = route_length(clumps, shortest_route(clumps, entry, exit), entry, exit)
		# A player can cut corners, so a rule must be clearly too long to count as a trap.
		var fits := func(route: Array[int]) -> bool: return route_length(clumps, route, entry, exit) <= best * (1.0 + SPARE) + HIT_RADIUS
		if simple_routes(clumps, entry).filter(fits).size() <= 1:
			break
	limit = best * (1.0 + SPARE * tolerance)
	reset()


func _notch(rng: RandomNumberGenerator, side: float) -> Vector2:
	var y := rng.randf_range(-NOTCH_HEIGHT, NOTCH_HEIGHT)
	return Vector2(side * sqrt(NEEDLE_REACH * NEEDLE_REACH - y * y), y)


func _scatter(rng: RandomNumberGenerator, count: int) -> PackedVector2Array:
	var points := PackedVector2Array()
	while points.size() < count:
		points.clear()
		for attempt in 60:
			var point := Vector2.from_angle(rng.randf() * TAU) * sqrt(rng.randf()) * CLUMP_REACH
			var free := minf(point.distance_to(entry), point.distance_to(exit)) >= NOTCH_GAP
			for other in points:
				free = free and point.distance_to(other) >= CLUMP_GAP
			if free and points.size() < count:
				points.append(point)
	return points


## Brings the whole bed and the whole stroke back.
func reset() -> void:
	stroke_left = limit
	new_clump = false
	path = PackedVector2Array([entry])
	cleared.resize(clumps.size())
	cleared.fill(false)
	needle = entry


func clumps_left() -> int:
	return mini(cleared.count(false) + int(new_clump), clumps.size())


func combed_length() -> float:
	return limit - stroke_left


func quality() -> float:
	return 1.0 - float(clumps_left()) / clumps.size()


## Under 1 unit the stroke is over, so a rounding rest does not show as 1 %.
func is_used_up() -> bool:
	return stroke_left < 1.0


func is_at_exit() -> bool:
	return needle.distance_to(exit) <= EXIT_RADIUS


## The needles follow the finger to `to`. False when it is so near that they rest.
func comb_to(to: Vector2) -> bool:
	var gap := needle.distance_to(to)
	if gap < SLACK + MIN_STEP:
		return false
	var from := needle
	needle = from.move_toward(to, minf(gap - SLACK, stroke_left))
	stroke_left = maxf(stroke_left - from.distance_to(needle), 0.0)
	path.append(needle)
	break_clumps(from, needle)
	return true


func break_clumps(from: Vector2, to: Vector2) -> void:
	for i in clumps.size():
		if not cleared[i] and _distance(i, from, to) <= HIT_RADIUS:
			cleared[i] = true


func _distance(clump: int, from: Vector2, to: Vector2) -> float:
	return clumps[clump].distance_to(Geometry2D.get_closest_point_to_segment(clumps[clump], from, to))


## The needles come out. False when they touched nothing: that stroke does not count.
func end_stroke() -> bool:
	if clumps_left() == clumps.size() and not is_used_up():
		return false
	new_clump = not is_at_exit()
	return true


# --- Routes ---


## The order of the shortest path from `start` through all points to `end`.
## ponytail: tries every order (with a cut-off), good for up to 8 points.
static func shortest_route(points: PackedVector2Array, start: Vector2, end: Vector2) -> Array[int]:
	# The best simple route is a good first guess: it cuts most of the search.
	var best := {"length": INF, "route": [] as Array[int]}
	for route in simple_routes(points, start):
		var length := route_length(points, route, start, end)
		if length < best["length"]:
			best = {"length": length, "route": route}
	_search(points, [] as Array[int], start, end, 0.0, best)
	return best["route"]


static func _search(points: PackedVector2Array, route: Array[int], at: Vector2, end: Vector2, length: float, best: Dictionary) -> void:
	if length + at.distance_to(end) >= best["length"]:
		return
	if route.size() == points.size():
		best["length"] = length + at.distance_to(end)
		best["route"] = route.duplicate()
		return
	for i in points.size():
		if i not in route:
			route.append(i)
			_search(points, route, points[i], end, length + at.distance_to(points[i]), best)
			route.pop_back()


## The orders that a player finds without a plan: from left to right, always to the nearest clump,
## and round the rim in both directions.
static func simple_routes(points: PackedVector2Array, start: Vector2) -> Array[Array]:
	var sweep: Array[int] = []
	sweep.assign(range(points.size()))
	var around := sweep.duplicate()
	sweep.sort_custom(func(a: int, b: int) -> bool: return points[a].x < points[b].x)
	around.sort_custom(func(a: int, b: int) -> bool: return fposmod(start.angle_to(points[a]), TAU) < fposmod(start.angle_to(points[b]), TAU))
	var back := around.duplicate()
	back.reverse()
	return [sweep, nearest_route(points, start), around, back]


static func nearest_route(points: PackedVector2Array, start: Vector2) -> Array[int]:
	var route: Array[int] = []
	var at := start
	while route.size() < points.size():
		var next := -1
		for i in points.size():
			if i not in route and (next < 0 or at.distance_to(points[i]) < at.distance_to(points[next])):
				next = i
		route.append(next)
		at = points[next]
	return route


static func route_length(points: PackedVector2Array, route: Array[int], start: Vector2, end: Vector2) -> float:
	var length := 0.0
	var at := start
	for i in route:
		length += at.distance_to(points[i])
		at = points[i]
	return length + at.distance_to(end)
