extends Control
## The camp between runs: prepare, gear, shop, skills, core tree and settings, picked from the menu on the left. The
## camp itself, with the hero at its fire, lies behind it all (CampView). Runs start from here.

enum Tab { PREPARE, GEAR, SHOP, SKILLS, CORE_TREE, SETTINGS }

const RUN_SCENE := "res://scenes/main.tscn"
## The tabs' names, in Tab order.
const TABS: Array[String] = ["Prepare", "Gear", "Shop", "Skills", "Core tree", "Settings"]
## The menu's width, the screen's margin, and where the tabs' contents begin and end (px from the top and the foot).
const NAV_WIDTH := 196.0
const MARGIN := 28.0
const TOP := 104.0
const FOOT := 112.0
const NOTICE_TIME := 5.0

var _camp: CampView
var _gold_label: Label
var _core_label: Label
var _level_label: Label
var _xp_bar: ProgressBar
var _xp_label: Label
var _record_label: Label
var _notice: Label
var _notice_fade: Tween
var _tab_buttons: Array[Button] = []
var _tab_badges: Array[PanelContainer] = []
var _panels: Array[HubPanel] = []
## Dev mode (temporary): shown in the header while the dev save is in use.
var _dev_tag: PanelContainer
var _current_tab := 0


func _ready() -> void:
	UiTheme.apply(get_tree())
	UiTheme.use_on(self)
	# Nothing from the run (slow motion, gate hum, heartbeat) carries over into the camp.
	Engine.time_scale = 1.0
	Audio.stop_loops()
	Audio.play_music("camp")
	_build()
	# Deferred so the UI isn't rebuilt from inside a button's own signal.
	Profile.changed.connect(_refresh, CONNECT_DEFERRED)
	Profile.power_fell.connect(_on_power_fell)
	add_child(Pointer.new())
	_camp.show_view(Tab.PREPARE, true)
	show_tab(Tab.PREPARE)
	if Profile.news != "":
		UiKit.tell(self, "The tree has changed", Profile.news)
		Profile.news = ""
	if not Profile.abandoned_summary.is_empty():
		var lost: Array = Profile.abandoned_summary.get("lost_equipment", []).filter(func(item: Item) -> bool: return not item.free)
		_notice.text = "Your last run was abandoned: %s lost." % UiKit.count_text(lost.size(), "equipped item was", "equipped items were")
		if lost.is_empty():
			_notice.text = "Your last run was abandoned; only free basic gear was lost."
		_notice.show()
		Profile.abandoned_summary = {}


func show_tab(index: int) -> void:
	_current_tab = index
	_camp.show_view(index)
	for i in _panels.size():
		_panels[i].visible = i == index
		_tab_buttons[i].set_pressed_no_signal(i == index)
	_refresh()


func _refresh() -> void:
	_camp.refresh()
	# Dev mode (temporary): the dev save's gold and cores never run out.
	_dev_tag.visible = Profile.in_dev_save
	_gold_label.text = "%s gold" % ("∞" if Profile.in_dev_save else str(Profile.gold))
	_core_label.text = "∞ cores" if Profile.in_dev_save else UiKit.count_text(Profile.cores, "core", "cores")
	_level_label.text = "Level %d" % Profile.char_level
	_xp_bar.value = float(Profile.char_xp) / maxf(Profile.xp_to_next_level(), 1.0)
	_xp_label.text = "%d of %d XP" % [Profile.char_xp, Profile.xp_to_next_level()]
	_record_label.text = "%s, %d escaped" % [UiKit.count_text(Profile.runs, "run", "runs"), Profile.extractions]
	if Profile.in_dev_save:
		_set_badge(Tab.SKILLS, "∞")
	else:
		_set_badge(Tab.SKILLS, str(Profile.skill_points_free()) if Profile.skill_points_free() > 0 else "")
	var ready := CoreTree.NODES.keys().filter(func(id: String) -> bool: return CoreTree.can_wake(id, Profile.unlocked, Profile.cores)).size()
	_set_badge(Tab.CORE_TREE, str(ready) if ready > 0 and not Profile.in_dev_save else "")
	_set_badge(Tab.SHOP, "free" if _free_kit_waiting() else "")
	_panels[_current_tab].refresh()


## A great power left its key because what bore it did.
func _on_power_fell(skill_id: String) -> void:
	_tell("%s left your keys: it needs two other %s powers there." % [SkillLibrary.title(skill_id), SkillTree.bough_title(SkillLibrary.bough(skill_id))])


## A word at the top of the screen, for a while.
func _tell(text: String) -> void:
	_notice.text = text
	_notice.modulate.a = 1.0
	_notice.show()
	if _notice_fade:
		_notice_fade.kill()
	_notice_fade = create_tween()
	_notice_fade.tween_interval(NOTICE_TIME)
	_notice_fade.tween_property(_notice, "modulate:a", 0.0, 0.6)


## A slot is empty and its free basic item is still there to take.
func _free_kit_waiting() -> bool:
	for slot in Item.SLOTS:
		if not Profile.equipped.has(slot) and not Profile.has_free_basic(slot):
			return true
	return false


func _start_run() -> void:
	Audio.play("blade")
	get_tree().change_scene_to_file(RUN_SCENE)


func _on_navigate(tab: int, focus: String) -> void:
	show_tab(tab)
	if focus != "":
		_panels[tab].focus_on(focus)


func _set_badge(tab: int, text: String) -> void:
	var badge := _tab_badges[tab]
	badge.visible = text != ""
	(badge.get_child(0) as Label).text = text


func _build() -> void:
	_camp = CampView.new()
	add_child(_camp)
	add_child(_camp.veil())
	_build_header()
	_build_nav()

	var panels: Array[HubPanel] = [PreparePanel.new(), EquipmentPanel.new(), ShopPanel.new(), SkillsPanel.new(), CoreTreePanel.new(), SettingsTab.new()]
	for panel in panels:
		panel.camp = _camp
		panel.navigate_requested.connect(_on_navigate)
		var left := MARGIN + NAV_WIDTH + 24.0
		if panel.width > 0.0:
			UiKit.place(panel, Vector4(0, 0, 0, 1), Vector4(left, TOP, left + panel.width, -FOOT))
		else:
			UiKit.place(panel, Vector4(0, 0, 1, 1), Vector4(left, TOP, -MARGIN, -FOOT))
		add_child(panel)
		_panels.append(panel)

	var start := UiKit.button("Start run", UiTheme.Kind.PRIMARY, 32)
	start.pressed.connect(_start_run)
	UiKit.place(start, Vector4(1, 1, 1, 1), Vector4(-350 - MARGIN, -92, -MARGIN - 12.0, -24))
	add_child(start)

	_notice = UiKit.label("", 18, UiTheme.DANGER, true)
	_notice.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_notice.hide()
	UiKit.place(_notice, Vector4(0, 0, 1, 0), Vector4(320, 30, -320, 60))
	add_child(_notice)


## The hero's level on the left, what he owns on the right.
func _build_header() -> void:
	var level := VBoxContainer.new()
	level.mouse_filter = Control.MOUSE_FILTER_IGNORE
	level.add_theme_constant_override("separation", 4)
	UiKit.place(level, Vector4(0, 0, 0, 0), Vector4(MARGIN, 20, MARGIN + 250.0, 84))
	add_child(level)
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", 12)
	level.add_child(row)
	_level_label = UiKit.title("", 30, UiTheme.TITLE, true, 500)
	row.add_child(_level_label)
	_xp_label = UiKit.label("", 15, UiTheme.TEXT_DIM, true)
	_xp_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_xp_label.size_flags_vertical = Control.SIZE_SHRINK_END
	_xp_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	row.add_child(_xp_label)
	_xp_bar = UiKit.bar(UiTheme.XP.darkened(0.2))
	_xp_bar.custom_minimum_size.y = 10
	level.add_child(_xp_bar)
	# Dev mode (temporary)
	_dev_tag = UiKit.badge("Dev save", UiTheme.DANGER)
	_dev_tag.mouse_filter = Control.MOUSE_FILTER_STOP
	_dev_tag.tooltip_text = "Dev mode is on: this is a copy of your save with unlimited gold, cores and skill points and gear of every kind in the stash. Turn dev mode off in Settings to get your real save back."
	UiKit.place(_dev_tag, Vector4(0, 0, 0, 0), Vector4(MARGIN + 266.0, 26, MARGIN + 266.0, 26))
	add_child(_dev_tag)

	var purse := HBoxContainer.new()
	purse.alignment = BoxContainer.ALIGNMENT_END
	purse.add_theme_constant_override("separation", 26)
	UiKit.place(purse, Vector4(1, 0, 1, 0), Vector4(-460 - MARGIN, 22, -MARGIN, 62))
	add_child(purse)
	_gold_label = UiKit.title("", 26, UiTheme.GOLD_COIN, true)
	_gold_label.tooltip_text = "Buys gear in the shop and pays for repairs and refunds"
	_core_label = UiKit.title("", 26, UiTheme.CORE, true)
	_core_label.tooltip_text = "Wake the roots of the core tree"
	for label: Label in [_gold_label, _core_label]:
		label.mouse_filter = Control.MOUSE_FILTER_STOP
		purse.add_child(label)


## The menu: a name per tab, and a badge for what waits there.
func _build_nav() -> void:
	var nav := VBoxContainer.new()
	nav.mouse_filter = Control.MOUSE_FILTER_IGNORE
	nav.add_theme_constant_override("separation", 6)
	UiKit.place(nav, Vector4(0, 0, 0, 1), Vector4(MARGIN - 12.0, TOP, MARGIN + NAV_WIDTH, -30))
	add_child(nav)
	for i in TABS.size():
		var button := UiKit.button(TABS[i], UiTheme.Kind.TAB, 25)
		button.toggle_mode = true
		button.alignment = HORIZONTAL_ALIGNMENT_LEFT
		button.custom_minimum_size.y = 50
		button.pressed.connect(show_tab.bind(i))
		nav.add_child(button)
		var badge := UiKit.badge("", UiTheme.EMBER)
		badge.grow_horizontal = Control.GROW_DIRECTION_BEGIN
		badge.grow_vertical = Control.GROW_DIRECTION_BOTH
		badge.hide()
		UiKit.place(badge, Vector4(1, 0.5, 1, 0.5), Vector4(-26, 0, -26, 0))
		button.add_child(badge)
		_tab_buttons.append(button)
		_tab_badges.append(badge)
	var filler := Control.new()
	filler.mouse_filter = Control.MOUSE_FILTER_IGNORE
	filler.size_flags_vertical = Control.SIZE_EXPAND_FILL
	nav.add_child(filler)
	_record_label = UiKit.label("", 16, UiTheme.TEXT_MUTED, true)
	nav.add_child(_record_label)
