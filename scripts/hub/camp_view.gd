class_name CampView
extends Node3D
## The camp the menu lies over: a corner of the army's camp at night, the hero at its fire dressed in what he wears,
## tents, a wagon and a rack of arms round him, the fortress burning on the horizon. The camera has a view of it for
## every tab and drifts from one to the next; shaders/ui/camp_view.gdshader darkens it for the words of the menu.
## Built from the same pieces, surfaces and fire as the fortress (GameMap, PowerFx).

const VEIL := preload("res://shaders/ui/camp_view.gdshader")
const GROUND := preload("res://materials/fortress/ground.tres")
const GROUND_SIZE := 260.0
## The ash tree the powers hang on stands before the camp, where its ground is cut open.
const TREE_AT := Vector3(0.0, 0.0, 20.0)
const FIRE_AT := Vector3(1.55, 0.0, 0.45)
## What stands where: piece (GameMap.PROP_MODELS, or a path under res://models/), place, yaw (degrees), scale.
const PIECES := [
	["stone_fire_pit", FIRE_AT, 20.0, 0.55], ["camp/tripod", FIRE_AT + Vector3(0.02, 0.0, -0.1), 70.0, 0.9],
	["camp/log_seat", Vector3(2.75, 0.0, -0.75), -58.0, 1.0], ["camp/log_seat", Vector3(1.0, 0.0, -1.75), 12.0, 1.0],
	["camp/tent", Vector3(-3.7, 0.0, -3.6), 62.0, 1.15], ["camp/tent_torn", Vector3(-7.6, 0.0, -7.4), 40.0, 1.1],
	["camp/pavilion", Vector3(6.6, 0.0, -9.2), -24.0, 1.0], ["camp/weapon_rack", Vector3(-1.75, 0.0, -1.75), 26.0, 0.9],
	["camp/wagon", Vector3(4.5, 0.0, -2.7), 162.0, 1.0], ["wooden_barrels_01", Vector3(3.7, 0.0, -1.3), 30.0, 0.8],
	["wooden_crate_01", Vector3(5.1, 0.0, -1.2), -18.0, 0.9], ["camp/sacks", Vector3(-2.7, 0.0, -0.7), 100.0, 0.8],
	["camp/bedroll", Vector3(-3.3, 0.02, -1.7), 60.0, 0.95], ["camp/banner", Vector3(1.25, 0.0, -4.4), 6.0, 1.05],
	["camp/barricade", Vector3(-3.4, 0.0, -10.5), 4.0, 1.2], ["camp/barricade", Vector3(-0.6, 0.0, -11.0), -6.0, 1.2],
	["camp/barricade", Vector3(2.4, 0.0, -11.2), 10.0, 1.2], ["ruins/tree_c", Vector3(-6.0, 0.0, -13.0), 30.0, 1.3],
	["ruins/tree_a", Vector3(4.2, 0.0, -15.0), 160.0, 1.4], ["ruins/tree_b", Vector3(-11.0, 0.0, -11.0), 80.0, 1.6],
	["ruins/tree_a", Vector3(12.0, 0.0, -13.0), 250.0, 1.3], ["ruins/stakes", Vector3(6.0, 0.0, -13.5), 0.0, 1.2],
	["ruins/rubble_few", Vector3(-1.2, 0.0, 1.2), 40.0, 0.7], ["ruins/rubble_few", Vector3(2.5, 0.0, 1.1), 200.0, 0.6],
	["camp/lost_shield", Vector3(-1.35, 0.02, -0.35), 50.0, 0.9],
	["fort/tower", Vector3(-27.0, -0.3, -78.0), 0.0, 1.0], ["fort/tower", Vector3(16.0, -0.3, -74.0), 0.0, 1.05],
	["fort/tower", Vector3(46.0, -0.3, -82.0), 0.0, 1.0], ["fort/wall", Vector3(-16.0, -0.3, -78.0), 90.0, 1.0],
	["fort/wall", Vector3(-8.6, -0.3, -77.5), 90.0, 1.0], ["fort/gate", Vector3(-1.2, -0.3, -77.0), 90.0, 1.0],
	["fort/wall", Vector3(6.2, -0.3, -76.5), 90.0, 1.0], ["fort/wall", Vector3(27.0, -0.3, -77.0), 94.0, 1.0],
	["fort/wall", Vector3(34.4, -0.3, -78.0), 97.0, 1.0],
]
## The logs burning in the fire pit: which way each leans (degrees), how far it lies from the middle (m).
const LOGS := [[15.0, 0.15], [92.0, 0.17], [165.0, 0.14], [238.0, 0.18], [305.0, 0.16]]
## The fortress's fires (w: how big) and the glow of all of them behind it.
const FAR_FIRES := [Vector4(-31.0, 5.0, -84.0, 7.0), Vector4(5.0, 5.0, -84.0, 9.0), Vector4(31.0, 5.0, -86.0, 6.0)]
const GLOW_AT := Vector3(6.0, 3.0, -96.0)
const GLOW_SIZE := Vector2(170.0, 46.0)
## The camera's height of view (degrees), and for every tab (Hub.Tab) where it stands, what it looks at, how dark it's made
## for what's written on it (the shader's veil) and how much light falls on him from the front.
const FIELD := 34.0
const VIEWS := [
	[Vector3(0.06, 1.55, 6.3), Vector3(0.06, 1.0, 0.0), Vector4(0.82, 0.62, 0.72, 0.0), 2.8],
	[Vector3(1.14, 1.5, 5.6), Vector3(1.14, 0.97, 0.0), Vector4(0.5, 0.4, 0.55, 0.0), 7.5],
	[Vector3(1.8, 1.6, 4.6), Vector3(3.4, 1.1, -1.5), Vector4(0.6, 0.3, 0.4, 0.45), 2.8],
	[Vector3(0.92, 3.14, 34.72), Vector3(0.92, 3.14, 0.0), Vector4(0.75, 0.55, 0.35, 0.0), 2.8],
	[Vector3(0.92, -3.46, 34.72), Vector3(0.92, -3.46, 0.0), Vector4(0.75, 0.55, 0.35, 0.0), 2.8],
	[Vector3(-0.9, 1.5, 5.6), Vector3(-1.2, 1.1, 0.0), Vector4(0.6, 0.3, 0.4, 0.1), 4.5],
]
## How quickly it moves from one view to the next (per second), and how far it sways as he breathes (m).
const DRIFT := 3.2
const SWAY := 0.035
## How he's turned at first: toward the fire (radians).
const YAW := deg_to_rad(16.0)
const FIRE_LIGHT := 5.2
const FLAME_INTERVAL := 0.085
const FAR_INTERVAL := 0.22
const SMOKE_INTERVAL := 0.5

var tree: AshTree
var _hero: Node3D
var _camera: Camera3D
var _dark: ShaderMaterial
var _fire: OmniLight3D
var _fx: PowerFx
var _view := 0
var _eye: Vector3 = VIEWS[0][0]
var _look: Vector3 = VIEWS[0][1]
var _veil: Vector4 = VIEWS[0][2]
var _fill: OmniLight3D
var _time := 0.0
var _next_flame := 0.0
var _next_far := 0.0
var _next_smoke := 0.0


func _ready() -> void:
	_build_night()
	_build_ground()
	for piece: Array in PIECES:
		_place(piece)
	_plant_tree()
	_fx = PowerFx.new()
	add_child(_fx)
	_hero = HeroLook.create()
	add_child(_hero)
	turn(YAW)
	HeroLook.stand(_hero)
	_camera = Camera3D.new()
	_camera.fov = FIELD
	_camera.current = true
	add_child(_camera)
	_aim()


## The rect that darkens the picture; it goes under the menu, over everything in 3D.
func veil() -> ColorRect:
	var rect := ColorRect.new()
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_dark = ShaderMaterial.new()
	_dark.shader = VEIL
	rect.material = _dark
	UiKit.fill(rect)
	return rect


## The camera drifts to a tab's view, or is there at once.
func show_view(tab: int, at_once := false) -> void:
	_view = tab
	if at_once:
		_eye = VIEWS[tab][0]
		_look = VIEWS[tab][1]
		_veil = VIEWS[tab][2]
		_fill.light_energy = VIEWS[tab][3]


## Turns the hero (radians).
func turn(yaw: float) -> void:
	_hero.rotation.y = yaw


## The gear worn changed: his look follows it.
func refresh() -> void:
	HeroLook.dress(_hero)
	HeroLook.stand(_hero)


func _process(delta: float) -> void:
	_time += delta
	var along := 1.0 - exp(-DRIFT * delta)
	_eye = _eye.lerp(VIEWS[_view][0], along)
	_look = _look.lerp(VIEWS[_view][1], along)
	_veil = _veil.lerp(VIEWS[_view][2], along)
	_fill.light_energy = lerpf(_fill.light_energy, VIEWS[_view][3], along)
	_aim()
	_fire.light_energy = FIRE_LIGHT * (0.86 + 0.09 * sin(_time * 9.0) + 0.05 * sin(_time * 23.0 + 1.3))
	_burn(delta)


func _aim() -> void:
	var sway := Vector3(sin(_time * 0.31), sin(_time * 0.43 + 1.0) * 0.6, 0.0) * SWAY
	_camera.look_at_from_position(_eye + sway, _look)
	if _dark:
		_dark.set_shader_parameter("veil", _veil)


## The camp's fire and its embers, the fortress's fires and the smoke over them.
func _burn(delta: float) -> void:
	_next_flame -= delta
	if _next_flame <= 0.0:
		_next_flame = FLAME_INTERVAL
		# (In front of the logs, the lower ones round their foot.)
		var size := randf_range(0.5, 0.95)
		_fx.emit(&"fire", FIRE_AT + PowerFx.jitter(0.14) + Vector3(0.0, size * 0.27, 0.17), Vector2(size, size * 1.25), Vector3.UP * randf_range(0.1, 0.3),
				randf_range(0.8, 1.1), randf_range(-0.3, 0.3))
		if randf() < 0.45:
			_fx.emit_streak(&"embers", FIRE_AT + Vector3.UP * 0.5 + PowerFx.jitter(0.15), 0.014, 0.05,
					Vector3.UP * randf_range(0.7, 1.6) + PowerFx.jitter(0.35), randf_range(1.2, 2.4))
	_next_far -= delta
	if _next_far <= 0.0:
		_next_far = FAR_INTERVAL
		for fire: Vector4 in FAR_FIRES:
			var size := fire.w * randf_range(0.8, 1.2)
			_fx.emit(&"fire", Vector3(fire.x, fire.y, fire.z) + PowerFx.jitter(fire.w * 0.35), Vector2(size, size * 1.4),
					Vector3.UP * 1.2, randf_range(1.2, 1.8), randf_range(-0.2, 0.2))
	_next_smoke -= delta
	if _next_smoke <= 0.0:
		_next_smoke = SMOKE_INTERVAL
		_fx.emit(&"smoke", FIRE_AT + Vector3.UP * 1.4 + PowerFx.jitter(0.1), Vector2.ONE * randf_range(0.5, 0.8),
				Vector3(0.1, 0.6, -0.15), randf_range(2.5, 3.5), randf_range(-0.3, 0.3), Color(0.7, 0.62, 0.58, 0.45))


## The night: a dark sky with the fires' glow on the horizon, the moon from behind on his left, a breath of light from
## the front so his navy doesn't go black, and the fire.
func _build_night() -> void:
	var sky_look := ProceduralSkyMaterial.new()
	sky_look.sky_top_color = Color(0.018, 0.024, 0.042)
	sky_look.sky_horizon_color = Color(0.075, 0.062, 0.07)
	sky_look.sky_curve = 0.12
	sky_look.ground_bottom_color = Color(0.02, 0.018, 0.016)
	sky_look.ground_horizon_color = Color(0.05, 0.036, 0.032)
	sky_look.sun_angle_max = 0.0
	var sky := Sky.new()
	sky.sky_material = sky_look
	var night := Environment.new()
	night.background_mode = Environment.BG_SKY
	night.sky = sky
	night.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	night.ambient_light_color = Color(0.32, 0.40, 0.62)
	night.ambient_light_energy = 0.30
	night.tonemap_mode = Environment.TONE_MAPPER_AGX
	night.tonemap_exposure = 1.45
	night.ssao_enabled = true
	night.ssao_radius = 0.8
	night.ssao_intensity = 2.0
	night.glow_enabled = true
	night.glow_intensity = 0.8
	night.glow_bloom = 0.05
	night.fog_enabled = true
	night.fog_light_color = Color(0.10, 0.058, 0.045)
	night.fog_density = 0.0075
	night.fog_sky_affect = 0.0
	night.volumetric_fog_enabled = true
	night.volumetric_fog_density = 0.018
	night.volumetric_fog_albedo = Color(0.62, 0.56, 0.52)
	night.volumetric_fog_length = 40.0
	night.adjustment_enabled = true
	night.adjustment_contrast = 1.12
	var world := WorldEnvironment.new()
	world.environment = night
	add_child(world)
	Picture.over(self, world, true)

	_fire = OmniLight3D.new()
	# (A little before the flames, so his front is lit by them.)
	_fire.position = FIRE_AT + Vector3(-0.05, 0.8, 0.45)
	_fire.light_color = Color(1.0, 0.56, 0.26)
	_fire.light_energy = FIRE_LIGHT
	_fire.omni_range = 12.0
	_fire.omni_attenuation = 1.3
	_fire.light_volumetric_fog_energy = 1.2
	_fire.shadow_enabled = true
	add_child(_fire)
	var moon := DirectionalLight3D.new()
	moon.rotation_degrees = Vector3(-32.0, -148.0, 0.0)
	moon.light_color = Color(0.5, 0.63, 0.95)
	moon.light_energy = 0.5
	moon.light_volumetric_fog_energy = 0.3
	moon.shadow_enabled = true
	moon.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	moon.directional_shadow_max_distance = 26.0
	add_child(moon)
	_fill = OmniLight3D.new()
	_fill.position = Vector3(-1.4, 2.2, 3.4)
	_fill.light_color = Color(0.68, 0.79, 1.0)
	_fill.light_energy = VIEWS[0][3]
	_fill.omni_range = 6.0
	_fill.light_volumetric_fog_energy = 0.0
	add_child(_fill)
	# The moon along his edge, so he stands out from the dark behind him.
	var rim := SpotLight3D.new()
	rim.light_color = Color(0.6, 0.72, 1.0)
	rim.light_energy = 9.0
	rim.spot_range = 7.0
	rim.spot_angle = 24.0
	rim.light_volumetric_fog_energy = 0.0
	add_child(rim)
	rim.look_at_from_position(Vector3(-2.2, 3.4, -3.0), Vector3(0.0, 1.3, 0.0))

	var glow := MeshInstance3D.new()
	var sheet := QuadMesh.new()
	sheet.size = GLOW_SIZE
	glow.mesh = sheet
	var burning := StandardMaterial3D.new()
	burning.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	burning.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	burning.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	burning.disable_fog = true
	burning.albedo_color = Color(0.42, 0.135, 0.05)
	burning.albedo_texture = soft_dot()
	glow.material_override = burning
	glow.position = GLOW_AT
	glow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(glow)


## A round light that fades out toward its edge.
static func soft_dot() -> GradientTexture2D:
	var fade := Gradient.new()
	fade.set_color(0, Color.WHITE)
	fade.set_color(1, Color(1.0, 1.0, 1.0, 0.0))
	fade.add_point(0.35, Color(1.0, 1.0, 1.0, 0.42))
	fade.add_point(0.7, Color(1.0, 1.0, 1.0, 0.09))
	var dot := GradientTexture2D.new()
	dot.fill = GradientTexture2D.FILL_RADIAL
	dot.fill_from = Vector2(0.5, 0.5)
	dot.fill_to = Vector2(0.5, 0.0)
	dot.width = 256
	dot.height = 256
	dot.gradient = fade
	return dot


## The ash tree, with a fire's light from below on its left and the moon on its right.
func _plant_tree() -> void:
	tree = AshTree.new()
	tree.position = TREE_AT
	add_child(tree)
	for spec: Array in [[Vector3(-3.4, 0.7, 2.6), Color(1.0, 0.52, 0.24), 6.0, 9.0], [Vector3(4.6, 5.4, 2.6), Color(0.52, 0.66, 1.0), 3.2, 10.0],
			[Vector3(-4.6, -2.2, 3.2), Color(1.0, 0.60, 0.34), 5.0, 10.0], [Vector3(4.4, -4.6, 3.4), Color(0.50, 0.66, 1.0), 2.6, 10.0]]:
		var lamp := OmniLight3D.new()
		lamp.position = spec[0]
		lamp.light_color = spec[1]
		lamp.light_energy = spec[2]
		lamp.omni_range = spec[3]
		lamp.light_volumetric_fog_energy = 0.15
		lamp.shadow_enabled = true
		tree.add_child(lamp)


## The fortress's mud, drier, and the logs in the fire.
func _build_ground() -> void:
	var ground := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2.ONE * GROUND_SIZE
	ground.mesh = plane
	var mud := GROUND.duplicate() as ShaderMaterial
	mud.set_shader_parameter("water", 0.10)
	ground.material_override = mud
	# (It ends where it's cut open.)
	ground.position.z = TREE_AT.z - GROUND_SIZE * 0.5 - 0.02
	ground.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(ground)
	var bed := CylinderMesh.new()
	bed.top_radius = 0.17
	bed.bottom_radius = 0.27
	bed.height = 0.07
	bed.material = GameMap.KIT_SURFACES["coals"]
	var coals := MeshInstance3D.new()
	coals.mesh = bed
	coals.position = FIRE_AT + Vector3.UP * 0.05
	coals.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(coals)
	var log_mesh := CylinderMesh.new()
	log_mesh.top_radius = 0.032
	log_mesh.bottom_radius = 0.045
	log_mesh.height = 0.5
	var charred := (GameMap.KIT_SURFACES["timber"] as BaseMaterial3D).duplicate() as BaseMaterial3D
	charred.albedo_color = Color(0.16, 0.12, 0.10)
	log_mesh.material = charred
	for lean: Array in LOGS:
		var branch := MeshInstance3D.new()
		branch.mesh = log_mesh
		var way := Vector3.RIGHT.rotated(Vector3.UP, deg_to_rad(float(lean[0])))
		branch.basis = Basis(way.cross(Vector3.UP).normalized(), deg_to_rad(38.0))
		branch.position = FIRE_AT + way * float(lean[1]) + Vector3.UP * 0.2
		branch.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(branch)


func _place(piece: Array) -> void:
	var node := GameMap.make_piece(piece[0])
	node.position = piece[1]
	node.rotation.y = deg_to_rad(float(piece[2]))
	node.scale = Vector3.ONE * float(piece[3])
	add_child(node)
