extends Node
## Autoload. Frees every button that a finger holds when a pause or a focus loss comes.
##
## A Godot button follows the touch index that pressed it. When that release is lost, it ignores
## all other indices (each iOS touch has a new one) until it is hidden. So each visible button is
## hidden and shown again before the next frame is drawn. This is per button and not on the scene
## root, because a CanvasLayer (a pause menu) does not follow the visibility of its parent.
## A touchend that the browser loses arrives here as a focus loss: see html/head_include in
## export_presets.cfg. Station frees its own finger.


func _notification(what: int) -> void:
	if what in [NOTIFICATION_PAUSED, NOTIFICATION_WM_WINDOW_FOCUS_OUT, NOTIFICATION_APPLICATION_FOCUS_OUT]:
		_free_buttons()


func _free_buttons() -> void:
	# At the end of the game the window loses the focus after the tree is gone.
	if not is_inside_tree():
		return
	var focused := get_viewport().gui_get_focus_owner()
	var ring_hidden := focused != null and not focused.has_focus(true)
	for node in get_tree().root.find_children("*", "BaseButton", true, false):
		var button := node as BaseButton
		if button.is_visible_in_tree():
			button.hide()
			button.show()
	if focused != null and not focused.has_focus():
		focused.grab_focus(ring_hidden)
