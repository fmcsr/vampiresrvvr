class_name AncestorSpiritFx
extends RefCounted
## How the hero's forebears look (Ancestor Spirits): pale blue and see-through, brighter at their edges, light running up
## them; they rise out of torn ground in cold mist, their blows leave blue light on whoever they hit, and they go up in
## wisps.

const SPIRIT := Color(0.45, 0.6, 1.0)
const CORE := Color(0.82, 0.88, 1.0)
const COLD := Color(0.75, 0.82, 1.0, 0.45)


static func ghost(priority: int) -> ShaderMaterial:
	var look := ShaderMaterial.new()
	look.shader = DeathFx.GHOST
	look.render_priority = priority
	look.set_shader_parameter("noise", PowerFx.noise_texture())
	look.set_shader_parameter("color", SPIRIT.lerp(CORE, 0.35))
	look.set_shader_parameter("intensity", 1.5)
	look.set_shader_parameter("solid", 0.3)
	return look


## The pass before it, which hides what lies behind its front.
static func ghost_depth(priority: int, look: ShaderMaterial) -> ShaderMaterial:
	var depth := ShaderMaterial.new()
	depth.shader = DeathFx.GHOST_DEPTH
	depth.render_priority = priority
	depth.set_shader_parameter("noise", PowerFx.noise_texture())
	depth.next_pass = look
	return depth


static func rise(at: Vector3) -> void:
	var fx := PowerFx.node()
	fx.puff_ring(&"mist", at, 0.5, 8, Vector2(0.9, 1.5), 1.6, Vector2(0.7, 1.2), COLD)
	fx.debris(at, 7, Vector2(0.05, 0.16), Vector2(0.8, 2.4), Vector2(2.0, 4.5), PowerFx.ROCK, 1.1)
	fx.spray(&"wisps", at + Vector3.UP * 0.2, 12, Vector2(0.3, 1.2), Vector2(2.5, 6.0), 0.05, 0.7, Vector2(0.4, 0.8), SPIRIT)
	fx.shockwave(at, 1.8, 0.35, SPIRIT, 0.02, 0.5, 0.4)
	fx.flare(at + Vector3.UP * 0.8, SPIRIT, 2.4, 5.0, 0.5)


## Wisps drift off one who's fighting.
static func shed(at: Vector3) -> void:
	PowerFx.node().emit_streak(&"wisps", at + PowerFx.jitter(0.4) + Vector3.UP * randf_range(0.4, 1.8), 0.035, 0.45, Vector3.UP * randf_range(0.8, 1.8),
			randf_range(0.4, 0.8), SPIRIT)


static func cut(at: Vector3) -> void:
	var fx := PowerFx.node()
	var chest := at + Vector3.UP * 1.0
	fx.emit(&"flash", chest, Vector2.ONE * 1.1, Vector3.ZERO, 0.12, 0.0, SPIRIT)
	fx.spray(&"wisps", chest, 6, Vector2(2.0, 5.5), Vector2(0.0, 2.5), 0.04, 0.45, Vector2(0.18, 0.32), SPIRIT.lerp(CORE, 0.4))


static func leave(at: Vector3) -> void:
	var fx := PowerFx.node()
	for i in 16:
		fx.emit_streak(&"wisps", at + PowerFx.jitter(0.4) + Vector3.UP * randf_range(0.1, 1.8), 0.05, 0.8, Vector3.UP * randf_range(1.5, 4.0) + PowerFx.jitter(0.6),
				randf_range(0.5, 1.0), SPIRIT)
	fx.emit(&"mist", at + Vector3.UP * 0.8, Vector2.ONE * 1.6, Vector3.UP * 0.7, 1.0, 0.2, COLD)


## Last Stand: he bursts, out to radius m.
static func burst(at: Vector3, radius: float) -> void:
	var fx := PowerFx.node()
	var chest := at + Vector3.UP * 1.0
	fx.emit(&"flash", chest, Vector2.ONE * radius, Vector3.ZERO, 0.16, 0.0, Color(CORE, 0.8))
	fx.shockwave(at, radius * 1.1, 0.32, SPIRIT, 0.035, 0.9, 0.4)
	fx.spray(&"wisps", chest, 26, Vector2(radius * 2.0, radius * 4.0), Vector2(-1.0, 4.0), 0.055, 0.8, Vector2(0.25, 0.5), SPIRIT)
	fx.puff_ring(&"mist", at, radius * 0.3, 10, Vector2(1.0, 1.8), radius * 1.6, Vector2(0.6, 1.0), COLD)
	fx.flare(chest, SPIRIT, 4.5, radius * 2.6, 0.4)
