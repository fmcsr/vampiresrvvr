class_name GameOverScreen
extends CanvasLayer
## End-of-run screen: escape or failure, a run summary, and what became of the loot and equipment.
## "Return to Camp" (Enter or the button) goes back to the camp.

signal continue_requested

## Short delay so keys still held down at death don't skip the screen right away.
const INPUT_LOCK_TIME := 0.6
## Items beyond this many are not listed one by one.
const MAX_LISTED_ITEMS := 8
const LOST_COLOR := Color(0.70, 0.50, 0.46)

var _dim: ColorRect
var _panel: PanelContainer
var _title: Label
var _summary: Label
var _details: VBoxContainer
var _lock_time := 0.0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	layer = 20
	_build()
	hide()


func _process(delta: float) -> void:
	_lock_time = maxf(_lock_time - delta, 0.0)


## summary: the summary returned by Profile.apply_run_result.
func open(summary: Dictionary, run_time: float, level: int, kills: int) -> void:
	var success: bool = summary.get("success", false)
	_title.text = summary.get("reason", "")
	_title.add_theme_color_override("font_color", UiTheme.TITLE if success else UiTheme.DANGER)
	_panel.add_theme_stylebox_override("panel", UiTheme.plate(UiTheme.EMBER if success else UiTheme.DANGER, true, 40.0))
	_dim.color = Color(0.02, 0.013, 0.006, 0.86) if success else Color(0.05, 0.004, 0.004, 0.86)
	_summary.text = "%s in, level %d, %s" % [UiKit.format_time(run_time), level, UiKit.count_text(kills, "kill", "kills")]
	UiKit.clear(_details)
	var gold: int = summary.get("gold", 0)
	var run_cores: int = summary.get("run_cores", 0)
	var secured_cores: int = summary.get("secured_cores", 0)
	var items: Array = summary.get("items", [])
	var lost_equipment: Array = summary.get("lost_equipment", [])
	var xp: int = summary.get("xp", 0)
	if success:
		_line("%d gold added to your vault" % gold if gold > 0 else "No gold collected", UiTheme.GOLD_COIN if gold > 0 else UiTheme.TEXT_MUTED)
		var levels: int = summary.get("levels_gained", 0)
		_line("%d XP%s" % [xp, (": you're level %d now" % summary.get("char_level", 1)) if levels > 0 else ""], UiTheme.XP)
		if run_cores + secured_cores > 0:
			_line("%s for the core tree" % UiKit.count_text(run_cores + secured_cores, "core", "cores"), UiTheme.CORE)
		if items.is_empty():
			_line("No items found", UiTheme.TEXT_MUTED)
		else:
			_line("In your stash now:", UiTheme.TEXT)
			_item_lines(items)
	else:
		if summary.get("saved", false):
			_line("Half of it finds its way to the camp: %d gold and %d XP" % [gold, xp], UiTheme.GOLD_COIN)
		else:
			_line("%d gold lost" % gold if gold > 0 else "No gold collected", LOST_COLOR)
			if xp > 0:
				_line("%d XP lost" % xp, LOST_COLOR)
		if secured_cores > 0:
			_line("%s safe" % UiKit.count_text(secured_cores, "core", "cores"), UiTheme.CORE)
		if run_cores > 0:
			_line("%s lost" % UiKit.count_text(run_cores, "core", "cores"), LOST_COLOR)
		if not items.is_empty():
			_line("%s lost" % UiKit.count_text(items.size(), "found item", "found items"), LOST_COLOR)
		# The free basic kit is not a real loss; it can be taken again in the camp.
		var valuable := lost_equipment.filter(func(item: Item) -> bool: return not item.free)
		if not valuable.is_empty():
			_line("Gear you lost:", UiTheme.DANGER)
			_item_lines(valuable)
		elif not lost_equipment.is_empty():
			_line("You only lost free basic gear; take a new set in the camp", UiTheme.TEXT_MUTED)
		else:
			_line("You went in without gear, so none was lost", UiTheme.TEXT_MUTED)
		var kept: Item = summary.get("kept")
		if kept:
			_line("%s stays with you" % kept.title, kept.color())
		var runes: Array = summary.get("runes_back", [])
		if not runes.is_empty():
			_line("%s from your gear %s back in the stash" % [UiKit.count_text(runes.size(), "rune", "runes"), "is" if runes.size() == 1 else "are"], UiTheme.TEXT)
	_lock_time = INPUT_LOCK_TIME
	show()


func _unhandled_input(event: InputEvent) -> void:
	if not visible:
		return
	var key := event as InputEventKey
	if key and key.pressed and not key.echo and key.physical_keycode in [KEY_ENTER, KEY_KP_ENTER]:
		get_viewport().set_input_as_handled()
		_request_continue()


func _request_continue() -> void:
	if _lock_time <= 0.0:
		continue_requested.emit()


func _line(text: String, color: Color) -> void:
	var line := UiKit.label(text, 21, color)
	line.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_details.add_child(line)


func _item_lines(items: Array) -> void:
	var list := GridContainer.new()
	list.columns = 3
	list.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	list.add_theme_constant_override("h_separation", 12)
	list.add_theme_constant_override("v_separation", 4)
	_details.add_child(list)
	for i in mini(items.size(), MAX_LISTED_ITEMS):
		var item := items[i] as Item
		list.add_child(UiKit.icon(item.icon(), 32.0))
		list.add_child(UiKit.title(item.title, 19, item.color()))
		list.add_child(UiKit.label(item.rarity_name(), 15, UiTheme.TEXT_MUTED))
	if items.size() > MAX_LISTED_ITEMS:
		var more := UiKit.label("and %d more" % (items.size() - MAX_LISTED_ITEMS), 16, UiTheme.TEXT_MUTED)
		more.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_details.add_child(more)


func _build() -> void:
	_dim = ColorRect.new()
	UiKit.fill(_dim)
	add_child(_dim)

	var center := CenterContainer.new()
	UiKit.fill(center)
	UiTheme.use_on(center)
	add_child(center)

	_panel = UiKit.plate(40.0)
	_panel.custom_minimum_size.x = 640
	center.add_child(_panel)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 12)
	_panel.add_child(column)

	_title = UiKit.title("", 62, UiTheme.TITLE, false, 500)
	_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(_title)
	_summary = UiKit.label("", 21, UiTheme.TEXT_DIM)
	_summary.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(_summary)
	column.add_child(HSeparator.new())

	_details = VBoxContainer.new()
	_details.add_theme_constant_override("separation", 6)
	column.add_child(_details)

	column.add_child(HSeparator.new())
	var button := UiKit.button("Return to camp", UiTheme.Kind.PRIMARY, 26)
	button.custom_minimum_size = Vector2(360, 62)
	button.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	button.pressed.connect(_request_continue)
	column.add_child(button)
	var hint := UiKit.label("or press Enter", 14, UiTheme.TEXT_MUTED)
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(hint)
