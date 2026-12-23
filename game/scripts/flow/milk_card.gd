class_name MilkCard
extends Button
## One milk of the milk choice: a paper card with its bottle. The bottles are baked
## (tools/paint/under_milks.gdshader), and the recipe book shows them too.

const CARD := Vector2(372, 424)
const FOOT := 276.0

## The first part of the names of the pictures.
static var pictures := "milk_"

var _bottle: Texture2D
var _bottle_place: Rect2


func _init(milk: Milk) -> void:
	text = "%s\n%s" % [milk.name, "Dairy" if milk.dairy else "From plants"]
	accessibility_name = text.replace("\n", ". ")
	custom_minimum_size = CARD
	_bottle = Art.picture(picture_name(milk))
	_bottle_place = Art.place(picture_name(milk))
	add_child(CardShadow.new())
	add_theme_font_size_override(&"font_size", 32)
	var paper := ThemeDB.get_project_theme().get_stylebox(&"panel", &"PanelContainer").duplicate() as StyleBoxTexture
	paper.content_margin_top = FOOT + 16.0
	var down := paper.duplicate() as StyleBoxTexture
	down.modulate_color = Art.PAPER_SHADE
	for state: StringName in [&"normal", &"hover", &"pressed", &"hover_pressed"]:
		add_theme_stylebox_override(state, down if "pressed" in String(state) else paper)
	for state: StringName in [&"font_color", &"font_focus_color", &"font_hover_color", &"font_pressed_color", &"font_hover_pressed_color"]:
		add_theme_color_override(state, Art.INK)


static func picture_name(milk: Milk) -> StringName:
	return StringName(pictures + milk.id)


## `foot` is the middle of the lower edge of the bottle, and `area` is the place of its picture from there.
static func draw_bottle(on: CanvasItem, bottle: Texture2D, area: Rect2, foot: Vector2, share := 1.0) -> void:
	if bottle == null:
		Art.fill(on, [foot + Vector2(-44, -170) * share, foot + Vector2(44, -170) * share, foot + Vector2(44, 0) * share, foot + Vector2(-44, 0) * share], Art.PLASTER_SHADE)
		return
	on.draw_texture_rect(bottle, Rect2(foot + area.position * share, area.size * share), false)


func _draw() -> void:
	draw_bottle(self, _bottle, _bottle_place, Vector2(size.x / 2.0, FOOT))
