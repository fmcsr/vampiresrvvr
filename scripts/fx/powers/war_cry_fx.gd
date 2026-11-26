class_name WarCryFx
extends RefCounted
## War Cry's look: the shout bursts out as a shockwave that bends the air and blows the dust away,
## with a red flash and streaks of rage; while the fury lasts, red embers and light rise off the hero.
## Enemies struck with terror give off dark wisps.

const RAGE := Color(1.0, 0.3, 0.12)
const EMBER := Color(1.0, 0.5, 0.4)
const DREAD := Color(0.5, 0.2, 0.8)
const PEBBLE := Color(0.4, 0.35, 0.3)


## The shout from center, out to radius m.
static func shout(center: Vector3, radius: float) -> void:
	var fx := PowerFx.node()
	var chest := center + Vector3.UP * 1.2
	fx.emit(&"flash", chest, Vector2.ONE * 3.5, Vector3.ZERO, 0.25, 0.0, RAGE)
	fx.flare(chest, RAGE, 4.0, radius * 1.8, 0.7)
	fx.shockwave(center, radius * 1.15, 0.4, RAGE, 0.035, 1.2, 0.3)
	fx.create_tween().tween_callback(fx.shockwave.bind(center, radius * 0.8, 0.35, RAGE, 0.02, 0.8, 0.2)).set_delay(0.08)
	fx.puff_ring(&"dust", center, 0.9, 14, Vector2(1.0, 1.6), 7.0, Vector2(0.8, 1.2))
	fx.spray(&"wisps", chest, 24, Vector2(5.0, 10.0), Vector2(-0.5, 2.0), 0.05, 0.7, Vector2(0.25, 0.45), RAGE)
	fx.debris(center, 6, Vector2(0.08, 0.15), Vector2(3.0, 6.0), Vector2(1.0, 3.0), PEBBLE, 1.0)


## While the fury lasts (seconds): red embers and light rise off the player.
static func fury(player: Player, seconds: float) -> void:
	var fx := PowerFx.node()
	var lamp := fx.light(player.global_position + Vector3.UP * 1.2, RAGE, 1.2, 4.0)
	fx.over(seconds, func(progress: float) -> void:
		var now := progress * seconds
		lamp.global_position = player.global_position + Vector3.UP * 1.2
		lamp.light_energy = 1.2 * (0.85 + 0.15 * sin(now * 9.0)) * clampf((seconds - now) / 0.5, 0.0, 1.0)
		if randf() < 0.35:
			var at := player.global_position + PowerFx.jitter(0.45) + Vector3.UP * randf_range(0.2, 1.6)
			fx.emit_streak(&"embers", at, 0.04, 0.22, Vector3.UP * randf_range(1.5, 3.0) + PowerFx.jitter(0.5),
					randf_range(0.5, 0.9), EMBER)
		if randf() < 0.15:
			fx.emit_streak(&"wisps", player.global_position + PowerFx.jitter(0.5) + Vector3.UP * 0.3, 0.06, 0.6,
					Vector3.UP * randf_range(2.0, 3.5), 0.5, RAGE)
	, lamp.queue_free)


## An enemy struck with terror: dark wisps rise from it.
static func terror(at: Vector3) -> void:
	PowerFx.node().spray(&"wisps", at + Vector3.UP, 5, Vector2(0.3, 1.0), Vector2(1.5, 3.0), 0.05, 0.5, Vector2(0.5, 0.9), DREAD)
