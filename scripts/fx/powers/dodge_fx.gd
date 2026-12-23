class_name DodgeFx
extends RefCounted
## The plain dodge's look: the hero's boot tears a short furrow where he pushes off, kicking up dust and grit,
## and he raises a little dust along the roll.

## The furrow: how long and wide (m), and how long it lasts (s).
const FURROW := Vector2(0.5, 1.5)
const LASTING := 1.4


## player rolls off toward direction for seconds.
static func roll(player: Player, seconds: float, direction: Vector3) -> void:
	var fx := PowerFx.node()
	var at := player.global_position
	for i in 9:
		fx.emit(&"dust", at + PowerFx.jitter(0.3) + Vector3.UP * randf_range(0.15, 0.4), Vector2.ONE * randf_range(0.9, 1.5), -direction * randf_range(1.0, 4.0)
				+ PowerFx.jitter(1.2) + Vector3.UP * randf_range(0.3, 0.9), randf_range(0.7, 1.2), randf_range(-1.0, 1.0), PowerFx.PALE)
	for i in 6:
		fx.emit(&"debris", at + Vector3.UP * 0.1, Vector2.ONE * randf_range(0.05, 0.12), -direction * randf_range(1.5, 4.0) + PowerFx.jitter(1.0)
				+ Vector3.UP * randf_range(1.5, 3.5), randf_range(0.7, 1.1), randf_range(-14.0, 14.0), PowerFx.ROCK)
	var strip: Array[StringName] = [&"strip"]
	var place: Array[Transform3D] = [Transform3D(Basis(direction.cross(Vector3.UP), direction, Vector3.UP).scaled_local(Vector3(FURROW.x, FURROW.y, 1.0)),
			at + direction * FURROW.y * 0.3 + Vector3.UP * PowerFx.GROUND)]
	var furrow := fx.crowd(strip, PowerFx.FURROW, place, [Color(randf(), 0.0, 0.0, 0.0)], {"front": 0.0, "fade": 0.0, "glow": 0.0})
	fx.fade(furrow, "front", 1.15, seconds * 0.4)
	fx.fade(furrow, "fade", 1.0, LASTING * 0.5, LASTING * 0.5)
	fx.free_later(LASTING + 0.05, [furrow])
	fx.over(seconds, func(_progress: float) -> void:
		if is_instance_valid(player) and randf() < 0.75:
			var side := direction.cross(Vector3.UP) * (0.35 if randf() < 0.5 else -0.35)
			fx.emit(&"dust", player.global_position + side + Vector3.UP * 0.2, Vector2.ONE * randf_range(0.7, 1.15),
					Vector3.UP * 0.35 + side * 2.0 + direction * 0.8, randf_range(0.6, 1.0), randf_range(-1.0, 1.0), PowerFx.PALE)
	, func() -> void:
		# He comes up on his feet, digging them in.
		if is_instance_valid(player):
			fx.puff_ring(&"dust", player.global_position, 0.3, 6, Vector2(0.7, 1.1), 1.8, Vector2(0.5, 0.9), PowerFx.PALE))
