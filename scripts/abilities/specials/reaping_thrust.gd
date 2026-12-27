extends SpecialMove
## Reaping Thrust (spear): he goes on toward the mouse whirling the spear in both hands and strikes to his right and
## his left as it goes round, slipping between his enemies, and winds a storm up with it. Then he slides on his feet
## into one long thrust that goes through all in its way, and the storm breaks loose ahead of it.

## How quickly he turns after the mouse until the thrust (radians/s).
const STEERING := 4.5
## The thrust still pierces while he slides this fast (m/s), out to the spear's point, so wide (m).
const PIERCING := 3.0
const POINT := 2.9
const LANE := 0.95
## The storm off the point goes on so far (m) and strikes so wide (m); it gets there after this long (s).
const STORM := 7.0
const STORM_LANE := 1.25
const STORM_AFTER := 0.1
## Rows of the move's drive in a second.
const ROWS := 60.0

## Damage of each cut and of the thrust, in plain strikes.
@export var damage := 1.2
@export var thrust_damage := 3.2
@export var storm_damage := 1.2
@export var reach := 3.6
@export var arc_degrees := 160.0

## Whom the thrust has gone through.
var _pierced: Dictionary[Enemy, bool] = {}


func _init() -> void:
	super(&"Reaping_Thrust")


func _begin() -> void:
	_pierced.clear()
	player.pass_through(true)
	ReapingThrustFx.start(player, moments, reach * player.area_multiplier, deg_to_rad(arc_degrees * 0.5))


func _end(_broken: bool) -> void:
	player.pass_through(false)


func drift() -> Vector3:
	var drive: PackedFloat32Array = moments["drive"]
	return facing * drive[mini(int(_time * ROWS), drive.size() - 1)]


func _go_on(delta: float) -> void:
	var cuts: Array = moments["cuts"]
	var thrust: Dictionary = cuts.back()
	if _time < float(thrust["from"]):
		_steer(STEERING * delta)
	for i in cuts.size() - 1:
		if _passes(cuts[i]["from"]):
			Audio.play("swing", 1.05 + 0.06 * i, 1.0)
		if _passes(cuts[i]["hit"]):
			_reap(1.0 if i % 2 == 0 else -1.0)
	if _passes(thrust["from"]):
		ReapingThrustFx.launch(player, facing, STORM * player.area_multiplier)
		Audio.play("swing", 0.7, 4.0)
		Audio.play("blade", 1.15, -4.0)
	if _passes(float(thrust["from"]) + STORM_AFTER):
		_storm()
	if _time >= float(thrust["from"]) and drift().length() > PIERCING:
		_pierce()


## The spear has come round to the left (side 1) or to the right (-1).
func _reap(side: float) -> void:
	var here := player.global_position
	var out := reach * player.area_multiplier
	var half := deg_to_rad(arc_degrees * 0.5)
	var struck := Game.enemies_in_cone(here, facing, out, half)
	for i in struck.size():
		var away := _away(struck[i])
		_hit(struck[i], damage, (away + Vector3(away.z, 0.0, -away.x) * side).normalized() * 4.5)
		if i < Player.MAX_SWING_SPARKS + 1:
			SwordSwingFx.hit(struck[i].global_position, weapon, away, false, player.weapon_burns)
	if Game.breakables:
		Game.breakables.hit_cone(here, facing, out, half)
	if not struck.is_empty():
		Audio.play("hit", 1.1)


## The storm throws those farther off than the point aside.
func _storm() -> void:
	var here := player.global_position
	var out := STORM * player.area_multiplier
	var side := Vector3(facing.z, 0.0, -facing.x)
	for enemy in Game.enemies_near_segment(here, here + facing * out, STORM_LANE):
		var away := enemy.global_position - here
		if _pierced.has(enemy) or away.dot(facing) < POINT:
			continue
		_hit(enemy, storm_damage, (side * (1.0 if away.dot(side) > 0.0 else -1.0) + facing * 0.8).normalized() * 9.0)
	if Game.breakables:
		Game.breakables.hit_cone(here, facing, out, 0.2)
	Game.shake(0.18)


## Everyone between him and the point is run through, once.
func _pierce() -> void:
	var here := player.global_position
	for enemy in Game.enemies_near_segment(here, here + facing * POINT * player.area_multiplier, LANE):
		if _pierced.has(enemy):
			continue
		_pierced[enemy] = true
		_hit(enemy, thrust_damage, facing * 11.0, true)
		SwordSwingFx.hit(enemy.global_position, weapon, facing, true, player.weapon_burns)
		if _pierced.size() == 1:
			Audio.play("hit", 0.8)
			Game.shake(0.25)
			Game.hit_stop(0.045)
	if Game.breakables:
		Game.breakables.hit_cone(here, facing, POINT, 0.3)
