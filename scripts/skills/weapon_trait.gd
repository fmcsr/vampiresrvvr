class_name WeaponTrait
extends RefCounted
## What the kind of weapon in the hero's hand does besides cutting (WeaponLibrary.KINDS has each one's name and numbers).
## SkillRules asks it and tells it what happens, as it does with the skill tree's own rules.

## What its bonuses to the hero go by among his modifiers.
const SOURCE := "weapon"
## How many of those it hits twice give off sparks the second time.
const SPARKING := 3

var _rules: SkillRules
var _player: Player
var _base := ""
var _kind: Dictionary = {}
## How often in a row, and how long (s) that still counts.
var _count := 0
var _left := 0.0


func _init(rules: SkillRules, player: Player) -> void:
	_rules = rules
	_player = player


## A weapon of this kind is in his hand now.
func take_up(base: String) -> void:
	if base == _base:
		return
	_base = base
	_kind = WeaponLibrary.KINDS[base]
	_count = 0
	_left = 0.0
	_player.clear_modifier(Player.Modifier.ATTACK_SPEED, SOURCE)
	_player.clear_modifier(Player.Modifier.MOVE_SPEED, SOURCE)
	if base == "Hatchets":
		_player.set_modifier(Player.Modifier.MOVE_SPEED, SOURCE, 1.0 + _share())


func tick(delta: float) -> void:
	if _left <= 0.0:
		return
	_left -= delta
	if _left <= 0.0:
		_count = 0
		_player.clear_modifier(Player.Modifier.ATTACK_SPEED, SOURCE)


func _share() -> float:
	return _kind["share"]


func _seconds() -> float:
	return _kind["seconds"]


## How much sooner (s) the special move is ready.
func sooner() -> float:
	return _seconds() if _base == "Sword" else 0.0


## Does every strike land like a finisher's?
func strikes_heavy() -> bool:
	return _base == "Greatsword"


## What a strike of the chain about to land on so many enemies is worth.
func strike_share(finisher: bool, count: int) -> float:
	match _base:
		"Broadsword":
			return 1.0 + minf(_share() * count, _kind["most"])
		"Falchion":
			return 1.0 + _share() if finisher else 1.0
		"Estoc":
			return 1.0 + _share() if count == 1 else 1.0
		"Kukris":
			return 1.0 + minf(_share() * _count, _kind["most"])
	return 1.0


## What a hit of the weapon is worth against that enemy, in a strike or in the special move.
func toward(enemy: Enemy) -> float:
	var more := false
	match _base:
		"Headsman":
			more = enemy.health < enemy.max_health * 0.5
		"Crowbills":
			more = enemy.is_great()
		"Seaxes":
			more = enemy.health >= enemy.max_health
		"Pike":
			more = _player.global_position.distance_to(enemy.global_position) > float(_kind["distance"])
		"Stilettos":
			if randf() < _share():
				TraitFx.pierced(enemy.global_position)
				return float(_kind["times"])
	return 1.0 + _share() if more else 1.0


## The weapon has hit enemy, who still stands.
func touched(enemy: Enemy) -> void:
	match _base:
		"Flamberge":
			enemy.wound(float(_kind["wound"]) * _player.damage_multiplier(), _seconds(), TraitFx.CRACKS)
		"Fangs":
			enemy.wound(float(_kind["wound"]) * _player.damage_multiplier(), _seconds(), TraitFx.VENOM)
		"Cleavers":
			enemy.lay_open(_seconds(), 1.0 + _share())
		"Spear":
			enemy.slow(_seconds(), 1.0 - _share())


## A strike of the chain has landed on hit (maybe on nobody), for damage each.
func struck(hit: Array[Enemy], damage: float, finisher: bool, direction: Vector3, reach: float) -> void:
	if finisher and _base == "Crescents":
		_rules.later(0.05, _rules.send_wave.bind(_player.global_position, direction, reach, damage * _share(), hit.duplicate()))
	if hit.is_empty():
		return
	match _base:
		"Daggers":
			_player.special.hurry(_seconds())
		"Kukris":
			_count += 1
			_left = _seconds()
		"Twinbits":
			if randf() < _share():
				_rules.later(0.12, _land_again.bind(hit.duplicate(), damage))
		"Axes", "Trident", "Halberd":
			if finisher:
				for enemy in hit:
					if not enemy.is_alive:
						continue
					if _base == "Halberd":
						enemy.knock_down(_seconds(), _player.global_position)
					else:
						enemy.freeze(_seconds(), Enemy.Hold.STUN)


## Both Edges: the other edge comes round.
func _land_again(hit: Array[Enemy], damage: float) -> void:
	var landed := 0
	for enemy: Enemy in hit:
		if not is_instance_valid(enemy) or not enemy.is_alive:
			continue
		var away := enemy.global_position - _player.global_position
		away.y = 0.0
		if landed < SPARKING:
			SwordSwingFx.hit(enemy.global_position, "Axe", away.normalized(), true, _player.weapon_burns)
		landed += 1
		enemy.take_damage(damage, away.normalized() * 3.0, true, Color.WHITE, Enemy.Element.STEEL)
	if landed > 0:
		TraitFx.second_cut(_player)
		Audio.play("hit", 1.15)


## An enemy has died.
func fallen(at: Vector3) -> void:
	match _base:
		"Saber":
			_count = mini(_count + 1, _kind["times"])
			_left = _seconds()
			_player.set_modifier(Player.Modifier.ATTACK_SPEED, SOURCE, 1.0 + _share() * _count)
		"Sickles":
			if _player.health < _player.max_health:
				_player.heal(_kind["heal"])
				RuleFx.feast(at, _player, 1)
		"Warscythe":
			if randf() < _share():
				_rules.later(0.12, _rules.send_soul.bind(at))


## A roll or a dash has begun and lasts so long (s).
func set_off(seconds: float) -> void:
	if _base == "Glaive":
		_left = seconds + _seconds()
		_player.set_modifier(Player.Modifier.ATTACK_SPEED, SOURCE, 1.0 + _share())
