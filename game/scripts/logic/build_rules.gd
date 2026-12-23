class_name BuildRules
extends RefCounted
## The glass of the build step: the layers and their amounts, how they mix, the score and the first
## mistake. Pure logic, no nodes. The order is Drink.layers.
##
## Heights in the glass are 0 (bottom) to 1 (full). `tolerance` multiplies the window of a mark.

## Real cause and effect: espresso floats, and all that falls on espresso mixes with it.
## `amount` is the height of the layer, `rate` the height poured in one second, `tint` the colour
## that a mix starts from.
const LIQUIDS: Dictionary[StringName, Dictionary] = {
	&"water": {"title": "Hot water", "amount": 0.58, "rate": 0.24, "tint": Color(0.87, 0.86, 0.71, 0.42)},
	&"milk": {"title": "Milk", "amount": 0.52, "rate": 0.22, "tint": Color(0.98, 0.95, 0.89)},
	&"espresso": {"title": "Espresso", "amount": 0.2, "rate": 0.1, "tint": Color(0.26, 0.13, 0.07)},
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


class Layer:
	var liquid: StringName
	var amount := 0.0
	## Softness of the border with the layer below. Grows slowly.
	var soft := 0.006
	var tint: Color

	func _init(p_liquid: StringName) -> void:
		liquid = p_liquid
		tint = LIQUIDS[p_liquid]["tint"]


## From the bottom to the top.
var layers: Array[Layer] = []
## The jugs from left to right.
var shelf: Array[StringName] = []
var glass_size: float
## The jug in the hand, or empty.
var jug := &""
var is_pouring := false
## 0 to 1: a pour starts thin and stops with a short drip.
var flow := 0.0

var _drink: Drink


func _init(drink: Drink, rng: RandomNumberGenerator) -> void:
	_drink = drink
	glass_size = rng.randf_range(0.85, 1.1)
	for liquid in LIQUIDS:
		shelf.insert(rng.randi_range(0, shelf.size()), liquid)


## Pours and mixes. True when the amounts in the glass can be different.
func advance(delta: float) -> bool:
	var has_changed := false
	flow = move_toward(flow, 1.0 if is_pouring else 0.0, delta / (0.5 if is_pouring else 0.12))
	if flow > 0.0:
		add(flow * delta * (LIQUIDS[jug]["rate"] as float))
		has_changed = true
	elif not is_pouring and seen_layers() < layers.size():
		end_pour()
		has_changed = true
	_mix(delta)
	return has_changed


## The height of the drink in the glass.
func level() -> float:
	return height_of(layers.size())


## The height where the picked liquid reaches `share` of its amount.
func mark_level(share := 1.0) -> float:
	var under := layers.size()
	if under > 0 and layers[-1].liquid == jug:
		under -= 1
	return minf(height_of(under) + amount_of(jug) * share, 1.0)


func amount_of(liquid: StringName) -> float:
	return (LIQUIDS[liquid]["amount"] as float) * glass_size


## The top of the lowest `count` layers.
func height_of(count: int) -> float:
	var height := 0.0
	for index in count:
		height += layers[index].amount
	return height


## Adds the liquid of the picked jug.
func add(amount: float) -> void:
	if layers.is_empty() or layers[-1].liquid != jug:
		if layers.size() == MAX_LAYERS:
			return
		layers.append(Layer.new(jug))
	layers[-1].amount += minf(amount, 1.0 - level())


func end_pour() -> void:
	is_pouring = false
	flow = 0.0
	layers.resize(seen_layers())


func empty() -> void:
	layers.clear()
	is_pouring = false
	flow = 0.0


## The number of layers without a drop on top. Only the top layer can be a drop.
func seen_layers() -> int:
	var has_drop := not layers.is_empty() and layers[-1].amount < MIN_LAYER
	return layers.size() - int(has_drop)


## Too much is more than 0, too little is less.
func mark_error(layer: Layer) -> float:
	return layer.amount - amount_of(layer.liquid)


func is_on_mark(layer: Layer, tolerance: float) -> bool:
	return absf(mark_error(layer)) <= MARK_WINDOW * tolerance


func correct_layers(tolerance: float) -> int:
	var correct := 0
	for index in mini(layers.size(), _drink.layers.size()):
		correct += int(layers[index].liquid == _drink.layers[index] and is_on_mark(layers[index], tolerance))
	return correct


## The score of the worst layer. A wrong, missing or extra layer makes a different drink: 0.
func quality(tolerance: float) -> float:
	if layers.size() != _drink.layers.size():
		return 0.0
	var worst := 1.0
	for index in layers.size():
		var is_right := layers[index].liquid == _drink.layers[index]
		worst = minf(worst, StepResult.window_score(mark_error(layers[index]), MARK_WINDOW, tolerance) if is_right else 0.0)
	return worst


## The first mistake from the bottom, in words, or "".
func mistake(tolerance: float) -> String:
	for index in maxi(layers.size(), _drink.layers.size()):
		if index >= layers.size():
			return "The %s is missing." % _drink.layers[index]
		var layer := layers[index]
		if index >= _drink.layers.size():
			if layer.liquid in _drink.layers:
				return "There is too much %s in this drink." % layer.liquid
			return "The %s does not belong in this drink." % layer.liquid
		if layer.liquid != _drink.layers[index]:
			return "There is %s where %s should be." % [layer.liquid, _drink.layers[index]]
		if not is_on_mark(layer, tolerance):
			return "The %s %s its mark." % [layer.liquid, "goes over" if mark_error(layer) > 0.0 else "stops under"]
	return ""


## The borders become soft. What falls on another liquid (not espresso) becomes one colour with it.
func _mix(delta: float) -> void:
	for index in range(1, seen_layers()):
		var layer := layers[index]
		var goal := SOFT_MIXED
		if layer.liquid == &"espresso":
			goal = SOFT_ON_WATER if layers[index - 1].liquid == &"water" else SOFT_ON_MILK
		else:
			var blend := Color(0, 0, 0, 0)
			var weight := 0.0
			for other: Layer in layers.slice(0, index + 1):
				var part := other.amount * STRENGTH[other.liquid]
				blend += (LIQUIDS[other.liquid]["tint"] as Color) * part
				weight += part
			blend = _warm(blend / weight)
			for other: Layer in layers.slice(0, index + 1):
				other.tint = other.tint.lerp(blend, 1.0 - exp(-delta * 0.9))
		layer.soft = lerpf(layer.soft, goal, 1.0 - exp(-delta * 0.7))


## A plain average of coffee and milk looks grey. Real milky coffee is caramel.
static func _warm(color: Color) -> Color:
	var middle := 4.0 * color.v * (1.0 - color.v)
	return Color(color.r + 0.12 * middle, color.g + 0.03 * middle, color.b - 0.08 * middle, color.a)
