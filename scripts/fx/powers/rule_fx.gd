class_name RuleFx
extends RefCounted
## How the skill tree's rules look: lightning leaping from one enemy to the next, burning dead that blow up, ice that
## bursts into shards, souls on the hunt, fire left on the ground, the wave a finisher sends out.

const STORM := Color(0.45, 0.74, 1.0)
## The white-hot heart of a leap, which still has to look blue.
const BOLT := Color(0.5, 0.78, 1.0)
const FIRE := Color(1.0, 0.5, 0.16)
const ICE := Color(0.6, 0.88, 1.0)
const SOUL := Color(0.5, 0.95, 0.82)
const SHADOW := Color(0.56, 0.3, 1.0)
const BLOOD := Color(0.95, 0.2, 0.14)
## Where an enemy's middle is over its feet (m).
const CHEST := 1.0


## Lightning from one place to another.
static func arc(from: Vector3, to: Vector3) -> void:
	var fx := PowerFx.node()
	var a := from + Vector3.UP * CHEST
	var b := to + Vector3.UP * CHEST
	# (Thinner on a short way: a wide bolt between two who stand close is only a white blot.)
	var far := clampf(a.distance_to(b) / 4.0, 0.35, 1.0)
	fx.lightning(a, b, [0.0, 0.05, 0.1], 0.14, {"width": 0.42 * far, "stray": 0.5 * far, "color": STORM, "core_color": BOLT, "intensity": 0.8})
	fx.emit(&"flash", b, Vector2.ONE * 1.1, Vector3.ZERO, 0.14, 0.0, STORM)
	fx.spray(&"sparks", b, 5, Vector2(1.5, 5.0), Vector2(0.5, 3.5), 0.035, 0.3, Vector2(0.2, 0.4), STORM)
	Audio.play_at("hit", to, randf_range(1.7, 2.1), -8.0)


## A burning enemy blows up.
static func explosion(at: Vector3, radius: float) -> void:
	var fx := PowerFx.node()
	var chest := at + Vector3.UP * 0.8
	for i in 3:
		fx.emit(&"fireball", chest + PowerFx.jitter(0.4), Vector2.ONE * radius * randf_range(0.8, 1.15), Vector3.UP * randf_range(0.4, 1.2), randf_range(0.4, 0.6),
				randf_range(-1.0, 1.0))
	fx.puff_ring(&"fire", at, radius * 0.35, 7, Vector2(0.9, 1.3), radius * 2.0, Vector2(0.3, 0.45))
	fx.spray(&"embers", chest, 14, Vector2(2.0, 6.0), Vector2(1.0, 5.0), 0.05, 0.3, Vector2(0.5, 1.0), FIRE)
	fx.emit(&"soot", chest + Vector3.UP * 0.4, Vector2.ONE * radius * 0.8, Vector3.UP * 1.4, 1.0, 0.4)
	fx.shockwave(at, radius * 1.1, 0.26, FIRE, 0.03, 0.7, 0.18)
	fx.flare(chest, FIRE, 3.4, radius * 2.4, 0.35)
	Audio.play_at("slam", at, randf_range(1.3, 1.6), -7.0)


## Fire jumps over from one enemy to another.
static func spark_over(from: Vector3, to: Vector3) -> void:
	var fx := PowerFx.node()
	var way := to - from
	for i in 5:
		fx.emit_streak(&"embers", from + way * randf_range(0.0, 0.5) + Vector3.UP * randf_range(0.6, 1.2), 0.06, 0.4, way * randf_range(2.0, 3.4) + Vector3.UP, 0.32, FIRE)
	fx.emit(&"fire", to + Vector3.UP * 0.4, Vector2(0.9, 1.2), Vector3.UP * 0.8, 0.5)


## A frozen enemy bursts into shards.
static func shards(at: Vector3, radius: float) -> void:
	var fx := PowerFx.node()
	var chest := at + Vector3.UP * 0.8
	fx.debris(chest, 9, Vector2(0.1, 0.28), Vector2(2.5, 6.5), Vector2(1.5, 4.5), Color(0.62, 0.82, 0.95), 1.3, &"ice")
	fx.spray(&"shards", chest, 16, Vector2(radius * 2.2, radius * 4.0), Vector2(0.5, 3.0), 0.06, 0.55, Vector2(0.25, 0.45))
	fx.emit(&"mist", at + Vector3.UP * 0.5, Vector2.ONE * radius, Vector3.UP * 0.3, 0.9, 0.3)
	fx.shockwave(at, radius, 0.24, ICE, 0.02, 0.5, 0.2)
	Audio.play_at("frost_nova", at, randf_range(1.6, 1.9), -9.0)


## Cold spreads round a body.
static func chill(at: Vector3, radius: float) -> void:
	var fx := PowerFx.node()
	fx.puff_ring(&"mist", at, radius * 0.4, 9, Vector2(1.0, 1.6), radius * 1.6, Vector2(0.6, 1.0))
	fx.spray(&"shards", at + Vector3.UP * 0.4, 10, Vector2(3.0, 7.0), Vector2(0.3, 2.0), 0.05, 0.4, Vector2(0.25, 0.4))
	fx.shockwave(at, radius, 0.3, ICE, 0.015, 0.5, 0.22)


## Ice boils off in one breath.
static func steam(at: Vector3) -> void:
	var fx := PowerFx.node()
	for i in 5:
		fx.emit(&"dust", at + Vector3.UP * randf_range(0.4, 1.4) + PowerFx.jitter(0.3), Vector2.ONE * randf_range(1.0, 1.6), Vector3.UP * randf_range(1.0, 2.4) + PowerFx.jitter(1.0),
				randf_range(0.6, 1.0), randf_range(-1.0, 1.0), PowerFx.VAPOR)
	fx.debris(at + Vector3.UP * 0.8, 5, Vector2(0.08, 0.2), Vector2(2.0, 5.0), Vector2(1.5, 4.0), Color(0.62, 0.82, 0.95), 1.0, &"ice")
	fx.emit(&"flash", at + Vector3.UP * CHEST, Vector2.ONE * 1.8, Vector3.ZERO, 0.16, 0.0, FIRE)


## A soul flies from a body at prey for seconds.
static func soul(from: Vector3, prey: Enemy, seconds: float) -> void:
	var fx := PowerFx.node()
	var start := from + Vector3.UP * 0.6
	var side := PowerFx.jitter(1.6)
	var state := {"end": prey.global_position + Vector3.UP * CHEST, "last": start}
	fx.over(seconds, func(progress: float) -> void:
		if is_instance_valid(prey) and prey.is_alive:
			state["end"] = prey.global_position + Vector3.UP * CHEST
		var eased := progress * progress
		var now: Vector3 = start.lerp(state["end"], eased) + (side + Vector3.UP * 1.3) * sin(progress * PI)
		var last: Vector3 = state["last"]
		state["last"] = now
		fx.emit(&"motes", now, Vector2.ONE * 0.42, Vector3.ZERO, 0.22, 0.0, SOUL)
		if now.distance_squared_to(last) > 0.0001:
			fx.emit_streak(&"wisps", now, 0.1, 0.9, (now - last).normalized() * 2.0, 0.26, SOUL)
	, func() -> void:
		var end: Vector3 = state["end"]
		fx.emit(&"flash", end, Vector2.ONE * 1.3, Vector3.ZERO, 0.18, 0.0, SOUL)
		fx.spray(&"wisps", end, 8, Vector2(2.0, 5.0), Vector2(0.0, 2.5), 0.05, 0.5, Vector2(0.25, 0.4), SOUL))


## Life drawn from the dead to the hero.
static func feast(from: Vector3, player: Player, threads := 8) -> void:
	var fx := PowerFx.node()
	var way := player.global_position - from
	for i in threads:
		fx.emit_streak(&"wisps", from + Vector3.UP * randf_range(0.5, 1.2) + PowerFx.jitter(0.3), 0.06, 0.6, way * randf_range(1.4, 2.2) + Vector3.UP * 0.6, 0.45, BLOOD)


## The wounded fall to a shadow's cut.
static func reaped(at: Vector3) -> void:
	ShadowDashFx.slash(at, "shadow")


## Someone is cut by the hero's roll.
static func cut(at: Vector3) -> void:
	ShadowDashFx.slash(at, "might")


## Pain runs along from one bound enemy to another.
static func shared(from: Vector3, to: Vector3) -> void:
	var fx := PowerFx.node()
	var thread := fx.wake(from + Vector3.UP * CHEST, to + Vector3.UP * CHEST, 0.22, 5, {"color": SOUL, "core_color": Color(0.85, 1.0, 0.95), "intensity": 0.8, "core": 0.2,
			"torn": 0.3, "rush": 18.0, "body": 0.5, "tail": 0.0, "fade": 0.0})
	fx.fade(thread, "fade", 1.0, 0.22, 0.06)
	fx.free_later(0.3, [thread])


## The ground burns from one point to another for seconds.
static func scorch(from: Vector3, to: Vector3, seconds: float) -> void:
	var fx := PowerFx.node()
	var way := to - from
	var state := {"due": 0.0}
	fx.over(seconds, func(progress: float) -> void:
		var strength := minf((1.0 - progress) * 3.0, 1.0)
		state["due"] += fx.get_process_delta_time() * (5.0 + 9.0 * way.length()) * strength
		while state["due"] >= 1.0:
			state["due"] -= 1.0
			var at := from + way * randf() + PowerFx.jitter(0.35)
			at.y = Game.ground_height(at) + 0.15
			fx.emit(&"fire", at, Vector2(0.62, 0.95) * randf_range(0.8, 1.2), Vector3.UP * randf_range(0.3, 0.9), randf_range(0.4, 0.65), randf_range(-0.4, 0.4))
			if randf() < 0.3:
				fx.emit_streak(&"embers", at, 0.04, 0.2, Vector3.UP * randf_range(1.0, 2.4) + PowerFx.jitter(0.5), randf_range(0.5, 1.0), FIRE))
	fx.flare((from + to) * 0.5 + Vector3.UP * 0.7, FIRE, 1.6, 2.0 + way.length(), seconds, true)


## The wave a finisher sends out over the ground, from from to to m ahead.
static func wave(origin: Vector3, direction: Vector3, from: float, to: float, half_angle: float) -> void:
	var fx := PowerFx.node()
	var cracks := fx.ground(PowerFx.CRACKS, origin, direction, to, half_angle, 0, {"front": from, "crater": 0.0, "heat": 0.0, "fade": 0.0, "seed": randf() * 9.0}, from * 0.6)
	fx.fade(cracks, "front", to, 0.16)
	fx.fade(cracks, "fade", 1.0, 0.8, 0.7)
	fx.free_later(1.55, [cracks])
	fx.sweep(to, 0.24, func(start: float, end: float) -> void:
		if end < from:
			return
		for i in 3:
			var at := PowerFx.band_point(origin, direction, half_angle, maxf(start, from), maxf(end, from + 0.05))
			var out := PowerFx.outward(origin, at)
			fx.emit(&"dust", at + Vector3.UP * 0.3, Vector2.ONE * randf_range(0.8, 1.3), out * 3.0 + Vector3.UP * randf_range(0.6, 1.6), randf_range(0.5, 0.9), randf_range(-1.0, 1.0), PowerFx.PALE)
			fx.emit(&"debris", at + Vector3.UP * 0.1, Vector2.ONE * randf_range(0.07, 0.18), out * randf_range(1.0, 3.0) + Vector3.UP * randf_range(2.5, 4.5), randf_range(0.7, 1.1),
					randf_range(-14.0, 14.0), PowerFx.ROCK))


## The hero gives blood for a power.
static func paid(player: Player) -> void:
	PowerFx.node().spray(&"wisps", player.global_position + Vector3.UP * 1.1, 14, Vector2(1.0, 4.0), Vector2(0.5, 3.0), 0.06, 0.5, Vector2(0.3, 0.5), BLOOD)


## The hero stands up from his own death.
static func dawn(player: Player) -> void:
	var fx := PowerFx.node()
	var at := player.global_position
	var gold := Color(1.0, 0.78, 0.42)
	fx.shockwave(at, 7.0, 0.6, gold, 0.05, 1.3, 0.3)
	fx.emit(&"flash", at + Vector3.UP, Vector2.ONE * 5.0, Vector3.ZERO, 0.4, 0.0, gold)
	fx.spray(&"motes", at + Vector3.UP * 0.4, 40, Vector2(0.4, 3.0), Vector2(1.5, 6.0), 0.16, 0.16, Vector2(0.8, 1.6), gold)
	fx.flare(at + Vector3.UP * 2.0, gold, 7.0, 13.0, 1.2)
