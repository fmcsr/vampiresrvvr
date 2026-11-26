class_name LegTurn
extends SkeletonModifier3D
## Turns the hero's hips (and with them its legs) about the up axis on top of the animation, while
## the spine turns back by as much, so the chest and head keep facing ahead: the hero faces the
## mouse while its legs run the way it goes, sideways or back. Add it as a child of the Skeleton3D;
## the animator sets yaw (radians, counter-clockwise from above, like a Node3D's rotation.y) every
## frame.

const HIPS := "pelvis"
const SPINE: Array[String] = ["spine_01", "spine_02", "spine_03"]

var yaw := 0.0

var _hips := -1
var _spine := PackedInt32Array()


func _process_modification_with_delta(_delta: float) -> void:
	var skeleton := get_skeleton()
	if skeleton == null or is_zero_approx(yaw):
		return
	if _hips == -1:
		_hips = skeleton.find_bone(HIPS)
		for name in SPINE:
			var bone := skeleton.find_bone(name)
			if bone != -1:
				_spine.append(bone)
		if _hips == -1:
			return
	_turn(skeleton, _hips, yaw)
	var share := -yaw / maxf(_spine.size(), 1.0)
	for bone in _spine:
		_turn(skeleton, bone, share)


## Turns a bone about the skeleton's up axis, through the bone's own origin.
static func _turn(skeleton: Skeleton3D, bone: int, angle: float) -> void:
	# The skeleton's up axis seen from the bone; a turn about it doesn't tip the bone.
	var up := (skeleton.get_bone_global_pose(bone).basis.inverse() * Vector3.UP).normalized()
	skeleton.set_bone_pose_rotation(bone, skeleton.get_bone_pose_rotation(bone) * Quaternion(up, angle))
