class_name WhirlwindFx
extends RefCounted
## Whirlwind's look: steel trails sweeping round the hero at blade height as it spins, dust and grit
## whipped round its feet, gusts of wind, and sparks and chips of bone where the blades bite. Blood
## Storm draws the healing from each enemy hit into the hero as red wisps.

const STEEL := Color(0.82, 0.9, 1.0)
const BONE := Color(0.86, 0.82, 0.7)
const WIND := Color(0.75, 0.8, 0.85, 0.5)
const GUST := Color(0.7, 0.76, 0.82)
## The blades' reach from the hero (m): the steel trails run between these.
const BLADE_FROM := 0.9
const BLADE_TO := 2.1
const BLOOD := Color(1.0, 0.15, 0.12)
## How fast the trails turn (rad/s): with the hero's spin.
const SPIN := 18.0


## The spin's trails, dust and wind around player for seconds, out to radius m.
static func spin(player: Player, radius: float, seconds: float) -> void:
	var fx := PowerFx.node()
	var high := fx.ground(PowerFx.BLADE, player.global_position, Vector3.FORWARD, BLADE_TO, PI, 4,
			{"blades": 2.0, "tail": 0.85, "intensity": 1.4, "color": STEEL, "fade": 0.0}, BLADE_FROM)
	var low := fx.ground(PowerFx.BLADE, player.global_position, Vector3.FORWARD, radius, PI, 4,
			{"blades": 3.0, "tail": 0.9, "intensity": 0.35, "color": GUST, "fade": 0.0}, BLADE_TO * 0.8)
	var state := {"turn": 0.0, "time": 0.0}
	fx.over(seconds, func(progress: float) -> void:
		var center := player.global_position
		var now := progress * seconds
		state["turn"] -= SPIN * (now - state["time"])
		state["time"] = now
		PowerFx.node_of(high).global_position = center + Vector3.UP * 1.0
		PowerFx.node_of(low).global_position = center + Vector3.UP * 0.55
		var showing := clampf((seconds - now) / 0.2, 0.0, 1.0) * clampf(now / 0.1, 0.0, 1.0)
		for ring: ShaderMaterial in [high, low]:
			ring.set_shader_parameter("turn", state["turn"] + (0.0 if ring == high else 1.3))
			ring.set_shader_parameter("fade", 1.0 - showing)
		for i in 2:
			var out := Vector3.FORWARD.rotated(Vector3.UP, randf() * TAU)
			var at := center + out * randf_range(0.8, radius * 0.9) + Vector3.UP * 0.2
			fx.emit(&"dust", at, Vector2.ONE * randf_range(1.0, 1.6), _turning(out) * randf_range(4.0, 7.0) + out * 1.5
					+ Vector3.UP * 0.4, randf_range(0.5, 0.8), randf_range(-1.0, 1.0))
		if randf() < 0.5:
			var out := Vector3.FORWARD.rotated(Vector3.UP, randf() * TAU)
			var at := center + out * radius * randf_range(0.7, 1.0) + Vector3.UP * randf_range(0.4, 1.4)
			fx.emit_streak(&"wisps", at, 0.04, 0.9, _turning(out) * randf_range(9.0, 13.0), randf_range(0.15, 0.25), WIND)
	, func() -> void:
		PowerFx.node_of(high).queue_free()
		PowerFx.node_of(low).queue_free())


## A blade biting into an enemy: sparks off the steel and chips of bone; with heal, its blood flows to
## the hero.
static func hit(at: Vector3, player: Player = null) -> void:
	var fx := PowerFx.node()
	fx.spray(&"sparks", at + Vector3.UP * 1.0, 6, Vector2(3.0, 7.0), Vector2(1.0, 4.0), 0.05, 0.35, Vector2(0.2, 0.4))
	fx.debris(at + Vector3.UP * 0.8, 3, Vector2(0.08, 0.16), Vector2(2.0, 4.0), Vector2(2.0, 4.0), BONE, 1.0)
	if player:
		for i in 3:
			var from := at + Vector3.UP * randf_range(0.6, 1.4)
			fx.emit_streak(&"wisps", from, 0.05, 0.5, (player.global_position + Vector3.UP - from) / 0.35, 0.35, BLOOD)


## Which way something at the flat direction `out` from the hero moves as the hero spins.
static func _turning(out: Vector3) -> Vector3:
	return Vector3(out.z, 0.0, -out.x)
