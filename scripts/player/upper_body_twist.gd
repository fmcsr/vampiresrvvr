class_name UpperBodyTwist
extends SkeletonModifier3D
## Turns the hero's upper body about the up axis on top of the animation, spread over the spine
## bones, so it can swing at an enemy beside it while the legs keep running the way it faces.
## Add it as a child of the Skeleton3D; the player sets twist (radians, counter-clockwise from
## above, like a Node3D's rotation.y) every frame.

const BONES: Array[String] = ["spine_01", "spine_02", "spine_03"]

var twist := 0.0

var _bones := PackedInt32Array()


func _process_modification_with_delta(_delta: float) -> void:
	var skeleton := get_skeleton()
	if skeleton == null or is_zero_approx(twist):
		return
	if _bones.is_empty():
		for name in BONES:
			var bone := skeleton.find_bone(name)
			if bone != -1:
				_bones.append(bone)
	var share := twist / maxf(_bones.size(), 1.0)
	for bone in _bones:
		# The skeleton's up axis seen from the bone; turning the parent about it doesn't move it.
		var up := (skeleton.get_bone_global_pose(bone).basis.inverse() * Vector3.UP).normalized()
		skeleton.set_bone_pose_rotation(bone, skeleton.get_bone_pose_rotation(bone) * Quaternion(up, share))
