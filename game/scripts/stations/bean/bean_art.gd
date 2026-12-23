class_name BeanArt
extends RefCounted
## Coffee beans and their bowl, for the bean and weigh stations. The pictures come from
## tools/paint/under_bean_things.gdshader, with the sizes that stand here. Without a picture the
## shape has a plain colour.

const WOOD := Color("8a3f24")

## The colour of each roast, for a missing picture. The order is the order in the pictures.
const ROASTS: Dictionary[String, Color] = {
	"light": Color("bb7d45"),
	"medium": Color("794122"),
	"medium-dark": Color("532919"),
	"dark": Color("301812"),
}
## The picture of the single beans: one column for each angle over half a turn, one row for each roast.
const ANGLES := 8
const CELL := 80.0
## The cell is this much larger than half the length of its bean.
const CELL_SHARE := 40.0 / 16.0
const HEAP := Vector2(300, 225)
## The bowl, from the middle of its rim.
const BOWL := Rect2(-84, -24, 168, 116)

## The first part of the names of the pictures.
static var pictures := ""
## A canvas does not keep the picture that it draws, so somebody must.
static var _loaded: Dictionary[String, Texture2D] = {}


static func picture(name: String) -> Texture2D:
	name = pictures + name
	if not _loaded.has(name):
		_loaded[name] = Art.picture(StringName(name))
	return _loaded[name]


static func roast_index(roast: String) -> int:
	return ROASTS.keys().find(roast if roast in ROASTS else "medium")


static func roast_color(roast: String) -> Color:
	return ROASTS.get(roast, ROASTS["medium"])


## A polygon with a smooth edge.
static func fill(canvas: CanvasItem, points: PackedVector2Array, color: Color) -> void:
	Art.fill(canvas, points, color)


## One bean. `radius` is half its length. The light does not turn with the bean, so it takes the
## nearest painted angle.
static func draw_bean(canvas: CanvasItem, center: Vector2, angle: float, radius: float, roast: String) -> void:
	var beans := picture("bean_sprites")
	if beans == null:
		canvas.draw_circle(center, radius * 0.8, roast_color(roast))
		return
	var column := posmod(roundi(angle * ANGLES / PI), ANGLES)
	var half := radius * CELL_SHARE / 2.0
	canvas.draw_texture_rect_region(beans, Rect2(center - Vector2(half, half), Vector2(half, half) * 2.0), Rect2(column * CELL, roast_index(roast) * CELL, CELL, CELL))


## A heap of beans, as wide as `area`.
static func draw_heap(canvas: CanvasItem, area: Rect2, roast: String) -> void:
	var heaps := picture("bean_heaps")
	if heaps == null:
		Art.ellipse(canvas, area.get_center(), area.size * 0.4, roast_color(roast))
		return
	var index := roast_index(roast)
	@warning_ignore("integer_division")
	canvas.draw_texture_rect_region(heaps, area, Rect2(Vector2(index % 2, index / 2) * HEAP, HEAP))


## The bowl without its front, or only the front, which goes over the beans in it. `rim` is the middle
## of its rim.
static func draw_bowl(canvas: CanvasItem, rim: Vector2, is_front: bool, share := 1.0) -> void:
	var bowl := picture("bean_bowl_front" if is_front else "bean_bowl")
	if bowl != null:
		canvas.draw_texture_rect(bowl, Rect2(rim + BOWL.position * share, BOWL.size * share), false)
	elif is_front:
		Art.fill(canvas, [rim + Vector2(-64, 0) * share, rim + Vector2(64, 0) * share, rim + Vector2(32, 68) * share, rim + Vector2(-32, 68) * share], Art.PAPER)
