class_name HeroPose
extends SkeletonModifier3D
## The last touch on the hero's animated pose, on its Skeleton3D before anything else that moves its
## bones (the cloth). Two things:
## - A strike or a cast is aimed whichever way the hips turn: while one plays (upper), the lowest bone
##   of the spine is put back to standing on straight hips, the way its clip was written (posing.py), so
##   the blade goes where the hero faces even as the legs run to a side.
## - No move snaps into the next: soften() keeps what the pose shows now and lets the difference to the
##   new move fade out over a moment.

const HIPS := "pelvis"
const SPINE := "spine_01"

## A strike or a cast has the upper body.
var upper := false

var _hips := -1
var _spine := -1
## The pose shown last: each bone's rotation, and where the hips were.
var _shown: Array[Quaternion] = []
var _shown_hips := Vector3.ZERO
## What's left of the move before, as a turn on top of each bone's pose, and how long it still shows.
var _offsets: Array[Quaternion] = []
var _hips_offset := Vector3.ZERO
var _time := 0.0
var _left := 0.0
var _asked := 0.0


## The next pose starts from the one shown now and becomes its own over seconds.
func soften(seconds: float) -> void:
	_asked = maxf(_asked, seconds)


func _process_modification_with_delta(delta: float) -> void:
	var skeleton := get_skeleton()
	if skeleton == null:
		return
	var count := skeleton.get_bone_count()
	if _hips == -1:
		_hips = skeleton.find_bone(HIPS)
		_spine = skeleton.find_bone(SPINE)
	if upper:
		var hips_now := skeleton.get_bone_global_pose(_hips).basis.get_rotation_quaternion()
		var hips_straight := skeleton.get_bone_global_rest(_hips).basis.get_rotation_quaternion()
		skeleton.set_bone_pose_rotation(_spine, hips_now.inverse() * hips_straight * skeleton.get_bone_pose_rotation(_spine))
	if _asked > 0.0 and _shown.size() == count:
		_offsets.resize(count)
		for bone in count:
			_offsets[bone] = _shown[bone] * skeleton.get_bone_pose_rotation(bone).inverse()
		_hips_offset = _shown_hips - skeleton.get_bone_pose_position(_hips)
		_time = _asked
		_left = _asked
	_asked = 0.0
	if _left > 0.0:
		var share := smoothstep(0.0, 1.0, _left / _time)
		_left -= delta
		for bone in count:
			var turned := Quaternion.IDENTITY.slerp(_offsets[bone], share) * skeleton.get_bone_pose_rotation(bone)
			skeleton.set_bone_pose_rotation(bone, turned)
		skeleton.set_bone_pose_position(_hips, skeleton.get_bone_pose_position(_hips) + _hips_offset * share)
	_shown.resize(count)
	for bone in count:
		_shown[bone] = skeleton.get_bone_pose_rotation(bone)
	_shown_hips = skeleton.get_bone_pose_position(_hips)
