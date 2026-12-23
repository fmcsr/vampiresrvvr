class_name SwordRainFx
extends RefCounted
## Sword Rain's look: old greatswords plunge out of the sky, spirit light streaming off them, drive deep into
## the ground in a spurt of earth and sparks and stand there, a field of them, their light going out; then each
## frays away into smoke. Razor Rain's swords also cut the ground about them and throw out a small shockwave.

const SPIRIT := Color(0.6, 0.78, 1.0)
const SPARK := Color(0.85, 0.92, 1.0)
const LOOK := {"blade_color": Color(0.34, 0.36, 0.39), "spirit_color": SPIRIT, "spirit": 0.75, "metal": 0.85, "rough": 0.38, "dissolve": 0.0}
## Where a sword falls from (m over the ground), how deep it goes in (m), and its size (the kit's stands 1.9 m tall).
const HEIGHT := 9.0
const SINK := 0.5
const SCALE := 1.25
## How long it stands before it frays away, and takes to (s).
const STAND := Vector2(1.4, 2.1)
const FRAYING := 0.5


## A sword falling onto at; splash is Razor Rain's radius (m), 0 without it.
static func drop(at: Vector3, splash := 0.0) -> void:
	var fx := PowerFx.node()
	var sword := fx.mesh(FxShapes.shape(&"greatsword"), PowerFx.CONJURED, at + Vector3.UP * HEIGHT, 0, LOOK)
	var node := PowerFx.node_of(sword)
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	node.basis = Basis.from_euler(Vector3(randfn(0.0, 0.09), randf() * TAU, randfn(0.0, 0.09))).scaled(Vector3.ONE * SCALE)
	var up := node.basis.y.normalized()
	var streak := fx.wake(at + up * HEIGHT, at + up * HEIGHT, 0.32, 5, {"color": SPIRIT, "core_color": Color(0.85, 0.93, 1.0),
			"intensity": 0.75, "core": 0.18, "rush": 18.0, "torn": 0.6, "tail": 0.0, "fade": 0.0})
	var tween := fx.create_tween()
	tween.tween_method(func(progress: float) -> void:
		var tip := at + up * lerpf(HEIGHT, -SINK, progress * progress)
		node.global_position = tip
		fx.stretch(streak, at + up * HEIGHT, tip + up * 1.4)
	, 0.0, 1.0, Fx.SWORD_DROP_TIME)
	tween.tween_callback(_strike.bind(fx, at, splash, sword, streak))
	tween.tween_interval(randf_range(STAND.x, STAND.y))
	tween.tween_callback(func() -> void:
		fx.spray(&"wisps", node.global_position + Vector3.UP * 1.2, 4, Vector2(0.2, 0.8), Vector2(1.0, 2.5), 0.04, 0.4, Vector2(0.4, 0.7), SPIRIT))
	tween.tween_property(sword, "shader_parameter/dissolve", 1.0, FRAYING)
	tween.tween_callback(node.queue_free)


## A sword drives into the ground at `at`.
static func _strike(fx: PowerFx, at: Vector3, splash: float, sword: ShaderMaterial, streak: ShaderMaterial) -> void:
	sword.set_shader_parameter("flush", 1.0)
	fx.fade(sword, "flush", 0.0, 0.45)
	fx.fade(sword, "spirit", 0.18, 1.2)
	fx.fade(streak, "tail", 1.0, 0.22)
	fx.fade(streak, "fade", 1.0, 0.22)
	fx.free_later(0.24, [streak])
	fx.spray(&"sparks", at + Vector3.UP * 0.15, 7, Vector2(2.0, 6.0), Vector2(1.5, 4.5), 0.045, 0.32, Vector2(0.25, 0.45), SPARK)
	fx.emit(&"dust", at + Vector3.UP * 0.3, Vector2.ONE * randf_range(1.0, 1.5), Vector3.UP * 0.5, 0.9, randf_range(-1.0, 1.0))
	fx.debris(at, 5 if splash <= 0.0 else 9, Vector2(0.06, 0.2), Vector2(1.0, 3.5), Vector2(2.0, 4.5), PowerFx.ROCK, 1.2)
	var broken := fx.ground(PowerFx.CRACKS, at, Vector3.FORWARD, 1.2 + splash, PI, 0, {"front": 0.9 + splash * 0.7, "crater": 0.28 + splash * 0.12,
			"heat": 0.0, "fade": 0.0, "seed": randf() * 9.0, "crack_count": 7.0, "gape": 0.9})
	fx.fade(broken, "fade", 1.0, 0.7, 1.0)
	fx.free_later(1.75, [broken])
	if splash > 0.0:
		fx.shockwave(at, splash * 1.05, 0.25, SPIRIT, 0.02, 0.5, 0.2)
