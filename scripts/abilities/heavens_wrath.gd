extends Ability
## Heaven's Wrath (a great power): the hero raises his weapon, and a moment later a large blast falls at the aim point.
## Triple Strike: three smaller blasts in a row. Apocalypse: cooldown −15 s. Open Sky: lightning goes on striking there.

@export var damage := 225.0
@export var radius := 8.2
@export var max_cast_range := 14.0
## Time between the warning circle and the blast.
@export var delay := 0.55
@export var knockback := 12.0
## Triple Strike: each blast's damage and radius ratio, and the delay between blasts.
@export var triple_damage_ratio := 0.6
@export var triple_radius_ratio := 0.7
@export var triple_stagger := 0.18
## Open Sky: how long it lasts (s), how often a bolt falls, how hard and how far round it hits (m).
@export var open_time := 5.0
@export var open_interval := 0.3
@export var open_damage := 60.0
@export var open_splash := 1.4

## Pending blasts: {"position": Vector3, "time_left": float, "radius": float, "damage": float}
var _pending: Array[Dictionary] = []
var _open_left := 0.0
var _open_timer := 0.0
var _open_center := Vector3.ZERO


func _init() -> void:
	aimed = true
	base_cooldown = 36.0
	element = Enemy.Element.STORM


func _configure() -> void:
	if form == "b":
		base_cooldown -= 15.0


func activate() -> void:
	var offset := player.aim_point - player.global_position
	offset.y = 0.0
	var target := Game.on_ground(player.global_position + offset.limit_length(max_cast_range))
	var final_radius := radius * player.area_multiplier
	if form == "a":
		var small := final_radius * triple_radius_ratio
		for i in 3:
			var spot := target + Vector3.FORWARD.rotated(Vector3.UP, TAU * i / 3.0) * small * 0.8
			_queue(spot, small, damage * triple_damage_ratio, delay + triple_stagger * i)
	else:
		_queue(target, final_radius, damage, delay)
	var wait: float = _pending.back()["time_left"]
	player.raise_weapon(wait)
	player.face_mouse(wait)
	# A high bell rings as the heavens open.
	Audio.play("bell", 1.6, -4.0)


func _queue(at: Vector3, blast_radius: float, blast_damage: float, wait: float) -> void:
	at = Game.on_ground(at)
	_pending.append({"position": at, "time_left": wait, "radius": blast_radius, "damage": blast_damage})
	HeavensWrathFx.mark(at, blast_radius, wait)


func _tick(delta: float) -> void:
	for i in range(_pending.size() - 1, -1, -1):
		var strike := _pending[i]
		strike["time_left"] -= delta
		if strike["time_left"] <= 0.0:
			_pending.remove_at(i)
			_explode(strike["position"], strike["radius"], strike["damage"])
			if form == "c":
				_open_center = strike["position"]
				_open_left = open_time
				_open_timer = open_interval * 2.0
	if _open_left > 0.0:
		_open_left -= delta
		_open_timer -= delta
		if _open_timer <= 0.0:
			_open_timer = open_interval
			_strike_one()


## Open Sky: a lesser bolt falls on one of the enemies still there, or anywhere.
func _strike_one() -> void:
	var out := radius * player.area_multiplier
	var at := PowerFx.band_point(_open_center, Vector3.FORWARD, PI, 0.0, out)
	var targets := Game.enemies_in_radius(_open_center, out)
	if not targets.is_empty():
		at = (targets.pick_random() as Enemy).global_position
	_blast(at, open_splash, open_damage * damage_scale(), 2.0)
	HeavensWrathFx.bolt(at)
	Audio.play_at("thunder", at, randf_range(1.5, 1.9), -9.0)
	Game.shake(0.08)


func _explode(center: Vector3, blast_radius: float, blast_damage: float) -> void:
	var hit := _blast(center, blast_radius, blast_damage * damage_scale(), knockback, true)
	HeavensWrathFx.strike(center, blast_radius)
	Audio.play_at("thunder", center)
	Game.shake(0.7)
	if not hit.is_empty():
		Game.hit_stop(0.06)
