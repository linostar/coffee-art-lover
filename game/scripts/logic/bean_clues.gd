class_name BeanClues
extends RefCounted
## The rules of the clues about the bean, and the words for beans and their tags.
##
## A clue is {text: String, likes: Array[String], avoids: Array[String]}; likes and avoids are
## optional. The tags are facts from the cards: a flavour note, a roast, a process, an origin, or
## TOP_GRADE.

const TOP_GRADE := "top grade"
## The most for a bean that is not the wanted one.
const OTHER_BEAN_MAX := 0.75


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


## Without tags a clue is only talk.
static func has_tags(clue: Dictionary) -> bool:
	return not (_likes(clue) + _avoids(clue)).is_empty()


## No wish: any bean is 1.0. The wanted bean is 1.0, and another bean gets its share of the
## clues with tags, but not more than OTHER_BEAN_MAX.
static func quality(bean: Bean, clues: Array[Dictionary], wanted: String) -> float:
	if bean.id == wanted:
		return 1.0
	var counted := clues if wanted == "" else clues.filter(has_tags)
	if counted.is_empty():
		return 1.0 if wanted == "" else 0.0
	var share := counted.filter(func(clue: Dictionary) -> bool: return fits(clue, bean)).size() / float(counted.size())
	return share if wanted == "" else minf(share, OTHER_BEAN_MAX)


## The answer to a clue, from the first tag that decides.
static func answer(clue: Dictionary, index: int, bean: Bean, shelf: Array[Bean]) -> String:
	var lines := Content.customer_lines()
	var tag := _first_match(_avoids(clue), bean)
	var templates := lines.not_avoided
	if tag == "":
		tag = _first_match(_likes(clue), bean)
		templates = lines.note_found if _is_note(tag, shelf) else lines.fact_found
	if tag == "" and not _likes(clue).is_empty():
		tag = _likes(clue)[0]
		templates = lines.note_missed if _is_note(tag, shelf) else lines.fact_missed
	if tag == "":
		tag = _avoids(clue)[0]
		templates = lines.avoided
	var words := _phrase(tag, shelf)
	if is_same(templates, lines.avoided):
		words = words.trim_prefix("a ")
	return _sentence(templates[index % templates.size()] % words)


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


static func _sentence(words: String) -> String:
	return words.left(1).to_upper() + words.substr(1)
