class_name SwordSwingFx
extends RefCounted
## The look of the hero's strikes. A cut leaves a trail along the very path its blade took
## (StrikeMoves), the wind of the blow running out from it to the strike's reach; a thrust a lance of
## light along the blade. Sparks and chips of bone fly the way the blow goes, and a finisher ends in a
## gust of dust (an axe's in broken ground).

const STEEL := Color(0.40, 0.55, 0.88)
const EDGE := Color(1.0, 0.97, 0.9)
const SPARK := Color(1.0, 0.92, 0.75)
const BONE := Color(0.86, 0.82, 0.7)
const WIND := Color(0.75, 0.82, 0.92, 0.6)
const TRAIL := preload("res://shaders/fx/strike_trail.gdshader")
const THRUST := preload("res://shaders/fx/thrust.gdshader")
## How long (s) a trail lingers once the blade has run its path.
const LINGER := 0.13
const FINISHER_LINGER := 0.2
## A cut's trail starts to fade so far off ahead (radians) and is gone at the second.
const FRONT := Vector2(1.45, 2.15)

static var _ribbons: Dictionary[String, ArrayMesh] = {}


## The trail of a strike that body (the hero's model) starts now under animator, out to reach (m)
## within half_angle (radians) of ahead.
static func strike(body: Node3D, animator: CharacterAnimator, name: StringName, reach: float, half_angle: float, finisher: bool) -> void:
	var move: Dictionary = StrikeMoves.ALL[name]
	var size := body.global_basis.get_scale().x
	var thrust: bool = move["thrust"]
	var material := ShaderMaterial.new()
	material.shader = THRUST if thrust else TRAIL
	material.render_priority = 5
	material.set_shader_parameter("noise", PowerFx.noise_texture())
	material.set_shader_parameter("seed", randf())
	material.set_shader_parameter("color", STEEL)
	material.set_shader_parameter("edge_color", EDGE)
	material.set_shader_parameter("intensity", 1.35 if finisher else 1.0)
	material.set_shader_parameter("tail", 0.95 if finisher else 0.8)
	var trail := StrikeTrail.new()
	trail.animator = animator
	trail.strike = name
	trail.material = material
	trail.from = move["from"]
	trail.to = move["to"]
	trail.linger = FINISHER_LINGER if finisher else LINGER
	trail.material_override = material
	trail.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	trail.visible = false
	trail.mesh = _lance(name, reach / size, 0.34 if finisher else 0.22) if thrust else _ribbon(name, reach / size, half_angle)
	body.add_child(trail)


## The blade bites into an enemy at `at`, struck the flat way `away` from the hero.
static func hit(at: Vector3, away := Vector3.ZERO, heavy := false) -> void:
	var fx := PowerFx.node()
	var chest := at + Vector3.UP * 1.05
	fx.emit(&"flash", chest, Vector2.ONE * (1.5 if heavy else 0.9), Vector3.ZERO, 0.09, 0.0, Color(1.0, 0.9, 0.72, 0.8))
	for i in 9 if heavy else 5:
		var way := (away * randf_range(3.0, 8.0)).rotated(Vector3.UP, randf_range(-0.9, 0.9)) + Vector3.UP * randf_range(0.5, 4.0)
		fx.emit_streak(&"sparks", chest + PowerFx.jitter(0.15), 0.045, 0.34, way, randf_range(0.14, 0.32), SPARK)
	fx.debris(at + Vector3.UP * 0.9, 4 if heavy else 2, Vector2(0.06, 0.12), Vector2(1.5, 4.5 if heavy else 3.5), Vector2(1.5, 3.5), BONE, 0.8)


## A finisher has landed: what it does to the ground and the air ahead of the hero at origin.
static func finish(origin: Vector3, direction: Vector3, weapon: String, reach: float) -> void:
	var fx := PowerFx.node()
	if weapon == "Axe":
		var spot := origin + direction * 1.9
		var cracks := fx.ground(PowerFx.CRACKS, spot, direction, 1.7, PI, 1, {"front": 1.5, "crater": 0.5, "heat": 0.0, "fade": 0.0,
				"seed": randf() * 9.0, "crack_count": 7.0})
		fx.fade(cracks, "fade", 1.0, 0.7, 1.2)
		fx.free_later(2.0, [cracks])
		fx.shockwave(spot, 1.9, 0.28, Color(0.8, 0.75, 0.68), 0.02, 0.6)
		fx.debris(spot, 12, Vector2(0.08, 0.2), Vector2(1.2, 4.0), Vector2(2.5, 5.5), PowerFx.ROCK, 1.2)
		fx.puff_ring(&"dust", spot, 0.5, 9, Vector2(0.9, 1.5), 3.2, Vector2(0.5, 0.9))
		return
	if weapon == "Dagger":
		for i in 6:
			var side := direction.rotated(Vector3.UP, randf_range(-0.12, 0.12))
			fx.emit_streak(&"wisps", origin + side * randf_range(0.8, 1.6) + Vector3.UP * randf_range(0.7, 1.3), 0.035, 0.9,
					side * randf_range(12.0, 18.0), randf_range(0.1, 0.18), WIND)
		return
	for i in 8:
		var way := direction.rotated(Vector3.UP, lerpf(-1.2, 1.2, (i + randf()) / 8.0))
		fx.emit(&"dust", origin + way * reach * randf_range(0.55, 0.85) + Vector3.UP * 0.15, Vector2.ONE * randf_range(0.7, 1.2),
				way * randf_range(1.5, 3.0) + Vector3.UP * 0.4, randf_range(0.35, 0.65), randf_range(-1.0, 1.0))


## The ribbon of a cut in the model's space: along the blade's path, its outer edge drawn out to reach
## where the strike hits (half_angle of ahead) and falling back to the blade's own tip beyond. Past his
## sides it fades out (the red of its colors): the wind-up and the follow-through leave no light behind
## him, so no strike looks like it goes backward.
static func _ribbon(name: StringName, reach: float, half_angle: float) -> ArrayMesh:
	var key := "%s %.2f %.2f" % [name, reach, half_angle]
	if _ribbons.has(key):
		return _ribbons[key]
	var move: Dictionary = StrikeMoves.ALL[name]
	var inner: PackedVector3Array = move["inner"]
	var outer: PackedVector3Array = move["outer"]
	var count := inner.size()
	# Three points across: the inner edge, the blade's tip (TIP of the way) and the reach.
	var points := PackedVector3Array()
	var uvs := PackedVector2Array()
	var drawn := PackedColorArray()
	const TIP := 0.62
	for i in count:
		var tip := outer[i]
		var flat := Vector3(tip.x, 0.0, tip.z)
		var off := absf(atan2(flat.x, flat.z))
		var stretch := 1.0 - smoothstep(half_angle * 0.6, half_angle * 0.6 + 1.1, off)
		var ahead := 1.0 - smoothstep(FRONT.x, FRONT.y, off)
		var out := flat.normalized() * maxf(reach - flat.length(), 0.12) * stretch
		var along := float(i) / (count - 1)
		points.append_array([inner[i], tip + out * 0.1, tip + out + Vector3.DOWN * 0.18 * stretch])
		uvs.append_array([Vector2(along, 0.0), Vector2(along, TIP), Vector2(along, 1.0)])
		for j in 3:
			drawn.append(Color(ahead, 1.0, 1.0, stretch))
	var indices := PackedInt32Array()
	for i in count - 1:
		for j in 2:
			var a := i * 3 + j
			indices.append_array([a, a + 1, a + 4, a, a + 4, a + 3])
	_ribbons[key] = _mesh(points, uvs, indices, drawn)
	return _ribbons[key]


## The lance of a thrust: a narrow blade of light from the hand out to reach, level with the strike.
static func _lance(name: StringName, reach: float, width: float) -> ArrayMesh:
	var key := "%s %.2f" % [name, reach]
	if _ribbons.has(key):
		return _ribbons[key]
	var move: Dictionary = StrikeMoves.ALL[name]
	var outer: PackedVector3Array = move["outer"]
	var end := outer[outer.size() - 1]
	var height := end.y
	var points := PackedVector3Array([Vector3(end.x - width, height, 0.35), Vector3(end.x + width, height, 0.35),
			Vector3(end.x * 0.3 + width, height, reach), Vector3(end.x * 0.3 - width, height, reach)])
	var uvs := PackedVector2Array([Vector2(0.0, 0.0), Vector2(0.0, 1.0), Vector2(1.0, 1.0), Vector2(1.0, 0.0)])
	_ribbons[key] = _mesh(points, uvs, PackedInt32Array([0, 1, 2, 0, 2, 3]))
	return _ribbons[key]


static func _mesh(points: PackedVector3Array, uvs: PackedVector2Array, indices: PackedInt32Array, colors := PackedColorArray()) -> ArrayMesh:
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = points
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_INDEX] = indices
	if not colors.is_empty():
		arrays[Mesh.ARRAY_COLOR] = colors
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh
