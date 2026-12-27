extends Leap
## Earthquake Leap: a high leap to the aim point, which is marked on the ground meanwhile (no damage taken on
## the way). The landing deals area damage and shakes enemies off their feet: they lie there and have to
## get up again. Aftershock: the landing spot keeps shaking for a while. Winged Leap: cooldown −3 s. Fault Line: the
## ground breaks once more farther ahead.

## How long the quake takes from the landing to its rim (s): enemies fall when it reaches them.
const ROLL := 0.16

@export var damage := 68.0
@export var radius := 4.5
@export var knockback := 5.0
## How long an enemy is down, from falling to back on its feet (s).
@export var down_time := 1.8
@export var quake_dps := 22.5
@export var quake_duration := 3.0
@export var quake_tick := 0.5
## Fault Line: how far ahead it breaks again (m), how much later (s), and as what share of the first.
@export var fault_ahead := 5.0
@export var fault_delay := 0.32
@export var fault_share := 0.75

var _quake_left := 0.0
var _quake_timer := 0.0
var _quake_center := Vector3.ZERO
var _quake_radius := 0.0
## The way he leapt.
var _way := Vector3.FORWARD


func _init() -> void:
	base_cooldown = 7.0
	_moves = &"Stomp"


func _configure() -> void:
	if form == "b":
		base_cooldown -= 3.0


func activate() -> void:
	super()
	_way = PowerFx.outward(player.global_position, _target) if player.global_position.distance_to(_target) > 0.5 else player.aim_direction()
	EarthquakeFx.mark(_target, radius * player.area_multiplier, windup + leap_duration)


func _take_off() -> void:
	EarthquakeFx.take_off(player.global_position)
	Audio.play("swing", 0.6, 6.0)


func _tick(delta: float) -> void:
	super(delta)
	if _quake_left > 0.0:
		_quake_left -= delta
		_quake_timer -= delta
		if _quake_timer <= 0.0:
			_quake_timer = quake_tick
			_blast(_quake_center, _quake_radius, quake_dps * quake_tick * damage_scale(), 0.0)
			EarthquakeFx.tremor(_quake_center, _quake_radius)


func _land() -> void:
	var center := player.global_position
	var final_radius := radius * player.area_multiplier
	var hit := _quake(center, final_radius, damage)
	EarthquakeFx.land(center, final_radius, quake_duration if form == "a" else 0.0)
	Audio.play("slam", 0.9)
	Game.shake(0.55)
	if not hit.is_empty():
		Game.hit_stop(0.06)
	if form == "a":
		_quake_center = center
		_quake_radius = final_radius
		_quake_left = quake_duration
		_quake_timer = quake_tick
	elif form == "c":
		_after(fault_delay, _break_again.bind(center + _way * fault_ahead, final_radius * fault_share))


## Fault Line: the quake has run on and comes up again.
func _break_again(center: Vector3, final_radius: float) -> void:
	_quake(center, final_radius, damage * fault_share)
	EarthquakeFx.land(center, final_radius, 0.0)
	Audio.play("slam", 1.1, -2.0)
	Game.shake(0.35)


## Hurts everyone round center and shakes them off their feet as it reaches them.
func _quake(center: Vector3, final_radius: float, hit_damage: float) -> Array[Enemy]:
	var hit := _blast(center, final_radius, hit_damage * damage_scale(), knockback, true)
	for enemy in hit:
		if enemy.is_alive:
			_after(center.distance_to(enemy.global_position) / final_radius * ROLL, _topple.bind(enemy, center))
	return hit


func _topple(enemy: Enemy, from: Vector3) -> void:
	if is_instance_valid(enemy):
		enemy.knock_down(down_time, from)
