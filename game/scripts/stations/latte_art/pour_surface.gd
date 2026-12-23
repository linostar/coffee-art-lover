class_name PourSurface
extends Node
## The milk and crema in the cup, simulated on the GPU. Two viewports take turns: each step reads
## the texture of the other one. Red is white foam, green is the tone of the crema.
##
## ponytail: one step for each drawn frame. A second apply() before the next frame replaces the
## first one. The game calls it once per frame; if that ever changes, keep a queue here.

const SIZE := 512
const MASK_SIZE := 64

var _views: Array[SubViewport] = []
var _materials: Array[ShaderMaterial] = []
var _now := 0


func _ready() -> void:
	for i in 2:
		var view := SubViewport.new()
		view.size = Vector2i(SIZE, SIZE)
		view.disable_3d = true
		view.render_target_update_mode = SubViewport.UPDATE_DISABLED
		view.render_target_clear_mode = SubViewport.CLEAR_MODE_NEVER
		var rect := ColorRect.new()
		rect.size = Vector2(SIZE, SIZE)
		rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var material := ShaderMaterial.new()
		material.shader = preload("res://scripts/stations/latte_art/pour_sim.gdshader")
		rect.material = material
		view.add_child(rect)
		add_child(view)
		_views.append(view)
		_materials.append(material)
	for i in 2:
		_materials[i].set_shader_parameter("prev", _views[1 - i].get_texture())


## A fresh cup of espresso. The seed gives the crema.
func reset(crema_seed: int) -> void:
	var material := _next()
	material.set_shader_parameter("init", true)
	material.set_shader_parameter("seed", float(crema_seed % 1000) * 0.137)


func apply(stroke: PourRules.Stroke) -> void:
	var material := _next()
	material.set_shader_parameter("init", false)
	material.set_shader_parameter("steps", stroke.steps)
	material.set_shader_parameter("from_pos", stroke.from)
	material.set_shader_parameter("to_pos", stroke.to)
	material.set_shader_parameter("area", stroke.area)
	material.set_shader_parameter("jet", Vector2(0, stroke.jet))
	material.set_shader_parameter("drag", stroke.drag)
	material.set_shader_parameter("drag_radius", stroke.drag_radius)
	material.set_shader_parameter("lighten", stroke.lighten)


func texture() -> Texture2D:
	return _views[_now].get_texture()


## How white each part of the surface is, 0 to 255, in MASK_SIZE rows from the top. Empty without
## a GPU (headless). It waits for the GPU, so call it after a pour and not in each frame.
func mask() -> PackedByteArray:
	if DisplayServer.get_name() == "headless":
		return PackedByteArray()
	var image := texture().get_image()
	if image == null:
		return PackedByteArray()
	image.convert(Image.FORMAT_R8)
	while image.get_width() > MASK_SIZE:
		image.shrink_x2()
	return image.get_data()


func _next() -> ShaderMaterial:
	_now = 1 - _now
	_views[_now].render_target_update_mode = SubViewport.UPDATE_ONCE
	return _materials[_now]
