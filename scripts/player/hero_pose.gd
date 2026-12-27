class_name HeroPose
extends SkeletonModifier3D
## The last touch on the hero's animated pose, on its Skeleton3D before anything else that moves its
## bones (the cloth). Three things:
## - A strike or a cast is aimed whichever way the hips turn: while one plays (upper), the lowest bone
##   of the spine is put back to standing on straight hips, the way its clip was written (posing.py), so
##   the blade goes where the hero faces even as the legs run to a side.
## - No move snaps into the next: soften() keeps what the pose shows now and lets the difference to the
##   new move fade out over a moment.
## - His feet hold their ground: when he turns where he stands (stands), each keeps its place until he has turned well
##   past it and then steps after him, one foot at a time, while his hips give way between the two.

const HIPS := "pelvis"
const SPINE := "spine_01"
## Each leg's bones, from the hip down.
const LEGS: Array[Array] = [["thigh_l", "calf_l", "foot_l"], ["thigh_r", "calf_r", "foot_r"]]

## A foot steps once he has turned so far past it (radians). Once he has stopped turning for a moment (s), being off by
## less will do. One that can't keep up is dragged along so far behind.
const STEP_AT := 0.5
const SETTLE_AT := 0.13
const SETTLE_AFTER := 0.2
const DRAG_AT := 1.05
## How long a step takes (s), turning slowly and turning as fast as so many radians/s; the other foot may start when it's
## this far along (0..1).
const STEP_TIME := 0.21
const QUICK_STEP_TIME := 0.12
const QUICK := 8.0
const OTHER_AT := 0.6
## A step goes on past where he faces, so far at most (radians), to where he will by the time so many seconds more have gone.
const LEAD := 0.55
const LEAD_TIME := 0.1
## How high a stepping foot goes (m), how far its toes hang (radians), and how far his weight goes over the other one and
## down (m).
const LIFT := 0.075
const TOES := 0.4
const SWAY := 0.028
const DIP := 0.014
## How far the hips go along with the feet (0..1).
const HIPS_SHARE := 0.45
## In a strike, which has steps of its own, the feet come round quickly (per second); how long (s) their hold on the ground takes to
## come and go.
const STRIKE_SHARPNESS := 14.0
const FIRM_TIME := 0.1

class Leg:
	var thigh := -1
	var calf := -1
	var foot := -1
	## Which way he faced (radians, in the world) when the foot came down where it is.
	var yaw := 0.0
	## Which way that was before the step it's in, and how far along that is (0..1; below 0: it stands).
	var from := 0.0
	var step := -1.0

## A strike or a cast has the upper body.
var upper := false
## How far he stands on his own feet (0..1; he runs, rolls or leaps at 0), and whether he's in a strike there.
var stands := 0.0
var busy := false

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
var _legs: Array[Leg] = []
## How firmly his feet hold the ground (0..1).
var _firm := 0.0
## Which way he faces, how fast he turns (radians/s) and for how long he hasn't (s).
var _yaw := 0.0
var _turning := 0.0
var _still := 0.0


## The next pose starts from the one shown now and becomes its own over seconds.
func soften(seconds: float) -> void:
	_asked = maxf(_asked, seconds)


func _process_modification_with_delta(delta: float) -> void:
	var skeleton := get_skeleton()
	if skeleton == null:
		return
	var count := skeleton.get_bone_count()
	if _hips == -1:
		_find_bones(skeleton)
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
	if delta > 0.0:
		_turn(skeleton, delta)
	if _firm > 0.0:
		_hold_ground(skeleton)


func _find_bones(skeleton: Skeleton3D) -> void:
	_hips = skeleton.find_bone(HIPS)
	_spine = skeleton.find_bone(SPINE)
	for bones: Array in LEGS:
		var leg := Leg.new()
		leg.thigh = skeleton.find_bone(bones[0])
		leg.calf = skeleton.find_bone(bones[1])
		leg.foot = skeleton.find_bone(bones[2])
		_legs.append(leg)


## Moves his feet on after the way he faces now.
func _turn(skeleton: Skeleton3D, delta: float) -> void:
	var ahead := skeleton.get_global_transform_interpolated().basis.z
	var yaw := atan2(ahead.x, ahead.z)
	_turning = lerpf(_turning, angle_difference(_yaw, yaw) / delta, 1.0 - exp(-18.0 * delta))
	_yaw = yaw
	_still = _still + delta if absf(_turning) < 0.4 else 0.0
	_firm = move_toward(_firm, stands, delta / FIRM_TIME)
	if _firm <= 0.0 or stands <= 0.0:
		# (Off his feet they come along at once; what they were behind by fades with their hold.)
		for leg in _legs:
			leg.yaw = yaw if _firm <= 0.0 else leg.yaw
			leg.step = -1.0
		return
	var quick := clampf(absf(_turning) / QUICK, 0.0, 1.0)
	for leg in _legs:
		if busy:
			leg.step = -1.0
			leg.yaw = lerp_angle(leg.yaw, yaw, 1.0 - exp(-STRIKE_SHARPNESS * delta))
		elif leg.step >= 0.0:
			var seconds := lerpf(STEP_TIME, QUICK_STEP_TIME, quick)
			leg.step += delta / seconds
			var to := yaw + clampf(_turning * ((1.0 - minf(leg.step, 1.0)) * seconds + LEAD_TIME), -LEAD, LEAD)
			leg.yaw = lerp_angle(leg.from, to, smoothstep(0.0, 1.0, leg.step))
			if leg.step >= 1.0:
				leg.step = -1.0
		else:
			leg.yaw = yaw + clampf(angle_difference(yaw, leg.yaw), -DRAG_AT, DRAG_AT)
	if not busy:
		_step_next(yaw)


## Lets the foot that's farthest off take a step if it's far enough and the other one is down, or nearly.
func _step_next(yaw: float) -> void:
	var enough := SETTLE_AT if _still > SETTLE_AFTER else STEP_AT
	var next: Leg = null
	var most := enough
	for i in _legs.size():
		var leg := _legs[i]
		if leg.step >= 0.0:
			if leg.step < OTHER_AT:
				return
			continue
		# Of two as far off, the one on the side he turns to goes first.
		var off := absf(angle_difference(leg.yaw, yaw)) + (0.02 if (_turning > 0.0) == (i == 0) else 0.0)
		if off > most:
			most = off
			next = leg
	if next:
		next.from = next.yaw
		next.step = 0.0


## Puts his feet where they stand in the world, and bends his legs to it.
func _hold_ground(skeleton: Skeleton3D) -> void:
	var firm := smoothstep(0.0, 1.0, _firm)
	var off: Array[float] = []
	for leg in _legs:
		off.append(angle_difference(_yaw, leg.yaw) * firm)
	if absf(off[0]) < 0.001 and absf(off[1]) < 0.001 and _legs[0].step < 0.0 and _legs[1].step < 0.0:
		return
	var hips := skeleton.get_bone_global_pose(_hips)
	var spine := skeleton.get_bone_global_pose(_spine).basis.get_rotation_quaternion()
	var hips_off := (off[0] + off[1]) * 0.5 * HIPS_SHARE
	var turn := Basis(Vector3.UP, hips_off)
	var hips_now := Transform3D(turn * hips.basis, turn * hips.origin)
	var poses: Array[Array] = []
	for i in _legs.size():
		var leg := _legs[i]
		poses.append([skeleton.get_bone_global_pose(leg.thigh), skeleton.get_bone_global_pose(leg.calf), skeleton.get_bone_global_pose(leg.foot)])
		if leg.step >= 0.0:
			# His weight is on the other foot.
			var up := sin(PI * leg.step) * firm
			var other := (skeleton.get_bone_global_pose(_legs[1 - i].foot).origin).rotated(Vector3.UP, off[1 - i]) - hips_now.origin
			hips_now.origin += Vector3(other.x, 0.0, other.z).normalized() * SWAY * up + Vector3.DOWN * DIP * up
	var above := skeleton.get_bone_global_pose(skeleton.get_bone_parent(_hips))
	var hips_turned := hips_now.basis.get_rotation_quaternion()
	skeleton.set_bone_pose_rotation(_hips, above.basis.get_rotation_quaternion().inverse() * hips_turned)
	skeleton.set_bone_pose_position(_hips, above.affine_inverse() * hips_now.origin)
	skeleton.set_bone_pose_rotation(_spine, hips_turned.inverse() * spine)
	for i in _legs.size():
		var leg := _legs[i]
		var up := sin(PI * leg.step) * firm if leg.step >= 0.0 else 0.0
		var foot: Transform3D = poses[i][2]
		var side := Vector3.RIGHT.rotated(Vector3.UP, off[i])
		var there := Transform3D(Basis(side, TOES * up) * Basis(Vector3.UP, off[i]) * foot.basis, foot.origin.rotated(Vector3.UP, off[i]) + Vector3.UP * LIFT * up)
		_bend(skeleton, leg, poses[i], hips_now * hips.affine_inverse(), hips_turned, there, (off[i] + hips_off) * 0.5)


## Bends a leg whose bones stood at pose so that its foot goes there; its hip has gone along with the hips (moved, now turned
## hips_turned) and its knee turns by knee_off (radians).
func _bend(skeleton: Skeleton3D, leg: Leg, pose: Array, moved: Transform3D, hips_turned: Quaternion, there: Transform3D, knee_off: float) -> void:
	var thigh: Transform3D = pose[0]
	var calf: Transform3D = pose[1]
	var foot: Transform3D = pose[2]
	var upper_length := thigh.origin.distance_to(calf.origin)
	var lower_length := calf.origin.distance_to(foot.origin)
	var hip := moved * thigh.origin
	var way := there.origin - hip
	var span := minf(way.length(), (upper_length + lower_length) * 0.999)
	way = way.normalized()
	# The knee stays on the side it was.
	var was := (foot.origin - thigh.origin).normalized()
	var bent := (calf.origin - thigh.origin).slide(was)
	if bent.length() < 0.015:
		bent = Vector3.BACK.slide(was)
	var knee_way := bent.rotated(Vector3.UP, knee_off).slide(way).normalized()
	var along := (upper_length * upper_length - lower_length * lower_length + span * span) / (2.0 * span)
	var knee := hip + way * along + knee_way * sqrt(maxf(upper_length * upper_length - along * along, 0.0))
	var ankle := hip + way * span
	var thigh_turned := _between(calf.origin - thigh.origin, bent, knee - hip, knee_way) * thigh.basis.get_rotation_quaternion()
	var calf_turned := _between(foot.origin - calf.origin, bent, ankle - knee, knee_way) * calf.basis.get_rotation_quaternion()
	skeleton.set_bone_pose_rotation(leg.thigh, hips_turned.inverse() * thigh_turned)
	skeleton.set_bone_pose_rotation(leg.calf, thigh_turned.inverse() * calf_turned)
	skeleton.set_bone_pose_rotation(leg.foot, calf_turned.inverse() * there.basis.get_rotation_quaternion())


## The turn that takes a bone going one way with its knee on a side to going another with the knee on another side.
static func _between(one: Vector3, one_side: Vector3, other: Vector3, other_side: Vector3) -> Quaternion:
	return (_frame(other, other_side) * _frame(one, one_side).transposed()).get_rotation_quaternion()


static func _frame(way: Vector3, side: Vector3) -> Basis:
	var y := way.normalized()
	var x := y.cross(side).normalized()
	return Basis(x, y, x.cross(y))
