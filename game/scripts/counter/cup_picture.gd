class_name CupPicture
extends Control
## The finished drink, drawn from its Cup: the milk, the layers and the latte art. The accessible
## name says the same in words. The cup is baked (tools/paint/under_cup.gdshader), the drink is live.
##
## ponytail: the build step reports only how many layers are right, so a glass with any mistake is
## drawn mixed. Draw the real layers when BuildStation reports them.

const CREMA_EDGE := Color(0.46, 0.25, 0.12)
const FILTER_COFFEE := Color(0.36, 0.16, 0.08)
const LATTE := Color(0.66, 0.41, 0.23)
const ICE := Color(0.93, 0.98, 0.98, 0.5)
## From the middle of a cube to its farthest corner, with the line around it.
const ICE_REACH := 25.0
## The drawing is made for this size and scales with the control. The pictures reach over it.
const BASE := Vector2(260, 260)
## The middle of the rim, and how much of the rim the drink fills.
const TOP := Vector2(130, 118)
const FULL := 0.88
## The inside of a glass: half its width at the top and at the floor.
const GLASS_HALF := Vector2(60, 54)
const GLASS_FLOOR := 226.0

var _cup: Cup
var _porcelain: Texture2D
var _glass: Texture2D
## The place of the one that is there.
var _picture_place: Rect2
var _live: Control
var _front: Control
var _steam: ColorRect


func _init() -> void:
	_live = Art.layer(self, _draw_drink)
	_front = Art.layer(self, _draw_front, false)
	_steam = Art.live(self, Rect2(), preload("res://shaders/steam.gdshader"))
	move_child(_steam, -1)
	Art.set_value(_steam, &"amount", 0.75)
	# Tall, thin strands. With square clouds the steam was a white spot in the air.
	Art.set_value(_steam, &"tile", Vector2(1.5, 0.12))
	resized.connect(_place_steam)


func show_cup(cup: Cup) -> void:
	_cup = cup
	accessibility_name = _words()
	var drink := Content.drink(cup.drink_id)
	_porcelain = null
	_glass = null
	var picture: StringName
	if not drink.layers.is_empty():
		picture = &"glass_tall" if &"ice" in drink.steps else &"glass_short"
		_glass = Art.picture(picture)
	else:
		picture = &"cup_latte" if &"latte_art" in drink.steps else (&"cup_mug" if &"v60" in drink.steps else &"cup_espresso")
		_porcelain = Art.picture(picture)
	_picture_place = Art.place(picture)
	_steam.visible = not &"ice" in drink.steps
	queue_redraw()
	_live.queue_redraw()
	_front.queue_redraw()


## A perfect cup of this drink, for the recipe book.
func show_recipe(drink: Drink) -> void:
	var cup := Cup.new(drink.id, "", Content.milks()[0].id if drink.uses_milk else "")
	if &"latte_art" in drink.steps:
		cup.record(&"latte_art", StepResult.new(1.0, {"pattern": "heart", "match": 1.0}))
	show_cup(cup)


func _words() -> String:
	var words := Content.drink(_cup.drink_id).name
	if _cup.milk_id != "":
		words += " with " + Content.milk(_cup.milk_id).name.to_lower()
	if _pattern() != "":
		words += " and a %s on top" % _pattern()
	return words


func _pattern() -> String:
	var pour := _cup.result(&"latte_art")
	return pour.values["pattern"] if pour != null else ""


func _foam() -> Color:
	return LatteArtStation.DAIRY_FOAM if _cup.milk_id == "" or Content.milk(_cup.milk_id).dairy else LatteArtStation.PLANT_FOAM


func _grow() -> float:
	return minf(size.x / BASE.x, size.y / BASE.y)


func _place(on: CanvasItem) -> void:
	on.draw_set_transform((size - BASE * _grow()) / 2.0, 0.0, Vector2.ONE * _grow())


func _place_steam() -> void:
	_steam.position = (size - BASE * _grow()) / 2.0 + Vector2(22, -44) * _grow()
	_steam.size = Vector2(216, 144) * _grow()


func _draw() -> void:
	if _cup == null:
		return
	_place(self)
	if _porcelain != null:
		draw_texture_rect(_porcelain, _picture_place, false)
	elif _glass != null:
		Art.shadow(self, Vector2(142, 236), Vector2(96, 19), 0.75)


func _draw_front(on: CanvasItem) -> void:
	_place(on)
	if _glass != null:
		on.draw_texture_rect(_glass, _picture_place, false)


func _draw_drink(on: CanvasItem) -> void:
	if _cup == null:
		return
	_place(on)
	var drink := Content.drink(_cup.drink_id)
	if not drink.layers.is_empty():
		_draw_layers(on, drink)
	elif &"latte_art" in drink.steps:
		_draw_surface(on, Vector2(104, 52), LATTE, CREMA_EDGE)
		_draw_latte_art(on, Vector2(104, 52) * FULL)
	elif &"v60" in drink.steps:
		_draw_surface(on, Vector2(84, 32), FILTER_COFFEE, Art.COFFEE)
	else:
		_draw_surface(on, Vector2(62, 25), Art.CREMA, CREMA_EDGE)


## The drink in a porcelain cup: a dark edge, and more light at the lower left.
func _draw_surface(on: CanvasItem, rim: Vector2, color: Color, edge: Color) -> void:
	var at := TOP + Vector2(0, 3)
	Art.ellipse(on, at, rim * FULL, edge)
	Art.ellipse(on, at + Vector2(0, 0.5), rim * (FULL - 0.035), edge.lerp(color, 0.55))
	Art.ellipse(on, at + Vector2(0, 1), rim * (FULL - 0.075), color)
	Art.shadow(on, at + Vector2(rim.x * 0.30, -rim.y * 0.30), rim * 0.62, 0.30)
	Art.light(on, at + Vector2(-rim.x * 0.22, rim.y * 0.22), rim * 0.66, 0.38)


## The outline of the pattern that the player poured. A free pour without a pattern is a soft spot.
func _draw_latte_art(on: CanvasItem, radius: Vector2) -> void:
	var at := TOP + Vector2(0, 3)
	if _pattern() == "":
		for i in 6:
			Art.ellipse(on, at, radius * (0.62 - i * 0.018), LATTE.lerp(_foam(), (i + 1) / 6.0))
		return
	var numbers: Array = PourGuide.OUTLINES[_pattern()]
	# The foam runs a little into the coffee.
	for step in 5:
		var outline := PackedVector2Array()
		for i in range(0, numbers.size(), 2):
			outline.append(at + Vector2(numbers[i] as float, (numbers[i + 1] as float) - 0.08) * radius * (1.24 - step * 0.01))
		Art.fill(on, outline, LATTE.lerp(_foam(), (step + 1) / 5.0))
	# The brown lines between the leaves.
	var lines: int = {"tulip": 2, "rosetta": 4}.get(_pattern(), 0)
	for i in lines:
		var y := lerpf(-0.42, 0.22, i / maxf(lines - 1.0, 1.0))
		var leaf := PackedVector2Array()
		for k in 9:
			var x := lerpf(-1.0, 1.0, k / 8.0)
			leaf.append(at + Vector2(x * lerpf(0.42, 0.26, i / float(lines)), y + 0.16 * (1.0 - x * x)) * radius * 1.2)
		on.draw_polyline(leaf, LATTE, 4.0, true)


## The layers in a glass, from the bottom. Where milk and coffee meet, they mix a little.
func _draw_layers(on: CanvasItem, drink: Drink) -> void:
	var has_ice := &"ice" in drink.steps
	var top := 52.0 if has_ice else 100.0
	var build := _cup.result(&"build")
	var is_mixed: bool = build != null and build.values["layers_correct"] < build.values["layers_total"]
	var full := 0.0
	for layer in drink.layers:
		full += BuildRules.LIQUIDS[layer]["amount"]
	var low := GLASS_FLOOR
	var color := Color.TRANSPARENT
	for layer in drink.layers:
		var below := color
		color = _foam() if layer == &"milk" else BuildRules.LIQUIDS[layer]["tint"]
		if is_mixed:
			color = LATTE if &"milk" in drink.layers else Art.COFFEE.lerp(Art.CREMA, 0.16)
		var high: float = low - (GLASS_FLOOR - top) * (BuildRules.LIQUIDS[layer]["amount"] as float) / full
		_draw_part(on, low, high, color, color, low == GLASS_FLOOR)
		if below.a > 0.0 and not is_mixed:
			_draw_part(on, low + 13.0, low - 17.0, below, color, false)
		low = high
	# Shade on the right side, light on the left side, and the surface.
	for side: float in [-1.0, 1.0]:
		var tone := Color(Art.HONEY, 0.22) if side < 0.0 else Color(Art.PLUM, 0.38)
		var none := Color(tone, 0.0)
		on.draw_polygon([_wall(top, side), _wall(GLASS_FLOOR, side), _wall(GLASS_FLOOR, side * 0.45), _wall(top, side * 0.45)], [tone, tone, none, none])
	var surface := Art.sunny(color) if is_mixed else Art.CREMA.lerp(color, 0.55 if has_ice else 0.0)
	Art.ellipse(on, Vector2(TOP.x, top), Vector2(_wall(top, 1.0).x - TOP.x, 8.0), surface.lerp(color, 0.35))
	Art.ellipse(on, Vector2(TOP.x - 3, top + 1), Vector2(_wall(top, 1.0).x - TOP.x - 9, 5.5), surface)
	if not has_ice:
		return
	for i in 7:
		var at := Vector2(104 + (i % 2) * 50 + 6 * (i % 3), 60 + i * 23)
		# No corner of a cube goes through the glass.
		at.x = clampf(at.x, _wall(at.y, -1.0).x + ICE_REACH, _wall(at.y, 1.0).x - ICE_REACH)
		_draw_ice(on, at, 0.4 * (i % 3) - 0.3)


## A part of the glass between two heights, with a colour at the bottom and one at the top.
func _draw_part(on: CanvasItem, low: float, high: float, bottom: Color, top: Color, is_round: bool) -> void:
	var points := PackedVector2Array([_wall(high, -1.0), _wall(high, 1.0)])
	var tones := PackedColorArray([top, top])
	for i in 13:
		var x := 1.0 - i / 6.0
		points.append(_wall(low, x) + Vector2(0, 6.0 * sqrt(1.0 - x * x) if is_round else 0.0))
		tones.append(bottom)
	on.draw_polygon(points, tones)


## On the inside of the glass, `side` is from -1 (left) to 1 (right).
func _wall(y: float, side: float) -> Vector2:
	return Vector2(TOP.x + side * lerpf(GLASS_HALF.x, GLASS_HALF.y, inverse_lerp(40.0, GLASS_FLOOR, y)), y)


func _draw_ice(on: CanvasItem, at: Vector2, angle: float) -> void:
	var corners := PackedVector2Array()
	for i in 24:
		var way := Vector2.from_angle(TAU * i / 24.0)
		# Between a circle and a square.
		corners.append(at + (way * 19.0 / pow(pow(absf(way.x), 5.0) + pow(absf(way.y), 5.0), 0.2)).rotated(angle))
	Art.fill(on, corners, ICE)
	corners.append(corners[0])
	on.draw_polyline(corners, Color(0.16, 0.28, 0.27, 0.6), 4.5, true)
	on.draw_polyline(corners, Color(1, 1, 1, 0.55), 2.0, true)
	Art.stroke(on, at + Vector2(-11, -10).rotated(angle), at + Vector2(-11, 7).rotated(angle), 4.0, Color(1, 1, 1, 0.75))
