class_name PiercingArrowFx
extends RefCounted
## Piercing Arrow's look: a gilded arrow, the gold leaf worn off its dark shaft in places. While it's on the
## string BowSight shows where it will fly. Loosed, it draws a hard line of white gold through the air, and two
## ribbons of light wound about its way open behind it and fray; it sheds flakes of gold leaf that flutter down along its whole
## path, flashing as they turn, and its light runs over the ground below. It goes through an enemy in a fan of
## sparks, and where it ends it bursts into a cloud of leaf.

const GOLD := Color(1.0, 0.68, 0.25)
const PALE := Color(1.0, 0.92, 0.7)
## Old gold: the light that lies on the ground, and the air it tears.
const BRONZE := Color(0.62, 0.36, 0.1)
const SPLINTER := Color(0.5, 0.33, 0.13)
const BOLT_LOOK := {"blade_color": Color(1.0, 0.74, 0.32), "fitting_color": Color(0.85, 0.56, 0.2), "grip_color": Color(0.9, 0.82, 0.62),
		"spirit_color": Color(1.0, 0.78, 0.38), "spirit": 1.3, "flush": 0.55, "metal": 0.9, "rough": 0.3}
## How big the arrow is drawn (the kit's is 1 m long).
const BOLT_SCALE := 1.8
## How long the line of light hangs after the arrow is gone (s).
const LINGER := 0.42


## player draws the bow for an arrow that hits half_width (m) to both sides of its way.
static func draw(player: Player, half_width: float) -> BowSight:
	var sight := BowSight.new()
	PowerFx.node().add_child(sight)
	sight.setup(player, half_width)
	return sight


## The string is let go: a flash at from, once however many arrows fly.
static func loose(from: Vector3, direction: Vector3, charge: float) -> void:
	var fx := PowerFx.node()
	var way := direction.normalized()
	fx.flare(from + way * 0.6, GOLD, lerpf(2.2, 4.2, charge), 6.0, 0.24)
	fx.emit(&"glint", from + way * 0.7, Vector2.ONE * lerpf(1.6, 2.8, charge), Vector3.ZERO, 0.16, 0.0, PALE)
	fx.puff_ring(&"dust", Game.on_ground(from), 0.4, 6 + int(4.0 * charge), Vector2(0.6, 1.0), 2.2, Vector2(0.4, 0.7), PowerFx.PALE)


## The arrow flies from from along direction for length m at speed m/s, loosed with so much strength (0..1).
static func fly(from: Vector3, direction: Vector3, length: float, speed: float, charge: float) -> void:
	var fx := PowerFx.node()
	var way := direction.normalized()
	var big := lerpf(1.0, 1.4, charge)
	# Rings of wind, each a little farther and wider, where it breaks out of the bow.
	fx.wind_ring(from + way * 0.6, way, 0.8 * big, 0.24, GOLD)
	fx.create_tween().tween_callback(fx.wind_ring.bind(from + way * 2.2, way, 1.2 * big, 0.32, GOLD)).set_delay(0.03)
	var bolt := fx.mesh(FxShapes.shape(&"bolt"), PowerFx.CONJURED, from, 1, BOLT_LOOK)
	var arrow := PowerFx.node_of(bolt)
	arrow.basis = Basis.looking_at(way, Vector3.UP if absf(way.y) < 0.95 else Vector3.RIGHT, true).scaled(Vector3.ONE * BOLT_SCALE)
	var lamp := fx.light(from, GOLD, 2.0 * big, 6.0)
	fx.coil(from + way * 0.5, way, maxf(length - 0.5, 0.1), speed, {"width": 0.1 * big, "radius": Vector2(0.09, 0.42 * big), "color": GOLD,
			"core_color": PALE, "intensity": 1.15 * big})
	# A thin line of light, the torn air about it, and its light on the ground.
	var shaft := fx.wake(from, from + way * 0.1, 0.24 * big, 6, {"color": GOLD, "core_color": PALE, "intensity": 1.0, "core": 0.2, "torn": 0.75,
			"rush": 26.0, "room": 3.0, "curl": 0.0, "tail": 0.0, "fade": 0.0})
	var wash := fx.wake(from, from + way * 0.1, 0.55, 5, {"color": BRONZE, "core_color": GOLD, "intensity": 0.24, "core": 0.01, "torn": 1.0,
			"rush": 18.0, "body": 0.3, "body_color": Color(0.09, 0.07, 0.045), "room": 2.0, "curl": 0.2, "tail": 0.0, "fade": 0.0})
	var floor_from := Game.on_ground(from) + Vector3.UP * (PowerFx.GROUND + 0.03)
	var glow := fx.wake(floor_from, floor_from + way * 0.1, 1.7 * big, 1, {"color": BRONZE, "core_color": BRONZE, "intensity": 0.3, "core": 0.0005, "torn": 0.25,
			"rush": 4.0, "flat_on_ground": 1.0, "tail": 0.0, "fade": 0.0})
	var shed := {"at": 0.0}
	fx.over(length / speed, func(progress: float) -> void:
		var flown := length * progress
		var point := from + way * flown
		arrow.global_position = point
		lamp.global_position = point
		# The light stops a little short of the arrow's head.
		var tail_end := point - way * minf(0.95 * BOLT_SCALE, flown)
		fx.stretch(shaft, from, tail_end)
		fx.stretch(wash, from, tail_end)
		fx.stretch(glow, floor_from, floor_from + way * maxf(flown, 0.1))
		# What it left behind it first is already fraying.
		var frayed := 0.42 * smoothstep(0.25, 1.0, progress)
		shaft.set_shader_parameter("tail", frayed)
		shaft.set_shader_parameter("curl", 0.9 * progress * progress)
		wash.set_shader_parameter("tail", frayed * 0.6)
		_drag(fx, point, way)
		while shed["at"] < flown:
			shed["at"] += randf_range(0.14, 0.32) / big
			var out := PowerFx.jitter(1.0)
			fx.emit(&"leaf", from + way * float(shed["at"]) + out * 0.2, Vector2.ONE * randf_range(0.08, 0.2), way * randf_range(0.5, 5.0) + out * 1.5
					+ Vector3.UP * randf_range(0.2, 1.4), randf_range(0.9, 1.9), randf_range(3.0, 11.0))
	, func() -> void:
		arrow.queue_free()
		lamp.queue_free()
		for ribbon: ShaderMaterial in [shaft, wash, glow]:
			fx.fade(ribbon, "tail", 1.0, LINGER)
			fx.fade(ribbon, "fade", 1.0, LINGER * 0.6, LINGER * 0.4)
			fx.fade(ribbon, "curl", 1.6, LINGER)
		fx.free_later(LINGER + 0.02, [shaft, wash, glow]))


## What the arrow's passing at point drags along the ground: dust rolls in behind it, grit is flung after it.
static func _drag(fx: PowerFx, point: Vector3, way: Vector3) -> void:
	var ground := Game.on_ground(point)
	var side := way.cross(Vector3.UP).normalized()
	for i in 3:
		var off := side * (1.0 if i % 2 == 0 else -1.0) * randf_range(0.2, 1.1) + way * randf_range(-0.6, 0.6)
		fx.emit(&"dust", ground + off + Vector3.UP * 0.3, Vector2.ONE * randf_range(0.8, 1.3), way * randf_range(2.0, 6.0) - off * 0.8
				+ Vector3.UP * randf_range(0.3, 0.9), randf_range(0.7, 1.1), randf_range(-1.0, 1.0), PowerFx.PALE)
	fx.debris(ground + side * randf_range(-0.7, 0.7), 1, Vector2(0.04, 0.1), Vector2(0.0, 0.5), Vector2(1.0, 2.5), PowerFx.ROCK, 0.8)


## An enemy is run through at `at` (chest height) by an arrow flying along direction.
static func pierce(at: Vector3, direction: Vector3) -> void:
	var fx := PowerFx.node()
	var way := direction.normalized()
	for i in 10:
		fx.emit_streak(&"sparks", at, 0.045, 0.42, way * randf_range(5.0, 13.0) + PowerFx.jitter(2.0) + Vector3.UP * randf_range(-1.0, 3.5),
				randf_range(0.18, 0.38), GOLD.lerp(PALE, randf()))
	for i in 6:
		fx.emit(&"leaf", at + PowerFx.jitter(0.2), Vector2.ONE * randf_range(0.07, 0.15), way * randf_range(1.5, 6.0) + PowerFx.jitter(1.2) + Vector3.UP * randf_range(0.5, 2.5),
				randf_range(0.8, 1.6), randf_range(5.0, 13.0))
	fx.emit(&"glint", at, Vector2.ONE * 1.8, Vector3.ZERO, 0.15, 0.0, PALE)
	var out := fx.wake(at - way * 0.3, at + way * 1.9, 0.55, 6, {"color": GOLD, "core_color": PALE, "intensity": 0.9, "core": 0.2,
			"torn": 0.6, "rush": 20.0, "taper": 1.0, "tail": 0.0, "fade": 0.0})
	fx.fade(out, "tail", 1.0, 0.24)
	fx.fade(out, "fade", 1.0, 0.12, 0.12)
	fx.free_later(0.26, [out])
	fx.flare(at, GOLD, 1.3, 3.2, 0.16)


## The arrow ends at `at`, in a wall or spent: it bursts into splinters and gold leaf.
static func strike(at: Vector3, direction: Vector3) -> void:
	var fx := PowerFx.node()
	var way := direction.normalized()
	fx.wind_ring(at - way * 0.2, way, 0.9, 0.24, GOLD)
	fx.flare(at - way * 0.4, GOLD, 2.8, 6.0, 0.4)
	fx.emit(&"glint", at, Vector2.ONE * 2.6, Vector3.ZERO, 0.2, 0.0, PALE)
	for i in 14:
		fx.emit_streak(&"sparks", at, 0.045, 0.35, -way * randf_range(0.5, 5.0) + PowerFx.jitter(5.0) + Vector3.UP * randf_range(0.5, 5.5),
				randf_range(0.25, 0.5), GOLD.lerp(PALE, randf()))
	for i in 5:
		fx.emit(&"chips", at, Vector2.ONE * randf_range(0.12, 0.26), -way * randf_range(0.5, 3.5) + PowerFx.jitter(2.5)
				+ Vector3.UP * randf_range(1.0, 3.5), randf_range(1.0, 1.6), randf_range(-14.0, 14.0), SPLINTER)
	for i in 26:
		fx.emit(&"leaf", at + PowerFx.jitter(0.25), Vector2.ONE * randf_range(0.09, 0.22), PowerFx.jitter(3.6) - way * randf_range(0.0, 2.0) + Vector3.UP * randf_range(0.6, 3.6),
				randf_range(1.0, 2.2), randf_range(4.0, 13.0))
	for i in 3:
		fx.emit(&"dust", Game.on_ground(at) + Vector3.UP * 0.3 + PowerFx.jitter(0.5), Vector2.ONE * randf_range(0.8, 1.3), PowerFx.jitter(1.5) + Vector3.UP * 0.4,
				randf_range(0.6, 1.0), randf_range(-0.8, 0.8))


## Splinters: where the arrow stops it bursts, and its pieces fly out over the ground to radius m.
static func splinter(at: Vector3, radius: float) -> void:
	var fx := PowerFx.node()
	var middle := at + Vector3.UP * 0.8
	fx.shockwave(at, radius, 0.26, GOLD, 0.03, 0.7, 0.3)
	fx.puff_ring(&"dust", at, radius * 0.4, 12, Vector2(0.8, 1.4), radius * 1.8, Vector2(0.4, 0.8), PowerFx.PALE)
	for i in 26:
		var out := Vector3.RIGHT.rotated(Vector3.UP, (i + randf()) * TAU / 26.0)
		fx.emit_streak(&"sparks", middle, 0.055, 0.7, out * radius * randf_range(3.0, 5.0) + Vector3.UP * randf_range(-1.5, 2.0), randf_range(0.18, 0.3), GOLD.lerp(PALE, randf()))
	fx.debris(middle, 14, Vector2(0.08, 0.2), Vector2(radius * 1.2, radius * 2.6), Vector2(1.0, 3.5), SPLINTER, 1.3, &"chips")
	fx.flare(middle, GOLD, 4.0, radius * 2.2, 0.35)
