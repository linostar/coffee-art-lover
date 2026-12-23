extends Control
## The point of the speech bubble, to the left, where the customer stands. The bubble is a
## container that gives this control the place of its content.


func _draw() -> void:
	var edge := -31.0
	Art.fill(self, [Vector2(edge, 2), Vector2(edge - 20, 10), Vector2(edge - 42, 26), Vector2(edge - 18, 28), Vector2(edge, 36)], Color("8f6142"))
	Art.fill(self, [Vector2(edge + 8, 5), Vector2(edge - 18, 13), Vector2(edge - 35, 23.5), Vector2(edge - 16, 24.5), Vector2(edge + 8, 32)], Color("f9ecd6"))
