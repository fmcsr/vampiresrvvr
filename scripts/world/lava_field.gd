class_name LavaField
extends RefCounted
## Where a map's lava is: its cracks and channel rings minus its bridges, painted into a grid once so
## a lookup is a single array read (GameMap checks everyone standing on the map several times a
## second). Points are on the ground plane: Godot's (x, z).

## Grid cell size (m).
const CELL := 0.5

var _origin := Vector2.ZERO
var _size := 0
var _cells := PackedByteArray()


## half_size: the grid covers -half_size..half_size on both axes. cracks: [{"points": [[x, z]...],
## "width"}], rings: [{"center": [x, z], "radius", "width"}], bridges: [{"at": [x, z], "half":
## [along, across], "yaw"}] (as in the map's layout file).
func _init(half_size: float, cracks: Array, rings: Array, bridges: Array) -> void:
	_size = ceili(half_size * 2.0 / CELL)
	_origin = Vector2(-half_size, -half_size)
	_cells.resize(_size * _size)
	for crack: Dictionary in cracks:
		var points: Array = crack["points"]
		for i in points.size() - 1:
			_paint_segment(_point(points[i]), _point(points[i + 1]), float(crack["width"]) * 0.5)
	for ring: Dictionary in rings:
		_paint_ring(_point(ring["center"]), float(ring["radius"]), float(ring["width"]) * 0.5)
	for bridge: Dictionary in bridges:
		_clear_rectangle(_point(bridge["at"]), _point(bridge["half"]), float(bridge["yaw"]))


func is_lava(at: Vector3) -> bool:
	var x := floori((at.x - _origin.x) / CELL)
	var z := floori((at.z - _origin.y) / CELL)
	if x < 0 or z < 0 or x >= _size or z >= _size:
		return false
	return _cells[z * _size + x] != 0


## How many cells are lava (for tests).
func cell_count() -> int:
	return _cells.count(1)


func _paint_segment(a: Vector2, b: Vector2, half_width: float) -> void:
	for cell in _cells_near(a.min(b) - Vector2.ONE * half_width, a.max(b) + Vector2.ONE * half_width):
		var center := _cell_center(cell)
		var t := clampf((center - a).dot(b - a) / maxf((b - a).length_squared(), 0.0001), 0.0, 1.0)
		if center.distance_to(a.lerp(b, t)) <= half_width:
			_cells[cell] = 1


func _paint_ring(center: Vector2, radius: float, half_width: float) -> void:
	var reach := Vector2.ONE * (radius + half_width)
	for cell in _cells_near(center - reach, center + reach):
		if absf(_cell_center(cell).distance_to(center) - radius) <= half_width:
			_cells[cell] = 1


## A bridge: a rectangle half[0] along the lava's flow and half[1] across it, turned by yaw.
func _clear_rectangle(center: Vector2, half: Vector2, yaw: float) -> void:
	var reach := Vector2.ONE * half.length()
	for cell in _cells_near(center - reach, center + reach):
		var local := (_cell_center(cell) - center).rotated(yaw)
		if absf(local.x) <= half.x and absf(local.y) <= half.y:
			_cells[cell] = 0


## Indexes of the cells whose centers lie in the box from low to high.
func _cells_near(low: Vector2, high: Vector2) -> PackedInt32Array:
	var cells := PackedInt32Array()
	var x0 := maxi(floori((low.x - _origin.x) / CELL), 0)
	var z0 := maxi(floori((low.y - _origin.y) / CELL), 0)
	var x1 := mini(ceili((high.x - _origin.x) / CELL), _size - 1)
	var z1 := mini(ceili((high.y - _origin.y) / CELL), _size - 1)
	for z in range(z0, z1 + 1):
		for x in range(x0, x1 + 1):
			cells.append(z * _size + x)
	return cells


func _cell_center(cell: int) -> Vector2:
	return _origin + (Vector2(cell % _size, floori(float(cell) / _size)) + Vector2(0.5, 0.5)) * CELL


static func _point(values: Array) -> Vector2:
	return Vector2(float(values[0]), float(values[1]))
