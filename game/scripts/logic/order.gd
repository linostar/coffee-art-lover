class_name Order
extends RefCounted
## What a customer asks for. An empty bean_id, milk_id or art means "any".

var drink_id: String
var bean_id: String
var milk_id: String
## A pattern id, compared with the `pattern` value of the latte_art step.
var art: String
## The words of the customer.
var text: String
## What the customer says about the bean, in the format of BeanStation: {text, likes, avoids}.
## With clues, bean_id is the only bean that fits them, and the words do not name it.
var clues: Array[Dictionary] = []
## The look of the customer (Customer.set_look).
var look := 0


## Returns {matches: bool, mistakes: Array[StringName]}. The mistakes are wrong_drink,
## wrong_bean, wrong_milk and wrong_art, in this order.
static func check(order: Order, cup: Cup) -> Dictionary:
	var pour := cup.result(&"latte_art")
	var pattern: String = pour.values.get("pattern", "") if pour != null else ""
	var mistakes: Array[StringName] = []
	if order.drink_id != cup.drink_id:
		mistakes.append(&"wrong_drink")
	if order.bean_id not in ["", cup.bean_id]:
		mistakes.append(&"wrong_bean")
	if order.milk_id not in ["", cup.milk_id]:
		mistakes.append(&"wrong_milk")
	if order.art not in ["", pattern]:
		mistakes.append(&"wrong_art")
	return {"matches": mistakes.is_empty(), "mistakes": mistakes}
