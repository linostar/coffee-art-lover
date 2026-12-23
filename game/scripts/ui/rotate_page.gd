extends Control
## "Please rotate your phone": an upright picture (tools/paint/under_rotate.gdshader). It is in the memory
## only while it shows. A phone that is taller than the picture sees the same picture a little larger.

const WIDE := 1280.0
const PICTURE := Rect2(0, -1040, 1280, 2800)
const MIDDLE := Vector2(640, 360)

var _picture: Texture2D


func _ready() -> void:
	visibility_changed.connect(func() -> void:
		_picture = null
		Art.later(self, _load_picture))


func _load_picture() -> void:
	if is_visible_in_tree():
		_picture = Art.picture(&"rotate")
		queue_redraw()


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Art.PLASTER)
	if _picture == null:
		return
	var share := maxf(1.0, maxf(size.x / PICTURE.size.x, size.y / PICTURE.size.y))
	draw_texture_rect(_picture, Rect2(size / 2.0 + (PICTURE.position - MIDDLE) * share, PICTURE.size * share), false)
