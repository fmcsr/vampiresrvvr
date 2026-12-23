class_name PiercingArrowFx
extends RefCounted
## Piercing Arrow's look: pale light is drawn in along a spectral bow as its string comes back, running down
## the limbs to the arrow's nock. Loosed, the arrow is a long steel bolt with a shaft of light behind it that
## tears the air: rings of wind burst open where it leaves the bow, dust and grit are sucked along the ground
## under it, and sparks fly out behind everyone it runs through. A line of light hangs where it flew and
## frays away; where the arrow ends it bursts into splinters.

const LIGHT := Color(0.62, 0.92, 0.72)
const GOLD := Color(1.0, 0.88, 0.58)
## The light it leaves in the air: steel and old gold rather than the bow's mint.
const STEEL := Color(0.72, 0.8, 0.68)
const GLINT := Color(1.0, 0.92, 0.72)
const VAPOR := Color(3.0, 2.95, 2.7, 0.8)
const SPLINTER := Color(0.62, 0.58, 0.48)
const BOLT_LOOK := {"blade_color": Color(0.42, 0.43, 0.4), "fitting_color": Color(0.3, 0.25, 0.14), "grip_color": Color(0.3, 0.3, 0.26),
		"spirit_color": Color(0.8, 0.95, 0.7), "spirit": 1.5, "flush": 0.5, "metal": 0.7}
## The bow as it's held: how high and far ahead of the hero its grip is (m), and half its height.
const GRIP := Vector2(1.35, 0.45)
const LIMB := 0.85
## How big the arrow is drawn (the kit's is 1 m long).
const BOLT_SCALE := 1.8
## How long the line of light hangs after the arrow is gone (s).
const LINGER := 0.5


## The bow is drawn for seconds by player: light runs down its limbs to the nock and swells.
static func draw(player: Player, seconds: float) -> void:
	var fx := PowerFx.node()
	var lamp := fx.light(player.global_position + Vector3.UP * GRIP.x, LIGHT, 0.0, 5.0)
	fx.over(seconds, func(progress: float) -> void:
		if not is_instance_valid(player):
			return
		var aim := player.aim_direction()
		var grip := player.global_position + aim * GRIP.y + Vector3.UP * GRIP.x
		var nock := grip - aim * lerpf(0.1, 0.62, progress)
		lamp.global_position = grip
		lamp.light_energy = 1.6 * progress * progress
		for side: float in [-1.0, 1.0]:
			# Down each limb from a random height to the nock, faster as the string comes back.
			var t := randf_range(0.35, 1.0)
			var from := grip + Vector3.UP * LIMB * t * side - aim * 0.3 * t * t
			var life := lerpf(0.2, 0.1, progress)
			fx.emit_streak(&"wisps", from, 0.035, 0.2, (nock - from) / life, life, LIGHT.lerp(GOLD, randf() * 0.7))
		if randf() < 0.7:
			var out := Vector3(randfn(0.0, 1.0), randfn(0.0, 0.6), randfn(0.0, 1.0)).normalized() * randf_range(0.7, 1.4)
			fx.emit(&"motes", nock + out, Vector2.ONE * randf_range(0.05, 0.1), -out / 0.28, 0.26, 0.0, LIGHT.lerp(GOLD, randf()))
		if randf() < 0.35:
			var out := PowerFx.jitter(1.0).normalized() * randf_range(0.9, 1.6)
			fx.emit(&"dust", player.global_position + out + Vector3.UP * 0.2, Vector2.ONE * randf_range(0.5, 0.8), -out * 2.0, 0.45,
					randf_range(-1.0, 1.0))
	, lamp.queue_free)


## The string is let go: a flash at from, once however many arrows fly.
static func loose(from: Vector3, direction: Vector3) -> void:
	PowerFx.node().flare(from + direction.normalized() * 0.6, GOLD, 1.9, 5.0, 0.2)


## The arrow flies from from along direction for length m in seconds, width m wide.
static func fly(from: Vector3, direction: Vector3, length: float, seconds: float, width: float) -> void:
	var fx := PowerFx.node()
	var way := direction.normalized()
	# Rings of wind, each a little farther and wider, where it breaks out of the bow.
	_ring(fx, from + way * 0.6, way, 0.9, 0.24)
	fx.create_tween().tween_callback(_ring.bind(fx, from + way * 2.0, way, 1.35, 0.32)).set_delay(0.03)
	fx.create_tween().tween_callback(_ring.bind(fx, from + way * 4.4, way, 0.95, 0.36)).set_delay(0.08)
	fx.spray(&"wisps", from, 10, Vector2(1.5, 4.0), Vector2(-0.5, 1.5), 0.035, 0.35, Vector2(0.15, 0.3), LIGHT)
	var bolt := fx.mesh(FxShapes.shape(&"bolt"), PowerFx.CONJURED, from, 1, BOLT_LOOK)
	var arrow := PowerFx.node_of(bolt)
	arrow.basis = Basis.looking_at(way, Vector3.UP if absf(way.y) < 0.95 else Vector3.RIGHT, true).scaled(Vector3.ONE * BOLT_SCALE)
	var lamp := fx.light(from, LIGHT, 1.3, 5.0)
	# A thin line of light, and the torn air around it.
	var shaft := fx.wake(from, from + way * 0.1, 0.26, 6, {"color": STEEL, "core_color": GLINT, "intensity": 0.8, "core": 0.16, "torn": 0.9,
			"rush": 26.0, "room": 4.0, "curl": 0.0, "tail": 0.0, "fade": 0.0})
	var wash := fx.wake(from, from + way * 0.1, maxf(width, 0.6), 5, {"color": Color(0.4, 0.47, 0.42), "core_color": STEEL, "intensity": 0.22,
			"core": 0.01, "torn": 1.0, "rush": 18.0, "body": 0.4, "body_color": Color(0.07, 0.075, 0.065), "room": 2.0, "curl": 0.2,
			"tail": 0.0, "fade": 0.0})
	var coil := {"turn": randf() * TAU, "at": 0.0}
	fx.over(seconds, func(progress: float) -> void:
		var point := from + way * length * progress
		arrow.global_position = point
		lamp.global_position = point
		# The light stops a little short of the arrow's head.
		var tail_end := point - way * minf(0.95 * BOLT_SCALE, length * progress)
		fx.stretch(shaft, from, tail_end)
		fx.stretch(wash, from, tail_end)
		# What it left behind it first is already fraying.
		var frayed := 0.42 * smoothstep(0.25, 1.0, progress)
		shaft.set_shader_parameter("tail", frayed)
		shaft.set_shader_parameter("curl", 1.6 * progress * progress)
		wash.set_shader_parameter("tail", frayed * 0.6)
		_suck(fx, point, way)
		# The air it screws through: streaks winding round its path.
		var flown := length * progress
		while coil["at"] < flown:
			coil["turn"] += 1.05
			coil["at"] += 0.3
			var side := way.cross(Vector3.UP).normalized()
			var spoke := side * cos(coil["turn"]) + side.cross(way) * sin(coil["turn"])
			fx.emit_streak(&"wisps", from + way * coil["at"] + spoke * 0.3, 0.035, 0.55, way * 5.0 + spoke * 1.4 + way.cross(spoke) * 4.0,
					randf_range(0.2, 0.36), STEEL.lerp(GOLD, 0.3))
	, func() -> void:
		arrow.queue_free()
		lamp.queue_free()
		for ribbon: ShaderMaterial in [shaft, wash]:
			fx.fade(ribbon, "tail", 1.0, LINGER)
			fx.fade(ribbon, "fade", 1.0, LINGER * 0.6, LINGER * 0.4)
			fx.fade(ribbon, "curl", 3.0, LINGER)
		fx.free_later(LINGER + 0.02, [shaft, wash]))


## What the arrow's passing at point drags along the ground: dust rolls in behind it, grit is flung after it.
static func _suck(fx: PowerFx, point: Vector3, way: Vector3) -> void:
	var ground := Vector3(point.x, 0.0, point.z)
	var side := way.cross(Vector3.UP).normalized()
	for i in 4:
		var off := side * (1.0 if i % 2 == 0 else -1.0) * randf_range(0.2, 1.1) + way * randf_range(-0.6, 0.6)
		fx.emit(&"dust", ground + off + Vector3.UP * 0.3, Vector2.ONE * randf_range(0.9, 1.5), way * randf_range(2.0, 6.0) - off * 0.8
				+ Vector3.UP * randf_range(0.3, 0.9), randf_range(0.8, 1.3), randf_range(-1.0, 1.0), PowerFx.PALE)
	for i in 2:
		fx.debris(ground + side * randf_range(-0.7, 0.7), 1, Vector2(0.04, 0.1), Vector2(0.0, 0.5), Vector2(1.0, 2.5), PowerFx.ROCK, 0.8)


## An enemy is run through at `at` (chest height) by an arrow flying along direction.
static func pierce(at: Vector3, direction: Vector3) -> void:
	var fx := PowerFx.node()
	var way := direction.normalized()
	for i in 10:
		fx.emit_streak(&"sparks", at, 0.045, 0.4, way * randf_range(5.0, 13.0) + PowerFx.jitter(2.0) + Vector3.UP * randf_range(-1.0, 3.5),
				randf_range(0.18, 0.38), GOLD)
	for i in 4:
		fx.emit(&"motes", at + PowerFx.jitter(0.2), Vector2.ONE * randf_range(0.06, 0.12), way * randf_range(1.0, 3.0) + Vector3.UP * 0.5,
				randf_range(0.3, 0.6), 0.0, LIGHT)
	var out := fx.wake(at - way * 0.3, at + way * 1.9, 0.55, 6, {"color": LIGHT, "core_color": GOLD, "intensity": 0.9, "core": 0.2,
			"torn": 0.6, "rush": 20.0, "taper": 1.0, "tail": 0.0, "fade": 0.0})
	fx.fade(out, "tail", 1.0, 0.24)
	fx.fade(out, "fade", 1.0, 0.12, 0.12)
	fx.free_later(0.26, [out])
	fx.flare(at, GOLD, 1.0, 3.2, 0.16)


## The arrow ends at `at`, in a wall or spent: it bursts into splinters and light.
static func strike(at: Vector3, direction: Vector3) -> void:
	var fx := PowerFx.node()
	var way := direction.normalized()
	_ring(fx, at - way * 0.2, way, 0.9, 0.24)
	fx.flare(at - way * 0.4, GOLD, 2.0, 5.0, 0.35)
	for i in 14:
		fx.emit_streak(&"sparks", at, 0.045, 0.35, -way * randf_range(0.5, 5.0) + PowerFx.jitter(5.0) + Vector3.UP * randf_range(0.5, 5.5),
				randf_range(0.25, 0.5), GOLD)
	for i in 7:
		fx.emit(&"chips", at, Vector2.ONE * randf_range(0.12, 0.3), -way * randf_range(0.5, 3.5) + PowerFx.jitter(2.5)
				+ Vector3.UP * randf_range(1.0, 3.5), randf_range(1.0, 1.6), randf_range(-14.0, 14.0), SPLINTER)
	for i in 8:
		fx.emit(&"motes", at + PowerFx.jitter(0.3), Vector2.ONE * randf_range(0.06, 0.12), PowerFx.jitter(1.2) + Vector3.UP * randf_range(0.3, 1.5),
				randf_range(0.6, 1.1), 0.0, LIGHT.lerp(GOLD, randf()))
	for i in 3:
		fx.emit(&"dust", Vector3(at.x, 0.3, at.z) + PowerFx.jitter(0.5), Vector2.ONE * randf_range(0.8, 1.3), PowerFx.jitter(1.5) + Vector3.UP * 0.4,
				randf_range(0.6, 1.0), randf_range(-0.8, 0.8))


## A ring of wind opening to radius m about an axis along way, over seconds: the air bent, and a ring of vapor.
static func _ring(fx: PowerFx, at: Vector3, way: Vector3, radius: float, seconds: float) -> void:
	var ring := fx.mesh(Fx.flat_mesh(0.0, radius + 0.5, PI, 40), PowerFx.SHOCK, at, 0, {"radius": 0.1, "width": 0.4, "strength": 0.05,
			"amount": 1.0, "color": STEEL, "brightness": 0.35, "ragged": 0.1})
	var up := way.normalized()
	var side := up.cross(Vector3.UP if absf(up.y) < 0.95 else Vector3.RIGHT).normalized()
	PowerFx.node_of(ring).global_basis = Basis(side, up, side.cross(up))
	var tween := fx.create_tween().set_parallel()
	tween.tween_property(ring, "shader_parameter/radius", radius, seconds).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
	tween.tween_property(ring, "shader_parameter/amount", 0.0, seconds).set_ease(Tween.EASE_IN)
	tween.chain().tween_callback(PowerFx.node_of(ring).queue_free)
	for i in 14:
		var spoke := side.rotated(up, (i + randf_range(-0.3, 0.3)) * TAU / 14.0)
		fx.emit(&"dust", at + spoke * radius * 0.3, Vector2.ONE * radius * randf_range(0.3, 0.45), spoke * radius * 3.2 + way * 1.2,
				seconds * randf_range(1.5, 2.2), randf_range(-2.0, 2.0), VAPOR)
