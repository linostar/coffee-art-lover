class_name PourGuide
extends RefCounted
## The faint guide over the cup: the outline of a pattern, the way of the jug with its numbered
## stops, and a spot that shows the timing. All places are in cup units (see PourRules).

## Outlines of the good patterns, as x, y, x, y ...
const OUTLINES: Dictionary[String, Array] = {
	"heart": [
		-0.27, -0.41, -0.17, -0.4, -0.11, -0.34, -0.06, -0.23, -0.03, -0.08, -0.02, 0.01, 0, 0.04, 0.01, 0.04, 0.02, 0.01,
		0.03, -0.08, 0.07, -0.28, 0.12, -0.36, 0.17, -0.4, 0.27, -0.41, 0.33, -0.38, 0.43, -0.28, 0.48, -0.17, 0.51, -0.04,
		0.51, 0.07, 0.49, 0.16, 0.42, 0.27, 0.24, 0.42, 0.18, 0.5, 0.11, 0.66, 0.06, 0.71, 0.03, 0.72, -0.03, 0.72,
		-0.06, 0.71, -0.11, 0.66, -0.18, 0.5, -0.24, 0.42, -0.42, 0.27, -0.49, 0.16, -0.51, 0.07, -0.51, -0.04, -0.48, -0.17,
		-0.4, -0.31, -0.33, -0.38, -0.28, -0.4,
	],
	"tulip": [
		0, -0.5, 0.07, -0.51, 0.14, -0.56, 0.23, -0.56, 0.28, -0.54, 0.33, -0.46, 0.35, -0.42, 0.35, -0.32, 0.36, -0.32,
		0.4, -0.38, 0.44, -0.4, 0.48, -0.35, 0.5, -0.28, 0.48, -0.08, 0.44, 0.01, 0.37, 0.1, 0.41, 0.12, 0.41, 0.15,
		0.22, 0.37, 0.1, 0.64, 0.03, 0.7, -0.03, 0.7, -0.08, 0.66, -0.19, 0.42, -0.4, 0.17, -0.41, 0.12, -0.37, 0.1,
		-0.44, 0.01, -0.5, -0.15, -0.49, -0.32, -0.44, -0.4, -0.43, -0.4, -0.36, -0.32, -0.33, -0.46, -0.28, -0.54, -0.23, -0.56,
		-0.14, -0.56, -0.07, -0.51, 0, -0.5,
	],
	"rosetta": [
		0, -0.56, 0.05, -0.46, 0.12, -0.57, 0.18, -0.58, 0.23, -0.54, 0.27, -0.49, 0.34, -0.49, 0.36, -0.41, 0.4, -0.38,
		0.39, -0.29, 0.44, -0.27, 0.41, -0.2, 0.46, -0.17, 0.44, -0.11, 0.48, -0.08, 0.49, -0.04, 0.55, -0, 0.59, 0.04,
		0.6, 0.09, 0.6, 0.15, 0.59, 0.2, 0.56, 0.24, 0.53, 0.29, 0.49, 0.32, 0.43, 0.34, 0.39, 0.37, 0.35, 0.39,
		0.32, 0.41, 0.28, 0.43, 0.25, 0.46, 0.23, 0.48, 0.2, 0.52, 0.17, 0.57, 0.14, 0.62, 0.1, 0.67, 0.05, 0.69,
		0, 0.71, -0.05, 0.69, -0.1, 0.67, -0.14, 0.62, -0.17, 0.57, -0.2, 0.52, -0.23, 0.48, -0.25, 0.46, -0.28, 0.43,
		-0.32, 0.41, -0.35, 0.39, -0.39, 0.37, -0.43, 0.34, -0.49, 0.32, -0.53, 0.29, -0.56, 0.24, -0.59, 0.2, -0.6, 0.15,
		-0.6, 0.09, -0.59, 0.04, -0.55, -0, -0.49, -0.04, -0.48, -0.08, -0.44, -0.11, -0.46, -0.17, -0.41, -0.2, -0.44, -0.27,
		-0.39, -0.29, -0.4, -0.38, -0.36, -0.41, -0.34, -0.49, -0.27, -0.49, -0.23, -0.54, -0.18, -0.58, -0.12, -0.57, -0.05, -0.46,
	],
}
## The times and the width are in the middle of what PourPattern accepts: a hand can be a third
## slower or faster, and wiggle 1.1 to 3.3 times per second.
## The way of the jug after the cup is full enough: from, to, seconds, and the width of the
## wiggle at both ends. A step with a name shows a numbered stop at its start.
const WAYS: Dictionary[String, Array] = {
	"heart": [
		{"name": "1", "from": Vector2(0, 0), "to": Vector2(0, 0), "seconds": 3.0},
		{"from": Vector2(0, 0), "to": Vector2(0, -0.6), "seconds": 0.35},
		{"name": "2", "from": Vector2(0, -0.6), "to": Vector2(0, 0.85), "seconds": 0.7},
	],
	"tulip": [
		{"name": "1", "from": Vector2(0, 0.15), "to": Vector2(0, 0.15), "seconds": 1.5},
		{"name": "2", "from": Vector2(0, -0.15), "to": Vector2(0, -0.15), "seconds": 1.25},
		{"name": "3", "from": Vector2(0, -0.45), "to": Vector2(0, -0.45), "seconds": 1.0},
		{"from": Vector2(0, -0.45), "to": Vector2(0, -0.78), "seconds": 0.3},
		{"name": "4", "from": Vector2(0, -0.78), "to": Vector2(0, 0.85), "seconds": 0.8},
	],
	"rosetta": [
		{"name": "1", "from": Vector2(0, 0.1), "to": Vector2(0, 0.1), "seconds": 2.0 / WIGGLE_SPEED, "wiggle": Vector2(0.38, 0.38)},
		{"from": Vector2(0, 0.1), "to": Vector2(0, -0.6), "seconds": 5.0 / WIGGLE_SPEED, "wiggle": Vector2(0.38, 0.1)},
		{"from": Vector2(0, -0.6), "to": Vector2(0, -0.82), "seconds": 0.2},
		{"name": "2", "from": Vector2(0, -0.82), "to": Vector2(0, 0.85), "seconds": 0.8},
	],
}
## Wiggles per second.
const WIGGLE_SPEED := 1.9
## The ring for the finger is never wider than this, from its middle.
const RING := 67.0
## Seconds between two shows of the timing.
const REST := 1.2
const LINE := Color(1, 0.97, 0.9, 0.85)
const SHADE := Color(0.2, 0.098, 0.059, 0.6)


## `place` turns cup units into canvas units. `clock` moves the spot; a negative clock hides it.
## `waiting` is the stop where the jug waits: its number is on the ring for the finger.
static func draw(canvas: CanvasItem, art: String, place: Callable, clock: float, waiting: Vector2) -> void:
	var outline := PackedVector2Array()
	var numbers := OUTLINES[art]
	for i in range(0, numbers.size(), 2):
		outline.append(place.call(Vector2(numbers[i] as float, numbers[i + 1] as float)) as Vector2)
	canvas.draw_colored_polygon(outline, Color(LINE, 0.10))
	outline.append(outline[0])
	canvas.draw_polyline(outline, Color(SHADE, 0.45), 6.0, true)
	canvas.draw_polyline(outline, Color(LINE, 0.75), 3.0, true)
	var way := WAYS[art]
	for i in way.size():
		var step := way[i] as Dictionary
		var points := PackedVector2Array()
		for k in 81:
			points.append(place.call(_point(step, k / 80.0)) as Vector2)
		if step["from"] != step["to"]:
			canvas.draw_polyline(points, SHADE, 9.0, true)
			canvas.draw_polyline(points, LINE, 4.0, true)
	_draw_arrow(canvas, place.call(Vector2(0, 0.85)) as Vector2)
	for step: Dictionary in way:
		if step.has("name") and step["from"] != waiting:
			_draw_stop(canvas, place.call(_point(step, 0.0)) as Vector2, step["name"] as String)
	if clock >= 0.0:
		_draw_spot(canvas, way, place, clock)


## Where the next pour starts: each layer brings the next stop. INF after the cut.
static func next_stop(art: String, pour: PourRecord) -> Vector2:
	if pour.cut > 0.2:
		return Vector2.INF
	if art == "":
		return Vector2.ZERO if pour.layers == 0 else Vector2.INF
	# Too little to cut: the same place again, or the leaves go on from where they are.
	if art == PourPattern.HEART and pour.white < PourPattern.LITTLE * PI:
		return WAYS[art][0]["from"]
	if art == PourPattern.ROSETTA and pour.layers > 0 and pour.wiggles < PourPattern.LEAVES:
		return Vector2(0, clampf(pour.back, -0.6, 0.1))
	return _stops(art)[mini(pour.layers, _stops(art).size() - 1)]["from"]


## The stop where the cut starts.
static func last_stop(art: String) -> Vector2:
	return _stops(art)[-1]["from"]


static func _stops(art: String) -> Array:
	return WAYS[art].filter(func(step: Dictionary) -> bool: return step.has("name"))


static func stop_name(art: String, stop: Vector2) -> String:
	for step: Dictionary in WAYS.get(art, []):
		if step.has("name") and step["from"] == stop:
			return step["name"]
	return "1"


## 0 to 1: the ring gets wider and the finger taps.
static func ring_beat(clock: float) -> float:
	return 0.35 if Art.is_calm else fmod(clock, 1.4) / 1.4


## The wave that runs out from under the ring.
static func ring_radius(beat: float) -> float:
	return lerpf(34.0, 62.0, beat)


## The ring where the finger goes, with its number. `spot` is where the milk lands. A line joins them
## when the jug is not there. `side` is 1 for a right hand, else -1. Returns the tip of the finger that
## taps the ring, for the picture of the hand.
static func draw_ring(canvas: CanvasItem, spot: Vector2, is_jug_there: bool, at: Vector2, text: String, side: float, clock: float) -> Vector2:
	if not is_jug_there:
		canvas.draw_dashed_line(spot, at, SHADE, 6.0, 12.0, true, true)
	canvas.draw_circle(spot, 9.0, LINE, true, -1.0, true)
	canvas.draw_circle(spot, 9.0, SHADE, false, 3.0, true)
	var beat := ring_beat(clock)
	canvas.draw_circle(at, ring_radius(beat), Color(SHADE, 0.6 * (1.0 - beat)), false, 9.0, true)
	canvas.draw_circle(at, ring_radius(beat), Color(LINE, 1.0 - beat), false, 5.0, true)
	canvas.draw_circle(at, 40.0, Art.INK, true, -1.0, true)
	canvas.draw_circle(at, 37.0, Art.PAPER, true, -1.0, true)
	canvas.draw_circle(at, 31.5, Art.BERRY, true, -1.0, true)
	_draw_number(canvas, at, text, 38)
	# The finger points at the ring from below, on the side of the hand.
	return at + Vector2(24 * side, 28) + Vector2(10 * side, 12) * smoothstep(0.0, 0.5, absf(beat - 0.5))


static func _point(step: Dictionary, part: float) -> Vector2:
	var wiggle: Vector2 = step.get("wiggle", Vector2.ZERO)
	var side := lerpf(wiggle.x, wiggle.y, part) * sin(part * (step["seconds"] as float) * WIGGLE_SPEED * TAU)
	return (step["from"] as Vector2).lerp(step["to"] as Vector2, part) + Vector2(side, 0)


static func _draw_arrow(canvas: CanvasItem, tip: Vector2) -> void:
	for look: Array in [[SHADE, 5.0], [LINE, 0.0]]:
		var grow := look[1] as float
		canvas.draw_colored_polygon(PackedVector2Array([
			tip + Vector2(0, 14 + grow), tip + Vector2(-20 - grow, -16 - grow * 0.5), tip + Vector2(20 + grow, -16 - grow * 0.5),
		]), look[0] as Color)


static func _draw_stop(canvas: CanvasItem, at: Vector2, text: String) -> void:
	canvas.draw_circle(at, 22.0, Art.INK, true, -1.0, true)
	canvas.draw_circle(at, 20.0, Art.PAPER, true, -1.0, true)
	canvas.draw_circle(at, 17.0, Art.INK, true, -1.0, true)
	_draw_number(canvas, at, text, 26)


static func _draw_number(canvas: CanvasItem, at: Vector2, text: String, font_size: int) -> void:
	var font := ThemeDB.get_project_theme().default_font
	canvas.draw_string(font, at + Vector2(-40, font_size * 0.33), text, HORIZONTAL_ALIGNMENT_CENTER, 80, font_size, Art.PAPER)


static func _draw_spot(canvas: CanvasItem, way: Array, place: Callable, clock: float) -> void:
	var total := REST
	for step: Dictionary in way:
		total += step["seconds"] as float
	var time := fmod(clock, total)
	for step: Dictionary in way:
		var seconds := step["seconds"] as float
		if time < seconds:
			var at := place.call(_point(step, time / seconds)) as Vector2
			# A still jug makes a growing spot.
			var grow := 14.0 * time if step["from"] == step["to"] and not step.has("wiggle") else 0.0
			canvas.draw_circle(at, 13.0 + grow, Color(LINE, 0.5), true, -1.0, true)
			canvas.draw_circle(at, 13.0 + grow, SHADE, false, 3.0, true)
			return
		time -= seconds
