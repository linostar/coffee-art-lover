extends RefCounted
## DrinkFlow with fake stations (order, params, milk, dialed, transition) and with the real ones
## (Assist through complete drinks, no growth).

const SCENE := "res://scenes/flow/drink_flow.tscn"
const PREPARE: Array[StringName] = [&"bean", &"weigh", &"grind", &"distribute", &"tamp", &"extract"]


## Records what the flow gives it. "Done" is where a real station has it.
class Fake extends Station:
	var params: Dictionary = {}
	var clock := 0.0
	var inputs := 0
	var setting := 9
	var done := Button.new()

	func _init() -> void:
		set_anchors_preset(Control.PRESET_FULL_RECT)
		done.position = Vector2(1000, 580)
		done.size = Vector2(200, 100)
		done.pressed.connect(func() -> void: end(1.0))
		add_child(done)

	func _station_begin(new_params: Dictionary) -> void:
		params = new_params.duplicate()
		if not assist:
			done.grab_focus()

	func _station_input(_event: InputEvent) -> void:
		inputs += 1

	func _station_advance(delta: float) -> void:
		clock += delta

	func _assist_values() -> Dictionary:
		return _values()

	func end(quality: float) -> void:
		_finish(quality, _values())

	func _values() -> Dictionary:
		return {"bean_id": params.get("wanted", "brazil"), "setting": setting}


class FakeFlow extends DrinkFlow:
	var made: Array[StringName] = []
	var stations: Array[Fake] = []
	var setting := 9

	func _make_station(step: StringName) -> Station:
		made.append(step)
		stations.append(Fake.new())
		stations[-1].setting = setting
		return stations[-1]


var _cups: Array[Cup] = []


func _open(t: TestContext, fake: bool) -> DrinkFlow:
	t.tree.root.size = Vector2i(1280, 720)
	var node: Node = (load(SCENE) as PackedScene).instantiate()
	if fake:
		node.set_script(FakeFlow)
	var flow := node as DrinkFlow
	flow.finished.connect(func(cup: Cup) -> void: _cups.append(cup))
	t.tree.root.add_child(flow)
	return flow


func _order(drink_id: String) -> Order:
	var order := Order.new()
	order.drink_id = drink_id
	return order


## Waits until the player can act (a station or the milk choice) or the drink is finished.
func _ready_to_play(t: TestContext, flow: DrinkFlow) -> void:
	var cups := _cups.size()
	await t.tree.process_frame
	for i in 120:
		if flow.station() != null or flow.is_choosing_milk() or _cups.size() > cups:
			return
		await t.tree.process_frame
	t.check(false, "the flow is stuck at '%s'" % flow.current_step())


func _milk_buttons(flow: DrinkFlow) -> Array[Button]:
	var buttons: Array[Button] = []
	buttons.assign(flow.get_node("%Milks").get_children())
	return buttons


## Plays a whole drink with fake stations. Returns the steps, with &"milk" for the milk choice.
func _play(t: TestContext, flow: FakeFlow, order: Order, qualities: Dictionary = {}) -> Array[StringName]:
	var played: Array[StringName] = []
	var cups := _cups.size()
	flow.made.clear()
	flow.stations.clear()
	flow.start(order, 7)
	while played.size() < 12:
		await _ready_to_play(t, flow)
		if _cups.size() > cups:
			break
		if flow.is_choosing_milk():
			played.append(&"milk")
			_milk_buttons(flow)[1].pressed.emit()
		elif flow.station() != null:
			played.append(flow.current_step())
			(flow.station() as Fake).end(qualities.get(flow.current_step(), 1.0) as float)
		else:
			break
	t.equal(_cups.size(), cups + 1, "%s is finished once" % order.drink_id)
	return played


func _touch(t: TestContext, at: Vector2, index: int, pressed: bool) -> void:
	var event := InputEventScreenTouch.new()
	event.index = index
	event.pressed = pressed
	event.position = at
	t.tree.root.push_input(event, true)


func _key(t: TestContext, pressed: bool, echo: bool = false) -> void:
	var key := InputEventKey.new()
	key.keycode = KEY_ENTER
	key.pressed = pressed
	key.echo = echo
	t.tree.root.push_input(key)


func test_steps_and_milk_come_in_order(t: TestContext) -> void:
	var flow := _open(t, true) as FakeFlow
	var expected := {
		"espresso": PREPARE,
		"americano": PREPARE + ([&"build"] as Array[StringName]),
		"cappuccino": PREPARE + ([&"milk", &"steam", &"latte_art"] as Array[StringName]),
		"latte": PREPARE + ([&"milk", &"steam", &"latte_art"] as Array[StringName]),
		"v60": [&"bean", &"weigh", &"grind", &"v60"] as Array[StringName],
		"iced_latte": PREPARE + ([&"ice", &"milk", &"build"] as Array[StringName]),
	}
	t.equal(expected.size(), Content.drinks().size(), "all drinks are here")
	for id: String in expected:
		var played := await _play(t, flow, _order(id))
		t.equal(played, expected[id], id)
		var cup: Cup = _cups[-1]
		t.check(cup.is_complete(), id + ": every step is in the cup")
		t.equal(cup.drink_id, id, "the drink of the cup")
		t.equal(cup.bean_id, "brazil", "the bean of the cup")
		t.equal(cup.milk_id, "oat" if &"milk" in played else "", id + ": the milk of the cup")
	flow.free()


func test_params_of_each_station(t: TestContext) -> void:
	var flow := _open(t, true) as FakeFlow
	flow.tolerance_scale = 1.5
	flow.left_handed = true
	var order := _order("latte")
	order.clues = [{"text": "Like a garden", "likes": ["floral"], "avoids": []}]
	order.bean_id = "yirgacheffe"
	order.art = "heart"
	await _play(t, flow, order, {&"weigh": 0.4})
	var cup: Cup = _cups[-1]
	for i in flow.made.size():
		t.check(not is_instance_valid(flow.stations[i]), "%s is freed" % flow.made[i])
	t.near(cup.result(&"weigh").quality, 0.4, 0.0001, "the result of a step is in the cup")
	# Freed stations cannot tell, so play again and look at each station while it runs.
	flow.dialed = {"yirgacheffe/espresso": 6, "yirgacheffe/filter": 13, "brazil/espresso": 9}
	flow.made.clear()
	flow.stations.clear()
	flow.start(order, 7)
	for step in Content.drink("latte").steps:
		await _ready_to_play(t, flow)
		if flow.is_choosing_milk():
			_milk_buttons(flow)[1].pressed.emit()
			await _ready_to_play(t, flow)
		var station := flow.station() as Fake
		var params := station.params
		t.equal((params["drink"] as Drink).id, "latte", "%s: drink" % step)
		t.equal(params["seed"], 7, "%s: seed" % step)
		t.check(params["cup"] is Cup and (params["cup"] as Cup).drink_id == "latte", "%s: cup" % step)
		t.near(station.tolerance_scale, 1.5, 0.0001, "%s: tolerance" % step)
		t.equal(params.has("bean"), step != &"bean", "%s: the bean is known after the bean step" % step)
		if params.has("bean"):
			t.equal((params["bean"] as Bean).id, "yirgacheffe", "%s: bean" % step)
		t.equal(params.has("milk"), step in [&"steam", &"latte_art"], "%s: the milk is known after the choice" % step)
		if params.has("milk"):
			t.equal((params["milk"] as Milk).id, "oat", "%s: milk" % step)
		var special := {}
		for key: String in ["wanted", "clues", "art", "dialed", "left_handed"]:
			if params.has(key):
				special[key] = params[key]
		var expected: Dictionary = {
			&"bean": {"wanted": &"yirgacheffe", "clues": order.clues},
			&"grind": {"dialed": 6},
			&"latte_art": {"art": "heart", "left_handed": true},
		}.get(step, {})
		t.equal(special, expected, "%s: its own params" % step)
		station.end(1.0)
	flow.free()


## The customer in the bean step is the one who ordered.
func test_the_bean_station_gets_the_look_of_the_order(t: TestContext) -> void:
	var flow := _open(t, false)
	for look: int in [3, 6]:
		var order := _order("espresso")
		order.look = look
		flow.start(order, 0)
		for again in 2:
			t.equal((flow._screen.get_node("%Guest") as Customer)._look, look, "the look %d, start %d" % [look, again])
			flow.restart_step()
	flow.start(_order("espresso"), 0)
	t.equal((flow._screen.get_node("%Guest") as Customer)._look, 0, "an order without a look gives the default")
	flow.free()


func test_only_the_ideal_grind_is_remembered(t: TestContext) -> void:
	var flow := _open(t, true) as FakeFlow
	await _play(t, flow, _order("espresso"), {&"grind": 0.75})
	t.equal(flow.dialed, {}, "the ideal setting from an Assist press is not remembered")
	flow.setting = 8
	await _play(t, flow, _order("espresso"))
	t.equal(flow.dialed, {}, "one click off is not remembered, also when Gentle gives it 1.0")
	flow.setting = 9
	await _play(t, flow, _order("espresso"))
	t.equal(flow.dialed, {"brazil/espresso": 9}, "the ideal setting is remembered")
	for case: Array in [["americano", "", 9], ["americano", "house", null], ["v60", "", null]]:
		var order := _order(case[0] as String)
		order.bean_id = case[1]
		flow.setting = 15
		flow.start(order, 7)
		for i in 2:
			await _ready_to_play(t, flow)
			(flow.station() as Fake).end(1.0)
		await _ready_to_play(t, flow)
		t.equal((flow.station() as Fake).params.get("dialed"), case[2], "dialed for %s with bean '%s'" % [case[0], case[1]])
	(flow.station() as Fake).end(1.0)
	t.equal(flow.dialed, {"brazil/espresso": 9, "brazil/filter": 15}, "filter and espresso are separate")
	flow.free()


func test_stop_leaves_the_drink(t: TestContext) -> void:
	var flow := _open(t, true) as FakeFlow
	var cups := _cups.size()
	flow.start(_order("latte"), 0)
	await _ready_to_play(t, flow)
	(flow.station() as Fake).end(1.0)
	for in_transition: bool in [true, false]:
		if not in_transition:
			flow.start(_order("latte"), 0)
			await _ready_to_play(t, flow)
		flow.stop()
		t.check(not flow.visible and flow.station() == null, "nothing runs (in the transition: %s)" % in_transition)
		await _ready_frames(t, 60)
		t.check(not flow.visible and not flow.is_choosing_milk(), "and nothing comes back")
	t.equal(_cups.size(), cups, "no cup is finished")
	t.equal(await _play(t, flow, _order("v60")), [&"bean", &"weigh", &"grind", &"v60"] as Array[StringName], "the next drink starts at its first step")
	flow.free()


func test_new_settings_start_the_step_again(t: TestContext) -> void:
	var flow := _open(t, true) as FakeFlow
	flow.start(_order("espresso"), 0)
	await _ready_to_play(t, flow)
	(flow.station() as Fake).end(1.0)
	await _ready_to_play(t, flow)
	flow.assist = true
	flow.restart_step()
	await _ready_to_play(t, flow)
	t.equal(flow.made, [&"bean", &"weigh", &"weigh"] as Array[StringName], "the same step again")
	t.check(flow.station().assist, "now with Assist")
	t.check(((flow.station() as Fake).params["cup"] as Cup).result(&"bean") != null, "the steps before stay done")
	flow.free()


func test_double_tap_does_not_reach_the_next_station(t: TestContext) -> void:
	var flow := _open(t, true) as FakeFlow
	flow.start(_order("espresso"), 0)
	await _ready_to_play(t, flow)
	var at := flow.stations[0].done.get_global_rect().get_center()
	for index: int in [11, 12, 13]:
		_touch(t, at, index, true)
		_touch(t, at, index, false)
		_key(t, true)
		_key(t, false)
		await t.tree.process_frame
	t.equal(flow.made, [&"bean", &"weigh"] as Array[StringName], "one step ended")
	t.check(flow.station() == null, "the next station does not listen yet")
	t.check(flow.stations[1].is_running(), "the next station is still at its start")
	t.near(flow.stations[1].clock, 0.0, 0.0001, "and its clock waits")
	# A finger and a key that go down in the transition and come up after it.
	_touch(t, at, 14, true)
	_key(t, true)
	await _ready_to_play(t, flow)
	_key(t, true, true)
	_touch(t, at, 14, false)
	_key(t, false)
	t.check(flow.stations[1].is_running(), "a late release does nothing")
	t.equal(flow.stations[1].inputs, 0, "no touch arrives")
	_touch(t, at, 15, true)
	_touch(t, at, 15, false)
	t.check(not flow.stations[1].is_running(), "a new tap works")
	flow.free()


func test_double_tap_does_not_skip_the_end(t: TestContext) -> void:
	var flow := _open(t, true) as FakeFlow
	flow.start(_order("v60"), 0)
	for i in 4:
		await _ready_to_play(t, flow)
		(flow.station() as Fake).end(1.0)
	t.equal(_cups.size(), 0, "the last step also has a transition")
	await _ready_to_play(t, flow)
	t.equal(_cups.size(), 1, "then the drink is finished")
	await _ready_frames(t, 60)
	t.equal(_cups.size(), 1, "only once")
	flow.free()


func _ready_frames(t: TestContext, count: int) -> void:
	for i in count:
		await t.tree.process_frame


func test_the_transition_can_be_read(t: TestContext) -> void:
	var flow := _open(t, true) as FakeFlow
	flow.start(_order("latte"), 0)
	var solid := 0
	var all := 0
	while flow.station() == null and all < 300:
		solid += int((flow.get_node("%Curtain") as Control).modulate.a >= 1.0)
		all += 1
		await t.tree.process_frame
	# At 60 frames per second. Long enough for a title and one icon, short enough for 8 steps.
	t.check(solid >= 42, "the title and the icons stand still for 0.7 s: %d frames" % solid)
	t.check(all <= 66, "the whole transition is not over 1.1 s: %d frames" % all)
	flow.free()


## On a slow phone the pictures can need longer than the transition.
func test_the_curtain_waits_for_the_pictures(t: TestContext) -> void:
	var flow := _open(t, true) as FakeFlow
	while Art.is_busy():
		await t.tree.process_frame
	t.equal(flow._scenes.size(), ProgressRow.NAMES.size(), "all scenes are loaded before the first drink")
	flow.start(_order("latte"), 0)
	var jobs: Array[int] = [0]
	for i in 100:
		Art.later(flow, func() -> void: jobs[0] += 1)
	await _ready_frames(t, 90)
	t.check(flow.station() == null and (flow.get_node("%Curtain") as Control).modulate.a >= 0.99, "the curtain still hides the station")
	while flow.station() == null:
		await t.tree.process_frame
	t.equal(jobs[0], 100, "all jobs are done when it opens")
	flow.free()


func test_pause_in_the_transition(t: TestContext) -> void:
	var flow := _open(t, true) as FakeFlow
	flow.start(_order("espresso"), 0)
	await _ready_to_play(t, flow)
	(flow.station() as Fake).end(1.0)
	await _ready_frames(t, 5)
	t.tree.paused = true
	await _ready_frames(t, 60)
	t.check(flow.station() == null, "the transition waits in the pause")
	t.tree.paused = false
	t.check(flow.station() == null, "and is not over at the resume")
	await _ready_to_play(t, flow)
	t.equal(flow.current_step(), &"weigh", "the next step comes after the pause")
	t.check(flow.stations[1].done.has_focus(), "and has the focus")
	flow.free()


func test_milk_choice_by_keyboard_and_touch(t: TestContext) -> void:
	var flow := _open(t, true) as FakeFlow
	for by_touch: bool in [false, true]:
		var order := _order("iced_latte")
		order.milk_id = "oat"
		flow.assist = not by_touch
		flow.start(order, 0)
		while not flow.is_choosing_milk():
			await _ready_to_play(t, flow)
			if flow.station() != null:
				(flow.station() as Fake).end(1.0)
		var buttons := _milk_buttons(flow)
		t.equal(buttons.size(), Content.milks().size(), "one button for each milk")
		for button in buttons:
			t.check(button.size.x >= 80.0 and button.size.y >= 80.0, "a large button: %s" % button.size)
			t.check(button.accessibility_name != "", "with an accessible name")
			t.check(flow.get_global_rect().encloses(button.get_global_rect()), "on the screen")
		if by_touch:
			var at := buttons[0].get_global_rect().get_center()
			_touch(t, at, 99, true)
			_touch(t, at, 99, false)
		else:
			t.check(buttons[1].has_focus(), "Assist preselects the milk of the order")
			_key(t, true)
			_key(t, false)
		await _ready_to_play(t, flow)
		t.equal((flow.station() as Fake).params["milk"], Content.milk("whole" if by_touch else "oat"), "the chosen milk")
	flow.free()


func test_progress_row_tells_where_the_player_is(t: TestContext) -> void:
	var flow := _open(t, true) as FakeFlow
	flow.start(_order("v60"), 0)
	await _ready_to_play(t, flow)
	(flow.station() as Fake).end(1.0)
	await _ready_to_play(t, flow)
	var row := flow.get_node("%Progress") as Control
	t.equal(row.accessibility_name, "Step 2 of 4: Weigh the coffee. Next: Grind.", "accessible name")
	t.check(row.is_visible_in_tree(), "the row stays on the screen")
	t.equal(row.mouse_filter, Control.MOUSE_FILTER_IGNORE, "and takes no touches")
	flow.free()


func test_start_again_drops_the_old_drink(t: TestContext) -> void:
	var flow := _open(t, true) as FakeFlow
	flow.start(_order("latte"), 0)
	await _ready_to_play(t, flow)
	var played := await _play(t, flow, _order("v60"))
	t.equal(played, [&"bean", &"weigh", &"grind", &"v60"] as Array[StringName], "the new drink from its first step")
	t.equal(_cups.size(), 1, "the old drink does not finish")
	flow.free()


class GapFlow extends FakeFlow:
	func _make_station(step: StringName) -> Station:
		return null if step in [&"weigh", &"v60"] else super(step)


func test_missing_station_scene_is_not_a_dead_end(t: TestContext) -> void:
	var flow := _open(t, false)
	Engine.print_error_messages = false
	t.check(flow._make_station(&"no_such_step") == null, "no station")
	Engine.print_error_messages = true
	flow.free()
	var node: Node = (load(SCENE) as PackedScene).instantiate()
	node.set_script(GapFlow)
	var gap := node as GapFlow
	gap.finished.connect(func(cup: Cup) -> void: _cups.append(cup))
	t.tree.root.add_child(gap)
	t.equal(await _play(t, gap, _order("v60")), [&"bean", &"grind"] as Array[StringName], "the other steps run")
	t.check(not _cups[-1].is_complete(), "the cup is not complete")
	gap.free()


## Every drink whose stations exist, with the real scenes and the Assist button.
func _playable() -> Array[Drink]:
	return Content.drinks().filter(func(drink: Drink) -> bool:
		return drink.steps.all(func(step: StringName) -> bool: return ResourceLoader.exists(DrinkFlow.STATION_SCENE % step)))


func _assist_through(t: TestContext, flow: DrinkFlow, drink: Drink) -> void:
	var cups := _cups.size()
	flow.start(_order(drink.id), 3)
	for i in 12:
		await _ready_to_play(t, flow)
		if _cups.size() > cups:
			return
		t.check(t.tree.root.gui_get_focus_owner() is Button, "%s %s: a button has the focus" % [drink.id, flow.current_step()])
		_key(t, true)
		_key(t, false)


func test_assist_by_keyboard_through_real_drinks(t: TestContext) -> void:
	var flow := _open(t, false)
	flow.assist = true
	t.check(_playable().size() >= 4, "at least four drinks can be made")
	for drink in _playable():
		await _assist_through(t, flow, drink)
		var cup: Cup = _cups[-1]
		t.equal(cup.drink_id, drink.id, "the drink")
		t.check(cup.is_complete(), drink.id + " is complete")
		for step in drink.steps:
			t.near(cup.result(step).quality, Station.ASSIST_QUALITY, 0.0001, "%s %s: quality" % [drink.id, step])
			t.equal(cup.result(step).values.keys(), StepResult.VALUE_KEYS[step].keys(), "%s %s: values" % [drink.id, step])
		var taste := Taste.score(cup)
		t.equal(taste.stars, 2, drink.id + ": Good")
		t.equal(taste.notes, [&"balanced"] as Array[StringName], drink.id + ": no fault note")
	t.equal(flow.dialed, {}, "Assist teaches no setting")
	flow.free()


func test_many_drinks_do_not_grow_the_memory(t: TestContext) -> void:
	var flow := _open(t, false)
	flow.assist = true
	var counts: Array[Vector2i] = []
	for round_number in 6:
		for drink in _playable():
			await _assist_through(t, flow, drink)
		_cups.clear()
		await _ready_frames(t, 3)
		counts.append(Vector2i(int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT)), int(Performance.get_monitor(Performance.OBJECT_COUNT))))
	t.equal(counts[5], counts[1], "nodes and objects after 2 and 6 rounds: %s" % [counts])
	flow.free()
