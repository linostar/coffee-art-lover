class_name Bean
extends RefCounted
## One coffee bean from data/beans.json.

var id: String
var name: String
var origin: String
var process: String
var roast: String
## 1 to 3, 3 is the best.
var grade: int
var notes: Array[String]
## The ideal grinder settings, 1 (fine) to 20 (coarse).
var grind_espresso: int
var grind_filter: int
var price: int
var description: String
