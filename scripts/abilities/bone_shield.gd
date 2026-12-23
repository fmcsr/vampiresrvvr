extends Ability
## Bone Shield: a shield that absorbs damage for a while. Enhanced: enemies that hit you while it holds take damage.
## Bone Burst: area damage when the shield breaks or expires. Hardened Bone: duration +4 s, speed +15%.

const SPEED_SOURCE := "bone_shield"

@export var shield_amount := 40.0
@export var duration := 6.0
@export var thorns := 12.0
@export var burst_damage := 60.0
@export var burst_radius := 4.0
@export var speed_bonus := 0.15

var _guard: BoneShieldFx


func _init() -> void:
	base_cooldown = 11.0


func _configure() -> void:
	if choice == "b":
		duration += 4.0
	player.shield_ended.connect(_on_shield_ended)


func activate() -> void:
	player.add_shield(shield_amount * power(), duration)
	if enhanced:
		player.thorns_damage = thorns * damage_scale()
	if choice == "b":
		player.set_modifier(Player.Modifier.MOVE_SPEED, SPEED_SOURCE, 1.0 + speed_bonus)
	if is_instance_valid(_guard):
		_guard.queue_free()
	_guard = BoneShieldFx.raise(player, choice == "b")
	Audio.play("bone_shield")


func _on_shield_ended() -> void:
	player.thorns_damage = 0.0
	player.clear_modifier(Player.Modifier.MOVE_SPEED, SPEED_SOURCE)
	Audio.play("kill_bone", 0.85)
	var radius := burst_radius * player.area_multiplier
	if is_instance_valid(_guard):
		_guard.shatter(radius if choice == "a" else 0.0)
	if choice == "a":
		_blast(player.global_position, radius, burst_damage * damage_scale(), 8.0, true)
		Audio.play("slam", 1.2, -3.0)
		Game.shake(0.3)
