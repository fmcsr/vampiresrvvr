extends Ability
## Fire Wave: cone-shaped area damage and knockback in the aim direction; those close by take the full
## force of the blast (a heavy blow).
## Embers: sets enemies on fire. Firestorm: semicircle, cooldown +1 s. Dragon's Breath: while the key is held, flames
## keep pouring out of his hand and he walks on slowly, sweeping them where he points.

## The hand is thrown out this long into the cast (s).
const RELEASE := 0.12
## Share of the reach within which the blast is a heavy blow.
const CORE := 0.4
const BREATHING := "breathing"
## Where in the cast's clip (s) his arm is out: he keeps it there while he breathes fire.
const ARM_OUT := 0.22

@export var damage := 42.0
@export var reach := 7.3
@export_range(5.0, 90.0) var half_angle_degrees := 40.0
@export var knockback := 7.0
@export var burn_dps := 15.0
@export var burn_duration := 3.0
## Dragon's Breath: for so long at most (s), so often, each time so much of the wave's damage, so wide (degrees), and
## he walks at so much of his speed.
@export var breath_time := 3.0
@export var breath_interval := 0.25
@export var breath_share := 0.36
@export var breath_half_angle := 22.0
@export var breath_pace := 0.55

## How long he has been breathing fire (s); below 0 he isn't.
var _breath := -1.0
var _breath_tick := 0.0


func _init() -> void:
	aimed = true
	base_cooldown = 3.2
	element = Enemy.Element.FIRE


func _configure() -> void:
	if form == "b":
		half_angle_degrees = 90.0
		base_cooldown += 1.0


func activate() -> void:
	FireWaveFx.wind_up(player, RELEASE)
	_after(RELEASE, _breathe_in if form == "c" else _release)


func lasting() -> Vector2:
	return Vector2(breath_time - _breath, breath_time) if _breath >= 0.0 else Vector2.ZERO


func _release() -> void:
	var origin := player.global_position
	var direction := player.aim_direction()
	var final_reach := reach * player.area_multiplier
	var half_angle := deg_to_rad(half_angle_degrees)
	var hit := _burn_cone(origin, direction, final_reach, half_angle, damage, knockback, CORE)
	FireWaveFx.play(origin, direction, final_reach, half_angle, hit)
	Audio.play("fire_wave")


## Everyone in the cone is burned; those within core (a share of the reach) take a heavy blow.
func _burn_cone(origin: Vector3, direction: Vector3, final_reach: float, half_angle: float, hit_damage: float, push_speed: float, core: float) -> Array[Enemy]:
	var scale := damage_scale()
	var hit := Game.enemies_in_cone(origin, direction, final_reach, half_angle)
	for enemy in hit:
		var push := enemy.global_position - origin
		push.y = 0.0
		enemy.take_damage(hit_damage * scale, push.normalized() * push_speed, true, color, element, push.length() < final_reach * core)
		if form == "a" and enemy.is_alive:
			enemy.apply_burn(burn_dps * scale, burn_duration)
	if Game.breakables:
		Game.breakables.hit_cone(origin, direction, final_reach, half_angle)
	return hit


func _breathe_in() -> void:
	_breath = 0.0
	_breath_tick = 0.0
	player.set_modifier(Player.Modifier.MOVE_SPEED, BREATHING, breath_pace)
	Audio.play("fire_wave", 0.8)


func _tick(delta: float) -> void:
	if _breath < 0.0:
		return
	_breath += delta
	# A tap still gives a short breath.
	if _breath >= breath_time or (not held and _breath > 0.4) or player.is_dashing():
		_breath = -1.0
		player.clear_modifier(Player.Modifier.MOVE_SPEED, BREATHING)
		player.animator.halt_upper(&"Cast_Shoot", INF)
		cooldown_left = cooldown_duration()
		return
	cooldown_left = cooldown_duration()
	player.face_mouse(Player.AIM_LINGER)
	player.hold_swing(0.15)
	player.animator.halt_upper(&"Cast_Shoot", ARM_OUT)
	var direction := player.facing_direction()
	var final_reach := reach * player.area_multiplier
	FireWaveFx.breathe(player.global_position, direction, final_reach, deg_to_rad(breath_half_angle), delta)
	_breath_tick -= delta
	if _breath_tick <= 0.0:
		_breath_tick = breath_interval
		_burn_cone(player.global_position, direction, final_reach, deg_to_rad(breath_half_angle), damage * breath_share, 2.0, 0.0)
		Audio.play("fire_wave", randf_range(1.25, 1.5), -9.0)
