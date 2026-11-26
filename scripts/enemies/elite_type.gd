class_name EliteType
extends EnemyType
## Elite-specific values: an elite hunts the hero alone, steps through the shadows to strike and drops
## loot when it dies. Base values such as health, speed, size and the model come from EnemyType.
## New elite = new .tres under resources/enemies with this script, listed in EnemySpawner.elite_types.

@export_group("Shadow Step")
## Time between shadow steps (s); the first comes this long after it appears.
@export var step_interval := 6.5
## It only steps when the hero is this far away or more, and not further than step_max_distance (m).
@export var step_min_distance := 3.5
@export var step_max_distance := 18.0
## The strike lands on a spot where the hero is heading (where they'd be when it lands, this share
## of the way), or just behind a hero who stands still; whoever is within strike_radius is hit.
@export_range(0.0, 1.0) var step_lead := 0.8
@export var strike_radius := 2.4
@export var strike_damage := 24.0
## From sinking into the shadows to the strike landing (s): the warning fills over this time.
@export var strike_windup := 1.0
## When the blade lands in the strike clip (s, at normal speed).
@export var strike_hit_time := 0.6
@export var strike_animation := &"Strike"
## Played while it sinks into the shadows.
@export var crouch_animation := &"Guard"

@export_group("Look")
## Multiplies the model's colors; below 1 darkens it.
@export var tint := Color(0.62, 0.6, 0.68)
@export var eye_color := Color(1.0, 0.15, 0.22)
## Color of the light it carries, the faint glow on its body, its wisps and its warnings.
@export var aura_color := Color(0.9, 0.14, 0.3)

@export_group("Rewards")
## Gold it drops, plus gold_per_minute for each minute of the run.
@export var gold_reward := 40
@export var gold_per_minute := 6
## Items it drops, rolled with the elite odds (ItemGenerator.Source.ELITE).
@export var item_count := 1
