class_name Art
extends RefCounted
## The painted look, for every screen.
## tools/paint/README.md says how to bake a picture.
##
## A painted screen has, from back to front:
##   1. backdrop(self, &"name")        the baked picture game/art/name.webp (and name_2, name_3)
##   2. live(_stage, area, shader)     moving things with their own shader (glass, steam)
##   3. layer(_stage, _draw_shapes)    flat shapes that change: they get bristles
##   4. layer(_stage, _draw_words, false)  text and numbers, without bristles
##   5. the Labels and Buttons of the scene: they get their look from theme.tres
## The backdrop has the paper grain. Do not add a second layer over the full screen: on a weak phone
## each one costs as much as the picture.
##
## A slow phone needs 0.1 s or more for a large picture, for a new shader or for a scene. So backdrop(),
## picture_rect() and warm_up() do one such job in each frame (see later()), at the title or behind the
## curtain between two stations. picture() loads at once: only for small things.
##
## What shows a rule (a level, a mark, a zone) is always live, from the constants of the rules.
## Nothing here takes a touch. A picture that is missing gives a plain colour and no error.

# --- Palette, by role. The painter has the same colours in tools/paint/paint.gdshaderinc. ---

## Text, needles, eyes.
const INK := Color("33190f")
## Cards, and text on dark things.
const PAPER := Color("fbf1de")
## A quiet line or an empty place on paper.
const PAPER_SHADE := Color("e6cfa9")
## The cut edge of a small paper.
const PAPER_EDGE := Color("bd8f69")
const PLASTER := Color("f1dab8")
const PLASTER_SHADE := Color("cca27d")
const OAK := Color("b07341")
const OAK_DARK := Color("6b3e27")
const TEAL := Color("4b766d")
const STEEL := Color("b0a79c")
const TERRA := Color("8a3f24")
## Only for the mark that the player must reach.
const BERRY := Color("832016")
## Only with a word or a check mark.
const GOOD := Color("3f7046")
const HONEY := Color("ffd582")
const CREMA := Color("d08a2c")
const COFFEE := Color("2b140c")
const MILK := Color("fff6e4")
const DISABLED := Color("d5b58f")
## The edge of a gold or crema shape on paper, which alone has too little contrast.
const STAR_EDGE := Color("7a4316")
## The colour of a shadow: a glaze, never black or grey.
const PLUM := Color("45211f")

## The pictures have 1.5 pixels for each unit of the 1280x720 stage.
const PIXELS := 1.5
## The middle of the stage.
const MIDDLE := Vector2(640, 360)

## The setting "Calm motion": nobody breathes, no dust, slow steam. Read it for every motion that is
## only decoration. set_calm() changes it.
static var is_calm := false
const STEAM := preload("res://shaders/steam.gdshader")
const CALM_STEAM := 0.3

static var _places: Dictionary[StringName, Rect2] = {}
## What later() still has to do: [owner, job].
static var _jobs: Array[Array] = []
static var _soft: GradientTexture2D
static var _card_shadow: StyleBoxFlat


static func set_calm(tree: SceneTree, on: bool) -> void:
	is_calm = on
	for part in tree.get_nodes_in_group(&"steam"):
		set_value(part as CanvasItem, &"speed", CALM_STEAM if on else 1.0)


## The baked picture game/art/<name>.webp, or null when it is missing.
static func picture(name: StringName) -> Texture2D:
	var path := _path(name)
	return load(path) as Texture2D if ResourceLoader.exists(path) else null


## Where a baked picture is, in units of the stage or from the origin of its thing. The BAKE lines of the
## painter are the source: `tools/paint/paint.sh --places` writes them to pictures.json. An unknown name
## gives an empty place.
static func place(name: StringName) -> Rect2:
	if _places.is_empty():
		var rows: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/pictures.json"))
		for key: String in rows:
			var row: Array = rows[key]
			_places[StringName(key)] = Rect2(row[0] as float, row[1] as float, row[2] as float, row[3] as float)
	return _places.get(name, Rect2())


## Does `job` in one of the next frames: one job in each frame, also in a pause, and none in the
## frame of the call. A job without its owner is left out.
static func later(owner: Node, job: Callable) -> void:
	var tree := Engine.get_main_loop() as SceneTree
	if not tree.process_frame.is_connected(_do_next_job):
		_jobs.append([tree, func() -> void: pass])
		tree.process_frame.connect(_do_next_job)
		if not tree.root.tree_exiting.is_connected(_forget_jobs):
			tree.root.tree_exiting.connect(_forget_jobs)
	_jobs.append([owner, job])


## True while later() has something to do.
static func is_busy() -> bool:
	return not _jobs.is_empty()


static func _do_next_job() -> void:
	var next: Array = _jobs.pop_front()
	while not is_instance_valid(next[0]) and not _jobs.is_empty():
		next = _jobs.pop_front()
	if is_instance_valid(next[0]):
		(next[1] as Callable).call()
	if _jobs.is_empty():
		(Engine.get_main_loop() as SceneTree).process_frame.disconnect(_do_next_job)


## A job that is still there when the engine stops makes it crash.
static func _forget_jobs() -> void:
	_jobs.clear()


## The browser makes a shader ready when it is first drawn, which takes 0.1 s on a slow phone. So the
## title draws a dot with each one, and a station does not wait for its own. The dots have a layer below
## all screens, where a page that opens does not hide them.
static func warm_up(parent: Node) -> void:
	var under := CanvasLayer.new()
	under.name = "WarmUp"
	under.layer = -1
	parent.add_child(under)
	for path in _shaders("res://shaders") + _shaders("res://scripts/stations"):
		later(under, _draw_dot.bind(under, path, &"rect"))
	# Polygons and lines are other programs than rectangles. "" = without a shader of our own.
	for path: String in ["", "res://shaders/paint.gdshader", "res://shaders/bed.gdshader"]:
		later(under, _draw_dot.bind(under, path, &"polygon"))
		later(under, _draw_dot.bind(under, path, &"line"))
	later(under, under.free)


static func _shaders(folder: String) -> Array[String]:
	var found: Array[String] = []
	for file in ResourceLoader.list_directory(folder):
		if file.ends_with("/"):
			found.append_array(_shaders(folder.path_join(file.trim_suffix("/"))))
		elif file.get_extension() == "gdshader":
			found.append(folder.path_join(file))
	return found


static func _draw_dot(under: CanvasLayer, path: String, shape: StringName) -> void:
	for old in under.get_children():
		old.free()
	var dot := Control.new()
	dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	dot.material = _material(load(path) as Shader) if path != "" else null
	dot.draw.connect(func() -> void:
		if shape == &"rect":
			dot.draw_rect(Rect2(0, 0, 4, 4), Color.WHITE)
		elif shape == &"polygon":
			dot.draw_colored_polygon([Vector2.ZERO, Vector2(4, 0), Vector2(4, 4)], Color.WHITE)
		else:
			dot.draw_line(Vector2.ZERO, Vector2(4, 4), Color.WHITE, 2.0, true))
	under.add_child(dot)


## Fills `owner` behind all its children. On a screen wider than the picture it goes on as in a
## mirror. Without the picture, and until it is loaded, it is `plain`.
static func backdrop(owner: Control, name: StringName, plain := PLASTER) -> Backdrop:
	var back := Backdrop.new(name, plain)
	back.name = "Backdrop"
	back.mouse_filter = Control.MOUSE_FILTER_IGNORE
	owner.add_child(back)
	back.material = _material(preload("res://shaders/backdrop.gdshader"))
	back.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	back.load_pictures()
	owner.move_child(back, 0)
	return back


## A baked picture at its place(). Without the picture it is empty.
static func picture_rect(parent: Control, name: StringName) -> TextureRect:
	var area := place(name)
	var rect := TextureRect.new()
	rect.name = String(name).to_pascal_case()
	rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(rect)
	rect.position = area.position
	rect.size = area.size
	if ResourceLoader.has_cached(_path(name)):
		rect.texture = picture(name)
	else:
		later(rect, func() -> void: rect.texture = picture(name))
	return rect


## A rectangle with a shader of res://shaders/, behind the children that `parent` has now. Set its
## values with set_value().
static func live(parent: Control, area: Rect2, shader: Shader) -> ColorRect:
	var rect := ColorRect.new()
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rect.material = _material(shader)
	if shader == STEAM:
		rect.add_to_group(&"steam")
		set_value(rect, &"speed", CALM_STEAM if is_calm else 1.0)
	parent.add_child(rect)
	parent.move_child(rect, 0)
	rect.position = area.position
	rect.size = area.size
	return rect


static func set_value(part: CanvasItem, key: StringName, value: Variant) -> void:
	(part.material as ShaderMaterial).set_shader_parameter(key, value)


## Calls `draw_it(layer)` in each redraw, over the children that `parent` has now. Call
## queue_redraw() on the result when something changed. Bristles are for shapes, not for text.
static func layer(parent: Control, draw_it: Callable, has_bristles := true) -> Control:
	var part := _part(parent, "Shapes" if has_bristles else "Words")
	part.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	if has_bristles:
		part.material = _material(preload("res://shaders/paint.gdshader"))
	part.draw.connect(draw_it.bind(part))
	return part


## A line like one touch of a brush: round ends, a little uneven, without a sharp corner.
static func stroke(on: CanvasItem, from: Vector2, to: Vector2, width: float, color: Color) -> void:
	if not from.is_equal_approx(to):
		fill(on, stroke_outline(from, to, width), color)


static func stroke_outline(from: Vector2, to: Vector2, width: float) -> PackedVector2Array:
	var along := (to - from).normalized()
	var side := along.orthogonal() * width / 2.0
	# A short stroke is nearly even. With the full wobble it looked like a bone.
	var rough := 0.14 * minf(1.0, from.distance_to(to) / (width * 8.0))
	const STEPS := 14
	const ROUND := 7
	var points := PackedVector2Array()
	for i in STEPS:
		var part := i / (STEPS - 1.0)
		points.append(from.lerp(to, part) + side * (0.86 + rough * sin(part * 7.0 + from.x)))
	_round_end(points, to, along * width * 0.45, ROUND)
	for i in STEPS:
		var part := 1.0 - i / (STEPS - 1.0)
		points.append(from.lerp(to, part) - side * (0.88 + 0.86 * rough * cos(part * 9.0 + from.y)))
	_round_end(points, from, along * width * -0.4, ROUND)
	return points


## Half an oval around `middle`, from the last point of `points` to the other side of the line.
static func _round_end(points: PackedVector2Array, middle: Vector2, out: Vector2, steps: int) -> void:
	var side := points[-1] - middle
	for i in range(1, steps):
		var turn := PI * i / steps
		points.append(middle + side * cos(turn) + out * sin(turn))


## The line that the player must reach. The paper edge makes it clear on every ground.
static func mark(on: CanvasItem, from: Vector2, to: Vector2, color := BERRY) -> void:
	stroke(on, from, to, 9.5, PAPER)
	stroke(on, from, to, 5.0, color)


## A flat shape with a smooth edge.
static func fill(on: CanvasItem, points: PackedVector2Array, color: Color) -> void:
	on.draw_colored_polygon(points, color)
	var edge := points.duplicate()
	edge.append(points[0])
	on.draw_polyline(edge, color, 1.2, true)


static func ellipse(on: CanvasItem, center: Vector2, radius: Vector2, color: Color) -> void:
	var points := PackedVector2Array()
	for i in 48:
		points.append(center + Vector2.from_angle(TAU * i / 48.0) * radius)
	fill(on, points, color)


## A scale of colours as one broad brush stroke, from left to right.
static func band(on: CanvasItem, area: Rect2, colors: PackedColorArray) -> void:
	var points := PackedVector2Array()
	var tones := PackedColorArray()
	var last := colors.size() - 1
	for i in colors.size() * 2:
		var k := i if i <= last else 2 * last + 1 - i
		var x := area.position.x + area.size.x * k / last
		var y := area.position.y + 1.5 * sin(k * 0.9) if i <= last else area.end.y + 1.5 * sin(k * 0.7 + 2.0)
		points.append(Vector2(x, y))
		tones.append(colors[k])
	on.draw_polygon(points, tones)
	# The dry ends of the stroke.
	for i in 5:
		var y := area.position.y + area.size.y * (i + 0.5) / 5.0
		var out := 3.0 + 3.0 * absf(sin(i * 2.3))
		var high := area.size.y / 5.0 - 1.5
		stroke(on, Vector2(area.position.x - out, y), Vector2(area.position.x + 4, y), high, colors[0])
		stroke(on, Vector2(area.end.x - 4, y), Vector2(area.end.x + out, y), high, colors[last])


## The paper card of the theme, for a place that is not a Panel or PanelContainer.
static func card(on: CanvasItem, area: Rect2) -> void:
	on.draw_style_box(ThemeDB.get_project_theme().get_stylebox(&"panel", &"PanelContainer"), area)


## The soft shadow of a live paper card that lies on something. Draw it before card(), with the same
## area. For a card of the scene, draw it in a layer behind that card.
static func card_shadow(on: CanvasItem, area: Rect2) -> void:
	if _card_shadow == null:
		_card_shadow = StyleBoxFlat.new()
		_card_shadow.bg_color = Color(PLUM, 0.36)
		_card_shadow.set_corner_radius_all(16)
		_card_shadow.shadow_color = _card_shadow.bg_color
		_card_shadow.shadow_size = 12
	on.draw_style_box(_card_shadow, Rect2(area.position + Vector2(8, 10), area.size - Vector2(4, 4)))


## A small paper tag for a word or two. The card of the theme needs more space than that.
static func tag(on: CanvasItem, middle: Vector2, half: Vector2) -> void:
	shadow(on, middle + Vector2(6, 9), half + Vector2(18, 17), 0.6)
	const ROUND := 6.0
	const CORNERS: Array[Vector2] = [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]
	var paper := PackedVector2Array()
	for i in 4:
		var from := middle + CORNERS[i] * (half - Vector2.ONE * ROUND)
		var to := middle + CORNERS[(i + 1) % 4] * (half - Vector2.ONE * ROUND)
		for step in 5:
			paper.append(from + Vector2.from_angle(CORNERS[i].angle() + (step - 2) * PI / 8.0) * ROUND)
		# Cut by hand: no side is quite straight.
		var steps := maxi(3, roundi(from.distance_to(to) / 14.0))
		for step in range(1, steps):
			paper.append(from.lerp(to, float(step) / steps) + (to - from).normalized().orthogonal() * (ROUND + 1.3 * sin(step * 1.9 + middle.x + i)))
	on.draw_colored_polygon(paper, PAPER)
	paper.append(paper[0])
	on.draw_polyline(paper, PAPER_EDGE, 2.5, true)


## A check mark on a round piece of paper, so that it is clear on every ground.
static func tick(on: CanvasItem, at: Vector2, radius := 21.0) -> void:
	ellipse(on, at, Vector2(radius, radius), TERRA)
	ellipse(on, at, Vector2(radius - 3.0, radius - 3.0), PAPER)
	var k := radius / 21.0
	stroke(on, at + Vector2(-9, 0) * k, at + Vector2(-3, 7) * k, 5.5 * k, INK)
	stroke(on, at + Vector2(-3, 7) * k, at + Vector2(9, -8) * k, 5.5 * k, INK)


## The soft shadow under a thing that moves. The light comes from the upper left, so draw it a
## little to the right of the thing and down.
static func shadow(on: CanvasItem, center: Vector2, radius: Vector2, strength := 0.55) -> void:
	_draw_soft(on, center, radius, Color(PLUM, strength))


## Warm light on a live thing, for a lamp or a sunny spot. Not around buttons.
static func light(on: CanvasItem, center: Vector2, radius: Vector2, strength := 0.5) -> void:
	_draw_soft(on, center, radius, Color(HONEY, strength))


## The sunny and the shaded side of a colour, as the painter mixes them.
static func sunny(color: Color) -> Color:
	return color.lerp(Color(1.0, 0.93, 0.74, color.a), 0.42)


static func shaded(color: Color) -> Color:
	return color * Color(0.62, 0.50, 0.53)


## Slow dust in the morning light, for a layer that is drawn in each frame. `clock` is in seconds.
static func dust(on: CanvasItem, area: Rect2, clock: float, count := 18) -> void:
	if is_calm:
		return
	for i in count:
		var from := Vector2(fposmod(i * 0.618, 1.0), fposmod(i * 0.371 + 0.2, 1.0)) * area.size
		var at := from + Vector2(clock * (5.0 + i % 4), 9.0 * sin(clock * 0.3 + i) - clock * 2.0)
		at = Vector2(fposmod(at.x, area.size.x), fposmod(at.y, area.size.y))
		var glow := 0.55 * smoothstep(0.0, 60.0, at.x) * smoothstep(0.0, 90.0, area.size.x - at.x) * (0.6 + 0.4 * sin(clock * 0.8 + i * 1.7))
		light(on, area.position + at, Vector2.ONE * (2.6 + i % 3), glow)


static func _draw_soft(on: CanvasItem, center: Vector2, radius: Vector2, color: Color) -> void:
	if _soft == null:
		var fade := Gradient.new()
		fade.colors = [Color.WHITE, Color(1, 1, 1, 0.45), Color(1, 1, 1, 0)]
		fade.offsets = [0.0, 0.5, 1.0]
		_soft = GradientTexture2D.new()
		_soft.gradient = fade
		_soft.fill = GradientTexture2D.FILL_RADIAL
		_soft.fill_from = Vector2(0.5, 0.5)
		_soft.fill_to = Vector2(1.0, 0.5)
	on.draw_texture_rect(_soft, Rect2(center - radius, radius * 2.0), false, color)


static func _path(name: StringName) -> String:
	return "res://art/%s.webp" % name


static func _part(parent: Control, name: String) -> Control:
	var part := Control.new()
	part.name = name
	part.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(part)
	return part


static func _material(shader: Shader) -> ShaderMaterial:
	var material := ShaderMaterial.new()
	material.shader = shader
	material.set_shader_parameter(&"brush", picture(&"brush"))
	return material


## See backdrop(). A large picture is baked in upright strips: name, name_2, name_3 (tools/paint/bake.gd).
class Backdrop extends Control:
	var _plain: Color
	var _area: Rect2
	var _names: Array[StringName] = []
	var _strips: Dictionary[int, Texture2D] = {}
	var _is_wanted := false

	func _init(name_of_picture: StringName, plain: Color) -> void:
		_plain = plain
		_area = Art.place(name_of_picture)
		_names = [name_of_picture]
		while ResourceLoader.exists(Art._path("%s_%d" % [name_of_picture, _names.size() + 1])):
			_names.append(StringName("%s_%d" % [name_of_picture, _names.size() + 1]))

	func is_loaded() -> bool:
		return _strips.size() == _names.size()

	func load_pictures() -> void:
		if _is_wanted:
			return
		_is_wanted = true
		for i in _names.size():
			if ResourceLoader.has_cached(Art._path(_names[i])):
				_load_strip(i)
			else:
				Art.later(self, _load_strip.bind(i))

	## Frees the memory (14 MB in the GPU) until load_pictures().
	func drop_pictures() -> void:
		_is_wanted = false
		_strips.clear()
		queue_redraw()

	func _load_strip(i: int) -> void:
		if _is_wanted:
			_strips[i] = Art.picture(_names[i])
			queue_redraw()

	func _draw() -> void:
		if not is_loaded() or _strips.values().has(null):
			draw_rect(Rect2(Vector2.ZERO, size), _plain)
			return
		var at := size / 2.0 + _area.position - MIDDLE
		var last := _strips.size() - 1
		var strip := Vector2(_area.size.x / _strips.size(), _area.size.y)
		for i in _strips.size():
			draw_texture_rect(_strips[i], Rect2(at + Vector2(i * strip.x, 0), strip), false)
			if at.x > 0.0:
				for x: float in [at.x - _area.size.x, at.x + _area.size.x]:
					draw_texture_rect(_strips[i], Rect2(Vector2(x + (last - i) * strip.x, at.y), Vector2(-strip.x, strip.y)), false)
