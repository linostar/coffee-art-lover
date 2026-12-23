class_name Drink
extends RefCounted
## One drink from data/drinks.json.

var id: String
var name: String
var price: int
## In the order of work.
var steps: Array[StringName]
## Recipe values, all floats: dose_g, and for espresso yield_g, seconds_min, seconds_max,
## for steamed milk temp_min_c, temp_max_c, scald_c, for v60 water_g.
var targets: Dictionary
## Step id -> share of the score, sum 1.0. The steps that make the taste (grind, extract,
## steam, v60) weigh more than all preparation steps.
var weights: Dictionary[StringName, float]
var uses_milk: bool
## For the build step: what goes in the cup, in pouring order (water, milk, espresso). Ice is
## already in the glass. Empty for a drink without a build step.
var layers: Array[StringName]
var description: String
