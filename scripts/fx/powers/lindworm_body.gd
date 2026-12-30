class_name LindwormBody
extends Node3D
## The Lindworm itself: a serpent of molten rock (the kit's wyrm shapes) that climbs out of the ground, rears up, and
## dives at what it was sent for, its body sliding after its head along the same way until the ground has closed over its
## tail. It calls struck when its head goes in, and is gone when all of it has.

## Its body: so many lengths behind the head, each so long (m, at size 1), and how it thins out toward the tail.
const LENGTHS := 14
const LENGTH := 0.78
const THIN := 0.5
const HEAD_SIZE := 1.4
## Where its body begins behind the point its head is laid at (m, at size 1).
const NECK := 0.45
## How fast it goes (m/s): out of the ground, at its highest, and into the horde.
const OUT := 25.0
const REARED := 11.0
const DOWN := 36.0
## The share of the way at which it's highest.
const TOP := 0.46
## How far it winds from side to side on the way (m).
const WINDING := 0.4

var struck: Callable
var _way := Curve3D.new()
## How long the way through the air is (m), and how far its head has gone.
var _long := 0.0
var _gone := 0.0
var _whole := 0.0
var _middle := Vector3.ZERO
var _side := Vector3.RIGHT
var _from := Vector3.ZERO
var _to := Vector3.ZERO
var _size := 1.25
var _hit := false
var _head: MeshInstance3D
var _tail: MeshInstance3D
var _bodies: Array[MultiMesh] = []
var _lamps: Array[OmniLight3D] = []
var _fx: PowerFx


## It breaks out at from, rears up height m high over `over` and dives into the ground at to.
static func send(from: Vector3, over: Vector3, height: float, to: Vector3, size: float, on_struck: Callable) -> LindwormBody:
	var worm := LindwormBody.new()
	worm._fx = PowerFx.node()
	worm._from = from
	worm._to = to
	worm._size = size
	worm.struck = on_struck
	worm._plan(from, over + Vector3.UP * height, to)
	worm._build()
	worm._fx.add_child(worm)
	worm._lay()
	return worm


func _plan(from: Vector3, top: Vector3, to: Vector3) -> void:
	_whole = (LENGTHS * LENGTH + NECK + 2.0) * _size
	var across := to - from
	across.y = 0.0
	_side = across.normalized().cross(Vector3.UP)
	_middle = (from + to) * 0.5
	_way.bake_interval = 0.15
	var up := top.y - maxf(from.y, to.y)
	_way.add_point(from + Vector3.DOWN * _whole)
	_way.add_point(from, Vector3.ZERO, Vector3.UP * up * 0.75 - across.limit_length(1.0) * 1.2)
	_way.add_point(top, -across * 0.26 + Vector3.UP * 0.5, across * 0.26 + Vector3.UP * 0.3)
	_way.add_point(to, Vector3.UP * up * 0.6 - across.normalized() * 1.1, Vector3.DOWN)
	_way.add_point(to + Vector3.DOWN * (_whole + 1.0))
	_long = _way.get_closest_offset(to) - _whole


func _build() -> void:
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	var skin := LindwormFx.skin()
	_head = _part(&"wyrm_head", skin)
	_tail = _part(&"wyrm_tail", skin)
	for k in 2:
		var many := MultiMesh.new()
		many.transform_format = MultiMesh.TRANSFORM_3D
		many.use_custom_data = true
		many.mesh = FxShapes.shape([&"wyrm_a", &"wyrm_b"][k])
		many.instance_count = LENGTHS / 2
		for i in many.instance_count:
			many.set_instance_custom_data(i, Color(randf(), 0.0, 0.0))
		_bodies.append(many)
		var node := MultiMeshInstance3D.new()
		node.multimesh = many
		node.material_override = skin
		node.custom_aabb = AABB(Vector3(-40.0, -20.0, -40.0), Vector3(80.0, 40.0, 80.0))
		add_child(node)
	for reach: float in [11.0, 8.0]:
		var lamp := _fx.light(_from, LindwormFx.FIRE, 0.0, reach)
		lamp.light_specular = 0.3
		_lamps.append(lamp)


func _part(shape: StringName, skin: ShaderMaterial) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.mesh = FxShapes.shape(shape)
	node.material_override = skin
	add_child(node)
	return node


func _process(delta: float) -> void:
	var share := _gone / _long
	var speed := lerpf(OUT, REARED, smoothstep(0.0, TOP, share)) if share < TOP else lerpf(REARED, DOWN, smoothstep(TOP, 1.0, share))
	_gone += speed * delta
	if not _hit and _gone >= _long:
		_hit = true
		struck.call(_to)
	_lay()
	_burn(delta)
	if _gone - _whole > _long:
		for lamp in _lamps:
			lamp.queue_free()
		queue_free()


## Its head and every length of its body where they are now.
func _lay() -> void:
	_head.global_transform = _place(_gone, _size * HEAD_SIZE)
	for i in LENGTHS:
		var size := _size * lerpf(1.0, THIN, float(i) / LENGTHS)
		_bodies[i % 2].set_instance_transform(i / 2, _place(_back(i), size))
	_tail.global_transform = _place(_back(LENGTHS), _size * THIN)
	_lamps[0].global_position = _head.global_position + Vector3.UP * 0.8
	_lamps[0].light_energy = 5.5 * smoothstep(-0.5, 1.5, _over_ground(_head.global_position))
	var body := _place(_back(LENGTHS / 2), 1.0).origin
	_lamps[1].global_position = body + Vector3.UP * 0.8
	_lamps[1].light_energy = 3.5 * smoothstep(-0.5, 1.5, _over_ground(body))


static func _over_ground(at: Vector3) -> float:
	return at.y - Game.ground_height(at)


## How far along the way that length of its body is (m).
func _back(length: int) -> float:
	return _gone - (NECK + (length + 0.5) * LENGTH * (1.0 - 0.5 * THIN * length / LENGTHS)) * _size


## A piece of it size times as big, gone m along the way: +Y ahead, its back (-Z) away from the middle of the arc.
func _place(gone: float, size: float) -> Transform3D:
	var here := _on_way(gone)
	var ahead := (_on_way(gone + 0.25) - here).normalized()
	var back := here - _middle
	back = back - ahead * back.dot(ahead)
	if back.length_squared() < 0.001:
		back = ahead.cross(_side)
	back = back.normalized()
	return Transform3D(Basis((-ahead).cross(back), ahead, -back).scaled_local(Vector3.ONE * size), here)


## It winds as it goes, but comes out and goes in where it should.
func _on_way(gone: float) -> Vector3:
	var share := clampf(gone / _long, 0.0, 1.0)
	return _way.sample_baked(clampf(gone + _whole, 0.0, _way.get_baked_length())) + _side * sin(gone * 0.75) * WINDING * _size * sin(share * PI)


## Fire licks off it, and the ground spits where it comes out and goes in.
func _burn(delta: float) -> void:
	for i in LENGTHS + 1:
		if randf() > 9.0 * delta:
			continue
		var here := _on_way(_back(i))
		if _over_ground(here) > 0.2:
			LindwormFx.lick(_fx, here, _size)
	var mouth := _head.global_transform * (Vector3.UP * 1.1)
	if _over_ground(mouth) > 0.3 and not _hit:
		LindwormFx.breathe(_fx, mouth, _head.global_basis.y.normalized(), _size)
	if _gone - _whole < 0.0:
		LindwormFx.spit(_fx, _from, _size)
	if _hit:
		LindwormFx.spit(_fx, _to, _size)
