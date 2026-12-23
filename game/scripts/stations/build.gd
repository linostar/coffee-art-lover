class_name BuildStation
extends Station
## The build step: pick a jug, hold to pour its liquid up to the mark, and get the order right.
## The order is Drink.layers. The card gives only a riddle, and the words describe only what the
## eye sees. After "Done" the glass is fixed, and the card names the first mistake. BuildRules has the
## layers and the score.
##
## All positions are in stage coordinates: a 1280x720 area in the centre of the screen.
## Heights in the glass are 0 (bottom) to 1 (full).

## The point of each jug where the liquid leaves it.
const LIPS: Dictionary[StringName, Vector2] = {&"water": Vector2(-84, -52), &"milk": Vector2(-68, -66), &"espresso": Vector2(-48, -26)}
## The upper liquid, then the liquid under it.
const COMMENTS: Dictionary[StringName, Dictionary] = {
	&"espresso": {&"milk": "The coffee floats on the milk.", &"water": "The coffee floats on the water."},
	&"milk": {&"espresso": "The milk falls through the coffee and they mix.", &"water": "The milk and the water mix."},
	&"water": {&"espresso": "The water falls through the coffee and they mix.", &"milk": "The milk and the water mix."},
}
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


class Cube:
	var at: Vector2
	var angle: float


## The glass and the jugs, null before begin().
var rules: BuildRules

var _drink: Drink
var _milk: Milk
var _ice: Array[Cube] = []
## True after "Done" on a glass with a mistake: the player reads the card.
var _is_served := false
var _wait := 0.0
var _clock := 0.0
## Drawn place (xy) and tilt (z) of each jug.
var _jug_pose: Dictionary[StringName, Vector3] = {}

## The live parts of the picture. The card, the shelf and the wall are baked in game/art/build.webp
## (tools/paint/under_build.gdshader), at the places of SHELF, JUG_FOOT and GLASS.
var _jug_pictures: Dictionary[StringName, Texture2D] = {}
## Around the centre of the jug, with the foot at y = 75 (tools/paint/under_jug.gdshader).
var _jug_places: Dictionary[StringName, Rect2] = {}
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
	for liquid in BuildRules.LIQUIDS:
		var picture := StringName("jug_%s" % liquid)
		_jug_pictures[liquid] = Art.picture(picture)
		_jug_places[liquid] = Art.place(picture)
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
	rules = BuildRules.new(_drink, rng)
	_hint.text = _drink.name
	if not _drink.riddles.is_empty():
		_hint.text += "\n" + _drink.riddles[rng.randi_range(0, _drink.riddles.size() - 1)]
	_fill_ice(params.get("cup") as Cup, rng)
	_is_served = false
	_done.text = "Done"
	_done.accessibility_name = "Done"
	_done.disabled = false
	for liquid in BuildRules.LIQUIDS:
		_jug_pose[liquid] = _jug_goal(liquid)
	_refresh()
	_show()


func _station_input(event: InputEvent) -> void:
	if _is_served:
		return
	var touch := event as InputEventScreenTouch
	var at: Vector2 = event.get("position") - _stage.position
	if touch != null and touch.pressed:
		rules.is_pouring = false
		for liquid in rules.shelf:
			if jug_rect(liquid).has_point(at) and liquid != rules.jug:
				rules.end_pour()
				rules.jug = liquid
				feedback.emit(&"jug_pick")
	# The finger can press near the glass, or bring the jug there in one drag.
	var pours := (touch == null or touch.pressed) and rules.jug != &"" and POUR_ZONE.has_point(at)
	if pours and not rules.is_pouring:
		feedback.emit(&"pour_start")
	rules.is_pouring = pours
	_refresh()


func _station_advance(delta: float) -> void:
	_clock += delta
	if _is_served:
		_wait -= delta
		_done.disabled = _wait > 0.0
	if rules.advance(delta):
		_refresh()
	for liquid in BuildRules.LIQUIDS:
		_jug_pose[liquid] = _jug_pose[liquid].lerp(_jug_goal(liquid), 1.0 - exp(-delta * 12.0))
	_show()


## A glass sounds higher when it fills.
func loops() -> Dictionary[StringName, Vector2]:
	if rules.flow <= 0.0 or rules.level() >= 1.0:
		return {}
	return {&"glass_fill": Vector2(rules.flow, lerpf(0.85, 1.35, rules.level()))}


func _assist_values() -> Dictionary:
	return {"layers_correct": _drink.layers.size(), "layers_total": _drink.layers.size()}


## The touch area of a jug.
func jug_rect(liquid: StringName) -> Rect2:
	var slot := Vector2(SHELF.size.x / rules.shelf.size(), SHELF.size.y)
	return Rect2(SHELF.position + Vector2(slot.x * rules.shelf.find(liquid), 0), slot)


func jug_name(liquid: StringName) -> String:
	return _milk.name if liquid == &"milk" else BuildRules.LIQUIDS[liquid]["title"] as String


# --- The words ---

func _on_done() -> void:
	rules.end_pour()
	# The same limit as the success cue, so the words and the sound agree.
	if rules.quality(tolerance_scale) < ASSIST_QUALITY and not _is_served:
		_serve(rules.mistake(tolerance_scale))
		return
	_finish(rules.quality(tolerance_scale), {"layers_correct": rules.correct_layers(tolerance_scale), "layers_total": _drink.layers.size()})


func _serve(mistake: String) -> void:
	_is_served = true
	_wait = READ_SECONDS
	rules.jug = &""
	_hint.text = "%s\n%s" % [_drink.name, mistake]
	_done.text = "Continue"
	_done.accessibility_name = "Continue"
	_done.disabled = true
	_refresh()


func _on_empty() -> void:
	rules.empty()
	feedback.emit(&"glass_empty")
	_refresh()


func _refresh() -> void:
	_done.visible = not assist and rules.seen_layers() > 0
	_empty.visible = _done.visible and not _is_served
	_instruction.visible = not assist and not _is_served
	_message.text = "" if _is_served else _comment()


## What the player sees in the glass, in words. It does not say if the drink is right.
func _comment() -> String:
	var count := rules.seen_layers()
	if count == 0:
		return ""
	var top := rules.layers[count - 1]
	if rules.mark_error(top) > BuildRules.MARK_WINDOW * tolerance_scale:
		return "That is over the mark. You can empty the glass and start again."
	var words: Array[String] = []
	if count > 1:
		words.append(COMMENTS[top.liquid][rules.layers[count - 2].liquid] as String)
	if rules.is_on_mark(top, tolerance_scale):
		words.append("Filled to the mark.")
	return " ".join(words)


# --- The picture ---

func _surface_color() -> Color:
	var top := rules.layers[-1].tint if not rules.layers.is_empty() else Color.TRANSPARENT
	if top.a < 0.7:
		return SURFACE_ON_WATER
	return SURFACE_ON_MILK if top.get_luminance() > 0.7 else SURFACE_ON_COFFEE


func _show() -> void:
	var tops := PackedFloat32Array()
	var blends := PackedFloat32Array()
	var tints := PackedColorArray()
	for index in BuildRules.MAX_LAYERS:
		var has_layer := index < rules.layers.size()
		tops.append(rules.height_of(index + 1) if has_layer else 0.0)
		blends.append(rules.layers[index].soft if has_layer else 0.01)
		tints.append(rules.layers[index].tint if has_layer else Color.TRANSPARENT)
	var paint := _liquid.material as ShaderMaterial
	paint.set_shader_parameter("count", rules.layers.size())
	paint.set_shader_parameter("tops", tops)
	paint.set_shader_parameter("blends", blends)
	paint.set_shader_parameter("tints", tints)
	var seen := rules.seen_layers()
	var has_crema := seen > 0 and rules.layers[seen - 1].liquid == &"espresso"
	paint.set_shader_parameter("crema", minf(rules.layers[seen - 1].amount / 0.08, 1.0) if has_crema else 0.0)
	paint.set_shader_parameter("surface", _surface_color())
	paint.set_shader_parameter("stir", rules.flow)
	paint.set_shader_parameter("stream", (4.0 if rules.jug == &"espresso" else 8.0) * (0.35 + 0.65 * rules.flow) if rules.flow > 0.0 else 0.0)
	if rules.flow > 0.0:
		paint.set_shader_parameter("stream_tint", BuildRules.LIQUIDS[rules.jug]["tint"])
	var cubes := PackedVector3Array()
	for index in _ice.size():
		var cube := _ice[index]
		# Ice under the surface moves a little.
		var is_wet := _glass_y(rules.level()) < GLASS.position.y + cube.at.y
		var bob := sin(_clock * 1.4 + index * 1.9) * (2.5 if is_wet and not Art.is_calm else 0.0)
		cubes.append(Vector3(GLASS.position.x + cube.at.x, GLASS.position.y + cube.at.y + bob, cube.angle + bob * 0.01))
	paint.set_shader_parameter("cube_count", cubes.size())
	cubes.resize(ICE_CUBES)
	paint.set_shader_parameter("cubes", cubes)
	Art.set_value(_steam, &"amount", 0.8 * rules.level() if _ice.is_empty() else 0.0)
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
	if liquid != rules.jug:
		return Vector3(jug_rect(liquid).get_center().x + 8.0, JUG_FOOT - 75.0, 0.0)
	var tilt := -0.25 - 0.55 * rules.flow
	var lip := LIPS[liquid].rotated(tilt)
	var spout := Vector2(GLASS.get_center().x, GLASS.position.y - 52.0 - 50.0 * (1.0 - rules.flow)) - lip
	return Vector3(spout.x, spout.y, tilt)


func _glass_y(height: float) -> float:
	return GLASS.end.y - height * GLASS.size.y


func _draw_front() -> void:
	if _drink == null:
		return
	var font := get_theme_default_font()
	if rules.jug != &"":
		_front.draw_string(font, Vector2(20, mark_band().get_center().y + 9), "Fill to here", HORIZONTAL_ALIGNMENT_RIGHT, 160, 26, Art.BERRY)
	for liquid in rules.shelf:
		var place := jug_rect(liquid)
		if liquid != rules.jug:
			Art.shadow(_front, Vector2(_jug_pose[liquid].x + 12, JUG_FOOT - 1), Vector2(86, 12), 0.95)
		_front.draw_string(font, Vector2(place.position.x, JUG_FOOT + 48), jug_name(liquid), HORIZONTAL_ALIGNMENT_CENTER, place.size.x, 26, Art.INK)
	for liquid in rules.shelf:
		var pose := _jug_pose[liquid]
		_front.draw_set_transform(Vector2(pose.x, pose.y), pose.z)
		if _jug_pictures[liquid] != null:
			_front.draw_texture_rect(_jug_pictures[liquid], _jug_places[liquid], false)
		else:
			_front.draw_rect(Rect2(-40, -30, 80, 105), Art.TEAL)
	_front.draw_set_transform(Vector2.ZERO)


## The window of a good pour of the picked liquid. The mark is in its middle.
func mark_band() -> Rect2:
	var half := BuildRules.MARK_WINDOW * tolerance_scale * GLASS.size.y
	return Rect2(GLASS.position.x, _glass_y(rules.mark_level()) - half, GLASS.size.x, half * 2.0)


## Two dark lines with a pale edge show the window of a good pour, so they show on milk, coffee and
## crema. The target is in the middle, at both walls, so that the drink stays in view.
func _draw_mark(on: CanvasItem) -> void:
	if rules == null or rules.jug == &"":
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
