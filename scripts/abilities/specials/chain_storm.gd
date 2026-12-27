extends SpecialMove
## Chain Storm (daggers): both daggers run out of his hands on burning chains. He plants his feet and whirls them round
## him, one half a turn behind the other: whoever they pass is hit and thrown back, again and again, and a last
## lash low over the ground sends what's left reeling.

## The chains throw whatever they pass out to this share of their reach, so hard (m/s, at least and at most), and some
## of it along their own way; the lash throws it farther.
const THROW_TO := 0.82
const THROW_LEAST := 2.0
const THROW_MOST := 13.0
const LASH_THROW := 9.0
const DRAG_ALONG := 0.35
## A blade that has hit someone goes on for this long (s) before it can again: it comes round no sooner.
const ONCE_IN := 0.25
## At most so many hits of one pass throw sparks.
const SPARKS := 8

## Damage of every pass of a blade, and of its last lash, in plain strikes.
@export var damage := 0.6
@export var lash_damage := 1.4
@export var reach := 4.2

var _chains: Array[DaggerChain] = []
## When each blade last hit whom.
var _hit_at: Array[Dictionary] = [{}, {}]
var _sparks := 0
var _bitten := false


func _init() -> void:
	super(&"Chain_Storm")


func _begin() -> void:
	_hit_at = [{}, {}]
	_bitten = false
	_chains = player.chain_daggers(reach * player.area_multiplier)
	ChainStormFx.start(player, _chains)
	Audio.play("soul_chain", 1.35, -5.0)
	Audio.play("blade", 0.8)


func _end(broken: bool) -> void:
	for chain in _chains:
		if is_instance_valid(chain):
			if broken:
				chain.cut()
			else:
				chain.queue_free()
	_chains.clear()


func _go_on(_delta: float) -> void:
	var out: float = moments["out"]
	var reel: float = moments["reel"]
	if _passes(moments["lash"]):
		Audio.play("swing", 0.7)
	if _passes(reel):
		Audio.play("blade", 1.25, -5.0)
	if _before >= out and _before < reel:
		for i in _chains.size():
			_sweep(i)


## A blade has gone on round him: those it passed are hit.
func _sweep(i: int) -> void:
	var here := player.global_position
	var was := _chains[i].place_at(_before)
	var now := _chains[i].place_at(_time)
	var from := atan2(was.x, was.z)
	var turned := wrapf(atan2(now.x, now.z) - from, -0.2, TAU - 0.2)
	if turned <= 0.0:
		return
	if from < 0.0 and from + turned >= 0.0:
		# It comes round in front of him.
		_sparks = 0
		if _time < float(moments["lash"]):
			Audio.play("swing", 1.25, -5.0)
	var lash := _time >= float(moments["lash"])
	var out := Vector2(now.x, now.z).length()
	for enemy in Game.enemies_in_radius(here, out):
		var away := _away(enemy)
		if _time - float(_hit_at[i].get(enemy, -INF)) < ONCE_IN or fposmod(facing.signed_angle_to(away, Vector3.UP) - from, TAU) > turned:
			continue
		_hit_at[i][enemy] = _time
		var room := maxf(out * THROW_TO - here.distance_to(enemy.global_position), 0.0)
		var throw := clampf(sqrt(2.0 * Enemy.KNOCKBACK_DECAY * room), LASH_THROW if lash else THROW_LEAST, THROW_MOST)
		var along := Vector3(away.z, 0.0, -away.x)
		_hit(enemy, lash_damage if lash else damage, (away + along * DRAG_ALONG).normalized() * throw, lash)
		if _sparks < SPARKS:
			_sparks += 1
			ChainStormFx.hit(enemy.global_position, away, along)
		if lash and not _bitten:
			_bitten = true
			Game.shake(0.2)
			Game.hit_stop(0.035)
	if Game.breakables:
		Game.breakables.hit_cone(here, facing.rotated(Vector3.UP, from + turned * 0.5), out, turned * 0.5)
