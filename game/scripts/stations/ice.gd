class_name IceStation
extends Station
## The ice step: a small packing puzzle. The pieces on the tray fill the glass exactly up to the
## line, if the player finds how. The seed chooses the pieces. IceRules has the puzzle.
##
## All positions are in stage coordinates: a 1280x720 area in the centre of the screen.

const CELL := 84.0
const GRID_AT := Vector2(160, 116)
const TRAY := Rect2(560, 124, 680, 450)
const TRAY_COLS := 3
const TRAY_SCALE := 0.68
## A held piece hangs this far above the finger, so the finger does not hide it.
const FINGER_GAP := 40.0
## A shorter move is a tap, and leaves the piece where it is.
const TAP_SLOP := 14.0

## The outline of a piece: this far inside its cells, with round corners.
const GAP := 3.0
const ROUND := 14.0
## The front of the ice box, where the pieces stand (tools/paint/under_ice.gdshader).
const SHELF_UP := 8.0
const GLASS := Rect2(148, 113, 360, 521)

## Dark enough for a clear edge on the pale glass. The edge of ice.gdshaderinc.
const ICE_EDGE := Color("284544")
## The length of the lines at the corners of a cell.
const GRID_CORNER := 13.0


## A piece of the puzzle and its picture.
class Piece:
	var ice: IceRules.Piece
	## Drawn centre and scale. They glide to their place.
	var at := Vector2.ZERO
	var zoom := TRAY_SCALE
	## Seconds since the piece landed.
	var landed := INF
	## Around the centre, in units.
	var outline := PackedVector2Array()
	var picture: ColorRect

	## From the finger to the centre of the held piece.
	func lift() -> Vector2:
		return Vector2(0, -ice.size.y * CELL / 2.0 - FINGER_GAP)


var rules := IceRules.new()

## In the order of rules.pieces.
var _pieces: Array[Piece] = []
## Index of the piece under the finger, or -1.
var _held := -1
var _finger_from := Vector2.ZERO
var _finger_at := Vector2.ZERO
var _is_dragged := false

## The live parts of the picture. The ice box and the back of the glass are baked in
## game/art/ice.webp (tools/paint/under_ice.gdshader), at the places of TRAY and GLASS.
var _back: Control
var _ice: Control
## Before the front of the glass.
var _hand: Control
var _shapes: Control
var _words: Control

@onready var _stage: Control = %Stage
@onready var _instruction: Label = %Instruction
@onready var _message: Label = %Message
@onready var _done: Button = %Done


func _ready() -> void:
	_done.pressed.connect(_on_done)
	Art.backdrop(self, &"ice")
	# From the front to the back, because each one goes behind the others.
	_words = Art.layer(_stage, _draw_words, false)
	_stage.move_child(_words, 0)
	_shapes = Art.layer(_stage, _draw_line)
	_stage.move_child(_shapes, 0)
	_hand = _plain_layer()
	var glass := Art.live(_stage, GLASS.grow(6), preload("res://shaders/glass.gdshader"))
	Art.set_value(glass, &"glass", Vector4(GLASS.position.x, GLASS.position.y, GLASS.end.x, GLASS.end.y))
	Art.set_value(glass, &"area", Vector4(GLASS.position.x - 6, GLASS.position.y - 6, GLASS.size.x + 12, GLASS.size.y + 12))
	_ice = _plain_layer()
	_back = Art.layer(_stage, _draw_back)
	_stage.move_child(_back, 0)


func _plain_layer() -> Control:
	var part := Control.new()
	part.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_stage.add_child(part)
	_stage.move_child(part, 0)
	return part


func _station_begin(params: Dictionary) -> void:
	_held = -1
	for piece in _pieces:
		piece.picture.queue_free()
	_pieces.clear()
	rules.deal(params.get("seed", 0) as int)
	for ice in rules.pieces:
		var piece := Piece.new()
		piece.ice = ice
		_carve(piece)
		_pieces.append(piece)
		piece.at = _rest(_pieces.size() - 1)
	_instruction.visible = not assist
	_refresh()


func _station_input(event: InputEvent) -> void:
	var touch := event as InputEventScreenTouch
	if touch != null and touch.pressed:
		# A press while a piece is held means that the browser lost the release.
		_put_down()
		_finger_at = touch.position - _stage.position
		_finger_from = _finger_at
		_is_dragged = false
		_held = _piece_at(_finger_at)
		return
	_finger_at = event.get("position") - _stage.position
	_is_dragged = _is_dragged or _finger_at.distance_to(_finger_from) > TAP_SLOP
	if touch != null:
		_put_down()


func _station_advance(delta: float) -> void:
	for index in _pieces.size():
		var piece := _pieces[index]
		var goal := _rest(index)
		if index == _held:
			goal = _finger_at + piece.lift()
		elif piece.ice.is_in_glass():
			goal = _cell_center(piece, piece.ice.cell)
		var glide := 1.0 - exp(-delta * 22.0)
		piece.at = piece.at.lerp(goal, glide)
		piece.zoom = lerpf(piece.zoom, 1.0 if index == _held or piece.ice.is_in_glass() else TRAY_SCALE, glide)
		piece.landed += delta
		_place(piece)
	_back.queue_redraw()


func _assist_values() -> Dictionary:
	return {"fill": 1.0}


## The touch area of a piece on the tray.
func slot_rect(index: int) -> Rect2:
	var slot := TRAY.size / Vector2(TRAY_COLS, ceilf(IceRules.MAX_PIECES / float(TRAY_COLS)))
	return Rect2(TRAY.position + slot * Vector2(index % TRAY_COLS, floorf(index / float(TRAY_COLS))), slot)


# --- Play ---

func _piece_at(point: Vector2) -> int:
	var cell := Vector2i(((point - GRID_AT) / CELL).floor())
	for index in _pieces.size():
		var piece := _pieces[index]
		if piece.ice.is_in_glass() and cell - piece.ice.cell in piece.ice.cells or not piece.ice.is_in_glass() and slot_rect(index).has_point(point):
			return index
	return -1


## The free place nearest to the held piece, or IN_TRAY.
func _aim() -> Vector2i:
	if _held == -1 or not _is_dragged:
		return IceRules.IN_TRAY
	var piece := _pieces[_held]
	var corner := (_finger_at + piece.lift() - GRID_AT) / CELL - Vector2(piece.ice.size) / 2.0
	return rules.nearest_place(_held, corner)


## Ends a hold: into the glass, or back to where the piece was, or out to the tray.
func _put_down() -> void:
	if _held == -1:
		return
	var piece := _pieces[_held]
	var place := _aim()
	var glass := Rect2(GRID_AT, Vector2(IceRules.COLS, IceRules.ROWS) * CELL)
	if place != IceRules.IN_TRAY:
		piece.ice.cell = place
		piece.landed = 0.0
		feedback.emit(&"ice_clink")
	elif _is_dragged and not glass.has_point(_finger_at + piece.lift()):
		piece.ice.cell = IceRules.IN_TRAY
	_held = -1
	_refresh()


func _cell_center(piece: Piece, cell: Vector2i) -> Vector2:
	return GRID_AT + (Vector2(cell) + Vector2(piece.ice.size) / 2.0) * CELL


func _refresh() -> void:
	_done.visible = not assist and rules.cells_in_glass() > 0
	if rules.cells_in_glass() == 0:
		_message.text = ""
	elif rules.cells_over_line() > 0:
		_message.text = "Ice above the line takes the place of the drink."
	elif rules.fill() < 1.0:
		_message.text = "Still some gaps. Less ice melts faster and makes a thin drink."
	else:
		_message.text = "Full to the line, with room for the drink. Lovely!"
	for piece in _pieces:
		_place(piece)
	_back.queue_redraw()
	_shapes.queue_redraw()
	_words.queue_redraw()


func _on_done() -> void:
	_finish(rules.quality(), {"fill": rules.fill()})


# --- The picture ---

## Makes the rounded outline. Each row of a shape has no gap, so one box for each row is enough.
func _carve(piece: Piece) -> void:
	var shape := PackedVector2Array()
	for y in piece.ice.size.y:
		var row := piece.ice.cells.filter(func(cell: Vector2i) -> bool: return cell.y == y)
		var from := (Vector2(row[0] as Vector2i) - Vector2(piece.ice.size) / 2.0) * CELL
		var to := (Vector2((row[-1] as Vector2i) + Vector2i.ONE) - Vector2(piece.ice.size) / 2.0) * CELL
		var box := PackedVector2Array([from, Vector2(to.x, from.y), to, Vector2(from.x, to.y)])
		shape = box if shape.is_empty() else Geometry2D.merge_polygons(shape, box)[0]
	var corners := Geometry2D.offset_polygon(shape, -ROUND - GAP)[0]
	piece.outline = Geometry2D.offset_polygon(corners, ROUND, Geometry2D.JOIN_ROUND)[0]
	piece.picture = Art.live(_ice, Rect2(Vector2.ZERO, Vector2(piece.ice.size) * CELL), preload("res://scripts/stations/ice/piece.gdshader"))
	piece.picture.pivot_offset = piece.picture.size / 2.0
	Art.set_value(piece.picture, &"corners", corners)
	Art.set_value(piece.picture, &"count", corners.size())
	Art.set_value(piece.picture, &"area", piece.picture.size)
	Art.set_value(piece.picture, &"round_by", ROUND)
	Art.set_value(piece.picture, &"grain", Vector2(83, 47) * _pieces.size())


## The centre of a piece that stands on its shelf.
func _rest(index: int) -> Vector2:
	var slot := slot_rect(index)
	return Vector2(slot.get_center().x, slot.end.y - SHELF_UP + GAP * TRAY_SCALE - _pieces[index].ice.size.y * CELL * TRAY_SCALE / 2.0)


func _place(piece: Piece) -> void:
	var hop := 0.0
	if piece.landed < 1.0:
		hop = -16.0 * absf(sin(piece.landed * 13.0)) * exp(-piece.landed * 7.0)
	piece.picture.position = piece.at + Vector2(0, hop) - piece.picture.size / 2.0
	piece.picture.scale = Vector2.ONE * piece.zoom
	var home := _hand if _held != -1 and piece == _pieces[_held] else _ice
	if piece.picture.get_parent() != home:
		piece.picture.reparent(home)


## Behind the ice: the grid of the glass, the shadows, and the place where the held piece will land.
func _draw_back(on: CanvasItem) -> void:
	for y in range(IceRules.LINE_ROW, IceRules.ROWS):
		for x in IceRules.COLS:
			var cell := Rect2(GRID_AT + Vector2(x, y) * CELL, Vector2.ONE * CELL).grow(-8)
			on.draw_rect(cell, Color(ICE_EDGE, 0.10))
			# Only the corners are strong, so that an empty place does not look like a piece.
			for corner: Vector2 in [Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)]:
				var at := cell.position + corner * cell.size
				var way := (Vector2(0.5, 0.5) - corner) * 2.0 * GRID_CORNER
				on.draw_polyline([at + Vector2(way.x, 0), at, at + Vector2(0, way.y)], Color(ICE_EDGE, 0.9), 2.5, true)
	for index in _pieces.size():
		var piece := _pieces[index]
		if index != _held and not piece.ice.is_in_glass():
			var wide := piece.ice.size.x * CELL * TRAY_SCALE
			var foot := Vector2(piece.at.x + 8, slot_rect(index).end.y - SHELF_UP)
			Art.shadow(on, foot, Vector2(wide * 0.62, 9), 0.9)
	if _aim() == IceRules.IN_TRAY:
		return
	on.draw_set_transform(landing())
	on.draw_colored_polygon(_pieces[_held].outline, Color(ICE_EDGE, 0.42))
	var line := _pieces[_held].outline.duplicate()
	line.append(line[0])
	on.draw_polyline(line, ICE_EDGE, 4.0, true)
	on.draw_set_transform(Vector2.ZERO)


## The centre of the held piece when it lands. Only with a free place, see _aim().
func landing() -> Vector2:
	return _cell_center(_pieces[_held], _aim())


## From the left to the right end.
func ice_line() -> PackedVector2Array:
	var y := GRID_AT.y + IceRules.LINE_ROW * CELL
	return [Vector2(GRID_AT.x - 24, y), Vector2(GRID_AT.x + IceRules.COLS * CELL + 24, y)]


func _draw_line(on: CanvasItem) -> void:
	var line := ice_line()
	Art.mark(on, line[0], line[1])


func _draw_words(on: CanvasItem) -> void:
	var font := get_theme_default_font()
	var line_y := ice_line()[0].y
	on.draw_string(font, Vector2(10, line_y + 9), "Ice line", HORIZONTAL_ALIGNMENT_RIGHT, 114, 26, Art.BERRY)
	if rules.cells_over_line() == 0:
		on.draw_string(font, Vector2(GRID_AT.x, line_y - 74), "for the drink", HORIZONTAL_ALIGNMENT_CENTER, IceRules.COLS * CELL, 26, Art.INK)
