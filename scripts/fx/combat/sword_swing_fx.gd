class_name SwordSwingFx
extends RefCounted
## The look of the hero's strikes, each weapon's its own (LOOKS). A cut leaves a trail along the very path
## its blade took (StrikeMoves; one for each dagger), the wind of the blow running out from it to the
## strike's reach; a thrust a lance of light along the haft. Sparks and chips of bone fly the way the blow
## goes, and a finisher ends in what its weapon does best: a gust of dust, broken ground, a ring of wind.

## How each weapon's strikes hang in the air: the color inside the trail and of its hard edge; how bright
## it is; tail: how much of its path it covers behind the blade; linger: how long (s) it stays once the blade
## has run it; line: how thick the edge is; body and inner: how much hangs inside it, from how far out (0 the
## hand); torn: in fine lines (0) or rough shreds (1); wind: how strong the wind of the blow is past it. Some
## have more to say: dusty: dust is dragged along; width: how wide a thrust's lance is (m); round: it hangs
## behind him too, where a blade on a chain does go, spread times as far out as it was drawn.
const LOOKS := {
	# Cold steel: a crescent of fine lines.
	"Sword": {"color": Color(0.40, 0.55, 0.88), "edge": Color(1.0, 0.97, 0.9), "bright": 1.0, "tail": 0.8, "linger": 0.13, "line": 1.0, "body": 1.0, "inner": 0.06,
			"torn": 0.0, "wind": 1.0},
	# A heavy sheet of warm iron, torn, with dust dragged along.
	"Axe": {"color": Color(0.66, 0.40, 0.22), "edge": Color(1.0, 0.84, 0.62), "bright": 1.1, "tail": 0.95, "linger": 0.18, "line": 2.0, "body": 1.3, "inner": 0.14,
			"torn": 1.0, "wind": 0.7, "dusty": true},
	# Two hairlines, there and gone.
	"Daggers": {"color": Color(0.62, 0.74, 0.92), "edge": Color(1.0, 1.0, 1.0), "bright": 1.25, "tail": 0.7, "linger": 0.07, "line": 0.62, "body": 0.35, "inner": 0.3,
			"torn": 0.0, "wind": 0.45},
	# Pale brass, out at the point only.
	"Spear": {"color": Color(0.76, 0.62, 0.34), "edge": Color(1.0, 0.95, 0.78), "bright": 1.0, "tail": 0.75, "linger": 0.14, "line": 0.9, "body": 0.9, "inner": 0.4,
			"torn": 0.0, "wind": 1.0},
}
const SPARK := Color(1.0, 0.92, 0.75)
const BONE := Color(0.86, 0.82, 0.7)
const WIND := Color(0.75, 0.82, 0.92, 0.3)
## The color and the edge with the weapon alight (War Cry).
const FLAME := Color(1.0, 0.3, 0.07)
const FLAME_EDGE := Color(1.0, 0.82, 0.5)
## The color and the edge with a rune in the weapon, by its bough: nothing else about it shows from outside.
const RUNES := {
	"might": [Color(0.92, 0.52, 0.16), Color(1.0, 0.92, 0.7)], "fire": [FLAME, FLAME_EDGE],
	"storm": [Color(0.16, 0.5, 1.0), Color(0.82, 0.97, 1.0)], "shadow": [Color(0.42, 0.14, 0.95), Color(0.86, 0.7, 1.0)],
}
## What flies off it along with the sparks: the kind of streak and its tint.
const RUNE_SPARKS := {"might": [&"sparks", Color(1.0, 0.8, 0.45)], "fire": [&"embers", Color(1.0, 0.55, 0.3)],
		"storm": [&"shards", Color(0.8, 0.95, 1.0)], "shadow": [&"wisps", Color(0.55, 0.3, 1.0)]}
const TRAIL := preload("res://shaders/fx/strike_trail.gdshader")
const THRUST := preload("res://shaders/fx/thrust.gdshader")
## A finisher's trail is brighter, covers more of its path and stays longer.
const FINISHER_BRIGHT := 1.35
const FINISHER_TAIL := 1.19
const FINISHER_LINGER := 1.5
## A cut's trail starts to fade so far off ahead (radians) and is gone at the second.
const FRONT := Vector2(1.45, 2.15)

static var _ribbons: Dictionary[String, ArrayMesh] = {}


## The light of a strike that body (the hero's model) starts now under animator, out to reach (m)
## within half_angle (radians) of ahead; burning: the weapon is alight; rune: the bough of the one in it ("" for none).
static func strike(body: Node3D, animator: CharacterAnimator, name: StringName, reach: float, half_angle: float, finisher: bool,
		burning := false, rune := "") -> void:
	var look := look_of(String(name).get_slice("_", 0), burning, rune)
	if rune != "":
		_shed(body, reach, half_angle, rune)
	if finisher:
		look["bright"] *= FINISHER_BRIGHT
		look["tail"] *= FINISHER_TAIL
		look["linger"] *= FINISHER_LINGER
	trail(body, animator, name, StrikeMoves.ALL[name], look, reach, half_angle)


## The rune's own sparks along the cut.
static func _shed(body: Node3D, reach: float, half_angle: float, rune: String) -> void:
	var fx := PowerFx.node()
	var ahead := body.global_basis.z
	ahead.y = 0.0
	ahead = ahead.normalized()
	for i in 9:
		var turn := randf_range(-half_angle, half_angle)
		var out := ahead.rotated(Vector3.UP, turn)
		var along := out.rotated(Vector3.UP, PI * 0.5 * (1.0 if randf() < 0.5 else -1.0))
		fx.emit_streak(RUNE_SPARKS[rune][0], body.global_position + out * reach * randf_range(0.5, 0.95) + Vector3.UP * randf_range(0.7, 1.4), 0.045, 0.32,
				along * randf_range(1.0, 3.5) + out * randf_range(0.5, 2.0) + Vector3.UP * randf_range(0.0, 1.5), randf_range(0.25, 0.5), RUNE_SPARKS[rune][1])


## How the cuts of that weapon hang in the air (a copy of its LOOKS): in its rune's color, or in flames with the weapon
## alight.
static func look_of(weapon: String, burning := false, rune := "") -> Dictionary:
	var look: Dictionary = LOOKS[weapon].duplicate()
	if rune != "":
		look["color"] = RUNES[rune][0]
		look["edge"] = RUNES[rune][1]
		look["bright"] *= 1.25
	if burning:
		look["color"] = FLAME
		look["edge"] = FLAME_EDGE
		look["bright"] *= 1.4
	return look


## The light of one cut of the clip body has just started under animator (cut: its from, to, thrust and paths in
## StrikeMoves), hanging in the air as look says, out to reach (m) within half_angle (radians) of middle (radians to
## his left of straight ahead).
static func trail(body: Node3D, animator: CharacterAnimator, clip: StringName, cut: Dictionary, look: Dictionary, reach: float,
		half_angle: float, middle := 0.0) -> void:
	var size := body.global_basis.get_scale().x
	var thrust: bool = cut["thrust"]
	var spread: float = look.get("spread", 1.0)
	for path: Array in cut["paths"]:
		var material := ShaderMaterial.new()
		material.shader = THRUST if thrust else TRAIL
		material.render_priority = 5
		material.set_shader_parameter("noise", PowerFx.noise_texture())
		material.set_shader_parameter("seed", randf())
		material.set_shader_parameter("color", look["color"])
		material.set_shader_parameter("edge_color", look["edge"])
		material.set_shader_parameter("intensity", look["bright"])
		if not thrust:
			for uniform: String in ["tail", "line", "body", "inner", "torn", "wind"]:
				material.set_shader_parameter(uniform, look[uniform])
		var light := StrikeTrail.new()
		light.animator = animator
		light.clip = clip
		light.material = material
		light.from = cut["from"]
		light.to = cut["to"]
		light.linger = look["linger"]
		light.material_override = material
		light.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		light.visible = false
		if thrust:
			light.mesh = _lance(reach / size, look.get("width", 0.22))
		elif look.get("round", false):
			light.mesh = _loop(path[0], path[1])
			light.scale = Vector3(spread, 1.0, spread)
		else:
			light.mesh = _ribbon(path[0], path[1], reach / size, half_angle, middle)
		light.tip = path[1]
		light.rides = thrust
		light.dusty = look.get("dusty", false)
		body.add_child(light)


## A weapon of that kind bites into an enemy at `at`, struck the flat way `away` from the hero.
static func hit(at: Vector3, weapon: String, away := Vector3.ZERO, heavy := false, burning := false) -> void:
	var fx := PowerFx.node()
	var chest := at + Vector3.UP * 1.05
	match weapon:
		"Axe":
			# It breaks more than it cuts.
			fx.emit(&"flash", chest, Vector2.ONE * (1.4 if heavy else 0.95), Vector3.ZERO, 0.1, 0.0, Color(1.0, 0.7, 0.4, 0.5))
			fx.debris(at + Vector3.UP * 0.9, 7 if heavy else 4, Vector2(0.07, 0.16), Vector2(1.5, 4.5), Vector2(1.5, 4.0), BONE, 0.9)
			fx.emit(&"dust", chest, Vector2.ONE * randf_range(0.7, 1.0), away * 1.6 + Vector3.UP * 0.5, randf_range(0.3, 0.5), randf_range(-1.0, 1.0))
			_sparks(fx, chest, away, 4, 0.8)
		"Daggers":
			fx.emit(&"glint", chest, Vector2.ONE * (1.5 if heavy else 0.95), Vector3.ZERO, 0.11, 0.0, Color(0.95, 0.97, 1.0))
			fx.debris(at + Vector3.UP * 0.9, 2, Vector2(0.04, 0.09), Vector2(1.5, 3.0), Vector2(1.5, 3.0), BONE, 0.7)
			_sparks(fx, chest, away, 6 if heavy else 3, 1.3)
		"Spear":
			# Right through: it comes out on the far side.
			fx.emit(&"glint", chest, Vector2.ONE * (1.9 if heavy else 1.2), Vector3.ZERO, 0.13, 0.0, Color(1.0, 0.92, 0.72))
			fx.debris(chest + away * 0.35, 4 if heavy else 3, Vector2(0.05, 0.12), Vector2(3.0, 6.0), Vector2(0.5, 2.0), BONE, 0.7)
			_sparks(fx, chest + away * 0.3, away, 6, 0.22)
		_:
			fx.emit(&"glint", chest, Vector2.ONE * (2.1 if heavy else 1.35), Vector3.ZERO, 0.14, 0.0, Color(1.0, 0.92, 0.78))
			fx.debris(at + Vector3.UP * 0.9, 4 if heavy else 2, Vector2(0.06, 0.12), Vector2(1.5, 4.5 if heavy else 3.5), Vector2(1.5, 3.5), BONE, 0.8)
			_sparks(fx, chest, away, 9 if heavy else 5, 0.9)
	if burning:
		fx.emit(&"fire", chest, Vector2.ONE * randf_range(0.7, 1.0), away * 1.5 + Vector3.UP * 0.6, randf_range(0.25, 0.4), randf_range(-1.0, 1.0))
		fx.spray(&"embers", chest, 5, Vector2(0.5, 2.5), Vector2(1.0, 3.5), 0.035, 0.18, Vector2(0.4, 0.8))


## Sparks off a bitten enemy: count streaks flying away, within spread (radians) of that way.
static func _sparks(fx: PowerFx, at: Vector3, away: Vector3, count: int, spread: float) -> void:
	for i in count:
		var way := (away * randf_range(3.0, 8.0)).rotated(Vector3.UP, randf_range(-spread, spread)) + Vector3.UP * randf_range(0.5, 0.5 + 3.5 * minf(spread, 1.0))
		fx.emit_streak(&"sparks", at + PowerFx.jitter(0.15), 0.045, 0.34, way, randf_range(0.14, 0.32), SPARK)


## A finisher has landed: what it does to the ground and the air ahead of the hero at origin.
static func finish(origin: Vector3, direction: Vector3, weapon: String, reach: float) -> void:
	var fx := PowerFx.node()
	match weapon:
		"Axe":
			var spot := origin + direction * 1.9
			var cracks := fx.ground(PowerFx.CRACKS, spot, direction, 1.7, PI, 1, {"front": 1.5, "crater": 0.5, "heat": 0.0, "fade": 0.0,
					"seed": randf() * 9.0, "crack_count": 7.0})
			fx.fade(cracks, "fade", 1.0, 0.7, 1.2)
			fx.free_later(2.0, [cracks])
			fx.shockwave(spot, 1.9, 0.28, Color(0.8, 0.75, 0.68), 0.02, 0.6)
			fx.debris(spot, 12, Vector2(0.08, 0.2), Vector2(1.2, 4.0), Vector2(2.5, 5.5), PowerFx.ROCK, 1.2)
			fx.puff_ring(&"dust", spot, 0.5, 9, Vector2(0.9, 1.5), 3.2, Vector2(0.5, 0.9))
		"Daggers":
			# The two cuts part the air to both sides.
			for i in 8:
				var way := direction.rotated(Vector3.UP, (1.0 if i % 2 == 0 else -1.0) * randf_range(0.3, 1.2))
				fx.emit(&"dust", origin + way * reach * randf_range(0.4, 0.7) + Vector3.UP * 0.1, Vector2.ONE * randf_range(0.4, 0.7),
						way * randf_range(2.5, 4.5) + Vector3.UP * 0.3, randf_range(0.25, 0.4), randf_range(-1.0, 1.0))
		"Spear":
			# The point punches a ring out of the air, and the wind of the thrust runs on ahead of it.
			var point := origin + direction * reach * 0.9 + Vector3.UP * 1.15
			fx.wind_ring(point, direction, 0.6, 0.22, LOOKS["Spear"]["color"])
			for i in 12:
				var off := PowerFx.jitter(1.0)
				if i % 2 == 0:
					fx.emit(&"dust", Vector3(point.x, origin.y + 0.15, point.z) + off * 0.4, Vector2.ONE * randf_range(0.6, 1.0), direction * randf_range(2.0, 4.5) + off,
							randf_range(0.35, 0.6), randf_range(-1.0, 1.0))
				else:
					fx.emit_streak(&"wisps", point + off * 0.35, 0.035, 0.7, direction * randf_range(8.0, 13.0) + off, randf_range(0.1, 0.2), WIND)
		_:
			for i in 8:
				var way := direction.rotated(Vector3.UP, lerpf(-1.2, 1.2, (i + randf()) / 8.0))
				fx.emit(&"dust", origin + way * reach * randf_range(0.55, 0.85) + Vector3.UP * 0.15, Vector2.ONE * randf_range(0.7, 1.2),
						way * randf_range(1.5, 3.0) + Vector3.UP * 0.4, randf_range(0.35, 0.65), randf_range(-1.0, 1.0))


## The ribbon of a cut in the model's space: along the blade's path (its inner edge and its tip), drawn out to reach
## where the strike hits (half_angle of middle) and falling back to the blade's own tip beyond. Past his
## sides it fades out (the red of its colors): the wind-up and the follow-through leave no light behind
## him, so no strike looks like it goes backward.
static func _ribbon(inner: PackedVector3Array, outer: PackedVector3Array, reach: float, half_angle: float, middle: float) -> ArrayMesh:
	var key := "%s %s %.2f %.2f" % [outer[0], outer[-1], reach, half_angle]
	if not _ribbons.has(key):
		var edges := PackedVector3Array()
		var drawn := PackedColorArray()
		for i in outer.size():
			var flat := Vector3(outer[i].x, 0.0, outer[i].z)
			var round_to := atan2(flat.x, flat.z)
			var stretch := 1.0 - smoothstep(half_angle * 0.6, half_angle * 0.6 + 1.1, absf(angle_difference(middle, round_to)))
			var out := flat.normalized() * maxf(reach - flat.length(), 0.12) * stretch
			edges.append_array([outer[i] + out * 0.1, outer[i] + out + Vector3.DOWN * 0.18 * stretch])
			drawn.append(Color(1.0 - smoothstep(FRONT.x, FRONT.y, absf(round_to)), 1.0, 1.0, stretch))
		_ribbons[key] = _strip(inner, edges, drawn)
	return _ribbons[key]


## The ribbon of a blade on a chain: just along its path, wherever that goes round him or over his head.
static func _loop(inner: PackedVector3Array, outer: PackedVector3Array) -> ArrayMesh:
	var key := "loop %s %s" % [outer[0], outer[-1]]
	if not _ribbons.has(key):
		# (It flies far between two steps of its path: the bends are rounded off.)
		var near := _rounded(inner)
		var far := _rounded(outer)
		var edges := PackedVector3Array()
		var drawn := PackedColorArray()
		for i in far.size():
			edges.append_array([far[i], far[i] + (far[i] - near[i]).normalized() * 0.3])
			drawn.append(Color(1.0, 1.0, 1.0, 0.3))
		_ribbons[key] = _strip(near, edges, drawn)
	return _ribbons[key]


## The same path with three more points between every two.
static func _rounded(path: PackedVector3Array) -> PackedVector3Array:
	var points := PackedVector3Array()
	for i in path.size() - 1:
		for j in 4:
			points.append(path[i].cubic_interpolate(path[i + 1], path[maxi(i - 1, 0)], path[mini(i + 2, path.size() - 1)], j / 4.0))
	points.append(path[-1])
	return points


## A ribbon three points across: its inner edge, the way of the blade's tip (TIP of the way across) and its outer
## edge (edges holds both of these for every step along it), with a color for each step.
static func _strip(inner: PackedVector3Array, edges: PackedVector3Array, drawn: PackedColorArray) -> ArrayMesh:
	const TIP := 0.62
	var points := PackedVector3Array()
	var uvs := PackedVector2Array()
	var colors := PackedColorArray()
	var indices := PackedInt32Array()
	for i in inner.size():
		var along := float(i) / (inner.size() - 1)
		points.append_array([inner[i], edges[i * 2], edges[i * 2 + 1]])
		uvs.append_array([Vector2(along, 0.0), Vector2(along, TIP), Vector2(along, 1.0)])
		colors.append_array([drawn[i], drawn[i], drawn[i]])
		for a in ([i * 3, i * 3 + 1] if i < inner.size() - 1 else []):
			indices.append_array([a, a + 1, a + 4, a, a + 4, a + 3])
	return _mesh(points, uvs, indices, colors)


## The lance of a thrust: a narrow blade of light from the hand out to reach, which rides on the point.
static func _lance(reach: float, width: float) -> ArrayMesh:
	var key := "lance %.2f %.2f" % [reach, width]
	if _ribbons.has(key):
		return _ribbons[key]
	var points := PackedVector3Array([Vector3(-width, 0.0, 0.35), Vector3(width, 0.0, 0.35), Vector3(width, 0.0, reach), Vector3(-width, 0.0, reach)])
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
