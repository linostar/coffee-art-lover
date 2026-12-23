class_name SettingsPanel
extends Control
## The settings page. It changes and saves `settings` at each press. The owner uses them when the
## page closes.

const VOLUME_SIZE := Vector2(156, 84)

var settings: Settings

@onready var _assist: Button = %Assist
@onready var _gentle: Button = %Gentle
@onready var _left_handed: Button = %LeftHanded
@onready var _calm_motion: Button = %CalmMotion
## The rows of buttons, by the name of their setting.
@onready var _volumes: Dictionary[StringName, HBoxContainer] = {&"sounds": %Sounds, &"music": %Music}


func _ready() -> void:
	Art.backdrop(self, &"wall")
	var sheet: Control = $Stage/Sheet
	sheet.draw.connect(func() -> void: Art.stroke(sheet, Vector2(46, 82), Vector2(228, 79), 5.0, Art.TERRA))
	_connect_toggle(_assist, &"assist")
	_connect_toggle(_gentle, &"gentle")
	_connect_toggle(_left_handed, &"left_handed")
	_connect_toggle(_calm_motion, &"calm_motion")
	for key in _volumes:
		var group := ButtonGroup.new()
		var title := String(key).capitalize()
		for i in Settings.VOLUMES.size():
			var button := Button.new()
			button.name = "%s%d" % [title, i]
			button.accessibility_name = "%s: %s" % [title, Settings.VOLUMES[i]]
			button.custom_minimum_size = VOLUME_SIZE
			button.toggle_mode = true
			button.button_group = group
			button.toggled.connect(_on_volume_toggled.bind(key, i))
			_volumes[key].add_child(button)
			button.owner = self
			button.unique_name_in_owner = true


## Shows the current settings.
func refresh() -> void:
	_assist.set_pressed_no_signal(settings.assist)
	_gentle.set_pressed_no_signal(settings.gentle)
	_left_handed.set_pressed_no_signal(settings.left_handed)
	_calm_motion.set_pressed_no_signal(settings.calm_motion)
	for key in _volumes:
		(_volumes[key].get_child(settings.get(key) as int) as Button).set_pressed_no_signal(true)
	_write()


func _connect_toggle(button: Button, key: StringName) -> void:
	button.toggled.connect(func(is_on: bool) -> void:
		settings.set(key, is_on)
		_changed())
	button.draw.connect(_draw_box.bind(button))


func _on_volume_toggled(is_on: bool, key: StringName, level: int) -> void:
	if is_on:
		settings.set(key, level)
		settings.apply_volumes()
		_changed()


func _changed() -> void:
	settings.save()
	_write()
	# For tools/e2e_web.mjs.
	print("[Settings] assist %s, gentle %s, left-handed %s, sounds %d, music %d, calm motion %s" % [settings.assist, settings.gentle, settings.left_handed, settings.sounds, settings.music, settings.calm_motion])


func _write() -> void:
	for row: Array in [[_assist, "Assist", settings.assist], [_gentle, "Gentle", settings.gentle], [_left_handed, "Left-handed", settings.left_handed], [_calm_motion, "Calm motion", settings.calm_motion]]:
		(row[0] as Button).text = "%s: %s" % [row[1], "on" if row[2] else "off"]
	for key in _volumes:
		for i in Settings.VOLUMES.size():
			# The dot shows the choice without the colour.
			(_volumes[key].get_child(i) as Button).text = ("• " if i == settings.get(key) else "") + Settings.VOLUMES[i]


## A round piece of paper on the button, with a check mark when the setting is on.
func _draw_box(button: Button) -> void:
	var at := Vector2(44, button.size.y / 2.0)
	if button.button_pressed:
		Art.tick(button, at, 20.0)
	else:
		Art.ellipse(button, at, Vector2(17, 17), Art.PAPER_SHADE)
		Art.ellipse(button, at, Vector2(12, 12), Art.OAK_DARK)
