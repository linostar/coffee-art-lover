class_name SteamStation
extends Station
## Steam the milk: add air at the surface, then go deeper to roll it silky, then stop in time.
##
## A press opens the steam, a drag moves the wand (relative, so the finger can be anywhere), and
## a release stops the steam and the heat. The place of the wand tip gives one Zone at a time, so
## no single place both adds air and makes it silky. SteamRules has the foam, the heat and the scores.
##
## Nothing is random: `seed` has no effect. The drink and the milk change the puzzle.

const JUG := Rect2(400, 202, 380, 406)
## A browser tab that was hidden can send one very long frame. It must not boil the milk.
const FRAME_MAX := 0.1

## The words change only after the wand is this long in a new zone.
const WORD_DELAY := 0.12
const WORDS: Dictionary[SteamRules.Zone, String] = {
	SteamRules.Zone.OFF: "", SteamRules.Zone.MISS: "Too high: go down into the milk", SteamRules.Zone.SPLUTTER: "Splutter! Big bubbles. A little deeper",
	SteamRules.Zone.HISS: "Hiss: adding air. Follow the milk up", SteamRules.Zone.ROLL: "Rolling: the foam gets silky",
	SteamRules.Zone.MIDDLE: "Screech! Move to the side to roll", SteamRules.Zone.WALL: "Screech! Move away from the wall",
	SteamRules.Zone.DEEP: "Screech! Too deep: go up a little",
}
## The last line, for each cause of SteamRules.fault().
const LINES: Dictionary[StringName, String] = {
	&"": "Sweet, silky milk. Lovely!",
	&"cold": "Not hot yet: hold to steam on.",
	&"cool": "Almost: a little more heat makes it sweet.",
	&"hot": "A little too hot: the milk is less sweet.",
	&"scalded": "Too hot: the milk loses its sweetness.",
	&"splutter": "Big bubbles: splutter at the surface. Go a little deeper.",
	&"torn": "Big bubbles: warm milk stayed at the surface. Go deeper at the mark.",
	&"no_roll": "Big bubbles: roll longer, deep and to the side.",
	&"thin": "Thin foam: add more air while the milk is cool.",
	&"much": "Too much foam: thick and dry. Stop the air at the line.",
}
const CUES: Dictionary[SteamRules.Zone, StringName] = {
	SteamRules.Zone.OFF: &"steam_off", SteamRules.Zone.MISS: &"steam_miss", SteamRules.Zone.SPLUTTER: &"steam_splutter", SteamRules.Zone.HISS: &"steam_hiss",
	SteamRules.Zone.ROLL: &"steam_roll", SteamRules.Zone.MIDDLE: &"steam_screech", SteamRules.Zone.WALL: &"steam_screech", SteamRules.Zone.DEEP: &"steam_screech",
}

## What the steam sounds like (see loops()).
const SOUNDS: Dictionary[SteamRules.Zone, StringName] = {
	SteamRules.Zone.MISS: &"steam_open", SteamRules.Zone.SPLUTTER: &"steam_splutter", SteamRules.Zone.HISS: &"steam_hiss", SteamRules.Zone.ROLL: &"steam_roll",
	SteamRules.Zone.MIDDLE: &"steam_screech", SteamRules.Zone.WALL: &"steam_screech", SteamRules.Zone.DEEP: &"steam_screech",
}

const STEEL_DARK := Color("584f4f")
const STEEL_LIGHT := Color("f5ecd9")
const BRASS := Color("c78f45")
const HEAT_RED := Color("b23a22")
## The wand hangs from the steam pipe of the machine at this height.
const PIPE_Y := 138.0
## The open part of the thermometer. The jug, the pipe and the board of the tube are baked in
## game/art/steam.webp (tools/paint/under_steam.gdshader), at the places of JUG, PIPE_Y and TUBE.
const TUBE := Rect2(916, 154, 30, 376)
const BULB := 15.0
const TUBE_MAX_C := 80.0

## The zone in words: `rules.zone` without its short changes.
var shown_zone := SteamRules.Zone.OFF
## The jug of milk, null before begin().
var rules: SteamRules

var _drink: Drink
var _milk: Milk
var _finger_at := Vector2.ZERO
var _zone_time := 0.0
## For the look only: eased 0 to 1.
var _hiss := 0.0
var _splutter := 0.0
var _roll := 0.0
var _screech := 0.0
var _turn := 0.0
var _clock := 0.0
var _steam: ColorRect

@onready var _stage: Control = %Stage
@onready var _over: Control = %Over
@onready var _surface: ShaderMaterial = (%Milk as ColorRect).material
@onready var _instruction: Label = %Instruction
@onready var _message: Label = %Message
@onready var _milk_name: Label = %MilkName
@onready var _texture: Label = %Texture
@onready var _fresh: Button = %Fresh
@onready var _done: Button = %Done


func _ready() -> void:
	Art.backdrop(self, &"steam")
	_surface.set_shader_parameter("brush", Art.picture(&"brush"))
	# The steam is over the milk, and under everything that the player reads.
	_steam = Art.live(_stage, Rect2(), preload("res://shaders/steam.gdshader"))
	_stage.move_child(_steam, 1)
	_over.draw.connect(_draw_over)
	_fresh.pressed.connect(_pour_fresh_milk)
	_done.pressed.connect(_on_done)


func _station_begin(params: Dictionary) -> void:
	_drink = params.get("drink")
	if _drink == null:
		_drink = Content.drink("latte")
	_milk = params.get("milk")
	if _milk == null:
		_milk = Content.milk("whole")
	_milk_name.text = _milk.name if _milk.foam >= 1.0 else _milk.name + ": foams less"
	_instruction.visible = not assist
	_message.visible = not assist
	_texture.visible = not assist
	_pour_fresh_milk()


func _station_input(event: InputEvent) -> void:
	var at: Vector2 = event.get("position")
	var touch := event as InputEventScreenTouch
	if touch == null:
		if rules.zone != SteamRules.Zone.OFF:
			var by := (at - _finger_at) / JUG.size
			rules.tip = (rules.tip + Vector2(by.x * 2.0, -by.y)).clamp(SteamRules.TIP_MIN, SteamRules.TIP_MAX)
			rules.zone = rules.zone_at_tip()
	elif touch.pressed:
		rules.zone = rules.zone_at_tip()
		# The words of a press are true at once.
		_show_zone()
	else:
		_stop_steam()
	_finger_at = at


func _station_advance(delta: float) -> void:
	delta = minf(delta, FRAME_MAX)
	rules.advance(delta)
	_clock += delta
	var ease_in := 1.0 - exp(-delta / 0.1)
	_hiss = lerpf(_hiss, float(rules.zone == SteamRules.Zone.HISS), ease_in)
	_splutter = lerpf(_splutter, float(rules.zone == SteamRules.Zone.SPLUTTER), ease_in)
	_screech = lerpf(_screech, float(rules.zone in [SteamRules.Zone.MIDDLE, SteamRules.Zone.WALL, SteamRules.Zone.DEEP]), ease_in)
	# The milk is heavy: it needs time to turn and to stop.
	_roll = lerpf(_roll, float(rules.zone == SteamRules.Zone.ROLL), 1.0 - exp(-delta / 0.35))
	_turn += _roll * 7.0 * delta
	_zone_time = 0.0 if rules.zone == shown_zone else _zone_time + delta
	if _zone_time >= WORD_DELAY:
		_show_zone()
	_refresh()


## Hot milk sounds a little higher.
func loops() -> Dictionary[StringName, Vector2]:
	if rules.zone == SteamRules.Zone.OFF:
		return {}
	return {SOUNDS[rules.zone]: Vector2(1.0, lerpf(0.94, 1.08, rules.temp_c / SteamRules.MAX_C))}


func _assist_values() -> Dictionary:
	return {"temp_c": (rules.good_c.x + rules.good_c.y) / 2.0, "foam": rules.target, "fault": &""}


func _stop_steam() -> void:
	if rules.zone == SteamRules.Zone.OFF:
		return
	rules.zone = SteamRules.Zone.OFF
	_show_zone()
	_refresh()


func _pour_fresh_milk() -> void:
	rules = SteamRules.new(_drink, _milk)
	shown_zone = SteamRules.Zone.OFF
	_zone_time = 0.0
	_refresh()


func _on_done() -> void:
	# With the steam on, the first press only stops it, so the player always sees the last line.
	if rules.zone != SteamRules.Zone.OFF:
		_stop_steam()
		return
	var fault := rules.fault(rules.temp_c, rules.foam, rules.coarse(), tolerance_scale)
	_finish(rules.quality(tolerance_scale), {"temp_c": rules.temp_c, "foam": SteamRules.foam_in_cup(rules.foam, rules.coarse()), "fault": fault})


# --- Words ---

func _show_zone() -> void:
	var zone := rules.zone
	shown_zone = zone
	_zone_time = 0.0
	feedback.emit(CUES[zone])


func verdict(celsius: float, amount: float, roughness: float) -> String:
	return LINES[rules.fault(celsius, amount, roughness, tolerance_scale)]


## The next useful move. Below the line, cool milk needs air. After that it needs a roll.
func _live_words() -> String:
	if rules.temp_c > rules.good_c.y:
		return "Too hot! Let go to stop the steam"
	if rules.temp_c >= rules.good_c.x:
		return "Hot enough: let go to stop the steam"
	var has_air := rules.foam >= rules.target - SteamRules.FOAM_WINDOW / 2.0
	if shown_zone in [SteamRules.Zone.SPLUTTER, SteamRules.Zone.HISS]:
		if has_air:
			return "Enough air: go deeper to roll"
		if rules.temp_c >= SteamRules.AIR_END_C:
			return "Too warm for new air: go deeper to roll"
	elif shown_zone != SteamRules.Zone.MISS and not has_air and rules.temp_c < SteamRules.AIR_END_C:
		return "Too deep for air: go up a little"
	return WORDS[shown_zone]


func _refresh() -> void:
	var is_used := rules.temp_c > SteamRules.START_C and not assist
	_done.visible = is_used
	_fresh.visible = is_used
	if rules.zone == SteamRules.Zone.OFF:
		_message.text = verdict(rules.temp_c, rules.foam, rules.coarse()) if is_used else "Hold to open the steam, and drag down into the milk."
	else:
		_message.text = _live_words()
	if rules.foam < 0.05:
		_texture.text = "No foam yet"
	elif rules.coarse() <= SteamRules.COARSE_WINDOW:
		_texture.text = "Foam: silky"
	elif rules.coarse() < 0.45:
		_texture.text = "Foam: soft"
	else:
		# New bubbles are no fault: a roll makes them silky.
		_texture.text = "Foam: fresh bubbles" if rules.bubbles > 2.0 * (rules.splashed + rules.torn) else "Foam: big bubbles"
	_surface.set_shader_parameter("level", rules.level())
	_surface.set_shader_parameter("foam", rules.foam * SteamRules.FOAM_RISE * 1.15)
	_surface.set_shader_parameter("coarse", rules.coarse())
	_surface.set_shader_parameter("large", clampf(rules.splashed / (SteamRules.SPLUTTER_LARGE * rules.foam), 0.0, 1.0) if rules.foam > 0.0 else 0.0)
	_surface.set_shader_parameter("roll", _roll)
	_surface.set_shader_parameter("hiss", _hiss)
	_surface.set_shader_parameter("splutter", _splutter)
	_surface.set_shader_parameter("screech", _screech)
	_surface.set_shader_parameter("turn", _turn)
	_surface.set_shader_parameter("clock", _clock)
	_surface.set_shader_parameter("scald", smoothstep(rules.good_c.y, 78.0, rules.temp_c))
	_surface.set_shader_parameter("tip", Vector2(rules.tip.x * 0.5 + 0.5, 1.0 - rules.tip.y))
	_show_steam()
	_over.queue_redraw()


# --- The picture. The room, the jug and the machine are baked, the milk is milk.gdshader. ---

func _draw_over() -> void:
	# A station can be in the tree for some frames before begin().
	if _drink == null:
		return
	_draw_foam_line()
	_draw_hiss()
	_draw_miss()
	_draw_splutter()
	_draw_wand()
	_draw_thermometer()


func _at_jug(point: Vector2) -> Vector2:
	return JUG.position + Vector2((point.x * 0.5 + 0.5) * JUG.size.x, (1.0 - point.y) * JUG.size.y)


func _surface_y() -> float:
	return _at_jug(Vector2(0, rules.level())).y


## Where the surface must be for this drink.
func foam_line_y() -> float:
	return _at_jug(Vector2(0, SteamRules.MILK_LEVEL + rules.target * SteamRules.FOAM_RISE)).y


func _draw_foam_line() -> void:
	var y := foam_line_y()
	var from := JUG.position.x - 26.0
	var step := (JUG.end.x + 8.0 - from) / 13.0
	for i in 13:
		Art.mark(_over, Vector2(from + i * step + 2.5, y), Vector2(from + (i + 0.52) * step, y))
	for grow: Array in [[5.0, Art.PAPER], [0.0, Art.BERRY]]:
		var more: float = grow[0]
		var tip_x := JUG.position.x - 22.0 + more * 1.6
		Art.fill(_over, [Vector2(tip_x, y), Vector2(tip_x - 27 - more * 2.4, y - 15 - more), Vector2(tip_x - 27 - more * 2.4, y + 15 + more)], grow[1] as Color)
	_over.draw_string(get_theme_default_font(), Vector2(20, y + 9), "%s foam" % _drink.name, HORIZONTAL_ALIGNMENT_RIGHT, 318, 28, Art.INK)


func _draw_wand() -> void:
	var at := _at_jug(rules.tip)
	at += Vector2(sin(_clock * 90.0), cos(_clock * 77.0)) * (2.5 * _screech + 3.5 * _splutter)
	var top := Vector2(at.x + 44.0, PIPE_Y)
	var surface := _surface_y()
	var cut := at.lerp(top, clampf((at.y - surface) / (at.y - top.y), 0.0, 1.0))
	_over.draw_line(top, cut, STEEL_DARK, 22.0, true)
	_over.draw_line(top, cut, Art.STEEL, 17.0, true)
	_over.draw_line(top + Vector2(-3.5, 0), cut + Vector2(-3.5, 0), STEEL_LIGHT, 5.0, true)
	if at.y > surface:
		# In the milk: paler, but still clear.
		_over.draw_line(cut, at, Color(STEEL_DARK, 0.62), 21.0, true)
		_over.draw_line(cut + Vector2(-3.5, 0), at + Vector2(-3.5, 0), Color(STEEL_LIGHT, 0.35), 5.0, true)
	# The slide on the pipe, and the tip with its hole.
	for ring: Array in [[19.0, Art.OAK_DARK], [17.0, BRASS], [9.0, STEEL_DARK]]:
		_over.draw_circle(top, ring[0] as float, ring[1] as Color, true, -1.0, true)
	_over.draw_circle(top + Vector2(-9, -9), 3.0, Art.HONEY, true, -1.0, true)
	for ring: Array in [[18.0, Art.PAPER], [15.0, STEEL_DARK], [6.5, Art.COFFEE]]:
		_over.draw_circle(at, ring[0] as float, ring[1] as Color, true, -1.0, true)
	_over.draw_circle(at + Vector2(-7, -8), 3.0, STEEL_LIGHT, true, -1.0, true)


## Soft steam rises from the milk while the wand is open. It ends under the words.
func _show_steam() -> void:
	var is_on := rules.zone not in [SteamRules.Zone.OFF, SteamRules.Zone.MISS]
	_steam.visible = is_on
	if is_on:
		var surface := _surface_y() + 6.0
		_steam.position = Vector2(_at_jug(rules.tip).x - 150.0, 116.0)
		_steam.size = Vector2(300.0, surface - 116.0)
		Art.set_value(_steam, &"amount", 0.34 + 0.30 * _hiss)
		Art.set_value(_steam, &"speed", 2.0)


## A hiss is calm and even: many thin lines beside the wand, and small waves that run away from it.
func _draw_hiss() -> void:
	if _hiss < 0.1:
		return
	var from := Vector2(_at_jug(rules.tip).x, _surface_y())
	for i in 8:
		var side := (i - 3.5) * 15.0
		var part := fposmod(_clock * 2.4 + i * 0.41, 1.0)
		var foot := from + Vector2(side + signf(side) * 16.0, -8.0 - 26.0 * part)
		_over.draw_line(foot, foot + Vector2(side * 0.22, -36.0), Color(Art.MILK, _hiss * sqrt(sin(part * PI))), 3.5, true)
	for i in 3:
		var part := fposmod(_clock * 0.9 + i / 3.0, 1.0)
		for side: float in [-1.0, 1.0]:
			var x := from.x + side * (24.0 + 62.0 * part)
			if x > JUG.position.x + 8.0 and x < JUG.end.x - 8.0:
				_over.draw_arc(Vector2(x - side * 9.0, from.y + 5.0), 12.0, -PI / 2.0 - side * 0.2, -PI / 2.0 + side * 1.1, 8, Color(Art.STAR_EDGE, 0.8 * _hiss * (1.0 - part)), 3.0, true)


## Steam that misses the milk shoots out of the wand.
func _draw_miss() -> void:
	if rules.zone != SteamRules.Zone.MISS:
		return
	var at := _at_jug(rules.tip)
	for i in 5:
		var way := Vector2.from_angle(PI / 2.0 + (i - 2) * 0.28)
		var out := 26.0 + 10.0 * fposmod(_clock * 8.0 + i * 0.4, 1.0)
		Art.stroke(_over, at + way * out, at + way * (out + 34.0), 7.0, Color(Art.MILK, 0.85))


## Drops of milk jump out of the jug: only a splutter does this.
func _draw_splutter() -> void:
	if _splutter < 0.1:
		return
	var from := Vector2(_at_jug(rules.tip).x, _surface_y())
	for i in 10:
		var part := fposmod(_clock * 1.9 + i * 0.37, 1.0)
		var side := (i - 4.5) * 30.0
		var at := from + Vector2(side * part, -4.0 * part * (1.0 - part) * (70.0 + 13.0 * (i * 7 % 5)))
		var radius := (6.0 + i * 3 % 7) * _splutter
		_over.draw_circle(at, radius + 3.0, Art.STAR_EDGE, true, -1.0, true)
		_over.draw_circle(at, radius, Art.MILK, true, -1.0, true)
		_over.draw_circle(at - Vector2(0.3, 0.3) * radius, radius * 0.3, Color.WHITE, true, -1.0, true)


func fluid_y() -> float:
	return _tube_y(rules.temp_c)


## The red column, with its round top.
func column() -> Rect2:
	return Rect2(TUBE.get_center().x - 8, fluid_y(), 16, TUBE.end.y + 2 - fluid_y())


## The top and the bottom of the good zone.
func good_zone() -> Vector2:
	return Vector2(_tube_y(rules.good_c.y), _tube_y(rules.good_c.x))


func air_mark_y() -> float:
	return _tube_y(SteamRules.AIR_END_C)


func _draw_thermometer() -> void:
	var font := get_theme_default_font()
	var is_good := rules.temp_c >= rules.good_c.x and rules.temp_c <= rules.good_c.y
	# The good zone is a green flag with a bracket, so its shape shows it without the colour.
	var zone_top := good_zone().x
	var zone_end := good_zone().y
	_over.draw_rect(Rect2(TUBE.position.x - 2, zone_top, TUBE.size.x + 4, zone_end - zone_top), Art.GOOD)
	var fluid := fluid_y()
	var middle := TUBE.get_center().x
	_over.draw_circle(Vector2(middle, TUBE.end.y + 2), BULB, HEAT_RED, true, -1.0, true)
	var red := column()
	_over.draw_circle(red.position + Vector2(8, 8), 8.0, HEAT_RED, true, -1.0, true)
	_over.draw_rect(red.grow_side(SIDE_TOP, -8), HEAT_RED)
	_over.draw_rect(Rect2(middle - 5, fluid + 9, 3.5, TUBE.end.y - fluid - 6), Color(Art.sunny(HEAT_RED), 0.8))
	_over.draw_circle(Vector2(middle - 5, TUBE.end.y - 3), 3.5, Art.sunny(HEAT_RED), true, -1.0, true)
	var left := TUBE.end.x + 20
	Art.stroke(_over, Vector2(left, zone_top), Vector2(left + 14, zone_top), 6.0, Art.GOOD)
	Art.stroke(_over, Vector2(left, zone_end), Vector2(left + 14, zone_end), 6.0, Art.GOOD)
	Art.stroke(_over, Vector2(left + 15, zone_top), Vector2(left + 15, zone_end), 6.0, Art.GOOD)
	_over.draw_string(font, Vector2(left + 26, (zone_top + zone_end) / 2.0 + 10), "Stop: %d to %d °C" % [rules.good_c.x, rules.good_c.y], HORIZONTAL_ALIGNMENT_LEFT, -1, 28, Art.INK)
	var warm := air_mark_y()
	for x: float in [TUBE.position.x - 2, TUBE.position.x + 21, left + 2]:
		Art.stroke(_over, Vector2(x, warm), Vector2(x + 11, warm), 5.0, Art.INK)
	_over.draw_string(font, Vector2(left + 26, warm + 9), "No air above %d °C" % SteamRules.AIR_END_C, HORIZONTAL_ALIGNMENT_LEFT, -1, 26, Art.INK)
	# The pointer and the number move with the heat.
	for grow: Array in [[4.0, Art.PAPER], [0.0, Art.INK]]:
		var more: float = grow[0]
		var tip_x := TUBE.position.x - 4.0 + more * 1.4
		Art.fill(_over, [Vector2(tip_x, fluid), Vector2(tip_x - 26 - more * 2.4, fluid - 14 - more), Vector2(tip_x - 26 - more * 2.4, fluid + 14 + more)], grow[1] as Color)
	_over.draw_string(font, Vector2(left + 26, TUBE.end.y + 4), "%d °C" % (floori(rules.temp_c) if rules.temp_c < rules.good_c.y else ceili(rules.temp_c)), HORIZONTAL_ALIGNMENT_LEFT, -1, 44, Art.GOOD if is_good else Art.INK)


func _tube_y(celsius: float) -> float:
	return TUBE.end.y - TUBE.size.y * clampf(celsius / TUBE_MAX_C, 0.0, 1.0)
