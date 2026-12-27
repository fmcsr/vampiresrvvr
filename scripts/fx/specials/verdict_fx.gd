class_name VerdictFx
extends RefCounted
## Verdict's look: pale light is drawn out of the air into the raised sword and runs up its blade; it glints as he
## turns it over. Where he drives it in, a ring of light needles runs out over the ground, dust and motes with
## it, and the point leaves a small star of cracks that glimmers for a while.

const LIGHT := Color(0.5, 0.7, 1.0)
const CORE := Color(1.0, 0.97, 0.9)
## The light in the air (its streaks glow, so it's deeper than what shows).
const AIR := Color(0.2, 0.36, 0.9)
const EMBERS := preload("res://shaders/fx/ember_blade.gdshader")
## How long the light takes to leave the blade (s).
const COOLING := 0.35
## How long the cracks stay (s), and how far they run (m).
const SETTLED := 1.8
const CRACKED := 1.55


## The light gathers on the sword while the move is under way, until it falls in seconds.
static func gather(player: Player, seconds: float) -> void:
	var fx := PowerFx.node()
	var lamp := fx.light(player.weapon_tip(), LIGHT, 0.0, 6.0)
	var glow := ShaderMaterial.new()
	glow.shader = EMBERS
	glow.set_shader_parameter("noise", PowerFx.noise_texture())
	glow.set_shader_parameter("hot_color", CORE)
	glow.set_shader_parameter("cold_color", LIGHT)
	glow.set_shader_parameter("reach", 1.0)
	# (A sword alight with War Cry keeps its fire.)
	var lit := not player.weapon_burns
	if lit:
		player.cover_weapon(glow)
	fx.over(seconds, func(progress: float) -> void:
		if not is_instance_valid(player) or not player.is_in_move():
			lamp.light_energy = 0.0
			glow.set_shader_parameter("heat", 0.0)
			return
		var tip := player.weapon_tip()
		var hand := player.weapons()[0].global_position
		var near := smoothstep(0.1, 0.75, progress)
		lamp.global_position = tip
		lamp.light_energy = 2.6 * near
		glow.set_shader_parameter("heat", near)
		if progress < 0.8:
			for i in 2:
				var to := hand.lerp(tip, randf_range(0.3, 1.0))
				var from := Vector3(randfn(0.0, 1.0), randfn(0.5, 0.7), randfn(0.0, 1.0)).normalized() * randf_range(0.5, 1.1)
				fx.emit_streak(&"wisps", to + from, 0.035, 0.42, -from / 0.24, 0.22, AIR)
			fx.emit(&"motes", hand.lerp(tip, randf_range(0.3, 1.05)) + PowerFx.jitter(0.12), Vector2.ONE * randf_range(0.07, 0.14),
					Vector3.UP * randf_range(0.2, 0.9), randf_range(0.25, 0.5), 0.0, AIR)
	, func() -> void:
		lamp.queue_free()
		fx.fade(glow, "heat", 0.0, COOLING)
		if lit:
			var tween := fx.create_tween()
			tween.tween_interval(COOLING)
			tween.tween_callback(func() -> void:
				if is_instance_valid(player) and not player.weapon_burns:
					player.cover_weapon(null)))


## The sword flashes as he turns it over.
static func glint(player: Player) -> void:
	var fx := PowerFx.node()
	var tip := player.weapon_tip()
	fx.emit(&"glint", tip, Vector2.ONE * 1.7, Vector3.ZERO, 0.18, 0.0, CORE)
	for i in 6:
		fx.emit(&"motes", tip, Vector2.ONE * randf_range(0.07, 0.13), PowerFx.jitter(1.6), randf_range(0.3, 0.6), 0.0, AIR)


## The point is in the ground at tip: the ring runs out to radius (m) from center in seconds.
static func land(tip: Vector3, center: Vector3, radius: float, seconds: float) -> void:
	var fx := PowerFx.node()
	var spot := Vector3(tip.x, center.y, tip.z)
	var ring := fx.ground(PowerFx.RING, center, Vector3.FORWARD, radius + 0.8, PI, 2, {"front": 0.0, "fade": 0.0, "seed": randf() * 7.0,
			"color": LIGHT, "edge_color": CORE, "intensity": 1.25})
	fx.over(seconds, func(progress: float) -> void:
		ring.set_shader_parameter("front", radius * (1.0 - pow(1.0 - progress, 1.6))))
	fx.fade(ring, "fade", 1.0, 0.24, seconds * 0.72)
	fx.free_later(seconds + 0.3, [ring])
	fx.shockwave(center, radius, seconds + 0.08, LIGHT, 0.022, 0.8, 0.18)
	# Dust and motes ride on the ring.
	fx.sweep(radius, seconds, func(from: float, to: float) -> void:
		for i in 5:
			var at := PowerFx.band_point(center, Vector3.FORWARD, PI, from, to)
			var out := PowerFx.outward(center, at)
			fx.emit(&"dust", at + Vector3.UP * 0.15, Vector2.ONE * randf_range(0.6, 1.1), out * 2.4 + Vector3.UP * 0.5, randf_range(0.4, 0.75),
					randf_range(-1.0, 1.0), PowerFx.PALE)
			fx.emit_streak(&"wisps", at + Vector3.UP * randf_range(0.1, 0.5), 0.04, 0.7, out * randf_range(4.0, 7.0) + Vector3.UP * randf_range(0.3, 1.6),
					randf_range(0.16, 0.3), AIR))
	var cracks := fx.ground(PowerFx.CRACKS, spot, Vector3.FORWARD, CRACKED + 0.5, PI, 1, {"front": 0.0, "crater": 0.42, "heat": 1.0, "fade": 0.0,
			"seed": randf() * 9.0, "crack_count": 9.0, "gape": 0.62, "glow_color": LIGHT})
	fx.fade(cracks, "front", CRACKED, 0.08)
	fx.fade(cracks, "heat", 0.0, 1.1, 0.25)
	fx.fade(cracks, "fade", 1.0, 0.7, SETTLED)
	fx.free_later(SETTLED + 0.75, [cracks])
	fx.emit(&"glint", spot + Vector3.UP * 0.2, Vector2.ONE * 3.4, Vector3.ZERO, 0.18, 0.0, CORE)
	fx.flare(spot + Vector3.UP * 0.9, LIGHT.lerp(CORE, 0.4), 4.0, radius * 1.5, 0.5)
	fx.debris(spot, 9, Vector2(0.05, 0.15), Vector2(1.0, 3.2), Vector2(2.0, 4.6), PowerFx.ROCK, 1.0)
	fx.spray(&"sparks", spot + Vector3.UP * 0.1, 14, Vector2(1.5, 5.0), Vector2(1.5, 5.0), 0.04, 0.34, Vector2(0.18, 0.36), CORE)


## The ring reaches an enemy at `at`; near: it's cut down.
static func hit(at: Vector3, near: bool) -> void:
	var fx := PowerFx.node()
	var chest := at + Vector3.UP
	fx.emit(&"glint", chest, Vector2.ONE * (2.0 if near else 1.2), Vector3.ZERO, 0.14, 0.0, CORE)
	fx.spray(&"wisps", chest, 6 if near else 3, Vector2(1.0, 3.0), Vector2(0.5, 3.0), 0.04, 0.4, Vector2(0.15, 0.3), AIR)
	if near:
		fx.debris(at + Vector3.UP * 0.8, 3, Vector2(0.06, 0.13), Vector2(1.5, 4.0), Vector2(1.5, 4.0), SwordSwingFx.BONE, 0.8)
