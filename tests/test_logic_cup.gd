extends RefCounted
## StepResult, Cup, Extraction and Order.


func test_quality_is_clamped(t: TestContext) -> void:
	t.equal(StepResult.new(0.4).quality, 0.4, "inside")
	t.equal(StepResult.new(1.7).quality, 1.0, "above")
	t.equal(StepResult.new(-0.2).quality, 0.0, "below")
	t.equal(StepResult.new(NAN).quality, 0.0, "NaN")
	t.equal(StepResult.new(INF).quality, 1.0, "infinity")
	var result := StepResult.new()
	result.quality = NAN
	t.equal(result.quality, 0.0, "NaN set later")
	result.quality = 9.0
	t.equal(result.quality, 1.0, "above, set later")


func test_results_do_not_share_values(t: TestContext) -> void:
	var first := StepResult.new()
	first.values["dose_g"] = 18.0
	t.equal(StepResult.new().values, {}, "a new result starts empty")


func test_cup_records_steps(t: TestContext) -> void:
	var cup := Cup.new("v60", "house")
	t.equal(cup.result(&"weigh"), null, "a missing step gives null")
	for step: StringName in [&"bean", &"weigh", &"grind"]:
		cup.record(step, StepResult.new(0.5))
	t.check(not cup.is_complete(), "v60 step is missing")
	cup.record(&"v60", StepResult.new(0.5))
	t.check(cup.is_complete(), "all steps are there")
	cup.record(&"v60", StepResult.new(0.9))
	t.equal(cup.result(&"v60").quality, 0.9, "the last result of a step counts")


func test_bean_step_sets_the_bean(t: TestContext) -> void:
	var cup := Cup.new("espresso", "house")
	cup.record(&"bean", StepResult.new(1.0, {"bean_id": "brazil"}))
	t.equal(cup.bean_id, "brazil", "the player's choice")
	cup.record(&"bean", StepResult.new(1.0))
	t.equal(cup.bean_id, "brazil", "a result without a bean keeps it")


func test_unknown_drink_is_never_complete(t: TestContext) -> void:
	Engine.print_error_messages = false
	t.check(not Cup.new("tea").is_complete(), "unknown drink")
	Engine.print_error_messages = true


func test_shot_seconds(t: TestContext) -> void:
	var drink := Content.drink("latte")
	t.near(Extraction.shot_seconds(drink, 8, 8, 18.0), 27.5, 0.0001, "ideal")
	t.near(Extraction.shot_seconds(drink, 7, 8, 18.0), 31.625, 0.0001, "one step finer")
	t.near(Extraction.shot_seconds(drink, 9, 8, 18.0), 23.9130, 0.0001, "one step coarser")
	t.near(Extraction.shot_seconds(drink, 8, 8, 9.0), 13.75, 0.0001, "half the dose")


func test_extraction_taste(t: TestContext) -> void:
	var drink := Content.drink("latte")
	for bean in Content.beans():
		var ideal := bean.grind_espresso
		t.equal(Extraction.taste(drink, Extraction.shot_seconds(drink, ideal, ideal, 18.0)), &"balanced", "%s ideal" % bean.id)
		t.equal(Extraction.taste(drink, Extraction.shot_seconds(drink, ideal - 1, ideal, 18.0)), &"bitter", "%s finer" % bean.id)
		t.equal(Extraction.taste(drink, Extraction.shot_seconds(drink, ideal + 1, ideal, 18.0)), &"sour", "%s coarser" % bean.id)
	t.equal(Extraction.taste(drink, 24.99), &"sour", "just under the band")
	t.equal(Extraction.taste(drink, 25.0), &"balanced", "lower edge")
	t.equal(Extraction.taste(drink, 30.0), &"balanced", "upper edge")
	t.equal(Extraction.taste(drink, 30.01), &"bitter", "just over the band")


func test_order_matches(t: TestContext) -> void:
	var cup := _latte()
	_check_order(t, _order("latte"), cup, [], "all other fields are any")
	_check_order(t, _order("latte", "house", "oat", "heart"), cup, [], "all fields match")


func test_order_mistakes(t: TestContext) -> void:
	var cup := _latte()
	_check_order(t, _order("cappuccino"), cup, [&"wrong_drink"], "drink")
	_check_order(t, _order("latte", "brazil"), cup, [&"wrong_bean"], "bean")
	_check_order(t, _order("latte", "", "whole"), cup, [&"wrong_milk"], "milk")
	_check_order(t, _order("latte", "", "", "tulip"), cup, [&"wrong_art"], "art")
	_check_order(t, _order("cappuccino", "brazil", "whole", "tulip"), cup,
		[&"wrong_drink", &"wrong_bean", &"wrong_milk", &"wrong_art"], "all")


func test_order_art_without_a_pour(t: TestContext) -> void:
	_check_order(t, _order("latte", "", "", "heart"), Cup.new("latte"), [&"wrong_art"], "no pour")
	var cup := Cup.new("latte")
	cup.record(&"latte_art", StepResult.new(0.5))
	_check_order(t, _order("latte", "", "", "heart"), cup, [&"wrong_art"], "a pour without a pattern")


func _latte() -> Cup:
	var cup := Cup.new("latte", "house", "oat")
	cup.record(&"latte_art", StepResult.new(0.8, {"pattern": "heart", "match": 0.8}))
	return cup


func _order(drink_id: String, bean_id := "", milk_id := "", art := "") -> Order:
	var order := Order.new()
	order.drink_id = drink_id
	order.bean_id = bean_id
	order.milk_id = milk_id
	order.art = art
	return order


func _check_order(t: TestContext, order: Order, cup: Cup, mistakes: Array[StringName], message: String) -> void:
	var checked := Order.check(order, cup)
	t.equal(checked["mistakes"], mistakes, "%s: mistakes" % message)
	t.equal(checked["matches"], mistakes.is_empty(), "%s: matches" % message)
