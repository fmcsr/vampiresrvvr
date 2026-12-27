class_name GateMark
extends Node3D
## Where the next gate will open (the core tree's Old Map): a dim sigil on the ground, breathing slowly. The compass
## points to it while no gate is open.

const COLOR := Color(0.3, 1.0, 0.75)
const FADE := 0.8

var _sigil: ShaderMaterial
var _time := 0.0
var _shown := 0.0


func _ready() -> void:
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	var radius := ExitPortal.RADIUS * 0.8
	_sigil = ShaderMaterial.new()
	_sigil.shader = PowerFx.SIGIL
	_sigil.set_shader_parameter("noise", PowerFx.noise_texture())
	_sigil.set_shader_parameter("color", COLOR)
	_sigil.set_shader_parameter("radius", radius)
	_sigil.set_shader_parameter("charge", 0.05)
	_sigil.set_shader_parameter("fade", 1.0)
	var mesh := MeshInstance3D.new()
	mesh.mesh = Fx.flat_mesh(0.0, radius, PI, 48)
	mesh.material_override = _sigil
	mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mesh.position.y = 0.06
	add_child(mesh)
	create_tween().tween_property(self, "_shown", 1.0, FADE)


func _process(delta: float) -> void:
	_time += delta
	_sigil.set_shader_parameter("fade", 1.0 - _shown * (0.4 + 0.12 * sin(_time * 1.4)))


func end() -> void:
	var tween := create_tween()
	tween.tween_property(self, "_shown", 0.0, FADE)
	tween.tween_callback(queue_free)
