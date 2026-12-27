extends SpecialMove
## Spirit Axes (axes): his own fade away and a great ghostly one grows in each hand. He hurls the right one, which
## whirls round from his right side, across all that's ahead of him, and out to his left; then the left one the other
## way. Each goes through everyone in its way, and half of those it strikes are stunned. Then he raises his
## hands, and his own axes are back in them.

## How long (s) an axe flies. How far round to its own side (degrees from straight ahead) it leaves him and how far past
## ahead it goes, and how near to him (m) it starts.
const FLIGHT := 0.58
const FROM_SIDE := 73.0
const TO_SIDE := 78.0
const NEAR := 1.45

## Damage of each axe in plain strikes.
@export var damage := 2.0
## How far from him an axe ends up, and how close to its middle it strikes (m).
@export var reach := 4.9
@export var width := 1.35
@export var stun_share := 0.5
@export var stun_duration := 1.0

## An axe on its way.
class Flight:
	## Which hand it left (-1 right, 1 left), where he stood and which way he faced.
	var side := 1.0
	var from := Vector3.ZERO
	var ahead := Vector3.FORWARD
	var reach := 0.0
	var time := 0.0
	var struck: Dictionary[Enemy, bool] = {}

	## Where its middle is after this share of its flight, on the ground.
	func at(share: float) -> Vector3:
		var round_to := lerpf(FROM_SIDE, -TO_SIDE, 1.0 - pow(1.0 - share, 1.35)) * side
		return from + ahead.rotated(Vector3.UP, deg_to_rad(round_to)) * lerpf(NEAR, reach, pow(share, 0.8))

var _flights: Array[Flight] = []


func _init() -> void:
	super(&"Spirit_Axes")
	element = Enemy.Element.SPIRIT


func _begin() -> void:
	SpiritAxesFx.start(player, moments)
	Audio.play("soul_chain", 1.5, -7.0)


func _go_on(_delta: float) -> void:
	var cuts: Array = moments["cuts"]
	for i in cuts.size():
		if _passes(cuts[i]["from"]):
			Audio.play("swing", 0.62, 2.0)
		if _passes(cuts[i]["hit"]):
			_throw(-1.0 if i == 0 else 1.0)
	if _passes(moments["own"]):
		Audio.play("blade", 0.9, -5.0)


## (What he has thrown flies on whatever he does next.)
func _tick(delta: float) -> void:
	super(delta)
	_flights = _flights.filter(func(flight: Flight) -> bool: return _fly(flight, delta))


func _throw(side: float) -> void:
	var flight := Flight.new()
	flight.side = side
	flight.from = player.global_position
	flight.ahead = facing
	flight.reach = reach * player.area_multiplier
	_flights.append(flight)
	SpiritAxesFx.fly(flight.from, func(share: float) -> Vector3: return flight.at(share), FLIGHT, facing.rotated(Vector3.UP, deg_to_rad(FROM_SIDE) * side), -side)


## Moves an axe on, through everyone in its way; false once it has run out.
func _fly(flight: Flight, delta: float) -> bool:
	var before := flight.at(flight.time / FLIGHT)
	flight.time = minf(flight.time + delta, FLIGHT)
	var now := flight.at(flight.time / FLIGHT)
	var way := (now - before).normalized()
	var wide := width * player.area_multiplier
	for enemy in Game.enemies_near_segment(before, now, wide):
		if flight.struck.has(enemy):
			continue
		flight.struck[enemy] = true
		_hit(enemy, damage, (way + _away(enemy) * 0.7).normalized() * 7.5, true)
		SpiritAxesFx.hit(enemy.global_position, way)
		if enemy.is_alive and randf() < stun_share:
			enemy.freeze(stun_duration, Enemy.Hold.STUN)
		if flight.struck.size() == 1:
			Audio.play("hit", 0.8)
			Game.shake(0.2)
			Game.hit_stop(0.035)
	if Game.breakables:
		Game.breakables.hit_circle(now, wide)
	return flight.time < FLIGHT
