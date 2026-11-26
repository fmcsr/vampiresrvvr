class_name EarthquakeFx
extends RefCounted
## Earthquake Leap's look: dust kicked up at take-off; on landing the ground cracks out from a crater,
## a shockwave and a ring of dust roll out and rocks fly. Aftershock leaves the cracks glowing like a
## wound in the earth that shudders out dust, grit and embers while it lasts.

const ROCK := Color(0.4, 0.36, 0.31)
const MAGMA := Color(1.0, 0.42, 0.12)
const WAVE := Color(0.9, 0.8, 0.65)


static func take_off(at: Vector3) -> void:
	var fx := PowerFx.node()
	fx.puff_ring(&"dust", at, 0.5, 6, Vector2(0.8, 1.2), 3.0, Vector2(0.6, 0.9))
	fx.debris(at, 5, Vector2(0.06, 0.14), Vector2(1.0, 3.0), Vector2(2.0, 4.0), ROCK, 0.9)


## The landing at center, out to radius m; quake_seconds > 0 for Aftershock.
static func land(center: Vector3, radius: float, quake_seconds: float) -> void:
	var fx := PowerFx.node()
	var quake := quake_seconds > 0.0
	var cracks := fx.ground(PowerFx.CRACKS, center, Vector3.FORWARD, radius + 1.5, PI, 1, {"front": 0.0, "crater": 0.9,
			"heat": 1.0 if quake else 0.0, "fade": 0.0, "seed": randf() * 10.0, "glow_color": MAGMA})
	fx.fade(cracks, "front", radius + 0.5, 0.15)
	fx.shockwave(center, radius * 1.15, 0.45, WAVE, 0.035, 1.0)
	fx.puff_ring(&"dust", center, 0.8, 16, Vector2(1.3, 2.0), 7.5, Vector2(0.9, 1.4))
	fx.debris(center, 18, Vector2(0.12, 0.3), Vector2(2.0, 6.5), Vector2(4.0, 8.0), ROCK, 1.5)
	fx.emit(&"flash", center + Vector3.UP * 0.5, Vector2.ONE * 3.0, Vector3.ZERO, 0.15, 0.0, Color(1.0, 0.85, 0.6, 0.6))
	if not quake:
		fx.fade(cracks, "fade", 1.0, 0.8, 2.0)
		fx.free_later(2.9, [cracks])
		return
	var lamp := fx.light(center + Vector3.UP, MAGMA, 0.0, radius * 1.8)
	fx.over(quake_seconds, func(progress: float) -> void:
		var now := progress * quake_seconds
		var pulse := 0.7 + 0.3 * sin(now * 7.0)
		cracks.set_shader_parameter("heat", pulse)
		lamp.light_energy = 1.5 * pulse * clampf((quake_seconds - now) / 0.5, 0.0, 1.0)
		if randf() < 0.3:
			var at := PowerFx.band_point(center, Vector3.FORWARD, PI, 0.5, radius)
			fx.emit(&"dust", at + Vector3.UP * 0.2, Vector2.ONE * randf_range(0.8, 1.3), Vector3.UP * 0.6, randf_range(0.6, 1.0),
					randf_range(-0.8, 0.8))
		if randf() < 0.2:
			var at := PowerFx.band_point(center, Vector3.FORWARD, PI, 0.5, radius) + Vector3.UP * 0.1
			fx.emit_streak(&"embers", at, 0.035, 0.14, Vector3.UP * randf_range(1.5, 3.0) + PowerFx.jitter(0.6), randf_range(0.6, 1.1))
	, lamp.queue_free)
	fx.fade(cracks, "heat", 0.0, 0.6, quake_seconds)
	fx.fade(cracks, "fade", 1.0, 0.8, quake_seconds + 0.4)
	fx.free_later(quake_seconds + 1.3, [cracks])


## An aftershock's tick at center: the ground shudders.
static func tremor(center: Vector3, radius: float) -> void:
	var fx := PowerFx.node()
	fx.shockwave(center, radius * 0.9, 0.3, WAVE, 0.012, 0.6)
	fx.puff_ring(&"dust", center, radius * 0.5, 6, Vector2(0.8, 1.2), 3.0, Vector2(0.6, 0.9))
	fx.debris(center, 3, Vector2(0.06, 0.12), Vector2(1.0, 3.0), Vector2(2.0, 3.5), ROCK, 0.8)
