class_name NightfallFx
extends RefCounted
## Nightfall's look: black smoke stands under the hero as he shoots up, he hangs there as a shadow with the dark drawn
## in to him while it creeps out over the ground ahead, then he comes down in it, two shadows of himself on either side,
## and all of them tear through as torn black ribbons with violet light in their edges.

const SHADOW := ShadowDashFx.SHADOW
const GLOW := Color(0.34, 0.14, 0.85)
## No more enemies than this are cut with light in one sweep.
const MOST_CUTS := 16
## His shadows: how far out in the way each flies (share of its half width) and how far behind him (m).
const BESIDE: Array[Vector2] = [Vector2(-0.42, 0.9), Vector2(0.42, 0.9), Vector2(-0.84, 1.9), Vector2(0.84, 1.9)]
const FRAYING := 0.7

var _player: Player
var _fx: PowerFx
var _body: ShaderMaterial
var _start := Vector3.ZERO
var _pillar: ShaderMaterial
var _dark: ShaderMaterial
var _lamp: OmniLight3D
var _length := 0.0
var _half := 0.0
var _way := Vector3.FORWARD
var _from := Vector3.ZERO
var _shadows: Array[Skeleton3D] = []
var _shades: Array[ShaderMaterial] = []
var _ribbons: Array[ShaderMaterial] = []
var _since := 0.0


func _init(player: Player) -> void:
	_player = player
	_fx = PowerFx.node()
	_start = player.global_position
	_body = HeroShade.material(SHADOW, HeroShade.SHADOW_BODY, 1.1, 1.0)


func rise() -> void:
	_fx.shockwave(_start, 4.0, 0.5, Color(0.6, 0.4, 1.0), 0.04, 0.9, 0.3)
	_fx.puff_ring(&"dust", _start, 0.6, 14, Vector2(1.0, 1.7), 4.5, Vector2(0.6, 1.0))
	_fx.puff_ring(&"shadow", _start, 0.4, 10, Vector2(1.2, 2.0), 2.6, Vector2(0.7, 1.1))
	_fx.debris(_start, 10, Vector2(0.06, 0.2), Vector2(1.0, 3.5), Vector2(2.0, 5.0), PowerFx.ROCK, 1.1)
	_pillar = _ribbon(_start + Vector3.UP * 0.1, 1.5, 0.34)
	_lamp = _fx.light(_start + Vector3.UP, SHADOW, 2.5, 9.0)
	_lamp.light_specular = 0.15


func climb() -> void:
	var height := _player.model_height()
	_fx.stretch(_pillar, _start, _start + Vector3.UP * (height + 0.6))
	_lamp.global_position = _start + Vector3.UP * (height + 1.0)
	_fx.emit(&"shadow", _start + Vector3.UP * randf_range(0.0, height) + PowerFx.jitter(0.4), Vector2.ONE * randf_range(0.9, 1.5), Vector3.UP * 1.5, 0.8, randf_range(-1.0, 1.0))
	_fx.emit_streak(&"wisps", _start + Vector3.UP * height + PowerFx.jitter(0.5), 0.05, 0.9, Vector3.UP * 5.0, 0.35, SHADOW)


## At the top he's nothing but shadow; the dark goes out ahead over length m, half_width to each side.
func turn_dark(length: float, half_width: float) -> void:
	_length = length
	_half = half_width
	_player.turn_into(_body)
	_fx.fade(_pillar, "fade", 1.0, 0.4)
	_fx.free_later(0.42, [_pillar])
	_fx.emit(&"flash", _heart(), Vector2.ONE * 3.0, Vector3.ZERO, 0.2, 0.0, Color(GLOW, 0.5))
	_dark = _fx.wake(_start, _start, half_width * 2.6, 1, {"flat_on_ground": 1.0, "color": GLOW, "core_color": GLOW, "intensity": 0.12, "core": 0.0, "torn": 0.6,
			"rush": 5.0, "body": 0.9, "tail": 0.0, "fade": 0.0})


func hang(way: Vector3, progress: float) -> void:
	_way = way
	var middle := _heart()
	_lamp.global_position = middle
	_lamp.light_energy = lerpf(2.5, 7.0, progress)
	var out := _length * (1.0 - pow(1.0 - progress, 2.0))
	_fx.stretch(_dark, _start + Vector3.UP * PowerFx.GROUND, _start + way * maxf(out, 0.1) + Vector3.UP * PowerFx.GROUND)
	for i in 2:
		var angle := randf() * TAU
		var side := Vector3(cos(angle), sin(angle) * 0.6, sin(angle))
		_fx.emit_streak(&"wisps", middle + side * randf_range(1.4, 2.6), 0.05, 0.6, -side * randf_range(3.0, 6.0), 0.3, SHADOW)
		_fx.emit(&"shadow", middle + PowerFx.jitter(0.9), Vector2.ONE * randf_range(1.0, 1.9), PowerFx.jitter(1.2), 0.6, randf_range(-1.0, 1.0))
	_fx.emit_streak(&"wisps", _start + way * randf_range(0.0, out) + PowerFx.jitter(_half), 0.04, 0.5, Vector3.UP * randf_range(1.0, 2.5), 0.45, GLOW)


## Down he comes, and through, from `from`: his shadows leave him to either side.
func dive(from: Vector3, way: Vector3) -> void:
	_way = way
	_from = from
	_since = 0.0
	_ribbons.assign([_ribbon(_heart(), 1.7, 0.3)])
	for place in BESIDE:
		var shade := HeroShade.material(SHADOW, HeroShade.SHADOW_BODY, 0.9, 0.9)
		_shades.append(shade)
		_shadows.append(HeroShade.image(_player, shade))
		_ribbons.append(_ribbon(_heart(), 1.1, 0.17))


## The front of the sweep has gone from from to to.
func fly(from: Vector3, to: Vector3, progress: float) -> void:
	var height := _player.model_height()
	var lift := Vector3.UP * height
	var side := Vector3(-_way.z, 0.0, _way.x)
	var body := _player.skeleton().global_transform
	body.origin += to - _player.global_position
	# They spread as he comes down, and close in on him again at the end.
	var spread := smoothstep(0.0, 0.3, progress) * (1.0 - smoothstep(0.86, 1.0, progress))
	_fx.stretch(_ribbons[0], _from + Vector3.UP, to + lift + Vector3.UP)
	for i in _shadows.size():
		var off := side * BESIDE[i].x * _half * spread - _way * BESIDE[i].y * spread
		_shadows[i].global_transform = Transform3D(body.basis, body.origin + off)
		_fx.stretch(_ribbons[i + 1], _from + side * BESIDE[i].x * _half * 0.8 + Vector3.UP * 0.9, to + off + lift + Vector3.UP * 0.9)
	_lamp.global_position = to + lift + Vector3.UP * 1.4
	var gone := from.distance_to(to)
	_since += gone
	if _since > 2.6:
		_since = 0.0
		var faint := HeroShade.material(SHADOW, HeroShade.SHADOW_BODY, 0.8, 0.8)
		HeroShade.fray(HeroShade.image(_player, faint), faint, FRAYING, 0.1)
	for i in int(gone * 3.0 + randf()):
		var at := from.lerp(to, randf()) + side * randf_range(-1.0, 1.0) * _half
		_fx.emit(&"shadow", at + Vector3.UP * randf_range(0.3, 1.3), Vector2.ONE * randf_range(1.2, 2.1), _way * 3.0 + Vector3.UP * 0.5, randf_range(0.6, 1.0), randf_range(-1.0, 1.0))
		_fx.emit_streak(&"wisps", at + Vector3.UP * randf_range(0.2, 1.6), 0.05, 0.9, _way * randf_range(4.0, 9.0) + PowerFx.jitter(1.0), randf_range(0.3, 0.5), SHADOW)
		if randf() < 0.5:
			_fx.emit(&"dust", at + Vector3.UP * 0.3, Vector2.ONE * randf_range(1.2, 1.8), _way * 2.5 + Vector3.UP * 0.8, 0.9, 0.3)


## An enemy goes down.
func cut(at: Vector3) -> void:
	ShadowDashFx.slash(at, "shadow")
	_fx.debris(at + Vector3.UP, 3, Vector2(0.05, 0.14), Vector2(2.0, 5.0), Vector2(2.0, 4.0), PowerFx.ROCK, 0.9)


## There and Back: he stands at the far end for a moment, still a shadow.
func turn() -> void:
	_let_go()
	_burst(_player.global_position)


## He's himself again.
func land() -> void:
	_let_go()
	_burst(_player.global_position)
	_player.turn_into(null)
	_fx.fade(_dark, "fade", 1.0, 0.9, 0.25)
	_fx.free_later(1.2, [_dark])
	var lamp := _lamp
	_fx.over(0.4, func(progress: float) -> void: lamp.light_energy = 7.0 * (1.0 - progress), lamp.queue_free)


func _burst(at: Vector3) -> void:
	_fx.shockwave(at, 4.5, 0.4, SHADOW, 0.045, 1.0, 0.5)
	_fx.puff_ring(&"shadow", at, 0.6, 12, Vector2(1.3, 2.2), 4.0, Vector2(0.6, 1.0))
	_fx.puff_ring(&"dust", at, 0.8, 10, Vector2(1.1, 1.8), 5.0, Vector2(0.6, 0.9))
	_fx.spray(&"wisps", at + Vector3.UP, 22, Vector2(3.0, 8.0), Vector2(0.0, 5.0), 0.05, 0.8, Vector2(0.3, 0.6), SHADOW)


## The shadows beside him and the ribbons fray where they are.
func _let_go() -> void:
	for i in _shadows.size():
		HeroShade.fray(_shadows[i], _shades[i], FRAYING * 0.6, 0.15)
	_shadows.clear()
	_shades.clear()
	for ribbon in _ribbons:
		_fx.fade(ribbon, "tail", 1.0, FRAYING)
		_fx.fade(ribbon, "fade", 1.0, FRAYING * 0.6, FRAYING * 0.4)
	_fx.free_later(FRAYING + 0.02, _ribbons.duplicate())
	_ribbons.clear()


func _heart() -> Vector3:
	return _player.global_position + Vector3.UP * (_player.model_height() + 1.1)


func _ribbon(at: Vector3, width: float, bright: float) -> ShaderMaterial:
	return _fx.wake(at, at, width, 4, {"color": SHADOW, "core_color": SHADOW, "intensity": bright, "core": 0.0, "torn": 0.85, "rush": 15.0, "body": 0.95,
			"tail": 0.0, "fade": 0.0})
