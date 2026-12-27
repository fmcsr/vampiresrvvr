class_name HeavensWrathFx
extends RefCounted
## Heaven's Wrath's look: gold light creeps in over the ground from an uneven rim, small arcs leap along it and
## grit hops and rises, thicker and brighter until the sky breaks: a great forked bolt slams down, strikes again
## and again along new paths while lesser ones hit beside it and arcs race out over the ground. It leaves a
## charred, root-like figure burned into the ground, still running with light, with slabs torn up in the
## middle; the light cools, smoke rises, and it fades.

const HOLY := Color(1.0, 0.78, 0.4)
## What the light in the ground cools to: dull bronze, not the red of an enemy's warning.
const BRONZE := Color(0.5, 0.25, 0.05)
## Its light on everything around.
const GLARE := Color(1.0, 0.87, 0.62)
const SPARK := Color(1.0, 0.9, 0.6)
## How high over the ground the bolts come from (m).
const SKY := 24.0
## How long the burned figure takes to cool, and to fade away after it (s).
const COOLING := 2.3
const FADING := 0.9


## The warning: light gathering over radius m at center for seconds.
static func mark(center: Vector3, radius: float, seconds: float) -> void:
	var fx := PowerFx.node()
	var figure := fx.ground(PowerFx.BURN, center, Vector3.FORWARD, radius + 0.6, PI, 0,
			{"radius": radius, "charge": 0.0, "heat": 0.0, "front": 0.0, "hot_color": HOLY, "cold_color": BRONZE, "seed": _figure(center)})
	var lamp := fx.light(center + Vector3.UP * 2.0, HOLY, 0.0, radius * 1.8)
	var state := {"arc": 0.0}
	fx.over(seconds, func(progress: float) -> void:
		figure.set_shader_parameter("charge", progress)
		lamp.light_energy = 2.5 * progress * progress
		# Arcs leap inward along the ground, ever more of them.
		state["arc"] += (0.1 + 0.5 * progress) * fx.get_process_delta_time() * 30.0
		while state["arc"] >= 1.0:
			state["arc"] -= 1.0
			var from := PowerFx.band_point(center, Vector3.FORWARD, PI, radius * lerpf(0.75, 0.25, progress), radius * lerpf(0.95, 0.6, progress))
			var to := from.lerp(center, randf_range(0.2, 0.45)) + PowerFx.jitter(0.6)
			fx.lightning(from + Vector3.UP * 0.12, to + Vector3.UP * 0.12, [0.0], 0.12,
					{"width": 0.3, "stray": 0.35, "color": HOLY, "intensity": 0.8 + 0.5 * progress})
		if randf() < 0.4 + progress:
			var at := PowerFx.band_point(center, Vector3.FORWARD, PI, 0.0, radius) + Vector3.UP * 0.1
			fx.emit(&"motes", at, Vector2.ONE * randf_range(0.07, 0.14), Vector3.UP * randf_range(1.5, 4.5) * (0.5 + progress),
					randf_range(0.4, 0.8), 0.0, HOLY)
		if randf() < 0.35 + 0.4 * progress:
			fx.debris(PowerFx.band_point(center, Vector3.FORWARD, PI, 0.0, radius * 0.9), 1, Vector2(0.05, 0.12), Vector2(0.0, 0.5),
					Vector2(1.0, 2.5) * (0.6 + progress), PowerFx.ROCK, 0.7)
	, func() -> void:
		lamp.queue_free()
		fx.fade(figure, "charge", 0.0, 0.15)
		fx.free_later(0.2, [figure]))


## The strike of radius m at center.
static func strike(center: Vector3, radius: float) -> void:
	var fx := PowerFx.node()
	var sky := center + Vector3(randf_range(-2.0, 2.0), SKY, randf_range(-2.0, 2.0))
	fx.lightning(sky, center, [0.0, 0.07, 0.16], 0.3, {"width": 1.7, "stray": 2.2, "color": HOLY, "intensity": 1.15})
	for i in 2:
		var spot := center + Vector3.RIGHT.rotated(Vector3.UP, randf() * TAU) * radius * randf_range(0.4, 0.75)
		fx.lightning(sky + PowerFx.jitter(3.0), spot, [0.03 + 0.05 * i, 0.12 + 0.04 * i], 0.18,
				{"width": 0.9, "stray": 1.7, "color": HOLY, "intensity": 0.9})
		_scatter(fx, spot, 5)
	for i in 5:
		var out := Vector3.RIGHT.rotated(Vector3.UP, (i + randf()) * TAU / 5.0)
		fx.lightning(center + Vector3.UP * 0.25, center + out * radius * randf_range(0.65, 1.0) + Vector3.UP * 0.1, [0.0, 0.05, 0.1], 0.14,
				{"width": 0.45, "stray": 0.8, "color": HOLY, "intensity": 0.9})
	# One light flares with each of the great bolt's strikes: [when, how brightly, for how long (s)].
	var lamp := fx.light(center + Vector3.UP * 4.0, GLARE, 0.0, radius * 2.4)
	fx.over(0.5, func(progress: float) -> void:
		var energy := 0.0
		for flash: Array in [[0.0, 11.0, 0.45], [0.07, 6.0, 0.2], [0.16, 6.0, 0.34]]:
			var since: float = progress * 0.5 - flash[0]
			if since >= 0.0:
				energy += flash[1] * pow(maxf(1.0 - since / flash[2], 0.0), 2.0)
		lamp.light_energy = energy
	, lamp.queue_free)
	fx.shockwave(center, radius * 1.2, 0.45, HOLY, 0.035, 1.1, 0.25)
	_burned(fx, center, radius)
	fx.puff_ring(&"dust", center, radius * 0.3, 16, Vector2(1.4, 2.2), 7.5, Vector2(0.9, 1.5))
	_scatter(fx, center, 22)
	fx.spray(&"sparks", center + Vector3.UP * 0.5, 22, Vector2(4.0, 11.0), Vector2(2.0, 8.0), 0.05, 0.45, Vector2(0.4, 0.8), SPARK)
	for i in 14:
		fx.emit(&"motes", PowerFx.band_point(center, Vector3.FORWARD, PI, 0.0, radius) + Vector3.UP * randf_range(0.2, 1.5),
				Vector2.ONE * randf_range(0.08, 0.16), Vector3.UP * randf_range(0.5, 2.0), randf_range(0.8, 1.6), 0.0, HOLY)
	# Smoke rises off the burned ground.
	fx.over(COOLING, func(progress: float) -> void:
		if randf() < 0.16 * (1.0 - progress):
			fx.emit(&"smoke", PowerFx.band_point(center, Vector3.FORWARD, PI, 0.0, radius * 0.5) + Vector3.UP * 0.2,
					Vector2.ONE * randf_range(0.9, 1.5), Vector3.UP * randf_range(0.5, 1.0), randf_range(1.4, 2.2), randf_range(-0.4, 0.4)))


## Open Sky: one bolt comes down on `at`.
static func bolt(at: Vector3) -> void:
	var fx := PowerFx.node()
	fx.lightning(at + Vector3(randf_range(-2.0, 2.0), SKY, randf_range(-2.0, 2.0)), at, [0.0, 0.06], 0.2, {"width": 1.0, "stray": 1.7, "color": HOLY, "intensity": 1.0})
	fx.flare(at + Vector3.UP * 2.0, GLARE, 6.0, 9.0, 0.3)
	fx.shockwave(at, 2.0, 0.24, HOLY, 0.03, 0.6, 0.3)
	fx.spray(&"sparks", at + Vector3.UP * 0.3, 10, Vector2(2.0, 6.0), Vector2(1.0, 6.0), 0.05, 0.4, Vector2(0.3, 0.6), SPARK)
	_scatter(fx, at, 5)
	fx.emit(&"smoke", at + Vector3.UP * 0.3, Vector2.ONE * 1.3, Vector3.UP * 0.8, 1.4, 0.3)


## The figure burned into the ground: light runs out along it and cools, slabs torn up in its middle.
static func _burned(fx: PowerFx, center: Vector3, radius: float) -> void:
	var figure := fx.ground(PowerFx.BURN, center, Vector3.FORWARD, radius + 0.6, PI, 0,
			{"radius": radius, "charge": 0.0, "heat": 1.0, "front": 0.0, "hot_color": HOLY, "cold_color": BRONZE, "seed": _figure(center)})
	fx.fade(figure, "front", radius * 1.05, 0.12)
	fx.fade(figure, "heat", 0.0, COOLING - 0.2, 0.2)
	fx.fade(figure, "fade", 1.0, FADING, COOLING)
	fx.free_later(COOLING + FADING + 0.05, [figure])
	var slabs := fx.upheaval(center, 0.15, radius * 0.24, 8, Vector2(0.45, 1.0), Vector2(0.55, 1.15), COOLING - 0.3, 0.9, HOLY)
	fx.fade(slabs, "heat", 0.0, 1.5, 0.1)


static func _scatter(fx: PowerFx, at: Vector3, count: int) -> void:
	fx.debris(at, count, Vector2(0.08, 0.32), Vector2(2.0, 7.5), Vector2(3.5, 8.5), PowerFx.ROCK, 1.6)


## The same place always burns the same figure, so the light gathers along the lines the strike burns in.
static func _figure(center: Vector3) -> float:
	return fposmod(center.x * 1.37 + center.z * 2.11, 9.0)
