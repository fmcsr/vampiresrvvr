class_name Player
extends CharacterBody3D
## The player character: movement, mouse aiming, the Sword Swing on left click, the weapon's special move on
## right click, the 4 loadout powers, the roll on Space and the dash on Shift, health, armor, healing
## potions, shield and in-run level. Permanent bonuses (equipment, core tree) and the power loadout (skill tree) are read from
## the profile at the start of a run; what the open rules of both trees change is asked of rules (SkillRules). The body is the hero (models/hero/hero.gltf, built by
## art/blender/hero.py), animated by a CharacterAnimator. It faces the way it goes; a strike or a power aimed with
## the mouse turns it there for as long as it takes (face_mouse()), while the legs go on where they were going.
## Dev mode (temporary): with Settings.dev_mode on, a run gets every power instead of the loadout.

signal health_changed(current: float, maximum: float)
## Emitted when damage actually lands (hits during a dash or absorbed by the shield don't count). Interrupts the extraction channel.
signal damaged(amount: float)
signal shield_changed(amount: float)
signal armor_changed(current: float, maximum: float)
signal potions_changed(count: int)
## Another kind of weapon is in hand, and its special move with it.
signal special_changed
## A strike of his chain starts: its clip and how fast it plays.
signal swung(strike: StringName, speed: float, finisher: bool)
signal xp_changed(current: int, required: int, level: int)
signal leveled_up(level: int)
signal died

## Kinds of temporary multipliers applied by powers (War Cry, Shadow Dash...); SUFFERED is the damage he takes.
enum Modifier { MOVE_SPEED, DAMAGE, ATTACK_SPEED, COOLDOWN_RATE, SUFFERED }

const BODY_RADIUS := 0.45
## The loadout's keys (the camp shows these 4 slots); a run asks action_for() instead.
const ABILITY_ACTIONS: Array[String] = ["ability_1", "ability_2", "ability_3", "ability_4"]
## Sword Swing (left click, held): the hero swings where the mouse points, as often as its attack
## speed allows.
const ATTACK_ACTION := "attack"
## The roll every hero has (Space), and how early (s) a press before it's ready still counts.
const DODGE_ACTION := "dodge"
const DODGE_BUFFER := 0.25
## The dash's key (Shift), once its node is open.
const DASH_ACTION := "dash"
## The worn weapon's special move (right click or Q).
const SPECIAL_ACTION := "special"
## Held, the hero walks to the mouse (the right click, with Settings.mouse_walk on).
const WALK_ACTION := "walk_to_mouse"
## Healing potions, drunk on POTION_ACTION (H): the hero carries MAX_POTIONS (Spare Flask: one more). Drinking one
## takes DRINK_TIME, during which the swing pauses, the hero slows to DRINK_SLOW and can still be
## hit; POTION_HEAL of max health comes back DRINK_HEAL_AT into it.
const POTION_ACTION := "potion"
const MAX_POTIONS := 3
const POTION_HEAL := 0.3
const DRINK_TIME := 0.9
const DRINK_HEAL_AT := 0.6
const DRINK_SLOW := 0.75
const HEAL_COLOR := Color(1.0, 0.25, 0.2)
## Armor: the helmet, chest armor and boots worn (Profile.equipped) take every hit, shared out
## evenly among the pieces still whole, until they break; only then does health go down. The
## armor bar is what's left of all of them.
const ARMOR_COLOR := Color(0.45, 0.7, 1.0)
## Dev mode (temporary): keys of the power slots after the 4th (ability_5 and on), added to the
## InputMap when a run starts in dev mode.
const DEV_KEYS: Array[int] = [KEY_5, KEY_6, KEY_7, KEY_8, KEY_9, KEY_0, KEY_MINUS, KEY_EQUAL, KEY_R, KEY_F, KEY_G, KEY_V, KEY_B]
const ENEMY_COLLISION_BIT := 4
const HIT_FLASH := preload("res://shaders/fx/hit_flash.gdshader")
const HURT_FLASH_TIME := 0.18
## In a crowd one blow follows another: the hero lights up again no sooner than this after the last time (s),
## or it would be a red shape all through a fight.
const HURT_FLASH_GAP := 0.5
const HURT_LIGHT := Color(1.0, 0.16, 0.08, 0.36)
const HURT_COLOR := Color(1.0, 0.25, 0.2)
const BURN_COLOR := Color(1.0, 0.5, 0.15)
## Quiet damage (lava) grunts at most this often (s).
const QUIET_HURT_SOUND_GAP := 0.7
## A held attack goes through a chain of three strikes: two quick ones and a finisher that's wider,
## reaches farther, pushes harder and staggers what it hits. What each takes of the attack interval and
## deals of the attack damage; letting go for CHAIN_PAUSE (s) starts the chain over.
const CHAIN_TIME: Array[float] = [0.84, 0.84, 1.22]
const CHAIN_DAMAGE: Array[float] = [0.9, 0.9, 1.5]
const CHAIN_PAUSE := 0.4
## A slow weapon's strikes play slower, down to so much of their own speed; it waits after them for the rest.
const SLOWEST_STRIKE := 0.7
## A click made while he can't strike yet still counts for this long (s): the strike follows as soon as he can.
const SWING_BUFFER := 0.45
const FINISHER_ARC := 1.9
const FINISHER_REACH := 1.15
const FINISHER_KNOCKBACK := 2.5
## A thrusting finisher runs through everyone this near (m) to its line, out to its reach.
const THRUST_LANE := 0.85
## Standing or going its way, the hero lunges into a strike when the nearest enemy ahead is farther than this (m):
## so many times as far as the strike's own step.
const STEP_FROM := 1.6
const LUNGE := 2.2
## How fast he walks with his weapon held up to the sky (share of his speed).
const ALOFT_SLOW := 0.8
## A hit taking at least this share of max health makes the hero flinch.
const FLINCH_DAMAGE_RATIO := 0.08
## How quickly the model turns the way it goes, to the mouse to strike there, and into what he gives his whole body to
## (higher is snappier).
const TURN_SHARPNESS := 17.0
const STRIKE_TURN_SHARPNESS := 38.0
const MOVE_TURN_SHARPNESS := 70.0
## After a strike or a cast he keeps facing the mouse this much longer (s), in case another follows.
const AIM_LINGER := 0.2
## The mouse this close to the hero (m) doesn't turn it: it would spin about.
const AIM_DEAD_ZONE := 0.6
const LEVEL_UP_COLOR := Color(0.75, 0.6, 1.0)
## Hit sparks are shown on at most this many enemies per swing.
const MAX_SWING_SPARKS := 3
## How quickly the hero comes to a stand for what he gives his whole body to, and how quickly it takes him along (m/s²).
const PLANT_BRAKE := 70.0
const DRIVE_PUSH := 240.0
## A dash or a roll that would run into something more or less head-on (this far into it, 1 being square on)
## slows down and stops in front of it, so quickly (m/s²); one that only grazes it goes on along it.
const HEAD_ON := 0.5
const DASH_BRAKE := 420.0
## Falling this far (m) or farther, he lands with some dust. Nobody more than so high (m) over or under him is in the
## weapon's reach.
const LANDING := 0.7
const BLADE_HEIGHT := 1.6

@export_group("Base Stats")
@export var base_max_health := 100.0
@export var base_move_speed := 7.0
@export var base_pickup_radius := 3.0

@export_group("Sword Swing")
@export var base_attack_interval := WeaponLibrary.INTERVAL
@export var attack_damage := WeaponLibrary.DAMAGE
## How far a swing reaches (m).
@export var attack_reach := WeaponLibrary.REACH
## Swing arc; 90 degrees = a quarter ring.
@export var attack_arc_degrees := WeaponLibrary.ARC
@export var attack_knockback := 4.0

var max_health := 0.0
var health := 0.0
## Dev mode (temporary): the hero still takes damage, but its health stops at 1, so it never dies.
var immortal := false
var shield := 0.0
## How long (s) the shield still holds if nothing breaks it.
var shield_time_left := 0.0
## What's left of the armor worn, and what it holds whole.
var armor := 0.0
var max_armor := 0.0
## Level-ups whose boon hasn't been picked yet (picked from the inventory, Tab).
var pending_boons := 0
var potions := 0
## Extra damage taken by frozen enemies, as a ratio (Frost Nova's Shatter).
var frozen_damage_bonus := 0.0
var move_speed := 0.0
var pickup_radius := 0.0
var attack_interval := 0.0
var health_regen := 0.0
var cooldown_multiplier := 1.0
## Permanent damage reduction (0..1) and power area multiplier; both come from equipment and the core tree.
var damage_reduction := 0.0
var area_multiplier := 1.0
var level := 1
var xp := 0
## Total XP collected this run; counts toward the character level if you escape.
var run_xp := 0
## Mouse position projected onto the ground (y = 0).
var aim_point := Vector3.ZERO
## Off, the mouse is left alone and whoever drives the hero sets aim_point (a test; later a gamepad).
var aims_with_mouse := true
## Powers in key order (slot i fires on action_for(i)); an empty slot is null.
## Dev mode (temporary): every power, so more than 4 slots.
var abilities: Array[Ability] = []
## The roll on Space every hero has.
var dodge: Dodge
## The dash on Shift once its node is open (it needs no slot); null until then.
var dash: Ability
## The special move of the weapon in hand.
var special: SpecialMove
## What he gives his whole body to, or last did: the special move, or Soul Chain (null before the first).
var body_move: BodyMove
var animator: CharacterAnimator
## What the open rules of the skill tree and the roots of the core tree change.
var rules: SkillRules

var _boon_ranks: Dictionary[String, int] = {}
var _modifiers: Array[Dictionary] = [{}, {}, {}, {}, {}]
var _attack_timer := 0.0
## The swing goes on while a left click the interface didn't take is held, and so does the special move's button.
## A click that came too early for a strike waits so much longer (s).
var _swing_held := false
var _swing_asked := 0.0
var _special_held := false
## A Space press waiting (s) for the roll to be ready.
var _dodge_buffer := 0.0
var _move_direction := Vector3.ZERO
## How much longer (s) he faces the mouse instead of the way he goes.
var _aiming := 0.0
var _dash_velocity := Vector3.ZERO
var _dash_time_left := 0.0
var _dash_duration := 0.0
## A roll's speed falls off over its course; a dash's stays even.
var _dash_eases := false
## How far (m) it still may go before what's in its way.
var _dash_room := INF
## Which way the body faces while it dashes or rolls (zero: no turn).
var _dash_facing := Vector3.ZERO
## The body's collision layer, taken away while it dashes.
var _body_layer := 2
## Where his feet are over the ups and downs of the ground, and how high (m) over that a leap has taken him.
var _footing := Footing.new()
var _air := 0.0
## His model stands somewhere of its own (place_model()).
var _is_placed := false
## The way of the dash under way: where from, how high (m) he is every so many metres of it (empty: over level ground).
var _flight_from := Vector3.ZERO
var _flight := PackedFloat32Array()
var _flight_step := 1.0
var _drink_left := 0.0
var _drink_healed := false
var _hurt_flash_time := 0.0
var _hurt_flash_at := -HURT_FLASH_GAP
## Time (s, run clock) when quiet damage last grunted.
var _quiet_sound_at := -INF
var _is_dead := false
## Nothing can hurt him for so much longer (s).
var _untouched_left := 0.0
## He holds his weapon up to the sky for so much longer (s).
var _aloft_left := 0.0
## An epic power has all of him for so much longer (s).
var _taken_left := 0.0
## What the runes in his armor add to it has taken so much; it's whole again in the next run.
var _rune_armor_worn := 0.0
## The last bow Piercing Arrow called (it frees itself).
var _bow: HeroBow
## Permanent bonuses read from the profile at the start of the run: {stat: value}.
var _meta: Dictionary = {}
## Which strike of the chain comes next (0 to 2), and how long (s) the chain can still go on.
var _chain := 0
var _chain_left := 0.0
## The strike under way (StrikeMoves.ALL): its blade lands in _blow_in s (below 0: none is), toward
## _blow_direction.
var _blow: Dictionary = StrikeMoves.ALL[&"Sword_1"]
var _blow_in := -1.0
var _blow_direction := Vector3.FORWARD
var _blow_finisher := false
## The step into a strike.
var _step_velocity := Vector3.ZERO
var _step_left := 0.0
## The worn weapon's family, which picks the strikes, and how its kind handles (WeaponLibrary.KINDS); a
## sword's with none.
var _weapon := "Sword"
var _handling: Dictionary = WeaponLibrary.KINDS["Sword"]
## What his left hand holds (the second of two daggers).
var _left_hand: Node3D
## The model's meshes, for the red light of a wound.
var _meshes: Array[MeshInstance3D] = []
## War Cry has set the weapon in hand alight: its strikes leave fire behind.
var weapon_burns := false
## What is drawn over the weapon in hand when no hit flashes: the last of these (cover_weapon()).
var _weapon_covers: Array[Material] = []
## The hero model (HeroLook) under _model.
var _body: Node3D

static var _hurt_material: ShaderMaterial

@onready var _model: Node3D = $Model
@onready var _torch: OmniLight3D = $Torch


func _ready() -> void:
	if _hurt_material == null:
		# Static, made once: freeing it with every run makes the renderer print harmless errors.
		_hurt_material = ShaderMaterial.new()
		_hurt_material.shader = HIT_FLASH
		_hurt_material.set_shader_parameter("color", HURT_LIGHT)
	_build_model()
	rules = SkillRules.new()
	rules.setup(self)
	add_child(rules)
	potions = max_potions()
	_meta = Profile.bonuses()
	_recalculate_stats()
	health = max_health
	_sum_armor()
	aim_point = global_position + Vector3.FORWARD
	# Dev mode (temporary)
	immortal = Settings.dev_mode
	_build_abilities()


func _physics_process(delta: float) -> void:
	# The torch is never quite still: a light draws its shadows anew only when it moves or something it lights does,
	# and it leaves the characters to lights of their own. Their shadows would lie frozen around a hero who stands.
	_torch.position.y += 0.002 if Engine.get_physics_frames() % 2 == 0 else -0.002
	if _is_dead:
		return
	_update_aim()
	_tick_timers(delta)
	_move()
	_update_facing(delta)
	_update_locomotion()
	_update_swing(delta)
	if _special_held:
		special.try_activate()
		_special_held = Input.is_action_pressed(SPECIAL_ACTION)
	for i in abilities.size():
		if abilities[i]:
			abilities[i].held = Input.is_action_pressed(action_for(i))
			if Input.is_action_just_pressed(action_for(i)):
				abilities[i].ask()
	_update_dodge(delta)
	if dash and Input.is_action_pressed(DASH_ACTION) and _can_dash():
		dash.try_activate()
	if Input.is_action_just_pressed(POTION_ACTION):
		drink_potion()
	_tick_drink(delta)
	if health_regen > 0.0:
		heal(health_regen * delta)


## A left click the interface didn't take starts the swing, a right one the special move; they go on while the button
## is held.
func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed(ATTACK_ACTION):
		_swing_held = true
		_swing_asked = SWING_BUFFER
	elif event.is_action_pressed(SPECIAL_ACTION):
		_special_held = true


## Input action of a power slot: ability_1 to ability_4 (dev mode adds ability_5 and on).
static func action_for(slot: int) -> String:
	return "ability_%d" % (slot + 1)


## Horizontal direction from the character to the mouse (the way it faces, with the mouse right on it).
func aim_direction() -> Vector3:
	var offset := aim_point - global_position
	offset.y = 0.0
	if offset.length_squared() < AIM_DEAD_ZONE * AIM_DEAD_ZONE:
		return facing_direction()
	return offset.normalized()


## Turns him to the mouse and keeps him facing it for at least this long (s): a strike, a cast, an arrow on the string.
func face_mouse(seconds: float) -> void:
	_aiming = maxf(_aiming, seconds)


func is_facing_mouse() -> bool:
	return _aiming > 0.0


## The way the body faces.
func facing_direction() -> Vector3:
	return Vector3.FORWARD.rotated(Vector3.UP, _model.rotation.y)


## Direction of the latest movement input; zero when standing still.
func move_direction() -> Vector3:
	return _move_direction


func facing_yaw() -> float:
	return _model.rotation.y


## Permanent bonus from equipment and the core tree (0 if none).
func meta_value(stat: String) -> float:
	return _meta.get(stat, 0.0)


func damage_multiplier() -> float:
	var base := 1.0 + BoonLibrary.total(self, "might") + meta_value("damage_pct")
	return base * modifier(Modifier.DAMAGE)


## Sets a temporary multiplier under a source name; setting it again from the same source overwrites it.
func set_modifier(kind: Modifier, source: String, multiplier: float) -> void:
	_modifiers[kind][source] = multiplier


func clear_modifier(kind: Modifier, source: String) -> void:
	_modifiers[kind].erase(source)


## Product of all temporary multipliers of that kind (1 if none).
func modifier(kind: Modifier) -> float:
	var total := 1.0
	for value: float in _modifiers[kind].values():
		total *= value
	return total


## The hero gives his whole body to move's clip, until it lets him go or something breaks it off (break_move()).
func give_body(move: BodyMove) -> void:
	_cancel_strike()
	body_move = move
	animator.play_full(move.clip)


func is_in_move() -> bool:
	return is_instance_valid(body_move) and body_move.is_on()


func break_move() -> void:
	if is_in_move():
		body_move.cut()


## Chain Storm: both daggers on chains out to reach (m), for as long as its clip plays.
func chain_daggers(reach: float) -> Array[DaggerChain]:
	return [DaggerChain.hold(_body, animator, false, reach), DaggerChain.hold(_body, animator, true, reach)]


## The light the weapon in hand leaves along one cut of the clip under way (SwordSwingFx.trail()).
func trail_cut(clip: StringName, cut: Dictionary, look: Dictionary, reach: float, half_angle: float, middle := 0.0) -> void:
	SwordSwingFx.trail(_body, animator, clip, cut, look, reach, half_angle, middle)


## Verdict: turns the sword over in his hand, by this share of the way (0..1).
func turn_weapon(over: float) -> void:
	HeroLook.set_hold(weapons()[0], over)


## Where the point of the weapon in his right hand is.
func weapon_tip() -> Vector3:
	var held := weapons()[0]
	return held.global_transform * (Vector3.UP * held.mesh.get_aabb().end.y)


## quiet: damage that keeps ticking (lava) leaves out the hit's sparks, shake and flinch, sends up
## embers instead and grunts only now and then. A shield takes the hit first, then the armor worn,
## then health. from: who struck him, if anyone did.
func take_damage(amount: float, quiet := false, from: Enemy = null) -> void:
	if _is_dead or is_dashing() or _untouched_left > 0.0 or Game.still:
		return
	if is_aloft():
		if not quiet:
			Fx.burst(&"sparks", global_position + Vector3.UP * 1.2, BURN_COLOR, 0.4)
		return
	amount = rules.suffered(amount * (1.0 - damage_reduction), from)
	if amount <= 0.0:
		return
	if shield > 0.0:
		var absorbed := minf(shield, amount)
		shield -= absorbed
		amount -= absorbed
		shield_changed.emit(shield)
		if shield <= 0.0:
			_end_shield()
		if amount <= 0.0:
			return
	if armor > 0.0:
		var blocked := _wear_down_armor(amount)
		amount -= blocked
		if amount <= 0.0:
			# The armor took all of it: a hit all the same (it stops an exit channel), but no wound.
			damaged.emit(blocked)
			if not quiet:
				Fx.burst(&"sparks", global_position + Vector3.UP, ARMOR_COLOR, 0.5)
				Audio.play("hit", 1.3, -4.0)
			return
	health = maxf(health - amount, 1.0 if immortal else 0.0)
	if health <= 0.0 and rules.rises_again():
		_rise_again()
		return
	health_changed.emit(health, max_health)
	damaged.emit(amount)
	rules.wounded()
	if Game.run_time - _hurt_flash_at >= HURT_FLASH_GAP:
		_hurt_flash_at = Game.run_time
		_hurt_flash_time = HURT_FLASH_TIME
		_set_hurt_overlay(true)
	if not quiet:
		Fx.burst(&"sparks", global_position + Vector3.UP, HURT_COLOR, 0.5)
		Audio.play("player_hurt")
		Game.shake(0.2)
	else:
		Fx.burst(&"embers", global_position + Vector3.UP * 0.4, BURN_COLOR, 0.5)
		if Game.run_time - _quiet_sound_at >= QUIET_HURT_SOUND_GAP:
			_quiet_sound_at = Game.run_time
			Audio.play("player_hurt")
	if health <= 0.0:
		_is_dead = true
		Fx.burst(&"gore", global_position + Vector3.UP, HURT_COLOR)
		Audio.play("player_death")
		# The fall keeps playing under the result screen, which pauses the game.
		break_move()
		animator.process_mode = Node.PROCESS_MODE_ALWAYS
		animator.hold(&"Death")
		died.emit()
	elif not quiet and amount >= FLINCH_DAMAGE_RATIO * max_health and not animator.is_upper_busy():
		animator.play_upper(&"Hit", 0.35)


## Second Dawn: death lets him go. He stands up with half his health in a burst of light that throws everyone back.
func _rise_again() -> void:
	health = max_health * CoreTree.value("second_dawn")
	health_changed.emit(health, max_health)
	stay_untouched(3.0)
	for enemy in Game.enemies_in_radius(global_position, 8.0):
		enemy.knock_down(2.0, global_position)
	RuleFx.dawn(self)
	Audio.play("level_up", 0.7)
	Game.announce(CoreTree.title("second_dawn"))
	Game.shake(0.6)


## Nothing hurts him for seconds.
func stay_untouched(seconds: float, shrouded := true) -> void:
	_untouched_left = maxf(_untouched_left, seconds)
	if shrouded:
		ShadowDashFx.shroud(self, seconds)


## He holds his weapon up to the sky for seconds: nothing hurts him, and he walks. His strikes, his other powers and his
## potions wait until it's down again; he can still roll and dash, and it goes up again after that.
func raise_weapon(seconds: float) -> void:
	_cancel_strike()
	_aloft_left = seconds
	set_modifier(Modifier.MOVE_SPEED, "aloft", ALOFT_SLOW)
	animator.raise_weapon()


func is_aloft() -> bool:
	return _aloft_left > 0.0


## An epic power has all of him for seconds: no strike, no other power, no roll and no dash starts meanwhile.
func take_over(seconds: float) -> void:
	_taken_left = maxf(_taken_left, seconds)


func is_taken() -> bool:
	return _taken_left > 0.0


## He gives health for something (the Blood Price); it never kills him.
func bleed(amount: float) -> void:
	health = maxf(health - amount, 1.0)
	health_changed.emit(health, max_health)
	RuleFx.paid(self)


## The gear worn changed (during a run, from the inventory): bonuses, armor and the hero's look follow
## it.
func refresh_equipment() -> void:
	_meta = Profile.bonuses()
	rules.gather()
	_recalculate_stats()
	_sum_armor()
	if _body:
		HeroLook.dress(_body)


## Armor pieces worn.
func armor_pieces() -> Array[Item]:
	var pieces: Array[Item] = []
	for slot in Item.ARMOR_SLOTS:
		var item: Item = Profile.equipped.get(slot)
		if item:
			pieces.append(item)
	return pieces


func _sum_armor() -> void:
	armor = 0.0
	max_armor = 0.0
	for piece in armor_pieces():
		armor += piece.durability
		max_armor += piece.max_durability
	max_armor += meta_value("armor_points")
	armor += _rune_armor()
	armor_changed.emit(armor, max_armor)


## What's left of the armor his runes give.
func _rune_armor() -> float:
	return maxf(meta_value("armor_points") - _rune_armor_worn, 0.0)


## A hit of amount: what the runes give takes it first, then it's shared out evenly among the armor pieces still whole;
## one that runs out breaks and the rest takes its share. Returns how much the armor took.
func _wear_down_armor(amount: float) -> float:
	# (Tempered Plate: the armor loses less than it holds off.)
	var wear := 1.0 - Profile.root_value("tempered_plate")
	var left := amount * wear
	var by_runes := minf(_rune_armor(), left)
	_rune_armor_worn += by_runes
	left -= by_runes
	var broken: Array[Item] = []
	while left > 0.001:
		var whole := armor_pieces().filter(func(piece: Item) -> bool: return piece.durability > 0.0)
		if whole.is_empty():
			break
		var share := left / whole.size()
		for piece: Item in whole:
			var taken := minf(share, piece.durability)
			piece.durability -= taken
			left -= taken
			if piece.durability <= 0.0:
				piece.durability = 0.0
				broken.append(piece)
	if not broken.is_empty():
		_break_armor(broken)
	_sum_armor()
	return amount - left / wear


## Starts drinking a potion; false if none is left, one is going down already or health is full.
func drink_potion() -> bool:
	if _is_dead or potions <= 0 or _drink_left > 0.0 or health >= max_health or is_aloft():
		return false
	potions -= 1
	potions_changed.emit(potions)
	_drink_left = DRINK_TIME
	_drink_healed = false
	hold_swing(DRINK_TIME)
	set_modifier(Modifier.MOVE_SPEED, "drink", DRINK_SLOW)
	animator.play_upper(&"Drink", DRINK_TIME)
	Audio.play("item", 0.7, -4.0)
	return true


static func max_potions() -> int:
	return MAX_POTIONS + roundi(Profile.root_value("third_flask"))


## A potion found; false if the hero can't carry another.
func add_potion() -> bool:
	if potions >= max_potions():
		return false
	potions += 1
	potions_changed.emit(potions)
	return true


func is_drinking() -> bool:
	return _drink_left > 0.0


func heal(amount: float) -> void:
	if _is_dead:
		return
	var before := health
	health = minf(health + amount, max_health)
	if health != before:
		health_changed.emit(health, max_health)


## A shield that takes amount of damage before he does, for duration s; it replaces the one he has.
func add_shield(amount: float, duration: float) -> void:
	shield = amount
	shield_time_left = duration
	shield_changed.emit(shield)


func add_xp(amount: int) -> void:
	xp += amount
	run_xp += amount
	while xp >= xp_required():
		xp -= xp_required()
		level += 1
		Fx.burst(&"ring", global_position + Vector3.UP * 0.5, LEVEL_UP_COLOR)
		Fx.burst(&"glints", global_position + Vector3.UP, LEVEL_UP_COLOR)
		Audio.play("level_up")
		pending_boons += 1
		leveled_up.emit(level)
	xp_changed.emit(xp, xp_required(), level)


## XP required for the next in-run level.
func xp_required() -> int:
	return 5 + (level - 1) * 6


func rank(boon_id: String) -> int:
	return _boon_ranks.get(boon_id, 0)


func add_boon(boon_id: String) -> void:
	if boon_id == BoonLibrary.HEAL_ID:
		heal(BoonLibrary.value(boon_id))
		return
	_boon_ranks[boon_id] = rank(boon_id) + 1
	_recalculate_stats()
	if boon_id == "vitality":
		heal(BoonLibrary.value(boon_id))


## Called by the roll, the dash, Earthquake Leap and Skyfall: moves at the given velocity for a
## short time, passing through enemies and taking no damage meanwhile. It takes him over a gap and up onto a terrace one
## level high. eases: the speed falls off over the way (a roll), covering the same distance. facing: which way the body
## faces meanwhile (zero: the way it goes). leaps: he's high in the air, and comes down wherever it ends.
func start_dash(dash_velocity: Vector3, duration: float, eases := false, facing := Vector3.ZERO, leaps := false) -> void:
	_dash_velocity = dash_velocity
	_dash_time_left = duration
	_dash_duration = duration
	_dash_eases = eases
	var flight := Vector3(dash_velocity.x, 0.0, dash_velocity.z)
	if facing == Vector3.ZERO and flight.length_squared() > 0.01:
		facing = flight
	_dash_facing = Vector3(facing.x, 0.0, facing.z).normalized()
	_dash_room = _room_for(flight * duration)
	_plan_flight(flight * duration, leaps)
	collision_mask &= ~GroundField.LEDGE_LAYER
	_cancel_strike()
	break_move()
	pass_through(true)


## How high he'll be along the way of a dash.
func _plan_flight(way: Vector3, leaps: bool) -> void:
	_flight_from = global_position
	_flight.clear()
	if Game.map == null or way.length_squared() < 0.01:
		return
	var to := global_position + way
	if leaps:
		_flight = [global_position.y + _footing.lift, Game.ground_height(to)]
	else:
		var course := Game.map.ground.flight(global_position, to)
		_dash_room = minf(_dash_room, course["room"])
		_flight = course["heights"]
	_flight_step = way.length() / maxi(_flight.size() - 1, 1)


## How high (m, in the world) the flight of the dash under way has him now.
func _flight_height() -> float:
	var gone := Vector2(global_position.x - _flight_from.x, global_position.z - _flight_from.z).length() / _flight_step
	var last := _flight.size() - 1
	var at := mini(int(gone), last - 1)
	return lerpf(_flight[at], _flight[at + 1], minf(gone - at, 1.0))


## How far (m) the hero can go along flight before he'd run into a wall or a piece of the map; INF where
## nothing stops him, or only brushes him.
func _room_for(flight: Vector3) -> float:
	if flight.length_squared() < 0.01:
		return INF
	var body := $CollisionShape3D as CollisionShape3D
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = body.shape
	query.transform = body.global_transform
	query.motion = flight
	# (The sides of terraces don't stop him: the flight goes over them, or ends short of them by itself.)
	query.collision_mask = collision_mask & ~(ENEMY_COLLISION_BIT | GroundField.LEDGE_LAYER)
	query.exclude = [get_rid()]
	var space := get_world_3d().direct_space_state
	var shares := space.cast_motion(query)
	if shares[0] >= 1.0:
		return INF
	query.transform.origin += flight * shares[1]
	query.motion = Vector3.ZERO
	var touch := space.get_rest_info(query)
	if touch.is_empty():
		return INF
	var normal: Vector3 = touch["normal"]
	normal.y = 0.0
	return flight.length() * shares[0] if -normal.normalized().dot(flight.normalized()) > HEAD_ON else INF


func is_dashing() -> bool:
	return _dash_time_left > 0.0


## The hero slips through enemies, and they through him, without a shove; or no longer.
func pass_through(on: bool) -> void:
	if on:
		collision_mask &= ~ENEMY_COLLISION_BIT
		if collision_layer != 0:
			_body_layer = collision_layer
		collision_layer = 0
	else:
		collision_mask |= ENEMY_COLLISION_BIT
		collision_layer = _body_layer


## Skyfall: lifts the model this high (m) above the collision body, which stays on the ground.
## In the air the hero faces the way it flies.
func set_model_height(height: float) -> void:
	_air = maxf(height, 0.0)
	_model.position.y = _footing.lift + _air


func model_height() -> float:
	return _model.position.y


## Living Lightning: his model stands at `at` and faces way at once, while his body and the camera stay where they are.
func place_model(at: Vector3, way: Vector3) -> void:
	_model.global_position = at
	_is_placed = true
	_dash_facing = way
	_model.rotation.y = _yaw_towards(way)
	_model.reset_physics_interpolation()


## His model is where his body is again.
func return_model() -> void:
	_model.position = Vector3.ZERO
	_is_placed = false
	_model.reset_physics_interpolation()


## Not to be seen for a while (lightning, up in the sky), or back again.
func show_model(shown: bool) -> void:
	_model.visible = shown


## Holds the Sword Swing for at least this long (a roll, a potion, Skyfall's crouch and leap).
func hold_swing(seconds: float) -> void:
	_attack_timer = maxf(_attack_timer, seconds)


## True while the model is lifted off the ground (Skyfall's leap).
func is_airborne() -> bool:
	return _air > 0.0


## He stands at `at` from now on, wherever he was.
func put_at(at: Vector3) -> void:
	global_position = at
	_footing.plant(self)
	reset_physics_interpolation()


## Piercing Arrow: the bow in the hero's hand for one shot.
func hold_bow() -> HeroBow:
	_bow = HeroBow.hold(_body, animator)
	return _bow


## The hero has his feet on the ground and his hands free: no roll, no leap, no arrow on the string, no weapon held up to
## the sky and nothing under way that takes his whole body.
func is_free() -> bool:
	return not is_taken() and not is_dashing() and not is_airborne() and not is_in_move() and not is_aloft() and not (is_instance_valid(_bow) and _bow.is_drawn())


## The roll: a tumble ahead, the way the body faces (see start_dash()), or back.
func play_dodge(seconds: float, backward := false) -> void:
	animator.play_full(&"Roll_Back" if backward else &"Roll", seconds)


## True when a roll or a dash can start: not while another is under way, the hero is in the air or an epic power has him.
func _can_dash() -> bool:
	return not is_taken() and not is_dashing() and not is_airborne()


## The hero model: turned to face -Z like the rest of the game and scaled to the collision capsule.
func _build_model() -> void:
	var model := HeroLook.create()
	model.rotation.y = PI
	_model.add_child(model)
	_body = model
	ModelTools.light_as_character(model, ModelTools.CHARACTER_LAYERS | ModelTools.HERO_LAYER)
	# Every mesh, shown or not: gear put on later takes the hurt overlay too.
	for mesh in model.find_children("*", "MeshInstance3D", true, false):
		_meshes.append(mesh)
	animator = CharacterAnimator.new()
	model.add_child(animator)
	animator.setup(HeroLook.SCALE)
	_left_hand = weapons()[1].get_parent()


## Faces the way it goes, or the mouse while it strikes or casts there (the legs then step sideways or back). A roll or a
## dash and what he gives his whole body to have a way of their own. Standing, he keeps facing where he did.
func _update_facing(delta: float) -> void:
	_aiming = maxf(_aiming - delta, 0.0)
	var target := _dash_facing if is_dashing() else body_move.facing if is_in_move() else aim_direction() if is_facing_mouse() \
			else _move_direction
	if target == Vector3.ZERO:
		return
	var sharpness := MOVE_TURN_SHARPNESS if is_in_move() else STRIKE_TURN_SHARPNESS if is_facing_mouse() else TURN_SHARPNESS
	_model.rotation.y += angle_difference(_model.rotation.y, _yaw_towards(target)) * (1.0 - exp(-sharpness * delta))


## Feeds the animator the movement relative to where the hero faces.
func _update_locomotion() -> void:
	var flat := Vector3(velocity.x, 0.0, velocity.z)
	if not is_facing_mouse() and _move_direction != Vector3.ZERO:
		# He runs ahead into a turn: no step sideways or back on the way round.
		animator.set_locomotion(Vector2(0.0, flat.length() / maxf(move_speed, 0.1)), flat.length())
		_left_hand.visible = not animator.uses_left_hand()
		return
	var forward := -_model.global_basis.z
	var right := _model.global_basis.x
	var direction := Vector2(flat.dot(right), flat.dot(forward)) / maxf(move_speed, 0.1)
	animator.set_locomotion(direction, flat.length())
	_left_hand.visible = not animator.uses_left_hand()


func _set_hurt_overlay(enabled: bool) -> void:
	for mesh in _meshes:
		mesh.material_overlay = _hurt_material if enabled else null
	if not enabled:
		_show_weapon_cover()


## Draws material over the weapon in hand (War Cry's embers, the Blood Bond's red) until bare_weapon() takes it off.
func cover_weapon(material: Material) -> void:
	_weapon_covers.append(material)
	_show_weapon_cover()


func bare_weapon(material: Material) -> void:
	_weapon_covers.erase(material)
	_show_weapon_cover()


func _show_weapon_cover() -> void:
	for mesh in weapons():
		if mesh.material_overlay != _hurt_material:
			mesh.material_overlay = _weapon_covers.back() if not _weapon_covers.is_empty() else null


## Draws all of him, his weapon too, in material (a shadow, lightning) instead of what he wears; null gives him his own
## look back.
func turn_into(material: Material) -> void:
	for mesh in _meshes:
		mesh.material_override = material
	for mesh in weapons():
		mesh.material_override = material


## The meshes of what's in his hands.
func weapons() -> Array[MeshInstance3D]:
	return HeroLook.weapons(_body)


## The hero's bones, for what an effect hangs on him.
func skeleton() -> Skeleton3D:
	return _body.find_children("*", "Skeleton3D", true, false)[0] as Skeleton3D


## Builds the power nodes from the profile's loadout, and the weapon's special move.
func _build_abilities() -> void:
	_build_special()
	# Dev mode (temporary): every power instead of the loadout.
	if Settings.dev_mode:
		_build_dev_abilities()
		return
	for i in ABILITY_ACTIONS.size():
		var skill_id: String = Profile.loadout[i] if i < Profile.loadout.size() else ""
		var ability: Ability = null
		if skill_id != "":
			ability = _make_ability(skill_id)
		abilities.append(ability)
	_build_dash(Profile.is_open(SkillLibrary.DASH_SKILL))


func _make_ability(skill_id: String) -> Ability:
	var ability := SkillLibrary.create_ability(skill_id)
	$Abilities.add_child(ability)
	ability.setup(self, skill_id, Profile.form_of(skill_id))
	return ability


## Dev mode (temporary): every power, bough by bough, on keys 1–9, 0, minus and equals and the epic ones on R, F, G, V and
## B, in the form the profile chose for it (if any). The profile isn't changed.
func _build_dev_abilities() -> void:
	var ids := SkillLibrary.slotted_ids()
	ids.resize(mini(ids.size(), ABILITY_ACTIONS.size() + DEV_KEYS.size()))
	for slot in ids.size():
		var action := action_for(slot)
		if not InputMap.has_action(action):
			InputMap.add_action(action)
			var key := InputEventKey.new()
			key.physical_keycode = DEV_KEYS[slot - ABILITY_ACTIONS.size()] as Key
			InputMap.action_add_event(action, key)
		abilities.append(_make_ability(ids[slot]))
	_build_dash(true)


## The special move of the weapon in hand; changing weapons doesn't cool it down any sooner.
func _build_special() -> void:
	var cooling := 0.0
	if special:
		special.cut()
		cooling = special.cooldown_left
		special.queue_free()
	special = SpecialLibrary.create(_weapon)
	$Abilities.add_child(special)
	special.take_up(self, _weapon)
	special.cooldown_left = minf(cooling, special.cooldown_duration())
	special_changed.emit()


## The roll on Space, and the dash on Shift if he has it.
func _build_dash(dashes: bool) -> void:
	dodge = Dodge.new()
	$Abilities.add_child(dodge)
	dodge.player = self
	if dashes:
		dash = _make_ability(SkillLibrary.DASH_SKILL)


func _update_aim() -> void:
	if not aims_with_mouse:
		return
	var camera := get_viewport().get_camera_3d()
	if camera == null:
		return
	var mouse := Game.camera_rig.aim_spot() if Game.camera_rig else get_viewport().get_mouse_position()
	var from := camera.project_ray_origin(mouse)
	var way := camera.project_ray_normal(mouse)
	if Game.map:
		aim_point = Game.map.ground.meet(from, way, global_position.y)
		if Game.camera_rig:
			aim_point = Game.camera_rig.aim_at(aim_point)
		return
	var hit: Variant = Plane(Vector3.UP, 0.0).intersects_ray(from, way)
	if hit != null:
		aim_point = hit


func _tick_timers(delta: float) -> void:
	if _dash_time_left > 0.0:
		_dash_time_left -= delta
		if _dash_time_left <= 0.0:
			pass_through(false)
			collision_mask |= GroundField.LEDGE_LAYER
	_untouched_left = maxf(_untouched_left - delta, 0.0)
	_taken_left = maxf(_taken_left - delta, 0.0)
	if _aloft_left > 0.0:
		_aloft_left -= delta
		if _aloft_left <= 0.0:
			clear_modifier(Modifier.MOVE_SPEED, "aloft")
			animator.lower_weapon()
	if shield_time_left > 0.0:
		shield_time_left -= delta
		if shield_time_left <= 0.0 and shield > 0.0:
			_end_shield()
	if _hurt_flash_time > 0.0:
		_hurt_flash_time -= delta
		_hurt_material.set_shader_parameter("strength", clampf(_hurt_flash_time / HURT_FLASH_TIME, 0.0, 1.0))
		if _hurt_flash_time <= 0.0:
			_set_hurt_overlay(false)


## The potion going down: it heals DRINK_HEAL_AT in, and the hero speeds up again when it's done.
func _tick_drink(delta: float) -> void:
	if _drink_left <= 0.0:
		return
	_drink_left -= delta
	if not _drink_healed and _drink_left <= DRINK_TIME - DRINK_HEAL_AT:
		_drink_healed = true
		var amount := minf(max_health * POTION_HEAL * (1.0 + Profile.root_value("strong_brew")), max_health - health)
		heal(amount)
		Fx.floating_text(global_position + Vector3.UP * 2.2, "+%d" % roundi(amount), PickupManager.HEAL_TEXT_COLOR)
		PowerFx.node().spray(&"motes", global_position + Vector3.UP * 0.9, 12, Vector2(0.4, 1.4), Vector2(1.5, 3.5), 0.12, 0.12,
				Vector2(0.5, 0.8), HEAL_COLOR)
		Audio.play("boon", 0.75)
	if _drink_left <= 0.0:
		clear_modifier(Modifier.MOVE_SPEED, "drink")


## Armor used up by one hit: it falls apart in a clatter (repaired in the camp, or replaced), told
## in one line however many pieces broke.
func _break_armor(pieces: Array[Item]) -> void:
	var names: Array[String] = []
	for piece in pieces:
		names.append(piece.title)
	var listed := names[0] if names.size() == 1 else "%s and %s" % [", ".join(names.slice(0, -1)), names[-1]]
	Fx.floating_text(global_position + Vector3.UP * 2.4, "%s broke" % listed, ARMOR_COLOR)
	PowerFx.node().debris(global_position + Vector3.UP, 8, Vector2(0.05, 0.12), Vector2(1.5, 3.5), Vector2(2.0, 4.0),
			Color(0.2, 0.2, 0.22), 1.0)
	Audio.play("gate_break", 1.6, -6.0)


func _end_shield() -> void:
	shield = 0.0
	shield_time_left = 0.0
	shield_changed.emit(shield)


func _move() -> void:
	if is_dashing():
		velocity = _dash_velocity * _dash_speed_share()
		if _dash_room < INF:
			_brake_dash()
	else:
		var input := Input.get_vector("move_left", "move_right", "move_up", "move_down")
		_move_direction = _camera_relative(input) if input != Vector2.ZERO else _way_to_mouse()
		if is_in_move():
			var drift := body_move.drift()
			velocity = velocity.move_toward(drift, (PLANT_BRAKE if drift == Vector3.ZERO else DRIVE_PUSH) * get_physics_process_delta_time())
		else:
			velocity = _move_direction * move_speed * modifier(Modifier.MOVE_SPEED)
		if _step_left > 0.0:
			_step_left -= get_physics_process_delta_time()
			if _move_direction == Vector3.ZERO or _step_velocity.length_squared() > velocity.length_squared():
				velocity = _step_velocity
	move_and_slide()
	if is_dashing() and _flight.size() > 1:
		_footing.carry(self, _flight_height())
	elif _footing.step(self, get_physics_process_delta_time()) and _footing.fell >= LANDING:
		_come_down()
	if not _is_placed:
		_model.position.y = _footing.lift + _air


## He has jumped or fallen down from somewhere.
func _come_down() -> void:
	PowerFx.node().puff_ring(&"dust", global_position, 0.3, 7, Vector2(0.5, 0.9), 1.8, Vector2(0.35, 0.6), PowerFx.PALE)
	Audio.play("sword_drop", 0.5, -8.0)
	Game.shake(0.08 * _footing.fell)


## Something is in the way of this dash: he slows down before it, and it's over once he stands there.
func _brake_dash() -> void:
	var step := get_physics_process_delta_time()
	velocity = velocity.limit_length(minf(sqrt(2.0 * DASH_BRAKE * maxf(_dash_room, 0.0)), _dash_room / step))
	_dash_room -= velocity.length() * step
	if _dash_room < 0.03:
		_dash_room = INF
		_dash_velocity = Vector3.ZERO
		_dash_time_left = minf(_dash_time_left, step)


## A roll starts fast and slows to a stop: 1.5 × (1 − t²) of the even speed, over the same distance.
func _dash_speed_share() -> float:
	if not _dash_eases:
		return 1.0
	var done := 1.0 - _dash_time_left / maxf(_dash_duration, 0.001)
	return 1.5 * (1.0 - done * done)


## Space rolls; a press a moment before the roll is ready still counts.
func _update_dodge(delta: float) -> void:
	if Input.is_action_just_pressed(DODGE_ACTION):
		_dodge_buffer = DODGE_BUFFER
	if _dodge_buffer <= 0.0:
		return
	_dodge_buffer -= delta
	if _can_dash() and dodge.try_activate():
		_dodge_buffer = 0.0


## Maps WASD relative to the camera's facing (W = up on screen).
func _camera_relative(input: Vector2) -> Vector3:
	var camera := get_viewport().get_camera_3d()
	if camera == null:
		return Vector3(input.x, 0.0, input.y)
	var forward := -camera.global_basis.z
	forward.y = 0.0
	var right := camera.global_basis.x
	right.y = 0.0
	return right.normalized() * input.x - forward.normalized() * input.y


## The way to walk while the hero is told to go to the mouse; none once he's at it, or when he isn't told to.
func _way_to_mouse() -> Vector3:
	if not Input.is_action_pressed(WALK_ACTION):
		return Vector3.ZERO
	var way := aim_point - global_position
	way.y = 0.0
	return way.normalized() if way.length() > AIM_DEAD_ZONE else Vector3.ZERO


## How far a swing reaches now (m): boons and the worn weapon's handling included.
func swing_reach() -> float:
	return attack_reach * (1.0 + BoonLibrary.total(self, "reach")) * float(_handling["reach"])


## What a plain strike of the weapon in hand deals now, before its share of the chain.
func strike_damage() -> float:
	return (attack_damage + meta_value("strike_damage")) * damage_multiplier() * float(_handling["damage"])


## Sword Swing while the attack (left click) is held, or clicked a moment ago: strike after strike toward the
## mouse; none while rolling, dashing, holding the weapon up or in a special move whose blows are still to come.
func _update_swing(delta: float) -> void:
	_attack_timer = maxf(_attack_timer - delta, 0.0)
	_chain_left = maxf(_chain_left - delta, 0.0)
	if _blow_in >= 0.0:
		_blow_in -= delta
		if _blow_in < 0.0:
			_land_strike()
	if _swing_held and not Input.is_action_pressed(ATTACK_ACTION):
		_swing_held = false
	if _swing_held:
		face_mouse(AIM_LINGER)
	var asked := _swing_held or _swing_asked > 0.0
	_swing_asked = maxf(_swing_asked - delta, 0.0)
	if not asked or _attack_timer > 0.0 or is_dashing() or is_aloft() or is_taken():
		return
	if is_in_move():
		if not body_move.has_landed():
			return
		body_move.cut()
	swing(aim_direction())


## The next strike of the chain, toward direction. The blade lands a moment into it (_land_strike()).
func swing(direction: Vector3) -> void:
	if _blow_in >= 0.0:
		_land_strike()
	if _chain_left <= 0.0:
		_chain = 0
	_swing_asked = 0.0
	var strike := StringName("%s_%d" % [_weapon, _chain + 1])
	_blow = StrikeMoves.ALL[strike]
	_attack_timer = attack_interval * CHAIN_TIME[_chain] / modifier(Modifier.ATTACK_SPEED) / float(_handling["speed"])
	var speed := maxf(float(_blow["next"]) / _attack_timer, SLOWEST_STRIKE)
	_blow_in = float(_blow["hit"]) / speed
	face_mouse(_blow_in + AIM_LINGER)
	_blow_direction = direction
	_blow_finisher = _chain == CHAIN_TIME.size() - 1
	_start_step(direction, float(_blow["step"]), _blow_in)
	animator.play_strike(strike, speed)
	SwordSwingFx.strike(_body, animator, strike, _strike_reach(), _strike_half_angle(), _blow_finisher, weapon_burns, rules.rune_bough())
	Audio.play("swing", (0.8 if _blow_finisher else 1.0 + 0.08 * _chain) * float(_handling["pitch"]))
	swung.emit(strike, speed, _blow_finisher)
	_chain = (_chain + 1) % CHAIN_TIME.size()
	_chain_left = _attack_timer + CHAIN_PAUSE


func _strike_reach() -> float:
	return swing_reach() * float(_blow["reach"]) * (FINISHER_REACH if _blow_finisher else 1.0)


func _strike_half_angle() -> float:
	var arc := (attack_arc_degrees + BoonLibrary.total(self, "arc")) * float(_handling["arc"]) * float(_blow["arc"])
	return deg_to_rad(minf(arc * (FINISHER_ARC if _blow_finisher else 1.0), 360.0) * 0.5)


## The blade lands: everyone in the strike's arc is hit and everything breakable in it smashed.
func _land_strike() -> void:
	_blow_in = -1.0
	if aims_with_mouse:
		_blow_direction = aim_direction()
	var reach := _strike_reach()
	var half_angle := _strike_half_angle()
	var heavy := _blow_finisher or rules.strikes_heavy()
	var push := attack_knockback * (FINISHER_KNOCKBACK if heavy else 1.0)
	var hit := Game.enemies_near_segment(global_position, global_position + _blow_direction * reach, THRUST_LANE) if _blow["thrust"] \
			else Game.enemies_in_cone(global_position, _blow_direction, reach, half_angle)
	hit = hit.filter(func(enemy: Enemy) -> bool: return absf(enemy.global_position.y - global_position.y) <= BLADE_HEIGHT)
	var damage := strike_damage() * (CHAIN_DAMAGE[2] if _blow_finisher else CHAIN_DAMAGE[0]) * rules.strike_share(_blow_finisher, hit.size()) * rules.strike_times()
	for i in hit.size():
		var enemy := hit[i]
		var away := enemy.global_position - global_position
		away.y = 0.0
		away = away.normalized()
		if i < MAX_SWING_SPARKS:
			SwordSwingFx.hit(enemy.global_position, _weapon, away, _blow_finisher, weapon_burns)
		enemy.take_damage(rules.weapon_blow(enemy, damage), away * push, true, Color.WHITE, Enemy.Element.STEEL, heavy)
		rules.touched(enemy)
	rules.struck(hit, damage, _blow_finisher, _blow_direction, reach)
	if Game.breakables:
		Game.breakables.hit_cone(global_position, _blow_direction, reach, half_angle)
	if _blow_finisher:
		SwordSwingFx.finish(global_position, _blow_direction, _weapon, reach)
	if hit.is_empty():
		return
	Audio.play("hit", 0.85 if _blow_finisher else 1.0)
	if _blow_finisher:
		Game.shake(0.16)
		Game.hit_stop(0.035)


## A strike cut short (a roll, a leap): its blade doesn't land and the chain starts over.
func _cancel_strike() -> void:
	_blow_in = -1.0
	_chain_left = 0.0
	_step_left = 0.0


## The hero lunges into a strike that lands in seconds, up to LUNGE times its own step (distance, m), when what's
## ahead is a little too far for the blade. Walking another way, he doesn't.
func _start_step(direction: Vector3, distance: float, seconds: float) -> void:
	_step_left = 0.0
	distance *= LUNGE
	if distance <= 0.0 or (_move_direction != Vector3.ZERO and _move_direction.dot(direction) < 0.5):
		return
	var nearest := INF
	for enemy in Game.enemies_in_cone(global_position, direction, _strike_reach() + distance, _strike_half_angle()):
		# He doesn't lunge off a terrace, or into its side.
		if absf(enemy.global_position.y - global_position.y) > GroundField.STEP:
			continue
		nearest = minf(nearest, global_position.distance_to(enemy.global_position) - enemy.body_radius)
	if nearest == INF or nearest <= STEP_FROM:
		return
	_step_velocity = direction * minf(distance, nearest - STEP_FROM) / seconds
	_step_left = seconds


## Boons (in-run) and permanent bonuses (equipment, core tree) are combined here.
func _recalculate_stats() -> void:
	max_health = (base_max_health + BoonLibrary.total(self, "vitality") + meta_value("max_health")) * rules.health_share()
	move_speed = base_move_speed * (1.0 + BoonLibrary.total(self, "swiftness") + meta_value("move_speed_pct"))
	pickup_radius = base_pickup_radius * (1.0 + BoonLibrary.total(self, "magnet") + meta_value("pickup_pct"))
	attack_interval = base_attack_interval / (1.0 + BoonLibrary.total(self, "attack_speed") + meta_value("attack_speed_pct"))
	health_regen = BoonLibrary.total(self, "regen") + meta_value("regen")
	cooldown_multiplier = pow(1.0 - BoonLibrary.value("haste"), rank("haste")) * (1.0 - meta_value("cooldown_pct"))
	damage_reduction = meta_value("damage_reduction_pct")
	var family := HeroLook.family_worn()
	if family != _weapon:
		_weapon = family
		animator.set_weapon(family)
		_cancel_strike()
		if special:
			_build_special()
	_handling = WeaponLibrary.KINDS[HeroLook.weapon_worn()]
	area_multiplier = 1.0 + meta_value("area_pct")
	health = minf(health, max_health)
	health_changed.emit(health, max_health)


## Y angle that turns a model facing -Z towards the given direction.
static func _yaw_towards(direction: Vector3) -> float:
	return atan2(-direction.x, -direction.z)
