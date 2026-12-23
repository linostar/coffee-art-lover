extends Control
## The title, painted on the wall of the shop, and a fresh latte on the counter. The buttons are
## not at the place of "Make it", so that a second tap on Start cannot reach it.


func _ready() -> void:
	var cup := CupPicture.new()
	cup.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(cup)
	cup.position = Vector2(466, 372)
	cup.size = Vector2(200, 200)
	cup.show_recipe(Content.drink("latte"))
	move_child(cup, 0)
	move_child(Art.layer(self, _draw_flourish), 0)


## Two strokes of the sign painter under the name.
func _draw_flourish(on: CanvasItem) -> void:
	Art.stroke(on, Vector2(340, 200), Vector2(786, 195), 7.0, Art.TERRA)
	Art.stroke(on, Vector2(470, 210), Vector2(650, 208), 4.0, Art.CREMA)
