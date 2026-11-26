class_name FireWaveFx
extends RefCounted
## Fire Wave's look: a burst of fire from the hand, then a wall of flame rolling out across the cone
## and cooling into heavy soot, with hundreds of embers, a heat haze behind it and a strong orange
## light that flickers out. The ground it passed stays charred, its embers cooling for seconds, while
## low flames die down on it. Enemies the wave hit catch fire as it reaches them.

const SWEEP := 0.3
## Where the fire leaves the hero's hand: this high, this far in front.
const HAND_HEIGHT := 1.15
const HAND_FORWARD := 0.7
const LIGHT := Color(1.0, 0.55, 0.22)


## From origin toward direction (flat, normalized), out to reach (m) within half_angle (radians);
## targets are the enemies it hit.
static func play(origin: Vector3, direction: Vector3, reach: float, half_angle: float, targets: Array[Enemy]) -> void:
	var fx := PowerFx.node()
	var hand := origin + direction * HAND_FORWARD + Vector3.UP * HAND_HEIGHT
	fx.emit(&"flash", hand, Vector2.ONE * 3.2, Vector3.ZERO, 0.2, 0.0, Color(1.0, 0.45, 0.12))
	for i in 5:
		var velocity := direction.rotated(Vector3.UP, randf_range(-0.4, 0.4)) * randf_range(2.0, 5.0) + Vector3.UP * 0.5
		fx.emit(&"fireball", hand + PowerFx.jitter(0.2), Vector2.ONE * randf_range(0.9, 1.3), velocity, randf_range(0.25, 0.4),
				randf_range(-3.0, 3.0))
	var haze := fx.ground(PowerFx.HAZE, origin, direction, reach + 1.0, half_angle, 0, {"front": 0.0, "amount": 1.0})
	var scorch := fx.ground(PowerFx.SCORCH, origin, direction, reach + 1.5, half_angle, 1,
			{"front": 0.0, "heat": 1.0, "fade": 0.0})
	var lamp := fx.light(hand, LIGHT, 4.5, 9.0)
	var burning := PowerFx.by_distance(origin, targets)
	var counts := {}
	Game.shake(0.22)
	fx.sweep(reach, SWEEP, func(from: float, to: float) -> void:
		haze.set_shader_parameter("front", to)
		scorch.set_shader_parameter("front", to)
		lamp.global_position = origin + direction * to * 0.85 + Vector3.UP * 1.8
		for i in PowerFx.count(counts, &"fire", 1.1, half_angle, from, to):
			var at := PowerFx.band_point(origin, direction, half_angle, maxf(from, 0.5), to)
			var size := randf_range(1.0, 1.6) * (0.85 + 0.3 * at.distance_to(origin) / reach)
			fx.emit(&"fire", at, Vector2(size, size * 1.25), PowerFx.outward(origin, at) * randf_range(1.5, 3.5)
					+ Vector3.UP * randf_range(0.6, 1.4), randf_range(0.5, 0.85), randf_range(-0.5, 0.5))
		for i in PowerFx.count(counts, &"soot", 0.55, half_angle, from, to):
			var at := PowerFx.band_point(origin, direction, half_angle, maxf(from - 0.3, 0.5), maxf(to - 0.3, 0.6))
			fx.emit(&"soot", at + Vector3.UP * 0.8, Vector2.ONE * randf_range(1.8, 2.8), Vector3.UP * randf_range(1.0, 1.8)
					+ PowerFx.outward(origin, at) * 0.6, randf_range(1.6, 2.6), randf_range(-0.6, 0.6))
		for i in PowerFx.count(counts, &"embers", 6.0, half_angle, from, to):
			var at := PowerFx.band_point(origin, direction, half_angle, maxf(from, 0.5), to) + Vector3.UP * randf_range(0.1, 1.0)
			fx.emit_streak(&"embers", at, 0.035, 0.16, PowerFx.outward(origin, at) * randf_range(1.0, 4.0)
					+ Vector3.UP * randf_range(1.5, 4.0), randf_range(0.9, 1.9))
		for enemy_at: Vector3 in PowerFx.take_reached(burning, to):
			ignite(fx, enemy_at)
	, func() -> void:
		_linger(fx, origin, direction, reach, half_angle, lamp)
		fx.fade(scorch, "heat", 0.0, 3.0)
		fx.fade(scorch, "fade", 1.0, 1.5, 2.5)
		fx.fade(haze, "amount", 0.0, 1.4)
		fx.free_later(4.1, [scorch, haze]))


## Fire takes hold of an enemy: flames, a shower of embers and a puff of soot.
static func ignite(fx: PowerFx, at: Vector3) -> void:
	for i in 3:
		var size := randf_range(1.0, 1.4)
		fx.emit(&"fire", at + PowerFx.jitter(0.35), Vector2(size, size * 1.35), Vector3.UP * 0.8, randf_range(0.45, 0.7),
				randf_range(-0.5, 0.5))
	fx.spray(&"embers", at + Vector3.UP * 0.9, 12, Vector2(0.5, 3.0), Vector2(1.5, 4.0), 0.035, 0.15, Vector2(0.7, 1.4))
	fx.emit(&"soot", at + Vector3.UP * 1.5, Vector2.ONE * 2.0, Vector3.UP * 1.3, 1.8, randf_range(-0.6, 0.6))


## After the wave: low flames die down across the burned ground and the firelight flickers out.
static func _linger(fx: PowerFx, origin: Vector3, direction: Vector3, reach: float, half_angle: float,
		lamp: OmniLight3D) -> void:
	var settle := origin + direction * reach * 0.55 + Vector3.UP * 1.6
	fx.over(1.2, func(time: float) -> void:
		var left := 1.0 - time
		lamp.global_position = lamp.global_position.lerp(settle, 0.1)
		lamp.light_energy = 4.5 * left * left * (0.8 + 0.25 * sin(time * 47.0) * sin(time * 29.0)) + 0.5 * left
		if randf() < 0.9 * left:
			var at := PowerFx.band_point(origin, direction, half_angle, 0.8, reach)
			var size := randf_range(0.6, 1.0)
			fx.emit(&"fire", at, Vector2(size, size * 1.3), Vector3.UP * 0.6, randf_range(0.35, 0.6))
		if randf() < 0.6 * left:
			var at := PowerFx.band_point(origin, direction, half_angle, 0.8, reach) + Vector3.UP * 0.2
			fx.emit_streak(&"embers", at, 0.03, 0.12, Vector3.UP * randf_range(1.0, 2.5) + PowerFx.jitter(0.8),
					randf_range(0.8, 1.5))
	, lamp.queue_free)
