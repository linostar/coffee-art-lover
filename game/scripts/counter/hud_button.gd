class_name HudButton
extends Button
## A round button with a painted icon for a corner of the screen.

enum Icon { MENU, BOOK }

## The round buttons in the picture of the theme.
const UP := Rect2(683, 473, 104, 104)
const DOWN := Rect2(818, 473, 104, 104)
const WIDTH := 70.0

@export var symbol := Icon.MENU

var _paint: Texture2D


func _ready() -> void:
	_paint = Art.picture(&"ui")
	for style: StringName in [&"normal", &"hover", &"pressed", &"hover_pressed", &"disabled", &"focus"]:
		add_theme_stylebox_override(style, StyleBoxEmpty.new())
	var mark := Art.layer(self, _draw_icon)
	button_down.connect(mark.queue_redraw)
	button_up.connect(mark.queue_redraw)


func _draw() -> void:
	var middle := size / 2.0
	Art.shadow(self, middle + Vector2(3, 5), Vector2(42, 42), 0.5)
	if has_focus():
		draw_circle(middle, 39.5, Art.INK, true, -1.0, true)
		draw_circle(middle, 35.5, Art.PAPER, true, -1.0, true)
	if _paint == null:
		draw_circle(middle, WIDTH / 2.0, Art.OAK_DARK if is_pressed() else Art.TERRA, true, -1.0, true)
		return
	draw_texture_rect_region(_paint, Rect2(middle - Vector2.ONE * WIDTH / 2.0, Vector2.ONE * WIDTH), DOWN if is_pressed() else UP)


func _draw_icon(on: CanvasItem) -> void:
	on.draw_set_transform(size / 2.0)
	if symbol == Icon.MENU:
		for y: float in [-11.0, 0.0, 11.0]:
			Art.stroke(on, Vector2(-13, y), Vector2(13, y - 0.5), 6.0, Art.PAPER)
		return
	for side: float in [-1.0, 1.0]:
		Art.fill(on, [Vector2(side * 1.5, -11), Vector2(side * 6, -14.5), Vector2(side * 12, -15), Vector2(side * 19, -12), Vector2(side * 19, 11), Vector2(side * 12, 8.5), Vector2(side * 6, 9.5), Vector2(side * 1.5, 13)], Art.PAPER)
		for y: float in [-6.0, 1.0]:
			Art.stroke(on, Vector2(side * 6, y), Vector2(side * 15, y - 1.0), 2.4, Art.TERRA)
