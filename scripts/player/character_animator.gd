class_name CharacterAnimator
extends AnimationTree
## Animation tree for the hero (models/hero/hero.gltf, the Universal Animation Library rig), built in
## code. The hero runs the way it faces, but strikes toward the mouse even as it runs elsewhere, so it has a
## run for each of eight directions (art/blender/hero_moves.py): the hips turn half way toward the way it goes
## and the chest stays on the mouse. Layers on top of each other:
## - locomotion: the guard and the eight runs of the weapon in hand (set_weapon()), blended by the way the
##   hero moves;
## - upper body: strikes, casts and flinches on the spine, arms and head. Standing still, the hips and
##   legs join in (the step into a strike, the crouch of a cast); running, they keep running;
## - full body: a roll, a dash, a leap, a special move;
## - held: death, which plays once and stays down.
## HeroPose smooths the seams between them and keeps his feet where they stand as he turns. Clip names are the
## game's own (hero.py exports them under these names). Add it as a child of the model's root (next to its AnimationPlayer) and call setup().

## The upper-body moves have this bone and everything above it.
const UPPER_ROOT_BONE := "spine_01"
## The weapons he stands and runs with each their own way (clip_of()).
const WEAPONS: Array[String] = ["Sword", "Axe", "Spear", "Daggers"]
## The runs and the way each goes (x = right, y = ahead).
const RUNS: Dictionary[StringName, Vector2] = {
	&"Run_F": Vector2(0.0, 1.0), &"Run_FR": Vector2(0.7071, 0.7071), &"Run_R": Vector2(1.0, 0.0), &"Run_BR": Vector2(0.7071, -0.7071),
	&"Run_B": Vector2(0.0, -1.0), &"Run_BL": Vector2(-0.7071, -0.7071), &"Run_L": Vector2(-1.0, 0.0), &"Run_FL": Vector2(-0.7071, 0.7071),
}
## Ground speed (m/s) at which the runs' feet don't slide, in the game's scale (hero_moves.py's RUN_SPEED).
const RUN_ANIMATION_SPEED := 6.5
## Moves his left hand has to be empty for.
const EMPTY_LEFT_HAND: Array[StringName] = [&"Bow", &"Cast_Shoot", &"Cast_Raise", &"Drink"]
## How quickly the legs follow the way the hero moves (higher is snappier), and how quickly they join a
## strike once it stands (per second).
const LOCOMOTION_SHARPNESS := 16.0
const STANCE_PER_SECOND := 9.0
## How long (s) one move takes to melt into the next: into a strike, out of one, and to and from the
## whole-body moves.
const SOFT_STRIKE := 0.07
const SOFT_OUT := 0.2
const SOFT_FULL := 0.08
const SOFT_LOWER := 0.35
## A strike that follows the last one within this long (s) of its turn runs straight on from it: the two clips are one
## movement (hero_moves.py's chains).
const ON_TIME := 0.06

## The move on a layer: its clip, how far in it is (s), how fast it plays, and its length (0: none).
class Move:
	var clip: AnimationNodeAnimation
	var seeks: Array[StringName] = []
	var time := 0.0
	## The time the pose shows this frame.
	var shown := 0.0
	var speed := 1.0
	var length := 0.0
	## How long (s) it takes to melt into what comes after it.
	var soft := SOFT_OUT
	## Stays at its end instead of giving way (death, a leap in the air).
	var stays := false
	## It goes no farther than this for now (s): a bow kept drawn.
	var halt := INF
	## It goes round and round between these two times (s) until it's ended; zero: it doesn't.
	var round := Vector2.ZERO

	func playing() -> bool:
		return length > 0.0

## The kind of weapon in hand, and the clips he stands and runs with it by, under the sword's names.
var _weapon := "Sword"
var _ground: Dictionary[StringName, AnimationNodeAnimation] = {}
var _upper := Move.new()
var _lower_clip: AnimationNodeAnimation
var _full := Move.new()
var _held := Move.new()
var _missing_warned: Dictionary = {}
var _pose: HeroPose
## Which way the legs go (x = right, y = ahead; length 0..1): asked for and shown.
var _way := Vector2.ZERO
var _way_shown := Vector2.ZERO
var _pace := 1.0
## 1 while the hero stands (its legs join its strikes) .. 0 while it runs.
var _stance := 1.0
## The slam that ends a leap starts in this many seconds (below 0: none), and its clip.
var _slam_in := -1.0
var _slam := &"Leap_Slam"


func setup(_model_scale := 1.0) -> void:
	anim_player = NodePath("../AnimationPlayer")
	callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	var player := get_node(anim_player) as AnimationPlayer
	_ground[&"Idle"] = _clip(&"Idle")
	for name in RUNS:
		_ground[name] = _clip(name)
	for weapon in WEAPONS:
		for name in _ground:
			player.get_animation(clip_of(weapon, name)).loop_mode = Animation.LOOP_LINEAR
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
	for name in _ground:
		locomotion.add_blend_point(_ground[name], RUNS.get(name, Vector2.ZERO), -1, name)
	tree.add_node(&"Locomotion", locomotion)
	tree.add_node(&"Pace", AnimationNodeTimeScale.new())
	tree.connect_node(&"Pace", 0, &"Locomotion")

	_upper.clip = _add_move(tree, &"Upper", &"Pace", upper_paths)
	_lower_clip = _add_move(tree, &"Lower", &"Upper", lower_paths)
	_upper.seeks = [&"parameters/UpperSeek/seek_request", &"parameters/LowerSeek/seek_request"]
	_full.clip = _add_move(tree, &"Full", &"Lower")
	_full.seeks = [&"parameters/FullSeek/seek_request"]
	_held.clip = _add_move(tree, &"Held", &"Full")
	_held.seeks = [&"parameters/HeldSeek/seek_request"]
	tree.connect_node(&"output", 0, &"Held")
	tree_root = tree
	active = true


func _process(delta: float) -> void:
	if _slam_in >= 0.0:
		_slam_in -= delta
		if _slam_in < 0.0:
			play_full(_slam)
	_way_shown = _way_shown.lerp(_way, 1.0 - exp(-LOCOMOTION_SHARPNESS * delta))
	_stance = move_toward(_stance, 0.0 if _way.length() > 0.1 else 1.0, STANCE_PER_SECOND * delta)
	set(&"parameters/Locomotion/blend_position", _way_shown)
	set(&"parameters/Pace/scale", lerpf(1.0, _pace, clampf(_way_shown.length() * 2.0, 0.0, 1.0)))
	_run(_upper, delta)
	_run(_full, delta)
	_run(_held, delta)
	var upper := 1.0 if _upper.playing() else 0.0
	var stance := smoothstep(0.0, 1.0, _stance)
	var whole := _full.playing() or _held.playing()
	set(&"parameters/Upper/blend_amount", upper)
	set(&"parameters/Lower/blend_amount", upper * stance)
	set(&"parameters/Full/blend_amount", 1.0 if _full.playing() else 0.0)
	set(&"parameters/Held/blend_amount", 1.0 if _held.playing() else 0.0)
	_pose.upper = _upper.playing() and not whole
	_pose.stands = stance if not whole else 0.0
	_pose.busy = _upper.playing() and StrikeMoves.ALL.has(_upper.clip.animation)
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


## The clip a hero with a weapon of that kind stands or runs by: "Idle" or one of RUNS, the sword's own names.
static func clip_of(weapon: String, name: StringName) -> StringName:
	return name if weapon == "Sword" else StringName("%s_%s" % [weapon, name])


## The hero has a weapon of another kind in hand: he stands and runs with it its own way.
func set_weapon(kind: String) -> void:
	if kind == _weapon:
		return
	_weapon = kind
	for name in _ground:
		_ground[name].animation = clip_of(kind, name)
	_pose.soften(SOFT_OUT)


## The move under way needs his left hand empty.
func uses_left_hand() -> bool:
	return _upper.playing() and not _full.playing() and _upper.clip.animation in EMPTY_LEFT_HAND


## Plays a move on the upper body (and the legs, standing still); seconds > 0 fits the clip into that
## time.
func play_upper(animation: StringName, seconds := 0.0) -> void:
	if _start(_upper, animation, seconds):
		_lower_clip.animation = animation
		_pose.soften(SOFT_STRIKE)


## The same at a multiple of the clip's own speed: a strike of the chain, which runs on from the one before it.
func play_strike(animation: StringName, speed := 1.0) -> void:
	var late := _since_turn(animation)
	if absf(late) <= ON_TIME and _start(_upper, animation, 0.0):
		_lower_clip.animation = animation
		_upper.time = maxf(late, 0.0)
	else:
		play_upper(animation)
	_upper.speed = speed


## How long ago (s of its clip) the strike under way came to where `next` takes over from it; INF when `next` isn't the
## one that follows it.
func _since_turn(next: StringName) -> float:
	var last := _upper.clip.animation
	if not _upper.playing() or not StrikeMoves.ALL.has(last) or last.get_slice("_", 0) != next.get_slice("_", 0) \
			or last.get_slice("_", 1).to_int() % 3 + 1 != next.get_slice("_", 1).to_int():
		return INF
	return _upper.time - float(StrikeMoves.ALL[last]["next"])


## He raises his weapon to the sky and holds it there until lower_weapon().
func raise_weapon() -> void:
	play_upper(&"Call_Up")
	_upper.round = StrikeMoves.CALL_ROUND


func lower_weapon() -> void:
	if _upper.playing() and _upper.clip.animation == &"Call_Up":
		_upper.length = 0.0
		if not _full.playing():
			_pose.soften(SOFT_LOWER)


## Keeps an upper-body move from going on past `at` (s of its clip) while it's under way; INF lets it go on.
func halt_upper(animation: StringName, at: float) -> void:
	if _upper.playing() and _upper.clip.animation == animation:
		_upper.halt = at


## True while an upper-body move is playing.
func is_upper_busy() -> bool:
	return _upper.playing()


## How far in a move is (s of its clip) in the pose shown this frame, whichever part of him plays it; below 0
## when it isn't under way.
func time_in(animation: StringName) -> float:
	for move: Move in [_held, _full, _upper]:
		if move.playing() and move.clip.animation == animation:
			return move.shown
	return -1.0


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


## A leap that lands in landing seconds: up from a crouch, then the slam. moves is which one: &"Leap" has the
## weapon overhead and brings its blade down as the hero lands, &"Stomp" comes down with both feet and a fist.
func play_leap(landing: float, moves := &"Leap") -> void:
	var up := StringName(moves + "_Up")
	var slam_in := maxf(landing - StrikeMoves.SLAM_HIT, 0.05)
	play_full(up, minf(slam_in, _length(up)), true)
	_slam = StringName(moves + "_Slam")
	_slam_in = slam_in


## A move on the whole body plays out like a strike does: the legs may run, and the next strike or cast cuts it off.
func let_go_full() -> void:
	if not _full.playing():
		return
	var time := _full.time
	play_upper(_full.clip.animation)
	_upper.time = time
	_upper.shown = time
	_full.length = 0.0
	_pose.soften(SOFT_OUT)


## Plays a whole-body animation over all the others that stays at its end: death.
func hold(animation: StringName) -> void:
	if _start(_held, animation, 0.0):
		_held.stays = true
		_pose.soften(SOFT_FULL)


## What's held; &"" for nothing.
func held_clip() -> StringName:
	return _held.clip.animation if _held.playing() else &""


## Moves a layer's move on; one that's over gives way to what's under it.
func _run(move: Move, delta: float) -> void:
	if not move.playing():
		return
	move.time = minf(move.time, move.halt)
	if move.round != Vector2.ZERO and move.time >= move.round.y:
		move.time -= move.round.y - move.round.x
	if move.time >= move.length:
		if move.stays:
			move.time = move.length
		else:
			move.length = 0.0
			_pose.soften(move.soft)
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
	move.shown = 0.0
	move.length = _length(animation)
	move.speed = move.length / seconds if seconds > 0.0 else 1.0
	move.halt = INF
	move.round = Vector2.ZERO
	move.soft = SOFT_OUT
	if _weapon != "Sword" and StrikeMoves.SETTLE.has(animation):
		# What's left of it goes back to the sword's guard: he goes back to this weapon's instead.
		move.soft = (move.length - StrikeMoves.SETTLE[animation]) / move.speed
		move.length = StrikeMoves.SETTLE[animation]
	move.stays = false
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
