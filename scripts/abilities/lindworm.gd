extends EpicPower
## Lindworm (Fire): the hero raises his weapon and a serpent of molten rock breaks out of the ground beside him, rears up
## over him and dives into the horde where he aims. Those near the hole are thrown aside, those it dives at fall and burn.
## Hungry: it breaks out once more and dives at the thickest of those left. Molten Wake: lava stays where it dives.
## Twin Worms: two of them, from both sides.

@export var damage := 300.0
@export var radius := 5.0
@export var down_time := 2.0
@export var burn_dps := 22.0
@export var burn_time := 4.0
@export var max_range := 13.0
## Where it breaks out: so far to his side and behind him (m), and what that does to those who stand there.
@export var beside := 3.4
@export var behind := 1.2
@export var hole_damage := 80.0
@export var hole_radius := 2.6
## How long the ground glows before it breaks out (s), and how high it rears up (m).
@export var cue_time := 0.3
@export var height := 5.4
## Hungry
@export var hungry_share := 0.65
@export var hungry_after := 0.55
@export var hungry_reach := 13.0
## Molten Wake
@export var wake_time := 5.0
@export var wake_dps := 45.0
## Twin Worms
@export var twin_share := 0.65
@export var twin_apart := 2.0

var _pool_left := 0.0
var _pool_tick := 0.0
var _pool_at := Vector3.ZERO


func _init() -> void:
	element = Enemy.Element.FIRE


func activate() -> void:
	var ahead := player.aim_point - player.global_position
	ahead.y = 0.0
	ahead = ahead.limit_length(max_range)
	if ahead.length() < 3.0:
		ahead = player.aim_direction() * 3.0
	var way := ahead.normalized()
	var left := Vector3(way.z, 0.0, -way.x)
	var to := player.global_position + ahead
	player.face_mouse(1.0)
	player.raise_weapon(1.1)
	if form == "c":
		for side: float in [1.0, -1.0]:
			_send(player.global_position + left * side * beside - way * behind, left * side * twin_apart, to + left * side * twin_apart, twin_share, 1.0, false)
	else:
		_send(player.global_position + left * beside - way * behind, Vector3.ZERO, to, 1.0, 1.28, form == "a")
	Audio.play("boss_growl", 0.5, 2.0)
	Audio.play("fire_wave", 0.5)


## One breaks out at from, goes over the hero (aside m to a side of him) and dives into `to`, worth share of the damage,
## size times as big.
func _send(from: Vector3, aside: Vector3, to: Vector3, share: float, size: float, hungry: bool) -> void:
	from = Game.on_ground(from)
	to = Game.on_ground(to)
	LindwormFx.cue(from, size, cue_time)
	Game.shake(0.3)
	_after(cue_time, _break_out.bind(from, player.global_position + aside, to, share, size, hungry))


func _break_out(from: Vector3, over: Vector3, to: Vector3, share: float, size: float, hungry: bool) -> void:
	for enemy in _blast(from, hole_radius * size, hole_damage * share * damage_scale(), 9.0, true):
		_burn(enemy)
	LindwormFx.erupt(from, size)
	LindwormBody.send(from, over.lerp(to, 0.3), height * size / 1.28, to, size, _strike.bind(share, size, hungry))
	Audio.play("boss_roar", 0.8, 0.0)
	Audio.play("slam", 0.8, 0.0)
	Game.shake(0.5)


func _strike(at: Vector3, share: float, size: float, hungry: bool) -> void:
	var reach := radius * size / 1.28 * player.area_multiplier
	var hit := _blast(at, reach, damage * share * damage_scale(), 6.0, true)
	for enemy in hit:
		if enemy.is_alive:
			enemy.knock_down(down_time, at)
			_burn(enemy)
	LindwormFx.strike(at, reach)
	Audio.play("slam", 0.65, 4.0)
	Audio.play("fire_wave", 0.7)
	Game.shake(0.75)
	if not hit.is_empty():
		Game.hit_stop(0.08)
	if form == "b":
		_pool_at = at
		_pool_left = wake_time
		_pool_tick = 0.5
		LindwormFx.pool(at, reach * 0.8, wake_time)
	if hungry:
		_after(hungry_after, _go_again.bind(at))


## Hungry: out again where it went in, and down where most of them stand.
func _go_again(from: Vector3) -> void:
	var near := Game.enemies_in_radius(player.global_position, hungry_reach)
	var best := from + (player.global_position - from).limit_length(4.0)
	var most := 0
	for enemy in near:
		var count := Game.enemies_in_radius(enemy.global_position, radius * 0.7).size()
		if count > most and enemy.global_position.distance_to(from) > 3.0:
			most = count
			best = enemy.global_position
	_send(from, Vector3.ZERO, best, hungry_share, 1.28, false)


func _burn(enemy: Enemy) -> void:
	if enemy.is_alive:
		enemy.apply_burn(burn_dps * damage_scale(), burn_time)


func _tick(delta: float) -> void:
	if _pool_left <= 0.0:
		return
	_pool_left -= delta
	_pool_tick -= delta
	if _pool_tick <= 0.0:
		_pool_tick += 0.5
		_blast(_pool_at, radius * 0.8 * player.area_multiplier, wake_dps * 0.5 * damage_scale(), 0.0)
