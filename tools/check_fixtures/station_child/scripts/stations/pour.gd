extends "res://scripts/stations/station.gd"


func _station_begin() -> void:
	var made := Panel.new()
	made.name = "MadeInBegin"
	add_child(made)
