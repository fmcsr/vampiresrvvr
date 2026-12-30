class_name MeteorRainFx
extends RefCounted
## Meteor Rain's look: the weapon the hero holds up catches fire, embers wheel up round him to keep him from harm, the sky
## over him reddens, and small burning rocks come down out of it, all on the same slant,
## each with a tail of flame, soot and embers behind it. Where one strikes, fire and coals burst up and the
## ground breaks: a little crater with fissures that glow, cool down and stay a while as black cracks before the
## mud closes over them. The bigger ones heave up slabs of earth as well.

const FIRE := Color(1.0, 0.47, 0.16)
const MAGMA := PowerFx.MAGMA
const COAL := Color(0.2, 0.14, 0.11, 0.2)
## Tints the flames, so that many at once don't burn out to white.
const SMOLDER := Color(0.62, 0.52, 0.46)
const WAVE := Color(1.0, 0.72, 0.45)
const METEOR := preload("res://shaders/fx/meteor.gdshader")
const COMET := preload("res://shaders/fx/comet.gdshader")
const ROCKS: Array[StringName] = [&"rock_a", &"rock_b", &"rock_c"]
const BLADE := preload("res://shaders/fx/ember_blade.gdshader")
## How long his arm takes to go up (s): the fire catches then.
const RAISED := 0.26
## The embers that wheel round him: how far out (m), how many arms of them, how fast (radians/s) and how high they get (m).
const WHEEL := 1.05
const WHEEL_ARMS := 3
const WHEEL_SPEED := 5.5
const WHEEL_TOP := 2.3
## How long a meteor falls (s), where from (the way up to it), and from how far (m).
const FALL_TIME := 0.42
const SLANT := Vector3(0.52, 1.0, -0.4)
const FROM := 14.0
## How long the flames behind it get, 0.4 m of rock (m).
const TAIL_LENGTH := 3.6
## How long the seams in the ground take to cool, the cracks stay after that and take to close (s).
const COOLING := 1.5
const STAYING := 3.1
const CLOSING := 1.1


## player's weapon burns and the sky glows over him for as long as it rains (s).
static func begin(player: Player, seconds: float) -> void:
	var fx := PowerFx.node()
	var glow := fx.light(player.global_position + Vector3.UP * 7.0, FIRE, 0.0, 17.0)
	glow.omni_attenuation = 0.7
	var whole := seconds + FALL_TIME
	fx.over(whole, func(progress: float) -> void:
		if is_instance_valid(player):
			glow.global_position = player.get_global_transform_interpolated().origin + SLANT.normalized() * 8.0
		var now := progress * whole
		var on := smoothstep(0.0, 0.5, now) * (1.0 - smoothstep(whole - 0.6, whole, now))
		glow.light_energy = on * (1.5 + 0.35 * sin(now * 13.0) * sin(now * 7.3))
	, glow.queue_free)
	_burn(fx, player, whole)


## The weapon player holds up burns for seconds, and embers wheel up round him.
static func _burn(fx: PowerFx, player: Player, seconds: float) -> void:
	var heat := ShaderMaterial.new()
	heat.shader = BLADE
	heat.set_shader_parameter("noise", PowerFx.noise_texture())
	heat.set_shader_parameter("heat", 0.0)
	player.cover_weapon(heat)
	var lamp := fx.light(player.weapon_tip(), FIRE, 0.0, 7.0)
	var state := {"caught": false, "embers": 0.0, "flames": 0.0}
	fx.over(seconds, func(progress: float) -> void:
		if not is_instance_valid(player):
			return
		var now := progress * seconds
		var on := smoothstep(RAISED * 0.4, RAISED, now) * (1.0 - smoothstep(seconds - 0.4, seconds, now))
		var tip := player.weapon_tip()
		var delta := fx.get_process_delta_time()
		heat.set_shader_parameter("heat", on)
		lamp.global_position = tip
		lamp.light_energy = on * (3.0 + 0.6 * sin(now * 17.0) * sin(now * 9.1))
		if not state["caught"] and now >= RAISED:
			state["caught"] = true
			_catch(fx, tip)
		state["flames"] += 34.0 * delta * on
		while state["flames"] >= 1.0:
			state["flames"] -= 1.0
			fx.emit(&"fire", tip + Vector3.DOWN * randf_range(0.0, 0.55) + PowerFx.jitter(0.05), Vector2.ONE * randf_range(0.3, 0.55), Vector3.UP * randf_range(1.2, 2.6),
					randf_range(0.25, 0.42), randf_range(-1.2, 1.2), SMOLDER)
		state["embers"] += 60.0 * delta * on
		while state["embers"] >= 1.0:
			state["embers"] -= 1.0
			var height := randf()
			var angle := now * WHEEL_SPEED + TAU * (randi() % WHEEL_ARMS) / WHEEL_ARMS + height * 2.6
			var out := Vector3.RIGHT.rotated(Vector3.UP, -angle)
			var along := Vector3.UP.cross(out) * -WHEEL * WHEEL_SPEED
			fx.emit_streak(&"embers", player.global_position + out * WHEEL * randf_range(0.92, 1.08) + Vector3.UP * (0.1 + height * WHEEL_TOP), 0.045, 0.3,
					along * 0.75 + Vector3.UP * randf_range(1.0, 1.8) - out * 0.6, randf_range(0.25, 0.45), FIRE)
	, func() -> void:
		lamp.queue_free()
		if is_instance_valid(player):
			player.bare_weapon(heat))


## Fire catches at the point of the weapon and shoots up into the sky.
static func _catch(fx: PowerFx, tip: Vector3) -> void:
	fx.emit(&"flash", tip, Vector2.ONE * 2.2, Vector3.ZERO, 0.16, 0.0, FIRE)
	fx.spray(&"embers", tip, 16, Vector2(0.5, 3.0), Vector2(3.0, 9.0), 0.05, 0.4, Vector2(0.4, 0.9), FIRE)
	for i in 5:
		fx.emit(&"fire", tip + Vector3.UP * 0.35 * i, Vector2.ONE * (0.95 - 0.12 * i), Vector3.UP * (4.0 + 2.5 * i), randf_range(0.25, 0.4), randf_range(-1.5, 1.5), SMOLDER)


## A meteor size m across falls on `at` and breaks the ground there out to radius m.
static func fall(at: Vector3, size: float, radius: float) -> void:
	var fx := PowerFx.node()
	var up := (SLANT + PowerFx.jitter(0.09)).normalized()
	var body := fx.mesh(FxShapes.shape(ROCKS.pick_random()), METEOR, at + up * FROM, 2, {"way": -up})
	var rock := PowerFx.node_of(body)
	var turn := Basis(PowerFx.jitter(1.0).normalized(), randf() * TAU)
	var axis := (PowerFx.jitter(1.0) + Vector3(0.0, 0.01, 0.0)).normalized()
	var long := TAIL_LENGTH * (0.6 + size)
	var tail := fx.mesh(FxShapes.shape(&"strip"), COMET, Vector3.ZERO, 5, {"wide": size * 0.8, "reach": long, "seed": randf()})
	var lamp := fx.light(at + up * FROM, FIRE, 2.4, 6.5)
	fx.over(FALL_TIME, func(progress: float) -> void:
		var here := at + up * FROM * (1.0 - progress)
		rock.global_transform = Transform3D((Basis(axis, progress * 7.0) * turn).scaled(Vector3.ONE * size), here)
		lamp.global_position = here + Vector3.UP * 0.3
		fx.stretch(tail, here + up * minf(long, FROM * progress + 0.1), here)
		for i in 2:
			fx.emit(&"fire", here + up * randf_range(0.0, 0.9) + PowerFx.jitter(size * 0.3), Vector2.ONE * size * randf_range(1.5, 2.5), up * randf_range(3.0, 7.0),
					randf_range(0.18, 0.34), randf_range(-1.5, 1.5), SMOLDER)
		if randf() < 0.5:
			fx.emit(&"soot", here + up * randf_range(0.8, 1.6), Vector2.ONE * size * randf_range(1.6, 2.6), up * 1.5, randf_range(0.5, 0.9), randf_range(-0.8, 0.8))
		fx.emit_streak(&"embers", here + up * 0.5, 0.035, 0.2, up * randf_range(1.0, 5.0) + PowerFx.jitter(1.8), randf_range(0.35, 0.8))
	, func() -> void:
		rock.queue_free()
		lamp.queue_free()
		fx.fade(tail, "fade", 1.0, 0.14)
		fx.free_later(0.16, [tail])
		_strike(fx, at, size, radius))


## It strikes.
static func _strike(fx: PowerFx, at: Vector3, size: float, radius: float) -> void:
	var broken := fx.ground(PowerFx.CRACKS, at, Vector3.FORWARD, radius * 1.45, PI, 0, {"front": 0.0, "crater": size * 0.95, "heat": 1.0, "fade": 0.0,
			"seed": randf() * 9.0, "glow_color": MAGMA, "crack_count": 7.0, "gape": 0.8 + size * 0.4})
	fx.fade(broken, "front", radius * 1.25, 0.09)
	fx.fade(broken, "heat", 0.0, COOLING, 0.2)
	fx.fade(broken, "fade", 1.0, CLOSING, STAYING)
	fx.free_later(STAYING + CLOSING + 0.05, [broken])
	if size > 0.6 or randf() < 0.3:
		var slabs := fx.upheaval(at, size * 0.6, radius * 0.75, 5, Vector2(0.55, 0.95) * size, Vector2(0.4, 1.0), STAYING - 1.0, 1.0)
		fx.fade(slabs, "heat", 0.0, COOLING, 0.15)
	fx.flare(at + Vector3.UP * 0.7, FIRE, 5.0 * size + 2.0, 6.0, 0.45, true)
	fx.emit(&"flash", at + Vector3.UP * 0.4, Vector2.ONE * size * 5.0, Vector3.ZERO, 0.1, 0.0, Color(1.0, 0.75, 0.42, 0.7))
	fx.shockwave(at, radius * 1.15, 0.24, WAVE, 0.018, 0.5, 0.15)
	for i in 2:
		fx.emit(&"fireball", at + PowerFx.jitter(size * 0.5) + Vector3.UP * randf_range(0.3, 0.7), Vector2.ONE * size * randf_range(2.4, 3.4),
				Vector3.UP * randf_range(1.0, 2.4) + PowerFx.jitter(1.2), randf_range(0.28, 0.42), randf_range(-3.0, 3.0), SMOLDER)
	fx.puff_ring(&"dust", at, size * 0.6, 7, Vector2(0.8, 1.3), 3.8, Vector2(0.5, 0.9))
	fx.emit(&"soot", at + Vector3.UP * 0.6, Vector2.ONE * size * 3.4, Vector3.UP * 0.9, randf_range(0.8, 1.2), randf_range(-0.5, 0.5))
	fx.debris(at, 7, Vector2(0.06, 0.24) * (0.6 + size), Vector2(1.5, 5.0), Vector2(2.5, 6.0), PowerFx.ROCK, 1.5)
	fx.debris(at, 5, Vector2(0.05, 0.13), Vector2(1.5, 5.0), Vector2(3.0, 6.5), COAL, 1.5)
	fx.spray(&"embers", at + Vector3.UP * 0.3, 8, Vector2(0.8, 3.5), Vector2(1.5, 4.5), 0.035, 0.17, Vector2(0.6, 1.3))
	# What's left of it burns down in the crater.
	var spent := {"next": 0.0}
	fx.over(1.0, func(progress: float) -> void:
		spent["next"] -= fx.get_process_delta_time()
		if spent["next"] < 0.0:
			spent["next"] = 0.13 + 0.2 * progress
			fx.emit(&"fire", at + PowerFx.jitter(size * 0.35) + Vector3.UP * 0.25, Vector2.ONE * size * lerpf(1.7, 0.8, progress), Vector3.UP * 0.8,
					randf_range(0.35, 0.55), randf_range(-0.8, 0.8), SMOLDER))
