extends Ability
## War Cry: a roar that throws nearby enemies back and sets the hero's weapon alight: for a while his damage and
## attack speed are higher.
## Terror: enemies flee from him. Battle Fury: every kill keeps the fire going a little longer. Called to Arms: the
## weapon's special move is ready again.

const SOURCE := "war_cry"
## The shout breaks out when the hero's chest is thrown out, this long into the cast (s).
const RELEASE := 0.2

## Buff that grows with the power (0.25 = 25%).
@export var bonus := 0.25
@export var duration := 7.0
@export var push_radius := 5.0
@export var push_strength := 10.0
@export var fear_duration := 3.0
## Battle Fury: so much longer (s) for every kill, and no longer than this in all.
@export var fury_per_kill := 0.5
@export var fury_most := 20.0

var _buff_left := 0.0
var _burned := 0.0
var _fire: WarCryFx


func _init() -> void:
	base_cooldown = 14.0


func _configure() -> void:
	if form == "b":
		Game.enemy_fell.connect(_on_enemy_fell)


func activate() -> void:
	var amount := 1.0 + bonus * power()
	player.set_modifier(Player.Modifier.DAMAGE, SOURCE, amount)
	player.set_modifier(Player.Modifier.ATTACK_SPEED, SOURCE, amount)
	if form == "c":
		player.special.hurry(INF)
	_buff_left = duration
	_burned = 0.0
	WarCryFx.wind_up(player, RELEASE)
	_after(RELEASE, _shout)
	Audio.play("war_cry")


func lasting() -> Vector2:
	return Vector2(_buff_left, duration)


func _shout() -> void:
	var center := player.global_position
	var radius := push_radius * player.area_multiplier
	for enemy in Game.enemies_in_radius(center, radius):
		_after(center.distance_to(enemy.global_position) / radius * WarCryFx.WAVE, _throw_back.bind(enemy, center))
	WarCryFx.shout(player, radius)
	if is_instance_valid(_fire):
		_fire.free()
	_fire = WarCryFx.fury(player, _buff_left)
	for gain: String in ["attack speed", "damage"]:
		Fx.floating_text(center + Vector3.UP * 2.6, "+%d%% %s" % [roundi(bonus * power() * 100.0), gain], color)
	Game.shake(0.35)


## The roar reaches an enemy: it's thrown back from where the hero stood.
func _throw_back(enemy: Enemy, from: Vector3) -> void:
	if not is_instance_valid(enemy) or not enemy.is_alive:
		return
	var away := enemy.global_position - from
	away.y = 0.0
	enemy.take_damage(0.0, away.normalized() * push_strength , true, color, element, true)
	if form == "a":
		enemy.flee(fear_duration)
		WarCryFx.terror(enemy.global_position)


func _tick(delta: float) -> void:
	if _buff_left <= 0.0:
		return
	_buff_left -= delta
	_burned += delta
	if _buff_left <= 0.0:
		for kind in [Player.Modifier.DAMAGE, Player.Modifier.ATTACK_SPEED]:
			player.clear_modifier(kind, SOURCE)


## Battle Fury: the dead feed the fire.
func _on_enemy_fell(_enemy: Enemy, _element: Enemy.Element) -> void:
	if _buff_left > 0.0 and _burned + _buff_left < fury_most:
		_buff_left += fury_per_kill
		if is_instance_valid(_fire):
			_fire.last(_buff_left)
