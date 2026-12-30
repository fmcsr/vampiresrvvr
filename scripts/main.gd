extends Node3D
## Manages a run: timer, pausing, the inventory and its boon picks, and how the run ends (escape or
## failure). A level-up no longer stops the fight: its boon waits until the player opens the
## inventory (Tab) and picks it there. The result is applied to the profile; the result screen
## leads back to camp.

const HUB_SCENE := "res://scenes/hub.tscn"

@onready var player: Player = $Player
@onready var map: GameMap = $Map
@onready var director: RunDirector = $RunDirector
@onready var hud: Hud = $HUD
@onready var level_up_screen: LevelUpScreen = $LevelUpScreen
@onready var inventory_screen: InventoryScreen = $InventoryScreen
@onready var pause_screen: PauseScreen = $PauseScreen
@onready var game_over_screen: GameOverScreen = $GameOverScreen

var _paused_by_player := false
var _is_over := false
## Cast Again: the level whose boons have been swapped already.
var _swapped_at := 0


func _enter_tree() -> void:
	Game.reset()
	UiTheme.apply(get_tree())


func _ready() -> void:
	Profile.begin_run()
	Game.player = player
	Game.map = map
	player.put_at(map.start)
	Game.camera_rig = $CameraRig
	Game.camera_rig.snap_to_target()
	Game.world = $Dynamic
	Game.pickups = $Pickups
	Game.breakables = $Breakables
	Game.spawner = $EnemySpawner
	Game.spawner.arena_half_size = map.playable_half_size
	Game.director = director
	Picture.over(self, $WorldEnvironment)
	PowerFx.prepare()
	Game.pickups.prepare()
	Game.damage_numbers = DamageNumbers.new()
	add_child(Game.damage_numbers)
	var pointer := Pointer.new()
	pointer.player = player
	add_child(pointer)
	Audio.play_music("run")
	hud.setup(player)
	pause_screen.setup(player)
	inventory_screen.setup(player)
	inventory_screen.toggle_requested.connect(_on_inventory_toggle_requested)
	inventory_screen.boon_requested.connect(_on_boon_requested)
	player.leveled_up.connect(_on_player_leveled_up)
	player.died.connect(_on_player_died)
	director.run_ended.connect(_on_run_ended)
	level_up_screen.boon_chosen.connect(_on_boon_chosen)
	level_up_screen.swap_requested.connect(_on_swap_requested)
	pause_screen.toggle_requested.connect(_on_pause_toggle_requested)
	pause_screen.abandon_requested.connect(_on_abandon_requested)
	game_over_screen.continue_requested.connect(_on_continue_requested)
	if Profile.is_awake("head_start"):
		player.pending_boons += 1
	director.begin()
	Game.announce("Survive!")


func _physics_process(delta: float) -> void:
	if Game.still == null:
		Game.run_time += delta


func _unhandled_input(event: InputEvent) -> void:
	# Test shortcut: Shift+T fast-forwards time by 1 minute (debug builds only).
	var key := event as InputEventKey
	if OS.is_debug_build() and key and key.pressed and not key.echo and key.shift_pressed and key.physical_keycode == KEY_T:
		Game.run_time += 60.0
		Game.announce("Test: %s" % UiKit.format_time(Game.run_time))
		get_viewport().set_input_as_handled()
	# Dev mode (temporary): K puts the next kind of weapon in the hero's hand, L the first of the next family; both lie
	# out of the way of the hand that walks.
	elif Settings.dev_mode and key and key.pressed and not key.echo and key.physical_keycode in [KEY_K, KEY_L]:
		director.next_dev_weapon(key.physical_keycode == KEY_L)
		get_viewport().set_input_as_handled()
	# Dev mode (temporary): C goes through the camera's views.
	elif Settings.dev_mode and key and key.pressed and not key.echo and key.physical_keycode == KEY_C:
		Game.camera_rig.next_view()
		get_viewport().set_input_as_handled()


## The level-up's boon waits in the inventory; the HUD shows that one is ready.
func _on_player_leveled_up(_level: int) -> void:
	if inventory_screen.visible:
		inventory_screen.refresh()


## Tab opens the inventory (and pauses); Tab, Esc or a click beside it closes it again.
func _on_inventory_toggle_requested() -> void:
	if _is_over or level_up_screen.visible or _paused_by_player:
		return
	if inventory_screen.visible:
		inventory_screen.hide()
		Audio.play("ui_close")
	else:
		inventory_screen.open()
		Audio.play("ui_open")
	_refresh_pause()


## From the inventory: the oldest waiting level's boon cards.
func _on_boon_requested() -> void:
	if _is_over or player.pending_boons <= 0:
		return
	_offer_boons()
	_refresh_pause()


func _offer_boons() -> void:
	var shown_level := player.level - player.pending_boons + 1
	level_up_screen.open(BoonLibrary.roll_choices(player, 4 if Profile.is_awake("fourth_card") else 3), player, shown_level,
			Profile.is_awake("cast_again") and _swapped_at != shown_level)


## Cast Again: other boons instead of these, once a level.
func _on_swap_requested() -> void:
	_swapped_at = player.level - player.pending_boons + 1
	_offer_boons()


func _on_boon_chosen(boon_id: String) -> void:
	if _is_over:
		return
	player.add_boon(boon_id)
	player.pending_boons = maxi(player.pending_boons - 1, 0)
	level_up_screen.close()
	if inventory_screen.visible:
		inventory_screen.refresh()
	_refresh_pause()


func _on_player_died() -> void:
	director.end_run(false, "You died")


func _on_abandon_requested() -> void:
	director.end_run(false, "You withdrew")


func _on_run_ended(result: Dictionary) -> void:
	_is_over = true
	_paused_by_player = false
	Game.end_hit_stop()
	level_up_screen.close()
	inventory_screen.hide()
	pause_screen.hide()
	Audio.stop_loops()
	var summary := Profile.apply_run_result(result)
	game_over_screen.open(summary, Game.run_time, player.level, Game.kills)
	_refresh_pause()


func _on_pause_toggle_requested() -> void:
	if _is_over or level_up_screen.visible:
		return
	if inventory_screen.visible:
		_on_inventory_toggle_requested()
		return
	_paused_by_player = not _paused_by_player
	pause_screen.visible = _paused_by_player
	Audio.play("ui_open" if _paused_by_player else "ui_close")
	_refresh_pause()


func _on_continue_requested() -> void:
	get_tree().paused = false
	Engine.time_scale = 1.0
	get_tree().change_scene_to_file(HUB_SCENE)


func _refresh_pause() -> void:
	get_tree().paused = _paused_by_player or level_up_screen.visible or inventory_screen.visible or _is_over
