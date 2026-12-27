class_name WarCryFx
extends Node3D
## War Cry's look: breath draws in as the hero throws out his chest, then the roar breaks out of him: ring after
## ring of it runs out through the air as far as it throws his enemies back, tearing the dust off the ground
## under it. While the fury lasts the weapon in his hand glows like iron from the forge, sheds embers and small
## flames and lights him from the side, and its strikes leave fire behind (Player.weapon_burns). Enemies struck
## with terror give off dark wisps.
## fury() sets the weapon alight; it cools and goes out by itself.

const RAGE := Color(1.0, 0.24, 0.08)
const EMBER := Color(1.0, 0.55, 0.3)
const DREAD := Color(0.34, 0.13, 0.46)
## The dark smoke terror wrings out of an enemy (over the shadow smoke's own colors).
const SHROUD := Color(0.6, 0.5, 0.6, 0.6)
const BLADE := preload("res://shaders/fx/ember_blade.gdshader")
## How long the roar takes to run out to its radius (s): enemies are thrown back as it reaches them.
const WAVE := 0.24
## The rings of the roar: when each starts (s), how far it gets (share of the radius) and how bright it is.
const RINGS: Array[Vector3] = [Vector3(0.0, 1.0, 0.75), Vector3(0.08, 0.86, 0.5), Vector3(0.16, 0.7, 0.32)]
## The height the rings run at (m): his mouth.
const MOUTH := 1.35
## How long the weapon takes to heat up, and to cool at the end (s).
const HEATING := 0.35
const COOLING := 0.6

var _player: Player
var _seconds := 0.0
var _time := 0.0
var _heat: ShaderMaterial
var _lamp: OmniLight3D


## Breath drawn in for seconds before the shout.
static func wind_up(player: Player, seconds: float) -> void:
	PowerFx.node().gather(func() -> Vector3: return player.global_position + Vector3.UP * MOUTH, 1.6, seconds, &"wisps", RAGE, 2.0)


## The shout bursts out of player, out to radius m.
static func shout(player: Player, radius: float) -> void:
	var fx := PowerFx.node()
	var center := player.global_position
	var mouth := center + Vector3.UP * MOUTH
	fx.flare(mouth, RAGE, 2.6, radius * 1.5, 0.45)
	for ring in RINGS:
		fx.create_tween().tween_callback(_ring.bind(fx, mouth, radius * ring.y, ring.z)).set_delay(maxf(ring.x, 0.001))
	# The dust is torn off the ground in rays, farther and thinner the farther out.
	for ray in 18:
		var out := Vector3.FORWARD.rotated(Vector3.UP, (ray + randf_range(-0.3, 0.3)) * TAU / 18.0)
		for i in 3:
			fx.emit(&"dust", center + out * radius * (0.2 + 0.2 * i) + Vector3.UP * 0.35, Vector2(1.0, 1.0) * randf_range(0.9, 1.5) * (1.0 + 0.2 * i),
					out * radius * randf_range(1.8, 2.8), randf_range(0.6, 1.1), randf_range(-0.6, 0.6))
	fx.debris(center, 22, Vector2(0.06, 0.18), Vector2(5.0, 10.0), Vector2(1.5, 4.0), PowerFx.ROCK, 1.2)


## One ring of the roar, running out from around him to radius m.
static func _ring(fx: PowerFx, mouth: Vector3, radius: float, brightness: float) -> void:
	var ring := fx.ground(PowerFx.SHOCK, mouth, Vector3.FORWARD, radius + 1.0, PI, 0,
			{"radius": 1.0, "width": 0.8, "strength": 0.045, "amount": 0.0, "color": RAGE, "brightness": brightness, "ragged": 0.07})
	fx.over(WAVE * 1.5, func(progress: float) -> void:
		ring.set_shader_parameter("radius", lerpf(0.9, radius, 1.0 - pow(1.0 - progress, 2.0)))
		ring.set_shader_parameter("amount", smoothstep(0.0, 0.15, progress) * (1.0 - progress * progress))
	, PowerFx.node_of(ring).queue_free)


## Sets the player's weapon alight for seconds.
static func fury(player: Player, seconds: float) -> WarCryFx:
	var fire := WarCryFx.new()
	fire._player = player
	fire._seconds = seconds
	PowerFx.node().add_child(fire)
	return fire


## It burns on for seconds from now.
func last(seconds: float) -> void:
	_seconds = _time + seconds


func _ready() -> void:
	_heat = ShaderMaterial.new()
	_heat.shader = BLADE
	_heat.set_shader_parameter("noise", PowerFx.noise_texture())
	_player.cover_weapon(_heat)
	_player.weapon_burns = true
	_lamp = PowerFx.node().light(_player.global_position + Vector3.UP, RAGE.lerp(EMBER, 0.5), 0.0, 4.5)


func _exit_tree() -> void:
	if is_instance_valid(_player):
		_player.bare_weapon(_heat)
		_player.weapon_burns = false
	if is_instance_valid(_lamp):
		_lamp.queue_free()


func _process(delta: float) -> void:
	_time += delta
	if not is_instance_valid(_player) or _time >= _seconds:
		queue_free()
		return
	var heat := minf(clampf(_time / HEATING, 0.0, 1.0), clampf((_seconds - _time) / COOLING, 0.0, 1.0))
	_heat.set_shader_parameter("heat", heat)
	var fx := PowerFx.node()
	for weapon in _player.weapons():
		if not weapon.visible:
			continue
		var top := weapon.get_aabb().end.y
		var middle := weapon.global_transform * Vector3(0.0, top * 0.6, 0.0)
		_lamp.global_position = middle
		_lamp.light_energy = 1.7 * heat * (0.85 + 0.15 * sin(_time * 11.0))
		var along := weapon.global_basis.y.normalized()
		if randf() < 26.0 * delta * heat:
			var at := weapon.global_transform * Vector3(0.0, randf_range(0.18, top), 0.0)
			fx.emit_streak(&"embers", at, 0.035, 0.16, Vector3.UP * randf_range(0.8, 2.2) + PowerFx.jitter(0.6), randf_range(0.4, 0.9), EMBER)
		if randf() < 22.0 * delta * heat:
			var at := weapon.global_transform * Vector3(0.0, randf_range(0.2, top * 0.95), 0.0)
			fx.emit(&"fire", at, Vector2.ONE * randf_range(0.2, 0.36), along * 0.2 + Vector3.UP * randf_range(0.3, 0.9), randf_range(0.2, 0.36),
					randf_range(-0.6, 0.6))


## An enemy struck with terror: dark smoke is wrung out of it, and a few dull wisps.
static func terror(at: Vector3) -> void:
	var fx := PowerFx.node()
	for i in 2:
		fx.emit(&"shadow", at + PowerFx.jitter(0.25) + Vector3.UP * randf_range(1.0, 1.7), Vector2.ONE * randf_range(0.6, 1.0),
				Vector3.UP * randf_range(0.8, 1.8), randf_range(0.5, 0.8), randf_range(-0.9, 0.9), SHROUD)
	fx.spray(&"wisps", at + Vector3.UP * 1.4, 2, Vector2(0.3, 1.0), Vector2(1.2, 2.4), 0.03, 0.4, Vector2(0.4, 0.8), DREAD)
