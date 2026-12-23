class_name OrderMaker
extends RefCounted
## Makes the orders of the customers from a seed. The same number and seed give the same order.
##
## The first EXACT_ORDERS orders name all that they want. Later, most customers describe the bean
## with clues (BeanClues has the format), and exactly one bean of the shop fits all of them.
## The first round has the drinks in list order, which starts with the simple ones. Each later
## round has every drink once, in a new order.

const EXACT_ORDERS := 3
const CLUE_CHANCE := 0.75
## So often, no clue alone decides: the player must put two together.
const PUZZLE_CHANCE := 0.75
const BEAN_CHANCE := 0.5
const ART_CHANCE := 0.7
## One more for each round, easy ones first.
const ARTS: Array[String] = ["heart", "tulip", "rosetta"]


## `drinks`, `beans` and `milks` are what the shop has. Null, with an error, if that is not
## enough for any drink.
##
## ponytail: the clues avoid those of the last customer with clues, so all earlier orders are made
## again (see the test for the time). If a game gets thousands of customers, the owner must keep
## the last clues.
static func make(number: int, shop_seed: int, drinks: Array[Drink], beans: Array[Bean], milks: Array[Milk]) -> Order:
	var heard: Array[Dictionary] = []
	for earlier in range(EXACT_ORDERS, number):
		var order := _make(earlier, shop_seed, drinks, beans, milks, heard)
		if order != null and not order.clues.is_empty():
			heard = order.clues
	return _make(number, shop_seed, drinks, beans, milks, heard)


static func _make(number: int, shop_seed: int, drinks: Array[Drink], beans: Array[Bean], milks: Array[Milk], heard: Array[Dictionary]) -> Order:
	var possible := drinks.filter(func(one: Drink) -> bool: return not milks.is_empty() or not one.uses_milk)
	if possible.is_empty() or beans.is_empty():
		push_error("OrderMaker: the shop has nothing for a drink")
		return null
	var round_number := floori(number / float(possible.size()))
	var drink: Drink = _round(possible, round_number, shop_seed)[number % possible.size()]
	var rng := _rng(shop_seed, number)
	var order := Order.new()
	order.drink_id = drink.id
	order.text = a_drink(drink)
	order.text = order.text.left(1).to_upper() + order.text.substr(1)
	if drink.uses_milk:
		var milk: Milk = _pick(rng, milks)
		order.milk_id = milk.id
		order.text += " with " + milk.name.to_lower()
	if &"latte_art" in drink.steps and rng.randf() < ART_CHANCE:
		order.art = _pick(rng, ARTS.slice(0, round_number + 1))
		order.text += " and a %s on top" % order.art
	order.text += ", please."
	if number == 0:
		return order
	if number >= EXACT_ORDERS and rng.randf() < CLUE_CHANCE:
		var bean: Bean = _pick(rng, beans)
		order.clues = _clues_for(bean, beans, rng, heard)
		if not order.clues.is_empty():
			order.bean_id = bean.id
			for clue in order.clues:
				order.text += " " + clue["text"]
			return order
	if rng.randf() < BEAN_CHANCE:
		var bean: Bean = _pick(rng, beans)
		order.bean_id = bean.id
		order.text += " I would like %s." % BeanClues.bean_words(bean)
	return order


## The name inside a sentence. "V60" keeps its capital letter.
static func drink_words(drink: Drink) -> String:
	return drink.name if drink.name == drink.name.to_upper() else drink.name.to_lower()


## "an espresso", "a latte"
static func a_drink(drink: Drink) -> String:
	return ("an " if drink.name.left(1) in ["A", "E", "I", "O", "U"] else "a ") + drink_words(drink)


## The drinks of one round.
static func _round(drinks: Array[Drink], round_number: int, shop_seed: int) -> Array[Drink]:
	if round_number == 0:
		return drinks
	var mixed := shuffled(drinks, _rng(shop_seed, -round_number))
	# The last drink of the round before does not come again at once.
	if mixed.size() > 1 and mixed[0] == _round(drinks, round_number - 1, shop_seed)[-1]:
		mixed.append(mixed.pop_front())
	return mixed


## Two clues that only `wanted` fits together, or none. The first one leaves a choice. In most
## orders the last one alone does too. A clue in `heard` comes only when there is no other choice.
static func _clues_for(wanted: Bean, beans: Array[Bean], rng: RandomNumberGenerator, heard: Array[Dictionary]) -> Array[Dictionary]:
	var useful: Array[Dictionary] = []
	useful.assign(shuffled(Content.clues(), rng).filter(func(clue: Dictionary) -> bool:
		return BeanClues.fits(clue, wanted) and BeanClues.unknown_tags([clue], beans).is_empty() \
				and not beans.all(func(bean: Bean) -> bool: return BeanClues.fits(clue, bean))))
	var open: Array[Dictionary] = useful.filter(func(clue: Dictionary) -> bool: return _fitting([clue], beans) > 1)
	var lasts: Array = [open, useful] if rng.randf() < PUZZLE_CHANCE else [useful]
	for avoided: Array[Dictionary] in [heard, [] as Array[Dictionary]]:
		for last: Array[Dictionary] in lasts:
			for first in open:
				for second in last:
					var likes: Array = first.get("likes", [])
					var is_other: bool = likes.is_empty() or likes != second.get("likes", [])
					var is_new := first not in avoided and second not in avoided
					if is_new and is_other and first != second and _fitting([first, second], beans) == 1:
						return [first, second]
	return []


static func _fitting(clues: Array[Dictionary], beans: Array[Bean]) -> int:
	return beans.filter(func(bean: Bean) -> bool:
		return clues.all(func(clue: Dictionary) -> bool: return BeanClues.fits(clue, bean))).size()


static func _rng(shop_seed: int, number: int) -> RandomNumberGenerator:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([shop_seed, number])
	return rng


static func _pick(rng: RandomNumberGenerator, from: Array) -> Variant:
	return from[rng.randi_range(0, from.size() - 1)]


## Array.shuffle() has no seed of its own.
static func shuffled(from: Array, rng: RandomNumberGenerator) -> Array:
	var mixed := from.duplicate()
	for i in range(mixed.size() - 1, 0, -1):
		var k := rng.randi_range(0, i)
		var item: Variant = mixed[i]
		mixed[i] = mixed[k]
		mixed[k] = item
	return mixed
