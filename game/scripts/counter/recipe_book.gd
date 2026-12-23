class_name RecipeBook
extends Control
## The recipe book: a page for each drink, then the beans, the milks and the taste words. No
## scrolling. The owner pauses the game while it is open. The notebook is baked
## (tools/paint/under_book.gdshader), and it is in the memory only while the book is open.

signal closed

const BEANS_ON_PAGE := 3
const MILKS_ON_PAGE := 2
const TEXT := 26
const SMALL := 24
const WIDE := 918.0
## The pictures of the taste words, 4 in a row, in the order of TasteWords.WORDS.
const TASTE_CELL := 160.0

static var taste_pictures := &"tastes"

## One for each page: {topic: StringName, title: String, build: Callable}.
var _pages: Array[Dictionary] = []
var _index := 0
var _backdrop: Control

@onready var _title: Label = %PageTitle
@onready var _number: Label = %PageNumber
@onready var _page: Control = %Page


func _ready() -> void:
	for drink in Content.drinks():
		_pages.append({"topic": StringName(drink.id), "title": drink.name, "build": _build_drink.bind(drink)})
	var beans := Content.beans()
	for from in range(0, beans.size(), BEANS_ON_PAGE):
		_pages.append({"topic": &"beans", "title": "Beans", "build": _build_beans.bind(beans.slice(from, from + BEANS_ON_PAGE))})
	var milks := Content.milks()
	for from in range(0, milks.size(), MILKS_ON_PAGE):
		_pages.append({"topic": &"milks", "title": "Milks", "build": _build_milks.bind(milks.slice(from, from + MILKS_ON_PAGE))})
	_pages.append({"topic": &"taste", "title": "Taste words", "build": _build_taste})
	(%Drinks as Button).pressed.connect(func() -> void: _show_page(0))
	(%Beans as Button).pressed.connect(open_at.bind(&"beans"))
	(%Milks as Button).pressed.connect(open_at.bind(&"milks"))
	(%Taste as Button).pressed.connect(open_at.bind(&"taste"))
	(%PreviousPage as Button).pressed.connect(func() -> void: _show_page(_index - 1))
	(%NextPage as Button).pressed.connect(func() -> void: _show_page(_index + 1))
	(%CloseBook as Button).pressed.connect(closed.emit)
	visibility_changed.connect(_update_backdrop)
	_update_backdrop()
	_show_page(0)


func _update_backdrop() -> void:
	if not is_visible_in_tree():
		if _backdrop != null:
			_backdrop.free()
		_backdrop = null
	elif _backdrop == null:
		_backdrop = Art.backdrop(self, &"book", Art.PAPER)


## The first page about a drink id, or beans, milks or taste.
func open_at(topic: StringName) -> void:
	_show_page(maxi(0, _pages.find_custom(func(page: Dictionary) -> bool: return page["topic"] == topic)))


func page_count() -> int:
	return _pages.size()


func _show_page(index: int) -> void:
	_index = posmod(index, _pages.size())
	if is_visible_in_tree():
		Sound.play(&"page")
	for old in _page.get_children():
		_page.remove_child(old)
		old.queue_free()
	_title.text = _pages[_index]["title"]
	_number.text = "Page %d of %d" % [_index + 1, _pages.size()]
	_paint(_draw_title_line)
	(_pages[_index]["build"] as Callable).call()


func _build_drink(drink: Drink) -> void:
	var facts := _facts(drink)
	_paint(func(on: CanvasItem) -> void:
		Art.light(on, Vector2(770, 150), Vector2(170, 170), 0.55)
		for i in drink.steps.size():
			ProgressRow.draw_icon(on, drink.steps[i], _step_at(i) + Vector2(27, 28), 61.0, Art.TERRA)
		Art.stroke(on, Vector2(4, 385), Vector2(WIDE - 12, 382), 2.6, Art.PAPER_SHADE)
		# A short recipe leaves room.
		if facts.size() < 3:
			BeanArt.draw_heap(on, Rect2(752, 490, 132, 99), "medium-dark"))
	_write(drink.description, Rect2(0, 0, 610, 108), TEXT)
	var picture := CupPicture.new()
	picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
	picture.position = Vector2(622, 14)
	picture.size = Vector2(290, 290)
	picture.show_recipe(drink)
	_page.add_child(picture)
	for i in drink.steps.size():
		_write("%d. %s" % [i + 1, ProgressRow.NAMES[drink.steps[i]]], Rect2(_step_at(i) + Vector2(62, 4), Vector2(236, 48)), SMALL)
	for i in facts.size():
		_write(facts[i], Rect2(0, 398 + i * 46, WIDE, 42), TEXT)


func _step_at(i: int) -> Vector2:
	return Vector2(304.0 * floori(i / 4.0), 122.0 + 65.0 * (i % 4))


func _facts(drink: Drink) -> Array[String]:
	var targets := drink.targets
	var facts: Array[String] = []
	if targets.has("water_g"):
		facts.append("Coffee: %d g. Water: %d g." % [targets["dose_g"], targets["water_g"]])
		facts.append("First a little water, and wait: the coffee blooms. Then pour in slow circles.")
	else:
		facts.append("Coffee: %d g. Espresso: %d g in %d to %d s." % [targets["dose_g"], targets["yield_g"], targets["seconds_min"], targets["seconds_max"]])
	if targets.has("scald_c"):
		facts.append("Milk: %d to %d °C. Over %d °C it loses its sweetness." % [targets["temp_min_c"], targets["temp_max_c"], targets["scald_c"]])
	if not drink.layers.is_empty():
		var layers := drink.layers.map(func(layer: StringName) -> String: return (BuildRules.LIQUIDS[layer]["title"] as String).to_lower())
		if &"ice" in drink.steps:
			layers.push_front("ice")
		facts.append("In the glass, from the bottom: %s." % ", ".join(layers))
	return facts


func _build_beans(beans: Array[Bean]) -> void:
	for i in beans.size():
		# The card of the bean station, as a picture.
		var card := BeanCard.new(beans[i])
		card.disabled = true
		card.focus_mode = Control.FOCUS_NONE
		card.mouse_filter = Control.MOUSE_FILTER_IGNORE
		card.position = Vector2(i * 309, 4)
		card.size = Vector2(300, 336)
		_page.add_child(card)
		_write(beans[i].description, Rect2(i * 309 + 6, 358, 290, 228), SMALL)


func _build_milks(milks: Array[Milk]) -> void:
	for i in milks.size():
		var milk := milks[i]
		var card := Rect2(i * 466, 4, 448, 300)
		var bottle := Art.picture(MilkCard.picture_name(milk))
		var area := Art.place(MilkCard.picture_name(milk))
		_paint(func(on: CanvasItem) -> void:
			Art.card_shadow(on, card)
			Art.card(on, card)
			MilkCard.draw_bottle(on, bottle, area, card.position + Vector2(92, 270)))
		var foam := "It makes the best foam." if milk.foam >= 1.0 else "It foams a little less, so add air a little longer."
		_write(milk.name, Rect2(card.position + Vector2(174, 22), Vector2(264, 46)), 32)
		_write("%s\n%s" % ["From cows." if milk.dairy else "From plants, without dairy.", foam], Rect2(card.position + Vector2(174, 78), Vector2(262, 204)), TEXT)
	var hot := Content.drink("latte").targets
	var steps: Array[String] = [
		"For hot drinks, first add air with the steam near the surface.",
		"Then go deeper, and roll the milk until it is silky.",
		"Stop at %d to %d °C. There the milk is sweetest." % [hot["temp_min_c"], hot["temp_max_c"]],
		"For iced drinks, the milk stays cold.",
	]
	for i in steps.size():
		_write(steps[i], Rect2(0, 340 + i * 48, WIDE, 42), TEXT)


func _build_taste() -> void:
	const ROW := 73.0
	var pictures := Art.picture(taste_pictures)
	_paint(func(on: CanvasItem) -> void:
		for i in TasteWords.WORDS.size():
			if pictures != null:
				@warning_ignore("integer_division")
				on.draw_texture_rect_region(pictures, Rect2(-6, i * ROW - 1.0, 70, 70), Rect2(Vector2(i % 4, i / 4) * TASTE_CELL, Vector2.ONE * TASTE_CELL))
			if i > 0:
				Art.stroke(on, Vector2(70, i * ROW - 1.5), Vector2(WIDE - 12, i * ROW - 2.0), 2.0, Art.PAPER_SHADE))
	var y := 0.0
	for note: StringName in TasteWords.WORDS:
		var words := TasteWords.WORDS[note]
		_write((words["name"] as String).left(1).to_upper() + (words["name"] as String).substr(1), Rect2(70, y, 124, 70), TEXT)
		_write(words["cause"] as String, Rect2(202, y, 336, 70), SMALL)
		_write(words["cure"] as String, Rect2(554, y, 364, 70), SMALL)
		y += ROW


## Adds a layer that takes no touches. It is not `Shapes`: words, cards and pictures stay without bristles.
func _paint(draw_it: Callable) -> void:
	Art.layer(_page, draw_it, false)


## One touch of the brush under the title.
func _draw_title_line(on: CanvasItem) -> void:
	var wide := _title.get_theme_font(&"font").get_string_size(_title.text, HORIZONTAL_ALIGNMENT_LEFT, -1, _title.get_theme_font_size(&"font_size")).x
	Art.stroke(on, Vector2(6, -14), Vector2(4 + wide, -17), 5.0, Art.TERRA)


func _write(words: String, place: Rect2, font_size: int) -> void:
	var label := Label.new()
	label.text = words
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.add_theme_font_size_override(&"font_size", font_size)
	label.add_theme_constant_override(&"line_spacing", 0)
	label.position = place.position
	label.size = place.size
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER if place.size.y < 80.0 else VERTICAL_ALIGNMENT_TOP
	_page.add_child(label)
