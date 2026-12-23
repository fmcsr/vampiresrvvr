class_name HeroCloth
extends SpringBoneSimulator3D
## The hero's loose cloth: the tunic's panels, the sash's ends, the cloak and the scabbard hang on chains
## of bones (cloth_<chain>_<joint>, built by art/blender/hero_coat.py) that this swings: they trail
## behind when the hero runs, fly out when they spin, rest on the legs instead of letting them through and
## stir a little when they stand. HeroLook.create() gives one to every hero shown.
##
## The cloth doesn't swing in the world but around a point of its own (_anchor) that follows the hero and
## is left behind only as fast as the cloth may feel (MAX_FELT). So a dash trails it no harder than a
## run, a teleport doesn't pull it at all, and it's calm at any frame rate.

const PREFIX := "cloth_"
## How each kind of chain (the start of its name) hangs: how strongly it holds its shape, how much it
## weighs, how fast it stops swinging, how thick it is against the legs, and how much it feels wind,
## speed and turns.
const KINDS := {
	"front": {"stiffness": 1.5, "gravity": 1.7, "drag": 0.4, "radius": 0.036, "wind": 1.0},
	"back": {"stiffness": 1.3, "gravity": 1.6, "drag": 0.38, "radius": 0.032, "wind": 1.0},
	"sash": {"stiffness": 0.35, "gravity": 2.0, "drag": 0.36, "radius": 0.045, "wind": 1.25},
	"cape": {"stiffness": 0.9, "gravity": 2.1, "drag": 0.4, "radius": 0.055, "wind": 0.95},
	"scabbard": {"stiffness": 5.0, "gravity": 1.2, "drag": 0.5, "radius": 0.03, "wind": 0.0},
}
## The legs and the body the cloth rests on: a capsule along a bone, from and to (metres along it), and
## its radius. One with "kind" is there for that kind of chain alone, and lies as its two ends say (in the
## model's space, at rest): the cloak hangs over the sash and the tunic, which are on the hips already.
const BODY := [
	{"bone": "thigh_l", "from": 0.02, "to": 0.42, "radius": 0.118},
	{"bone": "thigh_r", "from": 0.02, "to": 0.42, "radius": 0.118},
	{"bone": "calf_l", "from": 0.0, "to": 0.36, "radius": 0.092},
	{"bone": "calf_r", "from": 0.0, "to": 0.36, "radius": 0.092},
	{"bone": "calf_l", "from": -0.07, "to": 0.04, "radius": 0.132},
	{"bone": "calf_r", "from": -0.07, "to": 0.04, "radius": 0.132},
	{"bone": "spine_02", "from": -0.12, "to": 0.2, "radius": 0.125},
	{"bone": "pelvis", "kind": "cape", "from": Vector3(-0.1, 1.03, -0.03), "to": Vector3(0.1, 1.03, -0.03), "radius": 0.17},
]
## How much of the hero's speed the cloth feels, the most it does (m/s), and how quickly it notices a
## change (s).
const FELT := 0.45
const MAX_FELT := 3.6
## The share of it that's left when he backs away: with all of it the cloak would blow forward between
## his legs, and he'd be without one whenever he gives ground facing his enemies.
const BACKING := 0.1
const NOTICE := 0.05
## How hard a turn throws the cloth outward: per squared rad/s, and at most.
const THROW := 0.012
const MAX_THROW := 4.2

## Places the limbs' capsules once the frame's pose is final, just before the cloth swings. They aren't
## put on their bones by the engine, because it carries them into the cloth's own space (around _anchor)
## the wrong way round: right only for an anchor at the world's origin (Godot 4.7). This undoes that.
class Limbs:
	extends SkeletonModifier3D

	var anchor: Node3D
	var bones: PackedInt32Array = []
	var places: Array[Transform3D] = []
	var capsules: Array[SpringBoneCollisionCapsule3D] = []

	func _process_modification_with_delta(_delta: float) -> void:
		var skeleton := get_skeleton()
		var body := skeleton.get_global_transform_interpolated()
		var center := anchor.global_transform
		var place := body.affine_inverse() * center * body * center.affine_inverse() * body
		for k in capsules.size():
			capsules[k].global_transform = place * skeleton.get_bone_global_pose(bones[k]) * places[k]


var _anchor: Node3D
var _limbs := Limbs.new()
## Each chain: which way it hangs from the body (in the model's space), its kind's numbers and a phase of
## its own for the wind.
var _out: Array[Vector3] = []
var _kinds: Array[Dictionary] = []
var _phases: PackedFloat32Array = []
var _felt := Vector3.ZERO
var _turn := 0.0
var _last := Transform3D.IDENTITY
var _started := false
## How far the wind's waves have come: they beat faster the faster the hero is.
var _beat := 0.0


## Gives a hero's skeleton its cloth.
static func hang_on(skeleton: Skeleton3D) -> void:
	var cloth := HeroCloth.new()
	cloth.name = "Cloth"
	cloth._limbs.name = "Limbs"
	skeleton.add_child(cloth._limbs)
	skeleton.add_child(cloth)


func _ready() -> void:
	var skeleton := get_skeleton()
	if skeleton == null:
		return
	# The cloth hangs on the finished pose, so it comes after whatever else bends it.
	skeleton.child_order_changed.connect(_stay_last, CONNECT_DEFERRED)
	_anchor = Node3D.new()
	_anchor.name = "Anchor"
	_anchor.top_level = true
	_anchor.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	add_child(_anchor)
	_limbs.anchor = _anchor
	var hips := skeleton.get_bone_global_rest(skeleton.find_bone("pelvis")).origin
	for bone in skeleton.get_bone_count():
		var bone_name := skeleton.get_bone_name(bone)
		if bone_name.begins_with(PREFIX) and bone_name.ends_with("_0"):
			_hang(skeleton, bone, hips)
	# After the chains: setting a chain's center makes the engine forget the collisions it knew.
	for shape: Dictionary in BODY:
		var limb := SpringBoneCollisionCapsule3D.new()
		limb.top_level = true
		limb.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
		limb.radius = shape.radius
		add_child(limb)
		var bone := skeleton.find_bone(shape.bone)
		_limbs.capsules.append(limb)
		_limbs.bones.append(bone)
		if shape.has("kind"):
			var from: Vector3 = shape.from
			var to: Vector3 = shape.to
			limb.height = from.distance_to(to) + shape.radius * 2.0
			var lying := Transform3D(Basis(Quaternion(Vector3.UP, (to - from).normalized())), (from + to) * 0.5)
			_limbs.places.append(skeleton.get_bone_global_rest(bone).affine_inverse() * lying)
			for index in setting_count:
				if _kinds[index] != KINDS[shape.kind]:
					var count := get_exclude_collision_count(index)
					set_exclude_collision_count(index, count + 1)
					set_exclude_collision_path(index, count, get_path_to(limb))
		else:
			limb.height = shape.to - shape.from + shape.radius * 2.0
			_limbs.places.append(Transform3D(Basis.IDENTITY, Vector3(0.0, (shape.from + shape.to) * 0.5, 0.0)))


## Sets up the chain that starts at a bone.
func _hang(skeleton: Skeleton3D, root: int, hips: Vector3) -> void:
	var index := setting_count
	var kind: Dictionary = KINDS.back
	for start: String in KINDS:
		if skeleton.get_bone_name(root).begins_with(PREFIX + start):
			kind = KINDS[start]
	var end := root
	var length := 0.1
	while not skeleton.get_bone_children(end).is_empty():
		end = skeleton.get_bone_children(end)[0]
		length = skeleton.get_bone_rest(end).origin.length()
	setting_count = index + 1
	set_root_bone(index, root)
	set_end_bone(index, end)
	# The last bone's own length isn't in the model: about that of the one before it.
	set_extend_end_bone(index, true)
	set_end_bone_direction(index, SkeletonModifier3D.BONE_DIRECTION_PLUS_Y)
	set_end_bone_length(index, length if end != root else 0.6)
	set_stiffness(index, kind.stiffness)
	set_drag(index, kind.drag)
	set_radius(index, kind.radius)
	set_gravity(index, kind.gravity)
	set_center_from(index, SpringBoneSimulator3D.CENTER_FROM_NODE)
	set_center_node(index, get_path_to(_anchor))
	set_enable_all_child_collisions(index, true)
	var away := skeleton.get_bone_global_rest(root).origin - hips
	_out.append(Vector3(away.x, 0.0, away.z).normalized())
	_kinds.append(kind)
	_phases.append(randf() * TAU)


func _process(delta: float) -> void:
	var skeleton := get_skeleton()
	if skeleton == null or _anchor == null or delta <= 0.0:
		return
	active = skeleton.is_visible_in_tree()
	var now := skeleton.get_global_transform_interpolated()
	if not _started:
		_started = true
		_last = now
		_anchor.global_position = now.origin
		reset()
	# What the hero did since the last frame, as the cloth feels it: evenly, and never faster than it
	# may. The anchor makes the rest of the way with the hero.
	var moved := now.origin - _last.origin
	var speed := (moved / delta * FELT).limit_length(MAX_FELT)
	var ahead := now.basis.z.normalized()
	speed -= ahead * minf(speed.dot(ahead), 0.0) * (1.0 - BACKING)
	_felt = _felt.lerp(speed, 1.0 - exp(-delta / NOTICE))
	_anchor.global_position += moved - _felt * delta
	var turned := now.basis.get_rotation_quaternion() * _last.basis.get_rotation_quaternion().inverse()
	var turn := wrapf(turned.get_angle() * signf(turned.get_axis().y), -PI, PI) / delta if turned.get_angle() > 0.0001 else 0.0
	_turn = lerpf(_turn, clampf(turn, -22.0, 22.0), 1.0 - exp(-delta / NOTICE))
	_last = now
	# Weight, wind and the throw of a turn, for each chain.
	var pace := _felt.length()
	var throw := minf(_turn * _turn * THROW, MAX_THROW)
	var gust := 0.1 + 0.14 * pace
	var back := -_felt.normalized() if pace > 0.1 else Vector3.ZERO
	_beat += delta * (1.3 + 3.2 * pace)
	for index in setting_count:
		var kind := _kinds[index]
		var phase := _phases[index]
		var wave := sin(_beat + phase) * 0.6 + sin(_beat * 1.73 + phase * 2.1) * 0.4
		var out := (now.basis * _out[index]).normalized()
		var pull := Vector3.DOWN * float(kind.gravity) + (out * wave + back * absf(wave) * 0.5) * gust * float(kind.wind) + out * throw * float(kind.wind)
		set_gravity(index, pull.length())
		set_gravity_direction(index, pull.normalized())


func _stay_last() -> void:
	var skeleton := get_skeleton()
	if skeleton and is_inside_tree() and get_index() != skeleton.get_child_count() - 1:
		skeleton.move_child(_limbs, -1)
		skeleton.move_child(self, -1)
