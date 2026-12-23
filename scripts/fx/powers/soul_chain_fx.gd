class_name SoulChainFx
extends RefCounted
## Soul Chain's look: chains of black iron with ghost light running in them whip out of the hero's hands to
## the enemies in reach, barbed hooks at their ends; the hooks bite, the chains snap taut and drag their
## catch in, tearing furrows in the ground, and what is torn from them flows back along the chains to the
## hero. Then the links go out one by one, and spirit smoke hangs over the furrows. Soul Harvest draws more
## out of each enemy; Shackles leaves the hooks in them, the chain wound about them.

const SOUL := Color(0.3, 0.95, 0.68)
const MAX_CHAINS := 10
## Seconds a chain hauls after it has bitten, and takes to go out.
const HAUL := 0.42
const CRUMBLE := 0.3
## Distance between links (m), and how high the chains run from the hands to the enemies' chests.
const LINK := 0.23
## How big the hook is, and how far its eye, where the chain ends, is behind its point (m).
const BARB := 0.62
const EYE := 0.9
const HAND_HEIGHT := 1.2
const CHEST := 1.05
## How long the furrows stay, and take to fade (s).
const LINGER := 1.7
const FADING := 0.8


## The chains fly from player to targets, biting after seconds.
static func lash(player: Player, targets: Array[Enemy], seconds: float) -> void:
	var fx := PowerFx.node()
	fx.gather(func() -> Vector3: return _hands(player), 0.9, seconds * 0.6, &"wisps", SOUL, 2.0)
	for enemy in targets.slice(0, MAX_CHAINS):
		_chain(fx, player, enemy, seconds)


## The chains bite and haul pulled in to stop pull_to m from the hero; harvest for Soul Harvest.
static func haul(player: Player, pulled: Array[Enemy], pull_to: float, harvest: bool) -> void:
	var fx := PowerFx.node()
	var center := player.global_position
	fx.flare(_hands(player), SOUL, 3.0, 7.0, 0.6)
	Game.shake(0.2)
	var places: Array[Transform3D] = []
	var customs: Array[Color] = []
	for enemy in pulled:
		var at := enemy.global_position
		var inward := -PowerFx.outward(center, at)
		var travel := maxf(Vector2(at.x - center.x, at.z - center.z).length() - pull_to, 0.0)
		fx.spray(&"wisps", at + Vector3.UP * CHEST, 5, Vector2(1.5, 4.0), Vector2(0.5, 2.5), 0.045, 0.35, Vector2(0.2, 0.4), SOUL)
		fx.debris(at, 2, Vector2(0.06, 0.13), Vector2(1.0, 2.5), Vector2(1.5, 3.0), PowerFx.ROCK, 1.0)
		_harvest(fx, player, enemy, 7 if harvest else 3)
		if travel < 0.8:
			continue
		for i in int(travel):
			fx.emit(&"spirit", at + inward * (i + randf()) + Vector3.UP * 0.35, Vector2.ONE * randf_range(1.0, 1.6), inward * 1.6,
					randf_range(1.2, 2.2), randf_range(-0.4, 0.4))
		fx.emit(&"dust", at + Vector3.UP * 0.3, Vector2.ONE * 1.2, inward * 3.0, 0.9, randf_range(-0.8, 0.8))
		var middle := at + inward * travel * 0.5 + Vector3.UP * PowerFx.GROUND
		places.append(Transform3D(Basis(inward.cross(Vector3.UP), inward, Vector3.UP).scaled_local(Vector3(randf_range(0.8, 1.1), travel + 0.5, 1.0)),
				middle))
		customs.append(Color(randf(), 0.0, 0.0, 0.0))
	if places.is_empty():
		return
	var strip: Array[StringName] = [&"strip"]
	var furrows := fx.crowd(strip, PowerFx.FURROW, places, customs, {"front": 0.0, "fade": 0.0, "glow": 0.5, "glow_color": SOUL})
	fx.create_tween().tween_property(furrows, "shader_parameter/front", 1.15, HAUL).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)
	fx.fade(furrows, "glow", 0.0, LINGER, HAUL)
	fx.fade(furrows, "fade", 1.0, FADING, LINGER)
	fx.free_later(LINGER + FADING + 0.05, [furrows])


static func _hands(player: Player) -> Vector3:
	return player.global_position + player.aim_direction() * 0.35 + Vector3.UP * HAND_HEIGHT


static func _chain(fx: PowerFx, player: Player, enemy: Enemy, bite: float) -> void:
	var start := _hands(player)
	var length := start.distance_to(enemy.global_position) + 1.5
	var links: Array[Transform3D] = []
	var customs: Array[Color] = []
	links.resize(ceili(length / LINK))
	links.fill(Transform3D.IDENTITY)
	customs.resize(links.size())
	var shape: Array[StringName] = [&"link"]
	var chain := fx.crowd(shape, PowerFx.CHAIN, links, customs, {"color": SOUL, "reach": 0.0, "fade": 0.0, "link": LINK, "stop": EYE * BARB, "sway": 1.0,
			"seed": randf() * 9.0, "intensity": 1.0})
	# The shader lays the links where the chain runs, so they must not be culled by where they are kept.
	var holder: Node = chain.get_meta(&"node")
	(holder.get_child(0) as GeometryInstance3D).custom_aabb = AABB(start, Vector3.ZERO).expand(enemy.global_position).grow(3.0)
	var hook := fx.mesh(FxShapes.shape(&"hook"), PowerFx.CONJURED, start, 2, {"blade_color": Color(0.36, 0.35, 0.34), "spirit_color": SOUL,
			"spirit": 0.3, "metal": 0.4})
	var barb := PowerFx.node_of(hook)
	barb.scale = Vector3.ONE * BARB
	var whole := bite + HAUL + CRUMBLE
	# The enemy may be dead and gone before the chain is: it then hangs where it stood.
	var caught: WeakRef = weakref(enemy)
	var last := {"end": enemy.global_position + Vector3.UP * CHEST}
	fx.over(whole, func(progress: float) -> void:
		var now := progress * whole
		var held := caught.get_ref() as Enemy
		if held and held.is_alive:
			last["end"] = held.global_position + Vector3.UP * CHEST
		var from := _hands(player) if is_instance_valid(player) else start
		var end: Vector3 = last["end"]
		var reach := clampf(now / bite, 0.0, 1.0)
		chain.set_shader_parameter("start", from)
		chain.set_shader_parameter("end", end)
		chain.set_shader_parameter("reach", reach * reach)
		# It whips out in waves and snaps straight as it bites.
		chain.set_shader_parameter("sway", 0.55 * (1.0 - reach) + 0.12 * maxf(1.0 - absf(now - bite) / 0.1, 0.0))
		chain.set_shader_parameter("intensity", 0.8 + 1.4 * maxf(1.0 - absf(now - bite) / 0.14, 0.0))
		chain.set_shader_parameter("fade", clampf((now - bite - HAUL) / CRUMBLE, 0.0, 1.0))
		hook.set_shader_parameter("dissolve", clampf((now - bite - HAUL * 0.8) / CRUMBLE, 0.0, 1.0))
		barb.global_position = from.lerp(end, reach * reach)
		if from.distance_squared_to(end) > 0.05:
			barb.basis = Basis.looking_at(end - from, Vector3.UP, true).rotated((end - from).normalized(), now * 14.0 * (1.0 - reach)).scaled(Vector3.ONE * BARB)
	, func() -> void:
		holder.queue_free()
		barb.queue_free())


## What the chain tears out of an enemy flows along it into the hero, count wisps of it.
static func _harvest(fx: PowerFx, player: Player, enemy: Enemy, count: int) -> void:
	var caught: WeakRef = weakref(enemy)
	for i in count:
		fx.create_tween().tween_callback(func() -> void:
			var torn := caught.get_ref() as Enemy
			if not torn or not is_instance_valid(player):
				return
			var from := torn.global_position + Vector3.UP * randf_range(0.8, 1.4) + PowerFx.jitter(0.2)
			fx.emit_streak(&"wisps", from, 0.06, 0.6, (_hands(player) - from) / 0.24, 0.26, SOUL)
		).set_delay(randf_range(0.05, HAUL))
