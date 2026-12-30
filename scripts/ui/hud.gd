class_name Hud
extends CanvasLayer
## In-run HUD: XP, time, kills, gold, the bar with the glasses of health and armor, the powers' cooldowns, the
## potions and the way to the inventory (HudBar), boss health (or a hunting elite's), exit compass, gate
## countdown and announcements. Main calls setup() once the player is ready.

## The slot size (px) the texts on a slot are sized for; they shrink with a smaller one, down to MIN_TEXT.
const SLOT_SIZE := 66.0
const MIN_TEXT := 12
const ALERT_COLOR := Color(1.0, 0.42, 0.30)
## Health bar fill: a boss's, and a hunting elite's (shown when no boss is fighting).
const BOSS_FILL := Color(0.62, 0.055, 0.045)
const ELITE_FILL := Color(0.45, 0.10, 0.34)
## Distance of the compass arrow from the character (pixels).
const COMPASS_DISTANCE := 90.0
## Below this share of health the screen edges pulse red and a heartbeat plays.
const LOW_HEALTH := 0.3
## Length of the heartbeat loop (s); the red pulse follows it.
const HEARTBEAT_PERIOD := 0.95
const HURT_FADE_PER_SECOND := 2.5
## The row of lasting effects stands this far over the screen's foot (px), and higher while the extraction's bar
## is in its place.
const EFFECTS_FOOT := 48.0
const EFFECTS_FOOT_EXTRACTING := 108.0
## A power that's ready again glows this long (s).
const READY_GLOW := 0.5
const VIGNETTE_SHADER := "
shader_type canvas_item;
uniform vec4 tint : source_color = vec4(0.7, 0.02, 0.02, 1.0);
uniform float strength = 0.0;
void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float edge = smoothstep(0.45, 1.35, length(p * vec2(1.0, 0.8)));
	COLOR = vec4(tint.rgb, edge * strength);
}
"


class Slot:
	var ability: Ability
	var picture: PictureSlot
	var sweep: CooldownSweep
	var time_label: Label
	## What's left of the glow of a power that has just become ready (s).
	var glow := 0.0

	func _init(p_ability: Ability, p_picture: PictureSlot) -> void:
		ability = p_ability
		picture = p_picture


## Dark slice over an ability icon for the part of the cooldown still left, shrinking clockwise.
class CooldownSweep extends Control:
	var ratio := 0.0

	func _draw() -> void:
		if ratio <= 0.0:
			return
		var center := size * 0.5
		var radius := size.length()
		var steps := maxi(3, ceili(48.0 * ratio))
		var shade := PackedColorArray([Color(0.0, 0.0, 0.0, 0.62)])
		var start := -PI * 0.5 + TAU * (1.0 - ratio)
		var last := center + Vector2.from_angle(start) * radius
		# A fan of triangles drawn as they are: a polygon would have to be triangulated, which fails on
		# a sliver or a whole circle.
		for i in range(1, steps + 1):
			var next := center + Vector2.from_angle(start + TAU * ratio * i / steps) * radius
			draw_primitive(PackedVector2Array([center, last, next]), shade, PackedVector2Array())
			last = next


## A power's effect that lasts on the hero (War Cry's fire, the Blood Bond): its picture over a bar that runs out with
## it, and the seconds left. It blinks when it's about to end.
class EffectTimer extends VBoxContainer:
	const SIDE := 46.0
	const ENDING := 1.5

	var ability: Ability
	var _left: ProgressBar
	var _seconds: Label

	func _init(p_ability: Ability) -> void:
		ability = p_ability
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		visible = false
		add_theme_constant_override("separation", 3)
		var picture := UiKit.picture_slot(ability.picture(), SIDE)
		add_child(picture)
		_seconds = UiKit.title("", 16, UiTheme.TITLE, true)
		_seconds.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		UiKit.place(_seconds, Vector4(0, 1, 1, 1), Vector4(-10, -23, 10, 1))
		picture.add_child(_seconds)
		_left = UiKit.bar(ability.color)
		_left.custom_minimum_size = Vector2(SIDE, 6)
		add_child(_left)

	func refresh() -> void:
		var time := ability.lasting()
		visible = time.x > 0.0
		if not visible:
			return
		_left.value = clampf(time.x / maxf(time.y, 0.001), 0.0, 1.0)
		_seconds.text = Hud._format_cooldown(time.x)
		modulate.a = 1.0 if time.x > ENDING else 0.65 + 0.35 * cos(TAU * time.x * 2.0)


## Arrow that circles the character and points roughly toward the exit gate (8 directions).
class CompassArrow extends Control:
	var color := Color.WHITE

	func _draw() -> void:
		var points := PackedVector2Array([Vector2(18, 0), Vector2(-10, -12), Vector2(-4, 0), Vector2(-10, 12)])
		draw_colored_polygon(points, color)
		points.append(points[0])
		draw_polyline(points, Color(0.0, 0.0, 0.0, 0.8), 2.0, true)


var _player: Player
var _slots: Array[Slot] = []
## The special move's, made anew for every kind of weapon, and the key it's on.
var _special: Slot
var _special_key := ""
var _xp_bar: ProgressBar
## "Boon ready · Tab": a level-up's boon waits in the inventory.
var _boon_badge: Label
var _badge_time := 0.0
var _level_label: Label
var _time_label: Label
var _kills_label: Label
var _gold_label: Label
var _core_label: Label
var _bag_label: Label
var _countdown_label: Label
var _boss_panel: VBoxContainer
var _boss_name: Label
var _boss_bar: ProgressBar
var _boss_fill := Color.BLACK
## The effects that last on the hero.
var _effects: HBoxContainer
var _channel_panel: VBoxContainer
var _channel_bar: ProgressBar
var _bar: HudBar
## The inventory's slot and how many boons wait in it.
var _bag_slot: PictureSlot
var _boon_count: Label
var _potion_slot: PictureSlot
var _potion_label: Label
var _compass: CompassArrow
var _compass_label: Label
var _announcement: PanelContainer
var _announcement_text: Label
var _announcement_tween: Tween
## Red screen edges; strength is the larger of the hit flash and the low-health pulse.
var _vignette: ColorRect
var _hurt_flash := 0.0
var _pulse_time := 0.0


func setup(player: Player) -> void:
	_player = player
	_build()
	player.health_changed.connect(_on_health_changed)
	player.damaged.connect(_on_player_damaged)
	player.shield_changed.connect(func(_amount: float) -> void: _refresh_health())
	player.armor_changed.connect(func(_current: float, _maximum: float) -> void: _refresh_armor())
	player.potions_changed.connect(func(_count: int) -> void: _refresh_potions())
	player.special_changed.connect(_show_special)
	# (Walking with the mouse moves it to another key.)
	Settings.changed.connect(func() -> void:
		if UiKit.key_name(Player.SPECIAL_ACTION) != _special_key:
			_show_special())
	player.xp_changed.connect(_on_xp_changed)
	Game.announced.connect(_on_announced)
	Game.director.loot_changed.connect(_on_loot_changed)
	_on_health_changed(player.health, player.max_health)
	_refresh_armor()
	_refresh_potions()
	_on_xp_changed(player.xp, player.xp_required(), player.level)
	_on_loot_changed()


## An announcement waits out of sight while a screen is open over the paused run.
func _notification(what: int) -> void:
	if _announcement and (what == NOTIFICATION_PAUSED or what == NOTIFICATION_UNPAUSED):
		_announcement.visible = what == NOTIFICATION_UNPAUSED


func _process(delta: float) -> void:
	if _player == null:
		return
	_update_danger(delta)
	_update_boon_badge(delta)
	_time_label.text = UiKit.format_time(Game.run_time)
	_kills_label.text = UiKit.count_text(Game.kills, "kill", "kills")
	for slot in _slots:
		_update_slot(slot, delta)
	for effect: EffectTimer in _effects.get_children():
		effect.refresh()
	var director := Game.director
	if director:
		_update_boss_bar(director)
		_update_escape(director)
		_update_compass(director)


## A power's slot: dark with the time left written on it while it recharges, and a short glow once it's ready.
func _update_slot(slot: Slot, delta: float) -> void:
	var ratio := slot.ability.cooldown_ratio()
	if not is_equal_approx(slot.sweep.ratio, ratio):
		if ratio <= 0.0:
			slot.glow = READY_GLOW
		slot.sweep.ratio = ratio
		slot.sweep.queue_redraw()
		slot.picture.shade(0.62 if ratio > 0.0 else 1.0)
	slot.time_label.text = _format_cooldown(slot.ability.cooldown_left) if ratio > 0.0 else ""
	if slot.glow > 0.0:
		slot.glow = maxf(slot.glow - delta, 0.0)
		slot.picture.light(slot.ability.color.lightened(0.2), slot.glow / READY_GLOW)


## A waiting boon pulses under the level and in the inventory's slot until it's picked there.
func _update_boon_badge(delta: float) -> void:
	var waiting := _player.pending_boons
	if waiting <= 0:
		if _boon_badge.visible:
			_boon_badge.visible = false
			_boon_count.visible = false
			_bag_slot.light(UiTheme.EMBER, 0.0)
		_badge_time = 0.0
		return
	_boon_badge.visible = true
	_badge_time += delta
	_boon_count.visible = true
	_boon_count.text = "+%d" % waiting
	_bag_slot.light(UiTheme.EMBER_BRIGHT, 0.55 + 0.35 * sin(_badge_time * 4.0))
	var key := UiKit.key_name("inventory")
	_boon_badge.text = ("Boon ready: press %s" % key) if waiting == 1 else ("%d boons ready: press %s" % [waiting, key])
	_boon_badge.modulate.a = 0.65 + 0.35 * sin(_badge_time * 4.0)


## Red screen edges: a flash on every hit, and a pulse with a heartbeat while health is low.
func _update_danger(delta: float) -> void:
	_hurt_flash = maxf(_hurt_flash - delta * HURT_FADE_PER_SECOND, 0.0)
	var ratio := _player.health / maxf(_player.max_health, 1.0)
	var low := ratio < LOW_HEALTH and _player.health > 0.0
	var pulse := 0.0
	var severity := 0.0
	if low:
		_pulse_time += delta
		severity = 1.0 - ratio / LOW_HEALTH
		pulse = (0.25 + 0.35 * severity) * (0.5 + 0.5 * cos(TAU * _pulse_time / HEARTBEAT_PERIOD))
	else:
		_pulse_time = 0.0
	(_vignette.material as ShaderMaterial).set_shader_parameter("strength", maxf(_hurt_flash, pulse))
	Audio.set_loop("heartbeat", "heartbeat", low, 1.0, -6.0 + 6.0 * severity)


## A boss's health, else a hunting elite's (not during the escape: the countdown takes that place).
func _update_boss_bar(director: RunDirector) -> void:
	var boss: Boss = director.bosses[0] if not director.bosses.is_empty() else null
	var elite: Elite = Game.spawner.elite if Game.spawner else null
	var elite_shown := boss == null and is_instance_valid(elite) and elite.is_alive and director.countdown_left <= 0.0
	_boss_panel.visible = boss != null or elite_shown
	if boss:
		_show_foe(boss.boss_type.display_name, boss.health / boss.max_health, BOSS_FILL)
	elif elite_shown:
		_show_foe(elite.type.display_name, elite.health / elite.max_health, ELITE_FILL)


func _show_foe(title: String, health: float, fill: Color) -> void:
	_boss_name.text = title
	_boss_bar.value = health
	if _boss_fill != fill:
		_boss_fill = fill
		_boss_bar.add_theme_stylebox_override("fill", UiTheme.bar_fill(fill))


func _update_escape(director: RunDirector) -> void:
	_countdown_label.visible = director.countdown_left > 0.0
	if _countdown_label.visible:
		_countdown_label.text = "Gate closing  %s" % UiKit.format_time(ceilf(director.countdown_left))
	var portal := director.portal
	var progress := portal.progress if portal and portal.is_open() else 0.0
	_channel_panel.visible = progress > 0.0
	_channel_bar.value = progress
	_effects.offset_bottom = -EFFECTS_FOOT_EXTRACTING if _channel_panel.visible else -EFFECTS_FOOT


## Shows the gate's rough direction (in 45-degree steps); the player has to find the exact spot.
func _update_compass(director: RunDirector) -> void:
	var portal := director.portal
	var camera := get_viewport().get_camera_3d()
	var to_portal := Vector3.ZERO
	var color := GateMark.COLOR.darkened(0.35)
	if portal and portal.is_open():
		to_portal = portal.global_position - _player.global_position
		color = portal.color()
		_compass_label.text = "Gate"
	elif director.next_site() != Vector3.INF:
		to_portal = director.next_site() - _player.global_position
		_compass_label.text = "Next gate"
	if camera == null:
		to_portal = Vector3.ZERO
	to_portal.y = 0.0
	var show_arrow := to_portal.length() > ExitPortal.RADIUS * 1.5
	_compass.visible = show_arrow
	_compass_label.visible = show_arrow
	if not show_arrow:
		return
	var right := camera.global_basis.x
	right.y = 0.0
	var forward := -camera.global_basis.z
	forward.y = 0.0
	var screen_direction := Vector2(to_portal.dot(right.normalized()), -to_portal.dot(forward.normalized()))
	var angle := snappedf(screen_direction.angle(), PI / 4.0)
	var direction := Vector2.from_angle(angle)
	var center := camera.unproject_position(_player.global_position + Vector3.UP)
	_compass.position = center + direction * COMPASS_DISTANCE
	_compass.rotation = angle
	_compass.color = color
	_compass.queue_redraw()
	_compass_label.add_theme_color_override("font_color", color)
	_compass_label.position = center + direction * (COMPASS_DISTANCE + 34.0) - _compass_label.size * 0.5


func _build() -> void:
	var root := Control.new()
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	UiKit.place(root, Vector4(0, 0, 1, 1), Vector4.ZERO)
	UiTheme.use_on(root)
	add_child(root)

	_vignette = ColorRect.new()
	_vignette.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var shader := Shader.new()
	shader.code = VIGNETTE_SHADER
	var vignette_material := ShaderMaterial.new()
	vignette_material.shader = shader
	_vignette.material = vignette_material
	UiKit.place(_vignette, Vector4(0, 0, 1, 1), Vector4.ZERO)
	root.add_child(_vignette)

	_xp_bar = UiKit.bar(UiTheme.XP.darkened(0.2))
	UiKit.place(_xp_bar, Vector4(0, 0, 1, 0), Vector4(-4, -2, 4, 8))
	root.add_child(_xp_bar)

	_level_label = UiKit.title("", 26, UiTheme.TITLE, true)
	UiKit.place(_level_label, Vector4(0, 0, 0, 0), Vector4(20, 16, 220, 52))
	root.add_child(_level_label)
	_boon_badge = UiKit.title("", 19, UiTheme.EMBER_BRIGHT, true)
	_boon_badge.visible = false
	UiKit.place(_boon_badge, Vector4(0, 0, 0, 0), Vector4(20, 50, 420, 80))
	root.add_child(_boon_badge)

	_time_label = UiKit.title("00:00", 42, UiTheme.TITLE, true, 500)
	_time_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	UiKit.place(_time_label, Vector4(0.5, 0, 0.5, 0), Vector4(-120, 12, 120, 68))
	root.add_child(_time_label)

	_countdown_label = UiKit.title("", 28, ALERT_COLOR, true)
	_countdown_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_countdown_label.visible = false
	UiKit.place(_countdown_label, Vector4(0.5, 0, 0.5, 0), Vector4(-300, 68, 300, 108))
	root.add_child(_countdown_label)

	_boss_panel = VBoxContainer.new()
	_boss_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_boss_panel.add_theme_constant_override("separation", 5)
	_boss_panel.visible = false
	# Where the gate countdown goes: the two never show together (bosses come before the escape).
	UiKit.place(_boss_panel, Vector4(0.5, 0, 0.5, 0), Vector4(-300, 66, 300, 126))
	root.add_child(_boss_panel)
	_boss_name = UiKit.title("", 25, UiTheme.TITLE, true)
	_boss_name.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_boss_panel.add_child(_boss_name)
	_boss_bar = UiKit.bar(BOSS_FILL)
	_boss_bar.custom_minimum_size.y = 16
	_boss_panel.add_child(_boss_bar)

	var counters := VBoxContainer.new()
	counters.mouse_filter = Control.MOUSE_FILTER_IGNORE
	counters.add_theme_constant_override("separation", 1)
	UiKit.place(counters, Vector4(1, 0, 1, 0), Vector4(-320, 16, -20, 150))
	root.add_child(counters)
	_kills_label = _counter(counters, UiTheme.TITLE, 24)
	_gold_label = _counter(counters, UiTheme.GOLD_COIN, 20)
	_core_label = _counter(counters, UiTheme.CORE, 17)
	_bag_label = _counter(counters, UiTheme.TEXT_DIM, 17)

	_announcement = PanelContainer.new()
	_announcement.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_announcement.modulate.a = 0.0
	var plate := KitPlate.new()
	plate.content_margin_left = 90.0
	plate.content_margin_right = 90.0
	plate.content_margin_top = 10.0
	plate.content_margin_bottom = 14.0
	_announcement.add_theme_stylebox_override("panel", plate)
	_announcement_text = UiKit.title("", 44)
	_announcement.add_child(_announcement_text)
	var announced := CenterContainer.new()
	announced.mouse_filter = Control.MOUSE_FILTER_IGNORE
	UiKit.place(announced, Vector4(0, 0.25, 1, 0.25), Vector4(0, -50, 0, 50))
	announced.add_child(_announcement)
	root.add_child(announced)

	_compass = CompassArrow.new()
	_compass.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_compass.visible = false
	root.add_child(_compass)
	_compass_label = UiKit.title("Exit", 17, Color.WHITE, true)
	_compass_label.visible = false
	root.add_child(_compass_label)

	_channel_panel = VBoxContainer.new()
	_channel_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_channel_panel.add_theme_constant_override("separation", 4)
	_channel_panel.visible = false
	UiKit.place(_channel_panel, Vector4(0.5, 1, 0.5, 1), Vector4(-170, -98, 170, -48))
	root.add_child(_channel_panel)
	var channel_label := UiKit.title("Escaping: don't get hit", 18, UiTheme.CORE, true)
	channel_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_channel_panel.add_child(channel_label)
	_channel_bar = UiKit.bar(UiTheme.CORE.darkened(0.25))
	_channel_bar.custom_minimum_size.y = 12
	_channel_panel.add_child(_channel_bar)

	_effects = HBoxContainer.new()
	_effects.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_effects.alignment = BoxContainer.ALIGNMENT_CENTER
	_effects.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_effects.add_theme_constant_override("separation", 14)
	UiKit.place(_effects, Vector4(0.5, 1, 0.5, 1), Vector4(-300, -EFFECTS_FOOT, 300, -EFFECTS_FOOT))
	root.add_child(_effects)
	for ability: Ability in _player.abilities + [_player.dash]:
		if ability:
			_effects.add_child(EffectTimer.new(ability))

	# Dev mode (temporary): more powers than the loadout holds means every power is on a key.
	var dev_mode := _player.abilities.size() > Player.ABILITY_ACTIONS.size()
	_bar = HudBar.new(dev_mode)
	UiKit.place(_bar, Vector4(0, 0, 1, 1), Vector4.ZERO)
	root.add_child(_bar)
	# (The dash is locked until it's open.)
	_bar.put(HudBar.ROLL, _make_slot(_player.dodge, _bar.slot_size(HudBar.ROLL)), UiKit.key_name(Player.DODGE_ACTION))
	_bar.put(HudBar.DASH, _make_slot(_player.dash, _bar.slot_size(HudBar.DASH), SkillLibrary.DASH_SKILL), UiKit.key_name(Player.DASH_ACTION))
	_bar.put(HudBar.POTION, _make_potion_slot(_bar.slot_size(HudBar.POTION)), UiKit.key_name(Player.POTION_ACTION))
	_bar.put(HudBar.BAG, _make_bag_slot(_bar.slot_size(HudBar.BAG)), UiKit.key_name("inventory"))
	for i in _bar.power_count():
		var index := _bar.power_slot(i)
		var ability: Ability = _player.abilities[i] if i < _player.abilities.size() else null
		_bar.put(index, _make_slot(ability, _bar.slot_size(index)), _key_text(i))
	_show_special()

	var hint := UiKit.label("Esc: pause, settings, controls", 14, UiTheme.TEXT_MUTED, true)
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	UiKit.place(hint, Vector4(0.5, 1, 0.5, 1), Vector4(-200, -30, 200, -8))
	root.add_child(hint)

	# Dev mode (temporary): a tag under the level, so a dev run is never mistaken for a real one, and
	# its mute key in the hint (up there too: with every power on it the bar leaves it no room).
	if dev_mode:
		var tag := UiKit.badge("Dev mode", UiTheme.DANGER)
		UiKit.place(tag, Vector4(0, 0, 0, 0), Vector4(19, 86, 19, 86))
		root.add_child(tag)
		hint.text = "Esc: menu, M: sound"
		hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
		UiKit.place(hint, Vector4(0, 0, 0, 0), Vector4(22, 116, 260, 138))


## A line of text in the top right corner.
static func _counter(parent: VBoxContainer, color: Color, font_size: int) -> Label:
	var label := UiKit.title("", font_size, color, true)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	parent.add_child(label)
	return label


## Name of the key that fires a power slot.
static func _key_text(slot: int) -> String:
	var key := UiKit.key_name(Player.action_for(slot))
	# Dev mode (temporary): its last slots are on the minus and the equals key.
	return {"Minus": "-", "Equal": "=", "?": ""}.get(key, key)


## The weapon in hand has this special move, on this key.
func _show_special() -> void:
	if _special:
		_slots.erase(_special)
		_special.picture.queue_free()
	var index := _bar.special_slot()
	_special_key = UiKit.key_name(Player.SPECIAL_ACTION)
	var picture := _make_slot(_player.special, _bar.slot_size(index))
	_special = _slots.back()
	_bar.put(index, picture, _special_key)


## A power's slot: its picture, a cooldown sweep and the time left. Without a power it's empty, or shows in grey the
## one that's missing.
func _make_slot(ability: Ability, size: float, missing := "") -> PictureSlot:
	if ability == null:
		return UiKit.picture_slot(SkillLibrary.picture(missing) if missing != "" else null, size, Color.TRANSPARENT, false)
	var slot := Slot.new(ability, UiKit.picture_slot(ability.picture(), size))
	slot.sweep = CooldownSweep.new()
	slot.sweep.mouse_filter = Control.MOUSE_FILTER_IGNORE
	UiKit.fill(slot.sweep)
	slot.picture.cover.add_child(slot.sweep)
	slot.time_label = UiKit.title("", _text_size(24.0, size), UiTheme.TITLE, true)
	slot.time_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	slot.time_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	UiKit.fill(slot.time_label)
	slot.picture.add_child(slot.time_label)
	_slots.append(slot)
	return slot.picture


## Text on a slot follows its size.
static func _text_size(full: float, slot_size: float) -> int:
	return maxi(roundi(full * slot_size / SLOT_SIZE), MIN_TEXT)


## A number in a slot's lower right corner.
static func _count_label(slot_size: float, color: Color) -> Label:
	var label := UiKit.title("", _text_size(24.0, slot_size), color, true)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	label.grow_vertical = Control.GROW_DIRECTION_BEGIN
	UiKit.place(label, Vector4(0, 1, 1, 1), Vector4(0, 2, -6, 2))
	return label


## The potions and how many are left.
func _make_potion_slot(size: float) -> PictureSlot:
	_potion_slot = UiKit.picture_slot(UiKit.picture("potion"), size)
	_potion_label = _count_label(size, UiTheme.TITLE)
	_potion_slot.add_child(_potion_label)
	return _potion_slot


## The way to the inventory: the bag, which glows while boons wait to be picked in it.
func _make_bag_slot(size: float) -> PictureSlot:
	_bag_slot = UiKit.picture_slot(UiKit.picture("bag"), size)
	_boon_count = _count_label(size, UiTheme.EMBER_BRIGHT)
	_boon_count.visible = false
	_bag_slot.add_child(_boon_count)
	return _bag_slot


func _refresh_armor() -> void:
	var share := _player.armor / maxf(_player.max_armor, 1.0)
	var text := "%d / %d" % [ceili(_player.armor), roundi(_player.max_armor)]
	if _player.armor <= 0.0:
		text = "No armor" if _player.max_armor <= 0.0 else "Broken"
	_bar.armor.set_value(share, text)


func _refresh_potions() -> void:
	_potion_label.text = str(_player.potions)
	_potion_slot.set_learned(_player.potions > 0)


func _on_health_changed(_current: float, _maximum: float) -> void:
	_refresh_health()


func _on_player_damaged(amount: float) -> void:
	# Faint for scratches: in a crowd they come so often that the screen would never clear.
	_hurt_flash = clampf(0.08 + 2.0 * amount / maxf(_player.max_health, 1.0), _hurt_flash, 0.5)


func _refresh_health() -> void:
	var maximum := maxf(_player.max_health, 1.0)
	var text := "%d / %d" % [ceili(_player.health), roundi(_player.max_health)]
	if _player.shield > 0.0:
		text += "  +%d" % ceili(_player.shield)
	_bar.health.set_value(_player.health / maximum, text, _player.shield / maximum)


func _on_xp_changed(current: int, required: int, level: int) -> void:
	_xp_bar.value = float(current) / required
	_level_label.text = "Level %d" % level


## Run loot: gold, cores (secured / at risk) and the number of items in the bag.
func _on_loot_changed() -> void:
	var director := Game.director
	_gold_label.text = "%d gold" % director.gold
	var core_parts: Array[String] = []
	if director.secured_cores > 0:
		core_parts.append("%s safe" % UiKit.count_text(director.secured_cores, "core", "cores"))
	if director.run_cores > 0:
		core_parts.append("%s at risk" % UiKit.count_text(director.run_cores, "core", "cores"))
	_core_label.visible = not core_parts.is_empty()
	_core_label.text = ", ".join(core_parts)
	_bag_label.visible = not director.items.is_empty()
	_bag_label.text = "%d of %d items" % [director.items.size(), RunDirector.bag_size()]


func _on_announced(text: String) -> void:
	_announcement_text.text = text
	_announcement.modulate.a = 1.0
	if _announcement_tween:
		_announcement_tween.kill()
	_announcement_tween = create_tween()
	_announcement_tween.tween_interval(1.6)
	_announcement_tween.tween_property(_announcement, "modulate:a", 0.0, 0.6)


static func _format_cooldown(seconds: float) -> String:
	if seconds >= 10.0:
		return str(ceili(seconds))
	# Rounded up so an ability that isn't ready never shows "0.0".
	return "%.1f" % (ceilf(seconds * 10.0) / 10.0)
