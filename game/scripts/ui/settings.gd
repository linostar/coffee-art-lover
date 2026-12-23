class_name Settings
extends RefCounted
## What the player chose, kept in a small JSON file. A damaged file, or a wrong value in it,
## gives the default.

## The tolerance_scale of the stations with `gentle`.
const GENTLE_SCALE := 1.5
const VOLUMES: Array[String] = ["Off", "Low", "Medium", "High"]

var assist := false
var gentle := false
var left_handed := false
## Both are an index in VOLUMES. The quiet room of the shop belongs to the sounds.
var sounds := 2
var music := 2
## Less motion that is only decoration (see Art.is_calm). Until the player chooses, it is what the
## browser says.
var calm_motion := false:
	set(on):
		calm_motion = on
		_is_calm_chosen = true

## Tests use another file.
var path := "user://settings.json"

var _is_calm_chosen := false


## A test says what the browser wants.
func _init(wants_calm := browser_wants_calm()) -> void:
	calm_motion = wants_calm
	_is_calm_chosen = false


## The player asked the system for less motion.
static func browser_wants_calm() -> bool:
	# As a String, because the bridge gives a JavaScript boolean as a number.
	return OS.has_feature("web") and JavaScriptBridge.eval("String(matchMedia('(prefers-reduced-motion: reduce)').matches)", true) == "true"


func tolerance_scale() -> float:
	return GENTLE_SCALE if gentle else 1.0


func load_file() -> void:
	var json := JSON.new()
	if json.parse(FileAccess.get_file_as_string(path) if FileAccess.file_exists(path) else "{}") != OK or not json.data is Dictionary:
		return
	var saved: Dictionary = json.data
	for key: String in ["assist", "gentle", "left_handed", "calm_motion"]:
		if saved.get(key) is bool:
			set(key, saved[key])
	for key: String in ["sounds", "music"]:
		# Before there was music, a file had one `volume` for all.
		var level: Variant = saved.get(key, saved.get("volume"))
		# JSON has only floats.
		if level is float and range(VOLUMES.size()).any(func(i: int) -> bool: return i == level):
			set(key, int(level as float))


func save() -> void:
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		push_warning("Settings: cannot write %s (error %d)" % [path, FileAccess.get_open_error()])
		return
	var chosen := {"assist": assist, "gentle": gentle, "left_handed": left_handed, "sounds": sounds, "music": music}
	if _is_calm_chosen:
		chosen["calm_motion"] = calm_motion
	file.store_string(JSON.stringify(chosen))


func apply_volumes() -> void:
	for bus: Array in [[&"SFX", sounds], [&"Ambience", sounds], [&"Music", music]]:
		var index := AudioServer.get_bus_index(bus[0] as StringName)
		AudioServer.set_bus_volume_linear(index, (bus[1] as int) / float(VOLUMES.size() - 1))
		AudioServer.set_bus_mute(index, bus[1] == 0)
