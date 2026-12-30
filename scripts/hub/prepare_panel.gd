class_name PreparePanel
extends HubPanel
## Camp home: everything you take into the next run on one screen. The hero stands in the camp in the middle (drag to
## turn him) with his gear named on the left, its bonuses on the right, and what he fights with at his feet, laid out
## as on the HUD's bar: Shadow Dash, the powers on keys 1–4 and the weapon's special move in their middle. Gear and
## powers open their tabs when clicked.

const GEAR_ICON := 52.0
const POWER_SIZE := 78.0
const SPECIAL_SIZE := 96.0
## A power's button: its name stands under its picture.
const POWER_WIDTH := 132.0
const LIST_WIDTH := 290.0

var _gear_box: VBoxContainer
var _warning: Label
var _bonus_box: VBoxContainer
var _power_row: HBoxContainer


func _init() -> void:
	super(true)


func _ready() -> void:
	var layers := Control.new()
	layers.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(layers)
	var turning := TurnArea.new(CampView.YAW)
	turning.tooltip_text = "Drag to turn"
	turning.turned.connect(func(yaw: float) -> void: camp.turn(yaw))
	UiKit.place(turning, Vector4(0.5, 0, 0.5, 1), Vector4(-300, 0, 80, -170))
	layers.add_child(turning)

	var gear := VBoxContainer.new()
	gear.mouse_filter = Control.MOUSE_FILTER_IGNORE
	gear.add_theme_constant_override("separation", 4)
	UiKit.place(gear, Vector4(0, 0, 0, 1), Vector4(0, 0, LIST_WIDTH, 0))
	layers.add_child(gear)
	gear.add_child(heading("You take in"))
	_gear_box = VBoxContainer.new()
	_gear_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_gear_box.add_theme_constant_override("separation", 2)
	gear.add_child(_gear_box)
	_warning = UiKit.wrapped("", 17, UiTheme.TEXT_DIM, true)
	gear.add_child(_warning)

	var bonuses := VBoxContainer.new()
	bonuses.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bonuses.add_theme_constant_override("separation", 8)
	UiKit.place(bonuses, Vector4(1, 0, 1, 1), Vector4(-LIST_WIDTH + 30.0, 0, 0, 0))
	layers.add_child(bonuses)
	bonuses.add_child(heading("Bonuses"))
	_bonus_box = VBoxContainer.new()
	_bonus_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_bonus_box.add_theme_constant_override("separation", 3)
	bonuses.add_child(_bonus_box)

	_power_row = HBoxContainer.new()
	_power_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_power_row.alignment = BoxContainer.ALIGNMENT_CENTER
	_power_row.add_theme_constant_override("separation", 2)
	UiKit.place(_power_row, Vector4(0.5, 1, 0.5, 1), Vector4(-520, -166, 300, 0))
	layers.add_child(_power_row)


func refresh() -> void:
	UiKit.clear(_gear_box)
	for slot in Item.SLOTS:
		_gear_box.add_child(_gear_slot(slot))
	if Profile.equipped.is_empty():
		_warning.text = "You're going in without gear. The basic kit is free."
	elif Profile.equipped.values().all(func(item: Item) -> bool: return item.free):
		_warning.text = "Nothing of value is at risk: you wear the free kit."
	else:
		_warning.text = "Die or let the gate close on you, and what you wear is gone."
	UiKit.clear(_power_row)
	_power_row.add_child(_power(SkillLibrary.DASH_SKILL, Player.DASH_ACTION))
	var half := Profile.loadout.size() / 2
	for i in Profile.loadout.size():
		if i == half:
			_power_row.add_child(_special())
		_power_row.add_child(_power(Profile.loadout[i], Player.ABILITY_ACTIONS[i]))
	UiKit.clear(_bonus_box)
	var totals := Profile.bonuses()
	if totals.is_empty():
		_bonus_box.add_child(UiKit.wrapped("None yet. Gear and the core tree add them.", 17, DIM_COLOR))
	for stat in Stats.DEFS:
		if totals.has(stat):
			_bonus_box.add_child(UiKit.stat_line(stat, totals[stat], UiTheme.TEXT, 18))


## A worn item (or the empty slot) as a button that opens the Gear tab.
func _gear_slot(slot: String) -> Button:
	var item: Item = Profile.equipped.get(slot)
	var button := UiKit.button("", UiTheme.Kind.QUIET)
	button.custom_minimum_size = Vector2(LIST_WIDTH, GEAR_ICON + 12.0)
	button.pressed.connect(func() -> void: navigate_requested.emit(1, slot))
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", 12)
	UiKit.place(row, Vector4(0, 0, 1, 1), Vector4(4, 0, -4, 0))
	button.add_child(row)
	var frame: PanelContainer
	if item:
		frame = UiKit.item_slot(item, GEAR_ICON)
	else:
		frame = UiKit.empty_slot(slot, GEAR_ICON)
	frame.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(frame)
	var text := VBoxContainer.new()
	text.mouse_filter = Control.MOUSE_FILTER_IGNORE
	text.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	text.add_theme_constant_override("separation", -2)
	row.add_child(text)
	if item:
		text.add_child(UiKit.title(item.title, 18, item.color(), true))
		text.add_child(UiKit.label("Free kit" if item.free else "At risk", 15, UiTheme.TEXT_MUTED if item.free else UiTheme.DANGER, true))
	else:
		text.add_child(UiKit.title("No %s" % Item.SLOT_NAMES[slot].to_lower(), 18, UiTheme.TEXT_DIM, true))
		text.add_child(UiKit.label("Take the free %s" % ItemGenerator.BASIC_TITLES[slot].to_lower(), 15, UiTheme.EMBER_BRIGHT, true))
	return button


## A power and the key it's on: its picture (grey until it's open) over its key and its name; it opens in the
## Skills tab. An empty id is a key with nothing on it.
func _power(skill_id: String, action: String) -> Button:
	var learned := skill_id != "" and Profile.is_open(skill_id)
	var name := SkillLibrary.title(skill_id) if skill_id != "" else "Empty"
	if learned and SkillLibrary.is_dash(skill_id):
		name = SkillLibrary.DASHES[SkillTree.dash_bough(Profile.loadout)][0]
	var button := _pictured(SkillLibrary.picture(skill_id) if skill_id != "" else null, POWER_SIZE, learned, UiKit.key_name(action), name)
	button.tooltip_text = "" if learned or skill_id == "" else "Not open yet"
	button.pressed.connect(func() -> void: navigate_requested.emit(3, skill_id))
	return button


## The special move the weapon worn brings; it opens the weapon in the Gear tab.
func _special() -> Button:
	var weapon := HeroLook.family_worn()
	var button := _pictured(SpecialLibrary.picture(weapon), SPECIAL_SIZE, true, UiKit.key_name(Player.SPECIAL_ACTION), SpecialLibrary.title(weapon))
	button.tooltip_text = "Comes with the weapon you hold"
	button.pressed.connect(func() -> void: navigate_requested.emit(1, "weapon"))
	return button


## A button of a picture with a key and a name under it.
static func _pictured(picture: Texture2D, size: float, learned: bool, key: String, name: String) -> Button:
	var button := UiKit.button("", UiTheme.Kind.QUIET)
	button.custom_minimum_size = Vector2(POWER_WIDTH, SPECIAL_SIZE + 60.0)
	button.size_flags_vertical = Control.SIZE_SHRINK_END
	var column := VBoxContainer.new()
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.alignment = BoxContainer.ALIGNMENT_END
	column.add_theme_constant_override("separation", 1)
	UiKit.place(column, Vector4(0, 0, 1, 1), Vector4(0, 0, 0, -6))
	button.add_child(column)
	var slot := UiKit.picture_slot(picture, size, Color.TRANSPARENT, learned)
	slot.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	column.add_child(slot)
	for line: Array in [[UiKit.label(key, 15, UiTheme.TEXT_DIM, true)], [UiKit.title(name, 16, UiTheme.TITLE if learned else UiTheme.TEXT_MUTED, true)]]:
		var label: Label = line[0]
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		column.add_child(label)
	return button
