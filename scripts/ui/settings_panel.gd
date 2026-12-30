class_name SettingsPanel
extends VBoxContainer
## Volume sliders, how finely the world is drawn, and gameplay toggles. Used in the pause screen and the camp's Settings tab;
## every change goes straight to Settings, which saves it.
## Dev mode (temporary): also the dev mode check box, a test tool.

const TEXT_COLOR := UiTheme.TEXT
const DIM_COLOR := UiTheme.TEXT_DIM


func _ready() -> void:
	add_theme_constant_override("separation", 12)
	_slider("Master volume", "master_volume")
	_slider("Music", "music_volume")
	_slider("Effects", "effects_volume")
	_choice("Graphics", "graphics", Picture.NAMES)
	_toggle("Damage numbers", "damage_numbers")
	_toggle("Screen shake", "screen_shake")
	_toggle("Hold right click to walk to the mouse (the weapon's special move is then on Q)", "mouse_walk")
	# Dev mode (temporary)
	_dev_mode_toggle()


func _slider(title: String, key: String) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 16)
	add_child(row)
	var label := UiKit.label(title, 18, TEXT_COLOR)
	label.custom_minimum_size.x = 170
	row.add_child(label)
	var slider := HSlider.new()
	slider.min_value = 0.0
	slider.max_value = 1.0
	slider.step = 0.05
	slider.value = Settings.get(key)
	slider.focus_mode = Control.FOCUS_NONE
	slider.custom_minimum_size = Vector2(260, 24)
	slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(slider)
	var value_label := UiKit.label(_percent(slider.value), 16, DIM_COLOR)
	value_label.custom_minimum_size.x = 56
	row.add_child(value_label)
	slider.value_changed.connect(func(value: float) -> void:
		value_label.text = _percent(value)
		Settings.set_value(key, value))
	# A click after dragging lets you hear the new effects volume.
	slider.drag_ended.connect(func(_changed: bool) -> void: Audio.play("ui_click"))


## A row of buttons, one for each choice; the setting is the chosen one's number.
func _choice(title: String, key: String, names: Array[String]) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 16)
	add_child(row)
	var label := UiKit.label(title, 18, TEXT_COLOR)
	label.custom_minimum_size.x = 170
	row.add_child(label)
	var buttons := ButtonGroup.new()
	for i in names.size():
		var box := CheckBox.new()
		box.text = names[i]
		box.button_group = buttons
		box.button_pressed = Settings.get(key) == i
		box.focus_mode = Control.FOCUS_NONE
		box.pressed.connect(func() -> void:
			Audio.play("ui_click")
			Settings.set_value(key, i))
		row.add_child(box)


func _toggle(title: String, key: String) -> void:
	add_child(_check_box(title, key))


## A check box that switches a setting on and off.
func _check_box(title: String, key: String) -> CheckBox:
	var box := CheckBox.new()
	box.text = title
	box.button_pressed = Settings.get(key)
	box.focus_mode = Control.FOCUS_NONE
	box.toggled.connect(func(enabled: bool) -> void:
		Audio.play("ui_click")
		Settings.set_value(key, enabled))
	return box


## Dev mode (temporary): the test tool's check box, set apart and tagged as one.
func _dev_mode_toggle() -> void:
	add_child(HSeparator.new())
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	add_child(row)
	var box := _check_box("Dev mode: every power, unlimited gold, cores and skill points", "dev_mode")
	box.add_theme_color_override("font_color", UiTheme.DANGER.lightened(0.3))
	row.add_child(box)
	var tag := UiKit.badge("Test tool", UiTheme.DANGER)
	tag.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(tag)
	var note := UiKit.wrapped("The camp switches to a dev save: a copy of your save with unlimited gold, cores and skill points, and gear of every kind in the stash. Runs have every power, on keys 1–9, 0, minus and equals; the tree still counts the four you put on your keys. K puts the next kind of weapon in the hero's hand, L the next family's, and he can't die. Turn it off and your real save comes back untouched. Switched during a run, it applies once the run is over. The sound is off in dev mode; M turns it on and off again.", 15, DIM_COLOR)
	add_child(note)


static func _percent(value: float) -> String:
	return "%d%%" % roundi(value * 100.0)
