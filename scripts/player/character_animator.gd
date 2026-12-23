class_name CharacterAnimator
extends AnimationTree
## Animation tree for the hero (models/hero/hero.gltf, the Universal Animation Library rig), built in
## code. The hero faces the mouse whichever way it runs, so it has a run for each of eight directions
## (art/blender/hero_moves.py): the hips turn half way toward the way it goes and the chest stays on the
## mouse. Layers on top of each other:
## - locomotion: the guard and the eight runs, blended by the way the hero moves;
## - upper body: strikes, casts and flinches on the spine, arms and head. Standing still, the hips and
##   legs join in (the step into a strike, the crouch of a cast); running, they keep running;
## - full body: a roll, a dash, a leap;
## - held: the Whirlwind, clip after clip (its legs run on under it if it walks), and death, which plays
##   once and stays down.
## HeroPose smooths the seams between them. Clip names are the game's own (hero.py exports them under
## these names). Add it as a child of the model's root (next to its AnimationPlayer) and call setup().

## The upper-body moves have this bone and everything above it.
const UPPER_ROOT_BONE := "spine_01"
const LOOPED: Array[StringName] = [&"Idle", &"Run_F", &"Run_FL", &"Run_L", &"Run_BL", &"Run_B", &"Run_BR", &"Run_R", &"Run_FR"]
## The runs and the way each goes (x = right, y = ahead).
const RUNS: Dictionary[StringName, Vector2] = {
	&"Run_F": Vector2(0.0, 1.0), &"Run_FR": Vector2(0.7071, 0.7071), &"Run_R": Vector2(1.0, 0.0), &"Run_BR": Vector2(0.7071, -0.7071),
	&"Run_B": Vector2(0.0, -1.0), &"Run_BL": Vector2(-0.7071, -0.7071), &"Run_L": Vector2(-1.0, 0.0), &"Run_FL": Vector2(-0.7071, 0.7071),
}
## Ground speed (m/s) at which the runs' feet don't slide, in the game's scale (hero_moves.py's RUN_SPEED).
const RUN_ANIMATION_SPEED := 6.5
## How quickly the legs follow the way the hero moves (higher is snappier), and how quickly they join a
## strike once it stands (per second).
const LOCOMOTION_SHARPNESS := 16.0
const STANCE_PER_SECOND := 9.0
## How long (s) one move takes to melt into the next: into a strike, out of one, and to and from the
## whole-body moves.
const SOFT_STRIKE := 0.07
const SOFT_OUT := 0.2
const SOFT_FULL := 0.08

## The move on a layer: its clip, how far in it is (s), how fast it plays, and its length (0: none).
class Move:
	var clip: AnimationNodeAnimation
	var seeks: Array[StringName] = []
	var time := 0.0
	## The time the pose shows this frame.
	var shown := 0.0
	var speed := 1.0
	var length := 0.0
	## Stays at its end instead of giving way (death, a leap in the air).
	var stays := false
	## The clips it goes on into, one after the other.
	var next: Array[StringName] = []

	func playing() -> bool:
		return length > 0.0

var _upper := Move.new()
var _lower_clip: AnimationNodeAnimation
var _full := Move.new()
var _held := Move.new()
var _held_lower_clip: AnimationNodeAnimation
## What's held leaves the legs to run when the hero moves.
var _held_walks := false
var _missing_warned: Dictionary = {}
var _pose: HeroPose
## Which way the legs go (x = right, y = ahead; length 0..1): asked for and shown.
var _way := Vector2.ZERO
var _way_shown := Vector2.ZERO
var _pace := 1.0
## 1 while the hero stands (its legs join its strikes) .. 0 while it runs.
var _stance := 1.0
## The slam that ends a leap starts in this many seconds (below 0: none).
var _slam_in := -1.0


func setup(_model_scale := 1.0) -> void:
	anim_player = NodePath("../AnimationPlayer")
	callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	var player := get_node(anim_player) as AnimationPlayer
	for name in LOOPED:
		if player.has_animation(name):
			player.get_animation(name).loop_mode = Animation.LOOP_LINEAR
	var skeleton := get_node(root_node).find_children("*", "Skeleton3D", true, false)[0] as Skeleton3D
	_pose = HeroPose.new()
	skeleton.add_child(_pose)
	# Before the cloth, which hangs from the pose this leaves.
	skeleton.move_child(_pose, 0)
	var upper_paths: Array[NodePath] = []
	var lower_paths: Array[NodePath] = []
	_sort_bones(skeleton, upper_paths, lower_paths)

	var tree := AnimationNodeBlendTree.new()
	var locomotion := AnimationNodeBlendSpace2D.new()
	# All of them keep time together, shown or not, so the feet stay in step from one to the next.
	locomotion.sync = true
	locomotion.add_blend_point(_clip(&"Idle"), Vector2.ZERO, -1, &"idle")
	for name in RUNS:
		locomotion.add_blend_point(_clip(name), RUNS[name], -1, name)
	tree.add_node(&"Locomotion", locomotion)
	tree.add_node(&"Pace", AnimationNodeTimeScale.new())
	tree.connect_node(&"Pace", 0, &"Locomotion")

	_upper.clip = _add_move(tree, &"Upper", &"Pace", upper_paths)
	_lower_clip = _add_move(tree, &"Lower", &"Upper", lower_paths)
	_upper.seeks = [&"parameters/UpperSeek/seek_request", &"parameters/LowerSeek/seek_request"]
	_full.clip = _add_move(tree, &"Full", &"Lower")
	_full.seeks = [&"parameters/FullSeek/seek_request"]
	_held.clip = _add_move(tree, &"Held", &"Full", upper_paths)
	_held_lower_clip = _add_move(tree, &"HeldLower", &"Held", lower_paths)
	_held.seeks = [&"parameters/HeldSeek/seek_request", &"parameters/HeldLowerSeek/seek_request"]
	tree.connect_node(&"output", 0, &"HeldLower")
	tree_root = tree
	active = true


func _process(delta: float) -> void:
	if _slam_in >= 0.0:
		_slam_in -= delta
		if _slam_in < 0.0:
			play_full(&"Leap_Slam")
	_way_shown = _way_shown.lerp(_way, 1.0 - exp(-LOCOMOTION_SHARPNESS * delta))
	_stance = move_toward(_stance, 0.0 if _way.length() > 0.1 else 1.0, STANCE_PER_SECOND * delta)
	set(&"parameters/Locomotion/blend_position", _way_shown)
	set(&"parameters/Pace/scale", lerpf(1.0, _pace, clampf(_way_shown.length() * 2.0, 0.0, 1.0)))
	_run(_upper, delta, SOFT_OUT)
	_run(_full, delta, SOFT_OUT)
	_run(_held, delta, SOFT_OUT)
	var upper := 1.0 if _upper.playing() else 0.0
	var held := 1.0 if _held.playing() else 0.0
	var stance := smoothstep(0.0, 1.0, _stance)
	set(&"parameters/Upper/blend_amount", upper)
	set(&"parameters/Lower/blend_amount", upper * stance)
	set(&"parameters/Full/blend_amount", 1.0 if _full.playing() else 0.0)
	set(&"parameters/Held/blend_amount", held)
	set(&"parameters/HeldLower/blend_amount", held * (stance if _held_walks else 1.0))
	_pose.upper = StrikeMoves.WHIRL.has(held_clip()) if _held.playing() else _upper.playing() and not _full.playing()
	advance(delta)


## direction: movement relative to where the model faces (x = right, y = forward), length 0..1;
## speed: ground speed in m/s, which sets how fast the feet move.
func set_locomotion(direction: Vector2, speed: float) -> void:
	_way = direction.limit_length(1.0)
	if _way.length() > 0.1:
		_way = _way.normalized()
		_pace = clampf(speed / RUN_ANIMATION_SPEED, 0.6, 1.7)
	else:
		_way = Vector2.ZERO


## Which way the legs go now (x = right, y = ahead).
func way() -> Vector2:
	return _way_shown


## Plays a move on the upper body (and the legs, standing still); seconds > 0 fits the clip into that
## time.
func play_upper(animation: StringName, seconds := 0.0) -> void:
	if _start(_upper, animation, seconds):
		_lower_clip.animation = animation
		_pose.soften(SOFT_STRIKE)


## The same at a multiple of the clip's own speed (a strike of the chain).
func play_strike(animation: StringName, speed := 1.0) -> void:
	play_upper(animation)
	_upper.speed = speed


## True while an upper-body move is playing.
func is_upper_busy() -> bool:
	return _upper.playing()


## The strike or cast the pose shows this frame, and how far in it is (s of the clip).
func shown_strike() -> StringName:
	return _upper.clip.animation if _upper.playing() else &""


func shown_time() -> float:
	return _upper.shown


## Plays a move on the whole body (dodge, dash); seconds > 0 fits the clip into that time. stays: it
## holds its last pose until another one starts or stop_full().
func play_full(animation: StringName, seconds := 0.0, stays := false) -> void:
	if _start(_full, animation, seconds):
		_full.stays = stays
		_slam_in = -1.0
		_pose.soften(SOFT_FULL)


func stop_full() -> void:
	_slam_in = -1.0
	if _full.playing():
		_full.length = 0.0
		_pose.soften(SOFT_OUT)


## A leap that lands in landing seconds: up from a crouch with the weapon overhead, then the slam, whose
## blade meets the ground as the hero does.
func play_leap(landing: float) -> void:
	var slam_in := maxf(landing - StrikeMoves.SLAM_HIT, 0.05)
	play_full(&"Leap_Up", minf(slam_in, _length(&"Leap_Up")), true)
	_slam_in = slam_in


## Holds a whole-body animation until release(): death plays once and stays down.
func hold(animation: StringName, speed := 1.0) -> void:
	hold_all([animation])
	_held.speed = speed


## Holds one clip after the other, each running on from the one before, until release() or let_go().
## walks: the legs run on under them while the hero moves.
func hold_all(animations: Array[StringName], walks := false) -> void:
	if _start(_held, animations[0], 0.0):
		_held_lower_clip.animation = animations[0]
		_held.next = animations.slice(1)
		_held.stays = true
		_held_walks = walks
		_pose.soften(SOFT_FULL)


## What's held, and how far in it is (s of the clip) in the pose shown this frame; &"" for nothing.
func held_clip() -> StringName:
	return _held.clip.animation if _held.playing() else &""


func held_time() -> float:
	return _held.shown


func release() -> void:
	if _held.playing():
		_held.length = 0.0
		_pose.soften(SOFT_FULL)


## What's held plays out like a strike does: the legs may run, and the next strike or cast cuts it off.
func let_go() -> void:
	if not _held.playing():
		return
	var time := _held.time
	play_upper(held_clip())
	_upper.time = time
	_held.length = 0.0
	_pose.soften(SOFT_OUT)


## Moves a layer's move on; one that's over goes on into its next clip or gives way to what's under it.
func _run(move: Move, delta: float, soft: float) -> void:
	if not move.playing():
		return
	if move.time >= move.length:
		if not move.next.is_empty():
			var over := move.time - move.length
			var next := move.next
			_start(move, next[0], 0.0)
			if move == _held:
				_held_lower_clip.animation = next[0]
			move.time = over
			move.stays = true
			move.next = next.slice(1)
		elif move.stays:
			move.time = move.length
		else:
			move.length = 0.0
			_pose.soften(soft)
			return
	for seek in move.seeks:
		set(seek, move.time)
	move.shown = move.time
	move.time += delta * move.speed


func _start(move: Move, animation: StringName, seconds: float) -> bool:
	if not _has(animation):
		return false
	move.clip.animation = animation
	move.time = 0.0
	move.length = _length(animation)
	move.speed = move.length / seconds if seconds > 0.0 else 1.0
	move.stays = false
	move.next = []
	return true


func _length(animation: StringName) -> float:
	return (get_node(anim_player) as AnimationPlayer).get_animation(animation).length


func _has(animation: StringName) -> bool:
	if (get_node(anim_player) as AnimationPlayer).has_animation(animation):
		return true
	if not _missing_warned.has(animation):
		_missing_warned[animation] = true
		push_warning("Missing animation: %s" % animation)
	return false


## Every bone of the skeleton: those from UPPER_ROOT_BONE up, and the rest (hips and legs).
func _sort_bones(skeleton: Skeleton3D, upper: Array[NodePath], lower: Array[NodePath]) -> void:
	var skeleton_path := get_node(root_node).get_path_to(skeleton)
	var upper_root := skeleton.find_bone(UPPER_ROOT_BONE)
	for bone in skeleton.get_bone_count():
		var ancestor := bone
		while ancestor != -1 and ancestor != upper_root:
			ancestor = skeleton.get_bone_parent(ancestor)
		var path := NodePath("%s:%s" % [skeleton_path, skeleton.get_bone_name(bone)])
		if ancestor == upper_root:
			upper.append(path)
		else:
			lower.append(path)


## A layer over `below` that shows a clip on the bones given (none: all of them): the clip, the seek that
## sets its time and the blend, named after the layer. Returns the clip.
static func _add_move(tree: AnimationNodeBlendTree, layer: String, below: StringName, bones: Array[NodePath] = []) -> AnimationNodeAnimation:
	var clip := _clip(&"Idle")
	tree.add_node(layer + "Clip", clip)
	tree.add_node(layer + "Seek", AnimationNodeTimeSeek.new())
	tree.connect_node(layer + "Seek", 0, layer + "Clip")
	var blend := AnimationNodeBlend2.new()
	blend.filter_enabled = not bones.is_empty()
	for path in bones:
		blend.set_filter_path(path, true)
	tree.add_node(layer, blend)
	tree.connect_node(layer, 0, below)
	tree.connect_node(layer, 1, layer + "Seek")
	return clip


static func _clip(animation: StringName) -> AnimationNodeAnimation:
	var clip := AnimationNodeAnimation.new()
	clip.animation = animation
	return clip
