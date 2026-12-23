class_name Main
extends Control
## The title screen, the counter, and the pages over them: the recipe book, the menu and the
## settings.
##
## An open page pauses the tree and hides the world. So the counter and the station get no time,
## no touches, no keys and no focus, a hold ends (see Station), and all is as it was when the last
## page closes. Pages can open over each other: menu, then settings.
## The tree also waits while the phone is upright or the window has no focus.
## The [Main] lines are for tools/smoke_web.mjs and tools/e2e_web.mjs.

## Set `settings.path` before _ready() to use another file.
var settings := Settings.new()

## The open pages, and what had the focus before each one.
var _pages: Array[Control] = []
var _focus_before: Array[Control] = []
var _is_away := false

@onready var _world: Control = %World
@onready var _title: Control = %Title
@onready var _start: Button = %Start
@onready var _open_settings: Button = %OpenSettings
@onready var _counter: Counter = %Counter
@onready var _flow: DrinkFlow = _counter.get_node("%DrinkFlow")
@onready var _menu: Control = %PauseMenu
@onready var _leave: Button = %Leave
@onready var _book: RecipeBook = %RecipeBook
@onready var _settings_panel: SettingsPanel = %SettingsPanel
@onready var _rotate_hint: Control = %RotateHint


func _ready() -> void:
	settings.load_file()
	settings.apply_volumes()
	Sound.music(&"counter")
	_settings_panel.settings = settings
	Art.set_calm(get_tree(), settings.calm_motion)
	_use_settings()
	_counter.shop_seed = randi()
	resized.connect(_update_rotate_hint)
	_update_rotate_hint()
	_start.pressed.connect(_on_start_pressed)
	_open_settings.pressed.connect(open_settings)
	_counter.menu_pressed.connect(open_menu)
	_counter.book_pressed.connect(open_book)
	(%Continue as Button).pressed.connect(close_page)
	(%MenuCup as CupPicture).show_recipe(Content.drink("cappuccino"))
	(%MenuSettings as Button).pressed.connect(open_settings)
	_leave.pressed.connect(_on_leave_pressed)
	_book.closed.connect(close_page)
	(_settings_panel.get_node("%CloseSettings") as Button).pressed.connect(close_page)
	if OS.is_debug_build() and OS.has_feature("web"):
		add_child(E2EProbe.new(_counter, _flow))
	_start.grab_focus()
	await get_tree().process_frame
	# tools/smoke_web.mjs taps at this fraction of the canvas.
	var at := _start.get_global_rect().get_center() / size
	print("[Main] Ready, Start at %.3f %.3f" % [at.x, at.y])


func open_menu() -> void:
	_leave.visible = _counter.is_making()
	_open_page(_menu, %Continue as Button)


func open_book() -> void:
	_book.open_at(_counter.topic())
	Sound.play(&"page")
	_open_page(_book, _book.get_node("%CloseBook") as Button)


func open_settings() -> void:
	_settings_panel.refresh()
	_open_page(_settings_panel, _settings_panel.get_node("%Assist") as Button)


## The page that the player sees, or null.
func top_page() -> Control:
	return _pages[-1] if not _pages.is_empty() else null


## Closes the top page.
func close_page() -> void:
	if _pages.is_empty():
		return
	(_pages.pop_back() as Control).hide()
	Art.set_calm(get_tree(), settings.calm_motion)
	if _pages.is_empty():
		_update_pause()
		_world.show()
	else:
		_pages[-1].show()
	var focus: Control = _focus_before.pop_back()
	if focus != null and is_instance_valid(focus) and focus.is_visible_in_tree():
		focus.grab_focus()
	if _pages.is_empty():
		_use_settings()


func _open_page(page: Control, first: Button) -> void:
	if page in _pages:
		return
	_focus_before.append(get_viewport().gui_get_focus_owner())
	_pages.append(page)
	_update_pause()
	if _pages.size() == 1:
		_world.hide()
	else:
		_pages[-2].hide()
	page.show()
	first.grab_focus()


func _notification(what: int) -> void:
	match what:
		NOTIFICATION_APPLICATION_FOCUS_OUT, NOTIFICATION_WM_WINDOW_FOCUS_OUT:
			_is_away = true
		NOTIFICATION_APPLICATION_FOCUS_IN, NOTIFICATION_WM_WINDOW_FOCUS_IN:
			_is_away = false
		_:
			return
	if is_node_ready():
		_update_pause()


func _update_pause() -> void:
	get_tree().paused = _is_away or _rotate_hint.visible or not _pages.is_empty()


func _on_leave_pressed() -> void:
	close_page()
	_counter.leave_drink()


## A station gets the settings at its start, so a change starts the current one again.
func _use_settings() -> void:
	if [_flow.assist, _flow.tolerance_scale, _flow.left_handed] == [settings.assist, settings.tolerance_scale(), settings.left_handed]:
		return
	_flow.assist = settings.assist
	_flow.tolerance_scale = settings.tolerance_scale()
	_flow.left_handed = settings.left_handed
	_flow.restart_step()


func _update_rotate_hint() -> void:
	var portrait := size.y > size.x
	if portrait != _rotate_hint.visible:
		_rotate_hint.visible = portrait
		_update_pause()
		print("[Main] Rotate hint %s" % ("on" if portrait else "off"))


func _on_start_pressed() -> void:
	print("[Main] Start pressed")
	_title.hide()
	_counter.start()
