extends Control


func _gui_input(event: InputEvent) -> void:
	if event is InputEventKey:
		accept_event()
