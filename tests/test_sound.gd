extends RefCounted
## The Sound autoload and its wiring: each cue has a sound, a loop follows its action and ends with it, and
## the settings move the buses. Headless Godot has no audio device, so these tests see what Sound was asked
## for. tools/smoke_web.mjs measures that a browser really plays.

const SETTINGS := "user://test_sound_settings.json"
## A loop fades out in less than this.
const FADE_FRAMES := 12
## In what the stations say with `feedback`, only these two are not written as a name. The test knows where
## their names are.
const COMPUTED_CUES: Array[String] = ["CUES[zone]", "cue"]
const FOCUS_OUT := Node.NOTIFICATION_WM_WINDOW_FOCUS_OUT
const FOCUS_IN := Node.NOTIFICATION_WM_WINDOW_FOCUS_IN

var _main: Main
var _counter: Counter
var _flow: DrinkFlow
var _played: Array[StringName] = []


func _open(t: TestContext) -> void:
	t.tree.root.size = Vector2i(1280, 720)
	DirAccess.remove_absolute(SETTINGS)
	_main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	_main.settings.path = SETTINGS
	t.tree.root.add_child(_main)
	_counter = _main.get_node("%Counter")
	_counter.shop_seed = 1
	_flow = _counter.get_node("%DrinkFlow")
	Sound.unlock()
	Sound.played.connect(_on_played)
	await _frames(t, 2)


func _close(t: TestContext) -> void:
	Sound.played.disconnect(_on_played)
	t.tree.paused = false
	_main.free()
	DirAccess.remove_absolute(SETTINGS)
	Settings.new().apply_volumes()
	t.tree.root.size = Vector2i(1280, 720)
	await _frames(t, FADE_FRAMES)
	t.equal(Sound.sounding(), [] as Array[StringName], "a game that is gone leaves no loop")


func _on_played(id: StringName) -> void:
	_played.append(id)


func _frames(t: TestContext, count: int) -> void:
	for i in count:
		await t.tree.process_frame


func _press(owner: Node, path: String) -> void:
	(owner.get_node(path) as Button).pressed.emit()


func _touch(t: TestContext, at: Vector2, index: int, pressed: bool) -> void:
	var event := InputEventScreenTouch.new()
	event.index = index
	event.pressed = pressed
	event.position = at
	t.tree.root.push_input(event, true)


## The counter, and the drink up to `step`.
func _play_to(t: TestContext, drink_id: String, step: StringName) -> void:
	if (_main.get_node("%Title") as Control).visible:
		_press(_main, "%Start")
	_counter.set("_number", Content.drinks().find(Content.drink(drink_id)))
	_counter._next_customer()
	await _frames(t, 60)
	_press(_counter, "%Action")
	for i in 900:
		await t.tree.process_frame
		if _flow.is_choosing_milk():
			(_flow.get_node("%Milks").get_child(0) as Button).pressed.emit()
		elif _flow.station() != null:
			if _flow.current_step() == step:
				return
			_flow.station()._finish(1.0, _flow.station()._assist_values())
	t.check(false, "%s has no step %s" % [drink_id, step])


func _station_files() -> Array[String]:
	var files: Array[String] = []
	for file in DirAccess.get_files_at("res://scripts/stations"):
		if file.ends_with(".gd"):
			files.append("res://scripts/stations/" + file)
	return files


# --- The table ---

## All cues that the code can send, against DrinkFlow.SOUNDS. A new cue without a sound fails here.
func test_every_cue_has_its_place_in_the_table(t: TestContext) -> void:
	var cues: Dictionary[StringName, bool] = {}
	var emits := RegEx.create_from_string("feedback\\.emit\\((.+)\\)\\n")
	var name := RegEx.create_from_string("&\"(\\w+)\"")
	var helper := RegEx.create_from_string("_after_change\\(&\"(\\w+)\"\\)")
	for path in _station_files():
		var source := FileAccess.get_file_as_string(path)
		for found in emits.search_all(source):
			var names := name.search_all(found.get_string(1))
			t.check(not names.is_empty() or found.get_string(1) in COMPUTED_CUES, "%s: the test can read the cue in '%s'" % [path, found.get_string()])
			for cue in names:
				cues[StringName(cue.get_string(1))] = true
		for found in helper.search_all(source):
			cues[StringName(found.get_string(1))] = true
	for cue: StringName in SteamStation.CUES.values():
		cues[cue] = true
	t.check(cues.size() > 20, "the cues are found: %s" % [cues.keys()])
	for cue in cues:
		t.check(DrinkFlow.SOUNDS.has(cue), "the cue '%s' is in the table" % cue)
	for cue in DrinkFlow.SOUNDS:
		t.check(cues.has(cue), "some station sends '%s'" % cue)
		var id := DrinkFlow.SOUNDS[cue]
		t.check(id == &"" or ResourceLoader.exists("res://audio/sfx/%s.wav" % id), "'%s' has a sound: '%s'" % [cue, id])


## Every Sound.play(&"..") and Sound.music(&"..") in the game has its file, and every file is used.
func test_every_sound_is_used_and_exists(t: TestContext) -> void:
	var used: Dictionary[String, bool] = {}
	for id: StringName in DrinkFlow.SOUNDS.values():
		used["sfx/%s.wav" % id] = true
	for star in StarRow.COUNT:
		used["sfx/star_%d.wav" % (star + 1)] = true
	var calls := RegEx.create_from_string("(?:Sound\\.)?\\b(play|music)(?:\\.bind)?\\(&\"(\\w+)\"")
	for folder: String in ["scenes", "scripts/ui", "scripts/counter", "scripts/flow"]:
		for file in DirAccess.get_files_at("res://" + folder):
			if file.ends_with(".gd"):
				for found in calls.search_all(FileAccess.get_file_as_string("res://%s/%s" % [folder, file])):
					used[("sfx/%s.wav" if found.get_string(1) == "play" else "music/%s.mp3") % found.get_string(2)] = true
	used.erase("sfx/.wav")
	used["music/ambience.mp3"] = true
	for path in used:
		t.check(ResourceLoader.exists("res://audio/" + path), path + " exists")
	for folder: String in ["sfx", "music"]:
		for file in ResourceLoader.list_directory("res://audio/" + folder):
			t.check(used.has("%s/%s" % [folder, file]), "%s/%s is used" % [folder, file])


func test_the_loops_have_no_end(t: TestContext) -> void:
	for file in ResourceLoader.list_directory("res://audio/loops"):
		var stream := load("res://audio/loops/" + file) as AudioStreamWAV
		t.equal(stream.loop_mode, AudioStreamWAV.LOOP_FORWARD, file + " is a loop")
		var frames := roundi(stream.get_length() * stream.mix_rate)
		t.check(stream.loop_begin >= 16 and stream.loop_end <= frames - 16 and stream.loop_end - stream.loop_begin > frames * 0.9,
			"%s: all but the samples that Godot reads past the seam (%d to %d of %d)" % [file, stream.loop_begin, stream.loop_end, frames])
	for file in ResourceLoader.list_directory("res://audio/music"):
		t.check((load("res://audio/music/" + file) as AudioStreamMP3).loop, file + " is a loop")


## A sample in a browser plays the whole file, guard samples too: a gap and a click at each turn.
func test_the_loops_are_streams(t: TestContext) -> void:
	var loops: Dictionary = Sound.get("_loops")
	t.check(not loops.is_empty(), "there are loops")
	for id: StringName in loops:
		var player := loops[id].get("player") as AudioStreamPlayer
		t.equal(player.playback_type, AudioServer.PLAYBACK_TYPE_STREAM, "%s is a stream" % id)


## Each one is a push_error, which the runner would count.
func test_an_unknown_id_changes_nothing(t: TestContext) -> void:
	Sound.unlock()
	Sound.music(&"counter")
	Sound.played.connect(_on_played)
	Engine.print_error_messages = false
	var calls: Array[Callable] = [Sound.play.bind(&"no_such_sound"), Sound.loop.bind(&"no_such_loop", 1.0), Sound.music.bind(&"no_such_track")]
	for wrong in calls:
		wrong.call()
	Engine.print_error_messages = true
	Sound.played.disconnect(_on_played)
	await _frames(t, 2)
	t.equal(_played, [] as Array[StringName], "no effect")
	t.equal(Sound.sounding(), [] as Array[StringName], "no loop")
	t.equal(Sound.track, &"counter", "the music stays")


# --- Sound alone ---

func test_nothing_plays_before_the_first_input(t: TestContext) -> void:
	var sound: Node = (load("res://scripts/ui/sound.gd") as GDScript).new()
	t.tree.root.add_child(sound)
	var heard: Array[StringName] = []
	sound.connect(&"played", func(id: StringName) -> void: heard.append(id))
	sound.call(&"play", &"button")
	sound.call(&"music", &"counter")
	await _frames(t, 5)
	t.check(not sound.get("is_unlocked"), "it waits")
	t.equal(heard, [] as Array[StringName], "no effect")
	t.near(sound.call(&"music_level", &"counter") as float, 0.0, 0.0001, "no music")
	var drag := InputEventMouseMotion.new()
	t.tree.root.push_input(drag, true)
	t.check(not sound.get("is_unlocked"), "a move of the mouse does not count: a browser does not take it")
	_touch(t, Vector2(5, 5), 77, true)
	t.check(sound.get("is_unlocked"), "the first touch opens it")
	await _frames(t, 2)
	var soft := sound.call(&"music_level", &"counter") as float
	t.check(soft > 0.0 and soft < 0.2, "the music fades in: %.3f" % soft)
	await _frames(t, 300)
	t.near(sound.call(&"music_level", &"counter") as float, 1.0, 0.0001, "up to its level")
	_touch(t, Vector2(5, 5), 77, false)
	sound.free()


func test_one_loop_for_one_action(t: TestContext) -> void:
	Sound.unlock()
	var players := Sound.get_child_count()
	for i in 40:
		Sound.loop(&"steam_hiss", 0.5 + 0.5 * sin(i), 1.0 + 0.01 * i)
		await _frames(t, 1)
	t.equal(Sound.sounding(), [&"steam_hiss"] as Array[StringName], "one loop")
	Sound.loop(&"steam_hiss", 0.0)
	await _frames(t, FADE_FRAMES)
	t.equal(Sound.sounding(), [] as Array[StringName], "level 0 stops it")
	for round_number in 30:
		for id: StringName in [&"steam_hiss", &"steam_roll", &"comb"]:
			Sound.loop(id, 1.0)
		await _frames(t, 1)
		for id: StringName in [&"steam_hiss", &"steam_roll", &"comb"]:
			Sound.loop(id, 0.0)
		for id: StringName in [&"button", &"dial", &"clump", &"card", &"ice"]:
			Sound.play(id)
	await _frames(t, FADE_FRAMES)
	t.equal(Sound.sounding(), [] as Array[StringName], "fast changes leave no loop")
	t.equal(Sound.get_child_count(), players, "and no new players")


func test_the_same_effect_does_not_pile_up(t: TestContext) -> void:
	Sound.unlock()
	await _frames(t, 10)
	_played.clear()
	Sound.played.connect(_on_played)
	for i in 5:
		Sound.play(&"clump")
	t.equal(_played.size(), 1, "five in one frame are one sound")
	await _frames(t, 10)
	Sound.play(&"clump")
	t.equal(_played.size(), 2, "later it plays again")
	Sound.played.disconnect(_on_played)


func test_music_changes_with_a_crossfade(t: TestContext) -> void:
	Sound.unlock()
	Sound.music(&"counter")
	await _frames(t, 300)
	Sound.music(&"making")
	await _frames(t, 40)
	var both: Array[float] = [Sound.music_level(&"counter"), Sound.music_level(&"making")]
	t.check(both[0] > 0.05 and both[1] > 0.05, "for a moment both play: %s" % [both])
	# Back in the middle of the change.
	Sound.music(&"counter")
	await _frames(t, 300)
	t.near(Sound.music_level(&"counter"), 1.0, 0.0001, "the wanted track plays")
	t.near(Sound.music_level(&"making"), 0.0, 0.0001, "and only that one")
	t.tree.paused = true
	await _frames(t, 60)
	t.check(Sound.music_level(&"counter") > 0.2 and Sound.music_level(&"counter") < 0.7, "in a pause it goes on, but quieter")
	t.tree.paused = false
	await _frames(t, 60)
	t.near(Sound.music_level(&"counter"), 1.0, 0.0001, "and comes back")


# --- Loops of the stations ---

func test_loops_follow_the_steam(t: TestContext) -> void:
	await _open(t)
	await _play_to(t, "cappuccino", &"steam")
	var steam := _flow.station() as SteamStation
	t.equal(steam.loops(), {} as Dictionary[StringName, Vector2], "no steam, no sound")
	var expected: Dictionary[SteamStation.Zone, StringName] = {
		SteamStation.Zone.MISS: &"steam_open", SteamStation.Zone.SPLUTTER: &"steam_splutter", SteamStation.Zone.HISS: &"steam_hiss",
		SteamStation.Zone.ROLL: &"steam_roll", SteamStation.Zone.MIDDLE: &"steam_screech", SteamStation.Zone.WALL: &"steam_screech", SteamStation.Zone.DEEP: &"steam_screech",
	}
	for zone in expected:
		steam.zone = zone
		t.equal(steam.loops().keys(), [expected[zone]] as Array[StringName], "zone %d" % zone)
	steam.zone = SteamStation.Zone.OFF
	_touch(t, Vector2(500, 330), 31, true)
	await _frames(t, 20)
	t.equal(Sound.sounding(), [expected[steam.zone]] as Array[StringName], "one loop, and it is that of the zone")
	# A second finger changes nothing.
	_touch(t, Vector2(700, 400), 32, true)
	_touch(t, Vector2(700, 400), 32, false)
	await _frames(t, 5)
	t.equal(Sound.sounding().size(), 1, "still one loop with a second finger")
	_touch(t, Vector2(500, 330), 31, false)
	await _frames(t, FADE_FRAMES)
	t.equal(Sound.sounding(), [] as Array[StringName], "the release ends it")
	await _close(t)


## Every case of the contract, with the steam on.
func test_loops_stop_in_each_case(t: TestContext) -> void:
	await _open(t)
	await _play_to(t, "cappuccino", &"steam")
	var root := t.tree.root
	var cases: Dictionary[String, Array] = {
		"pause menu": [_main.open_menu, _main.close_page],
		"recipe book": [_main.open_book, _main.close_page],
		"focus loss": [root.propagate_notification.bind(FOCUS_OUT), root.propagate_notification.bind(FOCUS_IN)],
		"portrait": [root.set_size.bind(Vector2i(720, 1280)), root.set_size.bind(Vector2i(1280, 720))],
		"left drink": [_counter.leave_drink, Callable()],
	}
	var finger := 40
	for name in cases:
		finger += 1
		_touch(t, Vector2(500, 330), finger, true)
		await _frames(t, 20)
		t.equal(Sound.sounding().size(), 1, name + ": the steam sounds before")
		(cases[name][0] as Callable).call()
		await _frames(t, FADE_FRAMES)
		t.equal(Sound.sounding(), [] as Array[StringName], name + " ends the loop")
		if name == "focus loss":
			t.check(AudioServer.is_bus_mute(0), "all is silent when the window is not in front")
		if (cases[name][1] as Callable).is_valid():
			(cases[name][1] as Callable).call()
			await _frames(t, FADE_FRAMES)
			t.check(not AudioServer.is_bus_mute(0), name + ": the sound comes back")
			t.equal(Sound.sounding(), [] as Array[StringName], name + ": but not the loop of a finger that is gone")
		_touch(t, Vector2(500, 330), finger, false)
	await _play_to(t, "cappuccino", &"steam")
	_touch(t, Vector2(500, 330), 60, true)
	await _frames(t, 20)
	t.equal(Sound.sounding().size(), 1, "step end: the steam sounds before")
	_flow.station()._finish(1.0, _flow.station()._assist_values())
	await _frames(t, FADE_FRAMES)
	t.equal(Sound.sounding(), [] as Array[StringName], "step end ends the loop")
	await _close(t)


## A shot runs without a finger: it is silent in the book, and goes on after it.
func test_the_shot_sounds_like_its_stream(t: TestContext) -> void:
	await _open(t)
	await _play_to(t, "espresso", &"extract")
	var shot := _flow.station() as ExtractStation
	t.equal(shot.loops(), {} as Dictionary[StringName, Vector2], "silent before the start")
	_press(shot, "%Action")
	await _frames(t, 10)
	t.equal(Sound.sounding(), [&"pump"] as Array[StringName], "first only the machine")
	while shot.yield_g <= 1.0:
		await _frames(t, 1)
	for flow: ExtractStation.Flow in [ExtractStation.Flow.DRIP, ExtractStation.Flow.SLOW, ExtractStation.Flow.EVEN, ExtractStation.Flow.FAST, ExtractStation.Flow.GUSH]:
		shot.flow = flow
		var heard: StringName = [&"stream_gush", &"stream_gush", &"stream_even", &"stream_thin", &"stream_thin"][flow]
		await _frames(t, FADE_FRAMES)
		t.equal(Sound.sounding(), [&"pump", heard] as Array[StringName], "the sound of the flow %d" % flow)
	_main.open_book()
	await _frames(t, FADE_FRAMES)
	t.equal(Sound.sounding(), [] as Array[StringName], "silent under the book")
	_main.close_page()
	await _frames(t, FADE_FRAMES)
	t.equal(Sound.sounding().size(), 2, "and it goes on")
	_press(shot, "%Action")
	await _frames(t, FADE_FRAMES)
	t.equal(Sound.sounding(), [] as Array[StringName], "the stop ends both")
	await _close(t)


func test_the_grinder_is_higher_when_it_is_finer(t: TestContext) -> void:
	await _open(t)
	await _play_to(t, "espresso", &"grind")
	var grind := _flow.station() as GrindStation
	var pitches: Array[float] = []
	for setting: int in [4, 10, 18]:
		grind.setting = setting
		(grind.get_node("%Test") as Button).disabled = false
		_press(grind, "%Test")
		await _frames(t, 5)
		t.check(&"grinder" in Sound.sounding(), "setting %d: it grinds" % setting)
		pitches.append(grind.loops()[&"grinder"].y)
	t.check(pitches[0] > pitches[1] and pitches[1] > pitches[2], "finer is higher: %s" % [pitches])
	await _frames(t, 100)
	t.equal(Sound.sounding(), [] as Array[StringName], "it stops by itself")
	await _close(t)


## The other continuous actions: a finger starts each one, and its release ends it.
func test_comb_press_and_pours(t: TestContext) -> void:
	await _open(t)
	await _play_to(t, "espresso", &"distribute")
	var bed := _flow.station() as DistributeStation
	var from := bed.basket_center() + bed.entry + DistributeStation.HANDLE
	_touch(t, from, 71, true)
	await _frames(t, FADE_FRAMES)
	t.check(&"comb" not in Sound.sounding(), "needles that stand still are silent")
	for i in 14:
		var drag := InputEventScreenDrag.new()
		drag.index = 71
		drag.position = from + Vector2(8.0 * i, 0)
		t.tree.root.push_input(drag, true)
		await _frames(t, 1)
	t.check(&"comb" in Sound.sounding(), "the comb sounds when it moves")
	_touch(t, from, 71, false)
	await _frames(t, 40)
	t.check(&"comb" not in Sound.sounding(), "and ends")
	bed._finish(1.0, bed._assist_values())
	await _frames(t, 90)
	var tamp := _flow.station() as TampStation
	await _holds(t, tamp.tamper_center(), &"press")
	await _play_to(t, "v60", &"v60")
	var cone := _flow.station() as V60Station
	await _holds(t, cone.finger_at(Vector2.ZERO), &"water_pour")
	t.check(&"bloom" in Sound.sounding(), "the fresh coffee bubbles")
	await _play_to(t, "latte", &"latte_art")
	var art := _flow.station() as LatteArtStation
	await _holds(t, art.finger_for(Vector2.ZERO), &"milk_pour")
	await _play_to(t, "americano", &"build")
	var glass := _flow.station() as BuildStation
	_touch(t, glass.jug_rect(&"water").get_center() + glass._stage.position, 73, true)
	_touch(t, glass.jug_rect(&"water").get_center() + glass._stage.position, 73, false)
	var pitch := 0.0
	await _holds(t, BuildStation.POUR_ZONE.get_center() + glass._stage.position, &"glass_fill")
	pitch = glass.loops().get(&"glass_fill", Vector2.ZERO).y
	t.near(pitch, 0.0, 0.0001, "nothing runs after the release")
	await _close(t)


func _holds(t: TestContext, at: Vector2, id: StringName) -> void:
	_touch(t, at, 72, true)
	await _frames(t, 30)
	t.check(id in Sound.sounding(), "%s sounds during the hold: %s" % [id, Sound.sounding()])
	_touch(t, at, 72, false)
	await _frames(t, FADE_FRAMES * 2)
	t.check(id not in Sound.sounding(), "%s ends with the release" % id)


## A loop id that a station says must have its file, in each state that the test above can not reach.
func test_every_loop_file_is_said_by_a_station(t: TestContext) -> void:
	var said := ""
	for path in _station_files():
		said += FileAccess.get_file_as_string(path)
	for file in ResourceLoader.list_directory("res://audio/loops"):
		t.check("&\"%s\"" % file.get_basename() in said, file + " belongs to a station")


# --- The shop ---

func test_the_sounds_of_a_visit(t: TestContext) -> void:
	await _open(t)
	(_main.get_node("%OpenSettings") as Button).pressed.emit()
	await _frames(t, 2)
	t.equal(_played, [&"button"] as Array[StringName], "a button without a sound of its own")
	_main.close_page()
	_played.clear()
	_press(_main, "%Start")
	await _frames(t, 60)
	t.check(&"door_bell" in _played, "a customer comes in")
	t.equal(Sound.track, &"counter", "the music of the counter")
	_press(_counter, "%Action")
	t.equal(Sound.track, &"making", "the quiet music while a drink is made")
	_counter.leave_drink()
	t.equal(Sound.track, &"counter", "back at the counter")
	_press(_counter, "%Action")
	for i in 900:
		await t.tree.process_frame
		if _flow.station() != null:
			_flow.station()._finish(1.0 if _flow.current_step() != &"tamp" else 0.2, _flow.station()._assist_values())
		elif _counter.state == Counter.State.READY:
			break
	t.check(&"good" in _played and &"not_yet" in _played, "a step says how it went: %s" % [_played])
	t.check(&"cup_down" in _played, "the cup comes to the counter")
	t.equal(Sound.track, &"counter", "and the music with it")
	_played.clear()
	_press(_counter, "%Action")
	await _frames(t, 180)
	t.check(&"sip" in _played, "the customer drinks")
	var stars := _played.filter(func(id: StringName) -> bool: return id.begins_with("star_"))
	t.equal(stars.size(), _counter._stars._stars, "one sound for each star: %s" % [stars])
	_played.clear()
	_press(_counter, "%BookButton")
	_press(_main.get_node("%RecipeBook"), "%NextPage")
	await _frames(t, 10)
	_press(_main.get_node("%RecipeBook"), "%NextPage")
	await _frames(t, 2)
	t.equal(_played, [&"page", &"page"] as Array[StringName], "the pages of the book")
	await _close(t)


# --- Settings ---

func _bus(name: StringName) -> int:
	return AudioServer.get_bus_index(name)


func test_buses_and_settings(t: TestContext) -> void:
	for name: StringName in [&"Music", &"SFX", &"Ambience"]:
		t.check(_bus(name) > 0, "the bus %s" % name)
		t.equal(AudioServer.get_bus_send(_bus(name)), &"Master", "%s goes to Master" % name)
	var settings := Settings.new()
	t.equal([settings.sounds, settings.music], [2, 2], "Medium is the default")
	var last := -1.0
	for level in Settings.VOLUMES.size():
		settings.sounds = level
		settings.music = Settings.VOLUMES.size() - 1 - level
		settings.apply_volumes()
		var loud := AudioServer.get_bus_volume_linear(_bus(&"SFX"))
		t.check(loud > last, "%s is louder than the one before" % Settings.VOLUMES[level])
		last = loud
		t.equal(AudioServer.is_bus_mute(_bus(&"SFX")), level == 0, "sounds: Off is silent")
		t.equal(AudioServer.is_bus_mute(_bus(&"Ambience")), level == 0, "the room belongs to the sounds")
		t.equal(AudioServer.is_bus_mute(_bus(&"Music")), settings.music == 0, "music is on its own")
	t.near(last, 1.0, 0.0001, "High is the full level")
	t.near(AudioServer.get_bus_volume_linear(0), 1.0, 0.0001, "Master stays as it is")
	Settings.new().apply_volumes()


func test_old_settings_keep_their_volume(t: TestContext) -> void:
	var cases: Dictionary[String, Array] = {
		"{\"volume\": 1}": [1, 1], "{\"volume\": 0, \"assist\": true}": [0, 0], "{\"volume\": 1, \"music\": 3}": [1, 3],
		"{\"sounds\": 0, \"music\": 1, \"volume\": 3}": [0, 1], "{\"sounds\": 9, \"music\": \"x\"}": [2, 2], "{\"volume\": 1.5}": [2, 2],
	}
	for text in cases:
		var file := FileAccess.open(SETTINGS, FileAccess.WRITE)
		file.store_string(text)
		file.close()
		var settings := Settings.new()
		settings.path = SETTINGS
		settings.load_file()
		t.equal([settings.sounds, settings.music], cases[text], text)
		settings.save()
		var saved: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(SETTINGS))
		t.check(saved.has("sounds") and saved.has("music") and not saved.has("volume"), "the new file has the new names")
	DirAccess.remove_absolute(SETTINGS)


func test_the_panel_changes_both(t: TestContext) -> void:
	await _open(t)
	_main.open_settings()
	var panel := _main.get_node("%SettingsPanel")
	for kind: String in ["Sounds", "Music"]:
		for level in Settings.VOLUMES.size():
			var button := panel.get_node("%%%s%d" % [kind, level]) as Button
			t.equal(button.accessibility_name, "%s: %s" % [kind, Settings.VOLUMES[level]], "a name for a screen reader")
			t.equal(button.focus_mode, Control.FOCUS_ALL, "the keyboard reaches it")
			t.equal(button.button_pressed, level == 2, "%s %d shows the setting" % [kind, level])
	(panel.get_node("%Music0") as Button).button_pressed = true
	(panel.get_node("%Sounds3") as Button).button_pressed = true
	t.check(AudioServer.is_bus_mute(_bus(&"Music")) and not AudioServer.is_bus_mute(_bus(&"SFX")), "at once")
	var saved := Settings.new()
	saved.path = SETTINGS
	saved.load_file()
	t.equal([saved.sounds, saved.music], [3, 0], "and saved")
	await _close(t)


## Sound never carries information alone: with all of it off, Assist makes all drinks.
func test_a_muted_game_makes_all_drinks(t: TestContext) -> void:
	await _open(t)
	_main.settings.sounds = 0
	_main.settings.music = 0
	_main.settings.apply_volumes()
	_flow.assist = true
	var players := Sound.get_child_count()
	_press(_main, "%Start")
	for drink in Content.drinks():
		await _frames(t, 60)
		_press(_counter, "%Action")
		for i in 1200:
			await t.tree.process_frame
			if _flow.is_choosing_milk():
				(_flow.get_node("%Milks").get_child(0) as Button).pressed.emit()
			elif _flow.station() != null:
				_flow.station().assist_button().pressed.emit()
			elif _counter.state == Counter.State.READY:
				break
		t.equal(_counter.state, Counter.State.READY, drink.id + " is ready")
		_press(_counter, "%Action")
		await _frames(t, 90)
		t.equal(_counter.state, Counter.State.RESULT, drink.id + ": the result shows")
		_press(_counter, "%Action")
	t.equal(Sound.get_child_count(), players, "no new players after %d drinks" % Content.drinks().size())
	t.equal(Sound.sounding(), [] as Array[StringName], "and no loop")
	await _close(t)
