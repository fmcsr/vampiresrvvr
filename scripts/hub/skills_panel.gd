class_name SkillsPanel
extends TreePanel
## Skills tab: the crown of the ash tree. Each bough's name says how many of its powers are on the keys and what that makes
## of them. The sheet shows the node picked: a power is opened, given a form and put on a key there; everything can be
## taken back for gold.

const KEY_SIZE := 62.0
const PICTURE_SIZE := 64.0
## An epic power hangs in the ring of a crown, so many times as large.
const EPIC_RING := 1.2

var _points: Label
var _respec: Button


func _init() -> void:
	super("crown")
	selected = "fire_wave"
	for id in SkillLibrary.epic_ids():
		_tops[SkillLibrary.bough(id)] = id


func _ready() -> void:
	super()
	var foot := HBoxContainer.new()
	foot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	foot.add_theme_constant_override("separation", 18)
	UiKit.place(foot, Vector4(0, 1, 1, 1), Vector4(0, 40, -SHEET_WIDTH, 84))
	_over.add_child(foot)
	_points = UiKit.title("", 24, UiTheme.EMBER_BRIGHT, true)
	_points.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	foot.add_child(_points)
	_respec = UiKit.button("", UiTheme.Kind.SECONDARY, 17)
	_respec.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_respec.pressed.connect(func() -> void:
		UiKit.confirm(get_tree().root, "Take back everything?", "Every node closes and your keys are emptied. It costs %d gold, and you get %s back."
				% [Profile.respec_cost(), UiKit.count_text(Profile.skill_points_spent(), "point", "points")], "Take back", func() -> void: _act(Profile.respec_all())))
	foot.add_child(_respec)


func refresh() -> void:
	super()
	# Dev mode (temporary): the dev save's points never run out.
	var free := Profile.skill_points_free()
	_points.text = "∞ points to spend" if Profile.in_dev_save else "%s to spend" % UiKit.count_text(free, "point", "points")
	_points.add_theme_color_override("font_color", UiTheme.EMBER_BRIGHT if free > 0 else UiTheme.TEXT_DIM)
	_respec.text = "Take all back for %d gold" % Profile.respec_cost()
	_respec.visible = Profile.skill_points_spent() > 0


func limbs() -> Array[String]:
	var all: Array[String] = []
	all.assign(SkillTree.BOUGHS.keys())
	return all


func state_of(id: String) -> State:
	if Profile.is_open(id):
		return State.OPEN
	return State.NEAR if SkillTree.is_reached(id, Profile.open_nodes) and Profile.skill_points_free() > 0 else State.FAR


func _make_medal(id: String) -> Medal:
	var boughs := SkillTree.boughs(id)
	var color: Color = AshTree.COLORS[boughs[0]]
	if boughs.size() > 1:
		color = color.lerp(AshTree.COLORS[boughs[1]], 0.5)
	var kind := SkillTree.kind(id)
	if kind != SkillTree.Kind.POWER:
		return Medal.new(id, SkillTree.emblem(id), {SkillTree.Kind.RULE: "medal_rule", SkillTree.Kind.BRIDGE: "medal_bridge", SkillTree.Kind.CROWN: "medal_crown"}[kind], false, color)
	if SkillLibrary.is_epic(id):
		return Medal.new(id, SkillLibrary.picture(id), "medal_crown", true, color, EPIC_RING)
	return Medal.new(id, SkillLibrary.picture(id), "medal_power", true, color)


func _open_on(limb: String) -> Array[String]:
	return Profile.open_nodes.filter(func(id: String) -> bool: return SkillTree.boughs(id) == PackedStringArray([limb]))


## The bough's name, and what stands together on it.
func _name_limb(limb: String, box: VBoxContainer) -> void:
	var name := UiKit.title(SkillTree.bough_title(limb), 24, (AshTree.COLORS[limb] as Color).lightened(0.35), true)
	name.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(name)
	if limb not in SkillTree.POWER_BOUGHS:
		box.tooltip_text = "How you move. Your dash takes after the bough most powers on your keys come from."
		return
	var count: int = SkillTree.together(Profile.loadout, Profile.equipped.get("weapon")).get(limb, 0)
	var stronger := roundi(SkillTree.TOGETHER[mini(count, 4)] * 100.0)
	var weapon: Item = Profile.equipped.get("weapon")
	var runed := weapon != null and weapon.set_runes().any(func(rune: Item) -> bool: return rune.base == limb)
	var line := UiKit.label("%d%s%s" % [count, " with the rune" if runed else " on your keys", ", +%d%%" % stronger if stronger > 0 else ""] if count > 0 else "", 15,
			UiTheme.EMBER_BRIGHT if stronger > 0 else UiTheme.TEXT_DIM, true)
	line.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(line)
	box.tooltip_text = ("Powers of one bough make each other stronger.\nTwo on your keys: 15%% stronger. Three: 30%% stronger. Four: 45%%.\n" +
			"With three: %s\nA %s rune in your weapon counts as one of them.") % [SkillTree.BOUGHS[limb]["effect"], SkillTree.bough_title(limb)]


func _fill_sheet(id: String) -> void:
	if SkillTree.kind(id) == SkillTree.Kind.POWER:
		_show_power(id)
	else:
		_show_rule(id)


# --- A power -----------------------------------------------------------------------------

func _show_power(id: String) -> void:
	var is_open := Profile.is_open(id)
	var bough := SkillLibrary.bough(id)
	var is_dash := SkillLibrary.is_dash(id)
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 14)
	_sheet.add_child(head)
	head.add_child(UiKit.picture_slot(SkillLibrary.picture(id), PICTURE_SIZE, Color.TRANSPARENT, is_open))
	var names := VBoxContainer.new()
	names.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	names.add_theme_constant_override("separation", 0)
	names.add_child(UiKit.as_wide(UiKit.title(SkillLibrary.title(id), 25), WORDS - PICTURE_SIZE - 14.0))
	names.add_child(UiKit.label("%s%s, %s" % ["Epic power of " if SkillLibrary.is_epic(id) else "Great power of " if SkillLibrary.is_great(id) else "", SkillTree.bough_title(bough), _whereabouts(id)], 16, UiTheme.TEXT_DIM))
	head.add_child(names)
	_sheet.add_child(_words(SkillLibrary.info(id)["text"], 17))
	if is_dash:
		_show_dashes()
	else:
		_sheet.add_child(UiKit.heading("Choose its form" if is_open else "Its forms", 19))
		for form in SkillLibrary.FORMS:
			_sheet.add_child(_form_card(id, form, is_open))
	_sheet.add_child(_filler())
	if not is_open:
		_add_open_button(id)
		return
	if not is_dash:
		_add_keys(id)
	_add_take_back(id)


func _whereabouts(id: String) -> String:
	if not Profile.is_open(id):
		return "not open yet"
	if SkillLibrary.is_dash(id):
		return "on %s" % UiKit.key_name(Player.DASH_ACTION)
	var slot := Profile.loadout.find(id)
	return "on key %s" % UiKit.key_name(Player.ABILITY_ACTIONS[slot]) if slot != -1 else "on no key"


## One of the three ways a power can go; the chosen one burns. A click on it chooses it, or lets it go again.
func _form_card(id: String, form: String, is_open: bool) -> Control:
	var is_chosen := Profile.form_of(id) == form
	var card := PanelContainer.new()
	card.add_theme_stylebox_override("panel", _card_style(UiTheme.EMBER if is_chosen else Color.TRANSPARENT))
	var inner := VBoxContainer.new()
	inner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	inner.add_theme_constant_override("separation", -2)
	inner.add_child(UiKit.title(SkillLibrary.form_title(id, form), 17, UiTheme.EMBER_BRIGHT if is_chosen else (UiTheme.TITLE if is_open else UiTheme.TEXT_DIM)))
	inner.add_child(UiKit.as_wide(UiKit.wrapped(SkillLibrary.form_text(id, form), 15, UiTheme.TEXT if is_chosen else UiTheme.TEXT_DIM), WORDS - 22.0))
	card.add_child(inner)
	if not is_open:
		card.mouse_filter = Control.MOUSE_FILTER_IGNORE
		return card
	card.name = "Form_" + form
	card.gui_input.connect(func(event: InputEvent) -> void:
		var click := event as InputEventMouseButton
		if click and click.pressed and click.button_index == MOUSE_BUTTON_LEFT:
			card.accept_event()
			_act.call_deferred(Profile.set_form(id, "" if is_chosen else form)))
	card.mouse_entered.connect(func() -> void:
		Audio.play("ui_hover")
		if not is_chosen:
			card.add_theme_stylebox_override("panel", _card_style(Color(UiTheme.EMBER, 0.45))))
	card.mouse_exited.connect(func() -> void:
		if not is_chosen:
			card.add_theme_stylebox_override("panel", _card_style(Color.TRANSPARENT)))
	return card


## The frame of a small card on the sheet; light: how it glows. (The titles' letters leave room over them as it is.)
static func _card_style(light: Color) -> StyleBox:
	var style := UiTheme.plate(light, false, 11.0)
	style.content_margin_top -= 8.0
	style.content_margin_bottom -= 2.0
	return style


## What the dash is with each bough; the one it is now stands out.
func _show_dashes() -> void:
	_sheet.add_child(_words("It takes after the bough most powers on your keys come from.", 16, UiTheme.TEXT_DIM))
	var now := SkillTree.dash_bough(Profile.loadout)
	for bough in SkillTree.POWER_BOUGHS:
		var is_now := bough == now
		var card := PanelContainer.new()
		card.add_theme_stylebox_override("panel", _card_style(UiTheme.EMBER if is_now else Color.TRANSPARENT))
		var inner := VBoxContainer.new()
		inner.add_theme_constant_override("separation", -2)
		inner.add_child(UiKit.title(SkillLibrary.DASHES[bough][0], 17, UiTheme.EMBER_BRIGHT if is_now else (AshTree.COLORS[bough] as Color).lerp(UiTheme.TITLE, 0.6)))
		inner.add_child(UiKit.as_wide(UiKit.wrapped(SkillLibrary.DASHES[bough][1], 15, UiTheme.TEXT if is_now else UiTheme.TEXT_DIM), WORDS - 22.0))
		card.add_child(inner)
		_sheet.add_child(card)


## The four keys with what's on them; a click puts this power there, or takes it off its own.
func _add_keys(id: String) -> void:
	if SkillLibrary.is_great(id) and not SkillTree.is_borne(id, Profile.loadout):
		_sheet.add_child(_words("It needs two other %s powers on your keys." % SkillTree.bough_title(SkillLibrary.bough(id)), 16, UiTheme.TEXT_DIM))
	else:
		_sheet.add_child(UiKit.heading("Put it on a key", 19))
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 14)
	_sheet.add_child(row)
	for i in Profile.loadout.size():
		var there: String = Profile.loadout[i]
		var key := UiKit.button("", UiTheme.Kind.QUIET)
		key.name = "Key_%d" % i
		key.custom_minimum_size = Vector2(KEY_SIZE, KEY_SIZE)
		var slot := UiKit.picture_slot(SkillLibrary.picture(there) if there != "" else null, KEY_SIZE, UiTheme.EMBER if there == id else Color.TRANSPARENT)
		key.add_child(slot)
		var number := UiKit.label(UiKit.key_name(Player.ABILITY_ACTIONS[i]), 15, UiTheme.EMBER_BRIGHT if there == id else UiTheme.TEXT, true)
		UiKit.place(number, Vector4(0, 1, 1, 1), Vector4(6, -23, 0, -1))
		key.add_child(number)
		key.tooltip_text = "Take it off" if there == id else ("Empty" if there == "" else SkillLibrary.title(there))
		key.pressed.connect(func() -> void: _act(Profile.set_loadout(i, "" if there == id else id), "equip"))
		row.add_child(key)


# --- A rule, a bridge or a crown ---------------------------------------------------------

func _show_rule(id: String) -> void:
	var kind := SkillTree.kind(id)
	var boughs := Array(SkillTree.boughs(id)).map(SkillTree.bough_title)
	_sheet.add_child(_words_title(SkillTree.title(id)))
	var what: String = {SkillTree.Kind.RULE: "Rule of %s", SkillTree.Kind.BRIDGE: "Bridge between %s", SkillTree.Kind.CROWN: "Crown of %s"}[kind]
	_sheet.add_child(UiKit.label(what % " and ".join(boughs), 16, UiTheme.TEXT_DIM))
	_sheet.add_child(_words(SkillTree.text(id), 18))
	if SkillTree.price(id) != "":
		_sheet.add_child(_words(SkillTree.price(id), 18, UiTheme.DANGER))
	_sheet.add_child(HSeparator.new())
	if kind == SkillTree.Kind.CROWN:
		_sheet.add_child(_words("Only one crown can be open at a time.", 16, UiTheme.TEXT_DIM))
	var from := SkillTree.grows_from(id).map(SkillTree.title)
	_sheet.add_child(_words("It opens next to %s." % (" and " if kind == SkillTree.Kind.BRIDGE else " or ").join(from), 16, UiTheme.TEXT_DIM))
	var further := SkillTree.leads_to(id).map(SkillTree.title)
	if not further.is_empty():
		_sheet.add_child(_words("Leads to %s." % _listed(further), 16, UiTheme.TEXT_DIM))
	_sheet.add_child(_filler())
	if Profile.is_open(id):
		_add_take_back(id)
	else:
		_add_open_button(id)


## "One, two and three".
static func _listed(names: Array) -> String:
	if names.size() < 2:
		return names[0] if names.size() == 1 else ""
	return "%s and %s" % [", ".join(names.slice(0, -1)), names[-1]]


func _words_title(text: String) -> Label:
	var name := UiKit.title(text, 28)
	name.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return UiKit.as_wide(name, WORDS)


# --- Opening and taking back -------------------------------------------------------------

func _add_open_button(id: String) -> void:
	var why := Profile.why_closed(id)
	if why != "":
		_sheet.add_child(_words(why, 16, UiTheme.TEXT_DIM))
	var open := UiKit.button("Open for 1 point", UiTheme.Kind.PRIMARY, 20)
	open.name = "Open"
	open.custom_minimum_size.y = 52
	open.disabled = why != ""
	open.pressed.connect(_open.bind(id))
	_sheet.add_child(open)


func _add_take_back(id: String) -> void:
	var back := UiKit.button("Take back for %d gold" % Profile.refund_cost(), UiTheme.Kind.SECONDARY, 17)
	back.name = "TakeBack"
	back.pressed.connect(func() -> void: _act(Profile.take_back(id), "unequip"))
	_sheet.add_child(back)


func _open(id: String) -> void:
	if Profile.is_open(id):
		return
	selected = id
	_act(Profile.open_node(id))
