extends Node2D
# Feel test 2: steam the milk. Press = steam on, drag = move the wand (relative), release = steam off.
# Heights are 0..1 of the jug inside, x is -1..1 from the jug centre.

const JUG := Vector2(400, 470)
const HEAT := 5.0                 # degrees per second
const GOOD := Vector2(60, 65)
const AIR_DEPTH := 0.07           # the tip adds air when it is less than this below the surface
const AIR_RATE := 0.075
const ROLL_DEPTH := Vector2(0.05, 0.30)
const ROLL_SIDE := Vector2(0.25, 0.80)
const SMOOTHING_RATE := 0.30
const START := Vector2(0.0, 0.80)

var tip := START
var touch := -1
var grab := Vector2.ZERO
var temp := 4.0
var air := 0.0
var coarse := 0.0
var turn := 0.0
var clock := 0.0
var hiss := 0.0
var roll := 0.0
var screech := 0.0
var milk: ColorRect
var over: Node2D
var word: Label
var numbers: Label
var players: Array[AudioStreamPlayer] = []
var logged := ""


func _ready() -> void:
	milk = ColorRect.new()
	milk.size = JUG
	milk.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://milk.gdshader")
	milk.material = mat
	add_child(milk)
	over = Node2D.new()
	over.draw.connect(_draw_over)
	add_child(over)
	word = _label(32)
	word.autowrap_mode = TextServer.AUTOWRAP_WORD
	word.size.x = 280
	numbers = _label(28)
	var ui := get_parent().get_script() as GDScript
	ui.call("button", self, "New milk", Vector2(24, 250), reset)
	for kind in 3:
		var p := AudioStreamPlayer.new()
		p.stream = _noise_loop(kind)
		p.volume_db = -60.0
		add_child(p)
		players.append(p)
	print("[Steam] ready")


func _label(size: int) -> Label:
	var l := Label.new()
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", Color("5a3522"))
	add_child(l)
	return l


func reset() -> void:
	tip = START
	touch = -1
	temp = 4.0
	air = 0.0
	coarse = 0.0


# One second of looped noise: 0 = airy hiss, 1 = low rolling rumble, 2 = screech.
func _noise_loop(kind: int) -> AudioStreamWAV:
	var rate := 22050
	var data := PackedByteArray()
	data.resize(rate * 2)
	var low := 0.0
	var rng := RandomNumberGenerator.new()
	rng.seed = 7 + kind
	for i in rate:
		var n := rng.randf_range(-1.0, 1.0)
		low = lerpf(low, n, [0.5, 0.05, 0.3][kind])
		var t := float(i) / rate
		var s := 0.0
		match kind:
			0: s = (n - low) * 0.5
			1: s = low * (2.2 + 0.8 * sin(TAU * 6.0 * t))
			2: s = 0.25 * signf(sin(TAU * 1900.0 * t + 3.0 * sin(TAU * 40.0 * t))) * (0.6 + 0.4 * n) + low * 0.2
		data.encode_s16(i * 2, int(clampf(s, -1.0, 1.0) * 20000.0))
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = rate
	wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
	wav.loop_end = rate
	wav.data = data
	return wav


func origin() -> Vector2:
	return Vector2(get_viewport_rect().size.x * 0.5 - JUG.x * 0.5, 190)


func level() -> float:
	return 0.45 + air


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		var t := event as InputEventScreenTouch
		if t.pressed and touch == -1:
			touch = t.index
			grab = _to_jug(t.position) - tip
			for p in players:
				if not p.playing:
					p.play()
		elif not t.pressed and t.index == touch:
			touch = -1
			print("[Steam] stop temp=%.1f foam=%.3f coarse=%.2f" % [temp, air, coarse])
	elif event is InputEventScreenDrag and (event as InputEventScreenDrag).index == touch:
		tip = (_to_jug((event as InputEventScreenDrag).position) - grab).clamp(Vector2(-0.9, 0.04), Vector2(0.9, 0.85))


func _to_jug(screen: Vector2) -> Vector2:
	var p := (screen - origin()) / JUG
	return Vector2(p.x * 2.0 - 1.0, 1.0 - p.y)


func _process(delta: float) -> void:
	var dt := minf(delta, 0.1)
	clock += dt
	var on := touch != -1
	var depth := level() - tip.y
	var off := absf(tip.x)
	var wants := Vector3.ZERO # hiss, roll, screech
	if on and depth > -0.03:
		wants.x = 1.0 - smoothstep(AIR_DEPTH - 0.02, AIR_DEPTH + 0.01, depth)
		var beside := smoothstep(ROLL_SIDE.x - 0.12, ROLL_SIDE.x, off) * (1.0 - smoothstep(ROLL_SIDE.y, ROLL_SIDE.y + 0.1, off))
		wants.y = beside * smoothstep(0.0, ROLL_DEPTH.x, depth) * (1.0 - smoothstep(ROLL_DEPTH.y, ROLL_DEPTH.y + 0.08, depth))
		wants.z = (1.0 - wants.y) * (1.0 - wants.x)
	var ease := 1.0 - exp(-dt / 0.18)
	hiss = lerpf(hiss, wants.x, ease)
	roll = lerpf(roll, wants.y, 1.0 - exp(-dt / 0.45)) # milk has mass: it speeds up and slows down
	screech = lerpf(screech, wants.z, ease)
	turn += roll * 7.0 * dt
	if on and depth > -0.03:
		temp = minf(95.0, temp + HEAT * dt)
		air = minf(0.30, air + AIR_RATE * hiss * dt)
		# Air at the very surface makes large bubbles; a roll breaks them into silk.
		coarse += (hiss * (0.55 if depth < 0.02 else 0.22) * (1.0 - 0.5 * roll) + screech * 0.08) * dt
		coarse = clampf(coarse - SMOOTHING_RATE * roll * (1.0 - 0.9 * hiss) * dt, 0.0, 1.0)
	var mix := [hiss * 0.7, roll * 0.8, screech * 0.35]
	for i in 3:
		players[i].volume_db = linear_to_db(maxf(0.001, float(mix[i])))
	var o := origin()
	milk.position = o
	var m := milk.material as ShaderMaterial
	m.set_shader_parameter("level", level())
	m.set_shader_parameter("foam", air * 1.25)
	m.set_shader_parameter("coarse", coarse)
	m.set_shader_parameter("roll", roll)
	m.set_shader_parameter("hiss", hiss)
	m.set_shader_parameter("screech", screech)
	m.set_shader_parameter("turn", turn)
	m.set_shader_parameter("clock", clock)
	m.set_shader_parameter("scald", smoothstep(68.0, 80.0, temp))
	m.set_shader_parameter("tip", Vector2(tip.x * 0.5 + 0.5, 1.0 - tip.y))
	_words(on, depth)
	queue_redraw()
	over.queue_redraw()


func _words(on: bool, depth: float) -> void:
	var state := "Hold and drag to steam"
	if on and depth <= -0.03:
		state = "Too high: the steam misses the milk"
	elif on and hiss > 0.5:
		state = "Hiss: adding air" if depth >= 0.02 else "Splutter: large bubbles"
	elif on and roll > 0.5:
		state = "Rolling: the foam gets silky"
	elif on and screech > 0.5:
		state = "Screech: move up and to the side"
	elif not on and temp > 40.0:
		state = "Good heat" if temp >= GOOD.x and temp <= GOOD.y else ("Too hot" if temp > GOOD.y else "Not hot yet")
	if state != logged:
		logged = state
		print("[Steam] %s temp=%.1f" % [state, temp])
	word.text = state
	word.position = origin() + Vector2(JUG.x + 170, -20)
	var texture := "silky" if coarse < 0.15 else ("soft" if coarse < 0.4 else "large bubbles")
	numbers.text = "%d °C\nFoam %d %%\nTexture:\n%s" % [roundi(temp), roundi(air * 220.0), texture]
	numbers.position = origin() + Vector2(JUG.x + 170, 180)


func _draw() -> void:
	var o := origin()
	draw_rect(Rect2(0, o.y + JUG.y + 14, get_viewport_rect().size.x, 200), Color("b98a63"))
	var steel := PackedVector2Array([o + Vector2(-52, -26), o + Vector2(-14, 6), o + Vector2(-18, JUG.y + 18),
		o + Vector2(JUG.x + 18, JUG.y + 18), o + Vector2(JUG.x + 14, -8), o + Vector2(JUG.x + 4, -14)])
	draw_arc(o + Vector2(JUG.x + 8, JUG.y * 0.45), 92.0, -1.3, 1.3, 24, Color("9d9791"), 24.0, true)
	draw_colored_polygon(steel, Color("b9b3ab"))
	draw_line(o + Vector2(-9, 10), o + Vector2(-9, JUG.y + 8), Color("e8e3da"), 6.0, true)


func _draw_over() -> void:
	var o := origin()
	var t := o + Vector2((tip.x * 0.5 + 0.5) * JUG.x, (1.0 - tip.y) * JUG.y)
	var shake := Vector2(sin(clock * 90.0), cos(clock * 77.0)) * 2.0 * screech
	var top := Vector2(t.x + 46.0, -10.0)
	var surface := o.y + (1.0 - level()) * JUG.y
	# The part of the wand in the milk is drawn paler.
	var cut := t.lerp(top, clampf((t.y - surface) / (t.y - top.y), 0.0, 1.0))
	over.draw_line(top + shake, cut + shake, Color("8d8781"), 18.0, true)
	over.draw_line(top + shake + Vector2(-3, 0), cut + shake + Vector2(-3, 0), Color("ded9d1"), 6.0, true)
	if t.y > surface:
		over.draw_line(cut + shake, t + shake, Color(0.55, 0.47, 0.40, 0.55), 18.0, true)
	over.draw_circle(t + shake, 13.0, Color("6f655d", 0.8 if t.y > surface else 1.0), true, -1.0, true)
	# steam wisps
	if touch != -1:
		for i in 5:
			var k := fposmod(clock * 0.6 + i * 0.2, 1.0)
			var p := Vector2(o.x + JUG.x * (0.2 + 0.15 * i) + sin(clock * 2.0 + i) * 14.0, surface - 20.0 - k * 150.0)
			over.draw_circle(p, 14.0 + 26.0 * k, Color(1, 0.98, 0.94, 0.20 * (1.0 - k)))
	# thermometer: 0 to 80 degrees
	var th := Rect2(o + Vector2(JUG.x + 116, 20), Vector2(26, JUG.y - 60))
	var y_of := func(deg: float) -> float: return th.end.y - th.size.y * clampf(deg / 80.0, 0.0, 1.0)
	over.draw_rect(th.grow(8), Color("8a5a3c"))
	over.draw_rect(th, Color("fbf1de"))
	over.draw_rect(Rect2(th.position.x - 16, y_of.call(GOOD.y) as float, 58, (y_of.call(GOOD.x) as float) - (y_of.call(GOOD.y) as float)), Color("7da453"))
	over.draw_rect(Rect2(th.position.x + 5, y_of.call(temp) as float, 16, th.end.y - (y_of.call(temp) as float)), Color("c8452f"))
