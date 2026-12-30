class_name Footing
extends RefCounted
## Where a character stands. Its body is always as high as the ground under it (GroundField); what lies between that and
## where one sees it (a fall from a terrace, a step up onto one) is `lift`, which its model is raised by until it has
## come down.

const GRAVITY := 26.0
## How fast (m/s) it comes up where the ground has risen under it at once.
const RISE_SPEED := 5.0
## A change of height (m) in one step that isn't just a slope.
const BRINK := 0.25

## How high (m) over the ground under it the model is (below 0: still coming up).
var lift := 0.0
## How far (m) the fall that has just ended was.
var fell := 0.0

var _level := 0.0
var _speed := 0.0
var _from := 0.0


## It stands here from now on, wherever it was.
func plant(body: Node3D) -> void:
	_level = Game.ground_height(body.global_position)
	body.global_position.y = _level
	lift = 0.0
	fell = 0.0
	_speed = 0.0


## After it has moved: brings the body to the ground and lets the model fall. True when it has just landed.
func step(body: Node3D, delta: float) -> bool:
	var ground := Game.ground_height(body.global_position)
	var change := ground - _level
	_level = ground
	body.global_position.y = ground
	if absf(change) > BRINK:
		if lift <= 0.0:
			_from = 0.0
		lift -= change
		_from = maxf(_from - change, lift)
	if lift > 0.0:
		_speed += GRAVITY * delta
		lift -= _speed * delta
		if lift <= 0.0:
			lift = 0.0
			_speed = 0.0
			fell = _from
			_from = 0.0
			return true
	elif lift < 0.0:
		_speed = 0.0
		lift = minf(lift + RISE_SPEED * delta, 0.0)
	return false


## Something else holds it this high (m, in the world) for this step: a dash over a gap, a climb.
func carry(body: Node3D, height: float) -> void:
	_level = Game.ground_height(body.global_position)
	body.global_position.y = _level
	lift = height - _level
	_from = maxf(lift, 0.0)
	_speed = 0.0


func is_falling() -> bool:
	return lift > 0.0
