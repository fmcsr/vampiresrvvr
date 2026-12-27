class_name BloodBondFx
extends Node3D
## Blood Bond's look: two heartbeats run out over the ground as the bond opens, and the weapon in the hero's hand turns
## the red of blood and drips. Whoever he strikes bleeds light: thin threads tear out of the wound, bend through the air
## and run into his chest, which flushes as they arrive. When the bond ends the red drains off the weapon; Blood Debt
## throws all of it back out of him, to everyone around.
## open() starts it, draw_from() draws threads out of an enemy, close() ends it.

const BLOOD := Color(0.62, 0.012, 0.012)
const BRIGHT := Color(1.0, 0.13, 0.08)
const BLADE := preload("res://shaders/fx/blood_blade.gdshader")
const THREAD := preload("res://shaders/fx/blood_thread.gdshader")
const PULSE := preload("res://shaders/fx/heartbeat.gdshader")
## How long a thread takes from the wound to his chest (s). It's gone TAIL times as long after it set out.
const TRAVEL := 0.34
const TAIL := 1.8
## How many threads can be in the air at once, how many each wound gives, and how wide they are (m).
const THREADS := 96
const PER_WOUND := 2
const WIDTH := Vector2(0.045, 0.085)
## Pieces a thread is made of.
const PIECES := 22
const HEART := 1.25
const FILLING := 0.4
const DRAINING := 0.6
## The heartbeats: when each starts (s), how far it runs (m) and how bright it is.
const BEATS: Array[Vector3] = [Vector3(0.0, 2.0, 0.35), Vector3(0.24, 3.2, 0.5)]

static var _ribbon: ArrayMesh

var _player: Player
var _seconds := 0.0
var _time := 0.0
var _closing := -1.0
## How flushed he still is from the last blood that came in (0..1).
var _flush := 0.0
var _blade: ShaderMaterial
var _lamp: OmniLight3D
var _threads: MultiMesh
var _thread: ShaderMaterial
var _next := 0
## When the threads now in the air arrive.
var _arrivals: Array[float] = []


static func open(player: Player, seconds: float) -> BloodBondFx:
	var bond := BloodBondFx.new()
	bond._player = player
	bond._seconds = seconds
	PowerFx.node().add_child(bond)
	return bond


func _ready() -> void:
	var fx := PowerFx.node()
	_blade = ShaderMaterial.new()
	_blade.shader = BLADE
	_blade.set_shader_parameter("noise", PowerFx.noise_texture())
	_player.cover_weapon(_blade)
	_lamp = fx.light(_heart(), BRIGHT, 0.0, 4.0)
	_hang_threads()
	for beat in BEATS:
		fx.create_tween().tween_callback(_beat.bind(fx, _player.global_position, beat.y, beat.z)).set_delay(maxf(beat.x, 0.001))
	fx.gather(_heart, 1.5, 0.35, &"wisps", BLOOD, 1.2)


func _exit_tree() -> void:
	if is_instance_valid(_player):
		_player.bare_weapon(_blade)
	if is_instance_valid(_lamp):
		_lamp.queue_free()


## One heartbeat, a ring of red light running out over the ground.
static func _beat(fx: PowerFx, at: Vector3, radius: float, brightness: float) -> void:
	var ring := fx.ground(PULSE, at, Vector3.FORWARD, radius + 0.6, PI, 1, {"radius": 0.4, "amount": 0.0, "color": BRIGHT, "brightness": brightness})
	fx.over(0.5, func(progress: float) -> void:
		ring.set_shader_parameter("radius", lerpf(0.4, radius, 1.0 - pow(1.0 - progress, 2.0)))
		ring.set_shader_parameter("amount", smoothstep(0.0, 0.1, progress) * (1.0 - progress))
	, PowerFx.node_of(ring).queue_free)


## One mesh for every thread: the shader lays each of them out (blood_thread.gdshader).
func _hang_threads() -> void:
	_thread = ShaderMaterial.new()
	_thread.shader = THREAD
	_thread.render_priority = 6
	_thread.set_shader_parameter("noise", PowerFx.noise_texture())
	_thread.set_shader_parameter("travel", TRAVEL)
	_thread.set_shader_parameter("tail", TAIL)
	_threads = MultiMesh.new()
	_threads.transform_format = MultiMesh.TRANSFORM_3D
	_threads.use_colors = true
	_threads.use_custom_data = true
	_threads.mesh = _strip()
	_threads.instance_count = THREADS
	for i in THREADS:
		_threads.set_instance_transform(i, Transform3D.IDENTITY)
		_threads.set_instance_custom_data(i, Color(0.0, 0.0, 0.0, -9.0))
		_threads.set_instance_color(i, Color.BLACK)
	var node := MultiMeshInstance3D.new()
	node.multimesh = _threads
	node.material_override = _thread
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.custom_aabb = AABB(Vector3(-24.0, -2.0, -24.0), Vector3(48.0, 8.0, 48.0))
	add_child(node)


## A strip of PIECES pieces: UV.x runs along it, UV.y across.
static func _strip() -> ArrayMesh:
	if _ribbon == null:
		var tool := SurfaceTool.new()
		tool.begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
		for i in PIECES + 1:
			for side in 2:
				tool.set_uv(Vector2(float(i) / PIECES, side))
				tool.add_vertex(Vector3(float(i) / PIECES, side, 0.0))
		_ribbon = tool.commit()
	return _ribbon


func _heart() -> Vector3:
	return _player.get_global_transform_interpolated().origin + Vector3.UP * HEART if is_instance_valid(_player) else global_position


## An enemy standing at `at` was struck: its blood sets out.
func draw_from(at: Vector3) -> void:
	var wound := at + Vector3.UP * 1.1
	for i in PER_WOUND:
		_send(wound + PowerFx.jitter(0.22), _time + 0.05 * i, false)
	_arrivals.append(_time + TRAVEL)
	PowerFx.node().spray(&"wisps", wound, 3, Vector2(0.6, 2.2), Vector2(0.8, 2.6), 0.03, 0.22, Vector2(0.2, 0.4), BLOOD)


## One thread between his chest and at: from there to him, or out of him (out).
func _send(at: Vector3, when: float, out: bool) -> void:
	_threads.set_instance_custom_data(_next, Color(at.x, at.y, at.z, when))
	# How far it bends to its side and up, how wide it is, and which way it runs.
	_threads.set_instance_color(_next, Color(randf(), randf(), randf_range(WIDTH.x, WIDTH.y), 1.0 if out else 0.0))
	_next = (_next + 1) % THREADS


## The bond ends; with a radius, what it drew bursts out of him that far (m).
func close(burst_radius := 0.0) -> void:
	_closing = 0.0
	if burst_radius <= 0.0:
		return
	var fx := PowerFx.node()
	var center := _heart()
	_flush = 1.0
	for i in 26:
		var out := Vector3.FORWARD.rotated(Vector3.UP, (i + randf_range(-0.4, 0.4)) * TAU / 26.0)
		_send(center + out * burst_radius * randf_range(0.7, 1.05) - Vector3.UP * randf_range(0.5, 1.1), _time, true)
		if i % 2 == 0:
			fx.emit_streak(&"wisps", center, 0.05, 0.7, out * burst_radius * randf_range(2.0, 3.2), 0.4, BLOOD)
	fx.flare(center, BRIGHT, 3.0, burst_radius * 1.6, 0.4)
	_beat(fx, _player.global_position, burst_radius, 0.8)


func _process(delta: float) -> void:
	_time += delta
	if not is_instance_valid(_player):
		queue_free()
		return
	if _closing >= 0.0:
		_closing += delta
		if _closing > maxf(DRAINING, TRAVEL * TAIL):
			queue_free()
			return
	var heart := _heart()
	global_position = heart
	_thread.set_shader_parameter("now", _time)
	_thread.set_shader_parameter("heart", heart)
	while not _arrivals.is_empty() and _arrivals[0] <= _time:
		_arrivals.pop_front()
		_flush = minf(_flush + 0.4, 1.0)
	_flush = move_toward(_flush, 0.0, delta * 2.4)
	var heat := clampf(_time / FILLING, 0.0, 1.0) * (1.0 - clampf(_closing / DRAINING, 0.0, 1.0))
	_blade.set_shader_parameter("heat", heat)
	_blade.set_shader_parameter("beat", maxf(_flush, pow(maxf(sin(_time * 5.2), 0.0), 6.0) * 0.6))
	_lamp.global_position = heart
	_lamp.light_energy = heat * (0.5 + 0.1 * sin(_time * 7.0)) + 2.2 * _flush
	if _closing < 0.0:
		_drip(delta)


## Drops falling off the weapon.
func _drip(delta: float) -> void:
	for weapon in _player.weapons():
		if weapon.visible and randf() < 9.0 * delta:
			var at := weapon.global_transform * Vector3(0.0, randf_range(0.2, weapon.get_aabb().end.y), 0.0)
			PowerFx.node().emit_streak(&"sparks", at, 0.03, 0.10, Vector3.DOWN * 0.4 + PowerFx.jitter(0.25), 0.45, BLOOD)
