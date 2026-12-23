extends Ability
## Fire Wave: cone-shaped area damage and knockback in the aim direction; those close by take the full
## force of the blast (a heavy blow).
## Enhanced: range +25%. Embers: sets enemies on fire. Firestorm: semicircle, cooldown +1 s.

## The hand is thrown out this long into the cast (s).
const RELEASE := 0.12
## Share of the reach within which the blast is a heavy blow.
const CORE := 0.4

@export var damage := 42.0
@export var reach := 6.5
@export_range(5.0, 90.0) var half_angle_degrees := 40.0
@export var knockback := 7.0
@export var burn_dps := 15.0
@export var burn_duration := 3.0


func _init() -> void:
	base_cooldown = 3.2
	element = Enemy.Element.FIRE


func _configure() -> void:
	if enhanced:
		reach *= 1.25
	if choice == "b":
		half_angle_degrees = 90.0
		base_cooldown += 1.0


func activate() -> void:
	FireWaveFx.wind_up(player, RELEASE)
	_after(RELEASE, _release)


func _release() -> void:
	var origin := player.global_position
	var direction := player.aim_direction()
	var final_reach := reach * player.area_multiplier
	var half_angle := deg_to_rad(half_angle_degrees)
	var scale := damage_scale()
	var hit: Array[Enemy] = []
	for enemy in Game.enemies_in_cone(origin, direction, final_reach, half_angle):
		var push := enemy.global_position - origin
		push.y = 0.0
		hit.append(enemy)
		enemy.take_damage(damage * scale, push.normalized() * knockback, true, color, element, push.length() < final_reach * CORE)
		if choice == "a" and enemy.is_alive:
			enemy.apply_burn(burn_dps * scale, burn_duration)
	if Game.breakables:
		Game.breakables.hit_cone(origin, direction, final_reach, half_angle)
	FireWaveFx.play(origin, direction, final_reach, half_angle, hit)
	Audio.play("fire_wave")
