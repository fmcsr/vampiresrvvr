class_name DaggerChain
extends ChainBlade
## One of the hero's two daggers in Chain Storm: it runs out of his hand on a chain, red-hot, goes round him to his
## left half a turn from the other one, lashes out once more low over the ground and snaps back into his hand. It
## flies the way the clip was made for it (StrikeMoves.SPECIALS, written with it by art/blender/hero_moves.py). It's
## gone, and the dagger back in his hand, once the clip is.

const CLIP := &"Chain_Storm"
const EMBERS := preload("res://shaders/fx/ember_blade.gdshader")
## Rows of the blades' ways in a second.
const ROWS := 60.0
## How long (s) the chain takes to run out.
const RUN_OUT := 0.1
## How much bigger the dagger is out there: it's farther from him than he can be seen to hold it.
const SIZE := 1.35
## How far it lags behind the way its chain points, by its speed (s), and at most.
const LAG := 0.007
const MOST_LAG := 0.42

## How long (s) the chain has been out for in the clip, for those who draw it.
var time := 0.0
## How far round the blade has gone (radians, growing; 0 is ahead and + the hero's left).
var turned := 0.0
## It's in its last lash; it's coming back in from it.
var is_lash := false
var is_reeling := false

var _way: PackedVector3Array
var _moments: Dictionary
var _started := false
## The dagger glows like this while nothing else is over it.
var _embers := ShaderMaterial.new()


## The dagger in the hero's (body's) left or right hand on a chain, out to reach (m).
static func hold(body: Node3D, animator: CharacterAnimator, left: bool, reach: float) -> DaggerChain:
	var chain := DaggerChain.new()
	chain.reach = reach
	chain._moments = StrikeMoves.SPECIALS[CLIP]
	chain._way = chain._moments["blades"][1 if left else 0]
	chain._hang(body, animator, HeroLook.weapons(body)[1 if left else 0], "hand_l" if left else "hand_r")
	return chain


func _ready() -> void:
	_blade.mesh = _weapon.mesh
	_embers.shader = EMBERS
	_embers.set_shader_parameter("noise", PowerFx.noise_texture())
	_embers.set_shader_parameter("heat", 1.0)
	_embers.set_shader_parameter("reach", 0.5)
	super()


## The way along the ground to where the blade is so far round (this node's space).
static func way(angle: float) -> Vector3:
	return Vector3(sin(angle), 0.0, cos(angle))


## Where the blade's tip is at a time of the clip (this node's space).
func place_at(seconds: float) -> Vector3:
	var at := clampf(seconds * ROWS, 0.0, _way.size() - 1.001)
	var i := int(at)
	var last := _way.size() - 1
	var place := _way[i].cubic_interpolate(_way[i + 1], _way[maxi(i - 1, 0)], _way[mini(i + 2, last)], at - i)
	var share := reach / float(_moments["reach"])
	return Vector3(place.x * share, place.y, place.z * share)


## Where the chain is at this distance (m) from the hero's middle: how far round ahead of the blade's point
## (radians) and how much higher (m).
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
	return Vector2(wrapf(atan2(before.x, before.z) - atan2(point.x, point.z), -PI, PI), before.y - point.y)


func _swing(grip: Transform3D) -> bool:
	time = _animator.time_in(CLIP)
	var reel: float = _moments["reel"]
	var grown := smoothstep(0.0, 1.0, (time - float(_moments["out"])) / RUN_OUT) * (1.0 - smoothstep(0.0, 1.0, (time - reel) / (float(_moments["back"]) - reel)))
	is_lash = time >= float(_moments["lash"]) and time < reel
	is_reeling = time >= reel
	if (grown > 0.0) != is_out:
		_show_chain(grown > 0.0)
	if not is_out:
		return time >= 0.0
	_blade.material_overlay = _weapon.material_overlay if _weapon.material_overlay else _embers
	var ahead := grip.basis.y.normalized()
	hand = grip.origin
	var length := _weapon.mesh.get_aabb()
	var big := HeroLook.SCALE * lerpf(1.0, SIZE, grown)
	point = (hand + ahead * length.end.y * HeroLook.SCALE).lerp(place_at(time), grown)
	var angle := atan2(point.x, point.z)
	turned = turned + wrapf(angle - turned, -0.3, TAU - 0.3) if _started else angle
	_started = true
	var speed := (place_at(time) - place_at(time - 1.0 / ROWS)) * ROWS
	var across := ((point - hand).normalized() - (speed * LAG).limit_length(MOST_LAG) * grown).normalized()
	var side := across.cross(Vector3.UP if absf(across.y) < 0.95 else Vector3.BACK).normalized()
	_blade.transform = Transform3D(Basis(side, across, side.cross(across)).scaled_local(Vector3.ONE * big), point - across * length.end.y * big)
	_lay(ahead, across, length.size.y * big, grown)
	return true
