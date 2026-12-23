extends "res://scripts/stations/station.gd"
## Allowed: a helper class in a station file can have its own _process.


class Steam extends Node2D:
	func _process(delta: float) -> void:
		position.y -= delta


func _ready() -> void:
	add_child(Steam.new())
