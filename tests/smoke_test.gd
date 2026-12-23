extends Node
## Automated smoke test: runs the main scene (or the camp), plays a scenario and checks the
## outcome. Exits with code 1 on failure; script errors also show up in Godot's output.
## Always run with --no-save so the real save file is never touched.
##
## From the project folder (G = Godot.app/Contents/MacOS/Godot):
##   G --headless --path . --fixed-fps 60 res://tests/smoke_test.tscn -- --no-save --scenario=<name>
## Scenarios:
##   systems     plays 4 minutes, uses every power, picks the first boon on each level-up (default);
##               also checks sounds, music, damage numbers and particles
##   death       stands still and dies → equipped gear is lost, then returns to camp
##   early_exit  kills the first boss and escapes through the early gate → gold, 1 core, item, XP
##   final_exit  kills every boss and escapes through the final gate → gold, 5 cores, items
##   timeout     kills the final boss but never reaches the gate → only the 3 secured cores remain
##   boss_view   watches one boss fight in its ring without killing the boss; --boss=0..2 picks
##               the boss (0 Grave Warden, 1 Blood Butcher, 2 Bone King, the default)
##   boss_arena  the boss ring: the horde gathers, the ring closes, guards can't be hurt and strike
##               when touched, the wall stops a dash, nothing spawns, and the ring crumbles into XP
##   hub         exercises profile and skill tree operations and shows every camp tab
##   powers      plays 30 s with loadout --set=A..F; the six sets cover all 24 options of the 12 powers
##   horde       one skeleton at a time: its swing can be stepped out of and lands after the
##               windup, ring spawns climb out of the ground first; a blow makes one flinch, a heavy one
##               makes it reel, a giant hardly feels a light one; each thing that kills them (steel, a
##               heavy blow, fire, ice, spirits, lightning) leaves its own kind of body, no more than
##               there's room for when sixty die at once, and all of it returns to the pools
##   controls    the keys and the mouse: the hero faces the mouse while it walks sideways, Shift does
##               nothing until Shadow Dash is learned, a roll to the side (Space) turns the hero into it
##               and slips through a skeleton without pushing or hurting it, no damage lands meanwhile,
##               the cooldown holds the next one, standing still it rolls back still facing the mouse,
##               running round a circle its sword arm hangs down whichever way it goes,
##               and a held left click goes through the chain of three strikes toward the mouse, the
##               third the hardest, hitting what's in front only; no weapon's strike goes behind the
##               hero, and the HUD's bar is the same on both sides
##   whirl       Whirlwind with each of the weapons: whatever the keys and the mouse do, the hero stands on
##               feet that neither slide nor turn while the weapon is gone from his hand and its blade goes
##               round him on a chain; all those around him are struck and thrown back, at most once a turn,
##               nobody out of its reach is, and then the weapon is whole again. Asked for in the middle of
##               a roll, it starts right after it; a roll breaks it off, a weapon worn meanwhile is in his
##               hand after it, Relentless March walks, a pause holds the chain still, and a hero who dies
##               whirling has his weapon back
##   map         the Ash Fortress as the game builds it from its layout: the start, exit sites,
##               colliders and lava; lava burns the character and the horde but not on a bridge;
##               spawns stay out of walls and lava; an enemy finds its way around the inner wall
##   dev         Dev mode (temporary): the dev save (unlimited gold, cores and skill points; the
##               real save comes back untouched), a hero that can't die, then every power at max
##               rank on its own key,
##               all keys held for a few seconds; the saved settings are left alone
##   fx          a power's look: one power (--power=<skill id>, fire_wave by default, or swing for
##               the Sword Swing alone, the left click held; --choice=a|b
##               for an option, --enhanced) used at a group of skeletons; checks that it was used,
##               hit and cleaned up after itself (Piercing Arrow at a line of them: it goes through
##               all of it). With --frames=/absolute/folder (windowed, best with
##               --fixed-fps 30) it saves every frame around it, for an animation
##   elite       the Hooded Stalker: it comes on time, steps through the shadows (unhurt and unseen
##               while hidden) and strikes the hero where the warning was, misses one who leaves the
##               warning, a hold breaks the strike, it drops gold, an item and XP, and it withdraws
##               without loot when a boss ring gathers
##   loot        what lies around to pick up: a soul gives its XP, gold heaps hop out and are picked
##               up as gold, a health globe waits on the ground until the hero is hurt and then heals
##               it, nothing beyond the pickup radius comes to the hero; a swing smashes an urn, a
##               blast smashes a crate, and a chest's lid swings open and coins hop out;
##               the armor (helmet, chest, boots) takes hits before health, shared out evenly; a found
##               helmet replaces a broken one, a weapon goes into the bag and can be worn from it; a
##               potion (H) heals after the drink, one found refills the flasks and a second one that
##               flew in with no room left lies down again; in the inventory, hovering an item compares
##               it with the worn one, a right click wears it, one dragged out lands by the hero and
##               stays there until the hero walks off and comes back
##   tour        the camera visits the fortress's spots (the start, a forge, a lava crack, a channel
##               bridge, a gate, the corner landmarks, a breach, a corner tower, the wall stairs, the
##               camp, the graveyard, the smithies, the battlefield) with no HUD; for screenshots
## The test aims the hero itself (the mouse is left alone). In the scenarios that fight (AUTOFIGHT) it
## plays the sword arm the way a player would: it aims at the nearest enemy, or something breakable,
## and holds the left click while one is in reach.
## For screenshots, drop --headless and append --screenshots=/absolute/folder/path
## (add --real-health to keep normal health so the HUD looks like a real run, --frames=/absolute/folder
## with --frames-from=<s> and --frames-to=<s> to save every frame of a stretch, and --time=<seconds>
## to start the systems or powers scenario later in the run, e.g. --time=170 for every enemy type).

const SYSTEMS_SECONDS := 240.0
const BOSS_VIEW_SECONDS := 26.0
## Enemies placed around the character before the boss_arena fight, more than the ring has places for.
const ARENA_HORDE := 120
const POWERS_SECONDS := 30.0
const HORDE_SECONDS := 40.0
## horde: what kills a skeleton (element, heavy), and whether its body then holds together.
const HORDE_DEATHS := [
	["steel", Enemy.Element.STEEL, false, true], ["heavy", Enemy.Element.STEEL, true, false],
	["fire", Enemy.Element.FIRE, false, true], ["ice", Enemy.Element.ICE, false, false],
	["spirit", Enemy.Element.SPIRIT, false, false], ["storm", Enemy.Element.STORM, false, false],
]
const HORDE_MASSACRE := 60
## controls: how long the hero takes to run once round its circle.
const CONTROLS_CIRCLE_SECONDS := 2.4
## whirl: how far its feet may slide (m) and turn (radians) while the hero whirls the chain.
const WHIRL_SLIDE := 0.05
const WHIRL_TURN := 0.12
const TIMEOUT_SECONDS := 1200.0
const STARTING_EQUIPMENT := 7
## The systems scenario opens the pause screen once at this time, for a screenshot of it.
const PAUSE_SHOT_TIME := 30.0
## XP that should reach the character level on an escape (the first level needs 400).
const TEST_RUN_XP := 450
## Loadouts for the powers scenario: {skill: option}; every power at rank 3 and enhanced.
## The six sets cover all 24 options of the 12 powers.
const POWER_SETS := {
	"A": {"whirlwind": "a", "soul_chain": "a", "earthquake_leap": "a", "sword_rain": "a"},
	"B": {"whirlwind": "b", "soul_chain": "b", "earthquake_leap": "b", "sword_rain": "b"},
	"C": {"fire_wave": "a", "shadow_dash": "a", "bone_shield": "a", "heavens_wrath": "a"},
	"D": {"fire_wave": "b", "shadow_dash": "b", "bone_shield": "b", "heavens_wrath": "b"},
	"E": {"frost_nova": "a", "war_cry": "a", "piercing_arrow": "a", "skyfall": "a"},
	"F": {"frost_nova": "b", "war_cry": "b", "piercing_arrow": "b", "skyfall": "b"},
}
## Dev mode (temporary): how long the dev scenario holds every key.
const DEV_SECONDS := 6.0
const MAP_SECONDS := 40.0
## Scenarios where the test swings at whatever is in reach, like a player would.
const AUTOFIGHT: Array[String] = ["systems", "death", "early_exit", "final_exit", "timeout", "boss_view", "boss_arena",
		"powers", "dev"]
## fx: the power is used this way at FX_CAST_TIME (s), aimed FX_AIM m out; frames are saved from
## FX_FRAMES_FROM until its look is over (FX_LENGTHS, s after the cast), and its effect must be gone
## FX_CLEANUP s after that.
const FX_DIRECTION := Vector3(0.8, 0.0, -0.6)
const FX_AIM := 6.5
const FX_CAST_TIME := 1.0
const FX_FRAMES_FROM := 0.9
const FX_CLEANUP := 1.5
const FX_LENGTHS := {"swing": 3.0, "fire_wave": 3.6, "whirlwind": 4.5, "soul_chain": 2.5, "frost_nova": 4.5, "shadow_dash": 2.5,
		"bone_shield": 7.5, "earthquake_leap": 3.5, "war_cry": 7.5, "heavens_wrath": 3.5, "sword_rain": 5.5,
		"skyfall": 5.5, "piercing_arrow": 2.5}
## Powers that deal no damage of their own.
const FX_HARMLESS: Array[String] = ["war_cry", "bone_shield"]
## tour: where the hero stands for each picture (Godot coordinates), and how many frames it waits
## there first (the fog and shadows settle).
const TOUR_SPOTS := {
	"start": Vector3(0.0, 0.0, 45.6), "forge": Vector3(-43.0, 0.0, 1.5), "lava_crack": Vector3(-36.0, 0.0, -24.0),
	"channel_bridge": Vector3(13.1, 0.0, -13.1), "inner_gate": Vector3(36.5, 0.0, 0.0), "keep": Vector3(0.0, 0.0, 6.0),
	"colossus": Vector3(38.0, 0.0, -36.0), "prison": Vector3(-38.0, 0.0, -40.0), "siege_engine": Vector3(40.0, 0.0, 44.0),
	"slag_heaps": Vector3(-41.0, 0.0, 42.0), "north_breach": Vector3(0.0, 0.0, -57.0),
	"corner_tower": Vector3(55.0, 0.0, -53.0), "wall_stairs": Vector3(-25.0, 0.0, -57.0),
	"camp": Vector3(-14.0, 0.0, 49.0), "graveyard": Vector3(-50.0, 0.0, -17.0), "smithies": Vector3(48.0, 0.0, -20.0),
	"battlefield": Vector3(-10.0, 0.0, -52.0),
}
const TOUR_WAIT := 45
## map: an enemy inside the inner wall and the character outside it, with the wall between them
## (22.5 degrees north of east, between two gates).
const MAP_WALL_ENEMY := Vector3(24.9, 0.0, -10.3)
const MAP_WALL_PLAYER := Vector3(32.8, 0.0, -13.6)
## The circle-walking scenarios turn this fast (rad/s): a circle of about 6.5 m that stays in the
## open courtyard around the start.
const WALK_TURN_RATE := 1.0

var _scenario := "systems"
var _power_set := "A"
## boss_view: which boss (index into the mini-bosses, then the final boss).
var _boss_index := 2
var _real_health := false
## Run time to start at (systems and powers scenarios); negative keeps the scenario's own.
var _start_time := -1.0
var _main: Node
## The camp scene (hub scenario); untyped because its script has no class_name.
var _hub
var _player: Player
var _level_up: LevelUpScreen
var _inventory: InventoryScreen
var _took_inventory_shot := false
var _game_over: GameOverScreen
var _result: Dictionary = {}
var _elapsed := 0.0
var _frames := 0
var _next_report := 0.0
var _peak_enemies := 0
var _peak_numbers := 0
var _level_up_frames := 0
var _finished := false
var _failures: Array[String] = []
var _started_usec := 0
var _screenshot_dir := ""
var _screenshot_times: Array[float] = []
var _took_level_up_shot := false
## The inventory's picture shows the worn weapon's tooltip: hovered one frame, taken the next.
var _inventory_hovered := false
var _took_channel_shot := false
var _portal_seen_at := -1.0
var _pause_shot_frames := -1
var _took_pause_shot := false
var _took_low_health_shot := false
var _horde_step := 0
var _horde_mark := 0.0
var _horde_health := 0.0
var _horde_enemy: Enemy
var _horde_ring: Array[Enemy] = []
var _horde_death := 0
var _horde_at := Vector3.ZERO
var _arena_step := 0
var _arena_mark := 0.0
var _arena_health := 0.0
var _arena_kills := 0
var _arena_guards: Array[Enemy] = []
## Damage the character took during the arrow volley.
var _arena_hits: Array[float] = []
var _controls_step := 0
var _controls_mark := 0.0
var _controls_start := Vector3.ZERO
var _controls_health := 0.0
## What each strike of the held left click dealt, in shares of the attack damage.
var _controls_blows: Array[float] = []
var _controls_enemy: Enemy
var _controls_enemy_at := Vector3.ZERO
var _controls_behind: Enemy
## The highest the sword hand came next to its shoulder (m), running every way.
var _controls_hand := -9.0
## The left click the test holds down.
var _attack_held := false
var _whirl_step := 0
var _whirl_mark := 0.0
## Which weapon it's on, those around the hero, and those too far away.
var _whirl_weapon := 0
var _whirl_near: Array[Enemy] = []
var _whirl_far: Array[Enemy] = []
## Where the hero was when he was told to, where he stood, how he faced and how his feet stood once the chain
## went round, and how far he, his facing and his feet have strayed since (m, radians; x: how far he slid to
## a stand); frames with the weapon where it shouldn't be.
var _whirl_start := Vector3.ZERO
var _whirl_stand := Vector3.ZERO
var _whirl_yaw := 0.0
var _whirl_feet: Array[Transform3D] = []
var _whirl_slid := 0.0
var _whirl_strayed := Vector4.ZERO
var _whirl_wrong := 0
var _whirl_turned := 0.0
var _whirl_seen := 0
var _map_step := 0
var _map_mark := 0.0
var _map_health := 0.0
var _map_enemy: Enemy
## Dev mode (temporary): the setting, profile loadout and skills before the dev scenario.
var _dev_mode_before := false
var _dev_loadout: Array[String] = []
var _dev_skills: Dictionary = {}
var _dev_frames := 0
## fx: the power, its option and upgrade, the frame folder and the progress.
var _fx_power := "fire_wave"
var _fx_choice := ""
var _fx_enhanced := false
var _frames_dir := ""
## Seconds into the scenario between which --frames saves every frame (any scenario but fx, which
## saves its power's look).
var _frames_from := 0.0
var _frames_to := 10.0
var _fx_step := 0
var _fx_start := Vector3.ZERO
var _fx_targets: Array[Enemy] = []
var _fx_frame := 0
var _loot_step := 0
var _loot_mark := 0.0
var _loot_xp := 0
var _loot_gold := 0
var _loot_chest: Node3D
var _loot_item: Item
var _loot_potions := 0
## The spare weapon in the bag, and where the hero stood before walking off from a dropped item.
var _loot_spare: Item
var _loot_spot := Vector3.ZERO
var _elite_step := 0
var _elite_mark := 0.0
var _elite_health := 0.0
var _elite_gold := 0
var _elite_items := 0
var _elite: Elite
var _tour_index := -1
var _tour_frames := 0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_started_usec = Time.get_ticks_usec()
	if Profile.persist:
		print("Run the smoke test with --no-save so it never touches the real save.")
		get_tree().quit(2)
		return
	# Tests are never heard: every sound still plays, into a muted master bus.
	Audio.silence(true)
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--screenshots="):
			_screenshot_dir = arg.trim_prefix("--screenshots=")
		elif arg.begins_with("--scenario="):
			_scenario = arg.trim_prefix("--scenario=")
		elif arg.begins_with("--set="):
			_power_set = arg.trim_prefix("--set=")
		elif arg == "--real-health":
			_real_health = true
		elif arg.begins_with("--time="):
			_start_time = float(arg.trim_prefix("--time="))
		elif arg.begins_with("--boss="):
			_boss_index = int(arg.trim_prefix("--boss="))
		elif arg.begins_with("--power="):
			_fx_power = arg.trim_prefix("--power=")
		elif arg == "--enhanced":
			_fx_enhanced = true
		elif arg.begins_with("--choice="):
			_fx_choice = arg.trim_prefix("--choice=")
		elif arg.begins_with("--frames="):
			_frames_dir = arg.trim_prefix("--frames=")
		elif arg.begins_with("--frames-from="):
			_frames_from = float(arg.trim_prefix("--frames-from="))
		elif arg.begins_with("--frames-to="):
			_frames_to = float(arg.trim_prefix("--frames-to="))
	print("Scenario: %s%s" % [_scenario, " (set %s)" % _power_set if _scenario == "powers" else ""])
	if _scenario == "hub":
		_start_hub_scenario()
		return
	if _scenario == "powers":
		_equip_power_set(POWER_SETS[_power_set])
	if _scenario == "fx":
		Profile.skills.clear()
		if _fx_power != "swing":
			Profile.skills[_fx_power] = {"rank": 1, "enhanced": _fx_enhanced, "choice": _fx_choice}
		Profile.loadout.assign(["" if SkillLibrary.is_dash(_fx_power) or _fx_power == "swing" else _fx_power, "", "", ""])
	if _scenario == "whirl":
		Profile.skills.clear()
		Profile.skills["whirlwind"] = {"rank": 1, "enhanced": false, "choice": ""}
		Profile.loadout.assign(["whirlwind", "", "", ""])
	# Dev mode (temporary)
	if _scenario == "dev":
		_start_dev_mode()
	_main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	add_child(_main)
	_player = _main.get_node("Player") as Player
	# The test aims the hero; the mouse (where there is one) is left alone.
	_player.aims_with_mouse = false
	_level_up = _main.get_node("LevelUpScreen") as LevelUpScreen
	_inventory = _main.get_node("InventoryScreen") as InventoryScreen
	_game_over = _main.get_node("GameOverScreen") as GameOverScreen
	Game.director.run_ended.connect(func(result: Dictionary) -> void: _result = result)
	match _scenario:
		"systems":
			_screenshot_times = [4.0, 62.0, 170.0]
		"death":
			return
		"early_exit":
			Game.run_time = Game.director.mini_boss_times[0] - 2.0
		"final_exit", "timeout":
			Game.run_time = Game.director.final_boss_time - 2.0
		"boss_view":
			_skip_to_boss(_boss_index)
			# The horde gathering, the boss rising, then the fight.
			_screenshot_times = [3.6, 6.2, 12.0, 20.0]
		"boss_arena":
			_skip_to_boss(0)
		"horde", "map":
			# Only the test's own enemies: no spawns, and the character neither moves nor attacks.
			Game.spawner.intensity = 0.0
			_player.set_physics_process(false)
		"controls", "whirl":
			# Only the test's own skeletons; the test plays the keys and the mouse.
			Game.spawner.intensity = 0.0
			# A pause stops the game here too (the test itself runs on).
			_main.process_mode = Node.PROCESS_MODE_PAUSABLE
		"tour":
			Game.spawner.intensity = 0.0
			_player.hold_swing(600.0)
			_main.hud.visible = false
		"loot":
			# Only the test's pickups: no spawns or siege waves, and the character stands still.
			Game.spawner.intensity = 0.0
			Game.spawner._next_wave_time = 1.0e9
			Game.spawner._next_elite_time = 1.0e9
			_player.hold_swing(600.0)
		"elite":
			# Only the elite: no spawns or siege waves, and the character stands still without swinging.
			Game.spawner.intensity = 0.0
			Game.spawner._next_wave_time = 1.0e9
			Game.run_time = Game.spawner.elite_first_time - 1.0
			_player.hold_swing(600.0)
		"fx":
			# Only the test's skeletons and Fire Wave: no spawns or swings. The frames show no HUD or
			# damage numbers, and a shield keeps the skeletons' hits from flashing the hero red.
			Game.spawner.intensity = 0.0
			if _fx_power != "swing":
				_player.hold_swing(60.0)
			_player.shield = 1.0e9
			if not _frames_dir.is_empty():
				_main.hud.visible = false
				Settings.damage_numbers = false
		"powers":
			Game.run_time = 120.0
			# A burst of frames to catch short effects (swing, spin, swords).
			_screenshot_times = [6.0, 6.1, 6.2, 6.3, 6.4, 14.0, 24.0]
			var equipped := _player.abilities.filter(func(ability: Ability) -> bool: return ability != null)
			var power_set: Dictionary = POWER_SETS[_power_set]
			var slotted := power_set.keys().filter(func(id: String) -> bool: return not SkillLibrary.is_dash(id))
			_expect(equipped.size() == slotted.size(), "every slotted power of the set was built for the run")
			var dash_learned := power_set.has(SkillLibrary.DASH_SKILL)
			_expect((_player.dash != null) == dash_learned and _player.dodge is Dodge,
					"Shadow Dash is on Shift exactly when the set learned it, and the roll is always on Space")
		# Dev mode (temporary)
		"dev":
			Game.run_time = 120.0
			_screenshot_times = [1.0, 4.0]
			_check_dev_abilities()
	if _start_time >= 0.0 and _scenario in ["systems", "powers"]:
		Game.run_time = _start_time
	# The character must not die outside the death scenario (and _physics_process() tops its health up
	# should it ever fall below half: lava burns a share of max health, and the bot walks blindly).
	if not _real_health:
		_player.base_max_health = 1000000.0
		_player._recalculate_stats()
		_player.heal(1000000.0)
	# Scenarios that check health break the armor first, so hits go straight to health (loot checks the armor).
	if _scenario in ["horde", "controls", "map", "boss_arena", "elite", "dev"]:
		for piece in _player.armor_pieces():
			piece.durability = 0.0
		_player.refresh_equipment()
	# The escapes pick up everything a boss drops on the way to the gate.
	if _scenario in ["early_exit", "final_exit"]:
		_player.base_pickup_radius = 60.0
		_player._recalculate_stats()
	if _scenario in ["early_exit", "timeout"]:
		_player.add_xp(TEST_RUN_XP)
	if _scenario in ["systems", "boss_view", "powers"]:
		for action in Player.ABILITY_ACTIONS:
			Input.action_press(action)
		Input.action_press(Player.DASH_ACTION)


func _physics_process(delta: float) -> void:
	if _finished:
		return
	if _scenario == "hub":
		_drive_hub()
		return
	if _game_over.visible:
		_on_run_over()
		return
	# A level-up's boon waits in the inventory: open it (Tab), ask for the boon, close it when done.
	if _player.pending_boons > 0 and not _level_up.visible and not _game_over.visible:
		if not _inventory.visible:
			_main._on_inventory_toggle_requested()
			return
		if not _took_inventory_shot:
			if not _inventory_hovered:
				_inventory_hovered = true
				# The weapon, on the doll's right: its tooltip opens over the bag and leaves the hero in view.
				var weapon := _inventory.slot_of(Profile.equipped.get("weapon"))
				if weapon:
					_inventory.show_tooltip(weapon)
				return
			_took_inventory_shot = true
			_screenshot("inventory")
			_inventory.hide_tooltip()
		_main._on_boon_requested()
		return
	if _inventory.visible and _player.pending_boons == 0 and not _level_up.visible:
		_main._on_inventory_toggle_requested()
		return
	if _level_up.visible:
		_level_up_frames += 1
		if _level_up_frames == 3 and not _took_level_up_shot:
			_took_level_up_shot = true
			_expect(_level_up.layer > _inventory.layer, "the boon cards show over the inventory they're picked from")
			_screenshot("level_up")
		if _level_up_frames >= 4:
			_level_up_frames = 0
			_level_up._lock_time = 0.0
			_level_up._choose(0)
		return
	if _pause_shot_frames >= 0:
		_drive_pause_shot()
		return
	_elapsed += delta
	if not _real_health and _scenario != "death" and _player.health < 0.5 * _player.max_health:
		_player.heal(_player.max_health)
	if _scenario in AUTOFIGHT:
		_autofight()
	match _scenario:
		"systems", "powers":
			_walk_in_circles()
		"early_exit", "final_exit":
			_drive_exit(_scenario == "final_exit")
		"timeout":
			_kill_bosses()
		"horde":
			_drive_horde()
		"boss_arena":
			_drive_boss_arena()
		"map":
			_drive_map()
		"controls":
			_drive_controls()
		"whirl":
			_drive_whirl()
		"fx":
			_drive_fx()
		"tour":
			_drive_tour()
		"elite":
			_drive_elite()
		"loot":
			_drive_loot()
		# Dev mode (temporary)
		"dev":
			_drive_dev()
	_peak_enemies = maxi(_peak_enemies, Game.enemies.size())
	_peak_numbers = maxi(_peak_numbers, Game.damage_numbers.active_count())
	if _elapsed >= _next_report:
		_next_report += 15.0
		print("[%s] enemies %d · kills %d · level %d · gold %d · physics %.2f ms" % [
				UiKit.format_time(Game.run_time), Game.enemies.size(), Game.kills, _player.level,
				Game.director.gold, Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0])
	if _scenario == "systems" and not _took_pause_shot and _elapsed >= PAUSE_SHOT_TIME:
		_main._on_pause_toggle_requested()
		_pause_shot_frames = 0
	if _scenario == "death" and not _took_low_health_shot and _player.health < 0.25 * _player.max_health:
		_took_low_health_shot = true
		_screenshot("low_health")
	if not _screenshot_times.is_empty() and _elapsed >= _screenshot_times[0]:
		_screenshot("t%05.1f" % _screenshot_times.pop_front())
	if _elapsed >= _time_limit():
		if _scenario in ["systems", "boss_view", "powers"]:
			if _scenario != "boss_view":
				_check_feedback()
			_finish("Time limit reached")
		else:
			_failures.append("The run did not end within %d s" % int(_time_limit()))
			_finish("Timed out")


## Sound and feel: every sound file loaded, the run music plays, damage numbers showed up and
## the setting clears them, and the particle pools exist.
func _check_feedback() -> void:
	var missing: Array[String] = []
	for id: String in Audio.SOUNDS:
		if Audio.variation_count(id) != int(Audio.SOUNDS[id].get("count", 1)):
			missing.append(id)
	_expect(missing.is_empty(), "every sound file loaded (missing: %s)" % ", ".join(missing))
	for track: String in Audio.MUSIC:
		_expect(ResourceLoader.exists(Audio.MUSIC[track]["path"]), "music file for the %s track" % track)
	_expect(Audio.music_track() == "run", "the run music is playing")
	_expect(_peak_numbers > 0, "damage numbers appeared")
	_expect(PowerFx.node().get_children().filter(func(child: Node) -> bool: return child is GPUParticles3D).size() > 0,
			"the effects' particle systems were built")
	Settings.set_value("damage_numbers", false)
	_expect(Game.damage_numbers.active_count() == 0, "turning damage numbers off clears them")
	Settings.set_value("damage_numbers", true)
	print("Feedback: up to %d damage numbers at once" % _peak_numbers)


## Pause screen: checks it pauses the game, takes a screenshot, then resumes.
func _drive_pause_shot() -> void:
	_pause_shot_frames += 1
	if _pause_shot_frames == 1:
		_expect(get_tree().paused and _main.pause_screen.visible, "the pause screen opens and pauses the game")
	elif _pause_shot_frames == 3:
		_screenshot("pause")
	elif _pause_shot_frames >= 4:
		_pause_shot_frames = -1
		_took_pause_shot = true
		if _main.pause_screen.visible:
			_main._on_pause_toggle_requested()


func _time_limit() -> float:
	match _scenario:
		"systems":
			return SYSTEMS_SECONDS
		"boss_view":
			return BOSS_VIEW_SECONDS
		"powers":
			return POWERS_SECONDS
		"horde":
			return HORDE_SECONDS
		"boss_arena":
			return BOSS_VIEW_SECONDS
		"map":
			return MAP_SECONDS
		"controls":
			return 15.0
		"whirl":
			return 40.0
		"fx":
			return FX_CAST_TIME + FX_LENGTHS[_fx_power] + FX_CLEANUP + 2.0
		"tour":
			return 120.0
		"elite":
			return 40.0
		"loot":
			return 40.0
	return TIMEOUT_SECONDS


func _walk_in_circles() -> void:
	var angle := _elapsed * WALK_TURN_RATE
	_set_axis("move_right", "move_left", cos(angle))
	_set_axis("move_down", "move_up", sin(angle))


## Kills bosses instantly; once the wanted gate opens, clears the swarm and puts the
## character in the gate.
func _drive_exit(wants_final: bool) -> void:
	_kill_bosses()
	var portal := Game.director.portal
	if portal == null or not portal.is_open() or portal.is_final != wants_final:
		return
	if _portal_seen_at < 0.0:
		_portal_seen_at = _elapsed
		print("Gate opened (%s), %.0f m away" % ["final" if portal.is_final else "early",
				portal.global_position.distance_to(_player.global_position)])
	# Keep the gate and compass on screen for a moment (for screenshots, and for the boss's drops to
	# come in), then move into the gate.
	if _elapsed - _portal_seen_at < 2.0:
		return
	if _player.global_position.distance_to(portal.global_position) > 0.5:
		_screenshot("portal_open")
		_player.global_position = portal.global_position
		_player.reset_physics_interpolation()
	for enemy in Game.enemies.duplicate():
		enemy.take_damage(1.0e9, Vector3.ZERO, false)
	if portal.progress > 0.5 and not _took_channel_shot:
		_took_channel_shot = true
		_screenshot("channel")


## One step at a time; each waits for the moment it checks.
func _drive_horde() -> void:
	var soldier: EnemyType = Game.spawner.enemy_types[0]
	var since := _elapsed - _horde_mark
	match _horde_step:
		0:
			_check_horde_models()
			_horde_enemy = _spawn_test_enemy(soldier, _player.global_position + Vector3(0.0, 0.0, 1.0))
			_horde_health = _player.health
			_horde_step = 1
		1:
			# In reach it starts a swing; the character steps away before it lands.
			if _horde_enemy._swing_left > 0.0:
				_screenshot("swing")
				_expect(_player.health == _horde_health, "no damage when a swing starts")
				_move_player(_player.global_position + Vector3(5.0, 0.0, 0.0))
				_horde_mark = _elapsed
				_horde_step = 2
		2:
			if since > soldier.attack_windup + 0.2:
				_expect(_player.health == _horde_health, "stepping out of reach avoids the swing")
				_horde_step = 3
		3:
			# It walks back into reach; standing still, the next swing lands after its windup.
			if _horde_enemy._hit_left > 0.0:
				_horde_mark = _elapsed
				_horde_step = 4
		4:
			if _player.health < _horde_health:
				print("Horde: the swing landed %.2f s after it started (windup %.2f s)" % [since, soldier.attack_windup])
				_expect(absf(since - soldier.attack_windup) <= 2.5 / 60.0, "the hit lands after the windup")
				_horde_enemy.take_damage(1.0e9)
				Game.spawner.spawn_ring(_player.global_position, 6, 3.0)
				_horde_ring.assign(Game.enemies.slice(-6))
				_horde_mark = _elapsed
				_horde_step = 5
			elif since > 1.0:
				_failures.append("The standing character was never hit")
				_finish("Horde: no hit")
		5:
			# Ring spawns climb out of the ground before they move.
			if since > 0.6:
				_screenshot("rising")
				_expect(_horde_ring.size() == 6 and _horde_ring.all(func(enemy: Enemy) -> bool: return enemy._rise_left > 0.0),
						"ring spawns are rising from the ground")
				_expect(_horde_ring.all(func(enemy: Enemy) -> bool: return enemy.get_real_velocity().length() < 0.01),
						"rising enemies don't move")
				_horde_step = 6
		6:
			if since > Enemy.RISE_TIME + 0.4:
				_expect(_horde_ring.any(func(enemy: Enemy) -> bool: return enemy.get_real_velocity().length() > 1.0),
						"risen enemies chase the character")
				for enemy in _horde_ring:
					enemy.vanish(false)
				# Two that come at the hero from afar: one is struck lightly, one hard.
				_horde_ring = [_spawn_test_enemy(soldier, _player.global_position + Vector3(-1.5, 0.0, 6.0)),
						_spawn_test_enemy(soldier, _player.global_position + Vector3(1.5, 0.0, 6.0)),
						_spawn_test_enemy(Game.spawner.enemy_types[2], _player.global_position + Vector3(0.0, 0.0, 8.0))]
				_horde_mark = _elapsed
				_horde_step = 7
		7:
			if since > 0.5:
				_horde_ring[0].take_damage(1.0, Vector3(0.0, 0.0, 1.0))
				_horde_ring[1].take_damage(1.0, Vector3(0.0, 0.0, 4.0), true, Color.WHITE, Enemy.Element.STEEL, true)
				_horde_ring[2].take_damage(1.0, Vector3(0.0, 0.0, 4.0))
				_expect(_horde_ring[0]._flinch_left > 0.0 and not _horde_ring[0].is_staggered(), "a blow makes a skeleton flinch")
				_expect(_horde_ring[1].is_staggered() and _horde_ring[1]._swing_left <= 0.0, "a heavy blow makes it reel")
				_expect(_horde_ring[2]._flinch_strength < 0.5 * _horde_ring[0]._flinch_strength, "a bone giant hardly feels a light blow")
				_horde_at = _horde_ring[1].global_position
				_horde_mark = _elapsed
				_horde_step = 8
		8:
			if since > 0.3 and since - 1.0 / 60.0 <= 0.3:
				_screenshot("stagger")
				_expect(_horde_ring[0].get_real_velocity().length() > 1.0, "one that flinches walks on")
				_expect(_horde_ring[1].global_position.z > _horde_at.z + 0.4, "one that reels is thrown back")
			if since > soldier.stagger_time + 0.15:
				_expect(not _horde_ring[1].is_staggered() and _horde_ring[1].get_real_velocity().z < -1.0, "it comes on again after that")
				for enemy in _horde_ring:
					enemy.vanish(false)
				_horde_step = 9
		9:
			# Each way to die, one after another.
			var way: Array = HORDE_DEATHS[_horde_death]
			_horde_enemy = _spawn_test_enemy(soldier, _player.global_position + Vector3(0.0, 0.0, 3.0))
			_horde_at = _horde_enemy.global_position
			_horde_enemy.take_damage(1.0e9, Vector3(0.0, 0.0, 6.0), true, Color.WHITE, way[1], way[2])
			_expect(not Game.enemies.has(_horde_enemy) and _horde_enemy.visible, "one killed by %s stands until its body falls" % way[0])
			_horde_mark = _elapsed
			_horde_step = 10
		10:
			if since > 0.5:
				_screenshot("death_%s" % HORDE_DEATHS[_horde_death][0])
				_check_body(HORDE_DEATHS[_horde_death], since)
				_horde_death += 1
				_horde_step = 9 if _horde_death < HORDE_DEATHS.size() else 11
		11:
			# So many at once that there isn't a body for each: the rest play their deaths.
			_horde_ring.clear()
			for i in HORDE_MASSACRE:
				var angle := TAU * i / HORDE_MASSACRE
				var point := _player.global_position + Vector3(cos(angle), 0.0, sin(angle)) * (4.0 + i % 5)
				_horde_ring.append(Game.spawner.spawn_one(Game.spawner.enemy_types[i % 3], point))
			for enemy in _horde_ring:
				enemy.take_damage(1.0e9, Vector3(3.0, 0.0, 0.0), true, Color.WHITE, Enemy.Element.STEEL, true)
			_horde_mark = _elapsed
			_horde_step = 12
		12:
			if since > 0.5 and since - 1.0 / 60.0 <= 0.5:
				_screenshot("massacre")
				var bodies := DeathFx.current.count()
				var acting := _horde_ring.filter(func(enemy: Enemy) -> bool: return enemy._dying_left > 0.0).size()
				print("Horde: %d died at once, %d bodies, %d deaths played" % [HORDE_MASSACRE, bodies, acting])
				_expect(bodies <= DeathFx.MAX_FALLEN and bodies >= DeathFx.MAX_FALLEN - 4, "as many bodies as there's room for")
				_expect(acting >= HORDE_MASSACRE - DeathFx.MAX_FALLEN, "the others play their deaths")
			if since > Ragdoll.LIE_TIME * 1.2 + Ragdoll.SINK_TIME + 0.3:
				_expect(DeathFx.current.count() == 0 and DeathFx.current._ghosts_up == 0, "the bodies sink and return to their pool")
				_expect(_horde_ring.all(_is_pooled), "everyone who died is back in the spawner's pools")
				_finish("Horde checks done")


func _is_pooled(enemy: Enemy) -> bool:
	return not enemy.visible and enemy.process_mode == Node.PROCESS_MODE_DISABLED and Game.spawner._pools[enemy.type].has(enemy)


## The body left by one of HORDE_DEATHS, since seconds after (about half a one).
func _check_body(way: Array, since: float) -> void:
	_expect(_is_pooled(_horde_enemy), "one killed by %s leaves its body and returns to the pool" % way[0])
	var body: Ragdoll
	for ragdoll in DeathFx.current._fallen():
		if body == null or ragdoll.age < body.age:
			body = ragdoll
	if not _expect(body != null and absf(body.age - since) < 0.25, "%s leaves a body" % way[0]):
		return
	_expect(body.is_joined == way[3], "a body killed by %s %s" % [way[0], "holds together" if way[3] else "comes apart"])
	match way[0]:
		"steel":
			_expect(body.middle().z > _horde_at.z + 0.5, "steel throws the body the way of the blow")
		"heavy":
			var spread := 0.0
			for piece in body._bodies:
				spread = maxf(spread, piece.global_position.distance_to(body.middle()))
			_expect(spread > 1.2, "a heavy blow scatters the bones (%.1f m)" % spread)
		"fire", "storm":
			_expect(body.mesh.get_instance_shader_parameter(&"charred") > 0.8, "%s burns it black" % way[0])
		"ice":
			_expect(body.mesh.get_instance_shader_parameter(&"frost") > 0.9, "ice freezes it")
		"spirit":
			_expect((body.mesh.get_instance_shader_parameter(&"aura") as Color).a > 0.0, "a spirit's light leaves its bones")
			_expect(DeathFx.current._ghosts_up == 1, "its ghost rises")


## Every horde type is drawn as one merged mesh (body and eyes) for each of its looks, the first with
## everything it has, and its pool was filled up front.
func _check_horde_models() -> void:
	for enemy_type in Game.spawner.enemy_types:
		var model := enemy_type.model.instantiate()
		_expect(model.find_child("Blades", true, false) != null, "%s holds its weapons" % enemy_type.display_name)
		var part_vertices := 0
		for part: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
			for surface in part.mesh.get_surface_count():
				part_vertices += part.mesh.surface_get_array_len(surface)
		model.free()
		for look in enemy_type.look_count():
			var mesh := enemy_type.get_mesh([], look)
			_expect(mesh.get_surface_count() == 2, "%s is one merged mesh with body and eyes (look %d)" % [enemy_type.display_name, look])
			var merged_vertices := 0
			for surface in mesh.get_surface_count():
				merged_vertices += mesh.surface_get_array_len(surface)
			_expect(merged_vertices == part_vertices if look == 0 else merged_vertices < part_vertices,
					"%s wears what its look %d says" % [enemy_type.display_name, look])
		_expect(Game.spawner._pools[enemy_type].size() >= enemy_type.prewarm_count, "%s pool was built up front" % enemy_type.display_name)


## tour: one spot after another; each picture is taken once the scene there has settled.
func _drive_tour() -> void:
	_tour_frames += 1
	if _tour_index >= 0 and _tour_frames < TOUR_WAIT:
		return
	var names := TOUR_SPOTS.keys()
	if _tour_index >= 0:
		_screenshot("tour_" + names[_tour_index])
	_tour_index += 1
	if _tour_index >= names.size():
		_finish("Tour of %d spots" % names.size())
		return
	_move_player(TOUR_SPOTS[names[_tour_index]])
	(_main.get_node("CameraRig") as CameraRig).snap_to_target()
	_tour_frames = 0


## fx: skeletons walk in, the power is used at them, then its effect must be gone.
func _drive_fx() -> void:
	match _fx_step:
		0:
			if _elapsed < 0.3:
				return
			# Six in front, four around (farther off for Soul Chain to pull in).
			var forward := FX_DIRECTION.normalized()
			var types := Game.spawner.enemy_types
			if _fx_power == "piercing_arrow":
				# Six in a line, frozen where they stand, and one on each side for the fan.
				for i in 8:
					var way := forward if i < 6 else forward.rotated(Vector3.UP, deg_to_rad(13.0 if i == 6 else -13.0))
					var standing := _spawn_test_enemy(types[0], _player.global_position + way * (2.6 + 1.5 * i if i < 6 else 7.0))
					standing.freeze(6.0)
					_fx_targets.append(standing)
				_fx_step = 1
				return
			for i in 10:
				var angle := deg_to_rad(lerpf(-30.0, 30.0, i / 5.0)) if i < 6 else deg_to_rad(90.0 * (i - 5) + 15.0)
				var distance := 3.0 + 3.2 * float((i * 5) % 8) / 7.0 if i < 6 else (6.5 if _fx_power == "soul_chain" else 3.0)
				var enemy_type := types[2] if i == 4 else types[i % 2]
				var at := _player.global_position + forward.rotated(Vector3.UP, angle) * distance
				_fx_targets.append(_spawn_test_enemy(enemy_type, at))
			_fx_step = 1
		1:
			if _elapsed < FX_CAST_TIME:
				return
			_player.aim_point = _player.global_position + FX_DIRECTION.normalized() * FX_AIM
			_fx_start = _player.global_position
			if _fx_power == "swing":
				_hold_attack(true)
				_fx_step = 2
				return
			var power: Ability = _player.dash if SkillLibrary.is_dash(_fx_power) else _player.abilities[0]
			_expect(power != null and power.skill_id == _fx_power and power.try_activate(), "%s is used" % _fx_power)
			_fx_step = 2
		2:
			if _elapsed < FX_CAST_TIME + FX_LENGTHS[_fx_power]:
				return
			# The swings stop, so the last one's trail can go before the clean-up check.
			_hold_attack(false)
			_player.hold_swing(60.0)
			if _fx_power == "shadow_dash":
				var way := _player.global_position - _fx_start
				_expect(way.length() > 3.0 and way.normalized().dot(FX_DIRECTION.normalized()) > 0.95,
						"Shadow Dash goes toward the mouse")
			var hurt := _fx_targets.filter(func(enemy: Enemy) -> bool: return enemy.health < enemy.max_health)
			_expect(hurt.size() >= 1 or _fx_power in FX_HARMLESS, "%s hits the skeletons (%d of %d)" % [
					_fx_power, hurt.size(), _fx_targets.size()])
			if _fx_power == "piercing_arrow":
				_check_arrow()
			_fx_step = 3
		3:
			if _elapsed < FX_CAST_TIME + FX_LENGTHS[_fx_power] + FX_CLEANUP:
				return
			var leftovers := PowerFx.node().get_children().filter(func(child: Node) -> bool:
					return not child is GPUParticles3D)
			_expect(leftovers.is_empty(), "%s's look cleans up after itself (left: %s)" % [_fx_power,
					", ".join(leftovers.map(func(child: Node) -> String: return child.get_class()))])
			_finish("%s look" % _fx_power)


## One arrow goes through the whole line, each enemy once; the fan's go to the sides; with Momentum the last
## one takes more than the first.
func _check_arrow() -> void:
	var taken := _fx_targets.map(func(enemy: Enemy) -> float: return enemy.max_health - enemy.health)
	print("Piercing Arrow (%s): damage down the line %s, to the sides %s" % [_fx_choice, taken.slice(0, 6), taken.slice(6)])
	_expect(taken.slice(0, 6).all(func(amount: float) -> bool: return amount > 0.0), "the arrow goes through all six in its line")
	var sides: bool = taken[6] > 0.0 and taken[7] > 0.0
	_expect(sides if _fx_choice == "a" else (taken[6] == 0.0 and taken[7] == 0.0),
			"the fan's arrows go to the sides, and only the fan's")
	if _fx_choice == "b":
		_expect(taken[5] > taken[0] * 1.4, "each enemy it goes through makes it hit the next harder")
	else:
		_expect(absf(taken[5] - taken[0]) < 0.5, "it hits the last as hard as the first, once")


## --frames: every frame in a stretch of the scenario (fx: from FX_FRAMES_FROM until the power's look
## is over; others: --frames-from to --frames-to s), for an animation.
func _process(_delta: float) -> void:
	if _frames_dir.is_empty() or _finished or DisplayServer.get_name() == "headless":
		return
	var from := FX_FRAMES_FROM if _scenario == "fx" else _frames_from
	var to: float = FX_CAST_TIME + FX_LENGTHS[_fx_power] if _scenario == "fx" else _frames_to
	if _elapsed >= from and _elapsed <= to:
		get_viewport().get_texture().get_image().save_png(_frames_dir.path_join("frame_%03d.png" % _fx_frame))
		_fx_frame += 1


## controls: one step at a time; each waits for the moment it checks. The mouse points north
## (-Z) throughout.
func _drive_controls() -> void:
	var since := _elapsed - _controls_mark
	var here := _player.global_position
	var north := Vector3.FORWARD
	_player.aim_point = here + north * 6.0
	match _controls_step:
		0:
			if _elapsed < 0.5:
				return
			_expect(_player.dodge is Dodge and _player.dash == null, "a hero without Shadow Dash has the roll on Space and nothing on Shift")
			# Walking east with the mouse to the north; Shift held does nothing yet.
			_controls_start = here
			_set_axis("move_right", "move_left", 1.0)
			Input.action_press(Player.DASH_ACTION)
			_controls_mark = _elapsed
			_controls_step = 1
		1:
			if since >= 0.5:
				Input.action_release(Player.DASH_ACTION)
				_screenshot("strafe")
				_expect(here.x > _controls_start.x + 2.0 and absf(here.z - _controls_start.z) < 0.2 and not _player.is_dashing(),
						"the hero walks east and Shift doesn't dash")
				_expect(absf(angle_difference(_player.facing_yaw(), Player._yaw_towards(north))) < 0.1,
						"walking sideways, the hero keeps facing the mouse")
				_expect(_player.animator.way().x > 0.95, "running sideways, the legs step the way the hero goes")
				# A frozen skeleton in the way, then a roll east: to the side of where the hero faces.
				_controls_enemy = _spawn_test_enemy(Game.spawner.enemy_types[0], here + Vector3(1.8, 0.0, 0.0))
				_controls_enemy.freeze(6.0)
				_controls_enemy_at = _controls_enemy.global_position
				_controls_health = _player.health
				Input.action_press(Player.DODGE_ACTION)
				_controls_mark = _elapsed
				_controls_step = 2
		2:
			if _player.is_dashing():
				Input.action_release(Player.DODGE_ACTION)
				_controls_start = here
				_player.take_damage(25.0)
				_expect(_player.health == _controls_health, "no damage lands during the roll")
				_controls_mark = _elapsed
				_controls_step = 3
			elif since > 0.5:
				_failures.append("The roll never started")
				_finish("Controls: no roll")
		3:
			if since >= 0.15:
				_screenshot("roll_side")
				_expect(_player.is_dashing() and absf(angle_difference(_player.facing_yaw(), Player._yaw_towards(Vector3.RIGHT))) < 0.2,
						"rolling to the side, the hero turns into the roll")
				_controls_step = 4
		4:
			if not _player.is_dashing():
				var rolled := here.x - _controls_start.x
				print("Roll: %.2f m east, through a skeleton" % rolled)
				_expect(rolled > 3.3 and rolled < 4.4, "the roll covers about 4 m")
				_expect(_controls_enemy.health == _controls_enemy.max_health, "the roll doesn't hurt the skeleton it slips through")
				_expect(_controls_enemy.global_position.distance_to(_controls_enemy_at) < 0.05, "the roll doesn't push the skeleton")
				_expect(_player.dodge.cooldown_left > 0.4, "the roll waits for its cooldown")
				_controls_step = 5
		5:
			if since >= 0.6:
				_set_axis("move_right", "move_left", 0.0)
				_expect(absf(angle_difference(_player.facing_yaw(), Player._yaw_towards(north))) < 0.2,
						"after the roll, the hero faces the mouse again")
				_controls_start = here
				Input.action_press(Player.DODGE_ACTION)
				_controls_mark = _elapsed
				_controls_step = 6
		6:
			if since >= 0.3:
				Input.action_release(Player.DODGE_ACTION)
				_expect(here.distance_to(_controls_start) < 0.05, "no second roll before the cooldown ends")
				_controls_mark = _elapsed
				_controls_step = 7
		7:
			# Standing still, once the roll is ready again: it goes back, away from the mouse.
			if _player.dodge.cooldown_left <= 0.0 and since >= 0.2:
				_controls_start = here
				Input.action_press(Player.DODGE_ACTION)
				_controls_mark = _elapsed
				_controls_step = 8
		8:
			if since >= 0.15:
				Input.action_release(Player.DODGE_ACTION)
				_screenshot("roll_back")
				_expect(_player.is_dashing() and absf(angle_difference(_player.facing_yaw(), Player._yaw_towards(north))) < 0.2,
						"rolling back, the hero keeps facing the mouse")
				_controls_step = 9
		9:
			if not _player.is_dashing():
				var way := here - _controls_start
				_expect(way.length() > 3.3 and way.normalized().dot(-north) > 0.95,
						"standing still, the roll goes back, away from the mouse (%.1f m)" % way.length())
				# Walking back, away from the mouse: a backpedal.
				_set_axis("move_down", "move_up", 1.0)
				_controls_start = here
				_controls_mark = _elapsed
				_controls_step = 91
		91:
			if since >= 0.5:
				_screenshot("backpedal")
				_set_axis("move_down", "move_up", 0.0)
				_expect((here - _controls_start).dot(-north) > 2.0 and _player.animator.way().y < -0.95
						and absf(angle_difference(_player.facing_yaw(), Player._yaw_towards(north))) < 0.1,
						"walking away from the mouse, the hero backpedals, still facing it")
				_controls_mark = _elapsed
				_controls_step = 92
		92:
			# Running once round a small circle, the mouse still to the north: every way it can run, the ones
			# between two clips too.
			var turn := TAU * since / CONTROLS_CIRCLE_SECONDS
			_set_axis("move_right", "move_left", sin(turn))
			_set_axis("move_down", "move_up", cos(turn))
			if since > 0.2:
				var skeleton := _player.find_children("*", "Skeleton3D", true, false)[0] as Skeleton3D
				var shoulder := skeleton.get_bone_global_pose(skeleton.find_bone("upperarm_r")).origin
				var hand := skeleton.get_bone_global_pose(skeleton.find_bone("hand_r")).origin
				_controls_hand = maxf(_controls_hand, hand.y - shoulder.y)
			if since >= CONTROLS_CIRCLE_SECONDS:
				_set_axis("move_right", "move_left", 0.0)
				_set_axis("move_down", "move_up", 0.0)
				print("Controls: running every way, the sword hand stays %.2f m below the shoulder" % -_controls_hand)
				_expect(_controls_hand < -0.2, "whichever way the hero runs, its sword arm hangs down instead of flying out to the side")
				# A skeleton in front (toward the mouse) and one behind; the left click is held.
				_controls_enemy = _spawn_test_enemy(Game.spawner.enemy_types[0], here + north * 1.6)
				_controls_enemy.freeze(6.0)
				_controls_behind = _spawn_test_enemy(Game.spawner.enemy_types[0], here - north * 1.6)
				_controls_behind.freeze(6.0)
				_controls_health = 0.0
				_hold_attack(true)
				_controls_mark = _elapsed
				_controls_step = 10
		10:
			# (The roll holds the swing a moment longer while the hero gets back up.)
			var taken := _controls_enemy.max_health - _controls_enemy.health
			if taken > _controls_health + 0.01:
				_controls_blows.append((taken - _controls_health) / _player.attack_damage)
				# (Kept in reach: a finisher drives it out of it.)
				_controls_enemy._knockback = Vector3.ZERO
				_controls_health = taken
			if _controls_blows.size() >= 4 or since >= 5.0:
				_screenshot("swing")
				_hold_attack(false)
				print("Controls: the strikes dealt %s of the attack damage, in %.1f s" % [
						", ".join(_controls_blows.map(func(blow: float) -> String: return "%.2f" % blow)), since])
				_expect(_controls_blows.size() >= 4 and is_equal_approx(_controls_blows[0], _controls_blows[1])
						and _controls_blows[2] > _controls_blows[0] * 1.5 and is_equal_approx(_controls_blows[3], _controls_blows[0]),
						"a held left click strikes twice, then finishes harder, and starts over")
				_expect(_controls_behind.health == _controls_behind.max_health, "the swing goes toward the mouse, missing what's behind")
				_controls_mark = _elapsed
				_controls_step = 11
		11:
			if since >= 1.0:
				var taken := _controls_enemy.max_health - _controls_enemy.health
				_expect(taken <= _controls_health + _player.attack_damage + 0.5, "letting go of the button stops the swings")
				_check_strikes()
				_check_bar()
				# A dagger swings faster than the sword and reaches less far.
				var sword: Item = Profile.equipped.get("weapon")
				var dagger := ItemGenerator.roll(Item.Rarity.COMMON, "weapon")
				dagger.base = "Dagger"
				Profile.wear("weapon", dagger)
				_player.refresh_equipment()
				_player._attack_timer = 0.0
				_player.swing(north)
				var quick := _player._attack_timer
				var short := _player.swing_reach()
				var held := _player._body.find_child("Sword", true, false) as MeshInstance3D
				_expect(held != null and held.mesh == PropLook.item_mesh("Dagger"), "the hero holds the dagger it wears")
				Profile.wear("weapon", sword)
				_player.refresh_equipment()
				_expect(held != null and held.mesh == PropLook.item_mesh(sword.base if sword else "Sword"),
						"the hero holds the sword again once it's worn again")
				_player._attack_timer = 0.0
				_player.swing(north)
				_expect(quick < _player._attack_timer * 0.8 and short < _player.swing_reach() * 0.9,
						"a dagger swings faster than the sword and reaches less far")
				_check_worn_looks()
				_finish("Controls checks done")


## Every weapon strikes ahead: when a strike lands, the blade is in front of the hero, and it never swings on
## behind it.
func _check_strikes() -> void:
	var behind: Array[String] = []
	for strike: StringName in StrikeMoves.ALL:
		var move: Dictionary = StrikeMoves.ALL[strike]
		var tips: PackedVector3Array = move["outer"]
		var lands := clampf(inverse_lerp(float(move["from"]), float(move["to"]), float(move["hit"])), 0.0, 1.0)
		var landing := tips[roundi(lands * (tips.size() - 1))]
		var last := tips[tips.size() - 1]
		# (The model faces +Z.)
		if absf(atan2(landing.x, landing.z)) > deg_to_rad(60.0) or absf(atan2(last.x, last.z)) > deg_to_rad(125.0):
			behind.append(strike)
	_expect(behind.is_empty(), "every strike lands in front of the hero and ends before going behind it (not: %s)" % ", ".join(behind))


## whirl: one step at a time; each waits for the moment it checks.
func _drive_whirl() -> void:
	var since := _elapsed - _whirl_mark
	var here := _player.global_position
	var power := _player.abilities[0]
	var weapons: Array = ItemGenerator.BASES.weapon
	# The mouse runs round the hero all the while.
	_player.aim_point = here + Vector3.FORWARD.rotated(Vector3.UP, _elapsed * 2.3) * 6.0
	match _whirl_step:
		0:
			if _elapsed < 0.5:
				return
			# Eight around the hero, near and far, and four out of the chain's reach; ice holds them all.
			_wear_weapon(weapons[_whirl_weapon])
			for enemy in _whirl_near + _whirl_far:
				enemy.vanish(false)
			_whirl_near.clear()
			_whirl_far.clear()
			for i in 12:
				var away := Vector3.RIGHT.rotated(Vector3.UP, TAU * (i / 8.0 if i < 8 else (i - 7.5) / 4.0))
				var enemy := _spawn_test_enemy(Game.spawner.enemy_types[0], here + away * ([1.5, 3.8, 2.3, 3.1][i % 4] if i < 8 else 6.2))
				enemy.freeze(20.0)
				(_whirl_near if i < 8 else _whirl_far).append(enemy)
			_start_whirl()
			_whirl_step = 1
		1:
			if since > 0.05:
				Input.action_release(Player.action_for(0))
			if _player.is_whirling():
				_watch_whirl()
				if _whirl_weapon == 0 and _whirl_seen == 40:
					_screenshot("whirl")
				return
			if since < 0.2:
				return
			_check_whirl(weapons[_whirl_weapon])
			_whirl_weapon += 1
			_whirl_mark = _elapsed
			_whirl_step = 0 if _whirl_weapon < weapons.size() else 2
		2:
			# Asked for in the middle of a roll: it waits for the feet to be back on the ground.
			if since < 0.5:
				return
			power.cooldown_left = 0.0
			Input.action_press(Player.DODGE_ACTION)
			_whirl_mark = _elapsed
			_whirl_step = 3
		3:
			if since < 0.2:
				return
			Input.action_release(Player.DODGE_ACTION)
			_expect(_player.is_dashing(), "the hero is rolling")
			_player.abilities[0].try_activate()
			_expect(not _player.is_whirling() and power.cooldown_left <= 0.0, "there's no whirling the chain in the middle of a roll")
			_whirl_mark = _elapsed
			_whirl_step = 4
		4:
			if _player.is_dashing():
				return
			if since < 0.45:
				if _player.is_whirling():
					_whirl_mark = _elapsed
					_whirl_step = 5
				return
			_expect(false, "asked for during a roll, the whirl starts right after it")
			_finish("Whirl: it never started after the roll")
		5:
			# Another weapon worn while the chain goes round, then a roll.
			if since >= 0.7 and since - get_physics_process_delta_time() < 0.7:
				_wear_weapon("Axe")
			if since < 0.9:
				return
			_expect(_player.is_whirling() and not _held_weapon().visible, "a weapon worn while the chain goes round waits for it")
			_player.dodge.cooldown_left = 0.0
			Input.action_press(Player.DODGE_ACTION)
			_whirl_mark = _elapsed
			_whirl_step = 6
		6:
			if since < 0.1:
				return
			Input.action_release(Player.DODGE_ACTION)
			_expect(_player.is_dashing() and not _player.is_whirling(), "a roll breaks the whirl off")
			_expect_whole("Axe", "after the roll")
			_whirl_mark = _elapsed
			_whirl_step = 7
		7:
			# Relentless March: the hero walks while the chain goes round.
			if since < 0.6:
				return
			power.choice = "a"
			_wear_weapon("Sword")
			_start_whirl()
			_whirl_step = 8
		8:
			if since < 1.5:
				return
			Input.action_release(Player.action_for(0))
			var walked := here.x - _whirl_start.x
			print("Whirl: Relentless March walks %.1f m in 1.5 s" % walked)
			_expect(_player.is_whirling() and walked > 2.0 and _player.animator.way().length() > 0.9, "Relentless March walks while the chain goes round")
			_set_axis("move_right", "move_left", 0.0)
			# Paused, the chain hangs where it is, and goes on from there.
			_main._on_pause_toggle_requested()
			_whirl_turned = _player._whirl.turned
			_whirl_mark = _elapsed
			_whirl_step = 9
		9:
			if since < 0.4:
				return
			_expect(get_tree().paused and _player.is_whirling() and is_equal_approx(_player._whirl.turned, _whirl_turned), "the chain hangs still while the game is paused")
			_main._on_pause_toggle_requested()
			_whirl_mark = _elapsed
			_whirl_step = 10
		10:
			if since < 0.1 or (_player.is_whirling() and since < 3.0):
				return
			_expect_whole("Sword", "after a pause in the middle of it")
			_expect(is_equal_approx(_player.modifier(Player.Modifier.MOVE_SPEED), 1.0), "nothing slows the hero once the chain is gone")
			_start_whirl()
			_whirl_step = 11
		11:
			if since < 0.8:
				return
			Input.action_release(Player.action_for(0))
			_set_axis("move_right", "move_left", 0.0)
			_expect(_player.is_whirling(), "the chain goes round once more")
			# Death: the weapon is back in the hand that falls.
			_player.immortal = false
			_player.take_damage(1.0e9)
			_player.take_damage(1.0e9)
			_expect(_player.health <= 0.0 and not _player.is_whirling() and _player.animator.held_clip() == &"Death", "a hero who dies whirling falls")
			_whirl_step = 12
			_expect_whole("Sword", "in a dead hero's hand")
			_finish("Whirl checks done")


## Uses the power, moving east meanwhile (or trying to).
func _start_whirl() -> void:
	_player.abilities[0].cooldown_left = 0.0
	_whirl_start = _player.global_position
	_whirl_feet.clear()
	_whirl_slid = 0.0
	_whirl_strayed = Vector4.ZERO
	_whirl_wrong = 0
	_whirl_seen = 0
	Input.action_press(Player.action_for(0))
	_set_axis("move_right", "move_left", 1.0)
	_whirl_mark = _elapsed


func _wear_weapon(base: String) -> void:
	var weapon := ItemGenerator.roll(Item.Rarity.COMMON, "weapon")
	weapon.base = base
	Profile.wear("weapon", weapon)
	_player.refresh_equipment()


func _held_weapon() -> MeshInstance3D:
	return _player._body.find_child("Sword", true, false) as MeshInstance3D


## Every frame the chain goes round: the hero's place, facing and feet, and where the weapon is.
func _watch_whirl() -> void:
	var chain := _player._whirl
	var skeleton := chain._skeleton
	var here := _player.global_position
	_whirl_seen += 1
	if _held_weapon().visible == chain.is_out or chain._hilt.visible != chain.is_out:
		_whirl_wrong += 1
	if _player.animator.held_clip() == &"Spin_Start" or chain.is_reeling:
		_whirl_slid = maxf(_whirl_slid, _whirl_start.distance_to(here))
		return
	var feet: Array[Transform3D] = []
	for bone: String in ["foot_l", "foot_r"]:
		feet.append((skeleton.global_transform * skeleton.get_bone_global_pose(skeleton.find_bone(bone))).orthonormalized())
	if _whirl_feet.is_empty():
		_whirl_feet = feet
		_whirl_stand = here
		_whirl_yaw = _player.facing_yaw()
	_whirl_strayed.x = maxf(_whirl_strayed.x, _whirl_stand.distance_to(here))
	_whirl_strayed.y = maxf(_whirl_strayed.y, absf(angle_difference(_whirl_yaw, _player.facing_yaw())))
	for i in 2:
		_whirl_strayed.z = maxf(_whirl_strayed.z, feet[i].origin.distance_to(_whirl_feet[i].origin))
		_whirl_strayed.w = maxf(_whirl_strayed.w, feet[i].basis.get_rotation_quaternion().angle_to(_whirl_feet[i].basis.get_rotation_quaternion()))


## The whirl is over: he stood, everyone in reach was struck once a turn and thrown back, and the weapon is whole.
func _check_whirl(weapon: String) -> void:
	Input.action_release(Player.action_for(0))
	_set_axis("move_right", "move_left", 0.0)
	var power := _player.abilities[0]
	var blow: float = power.damage * power.damage_scale()
	var struck := _whirl_near.map(func(enemy: Enemy) -> float: return (enemy.max_health - enemy.health) / blow)
	var nearest := 9.0
	for enemy in _whirl_near:
		nearest = minf(nearest, enemy.global_position.distance_to(_whirl_stand))
	print("Whirl (%s): %d frames; slid %.2f m to a stand, then strayed %.3f m, facing %.3f, feet %.3f m and %.3f radians; struck %s turns' worth; nearest %.1f m" % [
			weapon, _whirl_seen, _whirl_slid, _whirl_strayed.x, _whirl_strayed.y, _whirl_strayed.z, _whirl_strayed.w,
			", ".join(struck.map(func(blows: float) -> String: return "%.1f" % blows)), nearest])
	_expect(_whirl_seen > 120 and _whirl_slid < 0.5 and _whirl_strayed.x < 0.01 and _whirl_strayed.y < 0.05,
			"the hero stands and faces one way while the chain goes round")
	_expect(_whirl_strayed.z < WHIRL_SLIDE and _whirl_strayed.w < WHIRL_TURN, "his feet neither slide nor turn")
	_expect(_whirl_wrong == 0, "the weapon is gone from his hand while it's a chain, and only then (%d frames wrong)" % _whirl_wrong)
	# (Ice keeps them where the chain throws them: some are out of its reach before the last turn.)
	# Besides the turns there's the throw before them and the lash after them.
	_expect(struck.min() >= 2.0 and struck.max() <= power.turns + 3.01, "all those around him are struck, once a turn at most")
	_expect(_whirl_far.all(func(enemy: Enemy) -> bool: return enemy.health == enemy.max_health), "nobody out of the chain's reach is")
	_expect(nearest > 2.8, "the chain throws them back")
	_expect_whole(weapon, "after the whirl")


## The hero holds the weapon he wears, whole, and nothing is left of the chain.
func _expect_whole(weapon: String, when: String) -> void:
	var held := _held_weapon()
	var left := _player.find_children("*", "ChainBlade", true, false).filter(func(chain: Node) -> bool: return not chain.is_queued_for_deletion())
	var hilts := _player.find_children("ChainHilt*", "", true, false).filter(func(hilt: Node3D) -> bool: return hilt.visible)
	_expect(held.visible and held.mesh == PropLook.item_mesh(weapon) and left.is_empty() and hilts.is_empty(), "%s the %s is whole in his hand" % [when, weapon])


## The HUD's bar: both layouts are the same on either side of the middle, and it stands in the screen's middle.
func _check_bar() -> void:
	for piece: String in [HudBar.RUN, HudBar.DEV]:
		var bar := HudBar.new(piece)
		var uneven := absf(bar.health.position.x + bar.armor.position.x + bar.armor.size.x - bar.size.x) > 0.6 \
				or bar.health.position.y != bar.armor.position.y or bar.health.size != bar.armor.size
		for i in bar.slot_count():
			var here := bar.slot_rect(i)
			var there := bar.slot_rect(bar.slot_count() - 1 - i)
			uneven = uneven or absf(here.get_center().x + there.get_center().x - bar.size.x) > 0.6 \
					or absf(here.position.y - there.position.y) > 0.6 or here.size != there.size
		_expect(not uneven, "the HUD's bar (%s) is the same on both sides" % piece)
		bar.free()
	var shown: HudBar = _main.hud._bar
	_expect(absf(shown.get_global_rect().get_center().x - shown.get_viewport_rect().get_center().x) < 1.0,
			"the bar stands in the middle of the screen")
	_expect(shown.power_count() == Player.ABILITY_ACTIONS.size(), "the bar has a slot for every power key")


## The gear worn shows on the hero: every piece HeroLook.WORN names is in the model, every kind of item
## has a model, an icon and a look of its own, and each kind of helmet, chest armor, gloves, boots and
## cloak shows its own pieces and hides the rest of its slot's.
func _check_worn_looks() -> void:
	var body := _player._body
	var missing: Array[String] = []
	for slot: String in HeroLook.WORN:
		for base: String in HeroLook.WORN[slot]:
			for mesh_name: String in HeroLook.WORN[slot][base]:
				if body.find_child(mesh_name, true, false) == null and not mesh_name in missing:
					missing.append(mesh_name)
	_expect(missing.is_empty(), "every piece of every look is in the hero model (missing: %s)" % ", ".join(missing))
	var plain: Array[String] = []
	for slot: String in ItemGenerator.BASES:
		var seen := {}
		for base: String in ItemGenerator.BASES[slot]:
			var named := base.to_lower()
			if not ResourceLoader.exists(PropLook.ITEM_MODEL % named) or not ResourceLoader.exists(Item.ICON_PATH % named):
				plain.append(base)
			if HeroLook.WORN.has(slot):
				var parts := str(HeroLook.WORN[slot].get(base, ""))
				if parts == "" or seen.has(parts):
					plain.append("%s's look" % base)
				seen[parts] = true
		_expect(ItemGenerator.BASIC_BASES[slot] in ItemGenerator.BASES[slot], "the free kit has a %s" % slot)
	_expect(plain.is_empty(), "every kind of item has a model, an icon and a look of its own (not: %s)" % ", ".join(plain))
	# With nothing else worn, so nothing covers anything.
	var worn_before := Profile.equipped.duplicate()
	for slot: String in HeroLook.WORN:
		Profile.wear(slot, null)
	var wrong: Array[String] = []
	for slot: String in HeroLook.WORN:
		for base: String in HeroLook.WORN[slot]:
			var item: Item = null
			if base != "":
				item = ItemGenerator.roll(Item.Rarity.MAGIC, slot)
				item.base = base
			Profile.wear(slot, item)
			_player.refresh_equipment()
			var shown: Array = HeroLook.WORN[slot][base]
			for other: String in HeroLook.WORN[slot]:
				for mesh_name: String in HeroLook.WORN[slot][other]:
					var mesh := body.find_child(mesh_name, true, false) as Node3D
					if mesh and mesh.visible != (mesh_name in shown):
						wrong.append("%s %s: %s" % [slot, base if base != "" else "none", mesh_name])
		Profile.wear(slot, null)
	_expect(wrong.is_empty(), "everything worn shows its own pieces (wrong: %s)" % ", ".join(wrong.slice(0, 6)))
	# What's worn over something leaves no room for it.
	var pressed: Array[String] = []
	for cover: String in HeroLook.COVERS:
		for slot: String in HeroLook.WORN:
			for base: String in HeroLook.WORN[slot]:
				if base != "" and not HeroLook.WORN[slot].has(cover):
					for over: Array in [[_slot_of_base(cover), cover], [slot, base]]:
						var item := ItemGenerator.roll(Item.Rarity.MAGIC, over[0])
						item.base = over[1]
						Profile.wear(over[0], item)
					_player.refresh_equipment()
					for part: String in HeroLook.WORN[slot][base]:
						var mesh := body.find_child(part, true, false) as Node3D
						var under := (HeroLook.COVERS[cover] as Array).any(func(ending: String) -> bool: return part.ends_with(ending))
						if mesh and mesh.visible == under:
							pressed.append("%s under %s" % [part, cover])
			Profile.wear(slot, null)
		Profile.wear(_slot_of_base(cover), null)
	_expect(pressed.is_empty(), "what's worn over something hides it and nothing else (wrong: %s)" % ", ".join(pressed.slice(0, 6)))
	for slot: String in worn_before:
		Profile.wear(slot, worn_before[slot])
	_player.refresh_equipment()
	var scabbard := body.find_child(HeroLook.SCABBARD, true, false) as Node3D
	var kept_weapon: Item = Profile.equipped.get("weapon")
	var bare: Array[String] = []
	for base: String in ItemGenerator.BASES.weapon:
		var weapon := ItemGenerator.roll(Item.Rarity.MAGIC, "weapon")
		weapon.base = base
		Profile.wear("weapon", weapon)
		_player.refresh_equipment()
		if scabbard == null or scabbard.visible != (base == "Sword"):
			bare.append(base)
	Profile.wear("weapon", kept_weapon)
	_player.refresh_equipment()
	_expect(bare.is_empty(), "the scabbard hangs at the hip with a sword in hand and no other weapon (wrong: %s)" % ", ".join(bare))
	var cloth := body.find_child("Cloth", true, false) as HeroCloth
	var chains := 0
	var skeleton := body.find_children("*", "Skeleton3D", true, false)[0] as Skeleton3D
	for bone in skeleton.get_bone_count():
		if skeleton.get_bone_name(bone).begins_with(HeroCloth.PREFIX) and skeleton.get_bone_name(bone).ends_with("_0"):
			chains += 1
	_expect(cloth != null and chains > 0 and cloth.setting_count == chains
			and cloth.find_children("*", "SpringBoneCollisionCapsule3D", false, false).size() == HeroCloth.BODY.size(),
			"the coat, the sash and the cape swing as cloth and rest on the legs (%d chains)" % chains)


func _slot_of_base(base: String) -> String:
	for slot: String in ItemGenerator.BASES:
		if base in ItemGenerator.BASES[slot]:
			return slot
	return ""


## loot: one step at a time; each waits for the moment it checks.
func _drive_loot() -> void:
	var since := _elapsed - _loot_mark
	var here := _player.global_position
	match _loot_step:
		0:
			if _elapsed < 0.5:
				return
			# A run starts in the kit's helmet, chest armor, gloves and boots with full potions; the armor takes
			# hits before health does, shared out evenly among its pieces.
			var pieces := _player.armor_pieces()
			var whole := 0.0
			for piece in pieces:
				whole += piece.max_durability
			_expect(pieces.size() == Item.ARMOR_SLOTS.size() and _player.armor == whole and _player.max_armor == whole
					and _player.potions == Player.MAX_POTIONS,
					"a run starts in a helmet, chest armor, gloves and boots (%d armor) with %d potions" % [whole, Player.MAX_POTIONS])
			var full := _player.health
			var kept := 1.0 - _player.damage_reduction
			var hit := 10.0 * pieces.size()
			_player.take_damage(hit)
			_expect(_player.health == full and is_equal_approx(_player.armor, whole - hit * kept), "the armor takes a hit before health does")
			_expect(pieces.all(func(piece: Item) -> bool: return is_equal_approx(piece.durability, piece.max_durability - 10.0 * kept)),
					"a hit is shared out evenly among the armor's pieces")
			_player.take_damage(200.0)
			_expect(_player.armor == 0.0 and pieces.all(func(piece: Item) -> bool: return piece.is_broken())
					and is_equal_approx(full - _player.health, (200.0 + hit) * kept - whole), "once the armor breaks, the rest of the hit goes to health")
			_player.heal(1000.0)
			# A soul within reach and one beyond it; gold heaps hopping out nearby.
			_loot_xp = _player.run_xp
			_loot_gold = Game.director.gold
			Game.pickups.spawn_xp(here + Vector3(1.5, 0.0, 0.0), 3)
			Game.pickups.spawn_xp(here + Vector3(-7.0, 0.0, 0.0), 2)
			Game.pickups.spawn_gold(here + Vector3(0.0, 0.0, 0.6), 20, 4)
			_expect(Game.pickups.count(PickupManager.Kind.SOUL) == 2 and Game.pickups.count(PickupManager.Kind.GOLD) == 4,
					"souls and gold heaps appear")
			_loot_mark = _elapsed
			_loot_step = 1
		1:
			if since >= 0.4:
				_screenshot("pickups")
				_loot_step = 2
		2:
			if since >= 2.0:
				_screenshot("soul")
				_expect(_player.run_xp == _loot_xp + 3, "a soul within reach comes to the hero and gives its XP")
				_expect(Game.pickups.count(PickupManager.Kind.SOUL) == 1, "a soul beyond the pickup radius stays where it is")
				_expect(Game.director.gold >= _loot_gold + 20 and Game.pickups.count(PickupManager.Kind.GOLD, here, 2.5) == 0,
						"gold heaps are picked up as gold")
				# A health globe at full health stays on the ground.
				Game.pickups.spawn_health(here + Vector3(0.0, 0.0, -1.5))
				_loot_mark = _elapsed
				_loot_step = 3
		3:
			if since >= 1.5:
				_screenshot("globe")
				_expect(Game.pickups.count(PickupManager.Kind.HEALTH) == 1, "a health globe waits while the hero is unhurt")
				_player.take_damage(100.0, true)
				_loot_mark = _elapsed
				_loot_step = 4
		4:
			if since >= 1.0:
				_expect(Game.pickups.count(PickupManager.Kind.HEALTH) == 0 and _player.health == _player.max_health,
						"a hurt hero draws the globe in and is healed")
				# A swing (left click) at an urn smashes it.
				_expect(Game.breakables.count() >= 50, "the fortress has its crates, barrels and urns (%d)" % Game.breakables.count())
				Game.breakables.add("urn_b", here + Vector3(1.4, 0.0, 0.0))
				_loot_xp = Game.breakables.count()
				_player.aim_point = here + Vector3(1.4, 0.0, 0.0)
				_player._attack_timer = 0.0
				_hold_attack(true)
				_loot_mark = _elapsed
				_loot_step = 5
		5:
			if since >= 0.6:
				_expect(Game.breakables.count() == _loot_xp - 1, "a swing smashes an urn")
				_hold_attack(false)
				_player.hold_swing(600.0)
				# A power's blast smashes a crate.
				Game.breakables.add("wooden_crate_01", here + Vector3(-5.0, 0.0, 0.0))
				_expect(Game.breakables.hit_circle(here + Vector3(-5.5, 0.0, 0.0), 1.0) == 1, "a blast smashes a crate")
				# A chest right by the hero opens: its lid swings up and coins hop out to be picked up. (No
				# item from this one, so the bag holds only what the steps below put in it.)
				_loot_gold = Game.director.gold
				var chests := _main.get_node("Chests") as ChestManager
				chests.item_chance = 0.0
				chests.armor_chance = 0.0
				_loot_chest = chests.place_chest(here + Vector3(0.0, 0.0, -1.2))
				_loot_mark = _elapsed
				_loot_step = 6
		6:
			if since >= 0.5:
				_screenshot("chest")
				var lid := _loot_chest.get_node("Lid") as Node3D
				_expect(lid.rotation.x < -1.2, "the chest's lid swings open")
				_loot_step = 7
		7:
			if since >= 2.5:
				# (The smashed crate's loot, if any, lies out of reach. Now and then a heap of coins hops out of
				# reach too: it has to lie there then.)
				var heaps := Game.pickups.count(PickupManager.Kind.GOLD, _loot_chest.global_position, 4.0)
				_expect(Game.director.gold >= _loot_gold + 15 or (Game.director.gold > _loot_gold and heaps > 0),
						"coins hop out of the chest and are picked up")
				# A found helmet is worn at once in place of the broken one, which goes into the bag.
				_loot_item = ItemGenerator.roll(Item.Rarity.RARE, "helmet")
				Game.pickups.spawn_item(here + Vector3(1.5, 0.0, 0.0), _loot_item)
				_loot_mark = _elapsed
				_loot_step = 8
		8:
			if since >= 1.8:
				_expect(Profile.equipped.get("helmet") == _loot_item and _player.armor == _loot_item.durability
						and Game.director.items.size() == 1 and (Game.director.items[0] as Item).is_broken(),
						"a found helmet is worn at once in place of a broken one, which goes into the bag")
				# A weapon goes into the bag while the worn one is whole; from the bag it can be worn.
				_loot_item = ItemGenerator.roll(Item.Rarity.MAGIC, "weapon")
				Game.pickups.spawn_item(here + Vector3(0.0, 0.0, 1.5), _loot_item)
				# Two potions while the flasks are full (and any the urn left, which wait too).
				_loot_potions = Game.pickups.count(PickupManager.Kind.POTION, here, 3.0)
				Game.pickups.spawn_potion(here + Vector3(-1.5, 0.0, 0.0))
				Game.pickups.spawn_potion(here + Vector3(-1.5, 0.0, 0.5))
				_loot_mark = _elapsed
				_loot_step = 9
		9:
			if since >= 1.8:
				_screenshot("armor_potion")
				_expect(Game.director.items.has(_loot_item) and Profile.equipped.get("weapon") != _loot_item,
						"a found weapon goes into the bag while the worn one is whole")
				var old_weapon: Item = Profile.equipped.get("weapon")
				Game.director.wear_from_bag(_loot_item)
				_expect(Profile.equipped.get("weapon") == _loot_item and Game.director.items.has(old_weapon),
						"wearing from the bag swaps it with what was worn")
				_expect(Game.director.take_off("weapon") and not Profile.equipped.has("weapon") and Game.director.items.has(_loot_item),
						"what's worn can be put in the bag")
				Game.director.wear_from_bag(_loot_item)
				# (Anything the smashed crate left lies 5 m off, out of the count.)
				_expect(Game.pickups.count(PickupManager.Kind.POTION, here, 3.0) == _loot_potions + 2 and _player.potions == Player.MAX_POTIONS,
						"potions wait while the flasks are full")
				# Hurt, the hero drinks (H): the potion heals once it's down. Both potions on the ground fly
				# in; one fills the flask and the other, with no room left, lies down again.
				_player.take_damage(_player.armor / (1.0 - _player.damage_reduction) + 200.0)
				_loot_xp = roundi(_player.health)
				_expect(_player.drink_potion() and _player.potions == Player.MAX_POTIONS - 1 and _player.is_drinking(),
						"the hero drinks a potion")
				_loot_mark = _elapsed
				_loot_step = 10
		10:
			if since >= Player.DRINK_HEAL_AT + 0.1:
				_expect(_player.health > _loot_xp + 150.0, "the potion heals once it's down")
				_loot_mark = _elapsed
				_loot_step = 11
		11:
			if since >= 1.5:
				_expect(_player.potions == Player.MAX_POTIONS and Game.pickups.count(PickupManager.Kind.POTION, here, 3.0) == _loot_potions + 1,
						"a potion found refills the flask, and one with no room left lies down again")
				# The inventory (Tab): the spare weapon in the bag compares itself with the worn one when
				# hovered, and a right click wears it.
				_main._on_inventory_toggle_requested()
				_loot_spare = null
				for item: Item in Game.director.items:
					if item.slot == "weapon":
						_loot_spare = item
				var place := _inventory.slot_of(_loot_spare) if _loot_spare else null
				_expect(RunDirector.BAG_SIZE == 12 and place != null, "the inventory shows the bag's items in its 12 places")
				if place:
					_inventory.show_tooltip(place)
					var lines := _inventory.tooltip_text_lines()
					_expect(lines.has(_loot_spare.title) and lines.has("Compared with %s" % _loot_item.title),
							"hovering an item in the bag compares it with the one worn")
					var right := InputEventMouseButton.new()
					right.button_index = MOUSE_BUTTON_RIGHT
					right.pressed = true
					place._gui_input(right)
				_loot_mark = _elapsed
				_loot_step = 12
		12:
			if since >= 0.05:
				_expect(Profile.equipped.get("weapon") == _loot_spare and Game.director.items.has(_loot_item),
						"a right click wears an item from the bag, the worn one taking its place")
				# The other weapon is dragged out of the window: it lands by the hero.
				_inventory.drop(_loot_item)
				_expect(not Game.director.items.has(_loot_item), "an item dragged out of the inventory leaves the bag")
				if _inventory.visible:
					_main._on_inventory_toggle_requested()
				_loot_mark = _elapsed
				_loot_step = 13
		13:
			if since >= 1.5:
				_expect(Game.pickups.count(PickupManager.Kind.ITEM, here, 4.0) == 1 and not Game.director.items.has(_loot_item),
						"a dropped item lies on the ground and doesn't fly back while the hero stands by it")
				# A weapon lies flat on its side, resting on the ground, its beam standing straight up.
				var lying: Array = Game.pickups._active.filter(func(pickup: Pickup) -> bool: return pickup.item == _loot_item)
				var flat := false
				if lying.size() == 1:
					var pickup := lying[0] as Pickup
					var lowest := (pickup.global_transform * pickup.mesh.get_aabb()).position.y
					var beam := (pickup.get_child(0) as MeshInstance3D).global_basis
					flat = (absf(pickup.global_basis.y.normalized().y) < 0.05 and absf(lowest) < 0.05
							and (beam.y - Vector3.UP).length() < 0.01 and (beam.x - Vector3.RIGHT).length() < 0.01)
				_expect(flat, "a weapon on the ground lies flat, rests on the ground and its beam stands straight up")
				# Walk off and come back for it.
				_loot_spot = here
				_move_player(here + Vector3(10.0, 0.0, 0.0))
				_loot_mark = _elapsed
				_loot_step = 14
		14:
			if since >= 0.3:
				_move_player(_loot_spot)
				_loot_mark = _elapsed
				_loot_step = 15
		15:
			if since >= 1.5:
				_expect(Game.director.items.has(_loot_item), "walking off and coming back picks a dropped item up again")
				# Leave one of each lying around, some still in the air, for the teardown.
				Game.pickups.spawn_xp(here + Vector3(9.0, 0.0, 0.0), 1)
				Game.pickups.spawn_gold(here + Vector3(9.0, 0.0, 2.0), 10, 2)
				Game.pickups.spawn_health(here + Vector3(9.0, 0.0, -2.0))
				Game.pickups.spawn_potion(here + Vector3(9.0, 0.0, 4.0))
				_loot_mark = _elapsed
				_loot_step = 16
		16:
			if since >= 0.1:
				_finish("Loot checks done")


## elite: one step at a time; each waits for the moment it checks.
func _drive_elite() -> void:
	var since := _elapsed - _elite_mark
	match _elite_step:
		0:
			# It comes on time, out of sight, and the HUD shows its health.
			if not is_instance_valid(Game.spawner.elite):
				if _elapsed > 3.0:
					_failures.append("No elite came at %s" % UiKit.format_time(Game.spawner.elite_first_time))
					_finish("Elite: none came")
				return
			if _elite == null:
				_elite = Game.spawner.elite
				_elite_mark = _elapsed
				return
			if since < 0.2:
				return
			_expect(_elite.is_alive and Game.enemies.has(_elite), "the elite hunts with the horde")
			_expect(_elite.global_position.distance_to(_player.global_position) > 15.0, "the elite comes from out of sight")
			_expect(_elite.max_health > 400.0, "the elite is tough")
			_elite.take_damage(1.0, Vector3(4.0, 0.0, 0.0), true, Color.WHITE, Enemy.Element.STEEL, true)
			_expect(_elite._flinch_left > 0.0 and not _elite.is_staggered(), "a heavy blow doesn't stop the elite")
			_expect(_main.hud._boss_panel.visible and _main.hud._boss_name.text == "Hooded Stalker", "the HUD shows the elite's health")
			_step_elite_near()
		1:
			# A hero who stands still: it sinks, can't be hurt or found, rises behind them and strikes.
			if _elite._state == Elite.State.SINK and since < 5.0:
				var before := _elite.health
				_elite.take_damage(50.0)
				_expect(_elite.health == before, "the elite can't be hurt while it sinks into the shadows")
				_elite_step = 2
			elif since >= 5.0:
				_failures.append("The elite never stepped through the shadows")
				_finish("Elite: no step")
		2:
			if _elite._state == Elite.State.HIDDEN:
				_screenshot("warning")
				_expect(not Game.enemies.has(_elite) and not _elite._model.visible, "a hidden elite is out of sight and powers don't find it")
				_elite_step = 3
		3:
			if _elite._state == Elite.State.RISE:
				_screenshot("rise")
				_expect(Game.enemies.has(_elite) and _elite._model.visible, "the elite rises out of the shadows")
				_expect(_elite.global_position.distance_to(_player.global_position) < 2.0, "it rises right by a hero who stood still")
				_elite_step = 4
		4:
			if _elite._state == Elite.State.RECOVER:
				_screenshot("strike")
				print("Elite strike: %.1f damage" % (_elite_health - _player.health))
				_expect(_player.health < _elite_health, "the strike hits a hero who stays in the warning")
				_step_elite_near()
		5:
			# A hero who leaves the warning before it fills isn't hit.
			if _elite._state == Elite.State.HIDDEN:
				_move_player(_player.global_position + (_player.global_position - _elite._spot).normalized() * 5.0
						+ Vector3(0.0, 0.0, 0.01))
				_elite_health = _player.health
				_elite_step = 6
			elif since >= 5.0:
				_failures.append("The elite didn't step a second time")
				_finish("Elite: no second step")
		6:
			if _elite._state == Elite.State.RECOVER:
				_expect(_player.health == _elite_health, "the strike misses a hero who left the warning")
				_step_elite_near()
		7:
			# Held as it rises: the strike is broken.
			if _elite._state == Elite.State.RISE:
				_elite.freeze(2.0)
				_expect(_elite._state == Elite.State.RECOVER and _elite._warning == null, "a hold breaks the strike")
				_elite_mark = _elapsed
				_elite_step = 8
			elif since >= 5.0:
				_failures.append("The elite didn't step a third time")
				_finish("Elite: no third step")
		8:
			if since >= 1.2:
				_screenshot("held")
				_expect(_player.health == _elite_health, "a broken strike does no damage")
				# Killed: gold, an item and XP where it fell.
				_elite_gold = Game.director.gold
				_elite_items = Game.director.items.size()
				var kills := Game.kills
				_elite.take_damage(1.0e9)
				_expect(not _elite.is_alive and Game.kills == kills + 1, "the elite dies")
				_expect(Game.pickups.count(PickupManager.Kind.ITEM) >= 1, "the elite drops an item")
				_expect(Game.pickups.count(PickupManager.Kind.GOLD) >= 5 and Game.pickups.count(PickupManager.Kind.HEALTH) >= 1,
						"gold bursts out of the elite in heaps, with a health globe")
				_elite_mark = _elapsed
				_elite_step = 9
		9:
			if since >= Enemy.CORPSE_TIME + Enemy.SINK_TIME + 0.3:
				_expect(not is_instance_valid(_elite), "the elite's corpse is freed once it has sunk")
				_expect(Game.director.gold > _elite_gold and Game.pickups.count(PickupManager.Kind.GOLD) == 0,
						"the hero standing by picks up the elite's gold")
				_expect(Game.director.items.size() == _elite_items + 1, "and its item")
				_expect(not _main.hud._boss_panel.visible, "the HUD drops the elite's health")
				# A boss ring gathering: the next elite withdraws without loot.
				_elite = Game.spawner.spawn_elite(Game.spawner.elite_types[0], _player.global_position + Vector3(6.0, 0.0, 0.0))
				_elite_gold = Game.director.gold
				Game.spawner.paused = true
				_elite_mark = _elapsed
				_elite_step = 10
		10:
			if since >= 0.3:
				Game.spawner.paused = false
				_expect(not is_instance_valid(_elite) or not _elite.is_alive, "an elite withdraws when a boss ring gathers")
				_expect(Game.director.gold == _elite_gold and Game.director.items.size() == _elite_items + 1,
						"a withdrawn elite drops no loot")
				_finish("Elite checks done")


## Puts the elite 8 m from the hero and makes it step through the shadows at once.
func _step_elite_near() -> void:
	_elite.relocate(_player.global_position + Vector3(8.0, 0.0, 0.0))
	_elite._step_timer = 0.0
	_elite_health = _player.health
	_elite_mark = _elapsed
	_elite_step += 1


## map: one step at a time, like the horde test; each waits for the moment it checks.
func _drive_map() -> void:
	var map := Game.map
	var soldier: EnemyType = Game.spawner.enemy_types[0]
	var since := _elapsed - _map_mark
	match _map_step:
		0:
			_check_map_layout()
			_move_player(_map_lava_point())
			_map_health = _player.health
			_map_mark = _elapsed
			_map_step = 1
		1:
			# Lava burns the character about 10% of max health a second, less what armor takes off.
			if since >= 1.0:
				_screenshot("lava")
				var lost := (_map_health - _player.health) / _player.max_health
				var expected := GameMap.LAVA_PLAYER_SHARE * (1.0 - _player.damage_reduction)
				print("Map: lava burned %.1f%% of the character's health in 1 s" % (lost * 100.0))
				_expect(lost >= expected * 0.6 and lost <= expected * 1.4, "lava burns the character")
				var bridge: Array = map.layout.data["bridges"][0]["at"]
				_move_player(Vector3(float(bridge[0]), 0.0, float(bridge[1])))
				_map_health = _player.health
				_map_mark = _elapsed
				_map_step = 2
		2:
			if since >= 1.0:
				_expect(_player.health == _map_health, "a bridge over the lava is safe")
				_move_player(map.start)
				_map_enemy = _spawn_test_enemy(soldier, _map_lava_point())
				_map_enemy.freeze(3.0)
				_map_mark = _elapsed
				_map_step = 3
		3:
			if since >= 1.2:
				var lost := 1.0 - _map_enemy.health / _map_enemy.max_health
				print("Map: lava burned %.0f%% of a skeleton's health in 1.2 s" % (lost * 100.0))
				_expect(lost >= 0.25, "lava burns the horde")
				_map_enemy.take_damage(1.0e9)
				_map_mark = _elapsed
				_map_step = 4
		4:
			# An enemy behind the inner wall finds the way through a gate.
			if map.navigation_ready():
				print("Map: the navigation mesh was ready %.1f s into the run" % _elapsed)
				_move_player(MAP_WALL_PLAYER)
				_map_enemy = _spawn_test_enemy(soldier, MAP_WALL_ENEMY)
				var query := PhysicsRayQueryParameters3D.create(MAP_WALL_ENEMY + Vector3.UP, MAP_WALL_PLAYER + Vector3.UP, 1)
				_expect(not _player.get_world_3d().direct_space_state.intersect_ray(query).is_empty(),
						"the inner wall stands between the test enemy and the character")
				var route := map.find_path(MAP_WALL_ENEMY, MAP_WALL_PLAYER)
				_expect(route.size() > 2, "the way from inside the wall leads around it (%d corners)" % (route.size() - 2))
				_map_mark = _elapsed
				_map_step = 5
			elif since > 5.0:
				_failures.append("The navigation mesh was never baked")
				_finish("Map: no navigation")
		5:
			if _map_enemy.global_position.distance_to(_player.global_position) < 2.2:
				_screenshot("around_the_wall")
				print("Map: an enemy behind the inner wall reached the character in %.1f s" % since)
				_finish("Map checks done")
			elif since > 15.0:
				_failures.append("An enemy behind the inner wall never reached the character")
				_finish("Map: stuck behind the wall")


## The layout as built: start, exits, colliders, lava and bridges, where gates open and where
## enemies spawn.
func _check_map_layout() -> void:
	var map := Game.map
	var data: Dictionary = map.layout.data
	_expect(_player.global_position.distance_to(map.start) < 0.01, "the character starts at the map's start")
	_expect(map.exits.size() == (data["exits"] as Array).size() and map.exits.size() >= 3, "the map has its exit sites")
	_expect(map.get_node("Colliders").get_child_count() == (data["colliders"] as Array).size(), "every collider of the layout was built")
	_expect(is_equal_approx(Game.spawner.arena_half_size, map.playable_half_size), "the spawner keeps inside the map's walls")
	print("Map: %d colliders, %d lava cells, %d exit sites" % [(data["colliders"] as Array).size(), map.lava.cell_count(), map.exits.size()])
	_expect(map.lava.cell_count() > 1000, "the lava field was painted")
	_expect(map.is_lava(_map_lava_point()), "a crack is lava")
	var unsafe := 0
	for bridge: Dictionary in data["bridges"]:
		var at: Array = bridge["at"]
		if map.is_lava(Vector3(float(at[0]), 0.0, float(at[1]))):
			unsafe += 1
	_expect(unsafe == 0, "every bridge is safe from the lava (%d of %d are not)" % [unsafe, (data["bridges"] as Array).size()])
	_expect(not map.is_lava(map.start), "the start is not lava")
	_expect(map.exits.has(Game.director._pick_portal_point(false)), "exit gates open at the map's exit sites")
	var bad := 0
	for i in 200:
		var point := Game.spawner.random_spawn_point(_player.global_position)
		if (map.is_lava(point) or not Game.spawner.is_point_free(point) or absf(point.x) > map.playable_half_size
				or absf(point.z) > map.playable_half_size):
			bad += 1
	_expect(bad == 0, "spawn points stay out of walls and lava (%d of 200 are not)" % bad)


## The middle of the first crack's second stretch, which has no bridge.
func _map_lava_point() -> Vector3:
	var points: Array = Game.map.layout.data["lava_cracks"][0]["points"]
	var a: Array = points[1]
	var b: Array = points[2]
	return Vector3((float(a[0]) + float(b[0])) * 0.5, 0.0, (float(a[1]) + float(b[1])) * 0.5)


## A tough enemy (so it lives through the test) standing at `at`.
func _spawn_test_enemy(enemy_type: EnemyType, at: Vector3) -> Enemy:
	var enemy := Game.spawner.spawn_one(enemy_type, at)
	enemy.max_health = 1.0e6
	enemy.health = enemy.max_health
	return enemy


func _move_player(to: Vector3) -> void:
	_player.global_position = to
	_player.reset_physics_interpolation()


func _kill_bosses() -> void:
	for boss in Game.director.bosses.duplicate():
		boss.take_damage(1.0e9)


## Skips the run ahead to just before boss `index` (0 and 1 are the mini-bosses, 2 the final
## boss); the bosses before it never come.
func _skip_to_boss(index: int) -> void:
	var director := Game.director
	if index < director.mini_bosses.size():
		director._next_mini_boss = index
		Game.run_time = director.mini_boss_times[index] - 2.0
	else:
		director._next_mini_boss = director.mini_bosses.size()
		Game.run_time = director.final_boss_time - 2.0


## boss_arena: one step at a time, like the horde test; each waits for the moment it checks.
func _drive_boss_arena() -> void:
	var arena := Game.director.arena
	var since := _elapsed - _arena_mark
	match _arena_step:
		0:
			# Only the test's own crowd: no spawns and no siege wave.
			Game.spawner.intensity = 0.0
			Game.spawner._next_wave_time = 1.0e9
			_surround_with_horde()
			_arena_step = 1
		1:
			if arena.phase == BossArena.Phase.GATHER:
				var bound := _living_enemies()
				_expect(Game.spawner.paused, "spawning pauses when the boss ring forms")
				_expect(Game.enemies.is_empty(), "the whole horde stops hunting, so powers find no one")
				_expect(bound.size() >= ARENA_HORDE * 0.8 and bound.all(func(enemy: Enemy) -> bool: return enemy.role == Enemy.Role.MARCH),
						"every skeleton is bound to the ring (%d)" % bound.size())
				var sample := bound[0]
				var health := sample.health
				sample.take_damage(1.0e9)
				sample.freeze(5.0)
				_expect(sample.is_alive and sample.health == health and sample._freeze_time == 0.0,
						"skeletons gathering for the ring can't be hurt or frozen")
				_arena_mark = _elapsed
				_arena_step = 2
		2:
			if since >= 1.6:
				_screenshot("gather")
				_arena_step = 3
		3:
			if arena.phase == BossArena.Phase.EMERGE:
				_arena_guards.assign(_living_enemies().filter(func(enemy: Enemy) -> bool: return enemy.role == Enemy.Role.GUARD))
				var places := arena._guards.filter(func(guard: Enemy) -> bool: return guard != null).size()
				print("Boss ring: %d guards in %d places" % [_arena_guards.size(), arena._guards.size()])
				_expect(_arena_guards.size() == places and places >= arena._guards.size() * 0.7,
						"the ring closed with a guard in every free place")
				_expect(_living_enemies().size() == _arena_guards.size(), "the skeletons without a place vanished")
				_expect(Game.enemies.size() == 1 and Game.enemies[0] is Boss, "only the boss hunts the character")
				var boss: Boss = Game.director.bosses[0]
				boss.take_damage(1.0e9)
				_expect(boss.is_alive and boss.health == boss.max_health, "the boss can't be hurt while it rises")
				_expect(arena._wall != null and (_player.collision_mask & BossArena.WALL_LAYER) != 0
						and (boss.collision_mask & BossArena.WALL_LAYER) != 0, "the ring's wall is up and holds the character and the boss")
				_arena_mark = _elapsed
				_arena_step = 4
		4:
			if since >= 1.0:
				_screenshot("emerge")
				_arena_step = 5
		5:
			if arena.phase == BossArena.Phase.FIGHT:
				var boss: Boss = Game.director.bosses[0]
				_expect(not boss.is_immune() and is_zero_approx(boss._model.position.y), "the boss has risen and can be fought")
				_screenshot("fight")
				# The boss holds still, so only the ring can hurt the character.
				boss.freeze(100.0)
				_move_player(arena.center)
				_arena_health = _player.health
				var away := arena.center - boss.global_position
				away.y = 0.0
				_player.start_dash(away.normalized() * 30.0, 0.6)
				_arena_mark = _elapsed
				_arena_step = 6
		6:
			if since >= 0.75:
				var from_center := Vector2(_player.global_position.x - arena.center.x, _player.global_position.z - arena.center.z).length()
				_expect(from_center <= BossArena.WALL_RADIUS - Player.BODY_RADIUS + 0.1,
						"the wall stops a dash (%.1f m from the center)" % from_center)
				# Skyfall aimed far past the ring: the leap is meant to end at the wall.
				_move_player(arena.center)
				var skyfall := SkillLibrary.create_ability("skyfall")
				_player.get_node("Abilities").add_child(skyfall)
				skyfall.setup(_player, "skyfall", {"rank": 1, "enhanced": false, "choice": ""})
				var boss: Boss = Game.director.bosses[0]
				var away := Vector3(arena.center.x - boss.global_position.x, 0.0, arena.center.z - boss.global_position.z).normalized()
				_player.aim_point = arena.center + away * 11.5
				skyfall.activate()
				var target: Vector3 = skyfall._target
				_expect(Vector2(target.x - arena.center.x, target.z - arena.center.z).length() <= BossArena.WALL_RADIUS - Player.BODY_RADIUS + 0.1,
						"Skyfall aims its landing inside the ring")
				_arena_mark = _elapsed
				_arena_step = 61
		61:
			if since >= 1.3:
				var from_center := Vector2(_player.global_position.x - arena.center.x, _player.global_position.z - arena.center.z).length()
				_expect(not _player.is_dashing() and from_center <= BossArena.WALL_RADIUS - Player.BODY_RADIUS + 0.1,
						"the wall stops a Skyfall leap too (%.1f m from the center)" % from_center)
				# Up against the wall in front of a guard, in case a pillar stopped the leap first.
				var outward := (_arena_guards[0].post - arena.center).normalized()
				_move_player(arena.center + outward * (BossArena.WALL_RADIUS - BossArena.WALL_THICKNESS * 0.5 - Player.BODY_RADIUS - 0.05))
				_arena_health = _player.health
				_screenshot("at_the_ring")
				_arena_mark = _elapsed
				_arena_step = 7
		7:
			if _player.health < _arena_health:
				print("Boss ring: a guard struck %.2f s after the character touched the ring" % since)
				_expect(Game.enemies.size() == 1, "nothing new spawned during the duel")
				_expect(_arena_guards.all(func(guard: Enemy) -> bool: return guard.global_position.distance_to(guard.post) < Enemy.LEAVE_DISTANCE + 0.05),
						"the guards hold their places")
				# Back to the middle, away from the guards and from the XP the ring will drop.
				_move_player(arena.center)
				# The Grave Warden thaws and shoots a volley (its first special is always one).
				var boss: Boss = Game.director.bosses[0]
				boss._freeze_time = 0.0
				boss._refresh_material()
				boss._attack_count = 0
				boss._begin_special(_player)
				_expect(boss._pending_attack == &"volley" and boss._volley_targets.size() == boss.boss_type.volley_count,
						"the Grave Warden aims an arrow volley")
				boss.take_damage(1.0, Vector3(4.0, 0.0, 0.0), true, Color.WHITE, Enemy.Element.STEEL, true)
				_expect(boss._pending_attack == &"volley" and not boss.is_staggered(), "a heavy blow doesn't stop a boss")
				_arena_health = _player.health
				_arena_hits.clear()
				_player.damaged.connect(func(amount: float) -> void: _arena_hits.append(amount))
				_arena_mark = _elapsed
				_arena_step = 8
			elif since > 2.0:
				_failures.append("Touching the ring never hurt the character")
				_finish("Boss ring: no hit")
		8:
			var boss: Boss = Game.director.bosses[0]
			if since >= boss.boss_type.volley_windup * 0.5 and since < boss.boss_type.volley_windup * 0.5 + 0.02:
				_screenshot("volley")
			if since >= boss.boss_type.volley_windup + 0.1:
				# The hits that landed, not the health bar: the test's random starting gear may heal
				# over the windup or take a share off with armor.
				var hit := boss.boss_type.volley_damage * (1.0 - _player.damage_reduction)
				_expect(_arena_hits.any(func(amount: float) -> bool: return amount >= hit - 0.01),
						"the arrows hit the character in the volley's circle (hits %s, expected %.1f)" % [str(_arena_hits), hit])
				_arena_kills = Game.kills
				boss.take_damage(1.0e9)
				_arena_mark = _elapsed
				_arena_step = 9
		9:
			if since >= BossArena.BREAK_TIME * 0.5:
				_screenshot("crumble")
				_arena_step = 10
		10:
			if since >= BossArena.BREAK_TIME + 0.2:
				_expect(arena.phase == BossArena.Phase.IDLE and arena._wall == null, "the fight is over and the wall is gone")
				_expect(_arena_guards.all(func(guard: Enemy) -> bool: return not guard.is_alive), "the ring crumbled")
				_expect(DeathFx.current.count() > 0 and DeathFx.current.count() <= DeathFx.MAX_FALLEN, "its guards fall to pieces, as many as there's room for")
				_expect(Game.kills - _arena_kills >= _arena_guards.size(), "every guard counts as a kill")
				_expect(Game.pickups._active.size() >= _arena_guards.size(), "the ring dropped its XP")
				_expect(not Game.spawner.paused and Game.spawner.confine_radius == 0.0, "spawning picks up again")
				_finish("Boss ring")


## boss_arena: a crowd around the character, near and far, more than the ring has places for.
func _surround_with_horde() -> void:
	var center := _player.global_position
	var placed := 0
	for attempt in ARENA_HORDE * 4:
		if placed >= ARENA_HORDE:
			break
		var angle := attempt * 2.39996
		var distance := lerpf(3.0, 30.0, fmod(attempt * 0.618034, 1.0))
		var point := center + Vector3(cos(angle), 0.0, sin(angle)) * distance
		if Game.spawner.is_point_free(point):
			Game.spawner.spawn_one(Game.spawner.enemy_types[attempt % Game.spawner.enemy_types.size()], point)
			placed += 1


## Every enemy from the spawner's pools that is alive right now, hunting or bound to the ring.
func _living_enemies() -> Array[Enemy]:
	var living: Array[Enemy] = []
	for child in Game.spawner.get_children():
		var enemy := child as Enemy
		if enemy and enemy.is_alive:
			living.append(enemy)
	return living


## When the run ends, checks the result and how it was applied to the profile.
func _on_run_over() -> void:
	var gold: int = _result.get("gold", -1)
	var success: bool = _result.get("success", false)
	var reason: String = _result.get("reason", "")
	print("Run over: %s · success %s · gold %d · items %d · cores at risk %d / secured %d" % [
			reason, success, gold, (_result.get("items", []) as Array).size(),
			_result.get("run_cores", 0), _result.get("secured_cores", 0)])
	if not success and _scenario != "death" and _player:
		var at := _player.global_position
		print("  The hero fell at (%.1f, %.1f)%s" % [at.x, at.z, " in lava" if Game.map and Game.map.is_lava(at) else ""])
	print("Profile: gold %d · cores %d · stash %d · equipped %d" % [
			Profile.gold, Profile.cores, Profile.stash.size(), Profile.equipped.size()])
	_screenshot("result")
	_expect(Audio.music_track() == "", "the music fades out when the run ends")
	_expect(is_equal_approx(Engine.time_scale, 1.0), "no slow motion left after the run")
	var start_gold := Profile.STARTING_GOLD
	match _scenario:
		"death":
			_expect(not success and reason == "You died", "death result")
			_expect(Profile.equipped.is_empty() and Profile.failures == 1, "dying loses the equipped gear")
			_expect(Profile.gold == start_gold and Profile.cores == 0, "dying adds no gold or cores")
			_expect(Profile.take_free_basic("weapon") and (Profile.equipped.get("weapon") as Item).free,
					"the free basic kit can be taken again after dying")
			_finish_and_return_to_hub()
			return
		"early_exit":
			_expect(success and reason == "Escaped", "early escape result")
			_expect(Game.pickups.count(PickupManager.Kind.POTION) + _player.potions - Player.MAX_POTIONS >= Game.director.BOSS_POTIONS,
					"a boss leaves three potions")
			_expect(Profile.gold == start_gold + gold and gold >= 100, "gold added to the vault")
			_expect(Profile.cores == 1, "mini-boss core added")
			_expect(Profile.stash.size() >= 1, "found item in the stash")
			_expect(Profile.equipped.size() == STARTING_EQUIPMENT, "gear kept")
			_expect(Profile.char_level >= 2 and Profile.skill_points_free() >= 1, "XP reached the character level")
		"final_exit":
			_expect(success, "final escape result")
			_expect(Profile.cores == 5, "cores: 1 + 1 + 3")
			_expect(Profile.stash.size() >= 4, "boss items in the stash")
			_expect(Profile.equipped.size() == STARTING_EQUIPMENT, "gear kept")
		"timeout":
			_expect(not success and reason == "The gate closed", "gate closed result")
			_expect(Profile.cores == 3, "only the 3 secured cores remain")
			_expect(Profile.gold == start_gold and Profile.stash.is_empty(), "gold and items lost")
			_expect(Profile.equipped.is_empty(), "gear lost")
			_expect(Profile.char_level == 1 and Profile.char_xp == 0, "XP lost")
		_:
			_failures.append("The run should not have ended in this scenario")
	_finish(reason)


## At the end of the death test, "Return to Camp" is pressed; the camp loads and the test
## quits a second later.
func _finish_and_return_to_hub() -> void:
	_finish("Death, then return to camp", false)
	# The test node is freed with the scene, so the autoload does the quitting.
	get_tree().create_timer(1.0).timeout.connect(Audio.quit_quietly.bind(0 if _failures.is_empty() else 1))
	_game_over._lock_time = 0.0
	_game_over._request_continue()


func _start_hub_scenario() -> void:
	Profile.reset()
	_expect(Profile.equipped.size() == STARTING_EQUIPMENT and Profile.equipped.values().all(func(item: Item) -> bool: return item.free),
			"a new profile starts with the free basic kit")
	_expect(not Profile.take_free_basic("weapon"), "only one free basic item per slot")
	Profile.gold = 2000
	Profile.cores = 12
	var stash_before := Profile.stash.size()
	var basic := ItemGenerator.basic("weapon")
	var stocked: Item = Profile.shop_stock[0]
	_expect(Profile.buy(basic) and Profile.buy(stocked), "buying")
	_expect(Profile.stash.size() == stash_before + 2 and Profile.shop_stock.size() == 2, "bought items in the stash, ware left the stock")
	Profile.equip(stocked)
	_expect(Profile.equipped.get(stocked.slot) == stocked and not Profile.stash.has(stocked), "equipping")
	var kit_item: Item = Profile.stash.filter(func(item: Item) -> bool: return item.free)[0]
	var gold_with_kit := Profile.gold
	Profile.sell(kit_item)
	_expect(Profile.gold == gold_with_kit and Profile.stash.has(kit_item) and kit_item.sell_price() == 0, "free kit items can't be sold")
	var gold_before := Profile.gold
	Profile.sell(basic)
	_expect(Profile.gold == gold_before + basic.sell_price() and not Profile.stash.has(basic), "selling")
	_expect(not Profile.unlock_node("a2"), "cannot skip past a locked node")
	_expect(Profile.unlock_node("a1") and Profile.unlock_node("a2") and Profile.cores == 9, "unlocking core nodes")
	_expect(Profile.bonuses().get("attack_speed_pct", 0.0) >= 0.08, "node bonus counted")
	var saved := JSON.stringify(Profile.to_dict())
	Profile.from_dict(JSON.parse_string(saved))
	_expect(JSON.stringify(Profile.to_dict()) == saved, "save round trip is identical")
	Profile.begin_run()
	var summary := Profile.apply_run_result({"success": false, "reason": "Run abandoned"})
	_expect(Profile.equipped.is_empty() and (summary["lost_equipment"] as Array).size() == STARTING_EQUIPMENT
			and not Profile.run_in_progress, "an abandoned run loses the equipped gear")
	var other_slot := "chest" if stocked.slot != "chest" else "weapon"
	_expect(Profile.take_free_basic(other_slot) and (Profile.equipped.get(other_slot) as Item).free,
			"after a loss a free basic item is equipped right away")
	_expect(not Profile.take_free_basic(stocked.slot), "a free kit item in the stash still counts")
	# Armor wears down in a run and is repaired in the camp for gold.
	var helmet := ItemGenerator.roll(Item.Rarity.MAGIC, "helmet")
	Profile.stash.append(helmet)
	helmet.durability = helmet.max_durability - 10.0
	var cost := helmet.repair_cost()
	var gold_now := Profile.gold
	_expect(cost > 0 and Profile.repair(helmet) and helmet.durability == helmet.max_durability and Profile.gold == gold_now - cost,
			"a damaged helmet is repaired for gold")
	# An older save's body armor lands in the chest slot, whole.
	Profile.from_dict({"version": 3, "equipped": {"armor": {"id": "old", "slot": "armor", "rarity": 1, "title": "Sturdy Hauberk",
			"affixes": [{"stat": "max_health", "value": 20.0}]}}})
	var migrated: Item = Profile.equipped.get("chest")
	_expect(migrated != null and migrated.title == "Sturdy Hauberk" and migrated.max_durability > 0.0
			and migrated.durability == migrated.max_durability, "an older save's armor becomes chest armor")
	_expect(["gloves", "cloak"].all(func(slot: String) -> bool: return Profile.equipped.has(slot) and Profile.equipped[slot].free)
			and not Profile.equipped.has("weapon"), "an older save gets the free gloves and cloak its slots never had, and nothing else")
	# A cloak worn as chest armor then hangs in the cloak's own slot now, with its bonuses.
	Profile.from_dict({"version": 4, "equipped": {"chest": {"id": "old", "slot": "chest", "base": "Cloak", "rarity": 2, "title": "Vast Cloak",
			"affixes": [{"stat": "area_pct", "value": 0.1}], "durability": 12.0, "max_durability": 60.0}}})
	var hung: Item = Profile.equipped.get("cloak")
	_expect(hung != null and hung.title == "Vast Cloak" and hung.base == "Cloak" and hung.affixes.size() == 1 and not hung.is_armor()
			and Profile.equipped.get("chest") != null and Profile.equipped["chest"].free, "an older save's cloak moves to the cloak's slot")
	# Items saved before they kept their base take it from their title.
	_expect(migrated.base == "Hauberk" and Item.from_dict({"slot": "helmet", "title": "Leather Cap"}).base == "Cap"
			and Item.from_dict({"slot": "boots", "title": "Bone King's Treads"}).base == "Treads",
			"an older save's items take their base from their title")
	# The free kit's old robe becomes the tunic the hero is drawn in; a robe found or bought stays one, and
	# the kinds that are no more became others.
	var old_kit := Item.from_dict({"slot": "chest", "title": "Tattered Robe", "free": true})
	var found := Item.from_dict({"slot": "chest", "title": "Tattered Robe"})
	var jerkin := Item.from_dict({"slot": "chest", "base": "Jerkin", "title": "Sturdy Jerkin"})
	var longcoat := Item.from_dict({"slot": "chest", "base": "Longcoat", "title": "Bone King's Longcoat", "rarity": 3})
	var hood := Item.from_dict({"slot": "helmet", "base": "Hood", "title": "Wise Hood"})
	_expect(old_kit.base == "Tunic" and old_kit.title == ItemGenerator.BASIC_TITLES["chest"] and found.base == "Robe"
			and jerkin.base == "Brigandine" and jerkin.title == "Sturdy Brigandine"
			and longcoat.base == "Brigandine" and longcoat.title == "Bone King's Brigandine"
			and hood.base == "Circlet" and hood.title == "Wise Circlet",
			"an older save's free robe becomes the free tunic, its coats brigandines and its hoods circlets")
	var rolled := ItemGenerator.roll(Item.Rarity.RARE, "weapon")
	_expect(rolled.title.ends_with(rolled.base) and Item.from_dict(rolled.to_dict()).base == rolled.base,
			"an item keeps its base (its title names it) through a save")
	_check_skill_tree()

	# A filled profile for the screenshots.
	Profile.reset()
	Profile.gold = 1240
	Profile.cores = 6
	for rarity in [Item.Rarity.LEGENDARY, Item.Rarity.RARE, Item.Rarity.RARE, Item.Rarity.MAGIC, Item.Rarity.MAGIC]:
		Profile.stash.append(ItemGenerator.roll(rarity))
	Profile.equip(Profile.stash[0])
	# One empty slot, so the screenshots show the free basic kit offer.
	for slot in Item.SLOTS:
		if (Profile.equipped.get(slot) as Item).free:
			Profile.equipped.erase(slot)
			break
	Profile.unlocked.assign(["a1", "a3", "b1", "c1"])
	Profile.add_char_xp(400 + 500 + 600 + 700)
	Profile.add_skill_rank("fire_wave")
	Profile.enhance_skill("fire_wave")
	Profile.choose_skill("fire_wave", "a")
	_hub = (load("res://scenes/hub.tscn") as PackedScene).instantiate()
	add_child(_hub)


## Skill tree rules: points, tier gates, refunds, loadout and loading older saves.
func _check_skill_tree() -> void:
	Profile.reset()
	_expect(Profile.skill_points_free() == 1 and Profile.loadout == Profile.STARTER_LOADOUT, "starter powers on keys 1–3, one point free")
	_expect(Profile.add_skill_rank(SkillLibrary.DASH_SKILL) == "" and Profile.set_loadout(3, SkillLibrary.DASH_SKILL) != ""
			and not Profile.loadout.has(SkillLibrary.DASH_SKILL), "Shadow Dash is learned with the free point but takes no slot")
	_expect(Profile.add_skill_rank("fire_wave") != "", "no rank without a free point")
	Profile.add_char_xp(400 + 500 + 600)
	_expect(Profile.char_level == 4 and Profile.skill_points_free() == 3, "XP grants levels and points")
	_expect(Profile.add_skill_rank("earthquake_leap") != "", "a locked tier cannot be learned")
	_expect(Profile.add_skill_rank("fire_wave") == "" and Profile.skill_rank("fire_wave") == 2, "adding a rank")
	_expect(Profile.enhance_skill("fire_wave") == "" and Profile.choose_skill("fire_wave", "a") == "", "Enhanced upgrade and option")
	_expect(Profile.skill_points_free() == 0, "points spent")
	Profile.gold = 1000
	_expect(Profile.choose_skill("fire_wave", "b") == "" and Profile.gold == 1000 - Profile.refund_cost()
			and Profile.skill_state("fire_wave")["choice"] == "b", "switching options costs gold")
	_expect(Profile.refund_skill("fire_wave", "enhanced") != "", "Enhanced cannot be refunded while an option is taken")

	Profile.reset()
	Profile.gold = 1000
	_expect(Profile.refund_skill("whirlwind", "rank") != "", "a refund that breaks a lower tier gate is blocked")
	_expect(Profile.refund_skill("frost_nova", "rank") == "" and not Profile.loadout.has("frost_nova")
			and Profile.gold == 1000 - Profile.refund_cost(), "a power refunded to rank 0 leaves the loadout")
	Profile.add_char_xp(20000)
	for skill_id in ["soul_chain", "soul_chain", "fire_wave", "fire_wave", "earthquake_leap", "war_cry", "heavens_wrath", "sword_rain"]:
		_expect(Profile.add_skill_rank(skill_id) == "", "%s rank" % skill_id)
	_expect(Profile.set_loadout(0, "heavens_wrath") == "", "an ultimate can be slotted")
	_expect(Profile.set_loadout(1, "sword_rain") != "", "a second ultimate cannot be slotted")
	_expect(Profile.set_loadout(2, "heavens_wrath") == "" and Profile.loadout[2] == "heavens_wrath"
			and Profile.loadout[0] != "heavens_wrath", "swapping slots in the loadout")
	Profile.gold = Profile.respec_cost()
	_expect(Profile.respec_all() == "" and Profile.skill_points_spent() == 0 and Profile.gold == 0
			and Profile.loadout.count("") == 4, "reset all")

	var old_save := Profile.to_dict()
	for key in ["skills", "loadout", "char_level", "char_xp"]:
		old_save.erase(key)
	Profile.from_dict(old_save)
	_expect(Profile.loadout == Profile.STARTER_LOADOUT and Profile.skill_rank("whirlwind") == 1, "an old save gets the starter powers")

	# Saves before version 3 have Turkish item names; they must come back in English.
	Profile.reset()
	var turkish_save := Profile.to_dict()
	turkish_save["version"] = 2
	turkish_save["equipped"]["weapon"]["title"] = "Paslı Kılıç"
	(turkish_save["shop"] as Array)[0]["title"] = "Keskin Kılıç"
	Profile.from_dict(turkish_save)
	_expect(Profile.equipped["weapon"].title == "Rusty Sword" and Profile.shop_stock[0].title != "Keskin Kılıç",
			"old Turkish item names are replaced with English ones")


## Writes the loadout and the powers' upgrades straight into the profile (no rule checks).
func _equip_power_set(power_set: Dictionary) -> void:
	Profile.skills.clear()
	var ids: Array[String] = []
	for skill_id: String in power_set:
		Profile.skills[skill_id] = {"rank": 3, "enhanced": true, "choice": power_set[skill_id]}
		# The dash skill needs no slot: it has its own key (Shift).
		if not SkillLibrary.is_dash(skill_id):
			ids.append(skill_id)
	ids.resize(Player.ABILITY_ACTIONS.size())
	Profile.loadout.assign(ids)


## Dev mode (temporary): first the dev save: unlimited gold, cores and skill points, and the
## real save comes back untouched. Then the setting is turned on for this run (--no-save keeps it
## off the disk) over a profile with a few powers and options, which dev mode must leave as it is.
func _start_dev_mode() -> void:
	_dev_mode_before = Settings.dev_mode
	var real_save := JSON.stringify(Profile.to_dict())
	Settings.set_value("dev_mode", true)
	_expect(Profile.in_dev_save and Profile.gold == Profile.DEV_GOLD and Profile.cores == Profile.DEV_CORES
			and Profile.skill_points_free() == Profile.DEV_FREE_SKILL_POINTS,
			"dev mode switches to a dev save with unlimited gold, cores and skill points")
	var kinds := Profile._all_items().map(func(item: Item) -> String: return item.base if not Profile.shop_stock.has(item) else "")
	var missing := ItemGenerator.BASES.values().map(func(bases: Array) -> Array: return bases.filter(func(base: String) -> bool: return not kinds.has(base)))
	_expect(missing.all(func(bases: Array) -> bool: return bases.is_empty()), "and every kind of gear in its stash, to try on")
	_expect(Profile.unlock_node("a1") and Profile.buy(Profile.shop_stock[0]) and Profile.add_skill_rank("fire_wave") == ""
			and Profile.gold == Profile.DEV_GOLD and Profile.cores == Profile.DEV_CORES
			and Profile.skill_points_free() == Profile.DEV_FREE_SKILL_POINTS, "spending in the dev save never runs out")
	Settings.set_value("dev_mode", false)
	_expect(not Profile.in_dev_save and JSON.stringify(Profile.to_dict()) == real_save,
			"turning dev mode off brings the real save back untouched")
	Settings.set_value("dev_mode", true)
	_equip_power_set(POWER_SETS["E"])
	_dev_loadout.assign(Profile.loadout)
	_dev_skills = Profile.skills.duplicate(true)


## Dev mode (temporary): every power in tier order at max rank and Enhanced, with the option the
## profile chose for it, each on its own key. Then every key is held down.
func _check_dev_abilities() -> void:
	var expected: Array[String] = []
	for tier_index in SkillLibrary.TIERS.size():
		for skill_id in SkillLibrary.ids_in_tier(tier_index):
			if not SkillLibrary.is_dash(skill_id):
				expected.append(skill_id)
	var built: Array[String] = []
	for ability in _player.abilities:
		built.append(ability.skill_id if ability else "")
	_expect(built == expected, "dev mode builds every power in tier order (%s)" % ", ".join(built))
	_expect(_player.abilities.all(func(ability: Ability) -> bool:
			return ability != null and ability.rank == SkillLibrary.MAX_RANK and ability.enhanced \
					and ability.choice == Profile.skill_state(ability.skill_id)["choice"]),
			"every dev mode power is at max rank and Enhanced, with the profile's option")
	_expect(Profile.loadout == _dev_loadout and Profile.skills == _dev_skills, "dev mode leaves the profile's loadout and skills alone")
	_expect(_player.dash != null and _player.dash.skill_id == SkillLibrary.DASH_SKILL and _player.dash.rank == SkillLibrary.MAX_RANK
			and _player.dash.enhanced, "dev mode's Shadow Dash on Shift is at max rank")
	# Dev mode starts silent and M turns the sound on and off (the test is silenced again at once).
	Audio.silence(false)
	var silent_at_start := Audio.is_muted()
	Audio.toggle_dev_mute()
	var heard := not Audio.is_muted()
	Audio.toggle_dev_mute()
	var silent_again := Audio.is_muted()
	Audio.silence(true)
	_expect(silent_at_start and heard and silent_again, "dev mode starts silent and M turns the sound on and off")
	_expect(_main.hud._slots.size() == expected.size() + 2, "the HUD shows every dev mode power, the roll and Shadow Dash")
	_player.take_damage(_player.max_health * 10.0, true)
	_expect(not _player._is_dead and is_equal_approx(_player.health, 1.0), "a dev mode hero takes damage but can't die")
	_player.heal(_player.max_health)
	var keys: Array[String] = []
	for i in _player.abilities.size():
		var key := UiKit.key_name(Player.action_for(i))
		_expect(key != "?" and not keys.has(key), "power slot %d has its own key" % (i + 1))
		keys.append(key)
		Input.action_press(Player.action_for(i))
	print("Dev mode keys: %s" % " ".join(keys))


## Dev mode (temporary): every held key fired its power on the first frame; after a few seconds
## the pause screen lists every key, then the keys are let go and the setting is restored.
func _drive_dev() -> void:
	_walk_in_circles()
	_dev_frames += 1
	if _dev_frames == 2:
		var idle := _player.abilities.filter(func(ability: Ability) -> bool: return ability.cooldown_left <= 0.0)
		_expect(idle.is_empty(), "every dev mode key fired its power")
	if _took_pause_shot:
		for i in _player.abilities.size():
			Input.action_release(Player.action_for(i))
		Settings.set_value("dev_mode", _dev_mode_before)
		_finish("Dev mode checks done")
	elif _elapsed >= DEV_SECONDS:
		_main._on_pause_toggle_requested()
		_main.pause_screen._show_page(_main.pause_screen._controls_page)
		_expect(_main.pause_screen._controls.get_child_count() == _player.abilities.size() + 9 + int(OS.is_debug_build()),
				"the pause screen lists every power's key and the mute key")
		_pause_shot_frames = 0


func _drive_hub() -> void:
	_frames += 1
	match _frames:
		6:
			# The power row: the four keys, then Shift for Shadow Dash (not learned yet); clicking it
			# opens Shadow Dash in the Skills tab.
			var powers := (_hub._panels[0] as PreparePanel)._power_row
			var dash_slot := powers.get_child(powers.get_child_count() - 1) as Button
			var dash_texts := dash_slot.find_children("*", "Label", true, false).map(func(label: Label) -> String: return label.text)
			_expect(powers.get_child_count() == Player.ABILITY_ACTIONS.size() + 1 and dash_texts.has("Shadow Dash")
					and dash_texts.has("not learned"), "the camp shows Shadow Dash's key (not learned yet) after the four power slots")
			dash_slot.pressed.emit()
			_expect(_hub._current_tab == 2 and (_hub._panels[2] as SkillsPanel)._selected == SkillLibrary.DASH_SKILL,
					"the camp's dash slot opens Shadow Dash in the Skills tab")
			_hub.show_tab(1)
		10:
			_screenshot("equipment")
			if not Profile.stash.is_empty():
				(_hub._panels[1] as EquipmentPanel)._select(Profile.stash[0])
		13:
			_screenshot("equipment_selected")
			_hub.show_tab(2)
		17:
			_screenshot("skills")
			var skills_panel := _hub._panels[2] as SkillsPanel
			skills_panel._select("fire_wave")
		19:
			_screenshot("skills_selected")
			_hub.show_tab(3)
		23:
			_screenshot("shop")
			_hub.show_tab(4)
		28:
			_screenshot("tree")
			var tree_panel := _hub._panels[4] as CoreTreePanel
			tree_panel._select("a2")
			tree_panel._on_unlock_pressed()
			_expect(Profile.unlocked.has("a2") and Profile.cores == 4, "unlocking a node from the tree screen")
		33:
			_screenshot("tree_after")
			_hub.show_tab(5)
		36:
			_screenshot("settings")
			_hub.show_tab(0)
		76:
			# Back on the Prepare screen once its hero preview (and the fire beside it) has been
			# drawn for a while: taken on its first frames, the preview is still black.
			_screenshot("prepare")
			_hub.show_tab(2)
		_ when _frames > 76:
			_check_power_panels(_frames - 77)


## Shows every power in the Skills tab, first unlearned and then with all it can have, one every 3 frames: whatever its
## texts and buttons, the camp needs no more room than the interface has, or the Start Run button under the panel
## would slide off the screen. (The room it needs, not where it is: without a window the screen has another size.)
func _check_power_panels(step: int) -> void:
	var powers := SkillLibrary.SKILLS.keys()
	var index := step / 3
	if index >= powers.size() * 2:
		_finish("Camp")
		return
	var skill: String = powers[index % powers.size()]
	var whole := index >= powers.size()
	if step % 3 == 0:
		# At level 60 what a refund costs is at its longest too.
		Profile.char_level = 60 if whole else 5
		Profile.skills[skill] = {"rank": SkillLibrary.MAX_RANK if whole else 0, "enhanced": whole, "choice": "a" if whole else ""}
		(_hub._panels[2] as SkillsPanel)._select(skill)
	elif step % 3 == 2:
		var camp := _hub._panels[2] as Control
		while camp.get_parent() is Container:
			camp = camp.get_parent() as Control
		var room := Vector2(ProjectSettings.get_setting("display/window/size/viewport_width"),
				ProjectSettings.get_setting("display/window/size/viewport_height"))
		var needs := camp.get_combined_minimum_size()
		_expect(needs.x <= room.x and needs.y <= room.y,
				"the camp's Skills tab fits the screen with %s %s (needs %s)" % [skill, "maxed" if whole else "unlearned", needs])


func _expect(condition: bool, message: String) -> bool:
	if not condition:
		_failures.append(message)
		print("  ✗ %s" % message)
	return condition


## The test's sword arm (AUTOFIGHT): it aims at the nearest enemy in reach, or else something
## breakable, and holds the left click while there is one; with nothing in reach it aims at the
## nearest enemy farther off (so aimed powers go its way) and lets go.
func _autofight() -> void:
	var here := _player.global_position
	var reach := _player.swing_reach()
	var target := Game.nearest_enemy(here, reach + 0.5)
	var aim_at := target.global_position if target else Vector3.INF
	if target == null and Game.breakables:
		aim_at = Game.breakables.nearest(here, reach)
	if aim_at == Vector3.INF:
		var far := Game.nearest_enemy(here, 40.0)
		if far:
			_player.aim_point = far.global_position
		_hold_attack(false)
		return
	_player.aim_point = aim_at
	_hold_attack(true)


## Presses or lets go of the left click, the way a real click arrives (the hero hears it unless the
## interface takes it).
func _hold_attack(held: bool) -> void:
	if held == _attack_held:
		return
	_attack_held = held
	if held:
		var press := InputEventAction.new()
		press.action = Player.ATTACK_ACTION
		press.pressed = true
		Input.parse_input_event(press)
	else:
		Input.action_release(Player.ATTACK_ACTION)


func _set_axis(positive: String, negative: String, value: float) -> void:
	if value >= 0.0:
		Input.action_press(positive, value)
		Input.action_release(negative)
	else:
		Input.action_press(negative, -value)
		Input.action_release(positive)


func _screenshot(label: String) -> void:
	if _screenshot_dir.is_empty() or DisplayServer.get_name() == "headless":
		return
	var image := get_viewport().get_texture().get_image()
	image.save_png(_screenshot_dir.path_join("%s_%s.png" % [_scenario, label]))


func _finish(message: String, quit := true) -> void:
	_finished = true
	var passed := _failures.is_empty()
	var real_seconds := (Time.get_ticks_usec() - _started_usec) / 1000000.0
	var details := ""
	if _player:
		details = " | game time %s, level %d, kills %d, peak %d enemies" % [
				UiKit.format_time(Game.run_time), _player.level, Game.kills, _peak_enemies]
	print("%s — %s: %s%s, real time %.1f s" % ["PASSED" if passed else "FAILED", _scenario, message, details, real_seconds])
	for action in Player.ABILITY_ACTIONS:
		Input.action_release(action)
	for action in [Player.DASH_ACTION, Player.DODGE_ACTION, Player.ATTACK_ACTION]:
		Input.action_release(action)
	if quit:
		# The run is stopped and freed first, during a normal frame. Headless, nothing is drawn, so
		# the renderer only takes in new materials (a fresh effect, a boss's tint) when it next
		# updates; one freed before that prints a material error. One forced draw takes them in.
		if is_instance_valid(_main):
			_main.process_mode = Node.PROCESS_MODE_DISABLED
			RenderingServer.force_draw(false)
			_main.queue_free()
		Audio.quit_quietly(0 if passed else 1)

