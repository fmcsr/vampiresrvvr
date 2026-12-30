extends EpicPower
## Nightfall (Shadow): the hero rises straight up, hangs there as a shadow while the dark creeps out ahead of him, and
## sweeps down through it with his shadows beside him: whoever stands in the way falls. A wall stops him, but not his
## shadows. Nothing hurts him from the first moment to the last. There and Back: he sweeps back to where he began. Long Night: a longer and wider way. Reaping:
## every enemy it kills gives him health.

enum Phase { READY, RISE, HANG, SWEEP, TURN }

@export var damage := 320.0
@export var length := 13.0
## Half as wide as the way he sweeps (m).
@export var half_width := 2.0
@export var down_time := 2.5
@export var peak := 4.4
@export var rise_time := 0.34
@export var hang_time := 0.34
@export var sweep_time := 0.27
## There and Back: he stands so long at the far end (s), and the way back is worth this share.
@export var turn_time := 0.16
@export var back_share := 0.65
@export var long_night := 1.5
@export var reaped := 3.0

var _phase := Phase.READY
var _left := 0.0
var _way := Vector3.FORWARD
## Where he began, where this sweep started and how far its front has come.
var _from := Vector3.ZERO
var _off := Vector3.ZERO
var _front := Vector3.ZERO
var _share := 1.0
var _is_back := false
var _hit: Dictionary[Enemy, bool] = {}
var _look: NightfallFx


func _init() -> void:
	element = Enemy.Element.SPIRIT


func _configure() -> void:
	var wider := long_night if form == "b" else 1.0
	length *= wider
	half_width *= wider


func activate() -> void:
	_phase = Phase.RISE
	_left = rise_time
	_share = 1.0
	_is_back = false
	_way = player.aim_direction()
	_from = player.global_position
	player.take_over(rise_time + hang_time + sweep_time + 0.1)
	player.stay_untouched(rise_time + hang_time + sweep_time + 0.4)
	player.start_dash(Vector3.ZERO, rise_time, false, _way)
	player.animator.play_full(&"Leap_Up", rise_time, true)
	_look = NightfallFx.new(player)
	_look.rise()
	Audio.play("swing", 0.5, 6.0)
	Audio.play("soul_chain", 0.55, 0.0)
	Game.shake(0.25)


func _tick(delta: float) -> void:
	if _phase == Phase.READY:
		return
	_left -= delta
	match _phase:
		Phase.RISE:
			var up := 1.0 - clampf(_left / rise_time, 0.0, 1.0)
			player.set_model_height(peak * (1.0 - pow(1.0 - up, 2.4)))
			_look.climb()
			if _left <= 0.0:
				_hang()
		Phase.HANG:
			_way = player.aim_direction()
			player.start_dash(Vector3.ZERO, maxf(_left, 0.0) + delta, false, _way)
			_look.hang(_way, 1.0 - clampf(_left / hang_time, 0.0, 1.0))
			if _left <= 0.0:
				_sweep(player.global_position, _way * length)
		Phase.SWEEP:
			_go_on()
		Phase.TURN:
			if _left <= 0.0:
				_sweep(_front, _from - _front)


func _hang() -> void:
	_phase = Phase.HANG
	_left = hang_time
	_look.turn_dark(length, half_width)
	Game.hit_stop(0.12, 0.35)
	Audio.play("boss_growl", 0.6, -4.0)


## The sweep goes from `from` along flight, his shadows beside him; he goes as far with it as he can.
func _sweep(from: Vector3, flight: Vector3) -> void:
	_phase = Phase.SWEEP
	_left = sweep_time
	_hit.clear()
	_off = from
	_front = from
	_way = flight.normalized()
	var his := (from + flight - player.global_position).limit_length(length)
	player.start_dash(his / sweep_time, sweep_time, false, _way, true)
	player.animator.play_full(&"Dash", 0.0, true)
	_look.dive(from, _way)
	Audio.play("swing", 0.7, 8.0)
	Audio.play("fire_wave", 0.6, -2.0)


func _go_on() -> void:
	var gone := 1.0 - clampf(_left / sweep_time, 0.0, 1.0)
	if not _is_back:
		player.set_model_height(peak * pow(maxf(1.0 - gone / 0.4, 0.0), 1.6))
	var now := _off + _way * length * gone
	for enemy in Game.enemies_near_segment(_front, now, half_width):
		if not _hit.has(enemy):
			_hit[enemy] = true
			_fell(enemy)
	if Game.breakables:
		Game.breakables.hit_circle(now, half_width)
	_look.fly(_front, now, gone)
	_front = now
	if gone >= 1.0:
		_arrive()


func _fell(enemy: Enemy) -> void:
	var at := enemy.global_position
	if _hit.size() <= NightfallFx.MOST_CUTS:
		_look.cut(at)
	enemy.take_damage(damage * _share * damage_scale(), _way * 5.0, true, color, element, true)
	if enemy.is_alive:
		enemy.knock_down(down_time, at - _way)
	elif form == "c":
		player.heal(reaped)


func _arrive() -> void:
	player.set_model_height(0.0)
	Game.shake(0.5)
	Audio.play("slam", 0.9, 0.0)
	if not _hit.is_empty():
		Game.hit_stop(0.07)
	if form == "a" and not _is_back:
		_is_back = true
		_share = back_share
		_phase = Phase.TURN
		_left = turn_time
		_look.turn()
		player.take_over(turn_time + sweep_time + 0.1)
		player.stay_untouched(turn_time + sweep_time + 0.4)
		player.start_dash(Vector3.ZERO, turn_time, false, -_way)
		return
	_phase = Phase.READY
	_look.land()
	player.animator.let_go_full()
