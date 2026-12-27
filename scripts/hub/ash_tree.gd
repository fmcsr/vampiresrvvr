class_name AshTree
extends Node3D
## The burnt ash tree at the edge of the camp: its boughs carry the skill tree, its roots, in the ground cut open under it,
## the core tree. Where a limb has been brought back to life, light in its color climbs through the cracks of its bark.
## art/blender/ash_tree.py grows it after resources/skills/ash_tree.json, which also says where each node hangs.

const MODEL := preload("res://models/ash_tree/ash_tree.gltf")
const BARK := preload("res://materials/camp/ash_bark.tres")
const SOIL := preload("res://materials/camp/cut_soil.tres")
const STONES := preload("res://materials/camp/cut_stones.tres")
const LAYOUT := "res://resources/skills/ash_tree.json"
## Px of the layout to a metre, and how far before the limbs the nodes hang (m).
const PX := 100.0
const BEFORE := 0.10
## What the boughs and the roots are lit with.
const COLORS := {
	"might": Color(1.0, 0.80, 0.52), "fire": Color(1.0, 0.36, 0.09), "agility": Color(0.80, 0.92, 0.88), "storm": Color(0.32, 0.70, 1.0),
	"shadow": Color(0.60, 0.34, 1.0),
	"war": Color(1.0, 0.33, 0.16), "flesh": Color(0.62, 0.90, 0.36), "fortune": Color(1.0, 0.74, 0.26), "paths": Color(0.34, 0.88, 0.82),
}
## How quickly the light climbs (shares of the limb per second).
const CLIMB := 0.35

static var _layout: Dictionary

var _limbs: Dictionary[String, MeshInstance3D] = {}
var _grown: Dictionary[String, float] = {}
var _shown: Dictionary[String, float] = {}


static func layout() -> Dictionary:
	if _layout.is_empty():
		_layout = JSON.parse_string(FileAccess.get_file_as_string(LAYOUT))
	return _layout


## Where a node hangs, in the tree's own space. part: crown or roots.
static func spot(part: String, id: String) -> Vector3:
	var data: Dictionary = layout()[part]
	var node: Array = data["nodes"][id]
	var x := (float(node[1]) - float(layout()["width"]) * 0.5) / PX
	var y := (float(data["height"]) - float(node[2])) / PX if part == "crown" else -float(node[2]) / PX
	return Vector3(x, y, BEFORE)


## How far along a limb (0 at the trunk, 1 at its tip) the light has to come to reach the last of these nodes on it.
static func reach(part: String, limb: String, ids: Array[String]) -> float:
	var line: Array = layout()[part]["limbs"][limb]
	var whole := 0.0
	for i in range(1, line.size()):
		whole += _point(line[i]).distance_to(_point(line[i - 1]))
	var farthest := 0.0
	for id in ids:
		var node: Array = layout()[part]["nodes"][id]
		var at := Vector2(node[1], node[2])
		var nearest := INF
		var there := 0.0
		var gone := 0.0
		for i in range(1, line.size()):
			var from := _point(line[i - 1])
			var on := Geometry2D.get_closest_point_to_segment(at, from, _point(line[i]))
			if on.distance_to(at) < nearest:
				nearest = on.distance_to(at)
				there = gone + from.distance_to(on)
			gone += from.distance_to(_point(line[i]))
		farthest = maxf(farthest, there / whole)
	return farthest


static func _point(at: Array) -> Vector2:
	return Vector2(at[0], at[1])


func _ready() -> void:
	var tree := MODEL.instantiate()
	add_child(tree)
	for mesh: MeshInstance3D in tree.find_children("*", "MeshInstance3D", true, false):
		var name := String(mesh.name)
		match name:
			"Earth":
				mesh.material_override = SOIL
			"Stones":
				mesh.material_override = STONES
			_:
				mesh.material_override = BARK
				var limb := name.get_slice("_", 1) if name.begins_with("Bough_") or name.begins_with("Root_") else ""
				if COLORS.has(limb):
					_limbs[limb] = mesh
					mesh.set_instance_shader_parameter("sap_color", COLORS[limb])


## How far up (or down) a limb the light has come, 0 to 1; it climbs there, or is there at once.
func grow(limb: String, amount: float, at_once := false) -> void:
	_grown[limb] = amount
	if at_once or not _shown.has(limb):
		_shown[limb] = amount
		_limbs[limb].set_instance_shader_parameter("grown", amount)


func _process(delta: float) -> void:
	for limb in _grown:
		if not is_equal_approx(_shown[limb], _grown[limb]):
			_shown[limb] = move_toward(_shown[limb], _grown[limb], CLIMB * delta)
			_limbs[limb].set_instance_shader_parameter("grown", _shown[limb])
