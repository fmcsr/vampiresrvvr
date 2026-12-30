class_name Giant
extends Node3D
## The giant of old behind the hero (Wake the Giant): nearly three times his size, see-through and golden, in furs and a
## horned helmet, with the hero's own weapon in his hands. He climbs out of the ground, keeps behind the hero however he
## turns, strides after him and strikes as he does, and goes up in embers when his time is over.

enum State { AWAY, RISING, UP, LEAVING }

const RISE := 0.7
const LEAVE := 0.7
const SIZE := 2.75
## How far behind the hero he stands (m), and how quickly he follows and turns after him.
const BEHIND := 3.3
const FOLLOWING := 9.0
const TURNING := 10.0
## How deep in the ground he starts (m).
const DEEP := 4.2
## His strikes' light: how far out it goes (m) and how wide (radians to each side).
const REACH := 6.4
const HALF_ANGLE := 1.25
const GEAR := {"helmet": "Hornhelm", "chest": "Furs", "gloves": "Bracers", "boots": "Furboots"}

var _hero: Player
var _state := State.AWAY
var _time := 0.0
var _model: Node3D
var _animator: CharacterAnimator
var _look: ShaderMaterial
var _depth: ShaderMaterial
var _lamp: OmniLight3D
var _weapon := ""
var _frayed := 1.0


func setup(hero: Player) -> void:
	_hero = hero
	top_level = true
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_model = HeroLook.MODEL_SCENE.instantiate() as Node3D
	_model.scale = Vector3.ONE * HeroLook.SCALE * SIZE
	add_child(_model)
	HeroLook.fill_left_hand(_model, _model.find_children("*", "Skeleton3D", true, false)[0] as Skeleton3D)
	_look = AncestorSpiritFx.ghost(5)
	_look.set_shader_parameter("color", GiantFx.GOLD)
	_look.set_shader_parameter("intensity", 1.25)
	_look.set_shader_parameter("solid", 0.2)
	_depth = AncestorSpiritFx.ghost_depth(4, _look)
	_take_weapon()
	for mesh: MeshInstance3D in _model.find_children("*", "MeshInstance3D", true, false):
		mesh.material_override = _depth
		mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_animator = CharacterAnimator.new()
	_model.add_child(_animator)
	_animator.setup()
	_away()


## He holds what the hero does.
func _take_weapon() -> void:
	_weapon = HeroLook.weapon_worn()
	HeroLook.dress(_model, GEAR.merged({"weapon": _weapon}))


func rise() -> void:
	_state = State.RISING
	_time = 0.0
	if _weapon != HeroLook.weapon_worn():
		_take_weapon()
	_animator.set_weapon(WeaponLibrary.family(_weapon))
	rotation.y = _goal_yaw()
	global_position = _goal()
	visible = true
	process_mode = Node.PROCESS_MODE_INHERIT
	_fray(0.6)
	_animator.play_upper(&"Roar", RISE * 1.5)
	if not is_instance_valid(_lamp):
		_lamp = PowerFx.node().light(global_position, GiantFx.GOLD, 0.0, 13.0)
		_lamp.light_specular = 0.2
	GiantFx.rise(global_position)


func is_up() -> bool:
	return _state == State.UP or (_state == State.RISING and _time > RISE * 0.6)


func leave() -> void:
	_state = State.LEAVING
	_time = 0.0
	GiantFx.leave(global_position)


## He strikes as the hero does.
func strike(clip: StringName, speed: float, finisher: bool) -> void:
	_animator.play_strike(clip, speed)
	var look := SwordSwingFx.look_of(String(clip).get_slice("_", 0))
	look["color"] = GiantFx.EMBER
	look["edge"] = GiantFx.GOLD
	look["bright"] *= 1.5 if finisher else 1.0
	look["linger"] *= 1.5
	look["width"] = 0.4
	SwordSwingFx.trail(_model, _animator, clip, StrikeMoves.ALL[clip], look, REACH, HALF_ANGLE)


func _process(delta: float) -> void:
	_time += delta
	var before := global_position
	rotation.y = lerp_angle(rotation.y, _goal_yaw(), 1.0 - exp(-TURNING * delta))
	global_position = global_position.lerp(_goal(), 1.0 - exp(-FOLLOWING * delta))
	var gone := (global_position - before) / maxf(delta, 0.0001) / SIZE
	_animator.set_locomotion(Vector2(-gone.dot(global_basis.x), gone.dot(global_basis.z)) / 2.0, gone.length())
	match _state:
		State.RISING:
			var up := ease(minf(_time / RISE, 1.0), 0.35)
			_model.position.y = -DEEP * (1.0 - up)
			_fray(0.6 * (1.0 - up))
			if _time >= RISE:
				_state = State.UP
		State.LEAVING:
			var going := minf(_time / LEAVE, 1.0)
			_fray(going)
			_model.position.y = 1.2 * going * going
			if going >= 1.0:
				_away()
				return
	_lamp.global_position = global_position + global_basis.z * 1.5 + Vector3.UP * (_model.position.y + 3.6)
	_lamp.light_energy = 3.2 * (1.0 - _frayed) * randf_range(0.94, 1.06)
	if randf() < 22.0 * delta:
		GiantFx.shed(global_position)


func _away() -> void:
	_state = State.AWAY
	visible = false
	process_mode = Node.PROCESS_MODE_DISABLED
	if is_instance_valid(_lamp):
		_lamp.queue_free()


## Like any model he faces +Z.
func _goal_yaw() -> float:
	var ahead := _hero.facing_direction()
	return atan2(ahead.x, ahead.z)


func _goal() -> Vector3:
	return _hero.get_global_transform_interpolated().origin - global_basis.z * BEHIND


## How much of him is frayed away (0..1).
func _fray(much: float) -> void:
	_frayed = much
	_look.set_shader_parameter("dissolve", much)
	_depth.set_shader_parameter("dissolve", much)
