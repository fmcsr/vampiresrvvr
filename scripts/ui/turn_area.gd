class_name TurnArea
extends Control
## An area to drag across to turn what stands behind or in it: it follows the mouse while the button is held, wherever
## that goes, and turns on for a moment when it's let go.

## The new angle (radians), every frame it changes.
signal turned(yaw: float)

## How far (radians) a pixel of the drag turns it, how quickly it follows the hand, and how quickly it comes to rest
## once it's let go (both per second).
const TURN_PER_PIXEL := 0.017
const FOLLOWING := 26.0
const SLOWING := 5.0

## Where it's turned to and where it is on the way there (radians), and how fast it goes on by itself (radians/s).
var _goal := 0.0
var _yaw := 0.0
var _spin := 0.0
var _held := false


func _init(yaw := 0.0) -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	mouse_default_cursor_shape = Control.CURSOR_DRAG
	set_yaw(yaw)


## Turns it there at once.
func set_yaw(yaw: float) -> void:
	_goal = yaw
	_yaw = yaw
	_spin = 0.0


func _process(delta: float) -> void:
	if _held:
		# Held still for a moment, it doesn't turn on when it's let go.
		_spin *= exp(-20.0 * delta)
	else:
		_goal += _spin * delta
		_spin *= exp(-SLOWING * delta)
	if absf(_goal - _yaw) > 0.0001:
		_yaw = lerpf(_yaw, _goal, 1.0 - exp(-FOLLOWING * delta))
		turned.emit(_yaw)


func _gui_input(event: InputEvent) -> void:
	var click := event as InputEventMouseButton
	if click and click.pressed and click.button_index == MOUSE_BUTTON_LEFT:
		_held = true
		_spin = 0.0
		accept_event()


func _input(event: InputEvent) -> void:
	if not _held:
		return
	var click := event as InputEventMouseButton
	var motion := event as InputEventMouseMotion
	if click and not click.pressed and click.button_index == MOUSE_BUTTON_LEFT:
		_held = false
	elif motion:
		var by := motion.relative.x * TURN_PER_PIXEL
		_goal += by
		_spin = lerpf(_spin, by / maxf(get_process_delta_time(), 0.001), 0.35)
