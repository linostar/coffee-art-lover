extends SceneTree
## Project gate:
## - no script (in a .gd file or inside a .tscn/.tres) outside res://scripts/ui/ reads mouse or
##   raw key input, has an _input-style handler (it would bypass Station.feed), polls input or
##   uses hover,
## - every interactive Control in a scene is at least 80x80 base units,
## - no scene has, and no script makes, a Control that does not react to touch (TOUCH_TRAPS),
## - no Control but a button takes the touches from a Station (mouse_filter STOP),
## - no Station subclass overrides _process or _gui_input,
## - every script compiles (project.godot raises GDScript warnings to errors).
## Usage (repo root): "$GODOT" --headless --path game --script "$PWD/tools/check_project.gd"
## Prints "check_project: OK", or every violation and "check_project: FAILED" (exit 1).
## The negative fixtures are in tools/check_fixtures/; validate.sh runs them.
##
## ponytail: a text and saved-scene scan. It does not see Controls that a script adds after the
## second frame (Station tests its own Assist button) or input read through a variable. A
## station scene is checked after begin({}), so its default params must work.

const ALLOWED_INPUT_DIR := "res://scripts/ui/"
const FORBIDDEN_TOKENS: Array[String] = [
	"InputEventMouse", "InputEventKey", "InputEventJoypad",
	"func _input", "func _unhandled_input", "func _unhandled_key_input", "func _shortcut_input",
	"Input.is_", "Input.get_", "is_action", "mouse_entered", "mouse_exited", "get_global_mouse_position", "get_local_mouse_position",
	"get_mouse_position",
]
## emulate_mouse_from_touch is off, so these see no touch. Each one was tried in Godot 4.7.1 with
## a mouse (reacts) and a touch (does not). OptionButton, MenuButton and ColorPickerButton open,
## but nothing in their popup can be chosen.
const TOUCH_TRAPS: Array[String] = [
	"Slider", "ScrollBar", "SpinBox", "ItemList", "Tree", "TabBar", "TabContainer", "LineEdit", "TextEdit",
	"ColorPicker", "ColorPickerButton", "OptionButton", "MenuButton", "MenuBar", "FoldableContainer",
	"ScrollContainer", "SplitContainer",
]
const STATION_BASE := "res://scripts/stations/station.gd"
const BASE_SIZE := Vector2i(1280, 720)
const MIN_TARGET := 80.0

var _violations: Array[String] = []
var _makes_trap := RegEx.create_from_string("\\b((?:[HV]?(?:%s))|CodeEdit)\\.new\\(" % "|".join(TOUCH_TRAPS))
var _overrides_base := RegEx.create_from_string("(?m)^func (_process|_gui_input)\\(")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	root.size = BASE_SIZE
	var files: Array[String] = []
	_collect_files("res://", files)
	for path in files:
		var source := FileAccess.get_file_as_string(path)
		if path.ends_with(".gd"):
			var script := ResourceLoader.load(path, "", ResourceLoader.CACHE_MODE_IGNORE) as GDScript
			if script == null or not script.can_instantiate():
				_violations.append("%s: does not compile (warnings count as errors)" % path)
			elif _is_station(script.get_base_script()):
				for found in _overrides_base.search_all(source):
					_violations.append("%s: overrides %s of the Station base (use _station_advance or _station_input)" % [path, found.get_string(1)])
		for found in _makes_trap.search_all(source):
			_violations.append("%s: makes a %s, which does not react to touch" % [path, found.get_string(1)])
		if not path.begins_with(ALLOWED_INPUT_DIR):
			for token in FORBIDDEN_TOKENS:
				if token in source:
					_violations.append("%s: uses '%s' (only scripts/ui/ can)" % [path, token])
	for path in files:
		if path.ends_with(".tscn"):
			await _check_scene(path)
	if _violations.is_empty():
		print("check_project: OK (%d files)" % files.size())
		quit(0)
		return
	for violation in _violations:
		print("check_project: " + violation)
	print("check_project: FAILED (%d)" % _violations.size())
	quit(1)


func _check_scene(path: String) -> void:
	var packed := load(path) as PackedScene
	var scene := packed.instantiate() if packed != null else null
	if scene == null:
		_violations.append("%s: does not load" % path)
		return
	root.add_child(scene)
	var in_station := _is_station(scene.get_script() as Script)
	if in_station:
		scene.call("begin", {})
	# Containers and _ready() settle.
	await process_frame
	await process_frame
	_check_node(path, scene, scene, in_station)
	scene.queue_free()
	await process_frame


func _check_node(path: String, scene: Node, node: Node, in_station: bool) -> void:
	var control := node as Control
	if control != null:
		var where := "%s: '%s' (%s)" % [path, scene.get_path_to(control), control.get_class()]
		if TOUCH_TRAPS.any(func(trap: String) -> bool: return control.is_class(trap)):
			_violations.append("%s does not react to touch" % where)
			return
		var stops := control.mouse_filter == Control.MOUSE_FILTER_STOP
		var interactive := control is BaseButton or stops and control.get_script() != null and control.has_method("_gui_input")
		if interactive and (control.size.x < MIN_TARGET or control.size.y < MIN_TARGET):
			_violations.append("%s: interactive Control '%s' is %dx%d, smaller than %dx%d" % [path, scene.get_path_to(control), control.size.x, control.size.y, MIN_TARGET, MIN_TARGET])
		if in_station and stops and control != scene and not control is BaseButton:
			_violations.append("%s takes the touches from the station (set mouse_filter to IGNORE)" % where)
	for child in node.get_children():
		_check_node(path, scene, child, in_station)


## True for the Station base and every script that extends it.
func _is_station(script: Script) -> bool:
	while script != null:
		if script.resource_path == STATION_BASE:
			return true
		script = script.get_base_script()
	return false


func _collect_files(dir_path: String, out: Array[String]) -> void:
	for file in DirAccess.get_files_at(dir_path):
		if file.get_extension() in ["gd", "tscn", "tres"]:
			out.append(dir_path.path_join(file))
	for sub in DirAccess.get_directories_at(dir_path):
		if not sub.begins_with("."):
			_collect_files(dir_path.path_join(sub), out)
