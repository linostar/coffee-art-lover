class_name WeighStation
extends Station
## Weigh the dose: five portions of whole grams, a basket on a kitchen scale, and a target.
## Each portion counts once, so the puzzle is which ones to leave out. A second press on a
## portion returns it, and "Take back" returns the last one.
##
## The seed picks the portions (see portions_for). `bean` gives only the colour of the beans.

const WINDOW_G := 0.5
const PORTIONS := 5
const SMALLEST_G := 2
const LARGEST_G := 9
const MAX_ANSWERS := 2
## More than the five largest portions together.
const CAPACITY_G := 36.0

const BEANS_PER_GRAM := 2
const BEAN_RADIUS := 13.0
const FALL_SECONDS := 0.45
const LEAVE_SECONDS := 0.3
## Where a bean comes from and goes to, from the floor of the basket: just below the instruction.
const FALL_FROM := -156.0
const SPRING := 130.0
const DAMPING := 14.0
const DIAL_RADIUS := 112.0
const NUMBER_RADIUS := 76.0
## The needle ends before the numbers, so it never covers one.
const NEEDLE_LENGTH := 57.0
const DIAL_START := deg_to_rad(-225.0)
const DIAL_SWEEP := deg_to_rad(270.0)
## All places are of the 1280x720 stage: the middle of the floor of the basket, the middle of the
## dial, and the picture of the front of the basket.
const BASKET_FLOOR := Vector2(640, 258)
const DIAL_CENTER := Vector2(640, 408)
const BASKET := Rect2(490, 98, 300, 180)


## A drawn bean on its way into the basket, or out of it.
class Falling:
	var slot: Vector2
	var angle: float
	## Seconds since the start; negative = still waits.
	var age: float


var _target := 18.0
var _roast := "medium"
## The portions in the basket, in order.
var _used: Array[PortionButton] = []
var _beans: Array[Falling] = []
var _leaving: Array[Falling] = []
var _needle := 0.0
var _speed := 0.0
var _moving := false

## The live parts, from the back to the front: the dial, the beans, the front of the basket, the
## words. The scale is baked in game/art/weigh.webp (tools/paint/under_weigh.gdshader).
var _dial: Control
var _heap: Control
var _numbers: Control

@onready var _stage: Control = %Stage
@onready var _goal: Label = %Goal
@onready var _status: Label = %Status
@onready var _tools: HBoxContainer = %Tools
@onready var _portions: HBoxContainer = %Portions
@onready var _take_back: Button = %TakeBack
@onready var _done: Button = %Done


func _ready() -> void:
	_take_back.pressed.connect(_on_take_back_pressed)
	_done.pressed.connect(_on_done_pressed)
	Art.backdrop(self, StringName(BeanArt.pictures + "weigh"))
	_dial = Art.layer(_stage, _draw_dial)
	_heap = Art.layer(_stage, _draw_heap, false)
	Art.picture_rect(_stage, StringName(BeanArt.pictures + "weigh_basket"), BASKET)
	_numbers = Art.layer(_stage, _draw_numbers, false)


func _station_begin(params: Dictionary) -> void:
	var drink: Drink = params.get("drink", Content.drink("latte"))
	var bean: Bean = params.get("bean", Content.bean("house"))
	_target = drink.targets.get("dose_g", 18.0)
	_roast = bean.roast
	_used.clear()
	_beans.clear()
	_leaving.clear()
	_needle = 0.0
	_speed = 0.0
	_moving = false
	_goal.text = "The recipe\nneeds %s g." % ("%.1f" % _target).trim_suffix(".0")
	_tools.visible = not assist
	_fill_tools(portions_for(params.get("seed", 0) as int, roundi(_target)))
	_status.text = "The basket is empty."
	queue_redraw()


func _station_advance(delta: float) -> void:
	if not _moving:
		return
	for bean in _beans + _leaving:
		bean.age += delta
	_leaving = _leaving.filter(func(bean: Falling) -> bool: return bean.age < LEAVE_SECONDS)
	# Small steps keep the spring stable on a slow frame; more than 3 s cannot change the end.
	var left := minf(delta, 3.0)
	while left > 0.0:
		var step := minf(left, 1.0 / 60.0)
		_speed += ((_landed_g() - _needle) * SPRING - _speed * DAMPING) * step
		_needle += _speed * step
		left -= step
	if _leaving.is_empty() and absf(_needle - dose_g()) < 0.05 and absf(_speed) < 0.5 and is_equal_approx(_landed_g(), dose_g()):
		_needle = dose_g()
		_speed = 0.0
		_moving = false
		_status.text = _verdict()
		feedback.emit(&"scale_settled")
	queue_redraw()


func _assist_values() -> Dictionary:
	return {"dose_g": _target}


## The coffee in the basket.
func dose_g() -> float:
	var sum := 0
	for portion in _used:
		sum += portion.grams
	return sum


## What the scale shows now. It settles on dose_g().
func reading_g() -> float:
	return _needle


## Five different portions, small to large, with one or two choices that weigh exactly `target`.
## It is a set where "always add the largest portion that fits" fails, if the target has one, so
## that the player must change a plan.
static func portions_for(puzzle_seed: int, target: int) -> Array[int]:
	var rng := RandomNumberGenerator.new()
	rng.seed = puzzle_seed
	var easy: Array[int] = []
	# There are 56 sets. For 15 g, about one in three is good, and for 18 g more than half.
	for attempt in 500:
		var portions: Array[int] = []
		portions.assign(range(SMALLEST_G, LARGEST_G + 1))
		while portions.size() > PORTIONS:
			portions.remove_at(rng.randi_range(0, portions.size() - 1))
		var answers := _count_answers(portions, target)
		if answers < 1 or answers > MAX_ANSWERS:
			continue
		if _largest_first(portions, target) != target:
			return portions
		easy = portions
	if easy.is_empty():
		push_error("WeighStation: no portions for %d g" % target)
		return [2, 3, 4, 5, 6]
	return easy


## The weight after always adding the largest portion that still fits.
static func _largest_first(portions: Array[int], target: int) -> int:
	var sum := 0
	for i in range(portions.size() - 1, -1, -1):
		if sum + portions[i] <= target:
			sum += portions[i]
	return sum


static func _count_answers(portions: Array[int], target: int) -> int:
	var answers := 0
	for choice in 1 << portions.size():
		var sum := 0
		for i in portions.size():
			if choice & (1 << i):
				sum += portions[i]
		answers += int(sum == target)
	return answers


func _fill_tools(portions: Array[int]) -> void:
	for old in _portions.get_children():
		_portions.remove_child(old)
		old.queue_free()
	for grams in portions:
		var portion := PortionButton.new(grams, _roast)
		portion.name = "Portion%d" % grams
		portion.pressed.connect(_on_portion_pressed.bind(portion))
		_portions.add_child(portion)
	if not assist:
		# Without the ring: on a phone it would look like a selected portion.
		(_portions.get_child(0) as Button).grab_focus(true)


func _on_portion_pressed(portion: PortionButton) -> void:
	if not is_running():
		return
	if not portion.has_focus():
		portion.grab_focus(true)
	if portion.button_pressed:
		_put_in(portion)
	else:
		_take_out(portion)


func _on_take_back_pressed() -> void:
	if not is_running():
		return
	if _used.is_empty():
		_status.text = "The basket is empty."
		return
	var portion: PortionButton = _used.back()
	portion.set_pressed_no_signal(false)
	portion.show_use()
	_take_out(portion)


func _put_in(portion: PortionButton) -> void:
	_used.append(portion)
	for i in portion.grams * BEANS_PER_GRAM:
		var bean := Falling.new()
		bean.slot = _slot(_beans.size())
		bean.angle = _beans.size() * 2.4
		bean.age = -0.018 * i
		_beans.append(bean)
	_after_change(&"beans_drop")


## All beans are equal, so the top of the heap leaves.
func _take_out(portion: PortionButton) -> void:
	_used.erase(portion)
	for i in portion.grams * BEANS_PER_GRAM:
		var bean: Falling = _beans.pop_back()
		if bean.age > 0.0:
			bean.age = 0.0
			_leaving.append(bean)
	_after_change(&"beans_back")


func _on_done_pressed() -> void:
	if _used.is_empty():
		_status.text = "The basket is empty. Add a portion first."
		return
	_finish(window_score(dose_g() - _target, WINDOW_G), {"dose_g": dose_g()})


func _after_change(cue: StringName) -> void:
	_moving = true
	_status.text = "The scale settles..."
	feedback.emit(cue)


func _verdict() -> String:
	var error := dose_g() - _target
	if _used.is_empty():
		return "The basket is empty."
	if absf(error) <= WINDOW_G * tolerance_scale:
		return "Just right!"
	if error < 0.0:
		return "Not enough yet. More coffee makes a stronger cup."
	return "Too much. The water runs slowly and the cup gets bitter. Take a portion back."


## The part of the dose that lies in the basket now.
func _landed_g() -> float:
	if _beans.is_empty():
		return dose_g()
	var landed := 0
	for bean in _beans:
		landed += int(bean.age >= FALL_SECONDS)
	return dose_g() * landed / _beans.size()


## The resting place of bean number `index`, from the centre of the basket's floor.
func _slot(index: int) -> Vector2:
	var row := 0
	var in_row := 8
	while index >= in_row:
		index -= in_row
		row += 1
		in_row = 9 if row % 2 == 1 else 8
	# From the middle to the sides, so a small dose makes a small heap.
	var column := ceilf(index / 2.0) * (1.0 if index % 2 == 0 else -1.0)
	return Vector2(column * 22.0 + (11.0 if in_row == 8 else 0.0), -12.0 - row * 15.0)


func _draw() -> void:
	for part: Control in [_dial, _heap, _numbers]:
		part.queue_redraw()


func _draw_heap(on: CanvasItem) -> void:
	# The rows at the top of the heap are at the back.
	for i in range(_beans.size() - 1, -1, -1):
		var bean := _beans[i]
		if bean.age <= 0.0:
			continue
		var fall := clampf(bean.age / FALL_SECONDS, 0.0, 1.0)
		var from := Vector2(bean.slot.x * 0.6, FALL_FROM)
		var at := Vector2(lerpf(from.x, bean.slot.x, fall), lerpf(from.y, bean.slot.y, fall * fall))
		BeanArt.draw_bean(on, BASKET_FLOOR + at, bean.angle + (1.0 - fall) * 4.0, BEAN_RADIUS * minf(fall * 6.0, 1.0), _roast)
	for bean in _leaving:
		var gone := bean.age / LEAVE_SECONDS
		BeanArt.draw_bean(on, BASKET_FLOOR + Vector2(bean.slot.x, lerpf(bean.slot.y, FALL_FROM, gone)), bean.angle, BEAN_RADIUS * (1.0 - gone), _roast)


func needle_angle() -> float:
	return _angle(clampf(_needle, -0.5, CAPACITY_G + 0.5))


## Where the needle must be: the dose, and the two ends of the window.
func mark_angle() -> float:
	return _angle(_target)


func zone_angles() -> Vector2:
	var half := maxf(WINDOW_G * tolerance_scale, 0.5)
	return Vector2(_angle(_target - half), _angle(minf(_target + half, CAPACITY_G)))


func _draw_dial(on: CanvasItem) -> void:
	_draw_target(on)
	for grams in range(0, floori(CAPACITY_G) + 1):
		var ray := Vector2.from_angle(_angle(grams))
		var long := grams % 5 == 0
		on.draw_line(DIAL_CENTER + ray * (DIAL_RADIUS - (17.0 if long else 10.0)), DIAL_CENTER + ray * (DIAL_RADIUS - 3.0), Art.INK, 3.5 if long else 2.0, true)
	var needle := Vector2.from_angle(needle_angle())
	var side := needle.orthogonal()
	Art.fill(on, [DIAL_CENTER + needle * NEEDLE_LENGTH, DIAL_CENTER + side * 5.0, DIAL_CENTER - needle * 20.0 + side * 6.5, DIAL_CENTER - needle * 20.0 - side * 6.5, DIAL_CENTER - side * 5.0], Art.INK)
	Art.ellipse(on, DIAL_CENTER, Vector2(11, 11), Art.INK)
	Art.ellipse(on, DIAL_CENTER, Vector2(7.5, 7.5), Art.CREMA)


## The window as a golden band, and a triangle at the dose, so it is not colour alone.
func _draw_target(on: CanvasItem) -> void:
	var zone := zone_angles()
	on.draw_arc(DIAL_CENTER, DIAL_RADIUS - 12.0, zone.x - 0.02, zone.y + 0.02, 24, Art.STAR_EDGE, 22.0, true)
	on.draw_arc(DIAL_CENTER, DIAL_RADIUS - 12.0, zone.x, zone.y, 24, Art.CREMA.lerp(Art.HONEY, 0.45), 18.0, true)
	var ray := Vector2.from_angle(mark_angle())
	var side := ray.orthogonal()
	for grow: Array in [[3.5, Art.PAPER], [0.0, Art.BERRY]]:
		var more: float = grow[0]
		Art.fill(on, [DIAL_CENTER + ray * (DIAL_RADIUS - 3.0 - more * 1.6), DIAL_CENTER + ray * (DIAL_RADIUS + 19.0 + more) + side * (13.0 + more), DIAL_CENTER + ray * (DIAL_RADIUS + 19.0 + more) - side * (13.0 + more)], grow[1] as Color)


func _draw_numbers(on: CanvasItem) -> void:
	var font := get_theme_font(&"font", &"Label")
	for grams in range(0, floori(CAPACITY_G) + 1, 10):
		on.draw_string(font, DIAL_CENTER + Vector2.from_angle(_angle(grams)) * NUMBER_RADIUS + Vector2(-20, 9), str(grams), HORIZONTAL_ALIGNMENT_CENTER, 40, 24, Art.INK)
	on.draw_string(font, DIAL_CENTER + Vector2(-60, 97), "%.1f g" % maxf(_needle, 0.0), HORIZONTAL_ALIGNMENT_CENTER, 120, 28, Art.INK)


func _angle(grams: float) -> float:
	return DIAL_START + DIAL_SWEEP * grams / CAPACITY_G
