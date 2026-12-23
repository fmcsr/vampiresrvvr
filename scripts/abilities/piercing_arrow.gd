extends Ability
## Piercing Arrow: a bow comes into the hero's hand, the string comes back, and one heavy arrow flies
## toward the mouse, straight through every enemy in its line; walls stop it.
## Enhanced: stuns the enemies it goes through. Fan of Arrows: two more fly to the sides. Momentum: each
## enemy it goes through makes it hit the next harder.

## How high the arrows fly (m).
const BOW_HEIGHT := 1.3

@export var damage := 62.0
@export var reach := 16.0
@export var speed := 48.0
## Half the width of its path (m): what's this close to the line is hit.
@export var half_width := 0.55
@export var knockback := 5.0
@export var stun_duration := 0.8
## Fan of Arrows
@export var fan_degrees := 13.0
@export var fan_damage_ratio := 0.6
## Momentum
@export var momentum := 0.12
@export var momentum_limit := 0.6

## An arrow on its way.
class Arrow:
	var from := Vector3.ZERO
	var way := Vector3.ZERO
	var length := 0.0
	var flown := 0.0
	var damage := 0.0
	## Who it (or another arrow of the same shot) has gone through: nobody is hit twice by one shot.
	var pierced: Dictionary[Enemy, bool]

var _bow: HeroBow
var _release_in := -1.0
var _arrows: Array[Arrow] = []


func _init() -> void:
	base_cooldown = 5.0


## Not while the Whirlwind's chain goes round: it takes both hands.
func try_activate() -> bool:
	return (not player.is_whirling() or _hands_free()) and super()


func activate() -> void:
	_release_in = StrikeMoves.BOW_RELEASE
	_bow = player.hold_bow()
	player.hold_swing(StrikeMoves.BOW_RELEASE + 0.2)
	PiercingArrowFx.draw(player, StrikeMoves.BOW_RELEASE)
	Audio.play("equip", 1.3)


func _tick(delta: float) -> void:
	if _release_in >= 0.0:
		_release_in -= delta
		# (A roll or a dash looses it at once.)
		if _release_in < 0.0 or player.is_dashing():
			_release_in = -1.0
			_loose()
	# (In the order they were shot: the middle one hits first where a fan's paths overlap.)
	_arrows = _arrows.filter(func(arrow: Arrow) -> bool: return _fly(arrow, delta))


func _loose() -> void:
	if is_instance_valid(_bow):
		_bow.release()
	var direction := player.aim_direction()
	var pierced: Dictionary[Enemy, bool] = {}
	PiercingArrowFx.loose(player.global_position + Vector3.UP * BOW_HEIGHT, direction)
	_shoot(direction, 1.0, pierced)
	if choice == "a":
		for side: float in [-1.0, 1.0]:
			_shoot(direction.rotated(Vector3.UP, deg_to_rad(fan_degrees) * side), fan_damage_ratio, pierced)
	Game.shake(0.12)
	Audio.play("swing", 1.5, 8.0)
	Audio.play("sword_drop", 1.5, 6.0)


func _shoot(direction: Vector3, share: float, pierced: Dictionary[Enemy, bool]) -> void:
	var arrow := Arrow.new()
	arrow.pierced = pierced
	arrow.from = player.global_position
	arrow.way = direction
	arrow.length = _free_way(direction)
	arrow.damage = damage * share * damage_scale()
	_arrows.append(arrow)
	PiercingArrowFx.fly(arrow.from + Vector3.UP * BOW_HEIGHT, direction, arrow.length, arrow.length / speed, half_width)


## Moves an arrow on; false once it has struck a wall or run its way.
func _fly(arrow: Arrow, delta: float) -> bool:
	var before := arrow.from + arrow.way * arrow.flown
	arrow.flown = minf(arrow.flown + speed * delta, arrow.length)
	var now := arrow.from + arrow.way * arrow.flown
	var reached := Game.enemies_near_segment(before, now, half_width)
	reached.sort_custom(func(a: Enemy, b: Enemy) -> bool:
		return arrow.way.dot(a.global_position) < arrow.way.dot(b.global_position))
	for enemy in reached:
		if arrow.pierced.has(enemy):
			continue
		var harder := 1.0 + (minf(momentum * arrow.pierced.size(), momentum_limit) if choice == "b" else 0.0)
		arrow.pierced[enemy] = true
		enemy.take_damage(arrow.damage * harder, arrow.way * knockback, true, color, element)
		if enhanced and enemy.is_alive:
			enemy.freeze(stun_duration, Enemy.Hold.STUN)
		PiercingArrowFx.pierce(enemy.global_position + Vector3.UP * 1.1 * enemy.type.size, arrow.way)
		Audio.play("hit", 1.15)
	if Game.breakables:
		Game.breakables.hit_circle(now, half_width)
	if arrow.flown < arrow.length:
		return true
	PiercingArrowFx.strike(now + Vector3.UP * BOW_HEIGHT, arrow.way)
	return false


## How far an arrow can fly that way before a wall.
func _free_way(direction: Vector3) -> float:
	var from := player.global_position + Vector3.UP * 1.2
	var query := PhysicsRayQueryParameters3D.create(from, from + direction * reach, 1)
	var hit := player.get_world_3d().direct_space_state.intersect_ray(query)
	return from.distance_to(hit["position"]) if hit else reach
