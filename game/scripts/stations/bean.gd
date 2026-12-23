class_name BeanStation
extends Station
## Choose the bean: the player compares the customer's words with the bean cards, selects a
## card and confirms. Then the customer smells the beans and reacts to each clue, so that a wrong
## bean teaches something. (Nobody can taste it yet: the coffee is not made.) "Continue" finishes.
##
## Params besides the common ones:
## - clues: Array[Dictionary], up to 3, in the format of BeanClues. The text is shown as given.
## - wanted: StringName, a bean id, the only perfect answer. When no clue has a tag, the order
##   also names this bean, because the player could not know it.
## - beans: Array[Bean], the shelf, at least one (default: all beans).
## - look: int, the look of the customer (Customer.set_look), default 0.
## The seed sets the order of the cards.

## At this width a card holds every fact without small text, so more beans need pages.
const CARDS_PER_PAGE := 3
## The bowl at the nose of the customer, and how far it comes up.
const BOWL_SHARE := 0.62
const BOWL_LIFT := 62.0

const SMELL_SECONDS := 0.9
## More lines would push the heading, and then "Continue", off the screen.
const REACTION_LINES := 4

var _beans: Array[Bean] = []
var _clues: Array[Dictionary] = []
## Empty = no named bean.
var _wanted := ""
var _selected: Bean
var _page := 0
var _smelling := false
## Seconds since the customer got the beans.
var _smelled := 0.0
## The smell of the beans, over their bowl.
var _aroma: ColorRect

@onready var _instruction: Label = %Instruction
@onready var _words: Label = %Words
@onready var _customer: Customer = %Guest
@onready var _scoop: Control = %Scoop
@onready var _cards: HBoxContainer = %Cards
@onready var _previous: Button = %Previous
@onready var _next: Button = %Next
@onready var _bottom: HBoxContainer = %Bottom
@onready var _note: PanelContainer = %Note
@onready var _about: Label = %About
@onready var _confirm: Button = %Confirm


func _ready() -> void:
	Art.backdrop(self, StringName(BeanArt.pictures + "bean"))
	_aroma = Art.live(_scoop, Rect2(70, 64, 90, 64), preload("res://shaders/steam.gdshader"))
	# The paper of the theme, with less space around the text.
	var paper := get_theme_stylebox(&"panel", &"PanelContainer").duplicate() as StyleBox
	paper.content_margin_top = 12.0
	paper.content_margin_bottom = 12.0
	%Bubble.add_theme_stylebox_override(&"panel", paper)
	_note.add_theme_stylebox_override(&"panel", paper)
	_bottom.draw.connect(func() -> void:
		if _note.visible:
			Art.card_shadow(_bottom, _note.get_rect()))
	_scoop.draw.connect(_draw_scoop)
	_previous.pressed.connect(func() -> void: _show_page(_page - 1))
	_next.pressed.connect(func() -> void: _show_page(_page + 1))
	_confirm.pressed.connect(_on_confirm_pressed)


func _station_begin(params: Dictionary) -> void:
	var drink: Drink = params.get("drink", Content.drink("latte"))
	_beans.assign(params.get("beans", Content.beans()) as Array)
	_clues.assign(params.get("clues", []) as Array)
	_wanted = params.get("wanted", "")
	if _wanted != "" and not _beans.any(func(bean: Bean) -> bool: return bean.id == _wanted):
		push_error("BeanStation: the wanted bean '%s' is not on the shelf" % _wanted)
		_wanted = ""
	var rng := RandomNumberGenerator.new()
	rng.seed = params.get("seed", 0) as int
	_beans.assign(OrderMaker.shuffled(_beans, rng))
	for tag in BeanClues.unknown_tags(_clues, _beans):
		push_error("BeanStation: no bean on the shelf has the tag '%s'" % tag)
	if assist:
		_beans = [_best_bean()]
	_selected = null
	_smelling = false
	_smelled = 0.0
	_customer.set_look(params.get("look", 0) as int)
	_show_customer()
	_confirm.text = "Use this bean"
	_confirm.disabled = false
	_words.text = _order_text(drink)
	_about.text = "Select a card to read about the bean. You can still change it."
	_note.visible = not assist
	_confirm.visible = not assist
	_bottom.queue_redraw()
	_fill_shelf()
	_show_page(0)
	if not assist:
		# Without the ring: on a phone it would look like a selected card.
		(_cards.get_child(0) as BeanCard).grab_focus(true)


func _station_advance(delta: float) -> void:
	for card: BeanCard in _cards.get_children():
		card.advance(delta)
	if _smelling and _smelled < SMELL_SECONDS:
		_smelled += delta
		_show_customer()
		if _smelled >= SMELL_SECONDS:
			_instruction.text = "What the customer says:"
			_words.text = _reaction(true)
			if _words.get_line_count() > REACTION_LINES:
				_words.text = _reaction(false)
			_confirm.disabled = false


func _assist_values() -> Dictionary:
	return {"bean_id": _beans[0].id}


## One line for each clue with tags: the clue, so that the player can compare, and the answer.
## Long clues have no room, and then the answers stand alone.
func _reaction(with_clues: bool) -> String:
	var clues := _clues.filter(BeanClues.has_tags)
	var lines: Array[String] = []
	for i in clues.size():
		var answer := BeanClues.answer(clues[i], i, _selected, _beans)
		lines.append("\"%s\"  %s" % [clues[i]["text"], answer] if with_clues else answer)
	if _wanted == "" or _selected.id == _wanted:
		return "\n".join(lines) if not lines.is_empty() else "Mmm, these beans smell just right!"
	if lines.is_empty():
		return "These smell nice, but I asked for %s." % _wanted_name()
	if clues.all(func(clue: Dictionary) -> bool: return BeanClues.fits(clue, _selected)):
		lines.append("So close! I was thinking of %s." % _wanted_name())
	return "\n".join(lines)


func _wanted_name() -> String:
	return BeanClues.bean_words(_beans[_beans.find_custom(func(bean: Bean) -> bool: return bean.id == _wanted)])


func _best_bean() -> Bean:
	var best := _beans[0]
	for bean in _beans:
		if BeanClues.quality(bean, _clues, _wanted) > BeanClues.quality(best, _clues, _wanted) or bean.id == _wanted:
			best = bean
	return best


func _order_text(drink: Drink) -> String:
	var lines := _clues.map(func(clue: Dictionary) -> String: return clue["text"])
	if not lines.is_empty() and (_wanted == "" or _clues.any(BeanClues.has_tags)):
		return "\n".join(lines)
	var drink_name := OrderMaker.drink_words(drink)
	if _wanted != "":
		lines.append("One %s, please. I would like %s." % [drink_name, _wanted_name()])
		return "\n".join(lines)
	return "One %s, please. Surprise me: I like every bean." % drink_name


func _fill_shelf() -> void:
	for old in _cards.get_children():
		_cards.remove_child(old)
		old.queue_free()
	var group := ButtonGroup.new()
	for bean in _beans:
		var card := BeanCard.new(bean)
		card.button_group = group
		card.pressed.connect(_on_card_pressed.bind(card))
		# With Assist, the one card that is left is only a picture of the choice.
		card.disabled = assist
		if assist:
			card.focus_mode = Control.FOCUS_NONE
			card.size_flags_horizontal = Control.SIZE_SHRINK_CENTER | Control.SIZE_EXPAND
			card.custom_minimum_size.x = 400.0
		_cards.add_child(card)


func _show_page(page: int) -> void:
	var pages := ceili(_beans.size() / float(CARDS_PER_PAGE))
	_page = posmod(page, pages)
	for i in _cards.get_child_count():
		(_cards.get_child(i) as BeanCard).visible = floori(i / float(CARDS_PER_PAGE)) == _page
	_previous.visible = pages > 1
	_next.visible = pages > 1
	# The wide main button is nearer to the middle card than the next card, so an arrow key needs help.
	var row: Array[Button] = []
	row.assign([_previous] + _cards.get_children() + [_next])
	row = row.filter(func(button: Button) -> bool: return button.visible)
	for i in row.size() - 1:
		row[i].focus_neighbor_right = row[i].get_path_to(row[i + 1])
		row[i + 1].focus_neighbor_left = row[i + 1].get_path_to(row[i])
	if _smelling:
		return
	_instruction.text = "Which bean fits the customer's words?"
	if pages > 1:
		_instruction.text += "  Page %d of %d" % [_page + 1, pages]


func _on_card_pressed(card: BeanCard) -> void:
	if not is_running():
		return
	if not card.has_focus():
		card.grab_focus(true)
	var bean := card.bean
	_selected = bean
	_about.text = "%s: %s" % [bean.name, bean.description]
	feedback.emit(&"card_select")


func _on_confirm_pressed() -> void:
	if _selected == null:
		_about.text = "Select a card first, then use the bean."
		return
	if _smelling:
		_finish(BeanClues.quality(_selected, _clues, _wanted), {"bean_id": _selected.id})
		return
	_smelling = true
	_show_customer()
	_instruction.text = "The customer smells the beans ..."
	_confirm.text = "Continue"
	# Until the reaction shows, so that a double tap cannot skip it.
	_confirm.disabled = true
	if not _confirm.has_focus():
		_confirm.grab_focus(true)
	for card: BeanCard in _cards.get_children():
		card.disabled = true
	feedback.emit(&"customer_smell")


## The face: a smile until the smell shows a bean that misses more than half of the wish.
func is_customer_happy() -> bool:
	return not _smelling or _smelled < SMELL_SECONDS or BeanClues.quality(_selected, _clues, _wanted) >= 0.5


func _show_customer() -> void:
	if not _smelling:
		_customer.mood = Customer.Mood.WAITING
	elif _smelled < SMELL_SECONDS:
		_customer.mood = Customer.Mood.PLEASED
	else:
		_customer.mood = Customer.Mood.HAPPY if is_customer_happy() else Customer.Mood.WAITING
	_scoop.queue_redraw()


## A small bowl with the beans goes up to the nose and down again.
func _draw_scoop() -> void:
	var is_up := _smelling and _smelled < SMELL_SECONDS
	_aroma.visible = is_up
	if not is_up:
		return
	var lift := sin(PI * _smelled / SMELL_SECONDS)
	var rim := Vector2(_scoop.size.x / 2.0, _scoop.size.y + 8.0 - BOWL_LIFT * lift)
	Art.set_value(_aroma, &"amount", 0.5 * lift)
	BeanArt.draw_bowl(_scoop, rim, false, BOWL_SHARE)
	for i in 7:
		var place := Vector2((i - 1.0) * 13.0 - 6.5, -8.0) if i < 3 else Vector2((i - 4.5) * 15.0, 0.0)
		BeanArt.draw_bean(_scoop, rim + place, 0.5 + i * 1.3, 9.5, _selected.roast)
	BeanArt.draw_bowl(_scoop, rim, true, BOWL_SHARE)
