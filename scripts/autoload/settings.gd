extends Node
## Player preferences: volumes, damage numbers, screen shake, what the right mouse button does and how finely the
## world is drawn. Saved to
## user://settings.cfg, except when the game runs with --no-save (tests), just like the profile.
## Dev mode (temporary): also the dev_mode test tool.

signal changed

const PATH := "user://settings.cfg"
## Preference name: section in the settings file.
const SECTIONS := {
	"master_volume": "audio",
	"music_volume": "audio",
	"effects_volume": "audio",
	"damage_numbers": "gameplay",
	"screen_shake": "gameplay",
	"mouse_walk": "gameplay",
	"graphics": "video",
	# Dev mode (temporary)
	"dev_mode": "dev",
	"dev_muted": "dev",
}

## Volumes are linear, 0..1.
var master_volume := 1.0
var music_volume := 0.7
var effects_volume := 0.9
var damage_numbers := true
var screen_shake := true
## The right mouse button, held, walks the hero to the mouse (WASD keeps working); the weapon's special move,
## which is on it otherwise, is then on its key only.
var mouse_walk := false
## How finely the world is drawn: a Picture.Level.
var graphics := 1
## Dev mode (temporary): a test tool. The camp and runs use a dev save (a copy of the real one
## with unlimited gold, cores and skill points; see Profile), and runs start with every power on
## the number keys instead of the loadout.
var dev_mode := false
## Dev mode (temporary): no sound at all while dev mode is on (M turns it back on and off); the
## sounds will be replaced anyway, so testing starts silent.
var dev_muted := true

var _persist := true


func _ready() -> void:
	_persist = not "--no-save" in OS.get_cmdline_user_args()
	var config := ConfigFile.new()
	if _persist and config.load(PATH) == OK:
		for key: String in SECTIONS:
			set(key, config.get_value(SECTIONS[key], key, get(key)))
	Picture.smooth(get_tree().root)
	_give_right_click()


## Changes a preference by name (e.g. "music_volume") and saves it.
func set_value(key: String, value: Variant) -> void:
	if not SECTIONS.has(key) or get(key) == value:
		return
	set(key, value)
	if key == "mouse_walk":
		_give_right_click()
	changed.emit()
	if _persist:
		var config := ConfigFile.new()
		for name: String in SECTIONS:
			config.set_value(SECTIONS[name], name, get(name))
		config.save(PATH)


## Puts the right mouse button on what it does now (mouse_walk) and takes it off the other.
func _give_right_click() -> void:
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_RIGHT
	# (Any mouse, as the project's own actions have it.)
	click.device = -1
	InputMap.action_erase_event(Player.SPECIAL_ACTION, click)
	InputMap.action_erase_event(Player.WALK_ACTION, click)
	InputMap.action_add_event(Player.WALK_ACTION if mouse_walk else Player.SPECIAL_ACTION, click)
