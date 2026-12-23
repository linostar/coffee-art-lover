class_name IceRules
extends RefCounted
## The pieces of ice and the grid of the glass. Pure logic, no nodes.
##
## Grid cells count from the top left of the glass. The rows above LINE_ROW stay free.

const COLS := 4
const ROWS := 6
## The first row under the ice line.
const LINE_ROW := 2
const LINE_CELLS := COLS * (ROWS - LINE_ROW)
const IN_TRAY := Vector2i(-1, -1)
## A piece snaps to a free place that is not farther than this, in cells.
const SNAP := 0.8
const MIN_PIECES := 4
const MAX_PIECES := 6
## Different full glasses that each puzzle has at least. Fewer is too hard for 20 seconds.
const MIN_SOLUTIONS := 3
## Rows from top to bottom. The game has no rotation, so each direction is a shape.
const SHAPES: Array[String] = [
	"#", "##", "#/#", "###", "#/#/#", "##/##", "##/#.", "##/.#", "#./##", ".#/##",
	"###/#..", "###/..#", "#../###", "..#/###", "##/#./#.", "##/.#/.#", "#./#./##", ".#/.#/##",
]


class Piece:
	var cells: Array[Vector2i] = []
	var size := Vector2i.ZERO
	## Top left cell in the glass, or IN_TRAY.
	var cell := IN_TRAY

	func is_in_glass() -> bool:
		return cell != IN_TRAY


var pieces: Array[Piece] = []


## A new puzzle, with all pieces on the tray.
func deal(seed_value: int) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	pieces.clear()
	for cells in _deal(rng):
		var piece := Piece.new()
		piece.cells.assign(cells)
		for cell in piece.cells:
			piece.size = piece.size.max(cell + Vector2i.ONE)
		pieces.append(piece)


## The filled part of the glass under the line, 0 to 1.
func fill() -> float:
	return (cells_in_glass() - cells_over_line()) / float(LINE_CELLS)


## True when the piece can lie with its top left cell at `at`.
func fits(index: int, at: Vector2i) -> bool:
	var taken: Dictionary[Vector2i, bool] = {}
	for other in pieces:
		if other != pieces[index] and other.is_in_glass():
			for cell in other.cells:
				taken[other.cell + cell] = true
	return _is_free(pieces[index].cells, at, taken)


## The free place nearest to `corner`, in cells, or IN_TRAY.
func nearest_place(index: int, corner: Vector2) -> Vector2i:
	var best := IN_TRAY
	var best_distance := SNAP
	for y in ROWS:
		for x in COLS:
			var distance := corner.distance_to(Vector2(x, y))
			if distance <= best_distance and fits(index, Vector2i(x, y)):
				best = Vector2i(x, y)
				best_distance = distance
	return best


func cells_in_glass() -> int:
	var count := 0
	for piece in pieces:
		if piece.is_in_glass():
			count += piece.cells.size()
	return count


func cells_over_line() -> int:
	var count := 0
	for piece in pieces:
		for cell in piece.cells:
			if piece.is_in_glass() and piece.cell.y + cell.y < LINE_ROW:
				count += 1
	return count


## Ice above the line costs as much as a gap of the same size.
func quality() -> float:
	return fill() - cells_over_line() / float(LINE_CELLS)


# --- The puzzle ---

## Cuts the area under the line into pieces and mixes them, until it is a real puzzle.
static func _deal(rng: RandomNumberGenerator) -> Array[Array]:
	var shapes := _cut(rng)
	while shapes.size() < MIN_PIECES or shapes.size() > MAX_PIECES or _solves_itself(shapes) or _solutions(shapes) < MIN_SOLUTIONS:
		shapes = _cut(rng)
	return shapes


static func _cut(rng: RandomNumberGenerator) -> Array[Array]:
	var shapes: Array[Array] = []
	var taken: Dictionary[Vector2i, bool] = {}
	for y in range(LINE_ROW, ROWS):
		for x in COLS:
			while not taken.has(Vector2i(x, y)):
				var cells := _parse(SHAPES[rng.randi_range(0, SHAPES.size() - 1)])
				var at := Vector2i(x, y) - cells[0]
				if _is_free(cells, at, taken):
					for cell in cells:
						taken[at + cell] = true
					shapes.insert(rng.randi_range(0, shapes.size()), cells)
	return shapes


## Counts the different full glasses, up to MIN_SOLUTIONS. Each step fills the first gap, once
## with each different shape, so equal pieces do not count twice.
static func _solutions(shapes: Array[Array], taken: Dictionary[Vector2i, bool] = {}) -> int:
	if shapes.is_empty():
		return 1
	var gap := Vector2i(0, LINE_ROW)
	while taken.has(gap):
		gap = Vector2i(gap.x + 1, gap.y) if gap.x + 1 < COLS else Vector2i(0, gap.y + 1)
	var count := 0
	for index in shapes.size():
		var piece := shapes[index]
		var at: Vector2i = gap - piece[0]
		if count >= MIN_SOLUTIONS or shapes.find(piece) < index or not _is_free(piece, at, taken):
			continue
		var next := taken.duplicate()
		for cell: Vector2i in piece:
			next[at + cell] = true
		var rest := shapes.duplicate()
		rest.remove_at(index)
		count += _solutions(rest, next)
	return count


## True when it is enough to put each piece at the lowest free place, in tray order.
static func _solves_itself(shapes: Array[Array]) -> bool:
	var taken: Dictionary[Vector2i, bool] = {}
	for piece in shapes:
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
