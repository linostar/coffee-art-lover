extends RefCounted
## Recipe book, pause menu and settings over the counter and over a running station.

const SETTINGS := "user://test_pages_settings.json"
const SIZES: Array[Vector2i] = [Vector2i(1280, 720), Vector2i(844, 390), Vector2i(1024, 768)]

var _main: Main
var _counter: Counter
var _flow: DrinkFlow
var _book: RecipeBook


func _open(t: TestContext, window := Vector2i(1280, 720)) -> void:
	t.tree.root.size = window
	DirAccess.remove_absolute(SETTINGS)
	await _load_main(t)


func _load_main(t: TestContext) -> void:
	_main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	_main.settings.path = SETTINGS
	t.tree.root.add_child(_main)
	_counter = _main.get_node("%Counter")
	_counter.shop_seed = 1
	_flow = _counter.get_node("%DrinkFlow")
	_book = _main.get_node("%RecipeBook")
	await _frames(t, 2)


func _close(t: TestContext) -> void:
	t.tree.paused = false
	_main.free()
	DirAccess.remove_absolute(SETTINGS)
	t.tree.root.size = Vector2i(1280, 720)


func _frames(t: TestContext, count: int) -> void:
	for i in count:
		await t.tree.process_frame


func _button(path: String) -> Button:
	for owner: Node in [_main, _counter, _book, _main.get_node("%SettingsPanel")]:
		if owner.has_node(path):
			return owner.get_node(path)
	return null


func _press(path: String) -> void:
	_button(path).pressed.emit()


func _touch(t: TestContext, at: Vector2, index: int, pressed: bool) -> void:
	var event := InputEventScreenTouch.new()
	event.index = index
	event.pressed = pressed
	event.position = at
	t.tree.root.push_input(event, true)


func _tap(t: TestContext, button: Button, index: int) -> void:
	var at := button.get_global_rect().get_center()
	_touch(t, at, index, true)
	_touch(t, at, index, false)


func _key(t: TestContext, code: Key) -> void:
	for pressed: bool in [true, false]:
		var key := InputEventKey.new()
		key.keycode = code
		key.pressed = pressed
		t.tree.root.push_input(key)


## Starts an order for this drink and plays up to `step`, each step perfect.
func _play_to(t: TestContext, drink_id: String, step: StringName) -> void:
	_counter.set("_number", Content.drinks().find(Content.drink(drink_id)))
	_press("%Start")
	await _frames(t, 90)
	_press("%Action")
	for i in 900:
		await t.tree.process_frame
		if _flow.is_choosing_milk():
			(_flow.get_node("%Milks").get_child(0) as Button).pressed.emit()
		elif _flow.station() != null:
			if _flow.current_step() == step:
				return
			_flow.station()._finish(1.0, _flow.station()._assist_values())
	t.check(false, "%s has no step %s" % [drink_id, step])


func test_book_stops_the_steam(t: TestContext) -> void:
	await _open(t)
	await _play_to(t, "cappuccino", &"steam")
	var steam := _flow.station() as SteamStation
	var at := Vector2(500, 330)
	_touch(t, at, 21, true)
	await _frames(t, 40)
	t.check(steam.rules.zone != SteamRules.Zone.OFF, "the steam is on")
	# A second finger opens the book while the first one holds.
	_tap(t, _button("%BookButton"), 22)
	t.check(_book.visible and t.tree.paused, "the book is open")
	t.equal(steam.rules.zone, SteamRules.Zone.OFF, "the hold ended")
	var before := [steam.rules.temp_c, steam.rules.foam, steam.rules.tip, steam._clock]
	await _frames(t, 90)
	_touch(t, at, 21, false)
	_touch(t, at, 23, true)
	_touch(t, at, 23, false)
	await _frames(t, 5)
	t.equal([steam.rules.temp_c, steam.rules.foam, steam.rules.tip, steam._clock], before, "no time and no input for the station")
	t.check(_book.visible, "the first finger pressed nothing in the book")
	_press("%CloseBook")
	t.check(not _book.visible and not t.tree.paused and steam.is_visible_in_tree(), "back at the station")
	t.near(steam.rules.temp_c, before[0] as float, 0.0001, "the milk is as it was")
	_touch(t, at, 24, true)
	await _frames(t, 10)
	t.check(steam.rules.zone != SteamRules.Zone.OFF, "a new finger starts the steam again")
	_touch(t, at, 24, false)
	_close(t)


func test_book_stops_the_shot(t: TestContext) -> void:
	await _open(t)
	await _play_to(t, "espresso", &"extract")
	var shot := _flow.station() as ExtractStation
	(shot.get_node("%Action") as Button).pressed.emit()
	await _frames(t, 120)
	t.check(shot.is_pouring() and shot.rules.seconds > 0.0, "the shot runs")
	for page: String in ["%BookButton", "%MenuButton"]:
		_press(page)
		var seconds := shot.rules.seconds
		_touch(t, Vector2(1000, 630), 80, true)
		_touch(t, Vector2(1000, 630), 80, false)
		await _frames(t, 120)
		t.near(shot.rules.seconds, seconds, 0.0001, page + ": the shot waits")
		t.check(shot.is_pouring(), page + ": a tap does not stop it")
		if t.tree.paused:
			_key(t, KEY_ESCAPE)
		t.check(not t.tree.paused, page + ": closed")
		await _frames(t, 10)
		t.check(shot.rules.seconds > seconds, page + ": then it runs on")
	_close(t)


## Runs `act(button, count)` for each button that can be pressed. The presses are only counted, so
## the game stays where it is. Returns how many buttons there are.
func _with_each_button(act: Callable) -> int:
	var tried := 0
	for node in _main.find_children("*", "Button", true, false):
		var button := node as Button
		if not button.is_visible_in_tree() or button.disabled:
			continue
		tried += 1
		var count: Array[int] = [0]
		var links := button.pressed.get_connections()
		for link: Dictionary in links:
			button.pressed.disconnect(link["callable"] as Callable)
		var counter := func() -> void: count[0] += 1
		button.pressed.connect(counter)
		await act.call(button, count)
		button.pressed.disconnect(counter)
		for link: Dictionary in links:
			button.pressed.connect(link["callable"] as Callable)
	return tried


func test_a_tap_works_after_a_pause_with_a_finger_on_the_button(t: TestContext) -> void:
	await _open(t)
	_press("%Start")
	await _frames(t, 90)
	var index: Array[int] = [100]
	for place: String in ["counter", "bean", "weigh", "grind", "milk", "latte_art"]:
		if place == "milk":
			await _play_to(t, "iced_latte", &"ice")
			_flow.station()._finish(1.0, _flow.station()._assist_values())
			await _frames(t, 90)
			t.check(_flow.is_choosing_milk(), "at the milk choice")
		elif place != "counter":
			await _play_to(t, "cappuccino", StringName(place))
		await _frames(t, 2)
		var tried := await _with_each_button(func(button: Button, count: Array[int]) -> void:
			index[0] += 10
			var at := button.get_global_rect().get_center()
			_touch(t, at, index[0], true)
			_main.open_menu()
			await _frames(t, 2)
			_touch(t, at, index[0], false)
			_main.close_page()
			await _frames(t, 2)
			t.equal(count[0], 0, "%s: %s: the finger from before the pause does not press" % [place, button.name])
			_touch(t, at, index[0] + 1, true)
			_touch(t, at, index[0] + 1, false)
			t.equal(count[0], 1, "%s: %s: a new tap presses" % [place, button.name]))
		t.check(tried >= 3, "%s: %d buttons tried" % [place, tried])
	_close(t)


func test_a_lost_finger_does_not_block_the_pages(t: TestContext) -> void:
	await _open(t)
	_press("%Start")
	await _frames(t, 90)
	var index: Array[int] = [500]
	for opener: Callable in [_main.open_menu, _main.open_settings, _main.open_book]:
		opener.call()
		await _frames(t, 2)
		var tried := await _with_each_button(func(button: Button, count: Array[int]) -> void:
			index[0] += 10
			var at := button.get_global_rect().get_center()
			_touch(t, at, index[0], true)
			# The browser lost the release: export_presets.cfg turns it into this.
			t.tree.root.propagate_notification(Node.NOTIFICATION_WM_WINDOW_FOCUS_OUT)
			await t.tree.process_frame
			_touch(t, at, index[0] + 1, true)
			_touch(t, at, index[0] + 1, false)
			t.equal(count[0], 1, "%s: a new tap presses once" % button.name))
		t.check(tried >= 2, "%d buttons tried" % tried)
		_main.close_page()
	_close(t)


func test_portrait_and_a_focus_loss_pause_the_drink(t: TestContext) -> void:
	await _open(t)
	await _play_to(t, "espresso", &"extract")
	var shot := _flow.station() as ExtractStation
	(shot.get_node("%Action") as Button).pressed.emit()
	await _frames(t, 120)
	var root := t.tree.root
	var troubles := {
		"portrait": [func() -> void: root.size = Vector2i(390, 844), func() -> void: root.size = Vector2i(1280, 720)],
		"away": [root.propagate_notification.bind(Node.NOTIFICATION_APPLICATION_FOCUS_OUT), root.propagate_notification.bind(Node.NOTIFICATION_APPLICATION_FOCUS_IN)],
		"window away": [root.propagate_notification.bind(Node.NOTIFICATION_WM_WINDOW_FOCUS_OUT), root.propagate_notification.bind(Node.NOTIFICATION_WM_WINDOW_FOCUS_IN)],
	}
	for trouble: String in troubles:
		(troubles[trouble][0] as Callable).call()
		await _frames(t, 2)
		var seconds := shot.rules.seconds
		await _frames(t, 60)
		t.near(shot.rules.seconds, seconds, 0.0001, trouble + ": the shot waits")
		_main.open_menu()
		(troubles[trouble][1] as Callable).call()
		await _frames(t, 30)
		t.near(shot.rules.seconds, seconds, 0.0001, trouble + ": it still waits while the menu is open")
		_main.close_page()
		await _frames(t, 10)
		t.check(shot.is_pouring() and shot.rules.seconds > seconds, trouble + ": it runs on when the player is back")
	_close(t)


func test_a_held_finger_and_an_interruption(t: TestContext) -> void:
	await _open(t)
	await _play_to(t, "cappuccino", &"steam")
	var steam := _flow.station() as SteamStation
	var at := Vector2(500, 330)
	var root := t.tree.root
	var troubles := {
		"portrait": [func() -> void: root.size = Vector2i(390, 844), func() -> void: root.size = Vector2i(1280, 720)],
		"away": [root.propagate_notification.bind(Node.NOTIFICATION_WM_WINDOW_FOCUS_OUT), root.propagate_notification.bind(Node.NOTIFICATION_WM_WINDOW_FOCUS_IN)],
	}
	var index := 700
	for trouble: String in troubles:
		index += 10
		# In the milk, because steam above it does not heat.
		steam.rules.tip = Vector2(0.5, 0.25)
		_touch(t, at, index, true)
		await _frames(t, 30)
		t.check(steam.rules.temp_c > SteamRules.START_C, trouble + ": the milk gets hot")
		(troubles[trouble][0] as Callable).call()
		await _frames(t, 2)
		t.equal(steam.rules.zone, SteamRules.Zone.OFF, trouble + ": the hold ended")
		var heat := steam.rules.temp_c
		await _frames(t, 60)
		(troubles[trouble][1] as Callable).call()
		await _frames(t, 30)
		t.near(steam.rules.temp_c, heat, 0.0001, trouble + ": the milk did not get hotter, also after it")
		# The release never came. A new finger holds the station again.
		_touch(t, at, index + 1, true)
		await _frames(t, 10)
		t.check(steam.rules.temp_c > heat, trouble + ": a new finger works")
		_touch(t, at, index + 1, false)
		# The same with a finger on a button of the station.
		var fresh := steam.get_node("%Fresh") as Button
		_touch(t, fresh.get_global_rect().get_center(), index + 2, true)
		(troubles[trouble][0] as Callable).call()
		await _frames(t, 2)
		(troubles[trouble][1] as Callable).call()
		await _frames(t, 2)
		t.check(steam.rules.temp_c > SteamRules.START_C, trouble + ": the held button did nothing")
		_tap(t, fresh, index + 3)
		await _frames(t, 2)
		t.near(steam.rules.temp_c, SteamRules.START_C, 0.0001, trouble + ": a new tap on it works")
	_close(t)


func test_the_drink_name_stays_on_the_screen(t: TestContext) -> void:
	for window in SIZES:
		await _open(t, window)
		for step in Content.drink("cappuccino").steps:
			await _play_to(t, "cappuccino", step)
			var label := _flow.get_node("%DrinkName") as Label
			t.equal(label.text, "Cappuccino", "the name of the drink at %s" % step)
			t.check(label.is_visible_in_tree() and label.get_theme_font_size("font_size") >= 24, "it can be read")
			for path: String in ["%MenuButton", "%BookButton"]:
				t.check(not label.get_global_rect().intersects(_button(path).get_global_rect()), "%s: beside %s" % [window, path])
		_close(t)


func test_every_page_fits_on_every_screen(t: TestContext) -> void:
	for window in SIZES:
		await _open(t, window)
		_press("%Start")
		await _frames(t, 90)
		_check_screen(t, "counter %s" % window)
		_press("%BookButton")
		var titles := {}
		for i in _book.page_count():
			await _frames(t, 3)
			titles[(_book.get_node("%PageTitle") as Label).text] = true
			_check_screen(t, "book page %d %s" % [i, window])
			_press("%NextPage")
		t.equal(titles.size(), _book.page_count(), "each page has its own title: %s" % [titles.keys()])
		_press("%CloseBook")
		_press("%MenuButton")
		await _frames(t, 3)
		_check_screen(t, "menu %s" % window)
		_press("%MenuSettings")
		await _frames(t, 3)
		_check_screen(t, "settings %s" % window)
		_close(t)


## Large buttons with names, large text, and everything on the screen.
func _check_screen(t: TestContext, where: String) -> void:
	var screen := _main.get_global_rect()
	var labels: Array[Label] = []
	for node in _main.find_children("*", "Control", true, false):
		var control := node as Control
		if not control.is_visible_in_tree():
			continue
		var button := control as Button
		var label := control as Label
		var what := "%s: %s" % [where, _main.get_path_to(control)]
		if button != null and button.focus_mode != Control.FOCUS_NONE:
			t.check(button.size.x >= 80.0 and button.size.y >= 80.0, "%s is %s" % [what, button.size])
			t.check(button.accessibility_name != "", what + " has an accessible name")
			t.check(screen.encloses(button.get_global_rect()), "%s is on the screen: %s" % [what, button.get_global_rect()])
		if label != null and label.text != "":
			labels.append(label)
			t.check(label.get_theme_font_size("font_size") >= 24, what + ": the text is large enough")
			t.check(screen.encloses(label.get_global_rect()), "%s is on the screen: %s" % [what, label.get_global_rect()])
			t.check(label.get_line_count() * label.get_line_height() <= label.size.y + 1.0, what + ": the text is not cut")
	for i in labels.size():
		for k in range(i + 1, labels.size()):
			t.check(not labels[i].get_global_rect().grow(-2.0).intersects(labels[k].get_global_rect().grow(-2.0)),
				"%s: '%s' and '%s' do not overlap" % [where, labels[i].text, labels[k].text])


func test_book_has_the_facts(t: TestContext) -> void:
	await _open(t)
	var facts := {
		"espresso": ["18 g", "36 g", "25 to 30 s"], "americano": ["18 g", "36 g", "hot water, espresso"],
		"cappuccino": ["18 g", "60 to 65 °C", "70 °C"], "latte": ["18 g", "60 to 65 °C"],
		"v60": ["15 g", "240 g"], "iced_latte": ["18 g", "ice, milk, espresso"],
	}
	for drink in Content.drinks():
		_book.open_at(StringName(drink.id))
		var words := _page_words()
		t.check(words.begins_with(drink.name), "%s: the title" % drink.id)
		for fact: String in facts[drink.id]:
			t.check(fact in words, "%s: '%s' is in: %s" % [drink.id, fact, words])
		for step in drink.steps:
			t.check(ProgressRow.NAMES[step] in words, "%s: the step %s" % [drink.id, step])
	_book.open_at(&"beans")
	for bean in Content.beans():
		t.check(bean.name in _page_words(), "the page has " + bean.name)
	_book.open_at(&"milks")
	for milk in Content.milks():
		t.check(milk.name in _page_words(), "the page has " + milk.name)
	t.check("Stop at 60 to 65 °C" in _page_words(), "the temperature on the milk page")
	_book.open_at(&"taste")
	for fact: String in ["Too little coffee", "Too much coffee", "60 to 65 °C", "70 °C", "55 °C"]:
		t.check(_page_words().containsn(fact), "'%s' is on the page of the taste words" % fact)
	for note: StringName in TasteWords.WORDS:
		for key: String in TasteWords.WORDS[note]:
			t.check((TasteWords.WORDS[note][key] as String).to_lower() in _page_words().to_lower(), "%s: %s" % [note, key])
	_close(t)


func _page_words() -> String:
	var words: Array[String] = [(_book.get_node("%PageTitle") as Label).text]
	for node in _book.get_node("%Page").find_children("*", "Label", true, false):
		words.append((node as Label).text)
	return "\n".join(words)


func test_book_opens_at_the_right_page(t: TestContext) -> void:
	await _open(t)
	var cases := {&"bean": "Beans", &"weigh": "Iced latte", &"build": "Iced latte"}
	for step: StringName in cases:
		await _play_to(t, "iced_latte", step)
		_press("%BookButton")
		t.equal((_book.get_node("%PageTitle") as Label).text, cases[step], "the page for %s" % step)
		_press("%CloseBook")
	_close(t)


func test_focus_stays_in_the_page_and_comes_back(t: TestContext) -> void:
	await _open(t)
	_press("%Start")
	await _frames(t, 90)
	for opener: String in ["%MenuButton", "%BookButton", "%Action"]:
		_button(opener).grab_focus()
		if opener == "%Action":
			_key(t, KEY_ESCAPE)
		else:
			_key(t, KEY_ENTER)
		t.check(t.tree.paused, opener + ": a page is open")
		var page := _main.top_page()
		for code: Key in [KEY_TAB, KEY_TAB, KEY_TAB, KEY_TAB, KEY_TAB, KEY_TAB, KEY_TAB, KEY_TAB, KEY_LEFT, KEY_DOWN, KEY_RIGHT, KEY_UP]:
			var owner := t.tree.root.gui_get_focus_owner()
			t.check(owner != null and page.is_ancestor_of(owner), "%s: the focus stays in the page (%s)" % [opener, owner])
			_key(t, code)
		_key(t, KEY_ESCAPE)
		t.check(not t.tree.paused, opener + ": Escape closes the page")
		t.check(_button(opener).has_focus(), opener + ": the focus is back")
	_close(t)


func test_settings_apply_and_stay(t: TestContext) -> void:
	await _open(t)
	await _play_to(t, "espresso", &"weigh")
	_press("%MenuButton")
	_button("%MenuSettings").grab_focus()
	_press("%MenuSettings")
	t.check(not (_main.get_node("%PauseMenu") as Control).visible, "one page at a time")
	for name: String in ["%Assist", "%Gentle", "%LeftHanded"]:
		_button(name).button_pressed = true
	_button("%Sounds1").button_pressed = true
	_press("%CloseSettings")
	t.check((_main.get_node("%PauseMenu") as Control).visible, "back in the menu")
	t.check(_button("%MenuSettings").has_focus(), "at the button that opened the settings")
	_press("%Continue")
	await _frames(t, 90)
	t.equal(_flow.current_step(), &"weigh", "the same step")
	t.check(_flow.station().assist_button() != null, "starts again with Assist")
	t.near(_flow.tolerance_scale, 1.5, 0.0001, "Gentle")
	t.check(_flow.left_handed, "left-handed")
	t.check(AudioServer.get_bus_volume_linear(AudioServer.get_bus_index(&"SFX")) < 0.5, "a low volume")
	t.tree.paused = false
	_main.free()
	await _load_main(t)
	t.check(_main.settings.assist and _main.settings.gentle and _main.settings.left_handed, "all are saved")
	t.equal([_main.settings.sounds, _main.settings.music], [1, 2], "the volumes are saved")
	t.check(_flow.assist, "and used")
	_close(t)


func test_settings_without_a_change_keep_the_station(t: TestContext) -> void:
	await _open(t)
	await _play_to(t, "espresso", &"weigh")
	var station := _flow.station()
	_press("%MenuButton")
	_press("%MenuSettings")
	for on: bool in [true, false]:
		_button("%Assist").button_pressed = on
	_button("%Sounds3").button_pressed = true
	_press("%CloseSettings")
	_press("%Continue")
	t.check(_flow.station() == station, "the station goes on")
	_close(t)


func test_damaged_settings_give_the_defaults(t: TestContext) -> void:
	for text: String in ["", "{", "[1]", "null", "{\"assist\": 3, \"volume\": \"x\", \"gentle\": null}", "{\"volume\": 99}", "{\"volume\": 1.5}", "{\"volume\": -1}"]:
		var file := FileAccess.open(SETTINGS, FileAccess.WRITE)
		file.store_string(text)
		file.close()
		var settings := Settings.new()
		settings.path = SETTINGS
		settings.load_file()
		var fresh := Settings.new()
		t.equal([settings.assist, settings.gentle, settings.left_handed, settings.sounds, settings.music], [fresh.assist, fresh.gentle, fresh.left_handed, fresh.sounds, fresh.music], "defaults for '%s'" % text)
	var half := FileAccess.open(SETTINGS, FileAccess.WRITE)
	half.store_string("{\"assist\": true, \"volume\": \"x\"}")
	half.close()
	var kept := Settings.new()
	kept.path = SETTINGS
	kept.load_file()
	t.check(kept.assist and kept.sounds == Settings.new().sounds, "a good value next to a bad one stays")
	DirAccess.remove_absolute(SETTINGS)


func test_leave_this_drink(t: TestContext) -> void:
	await _open(t)
	_press("%Start")
	await _frames(t, 90)
	_press("%MenuButton")
	t.check(not _button("%Leave").visible, "no drink to leave at the counter")
	_press("%Continue")
	await _play_to(t, "espresso", &"weigh")
	var order := _counter.order()
	_press("%MenuButton")
	t.check(_button("%Leave").visible, "a drink can be left")
	_press("%Leave")
	t.check(not t.tree.paused and not _flow.visible, "back at the counter")
	t.equal(_counter.order(), order, "the customer still waits")
	t.check(_button("%Action").has_focus(), "Make it has the focus")
	_close(t)
