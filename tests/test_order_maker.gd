extends RefCounted
## OrderMaker: exact orders first, then clues that lead to one bean, and only what the shop has.

const SEEDS := 60
const LONG_GAME := 30


func _order(number: int, shop_seed: int) -> Order:
	return OrderMaker.make(number, shop_seed, Content.drinks(), Content.beans(), Content.milks())


func _facts(order: Order) -> Array:
	return [order.drink_id, order.bean_id, order.milk_id, order.art, order.text, order.clues]


func test_same_seed_gives_the_same_orders(t: TestContext) -> void:
	var other := 0
	for number in LONG_GAME:
		t.equal(_facts(_order(number, 5)), _facts(_order(number, 5)), "order %d" % number)
		other += int(_facts(_order(number, 5)) != _facts(_order(number, 6)))
	t.check(other > LONG_GAME / 2.0, "another seed gives other orders: %d differ" % other)


func test_first_orders_are_exact(t: TestContext) -> void:
	for shop_seed in SEEDS:
		for number in OrderMaker.EXACT_ORDERS:
			t.equal(_order(number, shop_seed).clues, [] as Array[Dictionary], "seed %d, order %d has no clues" % [shop_seed, number])
	var first := _order(0, 1)
	t.equal(first.drink_id, "espresso", "the first drink is the first in the list")
	t.equal(first.text, "An espresso, please.", "the first order is short")


func test_all_drinks_come_before_one_repeats(t: TestContext) -> void:
	for shop_seed in SEEDS:
		var last := ""
		for cycle in 4:
			var seen: Array[String] = []
			for i in Content.drinks().size():
				var id := _order(cycle * Content.drinks().size() + i, shop_seed).drink_id
				t.check(id not in seen, "%s once in cycle %d" % [id, cycle])
				t.check(id != last, "%s twice in a row" % id)
				seen.append(id)
				last = id


func test_words_match_the_wish(t: TestContext) -> void:
	for shop_seed in SEEDS:
		for number in LONG_GAME:
			var order := _order(number, shop_seed)
			var drink := Content.drink(order.drink_id)
			var where := "seed %d, order %d (%s)" % [shop_seed, number, order.text]
			t.check(order.text.containsn(drink.name), where + ": names the drink")
			t.equal(order.text.begins_with("An "), drink.name.left(1) in ["E", "A", "I"], where + ": a or an")
			t.equal(order.milk_id != "", drink.uses_milk, where + ": milk only for a drink with milk")
			if order.milk_id != "":
				t.check(order.text.containsn(Content.milk(order.milk_id).name), where + ": names the milk")
			t.check(order.art == "" or &"latte_art" in drink.steps, where + ": art only on latte art")
			t.check(order.art == "" or order.art in order.text, where + ": names the pattern")
			if order.clues.is_empty() and order.bean_id != "":
				t.check(BeanStation.bean_words(Content.bean(order.bean_id)) in order.text, where + ": names the bean")
			if not order.clues.is_empty():
				t.check(not order.text.containsn(Content.bean(order.bean_id).name), where + ": the clues do not name the bean")
			for clue in order.clues:
				t.check(clue["text"] as String in order.text, where + ": says the clue")
			t.check(order.text.length() <= 210, where + ": fits in the speech bubble")


func test_clues_lead_to_one_bean(t: TestContext) -> void:
	var with_clues := 0
	for shop_seed in SEEDS:
		for number in LONG_GAME:
			var order := _order(number, shop_seed)
			if order.clues.is_empty():
				continue
			with_clues += 1
			var where := "seed %d, order %d (%s)" % [shop_seed, number, order.text]
			t.check(order.clues.size() <= 2, where + ": two clues at most")
			t.equal(BeanStation.unknown_tags(order.clues, Content.beans()), [] as Array[String], where + ": the shelf has each tag")
			var fitting: Array[String] = []
			for bean in Content.beans():
				if order.clues.all(func(clue: Dictionary) -> bool: return BeanStation.fits(clue, bean)):
					fitting.append(bean.id)
			t.equal(fitting, [order.bean_id] as Array[String], where + ": only the wanted bean fits")
	t.check(with_clues > SEEDS * LONG_GAME / 3.0, "clues are common: %d" % with_clues)


func test_each_clue_is_true_for_a_bean(t: TestContext) -> void:
	for clue in OrderMaker.CLUES:
		var fitting := Content.beans().filter(func(bean: Bean) -> bool: return BeanStation.fits(clue, bean))
		t.check(not fitting.is_empty(), "'%s' fits a bean" % clue["text"])
		t.check(fitting.size() < Content.beans().size(), "'%s' does not fit every bean" % clue["text"])


func test_only_what_the_shop_has(t: TestContext) -> void:
	var beans: Array[Bean] = [Content.bean("house")]
	var milks: Array[Milk] = [Content.milk("oat")]
	var drinks: Array[Drink] = [Content.drink("latte"), Content.drink("v60")]
	for number in LONG_GAME:
		var order := OrderMaker.make(number, 3, drinks, beans, milks)
		t.check(order.drink_id in ["latte", "v60"], "an unlocked drink")
		t.check(order.bean_id in ["", "house"], "an unlocked bean")
		t.check(order.milk_id in ["", "oat"], "an unlocked milk")
	for number in LONG_GAME:
		t.equal(OrderMaker.make(number, 3, drinks, beans, []).drink_id, "v60", "no milk in the shop: no latte")


func test_nothing_to_order_gives_null(t: TestContext) -> void:
	Engine.print_error_messages = false
	t.check(OrderMaker.make(0, 1, [Content.drink("latte")], Content.beans(), []) == null, "no milk for the only drink")
	t.check(OrderMaker.make(0, 1, Content.drinks(), [], Content.milks()) == null, "no beans")
	Engine.print_error_messages = true


## One clue alone must not decide in most orders, and the first one never does.
func test_most_clues_need_each_other(t: TestContext) -> void:
	var all := 0
	var easy := 0
	var heard := {}
	for shop_seed in SEEDS * 3:
		for number in LONG_GAME:
			var order := _order(number, shop_seed)
			if order.clues.is_empty():
				continue
			all += 1
			var fitting := order.clues.map(func(clue: Dictionary) -> int:
				heard[clue["text"]] = true
				return Content.beans().filter(func(bean: Bean) -> bool: return BeanStation.fits(clue, bean)).size())
			t.check(fitting[0] > 1, "seed %d, order %d: the first clue alone leaves a choice (%s)" % [shop_seed, number, order.text])
			easy += int(1 in fitting)
	t.check(easy < all * 0.4, "one clue decides in %d of %d orders" % [easy, all])
	for clue in OrderMaker.CLUES:
		t.check(heard.has(clue["text"]), "'%s' is used" % clue["text"])


## What a person understands from the words, by bean.
func test_the_clues_mean_what_they_say(t: TestContext) -> void:
	var meant := {
		"flower": ["yirgacheffe"], "lemon in everything": ["yirgacheffe"], "black tea": ["yirgacheffe"], "light roast.": ["yirgacheffe"],
		"brown sugar": ["brazil", "house"], "makes me happy": ["brazil", "house"], "not too dark": ["brazil"], "nutmeg": ["brazil"],
		"hazelnut": ["house"], "No lemon": ["brazil", "house"], "Not too light": ["brazil", "house"], "I like beans that dry": ["brazil"],
		"Washed": ["yirgacheffe"], "not a mix": ["yirgacheffe", "brazil"], "I like a blend": ["house"], "Africa": ["yirgacheffe"],
		"South America": ["brazil"], "top grade": ["yirgacheffe"], "No warm spice": ["yirgacheffe", "house"],
		"No nuts": ["yirgacheffe", "brazil"], "Not beans that dry": ["yirgacheffe", "house"],
	}
	var used := {}
	for clue in OrderMaker.CLUES:
		var keys := meant.keys().filter(func(key: String) -> bool: return key in clue["text"])
		t.equal(keys.size(), 1, "'%s' is in the table once: %s" % [clue["text"], keys])
		if keys.size() != 1:
			continue
		used[keys[0]] = true
		var fitting := Content.beans().filter(func(bean: Bean) -> bool: return BeanStation.fits(clue, bean)).map(func(bean: Bean) -> String: return bean.id)
		t.equal(fitting, meant[keys[0]], "the beans for '%s'" % clue["text"])
		if "dark" in clue["text"]:
			for bean in Content.beans():
				t.check("dark" not in bean.roast or bean.roast in clue["avoids"], "a %s roast is too dark" % bean.roast)
	t.equal(used.size(), meant.size(), "each clue of the table is there")


## Two customers with clues in a row share no clue, as long as the shop has another fair choice.
func test_the_next_clues_are_new(t: TestContext) -> void:
	var pairs := 0
	var shared := 0
	for shop_seed in SEEDS:
		var last: Array[Dictionary] = []
		for number in LONG_GAME * 2:
			var clues := _order(number, shop_seed).clues
			if clues.is_empty():
				continue
			pairs += int(not last.is_empty())
			shared += int(clues.any(func(clue: Dictionary) -> bool: return clue in last))
			last = clues
	t.check(pairs > SEEDS * 20, "%d pairs of customers" % pairs)
	t.equal(shared, 0, "customers who repeat a clue of the last one, of %d" % pairs)


## The clues of an order depend on the orders before it, and that must not take long.
func test_a_late_customer_does_not_wait(t: TestContext) -> void:
	var start := Time.get_ticks_msec()
	_order(100, 3)
	var spent := Time.get_ticks_msec() - start
	print("[test] order 100: %d ms" % spent)
	t.check(spent < 200, "order 100 takes %d ms" % spent)
