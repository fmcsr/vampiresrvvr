extends Ability
## Skyfall (ultimate): the Knight crouches, leaps high and crashes down on the aim point like a
## meteor, chopping as it lands: heavy area damage, knockback and a short stun. No damage is
## taken from the crouch to the landing. Enhanced: area +25%. Molten Crater: the crater burns
## for a while. Second Impact: a second, smaller shockwave hits the same spot shortly after.

## How far into the hero's Swing_C clip its sword lands (0..1); the Leap clip's landing is
## CharacterAnimator.LEAP_LANDING_AT.
const CHOP_HIT_AT := 0.4
## How long the burning ring takes to close on the landing spot: the cue before each impact (s).
const CUE_TIME := 0.35

enum Phase { READY, CROUCH, AIRBORNE }

@export var damage := 180.0
@export var radius := 5.5
@export var max_distance := 12.0
## The crouch before the jump (s); the player stands still and takes no damage meanwhile.
@export var windup := 0.15
@export var leap_duration := 0.8
@export var peak_height := 4.0
## Share of the leap spent rising; the fall keeps speeding up until the impact.
@export var rise_share := 0.55
## The chop starts this long before the impact (s).
@export var chop_time := 0.45
@export var knockback := 10.0
@export var stun_duration := 0.8
## Molten Crater
@export var crater_dps := 45.0
@export var crater_duration := 4.0
@export var crater_tick := 0.5
## Second Impact
@export var second_delay := 0.6
@export var second_damage_ratio := 0.6
@export var second_radius_ratio := 0.85

var _phase := Phase.READY
var _target := Vector3.ZERO
var _air_time := 0.0
var _chopped := false
var _cued := false
var _impact_center := Vector3.ZERO
var _impact_radius := 0.0
var _crater_left := 0.0
var _crater_timer := 0.0
var _second_left := 0.0


func _init() -> void:
	base_cooldown = 32.0


func _configure() -> void:
	if enhanced:
		radius *= 1.25


func activate() -> void:
	var offset := player.aim_point - player.global_position
	offset.y = 0.0
	_target = _landing_spot(player.global_position + offset.limit_length(max_distance))
	_phase = Phase.CROUCH
	# A dash that doesn't move: rooted and safe while crouching. The leap starts in _tick.
	player.start_dash(Vector3.ZERO, windup)
	player.hold_swing(windup + leap_duration)
	# Fitted so the clip lands together with the Knight.
	player.animator.play_full(&"Leap", (windup + leap_duration) / CharacterAnimator.LEAP_LANDING_AT)


func _tick(delta: float) -> void:
	match _phase:
		Phase.CROUCH:
			if not player.is_dashing():
				_take_off()
		Phase.AIRBORNE:
			_air_time += delta
			if player.is_dashing():
				_fly()
			else:
				_land()
	_tick_crater(delta)
	if _second_left > 0.0:
		var before := _second_left
		_second_left -= delta
		# The same cue as the first impact: a ring closing in on the spot.
		if before > CUE_TIME and _second_left <= CUE_TIME:
			SkyfallFx.cue(_impact_center, _impact_radius * second_radius_ratio, CUE_TIME)
		if _second_left <= 0.0:
			_second_impact()


func _take_off() -> void:
	_phase = Phase.AIRBORNE
	_air_time = 0.0
	_chopped = false
	_cued = false
	var offset := _target - player.global_position
	offset.y = 0.0
	player.start_dash(offset / leap_duration, leap_duration)
	SkyfallFx.take_off(player.global_position)
	Audio.play("swing", 0.5, 6.0)


## Where the leap really ends: a wall, a pillar or the boss ring's wall on the way stops it
## short (the leap passes over enemies), so the warning ring shows where it will land.
func _landing_spot(aim: Vector3) -> Vector3:
	var body := player.get_node("CollisionShape3D") as CollisionShape3D
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = body.shape
	query.transform = body.global_transform
	query.motion = aim - player.global_position
	query.collision_mask = player.collision_mask & ~Player.ENEMY_COLLISION_BIT
	query.exclude = [player.get_rid()]
	var free_share := player.get_world_3d().direct_space_state.cast_motion(query)[0]
	return player.global_position + query.motion * free_share


## The model follows the arc, trailing wind on the way up and fire on the way down; a ring closes
## in on the landing spot and the chop starts in time to land with the hero.
func _fly() -> void:
	var progress := clampf(_air_time / leap_duration, 0.0, 1.0)
	var height := _arc(progress) * peak_height
	player.set_model_height(height)
	if not _chopped and _air_time >= leap_duration - chop_time:
		_chopped = true
		player.animator.play_strike(&"Swing_C", chop_time / CHOP_HIT_AT)
	if not _cued and _air_time >= leap_duration - CUE_TIME:
		_cued = true
		SkyfallFx.cue(_target, radius * player.area_multiplier, CUE_TIME)
	SkyfallFx.trail(player.global_position + Vector3.UP * (height + 1.2), progress >= rise_share)


## Height of the leap (0..1) at progress 0..1: a quick rise that slows at the top, then a fall
## that keeps speeding up until the impact.
func _arc(progress: float) -> float:
	if progress < rise_share:
		var rise := progress / rise_share
		return 1.0 - (1.0 - rise) * (1.0 - rise)
	var fall := (progress - rise_share) / (1.0 - rise_share)
	return 1.0 - fall * fall * fall


func _land() -> void:
	_phase = Phase.READY
	player.set_model_height(0.0)
	_impact_center = player.global_position
	_impact_radius = radius * player.area_multiplier
	var hit := _blast(_impact_center, _impact_radius, damage * damage_scale(), knockback)
	for enemy in hit:
		if enemy.is_alive:
			enemy.freeze(stun_duration, Enemy.Hold.STUN)
	SkyfallFx.impact(_impact_center, _impact_radius, crater_duration if choice == "a" else 0.0)
	Audio.play("slam", 0.75, 4.0)
	Audio.play("thunder", 0.6, -2.0)
	Game.shake(0.7)
	if not hit.is_empty():
		Game.hit_stop(0.08)
	if choice == "a":
		_crater_left = crater_duration
		_crater_timer = crater_tick
	elif choice == "b":
		_second_left = second_delay


## Molten Crater: enemies standing in the crater burn every tick.
func _tick_crater(delta: float) -> void:
	if _crater_left <= 0.0:
		return
	_crater_left -= delta
	_crater_timer -= delta
	if _crater_timer > 0.0:
		return
	_crater_timer += crater_tick
	_blast(_impact_center, _impact_radius, crater_dps * crater_tick * damage_scale(), 0.0)


func _second_impact() -> void:
	var second_radius := _impact_radius * second_radius_ratio
	var hit := _blast(_impact_center, second_radius, damage * second_damage_ratio * damage_scale(), knockback * 0.5)
	SkyfallFx.second(_impact_center, second_radius)
	Audio.play("slam", 0.95, 0.0)
	Game.shake(0.4)
	if not hit.is_empty():
		Game.hit_stop(0.05)
