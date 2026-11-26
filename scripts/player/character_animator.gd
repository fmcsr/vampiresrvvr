class_name CharacterAnimator
extends AnimationTree
## Animation tree for the hero (models/hero/hero.gltf, the Universal Animation Library rig), built in
## code. The hero faces the mouse whichever way it runs: running ahead or to a side, the run plays
## forward with the hips turned toward the way it goes; running back, the run plays backward (a
## backpedal) with the hips turned the other way. The spine turns back by as much (LegTurn), so the
## chest and head keep facing ahead. Layers on top of each other:
## - locomotion: idle blended into the run by ground speed;
## - upper body: one-shot actions on the spine, arms and head (sword swings, casts, flinches)
##   that play while the legs keep running;
## - full body: one-shot actions (the dodge roll, leaps) and held poses (the Whirlwind spin, death);
## - strike: an upper-body one-shot that plays over a full-body action (Skyfall's strike in mid-leap).
## Clip names are the game's own (art/blender/hero.py exports them under these names). Add it as a
## child of the model's root (next to its AnimationPlayer) and call setup().

## The upper-body actions move this bone and everything above it.
const UPPER_ROOT_BONE := "spine_01"
const LOOPED: Array[StringName] = [&"Idle", &"Run"]
## Ground speed (m/s) at which the run cycle's feet don't slide, for the model at scale 1.
const RUN_ANIMATION_SPEED := 5.36
const HOLD_FADE_PER_SECOND := 10.0
## The Leap clip lands this far into it (0..1): its take-off is 0.97 s of 2.25 s.
const LEAP_LANDING_AT := 0.43
## Running more than BACK_FROM (radians) off ahead switches the run to backward, and less than
## AHEAD_FROM switches it back: the band between keeps it from flipping to and fro.
const BACK_FROM := deg_to_rad(105.0)
const AHEAD_FROM := deg_to_rad(75.0)
## How quickly the hips follow the way the hero runs (higher is snappier).
const LEG_TURN_SHARPNESS := 14.0

var _model_scale := 1.0
var _upper_animation: AnimationNodeAnimation
var _full_animation: AnimationNodeAnimation
var _strike_animation: AnimationNodeAnimation
var _hold_animation: AnimationNodeAnimation
var _hold_target := 0.0
var _hold_amount := 0.0
var _missing_warned: Dictionary = {}
## Paths of the upper-body bones, for the one-shot filters.
var _upper_paths: Array[NodePath] = []
var _leg_turn: LegTurn
## Where the hips want to turn (radians, counter-clockwise from above), and whether the run plays
## backward.
var _leg_yaw_goal := 0.0
var _backward := false


## model_scale: the model's scale, so the run cycle matches the ground speed.
func setup(model_scale := 1.0) -> void:
	_model_scale = model_scale
	anim_player = NodePath("../AnimationPlayer")
	var player := get_node(anim_player) as AnimationPlayer
	for name in LOOPED:
		if player.has_animation(name):
			player.get_animation(name).loop_mode = Animation.LOOP_LINEAR
	_find_upper_bones()
	_leg_turn = LegTurn.new()
	(get_node(root_node).find_children("*", "Skeleton3D", true, false)[0] as Skeleton3D).add_child(_leg_turn)
	var tree := AnimationNodeBlendTree.new()

	var locomotion := AnimationNodeBlendSpace1D.new()
	locomotion.add_blend_point(_clip(&"Idle"), 0.0, -1, &"idle")
	locomotion.add_blend_point(_clip(&"Run"), 1.0, -1, &"run")
	tree.add_node(&"Locomotion", locomotion)
	tree.add_node(&"LocomotionSpeed", AnimationNodeTimeScale.new())
	tree.connect_node(&"LocomotionSpeed", 0, &"Locomotion")

	_upper_animation = _clip(&"Idle")
	tree.add_node(&"UpperClip", _upper_animation)
	tree.add_node(&"UpperSpeed", AnimationNodeTimeScale.new())
	tree.connect_node(&"UpperSpeed", 0, &"UpperClip")
	tree.add_node(&"Upper", _upper_body_shot())
	tree.connect_node(&"Upper", 0, &"LocomotionSpeed")
	tree.connect_node(&"Upper", 1, &"UpperSpeed")

	_full_animation = _clip(&"Idle")
	tree.add_node(&"FullClip", _full_animation)
	tree.add_node(&"FullSpeed", AnimationNodeTimeScale.new())
	tree.connect_node(&"FullSpeed", 0, &"FullClip")
	var full := AnimationNodeOneShot.new()
	full.fadein_time = 0.05
	full.fadeout_time = 0.12
	tree.add_node(&"Full", full)
	tree.connect_node(&"Full", 0, &"Upper")
	tree.connect_node(&"Full", 1, &"FullSpeed")

	_strike_animation = _clip(&"Idle")
	tree.add_node(&"StrikeClip", _strike_animation)
	tree.add_node(&"StrikeSpeed", AnimationNodeTimeScale.new())
	tree.connect_node(&"StrikeSpeed", 0, &"StrikeClip")
	tree.add_node(&"Strike", _upper_body_shot())
	tree.connect_node(&"Strike", 0, &"Full")
	tree.connect_node(&"Strike", 1, &"StrikeSpeed")

	_hold_animation = _clip(&"Idle")
	tree.add_node(&"HoldClip", _hold_animation)
	tree.add_node(&"HoldSeek", AnimationNodeTimeSeek.new())
	tree.connect_node(&"HoldSeek", 0, &"HoldClip")
	tree.add_node(&"HoldSpeed", AnimationNodeTimeScale.new())
	tree.connect_node(&"HoldSpeed", 0, &"HoldSeek")
	tree.add_node(&"Hold", AnimationNodeBlend2.new())
	tree.connect_node(&"Hold", 0, &"Strike")
	tree.connect_node(&"Hold", 1, &"HoldSpeed")
	tree.connect_node(&"output", 0, &"Hold")

	tree_root = tree
	active = true


func _process(delta: float) -> void:
	_hold_amount = move_toward(_hold_amount, _hold_target, HOLD_FADE_PER_SECOND * delta)
	set(&"parameters/Hold/blend_amount", _hold_amount)
	# A whole-body action (a roll, a leap, the spin, death) straightens the hips. They swing through
	# straight ahead when the run flips between forward and backward.
	var goal := 0.0 if get(&"parameters/Full/active") or _hold_amount > 0.0 else _leg_yaw_goal
	_leg_turn.yaw = lerpf(_leg_turn.yaw, goal, 1.0 - exp(-LEG_TURN_SHARPNESS * delta))


## direction: movement relative to where the model faces (x = right, y = forward), length 0..1;
## speed: ground speed in m/s, which sets how fast the feet move.
func set_locomotion(direction: Vector2, speed: float) -> void:
	var amount := clampf(direction.length(), 0.0, 1.0)
	set(&"parameters/Locomotion/blend_position", amount)
	var moving := amount > 0.1
	if moving:
		# Counter-clockwise from above, like rotation.y: 0 ahead, PI / 2 to the left.
		var angle := atan2(-direction.x, direction.y)
		if _backward and absf(angle) < AHEAD_FROM:
			_backward = false
		elif not _backward and absf(angle) > BACK_FROM:
			_backward = true
		_leg_yaw_goal = wrapf(angle + PI, -PI, PI) if _backward else angle
	else:
		_leg_yaw_goal = 0.0
	var cycle := speed / (RUN_ANIMATION_SPEED * _model_scale) if moving else 1.0
	set(&"parameters/LocomotionSpeed/scale", clampf(cycle, 0.6, 2.2) * (-1.0 if moving and _backward else 1.0))


## True while the run plays backward (the hero backpedals).
func is_backpedaling() -> bool:
	return _backward and get(&"parameters/LocomotionSpeed/scale") < 0.0


## How far the hips are turned (radians, counter-clockwise from above).
func leg_yaw() -> float:
	return _leg_turn.yaw


## Plays an action on the upper body only; seconds > 0 fits the clip into that time.
func play_upper(animation: StringName, seconds := 0.0) -> void:
	if _fit(_upper_animation, &"parameters/UpperSpeed/scale", animation, seconds):
		set(&"parameters/Upper/request", AnimationNodeOneShot.ONE_SHOT_REQUEST_FIRE)


## True while an upper-body action is playing.
func is_upper_busy() -> bool:
	return get(&"parameters/Upper/active")


## Plays an action on the whole body (dodge, leap); seconds > 0 fits the clip into that time.
func play_full(animation: StringName, seconds := 0.0) -> void:
	if _fit(_full_animation, &"parameters/FullSpeed/scale", animation, seconds):
		set(&"parameters/Full/request", AnimationNodeOneShot.ONE_SHOT_REQUEST_FIRE)


## Plays an upper-body action that shows even over a whole-body one (Skyfall strikes while the
## legs keep the leap); seconds > 0 fits the clip into that time.
func play_strike(animation: StringName, seconds := 0.0) -> void:
	if _fit(_strike_animation, &"parameters/StrikeSpeed/scale", animation, seconds):
		set(&"parameters/Strike/request", AnimationNodeOneShot.ONE_SHOT_REQUEST_FIRE)


## Holds a whole-body animation until release(): played on from `from` seconds at `speed`, or
## frozen there with speed 0 (the Whirlwind spin's pose); death plays once and stays down.
func hold(animation: StringName, speed := 1.0, from := 0.0) -> void:
	if not _has(animation):
		return
	_hold_animation.animation = animation
	set(&"parameters/HoldSpeed/scale", speed)
	set(&"parameters/HoldSeek/seek_request", from)
	_hold_target = 1.0


func release() -> void:
	_hold_target = 0.0


func _fit(clip: AnimationNodeAnimation, scale_parameter: StringName, animation: StringName, seconds: float) -> bool:
	if not _has(animation):
		return false
	clip.animation = animation
	var length := (get_node(anim_player) as AnimationPlayer).get_animation(animation).length
	set(scale_parameter, length / seconds if seconds > 0.0 else 1.0)
	return true


func _has(animation: StringName) -> bool:
	if (get_node(anim_player) as AnimationPlayer).has_animation(animation):
		return true
	if not _missing_warned.has(animation):
		_missing_warned[animation] = true
		push_warning("Missing animation: %s" % animation)
	return false


## The upper body: UPPER_ROOT_BONE and every bone below it in the skeleton's tree.
func _find_upper_bones() -> void:
	var root := get_node(root_node)
	var skeleton := root.find_children("*", "Skeleton3D", true, false)[0] as Skeleton3D
	var skeleton_path := root.get_path_to(skeleton)
	var upper_root := skeleton.find_bone(UPPER_ROOT_BONE)
	for bone in skeleton.get_bone_count():
		var ancestor := bone
		while ancestor != -1 and ancestor != upper_root:
			ancestor = skeleton.get_bone_parent(ancestor)
		if ancestor == upper_root:
			_upper_paths.append(NodePath("%s:%s" % [skeleton_path, skeleton.get_bone_name(bone)]))


static func _clip(animation: StringName) -> AnimationNodeAnimation:
	var clip := AnimationNodeAnimation.new()
	clip.animation = animation
	return clip


## A one-shot that only moves the upper body.
func _upper_body_shot() -> AnimationNodeOneShot:
	var shot := AnimationNodeOneShot.new()
	shot.fadein_time = 0.05
	shot.fadeout_time = 0.15
	shot.filter_enabled = true
	for path in _upper_paths:
		shot.set_filter_path(path, true)
	return shot
