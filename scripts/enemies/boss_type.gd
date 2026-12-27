class_name BossType
extends EnemyType
## Boss-specific values. Base values such as health, speed and size come from EnemyType, and so
## do its model, walk, attack, death and rise (climbing out of the ground) animations.
## New boss = new .tres under resources/bosses.

@export_group("Special Attacks")
## Time between special attacks (s).
@export var special_interval := 4.0
@export var slam_damage := 30.0
@export var slam_radius := 5.0
## Warning time before a ground slam.
@export var slam_windup := 1.0
@export var charge_damage := 25.0
@export var charge_distance := 14.0
@export var charge_speed := 20.0
## Warning time before a charge.
@export var charge_windup := 0.9
## Skeletons summoned on every third special attack; 0 means no summons.
@export var summon_count := 0

@export_group("Arrow Volley")
## Circles of falling arrows per volley; 0 means no volleys. Volleys take the ground slam's place:
## two specials in three are volleys, the third a charge.
@export var volley_count := 0
@export var volley_radius := 1.8
@export var volley_damage := 16.0
## Warning time before the arrows land.
@export var volley_windup := 1.1
## The circles land within this distance of the player; the first one right on them.
@export var volley_spread := 4.5

@export_group("Look")
## Multiplies the model's colors; below 1 darkens it.
@export var tint := Color(0.7, 0.66, 0.72)
@export var eye_color := Color(1.0, 0.25, 0.1)
## Color of the light it carries, the faint glow on its body and the wisps rising from it.
@export var aura_color := Color(0.6, 0.3, 1.0)

@export_group("Boss Animation")
## Played once it has climbed out of the ground.
@export var roar_animation := &"Roar"
@export var slam_animation := &"Slam"
## When the blow lands in the slam clip (s, at normal speed); the clip is slowed down or sped up
## so it lands as the warning ends.
@export var slam_hit_time := 0.75
@export var charge_windup_animation := &"Stance"
@export var charge_animation := &"Charge"
@export var summon_animation := &"Summon"
@export var volley_aim_animation := &"Aim"
@export var volley_shoot_animation := &"Shoot"

@export_group("Rewards")
@export var gold_reward := 100
## A mini-boss core is run loot (yours if you escape); the final boss's core is secured at once.
@export var core_reward := 1
## When the final boss dies, its core is secured and the final gate opens.
@export var is_final := false
