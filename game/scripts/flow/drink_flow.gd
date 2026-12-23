class_name DrinkFlow
extends Control
## Makes one drink: runs its steps in order, one station at a time, and records them in a Cup.
##
## The owner sets `assist`, `tolerance_scale` and `left_handed`, keeps the node, calls
## start(order, seed) and waits for `finished(cup)`. `dialed` stays between drinks.
##
## Before every screen (a station, the milk choice, the end) comes a transition of
## TRANSITION seconds. The next screen is already there, but PROCESS_MODE_DISABLED: it gets no
## time, no keys and no touches, and the curtain takes the touches. A pause stops the transition.
##
## No frame may be long, also on a slow phone. So the scenes are loaded at the title, and the pictures of a
## station come one by one behind the curtain, which waits for them (Art.later()).
##
## A step without a scene gives an error and no result, so the drink still ends.
## The [Flow] lines are for tools/e2e_web.mjs.

signal finished(cup: Cup)
## The last transition starts: its curtain hides what the owner shows now.
signal finishing

const STATION_SCENE := "res://scenes/stations/%s.tscn"
const TRANSITION := 0.9
## The last part of the transition, in which the curtain fades. Before it, the title and the icons can be read.
const FADE := 0.12
## A slow frame (a scene loads) counts as this much, so the transition is always seen.
const FRAME_MAX := 0.05
## The effect (see Sound) for each cue of the stations. "" is a cue that says nothing new to the ear: a loop
## already does (Station.loops()), or the button that sent it.
const SOUNDS: Dictionary[StringName, StringName] = {
	&"station_success": &"good", &"station_sloppy": &"not_yet",
	&"card_select": &"card", &"customer_smell": &"smell",
	&"beans_drop": &"beans_drop", &"beans_back": &"beans_back", &"scale_settled": &"scale",
	&"dial_click": &"dial", &"test_grind": &"",
	&"clump_broken": &"clump", &"tamper_down": &"tamper",
	&"shot_start": &"shot_start", &"shot_stop": &"shot_stop",
	&"steam_off": &"steam_stop", &"steam_miss": &"", &"steam_splutter": &"", &"steam_hiss": &"", &"steam_roll": &"", &"steam_screech": &"",
	&"milk_pour": &"", &"pen_down": &"pen",
	&"pour_start": &"", &"pour_stop": &"drops", &"water_high": &"water_high", &"fault_shown": &"",
	&"ice_clink": &"ice", &"jug_pick": &"jug", &"glass_empty": &"glass_empty",
}

## All three are for the stations that start after the change. restart_step() uses them at once.
var assist := false
var tolerance_scale := 1.0
var left_handed := false
## "<bean_id>/espresso" or "<bean_id>/filter" -> the ideal grinder setting, once it was found.
var dialed: Dictionary = {}

var _order: Order
var _drink: Drink
var _cup: Cup
var _seed := 0
## The index in Drink.steps.
var _index := 0
## The station or the milk choice, null when nothing is on the screen.
var _screen: Control
## The rest of the transition, 0 when there is none.
var _left := 0.0
## The loops of the station that were on in the last frame.
var _loops: Array[StringName] = []
## All stations, without their pictures.
var _scenes: Array[PackedScene] = []

@onready var _stage: Control = %Stage
@onready var _milk_choice: Control = %MilkChoice
@onready var _milk_words: Label = %MilkWords
@onready var _milks: HBoxContainer = %Milks
@onready var _curtain: Control = %Curtain
@onready var _curtain_title: Label = %CurtainTitle
@onready var _icons: ProgressRow = %Icons
@onready var _progress: ProgressRow = %Progress
@onready var _drink_name: Label = %DrinkName


func _ready() -> void:
	hide()
	Art.backdrop(_milk_choice, &"wall")
	# The curtain fades, and a backdrop alone cannot.
	(Art.backdrop(_curtain, &"wall").material as ShaderMaterial).shader = preload("res://shaders/curtain.gdshader")
	for milk in Content.milks():
		var button := MilkCard.new(milk)
		button.pressed.connect(_on_milk_pressed.bind(milk.id))
		_milks.add_child(button)
	# After the pictures of the title.
	_load_early.call_deferred()


func _load_early() -> void:
	for step: StringName in ProgressRow.NAMES:
		Art.later(self, func() -> void: _scenes.append(load(STATION_SCENE % step) as PackedScene))
	# These stay in the memory after their first use.
	for name_of_picture: String in ["bean_heaps", "bean_sprites", "bean_bowl", "bean_bowl_front"]:
		Art.later(self, BeanArt.picture.bind(name_of_picture))
	Art.later(self, ProgressRow.icons)


## Starts a drink. A drink that is still in work is dropped. False, with an error, when the drink
## is not known: then nothing runs, and `finished` does not come.
func start(order: Order, seed_value: int) -> bool:
	stop()
	_drink = Content.drink(order.drink_id)
	if _drink == null:
		return false
	_order = order
	_seed = seed_value
	_cup = Cup.new(order.drink_id)
	_index = 0
	_drink_name.text = _drink.name
	print("[Flow] start %s" % _drink.id)
	show()
	_next_screen()
	return true


## Drops the drink without a result.
func stop() -> void:
	_leave_screen()
	_left = 0.0
	_drink = null
	hide()


## Starts the current station again, for new settings.
func restart_step() -> void:
	if _screen is Station:
		_next_screen()


## The station that the player works at, or null (transition, milk choice, no drink).
func station() -> Station:
	return _screen as Station if _left <= 0.0 else null


func is_choosing_milk() -> bool:
	return _screen != null and _screen == _milk_choice and _left <= 0.0


## The step that runs or comes next, &"" at the end.
func current_step() -> StringName:
	return _drink.steps[_index] if _drink != null and _index < _drink.steps.size() else &""


func _exit_tree() -> void:
	_play_loops({})


func _process(delta: float) -> void:
	if station() != null:
		_play_loops(station().loops())
	if _left <= 0.0:
		return
	_left -= minf(delta, FRAME_MAX)
	if Art.is_busy():
		_left = maxf(_left, FADE)
	_curtain.modulate.a = clampf(_left / FADE, 0.0, 1.0)
	if _left <= 0.0:
		_end_transition()


## Puts the next screen behind the curtain.
func _next_screen() -> void:
	_leave_screen()
	var step := current_step()
	while step != &"" and _screen == null:
		if _drink.uses_milk and _cup.milk_id == "" and step in [&"steam", &"build"]:
			_enter_milk_choice()
			break
		_enter_station(step)
		if _screen == null:
			_index += 1
			step = current_step()
	var title := "Your drink is ready"
	if _screen == _milk_choice:
		title = "Choose the milk"
	elif step != &"":
		title = ProgressRow.NAMES[step]
	else:
		finishing.emit()
	_curtain_title.text = title
	_icons.show_steps(_drink.steps, _index, true)
	_progress.show_steps(_drink.steps, _index, false)
	_curtain.modulate.a = 1.0
	_curtain.show()
	_left = TRANSITION


func _end_transition() -> void:
	_left = 0.0
	_curtain.hide()
	if _screen == null:
		hide()
		print("[Flow] finished %s" % _drink.id)
		finished.emit(_cup)
		return
	_screen.process_mode = Node.PROCESS_MODE_INHERIT
	print("[Flow] ready %s" % (&"milk" if _screen == _milk_choice else current_step()))


## What the station does now can be heard, and what it does no more is silent.
func _play_loops(now: Dictionary[StringName, Vector2]) -> void:
	for id in _loops:
		if not now.has(id):
			Sound.loop(id, 0.0)
	for id in now:
		Sound.loop(id, now[id].x, now[id].y)
	_loops = now.keys()


func _on_feedback(cue: StringName) -> void:
	if SOUNDS.get(cue, &"") != &"":
		Sound.play(SOUNDS[cue])


func _leave_screen() -> void:
	_play_loops({})
	if _screen == _milk_choice:
		_milk_choice.hide()
	elif _screen != null:
		_screen.hide()
		_screen.queue_free()
	_screen = null


func _enter_milk_choice() -> void:
	_screen = _milk_choice
	_milk_words.text = _order.text
	_milk_choice.show()
	var preselected := 0
	for i in Content.milks().size():
		if assist and Content.milks()[i].id == _order.milk_id:
			preselected = i
	(_milks.get_child(preselected) as Button).grab_focus()
	_milk_choice.process_mode = Node.PROCESS_MODE_DISABLED


func _on_milk_pressed(milk_id: String) -> void:
	_cup.milk_id = milk_id
	_next_screen()


func _enter_station(step: StringName) -> void:
	var next := _make_station(step)
	if next == null:
		return
	_screen = next
	next.name = String(step).to_pascal_case()
	next.set_anchors_preset(Control.PRESET_FULL_RECT)
	next.assist = assist
	next.tolerance_scale = tolerance_scale
	next.feedback.connect(_on_feedback)
	next.finished.connect(_on_station_finished)
	_stage.add_child(next)
	next.begin(_params(step))
	next.process_mode = Node.PROCESS_MODE_DISABLED


## Returns null, with an error, when the step has no scene.
func _make_station(step: StringName) -> Station:
	var path := STATION_SCENE % step
	if not ResourceLoader.exists(path):
		push_error("DrinkFlow: the step '%s' has no scene (%s), so it is left out" % [step, path])
		return null
	return (load(path) as PackedScene).instantiate() as Station


## Only what is known: a station has a default for every param that is not here.
func _params(step: StringName) -> Dictionary:
	var params := {"drink": _drink, "cup": _cup, "seed": _seed}
	if _cup.bean_id != "":
		params["bean"] = Content.bean(_cup.bean_id)
	if _cup.milk_id != "":
		params["milk"] = Content.milk(_cup.milk_id)
	match step:
		&"bean":
			params["look"] = _order.look
			if _order.bean_id != "":
				params["wanted"] = StringName(_order.bean_id)
			if not _order.clues.is_empty():
				params["clues"] = _order.clues
		&"grind":
			if dialed.has(_dialed_key()):
				params["dialed"] = dialed[_dialed_key()]
		&"latte_art":
			params["art"] = _order.art
			params["left_handed"] = left_handed
	return params


func _dialed_key() -> String:
	return "%s/%s" % [_cup.bean_id, "filter" if _is_filter() else "espresso"]


func _is_filter() -> bool:
	return &"v60" in _drink.steps


func _on_station_finished(result: StepResult) -> void:
	var step := current_step()
	_cup.record(step, result)
	if step == &"grind" and is_equal_approx(result.quality, 1.0):
		# With a wide tolerance, a setting next to the ideal one also gets 1.0.
		var bean := Content.bean(_cup.bean_id)
		if result.values["setting"] == (bean.grind_filter if _is_filter() else bean.grind_espresso):
			dialed[_dialed_key()] = result.values["setting"]
	print("[Flow] done %s %.2f" % [step, result.quality])
	_index += 1
	_next_screen()
