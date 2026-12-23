class_name FrostNovaFx
extends RefCounted
## Frost Nova's look: cold is drawn in along the ground as the hero raises his arms, then ice bursts out
## of the earth all around him, a jagged crown of crystals that grow taller toward the rim, while a skin of
## dark ice and hoarfrost races out between them under a rolling bank of mist. It holds as long as the
## enemies stay frozen, breathing cold; then the crystals shatter and the ice breaks up and melts. Each
## frozen enemy is caught in a cluster of its own.

const LIGHT := Color(0.45, 0.75, 1.0)
const ICE := Color(0.5, 0.66, 0.78)
const SPARKLE := Color(0.6, 0.85, 1.0)
## How long the ice takes to reach the rim (s), and the ground to melt afterwards.
const SWEEP := 0.28
const MELTING := 1.3
## Crystals per m of the rim, and the tallest (m).
const DENSITY := 0.95
const TALLEST := 1.75
## No crystal grows nearer to the hero than this (m).
const CLEAR := 1.5
const MAX_ENCASED := 16


## The cold gathers for seconds around player, out to radius m: mist creeps in and frost spreads at his feet.
static func wind_up(player: Player, radius: float, seconds: float) -> void:
	var fx := PowerFx.node()
	fx.gather(func() -> Vector3: return player.global_position + Vector3.UP * 1.9, 1.3, seconds, &"wisps", LIGHT, 2.2)
	for i in 12:
		var out := Vector3.FORWARD.rotated(Vector3.UP, i * TAU / 12.0 + randf() * 0.4)
		fx.emit(&"mist", player.global_position + out * radius * randf_range(0.35, 0.55) + Vector3.UP * 0.3, Vector2.ONE * randf_range(0.9, 1.4),
				-out * radius * 0.4 / seconds, seconds * randf_range(1.2, 1.8), randf_range(-0.6, 0.6))


## A nova of radius m around center; frozen are the enemies it froze for freeze_seconds.
static func play(center: Vector3, radius: float, freeze_seconds: float, frozen: Array[Enemy]) -> void:
	var fx := PowerFx.node()
	fx.flare(center + Vector3.UP * 1.4, LIGHT, 6.0, radius * 1.7, 0.7)
	fx.shockwave(center, radius * 1.05, SWEEP + 0.1, ICE, 0.022, 0.9, 0.12)
	Game.shake(0.22)
	var frost := fx.ground(PowerFx.FROST, center, Vector3.FORWARD, radius + 1.6, PI, 0, {"front": 0.0, "rim": 1.0, "melt": 0.0})
	_crown(fx, center, radius, freeze_seconds, frozen)
	var reached := PowerFx.by_distance(center, frozen)
	var counts := {}
	fx.sweep(radius, SWEEP, func(from: float, to: float) -> void:
		frost.set_shader_parameter("front", to)
		for i in PowerFx.count(counts, &"ice", 0.42, PI, from, to):
			var at := PowerFx.band_point(center, Vector3.FORWARD, PI, maxf(to - 0.6, 0.6), maxf(to, 0.7)) + Vector3.UP * 0.2
			fx.emit(&"ice", at, Vector2.ONE * randf_range(0.12, 0.34), PowerFx.outward(center, at) * randf_range(2.0, 6.0)
					+ Vector3.UP * randf_range(2.5, 6.0), randf_range(1.2, 2.2), randf_range(-14.0, 14.0), ICE)
		for i in PowerFx.count(counts, &"mist", 0.2, PI, from, to):
			var at := PowerFx.band_point(center, Vector3.FORWARD, PI, maxf(to - 0.8, 0.3), maxf(to, 0.4))
			fx.emit(&"mist", at + Vector3.UP * 0.3, Vector2.ONE * randf_range(1.5, 2.4), PowerFx.outward(center, at)
					* randf_range(2.5, 5.0), randf_range(1.3, 2.2), randf_range(-0.4, 0.4))
		for at: Vector3 in PowerFx.take_reached(reached, to):
			encase(fx, at)
	, func() -> void:
		fx.fade(frost, "rim", 0.0, 0.5))
	_breathe(fx, center, radius, freeze_seconds)
	fx.fade(frost, "melt", 1.0, MELTING, freeze_seconds)
	fx.free_later(freeze_seconds + MELTING + 0.05, [frost])


## The crystals: a broken crown toward the rim, lesser ones strewn inside it, and one at each frozen
## enemy's feet. Those on the camera's side of the hero stay low.
static func _crown(fx: PowerFx, center: Vector3, radius: float, seconds: float, frozen: Array[Enemy]) -> void:
	var places: Array[Transform3D] = []
	var delays: Array[float] = []
	var plant := func(at: Vector3, height: float, lean: float) -> void:
		var out := PowerFx.outward(center, at)
		var away := Vector2(at.x - center.x, at.z - center.z).length()
		if at.z > center.z and away < radius * 0.6:
			height *= 0.5
		var basis := Basis(out.cross(Vector3.UP).normalized(), -lean) * Basis(Vector3.UP, randf() * TAU)
		var girth := height * randf_range(0.95, 1.4)
		places.append(Transform3D(basis.scaled_local(Vector3(girth, height, girth)), at + Vector3.DOWN * 0.05))
		delays.append(SWEEP * (1.0 - pow(1.0 - clampf(away / radius, 0.0, 1.0), 0.6)) + randf() * 0.04)
	var rim := roundi(radius * TAU * DENSITY)
	for i in rim:
		var out := Vector3.FORWARD.rotated(Vector3.UP, (i + randf_range(-0.45, 0.45)) * TAU / rim)
		var share := randf_range(0.76, 1.0)
		plant.call(center + out * radius * share, TALLEST * randf_range(0.4, 1.0) * lerpf(0.7, 1.0, share), randf_range(0.2, 0.6))
	for i in roundi(rim * 0.45):
		var at := PowerFx.band_point(center, Vector3.FORWARD, PI, CLEAR, radius * 0.76)
		plant.call(at, TALLEST * randf_range(0.16, 0.42), randf_range(0.1, 0.5))
	for enemy in frozen.slice(0, MAX_ENCASED):
		for i in 2:
			plant.call(enemy.global_position + Vector3.FORWARD.rotated(Vector3.UP, randf() * TAU) * enemy.body_radius * 1.1,
					randf_range(0.4, 0.7), randf_range(0.0, 0.3))
	fx.crystals(FxShapes.ICE, places, delays, seconds)
	# They break where they stood.
	var broken := places.duplicate()
	broken.shuffle()
	fx.create_tween().tween_callback(func() -> void:
		for place: Transform3D in broken.slice(0, 40):
			var at := place.origin + Vector3.UP * randf_range(0.2, 0.7)
			fx.emit(&"ice", at, Vector2.ONE * randf_range(0.14, 0.36), PowerFx.jitter(2.2) + Vector3.UP * randf_range(1.0, 3.5),
					randf_range(0.9, 1.5), randf_range(-12.0, 12.0), ICE)
			if randf() < 0.3:
				fx.emit(&"mist", at, Vector2.ONE * randf_range(0.9, 1.4), Vector3.UP * 0.3, randf_range(0.8, 1.3), randf_range(-0.4, 0.4))
	).set_delay(seconds + 0.1)


## While it holds: mist creeps over the ice and it glitters.
static func _breathe(fx: PowerFx, center: Vector3, radius: float, seconds: float) -> void:
	fx.over(seconds, func(_progress: float) -> void:
		if randf() < 0.35:
			var at := PowerFx.band_point(center, Vector3.FORWARD, PI, 0.6, radius) + Vector3.UP * randf_range(0.1, 0.9)
			fx.emit(&"motes", at, Vector2.ONE * randf_range(0.08, 0.14), Vector3.UP * 0.2, randf_range(0.5, 0.9), 0.0, SPARKLE)
		if randf() < 0.2:
			var at := PowerFx.band_point(center, Vector3.FORWARD, PI, radius * 0.3, radius)
			fx.emit(&"mist", at + Vector3.UP * 0.25, Vector2.ONE * randf_range(1.4, 2.2), PowerFx.jitter(0.7),
					randf_range(1.4, 2.2), randf_range(-0.3, 0.3)))


## An enemy caught in the nova: ice bursts up around it.
static func encase(fx: PowerFx, at: Vector3) -> void:
	fx.debris(at + Vector3.UP * 0.4, 4, Vector2(0.12, 0.28), Vector2(1.0, 3.0), Vector2(1.5, 4.0), ICE, 1.3, &"ice")
	fx.emit(&"mist", at + Vector3.UP * 0.8, Vector2.ONE * 1.5, Vector3.UP * 0.3, 1.0, randf_range(-0.5, 0.5))
