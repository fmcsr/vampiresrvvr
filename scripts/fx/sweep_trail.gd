class_name SweepTrail
extends MeshInstance3D
## A sheet of fire or ghost light that something torn through the air leaves behind it (whirl_trail.gdshader).
## Whoever swings it lays row after row of points across its way (lay()), each from where the light begins out past
## the blade; every row burns out in time. Let go (end()), it frees itself once the last has.

## Where the points of a row lie, as shares of the way out to the blade.
const LINES: Array[float] = [0.28, 0.46, 0.66, 0.86, 1.0, 1.14]
## How many rows thin out behind a blade that's gone.
const LOOSE := 7

var _life := 0.3
var _sheet := ArrayMesh.new()
var _points := PackedVector3Array()
## Per row: how far round it was laid (turns; the flames hang where they were lit), and when (s).
var _turns := PackedFloat32Array()
var _times := PackedFloat32Array()
var _time := 0.0
## How long (s) it has hung without a blade (below 0: the blade still draws it).
var _loose := -1.0


## A trail in the run's world, no farther than room (m) from around, whose rows burn for seconds.
static func start(around: Vector3, room: float, seconds: float, color: Color, edge: Color, intensity := 1.0) -> SweepTrail:
	var trail := SweepTrail.new()
	trail._life = seconds
	trail.mesh = trail._sheet
	var look := ShaderMaterial.new()
	look.shader = PowerFx.WHIRL
	look.render_priority = 5
	look.set_shader_parameter("noise", PowerFx.noise_texture())
	look.set_shader_parameter("color", color)
	look.set_shader_parameter("edge_color", edge)
	look.set_shader_parameter("intensity", intensity)
	look.set_shader_parameter("seed", randf())
	trail.material_override = look
	trail.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	trail.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	trail.custom_aabb = AABB(around - Vector3(room, 1.0, room), Vector3(room * 2.0, 5.0, room * 2.0))
	PowerFx.node().add_child(trail)
	return trail


## One more row (as many points as LINES, in the world), laid age s ago, so far round (turns).
func lay(row: PackedVector3Array, turned: float, age := 0.0) -> void:
	_points.append_array(row)
	_turns.append(turned)
	_times.append(_time - age)


## The blade is gone: what hangs in the air burns out.
func end() -> void:
	if _loose < 0.0:
		_loose = 0.0


func _process(delta: float) -> void:
	_time += delta
	if _loose >= 0.0:
		_loose += delta
	var burnt := 0
	while burnt < _times.size() and _time - _times[burnt] > _life:
		burnt += 1
	if burnt > 0:
		_points = _points.slice(burnt * LINES.size())
		_turns = _turns.slice(burnt)
		_times = _times.slice(burnt)
	if _times.is_empty() and _loose >= 0.0:
		queue_free()
		return
	_draw_sheet()


func _draw_sheet() -> void:
	_sheet.clear_surfaces()
	var rows := _times.size()
	if rows < 2:
		return
	var lines := LINES.size()
	var ages := PackedVector2Array()
	var rounds := PackedVector2Array()
	ages.resize(rows * lines)
	rounds.resize(rows * lines)
	for i in rows:
		var age := clampf((_time - _times[i]) / _life, 0.0, 1.0)
		# Where the blade has left it, its end thins out.
		var there := 1.0 if _loose < 0.0 else lerpf(1.0, clampf(float(rows - 1 - i) / LOOSE, 0.0, 1.0), minf(_loose * 20.0, 1.0))
		for k in lines:
			ages[i * lines + k] = Vector2(age, LINES[k])
			rounds[i * lines + k] = Vector2(_turns[i], there)
	var indices := PackedInt32Array()
	indices.resize((rows - 1) * (lines - 1) * 6)
	var at := 0
	for i in rows - 1:
		for k in lines - 1:
			var a := i * lines + k
			for corner: int in [a, a + 1, a + lines, a + 1, a + lines + 1, a + lines]:
				indices[at] = corner
				at += 1
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = _points
	arrays[Mesh.ARRAY_TEX_UV] = ages
	arrays[Mesh.ARRAY_TEX_UV2] = rounds
	arrays[Mesh.ARRAY_INDEX] = indices
	_sheet.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
