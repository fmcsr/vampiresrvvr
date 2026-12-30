class_name SkillRules
extends Node
## What the skill tree and the core tree change about a run, put into effect: the player, his powers and the enemies ask
## it, and tell it what happened. Chains of effects (fire leaping from one dead enemy to the next, lightning, souls) go
## on a moment later rather than at once, so a crowd falls in a wave.

## The hero's own steel, a power, a rule: what a burn from each does per second and how long it lasts (s), before his
## damage bonuses.
const STEEL_BURN := Vector2(12.0, 3.0)
const GROUND_BURN := Vector2(16.0, 1.2)
## Heavy Hand: so far past the blade (m), so wide (radians) and so much of the finisher's damage.
const WAVE_REACH := 4.0
const WAVE_ANGLE := 0.42
const WAVE_SHARE := 0.6
const RHYTHM_STEP := 0.08
const RHYTHM_MOST := 3
const RHYTHM_PAUSE := 2.0
const DOWN_BONUS := 0.4
const HELD_BONUS := 0.25
const SHOCK_TIMES := 3.0
const THICK_SKIN := 3.0
const MOUNTAIN_SHARE := 0.65
const PYRE_SHARE := 0.7
const FINISHER_DOWN := 1.2
## Below this share of its health an enemy the hero strikes falls, with three Shadow powers.
const EXECUTE := 0.2
const COLD_WIND := Vector2(5.0, 0.75)
## Lightning: how far it leaps (m), how long each leap takes (s), and so much of a plain strike.
const LEAP := 6.5
const LEAP_TIME := 0.07
const LEAP_SHARE := 0.8
const EYE_TIME := 0.2
const STATIC_EVERY := 6
const EXPLOSION := Vector2(2.4, 32.0)
const SHARDS := Vector2(2.6, 26.0)
const SPREAD := 2.8
const SOUL_CHANCE := 0.25
const SOUL_REACH := 10.0
const SOUL_DAMAGE := 40.0
const SOUL_TIME := 0.5
const DREAD_TIME := 5.0
const FEAST_EVERY := 10
const FEAST_SHARE := 0.05
const GRAVE_REACH := 2.8
const GRAVE_TIME := 1.5
const BREATH_AT := 0.25
const BREATH_TIME := 2.0
const BREATH_EVERY := 60.0
const THIN_AIR_TIME := 1.5
const FLEET := Vector2(1.25, 2.0)
## Double Edge: so much more he suffers.
const EDGE_SUFFERED := 0.15
const PRICE_PER_SECOND := 2.0
const SHARED := 0.25
const SHARED_REACH := 6.0
## No more than so many leaps, blasts and souls are under way at once.
const MOST_AT_ONCE := 40

## Fire left burning on the ground, from one point to another.
class Flames:
	var from := Vector3.ZERO
	var to := Vector3.ZERO
	var left := 0.0
	var tick := 0.0

var player: Player
var _open: Dictionary[String, bool] = {}
## How many powers of each bough are on the keys (the rune in the weapon counts as one).
var _together: Dictionary[String, int] = {}
var _later: Array[Array] = []
var _flames: Array[Flames] = []
var _rhythm := 0
var _since_finisher := 0.0
var _strikes := 0
var _kills := 0
var _charged := false
var _thin_air := 0.0
var _fleet := 0.0
var _breath_wait := 0.0
## The rune in the weapon in hand, or null.
var _rune: Item
var _dawned := false
## What the kind of weapon in hand does.
var _weapon: WeaponTrait


func setup(p_player: Player) -> void:
	player = p_player
	_weapon = WeaponTrait.new(self, player)
	for id in Profile.open_nodes + Profile.unlocked:
		_open[id] = true
	gather()


## Counts the powers of each bough again: another weapon may bring another rune, and has a trait of its own.
func gather() -> void:
	var weapon: Item = Profile.equipped.get("weapon")
	_weapon.take_up(HeroLook.weapon_worn())
	_rune = weapon.rune_in(0) if weapon else null
	_together = SkillTree.together(Profile.loadout, weapon)


## The bough of the rune in the weapon in hand ("" without one): the swing takes its color.
func rune_bough() -> String:
	return _rune.base if _rune else ""


func _rune_strength(bough: String) -> float:
	return Rune.strength(_rune) if _rune and _rune.base == bough else 0.0


func has(id: String) -> bool:
	return _open.has(id)


## How much stronger a bough's powers are for standing together.
func strength(bough: String) -> float:
	return 1.0 + SkillTree.TOGETHER[mini(_together.get(bough, 0), SkillTree.TOGETHER.size() - 1)]


## Are there enough of a bough's powers for its own effect?
func brings(bough: String) -> bool:
	return _together.get(bough, 0) >= SkillTree.FOR_EFFECT


func _physics_process(delta: float) -> void:
	for i in range(_later.size() - 1, -1, -1):
		_later[i][0] -= delta
		if _later[i][0] <= 0.0:
			var what: Callable = _later[i][1]
			_later.remove_at(i)
			what.call()
	_burn_ground(delta)
	_weapon.tick(delta)
	_since_finisher += delta
	if _rhythm > 0 and _since_finisher > RHYTHM_PAUSE:
		_rhythm = 0
		player.clear_modifier(Player.Modifier.ATTACK_SPEED, "rhythm")
	_thin_air = maxf(_thin_air - delta, 0.0)
	_breath_wait = maxf(_breath_wait - delta, 0.0)
	if _fleet > 0.0:
		_fleet -= delta
		if _fleet <= 0.0:
			player.clear_modifier(Player.Modifier.MOVE_SPEED, "fleet_foot")


## Does what a moment from now.
func later(seconds: float, what: Callable) -> void:
	if _later.size() < MOST_AT_ONCE:
		_later.append([seconds, what])


# --- What the hero deals ---------------------------------------------------------------------------------------

## What the open rules make of damage about to be done to enemy. blow: it's felt, not a burn's slow bite.
func toward(enemy: Enemy, amount: float, element: Enemy.Element, blow: bool) -> float:
	if enemy.is_down() and has("crushing_weight"):
		amount *= 1.0 + DOWN_BONUS
	if enemy.is_held():
		if has("cruelty"):
			amount *= 1.0 + HELD_BONUS
		if blow and element == Enemy.Element.FIRE and enemy.is_frozen() and has("thermal_shock"):
			amount *= SHOCK_TIMES
			enemy.thaw()
			RuleFx.steam(enemy.global_position)
	amount *= enemy.openness()
	if has("double_edge"):
		amount *= 1.0 + CoreTree.value("double_edge")
	if has("giant_slayer") and enemy.is_great():
		amount *= 1.0 + CoreTree.value("giant_slayer")
	if has("first_blood") and blow and enemy.health >= enemy.max_health:
		amount *= 1.0 + CoreTree.value("first_blood")
	if element == Enemy.Element.SPIRIT and blow and has("dread"):
		enemy.weaken(DREAD_TIME)
	return amount


## The share of its damage a blow of the weapon does now; one of the chain hits so many enemies (0: it's the special move's).
func strike_share(finisher: bool, count := 0) -> float:
	return (_weapon.strike_share(finisher, count) if count > 0 else 1.0) * (PYRE_SHARE if has("pyre") else 1.0) * (1.0 + _rune_strength("might") if finisher else 1.0)


## Does every strike land like a finisher's?
func strikes_heavy() -> bool:
	return _weapon.strikes_heavy() or has("mountain") or (has("tempered") and player.weapon_burns)


## The strike about to land is the first after a roll or a dash, and hits twice as hard. (Asked once per strike.)
func strike_times() -> float:
	if _thin_air <= 0.0:
		return 1.0
	_thin_air = 0.0
	return 2.0


## How much sooner (s) the special move is ready.
func special_sooner() -> float:
	return _weapon.sooner()


## What the hero's weapon does to enemy with amount of damage: its trait may add to it, and with three Shadow powers it
## finishes the wounded.
func weapon_blow(enemy: Enemy, amount: float) -> float:
	amount *= _weapon.toward(enemy)
	if brings("shadow") and not enemy.is_great() and enemy.health - amount > 0.0 and enemy.health - amount < enemy.max_health * EXECUTE:
		RuleFx.reaped(enemy.global_position)
		return enemy.health * 4.0
	return amount


## The hero's weapon has hit enemy, in a strike or a special move.
func touched(enemy: Enemy) -> void:
	if not enemy.is_alive:
		if _rune_strength("shadow") > 0.0:
			player.heal(_rune_strength("shadow"))
			RuleFx.feast(enemy.global_position, player, 2)
	else:
		_weapon.touched(enemy)
		if has("pyre"):
			burn(enemy, STEEL_BURN)
		if _rune_strength("fire") > 0.0:
			burn(enemy, Vector2(_rune_strength("fire"), Rune.BURNING))
		if randf() < _rune_strength("storm"):
			enemy.freeze(Rune.FREEZING)
	if has("eye_of_the_storm"):
		for ability in player.abilities:
			if ability:
				ability.hurry(EYE_TIME)


## A strike of the chain has landed on hit, for damage each.
func struck(hit: Array[Enemy], damage: float, finisher: bool, direction: Vector3, reach: float) -> void:
	_weapon.struck(hit, damage, finisher, direction, reach)
	if finisher:
		_finished(hit, damage, direction, reach)
	if hit.is_empty():
		return
	var plain := player.strike_damage()
	if _charged:
		_charged = false
		leap(hit[0].global_position, 3, plain * LEAP_SHARE, hit)
	_strikes += 1
	if has("static") and _strikes % STATIC_EVERY == 0:
		leap(hit[0].global_position, 2, plain * LEAP_SHARE, hit)
	var held: Enemy = null
	var frozen := 0
	for enemy in hit:
		if not enemy.is_alive:
			continue
		if enemy.is_frozen() and brings("storm") and frozen < 3:
			frozen += 1
			leap(enemy.global_position, 2, plain * LEAP_SHARE, hit)
		if held == null and enemy.is_bound():
			held = enemy
	if held and has("shared_pain"):
		for other in Game.enemies_in_radius(held.global_position, SHARED_REACH):
			if other not in hit and other.is_bound():
				RuleFx.shared(held.global_position, other.global_position)
				other.take_damage(damage * SHARED, Vector3.ZERO, true, SkillLibrary.color("soul_chain"), Enemy.Element.SPIRIT)


## The third strike of a chain has landed (on nobody, it still sends its wave out).
func _finished(hit: Array[Enemy], damage: float, direction: Vector3, reach: float) -> void:
	if has("heavy_hand"):
		later(0.05, send_wave.bind(player.global_position, direction, reach, damage * WAVE_SHARE, hit.duplicate()))
	if hit.is_empty():
		return
	_since_finisher = 0.0
	if has("rhythm"):
		_rhythm = mini(_rhythm + 1, RHYTHM_MOST)
		player.set_modifier(Player.Modifier.ATTACK_SPEED, "rhythm", 1.0 + RHYTHM_STEP * _rhythm)
	if has("weapon_master"):
		player.special.hurry(1.5)
	if has("battle_dance") and player.dash:
		player.dash.hurry(1.0)
	for enemy in hit:
		if not enemy.is_alive:
			continue
		if has("smoldering_steel"):
			burn(enemy, STEEL_BURN)
		if brings("might"):
			enemy.knock_down(FINISHER_DOWN, player.global_position)


## A cutting wave runs on ahead from where the blade ends, sparing those it has just cut.
func send_wave(from: Vector3, direction: Vector3, reach: float, damage: float, spared: Array[Enemy]) -> void:
	RuleFx.wave(from, direction, reach, reach + WAVE_REACH, WAVE_ANGLE)
	for enemy in Game.enemies_in_cone(from, direction, reach + WAVE_REACH, WAVE_ANGLE):
		if enemy not in spared:
			enemy.take_damage(damage, direction * 6.0, true, Color.WHITE, Enemy.Element.STEEL, true)
	if Game.breakables:
		Game.breakables.hit_cone(from, direction, reach + WAVE_REACH, WAVE_ANGLE)


## Sets enemy on fire: damage per second and seconds.
func burn(enemy: Enemy, fire: Vector2) -> void:
	enemy.apply_burn(fire.x * player.damage_multiplier(), fire.y)


## Lightning leaps from at to one enemy after another, count of them, none in spared; stun holds each for so long (s).
func leap(at: Vector3, count: int, damage: float, spared: Array[Enemy], stun := 0.0) -> void:
	if has("conductor"):
		count += 2
	_leap_on(at, count, damage, spared.duplicate(), stun)


func _leap_on(at: Vector3, count: int, damage: float, spared: Array[Enemy], stun: float) -> void:
	var next: Enemy = null
	var nearest := LEAP
	for enemy in Game.enemies_in_radius(at, LEAP):
		var away := Vector2(enemy.global_position.x - at.x, enemy.global_position.z - at.z).length()
		if away < nearest and enemy not in spared:
			nearest = away
			next = enemy
	if next == null:
		return
	var there := next.global_position
	spared.append(next)
	RuleFx.arc(at, there)
	next.take_damage(damage, Vector3.ZERO, true, RuleFx.STORM, Enemy.Element.STORM)
	if stun > 0.0 and next.is_alive:
		next.freeze(stun, Enemy.Hold.STUN)
	if count > 1:
		later(LEAP_TIME, _leap_on.bind(there, count - 1, damage, spared, stun))


## Fire stays on the ground from one point to another for seconds.
func leave_fire(from: Vector3, to: Vector3, seconds: float) -> void:
	var flames := Flames.new()
	flames.from = from
	flames.to = to
	flames.left = seconds
	_flames.append(flames)
	RuleFx.scorch(from, to, seconds)


func _burn_ground(delta: float) -> void:
	for i in range(_flames.size() - 1, -1, -1):
		var flames := _flames[i]
		flames.left -= delta
		flames.tick -= delta
		if flames.tick <= 0.0:
			flames.tick = 0.25
			for enemy in Game.enemies_near_segment(flames.from, flames.to, 0.6):
				burn(enemy, GROUND_BURN)
		if flames.left <= 0.0:
			_flames.remove_at(i)


# --- What becomes of the enemies ----------------------------------------------------------------------------

## How fast enemies walk this far from the hero (m), as a share.
func pace(distance: float) -> float:
	return COLD_WIND.y if distance < COLD_WIND.x and has("cold_wind") else 1.0


func knocked_down(enemy: Enemy) -> void:
	if has("scorched_earth"):
		burn(enemy, STEEL_BURN)


## An enemy has died of a blow of element.
func fallen(enemy: Enemy, element: Enemy.Element) -> void:
	var at := enemy.global_position
	var might := player.damage_multiplier()
	_kills += 1
	_weapon.fallen(at)
	if enemy.is_burning() or element == Enemy.Element.FIRE:
		if brings("fire"):
			later(randf_range(0.06, 0.14), _explode.bind(at, EXPLOSION.y * might * strength("fire")))
		if has("wildfire"):
			later(0.1, _spread_fire.bind(at))
		if has("backdraft"):
			for ability in player.abilities:
				if ability and ability.bough == "fire":
					ability.hurry(0.5)
	if enemy.is_frozen() and has("ice_shards"):
		later(randf_range(0.05, 0.12), _shatter.bind(at, SHARDS.y * might))
	if element == Enemy.Element.SPIRIT and has("grave_cold"):
		later(0.08, _chill.bind(at))
	if has("restless_souls") and randf() < SOUL_CHANCE:
		later(0.12, send_soul.bind(at))
	if has("soul_feast") and _kills % FEAST_EVERY == 0:
		player.heal(player.max_health * FEAST_SHARE)
		RuleFx.feast(at, player)


func _explode(at: Vector3, damage: float) -> void:
	RuleFx.explosion(at, EXPLOSION.x)
	for enemy in Game.enemies_in_radius(at, EXPLOSION.x):
		enemy.take_damage(damage, _away(at, enemy) * 4.0, true, RuleFx.FIRE, Enemy.Element.FIRE)


func _spread_fire(at: Vector3) -> void:
	for enemy in Game.enemies_in_radius(at, SPREAD):
		if not enemy.is_burning():
			RuleFx.spark_over(at, enemy.global_position)
			burn(enemy, STEEL_BURN)


func _shatter(at: Vector3, damage: float) -> void:
	RuleFx.shards(at, SHARDS.x)
	for enemy in Game.enemies_in_radius(at, SHARDS.x):
		enemy.take_damage(damage, _away(at, enemy) * 3.0, true, RuleFx.ICE, Enemy.Element.ICE)


func _chill(at: Vector3) -> void:
	RuleFx.chill(at, GRAVE_REACH)
	for enemy in Game.enemies_in_radius(at, GRAVE_REACH):
		enemy.freeze(GRAVE_TIME)


## A soul rises from there and strikes the nearest enemy.
func send_soul(at: Vector3) -> void:
	var prey := Game.nearest_enemy(at, SOUL_REACH)
	if prey == null:
		return
	RuleFx.soul(at, prey, SOUL_TIME)
	later(SOUL_TIME, func() -> void:
		if is_instance_valid(prey) and prey.is_alive:
			prey.take_damage(SOUL_DAMAGE * player.damage_multiplier() * strength("shadow"), Vector3.ZERO, true, RuleFx.SOUL, Enemy.Element.SPIRIT))


static func _away(from: Vector3, enemy: Enemy) -> Vector3:
	var away := enemy.global_position - from
	away.y = 0.0
	return away.normalized()


# --- What the hero does and suffers --------------------------------------------------------------------------

## May he roll at all?
func can_roll() -> bool:
	return not has("mountain")


## A power has just been used.
func used_power() -> void:
	if has("overcharge"):
		_charged = true


## A roll or a dash has begun and lasts seconds.
func set_off(seconds: float) -> void:
	_weapon.set_off(seconds)
	if has("thin_air"):
		_thin_air = seconds + THIN_AIR_TIME
	if has("fleet_foot"):
		_fleet = seconds + FLEET.y
		player.set_modifier(Player.Modifier.MOVE_SPEED, "fleet_foot", FLEET.x)
	if has("slipstream"):
		leap(player.global_position, 2, player.strike_damage() * LEAP_SHARE, [])


## The share of his health he has (Windborne costs a quarter).
func health_share() -> float:
	return 0.75 if has("windborne") else 1.0


## How much farther rolls and dashes go.
func stride() -> float:
	return 1.3 if has("long_shadow") else 1.0


## What's left of a blow at the hero, struck by from (nobody: lava).
func suffered(amount: float, from: Enemy) -> float:
	if has("mountain"):
		amount *= MOUNTAIN_SHARE
	if from:
		amount *= from.might()
	if has("double_edge"):
		amount *= 1.0 + EDGE_SUFFERED
	if has("bone_skin") and player.armor <= 0.0:
		amount *= 1.0 - CoreTree.value("bone_skin")
	amount *= player.modifier(Player.Modifier.SUFFERED)
	if from:
		if has("thick_skin"):
			amount = maxf(amount - THICK_SKIN, 0.0)
		if has("ash_cloak"):
			burn(from, STEEL_BURN)
	return amount


## His health has fallen: for a moment nothing more reaches him, if Last Breath is ready.
func wounded() -> void:
	if has("last_breath") and _breath_wait <= 0.0 and player.health < player.max_health * BREATH_AT:
		_breath_wait = BREATH_EVERY
		player.stay_untouched(BREATH_TIME)
		Fx.floating_text(player.global_position + Vector3.UP * 2.4, SkillTree.title("last_breath"), RuleFx.SHADOW)


## He should be dead: once a run, the Second Dawn gives him back.
func rises_again() -> bool:
	if _dawned or not has("second_dawn"):
		return false
	_dawned = true
	return true


## What using a power costs him now in health, before it's ready again (0: it can't be used yet).
func price(seconds_missing: float) -> float:
	if not has("blood_price"):
		return 0.0
	var health := maxf(seconds_missing * PRICE_PER_SECOND, 1.0)
	return health if player.health > health + 1.0 else 0.0
