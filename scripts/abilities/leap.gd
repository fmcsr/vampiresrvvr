class_name Leap
extends Ability
## Shared base for the powers that leap (Earthquake Leap, Skyfall): the hero crouches, jumps to the aim
## point in an arc and comes down on it. No damage is taken from the crouch to the landing.

enum Phase { READY, CROUCH, AIRBORNE }

@export var max_distance := 9.0
## The crouch before the jump (s); the hero stands still meanwhile.
@export var windup := 0.12
@export var leap_duration := 0.6
@export var peak_height := 2.6
## Share of the leap spent rising; the fall keeps speeding up until the landing.
@export var rise_share := 0.55

var _phase := Phase.READY
## Where it lands.
var _target := Vector3.ZERO
var _air_time := 0.0
## The clips of the leap (CharacterAnimator.play_leap()).
var _moves := &"Leap"


func activate() -> void:
	var offset := player.aim_point - player.global_position
	offset.y = 0.0
	_target = _landing_spot(player.global_position + offset.limit_length(max_distance))
	_phase = Phase.CROUCH
	# A dash that doesn't move: rooted and safe while crouching. The jump starts in _tick().
	player.start_dash(Vector3.ZERO, windup, false, offset)
	player.hold_swing(windup + leap_duration)
	player.animator.play_leap(windup + leap_duration, _moves)


func _tick(delta: float) -> void:
	match _phase:
		Phase.CROUCH:
			if not player.is_dashing():
				_jump()
		Phase.AIRBORNE:
			_air_time += delta
			if player.is_dashing():
				var progress := clampf(_air_time / leap_duration, 0.0, 1.0)
				var height := _arc(progress) * peak_height
				player.set_model_height(height)
				_fly(progress, height)
			else:
				_phase = Phase.READY
				player.set_model_height(0.0)
				_land()


func _jump() -> void:
	_phase = Phase.AIRBORNE
	_air_time = 0.0
	var offset := _target - player.global_position
	offset.y = 0.0
	player.start_dash(offset / leap_duration, leap_duration, false, Vector3.ZERO, true)
	_take_off()


## Where the leap really ends: a wall, a pillar or the boss ring's wall on the way stops it
## short (the leap passes over enemies), so what marks the landing shows where it will be.
func _landing_spot(aim: Vector3) -> Vector3:
	var body := player.get_node("CollisionShape3D") as CollisionShape3D
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = body.shape
	query.transform = body.global_transform
	query.motion = aim - player.global_position
	query.collision_mask = player.collision_mask & ~(Player.ENEMY_COLLISION_BIT | GroundField.LEDGE_LAYER)
	query.exclude = [player.get_rid()]
	var free_share := player.get_world_3d().direct_space_state.cast_motion(query)[0]
	return Game.on_ground(player.global_position + query.motion * free_share)


## Height of the leap (0..1) at progress 0..1: a quick rise that slows at the top, then a fall
## that keeps speeding up until the impact.
func _arc(progress: float) -> float:
	if progress < rise_share:
		var rise := progress / rise_share
		return 1.0 - (1.0 - rise) * (1.0 - rise)
	var fall := (progress - rise_share) / (1.0 - rise_share)
	return 1.0 - fall * fall * fall


## Subclasses: the feet leave the ground.
func _take_off() -> void:
	pass


## Subclasses: every physics frame in the air, progress 0..1 of the way there and height m up.
func _fly(_progress: float, _height: float) -> void:
	pass


## Subclasses: the hero has come down.
func _land() -> void:
	pass
