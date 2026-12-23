class_name ExtractStation
extends Station
## Pull the shot: start it, read three clues, and stop it at the yield mark.
##
## The scale settles only after the stop, so the player reads the glass (the crema hides the exact
## level, which is in the middle of it), the stream (golden, then blond) and the seconds. A shot
## that is a little fast or slow can be saved: stop a little later or earlier, in the good time.
##
## The grind setting and the dose come from `cup`, so an earlier mistake shows here: too coarse
## gushes pale and fast, too fine drips dark and slow. Nothing is random, `seed` has no effect.
##
## Time is compressed: a 27.5 s shot reaches the mark in REAL_SECONDS. A very fast or very slow
## shot stays between REAL_SECONDS_MIN and REAL_SECONDS_MAX, and only its clock runs differently.
## A shot that nobody stops ends at OVERFLOW times the yield. That is at most 23 real seconds.
##
## One button does all: Start, Stop, Continue. After each press it waits a moment, so a double
## tap cannot skip a part.

enum Phase { READY, POURING, DONE }
## How the water runs through the coffee. The words, the shape and the colour of the stream all
## come from this one value, see _flow_of.
enum Flow { GUSH, FAST, EVEN, SLOW, DRIP }
## The loop of each stream, how much of it and how high (see loops()).
const STREAM_SOUNDS: Dictionary[Flow, Array] = {
	Flow.GUSH: [&"stream_gush", 1.0, 0.95], Flow.FAST: [&"stream_gush", 0.75, 1.1], Flow.EVEN: [&"stream_even", 1.0, 1.0],
	Flow.SLOW: [&"stream_thin", 1.0, 1.2], Flow.DRIP: [&"stream_thin", 0.85, 0.85],
}

## Wide enough for a player who reads the middle of the crema as the level, as the text says, and
## presses 0.4 s late. Not wider: with a good grind this is also the end of the 25 to 30 s.
const YIELD_WINDOW_G := 3.8
const GOOD_SECONDS := (Extraction.SECONDS_MIN + Extraction.SECONDS_MAX) / 2.0
const REAL_SECONDS := 8.0
const REAL_SECONDS_MIN := 4.0
const REAL_SECONDS_MAX := 16.0
## The part of the shot before the first drops.
const FIRST_DROPS := 0.15
const OVERFLOW := 1.5
const READ_SECONDS := 0.8
## A browser tab that was hidden can send one very long frame. It must not spill the shot.
const FRAME_MAX := 0.1
## One click of the grinder changes the shot time by this factor (Extraction.shot_seconds).
const CLICK := 1.15
## From the ideal time to this many clicks away, a shot is only "a little" fast or slow.
const LITTLE_CLICKS := 1.5

const FLOW_TEXT: Dictionary[Flow, String] = {
	Flow.GUSH: "It gushes, pale and fast.", Flow.FAST: "A little fast and pale. Watch the time.", Flow.EVEN: "A calm, even stream.",
	Flow.SLOW: "A little slow and dark. Watch the time.", Flow.DRIP: "It only drips, dark and slow.",
}
## Added to the tone of the stream: more is paler.
const FLOW_TONE: Dictionary[Flow, float] = {
	Flow.GUSH: 0.8, Flow.FAST: 0.35, Flow.EVEN: 0.0, Flow.SLOW: -0.35, Flow.DRIP: -0.8,
}
## Half the width of the stream. A DRIP shot has drops.
const FLOW_WIDTH: Dictionary[Flow, float] = {
	Flow.GUSH: 14.0, Flow.FAST: 9.5, Flow.EVEN: 6.0, Flow.SLOW: 3.0, Flow.DRIP: 0.0,
}
## The full thickness of the crema on the glass, in grams of level.
const FLOW_CREMA: Dictionary[Flow, float] = {
	Flow.GUSH: 2.4, Flow.FAST: 4.6, Flow.EVEN: 6.4, Flow.SLOW: 6.4, Flow.DRIP: 6.4,
}

const GLASS := Rect2(170, 336, 170, 214)
const SCALE_BODY := Rect2(85, 560, 340, 126)
## The colours of the stream on the paper card.
const STRIP := Rect2(560, 268, 650, 44)

## The stream from dark to blond.
const DARK := Color(0.28, 0.14, 0.07)
const GOLDEN := Color(0.8, 0.48, 0.15)
const BLOND := Color(0.96, 0.83, 0.55)
## Coffee that ran over: the colour of crema, so that it shows on the dark coffee in the glass.
const SPILL := Color(0.62, 0.35, 0.13)
const SPILL_LIGHT := Color(0.88, 0.63, 0.31)
## From the upper left corner of the glass: x of the middle, length, half the width. The longest two
## reach the tray.
const SPILL_RUNS: Array[Vector3] = [Vector3(6, 212, 5), Vector3(30, 66, 5), Vector3(51, 128, 6), Vector3(112, 48, 4.5), Vector3(139, 212, 5.5), Vector3(163, 96, 5)]

var flow := Flow.EVEN
var yield_g := 0.0
## Simulated seconds since the start.
var seconds := 0.0

var _phase := Phase.READY
var _target_g := 36.0
var _setting := 0
var _ideal := 0
var _dose_g := 0.0
var _recipe_dose_g := 0.0
## Simulated seconds for the full yield, and how long that takes on the screen.
var _shot_seconds := GOOD_SECONDS
var _real_seconds := REAL_SECONDS
var _progress := 0.0
var _clock := 0.0
var _wait := 0.0

## The live parts of the picture. The machine, the scale and the paper card are baked in
## game/art/extract.webp (tools/paint/under_extract.gdshader), at the places of GLASS and SCALE_BODY.
var _glass: ColorRect
var _steam: ColorRect
var _shapes: Control
var _words: Control

@onready var _stage: Control = %Stage
@onready var _instruction: Label = %Instruction
@onready var _shot: Label = %Shot
@onready var _time: Label = %Time
@onready var _weight: Label = %Weight
@onready var _message: Label = %Message
@onready var _action: Button = %Action


func _ready() -> void:
	_action.pressed.connect(_on_action)
	Art.backdrop(self, &"extract")
	_words = Art.layer(_stage, _draw_words, false)
	_stage.move_child(_words, 0)
	_shapes = Art.layer(_stage, _draw_shapes)
	_stage.move_child(_shapes, 0)
	_glass = Art.live(_stage, Rect2(110, 226, 290, 336), preload("res://shaders/glass.gdshader"))
	_steam = Art.live(_stage, Rect2(150, 178, 210, 200), preload("res://shaders/steam.gdshader"))
	# Tall, thin strands. With square clouds the steam was a white spot in the air.
	Art.set_value(_steam, &"tile", Vector2(2.0, 0.12))
	Art.set_value(_steam, &"gaps", Vector2(0.42, 0.74))


func is_pouring() -> bool:
	return _phase == Phase.POURING


## The machine, and the coffee: it is higher when the glass fills.
func loops() -> Dictionary[StringName, Vector2]:
	var heard: Dictionary[StringName, Vector2] = {}
	if is_pouring():
		heard[&"pump"] = Vector2(1.0, 1.0)
		if yield_g > 0.0:
			var sound: Array = STREAM_SOUNDS[flow]
			heard[sound[0]] = Vector2(sound[1] as float, (sound[2] as float) * (1.0 + 0.12 * yield_g / _target_g))
	return heard


## 0 is dark, 1 is golden, 2 is blond. The golden zone is 0.5 to 1.5. A shot that is good, or
## a little fast or slow, turns blond where the yield window ends.
func stream_tone() -> float:
	var part := yield_g / _target_g
	var blond := 1.0 + YIELD_WINDOW_G / _target_g
	var fade := smoothstep(blond - 0.2, blond + 0.2, part)
	var offset := FLOW_TONE[flow]
	if flow == Flow.FAST or flow == Flow.SLOW:
		offset *= maxf(0.0, 1.0 - 2.0 * fade)
	return clampf(smoothstep(0.1, 0.4, part) + fade + offset, 0.0, 2.0)


func _station_begin(params: Dictionary) -> void:
	var drink: Drink = params.get("drink")
	if drink == null:
		drink = Content.drink("latte")
	var bean: Bean = params.get("bean")
	if bean == null:
		bean = Content.bean("house")
	var cup: Cup = params.get("cup")
	_target_g = drink.targets.get("yield_g", 36.0)
	_recipe_dose_g = drink.targets["dose_g"]
	_ideal = bean.grind_espresso
	_setting = _measured(cup, &"grind", "setting", _ideal)
	_dose_g = _measured(cup, &"weigh", "dose_g", _recipe_dose_g)
	_shot_seconds = Extraction.shot_seconds(_setting, _ideal, _dose_g)
	flow = _flow_of(_shot_seconds)
	_real_seconds = clampf(_shot_seconds * REAL_SECONDS / GOOD_SECONDS, REAL_SECONDS_MIN, REAL_SECONDS_MAX)
	_phase = Phase.READY
	_progress = 0.0
	_clock = 0.0
	_wait = 0.0
	yield_g = 0.0
	seconds = 0.0

	_instruction.text = "The espresso machine is ready." if assist else "Stop with the middle of the crema at the %d g mark, while the stream is golden." % roundi(_target_g)
	_shot.text = "Grind %d, %.1f g of coffee" % [_setting, _dose_g]
	_message.text = "" if assist else "The crema is the golden foam on top. The scale settles after the stop: read the glass, the stream and the time."
	_time.text = "0 s"
	_weight.text = "0.0 g"
	_action.visible = not assist
	_action.disabled = false
	_action.text = "Start the shot"
	if not assist:
		_action.grab_focus()
	queue_redraw()


func _measured(cup: Cup, step: StringName, key: String, fallback: Variant) -> Variant:
	var result := cup.result(step) if cup != null else null
	return result.values.get(key, fallback) if result != null else fallback


func _on_action() -> void:
	if _action.disabled:
		return
	match _phase:
		Phase.READY:
			_phase = Phase.POURING
			_action.text = "Stop the shot"
			_weight.text = "-- g"
			_action.disabled = true
			_message.text = "The water goes into the coffee ..."
			feedback.emit(&"shot_start")
		Phase.POURING:
			_stop()
		Phase.DONE:
			_finish(window_score(yield_g - _target_g, YIELD_WINDOW_G), {"seconds": seconds, "yield_g": yield_g})


func _stop() -> void:
	_phase = Phase.DONE
	_wait = READ_SECONDS
	_action.text = "Continue"
	_action.disabled = true
	_message.text = _cause()
	feedback.emit(&"shot_stop")
	queue_redraw()


func _station_advance(delta: float) -> void:
	delta = minf(delta, FRAME_MAX)
	_clock += delta
	if _phase == Phase.READY:
		return
	queue_redraw()
	if _phase == Phase.DONE:
		_wait = maxf(0.0, _wait - delta)
		_weight.text = "%.1f g" % _settled_g()
		if _wait <= 0.0:
			_action.disabled = false
		return
	var limit := FIRST_DROPS + (1.0 - FIRST_DROPS) * OVERFLOW
	_progress = minf(_progress + delta / _real_seconds, limit)
	seconds = _progress * _shot_seconds
	yield_g = _target_g * maxf(0.0, (_progress - FIRST_DROPS) / (1.0 - FIRST_DROPS))
	_time.text = _time_text()
	if yield_g > 0.0 and _action.disabled:
		_action.disabled = false
		_message.text = _flow_text()
	if _progress >= limit:
		_stop()


func _assist_values() -> Dictionary:
	return {"seconds": GOOD_SECONDS, "yield_g": _target_g}


static func _flow_of(shot_seconds: float) -> Flow:
	var little := pow(CLICK, LITTLE_CLICKS)
	match Extraction.taste(shot_seconds):
		&"sour":
			return Flow.GUSH if shot_seconds < GOOD_SECONDS / little else Flow.FAST
		&"bitter":
			return Flow.DRIP if shot_seconds > GOOD_SECONDS * little else Flow.SLOW
	return Flow.EVEN


## An even stream can still leave the good time before the yield window ends, for example with 19 g.
## The picture cannot show that, so the words do.
func _flow_text() -> String:
	var pace := ""
	if flow == Flow.EVEN:
		if Extraction.taste(_seconds_at(_target_g + YIELD_WINDOW_G)) == &"bitter":
			pace = "slow"
		elif Extraction.taste(_seconds_at(_target_g - YIELD_WINDOW_G)) == &"sour":
			pace = "fast"
	if pace == "":
		return FLOW_TEXT[flow]
	var reasons: Dictionary[StringName, String] = {&"grind": " from the fine grind", &"dose": " from the extra coffee"}
	if pace == "fast":
		reasons = {&"grind": " from the coarse grind", &"dose": ", with less coffee"}
	return "An even stream, but a little %s%s. Watch the time." % [pace, reasons[_root_cause()]]


## What makes the full shot slow or fast: the grind or the dose.
func _root_cause() -> StringName:
	var side := signf(_shot_seconds - GOOD_SECONDS)
	return _strongest({&"grind": _grind_pull() * side, &"dose": _dose_pull() * side})


## How much the grind and the dose change the time of the shot, on a log scale. More is slower.
func _grind_pull() -> float:
	return (_ideal - _setting) * log(CLICK)


func _dose_pull() -> float:
	return log(_dose_g / _recipe_dose_g)


## The simulated time when the glass holds `grams`, and the other way round.
func _seconds_at(grams: float) -> float:
	return _shot_seconds * (FIRST_DROPS + (1.0 - FIRST_DROPS) * grams / _target_g)


func _grams_at(shot_seconds: float) -> float:
	return _target_g * (shot_seconds / _shot_seconds - FIRST_DROPS) / (1.0 - FIRST_DROPS)


## Compared with the recipe: 1.0 is the same strength, more is thinner.
func _ratio(grams: float) -> float:
	return (grams / _dose_g) / (_target_g / _recipe_dose_g)


## A cup without a fault, if the shot stops at `grams`.
func _is_good_at(grams: float) -> bool:
	return Extraction.taste(_seconds_at(grams)) == &"balanced" and _ratio(grams) >= Taste.STRONG_RATIO and _ratio(grams) <= Taste.WEAK_RATIO


## The mark gives a sour or bitter cup, but a stop near it, at the edge of the good time, does not.
func _stop_can_save() -> bool:
	if Extraction.taste(_shot_seconds) == &"balanced":
		return false
	var grams := _rescue_g()
	return window_score(grams - _target_g, YIELD_WINDOW_G) >= ASSIST_QUALITY and _ratio(grams) >= Taste.STRONG_RATIO and _ratio(grams) <= Taste.WEAK_RATIO


## The first yield with a good time after a fast shot passes the mark, or the last one before it.
func _rescue_g() -> float:
	return _grams_at(Extraction.SECONDS_MIN if _shot_seconds < GOOD_SECONDS else Extraction.SECONDS_MAX)


func _stop_advice() -> String:
	if _stop_can_save():
		if _shot_seconds > GOOD_SECONDS:
			return "Stop it just before %d s." % roundi(Extraction.SECONDS_MAX)
		return "%s %d s." % ["Let it run to" if seconds < Extraction.SECONDS_MIN else "Stop it at", roundi(Extraction.SECONDS_MIN)]
	return "%s the %d g mark." % ["Let it run to" if yield_g < _target_g else "Stop with the middle of the crema at", roundi(_target_g)]


## For a good shot that would have a fault at the mark.
func _saved_text() -> String:
	var is_long := yield_g > _target_g
	var saved := "longer saved a" if is_long else "earlier saved a"
	match Extraction.taste(_shot_seconds):
		&"sour":
			saved += " fast shot"
		&"bitter":
			saved += " slow shot"
		_:
			saved += " shot with too %s coffee" % ("much" if is_long else "little")
	if window_score(yield_g - _target_g, YIELD_WINDOW_G) == 1.0:
		return "A little %s." % saved
	var act := "Running" if is_long else "Stopping"
	var edge := YIELD_WINDOW_G * tolerance_scale * (1.0 if is_long else -1.0)
	if _is_good_at(_target_g + edge):
		return "%s %s, and a little %s is enough." % [act, saved, "less" if is_long else "more"]
	return "%s %s: %s" % [act, saved, _lower(_root_advice())]


## How to make the shot good at the mark.
func _root_advice() -> String:
	if _root_cause() == &"dose" or Extraction.taste(_shot_seconds) == &"balanced":
		return "Weigh %d g next time." % roundi(_recipe_dose_g)
	return "Grind %s next time." % ("coarser" if _setting < _ideal else "finer")


static func _lower(sentence: String) -> String:
	return sentence.left(1).to_lower() + sentence.substr(1)


## Rounds away from the good time, so 24.9 s, which is sour, does not show as 25 s.
func _time_text() -> String:
	match Extraction.taste(seconds):
		&"sour":
			return "%d s" % floori(seconds)
		&"bitter":
			return "%d s" % ceili(seconds)
	return "%d s" % roundi(seconds)


## Two sentences: the main cause with the result in the glass, then what to do.
## The taste words follow Taste ("thin" is its note `weak`). Grind, dose and stop each pull the
## shot time (log scale, 0 = as in the recipe), and the main cause is the strongest pull towards
## the fault. With a good time, the dose and the stop pull the strength of the shot instead.
func _cause() -> String:
	var grind := _grind_pull()
	var dose := _dose_pull()
	var stop := log(_progress)
	var size_pull := log(yield_g / _target_g)
	var ratio := _ratio(yield_g)
	var taste := Extraction.taste(seconds)
	var is_early := yield_g < _target_g and window_score(yield_g - _target_g, YIELD_WINDOW_G) < 1.0
	var is_late := yield_g > _target_g and window_score(yield_g - _target_g, YIELD_WINDOW_G) < 1.0
	var strength_side := 1.0 if ratio > Taste.WEAK_RATIO else -1.0 if ratio < Taste.STRONG_RATIO else 0.0

	var mark_fails := not _is_good_at(_target_g)
	if taste == &"balanced" and strength_side == 0.0 and mark_fails and window_score(yield_g - _target_g, YIELD_WINDOW_G) >= ASSIST_QUALITY:
		return "%s: sweet and balanced. %s" % [_time_text(), _saved_text()]

	var words: Array[String] = []
	if is_early:
		words.append("small")
	elif is_late and strength_side <= 0.0:
		words.append("big")
	if strength_side != 0.0:
		words.append("thin" if strength_side > 0.0 else "strong")
	if taste != &"balanced":
		words.append(taste)
	if words.is_empty():
		return "%s and a golden stream: sweet and balanced. A lovely shot." % _time_text()
	var result := ", ".join(words)
	if taste == &"balanced" and strength_side == 0.0:
		result += " but balanced"

	# The pulls towards the fault, by cause.
	var pulls: Dictionary[StringName, float] = {}
	if taste != &"balanced":
		var side := -1.0 if taste == &"sour" else 1.0
		pulls = {&"grind": grind * side, &"dose": dose * side, &"stop": stop * side}
	elif strength_side != 0.0:
		pulls = {&"dose": -dose * strength_side, &"stop": size_pull * strength_side}
	else:
		pulls = {&"stop": 1.0}
	var main := _strongest(pulls)
	pulls.erase(main)

	# A second cause only when it is a real fault: a stop outside the window, or one click or more.
	var second := &""
	if main != &"stop" and (is_early or is_late):
		second = &"stop"
	elif main != &"dose" and -dose * strength_side >= log(CLICK):
		second = &"dose"
	elif not pulls.is_empty():
		var next := _strongest(pulls)
		if next != &"stop" and pulls[next] >= log(CLICK) - 0.001:
			second = next

	var causes: Dictionary[StringName, String] = {
		&"grind": "%stoo %s" % [_little(grind), "fine" if grind > 0.0 else "coarse"],
		&"dose": "%stoo %s coffee" % [_little(dose).replace("a little", "slightly"), "much" if dose > 0.0 else "little"],
		&"stop": "stopped early" if is_early else "a little short" if stop < 0.0 else "a little long",
	}
	if is_late:
		causes[&"stop"] = "the glass ran over" if yield_g >= _target_g * OVERFLOW else "stopped late"
	var advice: Dictionary[StringName, String] = {
		&"grind": "Grind %s next time." % ("coarser" if grind > 0.0 else "finer"),
		&"dose": "Weigh %d g next time." % roundi(_recipe_dose_g),
		&"stop": _stop_advice(),
	}
	if main == &"stop":
		# No stop makes this shot good, so what makes it slow, fast or strong comes first.
		if mark_fails and not _stop_can_save():
			advice[main] = _root_advice()
	elif taste != &"balanced" and _stop_can_save():
		advice[main] = "%s, or %s" % [advice[main].trim_suffix("."), _lower(_stop_advice())]
	var cause := causes[main] if second == &"" else "%s, and %s" % [causes[main], causes[second]]
	return "%s: a %s shot in %s. %s" % [cause[0].to_upper() + cause.substr(1), result, _time_text(), advice[main]]


static func _strongest(pulls: Dictionary[StringName, float]) -> StringName:
	var best: StringName = pulls.keys()[0]
	for cause in pulls:
		if pulls[cause] > pulls[best]:
			best = cause
	return best


static func _little(pull: float) -> String:
	return "a little " if absf(pull) < LITTLE_CLICKS * log(CLICK) else ""


## What the scale shows after the stop: it runs up to the weight until Continue is ready.
func _settled_g() -> float:
	return yield_g * ease(1.0 - _wait / READ_SECONDS, 0.3)


## The live layer. All coordinates are of the 1280x720 stage, and every level comes from the rules.
func _draw() -> void:
	var span := crema_span() if yield_g > 0.0 else Vector2(level_y(0.0), level_y(0.0))
	var is_falling := is_pouring() and yield_g > 0.0
	var is_drip := flow == Flow.DRIP or _progress < FIRST_DROPS * 1.3
	Art.set_value(_glass, &"crema", Vector2(span.x, minf(span.y, GLASS.end.y - 12)))
	Art.set_value(_glass, &"tone", _tone_color(stream_tone()))
	Art.set_value(_glass, &"clock", _clock)
	Art.set_value(_glass, &"stream", FLOW_WIDTH[flow] if is_falling and not is_drip else 0.0)
	Art.set_value(_glass, &"drops", 1.0 if is_falling and is_drip else 0.0)
	Art.set_value(_glass, &"sway", 6.0 if flow == Flow.GUSH else 1.5)
	Art.set_value(_glass, &"gush", 1.0 if is_falling and flow == Flow.GUSH and not is_drip else 0.0)
	Art.set_value(_glass, &"brim", 1.0 if yield_g > 0.0 else 0.0)
	Art.set_value(_steam, &"amount", 0.75 if _phase == Phase.DONE else 0.45 * minf(yield_g / 12.0, 1.0))
	_shapes.queue_redraw()
	_words.queue_redraw()


func _draw_shapes(on: CanvasItem) -> void:
	_draw_lamp(on)
	_draw_scale(on)
	if _phase == Phase.DONE and yield_g >= _target_g * OVERFLOW:
		_draw_spill(on)
	Art.mark(on, Vector2(GLASS.position.x - 9, mark_y()), Vector2(GLASS.end.x + 20, mark_y()))
	_draw_stream_strip(on)


func _draw_words(on: CanvasItem) -> void:
	var font := get_theme_default_font()
	var yield_text := "%d g" % roundi(_target_g)
	on.draw_string(font, Vector2(GLASS.end.x + 26, mark_y() + 10), yield_text, HORIZONTAL_ALIGNMENT_LEFT, -1, 30, Art.BERRY)
	on.draw_string(font, Vector2(scale_mark_x() - 60, 628), yield_text, HORIZONTAL_ALIGNMENT_CENTER, 120, 26, Art.PAPER)
	on.draw_string(font, Vector2(STRIP.position.x, 350), "Dark: strong", HORIZONTAL_ALIGNMENT_LEFT, -1, 26, Art.INK)
	on.draw_string(font, Vector2(STRIP.position.x, 350), "Golden: sweet", HORIZONTAL_ALIGNMENT_CENTER, STRIP.size.x, 26, Art.INK)
	on.draw_string(font, Vector2(STRIP.position.x, 350), "Blond: watery", HORIZONTAL_ALIGNMENT_RIGHT, STRIP.size.x, 26, Art.INK)


## The lamp of the machine is on while the water runs.
func _draw_lamp(on: CanvasItem) -> void:
	var at := Vector2(66, 123)
	if is_pouring():
		Art.light(on, at, Vector2(34, 34), 0.8)
	Art.ellipse(on, at, Vector2(10.5, 10.5), Art.CREMA if is_pouring() else Art.PAPER_SHADE)
	if is_pouring():
		Art.ellipse(on, at + Vector2(-3, -3), Vector2(4, 4), Art.MILK)


## The bar of the scale ends at the rim of the glass.
func _scale_x(grams: float) -> float:
	return SCALE_BODY.position.x + 24 + (SCALE_BODY.size.x - 48) * grams / (_target_g * OVERFLOW)


func _draw_scale(on: CanvasItem) -> void:
	var left := Vector2(_scale_x(0.0) + 6, 656)
	Art.stroke(on, left, Vector2(_scale_x(_target_g * OVERFLOW) - 6, 656), 13.0, Color(0.45, 0.35, 0.3))
	if _phase == Phase.DONE:
		Art.stroke(on, left, Vector2(maxf(left.x + 6.0, _scale_x(_settled_g()) - 6.0), 656), 13.0, Art.CREMA)
	Art.stroke(on, Vector2(scale_mark_x(), 640), Vector2(scale_mark_x(), 672), 6.0, Art.PAPER)


## The crema stands over the rim, thin runs go down on the glass, and a flat puddle lies on the tray.
func _draw_spill(on: CanvasItem) -> void:
	var foot := Vector2(GLASS.get_center().x, GLASS.end.y + 3.0)
	Art.ellipse(on, foot + Vector2(6, 0), Vector2(GLASS.size.x / 2.0 + 34, 7.5), DARK)
	Art.ellipse(on, foot + Vector2(-30, 1), Vector2(GLASS.size.x / 2.0 + 14, 5.5), DARK)
	Art.ellipse(on, foot + Vector2(-34, -1), Vector2(GLASS.size.x / 2.0 - 4, 2.5), SPILL)
	for run in SPILL_RUNS:
		_draw_run(on, run, 0.0, SPILL)
		_draw_run(on, Vector3(run.x - run.z * 0.4, run.y - 5.0, run.z * 0.35), 4.0, SPILL_LIGHT)
	var rim := Vector2(GLASS.get_center().x, GLASS.position.y + 1.0)
	Art.ellipse(on, rim, Vector2(GLASS.size.x / 2.0 + 3, 10), SPILL)
	Art.ellipse(on, rim + Vector2(-3, -3), Vector2(GLASS.size.x / 2.0 - 5, 5.5), SPILL_LIGHT)


## One run: wide at the rim, thin in the middle, with a drop at its lower end.
func _draw_run(on: CanvasItem, run: Vector3, start: float, color: Color) -> void:
	var points := PackedVector2Array()
	const STEPS := 24
	for i in STEPS * 2:
		var side := 1.0 if i < STEPS else -1.0
		var part := (i if i < STEPS else STEPS * 2 - 1 - i) / (STEPS - 1.0)
		var y := lerpf(start, run.y - run.z, part)
		var half := run.z * (0.5 + 0.9 * exp(-y / 9.0) + 0.5 * smoothstep(run.y - 34.0, run.y - run.z, y))
		points.append(GLASS.position + Vector2(run.x + 1.6 * sin(y * 0.045 + run.x) + side * half, y + 5.0))
		if i == STEPS - 1:
			var end := points[-1] - Vector2(half, 0)
			for k in range(1, 8):
				points.append(end + Vector2.from_angle(PI * k / 8.0) * half)
	Art.fill(on, points, color)


## The colours of the stream, with a pointer at the colour now.
func _draw_stream_strip(on: CanvasItem) -> void:
	var tones := PackedColorArray()
	for i in 25:
		tones.append(_tone_color(i / 12.0))
	Art.band(on, STRIP, tones)
	# The golden zone.
	for x in zone_lines():
		Art.mark(on, Vector2(x, STRIP.position.y - 3), Vector2(x, STRIP.end.y + 3), Art.INK)
	if yield_g > 0.0:
		var x := strip_x(stream_tone())
		var tip := Vector2(x, STRIP.position.y + 8)
		for grow: Array in [[4.0, Art.PAPER], [0.0, Art.INK]]:
			var more: float = grow[0]
			Art.fill(on, [tip + Vector2(0, more), tip + Vector2(15 + more, -27 - more / 2), tip + Vector2(2, -32 - more), tip + Vector2(-16 - more, -29 - more / 2)], grow[1] as Color)


## Where the paper card shows a tone of stream_tone().
func strip_x(tone: float) -> float:
	return STRIP.position.x + STRIP.size.x * tone / 2.0


## The limits of the golden zone, as in stream_tone().
func zone_lines() -> PackedFloat32Array:
	return [strip_x(0.5), strip_x(1.5)]


func _tone_color(tone: float) -> Color:
	return DARK.lerp(GOLDEN, tone) if tone < 1.0 else GOLDEN.lerp(BLOND, tone - 1.0)


## Where the glass is filled to `grams`, in stage coordinates.
func level_y(grams: float) -> float:
	return lerpf(GLASS.end.y - 12, GLASS.position.y + 6, grams / (_target_g * OVERFLOW))


## The yield that the player must reach, on the glass and on the scale.
func mark_y() -> float:
	return level_y(_target_g)


func scale_mark_x() -> float:
	return _scale_x(_target_g)


## The top and the bottom of the crema. It gets thicker with the yield, and its middle is the
## real level.
func crema_span() -> Vector2:
	var level := level_y(yield_g)
	var half := (level_y(0.0) - level_y(FLOW_CREMA[flow])) * minf(yield_g / _target_g, 1.0) / 2.0
	return Vector2(level - half, level + half)
