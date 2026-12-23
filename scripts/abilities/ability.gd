class_name Ability
extends Node
## Shared base for active powers with a cooldown. At the start of a run, Player creates these
## nodes from the profile's loadout and passes in their skill tree progress (rank, Enhanced,
## option) via setup(). A new power = a script extending this class + an entry in SkillLibrary.

## The strikes wait for this much of a cast's move, so the next one doesn't cut it off.
const CAST_HOLD := 0.55
## A power asked for while the hero's hands are full starts if they're free again within this long (s).
const ASK_AGAIN := 0.35

@export var display_name := "Power"
@export var base_cooldown := 5.0
## Color used in the UI and in effects.
@export var color := Color.WHITE

var player: Player
var skill_id := ""
var rank := 1
var enhanced := false
## "a", "b" or "" (no option chosen).
var choice := ""
var cooldown_left := 0.0
## What its blows are made of (set in _init()).
var element := Enemy.Element.STEEL
## What a cast still has to do: [seconds left, what] (see _after()).
var _later: Array[Array] = []
## How much longer (s) it still starts by itself (see _hands_free()).
var _asked := 0.0


func setup(owner_player: Player, id: String, state: Dictionary) -> void:
	player = owner_player
	skill_id = id
	rank = maxi(int(state.get("rank", 1)), 1)
	enhanced = state.get("enhanced", false)
	choice = state.get("choice", "")
	display_name = SkillLibrary.title(id)
	color = SkillLibrary.color(id)
	_configure()


func _physics_process(delta: float) -> void:
	if player == null:
		return
	cooldown_left = maxf(cooldown_left - delta * player.modifier(Player.Modifier.COOLDOWN_RATE), 0.0)
	for i in range(_later.size() - 1, -1, -1):
		_later[i][0] -= delta
		if _later[i][0] <= 0.0:
			var what: Callable = _later[i][1]
			_later.remove_at(i)
			what.call()
	if _asked > 0.0:
		_asked -= delta
		if player.is_free():
			try_activate()
	_tick(delta)


func cooldown_duration() -> float:
	return base_cooldown * player.cooldown_multiplier


## Its icon in the HUD and the camp.
func icon() -> Texture2D:
	return SkillLibrary.icon(skill_id)


## 1 = just used, 0 = ready.
func cooldown_ratio() -> float:
	return clampf(cooldown_left / cooldown_duration(), 0.0, 1.0)


func try_activate() -> bool:
	if cooldown_left > 0.0:
		return false
	activate()
	cooldown_left = cooldown_duration()
	# The plain Dodge isn't a skill and has no cast.
	var cast := SkillLibrary.cast_animation(skill_id) if skill_id != "" else []
	if not cast.is_empty():
		# Casts go where the mouse points, the way the hero faces.
		player.animator.play_upper(cast[0], cast[1])
		player.hold_swing(cast[1] * CAST_HOLD)
	return true


## Multiplier from rank and the run's "<Power> Mastery" boon (damage, shield, buff...).
func power() -> float:
	var rank_bonus := 1.0 + SkillLibrary.RANK_POWER * (rank - 1)
	return rank_bonus * (1.0 + BoonLibrary.total(player, BoonLibrary.power_id(skill_id)))


## For damaging powers: power × the player's damage multiplier.
func damage_scale() -> float:
	return power() * player.damage_multiplier()


## For powers that take both of the hero's hands: they start once he's free (Player.is_free()), and a key pressed
## just before that isn't lost. True if it may start now.
func _hands_free() -> bool:
	if player.is_free():
		_asked = 0.0
		return true
	if cooldown_left <= 0.0:
		_asked = ASK_AGAIN
	return false


## Subclasses apply the Enhanced upgrade and the chosen option to their values here.
func _configure() -> void:
	pass


## Subclasses apply the power's effect here.
func activate() -> void:
	pass


## Subclasses do their per-physics-frame work here.
func _tick(_delta: float) -> void:
	pass


## Does what seconds from now: a cast's blow falls when the hero's hand does, not when the key is pressed.
func _after(seconds: float, what: Callable) -> void:
	_later.append([seconds, what])


## Damages enemies within the radius, pushing them outward from the center, and smashes what's
## breakable there (if it does damage); returns the enemies hit. heavy: a crushing blow (Enemy.take_damage()).
func _blast(center: Vector3, radius: float, damage: float, knockback: float, heavy := false) -> Array[Enemy]:
	var hit := Game.enemies_in_radius(center, radius)
	for enemy in hit:
		var push := enemy.global_position - center
		push.y = 0.0
		enemy.take_damage(damage, push.normalized() * knockback, true, color, element, heavy)
	if damage > 0.0 and Game.breakables:
		Game.breakables.hit_circle(center, radius)
	return hit
