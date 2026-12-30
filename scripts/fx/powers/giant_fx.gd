class_name GiantFx
extends RefCounted
## What the giant (Wake the Giant) does to the world: the ground tears open and burns golden where he climbs out of it,
## breaks under every blow of his weapon, and embers drift off him.

const GOLD := Color(1.0, 0.7, 0.38)
const EMBER := Color(1.0, 0.46, 0.13)
const GLOW := Color(1.0, 0.52, 0.18)
const WAVE := Color(1.0, 0.76, 0.46)


static func rise(at: Vector3) -> void:
	var fx := PowerFx.node()
	var broken := fx.ground(PowerFx.CRACKS, at, Vector3.FORWARD, 5.0, PI, 0, {"front": 0.0, "crater": 1.8, "heat": 1.0, "fade": 0.0, "seed": randf() * 9.0,
			"glow_color": GLOW, "crack_count": 9.0, "gape": 1.2})
	fx.fade(broken, "front", 4.4, 0.2)
	fx.fade(broken, "heat", 0.0, 1.2, 0.6)
	fx.fade(broken, "fade", 1.0, 0.8, 2.0)
	fx.free_later(2.9, [broken])
	fx.upheaval(at, 1.3, 2.9, 14, Vector2(0.7, 1.4), Vector2(0.4, 0.95), 1.6, 0.8, GLOW)
	fx.shockwave(at, 7.0, 0.55, WAVE, 0.045, 1.2, 0.4)
	fx.debris(at, 26, Vector2(0.1, 0.4), Vector2(1.5, 6.0), Vector2(5.0, 11.0), PowerFx.ROCK, 1.8)
	fx.puff_ring(&"dust", at, 1.4, 18, Vector2(1.6, 2.6), 5.0, Vector2(0.9, 1.5))
	fx.over(0.7, func(_progress: float) -> void:
		fx.spray(&"embers", at + PowerFx.jitter(1.4), 3, Vector2(0.4, 2.0), Vector2(3.0, 8.0), 0.055, 0.35, Vector2(0.6, 1.1), GOLD))


## Embers drift off him.
static func shed(at: Vector3) -> void:
	PowerFx.node().emit_streak(&"embers", at + PowerFx.jitter(1.1) + Vector3.UP * randf_range(0.6, 5.0), 0.04, 0.2, Vector3.UP * randf_range(0.8, 2.2) + PowerFx.jitter(0.5),
			randf_range(0.7, 1.3), GOLD)


## His weapon comes down at `at` and breaks the ground out to radius m.
static func blow(at: Vector3, radius: float, finisher: bool) -> void:
	var fx := PowerFx.node()
	var stay := 1.3 if finisher else 0.5
	var broken := fx.ground(PowerFx.CRACKS, at, Vector3.FORWARD, radius + 1.0, PI, 0, {"front": 0.0, "crater": radius * 0.3, "heat": 1.0, "fade": 0.0,
			"seed": randf() * 9.0, "glow_color": GLOW, "crack_count": 9.0 if finisher else 7.0, "gape": 1.1 if finisher else 0.8})
	fx.fade(broken, "front", radius * 0.95, 0.09)
	fx.fade(broken, "heat", 0.0, stay)
	fx.fade(broken, "fade", 1.0, 0.6, stay)
	fx.free_later(stay + 0.65, [broken])
	fx.shockwave(at, radius * 1.25, 0.34, WAVE, 0.045 if finisher else 0.025, 1.0, 0.4)
	fx.flare(at + Vector3.UP, GLOW, 6.0 if finisher else 3.0, radius * 2.4, 0.35)
	fx.debris(at, 20 if finisher else 7, Vector2(0.1, 0.38 if finisher else 0.24), Vector2(2.0, 7.0), Vector2(3.0, 8.0), PowerFx.ROCK, 1.4)
	fx.puff_ring(&"dust", at, radius * 0.3, 14 if finisher else 7, Vector2(1.3, 2.2), radius * 1.6, Vector2(0.5, 0.9))
	fx.spray(&"sparks", at + Vector3.UP * 0.3, 14 if finisher else 6, Vector2(3.0, 9.0), Vector2(2.0, 6.0), 0.05, 0.4, Vector2(0.25, 0.5), GOLD)
	if finisher:
		fx.upheaval(at, radius * 0.25, radius * 0.7, 11, Vector2(0.6, 1.3), Vector2(0.4, 1.0), 1.1, 0.6, GLOW)


static func leave(at: Vector3) -> void:
	var fx := PowerFx.node()
	fx.over(0.6, func(progress: float) -> void:
		for i in 4:
			fx.emit_streak(&"embers", at + PowerFx.jitter(1.3) + Vector3.UP * (randf_range(0.0, 5.0) + progress), 0.055, 0.4, Vector3.UP * randf_range(1.5, 5.0) + PowerFx.jitter(1.0),
					randf_range(0.6, 1.3), GOLD))
	fx.puff_ring(&"dust", at, 1.2, 10, Vector2(1.4, 2.2), 1.5, Vector2(0.9, 1.4))
