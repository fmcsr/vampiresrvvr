class_name Ability
extends Node
## Shared base for active powers with a cooldown. At the start of a run, Player creates these
## nodes from the profile's loadout and passes in the form each has taken (SkillLibrary) via setup(). A power grows
## with the character's level and with the others of its bough on the keys.
## A new power = a script extending this class + an entry in SkillLibrary.

## The strikes wait for this much of a cast's move, so the next one doesn't cut it off.
const CAST_HOLD := 0.42
## A power asked for too soon (it's still cooling down, or the hero's hands are full) starts by itself once it can: for
## as long as its key stays down, and this much longer (s).
const ASK_AGAIN := 0.35
## What every level of the character adds to a power.
const PER_LEVEL := 0.01

@export var display_name := "Power"
@export var base_cooldown := 5.0
## Color used in the UI and in effects.
@export var color := Color.WHITE

var player: Player
var skill_id := ""
## The bough of the skill tree it stands with ("" for what isn't a power).
var bough := ""
## The form it has taken: "a", "b", "c" or "" (none chosen).
var form := ""
var cooldown_left := 0.0
## Its key is down (the player keeps this current).
var held := false
## What its blows are made of (set in _init()).
var element := Enemy.Element.STEEL
## It breaks off what he gives his whole body to instead of waiting for it (set in _init()).
var breaks_off := false
## It goes where the mouse points: he turns there to use it (set in _init()).
var aimed := false
## What a cast still has to do: [seconds left, what] (see _after()).
var _later: Array[Array] = []
## How much longer (s) it still starts by itself (see _hands_free()).
var _asked := 0.0


func setup(owner_player: Player, id: String, taken_form: String) -> void:
	player = owner_player
	skill_id = id
	bough = SkillLibrary.bough(id)
	form = taken_form
	display_name = SkillLibrary.title(id)
	color = SkillLibrary.color(id)
	_configure()


func _physics_process(delta: float) -> void:
	if player == null:
		return
	if recharges():
		cooldown_left = maxf(cooldown_left - delta * player.modifier(Player.Modifier.COOLDOWN_RATE), 0.0)
	for i in range(_later.size() - 1, -1, -1):
		_later[i][0] -= delta
		if _later[i][0] <= 0.0:
			var what: Callable = _later[i][1]
			_later.remove_at(i)
			what.call()
	if _asked > 0.0:
		_asked = ASK_AGAIN if held else _asked - delta
		if player.is_free():
			try_activate()
	_tick(delta)


## Does it get ready again by itself? Not a power on a key under the Eye of the Storm: the hero's strikes bring it back.
func recharges() -> bool:
	return bough == "" or SkillLibrary.is_dash(skill_id) or not player.rules.has("eye_of_the_storm")


## Brings it so much (s) nearer to being ready again.
func hurry(seconds: float) -> void:
	cooldown_left = maxf(cooldown_left - seconds, 0.0)


func cooldown_duration() -> float:
	return base_cooldown * player.cooldown_multiplier


## Its picture in the HUD.
func picture() -> Texture2D:
	return SkillLibrary.picture(skill_id)


## 1 = just used, 0 = ready.
func cooldown_ratio() -> float:
	return clampf(cooldown_left / cooldown_duration(), 0.0, 1.0)


## How long its effect on the hero still lasts and how long it does in full (s), for the HUD; zero with none on.
func lasting() -> Vector2:
	return Vector2.ZERO


## Its key has been pressed. That's one use of it: a key that stays down doesn't spend it again and again.
func ask() -> void:
	if not try_activate(true):
		_asked = ASK_AGAIN


## Uses it if it's ready. For health, with the Blood Price, he can use a power sooner; asked: its key has just been
## pressed, not held (which would bleed him dry).
func try_activate(asked := false) -> bool:
	var price := 0.0
	if cooldown_left > 0.0:
		price = player.rules.price(cooldown_left) if asked and bough != "" else 0.0
		if price <= 0.0:
			return false
	if (player.is_in_move() or player.is_aloft() or player.is_taken()) and not breaks_off:
		_asked = ASK_AGAIN
		return false
	_asked = 0.0
	if price > 0.0:
		player.bleed(price)
	activate()
	cooldown_left = cooldown_duration()
	if bough != "":
		player.rules.used_power()
	# The plain Dodge isn't a skill and has no cast.
	var cast := SkillLibrary.cast_animation(skill_id) if skill_id != "" else []
	if not cast.is_empty():
		player.animator.play_upper(cast[0], cast[1])
		player.hold_swing(cast[1] * CAST_HOLD)
		if aimed:
			player.face_mouse(cast[1] * CAST_HOLD + Player.AIM_LINGER)
	return true


## How strong it is (damage, buff...): the character's level, the powers of its bough that stand with it, and the
## run's "<Power> Mastery" boon.
func power() -> float:
	var grown := 1.0 + PER_LEVEL * (Profile.char_level - 1)
	return grown * player.rules.strength(bough) * (1.0 + BoonLibrary.total(player, BoonLibrary.power_id(skill_id)))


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


## Subclasses apply the chosen form to their values here.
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
