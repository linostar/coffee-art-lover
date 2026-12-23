extends RefCounted
## The TouchReset autoload: a button that is held at a pause or a focus loss works again
## afterwards, also when its release never came. A new tap has a new touch index, as on iOS.

const FOCUS_LOSSES: Array[int] = [Node.NOTIFICATION_WM_WINDOW_FOCUS_OUT, Node.NOTIFICATION_APPLICATION_FOCUS_OUT]

var _pressed: Array[String] = []


## A 200x100 button that records its presses, in `parent`.
func _button(parent: Node, name: String, at: Vector2) -> Button:
	var button := Button.new()
	button.name = name
	button.position = at
	button.size = Vector2(200, 100)
	button.pressed.connect(func() -> void: _pressed.append(name))
	parent.add_child(button)
	return button


func _screen(t: TestContext) -> Control:
	var screen := Control.new()
	screen.set_anchors_preset(Control.PRESET_FULL_RECT)
	t.tree.root.add_child(screen)
	return screen


func _touch(t: TestContext, button: Button, index: int, pressed: bool) -> void:
	var event := InputEventScreenTouch.new()
	event.index = index
	event.pressed = pressed
	event.position = button.get_global_rect().get_center()
	t.tree.root.push_input(event, true)


func _tap(t: TestContext, button: Button, index: int) -> void:
	_touch(t, button, index, true)
	_touch(t, button, index, false)


func test_button_held_at_a_pause_works_after_it(t: TestContext) -> void:
	var screen := _screen(t)
	var stop := _button(screen, "Stop", Vector2(100, 100))
	await t.tree.process_frame
	_touch(t, stop, 1834729, true)
	t.tree.paused = true
	_touch(t, stop, 1834729, false)
	t.tree.paused = false
	t.equal(_pressed, [], "the pause does not press the button")
	_tap(t, stop, 1834730)
	t.equal(_pressed, ["Stop"], "a tap with a new index presses once")
	_tap(t, stop, 1834731)
	t.equal(_pressed, ["Stop", "Stop"], "and the next one too")
	screen.free()


func test_button_held_at_a_focus_loss_works_after_it(t: TestContext) -> void:
	for what in FOCUS_LOSSES:
		_pressed.clear()
		var screen := _screen(t)
		var stop := _button(screen, "Stop", Vector2(100, 100))
		await t.tree.process_frame
		_touch(t, stop, 7, true)
		t.tree.root.propagate_notification(what)
		t.equal(_pressed, [], "the focus loss does not press the button")
		_tap(t, stop, 8)
		t.equal(_pressed, ["Stop"], "a tap with a new index presses once")
		screen.free()


## The menu is on a CanvasLayer, which the visibility of the scene root does not reach.
func test_pause_menu_button_works_after_a_focus_loss(t: TestContext) -> void:
	var screen := _screen(t)
	var layer := CanvasLayer.new()
	layer.process_mode = Node.PROCESS_MODE_ALWAYS
	screen.add_child(layer)
	var resume := _button(layer, "Resume", Vector2(400, 300))
	await t.tree.process_frame
	t.tree.paused = true
	_touch(t, resume, 7, true)
	t.tree.root.propagate_notification(Node.NOTIFICATION_WM_WINDOW_FOCUS_OUT)
	_tap(t, resume, 8)
	t.equal(_pressed, ["Resume"], "a tap with a new index presses once during the pause")
	t.tree.paused = false
	screen.free()


## The pause comes from inside the button's own `pressed`.
func test_pause_button_works_every_time(t: TestContext) -> void:
	var screen := _screen(t)
	var pause := _button(screen, "Pause", Vector2(100, 100))
	pause.pressed.connect(func() -> void: t.tree.paused = true)
	await t.tree.process_frame
	for index: int in [1, 2]:
		_tap(t, pause, index)
		t.check(t.tree.paused, "tap %d pauses" % index)
		t.tree.paused = false
	t.equal(_pressed, ["Pause", "Pause"], "one press for each tap")
	screen.free()


func test_focus_and_looks_stay_the_same(t: TestContext) -> void:
	var screen := _screen(t)
	var box := VBoxContainer.new()
	screen.add_child(box)
	var first := _button(box, "First", Vector2.ZERO)
	var toggle := _button(box, "Toggle", Vector2.ZERO)
	toggle.toggle_mode = true
	toggle.button_pressed = true
	var hidden := _button(box, "Hidden", Vector2.ZERO)
	hidden.hide()
	for hide_ring: bool in [false, true]:
		first.grab_focus(hide_ring)
		await t.tree.process_frame
		var rects: Array[Rect2] = [first.get_global_rect(), toggle.get_global_rect()]
		t.tree.paused = true
		t.tree.paused = false
		t.check(first.has_focus(), "the focus stays")
		t.equal(first.has_focus(true), not hide_ring, "the focus ring stays as it was")
		t.check(first.is_visible_in_tree() and toggle.is_visible_in_tree(), "visible again before the next frame")
		t.check(not hidden.visible, "a hidden button stays hidden")
		t.check(toggle.button_pressed, "a toggle keeps its state")
		await t.tree.process_frame
		t.equal([first.get_global_rect(), toggle.get_global_rect()] as Array[Rect2], rects, "nothing moves")
	t.equal(_pressed, [], "nothing is pressed")
	screen.free()


class Hold extends Station:
	var begins := 0
	var holding := false
	var clock := 0.0

	func _station_begin(_params: Dictionary) -> void:
		begins += 1
		var done := Button.new()
		done.name = "Done"
		done.position = Vector2(900, 500)
		done.size = Vector2(200, 100)
		done.pressed.connect(func() -> void: _finish(1.0, {}))
		add_child(done)

	func _station_input(event: InputEvent) -> void:
		var touch := event as InputEventScreenTouch
		if touch != null:
			holding = touch.pressed

	func _station_advance(delta: float) -> void:
		clock += delta


func test_running_station_keeps_its_state(t: TestContext) -> void:
	var station := Hold.new()
	station.set_anchors_preset(Control.PRESET_FULL_RECT)
	var results: Array[StepResult] = []
	station.finished.connect(func(result: StepResult) -> void: results.append(result))
	t.tree.root.add_child(station)
	station.begin({})
	await t.tree.process_frame
	await t.tree.process_frame
	var clock := station.clock
	var done := station.get_node("Done") as Button
	_touch(t, done, 5, true)
	t.tree.paused = true
	_touch(t, done, 5, false)
	t.tree.paused = false
	t.check(station.is_running(), "still runs")
	t.equal(station.begins, 1, "is not restarted")
	t.near(station.clock, clock, 0.0001, "keeps its clock")
	t.equal(results.size(), 0, "is not finished by the pause")
	_tap(t, done, 6)
	t.equal(results.size(), 1, "Done finishes the step after the pause")
	station.free()


## A script that closes the game: the window loses the focus after the tree is gone.
## run_tests.gd fails on an engine error.
func test_a_focus_loss_outside_the_tree_gives_no_error(t: TestContext) -> void:
	var reset: Node = (load("res://scripts/ui/touch_reset.gd") as GDScript).new()
	for what in FOCUS_LOSSES:
		reset.notification(what)
	t.check(not reset.is_inside_tree(), "it ran without a tree")
	reset.free()
