class_name Cup
extends RefCounted
## The record of one drink while the player makes it.

var drink_id: String
var bean_id: String
var milk_id: String

var _results: Dictionary[StringName, StepResult] = {}


func _init(p_drink_id: String = "", p_bean_id: String = "", p_milk_id: String = "") -> void:
	drink_id = p_drink_id
	bean_id = p_bean_id
	milk_id = p_milk_id


## Keeps the last result of each step. The bean step also sets bean_id.
func record(step: StringName, result_of_step: StepResult) -> void:
	_results[step] = result_of_step
	if step == &"bean" and result_of_step != null:
		bean_id = result_of_step.values.get("bean_id", bean_id)


## The result of a step, or null when the step is not done.
func result(step: StringName) -> StepResult:
	return _results.get(step)


func is_complete() -> bool:
	var drink := Content.drink(drink_id)
	if drink == null:
		return false
	for step in drink.steps:
		if result(step) == null:
			return false
	return true
