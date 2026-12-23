class_name GrindStation
extends Station
## Dial in the grinder: a higher-or-lower puzzle on a dial from 1 (fine) to 20 (coarse).
##
## Up to three test grinds show the time and the taste of a setting, and the results stay. The
## start comes from the seed, 3 to 6 clicks from the ideal. `dialed` (int, 0 = none) preselects a
## known setting.
## A test uses the recipe dose, not the weighed dose, so "balanced" is always the ideal setting.
## The effect of a wrong dose shows in the extract step.
##
## A V60 has no time in the core rules, so the drawdown time is made here: 3:00 min at the ideal
## and 10 % for each click. DRAWDOWN_MIN to DRAWDOWN_MAX is the same as Taste.V60_GRIND_TOLERANCE.

const QUALITY: Array[float] = [1.0, 0.8, 0.55, 0.3, 0.1]
const TESTS_MAX := 3
const START_DISTANCE_MIN := 3
const START_DISTANCE_MAX := 6
const DRAWDOWN_SECONDS := 180.0
const DRAWDOWN_CLICK := 1.1

const DIAL_CENTER := Vector2(300, 340)
const DIAL_RADIUS := 168.0
const WINDOW_RADIUS := 104.0
const NUMBER_RADIUS := 208.0
## A press farther away does not hold the dial, and an angle near the centre means nothing.
const GRAB_RADIUS := 250.0
const DEAD_RADIUS := 30.0
const DIAL_START := deg_to_rad(135.0)
const CLICK_ANGLE := deg_to_rad(270.0 / 19.0)
const SCALE_RECT := Rect2(632, 160, 580, 40)
## The time scale is logarithmic, so each click has the same width. It is wide
## enough for two markers side by side. A test farther away than this stays at the end.
const SCALE_CLICKS := 6.5
const ROW_TOP := 282.0
const ROW_HEIGHT := 86.0

## The colours of the taste, on the time scale and in the rows. The words always stand beside them.
const TASTE_COLORS: Dictionary[StringName, Color] = {
	&"sour": Color("b9791c"), &"balanced": Art.GOOD, &"bitter": Color("57291c"),
}
## The size of a piece of ground coffee at the finest and the coarsest setting.
const GRAIN_FINE := 4.0
const GRAIN_COARSE := 25.0

## How long a test grind can be heard. The result shows at once.
const GRIND_SECONDS := 0.9

var setting := 1

var _drink := Content.drink("latte")
var _ideal := 8
var _is_filter := false
## The settings that were tested, in order.
var _tests: Array[int] = []
var _turning := false
var _last_angle := 0.0
var _turned := 0.0
## What the eye sees: the dial runs after the setting, and a click lights up its mark.
var _shown := 1.0
var _flash := 0.0
var _pop := 1.0
## The rest of the sound of a test grind.
var _grinding := 0.0

## The live parts of the picture. The grinder and the paper card are baked in game/art/grind.webp
## (tools/paint/under_grind.gdshader), at the places of DIAL_CENTER and SCALE_RECT.
var _dial: ColorRect
var _shapes: Control
var _words: Control

@onready var _stage: Control = %Stage
@onready var _instruction: Label = %Instruction
@onready var _bean_name: Label = %BeanName
@onready var _finer: Button = %Finer
@onready var _coarser: Button = %Coarser
@onready var _test: Button = %Test
@onready var _confirm: Button = %Confirm
@onready var _rows: Array[Label] = [%Result1, %Result2, %Result3]


func _ready() -> void:
	Art.backdrop(self, &"grind")
	_words = Art.layer(_stage, _draw_words, false)
	_stage.move_child(_words, 0)
	_shapes = Art.layer(_stage, _draw_shapes)
	_stage.move_child(_shapes, 0)
	var half := DIAL_RADIUS + 8.0
	_dial = Art.live(_stage, Rect2(DIAL_CENTER - Vector2.ONE * half, Vector2.ONE * half * 2.0), preload("res://scripts/stations/grind/dial.gdshader"))
	Art.set_value(_dial, &"half_size", half)
	Art.set_value(_dial, &"radius", DIAL_RADIUS)
	Art.set_value(_dial, &"window", WINDOW_RADIUS)
	_finer.pressed.connect(func() -> void: _set_setting(setting - 1))
	_coarser.pressed.connect(func() -> void: _set_setting(setting + 1))
	_test.pressed.connect(_run_test)
	_confirm.pressed.connect(func() -> void: _finish(QUALITY[_distance()], {"setting": setting}))


## The middle of the dial, in station coordinates.
func dial_center() -> Vector2:
	return _stage.position + DIAL_CENTER


func _station_begin(params: Dictionary) -> void:
	_drink = params.get("drink")
	if _drink == null:
		_drink = Content.drink("latte")
	var bean: Bean = params.get("bean")
	if bean == null:
		bean = Content.bean("house")
	var dialed: int = params.get("dialed", 0)
	_is_filter = &"v60" in _drink.steps
	_ideal = bean.grind_filter if _is_filter else bean.grind_espresso
	_tests.clear()
	_grinding = 0.0
	_turning = false
	_flash = 0.0
	_pop = 1.0
	if assist:
		setting = _ideal
	elif dialed > 0:
		setting = clampi(dialed, Extraction.SETTING_MIN, Extraction.SETTING_MAX)
	else:
		setting = _start_setting(params.get("seed", 0) as int)
	_shown = setting

	_bean_name.text = bean.name
	var goal := "the water drains in about 3:00 min" if _is_filter else "the shot takes %s" % Extraction.limits_text(_drink)
	if assist:
		_instruction.text = "The grinder is ready for this bean."
	elif dialed > 0:
		_instruction.text = "You know this bean: it was set to %d. Use it, or turn the dial." % setting
	else:
		_instruction.text = "Turn the dial until %s. You have three test grinds." % goal
	for button: Button in [_finer, _coarser, _test, _confirm]:
		button.visible = not assist
	_refresh()
	if not assist:
		(_confirm if dialed > 0 else _test).grab_focus()


func _start_setting(seed_value: int) -> int:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var choices: Array[int] = []
	for candidate in range(Extraction.SETTING_MIN, Extraction.SETTING_MAX + 1):
		var distance := absi(candidate - _ideal)
		if distance >= START_DISTANCE_MIN and distance <= START_DISTANCE_MAX:
			choices.append(candidate)
	return choices[rng.randi_range(0, choices.size() - 1)]


## The dial turns with the finger around its centre, so it never jumps at a press.
func _station_input(event: InputEvent) -> void:
	var touch := event as InputEventScreenTouch
	if touch != null:
		var from_center := touch.position - dial_center()
		_turning = touch.pressed and from_center.length() <= GRAB_RADIUS
		_last_angle = from_center.angle()
		_turned = 0.0
		return
	if not _turning:
		return
	var arm := (event as InputEventScreenDrag).position - dial_center()
	if arm.length() > DEAD_RADIUS:
		_turned += angle_difference(_last_angle, arm.angle())
	_last_angle = arm.angle()
	var clicks := int(_turned / CLICK_ANGLE)
	if clicks != 0:
		_turned -= clicks * CLICK_ANGLE
		_set_setting(setting + clicks)


func _set_setting(value: int) -> void:
	value = clampi(value, Extraction.SETTING_MIN, Extraction.SETTING_MAX)
	if value == setting:
		return
	setting = value
	_flash = 1.0
	feedback.emit(&"dial_click")
	_refresh()


func _run_test() -> void:
	if _test.disabled:
		return
	_tests.append(setting)
	_pop = 0.0
	_grinding = GRIND_SECONDS
	feedback.emit(&"test_grind")
	_refresh()


func _station_advance(delta: float) -> void:
	_grinding = maxf(_grinding - delta, 0.0)
	if is_equal_approx(_shown, setting) and _flash == 0.0 and _pop == 1.0:
		return
	_shown = lerpf(_shown, setting, 1.0 - exp(-22.0 * delta))
	if absf(_shown - setting) < 0.01:
		_shown = setting
	_flash = move_toward(_flash, 0.0, delta * 3.0)
	_pop = move_toward(_pop, 1.0, delta * 2.0)
	queue_redraw()


## A fine grind is higher. The motor starts and stops with a small slide.
func loops() -> Dictionary[StringName, Vector2]:
	if _grinding <= 0.0:
		return {}
	var speed := 1.0 - 0.35 * maxf(1.0 - (GRIND_SECONDS - _grinding) / 0.12, 1.0 - minf(_grinding / 0.2, 1.0))
	return {&"grinder": Vector2(1.0, speed * lerpf(1.3, 0.78, inverse_lerp(Extraction.SETTING_MIN, Extraction.SETTING_MAX, _tests[-1])))}


func _assist_values() -> Dictionary:
	return {"setting": _ideal}


## The index in QUALITY. More tolerance forgives more clicks.
func _distance() -> int:
	return mini(floori(absi(setting - _ideal) / tolerance_scale), QUALITY.size() - 1)


func _seconds(tested: int) -> float:
	if _is_filter:
		return DRAWDOWN_SECONDS * pow(DRAWDOWN_CLICK, _ideal - tested)
	return Extraction.shot_seconds(_drink, tested, _ideal, Extraction.DOSE_G)


func _taste(tested: int) -> StringName:
	if not _is_filter:
		return Extraction.taste(_drink, _seconds(tested))
	if absi(tested - _ideal) <= Taste.V60_GRIND_TOLERANCE:
		return &"balanced"
	return &"sour" if tested > _ideal else &"bitter"


func _refresh() -> void:
	var left := TESTS_MAX - _tests.size()
	_finer.disabled = setting == Extraction.SETTING_MIN
	_coarser.disabled = setting == Extraction.SETTING_MAX
	_test.disabled = left == 0 or setting in _tests
	_test.text = "No tests left" if left == 0 else "Test grind (%d left)" % left
	_confirm.text = "Use setting %d" % setting
	for i in _rows.size():
		_rows[i].text = _row_text(_tests[i]) if i < _tests.size() else "" if assist else "Test %d" % (i + 1)
		_rows[i].modulate.a = 1.0 if i < _tests.size() else 0.7
	queue_redraw()


func _row_text(tested: int) -> String:
	var seconds := roundi(_seconds(tested))
	var time := "%d s" % seconds
	if _is_filter:
		@warning_ignore("integer_division")
		time = "%d:%02d min" % [seconds / 60, seconds % 60]
	var advice := "Just right"
	if tested != _ideal:
		var close := "A little too" if _taste(tested) == &"balanced" else "Too"
		advice = "%s fast: grind finer" % close if tested > _ideal else "%s slow: grind coarser" % close
	return "%d: %s, %s\n%s" % [tested, time, _taste(tested), advice]


## The live layers. All coordinates are of the 1280x720 stage.
func _draw() -> void:
	Art.set_value(_dial, &"turn", _angle_of(_shown))
	Art.set_value(_dial, &"grain", lerpf(GRAIN_FINE, GRAIN_COARSE, inverse_lerp(Extraction.SETTING_MIN, Extraction.SETTING_MAX, _shown)))
	_shapes.queue_redraw()
	_words.queue_redraw()


func _draw_shapes(on: CanvasItem) -> void:
	_draw_ticks(on)
	_draw_pointer(on)
	_draw_time_scale(on)
	_draw_rows(on)


func _draw_words(on: CanvasItem) -> void:
	for number in range(Extraction.SETTING_MIN, Extraction.SETTING_MAX + 1):
		var active := number == setting
		_draw_centered(on, _number_at(number), str(number), 30 if active else 24, Art.INK if active else Art.PAPER)
	var font := get_theme_default_font()
	var left := SCALE_RECT.position.x
	on.draw_string(font, Vector2(left, 138), "Too fast: sour", HORIZONTAL_ALIGNMENT_LEFT, -1, 26, Art.INK)
	on.draw_string(font, Vector2(left, 138), "About 3:00" if _is_filter else Extraction.limits_text(_drink), HORIZONTAL_ALIGNMENT_CENTER, SCALE_RECT.size.x, 26, Art.INK)
	on.draw_string(font, Vector2(left, 138), "Too slow: bitter", HORIZONTAL_ALIGNMENT_RIGHT, SCALE_RECT.size.x, 26, Art.INK)
	for i in _tests.size():
		_draw_centered(on, _marker_tip(i) + Vector2(0, 38), str(_tests[i]), 26, Art.PAPER)


func _number_at(number: int) -> Vector2:
	return DIAL_CENTER + Vector2.from_angle(_angle_of(number)) * NUMBER_RADIUS


## One tick for each setting. The setting now and the tested ones have a round ground.
func _draw_ticks(on: CanvasItem) -> void:
	for number in range(Extraction.SETTING_MIN, Extraction.SETTING_MAX + 1):
		var direction := Vector2.from_angle(_angle_of(number))
		var active := number == setting
		on.draw_line(DIAL_CENTER + direction * (DIAL_RADIUS + 5), DIAL_CENTER + direction * (DIAL_RADIUS + 16), Art.HONEY if active else Art.PAPER, 7.0 if active else 4.0, true)
		var at := _number_at(number)
		if active:
			Art.light(on, at, Vector2.ONE * (38.0 + 16.0 * _flash), 0.5 * _flash)
			Art.ellipse(on, at, Vector2(25, 25), Art.STAR_EDGE)
			Art.ellipse(on, at, Vector2(22.5, 22.5), Art.CREMA.lerp(Art.HONEY, 0.35))
		elif number in _tests:
			Art.ellipse(on, at, Vector2(23, 23), Art.PAPER)
			Art.ellipse(on, at, Vector2(20.5, 20.5), TASTE_COLORS[_taste(number)].darkened(0.25))


## The mark on the ring that points at the setting.
func pointer_tip() -> Vector2:
	return DIAL_CENTER + Vector2.from_angle(_angle_of(_shown)) * (DIAL_RADIUS - 4.0)


func _draw_pointer(on: CanvasItem) -> void:
	var tip := pointer_tip()
	var along := DIAL_CENTER.direction_to(tip)
	var side := along.orthogonal()
	for grow: Array in [[3.0, Color("2a110b")], [0.0, Art.PAPER]]:
		var more: float = grow[0]
		var foot := DIAL_CENTER + along * (WINDOW_RADIUS + 21.0)
		Art.fill(on, [tip + along * more, foot + side * (11.0 + more), foot + side * 7.0 - along * (6.0 + more), foot - side * 7.0 - along * (6.0 + more), foot - side * (11.0 + more)], grow[1] as Color)


## The markers of the balanced settings stand in it.
func good_zone() -> Rect2:
	var fast := Taste.V60_GRIND_TOLERANCE + 0.5
	var slow := fast
	if not _is_filter:
		var good := Extraction.good_seconds(_drink)
		fast = floorf(log(good / _drink.targets["seconds_min"]) / log(Extraction.CLICK)) + 0.6
		slow = floorf(log(_drink.targets["seconds_max"] / good) / log(Extraction.CLICK)) + 0.6
	return Rect2(SCALE_RECT.get_center().x - fast * _click_width(), SCALE_RECT.position.y - 5, (fast + slow) * _click_width(), SCALE_RECT.size.y + 10)


## Fast on the left, slow on the right, and the good time in the middle.
func _draw_time_scale(on: CanvasItem) -> void:
	var sour := TASTE_COLORS[&"sour"]
	var bitter := TASTE_COLORS[&"bitter"]
	Art.band(on, SCALE_RECT, [sour.lerp(Art.HONEY, 0.15), sour, sour.lerp(bitter, 0.5), bitter.lerp(sour, 0.12), bitter.darkened(0.2)])
	var zone := good_zone()
	var middle := SCALE_RECT.get_center().x
	on.draw_rect(zone.grow_individual(4, 0, 4, 0), Art.PAPER)
	on.draw_rect(zone, TASTE_COLORS[&"balanced"])
	on.draw_line(Vector2(middle, zone.position.y), Vector2(middle, zone.end.y), Art.PAPER, 4.0)
	for i in _tests.size():
		var tip := _marker_tip(i)
		for grow: Array in [[3.0, Art.PAPER], [0.0, Art.INK]]:
			var more: float = grow[0]
			Art.fill(on, [tip - Vector2(0, more * 1.5), tip + Vector2(14 + more, 26), tip + Vector2(-14 - more, 26)], grow[1] as Color)
			Art.ellipse(on, tip + Vector2(0, 38), Vector2.ONE * (22.0 + more), grow[1] as Color)


func _click_width() -> float:
	return SCALE_RECT.size.x / 2.0 / SCALE_CLICKS


## Where the marker of a test touches the time scale. The newest one runs in from the left.
func _marker_tip(index: int) -> Vector2:
	var clicks := clampf(_ideal - _tests[index], -SCALE_CLICKS + 0.5, SCALE_CLICKS - 0.5)
	var x := SCALE_RECT.get_center().x + clicks * _click_width()
	if index == _tests.size() - 1:
		x = lerpf(SCALE_RECT.position.x, x, ease(_pop, 0.3))
	return Vector2(x, SCALE_RECT.end.y - 8)


## One line of the notebook for each test. A stroke in the colour of the taste stands before the words.
func _draw_rows(on: CanvasItem) -> void:
	for i in TESTS_MAX:
		var top := ROW_TOP + i * ROW_HEIGHT
		on.draw_line(Vector2(632, top - 4), Vector2(1212, top - 4), Art.PAPER_SHADE, 2.5, true)
		if i < _tests.size():
			Art.stroke(on, Vector2(641, top + 14), Vector2(641, top + ROW_HEIGHT - 22), 15.0, TASTE_COLORS[_taste(_tests[i])])


func _draw_centered(on: CanvasItem, at: Vector2, text: String, font_size: int, color: Color) -> void:
	var font := get_theme_default_font()
	var baseline := (font.get_ascent(font_size) - font.get_descent(font_size)) / 2.0
	on.draw_string(font, at + Vector2(-60, baseline), text, HORIZONTAL_ALIGNMENT_CENTER, 120, font_size, color)


func _angle_of(value: float) -> float:
	return DIAL_START + (value - Extraction.SETTING_MIN) * CLICK_ANGLE
