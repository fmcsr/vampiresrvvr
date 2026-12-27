extends Ability
## Piercing Arrow: a gilded bow comes into the hero's hand and the string comes back. A tap on the key looses the
## arrow at once; held down, the string stays drawn while he aims, walking slowly, and the shot grows stronger until
## the key is let go. The heavy arrow flies toward the mouse, straight through every enemy in its line; walls stop
## it. A roll, a dash or anything else he does with his hands looses it early.
## It stuns whoever it goes through. Fan of Arrows: two more fly to the sides. Momentum: each enemy it goes through
## makes it hit the next harder. Splinters: it bursts where it stops.

## How high the arrows fly (m).
const BOW_HEIGHT := 1.3
const CLIP := &"Bow"
## Where in the clip (s) he keeps the string back, and how far his arms give and take meanwhile (s of it).
const HOLD_AT := StrikeMoves.BOW_RELEASE - 0.012
const BREATH := 0.016
const AIMING := "aiming"

@export var damage := 62.0
@export var reach := 16.0
@export var speed := 48.0
## Half the width of its path (m): what's this close to the line is hit.
@export var half_width := 0.55
@export var knockback := 5.0
@export var stun_duration := 0.5
## Kept drawn this long (s), the arrow hits so much harder; he walks at so much of his speed meanwhile.
@export var full_draw := 0.9
@export var full_draw_bonus := 0.5
@export var aiming_speed := 0.5
## Fan of Arrows
@export var fan_degrees := 13.0
@export var fan_damage_ratio := 0.6
## Momentum
@export var momentum := 0.12
@export var momentum_limit := 0.6
## Splinters: how far (m) and how hard they hit, as a share of the arrow's damage.
@export var splinter_radius := 3.0
@export var splinter_share := 0.8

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
var _sight: BowSight
## For how long the string has been coming back (s); below 0 it isn't.
var _drawn_for := -1.0
var _arrows: Array[Arrow] = []


func _init() -> void:
	base_cooldown = 5.0


func try_activate(asked := false) -> bool:
	return _hands_free() and super(asked)


func activate() -> void:
	_drawn_for = 0.0
	_bow = player.hold_bow()
	_sight = PiercingArrowFx.draw(player, half_width)
	Audio.play("equip", 1.3)


func _tick(delta: float) -> void:
	if _drawn_for >= 0.0:
		_draw(delta)
	# (In the order they were shot: the middle one hits first where a fan's paths overlap.)
	_arrows = _arrows.filter(func(arrow: Arrow) -> bool: return _fly(arrow, delta))


## The string comes back, and stays there while the key is held.
func _draw(delta: float) -> void:
	_drawn_for += delta
	# It cools down from when the arrow leaves.
	cooldown_left = cooldown_duration()
	player.hold_swing(0.2)
	player.face_mouse(Player.AIM_LINGER)
	var broken := player.is_dashing() or player.animator.time_in(CLIP) < 0.0
	if broken or (_drawn_for >= StrikeMoves.BOW_RELEASE and not held):
		_loose()
		return
	if held and _drawn_for >= StrikeMoves.BOW_RELEASE:
		player.set_modifier(Player.Modifier.MOVE_SPEED, AIMING, aiming_speed)
	player.animator.halt_upper(CLIP, HOLD_AT - BREATH * (0.5 - 0.5 * cos(_drawn_for * 2.4)) if held else INF)
	var lines: Array[Vector3] = []
	for way in _ways():
		lines.append(way * _free_way(way))
	_sight.aim(lines, _charge(), held and _drawn_for >= StrikeMoves.BOW_DRAWN)


## How strong the shot has grown (0..1).
func _charge() -> float:
	return clampf((_drawn_for - StrikeMoves.BOW_RELEASE) / full_draw, 0.0, 1.0)


## The way each arrow of the shot flies, the middle one first.
func _ways() -> Array[Vector3]:
	var direction := player.aim_direction()
	var ways: Array[Vector3] = [direction]
	if form == "a":
		for side: float in [-1.0, 1.0]:
			ways.append(direction.rotated(Vector3.UP, deg_to_rad(fan_degrees) * side))
	return ways


func _loose() -> void:
	var charge := _charge()
	_drawn_for = -1.0
	player.clear_modifier(Player.Modifier.MOVE_SPEED, AIMING)
	player.animator.halt_upper(CLIP, INF)
	if is_instance_valid(_bow):
		_bow.release()
	_sight.end()
	var pierced: Dictionary[Enemy, bool] = {}
	var ways := _ways()
	PiercingArrowFx.loose(player.global_position + Vector3.UP * BOW_HEIGHT, ways[0], charge)
	for way in ways:
		_shoot(way, (1.0 if way == ways[0] else fan_damage_ratio) * (1.0 + full_draw_bonus * charge), charge, pierced)
	Game.shake(lerpf(0.12, 0.22, charge))
	Audio.play("swing", lerpf(1.5, 1.25, charge), 8.0)
	Audio.play("sword_drop", lerpf(1.5, 1.2, charge), 6.0)


func _shoot(direction: Vector3, share: float, charge: float, pierced: Dictionary[Enemy, bool]) -> void:
	var arrow := Arrow.new()
	arrow.pierced = pierced
	arrow.from = player.global_position
	arrow.way = direction
	arrow.length = _free_way(direction)
	arrow.damage = damage * share * damage_scale()
	_arrows.append(arrow)
	PiercingArrowFx.fly(arrow.from + Vector3.UP * BOW_HEIGHT, direction, arrow.length, speed, charge)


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
		var harder := 1.0 + (minf(momentum * arrow.pierced.size(), momentum_limit) if form == "b" else 0.0)
		arrow.pierced[enemy] = true
		enemy.take_damage(arrow.damage * harder, arrow.way * knockback, true, color, element)
		if enemy.is_alive:
			enemy.freeze(stun_duration, Enemy.Hold.STUN)
		PiercingArrowFx.pierce(enemy.global_position + Vector3.UP * 1.1 * enemy.type.size, arrow.way)
		Audio.play("hit", 1.15)
	if Game.breakables:
		Game.breakables.hit_circle(now, half_width)
	if arrow.flown < arrow.length:
		return true
	PiercingArrowFx.strike(now + Vector3.UP * BOW_HEIGHT, arrow.way)
	if form == "c":
		var radius := splinter_radius * player.area_multiplier
		_blast(now, radius, arrow.damage * splinter_share, 5.0)
		PiercingArrowFx.splinter(now, radius)
		Audio.play_at("slam", now, 1.6, -5.0)
	return false


## How far an arrow can fly that way before a wall.
func _free_way(direction: Vector3) -> float:
	var from := player.global_position + Vector3.UP * 1.2
	var query := PhysicsRayQueryParameters3D.create(from, from + direction * reach, 1)
	var hit := player.get_world_3d().direct_space_state.intersect_ray(query)
	return from.distance_to(hit["position"]) if hit else reach
