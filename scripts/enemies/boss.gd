class_name Boss
extends Enemy
## Boss: chases like a horde enemy and, in between, uses telegraphed special attacks (ground slam,
## charge, skeleton summon, arrow volley). Not pooled; freed once its corpse has sunk. It enters
## the fight by climbing out of the ground inside the boss ring (BossArena), unhurt until it
## stands. Bosses come from art/blender/bosses.py (two adventurers and a skeleton king on the
## hero's rig), enlarged and gone bad: darkened, with glowing eyes, a light and rising wisps in their
## aura color.

enum State { CHASE, WINDUP, CHARGE, RECOVER }

## Frost Nova freezes bosses for only this fraction of the duration.
const FREEZE_MULTIPLIER := 0.25
const SLAM_COLOR := Color(1.0, 0.3, 0.2)
const CHARGE_COLOR := Color(1.0, 0.55, 0.2)
const SUMMON_COLOR := Color(0.7, 0.5, 1.0)
const VOLLEY_COLOR := Color(0.5, 0.95, 0.55)
const SUMMON_WINDUP := 0.8
const SUMMON_RADIUS := 4.0
## After a special attack it stands still this long while the strike plays out (s).
const RECOVERY := 0.45
## A volley is shot into the sky this long after the aiming starts (s).
const VOLLEY_RELEASE := 0.35
## Rising out of the ground: it climbs over this share of the time, then stands and roars.
const EMERGE_CLIMB := 0.5
## Wisps in its aura color rise from it this often (s).
const WISP_INTERVAL := 0.45
## The light it carries in its aura color (CorruptedLook).
const LIGHT_ENERGY := 3.0

var boss_type: BossType

var _state := State.CHASE
var _special_timer := 0.0
var _windup_left := 0.0
var _recover_left := 0.0
var _pending_attack := &""
var _attack_count := 0
var _charge_direction := Vector3.ZERO
var _charge_time_left := 0.0
var _charge_hit := false
var _volley_targets: Array[Vector3] = []
## 0: aiming, 1: shot into the sky, 2: arrows falling.
var _volley_stage := 0
var _emerge_time := 0.0
var _emerge_left := 0.0
var _roared := false
var _wisp_left := 0.0


func spawn(enemy_type: EnemyType, at: Vector3, health_multiplier: float, rising := false) -> void:
	boss_type = enemy_type as BossType
	super(enemy_type, at, health_multiplier, rising)
	# Terraces are no more than steps to it.
	collision_mask &= ~GroundField.LEDGE_LAYER
	_state = State.CHASE
	_special_timer = boss_type.special_interval


func freeze(duration: float, hold := Hold.ICE) -> void:
	super(duration * FREEZE_MULTIPLIER, hold)


## Climbs out of the ground over duration; it can't be hurt or act meanwhile, and roars once it stands.
func emerge(duration: float) -> void:
	_emerge_time = duration
	_emerge_left = duration
	_roared = false
	_model.position.y = -_emerge_depth()
	_play(boss_type.rise_animation, 1.0, 0.0)


func is_great() -> bool:
	return true


func _strides() -> bool:
	return true


func is_immune() -> bool:
	return _emerge_left > 0.0 or super()


func _physics_process(delta: float) -> void:
	if not is_alive:
		# The corpse lies, then sinks.
		super(delta)
		return
	_update_aura(delta)
	if _emerge_left > 0.0:
		_update_emerge(delta)
		return
	_update_status(delta)
	var player := Game.player
	if not is_alive or player == null or _freeze_time > 0.0:
		return
	match _state:
		State.CHASE:
			_chase(player, delta)
			_special_timer -= delta
			if _special_timer <= 0.0 and _swing_left <= 0.0:
				_begin_special(player)
		State.WINDUP:
			_windup_left -= delta
			if _pending_attack == &"volley":
				_update_volley(player, delta)
			if _windup_left <= 0.0:
				_execute_special(player)
		State.CHARGE:
			_update_charge(player, delta)
		State.RECOVER:
			_recover_left -= delta
			if _recover_left <= 0.0:
				_state = State.CHASE
				_resume_animation()


## Picks an attack and draws its warning on the ground; the attack lands when the warning ends.
func _begin_special(player: Player) -> void:
	_attack_count += 1
	var to_player := player.global_position - global_position
	to_player.y = 0.0
	if boss_type.summon_count > 0 and _attack_count % 3 == 0:
		_pending_attack = &"summon"
		_windup_left = SUMMON_WINDUP
		Audio.play_at("boss_summon", global_position)
		_play(boss_type.summon_animation, 1.0, 0.15)
	elif boss_type.volley_count > 0 and _attack_count % 3 != 0:
		_pending_attack = &"volley"
		_windup_left = boss_type.volley_windup
		_volley_stage = 0
		_aim_volley(player)
		Audio.play_at("boss_growl", global_position, 1.15)
		_play(boss_type.volley_aim_animation, 1.0, 0.15)
	elif boss_type.volley_count == 0 and to_player.length() <= boss_type.slam_radius + 1.0:
		_pending_attack = &"slam"
		_windup_left = boss_type.slam_windup
		Audio.play_at("boss_growl", global_position)
		_play(boss_type.slam_animation, boss_type.slam_hit_time / _windup_left, 0.1)
	else:
		_pending_attack = &"charge"
		_windup_left = boss_type.charge_windup
		_charge_direction = to_player.normalized()
		_model.rotation.y = atan2(-_charge_direction.x, -_charge_direction.z)
		Audio.play_at("boss_growl", global_position, 0.85)
		_play(boss_type.charge_windup_animation, 1.0, 0.15)
	_state = State.WINDUP
	_warn()


## The warning on the ground for the rest of the windup.
func _warn() -> void:
	match _pending_attack:
		&"summon":
			BossFx.summon_mark(global_position, SUMMON_RADIUS + 1.0, SUMMON_COLOR, _windup_left)
		&"slam":
			BossFx.warn(global_position, boss_type.slam_radius, SLAM_COLOR, _windup_left)
		&"charge":
			BossFx.warn_lane(global_position, _charge_direction, boss_type.charge_distance, body_radius * 2.0, CHARGE_COLOR, _windup_left)
		&"volley":
			for spot in _volley_targets:
				BossFx.warn(spot, boss_type.volley_radius, VOLLEY_COLOR, _windup_left)


## Time stood still while it wound up, and the warning ran out meanwhile (StillTime): it's drawn again.
func warn_again() -> void:
	if _state == State.WINDUP and _windup_left > 0.0:
		_warn()


## Chooses where the arrows will fall: one circle on the player, the rest scattered around them.
func _aim_volley(player: Player) -> void:
	_volley_targets.clear()
	var around := player.global_position
	for i in boss_type.volley_count:
		var spot := around
		if i > 0:
			var angle := randf() * TAU
			spot += Vector3(cos(angle), 0.0, sin(angle)) * boss_type.volley_spread * sqrt(randf())
		_volley_targets.append(Game.on_ground(spot))


## Aims at the player, shoots into the sky, and the arrows start falling just in time to land
## as the warning ends.
func _update_volley(player: Player, delta: float) -> void:
	_face(player.global_position - global_position, delta)
	if _volley_stage == 0 and _windup_left <= boss_type.volley_windup - VOLLEY_RELEASE:
		_volley_stage = 1
		_play(boss_type.volley_shoot_animation, 1.0, 0.05)
		Audio.play_at("swing", global_position, 0.6, 6.0)
	elif _volley_stage == 1 and _windup_left <= Fx.VOLLEY_DROP_TIME:
		_volley_stage = 2
		for spot in _volley_targets:
			Fx.arrow_rain(spot, boss_type.volley_radius, VOLLEY_COLOR)


func _execute_special(player: Player) -> void:
	match _pending_attack:
		&"slam":
			var offset := player.global_position - global_position
			offset.y = 0.0
			if offset.length() <= boss_type.slam_radius + Player.BODY_RADIUS:
				player.take_damage(boss_type.slam_damage, false, self)
			BossFx.slam(global_position, boss_type.slam_radius, SLAM_COLOR)
			Audio.play_at("slam", global_position, 0.7)
			Game.shake(0.5)
			_end_special()
		&"charge":
			_state = State.CHARGE
			_charge_time_left = boss_type.charge_distance / boss_type.charge_speed
			_charge_hit = false
			# Don't get stuck on its own horde while charging.
			collision_mask &= ~Player.ENEMY_COLLISION_BIT
			BossFx.charge_start(global_position, _charge_direction)
			Audio.play_at("swing", global_position, 0.45, 10.0)
			_play(boss_type.charge_animation, 2.0, 0.1)
		&"summon":
			Game.spawner.spawn_ring(global_position, boss_type.summon_count, SUMMON_RADIUS)
			BossFx.summon(global_position, SUMMON_RADIUS, SUMMON_COLOR)
			Game.shake(0.3)
			_end_special()
		&"volley":
			var hit := false
			for spot in _volley_targets:
				var offset := player.global_position - spot
				offset.y = 0.0
				hit = hit or offset.length() <= boss_type.volley_radius + Player.BODY_RADIUS
			# Overlapping circles still hit only once.
			for spot in _volley_targets:
				BossFx.volley_impact(spot, boss_type.volley_radius, VOLLEY_COLOR)
			if hit:
				player.take_damage(boss_type.volley_damage, false, self)
			Audio.play_at("sword_drop", _volley_targets[0], 0.8)
			Game.shake(0.25)
			_end_special()


func _update_charge(player: Player, delta: float) -> void:
	_charge_time_left -= delta
	velocity = _charge_direction * boss_type.charge_speed
	move_and_slide()
	_stand(delta)
	BossFx.charge_step(global_position, _charge_direction)
	var offset := player.global_position - global_position
	offset.y = 0.0
	if not _charge_hit and offset.length() <= body_radius + Player.BODY_RADIUS + 0.4:
		_charge_hit = true
		player.take_damage(boss_type.charge_damage, false, self)
		Game.shake(0.4)
	# A wall (the boss ring's too) or a pillar stops it.
	var blocked := get_real_velocity().length() < boss_type.charge_speed * 0.3
	if _charge_time_left <= 0.0 or _charge_hit or blocked:
		collision_mask |= Player.ENEMY_COLLISION_BIT
		_end_special()


## The strike plays out while it stands still for a moment, then it chases again.
func _end_special() -> void:
	_pending_attack = &""
	_special_timer = boss_type.special_interval
	_recover_left = RECOVERY
	_state = State.RECOVER


func _update_emerge(delta: float) -> void:
	_emerge_left = maxf(_emerge_left - delta, 0.0)
	var climbed := minf((1.0 - _emerge_left / _emerge_time) / EMERGE_CLIMB, 1.0)
	_model.position.y = -_emerge_depth() * pow(1.0 - climbed, 2.0)
	if Game.player:
		_face(Game.player.global_position - global_position, delta)
	if climbed >= 1.0 and not _roared:
		_roared = true
		var roar := _animation.get_animation(boss_type.roar_animation)
		_play(boss_type.roar_animation, roar.length / maxf(_emerge_left, 0.1), 0.15)
		Audio.play("boss_roar")
		Game.shake(0.5)
		Game.announce("%s has awakened!" % boss_type.display_name)
	if _emerge_left <= 0.0:
		_model.position.y = 0.0
		_resume_animation()


## How deep the model starts below the ground: all of it is hidden.
func _emerge_depth() -> float:
	return BASE_HEIGHT * type.size * 1.15


func _update_aura(delta: float) -> void:
	_wisp_left -= delta
	if _wisp_left <= 0.0:
		_wisp_left = WISP_INTERVAL
		Fx.burst(&"wisps", global_position + Vector3.UP * (0.6 * type.size), boss_type.aura_color, 0.35)


## On top of the normal death effects: a big burst, a roar and a moment of slow motion.
func _play_death() -> void:
	super()
	BossFx.death(global_position, type.size / 2.0, boss_type.aura_color, type.death_color)
	Audio.play("boss_roar", 0.75)
	Audio.play("kill_heavy", 0.8)
	Game.shake(0.8)
	Game.hit_stop(0.9, 0.25)


func _build(enemy_type: EnemyType) -> void:
	super(enemy_type)
	var look := enemy_type as BossType
	_loop(look.rise_animation)
	_loop(look.charge_animation)


## A boss keeps its model's own parts (there's only one of it). It looks corrupted: darkened, with
## glowing eyes and a light in its aura color.
func _dress(model: Node3D, enemy_type: EnemyType) -> void:
	var look := enemy_type as BossType
	_meshes = CorruptedLook.dress(model, look.tint, look.eye_color, MODEL_BOUNDS)
	add_child(CorruptedLook.light(look.aura_color, LIGHT_ENERGY, look.size))


func _return_to_pool() -> void:
	queue_free()
