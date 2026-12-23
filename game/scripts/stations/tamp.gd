class_name TampStation
extends Station
## Tamp: level the bubble, then hold the tamper down to the mark.
##
## One finger does both without a mode: a press on the left part of the screen (the bubble
## level) drags the bubble, a press on the tamper presses for as long as it holds. The drag is
## relative, so the finger does not have to cover the bubble. The side view of the tamper leans
## with the bubble, so the two parts explain each other.
##
## Dense coffee on one side of the bed holds the tamper up there, so each press moves the bubble
## to that side by `push` for the full pressure. Clumps from `distribute` make it stronger. The
## player presses in short steps and levels in between, or leans to the other side first.
##
## The bed takes the slope of the tamper only while the pressure grows. It is the mean slope
## over all the pressure so far, so an early correction helps and a late one leaves a slope.

enum Hold { NONE, LEVEL, PRESS }

## Degrees inside the ring.
const LEVEL_WINDOW := 1.0
const PRESSURE_WINDOW := 0.06
const MAX_TILT := 8.0
const MAX_PRESSURE := 1.4
const UNITS_PER_DEGREE := 20.0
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

const LEVEL_RADIUS := 190.0
const BUBBLE_RADIUS := 30.0
const HALF_WIDTH := 150.0
## A press counts within this distance of the middle of the tamper. "Done" is further away.
const PRESS_REACH := 205.0
const DEPTH := 26.0
const RIM_Y := -80.0
const LOOSE_Y := -50.0
const MARK_Y := 40.0
const BOTTOM_Y := 150.0
## How far the edge of the tamper moves for each degree (more than real, to be readable).
const EDGE_PER_DEGREE := 4.0
## The same for the front edge. With more, a steep disc would show its underside.
const FRONT_PER_DEGREE := 2.0
const ARC := 24

const INSTRUCTIONS: Dictionary[StringName, String] = {
	&"start": "Drag the bubble into the ring, then hold the tamper down to the mark",
	&"bed": "The bed pushes back: press in short steps and level in between",
	&"clumps": "The clumps push back: press in short steps and level in between",
	&"done": "The coffee is pressed. Choose Done",
}

## The bed gets darker as the grains move together.
const LOOSE := Color(0.60, 0.41, 0.28)
const PRESSED := Color(0.565, 0.38, 0.255)
const DENSE := Color(0.125, 0.06, 0.042)
const CRUMB := Color(0.30, 0.165, 0.10)
## The number of dark layers on the dense side.
const LAYERS := 5
const FOOT_HEIGHT := 34.0
## The mean radius of a drawn lump, and SPAN of clump.gdshader.
const LUMP_RADIUS := 13.0
const LUMP_SPAN := 1.7
const BUBBLE := Color(0.985, 0.985, 0.88)

## Degrees, towards the high side. The bubble floats there.
var tilt := Vector2.ZERO
var start_tilt := Vector2.ZERO
var bed_tilt := Vector2.ZERO
## 1.0 is the mark.
var pressure := 0.0
## Where the bed moves the bubble, in degrees at the mark.
var push := Vector2.ZERO

var _hold := Hold.NONE
var _goal := Vector2.ZERO
var _speed := Vector2.ZERO
var _finger_at := Vector2.ZERO
## The level moved under the finger (a rotated phone): the next drag only finds the finger again.
var _regrip := false
var _clumps := 0
var _time_left := 0.0
var _clock := 0.0
## 0 = hand off, 1 = hand on the tamper. Eased, for the look only.
var _grip := 0.0
## Seconds since the last press, for the settling bed.
var _rest := 1.0
var _rng := RandomNumberGenerator.new()
var _crumbs: Array[Crumb] = []
var _next_crumb := 0.0

## The names of the baked pictures (tools/paint/under_tamp.gdshader). The backdrop has the room and the
## frame of the level.
var pictures: StringName = &"tamp"
var _bubble: Control
var _bed: Control
var _lumps: Control
var _foot: Control
var _handle: TextureRect
var _marks: Control
var _dot: Texture2D

@onready var _level: Control = $Level
@onready var _press: Control = $Press
@onready var _instruction: Label = $Instruction
@onready var _level_status: Label = $LevelStatus
@onready var _press_status: Label = $PressStatus
@onready var _done: Button = $Done


class Crumb:
	var at: Vector2
	var speed: Vector2
	var age := 0.0


func _ready() -> void:
	Art.backdrop(self, pictures)
	_bubble = Art.layer(_level, _draw_level, false)
	# From the back to the front.
	Art.picture_rect(_press, StringName("%s_basket" % pictures), Rect2(-230, -130, 500, 370))
	_bed = Art.layer(_press, _draw_bed)
	(_bed.material as ShaderMaterial).shader = preload("res://shaders/bed.gdshader")
	Art.set_value(_bed, &"by_uv", true)
	Art.set_value(_bed, &"fine", 0.48)
	_dot = ImageTexture.create_from_image(Image.create_empty(1, 1, false, Image.FORMAT_RGB8))
	_lumps = Art.layer(_press, _draw_lumps)
	(_lumps.material as ShaderMaterial).shader = preload("res://shaders/clump.gdshader")
	_foot = Art.layer(_press, _draw_foot)
	_handle = Art.picture_rect(_press, StringName("%s_handle" % pictures), Rect2(-70, -190, 140, 150))
	Art.picture_rect(_press, StringName("%s_wall" % pictures), Rect2(-170, -100, 340, 300))
	_marks = Art.layer(_press, _draw_marks, false)
	_done.pressed.connect(_on_done)
	resized.connect(_place)


func level_center() -> Vector2:
	return size / 2.0 + Vector2(-320, 30)


## The centre of the coffee bed at the mark is 40 units lower.
func tamper_center() -> Vector2:
	return size / 2.0 + Vector2(128, 60)


func _station_begin(params: Dictionary) -> void:
	_rng.seed = hash(int(params.get("seed", 0)))
	start_tilt = Vector2.from_angle(_rng.randf() * TAU) * _rng.randf_range(4.6, 7.4)
	var cup: Cup = params.get("cup")
	var bed := cup.result(&"distribute") if cup != null else null
	_clumps = int(bed.values.get("clumps_left", 0)) if bed != null else 0
	# Almost sideways, so that the side view shows it.
	push = Vector2.from_angle(_rng.randf_range(-0.4, 0.4)) * PUSH * (-1.0 if _rng.randf() < 0.5 else 1.0)
	if _clumps > 0:
		push *= 1.0 + CLUMPY + PER_CLUMP * _clumps
	tilt = start_tilt
	_goal = start_tilt
	_speed = Vector2.ZERO
	bed_tilt = Vector2.ZERO
	pressure = 0.0
	_hold = Hold.NONE
	_time_left = 0.0
	_clock = 0.0
	_grip = 0.0
	_rest = 1.0
	_crumbs.clear()
	for label: Label in [_instruction, _level_status, _press_status]:
		label.visible = not assist
	_place()
	_show_state()


func _station_input(event: InputEvent) -> void:
	var at: Vector2 = event.get("position")
	var touch := event as InputEventScreenTouch
	if touch == null:
		if _hold == Hold.LEVEL and not _regrip:
			_goal = (_goal + (at - _finger_at) / UNITS_PER_DEGREE).limit_length(MAX_TILT)
	elif not touch.pressed:
		_hold = Hold.NONE
	elif at.x < (level_center().x + tamper_center().x) / 2.0:
		_hold = Hold.LEVEL
	elif absf(at.x - tamper_center().x) <= PRESS_REACH:
		if _hold != Hold.PRESS:
			feedback.emit(&"tamper_down")
		_hold = Hold.PRESS
	_regrip = false
	_finger_at = at
	# Never under a finger that is down: its release would press the button.
	_done.visible = pressure > 0.0 and touch != null and not touch.pressed


func _station_advance(delta: float) -> void:
	_time_left += delta
	while _time_left >= TIME_STEP:
		_time_left -= TIME_STEP
		_step()
	_clock += delta
	_grip = lerpf(_grip, 1.0 if _hold == Hold.PRESS else 0.0, 1.0 - exp(-delta * 12.0))
	_rest = 0.0 if _hold == Hold.PRESS else _rest + delta
	_move_crumbs(delta)
	_show_state()


## Firm coffee sounds higher.
func loops() -> Dictionary[StringName, Vector2]:
	if _hold != Hold.PRESS or pressure >= MAX_PRESSURE:
		return {}
	return {&"press": Vector2(1.0, lerpf(0.85, 1.25, minf(pressure, 1.0)))}


## The basket is on the left of it.
func _assist_place() -> Rect2:
	return Rect2(360, 224, 240, 100)


func _assist_values() -> Dictionary:
	return {"tilt_deg": 0.0, "pressure": 1.0}


## Fixed steps, so that a slow phone plays the same.
func _step() -> void:
	_speed += ((_goal - tilt) * SPRING - _speed * DAMPING) * TIME_STEP
	tilt = (tilt + _speed * TIME_STEP).limit_length(MAX_TILT)
	if _hold != Hold.PRESS or pressure >= MAX_PRESSURE:
		return
	var gain := minf(lerpf(PRESS_RATE_LOOSE, PRESS_RATE_FIRM, minf(pressure, 1.0)) * TIME_STEP, MAX_PRESSURE - pressure)
	pressure += gain
	_goal = (_goal + push * gain).limit_length(MAX_TILT)
	bed_tilt = bed_tilt.lerp(tilt, gain / pressure)


func _on_done() -> void:
	_done.hide()
	var quality := (window_score(bed_tilt.length(), LEVEL_WINDOW) + window_score(pressure - 1.0, PRESSURE_WINDOW)) / 2.0
	_finish(quality, {"tilt_deg": bed_tilt.length(), "pressure": pressure})


func _place() -> void:
	_level.position = level_center()
	_press.position = tamper_center()
	_regrip = true


func _show_state() -> void:
	var window := LEVEL_WINDOW * tolerance_scale
	_level_status.text = "Level" if tilt.length() <= window else "Tilted by %.0f°" % tilt.length()
	var margin := PRESSURE_WINDOW * tolerance_scale
	var uneven := pressure > 0.1 and bed_tilt.length() > window
	if pressure > 1.0 + margin:
		_press_status.text = "Too hard and uneven: the water cannot get through" if uneven else "Too hard: the water cannot get through"
	elif uneven:
		_press_status.text = "Uneven: the water will run to one side"
	elif pressure >= 1.0 - margin:
		_press_status.text = "Firm and even"
	else:
		_press_status.text = "Loose coffee" if pressure == 0.0 else "Still soft: hold to press on"
	if pressure == 0.0:
		_instruction.text = INSTRUCTIONS[&"start"]
	elif pressure < 1.0 - margin:
		_instruction.text = INSTRUCTIONS[&"clumps" if _clumps > 0 else &"bed"]
	else:
		_instruction.text = INSTRUCTIONS[&"done"]
	_handle.pivot_offset = Vector2(70, 190)
	_handle.rotation = -atan(tilt.x * EDGE_PER_DEGREE / HALF_WIDTH)
	_handle.position = Vector2(-70, _bed_y() - FOOT_HEIGHT - 190.0) + Vector2(0, 7.0 * _grip).rotated(_handle.rotation)
	for part: Control in [_bubble, _bed, _lumps, _foot, _marks]:
		part.queue_redraw()


func _move_crumbs(delta: float) -> void:
	_next_crumb -= delta
	if _hold == Hold.PRESS and pressure < MAX_PRESSURE and _next_crumb <= 0.0:
		_next_crumb = 0.07
		var crumb := Crumb.new()
		var side := -1.0 if _rng.randf() < 0.5 else 1.0
		crumb.at = Vector2(side * (HALF_WIDTH - 8.0), _bed_y() - 6.0)
		crumb.speed = Vector2(side * _rng.randf_range(20.0, 90.0), _rng.randf_range(-330.0, -240.0))
		_crumbs.append(crumb)
	for crumb in _crumbs:
		crumb.age += delta
		if crumb.at.y < BOTTOM_Y + 24.0:
			crumb.speed.y += 900.0 * delta
			crumb.at += crumb.speed * delta
	_crumbs = _crumbs.filter(func(crumb: Crumb) -> bool: return crumb.age < 1.6)


# --- The live parts of the picture. The points are relative to level_center() or tamper_center(). ---


## The bed gives a little after each press, then it rests at its true height.
func _bed_y() -> float:
	return lerpf(LOOSE_Y, MARK_Y, pressure) - 5.0 * exp(-_rest * 6.0) * sin(_rest * 16.0)


func bubble_at() -> Vector2:
	return tilt * UNITS_PER_DEGREE


## The bubble fits in the ring exactly when it is in the window.
func ring_radius() -> float:
	return BUBBLE_RADIUS + LEVEL_WINDOW * tolerance_scale * UNITS_PER_DEGREE


## The lower edge of the tamper, and where it must be. The mark is as thick as the window.
func edge_arc() -> PackedVector2Array:
	return _disc(_bed_y(), tilt, HALF_WIDTH - 5.0, PI, 0.0)


func mark_arc() -> PackedVector2Array:
	return _disc(MARK_Y, Vector2.ZERO, HALF_WIDTH - 5.0, PI, 0.0)


func mark_thick() -> float:
	return 2.0 * PRESSURE_WINDOW * tolerance_scale * (MARK_Y - LOOSE_Y)


## The arrows over the handle go up and down.
func hint_pulse() -> float:
	return 0.0 if Art.is_calm else 6.0 * sin(_clock * 4.0)


func _draw_level(on: CanvasItem) -> void:
	var at := bubble_at()
	var is_level := tilt.length() <= LEVEL_WINDOW * tolerance_scale
	# The ring is always in front.
	Art.shadow(on, at + Vector2(7, 9), Vector2(43, 43), 0.5)
	on.draw_circle(at, BUBBLE_RADIUS, Art.TEAL.darkened(0.45), true, -1.0, true)
	on.draw_circle(at, BUBBLE_RADIUS - 3.0, BUBBLE, true, -1.0, true)
	on.draw_arc(at, BUBBLE_RADIUS - 8.0, -0.25, 1.85, 20, Color(0.80, 0.81, 0.58), 5.0, true)
	Art.ellipse(on, at + Vector2(-10, -11), Vector2(8, 6), Color.WHITE)
	on.draw_arc(Vector2.ZERO, ring_radius(), 0.0, TAU, 64, Art.GOOD.darkened(0.25) if is_level else Art.INK, 9.0 if is_level else 5.0, true)


## Where the lumps sit: one for each clump (5 at most), in the front of the bed on the side of the push.
func lumps() -> PackedVector2Array:
	var points := PackedVector2Array()
	for i in mini(_clumps, 5):
		var across := signf(push.x) * (0.84 - 0.16 * (i % 4))
		var down := 34.0 + 30.0 * (i % 3)
		points.append(Vector2(across * HALF_WIDTH, lerpf(_bed_y(), BOTTOM_Y, down / (BOTTOM_Y - LOOSE_Y)) + sqrt(1.0 - across * across) * DEPTH))
	return points


## A tilted disc seen from a little above: its points from `from` to `to` (radians, PI / 2 is the front).
func _disc(y: float, slope: Vector2, half_width: float, from := 0.0, to := TAU) -> PackedVector2Array:
	var points := PackedVector2Array()
	for i in ARC + 1:
		var way := Vector2.from_angle(lerpf(from, to, float(i) / ARC))
		points.append(Vector2(way.x * half_width, y + way.y * DEPTH - slope.x * way.x * EDGE_PER_DEGREE - slope.y * way.y * FRONT_PER_DEGREE))
	return points


## A point on the front of the bed. `angle` is the place on the disc (PI / 2 is the front), and
## `up` goes from the bottom (0) to the surface (1).
func _on_bed(angle: float, up: float) -> Vector2:
	var way := Vector2.from_angle(angle)
	var high := _bed_y() + way.y * DEPTH - bed_tilt.x * way.x * EDGE_PER_DEGREE - bed_tilt.y * way.y * FRONT_PER_DEGREE
	return Vector2(way.x * HALF_WIDTH, lerpf(BOTTOM_Y + way.y * DEPTH, high, up))


## The surface between two lines with the same number of points. `grains` gives each point its place
## in the shader. (A polygon cuts itself into long triangles, which pull the grains and the light.)
func _strip(on: CanvasItem, top: PackedVector2Array, bottom: PackedVector2Array, tones: PackedColorArray, grains := PackedVector2Array()) -> void:
	var corners := PackedInt32Array()
	for i in top.size() - 1:
		corners.append_array([i, i + 1, i + top.size(), i + 1, i + 1 + top.size(), i + top.size()])
	RenderingServer.canvas_item_add_triangle_array(on.get_canvas_item(), corners, top + bottom, tones + tones, grains)


func _draw_bed(on: CanvasItem) -> void:
	var color := LOOSE.lerp(PRESSED, minf(pressure, 1.0))
	var top := PackedVector2Array()
	var bottom := PackedVector2Array()
	var tones := PackedColorArray()
	for i in ARC + 1:
		var angle := PI * (1.0 - float(i) / ARC)
		top.append(_on_bed(angle, 1.0))
		bottom.append(_on_bed(angle, 0.0))
		# A soft light from the left, much weaker than the colour of the dense side.
		tones.append(color.lightened(0.05).darkened(0.12 * i / ARC))
	# The grains move closer together as the bed gets thinner.
	_strip(on, top, bottom, tones, _grains(top, 1.0) + _grains(bottom, 0.0))
	var surface := _disc(_bed_y(), bed_tilt, HALF_WIDTH, 0.0, TAU * ARC / (ARC + 1.0))
	on.draw_polygon(surface, [color.lightened(0.12)], surface)
	# Loose grounds are bumpy, a pressed bed is smooth. (No bumps at the sides: the outline
	# would cross itself there and could not be drawn.)
	for i in surface.size():
		surface[i].y -= absf(sin(i * 2.7) * sin(TAU * i / (ARC + 1.0))) * 11.0 * maxf(1.0 - pressure * 1.5, 0.0)
	on.draw_polygon(surface, [color.lightened(0.12)], surface)
	_draw_dense_side(on)


func _grains(points: PackedVector2Array, up: float) -> PackedVector2Array:
	var places := PackedVector2Array()
	for point in points:
		places.append(Vector2(point.x, up * 200.0))
	return places


## The dense side holds the tamper up: look here to know the push before it starts. It is packed in
## dark layers with a ragged end, so that it does not look like a shadow.
func _draw_dense_side(on: CanvasItem) -> void:
	const STEPS := 14
	var tones := PackedColorArray()
	tones.resize(STEPS)
	tones.fill(DENSE)
	for layer in LAYERS:
		# From the wall to the ragged end, about PI / 3 further on the disc.
		var reach := PI / 3.0 + 0.07 * sin(layer * 2.4 + 1.0)
		var top := PackedVector2Array()
		var bottom := PackedVector2Array()
		for k in STEPS:
			var t := k / (STEPS - 1.0)
			var angle := reach * t if push.x > 0.0 else PI - reach * t
			var thin := 0.5 * pow(smoothstep(0.86, 1.0, t), 2.0)
			top.append(_on_bed(angle, (layer + lerpf(0.96, 0.5, thin)) / LAYERS + 0.006 * sin(k * 2.1 + layer)))
			bottom.append(_on_bed(angle, (layer + lerpf(0.04, 0.5, thin)) / LAYERS + 0.006 * sin(k * 1.7 + layer)))
		_strip(on, top, bottom, tones, _grains(top, (layer + 0.96) / LAYERS) + _grains(bottom, (layer + 0.04) / LAYERS))


## The clumps that are left.
func _draw_lumps(on: CanvasItem) -> void:
	var points := lumps()
	for i in points.size():
		on.draw_texture_rect(_dot, Rect2(points[i], Vector2.ZERO).grow(LUMP_RADIUS * LUMP_SPAN), false, Color(fposmod(i * 0.137 + 0.05, 1.0), 1, 1))


## Polished steel at `x`, from -1 (left) to 1, as `tube` of the painter.
static func _steel(x: float) -> Color:
	var light := clampf(0.86 - 0.95 * absf(x + 0.42) + 0.22 * smoothstep(0.75, 1.0, x), 0.0, 1.0)
	var dark := Art.STEEL * Color(0.52, 0.49, 0.50)
	return dark.lerp(Art.STEEL, light * 2.0) if light < 0.5 else Art.STEEL.lerp(Color(0.98, 0.95, 0.88), light * 2.0 - 1.0)


func _draw_foot(on: CanvasItem) -> void:
	var half := HALF_WIDTH - 5.0
	var y := _bed_y()
	var edge := _disc(y - FOOT_HEIGHT, tilt, half, PI, 0.0)
	var metal := PackedColorArray()
	for point in edge:
		metal.append(_steel(point.x / half))
	_strip(on, edge, _disc(y, tilt, half, PI, 0.0), metal)
	on.draw_polyline(_disc(y - FOOT_HEIGHT + 9.0, tilt, half, PI, 0.0), Color(Art.PLUM, 0.35), 2.5, true)
	var top := _disc(y - FOOT_HEIGHT, tilt, half, 0.0, TAU * ARC / (ARC + 1.0))
	var tones := PackedColorArray()
	for point in top:
		tones.append(Color(0.96, 0.925, 0.85).lerp(Art.STEEL, clampf(0.5 + 0.5 * point.x / half, 0.0, 1.0)))
	on.draw_polygon(top, tones)
	on.draw_polyline(top, Color(0.80, 0.765, 0.715), 2.0, true)
	on.draw_polyline(edge, Art.MILK, 2.5, true)
	# The neck. The handle is a picture.
	on.draw_set_transform(Vector2(0, y - FOOT_HEIGHT), -atan(tilt.x * EDGE_PER_DEGREE / HALF_WIDTH))
	Art.shadow(on, Vector2(14, 3), Vector2(52, 15), 0.7)
	var neck := PackedVector2Array()
	var foot := PackedVector2Array()
	var shine := PackedColorArray()
	for i in 13:
		var x := lerpf(-19.0, 19.0, i / 12.0)
		neck.append(Vector2(x, -58))
		foot.append(Vector2(x, 5.0 * sqrt(maxf(1.0 - x * x / 361.0, 0.0))))
		shine.append(_steel(x / 19.0))
	_strip(on, neck, foot, shine)
	for side: float in [-19.0, 19.0]:
		on.draw_line(Vector2(side, -58), Vector2(side, 0), _steel(side / 19.0), 1.5, true)
	on.draw_set_transform(Vector2.ZERO)


func _draw_marks(on: CanvasItem) -> void:
	# The dark lower edge of the tamper must sit on the mark. So the edge is drawn after the mark.
	var arc := mark_arc()
	var mark_y := arc[0].y
	on.draw_polyline(arc, Art.BERRY, mark_thick() + 5.0, true)
	on.draw_polyline(arc, Art.PAPER, mark_thick(), true)
	on.draw_polyline(edge_arc(), Art.INK, 5.0, true)
	for side: float in [-1.0, 1.0] if not assist else []:
		var tip := Vector2(side * (HALF_WIDTH + 10.0), mark_y)
		for grow: Array in [[5.0, Art.PAPER], [0.0, Art.BERRY]]:
			var more: float = grow[0]
			Art.fill(on, [tip - Vector2(side * more, 0), tip + Vector2(side * (30.0 + more), -17.0 - more), tip + Vector2(side * (30.0 + more), 17.0 + more)], grow[1] as Color)
	if not assist:
		Art.tag(on, Vector2(HALF_WIDTH + 94.0, mark_y), Vector2(46, 25))
		on.draw_string(get_theme_default_font(), Vector2(HALF_WIDTH + 48.0, mark_y + 9.0), "Mark", HORIZONTAL_ALIGNMENT_CENTER, 92, 26, Art.BERRY)
	for crumb in _crumbs:
		on.draw_circle(crumb.at, 3.6, Color(CRUMB, clampf((1.6 - crumb.age) * 3.0, 0.0, 1.0)))
	if pressure == 0.0 and not assist:
		for i in 2:
			var tip := Vector2(92, _bed_y() - FOOT_HEIGHT - 104.0 - i * 24.0 + hint_pulse())
			for x: float in [-22.0, 22.0]:
				Art.stroke(on, tip + Vector2(x, -18), tip, 7.0, Art.INK)
