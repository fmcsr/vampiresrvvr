extends BodyMove
## Soul Chain: the hero rises off the ground, his arms at his sides, and chains break out of him to every side at once,
## whether anyone is there or not. Whoever they seize is hurt and dragged in as he comes down; meant to be paired with
## area powers. Shackles: pulled enemies are held for 1.5 s. Soul Harvest: health per enemy pulled. Gallows: they're thrown
## to the ground at his feet.

## The hooks fly this long before they bite (s).
const BITE := 0.16

@export var damage := 22.5
@export var radius := 10.5
## Distance from the player (m) at which pulled enemies stop.
@export var pull_to := 2.0
@export var stun_duration := 1.5
@export var heal_per_enemy := 1.0
@export var down_time := 1.8

var _targets: Array[Enemy] = []
var _look: SoulChainFx


func _init() -> void:
	base_cooldown = 8.0
	element = Enemy.Element.SPIRIT
	clip = &"Soul_Rise"
	moments = {"burst": StrikeMoves.RISE_BURST, "bite": StrikeMoves.RISE_BURST + BITE, "haul": StrikeMoves.RISE_HAUL, "land": StrikeMoves.RISE_LAND,
			"free": StrikeMoves.RISE_FREE, "over": StrikeMoves.RISE_LAND}


func _begin() -> void:
	_targets.clear()
	_look = SoulChainFx.rise(player, moments["burst"])
	Audio.play("soul_chain", 0.8, -6.0)


func _go_on(_delta: float) -> void:
	if _passes(moments["burst"]):
		var out := radius * player.area_multiplier
		_targets = Game.enemies_in_radius(player.global_position, out)
		_look.burst(_targets, out, BITE)
		Audio.play("soul_chain")
	if _passes(moments["bite"]):
		_seize()
	if _passes(moments["haul"]):
		_haul()
	if _passes(moments["land"]):
		_look.land()


func _end(broken: bool) -> void:
	if broken and is_instance_valid(_look):
		_look.break_off()


## The hooks have bitten: whoever they hold can't get away before they're hauled in.
func _seize() -> void:
	for enemy in _standing():
		enemy.freeze(float(moments["haul"]) - float(moments["bite"]) + 0.05, Enemy.Hold.CHAINED)


## Whoever still stands is hurt and dragged in.
func _haul() -> void:
	var center := player.global_position
	var hit_damage := damage * damage_scale()
	var pulled := _standing()
	for enemy in pulled:
		var offset := center - enemy.global_position
		offset.y = 0.0
		var travel := maxf(offset.length() - pull_to - enemy.body_radius, 0.0)
		# Knockback decays at a constant rate, so the initial speed needed to stop exactly at pull_to is v = √(2·a·d)
		var speed := sqrt(2.0 * Enemy.KNOCKBACK_DECAY * travel)
		enemy.take_damage(hit_damage, offset.normalized() * speed, true, color, element)
		if form == "a" and enemy.is_alive:
			enemy.freeze(stun_duration, Enemy.Hold.CHAINED)
		elif form == "c" and enemy.is_alive:
			_after(travel / maxf(speed, 1.0) * 1.6, _throw_down.bind(enemy, center))
	if form == "b" and not pulled.is_empty():
		player.heal(heal_per_enemy * pulled.size())
	_look.haul(pulled, pull_to, form == "b")
	Audio.play("soul_chain", 1.25, -2.0)


## Gallows: dragged in, it's thrown down.
func _throw_down(enemy: Enemy, center: Vector3) -> void:
	if is_instance_valid(enemy) and enemy.is_alive:
		enemy.knock_down(down_time, center)


func _standing() -> Array[Enemy]:
	var standing: Array[Enemy] = []
	for target: Variant in _targets:
		if is_instance_valid(target) and (target as Enemy).is_alive:
			standing.append(target)
	return standing
