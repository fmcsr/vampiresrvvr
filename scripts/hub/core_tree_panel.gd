class_name CoreTreePanel
extends TreePanel
## Core tree tab: the roots of the ash tree, in the ground cut open under it. A root is woken for good with cores.


func _init() -> void:
	super("roots")
	selected = "keen_spirit"
	_tops = {"war": "double_edge", "flesh": "second_dawn", "fortune": "grave_goods", "paths": "ash_road"}


func limbs() -> Array[String]:
	var all: Array[String] = []
	all.assign(CoreTree.ROOTS.keys())
	return all


func state_of(id: String) -> State:
	if Profile.is_awake(id):
		return State.OPEN
	return State.NEAR if CoreTree.is_reached(id, Profile.unlocked) else State.FAR


func _make_medal(id: String) -> Medal:
	return Medal.new(id, CoreTree.emblem(id), "medal_crown" if CoreTree.is_great(id) else "medal_rule", false, AshTree.COLORS[CoreTree.root_of(id)])


func _open_on(limb: String) -> Array[String]:
	return Profile.unlocked.filter(func(id: String) -> bool: return CoreTree.root_of(id) == limb)


func _name_limb(limb: String, box: VBoxContainer) -> void:
	for line: Label in [UiKit.title(CoreTree.ROOTS[limb]["title"], 24, (AshTree.COLORS[limb] as Color).lightened(0.35), true),
			UiKit.label(CoreTree.ROOTS[limb]["text"], 15, UiTheme.TEXT_DIM, true)]:
		line.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		box.add_child(line)


func _fill_sheet(id: String) -> void:
	var name := UiKit.title(CoreTree.title(id), 28)
	_sheet.add_child(name)
	_sheet.add_child(UiKit.label("%s of %s" % ["Great root" if CoreTree.is_great(id) else "Root", CoreTree.ROOTS[CoreTree.root_of(id)]["title"]], 16, UiTheme.TEXT_DIM))
	_sheet.add_child(_words(CoreTree.text(id), 18))
	_sheet.add_child(HSeparator.new())
	var from := CoreTree.grows_from(id)
	var reached := CoreTree.is_reached(id, Profile.unlocked)
	if not from.is_empty():
		var names := " or ".join(from.map(CoreTree.title))
		_sheet.add_child(_words("Grows from %s." % names if reached else "Wake %s first." % names, 16, UiTheme.TEXT_DIM))
	for next in CoreTree.leads_to(id):
		_sheet.add_child(_words("Leads to %s: %s" % [CoreTree.title(next), _lower_first(CoreTree.text(next))], 16, UiTheme.TEXT_DIM))
	_sheet.add_child(_filler())
	if Profile.is_awake(id):
		var awake := UiKit.title("Awake", 22, AshTree.COLORS[CoreTree.root_of(id)])
		awake.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_sheet.add_child(awake)
		return
	var cost := UiKit.title(UiKit.count_text(CoreTree.cost(id), "core", "cores"), 22, UiTheme.CORE)
	cost.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_sheet.add_child(cost)
	var missing := CoreTree.cost(id) - Profile.cores
	var wake := UiKit.button("Wake this root", UiTheme.Kind.PRIMARY, 21)
	wake.name = "Wake"
	wake.custom_minimum_size.y = 54
	wake.disabled = not CoreTree.can_wake(id, Profile.unlocked, Profile.cores)
	if reached and missing > 0:
		wake.tooltip_text = "You need %s. Bosses leave them." % UiKit.count_text(missing, "more core", "more cores")
	wake.pressed.connect(_open.bind(id))
	_sheet.add_child(wake)


static func _lower_first(text: String) -> String:
	return text.left(1).to_lower() + text.substr(1)


func _open(id: String) -> void:
	if Profile.is_awake(id):
		return
	selected = id
	var why := ""
	if not Profile.wake(id):
		why = "It can't be woken yet." if not CoreTree.is_reached(id, Profile.unlocked) else "You don't have enough cores."
	_act(why)
