class_name FireWaveFx
extends RefCounted
## Fire Wave's look: embers rush into the hero's hand, then a wall of flame bursts from it and rolls out
## across the cone, a strong light riding its front, throwing burning clods ahead of it and heavy soot
## behind. The ground it passed is burned black, coals glowing in it that go out one by one, and small
## fires go on burning here and there. Enemies the wave hit catch fire as it reaches them.

## How long the wave rolls (s), and the share of its speed it loses a second.
const SWEEP := 0.36
const DRAG := 4.5
## How long the wall takes to die where it stops (s).
const DYING := 0.4
## Where the fire leaves the hero's hand: this high, this far in front.
const HAND_HEIGHT := 1.25
const HAND_FORWARD := 0.75
const LIGHT := Color(1.0, 0.5, 0.18)
const CLOD := Color(0.17, 0.13, 0.11, 0.25)
## How long the coals take to go out and the burned ground to fade (s), and how long the fires burn on.
const COOLING := 3.2
const FADING := 1.2
const FIRES := Vector2(1.0, 2.6)


## Embers gather in the hand for seconds.
static func wind_up(player: Player, seconds: float) -> void:
	PowerFx.node().gather(func() -> Vector3:
		return player.global_position + player.aim_direction() * HAND_FORWARD * 0.6 + Vector3.UP * HAND_HEIGHT
	, 1.1, seconds, &"embers", LIGHT, 2.6)


## From origin toward direction (flat, normalized), out to reach (m) within half_angle (radians);
## targets are the enemies it hit.
static func play(origin: Vector3, direction: Vector3, reach: float, half_angle: float, targets: Array[Enemy]) -> void:
	var fx := PowerFx.node()
	var hand := origin + direction * HAND_FORWARD + Vector3.UP * HAND_HEIGHT
	fx.emit(&"flash", hand, Vector2.ONE * 1.8, Vector3.ZERO, 0.14, 0.0, Color(1.0, 0.42, 0.1, 0.7))
	for i in 3:
		fx.emit(&"fireball", hand + PowerFx.jitter(0.15), Vector2.ONE * randf_range(0.8, 1.1), direction.rotated(Vector3.UP,
				randf_range(-0.4, 0.4)) * randf_range(3.0, 6.0), randf_range(0.22, 0.34), randf_range(-3.0, 3.0))
	_throw(fx, origin, direction, reach, half_angle)
	var wall := fx.front(origin, direction, reach, half_angle, {"front": 0.6, "thickness": reach * 0.42, "heat": 1.0})
	var scorch := fx.ground(PowerFx.SCORCH, origin, direction, reach + 2.2, minf(half_angle + 0.25, PI), 0,
			{"half_angle": half_angle, "front": 0.0, "heat": 1.0, "fade": 0.0})
	var haze := fx.ground(PowerFx.HAZE, origin, direction, reach + 1.0, half_angle, 0, {"front": 0.0, "amount": 1.0})
	var lamp := fx.light(hand, LIGHT, 7.0, reach * 1.15)
	var burning := PowerFx.by_distance(origin, targets)
	var counts := {}
	var state := {"front": 0.0}
	Game.shake(0.25)
	fx.over(SWEEP, func(progress: float) -> void:
		var from: float = state["front"]
		var to := _front(progress * SWEEP, reach)
		state["front"] = to
		haze.set_shader_parameter("front", to)
		wall.set_shader_parameter("front", to)
		scorch.set_shader_parameter("front", to)
		lamp.global_position = origin + direction * to * 0.8 + Vector3.UP * 1.5
		_leave_burning(fx, counts, origin, direction, half_angle, from, to)
		for enemy_at: Vector3 in PowerFx.take_reached(burning, to):
			ignite(fx, enemy_at)
	, func() -> void:
		_linger(fx, origin, direction, reach, half_angle, lamp)
		fx.fade(haze, "amount", 0.0, 1.0)
		fx.fade(wall, "front", reach + 0.5, DYING)
		fx.fade(wall, "heat", 0.25, DYING)
		fx.fade(wall, "amount", 0.0, DYING * 0.6, DYING * 0.4)
		fx.free_later(DYING + 0.02, [wall]))
	fx.fade(scorch, "heat", 0.0, COOLING, SWEEP)
	fx.fade(scorch, "fade", 1.0, FADING, SWEEP + COOLING * 0.85)
	fx.free_later(SWEEP + 1.1, [haze])
	fx.free_later(SWEEP + COOLING * 0.85 + FADING + 0.05, [scorch])


## Dragon's Breath, as long as he breathes it: a stream of flame out of the hand, out to reach (m) within half_angle, that
## billows at its end and throws embers and soot. Called every step (delta s).
static func breathe(origin: Vector3, direction: Vector3, reach: float, half_angle: float, delta: float) -> void:
	var fx := PowerFx.node()
	var hand := origin + direction * HAND_FORWARD + Vector3.UP * HAND_HEIGHT
	var life := 0.42
	for i in _so_many(70.0 * delta):
		var way := direction.rotated(Vector3.UP, randf_range(-half_angle, half_angle) * sqrt(randf()))
		fx.emit(&"fireball", hand + way * randf_range(0.0, 0.3), Vector2.ONE * randf_range(0.7, 1.5), way * reach / life * randf_range(0.7, 1.0)
				+ Vector3.DOWN * randf_range(0.6, 2.2), life * randf_range(0.8, 1.1), randf_range(-3.0, 3.0))
	for i in _so_many(26.0 * delta):
		var way := direction.rotated(Vector3.UP, randf_range(-half_angle, half_angle))
		var size := randf_range(1.0, 1.7)
		fx.emit(&"fire", origin + way * reach * randf_range(0.35, 0.95), Vector2(size, size * 1.2), way * randf_range(1.5, 3.5) + Vector3.UP * 0.6,
				randf_range(0.35, 0.65), randf_range(-0.5, 0.5))
	for i in _so_many(60.0 * delta):
		var way := direction.rotated(Vector3.UP, randf_range(-half_angle, half_angle) * 1.1)
		fx.emit_streak(&"embers", hand + way * randf_range(0.5, reach * 0.6), 0.04, 0.22, way * randf_range(6.0, 15.0) + Vector3.UP * randf_range(-1.0, 2.5),
				randf_range(0.4, 0.9))
	for i in _so_many(9.0 * delta):
		var way := direction.rotated(Vector3.UP, randf_range(-half_angle, half_angle))
		fx.emit(&"soot", origin + way * reach * randf_range(0.7, 1.05) + Vector3.UP * 1.2, Vector2.ONE * randf_range(1.5, 2.4), way * 1.4 + Vector3.UP * 1.5,
				randf_range(1.0, 1.7), randf_range(-0.5, 0.5))
	if randf() < 12.0 * delta:
		fx.flare(origin + direction * reach * randf_range(0.3, 0.6) + Vector3.UP * 1.4, LIGHT, randf_range(2.6, 4.0), reach * 1.1, 0.22)


## A whole number that comes out at expected in the long run.
static func _so_many(expected: float) -> int:
	return int(expected + randf())


## How far the wave has rolled (m) at time s.
static func _front(time: float, reach: float) -> float:
	return reach * (1.0 - exp(-DRAG * time)) / (1.0 - exp(-DRAG * SWEEP))


## Thrown out of the hand ahead of the wall: tongues of flame and burning clods.
static func _throw(fx: PowerFx, origin: Vector3, direction: Vector3, reach: float, half_angle: float) -> void:
	for i in roundi(half_angle * reach * 1.6):
		var way := direction.rotated(Vector3.UP, randf_range(-half_angle, half_angle) * 0.95)
		var size := reach * randf_range(0.13, 0.2)
		fx.emit(&"wave", origin + way * randf_range(0.8, 1.4) + Vector3.UP * 0.1, Vector2(size, size * randf_range(1.0, 1.3)),
				way * reach * randf_range(0.75, 1.1) * DRAG, randf_range(0.4, 0.65), randf_range(-0.4, 0.4))
	for i in roundi(half_angle * reach * 2.4):
		var way := direction.rotated(Vector3.UP, randf_range(-half_angle, half_angle) * 0.9)
		fx.emit(&"debris", origin + way * randf_range(0.8, 2.0) + Vector3.UP * 0.4, Vector2.ONE * randf_range(0.08, 0.2),
				way * reach * randf_range(0.7, 2.1) + Vector3.UP * randf_range(2.5, 6.0), randf_range(1.2, 2.0), randf_range(-12.0, 12.0), CLOD)


## What the front leaves behind as it passes from from to to: dying flames, soot and embers.
static func _leave_burning(fx: PowerFx, counts: Dictionary, origin: Vector3, direction: Vector3, half_angle: float,
		from: float, to: float) -> void:
	for i in PowerFx.count(counts, &"fire", 0.42, half_angle, from, to):
		var at := PowerFx.band_point(origin, direction, half_angle, maxf(from, 1.0), to)
		var size := randf_range(0.7, 1.15)
		fx.emit(&"fire", at, Vector2(size, size * 1.25), PowerFx.outward(origin, at) * randf_range(1.0, 2.5) + Vector3.UP * 0.5,
				randf_range(0.45, 0.9), randf_range(-0.4, 0.4))
	for i in PowerFx.count(counts, &"soot", 0.3, half_angle, from, to):
		var at := PowerFx.band_point(origin, direction, half_angle, maxf(from - 0.6, 0.8), maxf(to - 0.6, 0.9))
		fx.emit(&"soot", at + Vector3.UP * 0.7, Vector2.ONE * randf_range(1.6, 2.6), PowerFx.outward(origin, at) * 1.6
				+ Vector3.UP * randf_range(1.0, 2.0), randf_range(1.4, 2.6), randf_range(-0.5, 0.5))
	for i in PowerFx.count(counts, &"embers", 4.0, half_angle, from, to):
		var at := PowerFx.band_point(origin, direction, half_angle, maxf(from, 0.6), to) + Vector3.UP * randf_range(0.1, 1.2)
		fx.emit_streak(&"embers", at, 0.035, 0.16, PowerFx.outward(origin, at) * randf_range(2.0, 7.0)
				+ Vector3.UP * randf_range(1.5, 4.5), randf_range(0.8, 1.9))


## Fire takes hold of an enemy: flames, a shower of embers and a puff of soot.
static func ignite(fx: PowerFx, at: Vector3) -> void:
	for i in 2:
		var size := randf_range(1.1, 1.5)
		fx.emit(&"fire", at + PowerFx.jitter(0.3), Vector2(size, size * 1.35), Vector3.UP * 0.8, randf_range(0.45, 0.75),
				randf_range(-0.4, 0.4))
	fx.spray(&"embers", at + Vector3.UP * 0.9, 10, Vector2(0.5, 3.0), Vector2(1.5, 4.0), 0.035, 0.15, Vector2(0.7, 1.4))
	fx.emit(&"soot", at + Vector3.UP * 1.5, Vector2.ONE * 1.8, Vector3.UP * 1.3, 1.8, randf_range(-0.6, 0.6))


## After the wave: a few fires burn on where they caught, throwing up embers and thin smoke, and the
## firelight dies down with them.
static func _linger(fx: PowerFx, origin: Vector3, direction: Vector3, reach: float, half_angle: float,
		lamp: OmniLight3D) -> void:
	var fires: Array[Dictionary] = []
	for i in roundi(half_angle * reach * 1.3):
		fires.append({"at": PowerFx.band_point(origin, direction, half_angle * 0.95, reach * 0.3, reach * 0.95),
				"until": randf_range(FIRES.x, FIRES.y) * (1.0 - 0.3 * randf()), "size": randf_range(0.55, 1.0), "next": 0.0})
	var settle := origin + direction * reach * 0.6 + Vector3.UP * 1.3
	fx.over(FIRES.y, func(progress: float) -> void:
		var now := progress * FIRES.y
		var left := 1.0 - progress
		lamp.global_position = lamp.global_position.lerp(settle, 0.1)
		lamp.light_energy = (7.0 * pow(maxf(1.0 - now / 0.55, 0.0), 2.0) + 1.7 * left) * (0.85 + 0.2 * sin(now * 31.0) * sin(now * 17.0))
		for fire in fires:
			if now < fire["until"] and now >= fire["next"]:
				fire["next"] = now + randf_range(0.14, 0.26)
				var size: float = fire["size"] * lerpf(1.0, 0.45, now / fire["until"])
				fx.emit(&"fire", fire["at"] + PowerFx.jitter(0.12), Vector2(size, size * 1.35), Vector3.UP * 0.4, randf_range(0.4, 0.65),
						randf_range(-0.3, 0.3))
				if randf() < 0.35:
					fx.emit_streak(&"embers", fire["at"] + Vector3.UP * 0.3, 0.03, 0.12, Vector3.UP * randf_range(1.0, 2.5)
							+ PowerFx.jitter(0.8), randf_range(0.8, 1.5))
				if randf() < 0.14:
					fx.emit(&"soot", fire["at"] + Vector3.UP * 0.8, Vector2.ONE * randf_range(1.0, 1.5), Vector3.UP * 1.2,
							randf_range(1.2, 1.8), randf_range(-0.5, 0.5))
	, lamp.queue_free)
