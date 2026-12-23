class_name V60Station
extends Station
## Pour-over: wet all the coffee in a paper cone, seen from above, without a flood.
##
## Press on the cone and the water flows; drag to move the stream; lift to stop. The stream
## lands above the finger, so the finger does not hide it. A bloom comes first, then two or
## three pours up to the marks. The side view shows the water that still stands in the cone.
## V60Brew has the rules. Nothing happens to a player who waits: only pouring can do harm.
## "Done" on a cup with a fault shows the lost coffee and its largest cause; "Continue" ends.
##
## Quality = 0.3 x water + poured share x (0.5 x coverage + 0.2 x level control).
## The poured share (0 to 1 of the recipe) keeps an early "Done" honest.

const WEIGHT_WATER := 0.3
const WEIGHT_COVERAGE := 0.5
const WEIGHT_LEVEL := 0.2
const WATER_WINDOW_G := 15.0
## Water poured over the line that costs nothing.
const OVER_WINDOW_G := 12.0
## The share of lost coffee that costs nothing (a small dry spot is normal), and all.
const LOST_RANGE := Vector2(0.03, 0.5)

const BED_CENTER := Vector2(380, 370) # on the 1280x720 table
const BED_RADIUS := 225.0
## From the stream to the finger.
const GRIP := Vector2(0, 90)
## A press this far from the centre still takes the kettle (bed units).
const REACH := 1.3
const STEP := 1.0 / 30.0
## A slow frame does not pour more than this, because the player cannot see it.
const LONGEST_POUR := 0.1
## The line for the largest loss of quality: what happened, then what to do.
const CAUSES: Dictionary[StringName, Array] = {
	&"dry": ["Dry coffee gave no taste.", "Spiral over all of it."],
	&"hole": ["A still stream dug a hole in the coffee.", "Keep it moving."],
	&"wall": ["High water ran down past the coffee.", "Lift sooner."],
	&"channel": ["Water cut channels in the bubbling coffee.", "Wait a moment."],
	&"too_much": ["Too much water makes a weak cup.", "Stop at %d g."],
	&"too_little": ["Only a little water: a very small cup.", "Pour up to %d g."],
}
## Too much water, but Taste gives no `weak`.
const LIGHTER := "A little too much water: a lighter cup."
## From this share of the recipe, the cup is only a little short.
const SHORT_SHARE := 0.8
const CALM_LEVEL_G := 18.0

const READ_SECONDS := 0.8
const TEXT_SIZE := 26
## The water in the tube: darker than real water, so that its height is clear on the pale glass.
const WATER := Color("4f8078")
const CONE := Rect2(705, 118, 310, 230) # side view: the inside of the cone
const CONE_TIP := 30.0
const SERVER := Rect2(765, 372, 190, 190)
const METER := Rect2(1120, 118, 40, 430)
## The cone with the server, for the shader of the side view.
const SIDE_VIEW := Rect2(690, 86, 340, 484)
## The kettle from above around the hand (tools/paint/under_kettle.gdshader).
const KETTLE_PICTURE := Rect2(-70, -84, 190, 190)

## Grams on the scale at the end of each pour. The first is the bloom, the last the recipe.
var marks: Array[float] = []
var brew := V60Brew.new()

var _goal := 0 # index of the mark for this pour
var _dose_share := 1.0 # weighed coffee / recipe dose, as Taste counts it
var _pouring := false
var _touched := false
var _stream := Vector2.ZERO
var _laid := Vector2.ZERO # where the last simulation step ended
var _left := 0.0
var _clock := 0.0
## True after "Done" on a cup with a fault: the player reads the cause.
var _is_served := false
var _wait := 0.0
var _was_high := false
var _bed_texture: ImageTexture

## The live parts of the picture. The counter, the sheet, the scale and the empty tube are baked in
## game/art/v60.webp (tools/paint/under_v60.gdshader), at the places of BED_CENTER and METER.
var _view: ColorRect
var _shapes: Control
var _steam: ColorRect
var _kettle_picture: Texture2D

@onready var _table: Control = %Table
@onready var _bed: ColorRect = %Bed
@onready var _side: Control = %Side
@onready var _kettle: Control = %Kettle
@onready var _hint: Label = %Hint
@onready var _done: Button = %Done


func _ready() -> void:
	Art.backdrop(self, &"v60")
	_kettle_picture = Art.picture(&"kettle_top")
	Art.set_value(_bed, &"brush", Art.picture(&"brush"))
	_view = Art.live(_table, SIDE_VIEW, preload("res://scripts/stations/v60/side.gdshader"))
	Art.set_value(_view, &"area", _as_vector(SIDE_VIEW))
	Art.set_value(_view, &"cone", _as_vector(CONE))
	Art.set_value(_view, &"tip", CONE_TIP)
	Art.set_value(_view, &"server", _as_vector(SERVER))
	_steam = Art.live(_table, Rect2(BED_CENTER - Vector2(230, 270), Vector2(460, 400)), preload("res://shaders/steam.gdshader"))
	_shapes = Art.layer(_table, _draw_shapes)
	for part: Control in [_shapes, _steam]:
		_table.move_child(part, _side.get_index())
	_side.draw.connect(_draw_words)
	_kettle.draw.connect(_draw_kettle)
	_done.pressed.connect(_on_done)


static func _as_vector(area: Rect2) -> Vector4:
	return Vector4(area.position.x, area.position.y, area.size.x, area.size.y)


func _station_begin(params: Dictionary) -> void:
	var drink := params.get("drink") as Drink
	if drink == null:
		drink = Content.drink("v60")
	var seed_value: int = params.get("seed", 0)
	var total: float = drink.targets.get("water_g", 240.0)
	var dose: float = drink.targets.get("dose_g", 15.0)
	var bloom := 3.0 * dose
	var cup := params.get("cup") as Cup
	var weighed := cup.result(&"weigh") if cup != null else null
	_dose_share = float(weighed.values.get("dose_g", dose)) / dose if weighed != null else 1.0
	var pours := 2 + posmod(seed_value, 2)
	marks = [bloom]
	for i in range(1, pours):
		marks.append(snappedf(lerpf(bloom, total, float(i) / pours), 5.0))
	marks.append(total)
	brew = V60Brew.new(seed_value, bloom, total * 4.0 / 3.0)
	_goal = 0
	_pouring = false
	_touched = false
	_was_high = false
	_stream = Vector2.ZERO
	_left = 0.0
	_is_served = false
	_label_done("Done")
	_done.disabled = false
	_done.visible = not assist
	_hint.visible = not assist
	_bed_texture = ImageTexture.create_from_image(_bed_image())
	(_bed.material as ShaderMaterial).set_shader_parameter("bed", _bed_texture)
	_show()


func _station_input(event: InputEvent) -> void:
	if _is_served:
		return
	var touch := event as InputEventScreenTouch
	if touch != null and not touch.pressed:
		_stop_pouring()
		return
	var at: Vector2 = event.get("position")
	var spot := (at - GRIP - _table.position - BED_CENTER) / BED_RADIUS
	if not _pouring and spot.length() > REACH:
		return
	_stream = spot.limit_length()
	if not _pouring:
		_pouring = true
		_touched = true
		_laid = _stream
		feedback.emit(&"pour_start")


func _station_advance(delta: float) -> void:
	_clock += delta
	if _is_served and _done.disabled:
		_wait -= delta
		_done.disabled = _wait > 0.0
	_left += minf(delta, LONGEST_POUR) if _pouring else delta
	if not _pouring and brew.is_quiet():
		_left = 0.0
	var bed_changed := false
	while _left >= STEP:
		_left -= STEP
		if _pouring:
			brew.pour(_laid, _stream, STEP)
			_laid = _stream
			_pass_marks(25.0)
			if brew.water_g >= brew.kettle_g:
				_stop_pouring()
		bed_changed = bed_changed or brew.bed_changes
		brew.drain(STEP)
	if bed_changed:
		_bed_texture.update(_bed_image())
	if _is_high() and not _was_high:
		feedback.emit(&"water_high")
	_was_high = _is_high()
	_show()


## The stream of the kettle (gentle for the bloom), the drops in the server, and the fresh coffee that bubbles.
func loops() -> Dictionary[StringName, Vector2]:
	var heard: Dictionary[StringName, Vector2] = {}
	if _pouring:
		heard[&"water_pour"] = Vector2(0.7, 1.12) if brew.water_g < brew.bloom_g else Vector2(1.0, 1.0)
	if brew.level_g > 0.5:
		heard[&"drip"] = Vector2(clampf(brew.level_g / 12.0, 0.2, 1.0), 1.0 + 0.1 * brew.water_g / marks[-1])
	if brew.bubbling() > 0.02:
		heard[&"bloom"] = Vector2(minf(brew.bubbling() * 1.5, 1.0), 1.0)
	return heard


## The scale is on the left of it.
func _assist_place() -> Rect2:
	return Rect2(396, 224, 204, 100)


func _assist_values() -> Dictionary:
	return {"water_g": marks.back(), "coverage": 1.0}


## Where the finger holds the kettle for a stream at `spot` (bed units), in station coordinates.
func finger_at(spot: Vector2, grip := GRIP) -> Vector2:
	return _table.position + BED_CENTER + spot * BED_RADIUS + grip


## The quality of a "Done" now.
func quality() -> float:
	var losses := _losses()
	var result := 1.0
	for loss: float in losses.values():
		result -= loss
	return maxf(result, 0.0)


## What each cause costs. The keys are those of CAUSES, and the sum is 1 - quality.
func _losses() -> Dictionary[StringName, float]:
	var total: float = marks.back()
	var poured := minf(brew.water_g / total, 1.0)
	var losses := brew.missed()
	var lost := 0.0
	for share: float in losses.values():
		lost += share
	var uncovered := clampf(inverse_lerp(LOST_RANGE.x * tolerance_scale, LOST_RANGE.y * tolerance_scale, lost), 0.0, 1.0)
	for cause in losses:
		losses[cause] *= poured * WEIGHT_COVERAGE * uncovered / maxf(lost, 0.001)
	losses[&"wall"] += poured * WEIGHT_LEVEL * (1.0 - window_score(brew.over_g, OVER_WINDOW_G))
	var water := WEIGHT_WATER * (1.0 - window_score(brew.water_g - total, WATER_WINDOW_G))
	losses[&"too_much"] = water if brew.water_g > total else 0.0
	losses[&"too_little"] = water + (1.0 - poured) * (WEIGHT_COVERAGE + WEIGHT_LEVEL) if brew.water_g < total else 0.0
	return losses


## The key of the largest loss, or empty for a good cup: 3 stars are possible and no taste note.
func _fault() -> StringName:
	var ratio := brew.water_g / marks[-1] / maxf(brew.coverage(), 0.001)
	if quality() >= Taste.THREE_STARS and brew.coverage() >= Taste.WEAK_COVERAGE and ratio <= Taste.WEAK_RATIO and ratio >= Taste.STRONG_RATIO:
		return &""
	var losses := _losses()
	var largest := &"dry"
	for cause in losses:
		if losses[cause] > losses[largest]:
			largest = cause
	return largest


func _on_done() -> void:
	_pouring = false
	var fault := _fault()
	if fault == &"" or _is_served:
		_finish(quality(), {"water_g": brew.water_g, "coverage": brew.coverage()})
		return
	_is_served = true
	_wait = READ_SECONDS
	_label_done("Continue")
	_done.disabled = true
	var advice: String = CAUSES[fault][1]
	_hint.text = "%s %s" % [_cause_text(fault), advice % roundi(marks[-1]) if "%d" in advice else advice]
	feedback.emit(&"fault_shown")
	_show()


## What happened, in words that agree with the taste note and the amount.
func _cause_text(fault: StringName) -> String:
	var total: float = marks.back()
	if fault == &"too_much":
		var coverage := brew.coverage()
		var ratio := brew.water_g / total / maxf(coverage * _dose_share, 0.001)
		if coverage >= Taste.WEAK_COVERAGE and ratio <= Taste.WEAK_RATIO:
			return LIGHTER
	if fault == &"too_little" and brew.water_g >= SHORT_SHARE * total:
		return "A little short of %d g: a smaller cup." % roundi(total)
	return CAUSES[fault][0]


func _label_done(caption: String) -> void:
	_done.text = caption
	_done.accessibility_name = caption


func _stop_pouring() -> void:
	if not _pouring:
		return
	_pouring = false
	_pass_marks(-8.0)
	feedback.emit(&"pour_stop")


## Goes to the next mark when the scale is this far past the mark of this pour.
func _pass_marks(margin: float) -> void:
	while _goal < marks.size() - 1 and brew.water_g > marks[_goal] + margin:
		_goal += 1


func _is_high() -> bool:
	return brew.level_g >= V60Brew.LIMIT_G


func _hint_text() -> String:
	var total: float = marks.back()
	var goal := marks[_goal]
	if brew.water_g > total - 8.0:
		if _pouring:
			return "%d g. Lift, and press Done." % roundi(total)
		var fault := _fault()
		return "%s Press Done." % ("All the water is in." if fault == &"" else _cause_text(fault))
	if _is_high():
		return "The water is too high. Lift, and let it drain."
	if _pouring:
		if brew.water_g > goal - 4.0:
			return "%d g. Lift, and let it drain." % roundi(goal)
		if brew.hole_at(_stream) > 0.45:
			return "A still stream digs a hole. Keep moving."
		if brew.water_g > marks[0] and brew.bubbling() > V60Brew.CALM_GAS:
			return "Too soon: water cuts channels in bubbling coffee."
	if _goal == 0:
		return "Bloom: spiral over all the coffee, up to %d g. Lumps need more." % roundi(goal)
	if not _pouring and brew.bubbling() > V60Brew.CALM_GAS:
		return "Fresh coffee bubbles and rises. Give it a moment."
	if not _pouring and brew.level_g > CALM_LEVEL_G:
		return "Let the water go down. There is no hurry."
	if not _pouring and brew.coverage() < Taste.WEAK_COVERAGE and brew.missed()[&"dry"] > LOST_RANGE.x:
		return "Some coffee is still dry. Pour there, up to %d g." % roundi(goal)
	return "Pour a spiral up to %d g." % roundi(goal)


# --- The picture ---


func _show() -> void:
	if not _is_served:
		_hint.text = _hint_text()
	var look := _bed.material as ShaderMaterial
	look.set_shader_parameter("level", brew.level_g / V60Brew.LIMIT_G)
	look.set_shader_parameter("clock", _clock)
	look.set_shader_parameter("stream", _stream)
	look.set_shader_parameter("pouring", 1.0 if _pouring else 0.0)
	look.set_shader_parameter("reveal", 1.0 if _is_served else 0.0)
	var bed_top := 0.40 + 0.07 * brew.bubbling()
	# The coffee drinks the first water, twice its own weight.
	var served := maxf(brew.water_g - brew.level_g - brew.bloom_g * 2.0 / 3.0, 0.0)
	Art.set_value(_view, &"bed_top", bed_top)
	Art.set_value(_view, &"water_top", bed_top + _level_height(brew.level_g) if brew.level_g > 0.5 else bed_top)
	Art.set_value(_view, &"bubbling", brew.bubbling())
	Art.set_value(_view, &"pouring", 1.0 if _pouring else 0.0)
	Art.set_value(_view, &"stream_x", _stream.x * 90.0)
	Art.set_value(_view, &"served", minf(served / brew.kettle_g, 1.0) * (SERVER.size.y - 14.0))
	Art.set_value(_view, &"dripping", 1.0 if served > 0.0 and brew.level_g > 0.0 else 0.0)
	Art.set_value(_view, &"clock", _clock)
	Art.set_value(_steam, &"amount", 0.3 * clampf(brew.level_g / 20.0, 0.0, 1.0))
	_steam.visible = brew.level_g > 0.0
	_shapes.queue_redraw()
	_side.queue_redraw()
	_kettle.queue_redraw()


func _bed_image() -> Image:
	return Image.create_from_data(V60Brew.GRID, V60Brew.GRID, false, Image.FORMAT_RGBA8, brew.picture())


## Half the width of the cone, `up` from 0 (tip) to 1 (rim).
func _cone_half(up: float) -> float:
	return lerpf(CONE_TIP, CONE.size.x / 2.0, up)


func _level_height(grams: float) -> float:
	return 0.5 * grams / V60Brew.RIM_G


## The right end of the "too high" line.
func _limit_end() -> Vector2:
	var up := 0.40 + _level_height(V60Brew.LIMIT_G)
	return Vector2(CONE.get_center().x + _cone_half(up), CONE.end.y - up * CONE.size.y)


func _meter_height(grams: float) -> float:
	return grams / brew.kettle_g * (METER.size.y - 16.0)


func _mark_y(index: int) -> float:
	return METER.end.y - 8.0 - _meter_height(marks[index])


func _draw_shapes(on: CanvasItem) -> void:
	# The line in the cone. It gets thick when the water is too high.
	var end := _limit_end()
	var start := Vector2(2.0 * CONE.get_center().x - end.x, end.y)
	var dash := (end.x - start.x) / 9.0
	for i in 5:
		var from := start + Vector2(dash * (i * 2.0) + 3.0, 0)
		var to := from + Vector2(dash - 6.0, 0)
		Art.stroke(on, from, to, 13.0 if _is_high() else 9.0, Art.PAPER)
		Art.stroke(on, from, to, 8.0 if _is_high() else 4.5, Art.TERRA)
	# The poured water in the tube.
	var height := _meter_height(brew.water_g)
	if height > 2.0:
		var tube := Rect2(METER.position.x + 5, METER.end.y - 8 - height, METER.size.x - 10, height)
		var points := PackedVector2Array([tube.position, Vector2(tube.end.x, tube.position.y)])
		for i in 11:
			var side := Vector2.from_angle(PI * i / 10.0)
			points.append(Vector2(tube.get_center().x, tube.end.y - minf(height, 8.0)) + side * Vector2(tube.size.x / 2.0, minf(height, 13.0)))
		Art.fill(on, points, WATER)
		if height > 16.0:
			Art.stroke(on, tube.position + Vector2(7, 8), Vector2(tube.position.x + 7, tube.end.y - 4), 4.0, Color(Art.sunny(WATER), 0.8))
		Art.ellipse(on, Vector2(tube.get_center().x, tube.position.y), Vector2(tube.size.x / 2.0, 3.5), Art.sunny(WATER))
	for i in marks.size():
		var y := _mark_y(i)
		if i != _goal:
			Art.stroke(on, Vector2(METER.position.x - 6, y), Vector2(METER.end.x + 6, y), 7.0, Art.PAPER)
			Art.stroke(on, Vector2(METER.position.x - 6, y), Vector2(METER.end.x + 6, y), 3.5, Art.INK)
			continue
		Art.mark(on, Vector2(METER.position.x - 8, y), Vector2(METER.end.x + 8, y))
		Art.fill(on, [Vector2(METER.position.x - 14, y), Vector2(METER.position.x - 34, y - 13), Vector2(METER.position.x - 34, y + 13)], Art.BERRY)


func _text(at: Vector2, text: String, color := Art.INK, font_size := TEXT_SIZE) -> void:
	_side.draw_string(get_theme_default_font(), at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, color)


func _draw_words() -> void:
	_text(_limit_end() + Vector2(17, 12), "too high", Art.TERRA)
	for i in marks.size():
		_text(Vector2(METER.end.x + 17, _mark_y(i) + 9), "%d g" % roundi(marks[i]), Art.BERRY if i == _goal else Art.INK)
	if not marks.is_empty():
		_text(Vector2(735, 638), "%d g" % roundi(brew.water_g), Art.PAPER, 48)
		_text(Vector2(884, 634), "to %d g" % roundi(marks[_goal]), Art.PAPER)


## The ring around the hand gets wider and smaller.
func hint_pulse() -> float:
	return 0.0 if Art.is_calm else 5.0 * sin(_clock * 3.0)


## The gooseneck comes from the finger, and the water falls on the stream spot.
func _draw_kettle() -> void:
	if not _pouring and (_touched or assist or _is_served):
		return
	var spot := BED_CENTER + _stream * BED_RADIUS
	var hand := spot + GRIP
	var tip := spot + Vector2(0, 24)
	if _pouring:
		_kettle.draw_line(tip, spot, Color("4a615a"), 10.0, true)
		_kettle.draw_line(tip, spot, Color("eaf3ea"), 6.5, true)
		_kettle.draw_circle(spot, 8.0, Color("4a615a"), true, -1.0, true)
		_kettle.draw_circle(spot, 6.0, Color("eaf3ea"), true, -1.0, true)
	if _kettle_picture != null:
		_kettle.draw_texture_rect(_kettle_picture, Rect2(hand + KETTLE_PICTURE.position, KETTLE_PICTURE.size), false, Color(1, 1, 1, 1.0 if _pouring else 0.85))
	else:
		_kettle.draw_circle(hand, 42.0, Art.TEAL)
	if not _pouring:
		var pulse := 52.0 + hint_pulse()
		_kettle.draw_arc(hand, pulse, 0.0, TAU, 48, Art.COFFEE, 8.0, true)
		_kettle.draw_arc(hand, pulse, 0.0, TAU, 48, Art.PAPER, 5.0, true)
		var font := get_theme_default_font()
		_kettle.draw_string_outline(font, hand + Vector2(-100, 92), "hold here", HORIZONTAL_ALIGNMENT_CENTER, 200, TEXT_SIZE, 10, Art.COFFEE)
		_kettle.draw_string(font, hand + Vector2(-100, 92), "hold here", HORIZONTAL_ALIGNMENT_CENTER, 200, TEXT_SIZE, Art.PAPER)
