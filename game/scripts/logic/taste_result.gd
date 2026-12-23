class_name TasteResult
extends RefCounted
## The score of one cup. The defaults are the lowest score: each cup is drinkable.

## 0.3 to 1.0.
var total: float = 0.3
## 1 to 3.
var stars: int = 1
var notes: Array[StringName] = []
