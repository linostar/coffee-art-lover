class_name Station
extends Control
## Base of every station: one step of a drink, played as one small puzzle.
##
## The caller sets `assist` and `tolerance_scale`, adds the station to the tree, calls
## begin(params) and waits for `finished(result)`, emitted once per begin().
## Touches arrive through _gui_input -> feed() in station-local coordinates. Tests call
## feed() with InputEventScreenTouch/Drag and advance(delta) directly.
##
## Subclasses override the four methods at the end and call _finish(quality, values) once.
## They do not override _process or _gui_input. With `assist` on they get no input and no
## time: the base shows one button that finishes the step. Hide gesture hints in
## _station_begin when `assist` is on, and the station's own buttons too.
## A release never finishes a step, because a browser touch cancel looks like a release. The
## player finishes with a Button. Every other visual child needs mouse_filter = IGNORE, or it
## takes the touches from the station (tools/check_project.gd checks this).
## A station scene that runs alone (F6) begins by itself with empty params, so every
## param needs a default.

signal finished(result: StepResult)
## A cue for sound and effects. The base emits station_success (quality of at least
## ASSIST_QUALITY) or station_sloppy just before `finished`.
signal feedback(kind: StringName)

## The "Good" result of an Assist press.
const ASSIST_QUALITY := 0.75
## A score falls from 1 at the edge of its window to 0 at FALLOFF windows beyond it.
const FALLOFF := 2.0
const ASSIST_CAPTION := "Do this step for me"

## Set before begin().
var assist := false
## Multiplies every tolerance window; more than 1 is easier. Set before begin().
var tolerance_scale := 1.0

var _running := false
var _finger := Finger.new()
var _assist_button: Button


## Starts the station, or restarts a running one.
func begin(params: Dictionary) -> void:
	_running = true
	_finger = Finger.new()
	_remove_assist_button()
	print("[Station] %s begin %s (assist %s)" % [name, params, assist])
	_station_begin(params)
	# _station_begin can finish at once, and `finished` can even start the next begin().
	if assist and _running and _assist_button == null:
		_add_assist_button()


## Hands one event to the station. Only the first finger that presses is followed, until it lifts.
func feed(event: InputEvent) -> void:
	if _running and not assist and _finger.follows(event):
		_station_input(event)


## Moves the station's clock. Called every frame.
func advance(delta: float) -> void:
	if _running and not assist:
		_station_advance(delta)


func is_running() -> bool:
	return _running


## The Assist button while it shows, else null.
func assist_button() -> Button:
	return _assist_button


## What goes on in the station now and can be heard: x is how much of it (0 to 1), y how high it sounds (1 is
## normal). Empty when nothing goes on. DrinkFlow reads it in each frame, and the names are loops of Sound.
func loops() -> Dictionary[StringName, Vector2]:
	return {}


## 1.0 while `error` is within `window` (times tolerance_scale), then falls linearly to 0.0.
func window_score(error: float, window: float) -> float:
	var scaled := window * tolerance_scale
	if absf(error) <= scaled:
		return 1.0
	return clampf(1.0 - (absf(error) - scaled) / (scaled * FALLOFF), 0.0, 1.0)


## NOTIFICATION_READY and not _ready(): a subclass that defines _ready() cannot replace this.
func _notification(what: int) -> void:
	match what:
		NOTIFICATION_READY:
			if get_tree().current_scene == self:
				begin({})
		NOTIFICATION_APPLICATION_FOCUS_OUT, NOTIFICATION_WM_WINDOW_FOCUS_OUT, NOTIFICATION_PAUSED:
			# The release may never arrive now. The station gets one, so a hold ends.
			var release := _finger.lift()
			if release != null and _running and not assist:
				_station_input(release)


func _gui_input(event: InputEvent) -> void:
	if event is InputEventScreenTouch or event is InputEventScreenDrag:
		feed(event)
		accept_event()


func _process(delta: float) -> void:
	advance(delta)


## Ends the step. Only the first call per begin() counts.
func _finish(quality: float, values: Dictionary) -> void:
	if not _running:
		return
	_running = false
	_remove_assist_button()
	var result := StepResult.new(quality, values)
	print("[Station] %s finished, quality %.3f %s" % [name, result.quality, values])
	feedback.emit(&"station_success" if result.quality >= ASSIST_QUALITY else &"station_sloppy")
	finished.emit(result)


func _add_assist_button() -> void:
	_assist_button = Button.new()
	_assist_button.name = "AssistButton"
	_assist_button.text = ASSIST_CAPTION
	_assist_button.accessibility_name = ASSIST_CAPTION
	_assist_button.focus_mode = Control.FOCUS_ALL
	var place := _assist_place()
	_assist_button.set_anchors_preset(Control.PRESET_CENTER)
	_assist_button.offset_left = place.position.x
	_assist_button.offset_right = place.end.x
	_assist_button.offset_top = place.position.y
	_assist_button.offset_bottom = place.end.y
	# A small place takes the words in two lines.
	_assist_button.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_assist_button.add_theme_font_size_override(&"font_size", 34 if place.size.x > 300.0 else 28)
	_assist_button.pressed.connect(func() -> void: _finish(ASSIST_QUALITY, _assist_values()))
	add_child(_assist_button)
	if is_inside_tree():
		_assist_button.grab_focus()


func _remove_assist_button() -> void:
	if _assist_button == null:
		return
	remove_child(_assist_button)
	_assist_button.queue_free()
	_assist_button = null


## Lays out the visuals and resets the puzzle.
func _station_begin(_params: Dictionary) -> void:
	pass


## A touch or drag of the followed finger, in station-local coordinates. A focus loss or a
## pause sends a release. After a lost release the same finger can press twice in a row.
func _station_input(_event: InputEvent) -> void:
	pass


func _station_advance(_delta: float) -> void:
	pass


## The Assist button, from the middle of the station. It is the place of the main
## button. A station with a smaller main button gives the place of that one.
func _assist_place() -> Rect2:
	return Rect2(180, 224, 420, 100)


## The step's values (StepResult.VALUE_KEYS) for an Assist press.
func _assist_values() -> Dictionary:
	return {}
