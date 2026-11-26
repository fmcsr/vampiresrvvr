class_name SoulChainFx
extends RefCounted
## Soul Chain's look: spectral chains lash out from the hero to the enemies in reach and haul them in,
## while soul wisps spiral inward over a vortex that bends the air, under a cold teal flash. Each
## enemy caught gives up wisps of its soul to the hero (more of them with Soul Harvest).

const SOUL := Color(0.45, 0.95, 1.0)
const GHOST := Color(0.55, 1.0, 1.0, 0.8)
const MAX_CHAINS := 10
## Seconds a chain takes to reach its enemy, and to haul it in.
const SHOOT := 0.1
const HAUL := 0.45

static var _quad: QuadMesh


## Chains from player to the pulled enemies, out to radius m.
static func play(player: Player, radius: float, pulled: Array[Enemy], harvest: bool) -> void:
	var fx := PowerFx.node()
	var center := player.global_position
	var chest := center + Vector3.UP * 1.1
	fx.emit(&"flash", chest, Vector2.ONE * 3.0, Vector3.ZERO, 0.25, 0.0, SOUL)
	fx.flare(chest, SOUL, 3.5, radius * 1.2, 0.7)
	var vortex := fx.ground(PowerFx.SHOCK, center, Vector3.FORWARD, radius + 1.6, PI, 0,
			{"radius": radius, "width": 1.8, "strength": -0.03, "amount": 1.0, "color": SOUL, "brightness": 0.08})
	var tween := fx.create_tween().set_parallel()
	tween.tween_property(vortex, "shader_parameter/radius", 0.0, 0.45).set_ease(Tween.EASE_IN)
	tween.tween_property(vortex, "shader_parameter/amount", 0.0, 0.45).set_ease(Tween.EASE_IN)
	tween.chain().tween_callback(PowerFx.node_of(vortex).queue_free)
	# Souls spiral in over the ground: ghostly mist, motes and a few streaks.
	for i in 40:
		var out := Vector3.FORWARD.rotated(Vector3.UP, randf() * TAU)
		var at := center + out * radius * randf_range(0.6, 1.0) + Vector3.UP * randf_range(0.2, 1.2)
		var inward := -out * radius / 0.5 + Vector3(out.z, 0.0, -out.x) * randf_range(3.0, 6.0)
		if i < 14:
			fx.emit(&"mist", at, Vector2.ONE * randf_range(1.2, 1.8), inward * 0.8, randf_range(0.45, 0.6), randf_range(-1.0, 1.0), GHOST)
		elif i < 30:
			fx.emit(&"motes", at, Vector2.ONE * randf_range(0.14, 0.24), inward, randf_range(0.4, 0.5), 0.0, SOUL)
		else:
			fx.emit_streak(&"wisps", at, 0.04, 0.4, inward, randf_range(0.35, 0.45), SOUL)
	for enemy in pulled.slice(0, MAX_CHAINS):
		_chain(fx, player, enemy, harvest)


static func _chain(fx: PowerFx, player: Player, enemy: Enemy, harvest: bool) -> void:
	if _quad == null:
		_quad = QuadMesh.new()
	var chain := fx.mesh(_quad, PowerFx.CHAIN, player.global_position, 5, {"color": SOUL, "reach": 0.0, "fade": 0.0})
	# The shader moves the quad to where the chain runs, so it is never culled by the node's own box.
	PowerFx.node_of(chain).extra_cull_margin = 40.0
	var state := {"hooked": false}
	fx.over(SHOOT + HAUL, func(progress: float) -> void:
		var time := progress * (SHOOT + HAUL)
		var start := player.global_position + Vector3.UP * 1.1
		var end := enemy.global_position + Vector3.UP * 1.0 if is_instance_valid(enemy) else start
		PowerFx.node_of(chain).global_position = start
		chain.set_shader_parameter("start", start)
		chain.set_shader_parameter("end", end)
		chain.set_shader_parameter("reach", clampf(time / SHOOT, 0.0, 1.0))
		chain.set_shader_parameter("fade", clampf((time - SHOOT - HAUL + 0.15) / 0.15, 0.0, 1.0))
		if time >= SHOOT and not state["hooked"]:
			state["hooked"] = true
			fx.spray(&"wisps", end, 6, Vector2(1.0, 3.0), Vector2(0.5, 2.0), 0.05, 0.4, Vector2(0.25, 0.4), SOUL)
			fx.emit(&"flash", end, Vector2.ONE * 1.2, Vector3.ZERO, 0.15, 0.0, SOUL)
	, func() -> void:
		PowerFx.node_of(chain).queue_free()
		if is_instance_valid(enemy):
			_harvest(fx, player, enemy.global_position, 8 if harvest else 3))


## Wisps of an enemy's soul fly into the hero.
static func _harvest(fx: PowerFx, player: Player, at: Vector3, count: int) -> void:
	for i in count:
		var from := at + Vector3.UP * randf_range(0.6, 1.5) + PowerFx.jitter(0.3)
		fx.emit_streak(&"wisps", from, 0.05, 0.45, (player.global_position + Vector3.UP * 1.1 - from) / 0.3, 0.3, SOUL)
