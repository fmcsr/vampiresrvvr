class_name FrostNovaFx
extends RefCounted
## Frost Nova's look: a cold flash, then frost racing out over the ground to the edge of the nova
## behind a shockwave of bitter air, ice shards and chunks flung outward and mist rolling after them.
## The frost glitters and breathes mist while the enemies stay frozen, then breaks up and melts; each
## frozen enemy is caught in a burst of ice.

const LIGHT := Color(0.6, 0.85, 1.0)
const ICE := Color(0.75, 0.9, 1.0)
const SPARKLE := Color(0.7, 0.9, 1.0)
const SWEEP := 0.35


## A nova of radius m around center; frozen are the enemies it froze for freeze_seconds.
static func play(center: Vector3, radius: float, freeze_seconds: float, frozen: Array[Enemy]) -> void:
	var fx := PowerFx.node()
	var chest := center + Vector3.UP * 1.0
	fx.emit(&"flash", chest, Vector2.ONE * 4.0, Vector3.ZERO, 0.25, 0.0, Color(0.55, 0.85, 1.0))
	fx.flare(chest, LIGHT, 5.0, radius * 1.8, 0.9)
	fx.shockwave(center, radius * 1.1, 0.45, ICE, 0.03)
	var frost := fx.ground(PowerFx.FROST, center, Vector3.FORWARD, radius + 1.2, PI, 1, {"front": 0.0, "rim": 1.0, "melt": 0.0})
	var reached := PowerFx.by_distance(center, frozen)
	var counts := {}
	fx.sweep(radius, SWEEP, func(from: float, to: float) -> void:
		frost.set_shader_parameter("front", to)
		for i in PowerFx.count(counts, &"shards", 0.5, PI, from, to):
			var at := PowerFx.band_point(center, Vector3.FORWARD, PI, maxf(to - 0.6, 0.3), to) + Vector3.UP * randf_range(0.1, 0.6)
			fx.emit_streak(&"shards", at, 0.06, 0.45, PowerFx.outward(center, at) * randf_range(7.0, 13.0)
					+ Vector3.UP * randf_range(1.5, 5.0), randf_range(0.35, 0.65))
		for i in PowerFx.count(counts, &"mist", 0.16, PI, from, to):
			var at := PowerFx.band_point(center, Vector3.FORWARD, PI, maxf(to - 0.8, 0.3), to)
			fx.emit(&"mist", at + Vector3.UP * 0.4, Vector2.ONE * randf_range(1.6, 2.4), PowerFx.outward(center, at)
					* randf_range(2.0, 3.5), randf_range(1.2, 1.8), randf_range(-0.5, 0.5))
		for i in PowerFx.count(counts, &"chunks", 0.12, PI, from, to):
			var at := PowerFx.band_point(center, Vector3.FORWARD, PI, maxf(to - 0.5, 0.3), to)
			fx.emit(&"debris", at + Vector3.UP * 0.2, Vector2.ONE * randf_range(0.12, 0.26), PowerFx.outward(center, at)
					* randf_range(2.0, 5.0) + Vector3.UP * randf_range(3.0, 6.0), randf_range(0.9, 1.3), randf_range(-8.0, 8.0), ICE)
		for at: Vector3 in PowerFx.take_reached(reached, to):
			encase(fx, at)
	, func() -> void:
		fx.fade(frost, "rim", 0.0, 0.4))
	fx.over(freeze_seconds, func(_progress: float) -> void:
		if randf() < 0.5:
			var at := PowerFx.band_point(center, Vector3.FORWARD, PI, 0.6, radius) + Vector3.UP * randf_range(0.1, 0.8)
			fx.emit(&"motes", at, Vector2.ONE * randf_range(0.12, 0.2), Vector3.UP * 0.2, randf_range(0.6, 1.0), 0.0, SPARKLE)
		if randf() < 0.12:
			var at := PowerFx.band_point(center, Vector3.FORWARD, PI, 0.6, radius)
			fx.emit(&"mist", at + Vector3.UP * 0.3, Vector2.ONE * randf_range(1.4, 2.0), PowerFx.jitter(0.6),
					randf_range(1.2, 1.8), randf_range(-0.4, 0.4)))
	fx.fade(frost, "melt", 1.0, 1.2, freeze_seconds)
	fx.free_later(freeze_seconds + 1.3, [frost])


## An enemy caught in the nova: a burst of ice and cold mist around it.
static func encase(fx: PowerFx, at: Vector3) -> void:
	fx.spray(&"shards", at + Vector3.UP * 0.9, 6, Vector2(2.0, 4.5), Vector2(1.0, 3.5), 0.05, 0.35, Vector2(0.3, 0.5))
	fx.emit(&"mist", at + Vector3.UP * 0.8, Vector2.ONE * 1.6, Vector3.UP * 0.3, 1.0, randf_range(-0.5, 0.5))
	for i in 3:
		fx.emit(&"motes", at + Vector3.UP * randf_range(0.5, 1.6) + PowerFx.jitter(0.4), Vector2.ONE * 0.18, Vector3.ZERO,
				randf_range(0.8, 1.4), 0.0, SPARKLE)
