class_name HeroDoll
extends SubViewportContainer
## The hero in 3D for the inventory of a run: standing in its idle stance in a pool of warm light on a disc of
## stone, rimmed by a cold light from behind, dressed in the gear worn; drag to turn it (TurnArea). It keeps moving
## while the game is paused under the inventory.

const STONE: BaseMaterial3D = preload("res://materials/camp/stone.tres")

## The camera's height of view (degrees; more with a spear in hand, which stands taller than he does), its distance from
## the hero (m) and the stone disc's radius (m).
const VIEW := 30.0
const SPEAR_VIEW := 32.8
const AWAY := 5.4
const STAGE_RADIUS := 0.95
## How it's turned at first (radians).
const YAW := deg_to_rad(-20.0)

var _pivot: Node3D
var _model: Node3D
var _stage: MeshInstance3D
var _camera: Camera3D


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	stretch = true
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var viewport := SubViewport.new()
	viewport.own_world_3d = true
	viewport.transparent_bg = true
	Picture.smooth(viewport)
	add_child(viewport)

	var environment := Environment.new()
	environment.background_mode = Environment.BG_CLEAR_COLOR
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color(0.45, 0.46, 0.52)
	environment.ambient_light_energy = 0.7
	environment.tonemap_mode = Environment.TONE_MAPPER_AGX
	environment.tonemap_exposure = 1.2
	environment.glow_enabled = true
	environment.glow_intensity = 0.5
	var world := WorldEnvironment.new()
	world.environment = environment
	viewport.add_child(world)

	var key := SpotLight3D.new()
	key.light_color = Color(1.0, 0.8, 0.6)
	key.light_energy = 14.0
	key.spot_range = 9.0
	key.spot_angle = 28.0
	key.shadow_enabled = true
	viewport.add_child(key)
	key.look_at_from_position(Vector3(-1.6, 4.2, 3.0), Vector3(0.0, 0.6, 0.0))
	# A soft fill from the front, so the face and the front of the gear read; cool, or his navy would
	# go black in the key's warm light.
	var fill := OmniLight3D.new()
	fill.position = Vector3(0.6, 1.6, 3.2)
	fill.light_color = Color(0.82, 0.9, 1.0)
	fill.light_energy = 2.2
	fill.omni_range = 7.0
	viewport.add_child(fill)
	var rim := DirectionalLight3D.new()
	rim.rotation_degrees = Vector3(-25.0, 160.0, 0.0)
	rim.light_color = Color(0.55, 0.65, 1.0)
	rim.light_energy = 1.6
	viewport.add_child(rim)

	# A dark disc of stone under the hero, the key light's pool falling on it.
	var floor_mesh := CylinderMesh.new()
	floor_mesh.top_radius = STAGE_RADIUS
	floor_mesh.bottom_radius = STAGE_RADIUS + 0.05
	floor_mesh.height = 0.08
	floor_mesh.radial_segments = 32
	var floor_material := STONE.duplicate() as BaseMaterial3D
	floor_material.albedo_color = Color(0.3, 0.28, 0.26)
	floor_material.uv1_triplanar = true
	floor_material.uv1_scale = Vector3.ONE * 0.45
	floor_material.metallic_specular = 0.2
	floor_mesh.material = floor_material
	_stage = MeshInstance3D.new()
	_stage.mesh = floor_mesh
	_stage.position.y = -0.04
	viewport.add_child(_stage)
	resized.connect(_fit_stage)
	_fit_stage()
	# Loaded now, so changing weapons never makes it stall.
	for kind: String in WeaponLibrary.KINDS:
		PropLook.item_mesh(kind)

	_pivot = Node3D.new()
	viewport.add_child(_pivot)
	_model = HeroLook.create()
	_pivot.add_child(_model)
	_pivot.rotation.y = YAW
	var turning := TurnArea.new(YAW)
	turning.turned.connect(func(yaw: float) -> void: _pivot.rotation.y = yaw)
	UiKit.fill(turning)
	add_child(turning)
	HeroLook.stand(_model)

	_camera = Camera3D.new()
	viewport.add_child(_camera)
	_frame_hero()


## The hero stands in the middle of the picture, whole, with what he holds.
func _frame_hero() -> void:
	var tall := HeroLook.family_worn() == "Spear"
	_camera.fov = SPEAR_VIEW if tall else VIEW
	_camera.look_at_from_position(Vector3(0.0, 1.45, AWAY), Vector3(0.0, 1.06 if tall else 1.0, 0.0))


## In a narrow window the disc is smaller, so its sides aren't cut off.
func _fit_stage() -> void:
	var half_width := tan(deg_to_rad(VIEW * 0.5)) * AWAY * size.x / maxf(size.y, 1.0)
	var fits := minf(1.0, half_width * 0.9 / STAGE_RADIUS)
	_stage.scale = Vector3(fits, 1.0, fits)


## The gear worn changed: the hero's look follows it.
func refresh() -> void:
	if _model:
		HeroLook.dress(_model)
		HeroLook.stand(_model)
		_frame_hero()

