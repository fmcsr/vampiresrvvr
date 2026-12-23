class_name Player
extends CharacterBody3D
## The player character: movement, mouse aiming, the Sword Swing on left click, the 4 loadout powers,
## the roll on Space and Shadow Dash on Shift, health, armor, healing potions, shield and in-run
## level. Permanent bonuses (equipment, core tree) and the power loadout (skill tree) are read from
## the profile at the start of a run. The body is the hero (models/hero/hero.gltf, built by
## art/blender/hero.py), animated by a CharacterAnimator. It always faces the mouse and steps the way
## it moves (forward, sideways or back); a roll or a dash turns it the way it goes while it lasts.
## Dev mode (temporary): with Settings.dev_mode on, a run gets every power instead of the loadout.

signal health_changed(current: float, maximum: float)
## Emitted when damage actually lands (hits during a dash or absorbed by the shield don't count). Interrupts the extraction channel.
signal damaged(amount: float)
signal shield_changed(amount: float)
signal armor_changed(current: float, maximum: float)
signal potions_changed(count: int)
## Emitted when the shield breaks or expires.
signal shield_ended
signal xp_changed(current: int, required: int, level: int)
signal leveled_up(level: int)
signal died

## Kinds of temporary multipliers applied by powers (War Cry, Whirlwind, Shadow Trail...).
enum Modifier { MOVE_SPEED, DAMAGE, ATTACK_SPEED, COOLDOWN_RATE }

const BODY_RADIUS := 0.45
## The loadout's keys (the camp shows these 4 slots); a run asks action_for() instead.
const ABILITY_ACTIONS: Array[String] = ["ability_1", "ability_2", "ability_3", "ability_4"]
## Sword Swing (left click, held): the hero swings where the mouse points, as often as its attack
## speed allows.
const ATTACK_ACTION := "attack"
## The roll every hero has (Space), and how early (s) a press before it's ready still counts.
const DODGE_ACTION := "dodge"
const DODGE_BUFFER := 0.2
## Shadow Dash's key (Shift), once it's learned.
const DASH_ACTION := "dash"
## Healing potions, drunk on POTION_ACTION (H): the hero carries at most MAX_POTIONS. Drinking one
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
const DEV_KEYS: Array[int] = [KEY_5, KEY_6, KEY_7, KEY_8, KEY_9, KEY_0, KEY_MINUS]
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
const CHAIN_TIME: Array[float] = [0.84, 0.84, 1.32]
const CHAIN_DAMAGE: Array[float] = [0.9, 0.9, 1.5]
const CHAIN_PAUSE := 0.4
const FINISHER_ARC := 1.9
const FINISHER_REACH := 1.15
const FINISHER_KNOCKBACK := 2.5
## Standing still, the hero steps into a strike when the nearest enemy ahead is farther than this (m).
const STEP_FROM := 1.7
## A hit taking at least this share of max health makes the hero flinch.
const FLINCH_DAMAGE_RATIO := 0.08
## How quickly the model turns to its target direction (higher is snappier).
const TURN_SHARPNESS := 25.0
## The mouse this close to the hero (m) doesn't turn it: it would spin about.
const AIM_DEAD_ZONE := 0.6
const LEVEL_UP_COLOR := Color(0.75, 0.6, 1.0)
## Hit sparks are shown on at most this many enemies per swing.
const MAX_SWING_SPARKS := 3
## How quickly the hero comes to a stand to whirl his weapon (m/s²).
const PLANT_BRAKE := 70.0

@export_group("Base Stats")
@export var base_max_health := 100.0
@export var base_move_speed := 6.5
@export var base_pickup_radius := 3.0

@export_group("Sword Swing")
@export var base_attack_interval := 0.55
@export var attack_damage := 14.0
## How far a swing reaches (m).
@export var attack_reach := 3.0
## Swing arc; 90 degrees = a quarter ring.
@export var attack_arc_degrees := 90.0
@export var attack_knockback := 4.0

var max_health := 0.0
var health := 0.0
## Dev mode (temporary): the hero still takes damage, but its health stops at 1, so it never dies.
var immortal := false
var shield := 0.0
## What's left of the armor worn, and what it holds whole.
var armor := 0.0
var max_armor := 0.0
## Level-ups whose boon hasn't been picked yet (picked from the inventory, Tab).
var pending_boons := 0
var potions := MAX_POTIONS
## Thorns damage dealt to enemies that hit you while shielded (Bone Shield).
var thorns_damage := 0.0
## Extra damage taken by frozen enemies, as a ratio (Frost Nova option).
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
## Shadow Dash on Shift once it's learned (it needs no slot); null until then.
var dash: Ability
var animator: CharacterAnimator

var _boon_ranks: Dictionary[String, int] = {}
var _modifiers: Array[Dictionary] = [{}, {}, {}, {}]
var _attack_timer := 0.0
## The swing goes on while a left click the interface didn't take is held.
var _swing_held := false
## A Space press waiting (s) for the roll to be ready.
var _dodge_buffer := 0.0
var _move_direction := Vector3.ZERO
var _dash_velocity := Vector3.ZERO
var _dash_time_left := 0.0
var _dash_duration := 0.0
## A roll's speed falls off over its course; a dash's stays even.
var _dash_eases := false
## Which way the body faces while it dashes or rolls (zero: no turn).
var _dash_facing := Vector3.ZERO
## The body's collision layer, taken away while it dashes.
var _body_layer := 2
var _shield_time_left := 0.0
var _drink_left := 0.0
var _drink_healed := false
var _hurt_flash_time := 0.0
var _hurt_flash_at := -HURT_FLASH_GAP
## Time (s, run clock) when quiet damage last grunted.
var _quiet_sound_at := -INF
var _is_dead := false
## The blade on a chain the weapon has turned into while the hero whirls it (Whirlwind; null: he doesn't), the
## way he faces meanwhile, and whether he may walk.
var _whirl: ChainBlade
var _whirl_facing := Vector3.FORWARD
var _whirl_walks := false
## The last bow Piercing Arrow called (it frees itself).
var _bow: HeroBow
## Permanent bonuses read from the profile at the start of the run: {stat: value}.
var _meta: Dictionary = {}
## Which strike of the chain comes next (0 to 2), and how long (s) the chain can still go on.
var _chain := 0
var _chain_left := 0.0
## The strike under way: its blade lands in _blow_in s (below 0: none is), toward _blow_direction.
var _blow_in := -1.0
var _blow_direction := Vector3.FORWARD
var _blow_finisher := false
## The step into a strike.
var _step_velocity := Vector3.ZERO
var _step_left := 0.0
## The worn weapon's kind, which picks the strikes, and how it handles (Item.WEAPON_HANDLING); a
## sword's with none.
var _weapon := "Sword"
var _handling: Dictionary = Item.WEAPON_HANDLING["Sword"]
## The model's meshes, for the red light of a wound.
var _meshes: Array[MeshInstance3D] = []
## The hero model (HeroLook) under _model.
var _body: Node3D

static var _hurt_material: ShaderMaterial

@onready var _model: Node3D = $Model


func _ready() -> void:
	if _hurt_material == null:
		# Static, made once: freeing it with every run makes the renderer print harmless errors.
		_hurt_material = ShaderMaterial.new()
		_hurt_material.shader = HIT_FLASH
		_hurt_material.set_shader_parameter("color", HURT_LIGHT)
	_build_model()
	_meta = Profile.bonuses()
	_recalculate_stats()
	health = max_health
	_sum_armor()
	aim_point = global_position + Vector3.FORWARD
	# Dev mode (temporary)
	immortal = Settings.dev_mode
	_build_abilities()


func _physics_process(delta: float) -> void:
	if _is_dead:
		return
	_update_aim()
	_tick_timers(delta)
	_tick_whirl()
	_move()
	_update_facing(delta)
	_update_locomotion()
	_update_swing(delta)
	for i in abilities.size():
		if abilities[i] and Input.is_action_pressed(action_for(i)):
			abilities[i].try_activate()
	_update_dodge(delta)
	if dash and Input.is_action_pressed(DASH_ACTION) and _can_dash():
		dash.try_activate()
	if Input.is_action_just_pressed(POTION_ACTION):
		drink_potion()
	_tick_drink(delta)
	if health_regen > 0.0:
		heal(health_regen * delta)


## A left click the interface didn't take starts the swing; it goes on while the button is held.
func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed(ATTACK_ACTION):
		_swing_held = true


## Input action of a power slot: ability_1 to ability_4 (dev mode adds ability_5 and on).
static func action_for(slot: int) -> String:
	return "ability_%d" % (slot + 1)


## Horizontal direction from the character to the aim point (the way it faces, with the aim right
## on it).
func aim_direction() -> Vector3:
	var offset := aim_point - global_position
	offset.y = 0.0
	if offset.length_squared() < AIM_DEAD_ZONE * AIM_DEAD_ZONE:
		return Vector3.FORWARD.rotated(Vector3.UP, _model.rotation.y)
	return offset.normalized()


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


## Whirlwind: the hero plants his feet facing the mouse, and his weapon turns into a blade on a chain that he
## whirls round him turns times, out to reach (m), and then once more in a low last lash. walks: he may walk
## while he does. The chain says where its blade is; a roll, a dash or a leap cuts it short (cut_whirl()).
func start_whirl(reach: float, turns: int, walks := false) -> ChainBlade:
	cut_whirl()
	_cancel_strike()
	_whirl_facing = aim_direction()
	_whirl_walks = walks
	var clips: Array[StringName] = [&"Spin_Start"]
	for i in turns:
		clips.append(&"Spin")
	clips.append(&"Spin_End")
	animator.hold_all(clips, walks)
	_whirl = ChainBlade.hold(_body, animator, reach)
	return _whirl


func is_whirling() -> bool:
	return _whirl != null


## He walks while he whirls it, instead of standing with his feet planted.
func walks_whirling() -> bool:
	return _whirl != null and _whirl_walks


## The whirl breaks off: the weapon is back in the hero's hand and his body free.
func cut_whirl() -> void:
	if _whirl:
		_whirl.cut()
		_whirl = null
		animator.release()


## Once the weapon is back from its last lash, the hero goes on while the clip runs out.
func _tick_whirl() -> void:
	if _whirl and _whirl.is_done():
		_whirl.queue_free()
		_whirl = null
		animator.let_go()


## quiet: damage that keeps ticking (lava) leaves out the hit's sparks, shake and flinch, sends up
## embers instead and grunts only now and then. A Bone Shield takes the hit first, then the armor,
## then health.
func take_damage(amount: float, quiet := false) -> void:
	if _is_dead or is_dashing():
		return
	amount *= 1.0 - damage_reduction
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
	health_changed.emit(health, max_health)
	damaged.emit(amount)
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
		cut_whirl()
		animator.process_mode = Node.PROCESS_MODE_ALWAYS
		animator.hold(&"Death")
		died.emit()
	elif not quiet and amount >= FLINCH_DAMAGE_RATIO * max_health and not animator.is_upper_busy():
		animator.play_upper(&"Hit", 0.35)


## The gear worn changed (during a run, from the inventory): bonuses, armor and the hero's look follow
## it.
func refresh_equipment() -> void:
	_meta = Profile.bonuses()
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
	armor_changed.emit(armor, max_armor)


## A hit of amount shared out evenly among the armor pieces still whole; one that runs out breaks
## and the rest takes its share. Returns how much the armor took.
func _wear_down_armor(amount: float) -> float:
	var left := amount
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
	return amount - left


## Starts drinking a potion; false if none is left, one is going down already or health is full.
func drink_potion() -> bool:
	if _is_dead or potions <= 0 or _drink_left > 0.0 or health >= max_health:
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


## A potion found; false if the hero can't carry another.
func add_potion() -> bool:
	if potions >= MAX_POTIONS:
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


## Bone Shield: replaces any existing shield.
func add_shield(amount: float, duration: float) -> void:
	shield = amount
	_shield_time_left = duration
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


## Called by the roll, Shadow Dash, Earthquake Leap and Skyfall: moves at the given velocity for a
## short time, passing through enemies and taking no damage meanwhile. eases: the speed falls off
## over the way (a roll), covering the same distance. facing: which way the body faces meanwhile
## (zero: the way it goes).
func start_dash(dash_velocity: Vector3, duration: float, eases := false, facing := Vector3.ZERO) -> void:
	_dash_velocity = dash_velocity
	_dash_time_left = duration
	_dash_duration = duration
	_dash_eases = eases
	var flight := Vector3(dash_velocity.x, 0.0, dash_velocity.z)
	if facing == Vector3.ZERO and flight.length_squared() > 0.01:
		facing = flight
	_dash_facing = Vector3(facing.x, 0.0, facing.z).normalized()
	_cancel_strike()
	cut_whirl()
	collision_mask &= ~ENEMY_COLLISION_BIT
	# Enemies don't bump into the hero meanwhile either, so it slips through without shoving them.
	if collision_layer != 0:
		_body_layer = collision_layer
	collision_layer = 0


func is_dashing() -> bool:
	return _dash_time_left > 0.0


## Skyfall: lifts the model this high (m) above the collision body, which stays on the ground.
## In the air the hero faces the way it flies.
func set_model_height(height: float) -> void:
	_model.position.y = maxf(height, 0.0)


## Holds the Sword Swing for at least this long (a roll, a potion, Skyfall's crouch and leap).
func hold_swing(seconds: float) -> void:
	_attack_timer = maxf(_attack_timer, seconds)


## True while the model is lifted off the ground (Skyfall's leap).
func is_airborne() -> bool:
	return _model.position.y > 0.0


## Piercing Arrow: the bow in the hero's hand for one shot.
func hold_bow() -> HeroBow:
	_bow = HeroBow.hold(_body, animator)
	return _bow


## The hero has his feet on the ground and his hands free: no roll, no leap, no arrow on the string and no
## chain going round.
func is_free() -> bool:
	return not is_dashing() and not is_airborne() and not is_whirling() and not (is_instance_valid(_bow) and _bow.is_drawn())


## The roll: a tumble ahead, the way the body faces (see start_dash()), or back.
func play_dodge(seconds: float, backward := false) -> void:
	animator.play_full(&"Roll_Back" if backward else &"Roll", seconds)


## True when a roll or a dash can start: not while another is under way or the hero is in the air.
func _can_dash() -> bool:
	return not is_dashing() and not is_airborne()


## The hero model: turned to face -Z like the rest of the game and scaled to the collision capsule.
func _build_model() -> void:
	var model := HeroLook.create()
	model.rotation.y = PI
	_model.add_child(model)
	_body = model
	ModelTools.light_as_character(model)
	# Every mesh, shown or not: gear put on later takes the hurt overlay too.
	for mesh in model.find_children("*", "MeshInstance3D", true, false):
		_meshes.append(mesh)
	animator = CharacterAnimator.new()
	model.add_child(animator)
	animator.setup(HeroLook.SCALE)


## Faces the mouse whichever way it moves (the legs step sideways or back). A roll or a dash turns
## it the way it goes (a roll back keeps it facing the mouse); a whirl keeps it as it was.
func _update_facing(delta: float) -> void:
	var target := _dash_facing if is_dashing() else _whirl_facing if is_whirling() else aim_direction()
	if target != Vector3.ZERO:
		_model.rotation.y = lerp_angle(_model.rotation.y, _yaw_towards(target), 1.0 - exp(-TURN_SHARPNESS * delta))


## Feeds the animator the movement relative to where the hero faces.
func _update_locomotion() -> void:
	var flat := Vector3(velocity.x, 0.0, velocity.z)
	var forward := -_model.global_basis.z
	var right := _model.global_basis.x
	var direction := Vector2(flat.dot(right), flat.dot(forward)) / maxf(move_speed, 0.1)
	animator.set_locomotion(direction, flat.length())


func _set_hurt_overlay(enabled: bool) -> void:
	for mesh in _meshes:
		mesh.material_overlay = _hurt_material if enabled else null


## Builds the power nodes from the profile's loadout.
func _build_abilities() -> void:
	# Dev mode (temporary): every power instead of the loadout.
	if Settings.dev_mode:
		_build_dev_abilities()
		return
	for i in ABILITY_ACTIONS.size():
		var skill_id: String = Profile.loadout[i] if i < Profile.loadout.size() else ""
		var ability: Ability = null
		if skill_id != "" and Profile.skill_rank(skill_id) > 0:
			ability = SkillLibrary.create_ability(skill_id)
			$Abilities.add_child(ability)
			ability.setup(self, skill_id, Profile.skill_state(skill_id))
		abilities.append(ability)
	_build_dash(Profile.skill_state(SkillLibrary.DASH_SKILL))


## Dev mode (temporary): every power in tier order on keys 1–9, 0 and minus, at max rank and
## Enhanced, with the option the profile chose for it (if any). The profile isn't changed.
func _build_dev_abilities() -> void:
	var ids: Array[String] = []
	for tier_index in SkillLibrary.TIERS.size():
		for skill_id in SkillLibrary.ids_in_tier(tier_index):
			# The dash skill goes on Shift instead of a power key.
			if not SkillLibrary.is_dash(skill_id):
				ids.append(skill_id)
	ids.resize(mini(ids.size(), ABILITY_ACTIONS.size() + DEV_KEYS.size()))
	for slot in ids.size():
		var action := action_for(slot)
		if not InputMap.has_action(action):
			InputMap.add_action(action)
			var key := InputEventKey.new()
			key.physical_keycode = DEV_KEYS[slot - ABILITY_ACTIONS.size()] as Key
			InputMap.action_add_event(action, key)
		var skill_id := ids[slot]
		var ability := SkillLibrary.create_ability(skill_id)
		$Abilities.add_child(ability)
		var state := {"rank": SkillLibrary.MAX_RANK, "enhanced": true, "choice": Profile.skill_state(skill_id)["choice"]}
		ability.setup(self, skill_id, state)
		abilities.append(ability)
	var dash_state := {"rank": SkillLibrary.MAX_RANK, "enhanced": true, "choice": Profile.skill_state(SkillLibrary.DASH_SKILL)["choice"]}
	_build_dash(dash_state)


## The roll on Space, and Shadow Dash on Shift when state (its skill progress) says it's learned.
func _build_dash(state: Dictionary) -> void:
	dodge = Dodge.new()
	$Abilities.add_child(dodge)
	dodge.player = self
	if int(state.get("rank", 0)) > 0:
		dash = SkillLibrary.create_ability(SkillLibrary.DASH_SKILL)
		$Abilities.add_child(dash)
		dash.setup(self, SkillLibrary.DASH_SKILL, state)


func _update_aim() -> void:
	if not aims_with_mouse:
		return
	var camera := get_viewport().get_camera_3d()
	if camera == null:
		return
	var mouse := get_viewport().get_mouse_position()
	var ground := Plane(Vector3.UP, 0.0)
	var hit: Variant = ground.intersects_ray(camera.project_ray_origin(mouse), camera.project_ray_normal(mouse))
	if hit != null:
		aim_point = hit


func _tick_timers(delta: float) -> void:
	if _dash_time_left > 0.0:
		_dash_time_left -= delta
		if _dash_time_left <= 0.0:
			collision_mask |= ENEMY_COLLISION_BIT
			collision_layer = _body_layer
	if _shield_time_left > 0.0:
		_shield_time_left -= delta
		if _shield_time_left <= 0.0 and shield > 0.0:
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
		var amount := minf(max_health * POTION_HEAL, max_health - health)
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
	_shield_time_left = 0.0
	shield_changed.emit(shield)
	shield_ended.emit()


func _move() -> void:
	if is_dashing():
		velocity = _dash_velocity * _dash_speed_share()
	else:
		var input := Input.get_vector("move_left", "move_right", "move_up", "move_down")
		_move_direction = _camera_relative(input)
		if is_whirling() and not _whirl_walks:
			velocity = velocity.move_toward(Vector3.ZERO, PLANT_BRAKE * get_physics_process_delta_time())
		else:
			velocity = _move_direction * move_speed * modifier(Modifier.MOVE_SPEED)
		if _step_left > 0.0:
			_step_left -= get_physics_process_delta_time()
			if _move_direction == Vector3.ZERO:
				velocity = _step_velocity
	move_and_slide()
	if absf(global_position.y) > 0.001:
		global_position.y = 0.0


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


## How far a swing reaches now (m): boons and the worn weapon's handling included.
func swing_reach() -> float:
	return attack_reach * (1.0 + BoonLibrary.total(self, "reach")) * float(_handling["reach"])


## Sword Swing while the attack (left click) is held: strike after strike toward the mouse; none while
## rolling, dashing or whirling the chain.
func _update_swing(delta: float) -> void:
	_attack_timer = maxf(_attack_timer - delta, 0.0)
	_chain_left = maxf(_chain_left - delta, 0.0)
	if _blow_in >= 0.0:
		_blow_in -= delta
		if _blow_in < 0.0:
			_land_strike()
	if _swing_held and not Input.is_action_pressed(ATTACK_ACTION):
		_swing_held = false
	if _swing_held and _attack_timer <= 0.0 and not is_dashing() and not is_whirling():
		swing(aim_direction())


## The next strike of the chain, toward direction. The blade lands a moment into it (_land_strike()).
func swing(direction: Vector3) -> void:
	if _blow_in >= 0.0:
		_land_strike()
	if _chain_left <= 0.0:
		_chain = 0
	var strike := StringName("%s_%d" % [_weapon, _chain + 1])
	var move: Dictionary = StrikeMoves.ALL[strike]
	_attack_timer = attack_interval * CHAIN_TIME[_chain] / modifier(Modifier.ATTACK_SPEED) / float(_handling["speed"])
	# A strike never plays slower than its clip; a slow weapon waits after it instead.
	var speed := maxf(float(move["next"]) / _attack_timer, 1.0)
	_blow_in = float(move["hit"]) / speed
	_blow_direction = direction
	_blow_finisher = _chain == CHAIN_TIME.size() - 1
	_start_step(direction, float(move["step"]), _blow_in)
	animator.play_strike(strike, speed)
	SwordSwingFx.strike(_body, animator, strike, _strike_reach(), _strike_half_angle(), _blow_finisher)
	Audio.play("swing", 0.8 if _blow_finisher else 1.0 + 0.08 * _chain)
	_chain = (_chain + 1) % CHAIN_TIME.size()
	_chain_left = _attack_timer + CHAIN_PAUSE


func _strike_reach() -> float:
	return swing_reach() * (FINISHER_REACH if _blow_finisher else 1.0)


func _strike_half_angle() -> float:
	var arc := (attack_arc_degrees + BoonLibrary.total(self, "arc")) * float(_handling["arc"])
	return deg_to_rad(minf(arc * (FINISHER_ARC if _blow_finisher else 1.0), 360.0) * 0.5)


## The blade lands: everyone in the strike's arc is hit and everything breakable in it smashed.
func _land_strike() -> void:
	_blow_in = -1.0
	if aims_with_mouse:
		_blow_direction = aim_direction()
	var reach := _strike_reach()
	var half_angle := _strike_half_angle()
	var share := CHAIN_DAMAGE[2] if _blow_finisher else CHAIN_DAMAGE[0]
	var damage := attack_damage * share * damage_multiplier() * float(_handling["damage"])
	var push := attack_knockback * (FINISHER_KNOCKBACK if _blow_finisher else 1.0)
	var hit := Game.enemies_in_cone(global_position, _blow_direction, reach, half_angle)
	for i in hit.size():
		var enemy := hit[i]
		var away := enemy.global_position - global_position
		away.y = 0.0
		away = away.normalized()
		if i < MAX_SWING_SPARKS:
			SwordSwingFx.hit(enemy.global_position, away, _blow_finisher)
		enemy.take_damage(damage, away * push, true, Color.WHITE, Enemy.Element.STEEL, _blow_finisher)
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


## Standing still, the hero steps (up to distance m) into a strike that lands in seconds, when what's
## ahead is a little too far for the blade.
func _start_step(direction: Vector3, distance: float, seconds: float) -> void:
	_step_left = 0.0
	if _move_direction != Vector3.ZERO or distance <= 0.0:
		return
	var nearest := INF
	for enemy in Game.enemies_in_cone(global_position, direction, _strike_reach() + distance, _strike_half_angle()):
		nearest = minf(nearest, global_position.distance_to(enemy.global_position) - enemy.body_radius)
	if nearest == INF or nearest <= STEP_FROM:
		return
	_step_velocity = direction * minf(distance, nearest - STEP_FROM) / seconds
	_step_left = seconds


## Boons (in-run) and permanent bonuses (equipment, core tree) are combined here.
func _recalculate_stats() -> void:
	max_health = base_max_health + BoonLibrary.total(self, "vitality") + meta_value("max_health")
	move_speed = base_move_speed * (1.0 + BoonLibrary.total(self, "swiftness") + meta_value("move_speed_pct"))
	pickup_radius = base_pickup_radius * (1.0 + BoonLibrary.total(self, "magnet") + meta_value("pickup_pct"))
	attack_interval = base_attack_interval / (1.0 + BoonLibrary.total(self, "attack_speed") + meta_value("attack_speed_pct"))
	health_regen = BoonLibrary.total(self, "regen") + meta_value("regen")
	cooldown_multiplier = pow(1.0 - BoonLibrary.value("haste"), rank("haste")) * (1.0 - meta_value("cooldown_pct"))
	damage_reduction = meta_value("damage_reduction_pct")
	var weapon: Item = Profile.equipped.get("weapon")
	var kind := weapon.base if weapon else "Sword"
	if kind != _weapon:
		_weapon = kind
		_cancel_strike()
	_handling = weapon.handling() if weapon else Item.WEAPON_HANDLING["Sword"]
	area_multiplier = 1.0 + meta_value("area_pct")
	health = minf(health, max_health)
	health_changed.emit(health, max_health)


## Y angle that turns a model facing -Z towards the given direction.
static func _yaw_towards(direction: Vector3) -> float:
	return atan2(-direction.x, -direction.z)
