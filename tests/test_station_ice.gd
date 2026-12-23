extends RefCounted
## The ice station: fit the pieces in the glass, up to the line.

const SCENE := "res://scenes/stations/ice.tscn"
const SEEDS := 51

var _results: Array[StepResult] = []


func _station(t: TestContext, params: Dictionary = {}, assist := false) -> IceStation:
	var station := (load(SCENE) as PackedScene).instantiate() as IceStation
	station.assist = assist
	station.finished.connect(func(result: StepResult) -> void: _results.append(result))
	t.tree.root.add_child(station)
	station.set_process(false)
	station.begin(params)
	return station


func _touch(pressed: bool, at: Vector2, index := 1834729) -> InputEventScreenTouch:
	var event := InputEventScreenTouch.new()
	event.index = index
	event.pressed = pressed
	event.position = at
	return event


func _drag(at: Vector2, index := 1834729) -> InputEventScreenDrag:
	var event := InputEventScreenDrag.new()
	event.index = index
	event.position = at
	return event


## Where a finger touches a piece now, in station coordinates.
func _grip(station: IceStation, piece: int) -> Vector2:
	var ice := station._pieces[piece].ice
	var at := station.slot_rect(piece).get_center()
	if ice.is_in_glass():
		at = IceStation.GRID_AT + (Vector2(ice.cell + ice.cells[0]) + Vector2(0.5, 0.5)) * IceStation.CELL
	return station._stage.position + at


## Where the finger must be, so that the piece hangs over `cell`.
func _over(station: IceStation, piece: int, cell: Vector2) -> Vector2:
	var ice := station._pieces[piece]
	return station._stage.position + IceStation.GRID_AT + (cell + Vector2(ice.ice.size) / 2.0) * IceStation.CELL - ice.lift()


func _move(station: IceStation, piece: int, cell: Vector2) -> void:
	station.feed(_touch(true, _grip(station, piece)))
	station.feed(_drag(_over(station, piece, cell)))
	station.advance(0.1)
	station.feed(_touch(false, _over(station, piece, cell)))


func _done(station: IceStation) -> void:
	(station.get_node("%Done") as Button).pressed.emit()


## An own solver, so the test does not trust the dealer: the cell of each piece, or empty.
func _solve(shapes: Array, taken: Dictionary = {}, index := 0) -> Array[Vector2i]:
	var none: Array[Vector2i] = []
	if index == shapes.size():
		return none
	for y in range(IceRules.LINE_ROW, IceRules.ROWS):
		for x in IceRules.COLS:
			var at := Vector2i(x, y)
			var cells: Array = (shapes[index] as Array).map(func(c: Vector2i) -> Vector2i: return c + at)
			if cells.any(func(c: Vector2i) -> bool: return c.x >= IceRules.COLS or c.y >= IceRules.ROWS or taken.has(c)):
				continue
			var next := taken.duplicate()
			for c: Vector2i in cells:
				next[c] = true
			var rest := _solve(shapes, next, index + 1)
			if index + 1 + rest.size() == shapes.size():
				rest.push_front(at)
				return rest
	return none


## The different full glasses, up to `limit`. Two equal pieces that change places are one glass.
func _count_layouts(shapes: Array, limit: int, taken: Dictionary = {}, layout: Array[String] = [], found: Dictionary = {}) -> int:
	if layout.size() == shapes.size():
		var key := layout.duplicate()
		key.sort()
		found[str(key)] = true
		return found.size()
	for y in range(IceRules.LINE_ROW, IceRules.ROWS):
		for x in IceRules.COLS:
			var cells: Array = (shapes[layout.size()] as Array).map(func(c: Vector2i) -> Vector2i: return c + Vector2i(x, y))
			if found.size() >= limit or cells.any(func(c: Vector2i) -> bool: return c.x >= IceRules.COLS or c.y >= IceRules.ROWS or taken.has(c)):
				continue
			var next := taken.duplicate()
			for c: Vector2i in cells:
				next[c] = true
			var longer := layout.duplicate()
			longer.append(str(cells))
			_count_layouts(shapes, limit, next, longer, found)
	return found.size()


func _shapes(station: IceStation) -> Array:
	return station._pieces.map(func(p: IceStation.Piece) -> Array: return p.ice.cells)


## Each piece in tray order at the lowest free place, from the left: a player who does not look.
func _careless(station: IceStation) -> void:
	for piece in station._pieces.size():
		var is_placed := false
		for y in range(IceRules.ROWS - 1, -1, -1):
			for x in IceRules.COLS:
				if not is_placed and station.rules.fits(piece, Vector2i(x, y)):
					_move(station, piece, Vector2(x, y))
					is_placed = true


func test_perfect_play(t: TestContext) -> void:
	var station := _station(t)
	var solution := _solve(_shapes(station))
	for piece in solution.size():
		_move(station, piece, Vector2(solution[piece]))
	t.equal(_results.size(), 0, "a release does not finish the step")
	t.equal(station._message.text, "Full to the line, with room for the drink. Lovely!", "words for a full glass")
	_done(station)
	t.equal(_results.size(), 1, "Done finishes the step")
	t.near(_results[0].quality, 1.0, 0.0001, "quality")
	t.equal(_results[0].values, {"fill": 1.0}, "values")
	t.equal(typeof(_results[0].values["fill"]), TYPE_FLOAT, "fill is a float")
	station.free()


func test_poor_play(t: TestContext) -> void:
	var station := _station(t)
	var low := station._pieces.find_custom(func(p: IceStation.Piece) -> bool: return p.ice.size.y <= IceRules.LINE_ROW)
	var size := station._pieces[low].ice.cells.size()
	t.equal(station._message.text, "", "no words for an empty glass")
	_move(station, low, Vector2.ZERO)
	t.equal(station._message.text, "Ice above the line takes the place of the drink.", "words for ice above the line")
	_done(station)
	t.near(_results[0].values["fill"] as float, 0.0, 0.0001, "ice above the line does not fill the glass")
	t.near(_results[0].quality, 0.0, 0.0001, "quality of ice above the line only")
	station.begin({})
	t.check(not station._pieces[low].ice.is_in_glass(), "begin empties the glass")
	_move(station, low, Vector2(0, IceRules.LINE_ROW))
	t.equal(station._message.text, "Still some gaps. Less ice melts faster and makes a thin drink.", "words for gaps")
	_done(station)
	t.near(_results[1].values["fill"] as float, size / 16.0, 0.0001, "fill of one piece")
	t.near(_results[1].quality, size / 16.0, 0.0001, "quality of one piece")
	station.free()


func test_ice_above_the_line_costs_like_a_gap(t: TestContext) -> void:
	var station := _station(t)
	# Two pieces under the line, one above it.
	var under := 0
	for piece in 2:
		var place := _solve(_shapes(station))[piece]
		_move(station, piece, Vector2(place))
		under += station._pieces[piece].ice.cells.size()
	_move(station, 2, Vector2.ZERO)
	var above := 0
	for cell in station._pieces[2].ice.cells:
		above += int(station._pieces[2].ice.cell.y + cell.y < IceRules.LINE_ROW)
	under += station._pieces[2].ice.cells.size() - above
	t.check(above > 0, "ice is above the line")
	_done(station)
	t.near(_results[0].values["fill"] as float, under / 16.0, 0.0001, "fill counts only the ice under the line")
	t.near(_results[0].quality, (under - above) / 16.0, 0.0001, "quality")
	station.free()


func test_every_seed_is_a_puzzle(t: TestContext) -> void:
	var station := _station(t)
	var deals: Dictionary[String, bool] = {}
	for seed_value in SEEDS:
		station.begin({"seed": seed_value})
		var shapes := _shapes(station)
		deals[str(shapes)] = true
		t.check(shapes.size() >= 4 and shapes.size() <= 6, "seed %d: %d pieces" % [seed_value, shapes.size()])
		t.equal(_solve(shapes).size(), shapes.size(), "seed %d has a solution" % seed_value)
		t.equal(_count_layouts(shapes, 3), 3, "seed %d has 3 different solutions" % seed_value)
		_careless(station)
		t.check(station.rules.fill() < 1.0, "seed %d: careless play does not fill the glass" % seed_value)
		station.begin({"seed": seed_value})
		t.equal(_shapes(station), shapes, "seed %d gives the same pieces again" % seed_value)
	t.check(deals.size() > 40, "the seeds give different puzzles (%d)" % deals.size())
	station.free()


func test_piece_can_move_and_come_out(t: TestContext) -> void:
	var station := _station(t)
	_move(station, 0, Vector2(0.3, 2.3))
	t.equal(station._pieces[0].ice.cell, Vector2i(0, 2), "a piece snaps to the nearest place")
	_move(station, 0, Vector2(1, 3))
	t.equal(station._pieces[0].ice.cell, Vector2i(1, 3), "a placed piece moves")
	station.feed(_touch(true, _grip(station, 0)))
	station.feed(_touch(false, _grip(station, 0) + Vector2(5, 5)))
	t.equal(station._pieces[0].ice.cell, Vector2i(1, 3), "a tap does not move it")
	_move(station, 1, Vector2(1, 3))
	t.check(station._pieces[1].ice.cell != Vector2i(1, 3), "two pieces cannot be in one place")
	station.begin({})
	_move(station, 0, Vector2(1, 3))
	station.feed(_touch(true, _grip(station, 0)))
	station.feed(_touch(false, station._stage.position + Vector2(900, 400)))
	t.check(not station._pieces[0].ice.is_in_glass(), "a piece comes out of the glass")
	t.equal(station.rules.fill(), 0.0, "and the glass is empty")
	station.free()


func test_second_finger_and_lost_touch(t: TestContext) -> void:
	var station := _station(t)
	station.feed(_touch(true, _grip(station, 0)))
	station.feed(_drag(_over(station, 0, Vector2(0, 3))))
	station.feed(_touch(true, _grip(station, 1), 2))
	station.feed(_drag(Vector2.ZERO, 2))
	station.feed(_touch(false, Vector2.ZERO, 2))
	t.equal(station._held, 0, "a second finger does not take the piece")
	t.tree.root.propagate_notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	t.equal(station._held, -1, "a focus loss puts the piece down")
	t.equal(station._pieces[0].ice.cell, Vector2i(0, 3), "in the place below it")
	station.feed(_touch(true, _grip(station, 0)))
	station.feed(_drag(_over(station, 0, Vector2(1, 1))))
	station.feed(_touch(true, _grip(station, 2)))
	t.equal(station._held, 2, "a new press after a lost release takes the new piece")
	t.equal(station._pieces[0].ice.cell, Vector2i(1, 1), "and the old one lands where it hung")
	_done(station)
	t.equal(_results.size(), 1, "Done works while a finger holds a piece")
	station.free()


func test_assist(t: TestContext) -> void:
	var station := _station(t, {}, true)
	t.check(not (station.get_node("%Done") as Button).visible, "only the Assist button shows")
	station.assist_button().pressed.emit()
	t.near(_results[0].quality, Station.ASSIST_QUALITY, 0.0001, "quality")
	t.equal(_results[0].values, {"fill": 1.0}, "values")
	station.free()


func test_touch_sizes(t: TestContext) -> void:
	var station := _station(t)
	await t.tree.process_frame
	t.check(IceStation.CELL >= 80.0, "the smallest piece in the glass")
	for piece in 6:
		var slot := station.slot_rect(piece)
		t.check(slot.size.x >= 80.0 and slot.size.y >= 80.0, "tray place %d" % piece)
	_move(station, 0, Vector2(0, 3))
	var done := station.get_node("%Done") as Button
	t.check(done.visible and done.size.x >= 80.0 and done.size.y >= 80.0, "Done")
	for piece in station._pieces.size():
		for row: int in [0, IceRules.ROWS - station._pieces[piece].ice.size.y]:
			var finger := _over(station, piece, Vector2(0, row)) - station._stage.position
			t.check(Rect2(0, 0, 1280, 700).has_point(finger), "the finger stays on the screen: %s" % finger)
	station.free()


## The picture of a piece covers exactly its cells, and its outline stays inside them.
func test_the_picture_agrees_with_the_grid(t: TestContext) -> void:
	var station := _station(t)
	var solution := _solve(_shapes(station))
	for piece in solution.size():
		_move(station, piece, Vector2(solution[piece]))
	for frame in 180:
		station.advance(1.0 / 60.0)
	for piece in station._pieces:
		var cells := Rect2(IceStation.GRID_AT + Vector2(piece.ice.cell) * IceStation.CELL, Vector2(piece.ice.size) * IceStation.CELL)
		t.check(piece.picture.position.distance_to(cells.position) < 0.5 and piece.picture.size.is_equal_approx(cells.size), "%s is at %s" % [piece.picture.get_rect(), cells])
		t.near(piece.picture.scale.x, 1.0, 0.001, "full size in the glass")
		t.equal(piece.picture.mouse_filter, Control.MOUSE_FILTER_IGNORE, "it takes no touches")
		var corners: PackedVector2Array = (piece.picture.material as ShaderMaterial).get_shader_parameter("corners")
		t.check(corners.size() >= 4 and corners.size() <= 8, "%d corners fit the shader" % corners.size())
		for point in piece.outline:
			var cell := Vector2i(((point + cells.size / 2.0) / IceStation.CELL).floor())
			t.check(cell in piece.ice.cells, "the outline stays in the cells")
	station.free()


## The line is where the rule counts from, and a piece lands where its shadow was.
func test_the_marks_agree_with_the_rules(t: TestContext) -> void:
	var station := _station(t)
	var line := station.ice_line()
	t.equal(line[0].y, line[1].y, "a level line")
	var piece := station._pieces[0]
	for row: int in [IceRules.LINE_ROW, IceRules.LINE_ROW - 1]:
		var way := _over(station, 0, Vector2(0, row))
		station.feed(_touch(true, _grip(station, 0)))
		station.feed(_drag(way))
		var shadow := station.landing()
		station.feed(_touch(false, way))
		for frame in 180:
			station.advance(1.0 / 60.0)
		t.check(piece.at.distance_to(shadow) < 0.5, "row %d: it is at %s, the shadow was at %s" % [row, piece.at, shadow])
		var top := piece.picture.position.y
		t.near(top - line[0].y, (row - IceRules.LINE_ROW) * IceStation.CELL, 0.5, "row %d: the top of the ice and the line" % row)
		t.equal(station.rules.cells_over_line() > 0, row < IceRules.LINE_ROW, "row %d: ice over the line" % row)
	t.check(line[0].x < IceStation.GRID_AT.x and line[1].x > IceStation.GRID_AT.x + IceRules.COLS * IceStation.CELL, "from wall to wall")
	station.free()
