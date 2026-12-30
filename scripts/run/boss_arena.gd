class_name BossArena
extends Node3D
## The boss fight's ring. When a boss is due, the horde stops hunting and gathers into a ring
## around the player: each skeleton walks to its place, empty places are filled by skeletons
## climbing out of the ground, and those left without a place vanish in smoke. Once the ring
## closes, its skeletons stand still and can't be hurt; they strike at the player who comes too
## close, and an unseen wall keeps everyone inside, dashes and leaps included. The boss rises from
## the ground in a cloud of smoke and the duel begins: nothing else spawns until it dies (the Bone
## King's summons appear inside the ring). When the boss dies the ring crumbles, and each of its
## skeletons drops its XP. RunDirector starts one fight at a time.

## The boss has started rising out of the ground; it is in the scene from here on.
signal boss_arrived(boss: Boss)

enum Phase { IDLE, GATHER, EMERGE, FIGHT, BREAK }

## The guards stand on a circle this big around the player (m), this far apart.
const RADIUS := 10.0
const SPACING := 1.25
## The unseen wall runs just inside the guards, on physics layer 4 ("boss_ring"), which the
## player and the enemies collide with.
const WALL_RADIUS := RADIUS - 0.75
const WALL_THICKNESS := 0.4
const WALL_HEIGHT := 8.0
const WALL_LAYER := 8
## How long the horde has to reach the ring before it closes (s). Until then the ring follows the player.
const GATHER_TIME := 2.8
## A skeleton may take a place up to this many places away from the one in its direction.
const PLACE_SHIFTS: Array[int] = [0, 1, -1, 2, -2, 3, -3]
## Skeletons without a place vanish over this long (s); at most this many show a puff of smoke per second.
const VANISH_TIME := 1.4
const PUFFS_PER_SECOND := 40.0
## The boss rises this far from the ring's center, towards the top of the screen if there's room.
const EMERGE_DISTANCE := 5.5
## Climbing out of the ground takes the first half of this, roaring the rest (Boss.EMERGE_CLIMB).
const EMERGE_TIME := 2.8
const SMOKE_INTERVAL := 0.2
## When the boss dies the ring crumbles around from where it fell, over this long (s).
const BREAK_TIME := 1.6
const RING_COLOR := Color(0.62, 0.36, 1.0)
const BOSS_SMOKE := Color(0.06, 0.045, 0.07, 0.9)
## During the fight the camera leans this far towards the ring's center, pulls back this much
## and aims this far down the screen (m), so the ring clears the bars at the top and bottom.
const CAMERA_LEAN := 0.45
const CAMERA_ZOOM := 1.3
const CAMERA_DROP := 2.0

var phase := Phase.IDLE
## The ring's center: the player's position when it closed (it follows the player until then).
var center := Vector3.ZERO
var boss: Boss

var _boss_type: BossType
var _phase_time := 0.0
## Direction of each place from the center (unit vectors on the ground).
var _directions: Array[Vector3] = []
## The skeleton at each place; null where it's empty.
var _guards: Array[Enemy] = []
var _vanishing: Array[Enemy] = []
var _vanish_rate := 0.0
var _vanish_budget := 0.0
var _puff_budget := 0.0
var _boss_spot := Vector3.ZERO
var _smoke_left := 0.0
var _crumble_order: Array[Enemy] = []
var _crumbled := 0
var _wall: StaticBody3D
var _line: MeshInstance3D
var _line_material: ShaderMaterial


func is_busy() -> bool:
	return phase != Phase.IDLE


## True if point lies inside the closed ring's wall, at least margin from it.
func contains(point: Vector3, margin := 0.0) -> bool:
	return phase in [Phase.EMERGE, Phase.FIGHT] and _flat(point).distance_to(center) <= WALL_RADIUS - margin


## Starts a fight: the horde gathers into a ring around the player and the boss (a fresh
## instance of the boss scene) rises once the ring has closed.
func begin(new_boss: Boss, boss_type: BossType) -> void:
	boss = new_boss
	_boss_type = boss_type
	center = _flat(Game.player.global_position)
	Game.spawner.paused = true
	Game.spawner.withdraw_elite()
	_make_places()
	_gather_horde()
	_show_line()
	_set_phase(Phase.GATHER)
	Game.announce("The dead gather into a ring!")
	Audio.play("howl", 0.8)
	Game.shake(0.25)
	_frame_camera()


func _physics_process(delta: float) -> void:
	if phase == Phase.IDLE or Game.player == null:
		return
	_phase_time += delta
	match phase:
		Phase.GATHER:
			center = _flat(Game.player.global_position)
			_frame_camera()
			for i in _guards.size():
				if _guards[i]:
					_guards[i].post = _post(i, _guards[i])
					_guards[i].ring_center = center
			_line.global_position = center + Vector3.UP * Fx.GROUND_HEIGHT
			_vanish_some(delta)
			if _phase_time >= GATHER_TIME:
				_close_ring()
		Phase.EMERGE:
			_smoke_left -= delta
			if _smoke_left <= 0.0 and _phase_time < EMERGE_TIME * 0.8:
				_smoke_left = SMOKE_INTERVAL
				_puff_boss_smoke(0.6)
			if _phase_time >= EMERGE_TIME:
				_set_phase(Phase.FIGHT)
		Phase.BREAK:
			var due := ceili(_crumble_order.size() * minf(_phase_time / BREAK_TIME, 1.0))
			while _crumbled < due:
				_crumble_order[_crumbled].crumble()
				_crumbled += 1
			if _phase_time >= BREAK_TIME:
				_finish()


## One place every SPACING metres around the circle.
func _make_places() -> void:
	var count := floori(TAU * RADIUS / SPACING)
	_directions.clear()
	_guards.clear()
	for i in count:
		var angle := TAU * i / count
		_directions.append(Vector3(cos(angle), 0.0, sin(angle)))
		_guards.append(null)


## Where the guard of place i stands; bigger skeletons stand a little further out, so every
## guard's front is the same distance from the wall.
func _post(i: int, guard: Enemy) -> Vector3:
	return center + _directions[i] * (RADIUS + guard.body_radius - Enemy.BASE_RADIUS)


## Every hunting enemy stops: those nearest the ring's line take the place in their direction (or
## one close by) and march to it; the rest stand still until they vanish. An elite takes no place: it
## withdraws into the shadows by itself (Elite).
func _gather_horde() -> void:
	var horde: Array[Enemy] = []
	for enemy in Game.enemies:
		if not enemy is Boss and not enemy is Elite:
			horde.append(enemy)
	horde.sort_custom(func(a: Enemy, b: Enemy) -> bool:
		return absf(_flat(a.global_position).distance_to(center) - RADIUS) \
				< absf(_flat(b.global_position).distance_to(center) - RADIUS))
	_vanishing.clear()
	for enemy in horde:
		var offset := _flat(enemy.global_position) - center
		var nearest := posmod(roundi(atan2(offset.z, offset.x) / TAU * _guards.size()), _guards.size())
		var place := -1
		for shift in PLACE_SHIFTS:
			var candidate := posmod(nearest + shift, _guards.size())
			if _guards[candidate] == null:
				place = candidate
				break
		if place >= 0:
			_guards[place] = enemy
			enemy.march_to(_post(place, enemy), center)
		else:
			enemy.march_to(enemy.global_position, center)
			_vanishing.append(enemy)
	_vanishing.shuffle()
	_vanish_rate = _vanishing.size() / VANISH_TIME
	_vanish_budget = 0.0
	_puff_budget = 0.0


func _vanish_some(delta: float) -> void:
	_vanish_budget += _vanish_rate * delta
	_puff_budget = minf(_puff_budget + PUFFS_PER_SECOND * delta, 3.0)
	while _vanish_budget >= 1.0 and not _vanishing.is_empty():
		_vanish_budget -= 1.0
		_vanish(_vanishing.pop_back())


func _vanish(enemy: Enemy) -> void:
	var puff := _puff_budget >= 1.0 and enemy.is_on_screen()
	if puff:
		_puff_budget -= 1.0
	enemy.vanish(puff)


## The ring closes where the player stands now: latecomers are pulled into their places in a
## puff of smoke, skeletons climb out of the ground in the empty places, the wall goes up and
## the boss starts to rise.
func _close_ring() -> void:
	center = _flat(Game.player.global_position)
	var limit := Game.spawner.arena_half_size - 1.5
	var filler: EnemyType = Game.spawner.enemy_types[0]
	_puff_budget = 6.0
	for i in _guards.size():
		var guard := _guards[i]
		var spot := center + _directions[i] * RADIUS
		if absf(spot.x) > limit or absf(spot.z) > limit or not Game.spawner.is_point_free(spot):
			# A pillar or the arena's edge is here; it closes the ring instead.
			if guard:
				_vanishing.append(guard)
				_guards[i] = null
			continue
		if guard == null:
			guard = Game.spawner.spawn_one(filler, spot, true)
			_guards[i] = guard
		else:
			var post := _post(i, guard)
			if _flat(guard.global_position).distance_to(post) > Enemy.LEAVE_DISTANCE and guard.is_on_screen() \
					and _puff_budget >= 1.0:
				_puff_budget -= 1.0
				Fx.burst(&"smoke", guard.global_position + Vector3.UP * 0.8, Enemy.SMOKE_COLOR, 0.35)
				Fx.burst(&"smoke", post + Vector3.UP * 0.8, Enemy.SMOKE_COLOR, 0.35)
		guard.stand_guard(_post(i, guard), center)
	while not _vanishing.is_empty():
		_vanish(_vanishing.pop_back())
	_build_wall()
	_line.global_position = center + Vector3.UP * Fx.GROUND_HEIGHT
	var glow := _line.create_tween()
	glow.tween_property(_line_material, "shader_parameter/alpha", 1.0, 0.25)
	PowerFx.node().shockwave(center, WALL_RADIUS, 0.4, RING_COLOR, 0.03, 1.0)
	PowerFx.node().puff_ring(&"shadow", center, WALL_RADIUS, 24, Vector2(1.2, 1.8), 0.5, Vector2(0.8, 1.2))
	Game.spawner.confine_center = center
	Game.spawner.confine_radius = WALL_RADIUS - 1.0
	_frame_camera()
	Audio.play("boss_summon", 0.8)
	Game.shake(0.35)
	_raise_boss()
	_set_phase(Phase.EMERGE)


## The boss appears in the ring in a cloud of smoke and climbs out of the ground.
func _raise_boss() -> void:
	_boss_spot = Game.on_ground(_pick_boss_spot())
	add_child(boss)
	boss.spawn(_boss_type, _boss_spot, 1.0)
	boss.emerge(EMERGE_TIME)
	boss.died.connect(_on_boss_died)
	_puff_boss_smoke(1.0)
	Fx.burst(&"dust", _boss_spot, Color(0.45, 0.4, 0.35, 0.7))
	Audio.play_at("boss_growl", _boss_spot, 0.8)
	_smoke_left = SMOKE_INTERVAL
	boss_arrived.emit(boss)


func _puff_boss_smoke(amount: float) -> void:
	var size := _boss_type.size
	var offset := Vector3(randf_range(-0.5, 0.5), 0.0, randf_range(-0.5, 0.5)) * size
	Fx.burst(&"smoke", _boss_spot + offset + Vector3.UP * 0.6, BOSS_SMOKE, amount)
	Fx.burst(&"wisps", _boss_spot + Vector3.UP * (0.5 * size), _boss_type.color.lightened(0.3), 0.6 * amount)


## A free spot EMERGE_DISTANCE from the center, preferably up the screen from the player.
func _pick_boss_spot() -> Vector3:
	var up_screen := -_screen_down()
	var limit := Game.spawner.arena_half_size - 3.0
	var reach := Enemy.BASE_RADIUS * _boss_type.size
	for angle: float in [0.0, 0.5, -0.5, 1.0, -1.0, 1.6, -1.6, 2.4, -2.4, PI]:
		var spot := center + up_screen.rotated(Vector3.UP, angle) * EMERGE_DISTANCE
		if absf(spot.x) > limit or absf(spot.z) > limit:
			continue
		var free := true
		for corner: Vector3 in [Vector3.ZERO, Vector3(reach, 0, 0), Vector3(-reach, 0, 0), Vector3(0, 0, reach), Vector3(0, 0, -reach)]:
			if not Game.spawner.is_point_free(spot + corner):
				free = false
				break
		if free:
			return spot
	return center + up_screen * 3.0


func _on_boss_died(_enemy: Enemy) -> void:
	# The ring crumbles around from the place nearest to where the boss fell.
	var fall := _flat(boss.global_position) - center
	var start := atan2(fall.z, fall.x)
	_crumble_order.clear()
	for guard in _guards:
		if guard and guard.is_alive:
			_crumble_order.append(guard)
	_crumble_order.sort_custom(func(a: Enemy, b: Enemy) -> bool:
		return _angle_from(start, a) < _angle_from(start, b))
	_crumbled = 0
	if _wall:
		_wall.queue_free()
		_wall = null
	var fade := _line.create_tween()
	fade.tween_property(_line_material, "shader_parameter/alpha", 0.0, BREAK_TIME)
	fade.tween_callback(_line.queue_free)
	Game.focus_camera(Vector3.ZERO, 0.0, 1.0)
	_set_phase(Phase.BREAK)


func _angle_from(start: float, guard: Enemy) -> float:
	var offset := _flat(guard.global_position) - center
	return absf(angle_difference(start, atan2(offset.z, offset.x)))


func _finish() -> void:
	_guards.clear()
	_crumble_order.clear()
	boss = null
	_line = null
	_line_material = null
	Game.spawner.resume()
	_set_phase(Phase.IDLE)


## The wall: a circle of thin boxes just inside the guards.
func _build_wall() -> void:
	_wall = StaticBody3D.new()
	_wall.name = "RingWall"
	_wall.collision_layer = WALL_LAYER
	_wall.collision_mask = 0
	# It holds the hero in while time stands still, too (StillTime).
	_wall.disable_mode = CollisionObject3D.DISABLE_MODE_KEEP_ACTIVE
	var box := BoxShape3D.new()
	box.size = Vector3(TAU * WALL_RADIUS / _directions.size() * 1.2, WALL_HEIGHT, WALL_THICKNESS)
	for direction in _directions:
		var shape := CollisionShape3D.new()
		shape.shape = box
		shape.transform = Transform3D(Basis.looking_at(direction), direction * WALL_RADIUS + Vector3.UP * (WALL_HEIGHT * 0.5))
		_wall.add_child(shape)
	add_child(_wall)
	_wall.global_position = center


## The glowing seam on the ground where the wall will stand; it fades in while the horde gathers.
func _show_line() -> void:
	_line_material = ShaderMaterial.new()
	_line_material.shader = PowerFx.WARNING
	_line_material.render_priority = 1
	_line_material.set_shader_parameter("noise", PowerFx.noise_texture())
	_line_material.set_shader_parameter("color", RING_COLOR)
	_line_material.set_shader_parameter("radius", WALL_RADIUS + 0.3)
	_line_material.set_shader_parameter("intensity", 0.8)
	_line_material.set_shader_parameter("outline_width", 0.045)
	_line_material.set_shader_parameter("progress", 0.0)
	_line_material.set_shader_parameter("alpha", 0.0)
	_line = MeshInstance3D.new()
	_line.name = "RingLine"
	_line.mesh = Fx.flat_mesh(WALL_RADIUS - 0.5, WALL_RADIUS + 0.3, PI, 128)
	_line.material_override = _line_material
	_line.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_line)
	_line.global_position = center + Vector3.UP * Fx.GROUND_HEIGHT
	_line.reset_physics_interpolation()
	_line.create_tween().tween_property(_line_material, "shader_parameter/alpha", 0.45, GATHER_TIME)


func _frame_camera() -> void:
	Game.focus_camera(center + _screen_down() * (CAMERA_DROP / CAMERA_LEAN), CAMERA_LEAN, CAMERA_ZOOM)


## The direction on the ground that points down the screen.
func _screen_down() -> Vector3:
	var camera := get_viewport().get_camera_3d()
	return _flat(camera.global_basis.z).normalized() if camera else Vector3.BACK


func _set_phase(new_phase: Phase) -> void:
	phase = new_phase
	_phase_time = 0.0


static func _flat(point: Vector3) -> Vector3:
	return Vector3(point.x, 0.0, point.z)
