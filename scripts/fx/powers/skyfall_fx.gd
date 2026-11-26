class_name SkyfallFx
extends RefCounted
## Skyfall's look: the hero blasts off in a ring of dust, trails wind on the way up and fire like a
## meteor on the way down, and a burning ring closes on the landing spot just before it strikes. The
## impact is a fireball and a blinding flash, shockwaves one after another, the ground cracked into a
## glowing crater, rock and sparks flung out, dust and soot rolling away. Molten Crater keeps the
## crater burning; Second Impact strikes again, smaller.

const FIRE := Color(1.0, 0.5, 0.18)
const MAGMA := Color(1.0, 0.42, 0.12)
const ROCK := Color(0.38, 0.34, 0.3)
const WAVE := Color(1.0, 0.75, 0.45)
const WIND := Color(0.8, 0.85, 0.9, 0.5)
## The landing's shockwaves: radius (share of the impact's), screen offset and delay (s).
const WAVES := [[0.6, 0.04, 0.0], [0.9, 0.03, 0.09], [1.15, 0.02, 0.18]]


static func take_off(at: Vector3) -> void:
	var fx := PowerFx.node()
	fx.shockwave(at, 2.5, 0.3, WAVE, 0.02, 0.6)
	fx.puff_ring(&"dust", at, 0.6, 10, Vector2(1.0, 1.5), 4.5, Vector2(0.7, 1.1))
	fx.debris(at, 8, Vector2(0.08, 0.18), Vector2(1.5, 4.0), Vector2(3.0, 6.0), ROCK, 1.1)
	var cracks := fx.ground(PowerFx.CRACKS, at, Vector3.FORWARD, 1.8, PI, 1, {"front": 1.4, "crater": 0.4, "heat": 0.0,
			"fade": 0.0, "seed": randf() * 10.0, "crack_count": 7.0})
	fx.fade(cracks, "fade", 1.0, 0.6, 1.0)
	fx.free_later(1.7, [cracks])


## Every frame in the air at `at` (the hero, high up): wind on the way up, a meteor's fire coming down.
static func trail(at: Vector3, falling: bool) -> void:
	var fx := PowerFx.node()
	if not falling:
		if randf() < 0.5:
			fx.emit_streak(&"wisps", at + PowerFx.jitter(0.3), 0.04, 0.8, Vector3.DOWN * 4.0, 0.2, WIND)
		return
	fx.emit(&"fire", at + PowerFx.jitter(0.2), Vector2.ONE * randf_range(0.9, 1.3), Vector3.UP * 2.0, randf_range(0.25, 0.4),
			randf_range(-1.0, 1.0))
	fx.emit_streak(&"embers", at, 0.04, 0.2, Vector3.UP * randf_range(1.5, 3.0) + PowerFx.jitter(1.0), randf_range(0.4, 0.8))
	if randf() < 0.4:
		fx.emit(&"soot", at + Vector3.UP * 0.3, Vector2.ONE * 1.2, Vector3.UP, 0.8, randf_range(-0.6, 0.6))


## A burning ring closing on center over seconds, before an impact of radius m.
static func cue(center: Vector3, radius: float, seconds: float) -> void:
	var fx := PowerFx.node()
	var ring := fx.ground(PowerFx.SHOCK, center, Vector3.FORWARD, radius + 1.0, PI, 0,
			{"radius": radius, "width": 0.5, "strength": 0.01, "amount": 1.0, "color": FIRE, "brightness": 1.6})
	var lamp := fx.light(center + Vector3.UP * 0.5, FIRE, 0.0, radius * 1.5)
	var tween := fx.create_tween().set_parallel()
	tween.tween_property(ring, "shader_parameter/radius", radius * 0.15, seconds).set_ease(Tween.EASE_IN)
	tween.tween_property(lamp, "light_energy", 2.0, seconds)
	tween.chain().tween_callback(func() -> void:
		PowerFx.node_of(ring).queue_free()
		lamp.queue_free())


## The impact at center, radius m; crater_seconds > 0 keeps the crater burning (Molten Crater).
static func impact(center: Vector3, radius: float, crater_seconds: float) -> void:
	var fx := PowerFx.node()
	fx.emit(&"flash", center + Vector3.UP, Vector2.ONE * radius * 1.6, Vector3.ZERO, 0.3, 0.0, Color(1.0, 0.7, 0.4))
	_fireballs(fx, center, 7)
	fx.flare(center + Vector3.UP * 2.0, FIRE, 8.0, radius * 3.0, 0.8, true)
	for wave: Array in WAVES:
		fx.create_tween().tween_callback(fx.shockwave.bind(center, radius * wave[0], 0.4, WAVE, wave[1], 1.0)).set_delay(wave[2])
	var cracks := fx.ground(PowerFx.CRACKS, center, Vector3.FORWARD, radius + 2.0, PI, 1, {"front": 0.0, "crater": radius * 0.3,
			"heat": 1.0, "fade": 0.0, "seed": randf() * 10.0, "glow_color": MAGMA, "crack_count": 12.0})
	fx.fade(cracks, "front", radius + 1.0, 0.12)
	fx.puff_ring(&"dust", center, radius * 0.3, 20, Vector2(1.6, 2.6), 9.0, Vector2(1.0, 1.7))
	fx.puff_ring(&"soot", center, radius * 0.2, 8, Vector2(1.8, 2.6), 3.0, Vector2(1.4, 2.2))
	fx.debris(center, 26, Vector2(0.15, 0.4), Vector2(3.0, 9.0), Vector2(5.0, 11.0), ROCK, 1.7)
	fx.spray(&"sparks", center + Vector3.UP * 0.5, 24, Vector2(5.0, 12.0), Vector2(2.0, 8.0), 0.06, 0.55, Vector2(0.4, 0.8))
	fx.spray(&"embers", center + Vector3.UP * 0.5, 40, Vector2(1.0, 6.0), Vector2(2.0, 6.0), 0.04, 0.18, Vector2(0.9, 1.8))
	if crater_seconds > 0.0:
		_burn(fx, center, radius, cracks, crater_seconds)
		return
	fx.fade(cracks, "heat", 0.0, 1.6)
	fx.fade(cracks, "fade", 1.0, 0.8, 2.0)
	fx.free_later(2.9, [cracks])


## Second Impact: a smaller strike at center, radius m.
static func second(center: Vector3, radius: float) -> void:
	var fx := PowerFx.node()
	fx.emit(&"flash", center + Vector3.UP, Vector2.ONE * radius * 1.2, Vector3.ZERO, 0.25, 0.0, Color(1.0, 0.7, 0.4))
	_fireballs(fx, center, 4)
	fx.shockwave(center, radius * 1.1, 0.4, WAVE, 0.03, 0.9)
	fx.puff_ring(&"dust", center, radius * 0.3, 12, Vector2(1.4, 2.2), 7.0, Vector2(0.9, 1.4))
	fx.debris(center, 12, Vector2(0.12, 0.3), Vector2(2.0, 7.0), Vector2(4.0, 8.0), ROCK, 1.5)
	fx.flare(center + Vector3.UP * 2.0, FIRE, 5.0, radius * 2.5, 0.6, true)


static func _fireballs(fx: PowerFx, center: Vector3, count: int) -> void:
	for i in count:
		var at := center + PowerFx.jitter(0.8) + Vector3.UP * 0.6
		fx.emit(&"fireball", at, Vector2.ONE * randf_range(1.6, 2.4), PowerFx.outward(center, at) * 3.0 + Vector3.UP * 2.0,
				randf_range(0.35, 0.55), randf_range(-3.0, 3.0))


## Molten Crater: the cracks glow and flicker with fire for seconds, then cool.
static func _burn(fx: PowerFx, center: Vector3, radius: float, cracks: ShaderMaterial, seconds: float) -> void:
	var lamp := fx.light(center + Vector3.UP * 1.2, MAGMA, 2.0, radius * 2.0)
	fx.over(seconds, func(progress: float) -> void:
		var now := progress * seconds
		cracks.set_shader_parameter("heat", 0.75 + 0.25 * sin(now * 5.0))
		lamp.light_energy = 2.0 * (0.8 + 0.25 * sin(now * 31.0) * sin(now * 17.0)) * clampf((seconds - now) / 0.6, 0.0, 1.0)
		if randf() < 0.5:
			var at := PowerFx.band_point(center, Vector3.FORWARD, PI, 0.5, radius * 0.9)
			var size := randf_range(0.7, 1.1)
			fx.emit(&"fire", at, Vector2(size, size * 1.3), Vector3.UP * 0.6, randf_range(0.4, 0.7))
		if randf() < 0.5:
			var at := PowerFx.band_point(center, Vector3.FORWARD, PI, 0.5, radius) + Vector3.UP * 0.1
			fx.emit_streak(&"embers", at, 0.035, 0.15, Vector3.UP * randf_range(1.5, 3.0) + PowerFx.jitter(0.6), randf_range(0.7, 1.3))
		if randf() < 0.1:
			var at := PowerFx.band_point(center, Vector3.FORWARD, PI, 0.5, radius)
			fx.emit(&"soot", at + Vector3.UP * 0.6, Vector2.ONE * randf_range(1.4, 2.0), Vector3.UP * 1.2, randf_range(1.2, 1.8),
					randf_range(-0.6, 0.6))
	, lamp.queue_free)
	fx.fade(cracks, "heat", 0.0, 0.8, seconds)
	fx.fade(cracks, "fade", 1.0, 0.8, seconds + 0.6)
	fx.free_later(seconds + 1.5, [cracks])
