extends Control
## Violation: a trap that no saved scene shows.


func open() -> void:
	add_child(HSlider.new())
