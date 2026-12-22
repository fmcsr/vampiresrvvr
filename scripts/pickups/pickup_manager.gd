class_name PickupManager
extends Node3D
## Pools what the dead and the broken leave behind, and moves, pulls in and picks up all of it in
## a single loop, so hundreds of pickups don't each run a script:
## - souls (XP): pale grey-violet wisps that rise out of a body and hover there, flickering;
## - gold: small heaps of coins that hop out and lie glinting on the ground;
## - health globes: blood-red orbs that heal; they come to the hero only while it is hurt;
## - healing potions (red flasks): they come to the hero while it has room for one (Player.MAX_POTIONS);
## - items (their base's model: a sword or an axe, a hood or a helm, a robe, boots, a ring..., under a
##   beam in their rarity's color):
##   they come to the hero if it can take them (RunDirector.can_take: worn at once in an empty or
##   broken slot, else into the bag while it has room).
## Souls and gold fly to the hero once it comes within its pickup radius.

enum Kind { SOUL, GOLD, HEALTH, POTION, ITEM }

const SOUL_SHADER := preload("res://shaders/fx/soul.gdshader")
const GLOBE_SHADER := preload("res://shaders/fx/health_globe.gdshader")
const POTION_MODEL := preload("res://models/props/potion.gltf")
const BEAM_SHADER := preload("res://shaders/fx/light_beam.gdshader")
## Each base's model (art/blender/items.py), lying where the item dropped; a weapon lies on its side.
## Where each kind hovers once it has settled (m above the ground), by Kind.
const HOVER := [0.6, 0.0, 0.42, 0.0, 0.0]
const POTION_SIZE := 2.0
## Items lie on the ground ITEM_SIZE times their size, kept between ITEM_GROUND_SIZE.x and .y m long
## (a ring grows to be seen, a staff is cut down).
const ITEM_SIZE := 1.5
const ITEM_GROUND_SIZE := Vector2(0.6, 1.6)
## How far a helmet or boots on the ground are tipped back, to show the camera their face or side (rad).
const GROUND_TIP := 0.6
const POTION_COLOR := Color(1.0, 0.25, 0.2)
## The beam over an item lying on the ground (Magic and better): how tall and wide (m).
const BEAM_HEIGHT := 2.6
const BEAM_RADIUS := 0.07
const COLLECT_DISTANCE := 0.8
const MAGNET_ACCELERATION := 45.0
const GRAVITY := 16.0
## A dropped item comes back only once the hero has been this much (m) beyond its pickup reach.
const HELD_OFF_SLACK := 1.0
## How one with no room left for it hops off the hero (m/s, sideways and up).
const DROP_BACK_SPEED := 1.6
const DROP_BACK_HOP := 3.5
## A soul leaves the body this high and drifts down to its hover height over SOUL_SETTLE (s); it can
## be pulled in only after SOUL_FREE (s), so it is seen rising first.
const SOUL_RISE := 1.0
const SOUL_SETTLE := 0.6
const SOUL_FREE := 0.25
## A soul holding 1 XP is this wide (m); it grows with the XP it holds, up to SOUL_MAX_SIZE.
const SOUL_SIZE := 0.62
const SOUL_MAX_SIZE := 1.15
## A heap of gold that holds this much or more is drawn bigger.
const BIG_HEAP := 12
## A health globe heals this share of max health.
const HEALTH_SHARE := 0.15
const SOUL_COLOR := Color(0.62, 0.48, 1.0)
## The grey smoke a waiting soul sends up.
const SOUL_MIST := Color(0.6, 0.56, 0.72, 0.7)
const HEALTH_COLOR := Color(1.0, 0.22, 0.16)
const HEAL_TEXT_COLOR := Color(0.5, 1.0, 0.55)
## Gold picked up within this many seconds of the last heap shows as one sum.
const GOLD_SUM_TIME := 0.45
## Souls picked up within this many seconds of each other raise the chime's pitch, up to an octave.
const CHIME_CHAIN_TIME := 0.4
## At most this many trail and glint particles a frame, however many pickups are moving.
const PARTICLES_PER_FRAME := 6

var _active: Array[Pickup] = []
var _pools: Array[Array] = [[], [], [], [], []]
var _chain := 0
var _last_chime := -10.0
var _gold_sum := 0
var _gold_left := 0.0
var _particles_left := 0
var _soul_mesh := QuadMesh.new()
var _soul_material := ShaderMaterial.new()
var _heap_mesh: ArrayMesh
var _globe_mesh := SphereMesh.new()
var _globe_material := ShaderMaterial.new()
var _potion_mesh: Mesh
var _beam_mesh := CylinderMesh.new()


func _ready() -> void:
	_soul_material.shader = SOUL_SHADER
	_soul_material.set_shader_parameter("noise", PowerFx.noise_texture())
	_soul_mesh.material = _soul_material
	_globe_material.shader = GLOBE_SHADER
	_globe_material.set_shader_parameter("noise", PowerFx.noise_texture())
	_globe_mesh.radius = 0.2
	_globe_mesh.height = 0.4
	_globe_mesh.radial_segments = 20
	_globe_mesh.rings = 10
	_globe_mesh.material = _globe_material
	_heap_mesh = _make_heap()
	_potion_mesh = PropLook.dressed_mesh(POTION_MODEL)
	# Every item model dressed now, not when the first one drops.
	for slot: String in ItemGenerator.BASES:
		for base: String in ItemGenerator.BASES[slot]:
			PropLook.item_mesh(base)
	_beam_mesh.top_radius = BEAM_RADIUS
	_beam_mesh.bottom_radius = BEAM_RADIUS * 1.6
	_beam_mesh.height = BEAM_HEIGHT
	_beam_mesh.radial_segments = 8
	_beam_mesh.rings = 1
	_beam_mesh.cap_top = false
	_beam_mesh.cap_bottom = false


## A soul holding value XP rises out of a body standing at `at`.
func spawn_xp(at: Vector3, value: int) -> void:
	var soul := _take(Kind.SOUL)
	soul.value = value
	var size := minf(SOUL_SIZE * (1.0 + 0.22 * log(float(maxi(value, 1))) / log(2.0)), SOUL_MAX_SIZE)
	soul.scale = Vector3(size, size * 1.5, 1.0)
	soul.set_instance_shader_parameter("seed", randf())
	soul.set_instance_shader_parameter("strength", clampf(log(float(maxi(value, 1))) / log(2.0) / 4.0, 0.0, 1.0))
	var drift := Vector3.RIGHT.rotated(Vector3.UP, randf() * TAU) * randf_range(0.3, 0.9)
	_place(soul, Vector3(at.x, SOUL_RISE, at.z), drift)


## amount gold in heaps that hop out of `at`: one heap, or `heaps` of them (0: by the amount).
func spawn_gold(at: Vector3, amount: int, heaps := 0) -> void:
	var count := heaps if heaps > 0 else clampi(floori(amount / 8.0), 1, 6)
	count = mini(count, maxi(amount, 1))
	var share := floori(float(amount) / count)
	for i in count:
		var heap := _take(Kind.GOLD)
		heap.value = share + (1 if i < amount - share * count else 0)
		heap.scale = Vector3.ONE * (1.35 if heap.value >= BIG_HEAP else 1.0)
		heap.rotation.y = randf() * TAU
		var out := Vector3.RIGHT.rotated(Vector3.UP, randf() * TAU) * randf_range(0.8, 2.2 if count > 1 else 1.2)
		_place(heap, at + Vector3.UP * 0.3, out + Vector3.UP * randf_range(3.5, 5.0))


## A health globe hops out of `at`.
func spawn_health(at: Vector3) -> void:
	var globe := _take(Kind.HEALTH)
	globe.set_instance_shader_parameter("seed", randf())
	var out := Vector3.RIGHT.rotated(Vector3.UP, randf() * TAU) * randf_range(0.6, 1.4)
	_place(globe, at + Vector3.UP * 0.5, out + Vector3.UP * randf_range(3.5, 4.5))


## A healing potion hops out of `at`.
func spawn_potion(at: Vector3) -> void:
	var potion := _take(Kind.POTION)
	potion.scale = Vector3.ONE * POTION_SIZE
	var out := Vector3.RIGHT.rotated(Vector3.UP, randf() * TAU) * randf_range(0.6, 1.6)
	_place(potion, at + Vector3.UP * 0.5, out + Vector3.UP * randf_range(3.5, 4.5))


## An item hops out of `at` and lies there under a beam in its rarity's color until it's taken.
## dropped: the hero put it down to make room; it isn't pulled in until the hero has walked off.
func spawn_item(at: Vector3, item: Item, dropped := false) -> void:
	var pickup := _take(Kind.ITEM)
	pickup.item = item
	pickup.held_off = dropped
	var mesh := PropLook.item_mesh(item.base)
	pickup.mesh = mesh
	pickup.basis = _ground_basis(item.slot)
	var length := mesh.get_aabb().get_longest_axis_size()
	pickup.scale = Vector3.ONE * clampf(length * ITEM_SIZE, ITEM_GROUND_SIZE.x, ITEM_GROUND_SIZE.y) / length
	# It comes to rest on its lowest point.
	pickup.hover = -(Transform3D(pickup.basis, Vector3.ZERO) * mesh.get_aabb()).position.y
	# The beam rises straight up from the ground and keeps its size however the item lies.
	var beam := pickup.get_child(0) as MeshInstance3D
	var undo := pickup.basis.inverse()
	beam.transform = Transform3D(undo, undo * Vector3.UP * (BEAM_HEIGHT * 0.5 - pickup.hover))
	beam.visible = item.rarity >= Item.Rarity.MAGIC
	(beam.material_override as ShaderMaterial).set_shader_parameter("color", item.color())
	var out := Vector3.RIGHT.rotated(Vector3.UP, randf() * TAU) * randf_range(0.8, 1.8)
	_place(pickup, at + Vector3.UP * 0.5, out + Vector3.UP * randf_range(3.5, 4.5))


## How an item lies on the ground, turned to the camera (which looks north, down from the south):
## a weapon flat on its side, any way round; a helmet tipped back to show its face; boots side on,
## toes east or west, tipped back to show it; body armor and charms on their backs, tops to the north.
static func _ground_basis(slot: String) -> Basis:
	var turn := randf_range(-0.35, 0.35)
	match slot:
		"weapon":
			return Basis(Vector3.UP, randf() * TAU) * Basis(Vector3.RIGHT, PI * 0.5)
		"helmet":
			return Basis(Vector3.RIGHT, -GROUND_TIP) * Basis(Vector3.UP, turn)
		"boots":
			return Basis(Vector3.RIGHT, -GROUND_TIP) * Basis(Vector3.UP, PI * (0.5 if randf() < 0.5 else -0.5) + turn)
	return Basis(Vector3.UP, turn) * Basis(Vector3.RIGHT, -PI * 0.5)


## What a dead enemy leaves: its soul and, by its type's chances, a heap of gold, a health globe and
## a potion.
func drop_for(enemy: Enemy) -> void:
	var at := enemy.global_position
	var type := enemy.type
	spawn_xp(at, type.xp_value)
	if randf() < type.gold_chance:
		var minutes := Game.run_time / 60.0
		spawn_gold(at, roundi(randi_range(type.gold_amount.x, type.gold_amount.y) * (1.0 + 0.1 * minutes)), 1)
	if randf() < type.health_chance:
		spawn_health(at)
	if randf() < type.potion_chance:
		spawn_potion(at)


## Lying around, not yet picked up, of one kind (within radius of near, if given).
func count(kind: Kind, near := Vector3.INF, radius := INF) -> int:
	var total := 0
	for pickup in _active:
		if pickup.kind == kind and (near == Vector3.INF or Vector2(pickup.position.x - near.x, pickup.position.z - near.z).length() <= radius):
			total += 1
	return total


func _physics_process(delta: float) -> void:
	var player := Game.player
	if player == null:
		return
	_particles_left = PARTICLES_PER_FRAME
	_update_gold_sum(player, delta)
	var target := player.global_position + Vector3.UP * 0.9
	var magnet_squared := player.pickup_radius * player.pickup_radius
	var collect_squared := COLLECT_DISTANCE * COLLECT_DISTANCE
	var hurt := player.health < player.max_health - 0.5
	var i := _active.size() - 1
	while i >= 0:
		var pickup := _active[i]
		pickup.age += delta
		if not pickup.is_magnetized:
			_settle(pickup, delta)
		var to_player := target - pickup.position
		var distance_squared := to_player.length_squared()
		if pickup.held_off and distance_squared > (player.pickup_radius + HELD_OFF_SLACK) ** 2:
			pickup.held_off = false
		if not pickup.is_magnetized and not pickup.held_off and _can_pull(pickup, hurt) and distance_squared <= magnet_squared:
			pickup.is_magnetized = true
		if pickup.is_magnetized:
			pickup.speed += MAGNET_ACCELERATION * delta
			var step := pickup.speed * delta
			if distance_squared <= collect_squared or step * step >= distance_squared:
				if _collect(pickup, player):
					_release(i)
				else:
					_drop_back(pickup)
			else:
				pickup.position += to_player / sqrt(distance_squared) * step
				_trail(pickup)
		elif pickup.settled:
			_idle(pickup)
		i -= 1


## Souls rise, drift and sink to their hover height; gold and globes fly, fall and land.
func _settle(pickup: Pickup, delta: float) -> void:
	if pickup.settled:
		return
	if pickup.kind == Kind.SOUL:
		pickup.position += pickup.velocity * delta
		pickup.velocity *= exp(-4.0 * delta)
		pickup.position.y = lerpf(pickup.position.y, pickup.hover, 1.0 - exp(-5.0 * delta))
		pickup.settled = pickup.age >= SOUL_SETTLE
		return
	pickup.velocity.y -= GRAVITY * delta
	pickup.position += pickup.velocity * delta
	if pickup.position.y <= pickup.hover and pickup.velocity.y < 0.0:
		pickup.position.y = pickup.hover
		# One small bounce, then it lies still.
		if pickup.velocity.y < -4.0:
			pickup.velocity = Vector3(pickup.velocity.x * 0.4, -pickup.velocity.y * 0.25, pickup.velocity.z * 0.4)
		else:
			pickup.velocity = Vector3.ZERO
			pickup.settled = true


## Souls can be pulled in once they've risen, gold once it has landed, a globe only while the hero is
## hurt, a potion while the hero has room for one, an item if the hero can take it.
func _can_pull(pickup: Pickup, hurt: bool) -> bool:
	match pickup.kind:
		Kind.SOUL:
			return pickup.age >= SOUL_FREE
		Kind.GOLD:
			return pickup.settled
		Kind.POTION:
			return pickup.settled and Game.player.potions < Player.MAX_POTIONS
		Kind.ITEM:
			return pickup.settled and Game.director != null and Game.director.can_take(pickup.item)
	return pickup.settled and hurt


## Takes it in; false if there was no room for it after all (a second potion or item that flew in
## alongside the first).
func _collect(pickup: Pickup, player: Player) -> bool:
	var fx := PowerFx.node()
	match pickup.kind:
		Kind.SOUL:
			player.add_xp(pickup.value)
			_chime()
			if _particles_left > 0:
				_particles_left -= 1
				fx.emit(&"flash", player.global_position + Vector3.UP, Vector2.ONE * 0.9, Vector3.ZERO, 0.15, 0.0, SOUL_COLOR)
		Kind.GOLD:
			if Game.director:
				_gold_sum += Game.director.add_gold(pickup.value, player.global_position, false)
				_gold_left = GOLD_SUM_TIME
		Kind.HEALTH:
			var amount := minf(player.max_health * HEALTH_SHARE, player.max_health - player.health)
			player.heal(amount)
			Fx.floating_text(player.global_position + Vector3.UP * 2.2, "+%d" % roundi(amount), HEAL_TEXT_COLOR)
			fx.emit(&"flash", player.global_position + Vector3.UP, Vector2.ONE * 2.0, Vector3.ZERO, 0.25, 0.0, HEALTH_COLOR)
			fx.spray(&"motes", player.global_position + Vector3.UP * 0.8, 10, Vector2(0.5, 1.5), Vector2(1.0, 3.0), 0.12, 0.12,
					Vector2(0.4, 0.7), HEALTH_COLOR)
			Audio.play("boon", 0.8)
		Kind.POTION:
			if not player.add_potion():
				return false
			Fx.floating_text(player.global_position + Vector3.UP * 2.2, "+1 potion", POTION_COLOR)
			Audio.play("item", 1.2, -2.0)
		Kind.ITEM:
			if not Game.director.take_item(pickup.item, player.global_position):
				return false
			pickup.item = null
	return true


## One that reached the hero with no room left for it hops off and lies down again to wait.
func _drop_back(pickup: Pickup) -> void:
	pickup.is_magnetized = false
	pickup.settled = false
	pickup.speed = 0.0
	var away := Vector2.from_angle(randf() * TAU) * DROP_BACK_SPEED
	pickup.velocity = Vector3(away.x, DROP_BACK_HOP, away.y)


## Gold picked up in a run of heaps is shown once, as one sum above the hero.
func _update_gold_sum(player: Player, delta: float) -> void:
	if _gold_sum <= 0:
		return
	_gold_left -= delta
	if _gold_left <= 0.0:
		Fx.floating_text(player.global_position + Vector3.UP * 2.0, "+%d gold" % _gold_sum, RunDirector.GOLD_COLOR)
		_gold_sum = 0


## A soul streaks wisps behind it on its way to the hero; gold leaves a glint.
func _trail(pickup: Pickup) -> void:
	if _particles_left <= 0 or randf() > 0.5:
		return
	_particles_left -= 1
	var fx := PowerFx.node()
	if pickup.kind == Kind.SOUL:
		fx.emit_streak(&"wisps", pickup.position, 0.05, 0.35, PowerFx.jitter(0.6) + Vector3.UP * 0.4, randf_range(0.2, 0.35), SOUL_COLOR)
	elif pickup.kind == Kind.GOLD:
		fx.emit(&"motes", pickup.position, Vector2.ONE * 0.12, Vector3.UP * 0.3, 0.3, 0.0, RunDirector.GOLD_COLOR)


## Now and then a soul lying in wait sends up a thread of grey smoke, a heap of gold or an item
## catches the light and a potion glows; potions turn slowly where they lie.
func _idle(pickup: Pickup) -> void:
	if pickup.kind == Kind.POTION:
		pickup.rotation.y += 0.01
	if _particles_left <= 0:
		return
	var fx := PowerFx.node()
	if pickup.kind == Kind.POTION and randf() < 0.03:
		_particles_left -= 1
		fx.emit(&"motes", pickup.position + Vector3.UP * 0.25 + PowerFx.jitter(0.1), Vector2.ONE * 0.18, Vector3.UP * 0.4, 0.5,
				0.0, POTION_COLOR)
	elif pickup.kind == Kind.ITEM and randf() < 0.03:
		_particles_left -= 1
		fx.emit(&"motes", pickup.position + Vector3.UP * randf_range(0.2, 1.6) + PowerFx.jitter(0.1), Vector2.ONE * 0.2,
				Vector3.UP * 0.5, 0.6, 0.0, pickup.item.color())
	if pickup.kind == Kind.SOUL and randf() < 0.03:
		_particles_left -= 1
		fx.emit_streak(&"wisps", pickup.position + PowerFx.jitter(0.12) + Vector3.UP * 0.2, 0.04, 0.3,
				Vector3.UP * randf_range(0.5, 1.0) + PowerFx.jitter(0.2), randf_range(0.5, 0.8), SOUL_MIST)
	elif pickup.kind == Kind.GOLD and randf() < 0.012:
		_particles_left -= 1
		fx.emit(&"motes", pickup.position + Vector3.UP * 0.08 + PowerFx.jitter(0.08), Vector2.ONE * 0.22, Vector3.ZERO, 0.35,
				0.0, RunDirector.GOLD_COLOR)


## Pickup chime; quick pickups climb a semitone each, like a combo.
func _chime() -> void:
	var now := Time.get_ticks_msec() * 0.001
	_chain = mini(_chain + 1, 12) if now - _last_chime < CHIME_CHAIN_TIME else 0
	_last_chime = now
	Audio.play("xp", pow(2.0, _chain / 12.0))


func _take(kind: Kind) -> Pickup:
	var pool: Array = _pools[kind]
	var pickup: Pickup = pool.pop_back() if not pool.is_empty() else _create(kind)
	pickup.kind = kind
	pickup.hover = float(HOVER[kind])
	pickup.age = 0.0
	pickup.settled = false
	pickup.is_magnetized = false
	pickup.speed = 0.0
	pickup.held_off = false
	return pickup


func _place(pickup: Pickup, at: Vector3, velocity: Vector3) -> void:
	pickup.position = at
	pickup.velocity = velocity
	pickup.visible = true
	pickup.reset_physics_interpolation()
	_active.append(pickup)


func _create(kind: Kind) -> Pickup:
	var pickup := Pickup.new()
	pickup.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	match kind:
		Kind.SOUL:
			pickup.mesh = _soul_mesh
			# The quad turns to face the camera in its shader; a box keeps it from being culled.
			pickup.custom_aabb = AABB(Vector3(-0.8, -0.8, -0.8), Vector3(1.6, 1.6, 1.6))
		Kind.GOLD:
			pickup.mesh = _heap_mesh
		Kind.HEALTH:
			pickup.mesh = _globe_mesh
		Kind.POTION:
			pickup.mesh = _potion_mesh
		Kind.ITEM:
			# Its beam: a faint column of light in the item's rarity color.
			var beam := MeshInstance3D.new()
			beam.mesh = _beam_mesh
			beam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			var glow := ShaderMaterial.new()
			glow.shader = BEAM_SHADER
			glow.set_shader_parameter("noise", PowerFx.noise_texture())
			glow.set_shader_parameter("intensity", 0.9)
			beam.material_override = glow
			pickup.add_child(beam)
	add_child(pickup)
	return pickup


func _release(index: int) -> void:
	var pickup := _active[index]
	_active[index] = _active[_active.size() - 1]
	_active.pop_back()
	pickup.visible = false
	_pools[pickup.kind].append(pickup)


## A small heap of gold coins, a few of them tilted against the others.
static func _make_heap() -> ArrayMesh:
	var coin := CylinderMesh.new()
	coin.top_radius = 0.07
	coin.bottom_radius = 0.07
	coin.height = 0.016
	coin.radial_segments = 12
	coin.rings = 1
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var coins := [
		[Vector3(0.0, 0.008, 0.0), Vector3.ZERO],
		[Vector3(0.1, 0.01, 0.04), Vector3(0.0, 0.0, 0.15)],
		[Vector3(-0.07, 0.01, 0.08), Vector3(0.12, 0.0, 0.0)],
		[Vector3(-0.05, 0.01, -0.08), Vector3(-0.1, 0.0, 0.05)],
		[Vector3(0.03, 0.025, -0.02), Vector3(0.0, 0.0, -0.08)],
		[Vector3(-0.01, 0.042, 0.02), Vector3(0.05, 0.0, 0.0)],
		[Vector3(0.08, 0.04, -0.06), Vector3(0.6, 0.0, 0.3)],
	]
	for entry: Array in coins:
		var tilt: Vector3 = entry[1]
		tool.append_from(coin, 0, Transform3D(Basis.from_euler(tilt), entry[0]))
	var mesh := tool.commit()
	var gold := StandardMaterial3D.new()
	gold.albedo_color = Color(1.0, 0.74, 0.3)
	gold.metallic = 1.0
	gold.roughness = 0.3
	# A little light of its own, so it reads in the dark.
	gold.emission_enabled = true
	gold.emission = Color(1.0, 0.66, 0.22)
	gold.emission_energy_multiplier = 0.2
	mesh.surface_set_material(0, gold)
	return mesh
