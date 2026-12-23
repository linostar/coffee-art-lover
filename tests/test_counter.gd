extends RefCounted
## The counter: customer, order, drink, serve, reaction, next customer. Through the real main scene.

const SETTINGS := "user://test_counter_settings.json"

var _main: Main
var _counter: Counter
var _flow: DrinkFlow


func _open(t: TestContext, assist := true) -> void:
	t.tree.root.size = Vector2i(1280, 720)
	DirAccess.remove_absolute(SETTINGS)
	_main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	_main.settings.path = SETTINGS
	_main.settings.assist = assist
	_main.settings.save()
	t.tree.root.add_child(_main)
	_counter = _main.get_node("%Counter")
	_counter.shop_seed = 1
	_flow = _counter.get_node("%DrinkFlow")
	await _frames(t, 2)


func _close(t: TestContext) -> void:
	t.tree.paused = false
	_main.free()
	DirAccess.remove_absolute(SETTINGS)


func _frames(t: TestContext, count: int) -> void:
	for i in count:
		await t.tree.process_frame


func _key(t: TestContext, code: Key = KEY_ENTER) -> void:
	for pressed: bool in [true, false]:
		var key := InputEventKey.new()
		key.keycode = code
		key.pressed = pressed
		t.tree.root.push_input(key)


func _touch(t: TestContext, at: Vector2, index: int, pressed: bool) -> void:
	var event := InputEventScreenTouch.new()
	event.index = index
	event.pressed = pressed
	event.position = at
	t.tree.root.push_input(event, true)


func _action() -> Button:
	return _counter.get_node("%Action")


## Waits until the button of the counter can be pressed.
func _wait_for_action(t: TestContext, caption: String) -> void:
	for i in 300:
		if _action().is_visible_in_tree() and not _action().disabled:
			break
		await t.tree.process_frame
	t.equal(_action().text, caption, "the button of the counter")
	t.check(_action().is_visible_in_tree() and not _action().disabled, "%s can be pressed" % caption)


## Presses Enter at each step until the drink is on the counter.
func _make_with_assist(t: TestContext) -> void:
	for i in 900:
		await t.tree.process_frame
		if not _flow.visible:
			return
		if _flow.station() != null or _flow.is_choosing_milk():
			_key(t)
	t.check(false, "the drink is not finished")


func test_three_customers_with_assist_by_keyboard_alone(t: TestContext) -> void:
	await _open(t)
	_key(t)
	var orders: Array[String] = []
	for drink_id: String in ["espresso", "americano", "cappuccino"]:
		await _wait_for_action(t, "Make it")
		var order := _counter.order()
		orders.append(order.text)
		t.equal(order.drink_id, drink_id, "the order")
		t.check(order.text in (_counter.get_node("%Words") as Label).text, "the bubble has the words of the order")
		t.check(_action().has_focus(), "Make it has the focus")
		_key(t)
		t.check(_flow.visible, "the drink starts")
		t.check(not _action().is_visible_in_tree(), "the counter is away")
		await _make_with_assist(t)
		await _wait_for_action(t, "Serve")
		t.check(not (_counter.get_node("%Result") as Control).visible, "no result before the drink is served")
		_key(t)
		t.check(_action().disabled, "the customer drinks first")
		await _wait_for_action(t, "Next customer")
		t.check((_counter.get_node("%Result") as Control).visible, "the result shows")
		t.equal((_counter.get_node("%Stars") as Control).accessibility_name, "2 of 3 stars", "the stars")
		t.equal((_counter.get_node("%Notes") as Label).text, "Taste: balanced", "the notes")
		t.check((_counter.get_node("%Reaction") as Label).text != "", "the customer says something")
		t.check(_action().has_focus(), "Next customer has the focus")
		_key(t)
		t.check(not (_counter.get_node("%Result") as Control).visible, "the result goes away")
	t.equal(orders.size(), 3, "three customers")
	_close(t)


## A full picture needs 14 MB. A station has its own, so that of the shop goes, and it is back
## before the curtain of the last transition fades.
func test_the_picture_of_the_shop_waits_for_the_drink(t: TestContext) -> void:
	await _open(t)
	_key(t)
	await _wait_for_action(t, "Make it")
	var picture := _counter.get_node("%Shop").find_child("Backdrop", true, false) as Art.Backdrop
	t.check(picture.is_loaded(), "the shop is painted")
	_main.open_book()
	await _frames(t, 10)
	t.check(picture.is_loaded(), "and stays so behind the book")
	_main.close_page()
	_main.open_menu()
	await _frames(t, 10)
	_main.close_page()
	t.check(picture.is_loaded(), "and behind the menu")
	_key(t)
	while _flow.station() == null:
		await t.tree.process_frame
	t.check(not picture.is_loaded(), "not at a station")
	_main.open_menu()
	await _frames(t, 10)
	var menu := _main.get_node("%PauseMenu").find_child("Backdrop", true, false) as Art.Backdrop
	t.check(menu.is_loaded(), "the menu shows it")
	_main.close_page()
	await _frames(t, 10)
	t.check(not menu.is_loaded() and not picture.is_loaded(), "and drops it")
	while _flow.visible:
		if _flow.station() != null or _flow.is_choosing_milk():
			_key(t)
		await t.tree.process_frame
	t.check(picture.is_loaded(), "there when the drink is ready")
	_close(t)


func test_a_double_tap_skips_nothing(t: TestContext) -> void:
	await _open(t)
	_counter.start()
	var at := _action().get_global_rect().get_center()
	# In each state: three fast taps, and a finger that goes down early and comes up late.
	_touch(t, at, 50, true)
	await _wait_for_action(t, "Make it")
	_touch(t, at, 50, false)
	t.check(not _flow.visible, "a finger from before the order does not start the drink")
	var order := _counter.order()
	for index: int in [1, 2, 3]:
		_touch(t, at, index, true)
		_touch(t, at, index, false)
	await _make_with_assist(t)
	await _wait_for_action(t, "Serve")
	for index: int in [4, 5, 6]:
		_touch(t, at, index, true)
		_touch(t, at, index, false)
		await t.tree.process_frame
	t.equal(_action().text, "Next customer", "served")
	t.check(_action().disabled, "a double tap does not send the customer away")
	_touch(t, at, 60, true)
	await _wait_for_action(t, "Next customer")
	_touch(t, at, 60, false)
	t.equal(_counter.order(), order, "a late release does not either")
	_touch(t, at, 7, true)
	_touch(t, at, 7, false)
	t.check(_counter.order() != order, "a new tap calls the next customer")
	_close(t)


func test_leaving_a_drink_costs_nothing(t: TestContext) -> void:
	await _open(t)
	_counter.start()
	await _wait_for_action(t, "Make it")
	var order := _counter.order()
	_key(t)
	await _frames(t, 90)
	t.check(_flow.station() != null, "at the first station")
	_counter.leave_drink()
	await _wait_for_action(t, "Make it")
	t.equal(_counter.order(), order, "the same customer still waits")
	t.check(not _flow.visible, "the drink is away")
	_key(t)
	await _make_with_assist(t)
	await _wait_for_action(t, "Serve")
	_close(t)


func test_an_unknown_drink_is_no_dead_end(t: TestContext) -> void:
	await _open(t)
	_counter.start()
	await _wait_for_action(t, "Make it")
	_counter.order().drink_id = "tea"
	Engine.print_error_messages = false
	_key(t)
	Engine.print_error_messages = true
	t.check(not _flow.visible, "the counter stays")
	t.check("sorry" in (_counter.get_node("%Words") as Label).text.to_lower(), "with a message")
	await _wait_for_action(t, "Next customer")
	_key(t)
	await _wait_for_action(t, "Make it")
	t.equal(_counter.order().drink_id, "americano", "the next customer comes")
	_close(t)


func test_known_settings_stay_between_drinks(t: TestContext) -> void:
	await _open(t, false)
	_counter.start()
	await _wait_for_action(t, "Make it")
	_key(t)
	for step: StringName in [&"bean", &"weigh", &"grind"]:
		for i in 60:
			await t.tree.process_frame
			if _flow.station() != null:
				break
		t.equal(_flow.current_step(), step, "the step")
		var values := _flow.station()._assist_values()
		_flow.station()._finish(1.0, values)
	t.equal(_flow.dialed.size(), 1, "the ideal setting is known")
	_counter.leave_drink()
	await _wait_for_action(t, "Make it")
	t.equal(_flow.dialed.size(), 1, "and stays known")
	_close(t)


func _cup(drink_id: String, bean_id := "brazil", milk_id := "", pattern := "") -> Cup:
	var cup := Cup.new(drink_id, bean_id, milk_id)
	if pattern != "-":
		cup.record(&"latte_art", StepResult.new(1.0, {"pattern": pattern, "match": 1.0}))
	return cup


func test_reactions_name_each_mistake(t: TestContext) -> void:
	var order := Order.new()
	order.drink_id = "latte"
	order.bean_id = "house"
	order.milk_id = "oat"
	order.art = "heart"
	for stars: int in [1, 2, 3]:
		for number in 6:
			var kind := Counter.reaction(order, _cup("latte", "house", "oat", "heart"), stars, number)
			t.check(kind != "" and not "asked" in kind, "a kind sentence: %s" % kind)
			var all := Counter.reaction(order, _cup("espresso", "brazil", "whole", ""), stars, number)
			for word: String in ["latte", "house blend", "oat milk", "heart"]:
				t.check(word in all, "'%s' is named: %s" % [word, all])
			t.check("like" in all, "in a friendly way: %s" % all)
	t.check("tulip" in Counter.reaction(order, _cup("latte", "house", "oat", "tulip"), 3, 0), "the pattern in the cup is named")


## The customer never named the bean, so the reaction does not either.
func test_after_clues_the_customer_speaks_about_the_clues(t: TestContext) -> void:
	var seen := {}
	for shop_seed in 40:
		for number in 24:
			var order := OrderMaker.make(number, shop_seed, Content.drinks(), Content.beans(), Content.milks())
			if order.clues.is_empty():
				continue
			for bean in Content.beans():
				var line := Counter.reaction(order, _cup(order.drink_id, bean.id, order.milk_id, order.art), 2, number)
				if bean.id == order.bean_id:
					t.check("hoping" not in line, "the right bean: %s" % line)
					continue
				seen[line] = true
				t.check(line.begins_with("I was hoping for ") and line.ends_with("Thank you!"), line)
				t.check("asked for" not in line, "nobody asked for it by name: %s" % line)
				for other in Content.beans():
					t.check(not BeanClues.bean_words(other) in line and not "Yirgacheffe" in line, "no bean by name: %s" % line)
	var lines := "\n".join(seen.keys())
	for words: String in ["something with citrus notes", "coffee from Ethiopia", "a light roast", "something without citrus notes", "something other than a blend"]:
		t.check("I was hoping for %s, but" % words in lines, "'%s' is in:\n%s" % [words, lines])
	var both := Order.new()
	both.drink_id = "latte"
	both.bean_id = "yirgacheffe"
	both.milk_id = "oat"
	both.clues = [{"text": "I put lemon in everything.", "likes": ["citrus"]}]
	t.equal(Counter.reaction(both, _cup("latte", "house", "whole"), 2, 0), "I asked for oat milk, and hoped for something with citrus notes. But I like this too!", "two mistakes")


func test_the_longest_result_fits(t: TestContext) -> void:
	await _open(t)
	_counter.set("_number", 2)
	_counter.start()
	await _wait_for_action(t, "Make it")
	var order := _counter.order()
	order.bean_id = "yirgacheffe"
	order.art = "rosetta"
	order.milk_id = "whole"
	order.clues = [{"text": "", "avoids": ["chocolate"]}]
	for worst: Dictionary in [{"seconds": 40.0, "yield_g": 60.0}, {"seconds": 27.0, "yield_g": 60.0}, {"seconds": 10.0, "yield_g": 20.0}]:
		var cup := _cup("cappuccino", "house", "oat", "tulip")
		cup.record(&"weigh", StepResult.new(0.0, {"dose_g": 18.0}))
		cup.record(&"extract", StepResult.new(0.0, worst))
		cup.record(&"steam", StepResult.new(0.0, {"temp_c": 80.0, "foam": 0.1}))
		_counter._on_drink_finished(cup)
		_key(t)
		await _wait_for_action(t, "Next customer")
		var card := (_counter.get_node("%Result") as Control).get_global_rect()
		t.check(not card.intersects(_action().get_global_rect().grow(10.0)), "the card %s is above the button (%s)" % [card, ["%Notes", "%Advice", "%Reaction"].map(func(path: String) -> String: return "%s: %d lines" % [(_counter.get_node(path) as Label).text, (_counter.get_node(path) as Label).get_line_count()])])
		t.check(card.encloses((_counter.get_node("%Reaction") as Control).get_global_rect()), "the words are on the card")
		t.check(card.encloses((_counter.get_node("%Cup") as Control).get_global_rect()), "and the cup")
		var advice: Label = _counter.get_node("%Advice")
		var longest: Array = Content.customer_lines().order_advice.values() + ["%s\n%s" % [CupAdvice.ASSIST["cause"], CupAdvice.ASSIST["action"]],
			"One layer was not right.\nPour each one to its mark, in the order of the recipe book."]
		# These come only with a cup without a taste fault.
		(_counter.get_node("%Notes") as Label).text = "Taste: balanced"
		for words: String in longest:
			advice.text = words
			await _frames(t, 2)
			card = (_counter.get_node("%Result") as Control).get_global_rect()
			t.check(not card.intersects(_action().get_global_rect().grow(10.0)), "'%s': the card %s is above the button" % [words, card])
	_close(t)


func test_taste_words(t: TestContext) -> void:
	t.equal(TasteWords.line([]), "Taste: no clear notes this time", "no notes")
	t.equal(TasteWords.line([&"weak"]), "Taste: thin", "the same word as extract")
	t.equal(TasteWords.line([&"sour", &"weak", &"flat_foam"]), "Taste: sour, thin, flat foam", "three notes")
	for note: StringName in [&"sour", &"bitter", &"weak", &"strong", &"scalded", &"cold", &"flat_foam", &"balanced"]:
		t.check(TasteWords.WORDS.has(note), "%s has words" % note)
		for key: String in ["name", "cause", "cure"]:
			t.check(TasteWords.WORDS[note][key] != "", "%s: %s" % [note, key])
	# The dose is a cause of each taste that comes from the water and the coffee.
	for note: StringName in [&"sour", &"bitter", &"weak", &"strong"]:
		var amount := "too little coffee" if note in [&"sour", &"weak"] else "too much coffee"
		t.check((TasteWords.WORDS[note]["cause"] as String).containsn(amount), "%s names the dose" % note)
		t.check((TasteWords.WORDS[note]["cure"] as String).containsn("weigh"), "%s: and how to cure it" % note)
	t.check("finer" in TasteWords.WORDS[&"sour"]["cure"] and "coarser" in TasteWords.WORDS[&"bitter"]["cure"], "the grind")
	t.equal(TasteWords.WORDS.size(), 8, "no other words")


func test_every_customer_and_every_cup_can_be_drawn(t: TestContext) -> void:
	await _open(t)
	_counter.start()
	var looks := {}
	for look in 24:
		var customer: Customer = _counter.get_node("%Customer")
		customer.set_look(look)
		looks[customer.style()] = true
		for mood: Customer.Mood in Customer.Mood.values():
			customer.mood = mood
			customer.queue_redraw()
			await t.tree.process_frame
	t.check(looks.size() >= 3, "three or more different looks: %s" % [looks.keys()])
	var picture: CupPicture = _counter.get_node("%Cup")
	_counter.get_node("%Result").set("visible", true)
	for drink in Content.drinks():
		for milk: String in ["whole", "oat"]:
			for pattern: String in ["-", "", "heart", "tulip", "rosetta"]:
				var cup := _cup(drink.id, "house", milk, pattern)
				for correct: int in [0, 2]:
					cup.record(&"build", StepResult.new(1.0, {"layers_correct": correct, "layers_total": 2}))
					picture.show_cup(cup)
					t.check(picture.accessibility_name.containsn(drink.name), "the picture has a name: %s" % picture.accessibility_name)
					await t.tree.process_frame
	_close(t)


## A cup with a chosen quality in each step and good values.
func _made(order: Order, quality: float, changes := {}) -> Cup:
	var cup := Cup.new(order.drink_id, order.bean_id if order.bean_id != "" else "house", order.milk_id)
	var values := {
		&"bean": {"bean_id": cup.bean_id}, &"weigh": {"dose_g": 18.0}, &"grind": {"setting": Content.bean(cup.bean_id).grind_espresso},
		&"distribute": {"clumps_left": 0}, &"tamp": {"tilt_deg": 0.0, "pressure": 1.0}, &"extract": {"seconds": 27.5, "yield_g": 36.0},
		&"steam": {"temp_c": 62.0, "foam": 1.0}, &"latte_art": {"pattern": order.art, "match": 1.0},
	}
	for step in Content.drink(order.drink_id).steps:
		cup.record(step, changes.get(step, StepResult.new(quality, values[step])))
	return cup


## Serves this cup to the customer who waits. Returns the shown stars.
func _serve(t: TestContext, cup: Cup) -> String:
	_counter._on_drink_finished(cup)
	_key(t)
	await _wait_for_action(t, "Next customer")
	return (_counter.get_node("%Stars") as Control).accessibility_name


func _advice_text() -> String:
	var label: Label = _counter.get_node("%Advice")
	return label.text if label.is_visible_in_tree() else ""


func test_a_wrong_order_gets_two_stars_at_most(t: TestContext) -> void:
	await _open(t)
	_counter.set("_number", 2)
	_counter.start()
	await _wait_for_action(t, "Make it")
	var order := _counter.order()
	order.bean_id = "house"
	order.milk_id = "oat"
	order.art = "heart"
	t.equal(await _serve(t, _made(order, 1.0)), "3 of 3 stars", "a perfect cup")
	t.equal(_advice_text(), "", "nothing to improve")
	var mood: Customer = _counter.get_node("%Customer")
	t.equal(mood.mood, Customer.Mood.HAPPY, "a happy face")
	for wrong: String in ["bean", "milk", "art", "drink"]:
		var cup := _made(order, 1.0)
		match wrong:
			"bean":
				# With the best quality that another bean can get.
				cup.record(&"bean", StepResult.new(BeanClues.OTHER_BEAN_MAX, {"bean_id": "brazil"}))
				cup.record(&"grind", StepResult.new(1.0, {"setting": 9}))
			"milk":
				cup.milk_id = "whole"
			"art":
				cup.record(&"latte_art", StepResult.new(1.0, {"pattern": "tulip", "match": 1.0}))
			"drink":
				cup = _made(order, 1.0)
				cup.drink_id = "latte"
		t.equal(Taste.score(cup).stars, 3, "wrong %s: the taste is perfect" % wrong)
		t.equal(await _serve(t, cup), "2 of 3 stars", "wrong " + wrong)
		t.check(_advice_text().contains(wrong if wrong != "art" else "heart"), "wrong %s: the reason, got '%s'" % [wrong, _advice_text()])
		t.check(mood.mood != Customer.Mood.HAPPY, "wrong %s: the face" % wrong)
	t.equal(await _serve(t, _made(order, 0.1)), "1 of 3 stars", "a bad cup keeps 1 star")
	_close(t)


func test_the_result_always_has_a_reason(t: TestContext) -> void:
	await _open(t)
	_counter.set("_number", 2)
	_counter.start()
	await _wait_for_action(t, "Make it")
	var order := _counter.order()
	order.bean_id = "house"
	order.art = ""
	await _serve(t, _made(order, 0.75))
	t.check("Assist makes a good cup" in _advice_text(), "Assist, got '%s'" % _advice_text())
	await _serve(t, _made(order, 1.0, {&"weigh": StepResult.new(0.0, {"dose_g": 17.0})}))
	t.equal((_counter.get_node("%Notes") as Label).text, "Taste: balanced", "17 g")
	t.equal(_advice_text(), "Too little coffee: 17 g.\nWeigh 18 g next time.", "17 g: the reason")
	var early := StepResult.new(0.4, {"seconds": 27.5 * (0.15 + 0.85 * 26.0 / 36.0), "yield_g": 26.0})
	await _serve(t, _made(order, 1.0, {&"extract": early}))
	t.equal((_counter.get_node("%Notes") as Label).text, "Taste: sour, strong", "26 g")
	t.equal(_advice_text(), "The shot stopped early, at 26 g.\nLet it run to the 36 g mark.", "26 g: the reason")
	_close(t)


## Good cup, middle cup, weak cup: three faces.
func test_the_face_follows_the_cup(t: TestContext) -> void:
	await _open(t)
	_counter.set("_number", 2)
	_counter.start()
	await _wait_for_action(t, "Make it")
	var order := _counter.order()
	var guest: Customer = _counter.get_node("%Customer")
	var cold := {&"steam": StepResult.new(0.6, {"temp_c": 40.0, "foam": 1.0})}
	for case: Array in [[1.0, {}, Customer.Mood.HAPPY], [0.75, {}, Customer.Mood.PLEASED], [0.2, {}, Customer.Mood.WAITING], [1.0, cold, Customer.Mood.WAITING]]:
		var stars := await _serve(t, _made(order, case[0] as float, case[1] as Dictionary))
		t.equal(guest.mood, case[2], "the face for %s, %s" % [stars, case[1]])
	_close(t)


## An iced drink is in a glass, also in the hand of the customer. A hot drink after it is in a cup.
func test_the_customer_drinks_from_what_was_served(t: TestContext) -> void:
	await _open(t)
	_counter.start()
	await _wait_for_action(t, "Make it")
	var guest: Customer = _counter.get_node("%Customer")
	for case: Array in [["iced_latte", "_sip_glass"], ["latte", "_sip"], ["americano", "_sip"]]:
		var drink := Content.drink(case[0] as String)
		_counter._on_drink_finished(Cup.new(drink.id, "house", "whole" if drink.uses_milk else ""))
		_key(t)
		t.equal(guest.mood, Customer.Mood.DRINKING, "%s: drinks" % drink.id)
		t.check(guest._body == Art.picture(StringName("guest_%s%s" % [guest.style(), case[1]])), "%s: %s" % [drink.id, case[1]])
		await _wait_for_action(t, "Next customer")
	_close(t)


func test_the_same_customer_at_the_counter_and_in_the_bean_step(t: TestContext) -> void:
	await _open(t)
	_counter.start()
	for i in 2:
		await _wait_for_action(t, "Make it")
		var guest: Customer = _counter.get_node("%Customer")
		_key(t)
		for restart in 2:
			var station := _flow._screen as BeanStation
			t.equal((station.get_node("%Guest") as Customer)._look, guest._look, "customer %d" % i)
			_flow.restart_step()
		_counter.leave_drink()
		_counter._next_customer()
	_close(t)
