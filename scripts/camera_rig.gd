class_name CameraRig
extends Node3D
## The camera that follows the hero, with shake. It has three views (View), tried out in dev mode with C:
## - ABOVE: Diablo's, high up at a fixed angle. During a boss fight it pulls back and leans towards the ring's center
##   (Game.focus_camera).
## - BEHIND: 10 m behind the hero and 4 m above his head, over open ground at his back. The mouse turns it round him, and
##   he strikes and casts where it looks: at the enemy ahead of him, who has a ring at the feet, if there's one near.
## - BEHIND_STILL: as near and as low, but it always looks north and the mouse keeps its pointer.
## Behind him it comes nearer when a wall is in the way.

enum View { ABOVE, BEHIND, BEHIND_STILL }

const VIEW_NAMES := {View.ABOVE: "Camera: from above", View.BEHIND: "Camera: behind, the mouse turns it", View.BEHIND_STILL: "Camera: behind, it stays put"}
## How far behind him and above his head (m) it is, how high his head is, and the field of view (degrees).
const BACK := 10.0
const UP := 4.0
const HEAD := 1.75
const BEHIND_FOV := 45.0
const ABOVE_FOV := 45.0
## Degrees to a pixel of the mouse, and how low and high the mouse can tip it (degrees).
const TURN := 0.12
const TIP := Vector2(9.0, 52.0)
## The room it keeps from walls (m), and how quickly it goes back out once nothing is in the way.
const ROOM := 0.35
const EASE_OUT := 3.0
## A boss's ring takes only this much of the pulling back it asks for from above.
const FOCUS_SHARE := 0.4
## The enemy he aims at by himself: so far off at most (m), within so many degrees of where the camera looks.
const AIM_HELP := 6.0
const AIM_HELP_ANGLE := 28.0

@export var target: Node3D
@export_range(30.0, 89.0) var pitch_degrees := 55.0
@export_range(-180.0, 180.0) var yaw_degrees := 0.0
## 20 m makes a 2 m character about 7% of the screen's height (docs/art/style-guide.md, Scale).
@export var distance := 20.0
## Higher values make the camera follow the target more tightly.
@export var follow_sharpness := 10.0
@export var max_shake_offset := 0.6
## How quickly the zoom and the lean towards a focus point change (higher is quicker).
@export var focus_sharpness := 2.5

var view := View.ABOVE
var _trauma := 0.0
var _focus_point := Vector3.ZERO
var _focus_weight := 0.0
var _focus_weight_goal := 0.0
var _zoom := 1.0
var _zoom_goal := 1.0
## Behind him: which way it looks and how far it's tipped down (radians), and how far it is from his head now (m).
var _yaw := 0.0
var _tip := atan2(UP, BACK)
var _away := 0.0
var _mark: MeshInstance3D
## Whom he aims at (BEHIND); null: nobody, just ahead.
var _aimed_at: Enemy

## The view the next run begins with (dev mode keeps it from one run to the next).
static var chosen := View.BEHIND

@onready var camera: Camera3D = $Camera3D


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	Game.camera_shake_requested.connect(add_trauma)
	Game.camera_focus_requested.connect(focus)
	take_view(chosen if Settings.dev_mode else View.ABOVE)


func _exit_tree() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func take_view(next: View) -> void:
	view = next
	_yaw = deg_to_rad(yaw_degrees)
	_tip = atan2(UP, BACK)
	_away = _full_distance()
	camera.fov = ABOVE_FOV if view == View.ABOVE else BEHIND_FOV
	# Behind him it's placed anew every frame.
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_INHERIT if view == View.ABOVE else Node.PHYSICS_INTERPOLATION_MODE_OFF
	if view == View.ABOVE:
		rotation = Vector3(0.0, _yaw, 0.0)
		camera.rotation = Vector3(-deg_to_rad(pitch_degrees), 0.0, 0.0)
		_place_camera()
	snap_to_target()
	_hold_mouse()


## The next view in turn (dev mode).
func next_view() -> void:
	chosen = ((view + 1) % View.size()) as View
	take_view(chosen)
	Game.announce(VIEW_NAMES[view])


## Jumps to the target without the smooth follow (the start of a run).
func snap_to_target() -> void:
	if target:
		global_position = target.global_position
		reset_physics_interpolation()
		if view != View.ABOVE:
			_stand_behind(1.0)


## Is it the mouse that turns it (and not a pointer that aims)?
func is_turned() -> bool:
	return view == View.BEHIND


## Where on the screen he aims: the middle of it when the mouse turns the camera, else the mouse.
func aim_spot() -> Vector2:
	return get_viewport().get_visible_rect().size * 0.5 if is_turned() else get_viewport().get_mouse_position()


## What he aims at when the camera looks at point on the ground: the enemy nearest to that way, if there's one close by.
func aim_at(point: Vector3) -> Vector3:
	_aimed_at = null
	if not is_turned():
		return point
	var from := target.global_position
	var ahead := Vector3.FORWARD.rotated(Vector3.UP, _yaw)
	var best := point
	var least := INF
	for enemy in Game.enemies_in_cone(from, ahead, AIM_HELP, deg_to_rad(AIM_HELP_ANGLE)):
		var way := enemy.global_position - from
		way.y = 0.0
		var off := way.length() * (1.0 + ahead.angle_to(way) * 2.0) if way.length() > 0.1 else 0.0
		if off < least:
			least = off
			best = enemy.global_position
			_aimed_at = enemy
	return best


## How large words over the fight are written at a place: from above always the same, behind him smaller the nearer it is.
func text_size(at: Vector3) -> float:
	return 1.0 if view == View.ABOVE else clampf(camera.global_position.distance_to(at) / distance, 0.35, 1.2)


func _input(event: InputEvent) -> void:
	var motion := event as InputEventMouseMotion
	if motion and is_turned() and not get_tree().paused and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		_yaw = wrapf(_yaw - deg_to_rad(motion.screen_relative.x * TURN), -PI, PI)
		_tip = clampf(_tip + deg_to_rad(motion.screen_relative.y * TURN), deg_to_rad(TIP.x), deg_to_rad(TIP.y))


func _physics_process(delta: float) -> void:
	if get_tree().paused:
		return
	var smooth := 1.0 - exp(-focus_sharpness * delta)
	_focus_weight = lerpf(_focus_weight, _focus_weight_goal, smooth)
	if not is_equal_approx(_zoom, _zoom_goal):
		_zoom = lerpf(_zoom, _zoom_goal, smooth)
		if view == View.ABOVE:
			_place_camera()
	if target and view == View.ABOVE:
		var goal := target.global_position.lerp(_focus_point, _focus_weight)
		var weight := 1.0 - exp(-follow_sharpness * delta)
		global_position = global_position.lerp(goal, weight)
	_trauma = maxf(_trauma - delta * 1.6, 0.0)
	var shake := _trauma * _trauma * max_shake_offset
	if view != View.ABOVE:
		shake *= 0.5
	camera.h_offset = randf_range(-1.0, 1.0) * shake
	camera.v_offset = randf_range(-1.0, 1.0) * shake


func _process(delta: float) -> void:
	_hold_mouse()
	if view == View.ABOVE or target == null or get_tree().paused:
		return
	_stand_behind(delta)
	_show_mark()


## Behind him: follows his head, turned and tipped as the mouse has it, and comes in before a wall.
func _stand_behind(delta: float) -> void:
	var at := target.get_global_transform_interpolated().origin if target.is_inside_tree() else target.position
	global_position = global_position.lerp(at, 1.0 - exp(-follow_sharpness * 1.6 * delta))
	rotation = Vector3(0.0, _yaw, 0.0)
	var way := Vector3(0.0, sin(_tip), cos(_tip))
	var head := global_position + Vector3.UP * HEAD
	var free := _free_way(head, global_basis * way, _full_distance())
	_away = free if free < _away else lerpf(_away, free, 1.0 - exp(-EASE_OUT * delta))
	camera.position = Vector3.UP * HEAD + way * _away
	camera.rotation = Vector3(-_tip, 0.0, 0.0)


func _full_distance() -> float:
	return Vector2(BACK, UP).length() * lerpf(1.0, _zoom, FOCUS_SHARE)


## How far (m) it can go that way from his head before a wall is in the way.
func _free_way(from: Vector3, way: Vector3, most: float) -> float:
	var ball := SphereShape3D.new()
	ball.radius = ROOM
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = ball
	query.transform = Transform3D(Basis.IDENTITY, from)
	query.motion = way * most
	query.collision_mask = 1
	return maxf(get_world_3d().direct_space_state.cast_motion(query)[0] * most, 1.2)


## The ring at the feet of whom he aims at.
func _show_mark() -> void:
	if _mark == null:
		_mark = MeshInstance3D.new()
		_mark.mesh = Fx.flat_mesh(0.94, 1.0, PI, 48)
		var look := StandardMaterial3D.new()
		look.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		look.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		look.albedo_color = Color(1.0, 0.72, 0.42, 0.55)
		_mark.material_override = look
		_mark.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_mark.top_level = true
		_mark.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
		add_child(_mark)
	_mark.visible = is_instance_valid(_aimed_at) and Game.enemies.has(_aimed_at)
	if _mark.visible:
		_mark.global_position = Game.on_ground(_aimed_at.get_global_transform_interpolated().origin) + Vector3.UP * 0.06
		_mark.scale = Vector3.ONE * (_aimed_at.body_radius + 0.25)


## The mouse is kept in the window only while it turns the camera.
func _hold_mouse() -> void:
	var player := target as Player
	var wanted := Input.MOUSE_MODE_CAPTURED if is_turned() and not get_tree().paused and player and player.aims_with_mouse else Input.MOUSE_MODE_VISIBLE
	if Input.mouse_mode != wanted:
		Input.mouse_mode = wanted
	if _mark and not is_turned():
		_mark.hide()


## See Game.focus_camera(). Releasing (weight 0) keeps the old point while the lean fades out.
func focus(point: Vector3, weight: float, zoom: float) -> void:
	if weight > 0.0:
		_focus_point = point
	_focus_weight_goal = weight
	_zoom_goal = zoom


func _place_camera() -> void:
	var pitch := deg_to_rad(pitch_degrees)
	camera.position = Vector3(0.0, sin(pitch), cos(pitch)) * distance * _zoom


func add_trauma(amount: float) -> void:
	if Settings.screen_shake:
		_trauma = minf(_trauma + amount, 1.0)
