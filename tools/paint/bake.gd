extends Node
## Bakes the pictures of game/art/ and writes their places for the game. Run it with paint.sh. The guide is README.md.
##
## Each under_*.gdshader has one comment line for each of its pictures:
##   // BAKE <name> <left> <top> <width> <height> [key=value ...]
## The place is in units of the 1280x720 stage. A key is a uniform of the shader, or one of these:
##   fine=0.7           smaller strokes, for small and detailed things (1 = a full screen)
##   data=1             no strokes and no loss: numbers for a shader, not a picture
##   scale=1            pixels for each unit (default SCALE)
##   crop=l,t,w,h       save only this part, in stage units. This is then the place of the picture
## These lines are the only source of the places: the game reads them from PLACES (Art.place()).
## A picture of a full screen is saved in STRIPS upright strips: name, name_2, name_3. One alone keeps a
## slow phone busy for 0.15 s, and the game loads one strip in each frame (Art.Backdrop).
## The strokes come from fixed numbers, so the same shader gives the same picture.

const SCALE := 1.5
const OUT := "res://../../game/art/"
const PLACES := "res://../../game/data/pictures.json"
## The underpainting and the lossless picture, to look at.
const PROOF := "res://../../build/paint/"
const LOSSY := 0.95
const STRIPS := 3
## In pixels.
const FULL_SCREEN := Vector2i(2400, 1440)
## Half length, half width, spacing (units), then uniforms of strokes.gdshader: detail_min,
## keep_edges, opacity, hue_jitter. Large strokes first. Small ones only where there is detail.
const LAYERS: Array[Array] = [
	[60.0, 17.0, 20.0, 0.0, 0.7, 0.95, 1.2],
	[30.0, 8.0, 10.0, 0.0, 1.0, 0.8, 0.9],
	[15.0, 3.6, 4.6, 0.045, 1.5, 0.9, 0.6],
	[7.0, 1.7, 2.3, 0.075, 2.2, 0.9, 0.35],
	[3.6, 1.0, 1.4, 0.10, 2.8, 0.95, 0.2],
]
## Godot adds the rest of the file at the next import.
const IMPORT := "[remap]\n\nimporter=\"texture\"\ntype=\"CompressedTexture2D\"\n\n[params]\n\ncompress/mode=1\ncompress/lossy_quality=0.88\n"
const IMPORT_DATA := "[remap]\n\nimporter=\"texture\"\ntype=\"CompressedTexture2D\"\n\n[params]\n\ncompress/mode=0\nmipmaps/generate=true\n"


func _ready() -> void:
	var wanted := OS.get_cmdline_user_args()
	if "--places" in wanted:
		_write_places()
		get_tree().quit()
		return
	var count := 0
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(PROOF))
	for file in _shaders():
		for words in _bake_lines(file):
			if wanted.is_empty() or Array(wanted).any(func(name: String) -> bool: return words[0].begins_with(name)):
				await _bake(load("res://" + file) as Shader, words)
				count += 1
	_write_places()
	if count == 0:
		push_error("no picture has a name that starts with: %s" % ", ".join(wanted))
	get_tree().quit(0 if count > 0 else 1)


func _shaders() -> Array[String]:
	var found: Array[String] = []
	for file in DirAccess.get_files_at("res://"):
		if file.begins_with("under_") and file.ends_with(".gdshader"):
			found.append(file)
	return found


## The words of each BAKE line, from the name on.
func _bake_lines(file: String) -> Array[PackedStringArray]:
	var found: Array[PackedStringArray] = []
	for line in FileAccess.get_file_as_string("res://" + file).split("\n"):
		if line.begins_with("// BAKE "):
			found.append(line.split(" ", false).slice(2))
	return found


## Always all pictures, one on each line, in the order of the files and their lines.
func _write_places() -> void:
	var rows: Array[String] = []
	for file in _shaders():
		for words in _bake_lines(file):
			var place := words.slice(1, 5)
			for word in words.slice(5):
				if word.begins_with("crop="):
					place = word.trim_prefix("crop=").split(",")
			rows.append("\t\"%s\": [%s]" % [words[0], ", ".join(place)])
	FileAccess.open(PLACES, FileAccess.WRITE).store_string("{\n%s\n}\n" % ",\n".join(rows))
	print("places of %d pictures" % rows.size())


func _bake(shader: Shader, words: PackedStringArray) -> void:
	var id := words[0]
	var place := Rect2(words[1].to_float(), words[2].to_float(), words[3].to_float(), words[4].to_float())
	var keys: Dictionary[String, String] = {}
	for word in words.slice(5):
		keys[word.get_slice("=", 0)] = word.get_slice("=", 1)
	var scale := (keys.get("scale", str(SCALE)) as String).to_float()
	var size := Vector2i(place.size * scale)

	var under := ShaderMaterial.new()
	under.shader = shader
	under.set_shader_parameter("origin", place.position)
	under.set_shader_parameter("extent", place.size)
	for key in keys:
		under.set_shader_parameter(key, str_to_var(keys[key]))
	var base := await _render(size, [_quad(size, under)])
	base.save_png(PROOF + id + "_under.png")
	var image := base
	if not keys.has("data"):
		var picture := ImageTexture.create_from_image(base)
		var things: Array[CanvasItem] = [_quad(size, _copy(picture, picture, true))]
		var fine := (keys.get("fine", "1") as String).to_float() * scale
		# The last layer is for faces and other small things.
		for i in LAYERS.size() if fine < scale else LAYERS.size() - 1:
			things.append(_strokes(picture, Vector2(size), i, fine))
		var painted := ImageTexture.create_from_image(await _render(size, things))
		image = await _render(size, [_quad(size, _copy(painted, picture, false, fine < scale))])
	if keys.has("crop"):
		var part := keys["crop"].split_floats(",")
		image = image.get_region(Rect2i(Rect2((Vector2(part[0], part[1]) - place.position) * scale, Vector2(part[2], part[3]) * scale)))
	if image.detect_alpha() == Image.ALPHA_NONE:
		image.convert(Image.FORMAT_RGB8)
	image.save_png(PROOF + id + ".png")
	var strips := STRIPS if image.get_size() == FULL_SCREEN else 1
	@warning_ignore("integer_division")
	var wide := image.get_width() / strips
	for i in strips:
		var path := OUT + id + ("" if i == 0 else "_%d" % (i + 1)) + ".webp"
		image.get_region(Rect2i(i * wide, 0, wide, image.get_height())).save_webp(path, not keys.has("data"), LOSSY)
		if not FileAccess.file_exists(path + ".import"):
			FileAccess.open(path + ".import", FileAccess.WRITE).store_string(IMPORT_DATA if keys.has("data") else IMPORT)
	print("baked %s %dx%d" % [id, image.get_width(), image.get_height()])


## Draws the things once and gives back the picture.
func _render(size: Vector2i, things: Array[CanvasItem]) -> Image:
	var view := SubViewport.new()
	view.size = size
	view.transparent_bg = true
	view.disable_3d = true
	view.render_target_update_mode = SubViewport.UPDATE_ONCE
	for thing in things:
		view.add_child(thing)
	add_child(view)
	# The things draw themselves at the end of a frame.
	await get_tree().process_frame
	await get_tree().process_frame
	# Not a wait for the next drawn frame: macOS stops the frames of a window that is covered.
	RenderingServer.force_draw(false)
	var image := view.get_texture().get_image()
	view.free()
	if image.is_invisible():
		push_error("the picture is empty")
	return image


func _quad(size: Vector2i, material: ShaderMaterial) -> ColorRect:
	var rect := ColorRect.new()
	rect.size = size
	rect.material = material
	return rect


## The colours of one picture with the alpha of `under`, or opaque. `is_fine` brings back some of the
## sharp lines of `under`: eyes, mouths, patterns.
func _copy(colors: Texture2D, under: Texture2D, is_opaque: bool, is_fine := false) -> ShaderMaterial:
	var shader := Shader.new()
	shader.code = """shader_type canvas_item;
render_mode unshaded, blend_disabled;
uniform sampler2D colors; uniform sampler2D under; uniform bool is_opaque; uniform float fine;
float lum(vec2 at) { vec4 c = texture(under, at); return dot(c.rgb, vec3(0.35, 0.5, 0.15)) * c.a; }
void fragment() {
	vec2 e = 1.5 / vec2(textureSize(under, 0));
	float edge = length(vec2(lum(UV + vec2(e.x, 0.0)) - lum(UV - vec2(e.x, 0.0)), lum(UV + vec2(0.0, e.y)) - lum(UV - vec2(0.0, e.y))));
	vec4 sharp = texture(under, UV);
	COLOR = vec4(mix(texture(colors, UV).rgb, sharp.rgb, fine * 0.65 * smoothstep(0.05, 0.22, edge)), is_opaque ? 1.0 : sharp.a);
}"""
	var material := ShaderMaterial.new()
	material.shader = shader
	material.set_shader_parameter("colors", colors)
	material.set_shader_parameter("under", under)
	material.set_shader_parameter("fine", 1.0 if is_fine else 0.0)
	material.set_shader_parameter("is_opaque", is_opaque)
	return material


## One quad for each stroke. The shader places them.
func _strokes(base: Texture2D, area: Vector2, index: int, scale: float) -> MultiMeshInstance2D:
	var layer := LAYERS[index]
	var spacing: float = layer[2] * scale
	var quad := QuadMesh.new()
	quad.size = Vector2(2, 2)
	var many := MultiMesh.new()
	many.mesh = quad
	many.transform_format = MultiMesh.TRANSFORM_2D
	many.instance_count = ceili(area.x / spacing) * ceili(area.y / spacing)
	for i in many.instance_count:
		many.set_instance_transform_2d(i, Transform2D.IDENTITY)
	var material := ShaderMaterial.new()
	material.shader = preload("res://strokes.gdshader")
	var values := {
		"base": base, "area": area, "brush": Vector2(layer[0], layer[1]) * scale, "spacing": spacing,
		"detail_min": layer[3], "keep_edges": layer[4], "opacity": layer[5], "hue_jitter": layer[6],
		"quiet": 1.0 if index == 0 else 0.35, "seed": 11.0 * index + 3.0,
	}
	for key: String in values:
		material.set_shader_parameter(key, values[key])
	var node := MultiMeshInstance2D.new()
	node.multimesh = many
	node.material = material
	return node
