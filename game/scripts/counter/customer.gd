class_name Customer
extends Control
## A customer behind the counter, from the head to the waist: baked pictures
## (tools/paint/under_guest.gdshader), and a slow breath. The number gives the person. The lower
## edge of this control is the edge of the counter.

enum Mood { WAITING, DRINKING, PLEASED, HAPPY }

## One after the other, so that two customers in a row are never the same person.
const PEOPLE: Array[StringName] = [&"rosa", &"theo", &"mei", &"emil", &"amara"]
## The pictures of PLEASED and HAPPY have only the face. It lies over the waiting picture here,
## from the middle of the lower edge. The BAKE lines of the painter have the same places as `crop`.
const FACES: Dictionary[StringName, Rect2] = {
	&"rosa": Rect2(-78, -318, 142, 132), &"theo": Rect2(-56, -386, 126, 144), &"mei": Rect2(-38, -318, 114, 112),
	&"emil": Rect2(-62, -380, 132, 116), &"amara": Rect2(-72, -344, 134, 144),
}
## The place of a full picture, also from the middle of the lower edge.
const BODY := Rect2(-190, -440, 380, 460)
## One breath: how much taller, and how fast.
const BREATH := 0.006
const BREATH_SPEED := 1.7

## The first part of the names of the pictures.
var pictures := &"guest_"
var mood := Mood.WAITING:
	set(value):
		mood = value
		_load_pictures()

var _look := 0
var _has_glass := false
var _clock := 0.0
var _body: Texture2D
var _face: Texture2D


func _init() -> void:
	_load_pictures()


func set_look(look: int) -> void:
	_look = look
	_load_pictures()


## The customer drinks from what was served: a glass for an iced drink, a cup for all others.
func serve(drink_id: StringName) -> void:
	_has_glass = &"ice" in Content.drink(drink_id).steps
	_load_pictures()


func style() -> StringName:
	return PEOPLE[posmod(_look, PEOPLE.size())]


## Only the pictures of this person and this mood are in the memory.
func _load_pictures() -> void:
	var person := "%s%s" % [pictures, style()]
	var sip := "_sip_glass" if _has_glass else "_sip"
	_body = Art.picture(StringName(person + (sip if mood == Mood.DRINKING else "")))
	_face = null
	if mood in [Mood.PLEASED, Mood.HAPPY]:
		_face = Art.picture(StringName(person + ("_happy" if mood == Mood.HAPPY else "_pleased")))
	queue_redraw()


func _process(delta: float) -> void:
	_clock += delta
	if is_visible_in_tree():
		queue_redraw()


## The breath: how much taller than the picture.
func lift() -> float:
	return 1.0 if Art.is_calm else 1.0 + BREATH * sin(_clock * BREATH_SPEED)


func _draw() -> void:
	draw_set_transform(Vector2(size.x / 2.0, size.y), 0.0, Vector2(1.0, lift()))
	if _body == null:
		Art.ellipse(self, Vector2(0, -40), Vector2(140, 150), Art.TEAL)
		Art.ellipse(self, Vector2(0, -260), Vector2(66, 74), Art.PLASTER_SHADE)
		return
	draw_texture_rect(_body, BODY, false)
	if _face != null:
		draw_texture_rect(_face, FACES[style()], false)
