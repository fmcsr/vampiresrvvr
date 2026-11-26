extends Ability
## Frost Nova: freezes nearby enemies and deals light damage.
## Enhanced: freeze +1 s. Shatter: frozen enemies take 25% more damage. Frost Burst: area +40%.

@export var radius := 5.5
@export var damage := 18.0
@export var freeze_duration := 2.0
@export var shatter_bonus := 0.25


func _init() -> void:
	base_cooldown = 8.0


func _configure() -> void:
	if enhanced:
		freeze_duration += 1.0
	if choice == "a":
		player.frozen_damage_bonus = shatter_bonus
	elif choice == "b":
		radius *= 1.4


func activate() -> void:
	var center := player.global_position
	var hit_damage := damage * damage_scale()
	var final_radius := radius * player.area_multiplier
	var frozen := Game.enemies_in_radius(center, final_radius)
	for enemy in frozen:
		# Freeze first so Shatter also applies to this hit.
		enemy.freeze(freeze_duration)
		enemy.take_damage(hit_damage, Vector3.ZERO, true, color)
	if Game.breakables:
		Game.breakables.hit_circle(center, final_radius)
	FrostNovaFx.play(center, final_radius, freeze_duration, frozen)
	Audio.play("frost_nova")
