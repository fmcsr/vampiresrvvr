class_name SwordSwingFx
extends RefCounted
## The automatic Sword Swing's look: a steel trail sweeping across the swing's arc at blade height,
## brightest at the edge and fading behind it, then gone; sparks and chips of bone fly where the blade
## bites. Swings alternate their direction, as the hero's swing clips do.

const STEEL := Color(0.86, 0.92, 1.0)
const SPARK := Color(1.0, 0.92, 0.75)
const BONE := Color(0.86, 0.82, 0.7)
## How long the blade takes to cross the arc, and how long the trail lingers after (s).
const SWEEP := 0.11
const LINGER := 0.12
const HEIGHT := 1.0


## A swing from origin toward direction, out to reach within half_angle (radians); backhand swings
## the other way.
static func swing(origin: Vector3, direction: Vector3, reach: float, half_angle: float, backhand: bool) -> void:
	var fx := PowerFx.node()
	var trail := fx.ground(PowerFx.BLADE, origin, direction, reach, half_angle, 4,
			{"blades": 1.0, "tail": half_angle / PI * 0.8, "intensity": 1.4, "color": STEEL, "fade": 0.0, "turn": half_angle,
			"outer_bias": 1.0, "line_contrast": 0.35}, reach * 0.55)
	var node := PowerFx.node_of(trail)
	node.global_position.y = origin.y + HEIGHT
	if backhand:
		node.scale.x = -1.0
	fx.over(SWEEP + LINGER, func(progress: float) -> void:
		var time := progress * (SWEEP + LINGER)
		# The edge sweeps across the arc and on past its end, so what lingers is the fading trail only.
		var swept := time / SWEEP
		var edge := lerpf(half_angle, -half_angle, 1.0 - pow(1.0 - minf(swept, 1.0), 2.0)) - maxf(swept - 1.0, 0.0) * 2.0 * half_angle
		trail.set_shader_parameter("turn", edge)
		trail.set_shader_parameter("fade", clampf((time - SWEEP) / LINGER, 0.0, 1.0))
	, node.queue_free)


## The blade bites into an enemy at `at`.
static func hit(at: Vector3) -> void:
	var fx := PowerFx.node()
	fx.spray(&"sparks", at + Vector3.UP * 1.0, 5, Vector2(2.5, 6.0), Vector2(0.5, 3.5), 0.045, 0.3, Vector2(0.15, 0.3), SPARK)
	fx.debris(at + Vector3.UP * 0.9, 2, Vector2(0.06, 0.12), Vector2(1.5, 3.5), Vector2(1.5, 3.5), BONE, 0.8)
