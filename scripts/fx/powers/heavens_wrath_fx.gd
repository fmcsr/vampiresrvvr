class_name HeavensWrathFx
extends RefCounted
## Heaven's Wrath's look: a golden sigil burns into the ground where the strike will fall, brighter
## and brighter until it lands; then a column of holy light slams down with a blinding flash and a
## shockwave, throwing out dust, rock, sparks and motes of light, and leaves the ground cracked with
## gold that cools.

const HOLY := Color(1.0, 0.82, 0.45)
const SPARK := Color(1.0, 0.9, 0.6)
const ROCK := Color(0.4, 0.36, 0.31)


## The warning: a sigil of radius m at center that charges for seconds.
static func mark(center: Vector3, radius: float, seconds: float) -> void:
	var fx := PowerFx.node()
	var sigil := fx.ground(PowerFx.SIGIL, center, Vector3.FORWARD, radius, PI, 1,
			{"radius": radius, "charge": 0.0, "fade": 0.0, "color": HOLY})
	var lamp := fx.light(center + Vector3.UP * 2.0, HOLY, 0.0, radius * 2.0)
	fx.over(seconds, func(progress: float) -> void:
		sigil.set_shader_parameter("charge", progress)
		lamp.light_energy = 3.0 * progress * progress
		if randf() < 0.5 + progress:
			var at := PowerFx.band_point(center, Vector3.FORWARD, PI, 0.0, radius) + Vector3.UP * 0.1
			fx.emit(&"motes", at, Vector2.ONE * randf_range(0.1, 0.2), Vector3.UP * randf_range(1.5, 4.0),
					randf_range(0.4, 0.8), 0.0, HOLY)
	, func() -> void:
		lamp.queue_free()
		fx.fade(sigil, "fade", 1.0, 0.35)
		fx.free_later(0.4, [sigil]))


## The strike of radius m at center.
static func strike(center: Vector3, radius: float) -> void:
	var fx := PowerFx.node()
	var beam := fx.mesh(_column(radius * 0.4), PowerFx.BEAM, center + Vector3.UP * 20.0, 6, {"color": HOLY, "intensity": 6.0, "fade": 0.0})
	var halo := fx.mesh(_column(radius * 0.75), PowerFx.BEAM, center + Vector3.UP * 20.0, 5, {"color": HOLY, "intensity": 1.4, "fade": 0.0})
	var tween := fx.create_tween().set_parallel()
	tween.tween_property(PowerFx.node_of(beam), "scale", Vector3(0.2, 1.0, 0.2), 0.55).set_ease(Tween.EASE_IN)
	tween.tween_property(beam, "shader_parameter/intensity", 0.0, 0.55).set_ease(Tween.EASE_IN)
	tween.tween_property(halo, "shader_parameter/fade", 1.0, 0.35)
	tween.chain().tween_callback(func() -> void:
		PowerFx.node_of(beam).queue_free()
		PowerFx.node_of(halo).queue_free())
	fx.emit(&"flash", center + Vector3.UP * 1.5, Vector2.ONE * radius * 2.2, Vector3.ZERO, 0.35, 0.0, HOLY)
	fx.flare(center + Vector3.UP * 3.0, HOLY, 10.0, radius * 3.0, 0.9)
	fx.shockwave(center, radius * 1.2, 0.5, HOLY, 0.04, 1.2)
	var cracks := fx.ground(PowerFx.CRACKS, center, Vector3.FORWARD, radius + 1.0, PI, 1, {"front": 0.0,
			"crater": radius * 0.25, "heat": 1.0, "fade": 0.0, "seed": randf() * 10.0, "glow_color": HOLY, "crack_count": 11.0})
	fx.fade(cracks, "front", radius, 0.12)
	fx.fade(cracks, "heat", 0.0, 2.0)
	fx.fade(cracks, "fade", 1.0, 0.8, 2.2)
	fx.free_later(3.1, [cracks])
	fx.puff_ring(&"dust", center, radius * 0.4, 18, Vector2(1.6, 2.4), 8.0, Vector2(1.0, 1.6))
	fx.debris(center, 16, Vector2(0.15, 0.32), Vector2(3.0, 8.0), Vector2(4.0, 9.0), ROCK, 1.6)
	fx.spray(&"sparks", center + Vector3.UP * 0.5, 24, Vector2(4.0, 10.0), Vector2(2.0, 7.0), 0.06, 0.5, Vector2(0.4, 0.8), SPARK)
	fx.spray(&"wisps", center + Vector3.UP * 0.5, 20, Vector2(1.0, 4.0), Vector2(4.0, 9.0), 0.06, 0.8, Vector2(0.5, 0.9), HOLY)
	for i in 30:
		var at := PowerFx.band_point(center, Vector3.FORWARD, PI, 0.0, radius) + Vector3.UP * randf_range(0.2, 1.5)
		fx.emit(&"motes", at, Vector2.ONE * randf_range(0.12, 0.22), Vector3.UP * randf_range(0.5, 2.0), randf_range(0.8, 1.6), 0.0, HOLY)


static func _column(radius: float) -> CylinderMesh:
	var column := CylinderMesh.new()
	column.top_radius = radius
	column.bottom_radius = radius
	column.height = 40.0
	column.cap_top = false
	column.cap_bottom = false
	column.radial_segments = 32
	return column
