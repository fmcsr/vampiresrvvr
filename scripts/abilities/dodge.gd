class_name Dodge
extends Ability
## The roll on Space that every hero has: a tumble the way the hero moves, or backward when it stands still. The hero
## turns into the roll and tumbles forward; rolling away from what it's striking, it keeps facing the mouse and
## tumbles backward. It starts fast and slows to a stop, slips through enemies without pushing or hurting them, and
## nothing hurts the hero while it rolls. It breaks off a strike, and the next one follows as soon as it's over.
## The skill tree's Agility bough changes it: two in a row, enemies that trip over it or are cut by it, fire left behind.

## A roll this far (radians) or more from where the hero faces goes backward.
const BACK_ANGLE := deg_to_rad(120.0)

@export var distance := 4.6
@export var duration := 0.34
## The tumble runs on this long (s) after the slide stops: the hero getting back up.
@export var recover := 0.1
## Second Wind: the spare roll is back after so long (s). Tripping Roll: so long those he rolls through lie (s).
@export var spare_time := 1.8
@export var trip_time := 1.2
@export var hit_radius := 1.1

var _spare_wait := 0.0
var _from := Vector3.ZERO
var _last_position := Vector3.ZERO
var _rolling := false
var _met: Dictionary[Enemy, bool] = {}


func _init() -> void:
	base_cooldown = 0.9
	breaks_off = true
	display_name = "Dodge"
	color = Color(0.82, 0.78, 0.7)


## He can't roll with Mountain; with Second Wind a spare roll follows the first at once.
func try_activate(asked := false) -> bool:
	if not player.rules.can_roll() or not super(asked):
		return false
	if player.rules.has("second_wind") and _spare_wait <= 0.0:
		_spare_wait = spare_time
		cooldown_left = 0.0
	return true


func cooldown_ratio() -> float:
	return super() if player.rules.can_roll() else 1.0


func picture() -> Texture2D:
	return UiKit.picture("dodge")


func activate() -> void:
	var direction := player.move_direction()
	var stands := direction == Vector3.ZERO
	var ahead := player.aim_direction() if player.is_facing_mouse() else player.facing_direction() if stands else direction
	if stands:
		direction = -ahead
	var backward := ahead.angle_to(direction) >= BACK_ANGLE
	var far := distance * player.rules.stride() * (1.5 if player.rules.has("windborne") else 1.0)
	player.start_dash(direction * (far / duration), duration, true, -direction if backward else direction)
	player.play_dodge(duration + recover, backward)
	player.hold_swing(duration)
	DodgeFx.roll(player, duration + 0.1, direction)
	Audio.play("swing", 0.8, 4.0)
	player.rules.set_off(duration)
	_rolling = true
	_from = player.global_position
	_last_position = _from
	_met.clear()


func _tick(delta: float) -> void:
	_spare_wait = maxf(_spare_wait - delta, 0.0)
	if not _rolling:
		return
	var current := player.global_position
	var rules := player.rules
	if rules.has("slip_away") or rules.has("windborne"):
		for enemy in Game.enemies_near_segment(_last_position, current, hit_radius):
			if not _met.has(enemy):
				_met[enemy] = true
				_pass(enemy, current)
	_last_position = current
	if not player.is_dashing():
		_rolling = false
		if rules.has("firewalk"):
			rules.leave_fire(_from, current, 2.0)


func _pass(enemy: Enemy, from: Vector3) -> void:
	if player.rules.has("windborne"):
		var push := enemy.global_position - from
		push.y = 0.0
		enemy.take_damage(player.strike_damage(), push.normalized() * 3.0)
		RuleFx.cut(enemy.global_position)
		player.rules.touched(enemy)
	if player.rules.has("slip_away"):
		enemy.knock_down(trip_time, from)
