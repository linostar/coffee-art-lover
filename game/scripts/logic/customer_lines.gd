class_name CustomerLines
extends RefCounted
## What the customers say, from data/customer_lines.json. The number of the customer picks the
## line of a list.

var greetings: Array[String]
## About the cup that is ready.
var smells: Array[String]
## Only wrong data can cause it: the shop does not know the drink.
var sorry: String
## For 1, 2 and 3 stars.
var kind: Array[Array]
## A good cup with a mistake in the order (Order.check): the reason for the third star, and what
## to do.
var order_advice: Dictionary[StringName, String]
## After clues that the bean does not fit: the hope, and what is in the cup ("this", "this heart").
var hoped: Array[String]

## What the customer says about a tag. Clue number 1, 2 and 3 use a different line, because the
## same words three times sound like a machine.
var note_found: Array[String]
var note_missed: Array[String]
var fact_found: Array[String]
var fact_missed: Array[String]
var not_avoided: Array[String]
var avoided: Array[String]
