class_name KitFrame
extends StyleBox
## A piece of the interface kit as a style: blackened iron modelled and lit in Blender
## (art/blender/ui_kit.py; the textures and their nine-patch margins are in ui/kit/), drawn as a
## nine-patch at half its texture size so it stays sharp on big screens. Under the frame, dark
## leather is tiled and darkens toward the frame; inside it, a soft glow and a thin line in a color
## mark a hovered, selected or rare one. A button's ends get a diamond stud each, drawn whole at
## any height.

const KIT := "res://ui/kit/"
## The fade the vignette and the glow are drawn with: white, opaque at its edges, clear inside
## FADE_EDGE px of them.
const FADE_SIZE := 64
const FADE_EDGE := 32.0

## The kit's piece drawn as the frame ("" for none): panel_frame, card_frame, slot_frame,
## bar_frame, banner, or a button's (button_<primary|secondary>_<state>).
var piece := "panel_frame"
## Dark leather tiled under the frame, tinted (it's rendered lighter than it's shown).
var backing := true
var backing_tint := Color(0.34, 0.32, 0.31)
## A solid color under everything; transparent for none.
var fill := Color(0.0, 0.0, 0.0, 0.0)
## How far (px) the inside darkens in from the frame, and how dark it gets at the frame (0 to 1).
var vignette_width := 56.0
var vignette := 0.7
## A soft light along the inside of the frame (hovered, selected, an item's rarity).
var glow := Color(0.0, 0.0, 0.0, 0.0)
var glow_width := 24.0
## A thin line just inside the frame in this color (an item's rarity, a power's color).
var line := Color(0.0, 0.0, 0.0, 0.0)
var line_width := 1.5
## Diamond studs on the frame's left and right ends (buttons).
var studs := false
## Tints the frame.
var frame_tint := Color.WHITE

static var _manifest: Dictionary
static var _textures: Dictionary[String, Texture2D] = {}
static var _fade: ImageTexture


## The kit's pieces are drawn at this share of their texture size.
static func draw_scale() -> float:
	return _scale()


## A piece's entry in the manifest (its size, margins and so on, in texture px).
static func piece_info(name: String) -> Dictionary:
	return _info(name)


## How wide (px on screen) the piece's frame is: content inside it starts at least this far in.
func border() -> float:
	return float(_info(piece).get("border", 0)) * _scale()


## How far (px on screen) the piece reaches outside the rect it frames (its corner pieces).
func outset() -> float:
	return float(_info(piece).get("outset", 0)) * _scale()


func _draw(to_canvas_item: RID, rect: Rect2) -> void:
	var server := RenderingServer
	var edge := border()
	var inside := rect.grow(-edge * 0.5)
	if fill.a > 0.0:
		server.canvas_item_add_rect(to_canvas_item, inside, fill)
	if backing:
		_tile(to_canvas_item, inside, _texture("backing"), backing_tint)
	if vignette > 0.0 and vignette_width > 0.0:
		_nine(to_canvas_item, _fade_texture(), inside, Vector4.ONE * FADE_EDGE, vignette_width / FADE_EDGE,
				Color(0.0, 0.0, 0.0, vignette))
	if piece != "":
		var info := _info(piece)
		var margins: Array = info.get("margins", [0, 0, 0, 0])
		_nine(to_canvas_item, _texture(piece), rect.grow(outset()),
				Vector4(margins[0], margins[1], margins[2], margins[3]), _scale(), frame_tint)
	var within := rect.grow(-edge)
	if glow.a > 0.0 and within.size.x > 0.0 and within.size.y > 0.0:
		_nine(to_canvas_item, _fade_texture(), within, Vector4.ONE * FADE_EDGE, glow_width / FADE_EDGE, glow)
	if line.a > 0.0 and within.size.x > 0.0 and within.size.y > 0.0:
		var lined := within.grow(-line_width * 0.5)
		var corners := PackedVector2Array([lined.position, Vector2(lined.end.x, lined.position.y), lined.end,
				Vector2(lined.position.x, lined.end.y), lined.position])
		server.canvas_item_add_polyline(to_canvas_item, corners, PackedColorArray([line]), line_width, true)
	if studs:
		var stud := _texture("stud")
		var size := stud.get_size() * _scale()
		for x: float in [rect.position.x, rect.end.x]:
			var at := Vector2(x, rect.get_center().y) - size * 0.5
			server.canvas_item_add_texture_rect(to_canvas_item, Rect2(at, size), stud.get_rid(), false, frame_tint)


func _get_draw_rect(rect: Rect2) -> Rect2:
	var reach := outset()
	if studs:
		reach = maxf(reach, _texture("stud").get_size().x * _scale() * 0.5)
	return rect.grow(reach)


## Draws texture as a nine-patch over dest: margins (left, top, right, bottom, in texture px) keep
## their size times scale (shrunk to fit a smaller dest), the rest stretches.
static func _nine(item: RID, texture: Texture2D, dest: Rect2, margins: Vector4, scale: float, modulate: Color) -> void:
	var size := texture.get_size()
	var left := margins.x * scale
	var top := margins.y * scale
	var right := margins.z * scale
	var bottom := margins.w * scale
	var fit_x := minf(1.0, dest.size.x / maxf(left + right, 0.001))
	var fit_y := minf(1.0, dest.size.y / maxf(top + bottom, 0.001))
	var xs := [dest.position.x, dest.position.x + left * fit_x, dest.end.x - right * fit_x, dest.end.x]
	var ys := [dest.position.y, dest.position.y + top * fit_y, dest.end.y - bottom * fit_y, dest.end.y]
	var us := [0.0, margins.x, size.x - margins.z, size.x]
	var vs := [0.0, margins.y, size.y - margins.w, size.y]
	for row in 3:
		for column in 3:
			var to := Rect2(xs[column], ys[row], xs[column + 1] - xs[column], ys[row + 1] - ys[row])
			var from := Rect2(us[column], vs[row], us[column + 1] - us[column], vs[row + 1] - vs[row])
			if to.size.x > 0.0 and to.size.y > 0.0 and from.size.x > 0.0 and from.size.y > 0.0:
				RenderingServer.canvas_item_add_texture_rect_region(item, to, texture.get_rid(), from, modulate)


## Tiles texture over rect at the kit's scale, cutting the tiles at its right and bottom edges.
static func _tile(item: RID, rect: Rect2, texture: Texture2D, modulate: Color) -> void:
	var scale := _scale()
	var tile := texture.get_size() * scale
	var y := rect.position.y
	while y < rect.end.y - 0.5:
		var height := minf(tile.y, rect.end.y - y)
		var x := rect.position.x
		while x < rect.end.x - 0.5:
			var width := minf(tile.x, rect.end.x - x)
			RenderingServer.canvas_item_add_texture_rect_region(item, Rect2(x, y, width, height), texture.get_rid(),
					Rect2(0.0, 0.0, width / scale, height / scale), modulate)
			x += tile.x
		y += tile.y


static func _scale() -> float:
	return float(_load_manifest().get("scale", 0.5))


static func _info(name: String) -> Dictionary:
	if name == "":
		return {}
	return _load_manifest().get("pieces", {}).get(name, {})


static func _load_manifest() -> Dictionary:
	if _manifest.is_empty():
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(KIT + "kit.json"))
		_manifest = parsed if parsed is Dictionary else {"scale": 0.5, "pieces": {}}
	return _manifest


static func _texture(name: String) -> Texture2D:
	if not _textures.has(name):
		_textures[name] = load(KIT + name + ".png")
	return _textures[name]


## White, opaque at the edges and clear FADE_EDGE px in, easing out: the vignette and the glow.
static func _fade_texture() -> ImageTexture:
	if _fade == null:
		var image := Image.create(FADE_SIZE, FADE_SIZE, false, Image.FORMAT_RGBA8)
		for y in FADE_SIZE:
			for x in FADE_SIZE:
				var distance := minf(minf(x + 0.5, FADE_SIZE - x - 0.5), minf(y + 0.5, FADE_SIZE - y - 0.5))
				var t := clampf(distance / FADE_EDGE, 0.0, 1.0)
				image.set_pixel(x, y, Color(1.0, 1.0, 1.0, (1.0 - t) * (1.0 - t)))
		_fade = ImageTexture.create_from_image(image)
	return _fade
