class_name ProgressRow
extends Control
## The steps of a drink. The stations use the whole screen, so while the player works this is only
## a short strip above them (a full dash = done, a thick one = current, a thin line = next). In the
## transition it is a strip of paper with an icon and a word for each step (a check mark = done, a large
## one on a painted disc = current). The icons are baked (tools/paint/under_steps.gdshader).

const NAMES: Dictionary[StringName, String] = {
	&"bean": "Choose the bean", &"weigh": "Weigh the coffee", &"grind": "Grind",
	&"distribute": "Break the clumps", &"tamp": "Tamp", &"extract": "Pull the shot",
	&"steam": "Steam the milk", &"latte_art": "Latte art", &"v60": "Pour the water",
	&"ice": "Add the ice", &"build": "Build the drink",
}
## One dash of the strip, and its middle: the height of the small letters of the drink name.
const DASH := 30.0
const DASH_Y := 17.0
## The place of one step on the paper, the icon in it, and the icon of the current step.
const ICON_GAP := 144.0
const ICON := 66.0
const ICON_NOW := 78.0
const DISC := 51.0
const WORD_SIZE := 24
const STRIP_PAD := 24.0
## The middle of the icons and the first line of the words, from the top of this control.
const ICON_Y := 78.0
const WORD_Y := 160.0
## The picture has 4 white icons in a row, in the order of NAMES.
const CELLS := 4
const CELL := 160.0

static var pictures := &"steps"
## A canvas does not keep the picture that it draws, so somebody must.
static var _icons: Dictionary[StringName, Texture2D] = {}

var _steps: Array[StringName] = []
var _current := 0
var _large := false


func show_steps(steps: Array[StringName], current: int, large: bool) -> void:
	_steps = steps
	_current = current
	_large = large
	if current < steps.size():
		accessibility_name = "Step %d of %d: %s." % [current + 1, steps.size(), NAMES[steps[current]]]
		if current + 1 < steps.size():
			accessibility_name += " Next: %s." % NAMES[steps[current + 1]]
	else:
		accessibility_name = "All %d steps are done." % steps.size()
	if not large:
		custom_minimum_size.x = steps.size() * DASH
	queue_redraw()


static func icon_index(step: StringName) -> int:
	return NAMES.keys().find(step)


static func icons() -> Texture2D:
	if not _icons.has(pictures):
		_icons[pictures] = Art.picture(pictures)
	return _icons[pictures]


## The recipe book also uses these. `width` is the place of the icon, which fills 80% of it.
static func draw_icon(canvas: CanvasItem, step: StringName, at: Vector2, width: float, color: Color) -> void:
	var place := Rect2(at - Vector2.ONE * width / 2.0, Vector2.ONE * width)
	if icons() == null:
		Art.ellipse(canvas, at, Vector2.ONE * width * 0.3, color)
		return
	var index := icon_index(step)
	@warning_ignore("integer_division")
	canvas.draw_texture_rect_region(icons(), place, Rect2(Vector2(index % CELLS, index / CELLS) * CELL, Vector2.ONE * CELL), color)


func _draw() -> void:
	if not _large:
		for i in _steps.size():
			_draw_bar(i)
		return
	var wide := _steps.size() * ICON_GAP + 2.0 * STRIP_PAD
	var strip := Rect2((size.x - wide) / 2.0, 0.0, wide, size.y)
	Art.card_shadow(self, strip)
	Art.card(self, strip)
	for i in _steps.size():
		_draw_step(i)


func _draw_bar(i: int) -> void:
	var from := Vector2(i * DASH + 7.0, DASH_Y)
	var width := 6.0 if i < _current else 11.0 if i == _current else 2.5
	Art.stroke(self, from, from + Vector2(DASH - 14.0, 0), width, Art.INK if i == _current else Art.TERRA)


func _draw_step(i: int) -> void:
	var at := Vector2(size.x / 2.0 + (i - (_steps.size() - 1) / 2.0) * ICON_GAP, ICON_Y)
	if i == _current:
		Art.shadow(self, at + Vector2(5, 8), Vector2.ONE * DISC * 1.22, 0.6)
		draw_circle(at, DISC, Art.INK, true, -1.0, true)
		draw_circle(at, DISC - 4.0, Art.PAPER, true, -1.0, true)
		draw_circle(at, DISC - 7.5, Art.TERRA, true, -1.0, true)
		draw_icon(self, _steps[i], at, ICON_NOW, Art.PAPER)
	else:
		draw_icon(self, _steps[i], at, ICON, Art.TERRA if i < _current else Art.OAK_DARK)
	if i < _current:
		Art.tick(self, at + Vector2(30, -30), 17.0)
	var font := get_theme_default_font()
	draw_multiline_string(font, Vector2(at.x - ICON_GAP / 2.0 + 3.0, WORD_Y), NAMES[_steps[i]], HORIZONTAL_ALIGNMENT_CENTER, ICON_GAP - 6.0, WORD_SIZE, 2, Art.INK)
