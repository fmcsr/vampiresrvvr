class_name EliteFx
extends RefCounted
## The elites' look: the Hooded Stalker trails shadow smoke and wisps in its aura color, sinks into a
## pool of shadow that stains the ground, rises out of a burst of shadow where its warning was drawn,
## and strikes in a ring of shadow, sparks and a flash; it dies in an explosion of shadow.

## The ground a shadow pool stains (scorch.gdshader's colors).
const STAIN := {"char_color": Color(0.02, 0.01, 0.02), "soot_color": Color(0.08, 0.03, 0.05),
		"hot_color": Color(0.9, 0.2, 0.35), "cold_color": Color(0.3, 0.03, 0.1), "ember_amount": 0.25}


## Shadow rising off it as it moves, at its feet; called every frame.
static func aura(at: Vector3, color: Color) -> void:
	var fx := PowerFx.node()
	if randf() < 0.12:
		fx.emit(&"shadow", at + PowerFx.jitter(0.3) + Vector3.UP * 0.3, Vector2.ONE * randf_range(0.8, 1.2),
				Vector3.UP * 0.5, randf_range(0.5, 0.8), randf_range(-1.0, 1.0))
	if randf() < 0.1:
		fx.emit_streak(&"wisps", at + PowerFx.jitter(0.35) + Vector3.UP * randf_range(0.3, 1.6), 0.04, 0.4,
				Vector3.UP * randf_range(1.0, 2.2), randf_range(0.4, 0.7), color)


## It sinks into a pool of shadow at `at`.
static func sink(at: Vector3, color: Color) -> void:
	var fx := PowerFx.node()
	for i in 7:
		fx.emit(&"shadow", at + PowerFx.jitter(0.5) + Vector3.UP * randf_range(0.2, 1.4), Vector2.ONE * randf_range(1.1, 1.6),
				Vector3.UP * randf_range(0.3, 0.9), randf_range(0.6, 0.9), randf_range(-1.0, 1.0))
	fx.spray(&"wisps", at + Vector3.UP * 0.8, 10, Vector2(0.5, 2.0), Vector2(1.0, 3.0), 0.05, 0.5, Vector2(0.3, 0.5), color)
	_stain(fx, at, 1.3, 1.2)


## A warning of radius m filling on the ground at center: the caller sets its "progress" (0..1) and
## clears it with clear().
static func warn(center: Vector3, radius: float, color: Color) -> ShaderMaterial:
	return PowerFx.node().ground(PowerFx.WARNING, center, Vector3.FORWARD, radius, PI, 1,
			{"color": color, "progress": 0.0, "fade": 0.0, "radius": radius, "lane": false})


## Shadow gathering at a warning's edge while it fills; called every frame.
static func gather(center: Vector3, radius: float, color: Color) -> void:
	var fx := PowerFx.node()
	if randf() < 0.4:
		var out := Vector3.FORWARD.rotated(Vector3.UP, randf() * TAU)
		fx.emit(&"motes", center + out * radius * randf_range(0.85, 1.0) + Vector3.UP * 0.1, Vector2.ONE * randf_range(0.1, 0.16),
				Vector3.UP * randf_range(1.0, 2.0) - out * 0.6, randf_range(0.4, 0.6), 0.0, color)
	if randf() < 0.15:
		fx.emit(&"shadow", center + PowerFx.jitter(0.4) + Vector3.UP * 0.2, Vector2.ONE * randf_range(0.7, 1.0),
				Vector3.UP * 0.4, randf_range(0.4, 0.6), randf_range(-1.0, 1.0))


## Takes a warning away.
static func clear(warning: ShaderMaterial) -> void:
	var fx := PowerFx.node()
	fx.fade(warning, "fade", 1.0, 0.15)
	fx.free_later(0.2, [warning])


## It rises out of the shadows at `at`.
static func rise(at: Vector3, color: Color) -> void:
	var fx := PowerFx.node()
	fx.puff_ring(&"shadow", at, 0.4, 10, Vector2(1.0, 1.5), 3.0, Vector2(0.5, 0.8))
	fx.spray(&"wisps", at + Vector3.UP * 0.6, 12, Vector2(1.0, 3.0), Vector2(2.0, 5.0), 0.05, 0.6, Vector2(0.3, 0.5), color)
	fx.emit(&"flash", at + Vector3.UP, Vector2.ONE * 2.0, Vector3.ZERO, 0.15, 0.0, color)


## The strike lands on everything within radius m of center.
static func strike(center: Vector3, radius: float, color: Color) -> void:
	var fx := PowerFx.node()
	fx.shockwave(center, radius * 1.1, 0.3, color, 0.03, 0.8, 0.6)
	fx.puff_ring(&"shadow", center, radius * 0.5, 12, Vector2(1.0, 1.5), 5.0, Vector2(0.5, 0.8))
	fx.spray(&"sparks", center + Vector3.UP * 1.0, 14, Vector2(3.0, 8.0), Vector2(0.5, 3.0), 0.03, 0.25, Vector2(0.2, 0.4))
	fx.spray(&"wisps", center + Vector3.UP * 0.8, 16, Vector2(3.0, 7.0), Vector2(0.5, 2.5), 0.05, 0.6, Vector2(0.3, 0.5), color)
	fx.emit(&"flash", center + Vector3.UP * 0.9, Vector2.ONE * radius * 0.8, Vector3.ZERO, 0.15, 0.0, color)
	fx.flare(center + Vector3.UP * 1.2, color, 2.5, radius * 3.0, 0.4)
	_stain(fx, center, radius, 1.6)


## Its arrival out of the shadows (and its retreat into them).
static func arrive(at: Vector3, color: Color) -> void:
	var fx := PowerFx.node()
	for i in 10:
		fx.emit(&"shadow", at + PowerFx.jitter(0.6) + Vector3.UP * randf_range(0.2, 2.0), Vector2.ONE * randf_range(1.2, 1.8),
				Vector3.UP * randf_range(0.5, 1.2), randf_range(0.7, 1.1), randf_range(-1.0, 1.0))
	fx.spray(&"wisps", at + Vector3.UP, 14, Vector2(1.0, 3.0), Vector2(1.0, 4.0), 0.05, 0.6, Vector2(0.4, 0.7), color)


## It dies in an explosion of shadow.
static func death(at: Vector3, color: Color) -> void:
	var fx := PowerFx.node()
	fx.shockwave(at, 4.0, 0.45, color, 0.035, 1.0, 0.5)
	fx.puff_ring(&"shadow", at, 0.6, 16, Vector2(1.3, 2.0), 6.0, Vector2(0.7, 1.1))
	fx.spray(&"wisps", at + Vector3.UP, 30, Vector2(3.0, 9.0), Vector2(1.0, 5.0), 0.06, 0.8, Vector2(0.4, 0.8), color)
	fx.flare(at + Vector3.UP * 1.2, color, 4.0, 9.0, 0.7)
	_stain(fx, at, 2.2, 2.0)


static func _stain(fx: PowerFx, at: Vector3, radius: float, seconds: float) -> void:
	var params := STAIN.duplicate()
	params.merge({"front": radius, "heat": 1.0, "fade": 0.0})
	var stain := fx.ground(PowerFx.SCORCH, at, Vector3.FORWARD, radius + 0.6, PI, 1, params)
	fx.fade(stain, "heat", 0.0, seconds * 0.6)
	fx.fade(stain, "fade", 1.0, seconds * 0.5, seconds * 0.5)
	fx.free_later(seconds + 0.1, [stain])
