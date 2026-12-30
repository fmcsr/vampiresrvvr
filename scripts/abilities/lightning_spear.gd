extends Ability
## Lightning Spear: a spear of lightning grows in the hero's raised hand and he hurls it toward the mouse. It strikes the
## first enemy in its way (or the ground where it was aimed, or a wall), and from there lightning leaps on from one
## enemy to the next. Storm Rod: the spear stays in the ground and strikes whoever comes near. Long Chain: the lightning
## leaps to twice as many. Stunning Bolt: everyone it strikes is stunned.

## The spear leaves his hand this long into the cast (s), this high (m).
const RELEASE := 0.2
const HAND_HEIGHT := 1.7

@export var damage := 46.0
@export var reach := 15.0
@export var speed := 40.0
## What's this close to its line is hit (m), and to where it strikes.
@export var half_width := 0.6
@export var strike_radius := 1.7
@export var leaps := 5
@export var leap_damage := 27.0
## Storm Rod: how long it stands (s), how often it strikes, how far (m) and how hard.
@export var rod_time := 4.0
@export var rod_interval := 0.5
@export var rod_reach := 5.5
@export var rod_damage := 20.0
## Stunning Bolt
@export var stun_duration := 1.0

var _spear: LightningSpearFx
var _from := Vector3.ZERO
var _way := Vector3.ZERO
var _length := 0.0
var _flown := -1.0
## A spear standing in the ground: where, and how much longer.
var _rod := Vector3.ZERO
var _rod_left := 0.0
var _rod_tick := 0.0
var _rod_look: LightningSpearFx


func _init() -> void:
	aimed = true
	base_cooldown = 5.5
	element = Enemy.Element.STORM


func activate() -> void:
	_spear = LightningSpearFx.raise(player, RELEASE)
	_after(RELEASE, _hurl)
	Audio.play("thunder", 1.8, -12.0)


func lasting() -> Vector2:
	return Vector2(_rod_left, rod_time)


func _hurl() -> void:
	_from = player.global_position
	_way = player.aim_direction()
	var aimed_at := player.aim_point - _from
	aimed_at.y = 0.0
	_length = minf(_free_way(), maxf(aimed_at.length(), 2.5))
	_flown = 0.0
	_spear.fly(_from + Vector3.UP * HAND_HEIGHT, Game.on_ground(_from + _way * _length), _length / speed)
	Audio.play("swing", 1.4, 8.0)
	Game.shake(0.12)


func _tick(delta: float) -> void:
	if _flown >= 0.0:
		_fly(delta)
	if _rod_left > 0.0:
		_rod_left -= delta
		_rod_tick -= delta
		if _rod_tick <= 0.0:
			_rod_tick = rod_interval
			_strike_from_rod()
		if _rod_left <= 0.0 and is_instance_valid(_rod_look):
			_rod_look.go_out()


func _fly(delta: float) -> void:
	var before := _from + _way * _flown
	_flown = minf(_flown + speed * delta, _length)
	var now := _from + _way * _flown
	var met := Game.enemies_near_segment(before, now, half_width)
	if met.is_empty() and _flown < _length:
		return
	met.sort_custom(func(a: Enemy, b: Enemy) -> bool: return _way.dot(a.global_position) < _way.dot(b.global_position))
	var at := met[0].global_position if not met.is_empty() else now
	_flown = -1.0
	_strike(Game.on_ground(at))


func _strike(at: Vector3) -> void:
	var radius := strike_radius * player.area_multiplier
	var hit := _blast(at, radius, damage * damage_scale(), 5.0, true)
	if form == "c":
		for enemy in hit:
			if enemy.is_alive:
				enemy.freeze(stun_duration, Enemy.Hold.STUN)
	player.rules.leap(at, leaps * (2 if form == "b" else 1), leap_damage * damage_scale(), hit, stun_duration if form == "c" else 0.0)
	_spear.strike(at, radius)
	if form == "a":
		if _rod_left > 0.0 and is_instance_valid(_rod_look):
			_rod_look.go_out()
		_rod = at
		_rod_left = rod_time
		_rod_tick = rod_interval
		_rod_look = _spear
		_rod_look.stand(at)
	else:
		_spear.go_out()
	Audio.play_at("thunder", at, 1.35, -4.0)
	Game.shake(0.25)


func _strike_from_rod() -> void:
	var prey := Game.nearest_enemy(_rod, rod_reach * player.area_multiplier)
	if prey == null:
		return
	RuleFx.arc(_rod + Vector3.UP * 1.4, prey.global_position)
	prey.take_damage(rod_damage * damage_scale(), Vector3.ZERO, true, color, element)


## How far it can fly before a wall.
func _free_way() -> float:
	var from := _from + Vector3.UP * 1.2
	var query := PhysicsRayQueryParameters3D.create(from, from + _way * reach, 1)
	var wall := player.get_world_3d().direct_space_state.intersect_ray(query)
	return maxf(from.distance_to(wall["position"]) - 0.2, 0.5) if wall else reach
