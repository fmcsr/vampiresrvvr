class_name StrikeTrail
extends MeshInstance3D
## The light a strike leaves in the air (SwordSwingFx.strike()), on the hero's model for as long as it
## shows. It reads how far the strike is from the animator, so it stays on the blade whatever slows
## the game down (a hit stop) or cuts the strike short.

var animator: CharacterAnimator
var strike: StringName
var material: ShaderMaterial
## When the blade's path starts and ends (s of the clip), and how long the light lingers after (s).
var from := 0.0
var to := 0.0
var linger := 0.15

var _over := 0.0
var _head := 0.0


func _process(delta: float) -> void:
	if animator.shown_strike() == strike and _over <= 0.0:
		var time := animator.shown_time()
		_head = (time - from) / (to - from)
		if time >= to:
			_over = 0.0001
	elif _over <= 0.0:
		# Cut short: what's there fades.
		_over = 0.0001
	if _over > 0.0:
		_over += delta
		_head += delta / (to - from) * 0.4
		if _over >= linger:
			queue_free()
			return
	visible = _head > 0.0
	material.set_shader_parameter("head", _head)
	material.set_shader_parameter("fade", clampf(_over / linger, 0.0, 1.0))
