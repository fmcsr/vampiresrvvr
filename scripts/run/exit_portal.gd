class_name ExitPortal
extends Node3D
## Exit gate: a sigil on the ground that turns and burns brighter while you channel, a fill that
## grows with the channel, a column of light reaching into the sky, rising motes and a light.
## Staying inside for channel_time wins the run. Taking damage resets the progress;
## stepping outside quickly drains it.

signal extracted

const RADIUS := 2.4
const BEAM_START_HEIGHT := 3.0
const EARLY_COLOR := Color(0.3, 1.0, 0.75)
const FINAL_COLOR := Color(1.0, 0.85, 0.4)
const HUM_KEY := "gate"

## How long you must stay inside (s).
@export var channel_time := 3.0

var is_final := false
## Channel progress, 0..1.
var progress := 0.0

var _is_open := true
var _sigil: ShaderMaterial
var _fill: ShaderMaterial
var _mote_left := 0.0


func _ready() -> void:
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	var tint := color()
	_sigil = _material(PowerFx.SIGIL, {"color": tint, "radius": RADIUS + 0.4, "charge": 0.3, "fade": 0.0})
	_add_mesh(Fx.flat_mesh(0.0, RADIUS + 0.4, PI, 48), _sigil, 0.08)
	_fill = _material(PowerFx.WARNING, {"color": tint, "radius": RADIUS - 0.2, "progress": 0.0, "intensity": 0.9})
	_add_mesh(Fx.flat_mesh(0.0, RADIUS - 0.2, PI, 48), _fill, 0.07)
	# The column starts above the character so the character stays visible inside the gate.
	var beam_mesh := CylinderMesh.new()
	beam_mesh.top_radius = 0.6
	beam_mesh.bottom_radius = 0.9
	beam_mesh.height = 40.0
	beam_mesh.cap_top = false
	beam_mesh.cap_bottom = false
	_add_mesh(beam_mesh, _material(PowerFx.BEAM, {"color": tint, "intensity": 1.2, "fade": 0.0}), BEAM_START_HEIGHT + 20.0)
	var light := OmniLight3D.new()
	light.light_color = tint
	light.light_energy = 3.0
	light.omni_range = 9.0
	light.position.y = 2.5
	add_child(light)
	scale = Vector3(0.01, 1.0, 0.01)
	create_tween().tween_property(self, "scale", Vector3.ONE, 0.6).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	Game.player.damaged.connect(_on_player_damaged)


func _physics_process(delta: float) -> void:
	var player := Game.player
	if not _is_open or player == null:
		return
	var offset := player.global_position - global_position
	offset.y = 0.0
	if offset.length() <= RADIUS:
		progress = minf(progress + delta / channel_time, 1.0)
		if progress >= 1.0:
			_is_open = false
			_stop_hum()
			Fx.burst(&"ring", global_position + Vector3.UP * 0.5, color())
			Fx.burst(&"glints", global_position + Vector3.UP, color())
			extracted.emit()
			return
	else:
		progress = maxf(progress - delta * 2.0 / channel_time, 0.0)
	_fill.set_shader_parameter("progress", progress)
	_sigil.set_shader_parameter("charge", 0.3 + 0.7 * progress)
	_mote_left -= delta
	if _mote_left <= 0.0:
		_mote_left = 0.08 - 0.05 * progress
		var at := global_position + Vector3.RIGHT.rotated(Vector3.UP, randf() * TAU) * RADIUS * sqrt(randf())
		PowerFx.node().emit(&"motes", at + Vector3.UP * 0.1, Vector2.ONE * randf_range(0.12, 0.22), Vector3.UP * randf_range(1.5, 3.5),
				randf_range(0.6, 1.1), 0.0, color())
	# The hum rises in pitch and volume as the channel fills.
	Audio.set_loop(HUM_KEY, "gate_hum", progress > 0.0, 0.75 + 0.6 * progress, -6.0 + 6.0 * progress)


func color() -> Color:
	return FINAL_COLOR if is_final else EARLY_COLOR


func is_open() -> bool:
	return _is_open


## Plays the closing animation and frees itself.
func close() -> void:
	_is_open = false
	progress = 0.0
	_stop_hum()
	var tween := create_tween()
	tween.tween_property(self, "scale", Vector3(0.01, 1.0, 0.01), 0.4)
	tween.tween_callback(queue_free)


func _exit_tree() -> void:
	_stop_hum()


func _on_player_damaged(_amount: float) -> void:
	if _is_open and progress > 0.05:
		Audio.play("gate_break")
	progress = 0.0


func _stop_hum() -> void:
	Audio.set_loop(HUM_KEY, "gate_hum", false)


func _material(shader: Shader, params: Dictionary) -> ShaderMaterial:
	var material := ShaderMaterial.new()
	material.shader = shader
	material.render_priority = 1
	material.set_shader_parameter("noise", PowerFx.noise_texture())
	for key: String in params:
		material.set_shader_parameter(key, params[key])
	return material


func _add_mesh(mesh: Mesh, material: Material, height: float) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.material_override = material
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.position.y = height
	add_child(node)
	return node
