class_name EarthquakeFx
extends RefCounted
## Earthquake Leap's look: the hero kicks off in a burst of dust and clods. Where he lands the ground is beaten
## into a crater, slabs of it heaved up and tipped over all round, fissures split out from it, and a wall of
## dust and flying rock rolls off. Aftershock leaves the fissures and the roots of the slabs glowing like a
## wound in the earth; every tremor jolts the slabs and spits grit and embers, until it cools and they sink back.

const MAGMA := PowerFx.MAGMA
const WAVE := Color(0.9, 0.8, 0.65)
## How long the slabs lie before they sink back (s).
const SETTLED := 1.9

## The slabs of the last aftershock, which its tremors jolt.
static var _slabs: ShaderMaterial


static func take_off(at: Vector3) -> void:
	var fx := PowerFx.node()
	fx.puff_ring(&"dust", at, 0.5, 8, Vector2(0.9, 1.4), 3.5, Vector2(0.6, 1.0))
	fx.debris(at, 10, Vector2(0.06, 0.18), Vector2(1.5, 4.0), Vector2(2.5, 5.0), PowerFx.ROCK, 1.1)
	var broken := fx.ground(PowerFx.CRACKS, at, Vector3.FORWARD, 1.5, PI, 0, {"front": 1.1, "crater": 0.4, "seed": randf() * 9.0, "gape": 0.8})
	fx.fade(broken, "fade", 1.0, 0.7, 0.7)
	fx.free_later(1.45, [broken])


## The landing at center, out to radius m; quake_seconds > 0 for Aftershock.
static func land(center: Vector3, radius: float, quake_seconds: float) -> void:
	var fx := PowerFx.node()
	var quake := quake_seconds > 0.0
	var stay := maxf(SETTLED, quake_seconds + 0.3)
	var broken := fx.ground(PowerFx.CRACKS, center, Vector3.FORWARD, radius + 1.8, PI, 0, {"front": 0.0, "crater": radius * 0.32,
			"heat": 1.0 if quake else 0.0, "seed": randf() * 9.0, "glow_color": MAGMA, "gape": 1.15, "crack_count": 9.0})
	fx.fade(broken, "front", radius + 0.9, 0.13)
	fx.fade(broken, "fade", 1.0, 0.9, stay)
	fx.free_later(stay + 0.95, [broken])
	_slabs = fx.upheaval(center, radius * 0.3, radius * 0.92, 12 + int(radius * 2.0), Vector2(0.55, 1.25), Vector2(0.4, 1.05), stay,
			1.0 if quake else 0.0)
	fx.shockwave(center, radius * 1.3, 0.45, WAVE, 0.04, 1.1, 0.22)
	# A wall of dust, then a lower, slower one behind it.
	fx.puff_ring(&"dust", center, radius * 0.4, 20, Vector2(1.6, 2.6), 8.5, Vector2(1.0, 1.6))
	fx.puff_ring(&"dust", center, radius * 0.75, 12, Vector2(1.2, 1.9), 3.5, Vector2(1.2, 2.0))
	fx.debris(center, 26, Vector2(0.1, 0.42), Vector2(2.0, 8.0), Vector2(4.0, 9.0), PowerFx.ROCK, 1.8)
	fx.spray(&"sparks", center + Vector3.UP * 0.3, 10, Vector2(3.0, 8.0), Vector2(1.0, 4.0), 0.04, 0.35, Vector2(0.25, 0.45), WAVE)
	fx.flare(center + Vector3.UP * 1.5, MAGMA if quake else WAVE, 3.0 if quake else 1.8, radius * 1.8, 0.45)
	if not quake:
		return
	var slabs := _slabs
	var lamp := fx.light(center + Vector3.UP, MAGMA, 0.0, radius * 1.8)
	fx.over(quake_seconds, func(progress: float) -> void:
		var now := progress * quake_seconds
		var pulse := (0.7 + 0.3 * sin(now * 7.0)) * clampf((quake_seconds - now) / 0.6, 0.0, 1.0)
		broken.set_shader_parameter("heat", pulse)
		slabs.set_shader_parameter("heat", pulse)
		lamp.light_energy = 2.2 * pulse
		if randf() < 0.35:
			var at := PowerFx.band_point(center, Vector3.FORWARD, PI, 0.5, radius)
			fx.emit_streak(&"embers", at + Vector3.UP * 0.1, 0.035, 0.15, Vector3.UP * randf_range(1.5, 3.5) + PowerFx.jitter(0.6),
					randf_range(0.6, 1.1))
		if randf() < 0.14:
			var at := PowerFx.band_point(center, Vector3.FORWARD, PI, 0.5, radius * 0.9)
			fx.emit(&"soot", at + Vector3.UP * 0.3, Vector2.ONE * randf_range(0.9, 1.4), Vector3.UP * 0.8, randf_range(0.9, 1.5),
					randf_range(-0.6, 0.6))
	, lamp.queue_free)


## An aftershock's tick at center: the ground shudders, the slabs jump and grit flies out of the fissures.
static func tremor(center: Vector3, radius: float) -> void:
	var fx := PowerFx.node()
	fx.shockwave(center, radius * 0.95, 0.3, WAVE, 0.015, 0.6, 0.08)
	if _slabs:
		_slabs.set_shader_parameter("jolt", 1.0)
		fx.fade(_slabs, "jolt", 0.0, 0.32)
	for i in 5:
		var at := PowerFx.band_point(center, Vector3.FORWARD, PI, radius * 0.3, radius * 0.9)
		fx.emit(&"dust", at + Vector3.UP * 0.3, Vector2.ONE * randf_range(0.9, 1.4), PowerFx.outward(center, at) * 1.5 + Vector3.UP * 0.6,
				randf_range(0.7, 1.1), randf_range(-0.8, 0.8))
		fx.debris(at, 2, Vector2(0.05, 0.16), Vector2(0.5, 2.0), Vector2(2.5, 5.0), PowerFx.ROCK, 0.9)
