class_name EpicPower
extends Ability
## Shared base for the epic powers, one at the tip of each bough. One takes all of him: he starts it with his feet on
## the ground and his hands free, and nothing else he can do starts until it lets go of him (Player.take_over()).


func _init() -> void:
	base_cooldown = 60.0


func try_activate(asked := false) -> bool:
	return _hands_free() and super(asked)
