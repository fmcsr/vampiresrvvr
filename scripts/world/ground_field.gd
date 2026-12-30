class_name GroundField
extends RefCounted
## How high a map's ground is: its terraces, the stairs between them, its bridges, and the bed and banks of its lava
## river. Characters have no floor to stand on in the physics world; they ask here how high they stand (Footing) and are
## kept from walking up a terrace's side by its ledges, solids on a physics layer of their own that a leap, a dash or a
## climb goes over. The tables come from art/blender/heights.py by way of the map's layout, and height_at() does the
## same sums as the function of that name there.

## Size (m) of the cells the ground is looked up in.
const CELL := 0.25
## The ledges' physics layer (5, "ledges"). Their tops lie this much (m) under the ground, so whoever stands up there or
## climbs the stairs doesn't catch on them.
const LEDGE_LAYER := 16
const LEDGE_SINK := 0.15
## What a dash or a roll carries the hero up onto: one level, no more. Anything up to STEP (m) is just walked over.
const VAULT := 1.35
const STEP := 0.45
## Marks on the ground lie on the stairs' steps, whose edges stand out of the slope one walks on (m).
const STEP_EDGE := 0.15
## How thick the low walls beside stairs and bridges are (m).
const CHEEK := 0.35
## How far they stand up over the way between them (m).
const CHEEK_RISE := 0.35

## A piece of ground of its own: a level top, a flight of stairs or the hump of a bridge.
class Top:
	var at := Vector2.ZERO
	## The way it leads: up, for stairs.
	var way := Vector2.RIGHT
	var half_width := 0.0
	var low := 0.0
	var high := 0.0
	## Stairs reach back from `at` this far, and `landing` on beyond it; a bridge half of it to either side.
	var length := 0.0
	var landing := 0.0
	## How much of a bridge each of its ramps takes (0: this is no bridge).
	var ramp := 0.0
	var outline := PackedVector2Array()

	func height(x: float, z: float) -> float:
		if length <= 0.0:
			return high
		var along := (x - at.x) * way.x + (z - at.y) * way.y
		if ramp > 0.0:
			return high * smoothstep(0.0, 1.0, (length * 0.5 - absf(along)) / ramp)
		return lerpf(low, high, clampf(1.0 + along / length, 0.0, 1.0))


## Everything that stands above the plain ground, lowest first.
var tops: Array[Top] = []

var _size := 0
var _origin := 0.0
## Which of the tops a cell belongs to (one more than its index; 0: the plain ground), and how high the plain ground
## is at each cell's middle.
var _top_of := PackedByteArray()
var _relief := PackedFloat32Array()
## The cells that belong to a top.
var _raised := PackedInt32Array()
var _river: Dictionary = {}


## half_size: the field covers -half_size..half_size on x and z. heights: the layout's tables.
func _init(half_size: float, heights: Dictionary) -> void:
	_size = ceili(half_size * 2.0 / CELL)
	_origin = -half_size
	_top_of.resize(_size * _size)
	_relief.resize(_size * _size)
	_river = heights.get("river", {})
	if not _river.is_empty():
		_dig(_river["points"], float(_river["bed"]), float(_river["bank"]))
	for entry: Dictionary in heights.get("tops", []):
		_raise(entry)


## How high the ground is at a point (only its x and z count).
func height_at(point: Vector3) -> float:
	var x := (point.x - _origin) / CELL
	var z := (point.z - _origin) / CELL
	if x < 1.0 or z < 1.0 or x >= _size - 1 or z >= _size - 1:
		return 0.0
	var top := _top_of[int(z) * _size + int(x)]
	if top > 0:
		return tops[top - 1].height(point.x, point.z)
	x -= 0.5
	z -= 0.5
	var cell := int(z) * _size + int(x)
	var near := lerpf(_relief[cell], _relief[cell + 1], x - int(x))
	var far := lerpf(_relief[cell + _size], _relief[cell + _size + 1], x - int(x))
	return lerpf(near, far, z - int(z))


## point brought down (or up) to the ground.
func on_ground(point: Vector3) -> Vector3:
	return Vector3(point.x, height_at(point), point.z)


## Where a ray from the camera meets the ground, looking first on the level of whoever it is for.
func meet(from: Vector3, way: Vector3, level: float) -> Vector3:
	# Above the horizon, or as good as: a point far off that way.
	way.y = minf(way.y, -0.03)
	var along := (level - from.y) / way.y
	var hit := from + way * along
	if tops.is_empty() or way.y > -0.1:
		return hit
	var step := -CELL / way.y
	var point := from + way * ((_highest() + 0.05 - from.y) / way.y)
	for i in 60:
		if point.y <= height_at(point):
			return point
		point += way * step * 0.5
	return hit


## True where nobody has to climb to go straight from one point to the other.
func is_open(from: Vector3, to: Vector3) -> bool:
	if tops.is_empty():
		return true
	var count := ceili(Vector2(to.x - from.x, to.z - from.z).length() / 0.4)
	var height := height_at(from)
	for i in count:
		var next := height_at(from.lerp(to, float(i + 1) / count))
		if next - height > STEP:
			return false
		height = next
	return true


## The flight of a dash or a roll from one point to another: how high (m, in the world) he is every CELL on the way. He
## keeps his height over a gap when there's ground as high beyond it, and is up before he comes to a ledge. The flight
## ends short of a wall too high to vault, `room` m on (INF: nothing stops it). Nothing is worked out over level ground
## (an empty flight).
func flight(from: Vector3, to: Vector3) -> Dictionary:
	var span := Vector2(to.x - from.x, to.z - from.z).length()
	var count := maxi(ceili(span / CELL), 1)
	var heights := PackedFloat32Array()
	var room := INF
	for i in count + 1:
		var height := height_at(from.lerp(to, float(i) / count))
		# (Beyond a gap he meets the far side as high as he set out.)
		if i > 0 and height - maxf(heights[i - 1], heights[0]) > VAULT:
			room = maxf(span * (i - 1) / count - Player.BODY_RADIUS, 0.0)
			break
		heights.append(height)
	var last := heights.size() - 1
	var level := true
	for height in heights:
		level = level and absf(height - heights[0]) < 0.02
	if level:
		return {"room": room, "heights": PackedFloat32Array()}
	# Over a gap: as high as the lower of the two sides.
	var ahead := heights.duplicate()
	for i in range(last - 1, -1, -1):
		ahead[i] = maxf(ahead[i], ahead[i + 1])
	var behind := heights[0]
	for i in last + 1:
		behind = maxf(behind, heights[i])
		heights[i] = maxf(heights[i], minf(behind, ahead[i]))
	# Up in time for a ledge, down no faster than one falls.
	var slope := 1.5 * span / count
	for i in range(last - 1, -1, -1):
		heights[i] = maxf(heights[i], heights[i + 1] - slope)
	return {"room": room, "heights": heights}


## The heights as a picture (one texel a cell, in m), which lays the marks on the ground over its ups and downs.
func picture() -> Image:
	var values := _relief.duplicate()
	for cell in _raised:
		var top := tops[_top_of[cell] - 1]
		var place := _middle(cell)
		values[cell] = top.height(place.x, place.y) + (STEP_EDGE if top.length > 0.0 and top.ramp == 0.0 else 0.0)
	var image := Image.create_from_data(_size, _size, false, Image.FORMAT_RF, values.to_byte_array())
	# (Not every graphics card smooths between whole floats.)
	image.convert(Image.FORMAT_RH)
	return image


## The heights at the cells' middles in cells (not m), for a floor the dead fall on that is drawn to that scale.
func samples() -> PackedFloat32Array:
	var values := _relief.duplicate()
	for cell in _raised:
		var place := _middle(cell)
		values[cell] = tops[_top_of[cell] - 1].height(place.x, place.y)
	for cell in values.size():
		values[cell] /= CELL
	return values


## How many cells the field is across.
func size() -> int:
	return _size


## The sides of everything raised, as solids.
func ledges() -> Array[Dictionary]:
	var solids: Array[Dictionary] = []
	for top in tops:
		if top.ramp > 0.0:
			# The hump of a bridge, in slices.
			var slice := top.length / 12.0
			for i in 12:
				var along := (i + 0.5 - 6.0) * slice
				var place := top.at + top.way * along
				var high := top.height(place.x, place.y) - LEDGE_SINK
				if high > 0.05:
					solids.append(_prism(_oblong(top, along - slice * 0.5, along + slice * 0.5), -0.8, [high, high, high, high]))
		elif top.length > 0.0:
			var high := top.high - LEDGE_SINK
			var low := top.low - LEDGE_SINK
			solids.append(_prism(_oblong(top, -top.length, top.landing), top.low - 0.8, [low, high, high, low]))
		else:
			for part in Geometry2D.decompose_polygon_in_convex(top.outline):
				var highs: Array[float] = []
				highs.resize(part.size())
				highs.fill(top.high - LEDGE_SINK)
				solids.append(_prism(part, top.low - 0.8, highs))
		# Nobody walks off stairs or a bridge over their sides.
		for side: float in ([-1.0, 1.0] if top.length > 0.0 else []):
			var parts := 12 if top.ramp > 0.0 else 1
			var from := -top.length * (0.5 if top.ramp > 0.0 else 1.0)
			var long := top.length / parts
			for i in parts:
				var near := from + i * long
				var strip := _strip(top, near, near + long, side)
				var foot := _along(top, near) + CHEEK_RISE
				var head := _along(top, near + long) + CHEEK_RISE
				solids.append(_prism(strip, top.low - 0.8, [foot, head, head, foot]))
	return solids


## The faces one can walk on that stand above the plain ground, for the navigation mesh, wound the way it takes as
## facing up.
func faces() -> PackedVector3Array:
	var list := PackedVector3Array()
	for top in tops:
		var outline := top.outline
		if top.ramp > 0.0:
			for i in 12:
				_add_face(list, top, _oblong(top, (i - 6.0) * top.length / 12.0, (i - 5.0) * top.length / 12.0))
			continue
		if top.length > 0.0:
			outline = _oblong(top, -top.length, top.landing)
		_add_face(list, top, outline)
	return list


## The low walls along both sides of stairs and bridges, for whoever must come onto them by their ends: the outline of
## each and from how far down to how far up it bars the way.
func cheeks() -> Array[Dictionary]:
	var strips: Array[Dictionary] = []
	for top in tops:
		if top.length <= 0.0:
			continue
		var from := -top.length * (0.5 if top.ramp > 0.0 else 1.0)
		var to := top.length * 0.5 if top.ramp > 0.0 else 0.0
		for side: float in [-1.0, 1.0]:
			var ring := PackedVector3Array()
			for at in _strip(top, from, to, side):
				ring.append(Vector3(at.x, 0.0, at.y))
			strips.append({"ring": ring, "low": top.low - 1.0, "high": top.high + 1.0})
	return strips


## Where one can get up or down the side of something raised: [{"high", "low"}], a pair of points every so many metres
## along every side that falls off to something one can stand on.
func sides(apart: float) -> Array[Dictionary]:
	var pairs: Array[Dictionary] = []
	for top in tops:
		if top.length > 0.0:
			continue
		for i in top.outline.size():
			var from := top.outline[i]
			var to := top.outline[(i + 1) % top.outline.size()]
			var count := floori(from.distance_to(to) / apart)
			var out := (to - from).normalized().orthogonal()
			if Geometry2D.is_point_in_polygon((from + to) * 0.5 + out * 0.1, top.outline):
				out = -out
			for k in count:
				var edge := from.lerp(to, (k + 0.5) / count)
				var high := on_ground(Vector3(edge.x - out.x * 0.9, 0.0, edge.y - out.y * 0.9))
				var low := on_ground(Vector3(edge.x + out.x * 1.0, 0.0, edge.y + out.y * 1.0))
				var foot := on_ground(Vector3(edge.x + out.x * 0.3, 0.0, edge.y + out.y * 0.3))
				if high.y - low.y > STEP and absf(high.y - top.high) < 0.01 and absf(foot.y - low.y) < 0.1 and low.y > -0.1:
					pairs.append({"high": high, "low": low})
	return pairs


## In the river's melt.
func is_melt(at: Vector3) -> bool:
	return not _river.is_empty() and height_at(at) < float(_river["melt"])


## Points along the middle of the river, so far apart (m), on its melt.
func along_river(apart: float) -> Array[Vector3]:
	var places: Array[Vector3] = []
	var points: Array = _river.get("points", [])
	var left := apart * 0.5
	for i in points.size() - 1:
		var from := Vector2(float(points[i][0]), float(points[i][1]))
		var to := Vector2(float(points[i + 1][0]), float(points[i + 1][1]))
		while left < from.distance_to(to):
			var at := from.move_toward(to, left)
			if maxf(absf(at.x), absf(at.y)) < -_origin:
				places.append(Vector3(at.x, float(_river["surface"]), at.y))
			left += apart
		left -= from.distance_to(to)
	return places


## The rings of the river's melt, one for every stretch of it, for whoever must walk around it.
func melt() -> Array[PackedVector3Array]:
	var stretches: Array[PackedVector3Array] = []
	var points: Array = _river.get("points", [])
	for i in points.size() - 1:
		var from := Vector2(float(points[i][0]), float(points[i][1]))
		var to := Vector2(float(points[i + 1][0]), float(points[i + 1][1]))
		var across := (to - from).normalized().orthogonal()
		var ring := PackedVector3Array()
		for corner: Vector2 in [from + across * float(points[i][2]), to + across * float(points[i + 1][2]),
				to - across * float(points[i + 1][2]), from - across * float(points[i][2])]:
			ring.append(Vector3(corner.x, 0.0, corner.y))
		stretches.append(ring)
	return stretches


func _highest() -> float:
	var highest := 0.0
	for top in tops:
		highest = maxf(highest, top.high)
	return highest


func _raise(entry: Dictionary) -> void:
	var top := Top.new()
	top.high = float(entry["high"])
	top.low = float(entry.get("low", 0.0))
	if entry.has("outline"):
		for point: Array in entry["outline"]:
			top.outline.append(Vector2(float(point[0]), float(point[1])))
	else:
		top.at = Vector2(float(entry["at"][0]), float(entry["at"][1]))
		top.way = Vector2(float(entry["way"][0]), float(entry["way"][1]))
		top.half_width = float(entry["width"]) * 0.5
		top.length = float(entry["length"])
		top.ramp = float(entry.get("ramp", 0.0))
		top.landing = float(entry.get("landing", 0.0))
		top.outline = _oblong(top, -top.length * 0.5, top.length * 0.5) if top.ramp > 0.0 else _oblong(top, -top.length, top.landing)
	tops.append(top)
	var low := top.outline[0]
	var high := top.outline[0]
	for point in top.outline:
		low = low.min(point)
		high = high.max(point)
	for cell in _cells(low, high):
		var place := _middle(cell)
		if Geometry2D.is_point_in_polygon(place, top.outline) and (_top_of[cell] == 0 or tops[_top_of[cell] - 1].height(place.x, place.y) < top.height(place.x, place.y)):
			if _top_of[cell] == 0:
				_raised.append(cell)
			_top_of[cell] = tops.size()


## The river's bed and banks: how far each cell nearby is from the melt.
func _dig(points: Array, bed: float, bank: float) -> void:
	var away := PackedFloat32Array()
	away.resize(_relief.size())
	away.fill(INF)
	for i in points.size() - 1:
		var from := Vector2(float(points[i][0]), float(points[i][1]))
		var to := Vector2(float(points[i + 1][0]), float(points[i + 1][1]))
		var reach := Vector2.ONE * (maxf(float(points[i][2]), float(points[i + 1][2])) + bank + CELL)
		for cell in _cells(from.min(to) - reach, from.max(to) + reach):
			var place := _middle(cell)
			var share := clampf((place - from).dot(to - from) / from.distance_squared_to(to), 0.0, 1.0)
			away[cell] = minf(away[cell], place.distance_to(from.lerp(to, share)) - lerpf(float(points[i][2]), float(points[i + 1][2]), share))
	for cell in away.size():
		if away[cell] < bank:
			_relief[cell] = bed * (1.0 - smoothstep(0.0, 1.0, (away[cell] + 0.3) / (bank + 0.3)))


## The cells from one corner to another.
func _cells(low: Vector2, high: Vector2) -> PackedInt32Array:
	var cells := PackedInt32Array()
	for z in range(clampi(floori((low.y - _origin) / CELL), 0, _size - 1), clampi(ceili((high.y - _origin) / CELL), 0, _size - 1) + 1):
		for x in range(clampi(floori((low.x - _origin) / CELL), 0, _size - 1), clampi(ceili((high.x - _origin) / CELL), 0, _size - 1) + 1):
			cells.append(z * _size + x)
	return cells


func _middle(cell: int) -> Vector2:
	return Vector2(_origin + (cell % _size + 0.5) * CELL, _origin + (floori(float(cell) / _size) + 0.5) * CELL)


## The part of a top from here to there along its way, as wide as it is.
static func _oblong(top: Top, from: float, to: float) -> PackedVector2Array:
	var side := top.way.orthogonal() * top.half_width
	return PackedVector2Array([top.at + top.way * from + side, top.at + top.way * to + side, top.at + top.way * to - side, top.at + top.way * from - side])


## The low wall beside a top, from here to there along its way (side: 1 or -1).
static func _strip(top: Top, from: float, to: float, side: float) -> PackedVector2Array:
	var near := top.way.orthogonal() * side * top.half_width
	var far := top.way.orthogonal() * side * (top.half_width + CHEEK)
	return PackedVector2Array([top.at + top.way * from + near, top.at + top.way * to + near, top.at + top.way * to + far, top.at + top.way * from + far])


static func _along(top: Top, along: float) -> float:
	var at := top.at + top.way * along
	return top.height(at.x, at.y)


static func _prism(outline: PackedVector2Array, foot: float, highs: Array) -> Dictionary:
	var points := PackedVector3Array()
	for i in outline.size():
		points.append(Vector3(outline[i].x, foot, outline[i].y))
		points.append(Vector3(outline[i].x, highs[i], outline[i].y))
	return {"points": points}


static func _add_face(list: PackedVector3Array, top: Top, outline: PackedVector2Array) -> void:
	var corners := Geometry2D.triangulate_polygon(outline)
	for i in range(0, corners.size(), 3):
		var a := outline[corners[i]]
		var b := outline[corners[i + 1]]
		var c := outline[corners[i + 2]]
		for point: Vector2 in ([a, b, c] if (b - a).cross(c - a) > 0.0 else [a, c, b]):
			list.append(Vector3(point.x, top.height(point.x, point.y), point.y))
