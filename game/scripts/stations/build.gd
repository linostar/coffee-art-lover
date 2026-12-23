class_name BuildStation
extends Station
## The build step: pick a jug, hold to pour its liquid up to the mark, and get the order right.
## The order is Drink.layers. The card gives only a riddle, and the words describe only what the
## eye sees. After "Done" the glass is fixed, and the card names the first mistake.
##
## All positions are in stage coordinates: a 1280x720 area in the centre of the screen.
## Heights in the glass are 0 (bottom) to 1 (full).

## Real cause and effect: espresso floats, and all that falls on espresso mixes with it.
## `amount` is the height of the layer, `rate` the height poured in one second, `lip` the
## point of the jug where the liquid leaves it.
const LIQUIDS: Dictionary[StringName, Dictionary] = {
	&"water": {"title": "Hot water", "amount": 0.58, "rate": 0.24, "tint": Color(0.87, 0.86, 0.71, 0.42), "lip": Vector2(-84, -52)},
	&"milk": {"title": "Milk", "amount": 0.52, "rate": 0.22, "tint": Color(0.98, 0.95, 0.89), "lip": Vector2(-68, -66)},
	&"espresso": {"title": "Espresso", "amount": 0.2, "rate": 0.1, "tint": Color(0.26, 0.13, 0.07), "lip": Vector2(-48, -26)},
}
## The upper liquid, then the liquid under it.
const COMMENTS: Dictionary[StringName, Dictionary] = {
	&"espresso": {&"milk": "The coffee floats on the milk.", &"water": "The coffee floats on the water."},
	&"milk": {&"espresso": "The milk falls through the coffee and they mix.", &"water": "The milk and the water mix."},
	&"water": {&"espresso": "The water falls through the coffee and they mix.", &"milk": "The milk and the water mix."},
}
## Each drink with a build step needs a riddle.
const HINTS: Dictionary[String, Array] = {
	"americano": ["Golden foam breaks when something falls on it.", "The golden foam wants to see the sky."],
	"iced_latte": ["A dark cloud floats over white, icy hills.", "Snow falls first. The night comes later."],
}
## A layer is correct when it is this near to its mark.
const MARK_WINDOW := 0.03
## A smaller layer is a drop from a short touch. It goes away when its pour ends.
const MIN_LAYER := 0.02
## As in liquid.gdshader.
const MAX_LAYERS := 6
## The border of a layer grows to this softness.
const SOFT_ON_MILK := 0.075
const SOFT_ON_WATER := 0.15
const SOFT_MIXED := 0.3
## How strongly each liquid colours a mix. Water only makes coffee a little lighter, milk makes it pale.
const STRENGTH: Dictionary[StringName, float] = {&"water": 0.12, &"milk": 1.0, &"espresso": 2.5}
## The line at the surface, which the player must stop at the mark: 3:1 or more against the empty
## glass and against the drink. It is never ink or berry, because those are the mark.
const SURFACE_ON_WATER := Color("2b5552")
const SURFACE_ON_MILK := Art.OAK_DARK
const SURFACE_ON_COFFEE := Color("45200f")
const ICE_CUBES := 15
## "Continue" opens after this time, so a double tap on "Done" does not skip the words.
const READ_SECONDS := 0.8

const GLASS := Rect2(230, 250, 230, 380)
const POUR_ZONE := Rect2(40, 100, 540, 606)
const SHELF := Rect2(620, 290, 620, 280)
const JUG_FOOT := 500.0
## The glass with its walls, and the stream over it.
const PICTURE := Rect2(212, 190, 266, 480)
## A picture of a jug around its centre, with the foot at y = 75 (tools/paint/under_jug.gdshader).
const JUG_PICTURE := Rect2(-110, -100, 220, 190)


class Layer:
	var liquid: StringName
	var amount := 0.0
	## Softness of the border with the layer below. Grows slowly.
	var soft := 0.006
	var tint: Color

	func _init(p_liquid: StringName) -> void:
		liquid = p_liquid
		tint = LIQUIDS[p_liquid]["tint"]


class Cube:
	var at: Vector2
	var angle: float


var _drink: Drink
var _milk: Milk
## From the bottom to the top.
var _layers: Array[Layer] = []
## The jugs from left to right.
var _shelf: Array[StringName] = []
var _glass_size := 1.0
var _ice: Array[Cube] = []
## The jug in the hand, or empty.
var _jug := &""
var _is_pouring := false
## True after "Done" on a glass with a mistake: the player reads the card.
var _is_served := false
var _wait := 0.0
## 0 to 1: a pour starts thin and stops with a short drip.
var _flow := 0.0
var _clock := 0.0
## Drawn place (xy) and tilt (z) of each jug.
var _jug_pose: Dictionary[StringName, Vector3] = {}

## The live parts of the picture. The card, the shelf and the wall are baked in game/art/build.webp
## (tools/paint/under_build.gdshader), at the places of SHELF, JUG_FOOT and GLASS.
var _jug_pictures: Dictionary[StringName, Texture2D] = {}
var _steam: ColorRect
var _mark: Control

@onready var _stage: Control = %Stage
@onready var _front: Control = %Front
@onready var _liquid: ColorRect = %Liquid
@onready var _instruction: Label = %Instruction
@onready var _message: Label = %Message
@onready var _hint: Label = %Hint
@onready var _done: Button = %Done
@onready var _empty: Button = %Empty


func _ready() -> void:
	Art.backdrop(self, &"build")
	for liquid in LIQUIDS:
		_jug_pictures[liquid] = Art.picture(StringName("jug_%s" % liquid))
	_steam = Art.live(_stage, Rect2(240, 76, 210, 190), preload("res://shaders/steam.gdshader"))
	_mark = Art.layer(_stage, _draw_mark)
	_stage.move_child(_mark, _liquid.get_index() + 1)
	_front.draw.connect(_draw_front)
	_done.pressed.connect(_on_done)
	_empty.pressed.connect(_on_empty)
	_liquid.position = PICTURE.position
	_liquid.size = PICTURE.size
	Art.set_value(_liquid, &"brush", Art.picture(&"brush"))
	Art.set_value(_liquid, &"glass", Vector4(GLASS.position.x, GLASS.position.y, GLASS.end.x, GLASS.end.y))
	Art.set_value(_liquid, &"area", Vector4(PICTURE.position.x, PICTURE.position.y, PICTURE.size.x, PICTURE.size.y))


func _station_begin(params: Dictionary) -> void:
	_drink = params.get("drink", Content.drink("iced_latte"))
	_milk = params.get("milk", Content.milk("whole"))
	var rng := RandomNumberGenerator.new()
	rng.seed = params.get("seed", 0)
	_glass_size = rng.randf_range(0.85, 1.1)
	_shelf.clear()
	for liquid in LIQUIDS:
		_shelf.insert(rng.randi_range(0, _shelf.size()), liquid)
	var hints: Array = HINTS[_drink.id]
	_hint.text = "%s\n%s" % [_drink.name, hints[rng.randi_range(0, hints.size() - 1)]]
	_fill_ice(params.get("cup") as Cup, rng)
	_layers.clear()
	_jug = &""
	_is_pouring = false
	_flow = 0.0
	_is_served = false
	_done.text = "Done"
	_done.accessibility_name = "Done"
	_done.disabled = false
	for liquid in LIQUIDS:
		_jug_pose[liquid] = _jug_goal(liquid)
	_refresh()
	_show()


func _station_input(event: InputEvent) -> void:
	if _is_served:
		return
	var touch := event as InputEventScreenTouch
	var at: Vector2 = event.get("position") - _stage.position
	if touch != null and touch.pressed:
		_is_pouring = false
		for liquid in _shelf:
			if jug_rect(liquid).has_point(at) and liquid != _jug:
				_end_pour()
				_jug = liquid
				feedback.emit(&"jug_pick")
	# The finger can press near the glass, or bring the jug there in one drag.
	var pours := (touch == null or touch.pressed) and _jug != &"" and POUR_ZONE.has_point(at)
	if pours and not _is_pouring:
		feedback.emit(&"pour_start")
	_is_pouring = pours
	_refresh()


func _station_advance(delta: float) -> void:
	_clock += delta
	if _is_served:
		_wait -= delta
		_done.disabled = _wait > 0.0
	_flow = move_toward(_flow, 1.0 if _is_pouring else 0.0, delta / (0.5 if _is_pouring else 0.12))
	if _flow > 0.0:
		_add(_flow * delta * (LIQUIDS[_jug]["rate"] as float))
		_refresh()
	elif not _is_pouring and _seen_layers() < _layers.size():
		_end_pour()
		_refresh()
	for liquid in LIQUIDS:
		_jug_pose[liquid] = _jug_pose[liquid].lerp(_jug_goal(liquid), 1.0 - exp(-delta * 12.0))
	_mix(delta)
	_show()


## A glass sounds higher when it fills.
func loops() -> Dictionary[StringName, Vector2]:
	if _flow <= 0.0 or level() >= 1.0:
		return {}
	return {&"glass_fill": Vector2(_flow, lerpf(0.85, 1.35, level()))}


func _assist_values() -> Dictionary:
	return {"layers_correct": _drink.layers.size(), "layers_total": _drink.layers.size()}


## The height of the drink in the glass.
func level() -> float:
	return _height_of(_layers.size())


## The height where the picked liquid reaches `share` of its amount.
func mark_level(share := 1.0) -> float:
	var under := _layers.size()
	if under > 0 and _layers[-1].liquid == _jug:
		under -= 1
	return minf(_height_of(under) + _amount(_jug) * share, 1.0)


## The touch area of a jug.
func jug_rect(liquid: StringName) -> Rect2:
	var slot := Vector2(SHELF.size.x / _shelf.size(), SHELF.size.y)
	return Rect2(SHELF.position + Vector2(slot.x * _shelf.find(liquid), 0), slot)


func jug_name(liquid: StringName) -> String:
	return _milk.name if liquid == &"milk" else LIQUIDS[liquid]["title"] as String


# --- The puzzle ---

func _amount(liquid: StringName) -> float:
	return (LIQUIDS[liquid]["amount"] as float) * _glass_size


## The top of the lowest `count` layers.
func _height_of(count: int) -> float:
	var height := 0.0
	for index in count:
		height += _layers[index].amount
	return height


func _add(amount: float) -> void:
	if _layers.is_empty() or _layers[-1].liquid != _jug:
		if _layers.size() == MAX_LAYERS:
			return
		_layers.append(Layer.new(_jug))
	_layers[-1].amount += minf(amount, 1.0 - level())


func _end_pour() -> void:
	_is_pouring = false
	_flow = 0.0
	_layers.resize(_seen_layers())


## The number of layers without a drop on top. Only the top layer can be a drop.
func _seen_layers() -> int:
	var has_drop := not _layers.is_empty() and _layers[-1].amount < MIN_LAYER
	return _layers.size() - int(has_drop)


## Too much is more than 0, too little is less.
func _mark_error(layer: Layer) -> float:
	return layer.amount - _amount(layer.liquid)


func _is_on_mark(layer: Layer) -> bool:
	return absf(_mark_error(layer)) <= MARK_WINDOW * tolerance_scale


func _on_done() -> void:
	_end_pour()
	# The same limit as the success cue, so the words and the sound agree.
	if _quality() < ASSIST_QUALITY and not _is_served:
		_serve(_mistake())
		return
	var correct := 0
	for index in mini(_layers.size(), _drink.layers.size()):
		correct += int(_layers[index].liquid == _drink.layers[index] and _is_on_mark(_layers[index]))
	_finish(_quality(), {"layers_correct": correct, "layers_total": _drink.layers.size()})


## The score of the worst layer. A wrong, missing or extra layer makes a different drink: 0.
func _quality() -> float:
	if _layers.size() != _drink.layers.size():
		return 0.0
	var worst := 1.0
	for index in _layers.size():
		var is_right := _layers[index].liquid == _drink.layers[index]
		worst = minf(worst, window_score(_mark_error(_layers[index]), MARK_WINDOW) if is_right else 0.0)
	return worst


## The first mistake from the bottom, in words, or "".
func _mistake() -> String:
	for index in maxi(_layers.size(), _drink.layers.size()):
		if index >= _layers.size():
			return "The %s is missing." % _drink.layers[index]
		var layer := _layers[index]
		if index >= _drink.layers.size():
			if layer.liquid in _drink.layers:
				return "There is too much %s in this drink." % layer.liquid
			return "The %s does not belong in this drink." % layer.liquid
		if layer.liquid != _drink.layers[index]:
			return "There is %s where %s should be." % [layer.liquid, _drink.layers[index]]
		if not _is_on_mark(layer):
			return "The %s %s its mark." % [layer.liquid, "goes over" if _mark_error(layer) > 0.0 else "stops under"]
	return ""


func _serve(mistake: String) -> void:
	_is_served = true
	_wait = READ_SECONDS
	_jug = &""
	_hint.text = "%s\n%s" % [_drink.name, mistake]
	_done.text = "Continue"
	_done.accessibility_name = "Continue"
	_done.disabled = true
	_refresh()


func _on_empty() -> void:
	_layers.clear()
	_is_pouring = false
	_flow = 0.0
	feedback.emit(&"glass_empty")
	_refresh()


func _refresh() -> void:
	_done.visible = not assist and _seen_layers() > 0
	_empty.visible = _done.visible and not _is_served
	_instruction.visible = not assist and not _is_served
	_message.text = "" if _is_served else _comment()


## What the player sees in the glass, in words. It does not say if the drink is right.
func _comment() -> String:
	var count := _seen_layers()
	if count == 0:
		return ""
	var top := _layers[count - 1]
	if _mark_error(top) > MARK_WINDOW * tolerance_scale:
		return "That is over the mark. You can empty the glass and start again."
	var words: Array[String] = []
	if count > 1:
		words.append(COMMENTS[top.liquid][_layers[count - 2].liquid] as String)
	if _is_on_mark(top):
		words.append("Filled to the mark.")
	return " ".join(words)


## The borders become soft. What falls on another liquid (not espresso) becomes one colour with it.
func _mix(delta: float) -> void:
	for index in range(1, _seen_layers()):
		var layer := _layers[index]
		var goal := SOFT_MIXED
		if layer.liquid == &"espresso":
			goal = SOFT_ON_WATER if _layers[index - 1].liquid == &"water" else SOFT_ON_MILK
		else:
			var blend := Color(0, 0, 0, 0)
			var weight := 0.0
			for other: Layer in _layers.slice(0, index + 1):
				var part := other.amount * STRENGTH[other.liquid]
				blend += (LIQUIDS[other.liquid]["tint"] as Color) * part
				weight += part
			blend = _warm(blend / weight)
			for other: Layer in _layers.slice(0, index + 1):
				other.tint = other.tint.lerp(blend, 1.0 - exp(-delta * 0.9))
		layer.soft = lerpf(layer.soft, goal, 1.0 - exp(-delta * 0.7))


# --- The picture ---

## A plain average of coffee and milk looks grey. Real milky coffee is caramel.
func _warm(color: Color) -> Color:
	var middle := 4.0 * color.v * (1.0 - color.v)
	return Color(color.r + 0.12 * middle, color.g + 0.03 * middle, color.b - 0.08 * middle, color.a)


func _surface_color() -> Color:
	var top := _layers[-1].tint if not _layers.is_empty() else Color.TRANSPARENT
	if top.a < 0.7:
		return SURFACE_ON_WATER
	return SURFACE_ON_MILK if top.get_luminance() > 0.7 else SURFACE_ON_COFFEE


func _show() -> void:
	var tops := PackedFloat32Array()
	var blends := PackedFloat32Array()
	var tints := PackedColorArray()
	for index in MAX_LAYERS:
		var has_layer := index < _layers.size()
		tops.append(_height_of(index + 1) if has_layer else 0.0)
		blends.append(_layers[index].soft if has_layer else 0.01)
		tints.append(_layers[index].tint if has_layer else Color.TRANSPARENT)
	var paint := _liquid.material as ShaderMaterial
	paint.set_shader_parameter("count", _layers.size())
	paint.set_shader_parameter("tops", tops)
	paint.set_shader_parameter("blends", blends)
	paint.set_shader_parameter("tints", tints)
	var seen := _seen_layers()
	var has_crema := seen > 0 and _layers[seen - 1].liquid == &"espresso"
	paint.set_shader_parameter("crema", minf(_layers[seen - 1].amount / 0.08, 1.0) if has_crema else 0.0)
	paint.set_shader_parameter("surface", _surface_color())
	paint.set_shader_parameter("stir", _flow)
	paint.set_shader_parameter("stream", (4.0 if _jug == &"espresso" else 8.0) * (0.35 + 0.65 * _flow) if _flow > 0.0 else 0.0)
	if _flow > 0.0:
		paint.set_shader_parameter("stream_tint", LIQUIDS[_jug]["tint"])
	var cubes := PackedVector3Array()
	for index in _ice.size():
		var cube := _ice[index]
		# Ice under the surface moves a little.
		var is_wet := _glass_y(level()) < GLASS.position.y + cube.at.y
		var bob := sin(_clock * 1.4 + index * 1.9) * (2.5 if is_wet and not Art.is_calm else 0.0)
		cubes.append(Vector3(GLASS.position.x + cube.at.x, GLASS.position.y + cube.at.y + bob, cube.angle + bob * 0.01))
	paint.set_shader_parameter("cube_count", cubes.size())
	cubes.resize(ICE_CUBES)
	paint.set_shader_parameter("cubes", cubes)
	Art.set_value(_steam, &"amount", 0.8 * level() if _ice.is_empty() else 0.0)
	_mark.queue_redraw()
	_front.queue_redraw()


## The ice from the ice step, or a full glass of ice.
func _fill_ice(cup: Cup, rng: RandomNumberGenerator) -> void:
	_ice.clear()
	if &"ice" not in _drink.steps:
		return
	var done := cup.result(&"ice") if cup != null else null
	var share: float = done.values.get("fill", 1.0) if done != null else 1.0
	for index in roundi(ICE_CUBES * share):
		var cube := Cube.new()
		cube.at = Vector2(42 + 73 * (index % 3), GLASS.size.y - 40 - 62 * floorf(index / 3.0))
		cube.at += Vector2(rng.randf_range(-6, 6), rng.randf_range(-6, 6))
		cube.angle = rng.randf_range(-0.35, 0.35)
		_ice.append(cube)


func _jug_goal(liquid: StringName) -> Vector3:
	if liquid != _jug:
		return Vector3(jug_rect(liquid).get_center().x + 8.0, JUG_FOOT - 75.0, 0.0)
	var tilt := -0.25 - 0.55 * _flow
	var lip := (LIQUIDS[liquid]["lip"] as Vector2).rotated(tilt)
	var spout := Vector2(GLASS.get_center().x, GLASS.position.y - 52.0 - 50.0 * (1.0 - _flow)) - lip
	return Vector3(spout.x, spout.y, tilt)


func _glass_y(height: float) -> float:
	return GLASS.end.y - height * GLASS.size.y


func _draw_front() -> void:
	if _drink == null:
		return
	var font := get_theme_default_font()
	if _jug != &"":
		_front.draw_string(font, Vector2(20, mark_band().get_center().y + 9), "Fill to here", HORIZONTAL_ALIGNMENT_RIGHT, 160, 26, Art.BERRY)
	for liquid in _shelf:
		var place := jug_rect(liquid)
		if liquid != _jug:
			Art.shadow(_front, Vector2(_jug_pose[liquid].x + 12, JUG_FOOT - 1), Vector2(86, 12), 0.95)
		_front.draw_string(font, Vector2(place.position.x, JUG_FOOT + 48), jug_name(liquid), HORIZONTAL_ALIGNMENT_CENTER, place.size.x, 26, Art.INK)
	for liquid in _shelf:
		var pose := _jug_pose[liquid]
		_front.draw_set_transform(Vector2(pose.x, pose.y), pose.z)
		if _jug_pictures[liquid] != null:
			_front.draw_texture_rect(_jug_pictures[liquid], JUG_PICTURE, false)
		else:
			_front.draw_rect(Rect2(-40, -30, 80, 105), Art.TEAL)
	_front.draw_set_transform(Vector2.ZERO)


## The window of a good pour of the picked liquid. The mark is in its middle.
func mark_band() -> Rect2:
	var half := MARK_WINDOW * tolerance_scale * GLASS.size.y
	return Rect2(GLASS.position.x, _glass_y(mark_level()) - half, GLASS.size.x, half * 2.0)


## Two dark lines with a pale edge show the window of a good pour, so they show on milk, coffee and
## crema. The target is in the middle, at both walls, so that the drink stays in view.
func _draw_mark(on: CanvasItem) -> void:
	if _jug == &"":
		return
	var band := mark_band()
	var y := band.get_center().y
	for edge: float in [band.position.y, band.end.y]:
		on.draw_line(Vector2(band.position.x, edge), Vector2(band.end.x, edge), Color(Art.PAPER, 0.85), 5.5)
		on.draw_line(Vector2(band.position.x, edge), Vector2(band.end.x, edge), Art.INK, 2.5)
	# The words stand on a strip of paper, because the wall has tiles there.
	Art.stroke(on, Vector2(28, y), Vector2(186, y), 40.0, Art.PAPER)
	for side: Vector2 in [Vector2(band.position.x - 11, -20), Vector2(band.end.x + 11, 20)]:
		for grow: Array in [[4.0, Art.PAPER], [0.0, Art.BERRY]]:
			var more: float = grow[0]
			var back := side.x + side.y + signf(side.y) * more
			Art.fill(on, [Vector2(side.x - signf(side.y) * more, y), Vector2(back, y - 13 - more), Vector2(back, y + 13 + more)], grow[1] as Color)
	Art.mark(on, Vector2(band.position.x + 5, y), Vector2(band.position.x + 52, y))
	Art.mark(on, Vector2(band.end.x - 52, y), Vector2(band.end.x - 5, y))
