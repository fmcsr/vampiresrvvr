extends EpicPower
## Stolen Time (Agility): the hero roars and time stands still for everyone but him. He walks through the horde as it stands
## there and nothing hurts him; what he strikes doesn't feel it until time goes on, and then feels all of it at once
## (StillTime). Held Breath: it lasts longer. Gathered Force: every blow that waits makes all of them harder. Quick Hands:
## his other powers are ready sooner meanwhile.

const SOURCE := "stolen_time"
## Time stops when his chest is thrown out, this long into the cast (s).
const RELEASE := 0.2

@export var duration := 4.0
@export var longer := 1.5
## Gathered Force: so much for every blow, and no more than this in all.
@export var force := 0.05
@export var force_most := 0.5
@export var quicker := 3.0

var _left := 0.0
var _is_ending := false
var _still: StillTime
var _look: StolenTimeFx


func _init() -> void:
	super()
	element = Enemy.Element.STEEL


func _configure() -> void:
	if form == "a":
		duration += longer


func activate() -> void:
	player.stay_untouched(RELEASE + 0.1, false)
	Audio.play("war_cry", 0.7)
	_after(RELEASE, _stop)


## It only gets ready again once time has gone on.
func recharges() -> bool:
	return _left <= 0.0 and super()


func lasting() -> Vector2:
	return Vector2(_left, duration)


func _stop() -> void:
	_left = duration
	_is_ending = false
	_still = StillTime.new()
	_still.force = force if form == "b" else 0.0
	_still.force_most = force_most
	_still.held.connect(func(enemy: Enemy, count: int) -> void: _look.cut(enemy, count))
	_look = StolenTimeFx.begin(player, duration)
	add_child(_still)
	if form == "c":
		player.set_modifier(Player.Modifier.COOLDOWN_RATE, SOURCE, quicker)
	Audio.play("bell", 0.5, 0.0)
	Game.shake(0.3)


func _tick(delta: float) -> void:
	if _left <= 0.0:
		return
	_left -= delta
	if not _is_ending and _left <= StolenTimeFx.CLOSING:
		_is_ending = true
		_look.close()
	if _left <= 0.0:
		_go_on()


func _go_on() -> void:
	player.clear_modifier(Player.Modifier.COOLDOWN_RATE, SOURCE)
	player.stay_untouched(0.4, false)
	_look.release()
	_still.go_on(player.global_position)
	Audio.play("bell", 0.9, 2.0)
	Audio.play("slam", 0.8, 2.0)
	Game.shake(0.6)
	Game.hit_stop(0.09)
