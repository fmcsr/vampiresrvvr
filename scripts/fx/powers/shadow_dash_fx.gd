class_name ShadowDashFx
extends RefCounted
## Shadow Dash's look: the hero bursts into shadow and is gone, a torn ribbon of darkness behind him and black
## after-images of himself left standing in it that fray into smoke; whoever he passes is slashed with a violet
## arc. Shadow Burst ends it with a ring of black thorns torn out of the ground, which it stains; Shadow Trail
## keeps shadow rising off the hero while the bonus lasts.

const SHADOW := Color(0.5, 0.24, 1.0)
## Tints smoke that hangs where he was: thinner, so it doesn't lie there like a hole in the ground.
const THIN := Color(1.0, 1.0, 1.0, 0.65)
const STAIN := {"char_color": Color(0.025, 0.01, 0.04), "soot_color": Color(0.09, 0.05, 0.13), "hot_color": Color(0.7, 0.4, 1.0),
		"cold_color": Color(0.25, 0.05, 0.5), "ember_amount": 0.45}
const THORN := {"deep_color": Color(0.012, 0.006, 0.02), "frost_color": Color(0.11, 0.08, 0.16), "light_color": SHADOW, "light": 0.42, "hoar": 0.4}
## After-images: how far apart he leaves them (m), and how long each takes to fray (s).
const APART := 1.9
const FRAYING := 0.55
## Shadow Burst: how many thorns, how tall (m), and how long they stand (s).
const THORNS := 30
const THORN_HEIGHT := Vector2(0.8, 1.9)
const THORN_STAY := 0.7

static var _ribbon: ShaderMaterial
static var _from := Vector3.ZERO
static var _since := 0.0


static func start(player: Player, direction: Vector3) -> void:
	var fx := PowerFx.node()
	var at := player.global_position
	_from = at
	_since = 0.0
	_ribbon = fx.wake(at + Vector3.UP, at + Vector3.UP, 1.5, 4, {"color": SHADOW, "core_color": Color(0.8, 0.6, 1.0), "intensity": 0.5,
			"core": 0.03, "torn": 0.95, "rush": 14.0, "body": 0.95, "tail": 0.0, "fade": 0.0})
	_image(fx, player)
	for i in 6:
		fx.emit(&"shadow", at + Vector3.UP * randf_range(0.3, 1.5) + PowerFx.jitter(0.5), Vector2.ONE * randf_range(1.0, 1.6),
				-direction * randf_range(0.5, 2.5) + PowerFx.jitter(1.8) + Vector3.UP * randf_range(0.0, 1.2), randf_range(0.45, 0.8), randf_range(-1.0, 1.0), THIN)
	fx.flare(at + Vector3.UP, SHADOW, 3.0, 5.0, 0.3)
	fx.spray(&"wisps", at + Vector3.UP, 10, Vector2(1.0, 4.0), Vector2(0.0, 2.0), 0.045, 0.45, Vector2(0.25, 0.45), SHADOW)


## The stretch dashed this frame, from from to to.
static func trail(player: Player, from: Vector3, to: Vector3) -> void:
	var fx := PowerFx.node()
	if _ribbon:
		fx.stretch(_ribbon, _from + Vector3.UP, to + Vector3.UP)
	var path := to - from
	path.y = 0.0
	_since += path.length()
	if _since >= APART:
		_since = 0.0
		_image(fx, player)
	var back := -path.normalized() if path.length_squared() > 0.0001 else Vector3.ZERO
	for i in int(path.length() * 2.0 + randf()):
		var at := from.lerp(to, randf()) + Vector3.UP * randf_range(0.2, 1.4) + PowerFx.jitter(0.3)
		fx.emit(&"shadow", at, Vector2.ONE * randf_range(0.9, 1.5), back * 1.5 + Vector3.UP * 0.3, randf_range(0.5, 0.9), randf_range(-1.0, 1.0))
		fx.emit_streak(&"wisps", at, 0.045, 0.6, back * randf_range(2.0, 4.0) + PowerFx.jitter(0.6), randf_range(0.25, 0.4), SHADOW)


## An enemy slashed on the way.
static func slash(at: Vector3) -> void:
	var fx := PowerFx.node()
	var way := Vector3.RIGHT.rotated(Vector3.UP, randf() * TAU) * 1.3 + Vector3.UP * randf_range(-0.6, 0.6)
	var chest := at + Vector3.UP * 1.1
	var cut := fx.wake(chest - way, chest + way, 0.42, 6, {"color": SHADOW, "core_color": Color(0.82, 0.66, 1.0), "intensity": 0.95, "core": 0.22,
			"torn": 0.4, "rush": 20.0, "body": 0.8, "taper": 1.0, "tail": 0.0, "fade": 0.0})
	fx.fade(cut, "tail", 1.0, 0.22)
	fx.fade(cut, "fade", 1.0, 0.1, 0.12)
	fx.free_later(0.24, [cut])
	fx.spray(&"wisps", chest, 7, Vector2(2.0, 5.0), Vector2(0.5, 2.5), 0.045, 0.45, Vector2(0.2, 0.35), SHADOW)
	fx.emit(&"shadow", chest, Vector2.ONE * randf_range(1.0, 1.4), Vector3.UP * 0.5, 0.6, randf_range(-1.0, 1.0))


## The dash ends at `at`; burst_radius > 0 for Shadow Burst.
static func finish(at: Vector3, burst_radius := 0.0) -> void:
	var fx := PowerFx.node()
	if _ribbon:
		var ribbon := _ribbon
		_ribbon = null
		fx.fade(ribbon, "tail", 1.0, FRAYING)
		fx.fade(ribbon, "fade", 1.0, FRAYING * 0.5, FRAYING * 0.5)
		fx.free_later(FRAYING + 0.02, [ribbon])
	for i in 5:
		fx.emit(&"shadow", at + Vector3.UP * randf_range(0.3, 1.3) + PowerFx.jitter(0.4), Vector2.ONE * randf_range(1.1, 1.6),
				Vector3.UP * 0.4, randf_range(0.6, 0.9), randf_range(-1.0, 1.0))
	if burst_radius <= 0.0:
		return
	_thorns(fx, at, burst_radius)
	fx.shockwave(at, burst_radius * 1.15, 0.35, SHADOW, 0.04, 0.9, 0.15)
	fx.puff_ring(&"shadow", at, 0.6, 16, Vector2(1.3, 2.0), 7.0, Vector2(0.7, 1.1))
	fx.puff_ring(&"dust", at, burst_radius * 0.5, 8, Vector2(1.0, 1.5), 4.0, Vector2(0.7, 1.1))
	fx.debris(at, 12, Vector2(0.08, 0.22), Vector2(2.0, 6.0), Vector2(2.0, 5.0), PowerFx.ROCK, 1.3)
	fx.spray(&"wisps", at + Vector3.UP * 0.8, 18, Vector2(4.0, 9.0), Vector2(0.5, 3.0), 0.055, 0.7, Vector2(0.3, 0.5), SHADOW)
	fx.flare(at + Vector3.UP, SHADOW, 4.5, burst_radius * 2.2, 0.5)
	var params := STAIN.duplicate()
	params.merge({"front": 0.0, "heat": 1.0, "fade": 0.0})
	var stain := fx.ground(PowerFx.SCORCH, at, Vector3.FORWARD, burst_radius + 0.8, PI, 0, params)
	fx.fade(stain, "front", burst_radius, 0.12)
	fx.fade(stain, "heat", 0.0, 1.3)
	fx.fade(stain, "fade", 1.0, 0.8, 1.6)
	fx.free_later(2.45, [stain])


## Black thorns torn out of the ground round at, leaning out, the farther out the later.
static func _thorns(fx: PowerFx, at: Vector3, radius: float) -> void:
	var places: Array[Transform3D] = []
	var delays: Array[float] = []
	for i in THORNS:
		var out := Vector3.FORWARD.rotated(Vector3.UP, (i + randf_range(-0.6, 0.6)) * TAU / THORNS)
		var share := randf_range(0.35, 0.92)
		var tall := lerpf(THORN_HEIGHT.x, THORN_HEIGHT.y, randf()) * lerpf(0.7, 1.0, share)
		var basis := Basis(out.cross(Vector3.UP).normalized(), -randf_range(0.3, 0.85)) * Basis(Vector3.UP, randf() * TAU)
		var girth := tall * randf_range(1.1, 1.6)
		places.append(Transform3D(basis.scaled_local(Vector3(girth, tall, girth)), at + out * radius * share + Vector3.DOWN * 0.1))
		delays.append(share * 0.1 + randf() * 0.03)
	var shapes: Array[StringName] = [&"splinter_a", &"splinter_b"]
	fx.crystals(shapes, places, delays, THORN_STAY, THORN)


## Shadow Trail: shadow rises off player for seconds.
static func shroud(player: Player, seconds: float) -> void:
	var fx := PowerFx.node()
	fx.over(seconds, func(_progress: float) -> void:
		if not is_instance_valid(player):
			return
		if randf() < 0.3:
			var at := player.global_position + PowerFx.jitter(0.4) + Vector3.UP * randf_range(0.2, 1.4)
			fx.emit_streak(&"wisps", at, 0.05, 0.5, Vector3.UP * randf_range(1.5, 3.0), randf_range(0.4, 0.7), SHADOW)
		if randf() < 0.18:
			fx.emit(&"shadow", player.global_position + Vector3.UP * randf_range(0.4, 1.2) + PowerFx.jitter(0.3), Vector2.ONE * randf_range(0.7, 1.0),
					Vector3.UP * 0.8, randf_range(0.5, 0.8), randf_range(-1.0, 1.0)))


## A black after-image of the hero as he stands now, that frays into smoke.
static func _image(fx: PowerFx, player: Player) -> void:
	var skeletons := player.find_children("*", "Skeleton3D", true, false)
	if skeletons.is_empty():
		return
	var original := skeletons[0] as Skeleton3D
	# Without its scripts and signals: only the pose, the meshes and what's held in the hands.
	var copy := original.duplicate(0) as Skeleton3D
	for child in copy.get_children():
		if child is SkeletonModifier3D:
			copy.remove_child(child)
			child.free()
	for bone in original.get_bone_count():
		copy.set_bone_pose(bone, original.get_bone_pose(bone))
	var shade := ShaderMaterial.new()
	shade.shader = PowerFx.SHADE
	shade.set_shader_parameter("noise", PowerFx.noise_texture())
	shade.set_shader_parameter("dissolve", 0.0)
	shade.set_shader_parameter("color", SHADOW)
	for mesh: GeometryInstance3D in copy.find_children("*", "GeometryInstance3D", true, false):
		mesh.material_override = shade
		mesh.material_overlay = null
		mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	copy.process_mode = Node.PROCESS_MODE_DISABLED
	fx.add_child(copy)
	copy.global_transform = original.global_transform
	fx.over(FRAYING, func(progress: float) -> void:
		shade.set_shader_parameter("dissolve", progress)
	, copy.queue_free)
