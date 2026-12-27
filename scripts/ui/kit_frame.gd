class_name KitFrame
extends StyleBox
## A frame of the interface kit as a style: forged iron (art/blender/ui_kit.py; the pictures and how to cut them up are in
## ui/kit/). Its corners keep their size and its bars repeat between them. Under it lies a dark red ground that gets darker
## toward the frame; inside it, a soft light in a color marks what's rare, chosen or under the mouse.

const KIT := "res://ui/kit/"
## The fade the shadow and the light along the frame are drawn with: white, opaque at its edges, clear inside
## FADE_EDGE px of them.
const FADE_SIZE := 96
const FADE_EDGE := 48.0

## The kit's piece drawn as the frame ("" for none): panel_frame, card_frame, slot_frame or bar_frame.
var piece := "panel_frame"
## The ground under it, and what it's tinted with (its alpha lets the world show through).
var backing := true
var backing_tint := Color(1.0, 1.0, 1.0, 0.82)
## A plain color under everything; transparent for none.
var fill := Color(0.0, 0.0, 0.0, 0.0)
## Light on the ground in a color, for what lies on it to stand out from; transparent for none.
var wash := Color(0.0, 0.0, 0.0, 0.0)
## How far (px) the inside darkens in from the frame, and how dark it gets at the frame (0 to 1).
var vignette_width := 70.0
var vignette := 0.55
## A soft light along the inside of the frame, and how far it reaches (px).
var glow := Color(0.0, 0.0, 0.0, 0.0)
var glow_width := 26.0
## Tints the frame.
var frame_tint := Color.WHITE
## What a panel is called, written on a plate set into the top of its frame ("" for none).
var title := ""
const TITLE_SIZE := 27
const TITLE_HIGH := 46.0
## A panel at least this wide has a boss in the middle of its foot.
const BOSS_FROM := 420.0

static var _manifest: Dictionary
static var _textures: Dictionary[String, Texture2D] = {}
static var _fade: ImageTexture


## The kit's pictures are drawn at this share of their size.
static func draw_scale() -> float:
	return float(_load_manifest().get("scale", 0.5))


## A piece's entry in the manifest (its size, margins and so on, in px of its picture).
static func piece_info(name: String) -> Dictionary:
	return _load_manifest().get("pieces", {}).get(name, {}) if name != "" else {}


static func texture(name: String) -> Texture2D:
	if not _textures.has(name):
		_textures[name] = load(KIT + name + ".png")
	return _textures[name]


## How wide (px on screen) the frame is: content inside it starts at least this far in.
func border() -> float:
	return float(piece_info(piece).get("border", 0)) * draw_scale()


## How far (px on screen) the frame reaches outside the rect it goes round (its shadow, the ends of its bars).
func outset() -> float:
	return float(piece_info(piece).get("outset", 0)) * draw_scale()


func _draw(to_canvas_item: RID, rect: Rect2) -> void:
	var inside := rect.grow(-border() * 0.5)
	if fill.a > 0.0:
		RenderingServer.canvas_item_add_rect(to_canvas_item, inside, fill)
	if backing:
		_tile(to_canvas_item, inside, texture("canvas"), backing_tint)
	if wash.a > 0.0:
		RenderingServer.canvas_item_add_texture_rect(to_canvas_item, inside, texture("wash").get_rid(), false, wash)
	if vignette > 0.0:
		_edge(to_canvas_item, inside, vignette_width, Color(0.0, 0.0, 0.0, vignette))
	if glow.a > 0.0:
		_edge(to_canvas_item, rect.grow(-border()), glow_width, glow)
	if piece != "":
		_frame(to_canvas_item, rect.grow(outset()))
	if piece == "panel_frame":
		_crown(to_canvas_item, rect)


## The boss in the middle of a panel's foot, and the plate with its name at its top.
func _crown(item: RID, rect: Rect2) -> void:
	var bar := border() * 0.5
	if rect.size.x >= BOSS_FROM:
		var boss := texture("boss")
		var big := boss.get_size() * draw_scale()
		RenderingServer.canvas_item_add_texture_rect(item, Rect2(Vector2(rect.get_center().x, rect.end.y - bar) - big * 0.5, big), boss.get_rid(), false)
	if title == "":
		return
	var font := UiTheme.title_font(600)
	var wide := font.get_string_size(title, HORIZONTAL_ALIGNMENT_LEFT, -1, TITLE_SIZE).x
	var plate := KitPlate.new()
	plate.piece = "plaque"
	var place := Rect2(0.0, 0.0, maxf(wide + 120.0, 260.0), TITLE_HIGH)
	place.position = Vector2(rect.get_center().x, rect.position.y + bar) - place.size * 0.5
	plate.draw(item, place)
	var at := Vector2(place.get_center().x - wide * 0.5, place.get_center().y + (font.get_ascent(TITLE_SIZE) - font.get_descent(TITLE_SIZE)) * 0.5)
	font.draw_string(item, at + Vector2(0.0, 2.0), title, HORIZONTAL_ALIGNMENT_LEFT, -1, TITLE_SIZE, Color(0.0, 0.0, 0.0, 0.7))
	font.draw_string(item, at, title, HORIZONTAL_ALIGNMENT_LEFT, -1, TITLE_SIZE, UiTheme.TITLE)


func _get_draw_rect(rect: Rect2) -> Rect2:
	return rect.grow(maxf(outset(), TITLE_HIGH * 0.5 if title != "" else 0.0))


## The frame: its four corners, and its bars repeated as often as they fit between them.
func _frame(item: RID, dest: Rect2) -> void:
	var picture := texture(piece)
	var size := picture.get_size()
	var margin := float(piece_info(piece)["margins"][0])
	var corner := margin * draw_scale()
	# (In a rect too small for its corners they shrink.)
	var fit := minf(1.0, minf(dest.size.x, dest.size.y) / (corner * 2.0))
	corner *= fit
	for x in 2:
		for y in 2:
			var to := Vector2(dest.position.x if x == 0 else dest.end.x - corner, dest.position.y if y == 0 else dest.end.y - corner)
			var from := Vector2(0.0 if x == 0 else size.x - margin, 0.0 if y == 0 else size.y - margin)
			_piece_of(item, picture, Rect2(to, Vector2.ONE * corner), Rect2(from, Vector2.ONE * margin))
	var bar := size.x - 2.0 * margin
	for horizontal: bool in [true, false]:
		var from_start := (dest.position.x if horizontal else dest.position.y) + corner
		var long := (dest.size.x if horizontal else dest.size.y) - 2.0 * corner
		if long <= 0.0:
			continue
		var count := maxi(1, roundi(long / (bar * draw_scale())))
		var step := long / count
		# (A bar much shorter than the picture's shows only the middle of it: squeezed, its lines would blur.)
		var part := minf(long / draw_scale(), bar) if long < bar * draw_scale() * 0.8 else bar
		var from_part := margin + (bar - part) * 0.5
		for i in count:
			var at := from_start + i * step
			for far in 2:
				if horizontal:
					_piece_of(item, picture, Rect2(at, dest.position.y if far == 0 else dest.end.y - corner, step, corner),
							Rect2(from_part, 0.0 if far == 0 else size.y - margin, part, margin))
				else:
					_piece_of(item, picture, Rect2(dest.position.x if far == 0 else dest.end.x - corner, at, corner, step),
							Rect2(0.0 if far == 0 else size.x - margin, from_part, margin, part))


func _piece_of(item: RID, picture: Texture2D, to: Rect2, from: Rect2) -> void:
	RenderingServer.canvas_item_add_texture_rect_region(item, to, picture.get_rid(), from, frame_tint)


## A color along the inside of rect that fades out width px in.
static func _edge(item: RID, rect: Rect2, width: float, color: Color) -> void:
	if rect.size.x <= 0.0 or rect.size.y <= 0.0:
		return
	var reach := minf(width, minf(rect.size.x, rect.size.y) * 0.5)
	var picture := _fade_texture()
	var xs := [rect.position.x, rect.position.x + reach, rect.end.x - reach, rect.end.x]
	var ys := [rect.position.y, rect.position.y + reach, rect.end.y - reach, rect.end.y]
	var cuts := [0.0, FADE_EDGE, FADE_SIZE - FADE_EDGE, float(FADE_SIZE)]
	for row in 3:
		for column in 3:
			var to := Rect2(xs[column], ys[row], xs[column + 1] - xs[column], ys[row + 1] - ys[row])
			# (The picture has no middle: in a stretch between two corners its last px before it repeats.)
			var from := Rect2(cuts[column], cuts[row], cuts[column + 1] - cuts[column], cuts[row + 1] - cuts[row])
			if from.size.x <= 0.0:
				from = Rect2(FADE_EDGE - 0.5, from.position.y, 1.0, from.size.y)
			if from.size.y <= 0.0:
				from = Rect2(from.position.x, FADE_EDGE - 0.5, from.size.x, 1.0)
			if to.size.x > 0.0 and to.size.y > 0.0 and not (row == 1 and column == 1):
				RenderingServer.canvas_item_add_texture_rect_region(item, to, picture.get_rid(), from, color)


## Tiles a picture over rect at the kit's scale, cutting the tiles at its right and bottom edges.
static func _tile(item: RID, rect: Rect2, picture: Texture2D, tint: Color) -> void:
	var scale := draw_scale()
	var tile := picture.get_size() * scale
	var y := rect.position.y
	while y < rect.end.y - 0.5:
		var height := minf(tile.y, rect.end.y - y)
		var x := rect.position.x
		while x < rect.end.x - 0.5:
			var width := minf(tile.x, rect.end.x - x)
			RenderingServer.canvas_item_add_texture_rect_region(item, Rect2(x, y, width, height), picture.get_rid(),
					Rect2(0.0, 0.0, width / scale, height / scale), tint)
			x += tile.x
		y += tile.y


static func _load_manifest() -> Dictionary:
	if _manifest.is_empty():
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(KIT + "kit.json"))
		_manifest = parsed if parsed is Dictionary else {"scale": 0.5, "pieces": {}}
	return _manifest


## White, opaque at the edges and clear FADE_EDGE px in, easing out; the sides melt into each other in the corners.
static func _fade_texture() -> ImageTexture:
	if _fade == null:
		var image := Image.create(FADE_SIZE, FADE_SIZE, false, Image.FORMAT_RGBA8)
		for y in FADE_SIZE:
			for x in FADE_SIZE:
				var clear := 1.0
				for distance: float in [minf(x + 0.5, FADE_SIZE - x - 0.5), minf(y + 0.5, FADE_SIZE - y - 0.5)]:
					var t := 1.0 - clampf(distance / FADE_EDGE, 0.0, 1.0)
					clear *= 1.0 - t * t
				image.set_pixel(x, y, Color(1.0, 1.0, 1.0, 1.0 - clear))
		_fade = ImageTexture.create_from_image(image)
	return _fade
