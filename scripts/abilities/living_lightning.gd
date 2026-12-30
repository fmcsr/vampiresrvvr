extends EpicPower
## Living Lightning (Storm): a bolt strikes the hero's raised weapon and he turns into lightning himself. He leaps through
## one enemy after another, is gone into the sky, and comes down where he began with a bolt that throws down everyone
## near. His body and the camera stay there all the while, and nothing hurts him. Wildfire Bolt: every enemy it kills adds
## a leap. Thunderclap: the last blow is wider and harder. Numbing Touch: those he leaps through are stunned.

enum Phase { READY, CHARGE, LEAP, SKY }

@export var damage := 130.0
@export var leaps := 8
## How far from his body he leaps, and how far each leap goes if there's a choice (m).
@export var reach := 9.5
@export var stride := 5.0
## He comes to stand so far behind the one he leapt through (m).
@export var past := 0.9
@export var charge_time := 0.3
@export var leap_time := 0.15
## With many leaps to go they get shorter, down to this (s).
@export var shortest_leap := 0.085
@export var sky_time := 0.34
@export var final_damage := 220.0
@export var final_radius := 7.0
@export var down_time := 2.0
## With no one else in reach he leaps through the same enemy again, up to so many times.
@export var again := 4
## Wildfire Bolt
@export var most_leaps := 16
## Thunderclap
@export var louder := 1.5
## Numbing Touch
@export var stun := 2.0

var _phase := Phase.READY
var _left := 0.0
var _leaps_left := 0
var _done := 0
var _at := Vector3.ZERO
var _times: Dictionary[Enemy, int] = {}
var _look: LivingLightningFx


func _init() -> void:
	super()
	element = Enemy.Element.STORM


func _configure() -> void:
	if form == "b":
		final_radius *= louder
		final_damage *= louder


func activate() -> void:
	_phase = Phase.CHARGE
	_left = charge_time
	_leaps_left = leaps
	_done = 0
	_times.clear()
	_at = player.global_position
	_hold(charge_time, player.aim_direction())
	player.animator.play_upper(&"Cast_Raise", charge_time * 1.6)
	_look = LivingLightningFx.new(player)
	_after(charge_time * 0.55, func() -> void:
		_look.charge()
		Game.shake(0.4)
		Audio.play("thunder", 1.5, -4.0))


func _tick(delta: float) -> void:
	if _phase == Phase.READY:
		return
	_left -= delta
	if _left > 0.0:
		return
	match _phase:
		Phase.CHARGE, Phase.LEAP:
			var next := _next() if _leaps_left > 0 else null
			if next:
				_leap(next)
			else:
				_rise()
		Phase.SKY:
			_fall()


## Whom he leaps through next: someone he hasn't yet, about a stride away, so that he goes to and fro through the crowd.
func _next() -> Enemy:
	var best: Enemy = null
	var least := INF
	for enemy in Game.enemies_in_radius(player.global_position, reach):
		var times: int = _times.get(enemy, 0)
		if times >= again:
			continue
		var away := Vector2(enemy.global_position.x - _at.x, enemy.global_position.z - _at.z).length()
		var worth := absf(away - stride) + times * 100.0
		if worth < least:
			least = worth
			best = enemy
	return best


func _leap(enemy: Enemy) -> void:
	var there := enemy.global_position
	var way := there - _at
	way.y = 0.0
	way = way.normalized() if way.length() > 0.1 else player.aim_direction()
	_phase = Phase.LEAP
	_left = maxf(leap_time * minf(8.0 / maxf(_leaps_left + _done, 1.0), 1.0), shortest_leap)
	_leaps_left -= 1
	_times[enemy] = _times.get(enemy, 0) + 1
	var stand := Game.on_ground(there + way * past)
	_hold(_left, way)
	if _done > 0:
		_look.leave_image()
	player.place_model(stand, way)
	_look.leap(_at, stand, there, _done)
	player.animator.play_strike(LivingLightningFx.STRIKES[_done % 3], 1.0)
	enemy.take_damage(damage * damage_scale(), way * 3.0, true, color, element, true)
	if enemy.is_alive:
		if form == "c":
			enemy.freeze(stun, Enemy.Hold.STUN)
	elif form == "a" and _done + _leaps_left + 1 < most_leaps:
		_leaps_left += 1
	if Game.breakables:
		Game.breakables.hit_circle(stand, 1.0)
	_at = stand
	_done += 1
	Game.shake(0.14)
	Audio.play_at("thunder", there, randf_range(1.9, 2.4), -10.0)
	Audio.play("swing", 1.5, 0.0)


## Up into the sky, over to where he began.
func _rise() -> void:
	_phase = Phase.SKY
	_left = sky_time
	_hold(sky_time, player.aim_direction())
	if _done > 0:
		_look.leave_image()
	_look.rise(_at, final_radius * player.area_multiplier, sky_time)
	player.show_model(false)
	player.return_model()
	_after(sky_time - StrikeMoves.SLAM_HIT, func() -> void: player.animator.play_full(&"Leap_Slam"))


func _fall() -> void:
	_phase = Phase.READY
	var here := player.global_position
	var final_reach := final_radius * player.area_multiplier
	player.show_model(true)
	_look.fall(final_reach)
	for enemy in _blast(here, final_reach, final_damage * damage_scale(), 8.0, true):
		if enemy.is_alive:
			enemy.knock_down(down_time, here)
	player.animator.let_go_full()
	Audio.play("thunder", 0.8, 3.0)
	Audio.play("slam", 0.7, 3.0)
	Game.shake(0.8)
	Game.hit_stop(0.08)


## For seconds he goes nowhere, does nothing else and can't be hurt.
func _hold(seconds: float, way: Vector3) -> void:
	player.take_over(seconds + 0.05)
	player.stay_untouched(seconds + 0.4, false)
	player.start_dash(Vector3.ZERO, seconds + 0.03, false, way)
