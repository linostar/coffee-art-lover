extends Node2D
# Feel test 1: latte pour. All positions in "cup units": the cup surface is the unit disc,
# +y is forward (away from the jug), so a heart points down.

const SIZE := 512               # simulation texture
const CUP := 262.0              # surface radius on screen, base units
const GRIP := Vector2(105, -125) # finger minus stream: the finger holds the jug, not the art
# Tuned constants
const FILL_START := 0.35
const FILL_LOW := Vector2(0.50, 0.58) # below x all milk sinks, above y a low pour stays on top
const FILL_RATE := 0.062        # cup volumes per second
const SINK_BOOST := 1.5         # a high pour fills the cup this much faster
const LAY_RATE := 0.34          # white surface per second (whole cup = PI)
const FLOW_DELAY := 0.12
const FLOW_RAMP := 0.25
const FOLLOW := 0.045           # s, jug lag behind the finger
const LIFT_SPEED := Vector2(0.7, 1.3) # forward speed that lifts the jug
const LIFT_LAG := 0.07
const LIFT_HOLD := 0.22         # s, the jug stays up through the turn of a pull-back-and-cut
const LOWER_LAG := 0.12
const THIN := 0.5               # a fast stream lays this part of the milk per second
const JET := Vector2(0.24, 0.50) # still stream, moving stream
const PUSH_TIME := Vector2(0.9, 1.6) # s after the press, strong jet fades to the still jet
const JET_RADIUS := 0.20
const CUT := 0.62               # part of the movement that a lifted stream gives to the surface
const CUT_RADIUS := 0.19
const PEN := 1.0
const PEN_RADIUS := 0.05
const STEP := 1.0 / 120.0

var views: Array[SubViewport] = []
var mats: Array[ShaderMaterial] = []
var cur := 0
var cup_view: ColorRect
var jug: Node2D
var hint: Label
var tool_button: Button
var pen := false
var touch := -1
var target := Vector2(0, -0.2)
var pos := target
var held := 0.0
var lift := 0.0
var up_for := 0.0
var forward := 0.0
var fill := FILL_START
var init_frames := 2
var white := 0.0
var flow := 0.0
var speed := 0.0                 # smoothed stream speed, sets the jet


func _ready() -> void:
	for i in 2:
		var vp := SubViewport.new()
		vp.size = Vector2i(SIZE, SIZE)
		vp.disable_3d = true
		vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
		vp.render_target_clear_mode = SubViewport.CLEAR_MODE_NEVER
		var rect := ColorRect.new()
		rect.size = Vector2(SIZE, SIZE)
		var mat := ShaderMaterial.new()
		mat.shader = preload("res://pour_sim.gdshader")
		rect.material = mat
		vp.add_child(rect)
		add_child(vp)
		views.append(vp)
		mats.append(mat)
	for i in 2:
		mats[i].set_shader_parameter("prev", views[1 - i].get_texture())
	cup_view = ColorRect.new()
	cup_view.size = Vector2.ONE * CUP * 2.4
	cup_view.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var view_mat := ShaderMaterial.new()
	view_mat.shader = preload("res://pour_view.gdshader")
	cup_view.material = view_mat
	add_child(cup_view)
	jug = Node2D.new()
	jug.draw.connect(_draw_jug)
	add_child(jug)
	var ui := CanvasLayer.new()
	add_child(ui)
	var main := get_parent().get_script() as GDScript
	main.call("button", ui, "New pour", Vector2(24, 250), reset)
	tool_button = main.call("button", ui, "Use pen", Vector2(24, 350), toggle_pen) as Button
	hint = Label.new()
	hint.position = Vector2(24, 460)
	hint.size = Vector2(300, 200)
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD
	hint.add_theme_font_size_override("font_size", 26)
	hint.add_theme_color_override("font_color", Color("5a3522"))
	ui.add_child(hint)
	reset()


func reset() -> void:
	fill = FILL_START
	init_frames = 2
	touch = -1
	pen = true
	toggle_pen()
	print("[Pour] reset")


func toggle_pen() -> void:
	pen = not pen
	tool_button.text = "Use jug" if pen else "Use pen"


func centre() -> Vector2:
	return Vector2(get_viewport_rect().size.x * 0.5, 372)


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		var t := event as InputEventScreenTouch
		if t.pressed and touch == -1:
			touch = t.index
			held = 0.0
			lift = 0.0
			forward = 0.0
			speed = 0.0
			up_for = 0.0
			target = to_cup(t.position)
			pos = target
		elif not t.pressed and t.index == touch:
			touch = -1
			_report()
	elif event is InputEventScreenDrag and (event as InputEventScreenDrag).index == touch:
		target = to_cup((event as InputEventScreenDrag).position)


func to_cup(screen: Vector2) -> Vector2:
	return ((screen - GRIP - centre()) / CUP).limit_length(0.94)


func _process(delta: float) -> void:
	cup_view.position = centre() - cup_view.size * 0.5
	var dt := minf(delta, 0.1)
	var before := pos
	white = 0.0
	flow = 0.0
	if touch != -1:
		held += dt
		pos = pos.lerp(target, 1.0 - exp(-dt / FOLLOW))
		var v := (pos - before) / dt
		forward = lerpf(forward, v.y, 1.0 - exp(-dt / LIFT_LAG))
		var want := 0.0 if pen else smoothstep(LIFT_SPEED.x, LIFT_SPEED.y, absf(forward))
		if want >= lift:
			up_for = LIFT_HOLD
		up_for -= dt
		speed = lerpf(speed, v.length(), 1.0 - exp(-dt / 0.15))
		lift = want if want > lift else lift if up_for > 0.0 else lerpf(lift, want, 1.0 - exp(-dt / LOWER_LAG))
		if not pen and fill < 1.0:
			flow = smoothstep(FLOW_DELAY, FLOW_DELAY + FLOW_RAMP, held)
			var near := smoothstep(FILL_LOW.x, FILL_LOW.y, fill)
			fill = minf(1.0, fill + FILL_RATE * flow * (1.0 - 0.5 * lift) * lerpf(SINK_BOOST, 1.0, near) * dt)
			white = flow * (1.0 - lift) * near * lerpf(1.0, THIN, smoothstep(0.6, 2.4, v.length()))
	# Each press starts with a push, so a second blob folds the first one (tulip). A long hold settles to a round blob.
	var push := maxf(smoothstep(0.1, 0.7, speed), 1.0 - smoothstep(PUSH_TIME.x, PUSH_TIME.y, held))
	if init_frames > 0:
		init_frames -= 1
		_simulate(func(m: ShaderMaterial) -> void:
			m.set_shader_parameter("init", true)
			m.set_shader_parameter("seed", randf() if init_frames == 1 else 0.0))
	elif touch != -1 and (flow > 0.0 or pen or lift > 0.0):
		var steps := clampi(ceili(maxf(dt / STEP, pos.distance_to(before) / 0.03)), 1, 12)
		var move := (pos - before) / steps
		_simulate(func(m: ShaderMaterial) -> void:
			m.set_shader_parameter("init", false)
			m.set_shader_parameter("steps", steps)
			m.set_shader_parameter("from_pos", before)
			m.set_shader_parameter("to_pos", pos)
			m.set_shader_parameter("area", LAY_RATE * white * dt / steps)
			m.set_shader_parameter("jet", Vector2(0, lerpf(JET.x, JET.y, push) * white * dt / steps))
			m.set_shader_parameter("jet_radius", JET_RADIUS)
			m.set_shader_parameter("drag", move * (PEN if pen else CUT * lift * smoothstep(0.0, 0.5, forward)))
			m.set_shader_parameter("drag_radius", PEN_RADIUS if pen else CUT_RADIUS)
			m.set_shader_parameter("lighten", flow * (1.0 - white) * (1.0 - lift) * 0.25 * dt))
	var vm := cup_view.material as ShaderMaterial
	vm.set_shader_parameter("surface", views[cur].get_texture())
	vm.set_shader_parameter("level", lerpf(0.86, 1.0, inverse_lerp(FILL_START, 1.0, fill)))
	vm.set_shader_parameter("milky", inverse_lerp(FILL_START, 1.0, fill))
	if pen:
		hint.text = "Drag the pen to pull the colours."
	elif fill < FILL_LOW.y:
		hint.text = "Hold to pour. The cup is low, so the milk sinks. Fill to the line."
	elif fill < 1.0:
		hint.text = "Now the foam stays on top. Hold still, wiggle, then push forward fast to cut."
	else:
		hint.text = "The cup is full. Use the pen, or start a new pour."
	queue_redraw()
	jug.queue_redraw()


func _simulate(setup: Callable) -> void:
	cur = 1 - cur
	setup.call(mats[cur])
	views[cur].render_target_update_mode = SubViewport.UPDATE_ONCE


# Reads the surface once per release (it stalls the GPU). The real station scores the art from this mask.
func _report() -> void:
	var t0 := Time.get_ticks_usec()
	var img := views[cur].get_texture().get_image()
	var read_ms := (Time.get_ticks_usec() - t0) / 1000.0
	img.resize(64, 64, Image.INTERPOLATE_BILINEAR)
	var mask := ""
	for y in 64:
		for x in 64:
			mask += "#" if img.get_pixel(x, y).r > 0.5 else "."
	print("[Pour] release fill=%.3f read_ms=%.2f mask=%s" % [fill, read_ms, mask])


func _draw() -> void:
	var c := centre()
	# saucer
	draw_circle(c + Vector2(8, 14), CUP * 1.25, Color(0.35, 0.2, 0.1, 0.18))
	draw_circle(c, CUP * 1.24, Color("d99f78"))
	draw_circle(c, CUP * 1.18, Color("e6b18a"))
	# fill gauge with the line where the foam starts to float
	var g := Rect2(c + Vector2(-CUP * 1.24 - 70, -150), Vector2(30, 300))
	draw_rect(g.grow(7), Color("8a5a3c"))
	draw_rect(g, Color("fbf1de"))
	draw_rect(Rect2(g.position.x, g.end.y - g.size.y * fill, g.size.x, g.size.y * fill), Color("b57a48"))
	draw_rect(Rect2(g.position.x - 14, g.end.y - g.size.y * FILL_LOW.y, g.size.x + 28, 5), Color("5a3522"))
	draw_circle(c + Vector2(10, 16), CUP * 1.12, Color(0.35, 0.2, 0.1, 0.22))


func _draw_jug() -> void:
	var level := lerpf(0.86, 1.0, inverse_lerp(FILL_START, 1.0, fill))
	var p := centre() + pos * CUP * level
	if touch == -1:
		p = centre() + Vector2(CUP * 1.45, 40) # parked beside the cup
	if pen:
		jug.draw_line(p + Vector2(8, 10), p + GRIP + Vector2(24, 24), Color(0.2, 0.1, 0.05, 0.2), 10.0, true)
		jug.draw_line(p, p + GRIP * 0.35, Color("b9b2a6"), 5.0, true)
		jug.draw_line(p + GRIP * 0.35, p + GRIP * 1.35, Color("8a5a3c"), 18.0, true)
		return
	# A low cup or a fast push means a high jug: longer stream, farther shadow, larger jug.
	var high := clampf(maxf(lift, 1.0 - smoothstep(FILL_LOW.x - 0.1, FILL_LOW.y, fill)), 0.0, 1.0)
	if touch == -1:
		high = 1.0
	var spout := p + Vector2(8, -14) - Vector2(-10, 26) * high
	var dir := GRIP.normalized()
	var side := dir.orthogonal()
	var grow := 1.0 + 0.10 * high
	var body := spout + dir * 104.0 * grow
	jug.draw_circle(body + Vector2(26, 44) * (0.5 + high), 74.0 * grow, Color(0.25, 0.12, 0.05, 0.16))
	if flow > 0.0:
		var w := lerpf(13.0, 7.0, high) * flow
		jug.draw_line(spout, p, Color("fff6e4"), w, true)
		jug.draw_circle(p, w * 0.62, Color("fffaf0"))
	jug.draw_line(body + dir * 66.0 * grow, body + dir * 122.0 * grow, Color("8f8a86"), 24.0, true)
	var lip := PackedVector2Array([spout, body + side * 62.0 * grow - dir * 30.0, body - side * 62.0 * grow - dir * 30.0])
	jug.draw_colored_polygon(lip, Color("c9c4bd"))
	jug.draw_circle(body, 74.0 * grow, Color("a9a49e"), true, -1.0, true)
	jug.draw_circle(body, 70.0 * grow, Color("d8d3cb"), true, -1.0, true)
	jug.draw_circle(body - dir * 4.0, 60.0 * grow, Color("f4ead8"), true, -1.0, true)
	jug.draw_line(spout + dir * 12.0, body - dir * 40.0, Color("f4ead8"), 12.0, true)
	jug.draw_arc(body, 65.0 * grow, 3.4, 4.9, 20, Color("fffdf7"), 5.0, true)
