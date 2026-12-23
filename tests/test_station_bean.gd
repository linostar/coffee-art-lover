extends RefCounted
## The bean station: the clue rules and its play through real touches on its cards.

const SCENE := preload("res://scenes/stations/bean.tscn")
const MIN_TEXT := 24
const CLUES: Array[Dictionary] = [
	{"text": "It should smell like a garden.", "likes": ["floral"]},
	{"text": "I put lemon in everything.", "likes": ["citrus"], "avoids": []},
	{"text": "Today I want a treat.", "likes": ["top grade"]},
]
## Two of the three beans have chocolate. Only one of them is not too dark.
const NOT_DARK: Array[Dictionary] = [{"text": "Chocolatey, not too dark.", "likes": ["chocolate"], "avoids": ["medium-dark"]}]
const NO_FRUIT: Array[Dictionary] = [{"text": "No fruit please.", "avoids": ["citrus"]}]
const HALF: Array[Dictionary] = [{"text": "Like a chocolate bar.", "likes": ["chocolate"]}, {"text": "Something bold.", "likes": ["hazelnut", "medium-dark"]}]

const CHAT: Array[Dictionary] = [{"text": "What a lovely morning!"}]

var _results: Array[StepResult] = []


func _station(t: TestContext, params := {}, assist := false, window := Vector2i(1280, 720)) -> BeanStation:
	t.tree.root.size = window
	var station: BeanStation = SCENE.instantiate()
	station.assist = assist
	station.finished.connect(func(result: StepResult) -> void: _results.append(result))
	t.tree.root.add_child(station)
	station.begin(params)
	await t.tree.process_frame
	await t.tree.process_frame
	return station


func _touch(index: int, pressed: bool, at: Vector2) -> InputEventScreenTouch:
	var event := InputEventScreenTouch.new()
	event.index = index
	event.pressed = pressed
	event.position = at
	return event


func _drag(index: int, at: Vector2) -> InputEventScreenDrag:
	var event := InputEventScreenDrag.new()
	event.index = index
	event.position = at
	return event


func _tap(t: TestContext, button: Button, index := 1834729) -> void:
	var at := button.get_global_rect().get_center()
	t.tree.root.push_input(_touch(index, true, at), true)
	t.tree.root.push_input(_touch(index, false, at), true)


func _button(station: BeanStation, unique_name: String) -> Button:
	return station.get_node("%" + unique_name) as Button


func _cards(station: BeanStation) -> Array[BeanCard]:
	var out: Array[BeanCard] = []
	out.assign(station.get_node("%Cards").get_children())
	return out


func _card(station: BeanStation, id: String) -> BeanCard:
	for card in _cards(station):
		if card.bean.id == id:
			return card
	return null


func _words(station: BeanStation) -> String:
	return (station.get_node("%Words") as Label).text


func _about(station: BeanStation) -> String:
	return (station.get_node("%About") as Label).text


func _key(t: TestContext, code: Key) -> void:
	for pressed: bool in [true, false]:
		var key := InputEventKey.new()
		key.keycode = code
		key.pressed = pressed
		t.tree.root.push_input(key)


## Selects a bean, confirms, and lets the customer smell it. Returns the reaction.
func _serve(t: TestContext, station: BeanStation, id: String) -> String:
	_tap(t, _card(station, id))
	_tap(t, _button(station, "Confirm"))
	station.advance(5.0)
	return _words(station)


## Plays one round and returns its result.
func _play(t: TestContext, params: Dictionary, id: String) -> StepResult:
	_results.clear()
	var station := await _station(t, params)
	_tap(t, _card(station, id))
	t.check(station.is_running(), "a card press only selects")
	_tap(t, _button(station, "Confirm"))
	station.advance(5.0)
	t.equal(_results.size(), 0, "the player can read the reaction first")
	_tap(t, _button(station, "Confirm"))
	_tap(t, _button(station, "Confirm"))
	station.free()
	t.equal(_results.size(), 1, "Continue finishes once")
	return _results[0]


## Eight beans, as in the full catalogue.
func _many() -> Array[Bean]:
	var out: Array[Bean] = []
	for i in 8:
		var bean := Bean.new()
		bean.id = "bean_%d" % i
		bean.name = "Guatemala Antigua %d" % i
		bean.origin = "Guatemala"
		bean.process = "washed"
		bean.roast = "medium"
		bean.grade = 1 + i % 3
		bean.notes = ["milk chocolate", "orange", "honey"]
		bean.description = "A test bean."
		out.append(bean)
	# The tags of CLUES need a bean.
	out[0].notes = ["floral", "citrus", "honey"]
	return out


func test_clues_decide(t: TestContext) -> void:
	var right := await _play(t, {"clues": CLUES}, "yirgacheffe")
	t.near(right.quality, 1.0, 0.0001, "all clues fit")
	t.equal(right.values, {"bean_id": "yirgacheffe"}, "values")
	t.equal(typeof(right.values["bean_id"]), StepResult.VALUE_KEYS[&"bean"]["bean_id"], "type")
	t.equal(right.values.keys(), StepResult.VALUE_KEYS[&"bean"].keys(), "keys")
	var wrong := await _play(t, {"clues": CLUES}, "brazil")
	t.near(wrong.quality, 0.0, 0.0001, "no clue fits")
	t.equal(wrong.values, {"bean_id": "brazil"}, "the chosen bean is reported")
	var half := await _play(t, {"clues": HALF}, "brazil")
	t.near(half.quality, 0.5, 0.0001, "one of two clues fits")
	t.near((await _play(t, {"clues": HALF}, "house")).quality, 1.0, 0.0001, "one of two liked tags is enough")


func test_avoided_tags(t: TestContext) -> void:
	t.near((await _play(t, {"clues": NOT_DARK}, "brazil")).quality, 1.0, 0.0001, "Brazil has chocolate and is not dark")
	t.near((await _play(t, {"clues": NOT_DARK}, "house")).quality, 0.0, 0.0001, "the house blend has chocolate but is dark")
	t.near((await _play(t, {"clues": NOT_DARK}, "yirgacheffe")).quality, 0.0, 0.0001, "Yirgacheffe has no chocolate")
	t.near((await _play(t, {"clues": NO_FRUIT}, "yirgacheffe")).quality, 0.0, 0.0001, "citrus is avoided")
	t.near((await _play(t, {"clues": NO_FRUIT}, "house")).quality, 1.0, 0.0001, "nothing liked, nothing avoided in the bean")


func test_every_card_fact_is_a_tag(t: TestContext) -> void:
	for bean in Content.beans():
		var tags: Array[String] = [bean.origin, bean.process, bean.roast]
		tags.append_array(bean.notes)
		if bean.grade == 3:
			tags.append("top grade")
		for tag in tags:
			t.check(BeanStation.fits({"text": "", "likes": [tag]}, bean), "%s has '%s'" % [bean.name, tag])
			t.check(not BeanStation.fits({"text": "", "avoids": [tag]}, bean), "%s has the avoided '%s'" % [bean.name, tag])
		t.equal(BeanStation.fits({"text": "", "likes": ["top grade"]}, bean), bean.grade == 3, "%s: top grade" % bean.name)


func test_unknown_tag_is_an_error(t: TestContext) -> void:
	var wrong: Array[Dictionary] = [{"text": "Mango!", "likes": ["mango", "citrus"]}, {"text": "Not dark.", "avoids": ["dark"]}]
	t.equal(BeanStation.unknown_tags(wrong, Content.beans()), ["mango", "dark"] as Array[String], "liked and avoided tags that no bean has")
	t.equal(BeanStation.unknown_tags(CLUES + NOT_DARK, Content.beans()), [] as Array[String], "good tags")
	# With the messages off the runner does not count the push_error.
	Engine.print_error_messages = false
	var station := await _station(t, {"clues": wrong})
	Engine.print_error_messages = true
	t.check(station.is_running(), "the station still works")
	station.free()


func test_the_customer_reacts(t: TestContext) -> void:
	var station := await _station(t, {"clues": CLUES + NOT_DARK})
	_tap(t, _card(station, "brazil"))
	_tap(t, _button(station, "Confirm"))
	t.check(_button(station, "Confirm").disabled, "a double tap cannot skip the reaction")
	_tap(t, _button(station, "Confirm"))
	t.equal(_results.size(), 0, "nothing finishes while the customer smells the beans")
	_tap(t, _card(station, "house"))
	station.advance(5.0)
	t.equal(_button(station, "Confirm").text, "Continue", "the button")
	var lines := _words(station).split("\n")
	t.equal(lines.size(), 4, "one line for each clue, got '%s'" % _words(station))
	t.check("floral" in lines[0] and "can't smell" in lines[0], "the first clue, got '%s'" % lines[0])
	t.check("citrus" in lines[1] and "would have liked" in lines[1], "the second clue, got '%s'" % lines[1])
	t.check("top grade" in lines[2] and "in mind" in lines[2], "the third clue, got '%s'" % lines[2])
	t.check("lovely chocolate" in lines[3], "the fitting clue, got '%s'" % lines[3])
	for i in 4:
		t.check(((CLUES + NOT_DARK)[i]["text"] as String) in lines[i], "the clue stays next to its reaction, got '%s'" % lines[i])
	_tap(t, _button(station, "Confirm"))
	t.equal(_results[0].values, {"bean_id": "brazil"}, "a card press during the reaction changes nothing")
	station.begin({"clues": NOT_DARK})
	await t.tree.process_frame
	t.check("Chocolatey" in _words(station) and _button(station, "Confirm").text != "Continue", "a restart begins with the words")
	var avoided := _serve(t, station, "house")
	t.check("A medium-dark roast? That is not for me." in avoided, "the avoided roast, got '%s'" % avoided)
	station.begin({"clues": NO_FRUIT})
	await t.tree.process_frame
	var spared := _serve(t, station, "house")
	t.check("No citrus notes, just as I asked." in spared, "the fruit that is not there, got '%s'" % spared)
	station.begin({"wanted": &"house"})
	await t.tree.process_frame
	var named := _serve(t, station, "brazil")
	t.check("house blend" in named, "without clues, the wanted bean, got '%s'" % named)
	station.free()


func test_reaction_fits_the_bubble(t: TestContext) -> void:
	for window: Vector2i in [Vector2i(1280, 720), Vector2i(844, 390)]:
		for bean in Content.beans():
			var station := await _station(t, {"clues": CLUES}, false, window)
			_serve(t, station, bean.id)
			await t.tree.process_frame
			t.equal((station.get_node("%Words") as Label).get_line_count(), 3, "%s: one line for each clue" % bean.id)
			t.check(station.get_global_rect().encloses(_button(station, "Confirm").get_global_rect()), "%s: Continue is on the screen" % bean.id)
			station.free()
	t.tree.root.size = Vector2i(1280, 720)


## With long clues, "Continue" must not leave the screen. The answers alone still name the ideas.
func test_long_clues_leave_room(t: TestContext) -> void:
	var clues: Array[Dictionary] = [
		{"text": "My grandmother always baked a cake with chocolate on Sundays.", "likes": ["chocolate"]},
		{"text": "I do not like anything that tastes of lemon or orange.", "avoids": ["citrus"]},
		{"text": "Something from far away, a mix of many places, please.", "likes": ["Several countries", "natural"]},
	]
	for window: Vector2i in [Vector2i(1280, 720), Vector2i(844, 390)]:
		var station := await _station(t, {"clues": clues, "wanted": &"house"}, false, window)
		var words := _serve(t, station, "brazil")
		await t.tree.process_frame
		await t.tree.process_frame
		t.check("chocolate notes" in words and "citrus notes" in words and "house blend" in words, "every answer, got '%s'" % words)
		t.check(station.get_global_rect().encloses(_button(station, "Confirm").get_global_rect()), "%s: Continue is on the screen" % window)
		# Five lines with the clues: the last clue is short.
		var shorter: Array[Dictionary] = [clues[0], clues[1], {"text": "Not too dark.", "avoids": ["medium-dark"]}]
		station.begin({"clues": shorter})
		await t.tree.process_frame
		_serve(t, station, "brazil")
		await t.tree.process_frame
		await t.tree.process_frame
		t.check(station.get_global_rect().encloses((station.get_node("%Instruction") as Label).get_global_rect()), "%s: the heading is on the screen" % window)
		station.free()
	t.tree.root.size = Vector2i(1280, 720)


func test_wanted_decides(t: TestContext) -> void:
	t.near((await _play(t, {"wanted": &"brazil"}, "brazil")).quality, 1.0, 0.0001, "the wanted bean")
	t.near((await _play(t, {"wanted": &"brazil"}, "house")).quality, 0.0, 0.0001, "another bean, no clues")
	var both := {"wanted": &"house", "clues": HALF}
	t.near((await _play(t, both, "house")).quality, 1.0, 0.0001, "wanted with clues")
	t.near((await _play(t, both, "brazil")).quality, 0.5, 0.0001, "another bean gets its share of the clues")
	var chocolate: Array[Dictionary] = [HALF[0]]
	t.near((await _play(t, {"wanted": &"house", "clues": chocolate}, "brazil")).quality, 0.75, 0.0001, "all clues fit, but it is not the wanted bean")
	t.near((await _play(t, {"wanted": &"house", "clues": HALF + CHAT}, "brazil")).quality, 0.5, 0.0001, "a clue without tags does not count")
	t.near((await _play(t, {"wanted": &"house", "clues": CHAT}, "brazil")).quality, 0.0, 0.0001, "no clue has a tag")
	t.near((await _play(t, {"wanted": &"house", "clues": CHAT}, "house")).quality, 1.0, 0.0001, "the wanted bean, without tags")


## The words must give what the score asks for.
func test_the_words_name_the_wanted_bean(t: TestContext) -> void:
	var station := await _station(t, {"wanted": &"house", "clues": CHAT})
	t.check((CHAT[0]["text"] as String) in _words(station) and "house blend" in _words(station), "no clue helps, so the order names the bean, got '%s'" % _words(station))
	var chocolate: Array[Dictionary] = [HALF[0]]
	station.begin({"wanted": &"house", "clues": chocolate})
	await t.tree.process_frame
	t.check(not "house blend" in _words(station), "a clue does not give the name away")
	var close := _serve(t, station, "brazil")
	t.check("lovely chocolate" in close and "house blend" in close, "why it is not perfect, got '%s'" % close)
	station.begin({"wanted": &"house", "clues": chocolate})
	await t.tree.process_frame
	var right := _serve(t, station, "house")
	t.check(not "house blend" in right, "nothing more to say, got '%s'" % right)
	station.free()


## Every line for one tag of each kind: liked and there, liked and missing, avoided and there,
## avoided and not there.
func test_each_kind_of_tag_has_natural_words(t: TestContext) -> void:
	var expected: Dictionary[String, Array] = {
		"citrus": ["Mmm, lovely citrus notes!", "I can't smell any citrus notes.", "Citrus notes? That is not for me.", "No citrus notes, just as I asked."],
		"light": ["A light roast, just right!", "I was hoping for a light roast.", "A light roast? That is not for me.", "No light roast, just as I asked."],
		"washed": ["Washed beans, just right!", "I was hoping for washed beans.", "Washed beans? That is not for me.", "No washed beans, just as I asked."],
		"Ethiopia": ["Coffee from Ethiopia, just right!", "I was hoping for coffee from Ethiopia.", "Coffee from Ethiopia? That is not for me.", "No coffee from Ethiopia, just as I asked."],
		"top grade": ["Top grade beans, just right!", "I was hoping for top grade beans.", "Top grade beans? That is not for me.", "No top grade beans, just as I asked."],
		"blend": ["A blend, just right!", "I was hoping for a blend.", "A blend? That is not for me.", "No blend, just as I asked."],
		"Several countries": ["A mix from several countries, just right!", "I was hoping for a mix from several countries.", "A mix from several countries? That is not for me.", "No mix from several countries, just as I asked."],
	}
	var station := await _station(t)
	for tag in expected:
		var has := "house" if tag in ["blend", "Several countries"] else "yirgacheffe"
		var i := 0
		for key: String in ["likes", "avoids"]:
			for id: String in [has, "brazil"]:
				var clue: Array[Dictionary] = [{"text": "Hm.", key: [tag]}]
				station.begin({"clues": clue})
				await t.tree.process_frame
				var line := _serve(t, station, id)
				t.check(line.ends_with(expected[tag][i] as String), "%s %s with %s, got '%s'" % [key, tag, id, line])
				t.equal(station.is_customer_happy(), i in [0, 3], "%s %s with %s: the face" % [key, tag, id])
				i += 1
	station.free()


## The same words three times sound like a machine.
func test_three_clues_get_different_words(t: TestContext) -> void:
	var station := await _station(t)
	for key: String in ["likes", "avoids"]:
		for id: String in ["yirgacheffe", "brazil"]:
			var clues: Array[Dictionary] = []
			for tag: String in ["floral", "citrus", "black tea"]:
				clues.append({"text": "", key: [tag]})
			station.begin({"clues": clues})
			await t.tree.process_frame
			var lines := _serve(t, station, id).to_lower().split("\n")
			for i in 2:
				t.check(lines[i].replace(["floral", "citrus"][i], "") != lines[i + 1].replace(["citrus", "black tea"][i], ""), "%s with %s: '%s' and '%s'" % [key, id, lines[i], lines[i + 1]])
	station.free()


func test_the_face_smiles_before_the_reaction(t: TestContext) -> void:
	var station := await _station(t, {"wanted": &"house"})
	t.check(station.is_customer_happy(), "before the choice")
	_tap(t, _card(station, "brazil"))
	_tap(t, _button(station, "Confirm"))
	t.check(station.is_customer_happy(), "while the customer smells the beans")
	station.advance(5.0)
	t.check(not station.is_customer_happy(), "after a wrong bean")
	station.free()


func test_no_wish_accepts_any_bean(t: TestContext) -> void:
	for bean in Content.beans():
		t.near((await _play(t, {}, bean.id)).quality, 1.0, 0.0001, bean.id)
	t.near((await _play(t, {"clues": CHAT}, "house")).quality, 1.0, 0.0001, "a clue without tags cannot count against the player")


func test_the_customer_speaks(t: TestContext) -> void:
	var station := await _station(t, {"clues": CLUES, "wanted": &"yirgacheffe"})
	for clue in CLUES:
		t.check((clue["text"] as String) in _words(station), "shows the clue as given: %s" % clue)
	t.check(not "Yirgacheffe" in _words(station), "clues do not give the name away")
	station.begin({"wanted": &"yirgacheffe", "drink": Content.drink("v60")})
	t.check("Ethiopia Yirgacheffe" in _words(station), "the order names the bean, got '%s'" % _words(station))
	t.check("V60" in _words(station), "and the drink")
	station.begin({})
	t.check("latte" in _words(station), "the default drink, got '%s'" % _words(station))
	station.free()


func test_same_seed_same_order_and_solvable(t: TestContext) -> void:
	var orders: Dictionary = {}
	var station := await _station(t)
	for puzzle_seed in 51:
		var seen: Array = []
		for again in 2:
			_results.clear()
			station.begin({"seed": puzzle_seed, "clues": CLUES})
			await t.tree.process_frame
			seen.append(_cards(station).map(func(card: BeanCard) -> String: return card.bean.id))
			_serve(t, station, "yirgacheffe")
			_tap(t, _button(station, "Confirm"))
			t.near(_results[0].quality, 1.0, 0.0001, "seed %d is solvable" % puzzle_seed)
		t.equal(seen[0], seen[1], "seed %d gives the same shelf" % puzzle_seed)
		orders[seen[0]] = true
	t.check(orders.size() > 1, "the seed changes the shelf")
	station.free()


func test_select_is_separate_and_can_change(t: TestContext) -> void:
	var station := await _station(t, {"wanted": &"house"})
	_tap(t, _button(station, "Confirm"))
	t.check(station.is_running(), "confirm without a card does not finish")
	t.check("card" in _about(station).to_lower(), "it says what to do")
	_tap(t, _card(station, "brazil"))
	t.check(Content.bean("brazil").description in _about(station), "the selection describes the bean")
	_tap(t, _card(station, "house"))
	_tap(t, _card(station, "house"))
	t.check(_card(station, "house").button_pressed and not _card(station, "brazil").button_pressed, "one card is selected, and a second press keeps it")
	station.advance(1.0)
	t.check(_card(station, "house").scale.x > 1.0 and _card(station, "brazil").scale.x == 1.0, "the selected card stands out")
	_tap(t, _button(station, "Confirm"))
	station.advance(5.0)
	_tap(t, _button(station, "Confirm"))
	t.near(_results[0].quality, 1.0, 0.0001, "the last selection counts")
	station.free()


func test_eight_beans_use_pages(t: TestContext) -> void:
	var beans := _many()
	var station := await _station(t, {"beans": beans, "wanted": &"bean_5"})
	var seen: Dictionary = {}
	for page in 3:
		var visible := _cards(station).filter(func(card: BeanCard) -> bool: return card.visible)
		t.check(visible.size() <= 3, "at most three cards on a page")
		for card: BeanCard in visible:
			seen[card.bean.id] = true
			t.check(station.get_global_rect().encloses(card.get_global_rect()), "a card on the screen")
		if seen.has("bean_5") and not _card(station, "bean_5").button_pressed:
			_tap(t, _card(station, "bean_5"))
		_tap(t, _button(station, "Next"))
		await t.tree.process_frame
	t.equal(seen.size(), 8, "every bean has a page")
	t.check(_cards(station)[0].visible, "after the last page comes the first")
	_tap(t, _button(station, "Previous"))
	await t.tree.process_frame
	t.check(_cards(station)[7].visible, "and back")
	_tap(t, _button(station, "Confirm"))
	station.advance(5.0)
	_tap(t, _button(station, "Confirm"))
	t.equal(_results[0].values, {"bean_id": "bean_5"}, "the selection stays when the page turns")
	station.free()


func test_second_finger_and_cancelled_touch(t: TestContext) -> void:
	var station := await _station(t, {"wanted": &"house"})
	var background := Vector2(station.size.x / 2.0, 4)
	t.tree.root.push_input(_touch(1, true, background), true)
	_tap(t, _card(station, "house"), 2)
	t.check(_card(station, "house").button_pressed, "a resting finger does not block a card")
	t.tree.root.propagate_notification(Node.NOTIFICATION_WM_WINDOW_FOCUS_OUT)
	var at := _card(station, "brazil").get_global_rect().get_center()
	t.tree.root.push_input(_touch(3, true, at), true)
	t.tree.root.push_input(_drag(3, background), true)
	t.tree.root.push_input(_touch(3, false, background), true)
	t.check(_card(station, "house").button_pressed and not _card(station, "brazil").button_pressed, "a press that slides off changes nothing")
	t.check(station.is_running(), "and nothing finishes the step")
	_tap(t, _button(station, "Confirm"), 0)
	station.advance(5.0)
	_tap(t, _button(station, "Confirm"), 0)
	t.near(_results[0].quality, 1.0, 0.0001, "the station still works")
	station.free()


func test_assist(t: TestContext) -> void:
	for params: Dictionary in [{"wanted": &"brazil"}, {"clues": NOT_DARK}]:
		_results.clear()
		var station := await _station(t, params, true)
		for node in station.find_children("*", "Button", true, false):
			var button := node as Button
			t.check(button == station.assist_button() or not button.is_visible_in_tree() or button.disabled, "%s cannot be pressed" % button.name)
			t.check(button == station.assist_button() or not button.is_visible_in_tree() or not button.get_global_rect().intersects(station.assist_button().get_global_rect()), "%s is clear of the Assist button" % button.name)
		_tap(t, station.assist_button())
		t.equal(_results.size(), 1, "one press finishes")
		t.near(_results[0].quality, Station.ASSIST_QUALITY, 0.0001, "quality")
		t.equal(_results[0].values, {"bean_id": "brazil"}, "Assist takes the bean that fits")
		station.free()


func test_keyboard_and_focus_ring(t: TestContext) -> void:
	var station := await _station(t, {"wanted": &"house"})
	var cards := _cards(station)
	t.check(cards[0].has_focus() and not cards[0].has_focus(true), "the first card has the focus, without a ring")
	_tap(t, cards[1])
	t.check(cards[1].has_focus() and not cards[0].has_focus(), "a tap moves the focus to the card")
	for card in cards:
		t.check(not card.has_focus(true), "no ring after a tap")
	_key(t, KEY_RIGHT)
	t.check(cards[2].has_focus(true), "an arrow key moves the focus and shows the ring")
	_key(t, KEY_ENTER)
	t.check(cards[2].button_pressed and cards[2].has_focus(true), "Enter selects, and the ring stays")
	_button(station, "Confirm").grab_focus()
	_key(t, KEY_ENTER)
	station.advance(5.0)
	_key(t, KEY_ENTER)
	t.equal(_results.size(), 1, "the keyboard finishes the step")
	station.free()


func test_the_grade_has_words(t: TestContext) -> void:
	var station := await _station(t)
	for card in _cards(station):
		var words := card.find_children("*", "Label", true, false).map(func(label: Label) -> String: return label.text)
		t.check("Grade" in words, "%s: a label explains the stars, got %s" % [card.bean.name, words])
		t.equal(card.stars().count(true), card.bean.grade, "%s: the filled stars" % card.bean.name)
		t.check("Grade %d of 3" % card.bean.grade in card.accessibility_name, "%s: the accessible name" % card.bean.name)
		for fact: String in [card.bean.name, card.bean.origin] + card.bean.notes:
			t.check(fact in words, "%s shows '%s'" % [card.bean.name, fact])
	station.free()


func test_layout_on_each_screen(t: TestContext) -> void:
	for window: Vector2i in [Vector2i(1280, 720), Vector2i(844, 390), Vector2i(1024, 768)]:
		for beans: Array[Bean] in [Content.beans(), _many()]:
			var station := await _station(t, {"clues": CLUES, "beans": beans}, false, window)
			var rects: Array[Rect2] = []
			for node in station.find_children("*", "Button", true, false):
				var button := node as Button
				if not button.is_visible_in_tree():
					continue
				var rect := button.get_global_rect()
				t.check(rect.size.x >= 80.0 and rect.size.y >= 80.0, "%s: %s is 80x80 or more, got %s" % [window, button.name, rect.size])
				t.check(station.get_global_rect().encloses(rect), "%s: %s is on the screen, got %s" % [window, button.name, rect])
				for other in rects:
					t.check(not rect.intersects(other), "%s: %s overlaps another button" % [window, button.name])
				rects.append(rect)
				var card := button as BeanCard
				if card != null:
					for label: Label in card.find_children("*", "Label", true, false):
						var width := label.get_theme_font(&"font").get_string_size(label.text, HORIZONTAL_ALIGNMENT_LEFT, -1, label.get_theme_font_size(&"font_size")).x
						t.check(label.get_global_rect().position.x + width <= rect.end.x - 14.0 and label.get_global_rect().end.y <= rect.end.y, "%s: '%s' fits its card %s" % [window, label.text, card.size])
			for node in station.find_children("*", "Label", true, false) + station.find_children("*", "Button", true, false):
				t.check((node as Control).get_theme_font_size(&"font_size") >= MIN_TEXT, "%s: the text of %s is large enough" % [window, node.name])
			t.equal(rects.size(), 4 if beans.size() == 3 else 6, "cards, Confirm and the page buttons")
			station.free()
	t.tree.root.size = Vector2i(1280, 720)


## The coffee is not made yet, so nobody can taste it, and the order is not complete.
func test_the_customer_smells_and_does_not_taste(t: TestContext) -> void:
	var station := await _station(t)
	var spoken: Array[String] = []
	for bean in Content.beans():
		for params: Dictionary in [{}, {"wanted": &"house"}, {"wanted": &"brazil"}, {"clues": CLUES}, {"clues": NOT_DARK}, {"clues": NO_FRUIT + HALF}, {"wanted": &"house", "clues": [HALF[0]]}]:
			station.begin(params)
			await t.tree.process_frame
			_tap(t, _card(station, bean.id))
			_tap(t, _button(station, "Confirm"))
			spoken.append((station.get_node("%Instruction") as Label).text)
			t.check("smells the beans" in spoken[-1], "what happens, got '%s'" % spoken[-1])
			station.advance(5.0)
			spoken.append(_words(station))
	for lines: Array[String] in [BeanStation.NOTE_FOUND, BeanStation.NOTE_MISSED, BeanStation.FACT_FOUND, BeanStation.FACT_MISSED, BeanStation.AVOIDED, BeanStation.NOT_AVOIDED]:
		spoken.append_array(lines)
	for line in spoken:
		for word: String in ["sip", "taste", "drink", "thank you", "cup of"]:
			t.check(not line.containsn(word), "'%s' is too early in '%s'" % [word, line])
	station.free()


func test_the_look_of_the_customer(t: TestContext) -> void:
	var station := await _station(t)
	var guest: Customer = station.get_node("%Guest")
	t.equal(guest._look, 0, "alone, a default customer")
	for look: int in [3, 6]:
		station.begin({"look": look, "wanted": &"house"})
		var same := Customer.new()
		same.set_look(look)
		t.equal([guest.style(), guest._body], [same.style(), same._body], "the customer with the look %d" % look)
		same.free()
	await t.tree.process_frame
	t.check(guest.mood != Customer.Mood.HAPPY, "calm before the choice")
	_serve(t, station, "house")
	t.equal(guest.mood, Customer.Mood.HAPPY, "the wanted bean")
	station.begin({"wanted": &"house"})
	await t.tree.process_frame
	_tap(t, _card(station, "brazil"))
	_tap(t, _button(station, "Confirm"))
	t.check(guest.mood != Customer.Mood.DRINKING, "no cup in step 1")
	station.advance(5.0)
	t.check(guest.mood not in [Customer.Mood.HAPPY, Customer.Mood.PLEASED], "another bean")
	station.free()


func test_bean_words(t: TestContext) -> void:
	var words := Content.beans().map(func(bean: Bean) -> String: return BeanStation.bean_words(bean))
	t.equal(words, ["the Ethiopia Yirgacheffe", "the beans from Brazil", "the house blend"], "the names in a sentence")
	var station := await _station(t, {"wanted": &"brazil"})
	t.check("I would like the beans from Brazil." in _words(station), "got '%s'" % _words(station))
	station.free()


func test_the_choice_is_open_until_the_bean_is_used(t: TestContext) -> void:
	var station := await _station(t, {"wanted": &"house"})
	t.check("change" in _about(station), "the player knows it, got '%s'" % _about(station))
	for id: String in ["brazil", "yirgacheffe", "house"]:
		_tap(t, _card(station, id))
		t.check(_card(station, id).button_pressed and not _button(station, "Confirm").disabled, "%s can be chosen" % id)
	_tap(t, _button(station, "Confirm"))
	station.advance(5.0)
	_tap(t, _button(station, "Confirm"))
	t.equal(_results[0].values, {"bean_id": "house"}, "the last one counts")
	station.free()


## The painted picture lies behind everything and takes no touches. Without its pictures the station
## still works in plain colours (run_tests.gd fails on an engine error).
func test_the_painted_look(t: TestContext) -> void:
	for pictures: String in ["", "no_such_"]:
		BeanArt.pictures = pictures
		for window: Vector2i in [Vector2i(1280, 720), Vector2i(844, 390), Vector2i(1024, 768)]:
			var station := await _station(t, {"clues": CLUES}, false, window)
			var backdrop := station.get_node_or_null("Backdrop") as Control
			t.check(backdrop != null and backdrop.get_index() == 0, "%s%s: a backdrop behind the rest" % [pictures, window])
			t.check(backdrop != null and backdrop.get_global_rect().encloses(station.get_global_rect()), "%s%s: it fills the screen" % [pictures, window])
			for node in station.find_children("*", "Control", true, false):
				t.check(node is Button or (node as Control).mouse_filter == Control.MOUSE_FILTER_IGNORE, "%s takes no touches" % node.name)
			_tap(t, _card(station, "house"))
			_tap(t, _button(station, "Confirm"))
			station.advance(0.4)
			await t.tree.process_frame
			t.check(not _button(station, "Confirm").disabled or station.is_customer_happy(), "it plays")
			station.free()
	BeanArt.pictures = ""
	for name: StringName in [&"bean", &"bean_heaps", &"bean_sprites", &"bean_bowl", &"bean_bowl_front"]:
		t.check(Art.picture(name) != null, "%s is painted" % name)
	t.tree.root.size = Vector2i(1280, 720)


## The arrow keys go along the shelf, from the page button over the cards to the other page button.
func test_arrow_keys_stay_on_the_shelf(t: TestContext) -> void:
	var station := await _station(t, {"beans": _many()})
	_button(station, "Previous").grab_focus()
	for card: BeanCard in _cards(station).filter(func(card: BeanCard) -> bool: return card.visible):
		_key(t, KEY_RIGHT)
		t.check(card.has_focus(), "right to %s" % card.bean.id)
	_key(t, KEY_RIGHT)
	t.check(_button(station, "Next").has_focus(), "and to the next page")
	_key(t, KEY_LEFT)
	_key(t, KEY_DOWN)
	t.check(_button(station, "Confirm").has_focus(), "down from a card to the main button")
	station.free()
