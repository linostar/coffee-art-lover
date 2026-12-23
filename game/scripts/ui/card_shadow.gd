class_name CardShadow
extends Control
## The shadow of the paper card that is its parent. A container can move this control, so it draws from the
## place of the card.


func _init() -> void:
	show_behind_parent = true
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _ready() -> void:
	(get_parent() as Control).resized.connect(queue_redraw)


func _draw() -> void:
	Art.card_shadow(self, Rect2(-position, (get_parent() as Control).size))
