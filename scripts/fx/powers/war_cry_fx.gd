class_name WarCryFx
extends RefCounted
## War Cry's look: breath and fury draw in as the hero throws out his chest; then the roar bursts out of him: a
## great skull of red smoke rears up over him with its jaws wide, a pressure front tears the dust off the
## ground in streaks and bends the air, and the skull is torn away. While the fury lasts, red embers and heat
## rise off the hero. Enemies struck with terror give off dark wisps.

const RAGE := Color(1.0, 0.2, 0.08)
const EMBER := Color(1.0, 0.5, 0.35)
const DREAD := Color(0.34, 0.13, 0.46)
## The dark smoke terror wrings out of an enemy (over the shadow smoke's own colors).
const SHROUD := Color(0.6, 0.5, 0.6, 0.6)
## Tints the soot that streams off it: dark, its glow red.
const SMOULDER := Color(0.8, 0.45, 0.42)
## The skull: how tall it grows (m), how high over the hero its middle is (m), and how long it roars (s).
const SKULL := 2.5
const SKULL_HEIGHT := 3.75
const ROAR := 0.75


## Breath drawn in for seconds before the shout.
static func wind_up(player: Player, seconds: float) -> void:
	PowerFx.node().gather(func() -> Vector3: return player.global_position + Vector3.UP * 1.3, 1.6, seconds, &"wisps", RAGE, 2.5)


## The shout bursts out of player, out to radius m.
static func shout(player: Player, radius: float) -> void:
	var fx := PowerFx.node()
	var center := player.global_position
	var chest := center + Vector3.UP * 1.3
	_skull(fx, center)
	fx.flare(chest, RAGE, 3.4, radius * 1.7, 0.6)
	fx.shockwave(center, radius * 1.2, 0.4, RAGE, 0.04, 1.3, 0.2)
	fx.create_tween().tween_callback(fx.shockwave.bind(center, radius * 0.85, 0.35, RAGE, 0.025, 0.9, 0.12)).set_delay(0.09)
	# The dust is torn off the ground in rays, farther and thinner the farther out.
	for ray in 14:
		var out := Vector3.FORWARD.rotated(Vector3.UP, (ray + randf_range(-0.3, 0.3)) * TAU / 14.0)
		for i in 3:
			fx.emit(&"dust", center + out * radius * (0.25 + 0.2 * i) + Vector3.UP * 0.35, Vector2(1.0, 1.0) * randf_range(0.9, 1.5) * (1.0 + 0.2 * i),
					out * radius * randf_range(1.6, 2.4), randf_range(0.6, 1.1), randf_range(-0.6, 0.6))
	fx.spray(&"wisps", chest, 22, Vector2(6.0, 11.0), Vector2(-1.0, 1.5), 0.05, 0.8, Vector2(0.25, 0.45), RAGE)
	fx.debris(center, 14, Vector2(0.06, 0.18), Vector2(4.0, 8.0), Vector2(1.5, 4.0), PowerFx.ROCK, 1.2)


## A skull of red smoke rears up over center, facing the camera, roars and is torn away.
static func _skull(fx: PowerFx, center: Vector3) -> void:
	var camera := fx.get_viewport().get_camera_3d()
	var at := center + Vector3.UP * SKULL_HEIGHT
	var face := (camera.global_position - at).normalized() if camera else Vector3(0.0, 0.7, 0.7)
	var params := {"intensity": 0.72, "show": 0.0, "dissolve": 0.0}
	var skull := fx.mesh(FxShapes.shape(&"skull"), PowerFx.WRAITH, at, 6, params)
	var jaw := fx.mesh(FxShapes.shape(&"jaw"), PowerFx.WRAITH, at, 6, params)
	jaw.set_shader_parameter("eyes", 0.0)
	var head := PowerFx.node_of(skull)
	var chin := PowerFx.node_of(jaw)
	fx.over(ROAR, func(progress: float) -> void:
		var now := progress * ROAR
		# It lunges up out of him, holds the roar trembling, and is torn upward as it goes.
		var grown := 1.0 - pow(1.0 - clampf(now / 0.18, 0.0, 1.0), 3.0)
		var size := SKULL * lerpf(0.55, 1.0, grown) * (1.0 + 0.12 * progress)
		var opened := lerpf(0.05, 0.62, clampf((now - 0.04) / 0.12, 0.0, 1.0)) + 0.05 * sin(now * 70.0) * (1.0 - progress)
		var place := Transform3D(Basis.looking_at(face, Vector3.UP, true).scaled(Vector3.ONE * size),
				at + Vector3.UP * (0.5 * progress - 0.5 * (1.0 - grown)) + Vector3(randfn(0.0, 0.02), randfn(0.0, 0.02), 0.0))
		head.global_transform = place
		chin.global_transform = place * Transform3D(Basis(Vector3.RIGHT, opened), FxShapes.JAW_HINGE)
		for bone: ShaderMaterial in [skull, jaw]:
			bone.set_shader_parameter("show", clampf(now / 0.06, 0.0, 1.0))
			bone.set_shader_parameter("dissolve", clampf((now - 0.38) / (ROAR - 0.38), 0.0, 1.0))
		# Its crown streams away in smoke.
		if now < ROAR - 0.2 and randf() < 0.7:
			fx.emit(&"soot", place * Vector3(randf_range(-0.3, 0.3), 0.32, -0.1), Vector2.ONE * randf_range(1.0, 1.5), Vector3.UP * randf_range(1.5, 3.0)
					+ PowerFx.jitter(0.6), randf_range(0.5, 0.8), randf_range(-1.2, 1.2), SMOULDER)
		if randf() < 0.6:
			fx.emit_streak(&"wisps", place.origin + PowerFx.jitter(0.9) + Vector3.UP * randf_range(-0.6, 0.8), 0.05, 0.6,
					Vector3.UP * randf_range(2.0, 4.0) + PowerFx.jitter(1.0), randf_range(0.3, 0.5), RAGE)
	, func() -> void:
		head.queue_free()
		chin.queue_free())


## While the fury lasts (seconds): red embers and heat rise off the player.
static func fury(player: Player, seconds: float) -> void:
	var fx := PowerFx.node()
	var lamp := fx.light(player.global_position + Vector3.UP * 1.2, RAGE, 0.0, 4.5)
	fx.over(seconds, func(progress: float) -> void:
		var now := progress * seconds
		if not is_instance_valid(player):
			return
		lamp.global_position = player.global_position + Vector3.UP * 1.2
		lamp.light_energy = 1.3 * (0.85 + 0.15 * sin(now * 9.0)) * clampf(minf(now / 0.3, (seconds - now) / 0.5), 0.0, 1.0)
		if randf() < 0.4:
			var at := player.global_position + PowerFx.jitter(0.45) + Vector3.UP * randf_range(0.2, 1.6)
			fx.emit_streak(&"embers", at, 0.04, 0.22, Vector3.UP * randf_range(1.5, 3.0) + PowerFx.jitter(0.5),
					randf_range(0.5, 0.9), EMBER)
		if randf() < 0.12:
			fx.emit(&"soot", player.global_position + PowerFx.jitter(0.35) + Vector3.UP * randf_range(0.4, 1.4), Vector2.ONE * randf_range(0.5, 0.8),
					Vector3.UP * randf_range(1.0, 1.8), randf_range(0.4, 0.7), randf_range(-1.0, 1.0))
	, lamp.queue_free)


## An enemy struck with terror: dark smoke is wrung out of it, and a few dull wisps.
static func terror(at: Vector3) -> void:
	var fx := PowerFx.node()
	for i in 2:
		fx.emit(&"shadow", at + PowerFx.jitter(0.25) + Vector3.UP * randf_range(1.0, 1.7), Vector2.ONE * randf_range(0.6, 1.0),
				Vector3.UP * randf_range(0.8, 1.8), randf_range(0.5, 0.8), randf_range(-0.9, 0.9), SHROUD)
	fx.spray(&"wisps", at + Vector3.UP * 1.4, 2, Vector2(0.3, 1.0), Vector2(1.2, 2.4), 0.03, 0.4, Vector2(0.4, 0.8), DREAD)
