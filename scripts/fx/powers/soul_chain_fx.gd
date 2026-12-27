class_name SoulChainFx
extends Node3D
## Soul Chain's look: spirit light and dust are drawn in under the hero as he rises, then chains of black iron with ghost
## light running in them burst out of his body to every side, barbed hooks at their ends. Some seize the enemies in reach, the
## others claw into the ground at the rim. They snap taut, and as he brings his arms in they drag their catch
## home, tearing furrows in the ground, and what is torn from it flows back along the chains to him. Then the links go
## out one by one, and spirit smoke hangs over the furrows. Soul Harvest draws more out of each enemy. Broken off,
## the chains crumble where they hang. It frees itself.

const SOUL := Color(0.3, 0.95, 0.68)
## He sends out so many chains whoever is there, evenly to every side, and more for the enemies they miss, up to so many.
const CHAINS := 13
const MOST_CHAINS := 20
## A chain goes for an enemy who stands this close to its own way (radians).
const AIM := 0.26
## Seconds a chain hauls once he pulls, an empty one takes to come back, and either takes to go out.
const HAUL := 0.42
const REEL := 0.28
const CRUMBLE := 0.3
## Distance between links and their size (m).
const LINK := 0.27
const LINK_SIZE := 0.25
## How big the hook is, and how far its eye, where the chain ends, is behind its point (m).
const BARB := 0.75
const EYE := 0.9
const CHEST := 1.05
## The bones they break out of, and how far out of them (m).
const FROM: Array[StringName] = [&"spine_03", &"spine_02", &"spine_01"]
const OUT_OF := 0.16
## How long the furrows stay, and take to fade (s).
const LINGER := 1.7
const FADING := 0.8

class Chain:
	var links: ShaderMaterial
	var hook: ShaderMaterial
	## The bone it comes out of, and the way it goes from him.
	var bone := -1
	var way := Vector3.FORWARD
	## Where its hook is going, or whom it holds.
	var end := Vector3.ZERO
	var caught: WeakRef
	## How long after the others it's thrown (s).
	var late := 0.0

var _player: Player
var _skeleton: Skeleton3D
var _light: OmniLight3D
var _chains: Array[Chain] = []
var _rising := 0.4
var _bite := 0.16
var _time := 0.0
## When the chains broke out, when he hauled them in and when they were broken off (s; below 0: not yet).
var _burst_at := -1.0
var _haul_at := -1.0
var _broken_at := -1.0


## player starts to rise; the chains break out after seconds.
static func rise(player: Player, seconds: float) -> SoulChainFx:
	var fx := SoulChainFx.new()
	fx._player = player
	fx._skeleton = player.skeleton()
	fx._rising = seconds
	PowerFx.node().add_child(fx)
	return fx


func _ready() -> void:
	_light = PowerFx.node().light(_chest(), SOUL, 0.0, 7.0)


## The chains break out, for targets and to every other side out to reach (m), and bite after seconds.
func burst(targets: Array[Enemy], reach: float, seconds: float) -> void:
	_burst_at = _time
	_bite = seconds
	var left := targets.duplicate()
	var here := _player.global_position
	var turn := randf() * TAU
	for i in CHAINS:
		var way := Vector3.FORWARD.rotated(Vector3.UP, turn + (i + randf_range(-0.22, 0.22)) * TAU / CHAINS)
		var aimed: Enemy = null
		for enemy: Enemy in left:
			if way.angle_to(PowerFx.outward(here, enemy.global_position)) < AIM and (aimed == null
					or here.distance_squared_to(enemy.global_position) < here.distance_squared_to(aimed.global_position)):
				aimed = enemy
		if aimed:
			left.erase(aimed)
		_throw(way, reach * randf_range(0.84, 1.0), aimed, i)
	for enemy: Enemy in left.slice(0, MOST_CHAINS - CHAINS):
		_throw(PowerFx.outward(here, enemy.global_position), reach, enemy, randi())
	var fx := PowerFx.node()
	var chest := _chest()
	fx.emit(&"flash", chest, Vector2.ONE * 2.6, Vector3.ZERO, 0.14, 0.0, Color(SOUL.lerp(Color.WHITE, 0.35), 0.8))
	fx.shockwave(here, reach * 0.7, 0.4, SOUL, 0.03, 1.1, 0.3)
	fx.puff_ring(&"dust", here, 0.7, 14, Vector2(0.8, 1.4), 5.0, Vector2(0.5, 0.9))
	fx.spray(&"wisps", chest, 26, Vector2(4.0, 10.0), Vector2(-1.5, 4.0), 0.05, 0.6, Vector2(0.2, 0.45), SOUL)
	fx.debris(here, 9, Vector2(0.05, 0.13), Vector2(2.0, 5.0), Vector2(2.0, 4.5), PowerFx.ROCK, 1.2)
	Game.shake(0.24)


## The chains haul pulled in to stop pull_to m from the hero; harvest for Soul Harvest.
func haul(pulled: Array[Enemy], pull_to: float, harvest: bool) -> void:
	_haul_at = _time
	var fx := PowerFx.node()
	var center := _player.global_position
	Game.shake(0.2)
	var places: Array[Transform3D] = []
	var customs: Array[Color] = []
	for enemy in pulled:
		var at := enemy.global_position
		var inward := -PowerFx.outward(center, at)
		var travel := maxf(Vector2(at.x - center.x, at.z - center.z).length() - pull_to, 0.0)
		fx.spray(&"wisps", at + Vector3.UP * CHEST, 5, Vector2(1.5, 4.0), Vector2(0.5, 2.5), 0.045, 0.35, Vector2(0.2, 0.4), SOUL)
		fx.debris(at, 2, Vector2(0.06, 0.13), Vector2(1.0, 2.5), Vector2(1.5, 3.0), PowerFx.ROCK, 1.0)
		_harvest(enemy, 7 if harvest else 3)
		if travel < 0.8:
			continue
		for i in int(travel):
			fx.emit(&"spirit", at + inward * (i + randf()) + Vector3.UP * 0.35, Vector2.ONE * randf_range(1.0, 1.6), inward * 1.6,
					randf_range(1.2, 2.2), randf_range(-0.4, 0.4))
		fx.emit(&"dust", at + Vector3.UP * 0.3, Vector2.ONE * 1.2, inward * 3.0, 0.9, randf_range(-0.8, 0.8))
		places.append(_furrow(at, inward, travel))
		customs.append(Color(randf(), 0.0, 0.0, 0.0))
	for chain in _chains:
		if chain.caught == null:
			# It tears out of the ground it had clawed into.
			fx.debris(chain.end, 3, Vector2(0.05, 0.12), Vector2(0.5, 2.0), Vector2(1.5, 3.5), PowerFx.ROCK, 1.0)
			fx.emit(&"dust", chain.end + Vector3.UP * 0.2, Vector2.ONE * 1.0, -chain.way * 3.0 + Vector3.UP * 0.6, 0.7, randf_range(-0.8, 0.8))
			places.append(_furrow(chain.end, -chain.way, randf_range(1.0, 2.0)))
			customs.append(Color(randf(), 0.0, 0.0, 0.0))
	var strip: Array[StringName] = [&"strip"]
	var furrows := fx.crowd(strip, PowerFx.FURROW, places, customs, {"front": 0.0, "fade": 0.0, "glow": 0.5, "glow_color": SOUL})
	fx.create_tween().tween_property(furrows, "shader_parameter/front", 1.15, HAUL).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)
	fx.fade(furrows, "glow", 0.0, LINGER, HAUL)
	fx.fade(furrows, "fade", 1.0, FADING, LINGER)
	fx.free_later(LINGER + FADING + 0.05, [furrows])


## He's back on the ground.
func land() -> void:
	var fx := PowerFx.node()
	var here := _player.global_position
	fx.puff_ring(&"dust", here, 0.4, 9, Vector2(0.6, 1.0), 2.4, Vector2(0.4, 0.8))
	Game.shake(0.1)


## Something broke him off: chains that haven't hauled yet crumble where they hang.
func break_off() -> void:
	if _haul_at < 0.0:
		_broken_at = _time


func _process(delta: float) -> void:
	_time += delta
	var here := is_instance_valid(_player)
	if _burst_at < 0.0:
		if not here or _broken_at >= 0.0:
			_light.queue_free()
			queue_free()
			return
		_draw_in(delta, clampf(_time / _rising, 0.0, 1.0))
		return
	if here:
		_light.global_position = _chest()
	var since := _time - _burst_at
	_light.light_energy = 3.2 * maxf(1.0 - since / 1.1, 0.0)
	for i in range(_chains.size() - 1, -1, -1):
		if not _lay(_chains[i]):
			_drop(_chains[i])
			_chains.remove_at(i)
	if _chains.is_empty():
		_light.queue_free()
		queue_free()


## Before they break out: light and dust are drawn in to him from all round, more and more.
func _draw_in(delta: float, share: float) -> void:
	var fx := PowerFx.node()
	var chest := _chest()
	_light.global_position = chest
	_light.light_energy = 2.4 * share * share
	for i in 2 + int(share * 3.0):
		if randf() > 60.0 * delta:
			continue
		var from := Vector3(randfn(0.0, 1.0), randfn(-0.2, 0.5), randfn(0.0, 1.0)).normalized() * randf_range(1.0, 2.0)
		if i % 2 == 0:
			fx.emit_streak(&"wisps", chest + from, 0.028, 0.34, -from / 0.24, 0.22, SOUL * 0.55)
		else:
			fx.emit(&"motes", chest + from, Vector2.ONE * randf_range(0.06, 0.13), -from / 0.3, 0.28, 0.0, SOUL)
	if randf() < 40.0 * delta:
		var out := Vector3.FORWARD.rotated(Vector3.UP, randf() * TAU) * randf_range(0.6, 1.5)
		fx.emit(&"dust", _player.global_position + out + Vector3.UP * 0.15, Vector2.ONE * randf_range(0.5, 0.9), out.rotated(Vector3.UP, 1.9) * 2.0 + Vector3.UP * randf_range(0.6, 1.4),
				randf_range(0.4, 0.7), randf_range(-1.5, 1.5))


func _chest() -> Vector3:
	return _place(_skeleton.find_bone(FROM[0]))


## Where a bone of his is in the world this frame.
func _place(bone: int) -> Vector3:
	return _skeleton.get_global_transform_interpolated() * _skeleton.get_bone_global_pose(bone).origin


func _throw(way: Vector3, reach: float, enemy: Enemy, i: int) -> void:
	var fx := PowerFx.node()
	var chain := Chain.new()
	chain.bone = _skeleton.find_bone(FROM[i % FROM.size()])
	chain.way = way
	chain.late = randf_range(0.0, 0.05)
	if enemy:
		chain.caught = weakref(enemy)
		chain.end = enemy.global_position + Vector3.UP * CHEST
	else:
		chain.end = _player.global_position + way * reach + Vector3.UP * 0.08
	var start := _place(chain.bone)
	var links: Array[Transform3D] = []
	var customs: Array[Color] = []
	links.resize(ceili((start.distance_to(chain.end) + 1.5) / LINK))
	links.fill(Transform3D.IDENTITY)
	customs.resize(links.size())
	var shape: Array[StringName] = [&"link"]
	chain.links = fx.crowd(shape, PowerFx.CHAIN, links, customs, {"color": SOUL, "reach": 0.0, "fade": 0.0, "link": LINK, "size": LINK_SIZE, "stop": EYE * BARB, "sway": 1.0,
			"seed": randf() * 9.0, "intensity": 1.0, "start": start, "end": chain.end})
	# The shader lays the links where the chain runs, so they must not be culled by where they are kept.
	var holder: Node = chain.links.get_meta(&"node")
	(holder.get_child(0) as GeometryInstance3D).custom_aabb = AABB(start, Vector3.ZERO).expand(chain.end).grow(3.0)
	chain.hook = fx.mesh(FxShapes.shape(&"hook"), PowerFx.CONJURED, start, 2, {"blade_color": Color(0.36, 0.35, 0.34), "spirit_color": SOUL,
			"spirit": 0.3, "metal": 0.4})
	_chains.append(chain)


## Lays a chain for this frame; false once it's gone.
func _lay(chain: Chain) -> bool:
	var since := _time - _burst_at - chain.late
	var hauled := _time - _haul_at if _haul_at >= 0.0 else -1.0
	var holds := chain.caught != null
	var held := chain.caught.get_ref() as Enemy if holds else null
	if held and held.is_alive:
		chain.end = held.global_position + Vector3.UP * CHEST
	# (An enemy may be dead and gone before the chain is: it then hangs where it stood.)
	var flown := clampf(since / _bite, 0.0, 1.0)
	var reach := 1.0 - (1.0 - flown) * (1.0 - flown)
	var fading := 0.0
	if _broken_at >= 0.0:
		fading = (_time - _broken_at) / CRUMBLE
	elif hauled >= 0.0:
		if holds:
			fading = (hauled - HAUL) / CRUMBLE
		else:
			reach = 1.0 - smoothstep(0.0, 1.0, hauled / REEL)
	if fading >= 1.0 or (hauled >= REEL and not holds):
		return false
	var from := chain.end
	if is_instance_valid(_player):
		from = _place(chain.bone) + chain.way * OUT_OF
	var bitten := maxf(1.0 - absf(since - _bite) / 0.12, 0.0)
	var pulled := maxf(1.0 - absf(hauled) / 0.16, 0.0) if hauled >= 0.0 else 0.0
	chain.links.set_shader_parameter("start", from)
	chain.links.set_shader_parameter("end", chain.end)
	chain.links.set_shader_parameter("reach", reach)
	# It whips out in waves, snaps straight as it bites and jerks as he hauls.
	chain.links.set_shader_parameter("sway", 0.5 * (1.0 - flown) + 0.14 * bitten + 0.1 * pulled + (0.35 * (1.0 - reach) if hauled >= 0.0 else 0.0))
	chain.links.set_shader_parameter("intensity", 0.9 + 1.5 * maxf(bitten, pulled))
	chain.links.set_shader_parameter("fade", clampf(fading, 0.0, 1.0))
	chain.hook.set_shader_parameter("dissolve", clampf(fading, 0.0, 1.0))
	if flown >= 1.0 and since - get_process_delta_time() < _bite and not holds:
		_claw(chain)
	var barb := PowerFx.node_of(chain.hook)
	barb.visible = reach > 0.02
	barb.global_position = from.lerp(chain.end, reach)
	var line := chain.end - from
	if line.length_squared() > 0.05:
		barb.basis = Basis.looking_at(line, Vector3.UP, true).rotated(line.normalized(), since * 14.0 * (1.0 - flown)).scaled(Vector3.ONE * BARB)
	return true


## A hook that has found nobody claws into the ground.
func _claw(chain: Chain) -> void:
	var fx := PowerFx.node()
	for i in 5:
		fx.emit_streak(&"sparks", chain.end + Vector3.UP * 0.05, 0.035, 0.25, chain.way * randf_range(1.0, 4.0) + PowerFx.jitter(1.6) + Vector3.UP * randf_range(1.0, 3.5),
				randf_range(0.15, 0.3), SOUL.lerp(Color.WHITE, 0.4))
	fx.debris(chain.end, 2, Vector2(0.04, 0.1), Vector2(0.5, 2.0), Vector2(1.5, 3.0), PowerFx.ROCK, 1.0)
	fx.emit(&"dust", chain.end + Vector3.UP * 0.2, Vector2.ONE * randf_range(0.7, 1.1), chain.way * 1.5 + Vector3.UP * 0.6, 0.6, randf_range(-0.8, 0.8))


func _drop(chain: Chain) -> void:
	(chain.links.get_meta(&"node") as Node).queue_free()
	PowerFx.node_of(chain.hook).queue_free()


static func _furrow(at: Vector3, inward: Vector3, length: float) -> Transform3D:
	var middle := Vector3(at.x, 0.0, at.z) + inward * length * 0.5 + Vector3.UP * PowerFx.GROUND
	return Transform3D(Basis(inward.cross(Vector3.UP), inward, Vector3.UP).scaled_local(Vector3(randf_range(0.8, 1.1), length + 0.5, 1.0)), middle)


## What the chain tears out of an enemy flows along it into the hero, count wisps of it.
func _harvest(enemy: Enemy, count: int) -> void:
	var caught: WeakRef = weakref(enemy)
	var chest := func() -> Vector3: return _chest() if is_instance_valid(_player) else Vector3.INF
	for i in count:
		create_tween().tween_callback(func() -> void:
			var torn := caught.get_ref() as Enemy
			var to: Vector3 = chest.call()
			if not torn or not to.is_finite():
				return
			var from := torn.global_position + Vector3.UP * randf_range(0.8, 1.4) + PowerFx.jitter(0.2)
			PowerFx.node().emit_streak(&"wisps", from, 0.06, 0.6, (to - from) / 0.24, 0.26, SOUL)
		).set_delay(randf_range(0.05, HAUL))
