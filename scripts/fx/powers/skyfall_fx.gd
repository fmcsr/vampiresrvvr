class_name SkyfallFx
extends RefCounted
## Skyfall's look: the hero blasts off, tearing up the ground under him, and trails wind on the way up and a
## meteor's fire on the way down; under him the ground heats, splits and trembles. The impact drives a crater
## into it: great slabs heaved up all round with molten roots, glowing fissures out past them, a column of fire
## and soot, a wall of dust, rock and coals raining down. Molten Crater keeps it burning; Second Impact strikes
## it again, jolting the slabs and flaring the fissures up.

const FIRE := Color(1.0, 0.5, 0.18)
const MAGMA := PowerFx.MAGMA
const COAL := Color(0.2, 0.14, 0.11, 0.2)
## Tints its flames, so that many at once don't burn out to white.
const SMOLDER := Color(0.62, 0.55, 0.5)
const WAVE := Color(1.0, 0.75, 0.45)
const WIND := Color(0.8, 0.85, 0.9, 0.5)
## How long the slabs stand after the impact, and the fissures take to cool (s).
const SETTLED := 2.2
const COOLING := 1.8

## The last impact's crater, which a second impact strikes again.
static var _slabs: ShaderMaterial
static var _broken: ShaderMaterial


static func take_off(at: Vector3) -> void:
	var fx := PowerFx.node()
	fx.shockwave(at, 2.8, 0.3, WAVE, 0.025, 0.7, 0.2)
	fx.puff_ring(&"dust", at, 0.6, 14, Vector2(1.1, 1.8), 5.0, Vector2(0.7, 1.2))
	fx.debris(at, 14, Vector2(0.08, 0.26), Vector2(1.5, 4.5), Vector2(3.0, 7.0), PowerFx.ROCK, 1.4)
	fx.upheaval(at, 0.35, 0.9, 6, Vector2(0.35, 0.7), Vector2(0.4, 0.9), 0.9)
	var broken := fx.ground(PowerFx.CRACKS, at, Vector3.FORWARD, 2.0, PI, 0, {"front": 1.5, "crater": 0.6, "fade": 0.0, "seed": randf() * 9.0,
			"crack_count": 7.0})
	fx.fade(broken, "fade", 1.0, 0.7, 0.9)
	fx.free_later(1.65, [broken])


## Every frame in the air at `at` (the hero, high up): wind on the way up, a meteor's fire coming down.
static func trail(at: Vector3, falling: bool) -> void:
	var fx := PowerFx.node()
	if not falling:
		if randf() < 0.6:
			fx.emit_streak(&"wisps", at + PowerFx.jitter(0.4), 0.04, 1.0, Vector3.DOWN * 5.0, 0.22, WIND)
		return
	for i in 2:
		fx.emit(&"fire", at + PowerFx.jitter(0.3) + Vector3.UP * randf_range(0.0, 0.5), Vector2.ONE * randf_range(1.1, 1.8), Vector3.UP * 3.0,
				randf_range(0.25, 0.45), randf_range(-1.0, 1.0), SMOLDER.lightened(0.3))
	fx.emit_streak(&"embers", at, 0.04, 0.22, Vector3.UP * randf_range(2.0, 4.0) + PowerFx.jitter(1.2), randf_range(0.5, 0.9))
	if randf() < 0.5:
		fx.emit(&"soot", at + Vector3.UP * 0.6, Vector2.ONE * randf_range(1.2, 1.7), Vector3.UP, 0.9, randf_range(-0.6, 0.6))


## The ground heats up, splits and trembles under center for seconds, before an impact of radius m.
static func cue(center: Vector3, radius: float, seconds: float) -> void:
	var fx := PowerFx.node()
	var broken := fx.ground(PowerFx.CRACKS, center, Vector3.FORWARD, radius + 1.0, PI, 0, {"front": 0.0, "crater": 0.0, "heat": 0.25, "fade": 0.0,
			"seed": _seed(center), "glow_color": MAGMA, "crack_count": 9.0, "gape": 0.5})
	fx.fade(broken, "front", radius * 0.95, seconds)
	fx.fade(broken, "heat", 1.0, seconds)
	fx.free_later(seconds + 0.12, [broken])
	var lamp := fx.light(center + Vector3.UP * 0.6, FIRE, 0.0, radius * 1.6)
	fx.over(seconds, func(progress: float) -> void:
		lamp.light_energy = 3.0 * progress * progress
		if randf() < 0.3 + 0.6 * progress:
			fx.debris(PowerFx.band_point(center, Vector3.FORWARD, PI, 0.0, radius * 0.85), 1, Vector2(0.05, 0.14), Vector2(0.0, 0.4),
					Vector2(0.8, 2.0) * (0.5 + progress), PowerFx.ROCK, 0.6)
		if randf() < 0.3:
			fx.emit(&"dust", PowerFx.band_point(center, Vector3.FORWARD, PI, 0.0, radius) + Vector3.UP * 0.2, Vector2.ONE * randf_range(0.7, 1.1),
					Vector3.UP * 0.8, 0.6, randf_range(-0.8, 0.8))
	, lamp.queue_free)


## The impact at center, radius m; crater_seconds > 0 keeps the crater burning (Molten Crater).
static func impact(center: Vector3, radius: float, crater_seconds: float) -> void:
	var fx := PowerFx.node()
	var stay := maxf(SETTLED, crater_seconds + 0.2)
	_broken = fx.ground(PowerFx.CRACKS, center, Vector3.FORWARD, radius + 2.2, PI, 0, {"front": 0.0, "crater": radius * 0.34, "heat": 1.0,
			"fade": 0.0, "seed": _seed(center), "glow_color": MAGMA, "crack_count": 9.0, "gape": 1.05})
	fx.fade(_broken, "front", radius + 1.2, 0.1)
	fx.fade(_broken, "fade", 1.0, 0.9, stay)
	fx.free_later(stay + 0.95, [_broken])
	_slabs = fx.upheaval(center, radius * 0.32, radius * 0.95, 14 + int(radius * 1.5), Vector2(0.75, 1.55), Vector2(0.45, 1.15), stay, 1.0)
	if crater_seconds > 0.0:
		_burn(fx, center, radius, _broken, _slabs, crater_seconds)
	else:
		fx.fade(_broken, "heat", 0.0, COOLING, 0.15)
		fx.fade(_slabs, "heat", 0.0, COOLING, 0.15)
	_eruption(fx, center, radius, 7.0)
	fx.shockwave(center, radius * 1.3, 0.45, WAVE, 0.045, 1.2, 0.3)
	fx.create_tween().tween_callback(fx.shockwave.bind(center, radius * 0.9, 0.4, WAVE, 0.025, 0.9, 0.15)).set_delay(0.1)
	fx.puff_ring(&"dust", center, radius * 0.45, 24, Vector2(1.8, 2.9), 9.5, Vector2(1.1, 1.8))
	fx.puff_ring(&"dust", center, radius * 0.8, 14, Vector2(1.4, 2.2), 4.0, Vector2(1.4, 2.3))
	fx.puff_ring(&"soot", center, radius * 0.25, 9, Vector2(1.8, 2.6), 3.0, Vector2(1.4, 2.2))
	fx.debris(center, 30, Vector2(0.14, 0.55), Vector2(3.0, 10.0), Vector2(5.0, 11.0), PowerFx.ROCK, 2.0)
	fx.debris(center, 14, Vector2(0.08, 0.2), Vector2(2.0, 8.0), Vector2(5.0, 11.0), COAL, 1.9)
	fx.spray(&"sparks", center + Vector3.UP * 0.5, 22, Vector2(5.0, 12.0), Vector2(2.0, 9.0), 0.055, 0.5, Vector2(0.4, 0.8))
	fx.spray(&"embers", center + Vector3.UP * 0.5, 40, Vector2(1.0, 6.0), Vector2(2.0, 6.0), 0.04, 0.18, Vector2(0.9, 1.8))


## Second Impact: the crater at center is struck again, radius m.
static func second(center: Vector3, radius: float) -> void:
	var fx := PowerFx.node()
	_eruption(fx, center, radius, 5.5)
	if _slabs and _broken:
		_slabs.set_shader_parameter("jolt", 1.0)
		fx.fade(_slabs, "jolt", 0.0, 0.4)
		for mark: ShaderMaterial in [_slabs, _broken]:
			mark.set_shader_parameter("heat", 1.0)
			fx.fade(mark, "heat", 0.0, COOLING * 0.8, 0.15)
	fx.shockwave(center, radius * 1.15, 0.4, WAVE, 0.035, 1.0, 0.25)
	fx.puff_ring(&"dust", center, radius * 0.35, 14, Vector2(1.5, 2.3), 7.5, Vector2(0.9, 1.5))
	fx.debris(center, 16, Vector2(0.12, 0.36), Vector2(2.0, 8.0), Vector2(4.0, 9.0), PowerFx.ROCK, 1.7)
	fx.debris(center, 8, Vector2(0.08, 0.18), Vector2(2.0, 6.0), Vector2(4.0, 8.0), COAL, 1.6)


## Fire bursting up out of the crater.
static func _eruption(fx: PowerFx, center: Vector3, radius: float, energy: float) -> void:
	for i in roundi(radius * 0.6):
		var at := center + PowerFx.jitter(radius * 0.45) + Vector3.UP * randf_range(0.4, 1.4)
		fx.emit(&"fireball", at, Vector2.ONE * randf_range(1.6, 2.6), PowerFx.outward(center, at) * randf_range(1.0, 4.0) + Vector3.UP * randf_range(2.0, 5.0),
				randf_range(0.35, 0.6), randf_range(-3.0, 3.0), SMOLDER)
	for i in roundi(radius * 1.8):
		var at := PowerFx.band_point(center, Vector3.FORWARD, PI, 0.0, radius * 0.5)
		var size := radius * randf_range(0.2, 0.36)
		fx.emit(&"fire", at + Vector3.UP * size * 0.4, Vector2(size, size * 1.4), PowerFx.outward(center, at) * randf_range(0.5, 2.5)
				+ Vector3.UP * randf_range(3.0, 7.0), randf_range(0.35, 0.65), randf_range(-0.8, 0.8), SMOLDER.lightened(0.3))
	fx.flare(center + Vector3.UP * 2.0, FIRE, energy, radius * 3.0, 0.9, true)


## Molten Crater: the fissures and slabs glow and fire licks out of them for seconds, then it cools.
static func _burn(fx: PowerFx, center: Vector3, radius: float, broken: ShaderMaterial, slabs: ShaderMaterial, seconds: float) -> void:
	var lamp := fx.light(center + Vector3.UP * 1.2, MAGMA, 2.0, radius * 2.0)
	fx.over(seconds, func(progress: float) -> void:
		var now := progress * seconds
		var left := clampf((seconds - now) / 0.7, 0.0, 1.0)
		var heat := (0.78 + 0.22 * sin(now * 5.0)) * left
		broken.set_shader_parameter("heat", heat)
		slabs.set_shader_parameter("heat", heat)
		lamp.light_energy = 2.6 * (0.8 + 0.25 * sin(now * 31.0) * sin(now * 17.0)) * left
		if randf() < 0.75 * left:
			var at := PowerFx.band_point(center, Vector3.FORWARD, PI, 0.2, radius * 0.9)
			var size := randf_range(0.7, 1.3)
			fx.emit(&"fire", at + Vector3.UP * 0.2, Vector2(size, size * 1.35), Vector3.UP * 0.7, randf_range(0.4, 0.75), randf_range(-0.3, 0.3))
		if randf() < 0.5:
			var at := PowerFx.band_point(center, Vector3.FORWARD, PI, 0.5, radius) + Vector3.UP * 0.1
			fx.emit_streak(&"embers", at, 0.035, 0.15, Vector3.UP * randf_range(1.5, 3.5) + PowerFx.jitter(0.6), randf_range(0.7, 1.3))
		if randf() < 0.12:
			var at := PowerFx.band_point(center, Vector3.FORWARD, PI, 0.5, radius)
			fx.emit(&"soot", at + Vector3.UP * 0.6, Vector2.ONE * randf_range(1.4, 2.0), Vector3.UP * 1.2, randf_range(1.2, 1.8),
					randf_range(-0.6, 0.6))
	, lamp.queue_free)


## The cue's fissures and the crater's are the same ones.
static func _seed(center: Vector3) -> float:
	return fposmod(center.x * 1.37 + center.z * 2.11, 9.0)
