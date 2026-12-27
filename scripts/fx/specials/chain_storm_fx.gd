class_name ChainStormFx
extends Node3D
## Chain Storm's look: both daggers fly red-hot on their chains and tear two crescents of fire through the air that chase
## each other round the hero. Flames and embers come off the blades and off the links nearest to them, their light
## sweeps over the crowd and the ground under their way is scorched; the chains run out white-hot, and broken off, their links fly
## apart. It burns out by itself once the chains are gone.

const FIRE := Color(1.0, 0.16, 0.04)
const FIRE_EDGE := Color(1.0, 0.55, 0.22)
const FIRE_TINT := Color(1.0, 0.66, 0.46)
const SPARK := Color(1.0, 0.72, 0.42)
const EMBER := Color(1.0, 0.5, 0.22)
const CHIP := Color(0.62, 0.57, 0.46)
## Links torn from a chain: dark iron, hot (see PowerFx's debris).
const IRON := Color(0.12, 0.1, 0.095, 0.3)
## How long (s) the fire hangs behind a blade, and how far round (radians) apart its way is measured.
const TRAIL_TIME := 0.24
const TRAIL_STEP := 0.075
## How long (s) the chains take to cool after they've run out, and the ground once they're gone.
const FLASH_TIME := 0.22
const COOLING := 1.6
const BRIGHT := 2.6

var _player: Player
var _chains: Array[DaggerChain] = []
var _trails: Array[SweepTrail] = []
var _lights: Array[OmniLight3D] = []
## Where each blade was when its trail was last drawn on: how far round (radians), how far out and how high (m).
var _drawn: Array[Vector3] = []
var _was_out: Array[bool] = []
var _reach := 4.2
var _time := 0.0
var _flashed := -1.0
var _scorch: ShaderMaterial
var _lashing := false


## The look of the daggers player whirls on these chains.
static func start(player: Player, chains: Array[DaggerChain]) -> void:
	var fx := ChainStormFx.new()
	fx._player = player
	fx._chains = chains.duplicate()
	fx._reach = chains[0].reach
	PowerFx.node().add_child(fx)


func _ready() -> void:
	var here := _player.global_position
	for i in _chains.size():
		_trails.append(SweepTrail.start(here, _reach * 1.4, TRAIL_TIME, FIRE, FIRE_EDGE))
		_lights.append(PowerFx.node().light(here + Vector3.UP, FIRE.lerp(FIRE_EDGE, 0.3), 0.0, 5.5))
		_drawn.append(Vector3.ZERO)
		_was_out.append(false)
		_chains[i].moved.connect(_follow.bind(i))
		_chains[i].broken.connect(_fall_apart.bind(i))


func _process(delta: float) -> void:
	_time += delta
	var over := true
	for i in _chains.size():
		if is_instance_valid(_chains[i]) and not _chains[i].is_queued_for_deletion():
			over = false
			continue
		_end_trail(i)
		_lights[i].light_energy = move_toward(_lights[i].light_energy, 0.0, delta * 14.0)
	if not over:
		return
	if _scorch:
		_cool()
	if _lights.all(func(light: OmniLight3D) -> bool: return light.light_energy <= 0.0):
		for light in _lights:
			light.queue_free()
		queue_free()


## A chain has been laid for this frame.
func _follow(i: int) -> void:
	if not is_inside_tree():
		return
	var chain := _chains[i]
	var place := chain.get_global_transform_interpolated()
	if chain.is_out != _was_out[i]:
		_was_out[i] = chain.is_out
		_change(i, place)
	chain.set_glow(FIRE, FIRE_EDGE, clampf(1.0 - (_time - _flashed) / FLASH_TIME, 0.0, 1.0) if _flashed >= 0.0 else 0.0)
	if chain.is_lash and not _lashing:
		_lashing = true
		_scorch_ground(0.9)
	if not chain.is_out:
		_lights[i].light_energy = move_toward(_lights[i].light_energy, 0.0, get_process_delta_time() * 14.0)
	elif chain.is_reeling:
		if _trails[i]:
			_crack(place * chain.point, (place.basis * Vector3(chain.point.x, 0.0, chain.point.z)).normalized(), place.origin.y)
			_end_trail(i)
		_lights[i].global_position = place * (chain.point + Vector3.UP * 0.4)
		_lights[i].light_energy = move_toward(_lights[i].light_energy, 0.0, get_process_delta_time() * 14.0)
		PowerFx.node().emit(&"fire", place * chain.point, Vector2.ONE * randf_range(0.3, 0.5), Vector3.UP * 0.6, randf_range(0.16, 0.26),
				randf_range(-1.5, 1.5), FIRE_TINT)
	else:
		_tear(i, place)
		_lights[i].global_position = place * (chain.point * Vector3(0.75, 1.0, 0.75) + Vector3.UP * 0.4)
		_lights[i].light_energy = BRIGHT * randf_range(0.85, 1.1)


## Draws a blade's fire on to where it is now, and lets it burn along the way.
func _tear(i: int, place: Transform3D) -> void:
	var chain := _chains[i]
	var out := Vector2(chain.point.x, chain.point.z).length()
	var now := Vector3(chain.turned, out, chain.point.y)
	var before := _drawn[i]
	_drawn[i] = now
	if before == Vector3.ZERO or not _trails[i]:
		return
	var steps := maxi(ceili((now.x - before.x) / TRAIL_STEP), 1)
	# Inside the blade the fire runs along the chain, which goes ahead of it.
	var leads: Array[Vector2] = []
	for share in SweepTrail.LINES:
		leads.append(chain.lead_at(out * share) if share < 1.0 else Vector2.ZERO)
	var row := PackedVector3Array()
	row.resize(leads.size())
	for step in range(1, steps + 1):
		var share := float(step) / steps
		var at := before.lerp(now, share)
		for k in leads.size():
			row[k] = place * (DaggerChain.way(at.x + leads[k].x) * at.y * SweepTrail.LINES[k] + Vector3.UP * (at.z + leads[k].y))
		_trails[i].lay(row, at.x / TAU, get_process_delta_time() * (1.0 - share))
	_burn(chain, place, DaggerChain.way(before.x) * before.y + Vector3.UP * before.z, chain.point)


func _end_trail(i: int) -> void:
	if _trails[i]:
		_trails[i].end()
		_trails[i] = null


## A dagger runs out on its chain, or is back: it glows white-hot, and sparks fly all along it.
func _change(i: int, place: Transform3D) -> void:
	_flashed = _time
	var fx := PowerFx.node()
	var from := place * _chains[i].hand
	var to := place * _chains[i].point
	fx.emit(&"flash", from.lerp(to, 0.5), Vector2.ONE * 1.3, Vector3.ZERO, 0.1, 0.0, Color(FIRE_EDGE, 0.55))
	for j in 10:
		fx.emit_streak(&"sparks", from.lerp(to, randf()), 0.04, 0.3, PowerFx.jitter(4.5) + Vector3.UP * randf_range(0.5, 3.5), randf_range(0.15, 0.35), SPARK)
	for j in 3:
		fx.emit(&"fire", from.lerp(to, j / 2.0), Vector2.ONE * randf_range(0.35, 0.6), Vector3.UP * 0.6, 0.26, randf_range(-1.0, 1.0), FIRE_TINT)
	if _chains[i].is_out:
		_scorch_ground(0.45)


## Broken off: the links fly apart the way the chain went, red-hot.
func _fall_apart(i: int) -> void:
	var chain := _chains[i]
	var fx := PowerFx.node()
	var place := chain.get_global_transform_interpolated()
	for j in 16:
		var share := (j + randf()) / 16.0
		var at := chain.along_chain(share)
		var way := (place.basis * Vector3(at.z, 0.0, -at.x)).normalized() * lerpf(0.5, 6.0, share) * randf_range(0.3, 1.0)
		way += PowerFx.jitter(0.8) + Vector3.UP * randf_range(-0.5, 1.8)
		fx.emit(&"debris", place * at, Vector2.ONE * randf_range(0.05, 0.1), way, randf_range(0.5, 0.95), randf_range(-14.0, 14.0), IRON)
		if j % 2 == 0:
			fx.emit_streak(&"sparks", place * at, 0.035, 0.22, way * 1.4, randf_range(0.15, 0.3), SPARK)
	fx.emit(&"flash", place * chain.hand, Vector2.ONE, Vector3.ZERO, 0.1, 0.0, Color(FIRE_EDGE, 0.5))
	fx.emit(&"fire", place * chain.point, Vector2.ONE * 0.8, Vector3.UP * 0.8, 0.3, randf_range(-1.0, 1.0), FIRE_TINT)


## The lash is over: the blade, out at `at` on the side `out` of him, snaps back with a crack like a whip's.
static func _crack(at: Vector3, out: Vector3, ground: float) -> void:
	var fx := PowerFx.node()
	var way := Vector3(out.z, 0.0, -out.x)
	fx.emit(&"flash", at, Vector2.ONE * 1.6, Vector3.ZERO, 0.1, 0.0, Color(FIRE_EDGE, 0.8))
	for i in 13:
		fx.emit_streak(&"sparks", at, 0.05, 0.45, way * randf_range(3.0, 13.0) + out * randf_range(-2.0, 7.0) + Vector3.UP * randf_range(-0.5, 4.5),
				randf_range(0.16, 0.36), SPARK)
	for i in 4:
		fx.emit(&"fire", at + PowerFx.jitter(0.25), Vector2.ONE * randf_range(0.6, 1.1), way * randf_range(1.0, 3.5) + Vector3.UP * randf_range(0.4, 1.4),
				randf_range(0.25, 0.42), randf_range(-1.5, 1.5), FIRE_TINT)
	for i in 4:
		fx.emit(&"dust", Vector3(at.x, ground + 0.2, at.z) + PowerFx.jitter(0.4), Vector2.ONE * randf_range(0.9, 1.6),
				way * randf_range(1.0, 4.0) + out * randf_range(0.0, 2.0) + Vector3.UP * 0.4, randf_range(0.5, 0.9), randf_range(-1.0, 1.0))


## Scorches the ground under the blades' way, or heats up what's scorched already.
func _scorch_ground(heat: float) -> void:
	var fx := PowerFx.node()
	if _scorch:
		fx.fade(_scorch, "heat", heat, 0.3)
		return
	_scorch = fx.ground(PowerFx.SCORCH, _player.global_position, Vector3.FORWARD, _reach + 1.5, PI, 0,
			{"front": _reach + 0.55, "hollow": _reach - 1.5, "heat": heat, "fade": 1.0, "char_strength": 0.9, "ember_amount": 0.8})
	fx.fade(_scorch, "fade", 0.0, 0.45, 0.1)


## The scorched ring cools and fades.
func _cool() -> void:
	var fx := PowerFx.node()
	fx.fade(_scorch, "heat", 0.0, COOLING)
	fx.fade(_scorch, "fade", 1.0, COOLING * 0.7, COOLING * 0.6)
	fx.free_later(COOLING * 1.4, [_scorch])
	_scorch = null


## Fire off a blade along the way it went this frame (from, to), and embers off the links behind it.
func _burn(chain: DaggerChain, place: Transform3D, from: Vector3, to: Vector3) -> void:
	var fx := PowerFx.node()
	var gone := to - from
	var length := gone.length()
	if length < 0.01:
		return
	var along := (place.basis * gone).normalized()
	var out := (place.basis * Vector3(to.x, 0.0, to.z)).normalized()
	var low := chain.is_lash
	for i in mini(ceili(length * 1.7), 5):
		var size := randf_range(0.35, 0.8) * (1.2 if low else 1.0)
		fx.emit(&"fire", place * (from + gone * randf()) + PowerFx.jitter(0.1), Vector2(size, size * 1.15), along * randf_range(0.5, 3.0) + Vector3.UP * randf_range(0.2, 1.0),
				randf_range(0.2, 0.42), randf_range(-2.0, 2.0), FIRE_TINT)
	fx.emit_streak(&"embers", place * (from + gone * randf()), 0.04, 0.13, along * randf_range(2.0, 6.0) + out * randf_range(0.5, 3.0) + Vector3.UP * randf_range(0.0, 1.8),
			randf_range(0.35, 0.8), EMBER * FIRE_TINT)
	if randf() < 0.4:
		fx.emit_streak(&"embers", place * chain.along_chain(randf_range(0.55, 1.0)), 0.035, 0.1, along * randf_range(1.0, 4.0) + Vector3.UP * randf_range(0.0, 1.5),
				randf_range(0.25, 0.5), EMBER * FIRE_TINT)
	var under := place * Vector3(to.x, 0.0, to.z)
	if randf() < (0.7 if low else 0.15):
		fx.emit(&"dust", under + Vector3.UP * 0.15, Vector2.ONE * randf_range(0.7, 1.3), along * randf_range(1.5, 4.0) + Vector3.UP * 0.4,
				randf_range(0.4, 0.8), randf_range(-1.2, 1.2))
	if low and randf() < 0.4:
		fx.emit(&"debris", under + Vector3.UP * 0.15, Vector2.ONE * randf_range(0.05, 0.13), along * randf_range(2.0, 7.0) + out * randf_range(0.0, 3.0) + Vector3.UP * randf_range(1.0, 4.0),
				randf_range(0.6, 1.0), randf_range(-14.0, 14.0), PowerFx.ROCK)


## A blade or its chain lashes an enemy at `at`, out from the hero, going along: sparks, chips and a lick of fire.
static func hit(at: Vector3, out: Vector3, along: Vector3) -> void:
	var fx := PowerFx.node()
	var chest := at + Vector3.UP * 1.05
	fx.emit(&"flash", chest, Vector2.ONE * 0.8, Vector3.ZERO, 0.08, 0.0, Color(1.0, 0.75, 0.5, 0.6))
	for i in 5:
		fx.emit_streak(&"sparks", chest + PowerFx.jitter(0.2), 0.045, 0.4, along * randf_range(5.0, 11.0) + out * randf_range(0.0, 3.5) + Vector3.UP * randf_range(0.0, 4.0),
				randf_range(0.14, 0.3), SPARK)
	for i in 2:
		fx.emit(&"chips", chest, Vector2.ONE * randf_range(0.1, 0.2), along * randf_range(2.0, 6.0) + Vector3.UP * randf_range(1.5, 4.0),
				0.9, randf_range(-9.0, 9.0), CHIP)
	fx.emit(&"fire", chest, Vector2.ONE * randf_range(0.5, 0.8), along * 1.5 + Vector3.UP * 0.5, 0.3, randf_range(-1.0, 1.0), FIRE_TINT)
