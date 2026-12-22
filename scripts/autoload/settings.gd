extends Node
## Player preferences: volumes, damage numbers and screen shake. Saved to user://settings.cfg,
## except when the game runs with --no-save (tests), just like the profile.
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
## Dev mode (temporary): a test tool. The camp and runs use a dev save (a copy of the real one
## with unlimited gold, cores and skill points; see Profile), and runs start with every power at
## max rank and Enhanced on the number keys instead of the loadout.
var dev_mode := false
## Dev mode (temporary): no sound at all while dev mode is on (M turns it back on and off); the
## sounds will be replaced anyway, so testing starts silent.
var dev_muted := true

var _persist := true


func _ready() -> void:
	_persist = not "--no-save" in OS.get_cmdline_user_args()
	if not _persist:
		return
	var config := ConfigFile.new()
	if config.load(PATH) != OK:
		return
	for key: String in SECTIONS:
		set(key, config.get_value(SECTIONS[key], key, get(key)))


## Changes a preference by name (e.g. "music_volume") and saves it.
func set_value(key: String, value: Variant) -> void:
	if not SECTIONS.has(key) or get(key) == value:
		return
	set(key, value)
	changed.emit()
	if _persist:
		var config := ConfigFile.new()
		for name: String in SECTIONS:
			config.set_value(SECTIONS[name], name, get(name))
		config.save(PATH)
