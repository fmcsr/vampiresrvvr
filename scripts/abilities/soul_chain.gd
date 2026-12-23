extends Ability
## Soul Chain: pulls nearby enemies in and damages them; meant to be paired with area powers.
## Enhanced: range +30%. Shackles: pulled enemies freeze for 1.5 s. Soul Harvest: health per enemy pulled.

## The hooks fly this long before they bite (s); the Throw clip lets go at the same moment.
const BITE := 0.2

@export var damage := 22.5
@export var radius := 9.0
## Distance from the player (m) at which pulled enemies stop.
@export var pull_to := 2.0
@export var stun_duration := 1.5
@export var heal_per_enemy := 1.0


func _init() -> void:
	base_cooldown = 8.0
	element = Enemy.Element.SPIRIT


func _configure() -> void:
	if enhanced:
		radius *= 1.3


func activate() -> void:
	var targets := Game.enemies_in_radius(player.global_position, radius * player.area_multiplier)
	SoulChainFx.lash(player, targets, BITE)
	_after(BITE, _haul.bind(targets))
	Audio.play("soul_chain")


## The hooks have bitten: whoever of targets still stands is hurt and dragged in.
func _haul(targets: Array[Enemy]) -> void:
	var center := player.global_position
	var hit_damage := damage * damage_scale()
	var pulled: Array[Enemy] = []
	for target: Variant in targets:
		if is_instance_valid(target) and (target as Enemy).is_alive:
			pulled.append(target)
	for enemy in pulled:
		var offset := center - enemy.global_position
		offset.y = 0.0
		var travel := maxf(offset.length() - pull_to - enemy.body_radius, 0.0)
		# Knockback decays at a constant rate, so the initial speed needed to stop exactly at pull_to is v = √(2·a·d)
		var speed := sqrt(2.0 * Enemy.KNOCKBACK_DECAY * travel)
		enemy.take_damage(hit_damage, offset.normalized() * speed, true, color, element)
		if choice == "a" and enemy.is_alive:
			enemy.freeze(stun_duration, Enemy.Hold.CHAINED)
	if choice == "b" and not pulled.is_empty():
		player.heal(heal_per_enemy * pulled.size())
	SoulChainFx.haul(player, pulled, pull_to, choice == "b")
