class_name ShopArt
extends Control
## The shop: the baked picture (tools/paint/under_shop.gdshader) and the dust in the light of its
## window. The picture is in the memory only while the player is in the shop: a station has its own.
## The back edge of the counter is at y = 500 of the stage, and a customer ends there.

## What stands on the counter in front of the customer. It shows and hides with the shop.
@export var front: Control
## True in the menu, which can open over a station.
@export var is_page := false

var _clock := 0.0
var _dust: Control
var _backdrop: Art.Backdrop


func _ready() -> void:
	_backdrop = Art.backdrop(self, &"shop")
	_dust = Art.layer(self, _draw_dust, false)
	Art.picture_rect(front, &"shop_vase", Rect2(-10, 330, 180, 250))
	visibility_changed.connect(_on_visibility_changed)
	_on_visibility_changed()


func _on_visibility_changed() -> void:
	front.visible = visible
	if is_visible_in_tree():
		_backdrop.load_pictures()
	else:
		# Not at once: the shop and the menu can follow each other.
		Art.later(self, _drop_picture)


func _drop_picture() -> void:
	if not visible or (is_page and not is_visible_in_tree()):
		_backdrop.drop_pictures()


func _process(delta: float) -> void:
	_clock += delta
	_dust.visible = not Art.is_calm
	if _dust.is_visible_in_tree():
		_dust.queue_redraw()


func _draw_dust(on: CanvasItem) -> void:
	Art.dust(on, Rect2(size / 2.0 + Vector2(-740, -300), Vector2(900, 400)), _clock)
