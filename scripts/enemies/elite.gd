class_name Elite
extends Enemy
## Elite: a tough enemy that hunts the hero alone and drops run loot when killed (gold and an item).
## The Hooded Stalker chases and swings like the horde and, every few seconds, steps through the
## shadows: it sinks into a pool of shadow, a warning fills on the ground where the hero is heading
## (or just behind a hero who stands still), and it rises there and strikes as the warning ends.
## While hidden it can't be hurt and powers don't find it; it can be hit as it rises, and freezing it
## then breaks the strike. It looks corrupted like a boss (CorruptedLook). Not pooled: the spawner
## sends one at a time (EnemySpawner.elite_types), and it withdraws into the shadows, without loot,
## when a boss ring gathers.

enum State { CHASE, SINK, HIDDEN, RISE, RECOVER }

## Frost Nova and the other holds keep it for only this fraction of the duration.
const FREEZE_MULTIPLIER := 0.5
## It sinks into the shadows over this long, and rises out of them this long before the strike (s).
const SINK_DURATION := 0.3
const RISE_DURATION := 0.45
## Climbing out of the shadows takes this share of RISE_DURATION; then it strikes.
const RISE_CLIMB := 0.35
## After the strike it stands still this long, open to a counterattack (s).
const RECOVERY := 0.6
## When a step isn't possible yet (the hero too close or too far), it checks again this often (s).
const STEP_RETRY := 0.4
## The light it carries in its aura color (CorruptedLook): faint, a shadow among the horde.
const LIGHT_ENERGY := 0.8

var elite_type: EliteType

var _state := State.CHASE
var _step_timer := 0.0
var _step_time := 0.0
var _recover_left := 0.0
var _spot := Vector3.ZERO
var _warning: ShaderMaterial


func spawn(enemy_type: EnemyType, at: Vector3, health_multiplier: float, rising := false) -> void:
	elite_type = enemy_type as EliteType
	super(enemy_type, at, health_multiplier, rising)
	_state = State.CHASE
	_step_timer = elite_type.step_interval
	EliteFx.arrive(at, elite_type.aura_color)


func is_great() -> bool:
	return true


## Can't be hurt, frozen or set on fire while it is in the shadows.
func is_immune() -> bool:
	return _state == State.SINK or _state == State.HIDDEN or super()


func freeze(duration: float, hold := Hold.ICE) -> void:
	if is_immune():
		return
	super(duration * FREEZE_MULTIPLIER, hold)
	# Held as it rises: the strike is broken.
	if _state == State.RISE:
		_end_step()


## Slips away into the shadows: no loot, no XP (a boss ring is gathering).
func withdraw() -> void:
	if not is_alive:
		return
	_clear_warning()
	EliteFx.arrive(global_position, elite_type.aura_color)
	vanish(false)


func _physics_process(delta: float) -> void:
	if not is_alive:
		# The corpse lies, then sinks.
		super(delta)
		return
	# Spawning paused: a boss ring is gathering (BossArena withdraws it too, at once).
	if Game.spawner and Game.spawner.paused:
		withdraw()
		return
	_update_status(delta)
	var player := Game.player
	if not is_alive or player == null:
		return
	if _state != State.HIDDEN:
		EliteFx.aura(global_position, elite_type.aura_color)
	match _state:
		State.CHASE:
			_chase(player, delta)
			_step_timer -= delta
			if _step_timer <= 0.0 and _freeze_time <= 0.0 and _rise_left <= 0.0 and _swing_left <= 0.0:
				_try_step(player)
		State.SINK, State.HIDDEN, State.RISE:
			_update_step(player, delta)
		State.RECOVER:
			if _freeze_time <= 0.0:
				_recover_left -= delta
				if _recover_left <= 0.0:
					_state = State.CHASE
					_resume_animation()


## Starts a shadow step when the hero is in range and a free spot to strike is found.
func _try_step(player: Player) -> void:
	var to_player := player.global_position - global_position
	to_player.y = 0.0
	var distance := to_player.length()
	_step_timer = STEP_RETRY
	if distance < elite_type.step_min_distance or distance > elite_type.step_max_distance:
		return
	var spot := _pick_spot(player, to_player)
	if spot == Vector3.INF:
		return
	_spot = spot
	_state = State.SINK
	_let_go()
	_step_time = 0.0
	_swing_left = 0.0
	_hit_left = 0.0
	_knockback = Vector3.ZERO
	velocity = Vector3.ZERO
	_warning = EliteFx.warn(_spot, elite_type.strike_radius, elite_type.aura_color)
	EliteFx.sink(global_position, elite_type.aura_color)
	_play(elite_type.crouch_animation, 1.0, 0.1)
	Audio.play_at("swing", global_position, 0.5, 4.0)


## Where the strike lands: ahead of a moving hero, where they'd be by then, or just behind one who
## stands still (seen from the stalker); the first of those that is solid ground, else the hero's spot.
func _pick_spot(player: Player, to_player: Vector3) -> Vector3:
	var at := player.global_position
	var moving := Vector3(player.velocity.x, 0.0, player.velocity.z)
	var lead := moving * elite_type.strike_windup * elite_type.step_lead
	var behind := to_player.normalized() * Player.BODY_RADIUS * 2.0
	var limit := Game.spawner.arena_half_size - 1.5 if Game.spawner else 1000.0
	for candidate: Vector3 in [at + lead if moving.length() > 1.0 else at + behind, at + lead * 0.5, at]:
		if absf(candidate.x) < limit and absf(candidate.z) < limit and (Game.spawner == null or Game.spawner.is_point_free(candidate)):
			return Game.on_ground(candidate)
	return Vector3.INF


## The step's course: sinking, hidden (moved to the spot meanwhile), rising, then the strike.
func _update_step(player: Player, delta: float) -> void:
	_step_time += delta
	var windup := elite_type.strike_windup
	_warning.set_shader_parameter("progress", minf(_step_time / windup, 1.0))
	EliteFx.gather(_spot, elite_type.strike_radius, elite_type.aura_color)
	var depth := BASE_HEIGHT * type.size * 1.15
	match _state:
		State.SINK:
			var sunk := minf(_step_time / SINK_DURATION, 1.0)
			_model.position.y = -depth * sunk * sunk
			if sunk >= 1.0:
				_hide_in_shadows()
		State.HIDDEN:
			if _step_time >= windup - RISE_DURATION:
				_rise(player)
		State.RISE:
			var climbed := minf((_step_time - (windup - RISE_DURATION)) / (RISE_DURATION * RISE_CLIMB), 1.0)
			_model.position.y = -depth * pow(1.0 - climbed, 2.0)
			_face(player.global_position - global_position, delta)
			if _step_time >= windup:
				_strike(player)


## Out of sight: it can't be hurt or found, doesn't block anyone, and moves to the spot.
func _hide_in_shadows() -> void:
	_state = State.HIDDEN
	_show_model(false)
	Game.enemies.erase(self)
	_shape.set_deferred("disabled", true)
	global_position = _spot
	_footing.plant(self)
	reset_physics_interpolation()


func _rise(player: Player) -> void:
	_state = State.RISE
	_show_model(true)
	if not Game.enemies.has(self):
		Game.enemies.append(self)
	_shape.set_deferred("disabled", false)
	var to_player := player.global_position - global_position
	_model.rotation.y = atan2(-to_player.x, -to_player.z)
	_play(elite_type.strike_animation, elite_type.strike_hit_time / RISE_DURATION, 0.05)
	EliteFx.rise(_spot, elite_type.aura_color)
	Audio.play_at("boss_growl", _spot, 1.5)


func _strike(player: Player) -> void:
	var offset := player.global_position - _spot
	offset.y = 0.0
	if offset.length() <= elite_type.strike_radius + Player.BODY_RADIUS:
		player.take_damage(elite_type.strike_damage, false, self)
	EliteFx.strike(_spot, elite_type.strike_radius, elite_type.aura_color)
	Audio.play_at("blade", _spot, 0.8)
	Game.shake(0.3)
	_end_step()


## The step is over (struck, or broken by a hold): it stands still for a moment, then hunts again.
func _end_step() -> void:
	_clear_warning()
	_model.position.y = 0.0
	_state = State.RECOVER
	_recover_left = RECOVERY
	_step_timer = elite_type.step_interval


func _clear_warning() -> void:
	if _warning:
		EliteFx.clear(_warning)
		_warning = null


func _show_model(shown: bool) -> void:
	_model.visible = shown
	if _blob:
		_blob.visible = shown


func _die(element := Element.STEEL, heavy := false, push := Vector3.ZERO, color := Color.WHITE) -> void:
	_clear_warning()
	_model.position.y = 0.0
	super(element, heavy, push, color)
	_drop_loot()


## Run loot where it fell: gold bursting out in heaps, and an item (its soul and health globe come
## from its type's drops, like any enemy's).
func _drop_loot() -> void:
	var director := Game.director
	if director == null:
		return
	var at := global_position
	Game.pickups.spawn_gold(at, elite_type.gold_reward + int(elite_type.gold_per_minute * Game.run_time / 60.0), 5)
	for i in elite_type.item_count:
		Game.pickups.spawn_item(at, ItemGenerator.roll_drop(ItemGenerator.Source.ELITE))
	var rune := ItemGenerator.roll_rune(ItemGenerator.Source.ELITE)
	if rune:
		Game.pickups.spawn_item(at, rune)
	director.feast()


## On top of the normal death effects: an explosion of shadow and a short hit-stop.
func _play_death() -> void:
	super()
	EliteFx.death(global_position, elite_type.aura_color)
	Audio.play("kill_heavy", 0.9)
	Game.shake(0.45)
	Game.hit_stop(0.12)


## An elite keeps its model's own parts (there's only one of it), gone bad like a boss.
func _dress(model: Node3D, enemy_type: EnemyType) -> void:
	var look := enemy_type as EliteType
	_meshes = CorruptedLook.dress(model, look.tint, look.eye_color, MODEL_BOUNDS)
	add_child(CorruptedLook.light(look.aura_color, LIGHT_ENERGY, look.size))


func _return_to_pool() -> void:
	queue_free()
