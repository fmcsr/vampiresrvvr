class_name ChainBlade
extends Node3D
## What the hero's weapon turns into for the Whirlwind: a slim blade on a chain that runs out of the hilt left
## in his hand (the kit's dart and hilt). It goes the way the Spin clips swing it (StrikeMoves.WHIRL, written
## with them by art/blender/hero_moves.py): a blink into the whirl the weapon breaks up into links that fly out
## to the chain's reach, the blade goes round him to the left, lashes out once more low over the ground and
## comes back in, and the weapon is whole again. WhirlwindFx sets it on fire.
## It hangs on the hero's model, so it turns and walks with it, in metres: ahead is +Z and the hero's left +X.
## Whoever holds it frees it once it is_done(); cut() ends it at once.

## The hero's pose has been set and the chain laid for this frame.
signal moved
## It's cut short, and the chain is about to go.
signal broken

const HAND := "hand_r"
## Rows of StrikeMoves.WHIRL in a second.
const ROWS := 60.0
## The blade's length (m) and how much broader than the kit's it is, how far apart the links lie and how big they
## are, and how many there can be.
const BLADE_LENGTH := 0.6
const BLADE_BREADTH := 1.3
const PITCH := 0.108
const LINK_SIZE := 0.132
const MAX_LINKS := 96
## Where the chain leaves the hilt: up from the middle of the grip (the model's m).
const RING := 0.142
## Steps the chain's curve is measured in.
const STEPS := 18
## How far (radians) the blade trails the line from the hand out to it, and how deep the chain sags (m).
const TRAILING := 0.17
const SAG := 0.09

## Out to the blade's point from the hero's middle (m).
var reach := 4.4
## How far round the blade has gone (radians, growing; whole turns taken off, 0 is ahead and + the hero's
## left), and the share of the reach it's out to.
var turned := 0.0
var out := 0.0
## The weapon is a chain now; it's in its last lash; it's coming back in from it.
var is_out := false
var is_lash := false
var is_reeling := false
## The blade's point, its ring, and the hand, in this node's space.
var point := Vector3.ZERO
var ring := Vector3.ZERO
var hand := Vector3.ZERO

var _animator: CharacterAnimator
var _skeleton: Skeleton3D
var _bone := -1
var _weapon: MeshInstance3D
var _hilt := MeshInstance3D.new()
var _blade := MeshInstance3D.new()
var _links := MultiMeshInstance3D.new()
var _materials: Array[ShaderMaterial] = []
var _started := false
var _curve := PackedVector3Array()
var _lengths := PackedFloat32Array()


## The chain in the hand of the hero's model (body) as its animator plays the Spin clips, out to reach (m).
static func hold(body: Node3D, animator: CharacterAnimator, reach: float) -> ChainBlade:
	var chain := ChainBlade.new()
	chain.reach = reach
	chain._animator = animator
	chain._skeleton = body.find_children("*", "Skeleton3D", true, false)[0]
	chain._weapon = body.find_child("Sword", true, false)
	chain.scale = Vector3.ONE / HeroLook.SCALE
	body.add_child(chain)
	return chain


## The hero is free to go on: the weapon has been back a moment.
func is_done() -> bool:
	return _animator.held_clip() == &"Spin_End" and _animator.held_time() >= StrikeMoves.SPIN_FREE


## The whirl breaks off: the weapon is back at once.
func cut() -> void:
	if is_out:
		broken.emit()
	_show_chain(false)
	queue_free()


func _ready() -> void:
	# It's laid every frame, not every physics tick; the hero's own movement carries it smoothly.
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_curve.resize(STEPS + 1)
	_lengths.resize(STEPS + 1)
	_bone = _skeleton.find_bone(HAND)
	_hilt.mesh = FxShapes.shape(&"hilt")
	_hilt.name = "ChainHilt"
	_weapon.get_parent().add_child(_hilt)
	_blade.mesh = FxShapes.shape(&"dart")
	add_child(_blade)
	var many := MultiMesh.new()
	many.transform_format = MultiMesh.TRANSFORM_3D
	many.use_colors = true
	many.mesh = FxShapes.shape(&"link")
	many.instance_count = MAX_LINKS
	_links.multimesh = many
	_links.custom_aabb = AABB(Vector3(-1.0, 0.0, -1.0) * (reach * 1.2) + Vector3.DOWN, Vector3(2.0, 0.0, 2.0) * (reach * 1.2) + Vector3.UP * 4.0)
	add_child(_links)
	for part: GeometryInstance3D in [_hilt, _blade, _links]:
		var material := ShaderMaterial.new()
		material.shader = PowerFx.FORGED
		material.set_shader_parameter("noise", PowerFx.noise_texture())
		material.set_shader_parameter("is_link", 1.0 if part == _links else 0.0)
		material.set_shader_parameter("heat", 0.0 if part == _hilt else 1.0)
		part.material_override = material
		part.layers = ModelTools.CHARACTER_LAYERS
		_materials.append(material)
	_show_chain(false)
	_skeleton.skeleton_updated.connect(_follow)


func _exit_tree() -> void:
	_show_chain(false)
	if is_instance_valid(_hilt):
		_hilt.queue_free()


## How the metal glows: in color, hot where it's hottest, and all of it white-hot when it has just changed
## (flash 1, cooling to 0).
func set_glow(color: Color, hot: Color, flash: float) -> void:
	for material in _materials:
		material.set_shader_parameter("glow_color", color)
		material.set_shader_parameter("hot_color", hot)
		material.set_shader_parameter("flash", flash)


## The way along the ground to where the blade is `turned` radians round (this node's space).
static func way(angle: float) -> Vector3:
	return Vector3(sin(angle), 0.0, cos(angle))


func _show_chain(shown: bool) -> void:
	is_out = shown
	_blade.visible = shown
	_links.visible = shown
	if is_instance_valid(_hilt):
		_hilt.visible = shown
	if is_instance_valid(_weapon):
		_weapon.visible = not shown


## The hero's pose has just been set: the chain goes where its hand and the clip have it.
func _follow() -> void:
	var clip := _animator.held_clip()
	# (The pose is set once more as the run's scene is taken down.)
	if is_queued_for_deletion() or not is_inside_tree() or not StrikeMoves.WHIRL.has(clip):
		return
	var time := _animator.held_time()
	var rows: PackedVector3Array = StrikeMoves.WHIRL[clip]
	var at := clampf(time * ROWS, 0.0, rows.size() - 1.001)
	var row := rows[int(at)].lerp(rows[int(at) + 1], at - floorf(at))
	var angle := deg_to_rad(row.x)
	if _started:
		turned += wrapf(angle - turned, -0.3, TAU - 0.3)
	else:
		_started = true
		turned = angle
	out = row.y
	is_lash = clip == &"Spin_End" and time <= StrikeMoves.LASH_OVER
	is_reeling = clip == &"Spin_End" and not is_lash
	var shown := not (clip == &"Spin_Start" and time < StrikeMoves.CHAIN_OUT) and not (clip == &"Spin_End" and time >= StrikeMoves.CHAIN_BACK)
	if shown != is_out:
		_show_chain(shown)
	elif shown:
		# (A bow burning away meanwhile would give the weapon back.)
		_weapon.visible = false
	var grip := transform.affine_inverse() * _local(_skeleton) * _skeleton.get_bone_global_pose(_bone) * _weapon.transform
	_hilt.transform = _weapon.transform
	hand = grip * (Vector3.UP * RING)
	_lay(hand, grip.basis.y.normalized(), row.z)
	moved.emit()


## Where a node under the hero's model is in the model's space.
func _local(node: Node3D) -> Transform3D:
	var place := node.transform
	var above := node.get_parent() as Node3D
	while above and above != get_parent():
		place = above.transform * place
		above = above.get_parent() as Node3D
	return place


## Lays the chain from the hand, which points it along ahead, to its blade flying height above the ground.
func _lay(from: Vector3, ahead: Vector3, height: float) -> void:
	# It begins (and ends) lying where the weapon's blade was.
	var blade_tip := from + ahead * maxf(_weapon.mesh.get_aabb().end.y - RING, 0.35) * HeroLook.SCALE
	var grown := clampf((out - StrikeMoves.CHAIN_SHORT) / (1.0 - StrikeMoves.CHAIN_SHORT), 0.0, 1.0)
	point = blade_tip.lerp(way(turned) * reach * maxf(out, 1.0) + Vector3.UP * height, grown)
	var across := point - from
	across = across.normalized().rotated(Vector3.UP, -TRAILING * grown)
	ring = point - across * BLADE_LENGTH
	_blade.transform = Transform3D(Basis.looking_at(-across, Vector3.UP).scaled_local(Vector3(BLADE_BREADTH, 1.0, 1.0) * BLADE_LENGTH), point)
	# Out of the hilt the way the hand points it, into the blade's ring the way the blade flies.
	var length := from.distance_to(ring)
	var bend := length * 0.32
	var one := from + ahead * bend
	var other := ring - across * bend
	var total := 0.0
	for i in STEPS + 1:
		var t := float(i) / STEPS
		var p := from.bezier_interpolate(one, other, ring, t)
		p.y -= SAG * grown * sin(PI * t)
		_curve[i] = p
		if i > 0:
			total += p.distance_to(_curve[i - 1])
		_lengths[i] = total
	_string_links(total)


## Links all along the curve, counted from the blade in: the chain pays out of the hilt.
func _string_links(total: float) -> void:
	var count := mini(ceili(total / PITCH), MAX_LINKS)
	var buffer := PackedFloat32Array()
	buffer.resize(MAX_LINKS * 16)
	var step := STEPS
	for i in count:
		var away := (i + 0.4) * PITCH
		var at := maxf(total - away, 0.0)
		while step > 1 and _lengths[step - 1] > at:
			step -= 1
		var a := _curve[step - 1]
		var b := _curve[step]
		var p := a.lerp(b, clampf((at - _lengths[step - 1]) / maxf(_lengths[step] - _lengths[step - 1], 0.0001), 0.0, 1.0))
		var along := (b - a).normalized()
		var side := along.cross(Vector3.UP).normalized()
		var up := side.cross(along)
		# Every other link is turned a quarter, and all of them lean a little their own way.
		var turn := (i % 2) * PI * 0.5 + 0.45 + 0.35 * sin(i * 2.3)
		var x := (side * cos(turn) + up * sin(turn)) * LINK_SIZE
		var y := (up * cos(turn) - side * sin(turn)) * LINK_SIZE
		var z := along * LINK_SIZE
		x *= 0.62
		var heat := clampf(1.0 - away / maxf(reach * 0.62, 0.1), 0.0, 1.0)
		var o := i * 16
		buffer[o] = x.x
		buffer[o + 1] = y.x
		buffer[o + 2] = z.x
		buffer[o + 3] = p.x
		buffer[o + 4] = x.y
		buffer[o + 5] = y.y
		buffer[o + 6] = z.y
		buffer[o + 7] = p.y
		buffer[o + 8] = x.z
		buffer[o + 9] = y.z
		buffer[o + 10] = z.z
		buffer[o + 11] = p.z
		buffer[o + 12] = heat
		buffer[o + 13] = fmod(i * 0.618, 1.0)
		buffer[o + 14] = 0.0
		buffer[o + 15] = 1.0
	_links.multimesh.buffer = buffer
	_links.multimesh.visible_instance_count = count


## Where the chain is at this distance (m) from the hero's middle: how far round ahead of the blade's point
## (radians) and how high (m).
func lead_at(away: float) -> Vector2:
	var before := _curve[0]
	for i in range(1, STEPS + 1):
		var after := _curve[i]
		var near := Vector2(before.x, before.z).length()
		var far := Vector2(after.x, after.z).length()
		if far >= away and far > near:
			before = before.lerp(after, clampf((away - near) / (far - near), 0.0, 1.0))
			break
		before = after
	return Vector2(wrapf(atan2(before.x, before.z) - atan2(point.x, point.z), -PI, PI), before.y)


## A place on the chain, share 0 (the hand) to 1 (the blade's ring), this node's space.
func along_chain(share: float) -> Vector3:
	var at := share * _lengths[STEPS]
	for i in range(1, STEPS + 1):
		if _lengths[i] >= at:
			return _curve[i - 1].lerp(_curve[i], (at - _lengths[i - 1]) / maxf(_lengths[i] - _lengths[i - 1], 0.0001))
	return ring
