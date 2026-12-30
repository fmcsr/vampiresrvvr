class_name TraitFx
extends RefCounted
## How the traits of the kinds of weapon look (WeaponTrait): cracks that go on splitting, venom at work, armor hacked
## open, a needle that found its gap, the second edge coming round. Small things: they happen in every strike.

const CRACKS := Color(1.0, 0.72, 0.4)
const VENOM := Color(0.5, 0.92, 0.24)
const BONE := Color(0.72, 0.66, 0.54)
const NEEDLE := Color(1.0, 0.93, 0.7)
const STEEL := Color(0.72, 0.84, 1.0)


## A wound eats on at an enemy.
static func festers(at: Vector3, color: Color) -> void:
	var fx := PowerFx.node()
	var chest := at + Vector3.UP * randf_range(0.7, 1.3)
	for i in 3:
		fx.emit_streak(&"embers", chest + PowerFx.jitter(0.25), 0.05, 0.16, PowerFx.jitter(1.2) + Vector3.DOWN * randf_range(0.2, 1.4), randf_range(0.3, 0.55), color)
	if color == CRACKS:
		fx.debris(chest, 1, Vector2(0.04, 0.09), Vector2(0.6, 1.6), Vector2(0.6, 1.8), BONE, 0.6)


## A cleaver has hacked an enemy open.
static func opened(at: Vector3) -> void:
	var fx := PowerFx.node()
	var chest := at + Vector3.UP * 1.05
	fx.debris(chest, 5, Vector2(0.06, 0.14), Vector2(1.5, 4.0), Vector2(1.5, 3.5), BONE, 0.9)
	fx.emit(&"flash", chest, Vector2.ONE * 0.9, Vector3.ZERO, 0.12, 0.0, CRACKS)


## A stiletto has found the gap.
static func pierced(at: Vector3) -> void:
	var fx := PowerFx.node()
	var chest := at + Vector3.UP * 1.15
	fx.emit(&"glint", chest, Vector2.ONE * 2.3, Vector3.ZERO, 0.2, 0.0, NEEDLE)
	fx.spray(&"sparks", chest, 7, Vector2(3.0, 7.0), Vector2(0.5, 3.0), 0.045, 0.4, Vector2(0.18, 0.34), NEEDLE)


## The other edge of a pair of twinbits comes round.
static func second_cut(player: Player) -> void:
	var fx := PowerFx.node()
	fx.wind_ring(player.global_position + Vector3.UP * 1.1 + player.aim_direction() * 1.1, player.aim_direction(), 0.9, 0.2, STEEL)
