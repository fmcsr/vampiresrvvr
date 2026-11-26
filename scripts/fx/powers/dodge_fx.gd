class_name DodgeFx
extends RefCounted
## The plain dodge's look: a kick of dust and grit where the hero pushes off, and a little dust along
## the roll.


static func roll(player: Player, seconds: float) -> void:
	var fx := PowerFx.node()
	var at := player.global_position
	fx.puff_ring(&"dust", at, 0.3, 4, Vector2(0.6, 0.9), 1.5, Vector2(0.5, 0.8))
	fx.debris(at, 3, Vector2(0.05, 0.1), Vector2(1.0, 2.5), Vector2(1.5, 3.0), EarthquakeFx.ROCK, 0.7)
	fx.over(seconds, func(_progress: float) -> void:
		if randf() < 0.5:
			fx.emit(&"dust", player.global_position + Vector3.UP * 0.2 + PowerFx.jitter(0.2), Vector2.ONE * randf_range(0.5, 0.8),
					Vector3.UP * 0.3, randf_range(0.4, 0.6), randf_range(-1.0, 1.0)))
