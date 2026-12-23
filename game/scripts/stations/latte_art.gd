class_name LatteArtStation
extends Station
## The latte art step: pour steamed milk with one finger, and draw with it.
##
## The finger holds the jug, beside the stream, so it does not hide the art. First the cup must
## fill, then the foam stays on top (PourRules). A still jug makes a circle, a wiggle makes leaves,
## a fast push cuts through. PourSurface moves the milk on the GPU, PourPattern reads the result.
##
## A new player presses the "1" of the guide and does not know that the finger holds the jug. So
## the "1" is a ring where the finger goes, on the jug that waits over the start. A press near the
## ring, or on the start itself, puts the milk exactly on the start. Then it follows the finger.
##
## Params: art ("" = free pour, "heart", "tulip", "rosetta"), milk, seed (the crema), and
## left_handed, which mirrors the finger and the buttons.
##
## Positions are in stage coordinates, a 1280x720 area in the centre of the screen, or in cup
## units (PourRules).

const STAGE_SIZE := Vector2(1280, 720)
const CENTRE := Vector2(640, 392)
## Radius of the surface of a full cup.
const CUP := 240.0
## Radius of the surface in an almost empty cup, as a part of CUP.
const LOW_LEVEL := 0.86
## From the stream to the finger that holds the jug. The finger stays more than 40 units away from
## the edge of the screen, where a phone has its own gestures.
const GRIP := Vector2(105, -105)
## With the guide on, a press this near to the ring or to the start pours exactly on the start.
const SNAP := 70.0
## Without the guide, a press this near to the dot in the cup is a press on it. It is smaller,
## because the finger of a jug that is held at the side can come here too.
const DOT := 40.0
## The stream stays this near to the middle, in cup units.
const REACH := 0.9
## A press farther out than this holds the jug beside the cup.
const OVER_CUP := 1.05
## Frames from the release to the finished picture of the surface.
const PICTURE_FRAMES := 2
const MAX_DELTA := 0.1

const INSTRUCTIONS: Dictionary[String, String] = {
	"": "Free pour: hold for a circle, wiggle for leaves. Pull back, then push forward fast.",
	"heart": "Heart: hold still for a big circle. Pull back, then push forward fast.",
	"tulip": "Tulip: pour three spots, each behind the last. Pull back, then push forward fast.",
	"rosetta": "Rosetta: wiggle and move back slowly. Pull back, then push forward fast.",
}
const TECHNIQUES: Dictionary[String, String] = {
	"": "Now the foam stays on top.",
	"heart": "Now the foam stays on top: hold still.",
	"tulip": "Now the foam stays on top: hold, lift, and start again behind it.",
	"rosetta": "Now the foam stays on top: wiggle from side to side.",
}

const CUT_NOW := "Now push forward fast, to the front edge."

## What to do next, for each PourPattern.fault() that this pour can still repair.
const NEXT: Dictionary[StringName, String] = {
	&"little": "There is little white yet. Hold the jug still for longer.",
	&"next_spot": "Good. Now start again behind the last spot.",
	&"more_leaves": "Good. Go on from there: wiggle and move back slowly.",
	&"no_cut": "Almost! Pull back behind the white, then push forward fast to cut.",
	&"short_cut": "The cut stopped too early. Push forward again, fast, from the back to the front edge.",
}
## What went wrong and what to change in a new pour, for each PourPattern.fault() after a cut.
const CAUSES: Dictionary[StringName, Array] = {
	&"thin": ["There is little white.", "pour for longer before the cut"],
	&"off_centre": ["The art is far from the middle.", "begin at the ring"],
	&"one_layer": ["There is only one spot.", "lift your finger between the spots"],
	&"few_spots": ["The two spots flowed together.", "pour three spots"],
	&"short_spots": ["Some spots are too small.", "hold each spot a little longer"],
	&"no_wiggle": ["There are no leaves.", "wiggle from side to side"],
	&"few_leaves": ["There are too few leaves.", "wiggle faster, and for longer"],
	&"slow_wiggle": ["The wiggle was too slow.", "wiggle faster from side to side"],
	&"short_cut": ["The cut stopped too early.", "cut to the front edge"],
	&"slow_cut": ["The slow cut left white behind it.", "push forward faster"],
	&"no_pull_back": ["The cut began inside the white.", "pull back behind it first"],
	&"wrong_way": ["The art grew to the front.", "move only back before you cut"],
	&"crooked": ["The art leans to one side.", "stay on the middle line"],
	&"too_much": ["The white fills the cup.", "cut earlier"],
	&"no_lines": ["The layers flowed together.", "move back a little more"],
	&"wiggled": ["There are leaves, not spots.", "hold still on each spot"],
	&"drop": ["White fell in the dent.", "push forward right after you pull back"],
	&"layers": ["There are lines in the white.", "hold the jug still on one place"],
	&"scribble": ["The pen mixed the art.", "use only a few strokes of the pen"],
}

const RESTART := "%s Start a new pour, it is free: %s."
const WRONG := "That looks like a %s. For a %s, pour again: %s."

const DAIRY_FOAM := Color(1.0, 0.965, 0.89)
const PLANT_FOAM := Color(0.965, 0.91, 0.81)
## The fill in the bar: coffee with milk, and its crema.
const FILL_COLOR := Color(0.62, 0.38, 0.19)
const FILL_TOP := Color(0.86, 0.62, 0.33)
## The open part of the bar beside the cup.
const BAR := Vector2(28, 300)
## The round body of the jug in its picture.
const JUG_RADIUS := 80.0
const STREAM_EDGE := Color(0.72, 0.53, 0.36)
## The baked pictures (tools/paint/under_latte_art.gdshader) and their places, for a right hand: the jug
## around the middle of its body, the pen from its tip, the hand from the tip of its finger, the board
## around the middle of the bar.
const PICTURES: Dictionary[StringName, Rect2] = {
	&"latte_art_jug": Rect2(-104, -104, 208, 208), &"latte_art_pen": Rect2(-14, -130, 144, 144),
	&"latte_art_hand": Rect2(-22, -18, 130, 160), &"latte_art_bar": Rect2(-36, -176, 78, 358),
}

var _art := ""
var _seed := 0
## 1 for a right hand, -1 for a left hand.
var _side := 1.0
var _foam := DAIRY_FOAM
var _rules := PourRules.new()
var _is_pen := false
var _is_guide_on := false
var _is_down := false
## False while the jug is still beside the cup.
var _is_over_cup := false
## In cup units, without the limit of REACH.
var _target := Vector2.ZERO
## From the stream to the finger in this press.
var _hold := GRIP
## True for a press on the last stop of the guide: the jug stays up and lays no white.
var _is_cut := false
## Counts down to the reading of the surface, which waits for the GPU.
var _picture_in := 0
## What the last release showed, and the one before it.
var _seen: PourPattern
var _seen_before: PourPattern
## An answer to a button. The next press takes it away.
var _notice := ""
## True after the first "Done" on a cup without art.
var _is_asked := false
## The buttons that a finger went down on. True when milk was poured since then: a thumb that
## rests on "New pour" must not delete the art when it lifts.
var _held: Dictionary[Button, bool] = {}
var _clock := 0.0
## Where the buttons are for a right hand.
var _button_x: Dictionary[Button, float] = {}
## The pictures of PICTURES for the hand that plays. One that is missing is null and draws nothing.
var pictures: Dictionary[StringName, Texture2D] = {}
var _bar_box := StyleBoxFlat.new()

@onready var _surface: PourSurface = %Surface
@onready var _stage: Control = %Stage
@onready var _table: Control = %Table
@onready var _cup: ColorRect = %Cup
@onready var _guide_layer: Control = %GuideLayer
@onready var _hand: Control = %Hand
@onready var _instruction: Label = %Instruction
@onready var _message: Label = %Message
@onready var _new_pour: Button = %NewPour
@onready var _pen: Button = %Pen
@onready var _guide: Button = %Guide
@onready var _done: Button = %Done


func _ready() -> void:
	Art.backdrop(self, &"latte_art")
	(_cup.material as ShaderMaterial).set_shader_parameter("brush", Art.picture(&"brush"))
	_bar_box.bg_color = FILL_COLOR
	_bar_box.set_corner_radius_all(6)
	# The guide has nothing to show before begin().
	_guide_layer.hide()
	_table.draw.connect(_draw_table)
	_guide_layer.draw.connect(func() -> void: PourGuide.draw(_guide_layer, _art, _place, -1.0 if _is_down else _clock, _stop()))
	_hand.draw.connect(_draw_hand)
	_connect(_new_pour, _start_pour)
	_connect(_pen, _on_pen)
	_connect(_guide, func() -> void: _is_guide_on = not _is_guide_on)
	_connect(_done, _on_done)
	for button: Button in [_new_pour, _pen, _guide, _done]:
		_button_x[button] = button.position.x


func _station_begin(params: Dictionary) -> void:
	_art = params.get("art", "")
	if _art not in INSTRUCTIONS:
		push_error("latte_art: unknown pattern '%s'" % _art)
		_art = ""
	_seed = params.get("seed", 0)
	_side = -1.0 if params.get("left_handed", false) else 1.0
	var milk := params.get("milk") as Milk
	_foam = DAIRY_FOAM if milk == null or milk.dairy else PLANT_FOAM
	for id in PICTURES:
		var is_shared := id == &"latte_art_bar" or _side > 0.0
		pictures[id] = Art.picture(id if is_shared else StringName(id + "_left"))
	_is_guide_on = _art != ""
	_is_down = false
	_held.clear()
	for button in _button_x:
		button.visible = not assist
		button.position.x = _button_x[button] if _side > 0.0 else STAGE_SIZE.x - _button_x[button] - button.size.x
	_guide.visible = not assist and _art != ""
	_instruction.text = INSTRUCTIONS[_art]
	_instruction.visible = not assist
	_message.visible = not assist
	_start_pour()


func _station_input(event: InputEvent) -> void:
	var touch := event as InputEventScreenTouch
	if touch != null and not touch.pressed:
		_is_down = false
		_rules.release()
		_picture_in = PICTURE_FRAMES
		return
	var finger := event.get("position") as Vector2 - _stage.position - CENTRE
	if touch != null:
		_hold_at(finger)
		_is_down = true
		_is_over_cup = false
		_seen_before = _seen
		_seen = null
		_picture_in = 0
		_notice = ""
		_is_asked = false
		for button in _held:
			_held[button] = true
	_target = (finger - _hold) / CUP


func _station_advance(delta: float) -> void:
	_clock += delta
	if _is_down and delta > 0.0:
		_move_hand(minf(delta, MAX_DELTA))
	elif _picture_in > 0:
		_picture_in -= 1
		if _picture_in == 0:
			_seen = PourPattern.read(_surface.mask(), _rules.record, _art, tolerance_scale)
	_refresh()


## A full cup sounds a little higher.
func loops() -> Dictionary[StringName, Vector2]:
	if not _is_down or not _is_over_cup or _is_pen or _rules.is_full():
		return {}
	return {&"milk_pour": Vector2(1.0, lerpf(0.92, 1.1, _rules.fill))}


## The saucer is on the left of it.
func _assist_place() -> Rect2:
	return Rect2(360, 224, 240, 100)


func _assist_values() -> Dictionary:
	return {"pattern": _art, "match": ASSIST_QUALITY, "fault": &""}


## Where the finger must be, so that the milk lands at `at` (cup units). Station coordinates.
func finger_for(at: Vector2) -> Vector2:
	return _stage.position + CENTRE + at * CUP + _grip()


## 0 to 1.
func fill() -> float:
	return _rules.fill


func is_guide_on() -> bool:
	return _is_guide_on


func foam_color() -> Color:
	return _foam


## The line that tells the player what happens now, and what to do next.
func message() -> String:
	if _notice != "":
		return _notice
	if _is_pen:
		return _pen_message()
	if _rules.floats() < 0.5:
		if _rules.fill == PourRules.FILL_START:
			return "Hold the jug to pour. First fill the bar beside the cup to its black mark."
		return "The cup is still low: the milk sinks. Pour to the black mark, then the foam stays on top."
	if _is_down and _is_cut:
		return CUT_NOW
	if _is_down or _seen == null:
		return "The cup is full. Lift your finger." if _rules.is_full() else TECHNIQUES[_art]
	if _seen.pattern != "" and _art in ["", _seen.pattern]:
		return "That looks like a %s. Lovely!" % _seen.pattern
	var fault := _seen.fault(_art)
	if fault == &"next_spot" and _rules.is_full():
		fault = &"no_cut"
	if _seen.pattern != "" and CAUSES.has(fault):
		return WRONG % [_seen.pattern, _art, CAUSES[fault][1]]
	if _art == "" and fault != &"little":
		return "A shape of your own! Serve it, use the pen, or start a new pour: it is free."
	return NEXT[fault] if NEXT.has(fault) else RESTART % CAUSES[fault]


func _pen_message() -> String:
	if _seen == null or _seen_before == null:
		return "Drag the pen to pull the colours."
	if _seen.pattern == "":
		if _seen_before.pattern == "":
			return "The pen changed the shape. It has no name yet."
		return "The pen broke the %s. A new pour is free." % _seen_before.pattern
	var change := _seen.quality - _seen_before.quality
	if change > 0.02:
		return "Nice! The pen made the %s clearer." % _seen.pattern
	if change < -0.02:
		return "Still a %s, but the pen made it less clear." % _seen.pattern
	return "Still a %s." % _seen.pattern


func _grip() -> Vector2:
	return Vector2(GRIP.x * _side, GRIP.y)


## Where the jug waits for the next press, in cup units. INF when nothing waits.
func _stop() -> Vector2:
	if _is_down or _is_pen or (_seen != null and _seen.pattern != ""):
		return Vector2.INF
	return PourGuide.next_stop(_art, _rules.record)


## The middle of the ring for a stop, in stage coordinates. It is where the finger holds the jug. Only a
## stop near the back edge of the cup has it lower, so that it never covers the lines of text.
func ring_at(stop: Vector2) -> Vector2:
	var at := CENTRE + stop * CUP + _grip()
	return Vector2(at.x, maxf(at.y, _message.get_rect().end.y + PourGuide.RING))


## Sets the hold for a press at `finger` (from the centre of the cup). With the guide on, a press
## near the stop or its ring pours exactly on the stop. Without it, the dot of the stop still invites
## a press: then the milk lands under the finger, for the whole pour.
func _hold_at(finger: Vector2) -> void:
	var stop := _stop()
	var dot := stop * CUP
	_is_cut = false
	var places: Array[Vector2] = [dot, dot + _grip(), ring_at(stop) - CENTRE]
	if stop.is_finite() and _is_guide_on and places.any(func(place: Vector2) -> bool: return finger.distance_to(place) < SNAP):
		_hold = finger - dot
		_is_cut = stop == PourGuide.last_stop(_art)
	elif stop.is_finite() and not _is_guide_on and finger.distance_to(dot) < DOT:
		_hold = Vector2.ZERO
	elif _hold != Vector2.ZERO or _rules.record.layers == 0:
		_hold = _grip()


## A second finger can hold a button while the first one pours.
func _connect(button: Button, action: Callable) -> void:
	button.button_down.connect(func() -> void: _held[button] = _is_down)
	button.pressed.connect(func() -> void:
		var is_void: bool = _held.get(button, false)
		_held.erase(button)
		if _running and not _is_down and not is_void:
			_notice = ""
			action.call()
			_refresh())


func _start_pour() -> void:
	_rules = PourRules.new()
	_is_pen = false
	_hold = _grip()
	_seen = null
	_seen_before = null
	_notice = ""
	_is_asked = false
	_picture_in = 0
	_clock = 0.0
	_surface.reset(_seed)
	_refresh()


func _move_hand(delta: float) -> void:
	var at := _target.limit_length(REACH)
	if not _is_over_cup:
		if _target.length() > OVER_CUP:
			_rules.at = _target
			return
		_is_over_cup = true
		_rules.press(at, _is_cut)
		feedback.emit(&"pen_down" if _is_pen else &"milk_pour")
	_surface.apply(_rules.etch(at, delta) if _is_pen else _rules.pour(at, delta))


func _on_pen() -> void:
	if _rules.record.layers == 0:
		_notice = "Pour some white first. The pen draws in the foam."
		return
	_is_pen = not _is_pen


func _on_done() -> void:
	if _rules.record.layers == 0 and not _is_asked:
		_is_asked = true
		_notice = "There is no art yet. Press Done again to serve it plain."
		return
	var read := PourPattern.read(_surface.mask(), _rules.record, _art, tolerance_scale)
	var fault := read.fault(_art) if read.pattern == "" else &""
	_finish(read.quality, {"pattern": read.pattern, "match": read.likeness, "fault": fault})


func _refresh() -> void:
	_message.text = message()
	_pen.text = "Use the jug" if _is_pen else "Use the pen"
	_guide.text = "Hide guide" if _is_guide_on else "Show guide"
	for button in _button_x:
		button.accessibility_name = button.text
	var cup := _cup.material as ShaderMaterial
	cup.set_shader_parameter("surface", _surface.texture())
	cup.set_shader_parameter("foam_color", _foam)
	cup.set_shader_parameter("level", _level())
	cup.set_shader_parameter("milky", inverse_lerp(PourRules.FILL_START, 1.0, _rules.fill))
	# A finished pattern is shown without the guide.
	_guide_layer.visible = _is_guide_on and not assist and not _is_pen and (_seen == null or _seen.pattern == "")
	_guide_layer.modulate.a = 0.5 if _is_down else 1.0
	_guide_layer.queue_redraw()
	_table.queue_redraw()
	_hand.queue_redraw()


## The surface gets wider when the cup fills.
func _level() -> float:
	return lerpf(LOW_LEVEL, 1.0, inverse_lerp(PourRules.FILL_START, 1.0, _rules.fill))


func _place(at: Vector2) -> Vector2:
	return CENTRE + at * CUP * _level()


# --- The picture. The counter and the cup are baked, the drink is pour_view.gdshader. ---

## The open part of the fill bar, on the other side of the cup than the finger.
func bar() -> Rect2:
	return Rect2(CENTRE + Vector2(-_side * (CUP * 1.22 + 44) - BAR.x / 2.0, -BAR.y / 2.0), BAR)


## Where the bar shows a fill of `part`, 0 to 1.
func bar_y(part: float) -> float:
	return bar().end.y - BAR.y * part


## From here the foam stays on top.
func foam_mark_y() -> float:
	return bar_y(PourRules.FLOAT_FILL.y)


## The mark swells until the foam stays on top.
func mark_swell() -> float:
	return 6.0 + 6.0 * (0.5 if Art.is_calm else absf(sin(_clock * 3.0))) * (1.0 - _rules.floats())


func _picture(on: CanvasItem, id: StringName, at: Vector2, grow := 1.0) -> void:
	if pictures.get(id) == null:
		return
	var area := PICTURES[id]
	if _side < 0.0 and id != &"latte_art_bar":
		area.position.x = -area.end.x
	on.draw_texture_rect(pictures[id], Rect2(at + area.position * grow, area.size * grow), false)


## Shows the fill, and the line from which the foam stays on top.
func _draw_table() -> void:
	var open := bar()
	_picture(_table, &"latte_art_bar", open.get_center())
	var level := bar_y(_rules.fill)
	_table.draw_style_box(_bar_box, Rect2(open.position.x, level, open.size.x, open.end.y - level))
	_table.draw_rect(Rect2(open.position.x, level, open.size.x, 7), FILL_TOP)
	_table.draw_rect(Rect2(open.position.x + 5, level + 12, 4, maxf(0.0, open.end.y - level - 22)), Color(FILL_TOP, 0.6))
	var line := foam_mark_y()
	var swell := mark_swell()
	var from := Vector2(open.position.x - 12, line)
	var to := Vector2(open.end.x + 12, line)
	Art.stroke(_table, from, to, swell + 5.0, Art.PAPER)
	Art.stroke(_table, from, to, swell, Art.INK)


func _draw_hand() -> void:
	if assist:
		return
	if _is_pen:
		_draw_pen()
	else:
		_draw_jug()
	var stop := _stop()
	if stop.is_finite():
		var tip := PourGuide.draw_ring(_hand, _place(stop), _rules.record.layers == 0, ring_at(stop), PourGuide.stop_name(_art, stop), _side, _clock)
		_picture(_hand, &"latte_art_hand", tip)


## The tip of the jug or the pen. The jug waits over the start of the first pour. Later it waits
## beside the cup, so that it does not hide the art.
func _tip() -> Vector2:
	if _is_down:
		return _place(_rules.at)
	if _rules.record.layers == 0 and _stop().is_finite():
		return _place(_stop())
	return CENTRE + Vector2(_side * CUP * 1.36, 10)


func _draw_pen() -> void:
	var tip := _tip()
	for i in 6:
		Art.shadow(_hand, tip + _grip() * 0.18 * (i + 1.0) + Vector2(7, 10), Vector2(17, 15), 0.30)
	_picture(_hand, &"latte_art_pen", tip)


## A low cup or a fast move means a high jug: a longer stream, a farther shadow, a larger jug.
func _high() -> float:
	return maxf(_rules.lift, 1.0 - _rules.floats()) if _is_down else 0.0


func _spout() -> Vector2:
	return _tip() + Vector2(8 * _side, -14) + Vector2(10 * _side, -26) * _high()


## From the spout to the middle of the jug. At the back edge of the cup the jug turns around its spout, so
## that it does not cover the words.
func jug_arm() -> Vector2:
	var arm := 100.0 * (1.0 + 0.1 * _high())
	var under_text := _message.get_rect().end.y + JUG_RADIUS * (1.0 + 0.1 * _high()) - _spout().y
	var down := maxf(arm * _grip().normalized().y, minf(under_text, arm))
	return Vector2(_side * sqrt(arm * arm - down * down), down)


func _draw_jug() -> void:
	var tip := _tip()
	var high := _high()
	var grow := 1.0 + 0.1 * high
	var spout := _spout()
	var body := spout + jug_arm()
	Art.shadow(_hand, body + Vector2(26, 44) * (0.5 + high), Vector2.ONE * 92.0 * grow, lerpf(0.75, 0.45, high))
	if _rules.flow > 0.0:
		var width := lerpf(13.0, 7.0, high) * _rules.flow
		# The darker edge shows the stream on white foam.
		_hand.draw_line(spout, tip, STREAM_EDGE, width + 4.0, true)
		_hand.draw_circle(tip, width * 0.62 + 2.5, STREAM_EDGE, true, -1.0, true)
		_hand.draw_line(spout, tip, _foam, width, true)
		_hand.draw_circle(tip, width * 0.62, _foam.lightened(0.3), true, -1.0, true)
	_hand.draw_set_transform(body, _grip().angle_to(jug_arm()))
	_picture(_hand, &"latte_art_jug", Vector2.ZERO, grow)
	_hand.draw_set_transform(Vector2.ZERO)
