class_name PictureSlot
extends Control
## A picture (a power, a boon, the potions; ui/powers/) in a small iron frame. It fills the frame, whose shadow
## falls on it, and a light in a color can glow in from its edges. Without a picture it's an empty slot.

const UNLEARNED := preload("res://shaders/ui/unlearned.gdshader")
## Under this size (px) the frame is the bars' thin one.
const THIN_UNDER := 42.0
## The picture starts this far (px) in, under the iron: far enough not to show in the frame's cut corners. And in a
## thin frame.
const UNDER_IRON := 3.4
const UNDER_THIN := 1.5

## What's shown over the picture but under the frame, cut off at its edge (a cooldown's sweep).
var cover: Control

var _picture: TextureRect
var _frame: KitFrame
var _rim: Panel


## side: how wide and high it is (px); texture: null for an empty slot.
func _init(texture: Texture2D, side: float) -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	custom_minimum_size = Vector2.ONE * side
	size = custom_minimum_size
	var under := UNDER_THIN if side < THIN_UNDER else UNDER_IRON
	_picture = TextureRect.new()
	_picture.texture = texture
	_picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	_picture.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
	UiKit.place(_picture, Vector4(0, 0, 1, 1), Vector4(under, under, -under, -under))
	add_child(_picture)
	cover = Control.new()
	cover.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cover.clip_contents = true
	UiKit.place(cover, Vector4(0, 0, 1, 1), Vector4(under, under, -under, -under))
	add_child(cover)
	_frame = UiTheme.slot()
	_frame.backing = texture == null
	if side < THIN_UNDER:
		_frame.piece = "bar_frame"
	_frame.vignette = 0.62
	_frame.vignette_width = side * 0.16
	_rim = Panel.new()
	_rim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_rim.add_theme_stylebox_override("panel", _frame)
	UiKit.place(_rim, Vector4(0, 0, 1, 1), Vector4.ZERO)
	add_child(_rim)


## Light in this color glows in from the edges (strength 0 to 1).
func light(color: Color, strength := 0.55) -> void:
	_frame.glow = Color(color, strength)
	_frame.glow_width = maxf(size.x * 0.26, 8.0)
	_rim.queue_redraw()


## In grey while what it shows can't be used yet.
func set_learned(learned: bool) -> void:
	if learned:
		_picture.material = null
	elif _picture.material == null:
		var grey := ShaderMaterial.new()
		grey.shader = UNLEARNED
		_picture.material = grey


## How bright the picture is (1 for as it is).
func shade(brightness: float) -> void:
	_picture.self_modulate = Color(brightness, brightness, brightness * 1.06 if brightness < 1.0 else brightness)
