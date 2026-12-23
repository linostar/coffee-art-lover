extends RefCounted
## The painted pages (recipe book, settings, menu, rotate page, milk choice, transition), the step
## icons, and the setting "Calm motion".

const SETTINGS := "user://test_pages_art_settings.json"
const MAIN := "res://scenes/main.tscn"

var _main: Main
var _counter: Counter


func _open(t: TestContext, window := Vector2i(1280, 720)) -> void:
	t.tree.root.size = window
	_main = (load(MAIN) as PackedScene).instantiate()
	_main.settings.path = SETTINGS
	t.tree.root.add_child(_main)
	_counter = _main.get_node("%Counter")
	await t.tree.process_frame


func _close(t: TestContext) -> void:
	t.tree.paused = false
	_main.free()
	Art.set_calm(t.tree, false)
	DirAccess.remove_absolute(SETTINGS)
	t.tree.root.size = Vector2i(1280, 720)


func _write(words: String) -> void:
	var file := FileAccess.open(SETTINGS, FileAccess.WRITE)
	file.store_string(words)
	file.close()


# --- The pictures ---


func test_each_page_has_a_backdrop(t: TestContext) -> void:
	for window: Vector2i in [Vector2i(1280, 720), Vector2i(844, 390), Vector2i(1024, 768)]:
		await _open(t, window)
		var flow := _counter.get_node("%DrinkFlow") as DrinkFlow
		flow.show()
		var book := _main.get_node("%RecipeBook") as Control
		for page: Control in [book, _main.get_node("%SettingsPanel"), _main.get_node("%PauseMenu"), flow.get_node("%Curtain"), flow.get_node("%MilkChoice")]:
			page.show()
			var where := "%s %s" % [page.name, window]
			var backdrop := page.find_child("Backdrop", true, false) as Control
			t.check(backdrop != null, where + " has a backdrop")
			if backdrop == null:
				continue
			t.check(backdrop.get_global_rect().encloses(page.get_global_rect()), where + ": it fills the page")
			t.equal(backdrop.get_index(), 0, where + ": it is behind the rest")
			t.equal(backdrop.mouse_filter, Control.MOUSE_FILTER_IGNORE, where + ": it takes no touches")
			t.equal(page.mouse_filter, Control.MOUSE_FILTER_STOP, where + ": but the page does")
			page.hide()
		await t.tree.process_frame
		t.check(book.find_child("Backdrop", true, false) == null, "a closed book has no picture in the memory")
		_close(t)


func test_the_pictures_exist(t: TestContext) -> void:
	for name: StringName in [&"book", &"wall", &"rotate", ProgressRow.pictures, RecipeBook.taste_pictures]:
		t.check(Art.picture(name) != null, "%s.webp" % name)
	for milk in Content.milks():
		t.check(Art.picture(MilkCard.picture_name(milk)) != null, "a picture for " + milk.name)
	t.equal(ProgressRow.NAMES.size(), 11, "one icon for each step")
	for drink in Content.drinks():
		for step in drink.steps:
			t.check(ProgressRow.icon_index(step) >= 0, "an icon for %s" % step)


## run_tests.gd fails on an engine error, so this only has to draw.
func test_missing_pictures_give_no_error(t: TestContext) -> void:
	var before := [ProgressRow.pictures, RecipeBook.taste_pictures, MilkCard.pictures]
	ProgressRow.pictures = &"no_such_picture"
	RecipeBook.taste_pictures = &"no_such_picture"
	MilkCard.pictures = "no_such_picture_"
	await _open(t)
	_counter.start()
	_main.open_book()
	var book := _main.get_node("%RecipeBook") as RecipeBook
	for i in book.page_count():
		await t.tree.process_frame
		(book.get_node("%NextPage") as Button).pressed.emit()
	t.check(book.visible, "the book works without its pictures")
	_main.close_page()
	var flow := _counter.get_node("%DrinkFlow") as DrinkFlow
	flow.show()
	(flow.get_node("%MilkChoice") as Control).show()
	var row := flow.get_node("%Icons") as ProgressRow
	(flow.get_node("%Curtain") as Control).show()
	row.show_steps(Content.drink("latte").steps, 3, true)
	await t.tree.process_frame
	await t.tree.process_frame
	ProgressRow.pictures = before[0]
	RecipeBook.taste_pictures = before[1]
	MilkCard.pictures = before[2]
	_close(t)


## In the transition: 48 units or larger, with a word that does not run into the next one.
func test_step_icons_are_large_and_have_words(t: TestContext) -> void:
	t.check(ProgressRow.ICON >= 48.0 and ProgressRow.ICON_NOW >= ProgressRow.ICON, "large icons")
	var longest := 0
	for drink in Content.drinks():
		longest = maxi(longest, drink.steps.size())
	t.check(longest * ProgressRow.ICON_GAP + 2.0 * ProgressRow.STRIP_PAD <= 1280.0, "all steps fit on the screen")
	var font := ThemeDB.get_project_theme().default_font
	for step: StringName in ProgressRow.NAMES:
		var place := font.get_multiline_string_size(ProgressRow.NAMES[step], HORIZONTAL_ALIGNMENT_CENTER, ProgressRow.ICON_GAP - 6.0, ProgressRow.WORD_SIZE)
		t.check(place.x <= ProgressRow.ICON_GAP - 6.0, "'%s' is %.0f wide" % [ProgressRow.NAMES[step], place.x])
		t.check(place.y <= 2.0 * font.get_height(ProgressRow.WORD_SIZE) + 1.0, "'%s' has two lines at most" % ProgressRow.NAMES[step])
	t.check(ProgressRow.WORD_SIZE >= 24, "the words can be read")


# --- Calm motion ---


func test_calm_motion_starts_as_the_browser_says(t: TestContext) -> void:
	DirAccess.remove_absolute(SETTINGS)
	t.check(not Settings.new().calm_motion, "off is the default")
	for wants: bool in [false, true]:
		for text: String in ["", "{", "[1]", "null", "{\"calm_motion\": 1}", "{\"calm_motion\": \"yes\"}", "{\"assist\": true}"]:
			_write(text)
			var settings := Settings.new(wants)
			settings.path = SETTINGS
			settings.load_file()
			t.equal(settings.calm_motion, wants, "the browser says %s, the file '%s'" % [wants, text])
		for chosen: bool in [false, true]:
			var settings := Settings.new(wants)
			settings.path = SETTINGS
			settings.calm_motion = chosen
			settings.save()
			var next := Settings.new(wants)
			next.path = SETTINGS
			next.load_file()
			t.equal(next.calm_motion, chosen, "the browser says %s, the player chose %s" % [wants, chosen])
	DirAccess.remove_absolute(SETTINGS)


## Who only changes another setting did not choose this one.
func test_another_setting_does_not_fix_calm_motion(t: TestContext) -> void:
	DirAccess.remove_absolute(SETTINGS)
	var settings := Settings.new(true)
	settings.path = SETTINGS
	settings.assist = true
	settings.save()
	var later := Settings.new(false)
	later.path = SETTINGS
	later.load_file()
	t.check(later.assist and not later.calm_motion, "it still follows the browser")
	DirAccess.remove_absolute(SETTINGS)


## The system can take its wish back. What the player chose stays, also when another setting changes.
func test_a_calm_choice_is_never_lost(t: TestContext) -> void:
	for chosen: bool in [true, false]:
		DirAccess.remove_absolute(SETTINGS)
		var first := Settings.new(not chosen)
		first.path = SETTINGS
		first.calm_motion = chosen
		first.save()
		var second := Settings.new(chosen)
		second.path = SETTINGS
		second.load_file()
		second.assist = true
		second.save()
		var third := Settings.new(not chosen)
		third.path = SETTINGS
		third.load_file()
		t.check(third.assist and third.calm_motion == chosen, "the player chose %s" % chosen)
	DirAccess.remove_absolute(SETTINGS)


func test_every_page_of_the_book_has_a_line_under_its_title(t: TestContext) -> void:
	await _open(t)
	var book := _main.get_node("%RecipeBook") as RecipeBook
	for page in book.page_count():
		book._show_page(page)
		var lines := 0
		for part in book._page.get_children():
			for link in part.get_signal_connection_list(&"draw"):
				lines += int((link["callable"] as Callable).get_method() == &"_draw_title_line")
		t.equal(lines, 1, "%s" % book._title.text)
	_close(t)


func test_calm_motion_stops_breath_and_dust(t: TestContext) -> void:
	await _open(t)
	var start := _main.get_node("%Start") as Button
	start.pressed.emit()
	var customer := _counter.get_node("%Customer") as Customer
	for i in 80:
		await t.tree.process_frame
	t.check(customer.lift() != 1.0, "the customer breathes")
	var dust := (_counter.get_node("%Shop") as ShopArt).get("_dust") as Control
	t.check(dust.visible, "there is dust")
	var steam := (_counter.get_node("%Cup") as CupPicture).get_child(-1) as ColorRect
	t.near(_speed(steam), 1.0, 0.001, "the steam rises")
	_main.open_settings()
	(_main.get_node("%SettingsPanel").get_node("%CalmMotion") as Button).button_pressed = true
	_main.close_page()
	await t.tree.process_frame
	t.check(_main.settings.calm_motion, "the button sets it")
	t.equal(customer.lift(), 1.0, "no breath")
	t.check(not dust.visible, "no dust")
	t.check(_speed(steam) > 0.0 and _speed(steam) <= 0.5, "slow steam in a cup that was already there: %.2f" % _speed(steam))
	var fresh := CupPicture.new()
	_main.add_child(fresh)
	t.near(_speed(fresh.get_child(-1) as ColorRect), _speed(steam), 0.001, "and in a new one")
	_close(t)


func _speed(steam: ColorRect) -> float:
	return (steam.material as ShaderMaterial).get_shader_parameter(&"speed")


func test_calm_motion_fades_the_customer_in(t: TestContext) -> void:
	_write("{\"calm_motion\": true}")
	await _open(t)
	(_main.get_node("%Start") as Button).pressed.emit()
	var customer := _counter.get_node("%Customer") as Customer
	var seen: Array[float] = []
	for i in 30:
		await t.tree.process_frame
		t.equal(customer.position.x, Counter.CUSTOMER_X.y, "the customer does not slide")
		seen.append(customer.modulate.a)
	t.check(seen[5] < seen[25] and seen[25] > 0.0, "but gets clear slowly")
	_close(t)


func test_calm_motion_keeps_the_station(t: TestContext) -> void:
	await _open(t)
	_counter.start()
	for i in 90:
		await t.tree.process_frame
	(_counter.get_node("%Action") as Button).pressed.emit()
	var flow := _counter.get_node("%DrinkFlow") as DrinkFlow
	for i in 90:
		await t.tree.process_frame
	var station := flow.station()
	_main.open_settings()
	var button := _main.get_node("%SettingsPanel").get_node("%CalmMotion") as Button
	button.button_pressed = true
	t.equal(button.text, "Calm motion: on", "the button says it")
	t.check(button.accessibility_name.begins_with("Calm motion."), "and has a name")
	_main.close_page()
	t.check(station != null and flow.station() == station, "the station goes on")
	_close(t)


## Two columns and two rows of buttons: the arrow keys must reach each one, and Tab too.
func test_every_setting_can_be_reached_by_keyboard(t: TestContext) -> void:
	await _open(t)
	_main.open_settings()
	await t.tree.process_frame
	var panel := _main.get_node("%SettingsPanel") as Control
	var buttons := panel.find_children("*", "BaseButton", true, false)
	t.equal(buttons.size(), 13, "4 settings, 2 x 4 volumes and Back")
	var first := t.tree.root.gui_get_focus_owner()
	var by_arrows: Array[Control] = [first]
	for from in by_arrows:
		for side: Side in [SIDE_LEFT, SIDE_TOP, SIDE_RIGHT, SIDE_BOTTOM]:
			var next := from.find_valid_focus_neighbor(side)
			if next != null and not next in by_arrows:
				by_arrows.append(next)
	var by_tab: Array[Control] = [first]
	while by_tab.size() <= buttons.size() and by_tab[-1].find_next_valid_focus() != first:
		by_tab.append(by_tab[-1].find_next_valid_focus())
	for button in buttons:
		t.check(button in by_arrows, "%s by the arrow keys" % button.name)
		t.check(button in by_tab, "%s by Tab" % button.name)
	_close(t)
