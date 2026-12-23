extends RefCounted
## The painted look: a backdrop that takes no touches, no error without a picture, no painter in
## the game, and the contrast of the palette (WCAG 2.1 AA).

const PAINTED: Array[String] = [
	"res://scenes/stations/bean.tscn", "res://scenes/stations/weigh.tscn", "res://scenes/stations/grind.tscn",
	"res://scenes/stations/extract.tscn", "res://scenes/stations/distribute.tscn", "res://scenes/stations/tamp.tscn",
	"res://scenes/stations/v60.tscn", "res://scenes/stations/ice.tscn", "res://scenes/stations/build.tscn",
	"res://scenes/stations/steam.tscn", "res://scenes/stations/latte_art.tscn", "res://scenes/counter/counter.tscn",
]


## Every painted screen has a backdrop that fills the window, behind everything, without touches.
func test_each_painted_screen_has_a_backdrop(t: TestContext) -> void:
	for window: Vector2i in [Vector2i(1280, 720), Vector2i(844, 390), Vector2i(1024, 768), Vector2i(1050, 400)]:
		t.tree.root.size = window
		for path in PAINTED:
			var screen: Control = (load(path) as PackedScene).instantiate()
			t.tree.root.add_child(screen)
			await t.tree.process_frame
			var backdrop := screen.find_child("Backdrop", true, false) as Control
			t.check(backdrop != null, "%s has a backdrop" % path)
			if backdrop != null:
				t.check(backdrop.get_global_rect().encloses(screen.get_global_rect()), "%s: it fills %s" % [path, window])
				t.equal(backdrop.get_index(), 0, "%s: it is behind the rest" % path)
				t.equal(backdrop.mouse_filter, Control.MOUSE_FILTER_IGNORE, "%s: it takes no touches" % path)
			screen.free()
	t.tree.root.size = Vector2i(1280, 720)


func test_live_parts_take_no_touches(t: TestContext) -> void:
	var owner := Control.new()
	t.tree.root.add_child(owner)
	Art.backdrop(owner, &"extract")
	Art.live(owner, Rect2(0, 0, 10, 10), preload("res://shaders/steam.gdshader"))
	Art.layer(owner, func(_on: CanvasItem) -> void: pass)
	Art.picture_rect(owner, &"shop_vase")
	t.equal(owner.get_child_count(), 4, "four parts")
	for part in owner.get_children():
		t.equal((part as Control).mouse_filter, Control.MOUSE_FILTER_IGNORE, "%s takes no touches" % part.name)
	owner.free()


## run_tests.gd fails on an engine error, so this only has to draw.
func test_a_missing_picture_gives_a_plain_colour(t: TestContext) -> void:
	t.check(Art.picture(&"no_such_picture") == null, "no picture")
	var owner := Control.new()
	owner.size = Vector2(1280, 720)
	t.tree.root.add_child(owner)
	var backdrop := Art.backdrop(owner, &"no_such_picture", Art.TEAL)
	Art.picture_rect(owner, &"no_such_picture")
	t.equal(Art.place(&"no_such_picture"), Rect2(), "no place")
	var plain := Customer.new()
	plain.size = Vector2(380, 440)
	plain.pictures = &"no_such_picture_"
	owner.add_child(plain)
	for mood: Customer.Mood in Customer.Mood.values():
		plain.mood = mood
		await t.tree.process_frame
	t.check(backdrop.is_visible_in_tree(), "the backdrop shows its plain colour")
	owner.free()


const STATIONS := "res://scenes/stations/%s.tscn"


## A large picture, a new shader and a scene each need up to 0.1 s on a slow phone.
func test_one_slow_job_in_each_frame(t: TestContext) -> void:
	while Art.is_busy():
		await t.tree.process_frame
	var done: Array[String] = []
	var owner := Node.new()
	var gone := Node.new()
	Art.later(owner, func() -> void: done.append("a"))
	Art.later(gone, func() -> void: done.append("gone"))
	# The last job can ask for another one.
	Art.later(owner, func() -> void:
		done.append("b")
		Art.later(owner, func() -> void: done.append("c")))
	gone.free()
	t.equal(done, [] as Array[String], "nothing in the frame of the call")
	t.tree.paused = true
	var seen: Array[int] = []
	while Art.is_busy():
		await t.tree.process_frame
		seen.append(done.size())
	t.tree.paused = false
	t.equal(done, ["a", "b", "c"] as Array[String], "all, in their order, without the one that has no owner")
	for i in range(1, seen.size()):
		t.check(seen[i] - seen[i - 1] <= 1, "one in each frame: %s" % [seen])
	owner.free()


## The three strips of a full picture come one by one, and nothing shows before all are there.
func test_a_backdrop_loads_strip_by_strip(t: TestContext) -> void:
	while Art.is_busy():
		await t.tree.process_frame
	var owner := Control.new()
	t.tree.root.add_child(owner)
	var backdrop := Art.backdrop(owner, &"grind")
	t.check(ResourceLoader.exists("res://art/grind_3.webp") and not backdrop.is_loaded(), "three strips, and none in the first frame")
	var frames := 0
	while not backdrop.is_loaded() and frames < 20:
		await t.tree.process_frame
		frames += 1
	t.check(frames >= 3 and frames < 20, "loaded after %d frames" % frames)
	var again := Art.backdrop(owner, &"grind")
	t.check(again.is_loaded(), "at once when it is in the memory")
	for back: Art.Backdrop in [backdrop, again]:
		back.drop_pictures()
		t.check(not back.is_loaded(), "dropped")
	backdrop.load_pictures()
	backdrop.drop_pictures()
	backdrop.load_pictures()
	while Art.is_busy():
		await t.tree.process_frame
	t.check(backdrop.is_loaded(), "and loaded again")
	owner.free()


## Every shader of the game is drawn once at the title, below all screens, and nothing of it stays.
func test_the_title_warms_up_every_shader(t: TestContext) -> void:
	while Art.is_busy():
		await t.tree.process_frame
	var hidden := Control.new()
	hidden.hide()
	t.tree.root.add_child(hidden)
	Art.warm_up(hidden)
	var under := hidden.get_child(0) as CanvasLayer
	t.check(under.layer < 0, "below all screens")
	var seen: Array[String] = []
	while Art.is_busy():
		await t.tree.process_frame
		if is_instance_valid(under) and under.get_child_count() > 0:
			var dot := under.get_child(0) as Control
			t.check(under.get_child_count() == 1 and dot.is_visible_in_tree(), "one dot, also behind an open page")
			t.equal(dot.mouse_filter, Control.MOUSE_FILTER_IGNORE, "without touches")
			if dot.material != null:
				seen.append((dot.material as ShaderMaterial).shader.resource_path)
	for path in _files("res://"):
		if path.get_extension() == "gdshader":
			t.check(path in seen, "%s is warm" % path)
	t.equal(hidden.get_child_count(), 0, "nothing stays")
	hidden.free()


## The Assist button is in the stage, at the place of the main button: large, clear of the corners.
func test_the_assist_button_has_the_place_of_the_main_button(t: TestContext) -> void:
	for step: StringName in ProgressRow.NAMES:
		var station: Station = (load(STATIONS % step) as PackedScene).instantiate()
		station.assist = true
		t.tree.root.add_child(station)
		station.begin({})
		await t.tree.process_frame
		await t.tree.process_frame
		var button := station.assist_button()
		var place := button.get_global_rect()
		t.equal(place.end, Vector2(1240, 684), "%s: the lower right corner" % step)
		t.check(place.size.x >= 200.0 and is_equal_approx(place.size.y, 100.0), "%s: large, %s" % [step, place.size])
		t.check(place.size.is_equal_approx(button.size) and button.get_minimum_size().x <= button.size.x, "%s: the words fit" % step)
		for other in station.find_children("*", "Control", true, false):
			var words := other as Label
			if words != null and words.is_visible_in_tree() and words.text != "":
				t.check(not place.intersects(words.get_global_rect()), "%s: it does not cover %s" % [step, words.name])
		station.free()


func test_every_customer_has_every_mood(t: TestContext) -> void:
	t.check(Customer.PEOPLE.size() >= 4, "4 people or more")
	var customer := Customer.new()
	for look in Customer.PEOPLE.size():
		customer.set_look(look)
		var person := customer.style()
		for mood: String in ["", "_sip", "_sip_glass", "_pleased", "_happy"]:
			var picture := Art.picture(StringName("guest_%s%s" % [person, mood]))
			t.check(picture != null, "guest_%s%s" % [person, mood])
			if mood in ["_pleased", "_happy"] and picture != null:
				t.equal(picture.get_size(), Art.place(StringName("guest_%s%s" % [person, mood])).size * Art.PIXELS, "%s%s covers the face" % [person, mood])
		var next := customer.style()
		customer.set_look(look + 1)
		t.check(customer.style() != next, "the next customer is another person")
	customer.free()


## An iced drink comes in a glass, so the customer must not drink it from a cup.
func test_a_customer_drinks_from_what_was_served(t: TestContext) -> void:
	var customer := Customer.new()
	customer.mood = Customer.Mood.DRINKING
	t.check(customer._body == Art.picture(&"guest_rosa_sip"), "a cup")
	customer.serve(&"iced_latte")
	t.check(customer._body == Art.picture(&"guest_rosa_sip_glass"), "a glass")
	customer.serve(&"americano")
	t.check(customer._body == Art.picture(&"guest_rosa_sip"), "a hot drink: a cup")
	customer.serve(&"iced_latte")
	customer.mood = Customer.Mood.WAITING
	t.check(customer._body == Art.picture(&"guest_rosa"), "nothing in the hand while waiting")
	customer.free()


## A wide stroke ended in a point, like a stick. Near its end it must still be almost as wide as a circle.
func test_a_stroke_has_round_ends(t: TestContext) -> void:
	for width: float in [3.0, 13.0, 40.0]:
		var points := Art.stroke_outline(Vector2(100, 50), Vector2(180, 50), width)
		t.check(not Geometry2D.triangulate_polygon(points).is_empty(), "width %.0f: it can be drawn" % width)
		for x: float in [100.0 - width * 0.25, 180.0 + width * 0.25]:
			for y: float in [-0.3, 0.3]:
				t.check(Geometry2D.is_point_in_polygon(Vector2(x, 50 + width * y), points), "width %.0f: round at %.1f" % [width, x])
		for point: Vector2 in points:
			t.check(Rect2(100, 50, 80, 0).grow(width / 2.0 + 0.01).has_point(point), "width %.0f: not longer than a round pen" % width)


## The painter is a project of its own. Only its pictures are in the game.
func test_the_painter_is_not_in_the_game(t: TestContext) -> void:
	var painter: Array[String] = []
	for file in DirAccess.get_files_at(ProjectSettings.globalize_path("res://").path_join("../tools/paint")):
		if file != "project.godot":
			painter.append(file)
	t.check("strokes.gdshader" in painter and "bake.gd" in painter, "the painter was found")
	for path in _files("res://"):
		t.check(not path.get_file() in painter, "%s belongs to the painter" % path)
		if path.begins_with("res://art/"):
			t.check(path.get_extension() in ["webp", "import"], "%s: only baked pictures are in res://art" % path)


## The BAKE lines of the painter are the only source of the places. After a change of one:
## tools/paint/paint.sh --places
func test_the_places_are_those_of_the_painter(t: TestContext) -> void:
	var painter := ProjectSettings.globalize_path("res://").path_join("../tools/paint")
	var places: Dictionary[String, Rect2] = {}
	for file in DirAccess.get_files_at(painter):
		if file.get_extension() != "gdshader":
			continue
		for line in FileAccess.get_file_as_string(painter.path_join(file)).split("\n"):
			if not line.begins_with("// BAKE "):
				continue
			var words := line.split(" ", false).slice(2)
			var numbers := " ".join(words.slice(1, 5)).split_floats(" ")
			for word in words.slice(5):
				if word.begins_with("crop="):
					numbers = word.trim_prefix("crop=").split_floats(",")
			t.check(not places.has(words[0]), "%s has one BAKE line" % words[0])
			places[words[0]] = Rect2(numbers[0], numbers[1], numbers[2], numbers[3])
	t.check(places.size() > 60, "the BAKE lines were found")
	var known: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/pictures.json"))
	t.equal(known.keys(), places.keys(), "pictures.json has every picture")
	for name in places:
		t.equal(Art.place(StringName(name)), places[name], "the place of %s" % name)


func _files(folder: String) -> Array[String]:
	var found: Array[String] = []
	for file in DirAccess.get_files_at(folder):
		found.append(folder.path_join(file))
	for sub in DirAccess.get_directories_at(folder):
		if not sub.begins_with("."):
			found.append_array(_files(folder.path_join(sub)))
	return found


func test_contrast(t: TestContext) -> void:
	var theme := ThemeDB.get_project_theme()
	var pairs: Array[Array] = [
		["ink on paper", Art.INK, Art.PAPER, 4.5], ["ink on plaster in the shade", Art.INK, Art.PLASTER_SHADE, 4.5],
		["paper on coffee", Art.PAPER, Art.COFFEE, 4.5], ["a mark on paper", Art.BERRY, Art.PAPER, 4.5],
		["good on paper", Art.GOOD, Art.PAPER, 4.5], ["words on a button", theme.get_color(&"font_color", &"Button"), Art.TERRA, 4.5],
		["words on a disabled button", theme.get_color(&"font_disabled_color", &"Button"), Art.DISABLED, 4.5],
		["the focus ring on paper", Art.INK, Art.PAPER, 3.0], ["the focus ring on teal", Art.PAPER, Art.TEAL, 3.0],
		["a star on paper", Art.STAR_EDGE, Art.PAPER, 3.0],
	]
	for pair in pairs:
		var ratio := _contrast(pair[1] as Color, pair[2] as Color)
		t.check(ratio >= (pair[3] as float), "%s: %.1f:1" % [pair[0], ratio])
	t.check(theme.get_color(&"font_color", &"Label").is_equal_approx(Art.INK), "labels have the ink of the palette")
	for state: StringName in [&"normal", &"hover", &"pressed", &"hover_pressed", &"disabled", &"focus"]:
		t.check(theme.get_stylebox(state, &"Button") is StyleBoxTexture, "the button is painted: %s" % state)


func _contrast(a: Color, b: Color) -> float:
	var light := [a, b].map(func(c: Color) -> float:
		var l := c.srgb_to_linear()
		return 0.2126 * l.r + 0.7152 * l.g + 0.0722 * l.b + 0.05)
	return maxf(light[0] as float, light[1] as float) / minf(light[0] as float, light[1] as float)


## The pictures that bake.gd cuts in three strips. Without the third, the first two would fill the screen.
const IN_STRIPS: Array[StringName] = [
	&"bean", &"weigh", &"grind", &"distribute", &"tamp", &"extract", &"steam", &"latte_art", &"v60", &"ice", &"build", &"shop", &"book",
]
## What each screen draws. A missing picture gives only a plain colour, so nothing else would tell.
const PICTURES: Dictionary[String, Array] = {
	"all": [&"brush", &"ui", &"steps", &"wall", &"rotate"],
	"bean": [&"bean", &"bean_bowl", &"bean_bowl_front", &"bean_heaps", &"bean_sprites"],
	"weigh": [&"weigh", &"weigh_basket"],
	"grind": [&"grind"],
	"distribute": [&"distribute", &"distribute_basket", &"distribute_bead", &"distribute_tool"],
	"tamp": [&"tamp", &"tamp_basket", &"tamp_handle", &"tamp_wall"],
	"extract": [&"extract"],
	"steam": [&"steam"],
	"latte_art": [&"latte_art", &"latte_art_bar", &"latte_art_hand", &"latte_art_hand_left", &"latte_art_jug", &"latte_art_jug_left", &"latte_art_pen", &"latte_art_pen_left"],
	"v60": [&"v60", &"kettle_top"],
	"ice": [&"ice"],
	"build": [&"build", &"jug_water", &"jug_milk", &"jug_espresso"],
	"counter": [&"shop", &"shop_vase", &"glass_tall", &"glass_short", &"cup_latte", &"cup_mug", &"cup_espresso", &"milk_whole", &"milk_oat"],
	"book": [&"book", &"tastes"],
}


func test_every_screen_has_its_pictures(t: TestContext) -> void:
	var known: Array[String] = []
	for screen in PICTURES:
		for name: StringName in PICTURES[screen]:
			for file: String in [name, "%s_2" % name, "%s_3" % name] if name in IN_STRIPS else [name]:
				# Without the file itself, the import can still have an old copy.
				t.check(FileAccess.file_exists("res://art/%s.webp" % file) and Art.picture(StringName(file)) != null, "%s: res://art/%s.webp is missing" % [screen, file])
				known.append(file)
	for path in PAINTED:
		t.check(PICTURES.has(path.get_file().get_basename()), "%s has a list" % path)
	for file in _files("res://art"):
		var name := file.get_file().get_basename()
		if file.get_extension() == "webp" and not name.begins_with("guest_"):
			t.check(name in known, "%s is not in PICTURES" % name)
