class_name IceStation
extends Station
## The ice step: a small packing puzzle. The pieces on the tray fill the glass exactly up to the
## line, if the player finds how. The seed chooses the pieces.
##
## All positions are in stage coordinates: a 1280x720 area in the centre of the screen.
## Grid cells count from the top left of the glass. The rows above LINE_ROW stay free.

const COLS := 4
const ROWS := 6
## The first row under the ice line.
const LINE_ROW := 2
const LINE_CELLS := COLS * (ROWS - LINE_ROW)
const CELL := 84.0
const GRID_AT := Vector2(160, 116)
const IN_TRAY := Vector2i(-1, -1)
const TRAY := Rect2(560, 124, 680, 450)
const TRAY_COLS := 3
const TRAY_SCALE := 0.68
## A held piece hangs this far above the finger, so the finger does not hide it.
const FINGER_GAP := 40.0
## A piece snaps to a free place that is not farther than this, in cells.
const SNAP := 0.8
## A shorter move is a tap, and leaves the piece where it is.
const TAP_SLOP := 14.0
const MIN_PIECES := 4
const MAX_PIECES := 6
## Different full glasses that each puzzle has at least. Fewer is too hard for 20 seconds.
const MIN_SOLUTIONS := 3
## Rows from top to bottom. The game has no rotation, so each direction is a shape.
const SHAPES: Array[String] = [
	"#", "##", "#/#", "###", "#/#/#", "##/##", "##/#.", "##/.#", "#./##", ".#/##",
	"###/#..", "###/..#", "#../###", "..#/###", "##/#./#.", "##/.#/.#", "#./#./##", ".#/.#/##",
]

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


class Piece:
	var cells: Array[Vector2i] = []
	var size := Vector2i.ZERO
	## Top left cell in the glass, or IN_TRAY.
	var cell := IN_TRAY
	## Drawn centre and scale. They glide to their place.
	var at := Vector2.ZERO
	var zoom := TRAY_SCALE
	## Seconds since the piece landed.
	var landed := INF
	## Around the centre, in units.
	var outline := PackedVector2Array()
	var picture: ColorRect

	func is_in_glass() -> bool:
		return cell != IN_TRAY

	## From the finger to the centre of the held piece.
	func lift() -> Vector2:
		return Vector2(0, -size.y * CELL / 2.0 - FINGER_GAP)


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
	var rng := RandomNumberGenerator.new()
	rng.seed = params.get("seed", 0)
	_held = -1
	for piece in _pieces:
		piece.picture.queue_free()
	_pieces.clear()
	for cells in _deal(rng):
		var piece := Piece.new()
		piece.cells.assign(cells)
		for cell in piece.cells:
			piece.size = piece.size.max(cell + Vector2i.ONE)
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
		elif piece.is_in_glass():
			goal = _cell_center(piece, piece.cell)
		var glide := 1.0 - exp(-delta * 22.0)
		piece.at = piece.at.lerp(goal, glide)
		piece.zoom = lerpf(piece.zoom, 1.0 if index == _held or piece.is_in_glass() else TRAY_SCALE, glide)
		piece.landed += delta
		_place(piece)
	_back.queue_redraw()


func _assist_values() -> Dictionary:
	return {"fill": 1.0}


## The filled part of the glass under the line, 0 to 1.
func fill() -> float:
	return (_cells_in_glass() - _cells_over_line()) / float(LINE_CELLS)


## True when the piece can lie with its top left cell at `at`.
func fits(index: int, at: Vector2i) -> bool:
	var taken: Dictionary[Vector2i, bool] = {}
	for other in _pieces:
		if other != _pieces[index] and other.is_in_glass():
			for cell in other.cells:
				taken[other.cell + cell] = true
	return _is_free(_pieces[index].cells, at, taken)


## The touch area of a piece on the tray.
func slot_rect(index: int) -> Rect2:
	var slot := TRAY.size / Vector2(TRAY_COLS, ceilf(MAX_PIECES / float(TRAY_COLS)))
	return Rect2(TRAY.position + slot * Vector2(index % TRAY_COLS, floorf(index / float(TRAY_COLS))), slot)


# --- The puzzle ---

## Cuts the area under the line into pieces and mixes them, until it is a real puzzle.
static func _deal(rng: RandomNumberGenerator) -> Array[Array]:
	var pieces := _cut(rng)
	while pieces.size() < MIN_PIECES or pieces.size() > MAX_PIECES or _solves_itself(pieces) or _solutions(pieces) < MIN_SOLUTIONS:
		pieces = _cut(rng)
	return pieces


static func _cut(rng: RandomNumberGenerator) -> Array[Array]:
	var pieces: Array[Array] = []
	var taken: Dictionary[Vector2i, bool] = {}
	for y in range(LINE_ROW, ROWS):
		for x in COLS:
			while not taken.has(Vector2i(x, y)):
				var cells := _parse(SHAPES[rng.randi_range(0, SHAPES.size() - 1)])
				var at := Vector2i(x, y) - cells[0]
				if _is_free(cells, at, taken):
					for cell in cells:
						taken[at + cell] = true
					pieces.insert(rng.randi_range(0, pieces.size()), cells)
	return pieces


## Counts the different full glasses, up to MIN_SOLUTIONS. Each step fills the first gap, once
## with each different shape, so equal pieces do not count twice.
static func _solutions(pieces: Array[Array], taken: Dictionary[Vector2i, bool] = {}) -> int:
	if pieces.is_empty():
		return 1
	var gap := Vector2i(0, LINE_ROW)
	while taken.has(gap):
		gap = Vector2i(gap.x + 1, gap.y) if gap.x + 1 < COLS else Vector2i(0, gap.y + 1)
	var count := 0
	for index in pieces.size():
		var piece := pieces[index]
		var at: Vector2i = gap - piece[0]
		if count >= MIN_SOLUTIONS or pieces.find(piece) < index or not _is_free(piece, at, taken):
			continue
		var next := taken.duplicate()
		for cell: Vector2i in piece:
			next[at + cell] = true
		var rest := pieces.duplicate()
		rest.remove_at(index)
		count += _solutions(rest, next)
	return count


## True when it is enough to put each piece at the lowest free place, in tray order.
static func _solves_itself(pieces: Array[Array]) -> bool:
	var taken: Dictionary[Vector2i, bool] = {}
	for piece in pieces:
		var place := IN_TRAY
		for y in range(ROWS - 1, LINE_ROW - 1, -1):
			for x in COLS:
				if place == IN_TRAY and _is_free(piece, Vector2i(x, y), taken):
					place = Vector2i(x, y)
		if place == IN_TRAY:
			return false
		for cell: Vector2i in piece:
			taken[place + cell] = true
	return true


static func _is_free(cells: Array, at: Vector2i, taken: Dictionary[Vector2i, bool]) -> bool:
	for offset: Vector2i in cells:
		var cell := at + offset
		if cell.x < 0 or cell.y < 0 or cell.x >= COLS or cell.y >= ROWS or taken.has(cell):
			return false
	return true


## The cells of a shape, from the top left.
static func _parse(shape: String) -> Array[Vector2i]:
	var cells: Array[Vector2i] = []
	var rows := shape.split("/")
	for y in rows.size():
		for x in rows[y].length():
			if rows[y][x] == "#":
				cells.append(Vector2i(x, y))
	return cells


# --- Play ---

func _piece_at(point: Vector2) -> int:
	var cell := Vector2i(((point - GRID_AT) / CELL).floor())
	for index in _pieces.size():
		var piece := _pieces[index]
		if piece.is_in_glass() and cell - piece.cell in piece.cells or not piece.is_in_glass() and slot_rect(index).has_point(point):
			return index
	return -1


## The free place nearest to the held piece, or IN_TRAY.
func _aim() -> Vector2i:
	if _held == -1 or not _is_dragged:
		return IN_TRAY
	var piece := _pieces[_held]
	var corner := (_finger_at + piece.lift() - GRID_AT) / CELL - Vector2(piece.size) / 2.0
	var best := IN_TRAY
	var best_distance := SNAP
	for y in ROWS:
		for x in COLS:
			var distance := corner.distance_to(Vector2(x, y))
			if distance <= best_distance and fits(_held, Vector2i(x, y)):
				best = Vector2i(x, y)
				best_distance = distance
	return best


## Ends a hold: into the glass, or back to where the piece was, or out to the tray.
func _put_down() -> void:
	if _held == -1:
		return
	var piece := _pieces[_held]
	var place := _aim()
	var glass := Rect2(GRID_AT, Vector2(COLS, ROWS) * CELL)
	if place != IN_TRAY:
		piece.cell = place
		piece.landed = 0.0
		feedback.emit(&"ice_clink")
	elif _is_dragged and not glass.has_point(_finger_at + piece.lift()):
		piece.cell = IN_TRAY
	_held = -1
	_refresh()


func _cell_center(piece: Piece, cell: Vector2i) -> Vector2:
	return GRID_AT + (Vector2(cell) + Vector2(piece.size) / 2.0) * CELL


func _cells_in_glass() -> int:
	var count := 0
	for piece in _pieces:
		if piece.is_in_glass():
			count += piece.cells.size()
	return count


func _cells_over_line() -> int:
	var count := 0
	for piece in _pieces:
		for cell in piece.cells:
			if piece.is_in_glass() and piece.cell.y + cell.y < LINE_ROW:
				count += 1
	return count


func _refresh() -> void:
	_done.visible = not assist and _cells_in_glass() > 0
	if _cells_in_glass() == 0:
		_message.text = ""
	elif _cells_over_line() > 0:
		_message.text = "Ice above the line takes the place of the drink."
	elif fill() < 1.0:
		_message.text = "Still some gaps. Less ice melts faster and makes a thin drink."
	else:
		_message.text = "Full to the line, with room for the drink. Lovely!"
	for piece in _pieces:
		_place(piece)
	_back.queue_redraw()
	_shapes.queue_redraw()
	_words.queue_redraw()


## Ice above the line costs as much as a gap of the same size.
func _on_done() -> void:
	_finish(fill() - _cells_over_line() / float(LINE_CELLS), {"fill": fill()})


# --- The picture ---

## Makes the rounded outline. Each row of a shape has no gap, so one box for each row is enough.
func _carve(piece: Piece) -> void:
	var shape := PackedVector2Array()
	for y in piece.size.y:
		var row := piece.cells.filter(func(cell: Vector2i) -> bool: return cell.y == y)
		var from := (Vector2(row[0] as Vector2i) - Vector2(piece.size) / 2.0) * CELL
		var to := (Vector2((row[-1] as Vector2i) + Vector2i.ONE) - Vector2(piece.size) / 2.0) * CELL
		var box := PackedVector2Array([from, Vector2(to.x, from.y), to, Vector2(from.x, to.y)])
		shape = box if shape.is_empty() else Geometry2D.merge_polygons(shape, box)[0]
	var corners := Geometry2D.offset_polygon(shape, -ROUND - GAP)[0]
	piece.outline = Geometry2D.offset_polygon(corners, ROUND, Geometry2D.JOIN_ROUND)[0]
	piece.picture = Art.live(_ice, Rect2(Vector2.ZERO, Vector2(piece.size) * CELL), preload("res://scripts/stations/ice/piece.gdshader"))
	piece.picture.pivot_offset = piece.picture.size / 2.0
	Art.set_value(piece.picture, &"corners", corners)
	Art.set_value(piece.picture, &"count", corners.size())
	Art.set_value(piece.picture, &"area", piece.picture.size)
	Art.set_value(piece.picture, &"round_by", ROUND)
	Art.set_value(piece.picture, &"grain", Vector2(83, 47) * _pieces.size())


## The centre of a piece that stands on its shelf.
func _rest(index: int) -> Vector2:
	var slot := slot_rect(index)
	return Vector2(slot.get_center().x, slot.end.y - SHELF_UP + GAP * TRAY_SCALE - _pieces[index].size.y * CELL * TRAY_SCALE / 2.0)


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
	for y in range(LINE_ROW, ROWS):
		for x in COLS:
			var cell := Rect2(GRID_AT + Vector2(x, y) * CELL, Vector2.ONE * CELL).grow(-8)
			on.draw_rect(cell, Color(ICE_EDGE, 0.10))
			# Only the corners are strong, so that an empty place does not look like a piece.
			for corner: Vector2 in [Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)]:
				var at := cell.position + corner * cell.size
				var way := (Vector2(0.5, 0.5) - corner) * 2.0 * GRID_CORNER
				on.draw_polyline([at + Vector2(way.x, 0), at, at + Vector2(0, way.y)], Color(ICE_EDGE, 0.9), 2.5, true)
	for index in _pieces.size():
		var piece := _pieces[index]
		if index != _held and not piece.is_in_glass():
			var wide := piece.size.x * CELL * TRAY_SCALE
			var foot := Vector2(piece.at.x + 8, slot_rect(index).end.y - SHELF_UP)
			Art.shadow(on, foot, Vector2(wide * 0.62, 9), 0.9)
	if _aim() == IN_TRAY:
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
	var y := GRID_AT.y + LINE_ROW * CELL
	return [Vector2(GRID_AT.x - 24, y), Vector2(GRID_AT.x + COLS * CELL + 24, y)]


func _draw_line(on: CanvasItem) -> void:
	var line := ice_line()
	Art.mark(on, line[0], line[1])


func _draw_words(on: CanvasItem) -> void:
	var font := get_theme_default_font()
	var line_y := ice_line()[0].y
	on.draw_string(font, Vector2(10, line_y + 9), "Ice line", HORIZONTAL_ALIGNMENT_RIGHT, 114, 26, Art.BERRY)
	if _cells_over_line() == 0:
		on.draw_string(font, Vector2(GRID_AT.x, line_y - 74), "for the drink", HORIZONTAL_ALIGNMENT_CENTER, COLS * CELL, 26, Art.INK)
