class_name UiTheme
extends RefCounted
## The game's look: a northern smith's work in iron stained dark red. Panels are dark red and a little see-through, in frames
## with two ribbons winding round each other along them (KitFrame), buttons are plates of dark glass in an edge of iron (KitPlate), titles are set in Texturina and text in Alegreya Sans.
## Builds the Theme that every screen uses (set on the root window) and hands out the fonts and styles the code-built
## screens ask for.
##
## Colors mean something: bone is for reading, ash for what matters less, ember for what's chosen or under the mouse,
## bright red for danger, gold for nothing but gold. The dark red of the iron and the glass means nothing: it's the ground.

const TITLE := Color(0.93, 0.885, 0.80)
const TEXT := Color(0.85, 0.81, 0.735)
const TEXT_DIM := Color(0.67, 0.63, 0.565)
const TEXT_MUTED := Color(0.53, 0.50, 0.455)
const EMBER := Color(0.95, 0.56, 0.25)
const EMBER_BRIGHT := Color(1.0, 0.77, 0.49)
const GOOD := Color(0.64, 0.79, 0.47)
const DANGER := Color(0.91, 0.37, 0.28)
const GOLD_COIN := Color(0.94, 0.75, 0.37)
const CORE := Color(0.47, 0.87, 0.73)
const XP := Color(0.63, 0.55, 0.88)
const ARMOR := Color(0.66, 0.76, 0.92)
const IRON := Color(0.46, 0.15, 0.13)

const TITLE_FONT := "res://ui/fonts/Texturina-Variable.ttf"
const BODY_FONT := "res://ui/fonts/AlegreyaSans-Regular.ttf"
const BOLD_FONT := "res://ui/fonts/AlegreyaSans-Medium.ttf"
const BODY_SIZE := 18
## Alegreya Sans looks small for its size, so body text is set this much larger than asked.
const BODY_SCALE := 1.1
## From this size on, titles use the finer letters Texturina has for large print.
const LARGE_TITLE := 30

## Button looks: secondary (a plate), primary (the same with a knot at each end, a screen's one main action), danger (red
## words on a plate), tab (a dimmer plate, with fire in its groove once it's chosen) and quiet (words alone, lit
## from below under the mouse: list rows).
enum Kind { SECONDARY, PRIMARY, DANGER, TAB, QUIET }

static var _theme: Theme
static var _fonts: Dictionary = {}


## A picture of the kit as an icon, at the size the kit is drawn at.
class KitIcon extends Texture2D:
	var _picture: Texture2D

	func _init(piece: String) -> void:
		_picture = KitFrame.texture(piece)

	func _get_width() -> int:
		return roundi(_picture.get_width() * KitFrame.draw_scale())

	func _get_height() -> int:
		return roundi(_picture.get_height() * KitFrame.draw_scale())

	func _has_alpha() -> bool:
		return true

	func _draw(item: RID, at: Vector2, modulate: Color, transpose: bool) -> void:
		_draw_rect(item, Rect2(at, get_size()), false, modulate, transpose)

	func _draw_rect(item: RID, rect: Rect2, _tiled: bool, modulate: Color, transpose: bool) -> void:
		_picture.draw_rect(item, rect, false, modulate, transpose)

	func _draw_rect_region(item: RID, rect: Rect2, region: Rect2, modulate: Color, transpose: bool, clip: bool) -> void:
		_picture.draw_rect_region(item, rect, Rect2(region.position / KitFrame.draw_scale(), region.size / KitFrame.draw_scale()), modulate, transpose, clip)


## Sets the theme on the root window and shapes text as English: the game's text is English, whatever the system speaks.
## A theme only passes down through Controls and Windows, so UI under a CanvasLayer or a 3D node also sets it on its own
## top Control (see use_on).
static func apply(tree: SceneTree) -> void:
	TranslationServer.set_locale("en")
	tree.root.theme = theme()


## Gives a top-level Control (under a CanvasLayer, for example) the game's theme.
static func use_on(control: Control) -> void:
	control.theme = theme()


static func theme() -> Theme:
	if _theme == null:
		_theme = _build()
	return _theme


## Texturina at the given weight (100 to 900); large: its finer letters, for print from LARGE_TITLE px on.
static func title_font(weight := 600, large := false) -> Font:
	var key := "title_%d_%s" % [weight, large]
	if not _fonts.has(key):
		var server := TextServerManager.get_primary_interface()
		var font := FontVariation.new()
		font.base_font = load(TITLE_FONT)
		font.variation_opentype = {server.name_to_tag("wght"): weight, server.name_to_tag("opsz"): 72 if large else 14}
		_fonts[key] = font
	return _fonts[key]


static func body_font() -> Font:
	return _font("body", BODY_FONT)


static func bold_font() -> Font:
	return _font("bold", BOLD_FONT)


## A panel: in the big frame with the ribbons, or in a card's. light: a soft light in this color
## along the inside of the frame (an item's rarity, a warning).
static func plate(light := Color.TRANSPARENT, big := true, padding := 16.0) -> KitFrame:
	var style := KitFrame.new()
	style.piece = "panel_frame" if big else "card_frame"
	if light.a > 0.0:
		style.glow = Color(light, 0.16)
		style.glow_width = 60.0
	style.set_content_margin_all(maxf(padding, style.border() + 8.0))
	return style


## Darker ground for a part of a sheet that belongs together; it needs no frame of its own.
static func shade(padding := 20.0) -> KitFrame:
	var style := KitFrame.new()
	style.piece = ""
	style.backing = false
	style.fill = Color(0.0, 0.0, 0.0, 0.34)
	style.vignette = 0.0
	style.set_content_margin_all(padding)
	return style


## A light's color as paint in the dark: fuller, and a yellow turned to ochre, or it would look green.
static func paint(light: Color) -> Color:
	var yellow := smoothstep(0.09, 0.125, light.h) * smoothstep(0.20, 0.16, light.h)
	return Color.from_hsv(light.h - 0.042 * yellow, minf(light.s * 1.12, 1.0), light.v)


## The small frame round a picture: padding px of dark between the two (none for a painting, which fills it). light: paint
## in that color behind what's in it, brighter when it's lit (chosen, active).
static func slot(light := Color.TRANSPARENT, lit := false, padding := 0.0) -> KitFrame:
	var style := KitFrame.new()
	style.piece = "slot_frame"
	style.backing_tint = Color(0.62, 0.55, 0.55, 1.0)
	style.vignette = 0.5
	style.vignette_width = 16.0
	if light.a > 0.0:
		style.wash = Color(paint(light).darkened(0.22 if lit else 0.48), 0.95 if lit else 0.85)
	if lit:
		style.glow = Color(light.lightened(0.15), 0.30)
		style.glow_width = 14.0
		style.frame_tint = Color(1.55, 1.42, 1.25)
	style.set_content_margin_all(style.border() - 0.5 + padding)
	return style


## Styles for every state of a button of the given kind. accent: the color of the light on a quiet button (EMBER when it's
## left out).
static func button_styles(kind: Kind, accent := EMBER) -> Dictionary:
	if kind == Kind.QUIET:
		var lit := _row_light(Color(accent, 0.20))
		var chosen := _row_light(Color(accent, 0.42))
		var bare := StyleBoxEmpty.new()
		for style: StyleBox in [lit, chosen, bare]:
			style.content_margin_left = 12.0
			style.content_margin_right = 12.0
			style.content_margin_top = 7.0
			style.content_margin_bottom = 7.0
		return {"normal": bare, "hover": lit, "pressed": chosen, "hover_pressed": chosen, "disabled": bare, "focus": StyleBoxEmpty.new()}
	var styles := {}
	for state: String in ["normal", "hover", "pressed", "disabled"]:
		var style := KitPlate.new()
		style.piece = "button_main" if kind == Kind.PRIMARY else "button"
		style.content_margin_left = 26.0
		style.content_margin_right = 26.0
		style.content_margin_top = 8.0
		style.content_margin_bottom = 8.0
		styles[state] = style
	(styles["hover"] as KitPlate).heat = 1.0
	(styles["hover"] as KitPlate).tint = Color(1.18, 1.14, 1.1)
	(styles["pressed"] as KitPlate).heat = 1.0
	(styles["pressed"] as KitPlate).tint = Color(0.8, 0.77, 0.75)
	(styles["disabled"] as KitPlate).tint = Color(0.62, 0.62, 0.66, 0.55)
	if kind == Kind.TAB:
		(styles["normal"] as KitPlate).tint = Color(0.72, 0.72, 0.72, 0.9)
		(styles["hover"] as KitPlate).heat = 0.0
		(styles["hover"] as KitPlate).tint = Color(1.35, 1.3, 1.3)
		(styles["pressed"] as KitPlate).tint = Color.WHITE
	return {"normal": styles["normal"], "hover": styles["hover"], "pressed": styles["pressed"],
			"hover_pressed": styles["pressed"], "disabled": styles["disabled"], "focus": StyleBoxEmpty.new()}


## Light in a color that lies along a row and fades out to its right.
static func _row_light(color: Color) -> StyleBoxTexture:
	var fade := Gradient.new()
	fade.set_color(0, color)
	fade.set_color(1, Color(color, 0.0))
	var picture := GradientTexture2D.new()
	picture.gradient = fade
	picture.width = 128
	picture.height = 4
	var style := StyleBoxTexture.new()
	style.texture = picture
	return style


## What fills a bar in the given color.
static func bar_fill(color: Color) -> StyleBoxTexture:
	var style := StyleBoxTexture.new()
	style.texture = KitFrame.texture("fill")
	style.modulate_color = color.lightened(0.12)
	return style


static func _font(key: String, path: String) -> Font:
	if not _fonts.has(key):
		_fonts[key] = load(path)
	return _fonts[key]


static func _build() -> Theme:
	var built := Theme.new()
	built.default_font = body_font()
	built.default_font_size = BODY_SIZE

	built.set_color("font_color", "Label", TEXT)
	built.set_color("font_outline_color", "Label", Color(0.0, 0.0, 0.0, 0.85))

	var button := button_styles(Kind.SECONDARY)
	for state: String in button:
		built.set_stylebox(state, "Button", button[state])
	built.set_font("font", "Button", title_font(560))
	built.set_font_size("font_size", "Button", 17)
	built.set_color("font_color", "Button", TEXT)
	built.set_color("font_hover_color", "Button", EMBER_BRIGHT)
	built.set_color("font_pressed_color", "Button", EMBER_BRIGHT)
	built.set_color("font_hover_pressed_color", "Button", EMBER_BRIGHT)
	built.set_color("font_focus_color", "Button", TEXT)
	built.set_color("font_disabled_color", "Button", Color(TEXT_MUTED, 0.75))
	built.set_constant("h_separation", "Button", 8)

	built.set_stylebox("panel", "PanelContainer", plate())
	built.set_stylebox("panel", "Panel", plate())
	built.set_stylebox("panel", "TooltipPanel", plate(Color.TRANSPARENT, false, 12.0))
	built.set_color("font_color", "TooltipLabel", TEXT)
	built.set_font("font", "TooltipLabel", body_font())
	built.set_font_size("font_size", "TooltipLabel", 17)

	# A rule is a thin iron rod.
	var line := StyleBoxTexture.new()
	line.texture = KitFrame.texture("line")
	line.content_margin_top = 3.0
	line.content_margin_bottom = 3.0
	line.modulate_color = Color(1.0, 1.0, 1.0, 0.9)
	built.set_stylebox("separator", "HSeparator", line)
	built.set_constant("separation", "HSeparator", 12)

	var track := StyleBoxFlat.new()
	track.bg_color = Color(0.02, 0.018, 0.018, 0.95)
	track.border_color = Color(IRON, 0.35)
	track.border_width_bottom = 1
	track.content_margin_top = 3.5
	track.content_margin_bottom = 3.5
	var filled := bar_fill(EMBER.darkened(0.15))
	filled.content_margin_top = 3.5
	filled.content_margin_bottom = 3.5
	built.set_stylebox("slider", "HSlider", track)
	built.set_stylebox("grabber_area", "HSlider", filled)
	built.set_stylebox("grabber_area_highlight", "HSlider", filled)
	var bead := KitIcon.new("bead")
	for icon: String in ["grabber", "grabber_highlight", "grabber_disabled"]:
		built.set_icon(icon, "HSlider", bead)

	built.set_icon("unchecked", "CheckBox", KitIcon.new("check_off"))
	built.set_icon("checked", "CheckBox", KitIcon.new("check_on"))
	built.set_font("font", "CheckBox", body_font())
	built.set_font_size("font_size", "CheckBox", BODY_SIZE)
	built.set_color("font_color", "CheckBox", TEXT)
	built.set_color("font_hover_color", "CheckBox", EMBER_BRIGHT)
	built.set_color("font_pressed_color", "CheckBox", TEXT)
	built.set_color("font_hover_pressed_color", "CheckBox", EMBER_BRIGHT)
	for state in ["normal", "hover", "pressed", "hover_pressed", "focus"]:
		built.set_stylebox(state, "CheckBox", StyleBoxEmpty.new())
	built.set_constant("h_separation", "CheckBox", 10)

	var grabber := StyleBoxFlat.new()
	grabber.bg_color = Color(IRON, 0.85)
	grabber.set_corner_radius_all(3)
	var grabber_lit := grabber.duplicate() as StyleBoxFlat
	grabber_lit.bg_color = EMBER
	var scroll := StyleBoxFlat.new()
	scroll.bg_color = Color(0.0, 0.0, 0.0, 0.4)
	scroll.set_corner_radius_all(3)
	scroll.content_margin_left = 4.0
	scroll.content_margin_right = 4.0
	built.set_stylebox("scroll", "VScrollBar", scroll)
	built.set_stylebox("grabber", "VScrollBar", grabber)
	built.set_stylebox("grabber_highlight", "VScrollBar", grabber_lit)
	built.set_stylebox("grabber_pressed", "VScrollBar", grabber_lit)
	return built
