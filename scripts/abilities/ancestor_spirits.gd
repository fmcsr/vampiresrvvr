class_name AncestorSpirits
extends Ability
## Ancestor Spirits: the hero's forebears rise out of the ground around him and fight beside him for a while, each with
## his own weapon and in the armor of his day. They go for whoever is near the hero, walk through walls and can't be hurt.
## War Band: more of them come. Last Stand: each bursts when their time is up. Shield Wall: while they fight the hero
## takes less damage.

const SOURCE := "shield_wall"
## They rise so far from him (m), a moment after his hand goes up (s), one after another.
const AROUND := 2.4
const RELEASE := 0.3
const APART := 0.12

@export var count := 3
@export var war_band := 5
@export var duration := 10.0
@export var damage := 26.0
@export var burst_radius := 3.0
@export var burst_damage := 70.0
@export var shield := 0.4

var _spirits: Array[AncestorSpirit] = []
var _left := 0.0


func _init() -> void:
	base_cooldown = 24.0
	element = Enemy.Element.SPIRIT


## They're made when the run starts, and wait unseen.
func _configure() -> void:
	for i in war_band if form == "a" else count:
		var spirit := AncestorSpirit.new()
		spirit.setup(self, i)
		add_child(spirit)
		_spirits.append(spirit)


func activate() -> void:
	_left = duration
	var turn := randf() * TAU
	for i in _spirits.size():
		var at := Game.on_ground(player.global_position + Vector3.RIGHT.rotated(Vector3.UP, turn + i * TAU / _spirits.size()) * AROUND)
		_after(RELEASE + APART * i, _spirits[i].rise.bind(at, duration))
	if form == "c":
		player.set_modifier(Player.Modifier.SUFFERED, SOURCE, 1.0 - shield)
	Audio.play("soul_chain", 0.6, -2.0)
	Game.shake(0.2)


func lasting() -> Vector2:
	return Vector2(_left, duration)


func _tick(delta: float) -> void:
	if _left > 0.0:
		_left -= delta
		if _left <= 0.0:
			player.clear_modifier(Player.Modifier.SUFFERED, SOURCE)


## Whom a spirit at `at` goes for: the nearest enemy around the hero nobody else has gone for, if there's one.
func pick(at: Vector3, who: AncestorSpirit, reach: float) -> Enemy:
	var best: Enemy = null
	var best_score := INF
	for enemy in Game.enemies_in_radius(player.global_position, reach):
		var score := at.distance_to(enemy.global_position)
		for spirit in _spirits:
			if spirit != who and spirit.prey == enemy:
				score += 4.0
		if score < best_score:
			best_score = score
			best = enemy
	return best


## A spirit's blow lands in front of it.
func strike(at: Vector3, direction: Vector3, reach: float, half_angle: float, share: float) -> void:
	for enemy in Game.enemies_in_cone(at, direction, reach, half_angle):
		var push := enemy.global_position - at
		push.y = 0.0
		enemy.take_damage(damage * share * damage_scale(), push.normalized() * 3.0, true, color, element, share > 1.0)
		AncestorSpiritFx.cut(enemy.global_position)


## A spirit's time is up.
func gone(at: Vector3) -> void:
	if form != "b":
		return
	var radius := burst_radius * player.area_multiplier
	_blast(at, radius, burst_damage * damage_scale(), 7.0, true)
	AncestorSpiritFx.burst(at, radius)
	Audio.play_at("slam", at, 1.2, -3.0)
