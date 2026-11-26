class_name SwordRainFx
extends RefCounted
## Sword Rain's look: spectral swords plunge from the sky trailing light, strike sparks and dust where
## they land and crack the ground, stand there a moment, then dissolve. Razor Rain's swords also send
## out a small shockwave.

const SPIRIT := Color(0.62, 0.82, 1.0)
const SPARK := Color(0.8, 0.9, 1.0)
const ROCK := Color(0.4, 0.36, 0.31)
## Where a sword starts above the ground, how deep it sinks in and how long it stands there (s).
const HEIGHT := 7.0
const SINK := 0.45
const STAND := 0.35
## The swords are drawn this much bigger than a hero's sword, so they read from the camera.
const SCALE := 1.4

static var _sword: ArrayMesh


## A sword falling onto at; splash is Razor Rain's radius (m), 0 without it.
static func drop(at: Vector3, splash := 0.0) -> void:
	var fx := PowerFx.node()
	var sword := fx.mesh(_sword_mesh(), PowerFx.SPECTRAL, at + Vector3.UP * HEIGHT, 5,
			{"color": SPIRIT, "dissolve": 0.0, "intensity": 2.6})
	var node := PowerFx.node_of(sword)
	node.rotation = Vector3(randf_range(-0.15, 0.15), randf() * TAU, randf_range(-0.15, 0.15))
	node.scale = Vector3.ONE * SCALE
	var tween := fx.create_tween()
	tween.tween_method(func(progress: float) -> void:
		node.global_position = at + Vector3.UP * lerpf(HEIGHT, -SINK, progress * progress)
		fx.emit_streak(&"wisps", node.global_position + Vector3.UP * 2.2, 0.1, 2.4, Vector3.DOWN * 0.2, 0.18, SPIRIT)
	, 0.0, 1.0, Fx.SWORD_DROP_TIME)
	tween.tween_callback(_impact.bind(fx, at, splash))
	tween.tween_interval(STAND)
	tween.tween_property(sword, "shader_parameter/dissolve", 1.0, 0.3)
	tween.tween_callback(node.queue_free)


static func _impact(fx: PowerFx, at: Vector3, splash: float) -> void:
	fx.spray(&"sparks", at + Vector3.UP * 0.15, 8, Vector2(2.0, 6.0), Vector2(1.5, 4.5), 0.05, 0.35, Vector2(0.25, 0.45), SPARK)
	fx.emit(&"dust", at + Vector3.UP * 0.3, Vector2.ONE * randf_range(0.9, 1.3), Vector3.UP * 0.5, 0.8, randf_range(-1.0, 1.0))
	fx.emit(&"flash", at + Vector3.UP * 0.5, Vector2.ONE * 2.2, Vector3.ZERO, 0.15, 0.0, SPIRIT)
	fx.spray(&"wisps", at + Vector3.UP * 0.3, 4, Vector2(0.5, 1.5), Vector2(1.5, 3.0), 0.04, 0.4, Vector2(0.3, 0.5), SPIRIT)
	var cracks := fx.ground(PowerFx.CRACKS, at, Vector3.FORWARD, 1.3 + splash, PI, 1, {"front": 0.9 + splash * 0.6,
			"crater": 0.25, "heat": 0.6, "fade": 0.0, "seed": randf() * 10.0, "glow_color": SPIRIT, "crack_count": 6.0})
	fx.fade(cracks, "heat", 0.0, 0.5)
	fx.fade(cracks, "fade", 1.0, 0.5, 0.45)
	fx.free_later(1.0, [cracks])
	if splash > 0.0:
		fx.shockwave(at, splash, 0.25, SPIRIT, 0.02, 0.5)
		fx.debris(at, 4, Vector2(0.06, 0.14), Vector2(1.5, 4.0), Vector2(2.0, 4.0), ROCK, 0.9)


## A sword pointing down: the tip at the origin, the blade up to its guard, then the grip and pommel.
static func _sword_mesh() -> ArrayMesh:
	if _sword:
		return _sword
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var tip := Vector3.ZERO
	var base := [Vector3(0.075, 1.25, 0.0), Vector3(0.0, 1.25, 0.022), Vector3(-0.075, 1.25, 0.0), Vector3(0.0, 1.25, -0.022)]
	for i in 4:
		_triangle(tool, tip, base[(i + 1) % 4], base[i])
	var top := base.map(func(point: Vector3) -> Vector3: return point + Vector3.UP * 0.05)
	for i in 4:
		_triangle(tool, base[i], base[(i + 1) % 4], top[(i + 1) % 4])
		_triangle(tool, base[i], top[(i + 1) % 4], top[i])
	_box(tool, Vector3(0.0, 1.33, 0.0), Vector3(0.46, 0.06, 0.08))
	_box(tool, Vector3(0.0, 1.48, 0.0), Vector3(0.05, 0.24, 0.05))
	_box(tool, Vector3(0.0, 1.63, 0.0), Vector3(0.09, 0.06, 0.09))
	tool.generate_normals()
	_sword = tool.commit()
	return _sword


static func _triangle(tool: SurfaceTool, a: Vector3, b: Vector3, c: Vector3) -> void:
	for point: Vector3 in [a, b, c]:
		tool.set_uv(Vector2(point.x + point.z + 0.5, 1.0 - point.y / 1.66))
		tool.add_vertex(point)


static func _box(tool: SurfaceTool, center: Vector3, size: Vector3) -> void:
	var half := size * 0.5
	var corners: Array[Vector3] = []
	for i in 8:
		corners.append(center + Vector3(half.x if (i & 1) != 0 else -half.x, half.y if (i & 2) != 0 else -half.y,
				half.z if (i & 4) != 0 else -half.z))
	for face: Array in [[0, 1, 3, 2], [4, 6, 7, 5], [0, 4, 5, 1], [2, 3, 7, 6], [0, 2, 6, 4], [1, 5, 7, 3]]:
		_triangle(tool, corners[face[0]], corners[face[1]], corners[face[2]])
		_triangle(tool, corners[face[0]], corners[face[2]], corners[face[3]])
