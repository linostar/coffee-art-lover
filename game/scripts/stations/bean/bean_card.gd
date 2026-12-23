class_name BeanCard
extends Button
## One bean on the counter, on a paper card with a heap of its beans: name, grade with stars, origin,
## process, roast and flavour notes. A toggle button in the shelf's ButtonGroup. The selected card
## grows, and gets a brushed frame and a tick.

const PAD := 18.0
const NAME_SIZE := 28
const TEXT_SIZE := 24
const ROW := 35.0
const ICON := 36.0
const TOP := 12.0
const GROWTH := 0.03
## The heap takes the place that the words leave: they are at most TEXT_WIDTH wide.
const TEXT_WIDTH := 222.0
const HEAP_MAX := 168.0
const HEAP_SHARE := BeanArt.HEAP.y / BeanArt.HEAP.x

var bean: Bean

var _shown := 0.0


func _init(p_bean: Bean) -> void:
	bean = p_bean
	name = bean.id.to_pascal_case()
	toggle_mode = true
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	custom_minimum_size = Vector2(300, 306)
	accessibility_name = "%s. Grade %d of 3. Origin: %s. Process: %s. Roast: %s. Notes: %s." % [
		bean.name, bean.grade, bean.origin, bean.process, bean.roast, ", ".join(bean.notes)]
	# An empty style: _draw makes the paper, so that all states look the same.
	for style: StringName in [&"normal", &"hover", &"pressed", &"hover_pressed", &"disabled"]:
		add_theme_stylebox_override(style, StyleBoxEmpty.new())
	toggled.connect(func(_on: bool) -> void: queue_redraw())
	_add_row(0, bean.name, NAME_SIZE, 0.0)
	_add_row(1, "Grade", TEXT_SIZE, 0.0)
	_add_row(2, bean.origin, TEXT_SIZE, ICON)
	_add_row(3, _sentence(bean.process), TEXT_SIZE, ICON)
	_add_row(4, _sentence(bean.roast) + " roast", TEXT_SIZE, ICON)
	for i in bean.notes.size():
		_add_row(5 + i, bean.notes[i], TEXT_SIZE, ICON)


## Eases the growth of the selected card.
func advance(delta: float) -> void:
	_shown = move_toward(_shown, float(button_pressed), delta / 0.16)
	pivot_offset = size / 2.0
	scale = Vector2.ONE * (1.0 + GROWTH * smoothstep(0.0, 1.0, _shown))


func _add_row(row: int, words: String, font_size: int, indent: float) -> void:
	var label := Label.new()
	label.text = words
	label.add_theme_font_size_override(&"font_size", font_size)
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.position = Vector2(PAD + indent, TOP + ROW * row)
	label.size.y = ROW
	add_child(label)


func _sentence(text_part: String) -> String:
	return text_part.left(1).to_upper() + text_part.substr(1)


## The three stars of the grade: true = filled, false = an empty outline.
func stars() -> Array[bool]:
	return [bean.grade >= 1, bean.grade >= 2, bean.grade >= 3]


func _draw() -> void:
	_draw_paper()
	var wide := clampf(size.x - TEXT_WIDTH, 88.0, HEAP_MAX)
	BeanArt.draw_heap(self, Rect2(size - Vector2(wide + 6.0, wide * HEAP_SHARE + 8.0), Vector2(wide, wide * HEAP_SHARE)), bean.roast)
	var filled := stars()
	for i in filled.size():
		_draw_star(Vector2(PAD + 92.0 + i * 36.0, TOP + ROW * 1.5), filled[i])
	_draw_pin(_icon_at(2))
	_draw_process(_icon_at(3))
	BeanArt.draw_bean(self, _icon_at(4), -0.6, 15.0, bean.roast)
	_draw_cup(_icon_at(5))


func _draw_paper() -> void:
	Art.card_shadow(self, Rect2(Vector2.ZERO, size))
	Art.card(self, Rect2(Vector2.ZERO, size))
	if button_pressed:
		_draw_frame()
		Art.tick(self, Vector2(size.x - 36.0, TOP + ROW * 1.5), 22.0)


## One line of a broad brush around the card.
func _draw_frame() -> void:
	var line := PackedVector2Array()
	const ROUND := 18.0
	for corner in 4:
		var side := Vector2(1 if corner in [1, 2] else 0, 1 if corner in [2, 3] else 0)
		var middle := side * (size - Vector2.ONE * ROUND * 2.0) + Vector2.ONE * ROUND
		for i in 7:
			line.append(middle + Vector2.from_angle(PI + corner * PI / 2.0 + i * PI / 12.0) * (ROUND + 1.0))
	line.append(line[0])
	line.append(line[1])
	draw_polyline(line, BeanArt.WOOD, 8.0, true)


func _icon_at(row: int) -> Vector2:
	return Vector2(PAD + 13.0, TOP + ROW * (row + 0.5))


## The grade is the number of filled stars; an empty star is only an outline.
func _draw_star(at: Vector2, filled: bool) -> void:
	Art.fill(self, _star(at, 16.5), Art.STAR_EDGE)
	Art.fill(self, _star(at, 13.0), Art.CREMA if filled else Art.PAPER)
	if filled:
		Art.fill(self, _star(at + Vector2(-1, -1.5), 8.0), Art.CREMA.lerp(Art.HONEY, 0.7))


## Five soft points.
static func _star(center: Vector2, radius: float) -> PackedVector2Array:
	var points := PackedVector2Array()
	for i in 40:
		var angle := TAU * i / 40.0
		points.append(center + Vector2.from_angle(angle - PI / 2.0) * radius * (0.66 + 0.36 * pow(0.5 + 0.5 * cos(5.0 * angle), 1.6)))
	return points


func _draw_pin(at: Vector2) -> void:
	Art.fill(self, [at + Vector2(-9.5, -1), at + Vector2(9.5, -1), at + Vector2(1, 14), at + Vector2(-1, 14)], BeanArt.WOOD)
	Art.ellipse(self, at + Vector2(0, -4), Vector2(10.5, 10), BeanArt.WOOD)
	Art.ellipse(self, at + Vector2(0, -4), Vector2(4.2, 4), Art.PAPER)


## Natural: dried in the sun. Washed: a drop of water. All others: two beans together.
func _draw_process(at: Vector2) -> void:
	match bean.process:
		"natural":
			for i in 8:
				var ray := Vector2.from_angle(i * PI / 4.0 + 0.2)
				Art.stroke(self, at + ray * 11.0, at + ray * 13.5, 4.2, Art.STAR_EDGE)
			Art.ellipse(self, at, Vector2(8.5, 8.5), Art.STAR_EDGE)
			Art.ellipse(self, at, Vector2(6, 6), Art.CREMA)
		"washed":
			Art.fill(self, [at + Vector2(-8, 2), at + Vector2(-1, -14), at + Vector2(1, -14), at + Vector2(8, 2)], Art.TEAL)
			Art.ellipse(self, at + Vector2(0, 4), Vector2(9.5, 9), Art.TEAL)
			Art.stroke(self, at + Vector2(-4, 5), at + Vector2(-2, 8), 2.6, Art.PAPER)
		_:
			BeanArt.draw_bean(self, at + Vector2(-4, -4), 0.6, 11.5, "light")
			BeanArt.draw_bean(self, at + Vector2(4, 5), -0.5, 11.5, "dark")


func _draw_cup(at: Vector2) -> void:
	draw_arc(at + Vector2(9, 0), 5.0, -PI / 2.0, PI / 2.0, 10, BeanArt.WOOD, 3.5, true)
	Art.fill(self, [at + Vector2(-12, -7), at + Vector2(10, -7), at + Vector2(9, 2), at + Vector2(5, 8), at + Vector2(-7, 8), at + Vector2(-11, 2)], BeanArt.WOOD)
	Art.stroke(self, at + Vector2(-12, 12.5), at + Vector2(10, 12.5), 3.6, BeanArt.WOOD)
