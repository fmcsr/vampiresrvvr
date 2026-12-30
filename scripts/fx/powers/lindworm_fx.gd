class_name LindwormFx
extends RefCounted
## What the Lindworm does to the world: the ground glows and heaves where it's about to break out, tears open into a
## burning hole, and bursts where it dives in; fire licks off its body and pours out of its jaws. Molten Wake leaves a
## pool of lava there.

const FIRE := MeteorRainFx.FIRE
const MAGMA := PowerFx.MAGMA
const SMOLDER := MeteorRainFx.SMOLDER
const WAVE := MeteorRainFx.WAVE
const WYRM := preload("res://shaders/fx/wyrm.gdshader")


static func skin() -> ShaderMaterial:
	var skin := ShaderMaterial.new()
	skin.shader = WYRM
	skin.set_shader_parameter("noise", PowerFx.noise_texture())
	skin.set_shader_parameter("cells", PowerFx.cells_texture())
	return skin


## In seconds it breaks out here.
static func cue(at: Vector3, size: float, seconds: float) -> void:
	var fx := PowerFx.node()
	var broken := _broken(fx, at, 3.4 * size, 1.3)
	fx.fade(broken, "front", 2.8 * size, seconds)
	fx.fade(broken, "fade", 1.0, 1.0, seconds + 1.9)
	fx.free_later(seconds + 3.0, [broken])
	fx.flare(at + Vector3.UP * 0.6, FIRE, 5.0, 8.0, seconds + 0.5, true)
	fx.over(seconds, func(_progress: float) -> void:
		fx.spray(&"embers", at + PowerFx.jitter(1.0), 2, Vector2(0.3, 1.5), Vector2(1.5, 4.5), 0.05, 0.25, Vector2(0.4, 0.8))
		fx.debris(at + PowerFx.jitter(1.2), 1, Vector2(0.06, 0.18), Vector2(0.2, 1.0), Vector2(1.5, 3.5), PowerFx.ROCK, 0.7))


static func erupt(at: Vector3, size: float) -> void:
	var fx := PowerFx.node()
	fx.upheaval(at, 0.9 * size, 2.0 * size, 14, Vector2(0.6, 1.25) * size, Vector2(0.55, 1.15), 1.6, 1.0)
	fx.shockwave(at, 5.0 * size, 0.4, WAVE, 0.04, 1.0, 0.3)
	fx.debris(at, 28, Vector2(0.1, 0.42), Vector2(1.5, 6.5), Vector2(6.0, 12.0), PowerFx.ROCK, 1.8)
	fx.puff_ring(&"soot", at, 0.8, 10, Vector2(1.5, 2.4), 3.0, Vector2(0.8, 1.3))
	_burst(fx, at, 9, 1.6 * size)


## It has dived in at `at` and breaks the ground out to radius m.
static func strike(at: Vector3, radius: float) -> void:
	var fx := PowerFx.node()
	var broken := _broken(fx, at, radius + 1.8, radius * 0.32)
	fx.fade(broken, "front", radius + 0.9, 0.12)
	fx.fade(broken, "heat", 0.0, 1.8, 0.7)
	fx.fade(broken, "fade", 1.0, 1.0, 3.0)
	fx.free_later(4.05, [broken])
	fx.upheaval(at, radius * 0.26, radius * 0.68, 17, Vector2(0.7, 1.4), Vector2(0.4, 1.05), 2.4, 1.0)
	fx.flare(at + Vector3.UP * 1.5, FIRE, 10.0, radius * 2.6, 0.9, true)
	fx.emit(&"flash", at + Vector3.UP, Vector2.ONE * radius * 1.1, Vector3.ZERO, 0.12, 0.0, Color(1.0, 0.72, 0.4, 0.6))
	fx.shockwave(at, radius * 1.4, 0.5, WAVE, 0.05, 1.2, 0.35)
	fx.debris(at, 34, Vector2(0.12, 0.5), Vector2(2.0, 9.0), Vector2(4.0, 10.0), PowerFx.ROCK, 1.8)
	fx.puff_ring(&"dust", at, radius * 0.5, 16, Vector2(1.6, 2.6), 6.0, Vector2(0.8, 1.4))
	fx.puff_ring(&"soot", at, radius * 0.3, 12, Vector2(1.8, 3.0), 3.0, Vector2(1.0, 1.6))
	_burst(fx, at, 16, radius * 0.6)


## Molten Wake: lava stands there for seconds, out to radius m.
static func pool(at: Vector3, radius: float, seconds: float) -> void:
	var fx := PowerFx.node()
	var lava := _broken(fx, at, radius + 0.8, radius * 0.75)
	lava.set_shader_parameter("front", radius)
	fx.fade(lava, "heat", 0.0, 0.8, seconds - 0.4)
	fx.fade(lava, "fade", 1.0, 0.9, seconds + 0.3)
	fx.free_later(seconds + 1.25, [lava])
	var lamp := fx.light(at + Vector3.UP * 1.2, MAGMA, 0.0, radius * 2.0)
	fx.over(seconds, func(progress: float) -> void:
		var on := smoothstep(0.0, 0.1, progress) * (1.0 - smoothstep(0.88, 1.0, progress))
		lamp.light_energy = 4.0 * on * randf_range(0.92, 1.05)
		if randf() < 0.75 * on:
			var here := PowerFx.band_point(at, Vector3.FORWARD, PI, 0.0, radius * 0.85)
			fx.emit(&"fire", here + Vector3.UP * 0.35, Vector2(0.8, 1.15) * randf_range(0.8, 1.3), Vector3.UP * randf_range(0.6, 1.4), randf_range(0.4, 0.65), randf_range(-0.6, 0.6), SMOLDER)
		if randf() < 0.3 * on:
			fx.spray(&"embers", PowerFx.band_point(at, Vector3.FORWARD, PI, 0.0, radius * 0.8), 2, Vector2(0.2, 1.0), Vector2(1.5, 4.0), 0.04, 0.2, Vector2(0.5, 1.0))
	, lamp.queue_free)


## Fire licks off its body at `at`.
static func lick(fx: PowerFx, at: Vector3, size: float) -> void:
	var off := PowerFx.jitter(0.5 * size)
	fx.emit(&"fire", at + off + Vector3.UP * 0.2, Vector2.ONE * randf_range(0.6, 1.15) * size, Vector3.UP * randf_range(1.0, 2.2) + off, randf_range(0.28, 0.45), randf_range(-1.2, 1.2), SMOLDER)
	fx.emit_streak(&"embers", at + off, 0.045, 0.25, Vector3.UP * randf_range(0.0, 2.0) + off * 3.0, randf_range(0.5, 1.0))
	if randf() < 0.35:
		fx.emit(&"soot", at + Vector3.UP * 0.6, Vector2.ONE * randf_range(1.1, 1.8) * size, Vector3.UP * 1.4, randf_range(0.7, 1.1), randf_range(-0.6, 0.6))


## Fire pours out of its jaws.
static func breathe(fx: PowerFx, mouth: Vector3, ahead: Vector3, size: float) -> void:
	fx.emit(&"fire", mouth + PowerFx.jitter(0.15), Vector2.ONE * randf_range(0.7, 1.2) * size, ahead * randf_range(4.0, 9.0) + PowerFx.jitter(1.2), randf_range(0.18, 0.32), randf_range(-2.0, 2.0), SMOLDER)


## Earth and fire fly up round its body where it goes through the ground.
static func spit(fx: PowerFx, at: Vector3, size: float) -> void:
	var out := Vector3.RIGHT.rotated(Vector3.UP, randf() * TAU) * 0.9 * size
	if randf() < 0.5:
		fx.debris(at + out, 1, Vector2(0.08, 0.26), Vector2(0.5, 2.5), Vector2(3.0, 6.0), PowerFx.ROCK, 1.0)
	if randf() < 0.4:
		fx.emit(&"dust", at + out * 1.3 + Vector3.UP * 0.3, Vector2.ONE * randf_range(1.0, 1.7), out * 1.2 + Vector3.UP * 0.8, randf_range(0.6, 0.9), randf_range(-0.6, 0.6))
	fx.emit_streak(&"embers", at + out, 0.05, 0.3, out * randf_range(0.5, 2.0) + Vector3.UP * randf_range(2.0, 6.0), randf_range(0.4, 0.9))


static func _broken(fx: PowerFx, at: Vector3, radius: float, crater: float) -> ShaderMaterial:
	return fx.ground(PowerFx.CRACKS, at, Vector3.FORWARD, radius, PI, 0, {"front": 0.0, "crater": crater, "heat": 1.0, "fade": 0.0, "seed": randf() * 9.0,
			"glow_color": MAGMA, "crack_count": 10.0, "gape": 1.4})


static func _burst(fx: PowerFx, at: Vector3, count: int, reach: float) -> void:
	for i in count:
		var out := Vector3.RIGHT.rotated(Vector3.UP, (i + randf()) * TAU / count)
		fx.emit(&"fireball", at + out * randf_range(0.2, 1.0) * reach + Vector3.UP * 0.8, Vector2.ONE * randf_range(1.5, 2.6), out * 3.0 + Vector3.UP * randf_range(1.5, 4.0),
				randf_range(0.4, 0.65), randf_range(-2.0, 2.0), SMOLDER)
	fx.spray(&"embers", at + Vector3.UP * 0.5, count * 3, Vector2(1.5, 8.0), Vector2(3.0, 10.0), 0.06, 0.4, Vector2(0.6, 1.3))
