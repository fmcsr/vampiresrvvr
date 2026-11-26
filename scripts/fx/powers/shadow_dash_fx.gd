class_name ShadowDashFx
extends RefCounted
## Shadow Dash's look: the hero bursts into shadow smoke and streaks through it, leaving a trail of
## dark smoke and violet wisps and slashing the enemies in the way. Shadow Burst ends it in an
## explosion of shadow that stains the ground; Shadow Trail keeps shadow rising off the hero while
## the bonus lasts.

const SHADOW := Color(0.55, 0.3, 1.0)
const STAIN := {"char_color": Color(0.03, 0.01, 0.05), "soot_color": Color(0.1, 0.05, 0.14),
		"hot_color": Color(0.7, 0.4, 1.0), "cold_color": Color(0.25, 0.05, 0.5), "ember_amount": 0.35}


static func start(at: Vector3, direction: Vector3) -> void:
	var fx := PowerFx.node()
	for i in 6:
		fx.emit(&"shadow", at + Vector3.UP * randf_range(0.4, 1.4) + PowerFx.jitter(0.4), Vector2.ONE * randf_range(1.1, 1.6),
				-direction * 1.5 + PowerFx.jitter(1.0), randf_range(0.6, 0.9), randf_range(-1.0, 1.0))
	fx.emit(&"flash", at + Vector3.UP, Vector2.ONE * 2.2, Vector3.ZERO, 0.18, 0.0, SHADOW)
	fx.spray(&"wisps", at + Vector3.UP, 10, Vector2(1.0, 4.0), Vector2(0.0, 2.0), 0.05, 0.5, Vector2(0.25, 0.45), SHADOW)


## The stretch dashed this frame, from from to to.
static func trail(from: Vector3, to: Vector3) -> void:
	var fx := PowerFx.node()
	var path := to - from
	path.y = 0.0
	var back := -path.normalized() if path.length_squared() > 0.0001 else Vector3.ZERO
	for i in int(path.length() * 2.5 + randf()):
		var at := from.lerp(to, randf()) + Vector3.UP * randf_range(0.4, 1.4) + PowerFx.jitter(0.25)
		fx.emit(&"shadow", at, Vector2.ONE * randf_range(0.9, 1.3), back + Vector3.UP * 0.3, randf_range(0.45, 0.7), randf_range(-1.0, 1.0))
		fx.emit_streak(&"wisps", at, 0.05, 0.6, back * randf_range(2.0, 4.0) + PowerFx.jitter(0.6), randf_range(0.25, 0.4), SHADOW)


## An enemy slashed on the way.
static func slash(at: Vector3) -> void:
	var fx := PowerFx.node()
	fx.spray(&"wisps", at + Vector3.UP, 8, Vector2(2.0, 5.0), Vector2(0.5, 2.5), 0.05, 0.5, Vector2(0.2, 0.35), SHADOW)
	fx.emit(&"shadow", at + Vector3.UP, Vector2.ONE * 1.1, Vector3.UP * 0.5, 0.5, randf_range(-1.0, 1.0))


## The dash ends at `at`; burst_radius > 0 for Shadow Burst.
static func finish(at: Vector3, burst_radius := 0.0) -> void:
	var fx := PowerFx.node()
	for i in 4:
		fx.emit(&"shadow", at + Vector3.UP * randf_range(0.4, 1.2) + PowerFx.jitter(0.4), Vector2.ONE * randf_range(1.0, 1.4),
				Vector3.UP * 0.4, randf_range(0.5, 0.8), randf_range(-1.0, 1.0))
	if burst_radius <= 0.0:
		return
	fx.shockwave(at, burst_radius * 1.1, 0.35, SHADOW, 0.035)
	fx.puff_ring(&"shadow", at, 0.6, 14, Vector2(1.2, 1.8), 6.0, Vector2(0.6, 0.9))
	fx.spray(&"wisps", at + Vector3.UP * 0.8, 24, Vector2(4.0, 9.0), Vector2(0.5, 3.0), 0.06, 0.7, Vector2(0.3, 0.5), SHADOW)
	fx.flare(at + Vector3.UP, SHADOW, 3.0, burst_radius * 2.0, 0.5)
	var params := STAIN.duplicate()
	params.merge({"front": burst_radius, "heat": 1.0, "fade": 0.0})
	var stain := fx.ground(PowerFx.SCORCH, at, Vector3.FORWARD, burst_radius + 0.8, PI, 1, params)
	fx.fade(stain, "heat", 0.0, 1.2)
	fx.fade(stain, "fade", 1.0, 0.8, 1.0)
	fx.free_later(1.9, [stain])


## Shadow Trail: shadow rises off player for seconds.
static func shroud(player: Player, seconds: float) -> void:
	var fx := PowerFx.node()
	fx.over(seconds, func(_progress: float) -> void:
		if randf() < 0.3:
			var at := player.global_position + PowerFx.jitter(0.4) + Vector3.UP * randf_range(0.2, 1.4)
			fx.emit_streak(&"wisps", at, 0.05, 0.5, Vector3.UP * randf_range(1.5, 3.0), randf_range(0.4, 0.7), SHADOW)
		if randf() < 0.12:
			fx.emit(&"shadow", player.global_position + Vector3.UP * 0.6 + PowerFx.jitter(0.3), Vector2.ONE * 0.9,
					Vector3.UP * 0.8, 0.6, randf_range(-1.0, 1.0)))
