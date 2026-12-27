extends Leap
## Skyfall (a great power): the hero crouches, leaps high and crashes down on the aim point like a
## meteor, chopping as it lands: heavy area damage, knockback and a short stun. No damage is
## taken from the crouch to the landing. Molten Crater: the crater burns for a while. Second Impact: a second, smaller
## shockwave hits the same spot shortly after. Twice Fallen: he can leap once more right after.

## How long the ground takes to heat up under the landing spot: the cue before each impact (s).
const CUE_TIME := 0.35

@export var damage := 180.0
@export var radius := 6.2
@export var knockback := 10.0
@export var stun_duration := 0.8
## Molten Crater
@export var crater_dps := 45.0
@export var crater_duration := 4.0
@export var crater_tick := 0.5
## Second Impact
@export var second_delay := 0.6
@export var second_damage_ratio := 0.6
@export var second_radius_ratio := 0.85
## Twice Fallen: how long he has for the second leap (s), and what it's worth.
@export var again_time := 4.0
@export var again_share := 0.5

var _cued := false
var _impact_center := Vector3.ZERO
var _impact_radius := 0.0
var _crater_left := 0.0
var _crater_timer := 0.0
var _second_left := 0.0
## He may leap again for so long; this is that second leap, and what the first left of the cooldown.
var _again_left := 0.0
var _is_second := false
var _cooling := 0.0


func _init() -> void:
	base_cooldown = 32.0
	max_distance = 12.0
	windup = 0.15
	leap_duration = 0.8
	peak_height = 4.0


func try_activate(asked := false) -> bool:
	if _again_left <= 0.0:
		_is_second = false
		return super(asked)
	if player.is_dashing() or player.is_airborne():
		return false
	_cooling = cooldown_left
	cooldown_left = 0.0
	_is_second = true
	_again_left = 0.0
	var leaps := super()
	cooldown_left = _cooling
	return leaps


## The second leap's cooldown is the first one's.
func cooldown_ratio() -> float:
	return 0.0 if _again_left > 0.0 else super()


func _tick(delta: float) -> void:
	super(delta)
	_tick_crater(delta)
	_again_left = maxf(_again_left - delta, 0.0)
	if _second_left > 0.0:
		var before := _second_left
		_second_left -= delta
		# The same cue as the first impact: the ground heating and trembling under the spot.
		if before > CUE_TIME and _second_left <= CUE_TIME:
			SkyfallFx.cue(_impact_center, _impact_radius * second_radius_ratio, CUE_TIME)
		if _second_left <= 0.0:
			_second_impact()


func _take_off() -> void:
	_cued = false
	SkyfallFx.take_off(player.global_position)
	Audio.play("swing", 0.5, 6.0)


## He trails wind on the way up and fire on the way down; the ground heats and trembles where he will land.
func _fly(progress: float, height: float) -> void:
	if not _cued and _air_time >= leap_duration - CUE_TIME:
		_cued = true
		SkyfallFx.cue(_target, radius * player.area_multiplier, CUE_TIME)
	SkyfallFx.trail(player.global_position + Vector3.UP * (height + 1.2), progress >= rise_share)


func _land() -> void:
	_impact_center = player.global_position
	_impact_radius = radius * player.area_multiplier
	var share := again_share if _is_second else 1.0
	var hit := _blast(_impact_center, _impact_radius, damage * share * damage_scale(), knockback, true)
	for enemy in hit:
		if enemy.is_alive:
			enemy.freeze(stun_duration, Enemy.Hold.STUN)
	SkyfallFx.impact(_impact_center, _impact_radius, crater_duration if form == "a" else 0.0)
	Audio.play("slam", 0.75, 4.0)
	Audio.play("thunder", 0.6, -2.0)
	Game.shake(0.7)
	if not hit.is_empty():
		Game.hit_stop(0.08)
	if form == "a":
		_crater_left = crater_duration
		_crater_timer = crater_tick
	elif form == "b":
		_second_left = second_delay
	elif form == "c" and not _is_second:
		_again_left = again_time


## Molten Crater: enemies standing in the crater burn every tick.
func _tick_crater(delta: float) -> void:
	if _crater_left <= 0.0:
		return
	_crater_left -= delta
	_crater_timer -= delta
	if _crater_timer > 0.0:
		return
	_crater_timer += crater_tick
	# The crater burns; the landing itself is steel and stone.
	element = Enemy.Element.FIRE
	_blast(_impact_center, _impact_radius, crater_dps * crater_tick * damage_scale(), 0.0)
	element = Enemy.Element.STEEL


func _second_impact() -> void:
	var second_radius := _impact_radius * second_radius_ratio
	var hit := _blast(_impact_center, second_radius, damage * second_damage_ratio * damage_scale(), knockback * 0.5, true)
	SkyfallFx.second(_impact_center, second_radius)
	Audio.play("slam", 0.95, 0.0)
	Game.shake(0.4)
	if not hit.is_empty():
		Game.hit_stop(0.05)
