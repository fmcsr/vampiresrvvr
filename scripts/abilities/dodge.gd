class_name Dodge
extends Ability
## The dodge on Space that every hero has: a short, quick roll in the move direction (the aim
## direction when standing still). It slips through enemies without pushing or hurting them, and
## nothing hurts the hero while it lasts. Learning Shadow Dash in the skill tree replaces it
## (Player.dash).

const ICON := "boots"

@export var distance := 3.5
@export var duration := 0.15


func _init() -> void:
	base_cooldown = 1.5
	display_name = "Dodge"
	color = Color(0.82, 0.78, 0.7)


func icon() -> Texture2D:
	return UiKit.icon_texture(ICON)


func activate() -> void:
	var direction := player.move_direction()
	if direction == Vector3.ZERO:
		direction = player.aim_direction()
	player.start_dash(direction * (distance / duration), duration)
	player.play_dodge(direction, duration + 0.15)
	DodgeFx.roll(player, duration + 0.1)
	Audio.play("swing", 0.8, 4.0)
