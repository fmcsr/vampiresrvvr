class_name Ragdoll
extends Node3D
## What's left of a skeleton that has fallen, moved by the physics (DeathFx keeps a pool of them for each
## kind of enemy). It takes over the pose the enemy died in; then its bones, as a dozen bodies, fall:
## held together at the joints (a body thrown by the blow), or each on its own (one that comes apart).
## What it wore on its head and held in its hands comes off either way. Its surface chars, frosts over or
## crumbles as it lies (death.gdshader); after a while the rest sinks into the ground.

## The bones that move as bodies; the bones between them go along with the one above.
const LIMBS: Array[StringName] = [&"pelvis", &"spine_02", &"Head", &"upperarm_l", &"lowerarm_l", &"upperarm_r",
		&"lowerarm_r", &"thigh_l", &"calf_l", &"thigh_r", &"calf_r"]
## Bones of their own for what it wore and held (art/blender/skeleton.py); no joint ever holds them.
const PROPS: Array[StringName] = [&"hat", &"shield", &"blade_r", &"blade_l"]
## How far each joint bends and twists (degrees).
const JOINTS := {&"spine_02": Vector2(35.0, 30.0), &"Head": Vector2(45.0, 40.0), &"upperarm_l": Vector2(75.0, 60.0),
		&"upperarm_r": Vector2(75.0, 60.0), &"lowerarm_l": Vector2(65.0, 20.0), &"lowerarm_r": Vector2(65.0, 20.0),
		&"thigh_l": Vector2(60.0, 30.0), &"thigh_r": Vector2(60.0, 30.0), &"calf_l": Vector2(60.0, 10.0), &"calf_r": Vector2(60.0, 10.0)}
const MASSES := {&"pelvis": 3.0, &"spine_02": 4.0, &"Head": 1.6, &"thigh_l": 1.4, &"thigh_r": 1.4, &"calf_l": 1.1, &"calf_r": 1.1,
		&"shield": 2.5, &"blade_r": 1.5}
## Bones fall faster than they would: from up there, true gravity looks like the moon's.
const GRAVITY := 1.7
## The bodies touch the world (layer 1) and the dead's own floor (DeathFx), nothing else, not even each other.
const FLOOR_LAYER := 1 << 15
const TOUCHES := 1 | FLOOR_LAYER
const BOUNDS := AABB(Vector3(-7.0, -2.0, -7.0), Vector3(14.0, 8.0, 14.0))
## It lies this long (s), then sinks this deep (m at size 1) over SINK_TIME.
const LIE_TIME := 3.4
const SINK_TIME := 0.9
const SINK_DEPTH := 0.75


## How one falls.
class Fall:
	## It stands still this long first, taken by what killed it.
	var hold := 0.0
	## The way the blow drove it and how fast it's thrown that way, out from its middle and up (m/s), and how
	## fast its pieces spin (rad/s).
	var way := Vector3.ZERO
	var speed := 0.0
	var spread := 0.0
	var lift := 0.0
	var spin := 0.0
	## Called every frame with it and its age (s): how its surface goes, and what comes off it.
	var look := Callable()
	## Called once when it starts to fall.
	var let_go := Callable()


## The bodies of a kind of enemy, the same for each of its ragdolls: made once from its model.
class Frame:
	var bones: Array[StringName] = []
	var shapes: Array[Shape3D] = []
	## Where each body sits: its transform in the skeleton's rest pose, and its joint in its own space.
	var places: Array[Transform3D] = []
	var joints: Array[Transform3D] = []
	var skin: Skin
	var scale := 1.0


var type: EnemyType
## Its bones hold together at the joints.
var is_joined := true
var is_free := true
## Time since the enemy died (s), and since it started to fall (below 0: it still stands).
var age := 0.0
var fallen := -1.0
## Its mesh, for the shader's parameters.
var mesh: MeshInstance3D

var _skeleton: Skeleton3D
var _simulator: PhysicalBoneSimulator3D
var _bodies: Array[PhysicalBone3D] = []
var _frame: Frame
var _fall: Fall
var _blob: MeshInstance3D
var _ash: MeshInstance3D
var _ash_size := 0.0
var _lies_for := LIE_TIME


## Builds one for the type; model: a fresh instance of the type's model, which this takes apart.
func build(enemy_type: EnemyType, joined: bool, model: Node3D, frame: Frame, materials: Array[Material]) -> void:
	type = enemy_type
	is_joined = joined
	_frame = frame
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_skeleton = take_skeleton(model)
	# At the enemy's size without a scale: the physics doesn't know scaled bodies.
	for bone in _skeleton.get_bone_count():
		var rest := _skeleton.get_bone_rest(bone)
		_skeleton.set_bone_rest(bone, Transform3D(rest.basis, rest.origin * frame.scale))
	_skeleton.reset_bone_poses()
	add_child(_skeleton)
	mesh = MeshInstance3D.new()
	mesh.mesh = enemy_type.get_mesh([], 0, _form())
	mesh.skin = frame.skin
	mesh.skeleton = NodePath("..")
	mesh.custom_aabb = BOUNDS
	mesh.layers = ModelTools.CHARACTER_LAYERS
	mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for surface in mesh.mesh.get_surface_count():
		mesh.set_surface_override_material(surface, materials[surface])
	_skeleton.add_child(mesh)
	_simulator = PhysicalBoneSimulator3D.new()
	_skeleton.add_child(_simulator)
	for i in frame.bones.size():
		_simulator.add_child(_make_body(i))
	_simulator.active = false
	visible = false
	set_process(false)


func _form() -> EnemyType.Form:
	return EnemyType.Form.BODY if is_joined else EnemyType.Form.PIECES


func _make_body(index: int) -> PhysicalBone3D:
	var bone := _frame.bones[index]
	var body := PhysicalBone3D.new()
	body.name = bone
	body.bone_name = bone
	body.collision_layer = 0
	body.collision_mask = TOUCHES
	body.mass = MASSES.get(bone, 0.7)
	body.friction = 0.9
	body.bounce = 0.12
	body.gravity_scale = GRAVITY
	body.linear_damp = 0.1
	body.angular_damp = 1.2
	var rest := _skeleton.get_bone_global_rest(_skeleton.find_bone(bone))
	body.body_offset = rest.affine_inverse() * _frame.places[index]
	var shape := CollisionShape3D.new()
	shape.shape = _frame.shapes[index]
	body.add_child(shape)
	if is_joined and JOINTS.has(bone):
		body.joint_offset = _frame.joints[index]
		body.joint_type = PhysicalBone3D.JOINT_TYPE_CONE
		body.set("joint_constraints/swing_span", (JOINTS[bone] as Vector2).x)
		body.set("joint_constraints/twist_span", (JOINTS[bone] as Vector2).y)
	_bodies.append(body)
	return body


## Takes over from an enemy: its look, its place and its pose. It falls once fall.hold is over.
func take_over(source: Skeleton3D, look: int, fall: Fall, blob: Mesh) -> void:
	is_free = false
	_fall = fall
	age = 0.0
	fallen = -1.0
	_lies_for = LIE_TIME * randf_range(0.9, 1.2)
	mesh.mesh = type.get_mesh([], look, _form())
	mesh.position = Vector3.ZERO
	var place := source.global_transform
	global_transform = Transform3D(place.basis.orthonormalized(), place.origin)
	for bone in source.get_bone_count():
		_skeleton.set_bone_pose(bone, Transform3D(Basis(source.get_bone_pose_rotation(bone)), source.get_bone_pose_position(bone) * _frame.scale))
	for parameter: StringName in [&"charred", &"heat", &"crumbled", &"frost", &"flash"]:
		mesh.set_instance_shader_parameter(parameter, 0.0)
	mesh.set_instance_shader_parameter(&"eye_light", 1.0)
	mesh.set_instance_shader_parameter(&"aura", Color(0.0, 0.0, 0.0, 0.0))
	if _blob == null:
		_blob = MeshInstance3D.new()
		_blob.mesh = blob
		_blob.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_blob.top_level = true
		add_child(_blob)
	if _ash:
		_ash.visible = false
	_ash_size = 0.0
	visible = true
	set_process(true)
	if fall.hold <= 0.0:
		_let_go()
	_follow_shadow()


func _process(delta: float) -> void:
	age += delta
	if fallen < 0.0:
		if age >= _fall.hold:
			_let_go()
	else:
		fallen += delta
	_fall.look.call(self, age)
	if fallen > _lies_for:
		var sunk := minf((fallen - _lies_for) / SINK_TIME, 1.0)
		mesh.position.y = -SINK_DEPTH * _frame.scale * sunk * sunk
		if _ash:
			_ash.global_position.y = Game.ground_height(_ash.global_position) + 0.02 - 0.2 * sunk
		if sunk >= 1.0:
			release()
			return
	_follow_shadow()


## Room is needed for more dead: it sinks now, if it has come to rest.
func hurry() -> bool:
	if is_free or fallen < 1.3 or fallen > _lies_for:
		return false
	_lies_for = fallen
	return true


## Where its middle is now.
func middle() -> Vector3:
	return _bodies[1].global_position


## Where one of its pieces is now (a random one).
func any_piece() -> Vector3:
	return _bodies[randi() % LIMBS.size()].global_position


## A heap of ash grows under it (size 0..1), of the mesh given.
func heap_ash(heap: Mesh, size: float) -> void:
	if _ash == null:
		_ash = MeshInstance3D.new()
		_ash.mesh = heap
		_ash.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_ash.top_level = true
		add_child(_ash)
	if not _ash.visible or _ash_size <= 0.0:
		_ash.visible = true
		_ash.rotation.y = randf() * TAU
	if size < 0.75:
		var at := _bodies[0].global_position
		_ash.global_position = Game.on_ground(at) + Vector3.UP * 0.02
	_ash_size = maxf(size, 0.02)
	_ash.scale = Vector3(1.0, 0.4 + 0.6 * _ash_size, 1.0) * _frame.scale * lerpf(0.35, 1.0, _ash_size)


## Back to the pool.
func release() -> void:
	is_free = true
	visible = false
	set_process(false)
	_simulator.physical_bones_stop_simulation()
	_simulator.active = false
	if _ash:
		_ash.visible = false
	_fall = null


## The pose ends and the physics begins: every body starts where its bone is, flung as the blow has it.
func _let_go() -> void:
	fallen = 0.0
	_simulator.active = true
	_simulator.physical_bones_start_simulation()
	var center := global_position + Vector3.UP * (0.95 * _frame.scale)
	for i in _bodies.size():
		var body := _bodies[i]
		var at := global_transform * _skeleton.get_bone_global_pose(body.get_bone_id()) * body.body_offset
		body.global_transform = at.orthonormalized()
		var out := at.origin - center
		out.y *= 0.4
		# What's higher up is thrown harder, so a body goes over instead of sliding off.
		var high := clampf((at.origin.y - global_position.y) / (1.7 * _frame.scale), 0.0, 1.0)
		var velocity := _fall.way * _fall.speed * lerpf(0.55, 1.2, high)
		var spin := Vector3.UP.cross(_fall.way) * _fall.speed * 0.5
		if not is_joined or i >= LIMBS.size():
			velocity *= randf_range(0.6, 1.3)
			spin = Vector3(randf_range(-1.0, 1.0), randf_range(-1.0, 1.0), randf_range(-1.0, 1.0)) * _fall.spin
		velocity += out.normalized() * _fall.spread * randf_range(0.4, 1.2)
		velocity.y += _fall.lift * (randf_range(0.4, 1.25) if not is_joined else 1.0)
		body.linear_velocity = velocity
		body.angular_velocity = spin
	if _fall.let_go.is_valid():
		_fall.let_go.call(self)


func _follow_shadow() -> void:
	var at := middle() if fallen >= 0.0 else global_position
	var sunk := clampf((fallen - _lies_for) / SINK_TIME, 0.0, 1.0)
	_blob.global_position = Game.on_ground(at) + Vector3.UP * 0.03
	_blob.scale = Vector3.ONE * Enemy.BLOB_SIZE * type.size * (1.0 - sunk) * (1.0 if is_joined or fallen < 0.0 else maxf(1.0 - fallen * 1.5, 0.35))


## The bare skeleton of a model's instance, which is freed.
static func take_skeleton(model: Node3D) -> Skeleton3D:
	var skeleton := model.get_node("Rig/Skeleton3D") as Skeleton3D
	skeleton.get_parent().remove_child(skeleton)
	skeleton.owner = null
	model.free()
	for child in skeleton.get_children():
		child.free()
	skeleton.transform = Transform3D.IDENTITY
	return skeleton


## Measures a kind of enemy: where its bodies are and how big, from its mesh in the rest pose.
static func measure(skeleton: Skeleton3D, skin: Skin, whole: ArrayMesh, size: float) -> Frame:
	var frame := Frame.new()
	frame.scale = size
	frame.skin = Skin.new()
	for i in skin.get_bind_count():
		var pose := skin.get_bind_pose(i)
		frame.skin.add_named_bind(skin.get_bind_name(i), Transform3D(pose.basis * size, pose.origin * size))
	# Which body each bone goes with.
	var owners: Dictionary[int, StringName] = {}
	for bone in skeleton.get_bone_count():
		var above := bone
		while above >= 0 and not (StringName(skeleton.get_bone_name(above)) in LIMBS or StringName(skeleton.get_bone_name(above)) in PROPS):
			above = skeleton.get_bone_parent(above)
		if above >= 0:
			owners[bone] = StringName(skeleton.get_bone_name(above))
	var boxes: Dictionary[StringName, AABB] = {}
	for surface in whole.get_surface_count():
		var arrays := whole.surface_get_arrays(surface)
		var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var colors: PackedColorArray = arrays[Mesh.ARRAY_COLOR]
		var bones: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
		var each := bones.size() / vertices.size()
		for i in vertices.size():
			var body: StringName = owners.get(skeleton.find_bone(skin.get_bind_name(bones[i * each])), &"")
			# Bones measure the limbs; the props are what's bound to them.
			if body == &"" or (body in LIMBS and colors[i].r > 0.1):
				continue
			boxes[body] = boxes[body].expand(vertices[i]) if boxes.has(body) else AABB(vertices[i], Vector3.ZERO)
	for bone: StringName in LIMBS + PROPS:
		if not boxes.has(bone):
			continue
		var box := AABB(boxes[bone].position * size, boxes[bone].size * size)
		var turn := Basis.IDENTITY
		var shape: Shape3D
		var joint := skeleton.get_bone_global_rest(skeleton.find_bone(bone)).origin * size
		if bone == &"Head":
			var ball := SphereShape3D.new()
			ball.radius = (box.size.x + box.size.y + box.size.z) / 6.0 * 0.9
			shape = ball
		elif bone in LIMBS and not bone in [&"pelvis", &"spine_02"]:
			var along := box.size.max_axis_index()
			var capsule := CapsuleShape3D.new()
			capsule.height = box.size[along]
			capsule.radius = minf(maxf(box.size[(along + 1) % 3], box.size[(along + 2) % 3]) * 0.36, capsule.height * 0.4)
			shape = capsule
			# A capsule stands along Y.
			if along == Vector3.AXIS_X:
				turn = Basis(Vector3.BACK, PI * 0.5)
			elif along == Vector3.AXIS_Z:
				turn = Basis(Vector3.RIGHT, PI * 0.5)
		else:
			var block := BoxShape3D.new()
			block.size = (box.size * 0.85).max(Vector3.ONE * 0.04)
			shape = block
		var place := Transform3D(turn, box.get_center())
		frame.bones.append(bone)
		frame.shapes.append(shape)
		frame.places.append(place)
		# The joint is at the bone's head, its axis (X) along the limb.
		var limb := (box.get_center() - joint).normalized()
		var side := limb.cross(Vector3.UP if absf(limb.y) < 0.9 else Vector3.RIGHT).normalized()
		frame.joints.append(place.affine_inverse() * Transform3D(Basis(limb, side, limb.cross(side)), joint))
	return frame
