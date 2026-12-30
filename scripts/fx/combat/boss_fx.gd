class_name BossFx
extends RefCounted
## The bosses' attacks: glowing warnings on the ground that fill until the blow lands, a slam that
## cracks the ground under a shockwave and dust, a charge that tears up the ground, arrows that strike
## in puffs of green, poisoned mist, a summoning sigil, and a death that blasts dust and souls out.

const WAVE := Color(1.0, 0.75, 0.55)
const POISON := Color(0.55, 1.0, 0.5, 0.7)

static var _plane: PlaneMesh


## A round warning of radius m at center, filling over seconds.
static func warn(center: Vector3, radius: float, color: Color, seconds: float) -> void:
	var fx := PowerFx.node()
	var warning := fx.ground(PowerFx.WARNING, center, Vector3.FORWARD, radius, PI, 1,
			{"color": color, "progress": 0.0, "fade": 0.0, "radius": radius, "lane": false})
	_fill(fx, warning, center, radius, color, seconds)


## A charge's warning: a lane width m wide from start along direction, length m long.
static func warn_lane(start: Vector3, direction: Vector3, length: float, width: float, color: Color, seconds: float) -> void:
	var fx := PowerFx.node()
	var flat := Vector3(direction.x, 0.0, direction.z).normalized()
	if _plane == null:
		_plane = PlaneMesh.new()
		_plane.size = Vector2.ONE
		# (In pieces, so that it follows the ground.)
		_plane.subdivide_width = 7
		_plane.subdivide_depth = 47
	var warning := fx.mesh(_plane, PowerFx.WARNING, start + flat * (length * 0.5) + Vector3.UP * PowerFx.GROUND, 1,
			{"color": color, "progress": 0.0, "fade": 0.0, "lane": true, "lane_length": length, "width": width})
	var node := PowerFx.node_of(warning)
	node.scale = Vector3(width, 1.0, length)
	node.rotation.y = atan2(-flat.x, -flat.z)
	_fill(fx, warning, start, 0.0, color, seconds)


static func _fill(fx: PowerFx, warning: ShaderMaterial, center: Vector3, radius: float, color: Color, seconds: float) -> void:
	fx.over(seconds, func(progress: float) -> void:
		warning.set_shader_parameter("progress", progress)
		if radius > 0.0 and randf() < 0.35:
			var out := Vector3.FORWARD.rotated(Vector3.UP, randf() * TAU)
			fx.emit(&"motes", center + out * radius * randf_range(0.9, 1.0) + Vector3.UP * 0.1, Vector2.ONE * randf_range(0.1, 0.18),
					Vector3.UP * randf_range(1.0, 2.5), randf_range(0.4, 0.7), 0.0, color)
	, func() -> void:
		fx.fade(warning, "fade", 1.0, 0.15)
		fx.free_later(0.2, [warning]))


## A ground slam of radius m at center.
static func slam(center: Vector3, radius: float, color: Color) -> void:
	var fx := PowerFx.node()
	var cracks := fx.ground(PowerFx.CRACKS, center, Vector3.FORWARD, radius + 1.0, PI, 1, {"front": 0.0, "crater": 1.0,
			"heat": 0.5, "fade": 0.0, "seed": randf() * 10.0, "glow_color": color})
	fx.fade(cracks, "front", radius, 0.12)
	fx.fade(cracks, "heat", 0.0, 0.8)
	fx.fade(cracks, "fade", 1.0, 0.8, 1.6)
	fx.free_later(2.5, [cracks])
	fx.shockwave(center, radius * 1.15, 0.4, WAVE, 0.035, 1.0)
	fx.puff_ring(&"dust", center, 0.8, 14, Vector2(1.3, 2.0), 7.0, Vector2(0.9, 1.3))
	fx.debris(center, 14, Vector2(0.12, 0.3), Vector2(2.0, 6.0), Vector2(4.0, 8.0), PowerFx.ROCK, 1.4)
	fx.emit(&"flash", center + Vector3.UP, Vector2.ONE * radius, Vector3.ZERO, 0.2, 0.0, color)


## A charge starting at `at`.
static func charge_start(at: Vector3, direction: Vector3) -> void:
	var fx := PowerFx.node()
	for i in 6:
		fx.emit(&"dust", at + PowerFx.jitter(0.8) + Vector3.UP * 0.3, Vector2.ONE * randf_range(1.0, 1.5),
				-direction * randf_range(2.0, 4.0) + Vector3.UP * 0.5, randf_range(0.7, 1.1), randf_range(-1.0, 1.0))
	fx.debris(at, 5, Vector2(0.08, 0.18), Vector2(1.5, 3.5), Vector2(2.0, 4.0), PowerFx.ROCK, 1.0)


## Every frame of a charge, at the boss's feet.
static func charge_step(at: Vector3, direction: Vector3) -> void:
	var fx := PowerFx.node()
	if randf() < 0.7:
		var side := direction.cross(Vector3.UP) * randf_range(-1.0, 1.0)
		fx.emit(&"dust", at + side + Vector3.UP * 0.3, Vector2.ONE * randf_range(0.9, 1.4), -direction * 1.5 + side + Vector3.UP * 0.6,
				randf_range(0.6, 0.9), randf_range(-1.0, 1.0))
	if randf() < 0.25:
		fx.debris(at, 1, Vector2(0.06, 0.14), Vector2(1.0, 2.5), Vector2(1.5, 3.0), PowerFx.ROCK, 0.8)


## Arrows strike a circle of radius m at spot: puffs of poisoned mist, dust and grit.
static func volley_impact(spot: Vector3, radius: float, color: Color) -> void:
	var fx := PowerFx.node()
	for i in 4:
		var at := spot + Vector3.RIGHT.rotated(Vector3.UP, randf() * TAU) * radius * 0.8 * sqrt(randf())
		fx.emit(&"mist", at + Vector3.UP * 0.4, Vector2.ONE * randf_range(1.0, 1.5), Vector3.UP * 0.4, randf_range(0.8, 1.2),
				randf_range(-0.8, 0.8), POISON)
		fx.emit(&"dust", at + Vector3.UP * 0.2, Vector2.ONE * 0.8, Vector3.UP * 0.6, 0.6, randf_range(-1.0, 1.0))
		fx.spray(&"wisps", at + Vector3.UP * 0.2, 3, Vector2(1.0, 2.5), Vector2(1.0, 2.5), 0.04, 0.3, Vector2(0.25, 0.4), color)


## The summoning: a sigil of radius m charging at center for seconds.
static func summon_mark(center: Vector3, radius: float, color: Color, seconds: float) -> void:
	var fx := PowerFx.node()
	var sigil := fx.ground(PowerFx.SIGIL, center, Vector3.FORWARD, radius, PI, 1,
			{"radius": radius, "charge": 0.0, "fade": 0.0, "color": color})
	fx.over(seconds, func(progress: float) -> void:
		sigil.set_shader_parameter("charge", progress)
		if randf() < 0.6:
			var at := PowerFx.band_point(center, Vector3.FORWARD, PI, radius * 0.4, radius) + Vector3.UP * 0.1
			fx.emit(&"shadow", at, Vector2.ONE * randf_range(0.8, 1.2), Vector3.UP * 0.8, randf_range(0.5, 0.8), randf_range(-1.0, 1.0))
	, func() -> void:
		fx.fade(sigil, "fade", 1.0, 0.4)
		fx.free_later(0.45, [sigil]))


## The summons rise: a burst of shadow and souls.
static func summon(center: Vector3, radius: float, color: Color) -> void:
	var fx := PowerFx.node()
	fx.puff_ring(&"shadow", center, radius * 0.6, 12, Vector2(1.2, 1.8), 2.5, Vector2(0.8, 1.2))
	fx.spray(&"wisps", center + Vector3.UP, 20, Vector2(2.0, 6.0), Vector2(1.0, 4.0), 0.05, 0.6, Vector2(0.4, 0.7), color)
	fx.flare(center + Vector3.UP * 1.5, color, 3.0, radius * 2.5, 0.6)


## A boss dies at center (size: its scale): dust and bone blast out, its soul rises.
static func death(center: Vector3, size: float, color: Color, bone: Color) -> void:
	var fx := PowerFx.node()
	fx.shockwave(center, 6.0 * size, 0.6, WAVE, 0.04, 1.2)
	fx.puff_ring(&"dust", center, 1.0, 18, Vector2(1.6, 2.4), 6.0, Vector2(1.2, 1.8))
	fx.debris(center + Vector3.UP * size, 22, Vector2(0.12, 0.3), Vector2(2.0, 7.0), Vector2(3.0, 9.0), bone, 1.6)
	fx.emit(&"flash", center + Vector3.UP * 1.5, Vector2.ONE * 6.0, Vector3.ZERO, 0.35, 0.0, color)
	fx.flare(center + Vector3.UP * 2.0, color, 6.0, 14.0, 1.2)
	for i in 30:
		fx.emit_streak(&"wisps", center + PowerFx.jitter(1.0) + Vector3.UP * randf_range(0.5, 2.5), 0.06, 0.8,
				Vector3.UP * randf_range(3.0, 7.0) + PowerFx.jitter(1.5), randf_range(0.8, 1.4), color)
	for i in 20:
		fx.emit(&"motes", center + PowerFx.jitter(2.0) + Vector3.UP * randf_range(0.5, 3.0), Vector2.ONE * randf_range(0.15, 0.3),
				Vector3.UP * randf_range(0.5, 2.0), randf_range(1.0, 2.0), 0.0, Color(1.0, 0.85, 0.5))
