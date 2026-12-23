extends Node2D
# Switches between the two feel tests. Throwaway code.

var station: Node2D


func _ready() -> void:
	var ui := CanvasLayer.new()
	add_child(ui)
	button(ui, "Latte pour", Vector2(24, 24), show_pour)
	button(ui, "Steam milk", Vector2(24, 124), show_steam)
	show_pour()


static func button(parent: Node, text: String, pos: Vector2, action: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.position = pos
	b.size = Vector2(190, 84)
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_font_size_override("font_size", 28)
	var box := StyleBoxFlat.new()
	box.bg_color = Color("8a5a3c")
	box.set_corner_radius_all(22)
	for state: String in ["normal", "hover", "pressed", "hover_pressed"]:
		b.add_theme_stylebox_override(state, box)
	b.add_theme_color_override("font_color", Color("fff3e0"))
	b.pressed.connect(action)
	parent.add_child(b)
	return b


func show_pour() -> void:
	_show(preload("res://pour.gd").new() as Node2D)


func show_steam() -> void:
	_show(preload("res://steam.gd").new() as Node2D)


func _show(next: Node2D) -> void:
	if station:
		station.queue_free()
	station = next
	add_child(station)
