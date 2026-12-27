extends SpecialMove
## Verdict (sword): the hero raises the sword to the sky, light gathers on it, he turns it over and drives it into
## the ground. A ring of light runs out from it: it cuts down those close by, and hurts the others it reaches
## and stuns most of them.

## How long the ring takes to its rim (s).
const SPREAD := 0.34
## How long the sword takes to turn over in his hands (s).
const TURNING := 0.08

## Damage out to near_radius (m), and from there out to radius, in plain strikes.
@export var near_damage := 6.5
@export var near_radius := 2.4
@export var damage := 1.0
@export var radius := 5.5
@export var stun_share := 0.75
@export var stun_duration := 1.2

## How far the sword is turned over (0..1).
var _over := 0.0


func _init() -> void:
	super(&"Verdict")


func _begin() -> void:
	VerdictFx.gather(player, moments["hit"])
	Audio.play("swing", 0.65)


func _go_on(_delta: float) -> void:
	var turn: Vector2 = moments["turn"]
	if _passes(turn.x):
		VerdictFx.glint(player)
		Audio.play("blade", 1.5, -4.0)
	if _passes(moments["hit"]):
		_land()


func _process(delta: float) -> void:
	if player == null:
		return
	var time := player.animator.time_in(clip)
	var turn: Vector2 = moments["turn"]
	var back: Vector2 = moments["back"]
	var over := 1.0 if time >= turn.x and time < back.x else 0.0
	if _over == over:
		return
	_over = move_toward(_over, over, delta / TURNING)
	player.turn_weapon(smoothstep(0.0, 1.0, _over))


func _exit_tree() -> void:
	if _over > 0.0 and is_instance_valid(player):
		player.turn_weapon(0.0)


func _land() -> void:
	var center := player.global_position
	var near := near_radius * player.area_multiplier
	var far := radius * player.area_multiplier
	var others: Array[Enemy] = []
	var struck := 0
	for enemy in Game.enemies_in_radius(center, far):
		if center.distance_to(enemy.global_position) - enemy.body_radius <= near:
			_hit(enemy, near_damage, _away(enemy) * 9.0, true)
			VerdictFx.hit(enemy.global_position, true)
			struck += 1
		else:
			others.append(enemy)
	others.shuffle()
	var stunned := ceili(others.size() * stun_share)
	for i in others.size():
		_after(center.distance_to(others[i].global_position) / far * SPREAD, _reach.bind(others[i], i < stunned))
	if Game.breakables:
		Game.breakables.hit_circle(center, near)
	VerdictFx.land(player.weapon_tip(), center, far, SPREAD)
	Audio.play("slam", 1.3, -2.0)
	Audio.play("blade", 0.75, -2.0)
	Game.shake(0.32)
	if struck > 0:
		Game.hit_stop(0.05)


## The ring has reached an enemy.
func _reach(enemy: Enemy, stuns: bool) -> void:
	if not is_instance_valid(enemy) or not enemy.is_alive:
		return
	_hit(enemy, damage, _away(enemy) * 3.0)
	VerdictFx.hit(enemy.global_position, false)
	if stuns and enemy.is_alive:
		enemy.freeze(stun_duration, Enemy.Hold.STUN)
