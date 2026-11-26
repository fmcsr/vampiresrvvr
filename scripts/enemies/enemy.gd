class_name Enemy
extends CharacterBody3D
## Horde enemy: walks toward the player and swings at them when close. The hit lands after a
## short windup, so stepping out of reach in time avoids it. Reused from the EnemySpawner pool.
## Types with a model show an animated KayKit character (merged into one mesh, with a blob
## shadow) that collapses when it dies and sinks into the ground before going back to the pool.
## In a boss fight it can be called into the boss ring (BossArena): it marches to its place,
## then stands guard there, can't be hurt, and strikes at the player who comes too close.

## Emitted the moment it dies (to drop an XP gem).
signal died(enemy: Enemy)
## Emitted once it has left the scene and is ready to return to the pool.
signal returned_to_pool(enemy: Enemy)

## HUNT: chases the player (the horde). MARCH: walks to its place in the boss ring and ignores
## the player. GUARD: stands still in the ring. Marching and guarding enemies can't be hurt and
## aren't in Game.enemies, so powers don't find them.
enum Role { HUNT, MARCH, GUARD }

const BASE_RADIUS := 0.4
const BASE_HEIGHT := 1.7
const CONTACT_MARGIN := 0.25
## Extra reach (m at size 1) when the swing lands: the weapon reaches past the body.
const HIT_REACH := 0.5
## After its hit lands, an enemy holds still this long before it chases again.
const SWING_RECOVERY := 0.25
const KNOCKBACK_DECAY := 30.0
const FLASH_TIME := 0.08
## The model squashes for a moment when hit.
const SQUASH_TIME := 0.12
const BURN_TICK := 0.5
const BURN_COLOR := Color(1.0, 0.55, 0.2)
## Seconds between the flames a burning enemy gives off.
const FLAME_INTERVAL := 0.14
const STATUS_SHADER := preload("res://shaders/fx/status_overlay.gdshader")
## How a held enemy looks (status_overlay.gdshader's parameters by Hold), and a burning one.
const HOLD_LOOKS := [
	{"color": Color(0.85, 0.96, 1.0), "core_color": Color(0.45, 0.7, 0.95), "base": 0.45, "rim": 0.9, "glow": 1.4, "cracks": 0.8},
	{"color": Color(1.0, 0.9, 0.6), "core_color": Color(0.3, 0.27, 0.22), "base": 0.15, "rim": 0.6, "glow": 1.2},
	{"color": Color(0.45, 0.95, 1.0), "core_color": Color(0.1, 0.35, 0.4), "base": 0.2, "rim": 1.0, "glow": 1.8},
	{"color": Color(0.6, 0.3, 1.0), "core_color": Color(0.1, 0.04, 0.16), "base": 0.25, "rim": 1.0, "glow": 1.6},
]
const BURN_LOOK := {"color": Color(1.0, 0.5, 0.12), "core_color": Color(0.12, 0.04, 0.02), "base": 0.3, "rim": 0.3,
		"glow": 2.5, "fire": 1.0}

## What holds an enemy in place (freeze()): ice, a daze, spectral chains or fear. Each looks its own way.
enum Hold { ICE, STUN, CHAINED, FEAR }
const TURN_SHARPNESS := 12.0
## Climbing out of the ground takes this long; it can be hit meanwhile but doesn't move or attack.
const RISE_TIME := 1.2
const RISE_DUST := Color(0.42, 0.36, 0.3, 0.6)
## A dead enemy lies this long, then sinks this deep into the ground over SINK_TIME.
const CORPSE_TIME := 1.3
const SINK_TIME := 0.6
const SINK_DEPTH := 0.9
## Blob shadow diameter at size 1 (m).
const BLOB_SIZE := 1.3
## Above this many enemies, each model's animation advances every other frame (staggered).
## Off-screen models don't animate at all.
const ANIMATION_CROWD := 100
const WALK_BLEND := 0.15
## Skinned models are culled by this box (model space), wide enough for a lying corpse.
const MODEL_BOUNDS := AABB(Vector3(-1.5, -0.5, -2.0), Vector3(3.0, 3.2, 4.0))
## Finding the way around walls (GameMap's navigation mesh): the way is looked up again about this
## often (s), an enemy closer than ROUTE_DIRECT_DISTANCE to its goal walks straight at it, and a
## corner counts as reached within ROUTE_CORNER_REACH (m).
const ROUTE_INTERVAL := 0.5
const ROUTE_DIRECT_DISTANCE := 4.0
const ROUTE_CORNER_REACH := 0.8
## Boss ring: walking speed to its place (m/s; faster types keep their own speed).
const MARCH_SPEED := 6.5
## Boss ring: it counts as at its place within ARRIVE_DISTANCE, and sets off again only when the
## place gets LEAVE_DISTANCE away (the ring follows the player until it closes).
const ARRIVE_DISTANCE := 0.25
const LEAVE_DISTANCE := 0.7
## A guard swings when the player comes this much closer than normal reach (m at size 1); the hit
## still lands GUARD_FOLLOW_THROUGH further out, so only stepping well back avoids it.
const GUARD_REACH := 0.55
const GUARD_FOLLOW_THROUGH := 0.3
## A guard turns to watch the player within this distance, and faces the ring's center otherwise.
const GUARD_WATCH := 4.0
## Faint glow on enemies bound to the boss ring, and the smoke they vanish in.
const BOUND_COLOR := Color(0.45, 0.25, 0.85, 0.3)
const SMOKE_COLOR := Color(0.1, 0.08, 0.12, 0.85)

var type: EnemyType
var is_alive := false
var body_radius := BASE_RADIUS
var health := 1.0
var max_health := 1.0
var role := Role.HUNT
## Its place in the boss ring (MARCH and GUARD), and the ring's center, which it faces there.
var post := Vector3.ZERO
var ring_center := Vector3.ZERO

var _knockback := Vector3.ZERO
var _attack_cooldown := 0.0
var _freeze_time := 0.0
var _burn_time := 0.0
var _burn_dps := 0.0
var _burn_tick := 0.0
var _flame_tick := 0.0
var _hold := Hold.ICE
var _flash_time := 0.0
var _squash_time := 0.0
var _rise_left := 0.0
var _swing_left := 0.0
var _hit_left := 0.0
var _dying_left := 0.0
## The type whose model is built; the spawner pools enemies per type, so it's built only once.
var _built_for: EnemyType
var _meshes: Array[GeometryInstance3D] = []
var _animation: AnimationPlayer
var _animation_delta := 0.0
var _animation_slot := 0
var _on_screen: VisibleOnScreenNotifier3D
var _blob: MeshInstance3D
var _at_post := false
## The way to the current goal: its corners, the one it heads for and time to the next lookup.
var _route := PackedVector3Array()
var _route_index := 0
var _route_timer := 0.0

static var _flash_material: StandardMaterial3D
static var _hold_materials: Array[ShaderMaterial] = []
static var _burning_material: ShaderMaterial
static var _bound_material: StandardMaterial3D
static var _blob_mesh: PlaneMesh

@onready var _shape: CollisionShape3D = $CollisionShape3D
@onready var _model: Node3D = $Model


func _ready() -> void:
	# Duplicate the shape so each enemy can set its own size.
	_shape.shape = _shape.shape.duplicate()
	_animation_slot = randi() % 2
	if _flash_material == null:
		_flash_material = _make_overlay(Color(1.0, 1.0, 1.0, 0.9))
		for look: Dictionary in HOLD_LOOKS:
			_hold_materials.append(_status_material(look))
		_burning_material = _status_material(BURN_LOOK)
		_bound_material = _make_overlay(BOUND_COLOR)
		_blob_mesh = _make_blob_mesh()


## Builds the type's model up front (the spawner does this for its pools).
func prepare(enemy_type: EnemyType) -> void:
	if _built_for != enemy_type:
		_build(enemy_type)


## Called when taken from the pool: applies the type and activates the enemy in the scene.
## rising: it climbs out of the ground first (siege waves, summons).
func spawn(enemy_type: EnemyType, at: Vector3, health_multiplier: float, rising := false) -> void:
	prepare(enemy_type)
	type = enemy_type
	max_health = type.max_health * health_multiplier
	health = max_health
	body_radius = BASE_RADIUS * type.size
	var capsule := _shape.shape as CapsuleShape3D
	capsule.radius = body_radius
	capsule.height = BASE_HEIGHT * type.size
	_shape.position.y = capsule.height * 0.5
	_shape.set_deferred("disabled", false)
	_model.scale = Vector3.ONE * type.size
	_model.position = Vector3.ZERO
	_knockback = Vector3.ZERO
	_attack_cooldown = 0.0
	_freeze_time = 0.0
	_burn_time = 0.0
	_burn_dps = 0.0
	_flash_time = 0.0
	_squash_time = 0.0
	_swing_left = 0.0
	_hit_left = 0.0
	_dying_left = 0.0
	_rise_left = RISE_TIME if rising and _animation else 0.0
	role = Role.HUNT
	_at_post = false
	_route.clear()
	# Spread the horde's lookups over time.
	_route_timer = randf() * ROUTE_INTERVAL
	_refresh_material()
	global_position = at
	velocity = Vector3.ZERO
	is_alive = true
	visible = true
	process_mode = Node.PROCESS_MODE_INHERIT
	if Game.player:
		var to_player := Game.player.global_position - at
		_model.rotation.y = atan2(-to_player.x, -to_player.z)
	if _blob:
		_blob.scale = Vector3.ONE * BLOB_SIZE * type.size
	if _animation:
		if rising:
			var clip := _animation.get_animation(type.rise_animation)
			_play(type.rise_animation, clip.length / RISE_TIME, 0.0)
			Fx.burst(&"dust", at, RISE_DUST, 0.5)
		else:
			_play_walk(0.0)
			# Out of step with the rest of the horde.
			_animation.seek(randf() * _animation.current_animation_length, true)
	reset_physics_interpolation()
	Game.enemies.append(self)


## Moved back near the player when it falls too far behind (or into its place in a boss ring).
func relocate(at: Vector3) -> void:
	global_position = at
	_knockback = Vector3.ZERO
	_route.clear()
	_route_timer = 0.0
	reset_physics_interpolation()


## Boss ring: stops hunting and heads for its place (post) in the ring, paying the player no
## attention. center: the ring's center, which it faces once there.
func march_to(at: Vector3, center: Vector3) -> void:
	_bind_to_ring(at, center, Role.MARCH)
	if _rise_left <= 0.0:
		_resume_animation()


## Boss ring: stands still at its place until the boss dies, striking at the player who comes
## within reach. It stays where it is if it's already close to its place.
func stand_guard(at: Vector3, center: Vector3) -> void:
	_bind_to_ring(at, center, Role.GUARD)
	if Vector2(global_position.x - at.x, global_position.z - at.z).length() > LEAVE_DISTANCE:
		relocate(at)
	var inward := center - global_position
	_model.rotation.y = atan2(-inward.x, -inward.z)
	if _rise_left <= 0.0:
		_resume_animation()


## Boss ring: the boss is dead, so the guard crumbles and drops its XP like any other kill.
func crumble() -> void:
	if not is_alive:
		return
	role = Role.HUNT
	_die()


## Disappears in a puff of smoke without dying: no XP and no kill (the boss ring had no place for it).
func vanish(smoke := true) -> void:
	if not is_alive:
		return
	is_alive = false
	role = Role.HUNT
	Game.enemies.erase(self)
	if smoke:
		Fx.burst(&"smoke", global_position + Vector3.UP * (0.8 * type.size), SMOKE_COLOR, 0.45)
	_shape.set_deferred("disabled", true)
	_return_to_pool.call_deferred()


## Can't be hurt, frozen or set on fire right now (bound to the boss ring).
func is_immune() -> bool:
	return role != Role.HUNT


## True while its model is inside the camera's view (always false without a model).
func is_on_screen() -> bool:
	return _on_screen != null and _on_screen.is_on_screen()


func _bind_to_ring(at: Vector3, center: Vector3, new_role: Role) -> void:
	role = new_role
	post = at
	ring_center = center
	Game.enemies.erase(self)
	_at_post = false
	_knockback = Vector3.ZERO
	_freeze_time = 0.0
	_burn_time = 0.0
	_burn_dps = 0.0
	_flash_time = 0.0
	_swing_left = 0.0
	_hit_left = 0.0
	velocity = Vector3.ZERO
	# Shows the bound glow (the role is set above).
	_refresh_material()


func _physics_process(delta: float) -> void:
	if _dying_left > 0.0:
		_update_status(delta)
		_update_dying(delta)
		return
	if not is_alive:
		return
	_update_status(delta)
	var player := Game.player
	if not is_alive or player == null:
		return
	match role:
		Role.HUNT:
			_chase(player, delta)
		Role.MARCH:
			_march(delta)
		Role.GUARD:
			_guard(player, delta)


## Advances the model's animation while it's on screen; in a big crowd only every other frame,
## half the models at a time. Time spent off screen is caught up in one step.
func _process(delta: float) -> void:
	if _animation == null or _freeze_time > 0.0:
		return
	_animation_delta += delta
	if not _on_screen.is_on_screen():
		return
	if Game.enemies.size() <= ANIMATION_CROWD or (Engine.get_process_frames() + _animation_slot) % 2 == 0:
		_animation.advance(_animation_delta)
		_animation_delta = 0.0


## Walks toward the player; in reach, swings at them (the hit lands after the windup).
func _chase(player: Player, delta: float) -> void:
	var to_player := player.global_position - global_position
	to_player.y = 0.0
	var distance := to_player.length()
	var direction := _heading_to(player.global_position, distance, delta)
	var is_frozen := _freeze_time > 0.0
	var holds_still := is_frozen or _rise_left > 0.0 or _swing_left > 0.0
	velocity = (Vector3.ZERO if holds_still else direction * type.move_speed) + _knockback
	_knockback = _knockback.move_toward(Vector3.ZERO, KNOCKBACK_DECAY * delta)
	move_and_slide()
	if absf(global_position.y) > 0.001:
		global_position.y = 0.0
	if is_frozen or _rise_left > 0.0:
		return
	_face(direction, delta)
	_attack_cooldown -= delta
	if _swing_left > 0.0:
		_update_swing(player, distance, delta, _reach() + HIT_REACH * type.size)
	elif _attack_cooldown <= 0.0 and distance <= _reach():
		_start_swing()


## Boss ring, before it closes: walks to its place, which moves along with the player.
func _march(delta: float) -> void:
	if _rise_left > 0.0:
		return
	var offset := post - global_position
	offset.y = 0.0
	var distance := offset.length()
	if _at_post and distance > LEAVE_DISTANCE:
		_at_post = false
		_resume_animation()
	elif not _at_post and distance <= ARRIVE_DISTANCE:
		_at_post = true
		_resume_animation()
	if _at_post:
		_face(ring_center - global_position, delta)
		return
	var direction := _heading_to(post, distance, delta)
	velocity = direction * minf(_march_speed(), distance / delta)
	move_and_slide()
	if absf(global_position.y) > 0.001:
		global_position.y = 0.0
	_face(direction, delta)


## Which way to walk to reach goal (distance away on the ground): straight at it when it's close or
## nothing stands between, else toward the next corner of the way around the walls.
func _heading_to(goal: Vector3, distance: float, delta: float) -> Vector3:
	var target := goal
	if Game.map and distance > ROUTE_DIRECT_DISTANCE:
		_route_timer -= delta
		if _route_timer <= 0.0:
			_route_timer = ROUTE_INTERVAL * randf_range(0.8, 1.2)
			_route = Game.map.find_path(global_position, goal)
			_route_index = 1
		while _route_index < _route.size() - 1 and _flat_distance_to(_route[_route_index]) <= ROUTE_CORNER_REACH:
			_route_index += 1
		# The last leg follows the goal itself, which may have moved since the lookup.
		if _route_index < _route.size() - 1:
			target = _route[_route_index]
	else:
		_route.clear()
	var offset := target - global_position
	offset.y = 0.0
	return offset.normalized() if offset.length_squared() > 0.000001 else Vector3.ZERO


func _flat_distance_to(point: Vector3) -> float:
	return Vector2(point.x - global_position.x, point.z - global_position.z).length()


## Boss ring, closed: holds its place and swings at the player when they come within reach.
func _guard(player: Player, delta: float) -> void:
	if _rise_left > 0.0:
		return
	var to_player := player.global_position - global_position
	to_player.y = 0.0
	var distance := to_player.length()
	_face(to_player if distance < GUARD_WATCH else ring_center - global_position, delta)
	_attack_cooldown -= delta
	var reach := _reach() + GUARD_REACH * type.size
	if _swing_left > 0.0:
		_update_swing(player, distance, delta, reach + GUARD_FOLLOW_THROUGH * type.size)
	elif _attack_cooldown <= 0.0 and distance <= reach:
		_start_swing()


## Turns the model smoothly towards direction (on the ground plane).
func _face(direction: Vector3, delta: float) -> void:
	if Vector2(direction.x, direction.z).length_squared() > 0.0001:
		_model.rotation.y = lerp_angle(_model.rotation.y, atan2(-direction.x, -direction.z), 1.0 - exp(-TURN_SHARPNESS * delta))


func _start_swing() -> void:
	_attack_cooldown = type.attack_interval
	_hit_left = type.attack_windup
	_swing_left = type.attack_windup + SWING_RECOVERY
	_play(type.attack_animation, type.attack_hit_time / type.attack_windup, 0.08)


## landing_reach: the hit lands if the player is still this close when the windup ends.
func _update_swing(player: Player, distance: float, delta: float, landing_reach: float) -> void:
	if _hit_left > 0.0:
		_hit_left -= delta
		if _hit_left <= 0.0 and distance <= landing_reach:
			player.take_damage(type.contact_damage)
			# Bone Shield (Enhanced): enemies that hit a shielded player take damage.
			if player.thorns_damage > 0.0:
				take_damage(player.thorns_damage, Vector3.ZERO, true, SkillLibrary.color("bone_shield"))
				if not is_alive:
					return
	_swing_left -= delta
	if _swing_left <= 0.0:
		_resume_animation()


## Distance between centers at which it starts a swing.
func _reach() -> float:
	return body_radius + Player.BODY_RADIUS + CONTACT_MARGIN


func _march_speed() -> float:
	return maxf(type.move_speed, MARCH_SPEED)


## color tints the damage number (the source's color; white for the Sword Swing).
func take_damage(amount: float, knockback := Vector3.ZERO, flash := true, color := Color.WHITE) -> void:
	if not is_alive or is_immune():
		return
	if _freeze_time > 0.0:
		amount *= 1.0 + Game.player.frozen_damage_bonus
	health -= amount
	if Game.damage_numbers:
		Game.damage_numbers.add(self, amount, color)
	if knockback != Vector3.ZERO:
		_knockback += knockback * (1.0 - type.knockback_resistance)
	if flash:
		_flash_time = FLASH_TIME
		_squash_time = SQUASH_TIME
		_refresh_material()
	if health <= 0.0:
		_die()


## Frozen enemies stop in place; a swing in progress is lost. hold is what holds them, for the look.
func freeze(duration: float, hold := Hold.ICE) -> void:
	if is_immune():
		return
	_freeze_time = maxf(_freeze_time, duration)
	_hold = hold
	_swing_left = 0.0
	_hit_left = 0.0
	_refresh_material()


func apply_burn(damage_per_second: float, duration: float) -> void:
	if is_immune():
		return
	_burn_dps = maxf(_burn_dps, damage_per_second)
	_burn_time = maxf(_burn_time, duration)
	_refresh_material()


func _update_status(delta: float) -> void:
	if _flash_time > 0.0:
		_flash_time -= delta
		if _flash_time <= 0.0:
			_refresh_material()
	if _squash_time > 0.0:
		_squash_time = maxf(_squash_time - delta, 0.0)
		var squash := _squash_time / SQUASH_TIME
		_model.scale = Vector3(1.0 + 0.22 * squash, 1.0 - 0.18 * squash, 1.0 + 0.22 * squash) * type.size
	if _freeze_time > 0.0:
		_freeze_time -= delta
		if _freeze_time <= 0.0:
			_refresh_material()
			if _rise_left <= 0.0:
				_resume_animation()
	elif _rise_left > 0.0:
		_rise_left -= delta
		if _rise_left <= 0.0:
			_resume_animation()
	if _burn_time > 0.0:
		_burn_time -= delta
		_flame_tick -= delta
		if _flame_tick <= 0.0:
			_flame_tick = FLAME_INTERVAL
			var size := type.size if type else 1.0
			PowerFx.node().emit(&"fire", global_position + PowerFx.jitter(0.25 * size), Vector2(0.75, 1.0) * size,
					Vector3.UP * 0.6, 0.45, randf_range(-0.5, 0.5))
		_burn_tick -= delta
		if _burn_tick <= 0.0:
			_burn_tick = BURN_TICK
			take_damage(_burn_dps * BURN_TICK, Vector3.ZERO, false, BURN_COLOR)
		if _burn_time <= 0.0:
			_burn_dps = 0.0
			_refresh_material()


## Status tints go on top of the model: hit flash, then frozen, then burning, then the boss
## ring's bound glow.
func _refresh_material() -> void:
	var overlay: Material = null
	if _flash_time > 0.0:
		overlay = _flash_material
	elif _freeze_time > 0.0:
		overlay = _hold_materials[_hold]
	elif _burn_time > 0.0:
		overlay = _burning_material
	elif role != Role.HUNT:
		overlay = _bound_material
	for mesh in _meshes:
		if mesh.material_overlay != overlay:
			mesh.material_overlay = overlay


func _die() -> void:
	is_alive = false
	Game.enemies.erase(self)
	Game.kills += 1
	_play_death()
	died.emit(self)
	if _animation:
		_start_dying()
	else:
		# The body can't be removed during a physics query; return to the pool at the end of the frame.
		_return_to_pool.call_deferred()


## Death sound and particles from the type; big enemies also kick up dust.
func _play_death() -> void:
	var center := global_position + Vector3.UP * (0.8 * type.size)
	Fx.burst(type.death_burst, center, type.death_color, clampf(0.6 * type.size, 0.4, 1.0))
	if type.size >= 1.4:
		Fx.burst(&"dust", global_position, Color(0.45, 0.4, 0.35, 0.6))
	Audio.play_at(type.death_sound, global_position)


## The model collapses and stays as a corpse that nothing collides with.
func _start_dying() -> void:
	_dying_left = CORPSE_TIME + SINK_TIME
	_freeze_time = 0.0
	_burn_time = 0.0
	_burn_dps = 0.0
	_rise_left = 0.0
	_swing_left = 0.0
	_hit_left = 0.0
	_refresh_material()
	_shape.set_deferred("disabled", true)
	_play(type.death_animation, 1.0, 0.05)


func _update_dying(delta: float) -> void:
	_dying_left -= delta
	# The killing blow still pushes the corpse.
	if _knockback != Vector3.ZERO:
		global_position += _knockback * delta
		_knockback = _knockback.move_toward(Vector3.ZERO, KNOCKBACK_DECAY * delta)
	if _dying_left < SINK_TIME:
		var sunk := 1.0 - maxf(_dying_left, 0.0) / SINK_TIME
		_model.position.y = -SINK_DEPTH * type.size * sunk
		_blob.scale = Vector3.ONE * BLOB_SIZE * type.size * (1.0 - sunk)
	if _dying_left <= 0.0:
		_return_to_pool()


func _return_to_pool() -> void:
	visible = false
	process_mode = Node.PROCESS_MODE_DISABLED
	returned_to_pool.emit(self)


func _play(animation: StringName, speed: float, blend: float) -> void:
	if _animation:
		_animation.play(animation, blend, speed)


## The walk cycle, sped up or slowed down to match the ground speed.
func _play_walk(blend := WALK_BLEND) -> void:
	var cycle_speed := type.walk_cycle_speed * type.model_scale * type.size
	var ground_speed := _march_speed() if role == Role.MARCH else type.move_speed
	_play(type.walk_animation, clampf(ground_speed / cycle_speed, 0.5, 2.0), blend)


## Back to what it was doing after a swing, a freeze or climbing out of the ground: walking, or
## the guard stance once it stands in its place in a boss ring.
func _resume_animation(blend := WALK_BLEND) -> void:
	if role == Role.GUARD or (role == Role.MARCH and _at_post):
		_play(type.guard_animation, 1.0, blend)
	else:
		_play_walk(blend)


## Shows the type's KayKit model (dressed by _dress), animated by hand, with a blob shadow
## underneath. Types without a model keep the scene's meshes, tinted with the type's color.
func _build(enemy_type: EnemyType) -> void:
	_built_for = enemy_type
	if enemy_type.model == null:
		var body := _model.get_node_or_null("Body") as MeshInstance3D
		if body:
			body.material_override = enemy_type.get_material()
			_meshes = [body]
		return
	var model := enemy_type.model.instantiate() as Node3D
	# KayKit models face +Z; the enemy's forward is -Z.
	model.rotation.y = PI
	model.scale = Vector3.ONE * enemy_type.model_scale
	_model.add_child(model)
	_dress(model, enemy_type)
	_animation = model.get_node("AnimationPlayer") as AnimationPlayer
	_animation.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	_loop(enemy_type.walk_animation)
	_loop(enemy_type.guard_animation)
	_on_screen = VisibleOnScreenNotifier3D.new()
	_on_screen.aabb = MODEL_BOUNDS
	model.add_child(_on_screen)
	_blob = MeshInstance3D.new()
	_blob.mesh = _blob_mesh
	_blob.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_blob.position.y = 0.03
	add_child(_blob)


## Makes a clip of the model repeat (if the model has it).
func _loop(clip: StringName) -> void:
	if _animation.has_animation(clip):
		_animation.get_animation(clip).loop_mode = Animation.LOOP_LINEAR


## The horde's look: the model's parts and weapons merged into one mesh (shared by every enemy
## of the type), with no shadow of its own unless the type asks for one.
func _dress(model: Node3D, enemy_type: EnemyType) -> void:
	var skeleton := model.get_node("Rig/Skeleton3D") as Skeleton3D
	var parts: Array[MeshInstance3D] = []
	for child in skeleton.get_children():
		if child is MeshInstance3D:
			parts.append(child)
	var mesh := MeshInstance3D.new()
	mesh.mesh = enemy_type.get_mesh(parts)
	mesh.skin = parts[0].skin
	# A new MeshInstance3D isn't bound to any skeleton; this one is its parent.
	mesh.skeleton = NodePath("..")
	mesh.custom_aabb = MODEL_BOUNDS
	mesh.cast_shadow = (GeometryInstance3D.SHADOW_CASTING_SETTING_ON if enemy_type.casts_shadow
			else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF)
	for part in parts:
		part.free()
	skeleton.add_child(mesh)
	_meshes = [mesh]


static func _status_material(look: Dictionary) -> ShaderMaterial:
	var material := ShaderMaterial.new()
	material.shader = STATUS_SHADER
	material.set_shader_parameter("noise", PowerFx.noise_texture())
	material.set_shader_parameter("cells", PowerFx.cells_texture())
	for key: String in look:
		material.set_shader_parameter(key, look[key])
	return material


static func _make_overlay(color: Color) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	material.albedo_color = color
	return material


## A soft dark disc lying on the ground.
static func _make_blob_mesh() -> PlaneMesh:
	var texture := GradientTexture2D.new()
	texture.fill = GradientTexture2D.FILL_RADIAL
	texture.fill_from = Vector2(0.5, 0.5)
	texture.fill_to = Vector2(0.5, 0.0)
	var gradient := Gradient.new()
	gradient.set_color(0, Color(0.0, 0.0, 0.0, 0.55))
	gradient.set_color(1, Color(0.0, 0.0, 0.0, 0.0))
	texture.gradient = gradient
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.albedo_texture = texture
	var mesh := PlaneMesh.new()
	mesh.size = Vector2.ONE
	mesh.material = material
	return mesh
