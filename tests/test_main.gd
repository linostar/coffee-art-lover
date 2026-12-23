extends RefCounted
## The title screen, the way to the counter, and the hint to rotate the phone.

const SETTINGS := "user://test_main_settings.json"


func _open(t: TestContext, size: Vector2i) -> Main:
	t.tree.root.size = size
	DirAccess.remove_absolute(SETTINGS)
	var main: Main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	main.settings.path = SETTINGS
	t.tree.root.add_child(main)
	await t.tree.process_frame
	return main


func test_start_opens_the_counter(t: TestContext) -> void:
	var main := await _open(t, Vector2i(1280, 720))
	var start := main.get_node("%Start") as Button
	t.check(start.has_focus(), "Start has the focus")
	t.check(start.accessibility_name != "", "Start has an accessibility name")
	var front := main.get_node("%Counter").get_node("%Front") as Control
	t.check(not front.visible, "nobody is at the counter")
	for pressed: bool in [true, false]:
		var key := InputEventKey.new()
		key.keycode = KEY_ENTER
		key.pressed = pressed
		t.tree.root.push_input(key)
	t.check(not (main.get_node("%Title") as Control).visible, "the title goes away")
	t.check(front.visible, "the counter opens")
	main.free()


func test_rotate_hint_shows_in_portrait_only(t: TestContext) -> void:
	var main := await _open(t, Vector2i(844, 390))
	var hint := main.get_node("%RotateHint") as Control
	t.check(not hint.visible, "hidden in landscape")
	t.tree.root.size = Vector2i(390, 844)
	await t.tree.process_frame
	t.check(hint.visible, "shown in portrait")
	t.check(hint.get_global_rect().encloses(main.get_global_rect()), "covers the game, so nothing under it can be pressed")
	t.check(t.tree.paused, "and the game waits")
	t.tree.root.size = Vector2i(1280, 720)
	await t.tree.process_frame
	t.check(not hint.visible and not t.tree.paused, "all goes on in landscape")
	main.free()
