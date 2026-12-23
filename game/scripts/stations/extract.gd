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
## How the shot runs and what is wrong with it is in ShotRules. This file has the machine, the words
## and the picture.
##
## One button does all: Start, Stop, Continue. After each press it waits a moment, so a double
## tap cannot skip a part.

enum Phase { READY, POURING, DONE }
## The loop of each stream, how much of it and how high (see loops()).
const STREAM_SOUNDS: Dictionary[ShotRules.Flow, Array] = {
	ShotRules.Flow.GUSH: [&"stream_gush", 1.0, 0.95], ShotRules.Flow.FAST: [&"stream_gush", 0.75, 1.1], ShotRules.Flow.EVEN: [&"stream_even", 1.0, 1.0],
	ShotRules.Flow.SLOW: [&"stream_thin", 1.0, 1.2], ShotRules.Flow.DRIP: [&"stream_thin", 0.85, 0.85],
}

const READ_SECONDS := 0.8
## A browser tab that was hidden can send one very long frame. It must not spill the shot.
const FRAME_MAX := 0.1

const FLOW_TEXT: Dictionary[ShotRules.Flow, String] = {
	ShotRules.Flow.GUSH: "It gushes, pale and fast.", ShotRules.Flow.FAST: "A little fast and pale. Watch the time.", ShotRules.Flow.EVEN: "A calm, even stream.",
	ShotRules.Flow.SLOW: "A little slow and dark. Watch the time.", ShotRules.Flow.DRIP: "It only drips, dark and slow.",
}
## Half the width of the stream. A DRIP shot has drops.
const FLOW_WIDTH: Dictionary[ShotRules.Flow, float] = {
	ShotRules.Flow.GUSH: 14.0, ShotRules.Flow.FAST: 9.5, ShotRules.Flow.EVEN: 6.0, ShotRules.Flow.SLOW: 3.0, ShotRules.Flow.DRIP: 0.0,
}
## The full thickness of the crema on the glass, in grams of level.
const FLOW_CREMA: Dictionary[ShotRules.Flow, float] = {
	ShotRules.Flow.GUSH: 2.4, ShotRules.Flow.FAST: 4.6, ShotRules.Flow.EVEN: 6.4, ShotRules.Flow.SLOW: 6.4, ShotRules.Flow.DRIP: 6.4,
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

## The shot of this cup. begin() makes it, and before that it is a good latte.
var rules := ShotRules.new(Content.drink("latte"), 0.0, Extraction.DOSE_G)

var _phase := Phase.READY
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
@onready var _good: Label = %Good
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
		if rules.yield_g > 0.0:
			var sound: Array = STREAM_SOUNDS[rules.flow]
			heard[sound[0]] = Vector2(sound[1] as float, (sound[2] as float) * (1.0 + 0.12 * rules.yield_g / rules.target_g))
	return heard


func _station_begin(params: Dictionary) -> void:
	var drink: Drink = params.get("drink")
	if drink == null:
		drink = Content.drink("latte")
	var bean: Bean = params.get("bean")
	if bean == null:
		bean = Content.bean("house")
	var cup: Cup = params.get("cup")
	var setting: int = _measured(cup, &"grind", "setting", bean.grind_espresso)
	var dose_g: float = _measured(cup, &"weigh", "dose_g", drink.targets["dose_g"])
	rules = ShotRules.new(drink, setting - bean.grind_espresso, dose_g, tolerance_scale)
	_phase = Phase.READY
	_clock = 0.0
	_wait = 0.0

	_instruction.text = "The espresso machine is ready." if assist else "Stop with the middle of the crema at the %d g mark, while the stream is golden." % roundi(rules.target_g)
	_shot.text = "Grind %d, %.1f g of coffee" % [setting, dose_g]
	_message.text = "" if assist else "The crema is the golden foam on top. The scale settles after the stop: read the glass, the stream and the time."
	_time.text = "0 s"
	_good.text = "Good: %s" % Extraction.limits_text(drink)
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
			_finish(rules.quality(), {"seconds": rules.seconds, "yield_g": rules.yield_g})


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
	rules.advance(delta)
	_time.text = _time_text()
	if rules.yield_g > 0.0 and _action.disabled:
		_action.disabled = false
		_message.text = _flow_text()
	if rules.is_full():
		_stop()


func _assist_values() -> Dictionary:
	return {"seconds": rules.good_seconds, "yield_g": rules.target_g}


## The picture cannot show the hidden pace of an even stream, so the words do.
func _flow_text() -> String:
	var pace := rules.hidden_pace()
	if pace == &"":
		return FLOW_TEXT[rules.flow]
	var reasons: Dictionary[StringName, String] = {&"grind": " from the fine grind", &"dose": " from the extra coffee"}
	if pace == &"fast":
		reasons = {&"grind": " from the coarse grind", &"dose": ", with less coffee"}
	return "An even stream, but a little %s%s. Watch the time." % [pace, reasons[rules.root_cause()]]


func _stop_advice() -> String:
	if rules.stop_can_save():
		if rules.shot_seconds > rules.good_seconds:
			return "Stop it just before %d s." % roundi(rules.seconds_max)
		return "%s %d s." % ["Let it run to" if rules.seconds < rules.seconds_min else "Stop it at", roundi(rules.seconds_min)]
	return "%s the %d g mark." % ["Let it run to" if rules.yield_g < rules.target_g else "Stop with the middle of the crema at", roundi(rules.target_g)]


## For a good shot that would have a fault at the mark.
func _saved_text() -> String:
	var is_long := rules.yield_g > rules.target_g
	var saved := "longer saved a" if is_long else "earlier saved a"
	match rules.taste_at(rules.shot_seconds):
		&"sour":
			saved += " fast shot"
		&"bitter":
			saved += " slow shot"
		_:
			saved += " shot with too %s coffee" % ("much" if is_long else "little")
	if rules.quality() == 1.0:
		return "A little %s." % saved
	var act := "Running" if is_long else "Stopping"
	var edge := ShotRules.YIELD_WINDOW_G * tolerance_scale * (1.0 if is_long else -1.0)
	if rules.is_good_at(rules.target_g + edge):
		return "%s %s, and a little %s is enough." % [act, saved, "less" if is_long else "more"]
	return "%s %s: %s" % [act, saved, _lower(_advice(rules.root_fix()))]


static func _lower(sentence: String) -> String:
	return sentence.left(1).to_lower() + sentence.substr(1)


## Rounds away from the good time, so 24.9 s, which is sour, does not show as 25 s.
func _time_text() -> String:
	match rules.taste_at(rules.seconds):
		&"sour":
			return "%d s" % floori(rules.seconds)
		&"bitter":
			return "%d s" % ceili(rules.seconds)
	return "%d s" % roundi(rules.seconds)


## Two sentences: the main cause with the result in the glass, then what to do.
func _cause() -> String:
	if rules.is_saved():
		return "%s: sweet and balanced. %s" % [_time_text(), _saved_text()]
	var result := _result_text()
	if result == "":
		return "%s and a golden stream: sweet and balanced. A lovely shot." % _time_text()
	var main := rules.main_cause()
	var second := rules.second_cause()
	var cause := _cause_text(main) if second == &"" else "%s, and %s" % [_cause_text(main), _cause_text(second)]
	var advice := _advice(rules.fix())
	if main != &"stop" and rules.taste_at(rules.seconds) != &"balanced" and rules.stop_can_save():
		advice = "%s, or %s" % [advice.trim_suffix("."), _lower(_stop_advice())]
	return "%s: a %s shot in %s. %s" % [cause[0].to_upper() + cause.substr(1), result, _time_text(), advice]


## What is wrong in the glass, or "" for a good shot. The taste words follow Taste ("thin" is its
## note `weak`).
func _result_text() -> String:
	var strength := rules.strength_side(rules.yield_g)
	var taste := rules.taste_at(rules.seconds)
	var words: Array[String] = []
	if rules.quality() < 1.0:
		if rules.yield_g < rules.target_g:
			words.append("small")
		elif strength <= 0.0:
			words.append("big")
	if strength != 0.0:
		words.append("thin" if strength > 0.0 else "strong")
	if taste != &"balanced":
		words.append(taste)
	var result := ", ".join(words)
	if result != "" and taste == &"balanced" and strength == 0.0:
		result += " but balanced"
	return result


func _cause_text(cause: StringName) -> String:
	match cause:
		&"grind":
			var grind := rules.grind_pull()
			return "%stoo %s" % [_little(grind), "fine" if grind > 0.0 else "coarse"]
		&"dose":
			var dose := rules.dose_pull()
			return "%stoo %s coffee" % [_little(dose).replace("a little", "slightly"), "much" if dose > 0.0 else "little"]
	if rules.quality() == 1.0:
		return "a little short" if rules.progress < 1.0 else "a little long"
	if rules.yield_g < rules.target_g:
		return "stopped early"
	return "the glass ran over" if rules.is_full() else "stopped late"


func _advice(cause: StringName) -> String:
	match cause:
		&"grind":
			return "Grind %s next time." % ("coarser" if rules.grind_off < 0.0 else "finer")
		&"dose":
			return "Weigh %d g next time." % roundi(rules.recipe_dose_g)
	return _stop_advice()


static func _little(pull: float) -> String:
	return "a little " if absf(pull) < ShotRules.LITTLE_CLICKS * log(Extraction.CLICK) else ""


## What the scale shows after the stop: it runs up to the weight until Continue is ready.
func _settled_g() -> float:
	return rules.yield_g * ease(1.0 - _wait / READ_SECONDS, 0.3)


## The live layer. All coordinates are of the 1280x720 stage, and every level comes from the rules.
func _draw() -> void:
	var span := crema_span() if rules.yield_g > 0.0 else Vector2(level_y(0.0), level_y(0.0))
	var is_falling := is_pouring() and rules.yield_g > 0.0
	var is_drip := rules.flow == ShotRules.Flow.DRIP or rules.progress < ShotRules.FIRST_DROPS * 1.3
	Art.set_value(_glass, &"crema", Vector2(span.x, minf(span.y, GLASS.end.y - 12)))
	Art.set_value(_glass, &"tone", _tone_color(rules.stream_tone()))
	Art.set_value(_glass, &"clock", _clock)
	Art.set_value(_glass, &"stream", FLOW_WIDTH[rules.flow] if is_falling and not is_drip else 0.0)
	Art.set_value(_glass, &"drops", 1.0 if is_falling and is_drip else 0.0)
	Art.set_value(_glass, &"sway", 6.0 if rules.flow == ShotRules.Flow.GUSH else 1.5)
	Art.set_value(_glass, &"gush", 1.0 if is_falling and rules.flow == ShotRules.Flow.GUSH and not is_drip else 0.0)
	Art.set_value(_glass, &"brim", 1.0 if rules.yield_g > 0.0 else 0.0)
	Art.set_value(_steam, &"amount", 0.75 if _phase == Phase.DONE else 0.45 * minf(rules.yield_g / 12.0, 1.0))
	_shapes.queue_redraw()
	_words.queue_redraw()


func _draw_shapes(on: CanvasItem) -> void:
	_draw_lamp(on)
	_draw_scale(on)
	if _phase == Phase.DONE and rules.is_full():
		_draw_spill(on)
	Art.mark(on, Vector2(GLASS.position.x - 9, mark_y()), Vector2(GLASS.end.x + 20, mark_y()))
	_draw_stream_strip(on)


func _draw_words(on: CanvasItem) -> void:
	var font := get_theme_default_font()
	var yield_text := "%d g" % roundi(rules.target_g)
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
	return SCALE_BODY.position.x + 24 + (SCALE_BODY.size.x - 48) * grams / (rules.target_g * ShotRules.OVERFLOW)


func _draw_scale(on: CanvasItem) -> void:
	var left := Vector2(_scale_x(0.0) + 6, 656)
	Art.stroke(on, left, Vector2(_scale_x(rules.target_g * ShotRules.OVERFLOW) - 6, 656), 13.0, Color(0.45, 0.35, 0.3))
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
	if rules.yield_g > 0.0:
		var x := strip_x(rules.stream_tone())
		var tip := Vector2(x, STRIP.position.y + 8)
		for grow: Array in [[4.0, Art.PAPER], [0.0, Art.INK]]:
			var more: float = grow[0]
			Art.fill(on, [tip + Vector2(0, more), tip + Vector2(15 + more, -27 - more / 2), tip + Vector2(2, -32 - more), tip + Vector2(-16 - more, -29 - more / 2)], grow[1] as Color)


## Where the paper card shows a tone of ShotRules.stream_tone().
func strip_x(tone: float) -> float:
	return STRIP.position.x + STRIP.size.x * tone / 2.0


## The limits of the golden zone, as in ShotRules.stream_tone().
func zone_lines() -> PackedFloat32Array:
	return [strip_x(0.5), strip_x(1.5)]


func _tone_color(tone: float) -> Color:
	return DARK.lerp(GOLDEN, tone) if tone < 1.0 else GOLDEN.lerp(BLOND, tone - 1.0)


## Where the glass is filled to `grams`, in stage coordinates.
func level_y(grams: float) -> float:
	return lerpf(GLASS.end.y - 12, GLASS.position.y + 6, grams / (rules.target_g * ShotRules.OVERFLOW))


## The yield that the player must reach, on the glass and on the scale.
func mark_y() -> float:
	return level_y(rules.target_g)


func scale_mark_x() -> float:
	return _scale_x(rules.target_g)


## The top and the bottom of the crema. It gets thicker with the yield, and its middle is the
## real level.
func crema_span() -> Vector2:
	var level := level_y(rules.yield_g)
	var half := (level_y(0.0) - level_y(FLOW_CREMA[rules.flow])) * minf(rules.yield_g / rules.target_g, 1.0) / 2.0
	return Vector2(level - half, level + half)
