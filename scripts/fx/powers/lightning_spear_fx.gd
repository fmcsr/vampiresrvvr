class_name LightningSpearFx
extends Node3D
## Lightning Spear's look: light runs together in the hero's raised hand into a spear of pale fire, small bolts crawling
## along its haft. Hurled, it draws a jagged line of light behind it over the ground; where it strikes, bolts break out to
## every side over the scorched stone. It goes out there, or, as a storm rod, stands in the ground humming until its
## time is up. It frees itself once it has gone out.

const LIGHT := Color(0.42, 0.72, 1.0)
const CORE := Color(0.88, 0.96, 1.0)
## The middle of its bolts: many cross where it strikes, and white ones would add up to a blank.
const BOLT := Color(0.5, 0.78, 1.0)
const COLD := Color(0.06, 0.18, 0.5)
## How big it is drawn, against the hero's own spear, and how thick.
const SIZE := 1.25
const THICK := 1.7
const CRACKLE := 0.045
const GOING_OUT := 0.3
const LINGER := 0.4

var _player: Player
var _spear: MeshInstance3D
var _look: ShaderMaterial
var _lamp: OmniLight3D
var _ribbon: ShaderMaterial
var _length := 1.0
var _grown := 0.0
var _growing := 0.2
var _in_hand := true
var _stands := false
var _crackle := 0.0
var _from := Vector3.ZERO
var _to := Vector3.ZERO
var _flight := 0.0
var _time := 0.0
var _bolts := 1.0


## It grows in the hero's hand over seconds.
static func raise(player: Player, seconds: float) -> LightningSpearFx:
	var fx := LightningSpearFx.new()
	fx._player = player
	fx._growing = seconds
	PowerFx.node().add_child(fx)
	return fx


func _ready() -> void:
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_spear = MeshInstance3D.new()
	_spear.mesh = PropLook.item_mesh("Spear")
	_spear.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_look = ShaderMaterial.new()
	_look.shader = DeathFx.GHOST
	_look.render_priority = 6
	_look.set_shader_parameter("noise", PowerFx.noise_texture())
	_look.set_shader_parameter("color", CORE.lerp(LIGHT, 0.35))
	_look.set_shader_parameter("intensity", 3.4)
	_look.set_shader_parameter("solid", 0.9)
	_spear.material_override = _look
	add_child(_spear)
	var box := _spear.mesh.get_aabb()
	_length = box.size.y * HeroLook.SCALE * SIZE
	# It turns about its own middle.
	_spear.position = Vector3.DOWN * (box.position.y + box.size.y * 0.5) * HeroLook.SCALE * SIZE
	_spear.scale = Vector3(THICK, 1.0, THICK) * HeroLook.SCALE * SIZE
	_lamp = PowerFx.node().light(_player.global_position + Vector3.UP * 2.0, LIGHT, 0.0, 9.0)
	PowerFx.node().gather(func() -> Vector3: return _hand(), 1.3, _growing, &"wisps", LIGHT, 2.4)


func _exit_tree() -> void:
	if is_instance_valid(_lamp):
		_lamp.queue_free()


func _hand() -> Vector3:
	return _player.weapons()[0].global_position if is_instance_valid(_player) else global_position


func _process(delta: float) -> void:
	_time += delta
	if _in_hand:
		_grown = minf(_grown + delta / _growing, 1.0)
		var way := _player.aim_direction()
		_put(_hand() + Vector3.UP * 0.25, (way + Vector3.DOWN * 0.12).normalized(), smoothstep(0.0, 1.0, _grown))
	elif _flight > 0.0:
		var share := clampf(_time / _flight, 0.0, 1.0)
		_put(_from.lerp(_to, share), (_to - _from).normalized(), 1.0)
		PowerFx.node().stretch(_ribbon, _from, global_position)
	_lamp.global_position = global_position
	_lamp.light_energy = 3.4 * _grown * _bolts * randf_range(0.75, 1.15)
	_crackle -= delta
	if _crackle <= 0.0 and _bolts > 0.1:
		_crackle = CRACKLE * randf_range(0.7, 1.6) * (1.6 if _stands else 1.0)
		_crawl()


func _put(at: Vector3, way: Vector3, grown: float) -> void:
	var side := way.cross(Vector3.UP).normalized() if absf(way.y) < 0.98 else Vector3.RIGHT
	global_transform = Transform3D(Basis(side, way, side.cross(way)).scaled_local(Vector3(grown, grown, grown)), at)


## A small bolt runs along the haft or off it.
func _crawl() -> void:
	var fx := PowerFx.node()
	var along := global_basis.y.normalized()
	var a := global_position + along * _length * randf_range(-0.5, 0.2) + PowerFx.jitter(0.06)
	var b := a + along * _length * randf_range(0.2, 0.45) + PowerFx.jitter(0.4 if _stands else 0.18)
	fx.lightning(a, b, [0.0], 0.07, {"width": 0.14, "stray": 0.22, "color": LIGHT, "core_color": BOLT, "intensity": 0.9})
	if randf() < 0.5:
		fx.emit_streak(&"sparks", b, 0.03, 0.2, PowerFx.jitter(3.0) + Vector3.UP * randf_range(0.0, 2.0), randf_range(0.12, 0.3), LIGHT)


## He lets go of it: from from to to in seconds.
func fly(from: Vector3, to: Vector3, seconds: float) -> void:
	_in_hand = false
	_grown = 1.0
	_from = from
	_to = to + Vector3.UP * 0.5
	_flight = maxf(seconds, 0.01)
	_time = 0.0
	var fx := PowerFx.node()
	_ribbon = fx.wake(from, from + Vector3.UP * 0.01, 0.55, 6, {"color": LIGHT, "core_color": CORE, "intensity": 0.95, "core": 0.12, "torn": 0.85, "rush": 24.0,
			"body": 0.2, "body_color": COLD, "tail": 0.0, "fade": 0.0})
	fx.wind_ring(from + (_to - from).normalized() * 0.7, (_to - from).normalized(), 0.8, 0.22, LIGHT)
	fx.flare(from, LIGHT, 3.0, 6.0, 0.2)


## It strikes at `at`: bolts break out over the ground to radius m and beyond.
func strike(at: Vector3, radius: float) -> void:
	var fx := PowerFx.node()
	_end_ribbon(at + Vector3.UP * 0.6)
	fx.emit(&"flash", at + Vector3.UP * 0.8, Vector2.ONE * 3.0, Vector3.ZERO, 0.13, 0.0, Color(LIGHT, 0.7))
	for i in 6:
		var out := Vector3.RIGHT.rotated(Vector3.UP, (i + randf() * 0.8) * TAU / 6.0)
		fx.lightning(at + Vector3.UP * 0.7, at + out * radius * randf_range(0.8, 1.5) + Vector3.UP * 0.08, [0.0, 0.05, 0.1], 0.13,
				{"width": 0.36, "stray": 0.7, "color": LIGHT, "core_color": BOLT, "intensity": 0.7})
	var figure := fx.ground(PowerFx.BURN, at, Vector3.FORWARD, radius + 0.8, PI, 0,
			{"radius": radius, "charge": 0.0, "heat": 1.0, "front": 0.0, "hot_color": LIGHT, "cold_color": COLD, "seed": randf() * 9.0})
	fx.fade(figure, "front", radius * 1.1, 0.1)
	fx.fade(figure, "heat", 0.0, 1.3, 0.1)
	fx.fade(figure, "fade", 1.0, 0.7, 1.4)
	fx.free_later(2.2, [figure])
	fx.shockwave(at, radius * 1.3, 0.28, LIGHT, 0.035, 0.8, 0.3)
	fx.spray(&"sparks", at + Vector3.UP * 0.5, 18, Vector2(3.0, 9.0), Vector2(1.0, 6.5), 0.045, 0.45, Vector2(0.3, 0.6), LIGHT)
	fx.debris(at, 9, Vector2(0.06, 0.2), Vector2(2.0, 5.0), Vector2(2.5, 6.0), PowerFx.ROCK, 1.3)
	fx.puff_ring(&"dust", at, radius * 0.35, 9, Vector2(0.8, 1.4), 4.5, Vector2(0.5, 0.9))


## It stands upright in the ground there.
func stand(at: Vector3) -> void:
	_flight = 0.0
	_stands = true
	_put(at + Vector3.UP * _length * 0.42, (Vector3.DOWN + PowerFx.jitter(0.12)).normalized(), 1.0)


func go_out() -> void:
	_flight = 0.0
	if not _stands:
		_spear.visible = false
	var fx := PowerFx.node()
	fx.fade(_look, "dissolve", 1.0, GOING_OUT)
	var tween := create_tween()
	tween.tween_property(self, "_bolts", 0.0, GOING_OUT)
	tween.tween_callback(queue_free)


func _end_ribbon(at: Vector3) -> void:
	if _ribbon == null:
		return
	var fx := PowerFx.node()
	fx.stretch(_ribbon, _from, at)
	fx.fade(_ribbon, "tail", 1.0, LINGER)
	fx.fade(_ribbon, "fade", 1.0, LINGER * 0.6, LINGER * 0.4)
	fx.free_later(LINGER + 0.02, [_ribbon])
	_ribbon = null
