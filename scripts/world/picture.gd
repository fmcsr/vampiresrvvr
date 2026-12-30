class_name Picture
extends Node
## How finely the world is drawn, as the player chose it (Settings.graphics): what costs the graphics card most is
## what each level gives up. The camp and the run each hold one, given the surroundings (Environment) they're drawn in;
## the camp, seen from close by and with little in it, gives up less. The interface over them always stays sharp.

enum Level { FAST, BALANCED, FINE }

const NAMES: Array[String] = ["Fast", "Balanced", "Fine"]
## For each level: how smooth edges are, the most lines (px) the world is drawn with before it's enlarged to the
## screen, and whether corners darken and the air holds haze.
const LEVELS := {
	Level.FAST: {"edges": Viewport.MSAA_DISABLED, "lines": 900.0, "corners": false, "haze": false},
	Level.BALANCED: {"edges": Viewport.MSAA_2X, "lines": 1110.0, "corners": false, "haze": true},
	Level.FINE: {"edges": Viewport.MSAA_4X, "lines": 100000.0, "corners": true, "haze": true},
}
const LEAST_SCALE := 0.5

var _surroundings: Environment
var _finer := 0


## Draws a scene's world at the chosen level from now on, changing with the setting and the window.
static func over(scene: Node, world: WorldEnvironment, finer := false) -> void:
	var picture := Picture.new()
	picture.name = "Picture"
	world.environment = world.environment.duplicate() as Environment
	picture._surroundings = world.environment
	picture._finer = int(finer)
	scene.add_child(picture)


func _ready() -> void:
	Settings.changed.connect(_apply)
	get_viewport().size_changed.connect(_apply)
	_apply()


## How smooth edges are. Every view has to have them the same, and from the start: whatever is drawn is made ready for
## one kind of edges, all over again when that changes.
static func smooth(view: Viewport) -> void:
	view.msaa_3d = _level()["edges"]
	view.screen_space_aa = Viewport.SCREEN_SPACE_AA_FXAA if view.msaa_3d == Viewport.MSAA_DISABLED else Viewport.SCREEN_SPACE_AA_DISABLED


static func _level(finer := 0) -> Dictionary:
	return LEVELS[clampi(Settings.graphics + finer, 0, LEVELS.size() - 1)]


func _apply() -> void:
	var level := _level(_finer)
	var view := get_viewport()
	smooth(view)
	var scale := clampf(float(level["lines"]) / maxf(DisplayServer.window_get_size().y, 1.0), LEAST_SCALE, 1.0)
	view.scaling_3d_mode = Viewport.SCALING_3D_MODE_FSR if scale < 1.0 else Viewport.SCALING_3D_MODE_BILINEAR
	view.scaling_3d_scale = scale
	_surroundings.ssao_enabled = level["corners"]
	_surroundings.volumetric_fog_enabled = level["haze"]
