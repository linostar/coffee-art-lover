class_name Counter
extends Control
## The loop of the shop: a customer comes and orders, the player makes the drink (DrinkFlow) and
## serves it, the customer reacts, and the next one comes.
##
## One button does all: "Make it", "Serve", "Next customer". It stays in one place and it is
## disabled while something moves, so a double tap cannot skip a part, and a finger that was down
## before cannot press it.
## The owner opens the recipe book and the menu (`book_pressed`, `menu_pressed`) and pauses the
## tree, which stops everything here. No money, days or saved progress yet (phase 4).
## The [Counter] lines are for tools/e2e_web.mjs.

signal book_pressed
signal menu_pressed

enum State { CLOSED, ARRIVING, ORDER, MAKING, READY, TASTING, RESULT }

const ARRIVE_SECONDS := 0.7
const TASTE_SECONDS := 1.0
## From the cup on its saucer to the sip, and from star to star.
const SIP_AFTER := 0.45
const STAR_GAP := 0.28
## The station seeds are tested in this range.
const STATION_SEEDS := 51
## From where the customer comes, and where the cup stands before and after it is served.
const CUSTOMER_X := Vector2(-160, 170)
const CUP_ON_COUNTER := Rect2(500, 330, 240, 240)
## The row of the card is a little lower than the cup, because its steam has no ground.
const CUP_IN_RESULT := Rect2(566, 92, 252, 252)
## Nothing to improve: the cup takes the place of the advice too.
const CUP_OF_THREE_STARS := Rect2(562, 116, 336, 336)

const GREETINGS: Array[String] = ["Good morning!", "Hello!", "It smells so good in here.", "Hi there!", "What a cosy place."]
const SMELLS: Array[String] = ["Oh, that smells wonderful.", "Is that for me? Lovely.", "I can't wait to try it."]
## Only wrong data can cause it: the shop does not know the drink.
const SORRY := "Oh, you do not have that today? Sorry, my mistake. I will come back soon!"
## For 1, 2 and 3 stars.
const KIND: Array[Array] = [
	["Thank you! A warm cup is just what I needed.", "Thank you for making it. I like it here.", "It has character. See you tomorrow!"],
	["That is a good cup. Thank you!", "Mmm, nice. You made my morning.", "I could get used to this. Thank you!"],
	["This is perfect. I will tell all my friends!", "Wow. This is the best cup of my week!", "I want to stay here all day. Wonderful!"],
]

## A good cup with a mistake in the order: the reason for the third star, and what to do.
const ORDER_ADVICE: Dictionary[StringName, String] = {
	&"wrong_drink": "It was not the drink on the order.",
	&"wrong_bean": "The bean did not fit the wish. Compare the words with the cards again.",
	&"wrong_milk": "It was the other milk. The order shows again when you choose it.",
	&"wrong_art": "The order was a %s. Its guide helps, and a new pour is free.",
}
## After clues that the bean does not fit: the hope, and what is in the cup ("this", "this heart").
const HOPED: Array[String] = [
	"I was hoping for %s, but I like %s too. Thank you!",
	"I was hoping for %s, but %s is a nice surprise. Thank you!",
	"I was hoping for %s, but I am glad that I tried %s. Thank you!",
]
## The most for a cup that is not what the customer ordered.
const WRONG_ORDER_STARS := 2

## The orders and the puzzles come from it. The owner sets it before start().
var shop_seed := 0
var state := State.CLOSED

## The customers so far: the number of the next one.
var _number := 0
var _order: Order
var _cup: Cup
## Seconds until something ends (ARRIVING, TASTING).
var _wait := 0.0
## The sounds of the stars, one after the other.
var _star_sounds: Tween

@onready var _shop: ShopArt = %Shop
@onready var _front: Control = %Front
@onready var _customer: Customer = %Customer
@onready var _bubble: Control = %Bubble
@onready var _words: Label = %Words
@onready var _result: Control = %Result
@onready var _cup_space: Control = %CupSpace
@onready var _drink_name: Label = %DrinkName
@onready var _stars: StarRow = %Stars
@onready var _notes: Label = %Notes
@onready var _advice: Label = %Advice
@onready var _reaction: Label = %Reaction
@onready var _picture: CupPicture = %Cup
@onready var _action: Button = %Action
@onready var _flow: DrinkFlow = %DrinkFlow
@onready var _hud: Control = %Hud


func _ready() -> void:
	_action.pressed.connect(_on_action)
	_flow.finished.connect(_on_drink_finished)
	_flow.finishing.connect(_shop.show)
	(%MenuButton as Button).pressed.connect(menu_pressed.emit)
	(%BookButton as Button).pressed.connect(book_pressed.emit)
	for line: Control in [%AdviceLine, %ReactionLine]:
		line.draw.connect(func() -> void: Art.stroke(line, Vector2(8, 5), Vector2(line.size.x - 14, 3), 3.0, Art.PAPER_SHADE))
	_cup_space.draw.connect(func() -> void: Art.light(_cup_space, _cup_space.size / 2.0, _cup_space.size * 0.58, 0.6))
	Art.warm_up(self)
	resized.connect(_place_hud)
	_place_hud()
	_front.hide()
	_hud.hide()


## Opens the shop: the first customer comes in.
func start() -> void:
	_front.show()
	_hud.show()
	_flow.stop()
	_next_customer()


## The order of the customer at the counter.
func order() -> Order:
	return _order


func is_making() -> bool:
	return state == State.MAKING


## Back to the counter without a result. The customer waits, and the order is the same.
func leave_drink() -> void:
	_flow.stop()
	_show_order()


## The page of the recipe book that helps now.
func topic() -> StringName:
	if is_making() and _flow.current_step() == &"bean":
		return &"beans"
	if is_making() and _flow.is_choosing_milk():
		return &"milks"
	return StringName(_order.drink_id)


## What the customer says after the first sip. Each mistake gets a friendly word. After clues, the
## customer speaks about the clues, because the order never named the bean.
static func reaction(wish: Order, cup: Cup, stars: int, number: int) -> String:
	var missed: Array[String] = []
	var hope := ""
	for mistake: StringName in Order.check(wish, cup)["mistakes"]:
		match mistake:
			&"wrong_drink":
				missed.append(OrderMaker.a_drink(Content.drink(wish.drink_id)))
			&"wrong_bean" when not wish.clues.is_empty():
				hope = _hope(wish, cup)
			&"wrong_bean":
				missed.append(BeanStation.bean_words(Content.bean(wish.bean_id)))
			&"wrong_milk":
				missed.append(Content.milk(wish.milk_id).name.to_lower())
			&"wrong_art":
				missed.append("a %s" % wish.art)
	if missed.is_empty() and hope == "":
		var lines := KIND[clampi(stars, 1, KIND.size()) - 1]
		return lines[number % lines.size()]
	var pour := cup.result(&"latte_art")
	var pattern: String = pour.values["pattern"] if pour != null else ""
	var this := "this %s" % pattern if wish.art not in ["", pattern] and pattern != "" else "this"
	if missed.is_empty():
		return HOPED[number % HOPED.size()] % [hope, this]
	var asked := missed[0] if missed.size() == 1 else "%s and %s" % [", ".join(missed.slice(0, -1)), missed[-1]]
	if hope == "":
		return "I asked for %s, but I like %s too. Thank you!" % [asked, this]
	return "I asked for %s, and hoped for %s. But I like %s too!" % [asked, hope, this]


## The first clue that the bean in the cup does not fit.
static func _hope(wish: Order, cup: Cup) -> String:
	var bean := Content.bean(cup.bean_id)
	for clue in wish.clues:
		if not BeanStation.fits(clue, bean):
			return BeanStation.hope_words(clue, bean, Content.beans())
	return "another bean"


func _process(delta: float) -> void:
	if _wait <= 0.0:
		return
	_wait -= minf(delta, DrinkFlow.FRAME_MAX)
	if state == State.ARRIVING:
		var part := smoothstep(0.0, 1.0, 1.0 - _wait / ARRIVE_SECONDS)
		_customer.position.x = CUSTOMER_X.y if Art.is_calm else lerpf(CUSTOMER_X.x, CUSTOMER_X.y, part)
		_customer.modulate.a = part
	if _wait > 0.0:
		return
	if state == State.ARRIVING:
		_show_order()
	else:
		_show_result()


func _on_action() -> void:
	match state:
		State.ORDER:
			if not _flow.start(_order, posmod(hash([shop_seed, _number]), STATION_SEEDS)):
				state = State.RESULT
				_words.text = SORRY
				_set_action("Next customer", true)
				return
			state = State.MAKING
			Sound.music(&"making")
			_front.hide()
			_shop.hide()
		State.READY:
			state = State.TASTING
			_wait = TASTE_SECONDS
			_customer.serve(_cup.drink_id)
			_customer.mood = Customer.Mood.DRINKING
			_bubble.hide()
			_picture.hide()
			Sound.play(&"cup_down")
			create_tween().tween_callback(Sound.play.bind(&"sip")).set_delay(SIP_AFTER)
			_set_action("Next customer", false)
		State.RESULT:
			_next_customer()


func _next_customer() -> void:
	_order = OrderMaker.make(_number, shop_seed, Content.drinks(), Content.beans(), Content.milks())
	_order.look = shop_seed % 100 + _number
	_customer.set_look(_order.look)
	_customer.mood = Customer.Mood.WAITING
	_customer.modulate.a = 0.0
	_words.text = "%s\n%s" % [GREETINGS[_number % GREETINGS.size()], _order.text]
	_number += 1
	if _star_sounds != null:
		_star_sounds.kill()
	Sound.play(&"door_bell")
	_bubble.hide()
	_result.hide()
	_picture.hide()
	state = State.ARRIVING
	_wait = ARRIVE_SECONDS
	_set_action("Make it", false)


func _show_order() -> void:
	state = State.ORDER
	_wait = 0.0
	Sound.music(&"counter")
	_shop.show()
	_front.show()
	_bubble.show()
	_set_action("Make it", true)
	print("[Counter] order %s: %s" % [_order.drink_id, _order.text])


func _on_drink_finished(cup: Cup) -> void:
	_cup = cup
	state = State.READY
	Sound.music(&"counter")
	Sound.play(&"cup_down")
	_shop.show()
	_front.show()
	_words.text = SMELLS[_number % SMELLS.size()]
	_place_picture(CUP_ON_COUNTER)
	_picture.show_cup(cup)
	_set_action("Serve", true)
	print("[Counter] ready to serve")


func _show_result() -> void:
	state = State.RESULT
	var taste := Taste.score(_cup)
	var advice := CupAdvice.of(_cup, _order.art)
	var words: String = "%s\n%s" % [advice["cause"], advice["action"]] if not advice.is_empty() else ""
	var mistakes: Array[StringName] = Order.check(_order, _cup)["mistakes"]
	var stars := taste.stars
	if not mistakes.is_empty():
		stars = mini(stars, WRONG_ORDER_STARS)
		if words == "":
			words = ORDER_ADVICE[mistakes[0]].replace("%s", _order.art)
	var is_good := stars > 1 and (taste.notes.is_empty() or &"balanced" in taste.notes)
	_customer.mood = Customer.Mood.HAPPY if stars == 3 else Customer.Mood.PLEASED if is_good else Customer.Mood.WAITING
	_drink_name.text = Content.drink(_cup.drink_id).name
	_stars.show_stars(stars)
	_star_sounds = create_tween()
	for star in stars:
		_star_sounds.tween_callback(Sound.play.bind(StringName("star_%d" % (star + 1)))).set_delay(STAR_GAP if star > 0 else 0.0)
	_notes.text = TasteWords.line(taste.notes)
	_advice.text = words
	_advice.visible = _advice.text != ""
	(%AdviceLine as Control).visible = _advice.visible
	_reaction.text = "\"%s\"" % reaction(_order, _cup, stars, _number)
	var place := CUP_IN_RESULT if _advice.visible else CUP_OF_THREE_STARS
	_cup_space.custom_minimum_size = place.size - Vector2(0, 22)
	_result.show()
	_place_picture(place)
	_set_action("Next customer", true)
	print("[Counter] result %s, %d stars, complete %s, matches %s, notes: %s" % [
		_cup.drink_id, stars, _cup.is_complete(), mistakes.is_empty(), ", ".join(taste.notes)])


func _set_action(caption: String, is_ready: bool) -> void:
	_action.text = caption
	_action.accessibility_name = caption
	_action.disabled = not is_ready
	if is_ready:
		_action.grab_focus()


func _place_picture(place: Rect2) -> void:
	_picture.position = place.position
	_picture.size = place.size
	_picture.show()


## In the corners. A wide phone has room beside the stations, and there the buttons stay away from
## the round corners of the screen.
func _place_hud() -> void:
	var side := clampf((size.x - 1280.0) / 2.0 - 80.0, 0.0, 48.0)
	_hud.offset_left = side
	_hud.offset_right = -side
	var header: Control = _flow.get_node("%Header")
	header.offset_left = side + 92.0
	header.offset_right = -side - 92.0
