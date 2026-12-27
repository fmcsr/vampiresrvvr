class_name Pointer
extends Node
## The mouse, in bare iron: a spearhead in the camp and over every screen; in a fight, four slim blades that point
## at what will be struck, which close in and glow over an enemy. It's the system's own cursor with our pictures on it, so it
## never lags behind the hand. The camp and the run each hold one; the run's is given the hero (player).

## How near the mouse an enemy counts as under it (m).
const REACH := 0.9
## The window's height (px) that the pictures are drawn for.
const SCREEN := 900.0

## Whose fight it is; null in the camp.
var player: Player

static var _shown := ""
static var _shown_scale := 0.0
## The pictures already made for this size: {piece: Texture2D}. In a fight they change many times a second.
static var _pictures := {}


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_process(0.0)


func _process(_delta: float) -> void:
	_show(look())


## Which picture it should be now: a piece of the kit.
func look() -> String:
	if player == null or get_tree().paused or player.health <= 0.0:
		return "pointer"
	return "aim_hot" if not Game.enemies_in_radius(player.aim_point, REACH).is_empty() else "aim"


## Gives the system its own cursor back (when the game closes: the pictures have to be gone before the renderer is).
static func let_go() -> void:
	if not _pictures.is_empty():
		Input.set_custom_mouse_cursor(null)
		_pictures.clear()
		_shown = ""


## Puts a picture on the system's cursor, as large as the interface is on this screen.
static func _show(piece: String) -> void:
	if DisplayServer.get_name() == "headless":
		return
	# (macOS takes the picture's px for its own, larger ones on a sharp screen; others take them as they are.)
	var sharp := DisplayServer.screen_get_scale() if OS.get_name() == "macOS" else 1.0
	var scale := snappedf(clampf(DisplayServer.window_get_size().y / SCREEN / sharp, 0.8, 3.0), 0.1)
	if piece == _shown and scale == _shown_scale:
		return
	if scale != _shown_scale:
		_pictures.clear()
	_shown = piece
	_shown_scale = scale
	var small := scale * KitFrame.draw_scale()
	if not _pictures.has(piece):
		var image := KitFrame.texture(piece).get_image()
		image.resize(roundi(image.get_width() * small), roundi(image.get_height() * small), Image.INTERPOLATE_LANCZOS)
		_pictures[piece] = ImageTexture.create_from_image(image)
	var spot: Array = KitFrame.piece_info(piece)["spot"]
	Input.set_custom_mouse_cursor(_pictures[piece], Input.CURSOR_ARROW, Vector2(spot[0], spot[1]) * small)
