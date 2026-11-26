class_name CameraRig
extends Node3D
## Diablo-style follow camera: fixed tilted angle, smooth follow and shake. During a boss fight
## it pulls back and leans towards the ring's center (Game.focus_camera).
## Set the angle and distance here; the Camera3D position is computed in code.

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

var _trauma := 0.0
var _focus_point := Vector3.ZERO
var _focus_weight := 0.0
var _focus_weight_goal := 0.0
var _zoom := 1.0
var _zoom_goal := 1.0

@onready var camera: Camera3D = $Camera3D


func _ready() -> void:
	rotation_degrees = Vector3(0.0, yaw_degrees, 0.0)
	camera.rotation = Vector3(-deg_to_rad(pitch_degrees), 0.0, 0.0)
	_place_camera()
	Game.camera_shake_requested.connect(add_trauma)
	Game.camera_focus_requested.connect(focus)
	snap_to_target()


## Jumps to the target without the smooth follow (the start of a run).
func snap_to_target() -> void:
	if target:
		global_position = target.global_position
		reset_physics_interpolation()


func _physics_process(delta: float) -> void:
	var smooth := 1.0 - exp(-focus_sharpness * delta)
	_focus_weight = lerpf(_focus_weight, _focus_weight_goal, smooth)
	if not is_equal_approx(_zoom, _zoom_goal):
		_zoom = lerpf(_zoom, _zoom_goal, smooth)
		_place_camera()
	if target:
		var goal := target.global_position.lerp(_focus_point, _focus_weight)
		var weight := 1.0 - exp(-follow_sharpness * delta)
		global_position = global_position.lerp(goal, weight)
	_trauma = maxf(_trauma - delta * 1.6, 0.0)
	var shake := _trauma * _trauma * max_shake_offset
	camera.h_offset = randf_range(-1.0, 1.0) * shake
	camera.v_offset = randf_range(-1.0, 1.0) * shake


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
