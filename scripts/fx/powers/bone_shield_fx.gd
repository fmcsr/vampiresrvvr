class_name BoneShieldFx
extends Node3D
## Bone Shield's look: bones burst up from the ground and lock into a whirling guard of bone shards
## around the hero, inside a faint barrier that flashes when it takes a blow (and chips of bone fly
## off). When the shield ends the shards scatter; Bone Burst blasts them outward with a shockwave.
## raise() builds it; it follows the hero until shatter().

const BONE := Color(0.86, 0.82, 0.7)
const GLOW := Color(0.8, 0.95, 0.7)
const SHARDS := 14
## The guard's size (m): the shards' circle and the barrier's radius, and the barrier's center height.
const ORBIT := 1.15
const BARRIER_RADIUS := 1.35
const BARRIER_HEIGHT := 1.0

static var _material: StandardMaterial3D

var _player: Player
var _pivot: Node3D
var _barrier: ShaderMaterial
var _hit := 0.0
var _last_shield := 0.0


## Raises the guard around player.
static func raise(player: Player) -> BoneShieldFx:
	var fx := PowerFx.node()
	var at := player.global_position
	fx.debris(at, 14, Vector2(0.1, 0.22), Vector2(1.0, 3.0), Vector2(3.0, 6.0), BONE, 0.9)
	fx.puff_ring(&"dust", at, 0.6, 8, Vector2(0.9, 1.3), 3.0, Vector2(0.7, 1.0))
	fx.emit(&"flash", at + Vector3.UP, Vector2.ONE * 3.0, Vector3.ZERO, 0.25, 0.0, GLOW)
	var guard := BoneShieldFx.new()
	guard._player = player
	fx.add_child(guard)
	return guard


func _ready() -> void:
	top_level = true
	global_position = _player.global_position
	if _material == null:
		_material = StandardMaterial3D.new()
		_material.albedo_color = BONE
		_material.roughness = 0.6
		_material.emission_enabled = true
		_material.emission = Color(0.3, 0.38, 0.26)
	_pivot = Node3D.new()
	add_child(_pivot)
	for i in SHARDS:
		var shard := MeshInstance3D.new()
		shard.mesh = _shard_mesh(randf_range(0.55, 0.95), randf_range(0.07, 0.12))
		shard.material_override = _material
		shard.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var angle := TAU * i / SHARDS
		shard.position = Vector3(cos(angle), 0.0, sin(angle)) * ORBIT * randf_range(0.9, 1.1) + Vector3.UP * randf_range(0.5, 1.7)
		shard.rotation = Vector3(randf() * TAU, randf() * TAU, randf() * TAU)
		_pivot.add_child(shard)
	var sphere := SphereMesh.new()
	sphere.radius = BARRIER_RADIUS
	sphere.height = BARRIER_RADIUS * 2.0
	_barrier = ShaderMaterial.new()
	_barrier.shader = PowerFx.BARRIER
	_barrier.render_priority = 5
	_barrier.set_shader_parameter("cells", PowerFx.cells_texture())
	_barrier.set_shader_parameter("hit", 0.0)
	_barrier.set_shader_parameter("fade", 0.0)
	var shell := MeshInstance3D.new()
	shell.mesh = sphere
	shell.material_override = _barrier
	shell.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	shell.position.y = BARRIER_HEIGHT
	add_child(shell)
	_pivot.scale = Vector3.ONE * 0.2
	create_tween().tween_property(_pivot, "scale", Vector3.ONE, 0.25).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_BACK)
	_last_shield = _player.shield
	_player.shield_changed.connect(_on_shield_changed)


func _process(delta: float) -> void:
	if not is_instance_valid(_player):
		queue_free()
		return
	global_position = _player.global_position
	_pivot.rotation.y += delta * 2.6
	for shard: Node3D in _pivot.get_children():
		shard.rotate_object_local(Vector3.UP, delta * 3.0)
	_hit = maxf(_hit - delta * 6.0, 0.0)
	_barrier.set_shader_parameter("hit", _hit)


func _on_shield_changed(amount: float) -> void:
	if amount > 0.0 and amount < _last_shield:
		_hit = 1.0
		PowerFx.node().debris(global_position + Vector3.UP * BARRIER_HEIGHT, 2, Vector2(0.06, 0.12), Vector2(2.0, 4.0),
				Vector2(1.5, 3.0), BONE, 0.8)
	_last_shield = amount


## The shield is gone: the shards scatter, or blast outward to burst_radius m (Bone Burst).
func shatter(burst_radius := 0.0) -> void:
	var fx := PowerFx.node()
	var burst := burst_radius > 0.0
	for shard: Node3D in _pivot.get_children():
		var at := shard.global_position
		var speed := randf_range(9.0, 14.0) if burst else randf_range(2.0, 4.0)
		fx.emit(&"debris", at, Vector2.ONE * randf_range(0.18, 0.3), PowerFx.outward(global_position, at) * speed
				+ Vector3.UP * randf_range(2.0, 5.0), randf_range(0.9, 1.3), randf_range(-9.0, 9.0), BONE)
	fx.puff_ring(&"dust", global_position, 0.8, 8 if burst else 5, Vector2(1.0, 1.5), 5.0 if burst else 2.0, Vector2(0.6, 1.0))
	if burst:
		fx.shockwave(global_position, burst_radius * 1.1, 0.4, GLOW, 0.03)
		fx.debris(global_position + Vector3.UP * 0.6, 14, Vector2(0.08, 0.2), Vector2(5.0, 11.0), Vector2(1.5, 5.0), BONE, 1.1)
		fx.emit(&"flash", global_position + Vector3.UP, Vector2.ONE * 3.5, Vector3.ZERO, 0.25, 0.0, GLOW)
		fx.flare(global_position + Vector3.UP, GLOW, 3.0, burst_radius * 2.0, 0.5)
	queue_free()


## A splinter of bone: two points and a ragged waist.
static func _shard_mesh(length: float, width: float) -> ArrayMesh:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var top := Vector3(0.0, length * 0.5, 0.0)
	var bottom := Vector3(0.0, -length * 0.5, 0.0)
	var waist: Array[Vector3] = []
	for i in 5:
		var angle := TAU * i / 5.0
		waist.append(Vector3(cos(angle), randf_range(-0.15, 0.15) * length, sin(angle)) * Vector3(width * randf_range(0.7, 1.2), 1.0,
				width * randf_range(0.7, 1.2)))
	for i in 5:
		for point: Vector3 in [top, waist[i], waist[(i + 1) % 5], bottom, waist[(i + 1) % 5], waist[i]]:
			tool.add_vertex(point)
	tool.generate_normals()
	return tool.commit()
