class_name ShadowDashFx
extends RefCounted
## The dash's look: the hero bursts apart and is gone, a torn ribbon behind him and black after-images of himself left
## standing in it that fray away; whoever he passes is slashed with an arc of light. What it's made of follows the bough
## it takes after (LOOKS): shadow, fire, lightning or dust and steel. shroud() keeps shadow rising off the hero.

const SHADOW := Color(0.5, 0.24, 1.0)
## By bough: the light's color and its heart, the smoke he leaves (its tint) and the sparks in it.
const LOOKS := {
	"shadow": {"color": SHADOW, "core": Color(0.8, 0.6, 1.0), "smoke": &"shadow", "tint": Color(1.0, 1.0, 1.0, 0.65), "sparks": &"wisps", "bright": 0.5},
	"fire": {"color": Color(1.0, 0.42, 0.1), "core": Color(1.0, 0.8, 0.45), "smoke": &"soot", "tint": Color(1.0, 1.0, 1.0, 0.6), "sparks": &"embers", "bright": 0.9},
	"storm": {"color": Color(0.36, 0.68, 1.0), "core": Color(0.88, 0.96, 1.0), "smoke": &"mist", "tint": Color(0.7, 0.85, 1.0, 0.4), "sparks": &"wisps", "bright": 0.9},
	"might": {"color": Color(1.0, 0.78, 0.48), "core": Color(1.0, 0.95, 0.85), "smoke": &"dust", "tint": PowerFx.PALE, "sparks": &"sparks", "bright": 0.45},
}
## After-images: how far apart he leaves them (m), and how long each takes to fray (s).
const APART := 1.9
const FRAYING := 0.55
static var _ribbon: ShaderMaterial
static var _from := Vector3.ZERO
static var _since := 0.0
static var _look: Dictionary = LOOKS["shadow"]


## player dashes off toward direction; bough is what the dash takes after.
static func start(player: Player, direction: Vector3, bough := "shadow") -> void:
	_look = LOOKS[bough]
	var fx := PowerFx.node()
	var at := player.global_position
	_from = at
	_since = 0.0
	_ribbon = fx.wake(at + Vector3.UP, at + Vector3.UP, 1.5, 4, {"color": _look["color"], "core_color": _look["core"], "intensity": _look["bright"],
			"core": 0.03, "torn": 0.95, "rush": 14.0, "body": 0.95, "tail": 0.0, "fade": 0.0})
	_image(fx, player)
	for i in 6:
		fx.emit(_look["smoke"], at + Vector3.UP * randf_range(0.3, 1.5) + PowerFx.jitter(0.5), Vector2.ONE * randf_range(1.0, 1.6),
				-direction * randf_range(0.5, 2.5) + PowerFx.jitter(1.8) + Vector3.UP * randf_range(0.0, 1.2), randf_range(0.45, 0.8), randf_range(-1.0, 1.0), _look["tint"])
	fx.flare(at + Vector3.UP, _look["color"], 3.0, 5.0, 0.3)
	fx.spray(_look["sparks"], at + Vector3.UP, 10, Vector2(1.0, 4.0), Vector2(0.0, 2.0), 0.045, 0.45, Vector2(0.25, 0.45), _look["color"])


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
		fx.emit(_look["smoke"], at, Vector2.ONE * randf_range(0.9, 1.5), back * 1.5 + Vector3.UP * 0.3, randf_range(0.5, 0.9), randf_range(-1.0, 1.0),
				Color.WHITE if _look == LOOKS["shadow"] else _look["tint"])
		fx.emit_streak(_look["sparks"], at, 0.045, 0.6, back * randf_range(2.0, 4.0) + PowerFx.jitter(0.6), randf_range(0.25, 0.4), _look["color"])


## An enemy slashed on the way (or by something else, in a bough's light).
static func slash(at: Vector3, bough := "") -> void:
	var fx := PowerFx.node()
	var look: Dictionary = LOOKS[bough] if bough != "" else _look
	var way := Vector3.RIGHT.rotated(Vector3.UP, randf() * TAU) * 1.3 + Vector3.UP * randf_range(-0.6, 0.6)
	var chest := at + Vector3.UP * 1.1
	var cut := fx.wake(chest - way, chest + way, 0.42, 6, {"color": look["color"], "core_color": look["core"], "intensity": 0.95, "core": 0.22,
			"torn": 0.4, "rush": 20.0, "body": 0.8, "taper": 1.0, "tail": 0.0, "fade": 0.0})
	fx.fade(cut, "tail", 1.0, 0.22)
	fx.fade(cut, "fade", 1.0, 0.1, 0.12)
	fx.free_later(0.24, [cut])
	fx.spray(look["sparks"], chest, 7, Vector2(2.0, 5.0), Vector2(0.5, 2.5), 0.045, 0.45, Vector2(0.2, 0.35), look["color"])
	fx.emit(look["smoke"], chest, Vector2.ONE * randf_range(1.0, 1.4), Vector3.UP * 0.5, 0.6, randf_range(-1.0, 1.0), look["tint"])


## The dash ends at `at`.
static func finish(at: Vector3) -> void:
	var fx := PowerFx.node()
	if _ribbon:
		var ribbon := _ribbon
		_ribbon = null
		fx.fade(ribbon, "tail", 1.0, FRAYING)
		fx.fade(ribbon, "fade", 1.0, FRAYING * 0.5, FRAYING * 0.5)
		fx.free_later(FRAYING + 0.02, [ribbon])
	for i in 5:
		fx.emit(_look["smoke"], at + Vector3.UP * randf_range(0.3, 1.3) + PowerFx.jitter(0.4), Vector2.ONE * randf_range(1.1, 1.6),
				Vector3.UP * 0.4, randf_range(0.6, 0.9), randf_range(-1.0, 1.0), _look["tint"])


## Shadow rises off player for seconds.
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
	# Without its scripts and signals: only the pose, the meshes he wears and what's held in the hands.
	var copy := original.duplicate(0) as Skeleton3D
	for child in copy.get_children():
		if child is SkeletonModifier3D or (child is GeometryInstance3D and not (child as GeometryInstance3D).visible):
			copy.remove_child(child)
			child.free()
	for bone in original.get_bone_count():
		copy.set_bone_pose(bone, original.get_bone_pose(bone))
	var shade := ShaderMaterial.new()
	shade.shader = PowerFx.SHADE
	shade.set_shader_parameter("noise", PowerFx.noise_texture())
	shade.set_shader_parameter("dissolve", 0.0)
	shade.set_shader_parameter("color", _look["color"])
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
	# Its meshes let go of the shade before they're gone, or the server asks after a material that no longer is.
	copy.tree_exiting.connect(func() -> void:
		for mesh: GeometryInstance3D in copy.find_children("*", "GeometryInstance3D", true, false):
			mesh.material_override = null)
