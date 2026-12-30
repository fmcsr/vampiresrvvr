class_name LivingLightningFx
extends RefCounted
## Living Lightning's look: the sky strikes the raised weapon and the hero burns up into light. Every leap leaves a bolt
## and a bright ribbon in the air behind him and his own image, still in the middle of a blow, where he stood. The way he
## went keeps crackling until he's gone into the sky; then a bolt as thick as a tree falls where he began, all of the way
## flares up once more, and lightning runs out over the ground.

const STORM := RuleFx.STORM
const CORE := Color(0.8, 0.92, 1.0)
const GLARE := Color(0.66, 0.84, 1.0)
const COLD := Color(0.05, 0.14, 0.42)
const BODY := Color(0.1, 0.24, 0.5)
const SKY := 22.0
const STRIKES: Array[StringName] = [&"Sword_1", &"Sword_2", &"Sword_3"]
## How long his images stay (s), and the burned ground: how long it cools, and how long it takes to fade after that.
const FRAYING := 0.75
const COOLING := 2.0
const FADING := 0.9

var _player: Player
var _fx: PowerFx
var _body: ShaderMaterial
var _lamp: OmniLight3D
## The way he went, a stop after the other.
var _stops: Array[Vector3] = []


func _init(player: Player) -> void:
	_player = player
	_fx = PowerFx.node()
	_body = HeroShade.material(Color(0.72, 0.9, 1.0), BODY, 1.6, 1.0)


## The sky strikes his weapon, and he's nothing but light.
func charge() -> void:
	var tip := _player.weapon_tip()
	var here := _player.global_position
	_stops.assign([here])
	_fx.lightning(tip + Vector3(0.8, SKY, -1.6), tip, [0.0, 0.05, 0.1], 0.16, {"width": 1.1, "stray": 1.5, "color": STORM, "core_color": CORE, "intensity": 1.2})
	_fx.emit(&"flash", tip, Vector2.ONE * 3.2, Vector3.ZERO, 0.16, 0.0, STORM)
	_fx.flare(tip, GLARE, 9.0, 14.0, 0.4)
	_fx.shockwave(here, 3.5, 0.3, STORM, 0.035, 0.8, 0.35)
	_fx.spray(&"sparks", tip, 20, Vector2(2.0, 8.0), Vector2(-1.0, 6.0), 0.045, 0.4, Vector2(0.25, 0.5), STORM)
	_fx.puff_ring(&"dust", here, 0.6, 10, Vector2(1.0, 1.6), 4.0, Vector2(0.5, 0.9))
	for i in 5:
		_crawl(here, 0.4, 1.8)
	_lamp = _fx.light(here + Vector3.UP * 1.3, STORM, 5.0, 9.0)
	_player.turn_into(_body)


## He has leapt from `from` through the one at `hit` to `to`, his leap number index.
func leap(from: Vector3, to: Vector3, hit: Vector3, index: int) -> void:
	var up := Vector3.UP * RuleFx.CHEST
	var chest := hit + up
	_stops.append(to)
	var ribbon := _fx.wake(from + up, to + up, 0.75, 5, {"color": STORM, "core_color": CORE, "intensity": 0.95, "core": 0.22, "torn": 0.6, "rush": 20.0, "body": 0.75,
			"tail": 0.0, "fade": 0.0})
	_fx.fade(ribbon, "tail", 1.0, 0.4)
	_fx.fade(ribbon, "fade", 1.0, 0.4)
	_fx.free_later(0.45, [ribbon])
	# It goes on crackling along the way for a while.
	_fx.lightning(from + up, to + up, [0.0, 0.05, 0.11, 0.18, 0.4, 0.66], 0.25, {"width": 0.42, "stray": 0.7, "color": STORM, "core_color": CORE, "intensity": 0.85})
	_fx.lightning(from + up * 0.5, to + up * 1.4, [0.03, 0.09, 0.17], 0.2, {"width": 0.24, "stray": 1.0, "color": STORM, "core_color": RuleFx.BOLT, "intensity": 0.7})
	if index % 3 == 2:
		_fx.lightning(hit + Vector3(randf_range(-1.5, 1.5), SKY, -1.0), hit, [0.0, 0.06], 0.2, {"width": 0.6, "stray": 1.4, "color": STORM, "core_color": CORE, "intensity": 0.9})
	_fx.emit(&"flash", chest, Vector2.ONE * 1.8, Vector3.ZERO, 0.12, 0.0, STORM)
	_fx.spray(&"sparks", chest, 12, Vector2(2.5, 8.0), Vector2(0.5, 5.0), 0.045, 0.4, Vector2(0.25, 0.5), STORM)
	_fx.debris(hit, 5, Vector2(0.06, 0.18), Vector2(1.5, 5.0), Vector2(2.0, 5.0), PowerFx.ROCK, 1.1)
	_fx.shockwave(hit, 1.9, 0.22, STORM, 0.025, 0.5, 0.3)
	_fx.flare(chest, GLARE, 4.5, 7.0, 0.35)
	_crawl(to, 0.4, 1.7)
	_lamp.global_position = to + Vector3.UP * 1.3


## His image stays where he stands, in the blow he strikes there.
func leave_image() -> void:
	var shade := HeroShade.material(Color(0.5, 0.78, 1.0), Color(0.05, 0.14, 0.34), 1.2, 0.85)
	HeroShade.fray(HeroShade.image(_player, shade), shade, FRAYING, 0.12)


## Out of the last stop he shoots up; where he comes down, light gathers over radius m for seconds.
func rise(from: Vector3, radius: float, seconds: float) -> void:
	var here := _player.global_position
	_fx.lightning(from + Vector3(0.0, SKY, 0.0), from + Vector3.UP * 0.4, [0.0, 0.05, 0.1], 0.14, {"width": 0.9, "stray": 0.9, "color": STORM, "core_color": CORE, "intensity": 1.1})
	_fx.emit(&"flash", from + Vector3.UP, Vector2.ONE * 2.4, Vector3.ZERO, 0.14, 0.0, STORM)
	_fx.puff_ring(&"dust", from, 0.5, 8, Vector2(1.0, 1.5), 3.5, Vector2(0.5, 0.8))
	var figure := _fx.ground(PowerFx.BURN, here, Vector3.FORWARD, radius + 0.6, PI, 0,
			{"radius": radius, "charge": 0.0, "heat": 0.0, "front": 0.0, "hot_color": STORM, "cold_color": COLD, "seed": _seed()})
	_lamp.global_position = here + Vector3.UP * 2.0
	_lamp.omni_range = radius * 1.8
	_fx.over(seconds, func(progress: float) -> void:
		figure.set_shader_parameter("charge", progress)
		_lamp.light_energy = 3.5 * progress * progress
		_crawl(PowerFx.band_point(here, Vector3.FORWARD, PI, 0.0, radius * 0.7), 0.0, 1.8)
		if randf() < 0.6:
			_fx.emit_streak(&"wisps", PowerFx.band_point(here, Vector3.FORWARD, PI, 0.0, radius * 0.8), 0.045, 0.6, Vector3.UP * randf_range(3.0, 7.0), 0.3, STORM)
	, func() -> void: _fx.free_later(0.02, [figure]))


## The bolt falls, and he's in it. All of the way he went flares up and is gone.
func fall(radius: float) -> void:
	var here := _player.global_position
	_fx.lightning(here + Vector3(1.0, SKY, -1.5), here, [0.0, 0.07, 0.15, 0.24], 0.32, {"width": 2.1, "stray": 1.8, "color": STORM, "core_color": CORE, "intensity": 1.3})
	for i in 3:
		var spot := here + Vector3.RIGHT.rotated(Vector3.UP, (i + randf()) * TAU / 3.0) * radius * randf_range(0.45, 0.8)
		_fx.lightning(spot + Vector3(randf_range(-3.0, 3.0), SKY, -1.0), spot, [0.02 + 0.04 * i, 0.12 + 0.05 * i], 0.18, {"width": 0.65, "stray": 1.7, "color": STORM,
				"core_color": CORE, "intensity": 0.95})
		_fx.spray(&"sparks", spot + Vector3.UP * 0.3, 8, Vector2(2.0, 6.0), Vector2(1.0, 5.0), 0.05, 0.4, Vector2(0.3, 0.5), STORM)
	for i in 9:
		var out := Vector3.RIGHT.rotated(Vector3.UP, (i + randf() * 0.6) * TAU / 9.0)
		_fx.lightning(here + out * 0.5 + Vector3.UP * 0.4, here + out * radius * randf_range(0.7, 1.05) + Vector3.UP * 0.12, [0.0, 0.06, 0.13, 0.21], 0.18, {"width": 0.5,
				"stray": 0.95, "color": STORM, "core_color": RuleFx.BOLT, "intensity": 0.95})
	_flare_up()
	_burn(here, radius)
	_fx.emit(&"flash", here + Vector3.UP, Vector2.ONE * radius * 0.8, Vector3.ZERO, 0.13, 0.0, Color(STORM, 0.7))
	_fx.flare(here + Vector3.UP * 3.5, GLARE, 12.0, radius * 2.6, 0.55, true)
	_fx.shockwave(here, radius * 1.25, 0.45, STORM, 0.05, 1.2, 0.4)
	_fx.puff_ring(&"dust", here, radius * 0.3, 18, Vector2(1.4, 2.3), 8.0, Vector2(0.8, 1.4))
	_fx.debris(here, 26, Vector2(0.08, 0.36), Vector2(2.0, 8.0), Vector2(3.5, 9.0), PowerFx.ROCK, 1.6)
	_fx.spray(&"sparks", here + Vector3.UP * 0.6, 30, Vector2(4.0, 12.0), Vector2(1.0, 8.0), 0.05, 0.5, Vector2(0.35, 0.7), STORM)
	_cool_off()


## The light leaves him from the inside out.
func _cool_off() -> void:
	var lamp := _lamp
	var player := _player
	_fx.over(0.45, func(progress: float) -> void:
		lamp.light_energy = 6.0 * (1.0 - progress)
		if is_instance_valid(player) and randf() < 0.7:
			_crawl(player.global_position, 0.3, 1.4)
	, func() -> void:
		lamp.queue_free()
		if is_instance_valid(player):
			player.turn_into(null))


func _burn(here: Vector3, radius: float) -> void:
	var figure := _fx.ground(PowerFx.BURN, here, Vector3.FORWARD, radius + 0.6, PI, 0,
			{"radius": radius, "charge": 0.0, "heat": 1.0, "front": 0.0, "hot_color": STORM, "cold_color": COLD, "seed": _seed()})
	_fx.fade(figure, "front", radius * 1.05, 0.12)
	_fx.fade(figure, "heat", 0.0, COOLING - 0.2, 0.2)
	_fx.fade(figure, "fade", 1.0, FADING, COOLING)
	_fx.free_later(COOLING + FADING + 0.05, [figure])
	var slabs := _fx.upheaval(here, 0.9, radius * 0.3, 10, Vector2(0.5, 1.1), Vector2(0.5, 1.1), COOLING - 0.3, 0.9, STORM)
	_fx.fade(slabs, "heat", 0.0, 1.4, 0.1)


## Lightning runs along all of the way he went.
func _flare_up() -> void:
	var up := Vector3.UP * RuleFx.CHEST
	for i in _stops.size() - 1:
		_fx.lightning(_stops[i] + up, _stops[i + 1] + up, [0.0, 0.05, 0.1], 0.2, {"width": 0.4, "stray": 0.8, "color": STORM, "core_color": CORE, "intensity": 0.8})


## A small arc over the ground, between from and to m from at.
func _crawl(at: Vector3, from: float, to: float) -> void:
	var out := Vector3.RIGHT.rotated(Vector3.UP, randf() * TAU)
	var start := at + out * from + Vector3.UP * randf_range(0.1, 1.2)
	_fx.lightning(start, at + out.rotated(Vector3.UP, randf_range(-0.7, 0.7)) * randf_range(to * 0.6, to) + Vector3.UP * 0.1, [0.0, 0.04], 0.1, {"width": 0.24, "stray": 0.4,
			"color": STORM, "core_color": RuleFx.BOLT, "intensity": 0.8})


func _seed() -> float:
	return absf(_stops[0].x * 1.7 + _stops[0].z * 2.3)
