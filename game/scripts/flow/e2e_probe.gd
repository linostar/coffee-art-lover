class_name E2EProbe
extends Node
## Debug web builds only (see main.gd): lets tools/e2e_web.mjs read the running game, so the
## script finds buttons by name and needs no fixed positions.
##
## window.e2e(code) runs a Godot Expression and leaves the answer as JSON in window.e2e_answer.
## The expression sees this node, `counter`, `flow` and `station`.

var _counter: Counter
var _flow: DrinkFlow
## JavaScript does not keep the callback alive.
var _callback: JavaScriptObject


func _init(counter: Counter, flow: DrinkFlow) -> void:
	# It also answers while a page is open.
	process_mode = Node.PROCESS_MODE_ALWAYS
	_counter = counter
	_flow = flow


func _ready() -> void:
	_callback = JavaScriptBridge.create_callback(_answer)
	JavaScriptBridge.get_interface("window").set("e2e", _callback)


func _answer(args: Array) -> void:
	var expression := Expression.new()
	var answer: Variant = null
	if expression.parse(args[0] as String, ["counter", "flow", "station"]) == OK:
		answer = expression.execute([_counter, _flow, _flow.station()], self)
	if expression.has_execute_failed() or expression.get_error_text() != "":
		push_error("E2EProbe: %s: %s" % [args[0], expression.get_error_text()])
	JavaScriptBridge.get_interface("window").set("e2e_answer", JSON.stringify(answer))


## Every button that can be pressed now: {text, x, y}, the centre in base units.
func buttons() -> Array[Dictionary]:
	var found: Array[Dictionary] = []
	for node in get_tree().root.find_children("*", "BaseButton", true, false):
		var button := node as BaseButton
		if button.is_visible_in_tree() and button.can_process() and not button.disabled:
			var caption: String = button.get("text")
			var at := button.get_global_rect().get_center()
			found.append({"text": caption if caption != "" else button.accessibility_name, "x": at.x, "y": at.y})
	return found


## A point or a list of points as [x, y] pairs, because JSON has no vectors.
func xy(value: Variant) -> Array:
	if value is Vector2 or value is Vector2i:
		var point: Vector2 = value
		return [point.x, point.y]
	var pairs: Array = []
	for point: Vector2 in value:
		pairs.append(xy(point))
	return pairs


func xy_at(x: float, y: float) -> Vector2:
	return Vector2(x, y)
