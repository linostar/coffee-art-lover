extends Node
## Autoload. All that the player hears: effects, loops, music and the quiet room of the shop.
## The files are made by tools/audio/make.py, and an id is the name of a file in game/audio/.
##
## Nothing plays before the first touch or key, because a browser does not permit it. While the tree is paused
## (a page is open, the phone is upright) the loops are silent and the music is quieter. When the window is not in
## front, all is silent.
## The volume of a loop and of a track goes in small steps in _process(), so nothing clicks, and a new wish in the
## middle of a change needs no special case.
## In a browser, effects are samples of the browser, which play exactly, also in a slow frame. Loops are streams,
## because a sample plays the whole file, guard samples too: a gap and a click at each turn. Music and ambience
## are streams, because a whole track as a sample would stop the game for a second.

## An effect starts to play.
signal played(id: StringName)

const FOLDER := "res://audio/"
## Effects at the same time. One more takes the player of the oldest one.
const PLAYERS := 8
## The same effect again within this time is left out.
const GAP := 0.05
## Things never sound exactly the same two times. Effects with a note always do.
const JITTER := 0.05
const TUNED: Array[StringName] = [&"good", &"not_yet", &"star_1", &"star_2", &"star_3", &"door_bell", &"scale"]
## Seconds from silent to full.
const LOOP_FADE := 0.1
const MUSIC_FADE := 2.5
const DUCK_FADE := 0.5
## The part of the music that stays in a pause.
const DUCKED := 0.45


## Something that goes on until it is told to stop.
class Voice:
	var player: AudioStreamPlayer
	## What is wanted, and what plays now, 0 to 1.
	var level := 0.0
	var now := 0.0


## Browsers wait for the first input of the player, and so do all platforms.
var is_unlocked := false
## The wanted music.
var track := &""

var _effects: Dictionary[StringName, AudioStream] = {}
var _loops: Dictionary[StringName, Voice] = {}
var _tracks: Dictionary[StringName, Voice] = {}
var _ambience := Voice.new()
var _players: Array[AudioStreamPlayer] = []
var _next := 0
var _last: Dictionary[StringName, float] = {}
var _clock := 0.0
var _duck := 1.0
var _last_frame := -1
## The browser needs a moment to unpack a sample, so each effect is made ready in a frame of the title.
var _to_prepare: Array[AudioStream] = []
## Without an audio device (headless runs) nothing is mixed, and a player would never end.
var _is_silent := AudioServer.get_driver_name() == "Dummy" and not OS.has_feature("movie")


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	for file in ResourceLoader.list_directory(FOLDER + "sfx"):
		_effects[StringName(file.get_basename())] = load(FOLDER + "sfx/" + file)
	for file in ResourceLoader.list_directory(FOLDER + "loops"):
		var voice := _voice("loops/" + file, &"SFX")
		voice.player.playback_type = AudioServer.PLAYBACK_TYPE_STREAM
		_loops[StringName(file.get_basename())] = voice
	for file in ResourceLoader.list_directory(FOLDER + "music"):
		var voice := _voice("music/" + file, &"Music")
		voice.player.playback_type = AudioServer.PLAYBACK_TYPE_STREAM
		_tracks[StringName(file.get_basename())] = voice
	_ambience = _tracks[&"ambience"]
	_tracks.erase(&"ambience")
	_ambience.player.bus = &"Ambience"
	_ambience.level = 1.0
	for i in PLAYERS:
		var player := AudioStreamPlayer.new()
		player.bus = &"SFX"
		add_child(player)
		_players.append(player)
	if OS.has_feature("web"):
		_to_prepare.assign(_effects.values())
	get_tree().node_added.connect(_on_node_added)


func _voice(file: String, bus: StringName) -> Voice:
	var voice := Voice.new()
	voice.player = AudioStreamPlayer.new()
	voice.player.stream = load(FOLDER + file)
	voice.player.bus = bus
	add_child(voice.player)
	return voice


## Plays an effect one time.
func play(id: StringName, pitch := 1.0) -> void:
	if not _effects.has(id):
		push_error("Sound: there is no effect '%s' in %ssfx/" % [id, FOLDER])
		return
	if not is_unlocked or _clock - _last.get(id, -GAP) < GAP:
		return
	_last[id] = _clock
	_last_frame = Engine.get_process_frames()
	played.emit(id)
	if _is_silent:
		return
	var player := _players[_next]
	_next = (_next + 1) % PLAYERS
	player.stream = _effects[id]
	player.pitch_scale = pitch if id in TUNED else pitch * randf_range(1.0 - JITTER, 1.0 + JITTER)
	player.play()


## Lets a loop go on at `level` (0 to 1) until the next call. Level 0 stops it.
func loop(id: StringName, level: float, pitch := 1.0) -> void:
	if not _loops.has(id):
		push_error("Sound: there is no loop '%s' in %sloops/" % [id, FOLDER])
		return
	var voice := _loops[id]
	voice.level = clampf(level, 0.0, 1.0)
	if voice.level > 0.0:
		voice.player.pitch_scale = maxf(pitch, 0.01)


## Changes the music with a crossfade.
func music(id: StringName) -> void:
	if not _tracks.has(id):
		push_error("Sound: there is no music '%s' in %smusic/" % [id, FOLDER])
		return
	track = id
	for other in _tracks:
		_tracks[other].level = 1.0 if other == id else 0.0


## The loops that can be heard now.
func sounding() -> Array[StringName]:
	return _loops.keys().filter(func(id: StringName) -> bool: return _loops[id].now > 0.0)


## How loud a track is now, 0 to 1.
func music_level(id: StringName) -> float:
	return _tracks[id].now * _duck


## The first input of the player.
func unlock() -> void:
	is_unlocked = true


func _input(event: InputEvent) -> void:
	if not is_unlocked and event.is_pressed():
		unlock()


func _notification(what: int) -> void:
	match what:
		NOTIFICATION_APPLICATION_FOCUS_OUT, NOTIFICATION_WM_WINDOW_FOCUS_OUT:
			AudioServer.set_bus_mute(0, true)
		NOTIFICATION_APPLICATION_FOCUS_IN, NOTIFICATION_WM_WINDOW_FOCUS_IN:
			AudioServer.set_bus_mute(0, false)


func _process(delta: float) -> void:
	_clock += delta
	if not _to_prepare.is_empty():
		AudioServer.register_stream_as_sample(_to_prepare.pop_back() as AudioStream)
	if not is_unlocked:
		return
	var is_paused := get_tree().paused
	for voice: Voice in _loops.values():
		_move(voice, 0.0 if is_paused else voice.level, delta / LOOP_FADE)
	_duck = move_toward(_duck, DUCKED if is_paused else 1.0, delta / DUCK_FADE)
	for voice: Voice in _tracks.values():
		_move(voice, voice.level, delta / MUSIC_FADE, _duck)
	_move(_ambience, _ambience.level, delta / MUSIC_FADE, _duck)


func _move(voice: Voice, goal: float, step: float, part := 1.0) -> void:
	if voice.now == 0.0 and goal == 0.0:
		return
	voice.now = move_toward(voice.now, goal, step)
	if _is_silent:
		return
	# In a crossfade the two together stay equally loud.
	voice.player.volume_linear = sin(voice.now * PI / 2.0) * part
	if voice.now == 0.0:
		voice.player.stop()
	elif not voice.player.playing:
		voice.player.play()


func _on_node_added(node: Node) -> void:
	var button := node as BaseButton
	if button != null and not button.pressed.is_connected(_on_button_pressed):
		button.pressed.connect(_on_button_pressed)


## Most buttons have the sound of a button. When the press does something with a sound of its own, that one
## is enough.
func _on_button_pressed() -> void:
	(func() -> void:
		if _last_frame != Engine.get_process_frames():
			play(&"button")
	).call_deferred()
