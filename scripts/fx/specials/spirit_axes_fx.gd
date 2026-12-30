class_name SpiritAxesFx
extends Node3D
## Spirit Axes' look: the hero's own axes go up in pale wisps and a ghost of one, twice as big, grows in each
## hand. Thrown (fly()), each is bigger still and spins flat like a millwheel, a wheel of cold blue light about it
## and shades of itself left hanging behind it, and the air it sweeps round ahead of him shows in a great crescent,
## until it frays away. Then his own axes are back in a flash. It frees itself once the move is over.

const CLIP := &"Spirit_Axes"
const SPIRIT := Color(0.42, 0.72, 1.0)
const CORE := Color(0.86, 0.95, 1.0)
## The light in the air (its streaks and motes glow, so it's deeper than what shows).
const AIR := Color(0.14, 0.34, 0.95)
const TRAIL_EDGE := Color(0.62, 0.86, 1.0)
const HAZE := Color(0.5, 0.76, 1.0, 0.55)
## How the swings that hurl them hang in the air (SwordSwingFx.LOOKS), and how wide (m, radians).
const SWEEP := {"color": Color(0.14, 0.38, 0.95), "edge": Color(0.74, 0.92, 1.0), "bright": 1.2, "tail": 1.0, "linger": 0.2, "line": 2.0, "body": 1.5,
		"inner": 0.1, "torn": 0.6, "wind": 0.6}
const SWEEP_REACH := 2.4
const SWEEP_ARC := 1.2
## A ghost's blade is so much broader and thicker than the axe's own.
const BROAD := Vector3(1.12, 1.0, 0.85)
## In the air: how big it is (times the axe), how often it spins round in a second, how high it flies (m), how far
## it's banked (radians), and where along its haft it spins about (the model's m).
const SIZE := 3.6
const SPIN := 4.0
const HEIGHT := 1.05
const BANK := 0.2
const BALANCE := 0.15
## How long (s) the wheel of light about it hangs in the air and how far it turns (radians) between two rows of it; the
## same for the crescent it sweeps, which goes so far out past its middle (m); and from which share of its flight on it
## all frays away.
const WHEEL_TIME := 0.24
const WHEEL_STEP := 0.15
const SWATH_TIME := 0.42
const SWATH_STEP := 0.08
const SWATH_OUT := 1.25
const FRAY_FROM := 0.74
## It leaves a shade of itself behind every so often (s), which goes in so long (s).
const SHADE_EVERY := 0.06
const SHADE_TIME := 0.26
## How long the ghosts in his hands take to go when the move is broken off (s).
const BROKEN := 0.12

var _player: Player
var _moments: Dictionary
var _own: Array[MeshInstance3D] = []
var _ghosts: Array[MeshInstance3D] = []
## How much of each is frayed away (0..1).
var _frayed: Array[float] = [1.0, 1.0]
var _light: OmniLight3D
var _was_there := true


## player starts the move (moments: its StrikeMoves.SPECIALS).
static func start(player: Player, moments: Dictionary) -> void:
	var fx := SpiritAxesFx.new()
	fx._player = player
	fx._moments = moments
	PowerFx.node().add_child(fx)
	var cuts: Array = moments["cuts"]
	for i in cuts.size():
		player.trail_cut(CLIP, cuts[i], SWEEP, SWEEP_REACH, SWEEP_ARC, -SWEEP_ARC if i == 0 else SWEEP_ARC)


## An axe thrown by a hero who stands at `from` flies the way of path (a share of its flight to where its middle is on the
## ground) for seconds: it leaves his hand with its head toward `head` and spins to the left (sense 1) or to the right (-1).
static func fly(from: Vector3, path: Callable, seconds: float, head: Vector3, sense: float) -> void:
	var fx := PowerFx.node()
	var big := SIZE * HeroLook.SCALE
	var shape := PropLook.item_mesh(HeroLook.weapon_worn())
	var ghost := _ghost(shape, 0.5, 3.0)
	ghost.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	fx.add_child(ghost)
	var here: Vector3 = path.call(0.0)
	var lamp := fx.light(here + Vector3.UP * HEIGHT, SPIRIT, 0.0, 8.0)
	var wheel := SweepTrail.start(here, 12.0, WHEEL_TIME, AIR, TRAIL_EDGE, 2.4)
	var swath := SweepTrail.start(here, 12.0, SWATH_TIME, AIR, TRAIL_EDGE, 0.9)
	var arm := (shape.get_aabb().end.y - BALANCE) * big
	var last := {"share": 0.0, "shade": 0.0}
	fx.over(seconds, func(share: float) -> void:
		var before: float = last["share"]
		last["share"] = share
		var middle: Vector3 = path.call(share)
		var way := (middle - (path.call(maxf(share - 0.05, 0.0)) as Vector3)).normalized()
		var spun := (share - before) * seconds * SPIN * TAU
		var steps := maxi(ceili(spun / WHEEL_STEP), 1)
		var row := PackedVector3Array()
		row.resize(SweepTrail.LINES.size())
		var whole := 1.0 - smoothstep(FRAY_FROM, 1.0, share)
		_sweep_on(swath, from, path, before, share, seconds, whole)
		for step in range(1, steps + 1):
			var at := lerpf(before, share, float(step) / steps)
			var turns := at * seconds * SPIN
			var haft := head.rotated(Vector3.UP, turns * TAU * sense).rotated(way, BANK * sense)
			var center := (path.call(at) as Vector3) + Vector3.UP * HEIGHT
			for k in row.size():
				row[k] = center + haft * arm * SweepTrail.LINES[k]
			if whole > 0.35:
				wheel.lay(row, turns, (share - at) * seconds)
			if step == steps:
				var edge := Vector3.UP.rotated(way, BANK * sense).cross(haft) * sense
				ghost.global_transform = Transform3D(Basis(edge, haft, edge.cross(haft)).scaled_local(BROAD * big), center - haft * BALANCE * big)
				_shed(fx, center + haft * arm * randf_range(-0.6, 1.0), way, whole)
		_dissolve(ghost, 1.0 - whole)
		if (share - float(last["shade"])) * seconds >= SHADE_EVERY and whole > 0.5:
			last["shade"] = share
			_leave_shade(fx, shape, ghost.global_transform)
		lamp.global_position = middle + Vector3.UP * HEIGHT
		lamp.light_energy = 4.2 * whole * randf_range(0.88, 1.1)
		_stir(fx, middle, way, arm * whole)
	, func() -> void:
		wheel.end()
		swath.end()
		ghost.queue_free()
		lamp.queue_free())


## Draws the crescent an axe sweeps about the hero (at `from`) on from one share of its flight to another.
static func _sweep_on(swath: SweepTrail, from: Vector3, path: Callable, before: float, share: float, seconds: float, whole: float) -> void:
	var one := (path.call(before) as Vector3) - from
	var other := (path.call(share) as Vector3) - from
	var steps := maxi(ceili(one.angle_to(other) / SWATH_STEP), 1)
	var row := PackedVector3Array()
	row.resize(SweepTrail.LINES.size())
	if whole < 0.2:
		return
	for step in range(1, steps + 1):
		var at := lerpf(before, share, float(step) / steps)
		var out := (path.call(at) as Vector3) - from
		var far := out.length() + SWATH_OUT
		out = out.normalized()
		for k in row.size():
			row[k] = from + out * far * SweepTrail.LINES[k] + Vector3.UP * HEIGHT * 0.7
		swath.lay(row, atan2(out.x, out.z) / TAU, (share - at) * seconds)


## A shade of the axe as it was there, which soon goes.
static func _leave_shade(fx: PowerFx, shape: Mesh, place: Transform3D) -> void:
	var shade := _ghost(shape, 0.16, 1.6)
	fx.add_child(shade)
	shade.global_transform = place
	fx.over(SHADE_TIME, func(progress: float) -> void: _dissolve(shade, lerpf(0.25, 1.0, progress)), shade.queue_free)


## A ghost of an axe, not there yet: how solid it looks (0..1) and how bright.
static func _ghost(shape: Mesh, solid := 0.12, bright := 2.2) -> MeshInstance3D:
	var ghost := MeshInstance3D.new()
	ghost.mesh = shape
	var seen := ShaderMaterial.new()
	seen.shader = DeathFx.GHOST
	seen.render_priority = 5
	seen.set_shader_parameter("noise", PowerFx.noise_texture())
	seen.set_shader_parameter("color", SPIRIT)
	seen.set_shader_parameter("intensity", bright)
	seen.set_shader_parameter("solid", solid)
	# Its first pass only hides what lies behind the ghost's front.
	var depth := ShaderMaterial.new()
	depth.shader = DeathFx.GHOST_DEPTH
	depth.render_priority = 4
	depth.set_shader_parameter("noise", PowerFx.noise_texture())
	depth.next_pass = seen
	ghost.material_override = depth
	ghost.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_dissolve(ghost, 1.0)
	return ghost


## How much of a ghost is frayed away (0..1).
static func _dissolve(ghost: MeshInstance3D, frayed: float) -> void:
	ghost.visible = frayed < 1.0
	for material: ShaderMaterial in [ghost.material_override, ghost.material_override.next_pass]:
		material.set_shader_parameter("dissolve", frayed)


## Wisps and motes that a whirling axe leaves behind, the more the less of it is left.
static func _shed(fx: PowerFx, at: Vector3, way: Vector3, whole: float) -> void:
	for i in 1 + roundi(2.0 * (1.0 - whole)):
		fx.emit(&"motes", at + PowerFx.jitter(0.2), Vector2.ONE * randf_range(0.07, 0.16), way * randf_range(0.5, 3.0) + PowerFx.jitter(0.7) + Vector3.UP * randf_range(0.3, 1.6),
				randf_range(0.35, 0.75), 0.0, AIR)
	if randf() < 0.5:
		fx.emit_streak(&"wisps", at, 0.04, 0.5, way * randf_range(3.0, 8.0) + PowerFx.jitter(1.0), randf_range(0.18, 0.34), AIR)
	if randf() < 0.3 + 0.4 * (1.0 - whole):
		fx.emit(&"mist", at, Vector2.ONE * randf_range(0.6, 1.0), way * 1.5 + Vector3.UP * 0.5, randf_range(0.4, 0.7), randf_range(-1.0, 1.0), HAZE)


## The dust an axe raises from the ground under it, out to `out` m from its middle.
static func _stir(fx: PowerFx, middle: Vector3, way: Vector3, out: float) -> void:
	if randf() < 0.7:
		var off := Vector3.FORWARD.rotated(Vector3.UP, randf() * TAU) * out * randf_range(0.4, 1.0)
		fx.emit(&"dust", middle + off + Vector3.UP * 0.15, Vector2.ONE * randf_range(0.7, 1.2), way * randf_range(1.0, 3.5) + off * 0.8 + Vector3.UP * randf_range(0.2, 0.7),
				randf_range(0.45, 0.8), randf_range(-1.0, 1.0))


func _ready() -> void:
	_own = _player.weapons()
	for weapon in _own:
		var ghost := _ghost(weapon.mesh)
		ghost.transform = weapon.transform
		weapon.get_parent().add_child(ghost)
		_ghosts.append(ghost)
	_light = PowerFx.node().light(_player.global_position + Vector3.UP, SPIRIT, 0.0, 6.5)


func _exit_tree() -> void:
	for weapon in _own:
		if is_instance_valid(weapon):
			weapon.visible = WeaponLibrary.is_pair(HeroLook.weapon_worn()) or weapon == _own[0]
	for ghost in _ghosts:
		if is_instance_valid(ghost):
			ghost.queue_free()
	if is_instance_valid(_light):
		_light.queue_free()


func _process(delta: float) -> void:
	if not is_instance_valid(_player):
		queue_free()
		return
	var time := _player.animator.time_in(CLIP)
	var there := time < float(_moments["gone"]) or time >= float(_moments["own"])
	if there != _was_there:
		_was_there = there
		for weapon in _own:
			weapon.visible = there
			_change(weapon, there and time >= 0.0)
	var growing: Vector2 = _moments["ghosts"]
	var bright := 0.0
	for i in _ghosts.size():
		if time < 0.0:
			_frayed[i] = minf(_frayed[i] + delta / BROKEN, 1.0)
		else:
			# Thrown, it's fly()'s.
			_frayed[i] = 1.0 - smoothstep(growing.x, growing.y, time) if time < float(_moments["cuts"][i]["hit"]) else 1.0
		var left := 1.0 - _frayed[i]
		_ghosts[i].scale = BROAD * float(_moments["ghost_size"]) * (0.55 + 0.45 * left)
		_dissolve(_ghosts[i], _frayed[i])
		if left > bright:
			bright = left
			_light.global_position = _head(i)
	_light.light_energy = 2.4 * bright * randf_range(0.9, 1.1)
	if time < 0.0 and bright <= 0.0:
		queue_free()


## Where the head of a ghost is.
func _head(i: int) -> Vector3:
	return _ghosts[i].global_transform * (Vector3.UP * _ghosts[i].mesh.get_aabb().end.y * 0.85)


## One of his own axes goes, or is back in his hand (back).
func _change(weapon: MeshInstance3D, back: bool) -> void:
	var fx := PowerFx.node()
	var hand := weapon.global_position
	var tip := weapon.global_transform * (Vector3.UP * weapon.mesh.get_aabb().end.y)
	if back:
		fx.emit(&"glint", hand.lerp(tip, 0.85), Vector2.ONE * 1.9, Vector3.ZERO, 0.2, 0.0, CORE)
	for i in 9:
		var at := hand.lerp(tip, randf())
		var way := PowerFx.jitter(1.0).normalized() * randf_range(0.5, 0.9)
		if back:
			# What went out of it comes back into it.
			fx.emit_streak(&"wisps", at + way, 0.04, 0.4, -way / 0.2, 0.18, AIR)
		fx.emit(&"motes", at, Vector2.ONE * randf_range(0.07, 0.16), way * 0.8 + Vector3.UP * randf_range(0.2, 1.6), randf_range(0.35, 0.8), 0.0, AIR)
	if not back:
		fx.emit(&"mist", hand.lerp(tip, 0.6), Vector2.ONE * 0.6, Vector3.UP * 0.6, 0.6, 0.6, HAZE)


## A ghostly axe goes through an enemy at `at` the flat way it flies.
static func hit(at: Vector3, away: Vector3) -> void:
	var fx := PowerFx.node()
	var chest := at + Vector3.UP * 1.05
	fx.emit(&"glint", chest, Vector2.ONE * 1.9, Vector3.ZERO, 0.15, 0.0, CORE)
	for i in 7:
		var way := (away * randf_range(3.5, 7.5)).rotated(Vector3.UP, randf_range(-0.7, 0.7)) + Vector3.UP * randf_range(0.4, 3.0)
		fx.emit_streak(&"wisps", chest + PowerFx.jitter(0.2), 0.05, 0.6, way, randf_range(0.14, 0.28), AIR)
	fx.emit(&"mist", chest, Vector2.ONE * randf_range(0.8, 1.2), away * 1.5 + Vector3.UP * 0.4, randf_range(0.4, 0.7), randf_range(-1.0, 1.0),
			Color(0.6, 0.82, 1.0, 0.7))
	fx.debris(at + Vector3.UP * 0.9, 4, Vector2(0.06, 0.14), Vector2(1.5, 4.0), Vector2(1.5, 3.5), SwordSwingFx.BONE, 0.8)
