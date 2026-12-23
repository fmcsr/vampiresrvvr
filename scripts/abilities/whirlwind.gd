extends Ability
## Whirlwind: the hero plants his feet, his weapon turns into a burning blade on a chain, and he whirls it
## round him: whatever it passes is hit and thrown back, turn after turn, and a low last lash sends
## what's left staggering. He can't walk while he does; a roll or a dash breaks it off. Enhanced: two more
## turns. Relentless March: he can walk, slowly. Blood Storm: every hit restores health.

const SLOW_SOURCE := "whirlwind"
## The last lash, as a share of a turn's damage.
const LASH_DAMAGE := 1.5
## The chain throws whatever it passes out to this share of its reach, just hard enough (m/s, at least and at
## most), and some of it along its own way.
const THROW_TO := 0.82
const THROW_LEAST := 4.5
const THROW_MOST := 13.0
const DRAG_ALONG := 0.35
## At most this many hits of a turn throw sparks.
const SPARKS := 10

@export var damage := 27.0
## Out to the chain's blade (m).
@export var radius := 4.4
## How often the chain goes round between the throw and the last lash.
@export var turns := 4
@export var slow_multiplier := 0.5
@export var heal_per_hit := 0.5

var _chain: ChainBlade
## How far round (radians) the chain has struck already.
var _struck := 0.0
## Where the chain was when it last hit each enemy.
var _hit_at: Dictionary[Enemy, float] = {}
var _sparks := 0
## The last lash has begun, has hit someone, and is over.
var _lashing := false
var _bitten := false
var _finished := false


func _init() -> void:
	base_cooldown = 7.0


func _configure() -> void:
	if enhanced:
		turns += 2


## With both feet on the ground, and one whirl at a time, however short the cooldown.
func try_activate() -> bool:
	return _hands_free() and super()


func activate() -> void:
	_chain = player.start_whirl(radius * player.area_multiplier, turns, choice == "a")
	_struck = -INF
	_hit_at.clear()
	_lashing = false
	_bitten = false
	_finished = false
	WhirlwindFx.whirl(player, _chain, choice == "b")
	if choice == "a":
		player.set_modifier(Player.Modifier.MOVE_SPEED, SLOW_SOURCE, slow_multiplier)
	Audio.play("blade", 0.8)
	Audio.play("soul_chain", 1.35, -5.0)


func _tick(_delta: float) -> void:
	if _chain == null:
		return
	if not is_instance_valid(_chain) or _chain.is_queued_for_deletion():
		# Over, or broken off.
		_chain = null
		player.clear_modifier(Player.Modifier.MOVE_SPEED, SLOW_SOURCE)
		return
	var now := _chain.turned
	if _struck == -INF:
		if _chain.is_out:
			_struck = now
		return
	if _finished or now <= _struck:
		return
	if _chain.is_lash and not _lashing:
		_lashing = true
		_sparks = 0
		Audio.play("swing", 0.7)
	elif not _lashing and floorf(now / TAU) > floorf(_struck / TAU):
		# It comes round in front of him again.
		_sparks = 0
		Audio.play("swing", 1.2, -3.0)
	_sweep(_struck, now)
	_struck = now
	if _lashing and not _chain.is_lash:
		_finished = true
		Audio.play("blade", 1.25, -5.0)


## The chain has gone from one place round the hero to another: everyone it passed is hit, once a turn.
func _sweep(from: float, to: float) -> void:
	var center := player.global_position
	var reach := _chain.reach * _chain.out
	var ahead := _chain.global_basis.z
	var hits := 0
	for enemy in Game.enemies_in_radius(center, reach):
		var out := enemy.global_position - center
		out.y = 0.0
		var at := ahead.signed_angle_to(out, Vector3.UP) if out.length_squared() > 0.0001 else from
		if fposmod(at - from, TAU) > to - from or to - float(_hit_at.get(enemy, -INF)) < PI:
			continue
		_hit_at[enemy] = to
		var throw := clampf(sqrt(2.0 * Enemy.KNOCKBACK_DECAY * maxf(reach * THROW_TO - out.length(), 0.0)), THROW_LEAST, THROW_MOST)
		out = out.normalized()
		enemy.take_damage(damage * damage_scale() * (LASH_DAMAGE if _lashing else 1.0),
				(out + Vector3(out.z, 0.0, -out.x) * DRAG_ALONG).normalized() * throw, true, color, element, _lashing)
		hits += 1
		if _sparks < SPARKS:
			_sparks += 1
			WhirlwindFx.hit(player, enemy.global_position, choice == "b")
	if Game.breakables:
		var middle := ahead.rotated(Vector3.UP, (from + to) * 0.5)
		Game.breakables.hit_cone(center, middle, reach, (to - from) * 0.5)
	if hits == 0:
		return
	if choice == "b":
		player.heal(heal_per_hit * hits)
	if _lashing and not _bitten:
		_bitten = true
		Game.shake(0.2)
		Game.hit_stop(0.035)
