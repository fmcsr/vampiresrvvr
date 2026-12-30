class_name StillTime
extends Node
## The world stands still for everyone but the hero (Stolen Time): the enemies, the horde still to come, the run's clock,
## bosses and exits, even the falling ash. He walks right through the enemies meanwhile, and what he does to them waits:
## all of it lands when time goes on, in a wave that runs out from him.

## A blow has been struck at enemy and waits; count: how many wait for it by now.
signal held(enemy: Enemy, count: int)

## So many enemies take their blows in one physics frame (a whole horde falling at once would make the game stutter).
const PER_FRAME := 14


## All the blows that wait for one enemy.
class Blows:
	var enemy: Enemy
	var count := 0
	var amount := 0.0
	var knockback := Vector3.ZERO
	var color := Color.WHITE
	var element := Enemy.Element.STEEL
	var heavy := false


## Gathered Force: every blow that waits for an enemy makes all of them so much stronger, up to so much in all.
var force := 0.0
var force_most := 0.5
var _waiting: Dictionary[Enemy, Blows] = {}
var _landing: Array[Blows] = []


func _ready() -> void:
	Game.still = self
	_stop(true)


func _exit_tree() -> void:
	if Game.still == self:
		Game.still = null


func hold(enemy: Enemy, amount: float, knockback: Vector3, color: Color, element: Enemy.Element, heavy: bool) -> void:
	var blows: Blows = _waiting.get(enemy)
	if blows == null:
		blows = Blows.new()
		blows.enemy = enemy
		_waiting[enemy] = blows
	blows.count += 1
	blows.amount += amount
	blows.knockback = (blows.knockback + knockback).limit_length(14.0)
	blows.color = color
	blows.element = element
	blows.heavy = blows.heavy or heavy
	held.emit(enemy, blows.count)


## Time goes on, and the blows land one enemy after another, the nearest to `from` first. It frees itself when they all have.
func go_on(from: Vector3) -> void:
	Game.still = null
	_stop(false)
	for enemy in Game.enemies:
		if enemy is Boss:
			(enemy as Boss).warn_again()
	_landing = _waiting.values()
	_landing.sort_custom(func(a: Blows, b: Blows) -> bool:
		return a.enemy.global_position.distance_squared_to(from) < b.enemy.global_position.distance_squared_to(from))
	_waiting.clear()


func _physics_process(_delta: float) -> void:
	if Game.still == self:
		return
	for i in mini(PER_FRAME, _landing.size()):
		var blows: Blows = _landing.pop_front()
		if is_instance_valid(blows.enemy) and blows.enemy.is_alive:
			StolenTimeFx.land(blows.enemy.global_position, blows.count)
			blows.enemy.suffer(blows.amount * (1.0 + minf(force * blows.count, force_most)), blows.knockback, true, blows.color, blows.element, blows.heavy)
	if _landing.is_empty():
		queue_free()


## Enemies live under the spawner and the boss ring, exits and events under the director.
func _stop(still: bool) -> void:
	for node: Node in [Game.spawner, Game.director]:
		if node:
			node.process_mode = Node.PROCESS_MODE_DISABLED if still else Node.PROCESS_MODE_INHERIT
	if Game.map:
		Game.map.hold_still(still)
