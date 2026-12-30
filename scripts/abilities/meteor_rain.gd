extends Ability
## Meteor Rain (a great power): the hero raises his weapon, and for as long as he holds it up, small meteors fall out of
## the sky on the enemies around him and break the ground where they strike. Nothing hurts him meanwhile. Shower: twice as many. Heavy Stones: bigger ones that hit a wider area. Pointing
## Hand: they fall round the mouse, as far off as max_range.

@export var damage := 38.0
@export var radius := 8.0
@export var duration := 5.0
@export var interval := 0.15
## How far around it each meteor hits (m), and how big it is (m across).
@export var splash_radius := 1.1
@export var size := 0.42
@export var knockback := 2.5
## Heavy Stones
@export var heavy_radius := 1.9
@export var heavy_size := 0.72
## Pointing Hand: how far off he can point, and how closely they fall round it (m).
@export var max_range := 16.0
@export var pointed_radius := 4.5

var _rain_left := 0.0
var _timer := 0.0


func _init() -> void:
	base_cooldown = 40.0
	element = Enemy.Element.FIRE


func _configure() -> void:
	if form == "a":
		interval *= 0.5
	elif form == "b":
		splash_radius = heavy_radius
		size = heavy_size


func activate() -> void:
	_rain_left = duration
	_timer = 0.0
	player.raise_weapon(duration + MeteorRainFx.FALL_TIME)
	MeteorRainFx.begin(player, duration)
	Audio.play("fire_wave", 0.6)


func lasting() -> Vector2:
	return Vector2(_rain_left, duration)


func _tick(delta: float) -> void:
	if _rain_left <= 0.0:
		return
	_rain_left -= delta
	_timer -= delta
	while _timer <= 0.0:
		_timer += interval
		_drop()


## A meteor starts to fall on one of the enemies around the hero (where it will be by then), or on any spot there.
func _drop() -> void:
	var center := player.global_position
	var final_radius := radius * player.area_multiplier
	if form == "c":
		center += (player.aim_point - center).limit_length(max_range)
		final_radius = pointed_radius * player.area_multiplier
	var point := center + Vector3.RIGHT.rotated(Vector3.UP, randf() * TAU) * final_radius * sqrt(randf())
	var targets := Game.enemies_in_radius(center, final_radius)
	if not targets.is_empty():
		var target: Enemy = targets.pick_random()
		point = target.global_position + target.velocity * MeteorRainFx.FALL_TIME * 0.7
	point = Game.on_ground(point)
	var reach := splash_radius * player.area_multiplier
	MeteorRainFx.fall(point, size, reach)
	_after(MeteorRainFx.FALL_TIME, _land.bind(point, reach, damage * damage_scale()))


func _land(point: Vector3, reach: float, hit_damage: float) -> void:
	_blast(point, reach, hit_damage, knockback, form == "b")
	Game.shake(0.07 if form != "b" else 0.12)
	Audio.play_at("slam", point, randf_range(1.35, 1.7) if form != "b" else randf_range(1.0, 1.2), -9.0)
