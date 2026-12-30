class_name Enemy
extends CharacterBody3D
## Horde enemy: walks toward the player and swings at them when close. The hit lands after a
## short windup, so stepping out of reach in time avoids it. Reused from the EnemySpawner pool.
## Types with a model show an animated character (merged into one mesh, with a blob shadow). Every
## blow jolts it; a heavy one makes it reel, and a quake knocks it off its feet. When it dies its body
## falls the way the blow would have it (DeathFx), or, without that, it plays a death and sinks into the
## ground.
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
## What a blow is made of: steel (blades and bare force), fire, ice, spirit (chains, shadows) or storm
## (lightning).
enum Element { STEEL, FIRE, ICE, SPIRIT, STORM }

const BASE_RADIUS := 0.4
const BASE_HEIGHT := 1.7
const CONTACT_MARGIN := 0.25
## Extra reach (m at size 1) when the swing lands: the weapon reaches past the body.
const HIT_REACH := 0.5
## After its hit lands, an enemy holds still this long before it chases again.
const SWING_RECOVERY := 0.25
const KNOCKBACK_DECAY := 30.0
const FLASH_TIME := 0.08
## Light that catches its edges for a moment, so its shape and bones still show: its color, and how much
## of it falls on what faces the camera.
const FLASH := preload("res://shaders/fx/hit_flash.gdshader")
const FLASH_COLOR := Color(1.0, 0.86, 0.7, 0.24)
const FLASH_INSIDE := 0.02
## A blow bends the upper body away from it, over the walk, which goes on: these bones by so much
## (radians) at the height of it, over this long (s). A heavy blow that doesn't stop it bends it more.
const FLINCH_TIME := 0.3
const FLINCH_BONES := {&"spine_02": 0.5, &"neck_01": 0.24, &"Head": 0.36}
const HEAVY_FLINCH := 1.5
## A heavy blow drives those it stops back at least this fast (m/s, less their resistance).
const STAGGER_PUSH := 7.5
const BURN_TICK := 0.5
const BURN_COLOR := Color(1.0, 0.55, 0.2)
## Seconds between the flames a burning enemy gives off.
const FLAME_INTERVAL := 0.14
const STATUS_SHADER := preload("res://shaders/fx/status_overlay.gdshader")
## How a held enemy looks (status_overlay.gdshader's parameters by Hold), and a burning one.
const HOLD_LOOKS := [
	{"color": Color(0.85, 0.96, 1.0), "core_color": Color(0.45, 0.7, 0.95), "base": 0.45, "rim": 0.9, "glow": 1.4, "cracks": 0.8},
	{"color": Color(1.0, 0.9, 0.6), "core_color": Color(0.3, 0.27, 0.22), "base": 0.15, "rim": 0.6, "glow": 1.2},
	{"color": Color(0.4, 0.95, 0.6), "core_color": Color(0.05, 0.22, 0.13), "base": 0.25, "rim": 0.8, "glow": 1.2},
	{"color": Color(0.6, 0.3, 1.0), "core_color": Color(0.1, 0.04, 0.16), "base": 0.25, "rim": 1.0, "glow": 1.6},
]
const BURN_LOOK := {"color": Color(1.0, 0.5, 0.12), "core_color": Color(0.12, 0.04, 0.02), "base": 0.3, "rim": 0.3,
		"glow": 2.5, "fire": 1.0}

## What holds an enemy in place (freeze()): ice, a daze, spectral chains or fear. Each looks its own way; one that flees
## (flee()) looks afraid too.
enum Hold { ICE, STUN, CHAINED, FEAR }
const TURN_SHARPNESS := 12.0
## Weakened (weaken()), it does this much of its damage.
const WEAKENED := 0.67
## Fleeing, it runs this much faster than it comes.
const FLIGHT_SPEED := 1.15
## Climbing out of the ground takes this long; it can be hit meanwhile but doesn't move or attack.
const RISE_TIME := 1.2
const RISE_DUST := Color(0.42, 0.36, 0.3, 0.6)
## Knocked off its feet, it falls on its back this fast (s) and takes this long to get up again; the rest
## of the time it lies there.
const FALL_TIME := 0.45
const GET_UP_TIME := 0.7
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
## Climbing a terrace's side: how fast (m/s) it goes up and then on over the edge, how close (m) it must be to begin, and
## how far (radians) its body leans up along the wall.
const CLIMB_SPEED := 2.1
const CLIMB_OVER_SPEED := 3.5
const CLIMB_REACH := 2.6
const CLIMB_LEAN := 1.05
## Knocked down over an edge by a blow at least this hard (m/s), it falls on its back for so long (s) and is hurt: this
## share of its health for every metre.
const THROWN := 2.0
const FALL_DOWN_TIME := 1.6
const FALL_DAMAGE := 0.14
const FALL_COLOR := Color(0.85, 0.78, 0.68)
## Boss ring: walking speed to its place (m/s; faster types keep their own speed).
const MARCH_SPEED := 6.5
## Boss ring: it counts as at its place within ARRIVE_DISTANCE, and sets off again only when the
## place gets LEAVE_DISTANCE away (the ring follows the player until it closes).
const ARRIVE_DISTANCE := 0.25
const LEAVE_DISTANCE := 0.7
## Once the ring has closed, each shuffles the rest of the way (m/s), so that whoever touches the ring is in reach.
const SETTLE_SPEED := 0.6
## A guard swings when the player comes this much closer than normal reach (m at size 1); the hit
## still lands GUARD_FOLLOW_THROUGH further out, so only stepping well back avoids it.
const GUARD_REACH := 0.55
const GUARD_FOLLOW_THROUGH := 0.3
## A guard turns to watch the player within this distance, and faces the ring's center otherwise.
const GUARD_WATCH := 4.0
## Enemies bound to the boss ring: a dark cover edged in purple light. And the smoke they vanish in.
const BOUND_LOOK := {"color": Color(0.5, 0.27, 1.0), "core_color": Color(0.1, 0.05, 0.2), "base": 0.12, "rim": 1.0, "glow": 1.3}
const SMOKE_COLOR := Color(0.1, 0.08, 0.12, 0.85)

## A bone that bends when it flinches.
class Joint:
	var bone := 0
	var angle := 0.0
	## Turns a direction in the skeleton's space into the bone's parent's (in the rest pose).
	var into_parent := Basis.IDENTITY


var type: EnemyType
var is_alive := false
var body_radius := BASE_RADIUS
var health := 1.0
var max_health := 1.0
var role := Role.HUNT
## Its place in the boss ring (MARCH and GUARD), and the ring's center, which it faces there.
var post := Vector3.ZERO
var ring_center := Vector3.ZERO
## Let go rather than killed (the boss's ring guards, when it falls).
var is_dismissed := false

var _knockback := Vector3.ZERO
var _attack_cooldown := 0.0
var _freeze_time := 0.0
var _burn_time := 0.0
var _burn_dps := 0.0
var _burn_tick := 0.0
var _flame_tick := 0.0
var _hold := Hold.ICE
var _flash_time := 0.0
var _flinch_left := 0.0
var _flinch_strength := 0.0
## What the flinch turns around, in the skeleton's space, and the bones' poses under it (by bone index).
var _flinch_axis := Vector3.RIGHT
var _unbent: Dictionary[int, Quaternion] = {}
var _flinch_joints: Array[Joint] = []
var _stagger_left := 0.0
## Where the last blow came from, seen from here.
var _blow_from := Vector3.FORWARD
var _rise_left := 0.0
## Knocked down: how long (s) until it's back on its feet, and whether it's getting up already.
var _down_left := 0.0
var _gets_up := false
## How long (s) its blows are weaker, and it runs from the hero.
var _weak_left := 0.0
var _flee_left := 0.0
## A wound that goes on hurting (wound()): how long (s), how much each second, in which color.
var _wound_time := 0.0
var _wound_dps := 0.0
var _wound_tick := 0.0
var _wound_color := Color.WHITE
## How long (s) it's laid open, taking so many times the damage, and slowed down to such a share of its pace.
var _open_left := 0.0
var _openness := 1.0
var _slow_left := 0.0
var _slowness := 1.0
var _swing_left := 0.0
var _hit_left := 0.0
var _dying_left := 0.0
## The type whose model is built; the spawner pools enemies per type, so it's built only once.
var _built_for: EnemyType
var _meshes: Array[GeometryInstance3D] = []
## Which of its type's looks and walks it has.
var _look := 0
var _walk := &""
var _walk_cycle_speed := 1.0
var _skeleton: Skeleton3D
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
## Nothing one would have to climb lies between it and its goal.
var _is_open := true
var _footing := Footing.new()
## The last time it left the ground, a blow sent it over the edge.
var _was_thrown := false
## Climbing: how high (m) up it is, how high the wall is (0: it isn't climbing), where it began and which way up is.
var _climbed := 0.0
var _climb_rise := 0.0
var _climb_foot := Vector3.ZERO
var _climb_way := Vector3.ZERO

## Counts the enemies dressed, so the looks and walks take turns.
static var _looks_given := 0
static var _flash_material: ShaderMaterial
static var _hold_materials: Array[ShaderMaterial] = []
static var _burning_material: ShaderMaterial
static var _bound_material: ShaderMaterial
static var _blob_mesh: PlaneMesh

@onready var _shape: CollisionShape3D = $CollisionShape3D
@onready var _model: Node3D = $Model


func _ready() -> void:
	# Duplicate the shape so each enemy can set its own size.
	_shape.shape = _shape.shape.duplicate()
	_animation_slot = randi() % 2
	if _flash_material == null:
		_flash_material = ShaderMaterial.new()
		_flash_material.shader = FLASH
		_flash_material.set_shader_parameter("color", FLASH_COLOR)
		_flash_material.set_shader_parameter("inside", FLASH_INSIDE)
		for look: Dictionary in HOLD_LOOKS:
			_hold_materials.append(_status_material(look))
		_burning_material = _status_material(BURN_LOOK)
		_bound_material = _status_material(BOUND_LOOK)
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
	_model.rotation.x = 0.0
	_climb_rise = 0.0
	_was_thrown = false
	_knockback = Vector3.ZERO
	_attack_cooldown = 0.0
	_freeze_time = 0.0
	_burn_time = 0.0
	_burn_dps = 0.0
	_flash_time = 0.0
	_flinch_left = 0.0
	_unbent.clear()
	_stagger_left = 0.0
	_down_left = 0.0
	_weak_left = 0.0
	_flee_left = 0.0
	_wound_time = 0.0
	_open_left = 0.0
	_slow_left = 0.0
	_swing_left = 0.0
	_hit_left = 0.0
	_dying_left = 0.0
	is_dismissed = false
	_rise_left = RISE_TIME if rising and _animation else 0.0
	role = Role.HUNT
	_at_post = false
	_route.clear()
	# Spread the horde's lookups over time.
	_route_timer = randf() * ROUTE_INTERVAL
	_refresh_material()
	global_position = at
	_footing.plant(self)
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
	_let_go()
	global_position = at
	_footing.plant(self)
	_model.position.y = 0.0
	_knockback = Vector3.ZERO
	_route.clear()
	_route_timer = 0.0
	reset_physics_interpolation()


## Boss ring: stops hunting and heads for its place (post) in the ring, paying the player no
## attention. center: the ring's center, which it faces once there.
func march_to(at: Vector3, center: Vector3) -> void:
	_let_go()
	_bind_to_ring(at, center, Role.MARCH)
	if _rise_left <= 0.0:
		_resume_animation()


## Boss ring: stands still at its place until the boss dies, striking at the player who comes
## within reach. If it's already close to its place, it only shuffles onto it.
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
	is_dismissed = true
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
	_stagger_left = 0.0
	_down_left = 0.0
	_flee_left = 0.0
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
## half the models at a time (one that flinches moves in every frame). Time spent off screen is caught
## up in one step. The dead hold still until their body is taken (DeathFx).
func _process(delta: float) -> void:
	if _animation == null or _freeze_time > 0.0 or not (is_alive or _dying_left > 0.0):
		return
	_animation_delta += delta
	var flinches := _flinch_left > 0.0
	_flinch_left = maxf(_flinch_left - delta, 0.0)
	if not _on_screen.is_on_screen():
		return
	if flinches or Game.enemies.size() <= ANIMATION_CROWD or (Engine.get_process_frames() + _animation_slot) % 2 == 0:
		# Back to where the clip had them, for bones it doesn't move.
		for bone: int in _unbent:
			_skeleton.set_bone_pose_rotation(bone, _unbent[bone])
		_unbent.clear()
		_animation.advance(_animation_delta)
		_animation_delta = 0.0
		if _flinch_left > 0.0:
			_bend_from_blow()


## Bends the upper body away from the blow it flinches from, on top of the clip's pose: fast into it,
## slower back.
func _bend_from_blow() -> void:
	var bend := _flinch_strength * sin(pow(1.0 - _flinch_left / FLINCH_TIME, 0.45) * PI)
	for joint in _flinch_joints:
		var pose := _skeleton.get_bone_pose_rotation(joint.bone)
		_unbent[joint.bone] = pose
		_skeleton.set_bone_pose_rotation(joint.bone, Quaternion(joint.into_parent * _flinch_axis, joint.angle * bend) * pose)


## Walks toward the player; in reach, swings at them (the hit lands after the windup).
func _chase(player: Player, delta: float) -> void:
	var to_player := player.global_position - global_position
	to_player.y = 0.0
	var distance := to_player.length()
	var is_frozen := _freeze_time > 0.0
	var is_down := _rise_left > 0.0 or _down_left > 0.0
	var flees := _flee_left > 0.0
	if _climb_rise > 0.0:
		if is_down or _stagger_left > 0.0 or flees:
			_let_go()
		elif is_frozen:
			return
		else:
			_climb(delta)
			return
	var direction := _heading_to(player.global_position, distance, delta)
	var holds_still := is_frozen or is_down or _swing_left > 0.0 or _stagger_left > 0.0
	if flees:
		direction = -to_player.normalized() * FLIGHT_SPEED
	velocity = (Vector3.ZERO if holds_still else direction * type.move_speed * pace() * player.rules.pace(distance)) + _knockback
	_knockback = _knockback.move_toward(Vector3.ZERO, KNOCKBACK_DECAY * delta)
	move_and_slide()
	_stand(delta)
	if is_frozen or is_down or not is_alive:
		return
	if _stagger_left > 0.0:
		_face(_blow_from, delta)
		return
	_face(direction, delta)
	_attack_cooldown -= delta
	if flees:
		return
	# From below or above, the hero is farther away than he looks.
	distance = Vector2(distance, player.global_position.y - global_position.y).length()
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
	_stand(delta)
	_face(direction, delta)


## Which way to walk to reach goal (distance away on the ground): straight at it when it's close and there's nothing to
## climb between, else toward the next corner of the way around the walls and up the stairs. One that climbs begins to
## where its way goes up a terrace's side.
func _heading_to(goal: Vector3, distance: float, delta: float) -> Vector3:
	var target := goal
	_route_timer -= delta
	var looks := _route_timer <= 0.0
	if looks:
		_route_timer = ROUTE_INTERVAL * randf_range(0.8, 1.2)
		_is_open = _strides() or Game.is_open(global_position, goal)
	if Game.map and (distance > ROUTE_DIRECT_DISTANCE or not _is_open):
		if looks:
			_route = Game.map.find_path(global_position, goal, type.climbs or _strides())
			_route_index = 1
		while _route_index < _route.size() - 1 and _flat_distance_to(_route[_route_index]) <= ROUTE_CORNER_REACH:
			_route_index += 1
		# The last leg follows the goal itself, which may have moved since the lookup.
		if _route_index < _route.size() - 1:
			target = _route[_route_index]
			if type.climbs and not _strides():
				_try_climb(target)
	else:
		_route.clear()
	var offset := target - global_position
	offset.y = 0.0
	return offset.normalized() if offset.length_squared() > 0.000001 else Vector3.ZERO


## So big that it walks up and down the terraces as if they were steps (a boss).
func _strides() -> bool:
	return false


## Keeps it on the ground, or lets it fall to it.
func _stand(delta: float) -> void:
	var lift := _footing.lift
	var landed := _footing.step(self, delta)
	if lift == 0.0 and _footing.lift == 0.0 and not landed:
		return
	if lift <= 0.0 and _footing.is_falling():
		_was_thrown = _knockback.length() > THROWN
	_model.position.y = _footing.lift
	if landed and _footing.fell >= Player.LANDING:
		_land(_footing.fell)


## It has come down from somewhere: on its feet, or on its back if a blow sent it over the edge.
func _land(height: float) -> void:
	PowerFx.node().puff_ring(&"dust", global_position, 0.3, 4, Vector2(0.4, 0.8) * type.size, 1.4, Vector2(0.3, 0.5), PowerFx.PALE)
	if not _was_thrown or is_great():
		return
	_was_thrown = false
	take_damage(max_health * FALL_DAMAGE * height, Vector3.ZERO, false, FALL_COLOR)
	if is_alive:
		knock_down(FALL_DOWN_TIME, global_position + _blow_from)


## Its way goes up the side of a terrace to top: it begins to climb once it's at the foot.
func _try_climb(top: Vector3) -> void:
	var rise := Game.ground_height(top) - global_position.y
	if rise <= GroundField.STEP or _footing.lift != 0.0 or _flat_distance_to(top) > CLIMB_REACH or Game.is_open(global_position, top):
		return
	var way := top - global_position
	way.y = 0.0
	var far := way.length()
	way = way.normalized()
	var at := 0.0
	while at < far and Game.ground_height(global_position + way * at) - global_position.y <= GroundField.STEP:
		at += 0.1
	if at > body_radius + 0.45:
		return
	_climb_rise = rise
	_climbed = 0.0
	_climb_way = way
	_climb_foot = global_position + way * maxf(at - body_radius * 0.8, 0.0)
	_swing_left = 0.0
	_hit_left = 0.0
	velocity = Vector3.ZERO


## Up the wall, then over its edge.
func _climb(delta: float) -> void:
	_knockback = Vector3.ZERO
	var on := Vector3.ZERO
	if _climbed < _climb_rise:
		_climbed = minf(_climbed + CLIMB_SPEED * delta, _climb_rise)
		on = _climb_foot - global_position
		on.y = 0.0
		on = on.limit_length(CLIMB_OVER_SPEED * delta)
	else:
		on = _climb_way * CLIMB_OVER_SPEED * delta
	var foot := _climb_foot.y
	global_position += on
	_footing.carry(self, foot + _climbed)
	_model.position.y = _footing.lift
	_face(_climb_way, delta)
	var lean := CLIMB_LEAN if _climbed < _climb_rise else 0.0
	_model.rotation.x = lerpf(_model.rotation.x, lean, 1.0 - exp(-14.0 * delta))
	if _climbed >= _climb_rise and (absf(_footing.lift) < 0.05 or _flat_distance_to(_climb_foot) > body_radius + 0.9):
		_let_go()


## Off the wall: standing on top of it, or falling.
func _let_go() -> void:
	if _climb_rise <= 0.0:
		return
	_climb_rise = 0.0
	_model.rotation.x = 0.0
	_route_timer = 0.0


func _flat_distance_to(point: Vector3) -> float:
	return Vector2(point.x - global_position.x, point.z - global_position.z).length()


## Boss ring, closed: holds its place and swings at the player when they come within reach.
func _guard(player: Player, delta: float) -> void:
	if _rise_left > 0.0:
		return
	if not _at_post:
		var place := Vector3(post.x, global_position.y, post.z)
		global_position = global_position.move_toward(place, SETTLE_SPEED * delta)
		_footing.plant(self)
		_at_post = _flat_distance_to(post) < 0.01
	var to_player := player.global_position - global_position
	to_player.y = 0.0
	var distance := Vector2(to_player.length(), player.global_position.y - global_position.y).length()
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
			player.take_damage(type.contact_damage, false, self)
	_swing_left -= delta
	if _swing_left <= 0.0:
		_resume_animation()


## Distance between centers at which it starts a swing.
func _reach() -> float:
	return body_radius + Player.BODY_RADIUS + CONTACT_MARGIN


func _march_speed() -> float:
	return maxf(type.move_speed, MARCH_SPEED)


## color tints the damage number (the source's color; white for the Sword Swing). element: what the
## blow is made of, which shows in the way it dies; heavy: a finisher or a crushing power, which makes
## it reel. flash: it feels the blow (a burn's slow damage doesn't jolt it).
func take_damage(amount: float, knockback := Vector3.ZERO, flash := true, color := Color.WHITE,
		element := Element.STEEL, heavy := false) -> void:
	if not is_alive or is_immune():
		return
	if _freeze_time > 0.0:
		amount *= 1.0 + Game.player.frozen_damage_bonus
	if amount > 0.0:
		amount = Game.player.rules.toward(self, amount, element, flash)
	if Game.still:
		Game.still.hold(self, amount, knockback, color, element, heavy)
		return
	suffer(amount, knockback, flash, color, element, heavy)


## A blow lands, worth just this much (see take_damage(), which reckons what it's worth).
func suffer(amount: float, knockback: Vector3, flash: bool, color: Color, element: Element, heavy: bool) -> void:
	if amount > 0.0:
		Game.enemy_struck.emit(self, minf(amount, health))
	health -= amount
	if Game.damage_numbers:
		Game.damage_numbers.add(self, amount, color)
	if knockback != Vector3.ZERO:
		_knockback += knockback * (1.0 - type.knockback_resistance)
	if health <= 0.0:
		_die(element, heavy, knockback, color)
		return
	if flash:
		_flash_time = FLASH_TIME
		_refresh_material()
		_reel(knockback, heavy)


## Feels a blow: its upper body jolts away from it while it walks on; a heavy one stops it, throws it
## back and leaves it reeling (EnemyType.stagger_time). What holds it frozen holds it still.
func _reel(knockback: Vector3, heavy: bool) -> void:
	if _freeze_time > 0.0 or _down_left > 0.0:
		return
	var away := Vector3(knockback.x, 0.0, knockback.z)
	# Without a push it still comes from somewhere: the player.
	if away.length_squared() < 0.01 and Game.player:
		away = global_position - Game.player.global_position
		away.y = 0.0
	if away.length_squared() < 0.0001:
		return
	away = away.normalized()
	_blow_from = -away
	if heavy and type.stagger_time > 0.0 and _rise_left <= 0.0:
		_stagger_left = type.stagger_time
		_swing_left = 0.0
		_hit_left = 0.0
		var push := STAGGER_PUSH * (1.0 - type.knockback_resistance)
		if _knockback.length() < push:
			_knockback = away * push
		if _animation:
			_play(type.stagger_animation, _animation.get_animation(type.stagger_animation).length / type.stagger_time, 0.04)
			# Hit again while it reels: from the start.
			_animation.seek(0.0)
	elif _skeleton and type.flinch > 0.0:
		_flinch_left = FLINCH_TIME
		_flinch_strength = type.flinch * (HEAVY_FLINCH if heavy else 1.0) * randf_range(0.85, 1.15)
		_flinch_axis = (_skeleton.global_basis.orthonormalized().inverse() * Vector3.UP.cross(away)).normalized()


## On its way up a wall.
func is_climbing() -> bool:
	return _climb_rise > 0.0


## Reeling from a heavy blow.
func is_staggered() -> bool:
	return _stagger_left > 0.0


## Shaken off its feet by a quake (or a blow) from `from`: it falls on its back, lies there and gets up
## again, seconds in all. A kind that can't fall is only dazed that long.
func knock_down(seconds: float, from: Vector3) -> void:
	if not is_alive or is_immune() or _rise_left > 0.0:
		return
	if _animation == null or type.flung_animation == &"":
		freeze(seconds, Hold.STUN)
		return
	var lies := _down_left > GET_UP_TIME
	_down_left = maxf(maxf(seconds, FALL_TIME + GET_UP_TIME), _down_left)
	if lies:
		return
	_gets_up = false
	_stagger_left = 0.0
	_flinch_left = 0.0
	_swing_left = 0.0
	_hit_left = 0.0
	# It falls away from the blow, so it faces where that came from.
	_blow_from = Vector3(from.x - global_position.x, 0.0, from.z - global_position.z)
	if _blow_from.length_squared() > 0.0001:
		_model.rotation.y = atan2(-_blow_from.x, -_blow_from.z)
	_play(type.flung_animation, _animation.get_animation(type.flung_animation).length / FALL_TIME * randf_range(0.9, 1.1), 0.06)
	_animation.seek(0.0)
	Game.player.rules.knocked_down(self)


## Lying on the ground after a fall, or getting up from it.
func is_down() -> bool:
	return _down_left > 0.0


## Frozen enemies stop in place; a swing in progress is lost. hold is what holds them, for the look.
func freeze(duration: float, hold := Hold.ICE) -> void:
	if is_immune():
		return
	_freeze_time = maxf(_freeze_time, duration)
	_hold = hold
	_stagger_left = 0.0
	_swing_left = 0.0
	_hit_left = 0.0
	_refresh_material()


## The ice around it breaks.
func thaw() -> void:
	_freeze_time = 0.0
	_refresh_material()
	if _rise_left <= 0.0 and _down_left <= 0.0:
		_resume_animation()


func is_frozen() -> bool:
	return _freeze_time > 0.0 and _hold == Hold.ICE


## Held by ice or chains.
func is_bound() -> bool:
	return _freeze_time > 0.0 and (_hold == Hold.ICE or _hold == Hold.CHAINED)


## Something keeps it from moving.
func is_held() -> bool:
	return _freeze_time > 0.0 or _down_left > 0.0


func is_burning() -> bool:
	return _burn_time > 0.0


## A boss or an elite.
func is_great() -> bool:
	return false


## The share of its damage it does now.
func might() -> float:
	return WEAKENED if _weak_left > 0.0 else 1.0


func weaken(seconds: float) -> void:
	_weak_left = maxf(_weak_left, seconds)


## It runs from the hero for seconds; a great one only stands aghast for a moment.
func flee(seconds: float) -> void:
	if is_immune():
		return
	if is_great():
		freeze(seconds * 0.4, Hold.FEAR)
		return
	_flee_left = maxf(_flee_left, seconds)
	_swing_left = 0.0
	_hit_left = 0.0
	_resume_animation()
	_refresh_material()


## Something eats on at it, whatever it does: so much damage a second for so long.
func wound(damage_per_second: float, seconds: float, color: Color) -> void:
	if is_immune():
		return
	if _wound_time <= 0.0:
		_wound_tick = BURN_TICK
		_wound_dps = 0.0
	_wound_dps = maxf(_wound_dps, damage_per_second)
	_wound_time = maxf(_wound_time, seconds)
	_wound_color = color


func is_wounded() -> bool:
	return _wound_time > 0.0


## Hacked open: for seconds everything does so many times its damage to it.
func lay_open(seconds: float, times: float) -> void:
	if is_immune():
		return
	if _open_left <= 0.0:
		TraitFx.opened(global_position)
	_open_left = maxf(_open_left, seconds)
	_openness = times


## How many times its damage a blow does to it now.
func openness() -> float:
	return _openness if _open_left > 0.0 else 1.0


## It walks at such a share of its pace for seconds.
func slow(seconds: float, share: float) -> void:
	if is_immune():
		return
	_slow_left = maxf(_slow_left, seconds)
	_slowness = share


## The share of its pace it walks at now.
func pace() -> float:
	return _slowness if _slow_left > 0.0 else 1.0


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
	_weak_left = maxf(_weak_left - delta, 0.0)
	_open_left = maxf(_open_left - delta, 0.0)
	_slow_left = maxf(_slow_left - delta, 0.0)
	if _wound_time > 0.0:
		_wound_time -= delta
		_wound_tick -= delta
		if _wound_tick <= 0.0:
			_wound_tick += BURN_TICK
			TraitFx.festers(global_position, _wound_color)
			take_damage(_wound_dps * BURN_TICK, Vector3.ZERO, false, _wound_color)
			if not is_alive:
				return
	if _flee_left > 0.0:
		_flee_left -= delta
		if _flee_left <= 0.0:
			_refresh_material()
	if _stagger_left > 0.0:
		_stagger_left -= delta
		if _stagger_left <= 0.0:
			_resume_animation()
	if _freeze_time > 0.0:
		_freeze_time -= delta
		if _freeze_time <= 0.0:
			_refresh_material()
			if _rise_left <= 0.0 and _down_left <= 0.0:
				_resume_animation()
	elif _rise_left > 0.0:
		_rise_left -= delta
		if _rise_left <= 0.0:
			_resume_animation()
	elif _down_left > 0.0:
		_down_left -= delta
		if _down_left <= 0.0:
			_resume_animation()
		elif not _gets_up and _down_left <= GET_UP_TIME:
			_gets_up = true
			_play(type.rise_animation, _animation.get_animation(type.rise_animation).length / GET_UP_TIME, 0.18)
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
			take_damage(_burn_dps * BURN_TICK, Vector3.ZERO, false, BURN_COLOR, Element.FIRE)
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
	elif _flee_left > 0.0:
		overlay = _hold_materials[Hold.FEAR]
	elif _burn_time > 0.0:
		overlay = _burning_material
	elif role != Role.HUNT:
		overlay = _bound_material
	for mesh in _meshes:
		if mesh.material_overlay != overlay:
			mesh.material_overlay = overlay


## element, heavy, push, color: the blow that killed it.
func _die(element := Element.STEEL, heavy := false, push := Vector3.ZERO, color := Color.WHITE) -> void:
	is_alive = false
	_climb_rise = 0.0
	_model.rotation.x = 0.0
	Game.enemies.erase(self)
	Game.kills += 1
	Game.enemy_fell.emit(self, element)
	Game.player.rules.fallen(self, element)
	_play_death()
	died.emit(self)
	if _animation == null:
		# The body can't be removed during a physics query; return to the pool at the end of the frame.
		_return_to_pool.call_deferred()
		return
	_shape.set_deferred("disabled", true)
	if push != Vector3.ZERO:
		_blow_from = Vector3(-push.x, 0.0, -push.z)
	# Frozen through, any blade shatters it.
	if element == Element.STEEL and _freeze_time > 0.0 and _hold == Hold.ICE:
		element = Element.ICE
	if type.falls_apart and DeathFx.take(self, element, heavy, push, color):
		_end_status()
	else:
		play_death()


## Death sound and particles from the type (one that falls apart has its own, DeathFx); big enemies
## also kick up dust.
func _play_death() -> void:
	var center := global_position + Vector3.UP * (0.8 * type.size)
	if not type.falls_apart:
		Fx.burst(type.death_burst, center, type.death_color, clampf(0.6 * type.size, 0.4, 1.0))
	if type.size >= 1.4:
		Fx.burst(&"dust", global_position, Color(0.45, 0.4, 0.35, 0.6))
	Audio.play_at(type.death_sound, global_position)


## The model collapses, or is flung on its back by a blow, and stays as a corpse that nothing collides
## with.
func play_death() -> void:
	_dying_left = CORPSE_TIME + SINK_TIME
	_end_status()
	if type.falls_apart:
		Fx.burst(type.death_burst, global_position + Vector3.UP * (0.8 * type.size), type.death_color, clampf(0.6 * type.size, 0.4, 1.0))
	var is_flung := type.flung_animation != &"" and _knockback.length() > 1.0
	if is_flung:
		_model.rotation.y = atan2(-_blow_from.x, -_blow_from.z)
	_play(type.flung_animation if is_flung else type.death_animation, randf_range(0.9, 1.15) if type.falls_apart else 1.0, 0.05)


## A ragdoll has taken over its body: back to the pool.
func leave_body() -> void:
	_return_to_pool()


## Nothing holds it, burns it or lights it up anymore.
func _end_status() -> void:
	_freeze_time = 0.0
	_burn_time = 0.0
	_burn_dps = 0.0
	_flash_time = 0.0
	_flinch_left = 0.0
	_stagger_left = 0.0
	_rise_left = 0.0
	_down_left = 0.0
	_weak_left = 0.0
	_flee_left = 0.0
	_wound_time = 0.0
	_open_left = 0.0
	_slow_left = 0.0
	_swing_left = 0.0
	_hit_left = 0.0
	_refresh_material()


## Its model's skeleton (null without a model), the mesh drawn on it and which of its type's looks it is.
func get_skeleton() -> Skeleton3D:
	return _skeleton


func get_body_mesh() -> MeshInstance3D:
	return _meshes[0] as MeshInstance3D


func get_look() -> int:
	return _look


## The soft shadow under every enemy.
static func blob_mesh() -> Mesh:
	return _blob_mesh


func _update_dying(delta: float) -> void:
	_dying_left -= delta
	# The killing blow still pushes the corpse.
	if _knockback != Vector3.ZERO:
		global_position += _knockback * delta
		_knockback = _knockback.move_toward(Vector3.ZERO, KNOCKBACK_DECAY * delta)
	_footing.step(self, delta)
	if _footing.lift != 0.0:
		_model.position.y = _footing.lift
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
	var cycle_speed := _walk_cycle_speed * type.model_scale * type.size
	var ground_speed := _march_speed() if role == Role.MARCH else type.move_speed
	_play(_walk, clampf(ground_speed / cycle_speed, 0.5, 2.0), blend)


## Back to what it was doing after a swing, a freeze or climbing out of the ground: walking, or
## the guard stance once it stands in its place in a boss ring.
func _resume_animation(blend := WALK_BLEND) -> void:
	if role == Role.GUARD or (role == Role.MARCH and _at_post):
		_play(type.guard_animation, 1.0, blend)
	else:
		_play_walk(blend)


## Shows the type's model (dressed by _dress), animated by hand, with a blob shadow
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
	# The models face +Z; the enemy's forward is -Z.
	model.rotation.y = PI
	model.scale = Vector3.ONE * enemy_type.model_scale
	_model.add_child(model)
	_dress(model, enemy_type)
	ModelTools.light_as_character(model)
	_skeleton = model.find_children("*", "Skeleton3D", true, false)[0] as Skeleton3D
	for bone: StringName in FLINCH_BONES:
		var joint := Joint.new()
		joint.bone = _skeleton.find_bone(bone)
		if joint.bone >= 0:
			joint.angle = FLINCH_BONES[bone]
			joint.into_parent = _skeleton.get_bone_global_rest(_skeleton.get_bone_parent(joint.bone)).basis.orthonormalized().inverse()
			_flinch_joints.append(joint)
	_animation = model.get_node("AnimationPlayer") as AnimationPlayer
	_animation.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	_walk = enemy_type.walk_animation
	_walk_cycle_speed = enemy_type.walk_cycle_speed
	if enemy_type.other_walk_animation and randi() % 2 == 0:
		_walk = enemy_type.other_walk_animation
		_walk_cycle_speed = enemy_type.other_walk_cycle_speed
	_loop(_walk)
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


## The horde's look: the model's parts merged into one mesh (shared by every enemy of the type with the
## same look), with no shadow of its own unless the type asks for one.
func _dress(model: Node3D, enemy_type: EnemyType) -> void:
	var skeleton := model.get_node("Rig/Skeleton3D") as Skeleton3D
	var parts: Array[MeshInstance3D] = []
	for child in skeleton.get_children():
		if child is MeshInstance3D:
			parts.append(child)
	var mesh := MeshInstance3D.new()
	_look = _looks_given % enemy_type.look_count()
	_looks_given += 1
	mesh.mesh = enemy_type.get_mesh(parts, _look)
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
