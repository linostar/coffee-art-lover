class_name BeanStation
extends Station
## Choose the bean: the player compares the customer's words with the bean cards, selects a
## card and confirms. Then the customer smells the beans and reacts to each clue, so that a wrong
## bean teaches something. (Nobody can taste it yet: the coffee is not made.) "Continue" finishes.
##
## Params besides the common ones:
## - clues: Array[Dictionary], up to 3, each {text: String, likes: Array[String],
##   avoids: Array[String]}; likes and avoids are optional. The text is shown as given. The tags
##   are facts from the cards: a flavour note, a roast, a process, an origin, or TOP_GRADE.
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

const TOP_GRADE := "top grade"
const SMELL_SECONDS := 0.9
## More lines would push the heading, and then "Continue", off the screen.
const REACTION_LINES := 4
## The most for a bean that is not the wanted one.
const OTHER_BEAN_MAX := 0.75

## What the customer says about a tag. Clue number 1, 2 and 3 use a different line, because the
## same words three times sound like a machine.
const NOTE_FOUND: Array[String] = ["Mmm, lovely %s!", "Yes, I can smell the %s!", "%s, wonderful!"]
const NOTE_MISSED: Array[String] = ["I can't smell any %s.", "I would have liked some %s.", "I had %s in mind."]
const FACT_FOUND: Array[String] = ["%s, just right!", "%s, my favourite!", "%s, what a treat!"]
const FACT_MISSED: Array[String] = ["I was hoping for %s.", "I would have liked %s.", "I had %s in mind."]
const NOT_AVOIDED: Array[String] = ["%s? That is not for me.", "%s? I wanted to avoid that.", "%s? Not my favourite."]
const AVOIDED: Array[String] = ["No %s, just as I asked.", "No %s. You listened!", "No %s, perfect!"]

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
	_shuffle(params.get("seed", 0) as int)
	for tag in unknown_tags(_clues, _beans):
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


## A clue fits when the bean has one of the liked tags, or none is given, and no avoided tag.
static func fits(clue: Dictionary, bean: Bean) -> bool:
	return (_likes(clue).is_empty() or _first_match(_likes(clue), bean) != "") and _first_match(_avoids(clue), bean) == ""


static func _likes(clue: Dictionary) -> Array:
	return clue.get("likes", [])


static func _avoids(clue: Dictionary) -> Array:
	return clue.get("avoids", [])


## The first of `tags` that the bean has, or "".
static func _first_match(tags: Array, bean: Bean) -> String:
	for tag: String in tags:
		if tag in _facts(bean):
			return tag
	return ""


static func _facts(bean: Bean) -> Array[String]:
	var facts: Array[String] = [bean.origin, bean.process, bean.roast]
	if bean.grade == 3:
		facts.append(TOP_GRADE)
	return facts + bean.notes


## The tags that no bean on the shelf has: a mistake in the order, because nothing could fit.
static func unknown_tags(clues: Array[Dictionary], shelf: Array[Bean]) -> Array[String]:
	var unknown: Array[String] = []
	for clue in clues:
		for tag: String in _likes(clue) + _avoids(clue):
			if not shelf.any(func(bean: Bean) -> bool: return tag in _facts(bean)):
				unknown.append(tag)
	return unknown


static func _has_tags(clue: Dictionary) -> bool:
	return not (_likes(clue) + _avoids(clue)).is_empty()


## No wish: any bean is 1.0. The wanted bean is 1.0, and another bean gets its share of the
## clues with tags, but not more than OTHER_BEAN_MAX.
func _quality(bean: Bean) -> float:
	if bean.id == _wanted:
		return 1.0
	var clues := _clues if _wanted == "" else _clues.filter(_has_tags)
	if clues.is_empty():
		return 1.0 if _wanted == "" else 0.0
	var share := clues.filter(func(clue: Dictionary) -> bool: return fits(clue, bean)).size() / float(clues.size())
	return share if _wanted == "" else minf(share, OTHER_BEAN_MAX)


## One line for each clue with tags: the clue, so that the player can compare, and the answer.
## Long clues have no room, and then the answers stand alone.
func _reaction(with_clues: bool) -> String:
	var clues := _clues.filter(_has_tags)
	var lines: Array[String] = []
	for i in clues.size():
		var answer := _answer(clues[i], i)
		lines.append("\"%s\"  %s" % [clues[i]["text"], answer] if with_clues else answer)
	if _wanted == "" or _selected.id == _wanted:
		return "\n".join(lines) if not lines.is_empty() else "Mmm, these beans smell just right!"
	if lines.is_empty():
		return "These smell nice, but I asked for %s." % _wanted_name()
	if clues.all(func(clue: Dictionary) -> bool: return fits(clue, _selected)):
		lines.append("So close! I was thinking of %s." % _wanted_name())
	return "\n".join(lines)


## The answer to a clue, from the first tag that decides.
func _answer(clue: Dictionary, index: int) -> String:
	var tag := _first_match(_avoids(clue), _selected)
	var templates := NOT_AVOIDED
	if tag == "":
		tag = _first_match(_likes(clue), _selected)
		templates = NOTE_FOUND if _is_note(tag, _beans) else FACT_FOUND
	if tag == "" and not _likes(clue).is_empty():
		tag = _likes(clue)[0]
		templates = NOTE_MISSED if _is_note(tag, _beans) else FACT_MISSED
	if tag == "":
		tag = _avoids(clue)[0]
		templates = AVOIDED
	var words := _phrase(tag, _beans)
	if templates == AVOIDED:
		words = words.trim_prefix("a ")
	return _sentence(templates[index % templates.size()] % words)


func _wanted_name() -> String:
	return bean_words(_beans[_beans.find_custom(func(bean: Bean) -> bool: return bean.id == _wanted)])


## The name of a bean in a sentence.
static func bean_words(bean: Bean) -> String:
	if bean.name == bean.origin:
		return "the beans from %s" % bean.origin
	return "the %s" % (bean.name.to_lower() if bean.process == "blend" else bean.name)


## What a customer with this clue hoped for, when `bean` does not fit it. It names no bean.
static func hope_words(clue: Dictionary, bean: Bean, shelf: Array[Bean]) -> String:
	var avoided := _first_match(_avoids(clue), bean)
	if avoided != "":
		return "something %s %s" % ["without" if _is_note(avoided, shelf) else "other than", _phrase(avoided, shelf)]
	var liked: String = _likes(clue)[0]
	return ("something with %s" if _is_note(liked, shelf) else "%s") % _phrase(liked, shelf)


static func _is_note(tag: String, shelf: Array[Bean]) -> bool:
	return shelf.any(func(bean: Bean) -> bool: return tag in bean.notes)


## A tag in the words of the customer.
static func _phrase(tag: String, shelf: Array[Bean]) -> String:
	if _is_note(tag, shelf):
		return tag + " notes"
	match tag:
		TOP_GRADE:
			return "top grade beans"
		"blend":
			return "a blend"
		"Several countries":
			return "a mix from several countries"
	for bean in shelf:
		if tag == bean.roast:
			return "a %s roast" % tag
		if tag == bean.origin:
			return "coffee from " + tag
	return tag + " beans"


func _sentence(words: String) -> String:
	return words.left(1).to_upper() + words.substr(1)


func _best_bean() -> Bean:
	var best := _beans[0]
	for bean in _beans:
		if _quality(bean) > _quality(best) or bean.id == _wanted:
			best = bean
	return best


func _shuffle(puzzle_seed: int) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = puzzle_seed
	for i in range(_beans.size() - 1, 0, -1):
		var other := rng.randi_range(0, i)
		var bean := _beans[i]
		_beans[i] = _beans[other]
		_beans[other] = bean


func _order_text(drink: Drink) -> String:
	var lines := _clues.map(func(clue: Dictionary) -> String: return clue["text"])
	if not lines.is_empty() and (_wanted == "" or _clues.any(_has_tags)):
		return "\n".join(lines)
	# "V60" keeps its capital letter.
	var drink_name := drink.name if drink.name == drink.name.to_upper() else drink.name.to_lower()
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
		_finish(_quality(_selected), {"bean_id": _selected.id})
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
	return not _smelling or _smelled < SMELL_SECONDS or _quality(_selected) >= 0.5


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
