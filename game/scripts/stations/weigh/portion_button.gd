class_name PortionButton
extends Button
## One portion of beans in a small bowl. It has one bean for each gram, and its label on the bowl gives
## the number. A toggle: while it is pressed, the beans are in the basket and the bowl is empty.

const BEAN := 13.0
## From the upper edge to the rim of the bowl.
const RIM := 76.0

var grams: int

var _roast: String
## The picture, behind the label.
var _bowl := Control.new()


func _init(p_grams: int, roast: String) -> void:
	grams = p_grams
	_roast = roast
	text = "%d g" % grams
	toggle_mode = true
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	custom_minimum_size = Vector2(130, 154)
	add_theme_font_size_override(&"font_size", 34)
	for color: StringName in [&"font_color", &"font_hover_color", &"font_focus_color", &"font_pressed_color", &"font_hover_pressed_color"]:
		add_theme_color_override(color, Art.INK)
	for style: StringName in [&"normal", &"hover", &"pressed", &"hover_pressed"]:
		var empty := StyleBoxEmpty.new()
		# The label stands on the front of the bowl.
		empty.content_margin_top = RIM + 14.0
		empty.content_margin_bottom = 8.0
		add_theme_stylebox_override(style, empty)
	_bowl.show_behind_parent = true
	_bowl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_bowl.set_anchors_preset(Control.PRESET_FULL_RECT)
	_bowl.draw.connect(_draw_bowl)
	add_child(_bowl)
	toggled.connect(func(_on: bool) -> void: show_use())
	show_use()


## Call this after set_pressed_no_signal().
func show_use() -> void:
	accessibility_name = "%d grams%s" % [grams, ", in the basket" if button_pressed else ""]
	_bowl.queue_redraw()


## A tick over an empty bowl: these beans are in the basket.
func shows_tick() -> bool:
	return button_pressed


func _draw_bowl() -> void:
	var rim := Vector2(size.x / 2.0, RIM)
	BeanArt.draw_bowl(_bowl, rim, false)
	if shows_tick():
		Art.tick(_bowl, rim + Vector2(0, -34))
	else:
		_draw_beans(rim)
	BeanArt.draw_bowl(_bowl, rim, true)


## A heap with rows of 4, 3 and 2 beans, from the back to the front.
func _draw_beans(rim: Vector2) -> void:
	var places: Array[Vector2] = []
	var left := grams
	var in_row := 4
	var y := 0.0
	while left > 0:
		var count := mini(left, in_row)
		for i in count:
			places.append(Vector2((i - (count - 1) / 2.0) * 24.0, y + 2.0 * absf(i - (count - 1) / 2.0)))
		left -= count
		in_row -= 1
		y -= 14.0
	for i in range(places.size() - 1, -1, -1):
		BeanArt.draw_bean(_bowl, rim + places[i], 0.5 + i * 1.3, BEAN, _roast)
