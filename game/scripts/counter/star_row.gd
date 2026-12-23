class_name StarRow
extends Control
## The stars of a drink: filled or only an outline, so that the colour is not necessary.

const COUNT := 3
const GAP := 62.0

var _stars := 0


func _init() -> void:
	Art.layer(self, _draw_stars)


func show_stars(stars: int) -> void:
	_stars = stars
	accessibility_name = "%d of %d stars" % [stars, COUNT]
	(get_child(0) as Control).queue_redraw()


func _draw_stars(on: CanvasItem) -> void:
	for i in COUNT:
		var at := Vector2(30.0 + i * GAP, size.y / 2.0 + 1.0)
		Art.fill(on, _star(at, 29.0), Art.STAR_EDGE)
		if i < _stars:
			Art.fill(on, _star(at, 24.0), Art.CREMA)
			Art.fill(on, _star(at + Vector2(-2, -2.5), 16.0), Art.CREMA.lerp(Art.HONEY, 0.75))
		else:
			Art.fill(on, _star(at, 24.5), Art.PAPER)


## Five round points, a little uneven.
static func _star(center: Vector2, radius: float) -> PackedVector2Array:
	var points := PackedVector2Array()
	for i in 60:
		var angle := TAU * i / 60.0
		var reach := 0.70 + 0.27 * pow(0.5 + 0.5 * cos(5.0 * angle), 1.6) + 0.012 * sin(angle * 3.0 + center.x)
		points.append(center + Vector2.from_angle(angle - PI / 2.0) * radius * reach * 1.04)
	return points
