class_name Dodge
extends Ability
## The roll on Space that every hero has: a tumble the way the hero moves, or backward, away from
## the mouse, when it stands still. Rolling ahead or to a side, the hero turns into the roll and
## tumbles forward; rolling back, it keeps facing the mouse and tumbles backward. It starts fast and
## slows to a stop, slips through enemies without pushing or hurting them, and nothing hurts the
## hero while it rolls. No swing until the hero is back up.

const ICON := "boots"
## A roll this far (radians) or more from where the hero faces goes backward.
const BACK_ANGLE := deg_to_rad(120.0)

@export var distance := 4.0
@export var duration := 0.35
## The tumble runs on this long (s) after the slide stops: the hero getting back up.
@export var recover := 0.12


func _init() -> void:
	base_cooldown = 1.2
	display_name = "Dodge"
	color = Color(0.82, 0.78, 0.7)


func icon() -> Texture2D:
	return UiKit.icon_texture(ICON)


func activate() -> void:
	var direction := player.move_direction()
	if direction == Vector3.ZERO:
		direction = -player.aim_direction()
	var backward := player.aim_direction().angle_to(direction) >= BACK_ANGLE
	player.start_dash(direction * (distance / duration), duration, true, -direction if backward else direction)
	player.play_dodge(duration + recover, backward)
	player.hold_swing(duration + recover)
	DodgeFx.roll(player, duration + 0.1, direction)
	Audio.play("swing", 0.8, 4.0)
