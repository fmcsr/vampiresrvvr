class_name WhirlwindFx
extends Node3D
## Whirlwind's look: the blade on the chain (ChainBlade) flies red-hot and tears a ring of fire through the air
## behind it. Flames and embers come off it and off the links nearest to it, its light sweeps over the crowd, the
## ground under its way is scorched, and the weapon turns into the chain and back white-hot; broken off, the chain's
## links fly apart. Blood Storm is a deep red, and draws the healing from each enemy hit into the hero. It
## burns out by itself once the chain is gone.

const FIRE := Color(1.0, 0.16, 0.04)
const FIRE_EDGE := Color(1.0, 0.55, 0.22)
const FIRE_TINT := Color(1.0, 0.66, 0.46)
const BLOOD := Color(0.85, 0.01, 0.04)
const BLOOD_EDGE := Color(1.0, 0.26, 0.22)
const BLOOD_TINT := Color(1.0, 0.24, 0.27)
const SPARK := Color(1.0, 0.72, 0.42)
const EMBER := Color(1.0, 0.5, 0.22)
const CHIP := Color(0.62, 0.57, 0.46)
## Links torn from the chain: dark iron, hot (see PowerFx's debris).
const IRON := Color(0.12, 0.1, 0.095, 0.3)
## How long (s) the fire hangs behind the blade, and how far round (radians) apart its way is measured.
const TRAIL_TIME := 0.36
const TRAIL_STEP := 0.075
## The lines the trail is woven on, as shares of the way out to the blade's point: the inner ones run along
## where the chain was, which goes ahead of its blade.
const TRAIL_LINES: Array[float] = [0.28, 0.46, 0.66, 0.86, 1.0, 1.14]
## How long (s) the weapon takes to cool after it has changed white-hot, and the loose end of the trail (samples).
const FLASH_TIME := 0.22
const LOOSE := 7
const COOLING := 1.6

var _chain: ChainBlade
var _player: Player
var _reach := 4.4
var _color := FIRE
var _edge := FIRE_EDGE
var _tint := FIRE_TINT
var _time := 0.0
var _trail := ArrayMesh.new()
var _trail_look: ShaderMaterial
## Where the blade's point has been: places (this node's space), how far round (radians), and when (s).
var _places := PackedVector3Array()
var _turns := PackedFloat32Array()
var _times := PackedFloat32Array()
## Where the trail's lines run next to the blade's point: how far round ahead of it (radians), how much higher (m).
var _leads: Array[Vector2] = []
var _was_out := false
var _was_lash := false
## How long the trail has hung without a blade drawing it on (s).
var _loose := 0.0
var _flashed := -1.0
var _light: OmniLight3D
var _scorch: ShaderMaterial


## The look of the chain player whirls; blood: Blood Storm's.
static func whirl(player: Player, chain: ChainBlade, blood := false) -> WhirlwindFx:
	var fx := WhirlwindFx.new()
	fx._player = player
	fx._chain = chain
	fx._reach = chain.reach
	if blood:
		fx._color = BLOOD
		fx._edge = BLOOD_EDGE
		fx._tint = BLOOD_TINT
	PowerFx.node().add_child(fx)
	return fx


func _ready() -> void:
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_leads.resize(TRAIL_LINES.size())
	_trail_look = ShaderMaterial.new()
	_trail_look.shader = PowerFx.WHIRL
	_trail_look.render_priority = 5
	_trail_look.set_shader_parameter("noise", PowerFx.noise_texture())
	_trail_look.set_shader_parameter("color", _color)
	_trail_look.set_shader_parameter("edge_color", _edge)
	_trail_look.set_shader_parameter("seed", randf())
	var ribbon := MeshInstance3D.new()
	ribbon.mesh = _trail
	ribbon.material_override = _trail_look
	ribbon.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	ribbon.custom_aabb = AABB(Vector3(-1.0, 0.0, -1.0) * _reach * 1.3, Vector3(2.6, 0.0, 2.6) * _reach + Vector3.UP * 3.0)
	add_child(ribbon)
	_light = PowerFx.node().light(_player.global_position + Vector3.UP, _color.lerp(_edge, 0.3), 0.0, 6.0)
	_chain.moved.connect(_follow)
	_chain.broken.connect(_fall_apart)


func _process(delta: float) -> void:
	_time += delta
	if is_instance_valid(_chain) and not _chain.is_queued_for_deletion():
		return
	# The chain is gone: what hangs in the air burns out, and the ground cools.
	if _scorch:
		_cool()
	_loose += delta
	_light.light_energy = move_toward(_light.light_energy, 0.0, delta * 14.0)
	_age_trail()
	_draw_trail()
	if _places.is_empty() and _light.light_energy <= 0.0:
		_light.queue_free()
		queue_free()


## The chain has been laid for this frame.
func _follow() -> void:
	if not is_inside_tree():
		return
	var delta := get_process_delta_time()
	var place := _chain.get_global_transform_interpolated()
	global_transform = place
	if _chain.is_out != _was_out:
		_was_out = _chain.is_out
		_change(place)
	if _chain.is_lash and not _was_lash:
		_scorch_ground(0.9)
	elif _was_lash and not _chain.is_lash:
		_crack(place)
	_was_lash = _chain.is_lash
	var flash := clampf(1.0 - (_time - _flashed) / FLASH_TIME, 0.0, 1.0) if _flashed >= 0.0 else 0.0
	_chain.set_glow(_color, _edge, flash)
	_age_trail()
	if _chain.is_out and not _chain.is_reeling:
		var before := _places[0] if not _places.is_empty() else _chain.point
		_trace()
		_loose = 0.0
		_burn(place, before, _chain.point)
		_light.global_position = place * (_chain.point * Vector3(0.7, 1.0, 0.7) + Vector3.UP * 0.5)
		_light.light_energy = 3.2 * _chain.out * randf_range(0.85, 1.1)
	else:
		_loose += delta
		_light.light_energy = move_toward(_light.light_energy, 0.0, delta * 14.0)
		if _chain.is_out:
			_light.global_position = place * (_chain.point + Vector3.UP * 0.5)
			PowerFx.node().emit(&"fire", place * _chain.point, Vector2.ONE * randf_range(0.3, 0.5), Vector3.UP * 0.6, randf_range(0.16, 0.26), randf_range(-1.5, 1.5), _tint)
	_draw_trail()


## The weapon turns into the chain, or back: it glows white-hot, and sparks fly all along it.
func _change(place: Transform3D) -> void:
	_flashed = _time
	var fx := PowerFx.node()
	var from := place * _chain.hand
	var to := place * _chain.point
	fx.emit(&"flash", from.lerp(to, 0.5), Vector2.ONE * 1.5, Vector3.ZERO, 0.1, 0.0, Color(_edge, 0.55))
	for i in 16:
		var at := from.lerp(to, randf())
		fx.emit_streak(&"sparks", at, 0.04, 0.3, PowerFx.jitter(4.5) + Vector3.UP * randf_range(0.5, 3.5), randf_range(0.15, 0.35), SPARK)
	for i in 5:
		fx.emit(&"fire", from.lerp(to, i / 4.0), Vector2.ONE * randf_range(0.35, 0.6), Vector3.UP * 0.6, 0.26, randf_range(-1.0, 1.0), _tint)
	if _chain.is_out and not _player.walks_whirling():
		_scorch_ground(0.45)


## Broken off: the links fly apart the way the chain went, red-hot, and the weapon in his hand still glows for
## a blink.
func _fall_apart() -> void:
	var fx := PowerFx.node()
	var place := _chain.get_global_transform_interpolated()
	for i in 26:
		var share := (i + randf()) / 26.0
		var at := _chain.along_chain(share)
		var way := (place.basis * Vector3(at.z, 0.0, -at.x)).normalized() * lerpf(0.5, 6.0, share) * randf_range(0.3, 1.0)
		way += PowerFx.jitter(0.8) + Vector3.UP * randf_range(-0.5, 1.8)
		fx.emit(&"debris", place * at, Vector2.ONE * randf_range(0.05, 0.1), way, randf_range(0.5, 0.95), randf_range(-14.0, 14.0), IRON)
		if i % 2 == 0:
			fx.emit_streak(&"sparks", place * at, 0.035, 0.22, way * 1.4, randf_range(0.15, 0.3), SPARK)
	fx.emit(&"flash", place * _chain.hand, Vector2.ONE * 1.1, Vector3.ZERO, 0.1, 0.0, Color(_edge, 0.5))
	fx.emit(&"fire", place * _chain.point, Vector2.ONE * 0.8, Vector3.UP * 0.8, 0.3, randf_range(-1.0, 1.0), _tint)


## The lash is over: the blade snaps back with a crack like a whip's.
func _crack(place: Transform3D) -> void:
	var fx := PowerFx.node()
	var at := place * _chain.point
	var out := (place.basis * Vector3(_chain.point.x, 0.0, _chain.point.z)).normalized()
	var way := Vector3(out.z, 0.0, -out.x)
	fx.emit(&"flash", at, Vector2.ONE * 1.9, Vector3.ZERO, 0.1, 0.0, Color(_edge, 0.8))
	for i in 18:
		fx.emit_streak(&"sparks", at, 0.05, 0.45, way * randf_range(3.0, 13.0) + out * randf_range(-2.0, 7.0) + Vector3.UP * randf_range(-0.5, 4.5),
				randf_range(0.16, 0.36), SPARK)
	for i in 5:
		fx.emit(&"fire", at + PowerFx.jitter(0.25), Vector2.ONE * randf_range(0.6, 1.1), way * randf_range(1.0, 3.5) + Vector3.UP * randf_range(0.4, 1.4),
				randf_range(0.25, 0.42), randf_range(-1.5, 1.5), _tint)
	for i in 5:
		fx.emit(&"dust", Vector3(at.x, place.origin.y + 0.2, at.z) + PowerFx.jitter(0.4), Vector2.ONE * randf_range(0.9, 1.6),
				way * randf_range(1.0, 4.0) + out * randf_range(0.0, 2.0) + Vector3.UP * 0.4, randf_range(0.5, 0.9), randf_range(-1.0, 1.0))


## Scorches the ground under the blade's way, or heats up what's scorched already.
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


## Notes where the blade's point has been since the last frame.
func _trace() -> void:
	var point := _chain.point
	if _places.is_empty():
		_places.append(point)
		_turns.append(_chain.turned)
		_times.append(_time)
		return
	var last := _places[0]
	var turned := _chain.turned - _turns[0]
	var steps := maxi(ceili(turned / TRAIL_STEP), 1)
	var last_out := Vector2(last.x, last.z).length()
	var now_out := Vector2(point.x, point.z).length()
	var last_turn := _turns[0]
	var last_time := _times[0]
	# (How far round the point itself is: it isn't quite where the chain is while that's still short.)
	var from := atan2(last.x, last.z)
	var way := wrapf(atan2(point.x, point.z) - from, -0.6, TAU - 0.6)
	for i in range(1, steps + 1):
		var share := float(i) / steps
		_places.insert(0, ChainBlade.way(from + way * share) * lerpf(last_out, now_out, share) + Vector3.UP * lerpf(last.y, point.y, share))
		_turns.insert(0, last_turn + turned * share)
		_times.insert(0, lerpf(last_time, _time, share))


func _age_trail() -> void:
	var kept := _times.size()
	while kept > 0 and _time - _times[kept - 1] > TRAIL_TIME:
		kept -= 1
	_places.resize(kept)
	_turns.resize(kept)
	_times.resize(kept)


func _draw_trail() -> void:
	_trail.clear_surfaces()
	var count := _places.size()
	if count < 2:
		return
	var lines := TRAIL_LINES.size()
	if is_instance_valid(_chain) and _chain.is_out and not _chain.is_reeling:
		var out := Vector2(_chain.point.x, _chain.point.z).length()
		for k in lines:
			_leads[k] = _chain.lead_at(out * TRAIL_LINES[k]) - Vector2(0.0, _chain.point.y) if TRAIL_LINES[k] < 1.0 else Vector2.ZERO
	var vertices := PackedVector3Array()
	var uvs := PackedVector2Array()
	var rounds := PackedVector2Array()
	vertices.resize(count * lines)
	uvs.resize(count * lines)
	rounds.resize(count * lines)
	for i in count:
		var place := _places[i]
		var age := clampf((_time - _times[i]) / TRAIL_TIME, 0.0, 1.0)
		# Where the blade has left it, its end thins out.
		var there := 1.0 if _loose <= 0.0 else lerpf(1.0, clampf(float(i) / LOOSE, 0.0, 1.0), minf(_loose * 20.0, 1.0))
		for k in lines:
			var at := place.rotated(Vector3.UP, _leads[k].x) * TRAIL_LINES[k]
			vertices[i * lines + k] = Vector3(at.x, place.y + _leads[k].y, at.z)
			uvs[i * lines + k] = Vector2(age, TRAIL_LINES[k])
			rounds[i * lines + k] = Vector2((_turns[i] + _leads[k].x) / TAU, there)
	var indices := PackedInt32Array()
	indices.resize((count - 1) * (lines - 1) * 6)
	var o := 0
	for i in count - 1:
		for k in lines - 1:
			var a := i * lines + k
			for corner: int in [a, a + 1, a + lines, a + 1, a + lines + 1, a + lines]:
				indices[o] = corner
				o += 1
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_TEX_UV2] = rounds
	arrays[Mesh.ARRAY_INDEX] = indices
	_trail.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)


## Fire off the blade along the way it went this frame (from, to), and embers off the links behind it.
func _burn(place: Transform3D, from: Vector3, to: Vector3) -> void:
	var fx := PowerFx.node()
	var gone := to - from
	var length := gone.length()
	if length < 0.01:
		return
	var along := (place.basis * gone).normalized()
	var out := (place.basis * Vector3(to.x, 0.0, to.z)).normalized()
	var low := _chain.is_lash
	for i in mini(ceili(length * 2.6), 7):
		var at := place * (from + gone * randf())
		var size := randf_range(0.35, 0.85) * (1.2 if low else 1.0)
		fx.emit(&"fire", at + PowerFx.jitter(0.1), Vector2(size, size * 1.15), along * randf_range(0.5, 3.0) + Vector3.UP * randf_range(0.2, 1.0),
				randf_range(0.2, 0.42), randf_range(-2.0, 2.0), _tint)
	for i in 2:
		fx.emit_streak(&"embers", place * (from + gone * randf()), 0.04, 0.13, along * randf_range(2.0, 6.0) + out * randf_range(0.5, 3.0) + Vector3.UP * randf_range(0.0, 1.8),
				randf_range(0.35, 0.8), EMBER * _tint)
	if randf() < 0.6:
		fx.emit_streak(&"embers", place * _chain.along_chain(randf_range(0.55, 1.0)), 0.035, 0.1, along * randf_range(1.0, 4.0) + Vector3.UP * randf_range(0.0, 1.5),
				randf_range(0.25, 0.5), EMBER * _tint)
	var under := place * Vector3(to.x, 0.0, to.z)
	if randf() < (0.9 if low else 0.25):
		fx.emit(&"dust", under + Vector3.UP * 0.15, Vector2.ONE * randf_range(0.7, 1.3), along * randf_range(1.5, 4.0) + Vector3.UP * 0.4,
				randf_range(0.4, 0.8), randf_range(-1.2, 1.2))
	if low and randf() < 0.5:
		fx.emit(&"debris", under + Vector3.UP * 0.15, Vector2.ONE * randf_range(0.05, 0.13), along * randf_range(2.0, 7.0) + out * randf_range(0.0, 3.0) + Vector3.UP * randf_range(1.0, 4.0),
				randf_range(0.6, 1.0), randf_range(-14.0, 14.0), PowerFx.ROCK)


## The blade or the chain lashing an enemy at `at`: sparks and chips the way it goes, a lick of fire; with
## heal, its blood flows to the hero.
static func hit(player: Player, at: Vector3, heal := false) -> void:
	var fx := PowerFx.node()
	var out := at - player.global_position
	out.y = 0.0
	out = out.normalized() if out.length_squared() > 0.01 else Vector3.FORWARD
	var way := Vector3(out.z, 0.0, -out.x)
	var chest := at + Vector3.UP * 1.05
	fx.emit(&"flash", chest, Vector2.ONE * 0.9, Vector3.ZERO, 0.08, 0.0, Color(1.0, 0.75, 0.5, 0.7))
	for i in 6:
		var throw := (way * randf_range(5.0, 11.0) + out * randf_range(0.0, 3.5)) + Vector3.UP * randf_range(0.0, 4.0)
		fx.emit_streak(&"sparks", chest + PowerFx.jitter(0.2), 0.045, 0.4, throw, randf_range(0.14, 0.3), SPARK)
	for i in 3:
		fx.emit(&"chips", chest, Vector2.ONE * randf_range(0.1, 0.2), way * randf_range(2.0, 6.0) + Vector3.UP * randf_range(1.5, 4.0),
				0.9, randf_range(-9.0, 9.0), CHIP)
	fx.emit(&"fire", chest, Vector2.ONE * randf_range(0.6, 0.9), way * 1.5 + Vector3.UP * 0.5, 0.3, randf_range(-1.0, 1.0),
			BLOOD_TINT if heal else FIRE_TINT)
	if heal:
		for i in 3:
			var from := at + Vector3.UP * randf_range(0.6, 1.4)
			fx.emit_streak(&"wisps", from, 0.05, 0.5, (player.global_position + Vector3.UP - from) / 0.35, 0.35, BLOOD)
