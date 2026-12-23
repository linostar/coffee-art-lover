class_name TasteWords
extends RefCounted
## The words for the notes of Taste, for the result and the recipe book. They are the same words as
## in the extract station, so `weak` is "thin".
## One taste can have several causes, so the book names them all. For one cup, CupAdvice finds the
## true one.

const WORDS: Dictionary[StringName, Dictionary] = {
	&"balanced": {"name": "balanced", "cause": "Grind, water and heat are just right.", "cure": "Do the same again!"},
	&"sour": {"name": "sour", "cause": "Coarse grind, too little coffee, or an early stop.", "cure": "Grind finer, weigh the full dose, or let it run longer."},
	&"bitter": {"name": "bitter", "cause": "Fine grind, too much coffee, or a late stop.", "cure": "Grind coarser, weigh the dose, or stop sooner."},
	&"weak": {"name": "thin", "cause": "Too little coffee, too much water, or dry coffee in a V60.", "cure": "Weigh the full dose, or stop sooner. V60: wet all the coffee."},
	&"strong": {"name": "strong", "cause": "Too much coffee, or too little water.", "cure": "Weigh the dose, or let more water through."},
	&"scalded": {"name": "scalded", "cause": "The milk went over 70 °C.", "cure": "Stop the steam at 60 to 65 °C."},
	&"cold": {"name": "cold", "cause": "The milk stayed under 55 °C.", "cure": "Keep the steam on until 60 °C."},
	&"flat_foam": {"name": "flat foam", "cause": "Too little air, or big bubbles.", "cure": "Add air early, then roll the milk until it is silky."},
}


static func line(notes: Array[StringName]) -> String:
	if notes.is_empty():
		return "Taste: no clear notes this time"
	return "Taste: " + ", ".join(notes.map(func(note: StringName) -> String: return WORDS[note]["name"]))
