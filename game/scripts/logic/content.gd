class_name Content
extends RefCounted
## The game data from res://data/, loaded once, on the first call.
## The files are part of the game, so tests/test_logic_content.gd checks them, not this class.
##
## Prices are whole coins. The price of a bean or a milk is for one restock.

static var _drinks: Dictionary[String, Drink] = {}
static var _beans: Dictionary[String, Bean] = {}
static var _milks: Dictionary[String, Milk] = {}
static var _clues: Array[Dictionary] = []
static var _customer_lines := CustomerLines.new()


static func drink(id: String) -> Drink:
	_load()
	return _find(_drinks, id, "drink") as Drink


static func bean(id: String) -> Bean:
	_load()
	return _find(_beans, id, "bean") as Bean


static func milk(id: String) -> Milk:
	_load()
	return _find(_milks, id, "milk") as Milk


## All drinks, in file order.
static func drinks() -> Array[Drink]:
	_load()
	return _drinks.values()


static func beans() -> Array[Bean]:
	_load()
	return _beans.values()


static func milks() -> Array[Milk]:
	_load()
	return _milks.values()


## What a customer can say about the bean, in the format of BeanClues. OrderMaker depends on the
## file order: another order gives other customers for the same seed. A clue with a tag that no
## bean of the shop has is not used, and so is a clue that fits all of them.
static func clues() -> Array[Dictionary]:
	_load()
	return _clues.duplicate()


static func customer_lines() -> CustomerLines:
	_load()
	return _customer_lines


static func _find(table: Dictionary, id: String, kind: String) -> RefCounted:
	if not table.has(id):
		push_error("Content: unknown %s '%s'" % [kind, id])
		return null
	return table[id]


static func _load() -> void:
	if not _drinks.is_empty():
		return
	for row in _rows("drinks"):
		var item := Drink.new()
		_fill(item, row)
		_drinks[item.id] = item
	for row in _rows("beans"):
		var item := Bean.new()
		_fill(item, row)
		_beans[item.id] = item
	for row in _rows("milks"):
		var item := Milk.new()
		_fill(item, row)
		_milks[item.id] = item
	_clues = _rows("clues")
	_fill(_customer_lines, _json("customer_lines") as Dictionary)


static func _rows(file: String) -> Array[Dictionary]:
	var rows: Array[Dictionary] = []
	rows.assign(_json(file) as Array)
	return rows


static func _json(file: String) -> Variant:
	return JSON.parse_string(FileAccess.get_file_as_string("res://data/%s.json" % file))


## Copies each JSON field to the property with the same name. JSON has only floats, strings
## and plain arrays, so the typed properties convert them.
static func _fill(item: RefCounted, row: Dictionary) -> void:
	for key: String in row:
		var current: Variant = item.get(key)
		if current is Array:
			(current as Array).assign(row[key] as Array)
		elif current is Dictionary:
			(current as Dictionary).assign(row[key] as Dictionary)
		else:
			item.set(key, row[key])
