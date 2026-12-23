class_name Finger
extends RefCounted
## The one finger a control follows: the first that presses, until it lifts. Other fingers are
## ignored, so a stray touch cannot take over or end a hold.
## A web touch index is the browser's Touch.identifier, which iOS Safari makes large and
## arbitrary, so nothing here depends on index 0.
## The browser can lose a release. A new press with the same index, or lift() at a focus
## loss or a pause, frees the control.
## ponytail: a touchend that the browser loses is only noticed at the next touchstart (the script
## in html/head_include turns it into a focus loss), so a hold goes on until then. If that ever
## matters, poll for it with a timeout.

var _down := false
var _index := 0
var _position := Vector2.ZERO


## True when `event` is a touch or drag of the followed finger (a press on a free control adopts its finger).
func follows(event: InputEvent) -> bool:
	var touch := event as InputEventScreenTouch
	if touch != null:
		if _down and touch.index != _index or not _down and not touch.pressed:
			return false
		_down = touch.pressed
		_index = touch.index
		_position = touch.position
		return true
	var drag := event as InputEventScreenDrag
	if drag == null or not _down or drag.index != _index:
		return false
	_position = drag.position
	return true


## Frees the control. Returns the release that never came, at the last position, or null when
## no finger is down.
func lift() -> InputEventScreenTouch:
	if not _down:
		return null
	_down = false
	var release := InputEventScreenTouch.new()
	release.index = _index
	release.position = _position
	return release
