extends Control
## Allowed: scripts/ui/ can read raw input. This case has no expected.txt, so it must pass.


func _input(event: InputEvent) -> void:
	if event is InputEventKey or event is InputEventMouseButton:
		get_viewport().set_input_as_handled()
