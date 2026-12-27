class_name BodyMove
extends Ability
## Shared base for what the hero gives his whole body to: the special move of each kind of weapon (SpecialMove) and
## Soul Chain. He plays one clip, goes where the move takes him and faces its way until he's free to go on. Blows
## still hurt him meanwhile; a roll or a dash breaks it off.

## Its clip and what happens when in it (s), set in _init(). free: he may go on from then; over, if that's sooner: its
## last blow has landed.
var clip := &""
var moments: Dictionary = {}
## Which way he faces meanwhile.
var facing := Vector3.FORWARD

## How far in it is (s of the clip) and was a tick ago; below 0 while it isn't under way.
var _time := -1.0
var _before := -1.0


func try_activate(asked := false) -> bool:
	return _hands_free() and super(asked)


func activate() -> void:
	facing = player.aim_direction()
	_time = 0.0
	_before = 0.0
	player.give_body(self)
	_begin()


func is_on() -> bool:
	return _time >= 0.0


## All its blows have landed: what's left is only him coming back out of it, and the next strike may cut that short.
func has_landed() -> bool:
	return is_on() and _time >= float(moments.get("over", moments["free"]))


## Broken off by a roll, a dash, another weapon or death: what hasn't landed yet doesn't.
func cut() -> void:
	if not is_on():
		return
	_time = -1.0
	_end(true)
	player.animator.stop_full()


## How fast it takes him along (m/s); he stands where it doesn't.
func drift() -> Vector3:
	return Vector3.ZERO


func _tick(delta: float) -> void:
	if not is_on():
		return
	_before = _time
	_time += delta
	_go_on(delta)
	if is_on() and _time >= float(moments["free"]):
		_time = -1.0
		_end(false)
		player.animator.let_go_full()


## Subclasses: it starts.
func _begin() -> void:
	pass


## Subclasses: every physics frame while it's under way.
func _go_on(_delta: float) -> void:
	pass


## Subclasses: he's free to go on, or it was broken off.
func _end(_broken: bool) -> void:
	pass


## A moment of the clip (s) has just gone by.
func _passes(moment: float) -> bool:
	return _before < moment and _time >= moment


## Turns him toward the mouse by at most so much (radians).
func _steer(most: float) -> void:
	var off := facing.signed_angle_to(player.aim_direction(), Vector3.UP)
	facing = facing.rotated(Vector3.UP, clampf(off, -most, most)).normalized()
