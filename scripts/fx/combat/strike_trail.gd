class_name StrikeTrail
extends MeshInstance3D
## The light a cut leaves in the air (SwordSwingFx.trail()), on the hero's model for as long as it
## shows. It reads how far the move is from the animator, so it stays on the blade whatever slows
## the game down (a hit stop) or cuts the strike short. A thrust's light flies ahead of the point, and an
## axe drags dust along.

## A puff of dust every so much of the path.
const DUST_EVERY := 0.09

var animator: CharacterAnimator
## The move it's part of.
var clip: StringName
var material: ShaderMaterial
## When the blade's path starts and ends (s of the clip), and how long the light lingers after (s).
var from := 0.0
var to := 0.0
var linger := 0.15
## Where the blade's tip goes (the model's space, even in time).
var tip := PackedVector3Array()
## Stays on the tip, instead of where the blade went.
var rides := false
## Dust is whirled up along the way.
var dusty := false

var _over := 0.0
var _head := 0.0
var _dust_at := 0.25


func _process(delta: float) -> void:
	var time := animator.time_in(clip)
	if time >= 0.0 and _over <= 0.0:
		_head = (time - from) / (to - from)
		if time >= to:
			_over = 0.0001
	elif _over <= 0.0:
		# Cut short: what's there fades.
		if _head <= 0.0:
			queue_free()
			return
		_over = 0.0001
	if _over > 0.0:
		_over += delta
		_head += delta / (to - from) * 0.4
		if _over >= linger:
			queue_free()
			return
	while dusty and _dust_at < minf(_head, 1.0):
		_drag_dust(_dust_at)
		_dust_at += DUST_EVERY
	if rides:
		position = _tip_at(clampf(_head, 0.0, 1.0)) * Vector3(1.0, 1.0, 0.0)
	visible = _head > 0.0
	material.set_shader_parameter("head", _head)
	material.set_shader_parameter("fade", clampf(_over / linger, 0.0, 1.0))


## Where the blade's tip is at this share of its path.
func _tip_at(share: float) -> Vector3:
	var at := share * (tip.size() - 1)
	var i := mini(int(at), tip.size() - 2)
	return tip[i].lerp(tip[i + 1], at - i)


## Dust whirled up where the blade passes at this share of its path.
func _drag_dust(share: float) -> void:
	var at := _tip_at(share)
	var way := (global_basis * (_tip_at(minf(share + 0.05, 1.0)) - at)).normalized()
	PowerFx.node().emit(&"dust", global_transform * at, Vector2.ONE * randf_range(0.45, 0.8), way * randf_range(1.5, 3.0), randf_range(0.3, 0.5),
			randf_range(-1.5, 1.5))
