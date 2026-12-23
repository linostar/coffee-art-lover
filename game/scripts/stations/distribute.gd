class_name DistributeStation
extends Station
## Distribute (WDT): comb through every clump with one stroke of limited length.
##
## The needles start in the notch on the left and must leave through the notch on the right. The
## finger takes the end of the handle, below and left of the needles, so it does not hide the
## coffee ahead. When the stroke ends, "Try again" gives the same bed back and "Done" accepts it.
##
## DistributeRules has the puzzle: the clumps, the limit of the stroke, and what the needles do.
## All points are relative to the basket centre, in base units.

## SPENT: the stroke is over, but the finger is still down, so no button shows yet.
enum Phase { READY, COMBING, SPENT, ENDED }

const BED_RADIUS := 235.0
## From the needles to the end of the handle, where the finger is.
const HANDLE := Vector2(-70, 88)
const GRAB_RADIUS := 80.0

## Around the middle of the tool, turned a little, so that the grooves are apart in every direction.
const NEEDLES: Array[Vector2] = [Vector2(12.4, 2.0), Vector2(2.0, 12.4), Vector2(-11.2, 5.7), Vector2(-8.9, -8.9), Vector2(5.7, -11.2)]
## Right of the tag at the way out.
const TOOL_REST := Vector2(515, 12)
const BEADS := 32
const CRUMBLE_SECONDS := 0.5

const INSTRUCTIONS: Dictionary[StringName, String] = {
	&"start": "Comb every clump in one stroke, and leave through the right notch",
	&"even": "Even bed: the water will flow through all the coffee",
	&"used_up_inside": "The stroke ended in the middle and left a new clump. Plan a shorter way.",
	&"used_up": "The stroke is used up. Can you find a shorter way?",
	&"came_out": "The needles came out in the middle and left a new clump",
	&"clumps": "Water runs around clumps. Try again, or keep it like this",
}

## The mean radius of a drawn clump, and SPAN of clump.gdshader. A clump and half the trail together
## are DistributeRules.HIT_RADIUS, so the comb touches a clump when it breaks.
const CLUMP_RADIUS := 26.0
const CLUMP_SPAN := 1.7
## The combed coffee is drawn in parts of this length, so that a later part lies on an earlier one.
const TRAIL_PART := 120.0
const TRAIL_WIDTH := 32.0
const GROOVE_WIDTH := 5.0
const COMBED := Color(0.47, 0.295, 0.19)
const GROOVE := Color(0.25, 0.14, 0.088)
const RIDGE := Color(0.64, 0.44, 0.29)
const CHUTE := Color(0.33, 0.19, 0.12)
## Half the angle of a gap in the rim, with a little space for the beads beside it.
const GAP := 0.15
## Units for each second from where on the comb sounds full.
const COMB_SPEED := 420.0

var rules := DistributeRules.new()

var _phase := Phase.READY
## Seconds since each clump broke, for the crumble.
var _broken_for: Array[float] = []
## From the finger to the needles, in station coordinates, so that taking the tool never moves it.
var _grip := Vector2.ZERO
## The bed moved under the finger (a rotated phone): the next drag only finds the finger again.
var _regrip := false
## The drawn tool: it glides to the needle position, and 1.0 means lifted out of the coffee.
var _tool_at := TOOL_REST
var _lift := 1.0
var _clock := 0.0
## For the ear: how fast the needles go through the coffee, eased, 0 to 1.
var _combing := 0.0
var _combed_before := 0.0

## The names of the baked pictures (tools/paint/under_distribute.gdshader). The table is the backdrop. The basket and
## the handle of the tool are pictures of their own, because they move.
var pictures: StringName = &"distribute"
var _bead: Texture2D
var _dot: Texture2D
var _chutes: Control
var _rim: Control
var _tags: Control
var _crumbs: Control
var _needles: Control
var _handle: TextureRect
## Its place, from the needles.
var _handle_at := Vector2.ZERO
var _handle_shadow: TextureRect
var _coffee := ShaderMaterial.new()
## Across a line of the trail: clear, full, clear.
var _soft_edge := GradientTexture2D.new()
## Where in the path the last part of the trail starts.
var _part_from := 0

@onready var _basket: Control = $Basket
@onready var _trails: Control = $Trails
@onready var _clump_layer: Control = $Clumps
@onready var _tool: Control = $Tool
@onready var _instruction: Label = $Instruction
@onready var _stroke_label: Label = $Stroke
@onready var _clumps_label: Label = $ClumpsLeft
@onready var _retry: Button = $Retry
@onready var _done: Button = $Done


func _ready() -> void:
	Art.backdrop(self, pictures, Art.OAK)
	Art.picture_rect(_basket, StringName("%s_basket" % pictures))
	_bead = Art.picture(StringName("%s_bead" % pictures))
	# The coffee shader is on the screen from the start, or the first stroke waits for it.
	_chutes = Art.layer(_basket, _draw_chutes)
	_rim = Art.layer(_basket, _draw_rim)
	_tags = Art.layer(_basket, _draw_tags, false)
	_coffee.shader = preload("res://shaders/bed.gdshader")
	_coffee.set_shader_parameter(&"brush", Art.picture(&"brush"))
	var fade := Gradient.new()
	fade.colors = [Color(1, 1, 1, 0), Color.WHITE, Color.WHITE, Color(1, 1, 1, 0)]
	fade.offsets = [0.04, 0.42, 0.58, 0.96]
	_soft_edge.gradient = fade
	_soft_edge.fill_from = Vector2(0, 0)
	_soft_edge.fill_to = Vector2(0, 1)
	_soft_edge.width = 4
	_chutes.material = _coffee
	_dot = ImageTexture.create_from_image(Image.create_empty(1, 1, false, Image.FORMAT_RGB8))
	_crumbs = Art.layer(_clump_layer, _draw_clumps)
	(_crumbs.material as ShaderMaterial).shader = preload("res://shaders/clump.gdshader")
	var handle := StringName("%s_tool" % pictures)
	_handle_shadow = Art.picture_rect(_tool, handle)
	_handle_shadow.modulate = Color(Art.PLUM * 0.5, 0.42)
	_needles = Art.layer(_tool, _draw_needles, false)
	_handle = Art.picture_rect(_tool, handle)
	_handle_at = _handle.position
	_retry.pressed.connect(_reset)
	_done.pressed.connect(_on_done)
	resized.connect(_place)


func basket_center() -> Vector2:
	return size / 2.0 + Vector2(0, 24)


func _station_begin(params: Dictionary) -> void:
	rules.begin(int(params.get("seed", 0)), tolerance_scale)
	_place()
	_reset()


func _station_input(event: InputEvent) -> void:
	var at: Vector2 = event.get("position")
	var touch := event as InputEventScreenTouch
	if touch == null:
		if _phase == Phase.COMBING:
			if _regrip:
				_grip = rules.needle - at
				_regrip = false
			_comb_to((at + _grip).limit_length(DistributeRules.NEEDLE_REACH))
	elif touch.pressed and _phase == Phase.READY:
		var tool_part := at - basket_center() - rules.entry
		if tool_part.distance_to(Geometry2D.get_closest_point_to_segment(tool_part, Vector2.ZERO, HANDLE)) <= GRAB_RADIUS:
			_phase = Phase.COMBING
			_grip = rules.entry - at
			_regrip = false
	else:
		# A release, or a second press after a lost release.
		if _phase == Phase.COMBING:
			_end_stroke()
		if _phase == Phase.SPENT and not touch.pressed:
			_phase = Phase.ENDED
			_show_state()


func _station_advance(delta: float) -> void:
	var goal := rules.needle if _phase != Phase.ENDED else TOOL_REST
	_tool_at = _tool_at.lerp(goal, 1.0 - exp(-delta * (7.0 if _phase == Phase.ENDED else 45.0)))
	_clock += delta
	if delta > 0.0:
		var speed := (rules.combed_length() - _combed_before) / delta if _phase == Phase.COMBING else 0.0
		_combing = lerpf(_combing, clampf(speed / COMB_SPEED, 0.0, 1.0), 1.0 - exp(-delta * 14.0))
	_combed_before = rules.combed_length()
	# After the stroke the tool goes through the air to its place, and lies down there.
	var is_down := _phase == Phase.COMBING or (_phase == Phase.ENDED and _tool_at.distance_to(TOOL_REST) < 60.0)
	_lift = move_toward(_lift, 0.0 if is_down else 1.0, delta * 7.0)
	_move_tool()
	for i in rules.clumps.size():
		if rules.cleared[i] and _broken_for[i] < CRUMBLE_SECONDS:
			_broken_for[i] += delta
			_crumbs.queue_redraw()


func loops() -> Dictionary[StringName, Vector2]:
	if _combing <= 0.03:
		return {}
	return {&"comb": Vector2(_combing, lerpf(0.9, 1.1, _combing))}


func _assist_values() -> Dictionary:
	return {"clumps_left": 0}


## Brings the whole bed and the whole stroke back.
func _reset() -> void:
	_phase = Phase.READY
	rules.reset()
	_broken_for.resize(rules.clumps.size())
	_broken_for.fill(0.0)
	_tool_at = rules.entry
	_lift = 1.0
	_instruction.text = INSTRUCTIONS[&"start"]
	_show_state()


func _comb_to(to: Vector2) -> void:
	var before := rules.clumps_left()
	if not rules.comb_to(to):
		return
	for i in before - rules.clumps_left():
		feedback.emit(&"clump_broken")
	_show_state()
	if rules.is_used_up() or (rules.clumps_left() == 0 and rules.is_at_exit()):
		_end_stroke()


func _end_stroke() -> void:
	if not rules.end_stroke():
		_reset()
		return
	_phase = Phase.SPENT
	if rules.clumps_left() == 0:
		_instruction.text = INSTRUCTIONS[&"even"]
	elif rules.is_used_up() and rules.new_clump:
		_instruction.text = INSTRUCTIONS[&"used_up_inside"]
	elif rules.is_used_up():
		_instruction.text = INSTRUCTIONS[&"used_up"]
	elif rules.new_clump:
		_instruction.text = INSTRUCTIONS[&"came_out"]
	else:
		_instruction.text = INSTRUCTIONS[&"clumps"]
	_show_state()


func _on_done() -> void:
	_done.hide()
	_retry.hide()
	_finish(rules.quality(), {"clumps_left": rules.clumps_left()})


func _place() -> void:
	for layer: Control in [_basket, _trails, _clump_layer, _tool]:
		layer.position = basket_center()
	_regrip = true


func _show_state() -> void:
	for part: Control in [_instruction, _stroke_label, _clumps_label, _tool, _tags]:
		part.visible = not assist
	_stroke_label.text = "Stroke left\n%d %%" % (0 if rules.is_used_up() else ceili(100.0 * (rules.stroke_left / rules.limit)))
	_clumps_label.text = "Clumps left\n%d" % rules.clumps_left()
	_done.visible = _phase == Phase.ENDED
	_retry.visible = _phase == Phase.ENDED and rules.clumps_left() > 0
	_draw_trail()
	_move_tool()
	_chutes.queue_redraw()
	_rim.queue_redraw()
	_tags.queue_redraw()
	_crumbs.queue_redraw()


# --- The live parts of the picture. All points are relative to the basket centre. ---


## Only the last part of the trail changes.
func _draw_trail() -> void:
	if rules.path.size() < 2:
		for part in _trails.get_children():
			part.free()
		_part_from = 0
		return
	if _trails.get_child_count() == 0:
		_add_trail_part()
	var lines := _trails.get_child(-1).get_children()
	(lines[0] as Line2D).points = rules.path.slice(_part_from)
	# The grooves start earlier: the new coffee covers the ends of the last ones.
	var from := _part_from
	while from > 0 and rules.path[from].distance_to(rules.path[_part_from]) < TRAIL_WIDTH:
		from -= 1
	for i in range(1, lines.size()):
		(lines[i] as Line2D).points = rules.path.slice(from)
	var length := 0.0
	for i in range(_part_from + 1, rules.path.size()):
		length += rules.path[i - 1].distance_to(rules.path[i])
	if length >= TRAIL_PART:
		_part_from = rules.path.size() - 1
		_add_trail_part()


## Raked coffee: a loose band, and for each needle a groove with a ridge in the light beside it.
func _add_trail_part() -> void:
	var part := Control.new()
	part.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_trails.add_child(part)
	var band := _add_trail_line(part, Vector2.ZERO, TRAIL_WIDTH, COMBED)
	if _part_from > 0:
		band.begin_cap_mode = Line2D.LINE_CAP_NONE
	band.texture = null
	band.antialiased = true
	for needle in NEEDLES:
		_add_trail_line(part, needle + Vector2(1.8, 2.1), 6.0, RIDGE)
	for needle in NEEDLES:
		_add_trail_line(part, needle, GROOVE_WIDTH, GROOVE)


func _add_trail_line(part: Control, offset: Vector2, width: float, color: Color) -> Line2D:
	var line := Line2D.new()
	line.position = offset
	line.width = width
	line.default_color = color
	line.joint_mode = Line2D.LINE_JOINT_ROUND
	line.begin_cap_mode = Line2D.LINE_CAP_ROUND
	line.end_cap_mode = Line2D.LINE_CAP_ROUND
	line.material = _coffee
	line.texture = _soft_edge
	line.texture_mode = Line2D.LINE_TEXTURE_STRETCH
	part.add_child(line)
	return line


## The corners of the gap in the rim at a notch.
func notch_gap(at: Vector2) -> PackedVector2Array:
	var out := at.normalized()
	var side := out.orthogonal() * 25.0
	return [out * 226.0 + side, out * 261.0 + side, out * 261.0 - side, out * 226.0 - side]


## The two gaps in the rim, with coffee in them.
func _draw_chutes(on: CanvasItem) -> void:
	for at: Vector2 in [rules.entry, rules.exit] if not assist else []:
		var dark := CHUTE.darkened(0.5)
		on.draw_polygon(notch_gap(at), [CHUTE, dark, dark, CHUTE])


func _draw_rim(on: CanvasItem) -> void:
	if assist:
		return
	_draw_notch(on, rules.entry)
	_draw_notch(on, rules.exit)
	_draw_beads(on)


## The steel sides of a gap. The side that looks to the light is pale.
func _draw_notch(on: CanvasItem, at: Vector2) -> void:
	var out := at.normalized()
	var side := out.orthogonal() * 25.0
	Art.stroke(on, out * 262.0 + side, out * 262.0 - side, 4.0, Art.STEEL)
	for edge: Vector2 in [side, -side]:
		var is_lit := edge.dot(Vector2(-0.66, -0.52)) < 0.0
		Art.stroke(on, out * 231.0 + edge, out * 262.0 + edge, 8.0, Art.shaded(Art.STEEL) * Color(0.7, 0.7, 0.7))
		Art.stroke(on, out * 232.0 + edge * 0.95, out * 261.0 + edge * 0.95, 4.0, Art.sunny(Art.STEEL) if is_lit else Art.STEEL)


## The stroke that is left, as beads on the rim: a full bead is still there, a used one is a small
## hole. The beads start at the top, and there are none on the two gaps.
func _draw_beads(on: CanvasItem) -> void:
	var full := rules.stroke_left / rules.limit * BEADS
	var gaps: Array[float] = [fposmod(rules.exit.angle() + PI / 2.0, TAU), fposmod(rules.entry.angle() + PI / 2.0, TAU)]
	for i in BEADS:
		var turn := (i + 0.5) / BEADS * (TAU - 4.0 * GAP)
		for gap in gaps:
			if turn > gap - GAP:
				turn += 2.0 * GAP
		var at := Vector2.from_angle(turn - PI / 2.0) * (BED_RADIUS + 14.5)
		var part := clampf(full - i, 0.0, 1.0)
		on.draw_circle(at, 3.5, Art.OAK_DARK)
		if part > 0.0:
			var radius := lerpf(3.5, 9.0, part)
			if _bead == null:
				on.draw_circle(at, radius, Art.TERRA)
			else:
				on.draw_texture_rect(_bead, Rect2(at, Vector2.ZERO).grow(radius * 12.0 / 9.0), false)


func tag_rect(at: Vector2) -> Rect2:
	var out := at.normalized()
	return Rect2(out * (264.0 + 50.0 * absf(out.y)) + Vector2(66.0 * signf(out.x), -50), Vector2.ZERO).grow_individual(56, 25, 56, 25)


## Two paper tags for the numbers. A paper tag beside each notch, with an arrow in the direction of the stroke. The tag of the entry
## is above the handle of the tool.
func _draw_tags(on: CanvasItem) -> void:
	for words: Label in [_stroke_label, _clumps_label]:
		Art.tag(on, words.position + words.size / 2.0 - _basket.position, Vector2(100, 58))
	for tag: Array in [[rules.entry, "In"], [rules.exit, "Out"]]:
		var out := (tag[0] as Vector2).normalized()
		var to_right := signf(out.x)
		var way := out * to_right
		var tag_area := tag_rect(tag[0] as Vector2)
		var middle := tag_area.get_center()
		Art.tag(on, middle, tag_area.size / 2.0)
		on.draw_string(get_theme_default_font(), middle + Vector2(-48, 9), tag[1] as String, HORIZONTAL_ALIGNMENT_CENTER, 50, 26, Art.INK)
		var tip := middle + Vector2(26, 0) + way * 16.0
		Art.stroke(on, tip - way * 32.0, tip - way * 3.0, 6.0, Art.INK)
		for turn: float in [2.45, -2.45]:
			Art.stroke(on, tip, tip + way.rotated(turn) * 15.0, 6.0, Art.INK)


## A clump in the bed, without its uneven edge.
func clump_rect(i: int) -> Rect2:
	return Rect2(rules.clumps[i], Vector2.ZERO).grow(CLUMP_RADIUS)


## The clump shader does the shape and the light. The colour only gives it the number of the shape.
func _draw_clumps(on: CanvasItem) -> void:
	for i in rules.clumps.size():
		var t := clampf(_broken_for[i] / CRUMBLE_SECONDS, 0.0, 1.0)
		var eased := 1.0 - pow(1.0 - t, 3.0)
		if rules.cleared[i]:
			for crumb in 12:
				var way := Vector2.from_angle(crumb * 2.4 + i) * (14.0 + 3.4 * crumb) * eased
				var hop := Vector2(0, -26.0 * sin(PI * t))
				_draw_clump(on, crumb, rules.clumps[i] + way + hop, 5.5 - 2.0 * eased - (crumb % 3) * 0.6)
		if eased < 0.98:
			_draw_clump(on, i, clump_rect(i).get_center(), CLUMP_RADIUS * (1.0 - eased))
	if rules.new_clump:
		_draw_clump(on, 0, rules.needle, CLUMP_RADIUS)


func _draw_clump(on: CanvasItem, shape: int, at: Vector2, radius: float) -> void:
	on.draw_texture_rect(_dot, Rect2(at, Vector2.ZERO).grow(radius * CLUMP_SPAN), false, Color(fposmod(shape * 0.137 + 0.05, 1.0), 1, 1))


func _move_tool() -> void:
	_handle.position = _tool_at + _handle_at + Vector2(0, -16.0 * _lift)
	_handle_shadow.position = _tool_at + _handle_at + Vector2(4, 6) + Vector2(12, 16) * _lift
	_needles.position = _tool_at
	_needles.queue_redraw()


## The ring around the end of the handle gets wider and smaller.
func hint_pulse() -> float:
	return 0.0 if Art.is_calm else 4.0 * sin(_clock * 4.0)


func _draw_needles(on: CanvasItem) -> void:
	var up := Vector2(0, -16.0 * _lift)
	var hub := up + HANDLE.normalized() * 36.0
	for needle in NEEDLES:
		on.draw_circle(needle + Vector2(4, 5) * _lift, 3.0, Color(Art.PLUM * 0.5, 0.5))
		on.draw_line(needle + up, hub + needle * 0.35, Art.STEEL * 0.42 + Color(0, 0, 0, 1), 5.5, true)
		on.draw_line(needle + up, hub + needle * 0.35, Art.MILK, 2.8, true)
	if _phase == Phase.READY:
		var ring := 36.0 + hint_pulse()
		on.draw_arc(HANDLE + up, ring, 0.0, TAU, 40, Art.PAPER, 10.0, true)
		on.draw_arc(HANDLE + up, ring, 0.0, TAU, 40, Art.INK, 5.0, true)
