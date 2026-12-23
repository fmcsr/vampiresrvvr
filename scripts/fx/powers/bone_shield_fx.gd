class_name BoneShieldFx
extends Node3D
## Bone Shield's look: the ground splits and great ribs burst out of it round the hero, standing about him like
## claws, tips turned on his enemies; they go with him, turning slowly, old and stained, a warm light in
## their edges that sets them apart from the pale bones they fight. Every blow the shield takes jolts them and
## knocks chips off, and as it wears down they break one by one. When it ends what is left crumbles; Bone
## Burst drives a thicket of bone spikes out of the ground instead.
## raise() builds it; it follows the hero until shatter().

const BONE := Color(0.62, 0.54, 0.42)
## The ribs' color, and Hardened Bone's.
const OLD_BONE := Color(0.56, 0.46, 0.33)
const HARD_BONE := Color(0.3, 0.22, 0.16)
const GLOW := Color(1.0, 0.76, 0.5)
const RIBS := 9
## How far from the hero the ribs stand (m), how tall, how far they lean out (rad), and how fast they turn (rad/s).
const ORBIT := 0.92
const HEIGHT := Vector2(1.25, 1.65)
const LEAN := Vector2(0.3, 0.5)
const TURN := 0.8
## They hang this high over the ground (m), and take this long to come up (s), one after another.
const HOVER := 0.1
const RISE := 0.2
const STAGGER := 0.018
const LOOK := {"metal": 0.0, "rough": 0.7, "spirit_color": GLOW, "spirit": 0.2, "grain": 1.6}
## Bone Burst's spikes: how many, how tall (m), and how long they stand (s).
const SPIKES := 42
const SPIKE_HEIGHT := Vector2(0.9, 2.1)
const SPIKE_STAY := 1.3
const SPIKE_LOOK := {"deep_color": Color(0.34, 0.27, 0.19), "frost_color": Color(0.7, 0.61, 0.48), "light_color": GLOW, "light": 0.16, "hoar": 1.4}

var _player: Player
var _hardened := false
var _material: ShaderMaterial
## The ribs still standing.
var _ribs: Array[Node3D] = []
var _time := 0.0
var _flush := 1.0
var _full := 1.0
var _last_shield := 0.0


## Raises the guard around player; hardened for Hardened Bone: thicker, darker ribs.
static func raise(player: Player, hardened := false) -> BoneShieldFx:
	var fx := PowerFx.node()
	var at := player.global_position
	fx.puff_ring(&"dust", at, 0.8, 9, Vector2(1.0, 1.5), 3.0, Vector2(0.8, 1.3))
	fx.debris(at, 10, Vector2(0.08, 0.2), Vector2(1.5, 3.5), Vector2(2.5, 5.0), PowerFx.ROCK, 1.4)
	fx.debris(at, 8, Vector2(0.12, 0.3), Vector2(1.0, 3.0), Vector2(3.0, 6.0), BONE, 1.4, &"chips")
	var broken := fx.ground(PowerFx.CRACKS, at, Vector3.FORWARD, 2.4, PI, 0, {"front": 0.0, "crater": 0.7, "heat": 0.0, "seed": randf() * 9.0, "gape": 1.2})
	fx.fade(broken, "front", 1.9, 0.1)
	fx.fade(broken, "fade", 1.0, 0.9, 1.6)
	fx.free_later(2.55, [broken])
	var guard := BoneShieldFx.new()
	guard._player = player
	guard._hardened = hardened
	fx.add_child(guard)
	return guard


func _ready() -> void:
	top_level = true
	global_position = _player.global_position
	_material = ShaderMaterial.new()
	_material.shader = PowerFx.CONJURED
	_material.set_shader_parameter("noise", PowerFx.noise_texture())
	for key: String in LOOK:
		_material.set_shader_parameter(key, LOOK[key])
	# Bone all through: a rib has none of the parts a sword has.
	for part: String in ["blade_color", "fitting_color", "grip_color"]:
		_material.set_shader_parameter(part, HARD_BONE if _hardened else OLD_BONE)
	if _hardened:
		_material.set_shader_parameter("rough", 0.5)
	for i in RIBS:
		var arm := Node3D.new()
		arm.rotation.y = i * TAU / RIBS
		add_child(arm)
		var rib := MeshInstance3D.new()
		rib.mesh = FxShapes.shape(FxShapes.RIBS[i % 3])
		rib.material_override = _material
		var tall := randf_range(HEIGHT.x, HEIGHT.y)
		var thick := tall * (1.75 if _hardened else 1.35)
		rib.scale = Vector3(tall, tall, thick)
		rib.position = Vector3(ORBIT, -1.4, 0.0)
		# Bowed outward, tip turned on whoever comes.
		rib.rotation = Vector3(randf_range(-0.12, 0.12), 0.0, -randf_range(LEAN.x, LEAN.y))
		rib.set_meta(&"order", i)
		arm.add_child(rib)
		_ribs.append(rib)
	_full = maxf(_player.shield, 1.0)
	_last_shield = _player.shield
	_player.shield_changed.connect(_on_shield_changed)


func _process(delta: float) -> void:
	if not is_instance_valid(_player):
		queue_free()
		return
	global_position = _player.global_position
	_time += delta
	rotation.y += TURN * delta
	for rib in _ribs:
		var i: int = rib.get_meta(&"order")
		var up := clampf((_time - i * STAGGER) / RISE, 0.0, 1.0)
		var bob := 0.04 * sin(_time * 2.3 + i * 1.7)
		rib.position.y = lerpf(-1.4, HOVER + bob, 1.0 - pow(1.0 - up, 3.0)) + 0.12 * sin(up * PI)
		rib.position.x = lerpf(rib.position.x, ORBIT, 1.0 - exp(-9.0 * delta))
	_flush = maxf(_flush - delta * 3.5, 0.0)
	_material.set_shader_parameter("flush", _flush * _flush)


func _on_shield_changed(amount: float) -> void:
	if amount > 0.0 and amount < _last_shield:
		_flush = 0.8
		for rib in _ribs:
			rib.position.x += randf_range(0.02, 0.2)
		PowerFx.node().debris(global_position + Vector3.UP * 0.9, 2, Vector2(0.1, 0.2), Vector2(2.0, 4.0), Vector2(1.5, 3.0), BONE, 1.0, &"chips")
		while _ribs.size() > maxi(ceili(amount / _full * RIBS), 2):
			_break(_ribs.pick_random())
	_full = maxf(_full, amount)
	_last_shield = amount


## One rib is struck off and falls to splinters.
func _break(rib: Node3D) -> void:
	var fx := PowerFx.node()
	var at := rib.global_position
	for i in 6:
		fx.emit(&"chips", at + Vector3.UP * randf_range(0.1, 1.0), Vector2.ONE * randf_range(0.14, 0.4), PowerFx.outward(global_position, at)
				* randf_range(0.5, 3.0) + PowerFx.jitter(1.0) + Vector3.UP * randf_range(0.5, 2.5), randf_range(1.0, 1.8), randf_range(-12.0, 12.0), BONE)
	fx.emit(&"dust", at + Vector3.UP * 0.4, Vector2.ONE * 0.9, Vector3.UP * 0.4, 0.8, randf_range(-0.8, 0.8))
	_ribs.erase(rib)
	rib.queue_free()


## The shield is gone: what stands falls to pieces, or bursts outward to burst_radius m (Bone Burst).
func shatter(burst_radius := 0.0) -> void:
	while not _ribs.is_empty():
		_break(_ribs.back())
	if burst_radius > 0.0:
		_burst(PowerFx.node(), global_position, burst_radius)
	queue_free()


## Bone spikes driven out of the ground all round, the outer ones a moment later and leaning further out.
static func _burst(fx: PowerFx, center: Vector3, radius: float) -> void:
	var places: Array[Transform3D] = []
	var delays: Array[float] = []
	for i in SPIKES:
		var outer := i % 5 < 3
		var share := randf_range(0.66, 0.95) if outer else randf_range(0.3, 0.55)
		var out := Vector3.FORWARD.rotated(Vector3.UP, (i + randf_range(-0.6, 0.6)) * TAU / SPIKES * (1.0 if outer else 1.7))
		var tall := lerpf(SPIKE_HEIGHT.x, SPIKE_HEIGHT.y, randf()) * (1.0 if outer else 0.65)
		var lean := Basis(out.cross(Vector3.UP).normalized(), -randf_range(0.25, 0.65))
		var splinter := i % 4 >= 2
		var girth := tall * (0.95 if splinter else 1.7)
		places.append(Transform3D((lean * Basis(Vector3.UP, atan2(-out.z, out.x))).scaled_local(Vector3(girth, tall, girth)), center + out * radius * share))
		delays.append(share * 0.12 + randf() * 0.03)
	var shapes: Array[StringName] = [&"rib_a", &"rib_c", &"splinter_a", &"splinter_b"]
	fx.crystals(shapes, places, delays, SPIKE_STAY, SPIKE_LOOK)
	fx.create_tween().tween_callback(func() -> void:
		for place in places:
			fx.debris(place.origin + Vector3.UP * 0.4, 2, Vector2(0.12, 0.32), Vector2(0.5, 2.0), Vector2(0.5, 2.0), BONE, 1.2, &"chips")
	).set_delay(SPIKE_STAY + 0.12)
	fx.shockwave(center, radius * 1.1, 0.35, GLOW, 0.03, 1.0, 0.15)
	fx.flare(center + Vector3.UP, GLOW, 3.0, radius * 1.8, 0.45)
	fx.puff_ring(&"dust", center, radius * 0.35, 14, Vector2(1.2, 1.9), 7.0, Vector2(0.9, 1.5))
	fx.debris(center + Vector3.UP * 0.5, 26, Vector2(0.12, 0.42), Vector2(4.0, 10.0), Vector2(2.0, 6.0), BONE, 1.7, &"chips")
	fx.debris(center, 12, Vector2(0.08, 0.22), Vector2(2.0, 6.0), Vector2(3.0, 6.0), PowerFx.ROCK, 1.6)
	var broken := fx.ground(PowerFx.CRACKS, center, Vector3.FORWARD, radius + 1.0, PI, 0, {"front": 0.0, "crater": radius * 0.25, "heat": 0.0,
			"seed": randf() * 9.0, "gape": 1.2})
	fx.fade(broken, "front", radius + 0.3, 0.12)
	fx.fade(broken, "fade", 1.0, 0.9, 1.7)
	fx.free_later(2.65, [broken])
