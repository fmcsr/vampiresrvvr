class_name ChainBlade
extends Node3D
## A blade on a chain, run out of the hero's hand in place of the weapon he holds there: links strung along a
## curve from his hand to the blade's ring, laid anew every frame once his pose is set. Where the blade flies is
## for those who swing it to say (_swing(): DaggerChain for the daggers' Chain Storm).
## It hangs on the hero's model, so it turns and walks with it, in metres: ahead is +Z and the hero's left +X.
## cut() ends it at once.

## The hero's pose has been set and the chain laid for this frame.
signal moved
## It's cut short, and the chain is about to go.
signal broken

## How far apart the links lie and how big they are, and how many there can be (m).
const PITCH := 0.108
const LINK_SIZE := 0.132
const MAX_LINKS := 96
## Steps the chain's curve is measured in, and how deep it sags (m).
const STEPS := 18
const SAG := 0.09

## Out to the blade's point from the hero's middle (m).
var reach := 4.4
## The weapon is a chain now.
var is_out := false
## The blade's point, its ring, and the hand, in this node's space.
var point := Vector3.ZERO
var ring := Vector3.ZERO
var hand := Vector3.ZERO

var _animator: CharacterAnimator
var _skeleton: Skeleton3D
var _bone := -1
var _weapon: MeshInstance3D
var _blade := MeshInstance3D.new()
var _links := MultiMeshInstance3D.new()
var _iron := ShaderMaterial.new()
var _curve := PackedVector3Array()
var _lengths := PackedFloat32Array()


## Hangs it on the hero's model (body), in place of the weapon he holds with that hand's bone.
func _hang(body: Node3D, animator: CharacterAnimator, weapon: MeshInstance3D, bone: String) -> void:
	_animator = animator
	_weapon = weapon
	_skeleton = body.find_children("*", "Skeleton3D", true, false)[0]
	_bone = _skeleton.find_bone(bone)
	scale = Vector3.ONE / HeroLook.SCALE
	body.add_child(self)


## The weapon is back at once.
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
	add_child(_blade)
	_blade.layers = ModelTools.CHARACTER_LAYERS
	var many := MultiMesh.new()
	many.transform_format = MultiMesh.TRANSFORM_3D
	many.use_colors = true
	many.mesh = FxShapes.shape(&"link")
	many.instance_count = MAX_LINKS
	_links.multimesh = many
	_links.layers = ModelTools.CHARACTER_LAYERS
	_iron.shader = PowerFx.FORGED
	_iron.set_shader_parameter("noise", PowerFx.noise_texture())
	_links.material_override = _iron
	_links.custom_aabb = AABB(Vector3(-1.0, 0.0, -1.0) * (reach * 1.2) + Vector3.DOWN, Vector3(2.0, 0.0, 2.0) * (reach * 1.2) + Vector3.UP * (reach + 3.0))
	add_child(_links)
	_show_chain(false)
	_skeleton.skeleton_updated.connect(_follow)


func _exit_tree() -> void:
	_show_chain(false)


## How the links glow: in color, hot where it's hottest, and all of them white-hot when they have just run out
## (flash 1, cooling to 0).
func set_glow(color: Color, hot: Color, flash: float) -> void:
	_iron.set_shader_parameter("glow_color", color)
	_iron.set_shader_parameter("hot_color", hot)
	_iron.set_shader_parameter("flash", flash)


func _show_chain(shown: bool) -> void:
	is_out = shown
	_blade.visible = shown
	_links.visible = shown
	if is_instance_valid(_weapon):
		_weapon.visible = not shown


## The hero's pose has just been set: the chain goes where its hand and the move have it.
func _follow() -> void:
	# (The pose is set once more as the run's scene is taken down.)
	if is_queued_for_deletion() or not is_inside_tree() or not _swing(transform.affine_inverse() * _local(_skeleton) * _skeleton.get_bone_global_pose(_bone) * _weapon.transform):
		return
	if is_out:
		# (A bow burning away or gear put on meanwhile would give the weapon back.)
		_weapon.visible = false
	moved.emit()


## Subclasses: shows the chain or the weapon and lays the chain (_lay()) for this frame, held where grip is (the
## weapon's place, this node's space); false if the move that swings it isn't under way.
func _swing(_grip: Transform3D) -> bool:
	return false


## Where a node under the hero's model is in the model's space.
func _local(node: Node3D) -> Transform3D:
	var place := node.transform
	var above := node.get_parent() as Node3D
	while above and above != get_parent():
		place = above.transform * place
		above = above.get_parent() as Node3D
	return place


## Lays the chain from hand, which points it along ahead, to the ring of a blade so long (m) that flies along
## across with its tip at point. grown: how far it's out (it sags the more).
func _lay(ahead: Vector3, across: Vector3, blade_length: float, grown: float) -> void:
	ring = point - across * blade_length
	# Out of the hand the way it points, into the blade's ring the way the blade flies.
	var bend := hand.distance_to(ring) * 0.32
	var one := hand + ahead * bend
	var other := ring - across * bend
	var total := 0.0
	for i in STEPS + 1:
		var t := float(i) / STEPS
		var p := hand.bezier_interpolate(one, other, ring, t)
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


## A place on the chain, share 0 (the hand) to 1 (the blade's ring), this node's space.
func along_chain(share: float) -> Vector3:
	var at := share * _lengths[STEPS]
	for i in range(1, STEPS + 1):
		if _lengths[i] >= at:
			return _curve[i - 1].lerp(_curve[i], (at - _lengths[i - 1]) / maxf(_lengths[i] - _lengths[i - 1], 0.0001))
	return ring
