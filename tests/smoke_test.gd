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
##   hub         exercises the profile, both trees, runes and selling, and shows every camp tab; the hero turns with a
##               drag, and a double click on an item wears it or takes it off
##   powers      plays 30 s with loadout --set=A..I; the nine sets cover the three forms of every power, each with every
##               rule of the tree, a crown and a rune in the weapon
##   horde       one skeleton at a time: its swing can be stepped out of and lands after the
##               windup, ring spawns climb out of the ground first; a blow makes one flinch, a heavy one
##               makes it reel, a giant hardly feels a light one; each thing that kills them (steel, a
##               heavy blow, fire, ice, spirits, lightning) leaves its own kind of body, no more than
##               there's room for when sixty die at once, and all of it returns to the pools
##   controls    the keys and the mouse: the hero faces the way it walks and the mouse while it strikes, Shift does
##               nothing until Shadow Dash is learned, a roll to the side (Space) turns the hero into it
##               and slips through a skeleton without pushing or hurting it, no damage lands meanwhile,
##               the cooldown holds the next one, standing still it rolls back still facing the mouse,
##               running round a circle its sword arm hangs down whichever way it goes,
##               and a held left click goes through the chain of three strikes toward the mouse, the
##               third the hardest, hitting what's in front only; no weapon's strike goes behind the
##               hero, and the HUD's bar is the same on both sides
##   storm       Chain Storm, the daggers' special move: whatever the keys and the mouse do, the hero stands on
##               feet that neither slide nor turn while both daggers are gone from his hands and go round him on
##               chains; all those around him are struck again and again and thrown back, nobody out of their
##               reach is, and then both are whole in his hands again. A pause holds the chains still, and a hero
##               who dies in it has his daggers back
##   casts       the powers that are more than one blow. Soul Chain lifts the hero off the ground and drags in
##               whomever its chains seize, goes off with nobody there too, and a roll before the chains are out
##               spares everyone. Piercing Arrow flies on a tap; with the key held it stays on the string, hits
##               harder and goes where the mouse points once the key is let go, or as soon as he rolls. Blood Bond
##               gives back a tenth of what he deals, nothing without a blow, and its options make a shield and a
##               burst of it. Meteor Rain strikes those around him. Then Shadow Dash: straight at a wall it stops
##               in front of it without sliding off to a side, and only grazing it goes on along it. Last, turning
##               where he stands takes the hero a moment, and his feet step round with him
##   epics       one epic power (--power=<skill id>) as it is and in its three forms: it hurts those it should and as much
##               as it should, leaves the others alone, does what each form promises, nothing hurts the hero while it
##               has him, and he's whole and free again after it
##   specials    each weapon's special move, on a right click: it deals what it should to those it reaches,
##               stuns its share of them and leaves everyone else alone, the hero ends where he should, and
##               the weapon is whole in his hand after it; a second click waits for the cooldown. A roll breaks
##               each of them off, another weapon brings its own without cooling it down any sooner, a power
##               asked for meanwhile comes right after it, a left click held or made meanwhile strikes as soon as
##               the move's last blow has landed, and a hero who dies in one falls. With the right click set to
##               walk, he walks to the mouse with it and the move is on Q
##   weapons     every kind of weapon there is: it handles as its card says, its card names its trait and what it does, a
##               sword stands on its point at rest, and what each trait promises happens when its weapon strikes
##   map         the Ash Fortress as the game builds it from its layout: the start, exit sites,
##               colliders and lava; lava burns the character and the horde but not on a bridge;
##               spawns stay out of walls and lava; an enemy finds its way around the inner wall
##   camera      the views behind the hero: 10 m back and 4 m above his head, turned the hero walks where it looks and
##               aims at the enemy ahead, it comes nearer before a wall and never ends up behind one; and a power's key
##               that stays down uses it once
##   heights     the corner with heights: the ground is as high as its layout says; the hero walks up the stairs, is held
##               by a terrace's side, rolls up onto it, falls when he walks over its edge, and dashes across the
##               broken bridge without touching the lava, while one who falls in burns and walks out again; a
##               soldier comes up after him by the stairs, a rogue straight up the wall; a heavy blow
##               throws one over the edge, which hurts it and leaves it lying; a blade doesn't reach two levels down,
##               and the way to the far bank leads over a bridge
##   dev         Dev mode (temporary): the dev save (unlimited gold, cores and skill points; the
##               real save comes back untouched), a hero that can't die, then every power at max
##               rank on its own key, all keys held for a few seconds, and every kind of weapon in the bag,
##               one after the other in his hand with Z; the saved settings are left alone
##   fx          a power's look: one power (--power=<skill id>, fire_wave by default, or swing for
##               the Sword Swing alone, the left click held; --choice=a|b|c
##               for a form) used at a group of skeletons; checks that it was used,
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
##               stays there until the hero walks off and comes back; Esc and a click outside close it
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
## storm: how far his feet may slide (m) and turn (radians) while the chains go round the hero.
const STORM_SLIDE := 0.05
const STORM_TURN := 0.12
## casts: how far off (m) the wall stands that he dashes at, and how thick it is.
const WALL_AT := 5.0
const WALL_THICKNESS := 0.6
## specials: who stands round the hero: how far (m), how far to the left of the mouse (degrees) and how many plain
## strikes' worth the move should deal him (from, to); how many of them it stuns at least; and how far it takes
## the hero ahead (m, from, to).
const SPECIALS := {
	"Sword": {"stunned": 4, "ahead": Vector2(-0.05, 0.05), "around": [[1.7, 0, 6.5, 6.5], [1.7, 90, 6.5, 6.5], [1.7, 180, 6.5, 6.5], [1.7, 270, 6.5, 6.5],
			[4.4, 20, 1.0, 1.0], [4.4, 90, 1.0, 1.0], [4.4, 160, 1.0, 1.0], [4.4, 220, 1.0, 1.0], [4.4, 300, 1.0, 1.0], [7.4, 60, 0.0, 0.0], [7.4, 240, 0.0, 0.0]]},
	"Axe": {"stunned": 1, "ahead": Vector2(-0.05, 0.05), "around": [[3.0, 0, 2.0, 4.0], [3.0, 40, 2.0, 4.0], [3.0, 62, 2.0, 4.0], [3.0, -40, 2.0, 4.0],
			[3.0, -62, 2.0, 4.0], [3.2, 125, 0.0, 0.0], [3.2, -125, 0.0, 0.0], [3.0, 180, 0.0, 0.0], [7.4, 0, 0.0, 0.0]]},
	"Daggers": {"stunned": 0, "ahead": Vector2(-0.05, 0.05), "around": [[2.0, 0, 1.2, 6.0], [3.0, 60, 1.2, 6.0], [3.8, 120, 1.2, 6.0], [2.0, 180, 1.2, 6.0],
			[3.0, 240, 1.2, 6.0], [3.8, 300, 1.2, 6.0], [5.6, 30, 0.0, 0.0], [5.6, 210, 0.0, 0.0]]},
	"Spear": {"stunned": 0, "ahead": Vector2(4.0, 7.0), "around": [[2.4, 0, 1.2, 9.0], [2.4, 50, 1.2, 9.0], [2.4, -50, 1.2, 9.0], [8.0, 0, 1.2, 9.0],
			[2.2, 180, 0.0, 0.0], [7.0, 90, 0.0, 0.0], [7.0, -90, 0.0, 0.0]]},
}
const TIMEOUT_SECONDS := 1200.0
const STARTING_EQUIPMENT := 7
## The systems scenario opens the pause screen once at this time, for a screenshot of it.
const PAUSE_SHOT_TIME := 30.0
## XP that should reach the character level on an escape (the first level needs 400).
const TEST_RUN_XP := 450
## Loadouts for the powers scenario: {power: its form}, with every rule of the tree and a crown (SET_CROWNS).
## The nine sets cover the forms of the twelve ordinary powers that go on a key (epics: the epic ones).
const POWER_SETS := {
	"A": {"fire_wave": "a", "war_cry": "a", "meteor_rain": "a", "piercing_arrow": "a"},
	"B": {"fire_wave": "b", "war_cry": "b", "meteor_rain": "b", "piercing_arrow": "b"},
	"C": {"fire_wave": "c", "war_cry": "c", "meteor_rain": "c", "piercing_arrow": "c"},
	"D": {"frost_nova": "a", "lightning_spear": "a", "heavens_wrath": "a", "earthquake_leap": "a"},
	"E": {"frost_nova": "b", "lightning_spear": "b", "heavens_wrath": "b", "earthquake_leap": "b"},
	"F": {"frost_nova": "c", "lightning_spear": "c", "heavens_wrath": "c", "earthquake_leap": "c"},
	"G": {"soul_chain": "a", "blood_bond": "a", "ancestor_spirits": "a", "skyfall": "a"},
	"H": {"soul_chain": "b", "blood_bond": "b", "ancestor_spirits": "b", "skyfall": "b"},
	"I": {"soul_chain": "c", "blood_bond": "c", "ancestor_spirits": "c", "skyfall": "c"},
}
## The crown that's open with each of them (one at a time), beside every rule and bridge there is, and the rune in the
## weapon.
const SET_CROWNS := {"A": "mountain", "B": "pyre", "C": "windborne", "D": "eye_of_the_storm", "E": "blood_price", "F": "mountain", "G": "pyre",
		"H": "windborne", "I": "blood_price"}
## Dev mode (temporary): how long the dev scenario holds every key.
const DEV_SECONDS := 26.0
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
const FX_LENGTHS := {"swing": 3.0, "fire_wave": 3.6, "soul_chain": 2.5, "frost_nova": 4.5, "shadow_dash": 2.5,
		"blood_bond": 7.5, "earthquake_leap": 3.5, "war_cry": 7.5, "heavens_wrath": 3.5, "meteor_rain": 8.6,
		"skyfall": 5.5, "piercing_arrow": 2.5, "lightning_spear": 5.0, "ancestor_spirits": 12.0}
## Powers that deal no damage of their own.
const FX_HARMLESS: Array[String] = ["war_cry", "blood_bond"]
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
var _storm_step := 0
var _storm_mark := 0.0
## Where the hero stood, how he faced and how his feet stood once the chains were out, and how far he, his facing
## and his feet have strayed since (m, radians); how far the first chain had gone round when the game was paused;
## frames with a dagger where it shouldn't be, and all of them.
var _storm_stand := Vector3.ZERO
var _storm_yaw := 0.0
var _storm_feet: Array[Transform3D] = []
var _storm_strayed := Vector4.ZERO
var _storm_turned := 0.0
var _storm_wrong := 0
var _storm_seen := 0
var _epics_begun := false
var _heights_begun := false
var _camera_begun := false
var _casts_step := 0
var _casts_mark := 0.0
## storm, casts: those the hero's powers should reach, and those out of their reach.
var _casts_near: Array[Enemy] = []
var _casts_far: Array[Enemy] = []
## Where the hero stood and how far he has strayed from there or from his way (m), how high his lower foot was then and
## how high it has been since, what his health was, and whether the chains held everyone they should.
var _casts_start := Vector3.ZERO
var _casts_strayed := 0.0
var _casts_ground := 0.0
var _casts_high := 0.0
var _casts_health := 0.0
var _casts_drawn := 0.0
var _casts_held := false
## Which way he dashes at which wall, and which of his legs have stepped.
var _casts_way := Vector3.ZERO
var _casts_wall: StaticBody3D
var _casts_stepped: Dictionary[int, bool] = {}
## weapons: the step it's at and since when, and whom the last strike was at.
var _arms_step := 0
var _arms_mark := 0.0
var _arms_kind := 0
var _arms_taken := 0.0
## The share of their health those the test has hurt began with.
var _arms_share := 1.0
var _arms_enemies: Array[Enemy] = []
var _special_step := 0
var _special_mark := 0.0
var _special_weapon := 0
var _special_around: Array[Enemy] = []
var _special_start := Vector3.ZERO
## How the weapons lay in his hands before the first of them, and what a plain strike deals.
var _special_held: Array[Transform3D] = []
var _special_blow := 1.0
var _special_seen := 0
var _map_step := 0
var _map_mark := 0.0
var _map_health := 0.0
var _map_enemy: Enemy
## Dev mode (temporary): the setting, profile loadout and skills before the dev scenario.
var _dev_mode_before := false
var _dev_loadout: Array[String] = []
var _dev_skills: Array[String] = []
var _dev_frames := 0
var _dev_weapons: Array[String] = []
var _own_weapon: Item
var _dev_family := ""
var _dev_fired := {}
## fx: the power, its form, the frame folder and the progress.
var _fx_power := "fire_wave"
var _fx_choice := ""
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
## hub: the item it wears and takes off again.
var _hub_item: Item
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
		_equip_power_set(_power_set)
	if _scenario == "fx":
		_open_only([_fx_power] if _fx_power != "swing" else [])
		if _fx_choice != "":
			Profile.forms[_fx_power] = _fx_choice
		Profile.loadout.assign(["" if SkillLibrary.is_dash(_fx_power) or _fx_power == "swing" else _fx_power, "", "", ""])
	if _scenario == "casts":
		_open_only(["soul_chain", "piercing_arrow", "blood_bond", "meteor_rain", "shadow_dash"])
		Profile.loadout.assign(["soul_chain", "piercing_arrow", "blood_bond", "meteor_rain"])
	if _scenario == "epics":
		_open_only([_fx_power, "war_cry"])
		Profile.loadout.assign([_fx_power, "war_cry", "", ""])
	if _scenario == "weapons":
		_open_only([])
		Profile.loadout.assign(["", "", "", ""])
	if _scenario == "specials":
		_open_only(["frost_nova"])
		Profile.loadout.assign(["frost_nova", "", "", ""])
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
		"horde", "map", "heights", "camera":
			# Only the test's own enemies: no spawns, and the character neither moves nor attacks.
			Game.spawner.intensity = 0.0
			_player.set_physics_process(false)
		"controls", "storm", "casts", "epics", "specials", "weapons":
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
			_expect(_player.dash != null and _player.dodge is Dodge and _player.dash.kind == SkillTree.dash_bough(Profile.loadout),
					"the dash is on Shift, of the powers' bough, and the roll on Space")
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
	if _scenario in ["horde", "controls", "map", "heights", "camera", "boss_arena", "elite", "epics", "dev"]:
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
	if _inventory.visible and _player.pending_boons == 0 and not _level_up.visible and _scenario != "loot":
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
		"camera":
			if not _camera_begun:
				_camera_begun = true
				_run_camera()
		"heights":
			if not _heights_begun:
				_heights_begun = true
				_run_heights()
		"controls":
			_drive_controls()
		"storm":
			_drive_storm()
		"casts":
			_drive_casts()
		"epics":
			if not _epics_begun:
				_epics_begun = true
				_run_epics()
		"specials":
			_drive_specials()
		"weapons":
			_drive_weapons()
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
		"storm":
			return 20.0
		"casts", "epics", "specials", "heights", "camera":
			return 60.0
		"weapons":
			return 30.0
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
			if since >= 0.35:
				Input.action_release(Player.DASH_ACTION)
				_screenshot("walk")
				_expect(here.x > _controls_start.x + 1.6 and absf(here.z - _controls_start.z) < 0.2 and not _player.is_dashing(),
						"the hero walks east and Shift doesn't dash")
				_expect(_faces(Vector3.RIGHT) and _player.animator.way().y > 0.95, "walking, the hero faces the way it goes, not the mouse")
				_hold_attack(true)
				_controls_mark = _elapsed
				_controls_step = 101
		101:
			if since >= 0.25:
				_hold_attack(false)
				_screenshot("strafe")
				_expect(_faces(north), "striking on the way, the hero turns to the mouse")
				_expect(_player.animator.way().x > 0.95, "striking to a side, the legs step the way the hero goes")
				_controls_mark = _elapsed
				_controls_step = 102
		102:
			if since >= 0.4:
				_expect(_faces(Vector3.RIGHT), "after the strike, the hero faces the way it goes again")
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
				_expect(_player.is_dashing() and _faces(Vector3.RIGHT), "the hero rolls the way it walks")
				_controls_step = 4
		4:
			if not _player.is_dashing():
				var rolled := here.x - _controls_start.x
				print("Roll: %.2f m east, through a skeleton" % rolled)
				_expect(rolled > 3.9 and rolled < 5.0, "the roll covers about 4.6 m")
				_expect(_controls_enemy.health == _controls_enemy.max_health, "the roll doesn't hurt the skeleton it slips through")
				_expect(_controls_enemy.global_position.distance_to(_controls_enemy_at) < 0.05, "the roll doesn't push the skeleton")
				_expect(_player.dodge.cooldown_left > 0.4, "the roll waits for its cooldown")
				_controls_step = 5
		5:
			if since >= 0.5:
				_set_axis("move_right", "move_left", 0.0)
				_controls_start = here
				Input.action_press(Player.DODGE_ACTION)
				_controls_mark = _elapsed
				_controls_step = 6
		6:
			if since >= 0.12:
				Input.action_release(Player.DODGE_ACTION)
				_expect(here.distance_to(_controls_start) < 0.05, "no second roll before the cooldown ends")
				_expect(_faces(Vector3.RIGHT), "standing still, the hero keeps facing the way it went")
				_controls_mark = _elapsed
				_controls_step = 7
		7:
			# Standing still, once the roll is ready again: it goes back.
			if _player.dodge.cooldown_left <= 0.0 and since >= 0.3 and not _player.is_dashing():
				_controls_start = here
				Input.action_press(Player.DODGE_ACTION)
				_controls_mark = _elapsed
				_controls_step = 8
		8:
			if since >= 0.15:
				Input.action_release(Player.DODGE_ACTION)
				_screenshot("roll_back")
				_expect(_player.is_dashing() and _faces(Vector3.RIGHT), "rolling back, the hero keeps facing ahead")
				_controls_step = 9
		9:
			if not _player.is_dashing():
				var way := here - _controls_start
				_expect(way.length() > 3.9 and way.normalized().dot(Vector3.LEFT) > 0.95,
						"standing still, the roll goes back from where the hero faces (%.1f m)" % way.length())
				# Striking at the mouse while it walks away from it: a backpedal.
				_set_axis("move_down", "move_up", 1.0)
				_hold_attack(true)
				_controls_start = here
				_controls_mark = _elapsed
				_controls_step = 91
		91:
			if since >= 0.5:
				_screenshot("backpedal")
				_set_axis("move_down", "move_up", 0.0)
				_hold_attack(false)
				_expect((here - _controls_start).dot(-north) > 2.0 and _player.animator.way().y < -0.95 and _faces(north),
						"striking while it walks away from the mouse, the hero backpedals, facing it")
				_controls_mark = _elapsed
				_controls_step = 92
		92:
			# Running once round a small circle, facing the mouse to the north: every way it can step while it strikes,
			# the ones between two clips too.
			_player.face_mouse(0.1)
			var turn := TAU * since / CONTROLS_CIRCLE_SECONDS
			_set_axis("move_right", "move_left", sin(turn))
			_set_axis("move_down", "move_up", cos(turn))
			if since > 0.5:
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
				# Daggers come in pairs, swing faster than the sword and reach less far.
				var sword: Item = Profile.equipped.get("weapon")
				var daggers := ItemGenerator.roll(Item.Rarity.COMMON, "weapon")
				daggers.base = "Daggers"
				Profile.wear("weapon", daggers)
				_player.refresh_equipment()
				_player._attack_timer = 0.0
				_player.swing(north)
				var quick := _player._attack_timer
				var short := _player.swing_reach()
				var held := _player.weapons()
				var idle := _player.animator._ground[&"Idle"]
				_expect(held.all(func(mesh: MeshInstance3D) -> bool: return mesh.visible and mesh.mesh == PropLook.item_mesh("Daggers")),
						"the hero holds a dagger in each hand")
				_expect(idle.animation == &"Daggers_Idle", "the hero stands the way of his daggers")
				Profile.wear("weapon", sword)
				_player.refresh_equipment()
				_expect(held[0].mesh == PropLook.item_mesh(sword.base if sword else "Sword") and not held[1].visible,
						"the hero holds the sword again, alone, once it's worn again")
				_expect(idle.animation == &"Idle", "the hero stands the way of the sword again")
				_player._attack_timer = 0.0
				_player.swing(north)
				_expect(quick < _player._attack_timer * 0.8 and short < _player.swing_reach() * 0.9,
						"daggers swing faster than the sword and reach less far")
				_check_worn_looks()
				_finish("Controls checks done")


## The hero faces that way, or very nearly.
func _faces(way: Vector3) -> bool:
	return absf(angle_difference(_player.facing_yaw(), Player._yaw_towards(way))) < 0.15


## Every weapon strikes ahead: when a strike lands, its blades are in front of the hero, and they never swing
## on behind it.
func _check_strikes() -> void:
	var behind: Array[String] = []
	for strike: StringName in StrikeMoves.ALL:
		var move: Dictionary = StrikeMoves.ALL[strike]
		var lands := clampf(inverse_lerp(float(move["from"]), float(move["to"]), float(move["hit"])), 0.0, 1.0)
		for path: Array in move["paths"]:
			var tips: PackedVector3Array = path[1]
			var landing := tips[roundi(lands * (tips.size() - 1))]
			var last := tips[tips.size() - 1]
			# (The model faces +Z.)
			if absf(atan2(landing.x, landing.z)) > deg_to_rad(60.0) or absf(atan2(last.x, last.z)) > deg_to_rad(125.0):
				behind.append(strike)
	_expect(behind.is_empty(), "every strike lands in front of the hero and ends before going behind it (not: %s)" % ", ".join(behind))
	# A chain is one movement: where a strike gives way to the next, his hands are where that one starts.
	var player := _player.animator.get_node(_player.animator.anim_player) as AnimationPlayer
	var apart: Array[String] = []
	for strike: StringName in StrikeMoves.ALL:
		var next := StringName("%s_%d" % [strike.get_slice("_", 0), strike.get_slice("_", 1).to_int() % 3 + 1])
		var one := player.get_animation(strike)
		var other := player.get_animation(next)
		for track in one.get_track_count():
			if one.track_get_type(track) != Animation.TYPE_ROTATION_3D:
				continue
			var there := one.rotation_track_interpolate(track, float(StrikeMoves.ALL[strike]["next"]))
			var here := other.rotation_track_interpolate(other.find_track(one.track_get_path(track), Animation.TYPE_ROTATION_3D), 0.0)
			if there.angle_to(here) > deg_to_rad(12.0):
				apart.append("%s %s %.0f" % [strike, one.track_get_path(track).get_concatenated_subnames(), rad_to_deg(there.angle_to(here))])
	_expect(apart.is_empty(), "every strike runs on into the next (not: %s)" % ", ".join(apart.slice(0, 8)))


## storm: one step at a time; each waits for the moment it checks.
func _drive_storm() -> void:
	var since := _elapsed - _storm_mark
	var here := _player.global_position
	# The mouse runs round the hero all the while.
	_player.aim_point = here + Vector3.FORWARD.rotated(Vector3.UP, _elapsed * 2.3) * 6.0
	match _storm_step:
		0:
			if _elapsed < 0.5:
				return
			_wear_weapon("Daggers")
			# Eight round the hero, near and far, and four out of the chains' reach.
			for i in 8:
				_casts_near.append(_ice([1.5, 3.6, 2.3, 3.0][i % 4], 45.0 * i))
			for i in 4:
				_casts_far.append(_ice(5.8, 90.0 * i + 20.0))
			_begin_storm()
			_storm_step = 1
		1:
			if _player.is_in_move():
				_watch_storm()
				if _storm_seen == 40:
					_screenshot("chain_storm")
				return
			if since < 0.2:
				return
			_check_storm()
			_begin_storm()
			_storm_step = 2
		2:
			# Paused, the chains hang where they are, and go on from there.
			if since < 0.7:
				return
			_main._on_pause_toggle_requested()
			_storm_turned = _player.special._chains[0].turned
			_storm_mark = _elapsed
			_storm_step = 3
		3:
			if since < 0.4:
				return
			_expect(get_tree().paused and _player.is_in_move() and is_equal_approx(_player.special._chains[0].turned, _storm_turned),
					"the chains hang still while the game is paused")
			_main._on_pause_toggle_requested()
			_storm_mark = _elapsed
			_storm_step = 4
		4:
			if since < 0.1 or (_player.is_in_move() and since < 3.0):
				return
			_expect_whole("Daggers", "after a pause in the middle of it")
			_begin_storm()
			_storm_step = 5
		5:
			if since < 0.8:
				return
			_set_axis("move_right", "move_left", 0.0)
			_expect(_player.is_in_move() and not _player.weapons()[0].visible, "the chains go round once more")
			# Death: the daggers are back in the hands that fall.
			_kill_player()
			_expect(_player.health <= 0.0 and not _player.is_in_move() and _player.animator.held_clip() == &"Death", "a hero who dies in the storm falls")
			_expect_whole("Daggers", "in a dead hero's hands")
			_finish("Chain Storm checks done")


## Asks for the special move, moving east meanwhile (or trying to).
func _begin_storm() -> void:
	_storm_feet.clear()
	_storm_strayed = Vector4.ZERO
	_storm_wrong = 0
	_storm_seen = 0
	_player.special.cooldown_left = 0.0
	_set_axis("move_right", "move_left", 1.0)
	_click(MOUSE_BUTTON_RIGHT, true)
	_click(MOUSE_BUTTON_RIGHT, false)
	_storm_mark = _elapsed


## Every frame of the storm: where the daggers are and, once the hero stands and the chains are out, how far he,
## his facing and his feet stray.
func _watch_storm() -> void:
	var chains: Array[DaggerChain] = _player.special._chains
	var held := _player.weapons()
	_storm_seen += 1
	if range(2).any(func(i: int) -> bool: return held[i].visible == chains[i].is_out):
		_storm_wrong += 1
	if not chains[0].is_out or chains[0].is_reeling or _player.velocity.length() > 0.01:
		return
	var feet := _feet()
	if _storm_feet.is_empty():
		_storm_feet = feet
		_storm_stand = _player.global_position
		_storm_yaw = _player.facing_yaw()
	_storm_strayed.x = maxf(_storm_strayed.x, _storm_stand.distance_to(_player.global_position))
	_storm_strayed.y = maxf(_storm_strayed.y, absf(angle_difference(_storm_yaw, _player.facing_yaw())))
	for i in 2:
		_storm_strayed.z = maxf(_storm_strayed.z, feet[i].origin.distance_to(_storm_feet[i].origin))
		_storm_strayed.w = maxf(_storm_strayed.w, feet[i].basis.get_rotation_quaternion().angle_to(_storm_feet[i].basis.get_rotation_quaternion()))


## The storm is over: he stood, everyone in reach was struck more than once and thrown back, and the daggers are whole.
func _check_storm() -> void:
	var blow := _player.strike_damage()
	var struck := _casts_near.map(func(enemy: Enemy) -> float: return _taken(enemy) / blow)
	var nearest := 9.0
	for enemy in _casts_near:
		nearest = minf(nearest, enemy.global_position.distance_to(_storm_stand))
	print("Chain Storm: %d frames; the hero strayed %.3f m, his facing %.3f, his feet %.3f m and %.3f radians; dealt %s strikes' worth; nearest %.1f m" % [
			_storm_seen, _storm_strayed.x, _storm_strayed.y, _storm_strayed.z, _storm_strayed.w,
			", ".join(struck.map(func(blows: float) -> String: return "%.1f" % blows)), nearest])
	_expect(_storm_seen > 80 and not _storm_feet.is_empty() and _storm_strayed.x < 0.01 and _storm_strayed.y < 0.05,
			"the hero stands and faces one way while the chains go round")
	_expect(_storm_strayed.z < STORM_SLIDE and _storm_strayed.w < STORM_TURN, "his feet neither slide nor turn")
	_expect(_storm_wrong == 0, "the daggers are gone from his hands while they're on chains, and only then (%d frames wrong)" % _storm_wrong)
	var pass_worth: float = _player.special.damage
	_expect(struck.min() >= pass_worth * 2.0 - 0.01, "all those around him are struck more than once")
	_expect(_casts_far.all(func(enemy: Enemy) -> bool: return _taken(enemy) == 0.0), "nobody out of the chains' reach is")
	_expect(nearest > 2.8, "the chains throw them back")
	_expect_whole("Daggers", "after the storm")


## casts: one step at a time; each waits for the moment it checks.
func _drive_casts() -> void:
	var since := _elapsed - _casts_mark
	var here := _player.global_position
	var north := Vector3.FORWARD
	var chain := _player.abilities[0] as BodyMove
	var arrow := _player.abilities[1]
	var bond := _player.abilities[2]
	var rain := _player.abilities[3]
	match _casts_step:
		0:
			if _elapsed < 0.5:
				return
			# Five hunting the hero in the chains' reach, and two out of it.
			_player.aim_point = here + north * 6.0
			for spot: Array in [[3.0, 20.0], [5.0, 100.0], [6.5, 170.0], [8.0, 240.0], [8.4, 310.0]]:
				var enemy := _ice(spot[0], spot[1])
				enemy._freeze_time = 0.0
				_casts_near.append(enemy)
			_casts_far = [_ice(11.5, 0.0), _ice(11.5, 180.0)]
			_casts_start = here
			_casts_strayed = 0.0
			_casts_ground = _lower_foot()
			_casts_high = _casts_ground
			_casts_held = true
			_cast(0)
			_casts_step = 1
		1:
			_let_go(0)
			if chain.is_on():
				_casts_high = maxf(_casts_high, _lower_foot())
				_casts_strayed = maxf(_casts_strayed, here.distance_to(_casts_start))
				if chain._time > float(chain.moments["bite"]) + 0.04 and chain._time < float(chain.moments["haul"]) - 0.04:
					_casts_held = _casts_held and _casts_near.all(func(enemy: Enemy) -> bool:
						return enemy._freeze_time > 0.0 and enemy._hold == Enemy.Hold.CHAINED)
				if chain._time > 0.55 and chain._before <= 0.55:
					_screenshot("soul_chain")
				return
			if since < 1.5:
				return
			var blow: float = chain.damage * chain.damage_scale()
			var ends := _casts_near.map(func(enemy: Enemy) -> float: return enemy.global_position.distance_to(_casts_start))
			print("Soul Chain: %.2f m off the ground; they end up %s m from the hero" % [_casts_high - _casts_ground,
					", ".join(ends.map(func(away: float) -> String: return "%.1f" % away))])
			_expect(_casts_high - _casts_ground > 0.15 and _casts_strayed < 0.05, "Soul Chain lifts the hero off the ground where he stands")
			_expect(_casts_held, "whoever the chains seize can't get away")
			_expect(_casts_near.all(func(enemy: Enemy) -> bool: return is_equal_approx(_taken(enemy), blow)) and ends.max() < 3.4,
					"they are hurt and dragged in to him")
			_expect(_casts_far.all(func(enemy: Enemy) -> bool: return _taken(enemy) == 0.0), "nobody out of the chains' reach is")
			_clear_casts()
			_cast(0)
			_casts_step = 2
		2:
			# Nobody there: he rises and the chains come out all the same.
			_let_go(0)
			if since < 0.2 or chain.is_on():
				return
			_expect(since > 0.8 and chain.cooldown_left > 5.0, "Soul Chain goes off with nobody there")
			_casts_near = [_ice(4.0, 0.0), _ice(5.0, 120.0)]
			_cast(0)
			_casts_step = 3
		3:
			_let_go(0)
			if since < 0.3:
				return
			_expect(chain.is_on(), "and once more")
			_player.dodge.cooldown_left = 0.0
			Input.action_press(Player.DODGE_ACTION)
			_casts_mark = _elapsed
			_casts_step = 4
		4:
			if since < 0.1:
				return
			Input.action_release(Player.DODGE_ACTION)
			if since < 0.12:
				_expect(_player.is_dashing() and not chain.is_on(), "a roll breaks it off")
			if since < 1.0:
				return
			_expect(_casts_near.all(func(enemy: Enemy) -> bool: return _taken(enemy) == 0.0) and absf(_lower_foot() - _casts_ground) < 0.05,
					"broken off before the chains are out, it hurts nobody, and the hero is back on his feet")
			_clear_casts()
			# A tap on the arrow's key, one ahead and one to the east.
			_casts_near = [_ice(5.0, 0.0), _ice(5.0, -90.0)]
			_player.aim_point = _casts_near[0].global_position
			_cast(1)
			_casts_step = 5
		5:
			_let_go(1)
			if since < 0.3:
				_expect(_taken(_casts_near[0]) == 0.0, "the arrow waits until the string is back")
				return
			if since < 0.8:
				return
			var tapped: float = _taken(_casts_near[0]) / (arrow.damage * arrow.damage_scale())
			_expect(tapped >= 1.0 and tapped < 1.02 and _taken(_casts_near[1]) == 0.0, "a tap looses the arrow at once, straight ahead (%.2f)" % tapped)
			_player.aim_point = _casts_near[0].global_position
			_casts_health = _taken(_casts_near[0])
			_cast(1)
			_casts_step = 6
		6:
			# The key held: the string stays drawn, and he walks slowly meanwhile.
			if since < 1.3:
				return
			_set_axis("move_down", "move_up", 1.0)
			_casts_step = 7
		7:
			if since < 1.8:
				return
			_screenshot("bow_drawn")
			_expect(is_equal_approx(_taken(_casts_near[0]), _casts_health) and _player._bow.is_drawn() and is_equal_approx(arrow.cooldown_ratio(), 1.0),
					"with the key held the arrow stays on the string")
			_expect(is_equal_approx(_player.velocity.length(), _player.move_speed * arrow.aiming_speed), "he walks slowly with the bow drawn (%.1f m/s)" % _player.velocity.length())
			_set_axis("move_down", "move_up", 0.0)
			_player.aim_point = _casts_near[1].global_position
			_casts_mark = _elapsed
			_casts_step = 8
		8:
			if since < 0.5:
				return
			_let_go(1)
			_casts_mark = _elapsed
			_casts_step = 9
		9:
			if since < 0.4:
				return
			var full: float = arrow.damage * arrow.damage_scale() * (1.0 + arrow.full_draw_bonus)
			_expect(is_equal_approx(_taken(_casts_near[1]), full) and is_equal_approx(_taken(_casts_near[0]), _casts_health),
					"let go, it flies where the mouse points now, half as hard again (%.1f of %.1f)" % [_taken(_casts_near[1]), full])
			_expect(arrow.cooldown_left > arrow.cooldown_duration() - 0.45 and is_equal_approx(_player.modifier(Player.Modifier.MOVE_SPEED), 1.0),
					"it cools down from when the arrow left, and he walks as fast as before")
			_casts_health = _taken(_casts_near[1])
			_cast(1)
			_casts_step = 10
		10:
			if since < 0.7:
				return
			_player.dodge.cooldown_left = 0.0
			Input.action_press(Player.DODGE_ACTION)
			_casts_mark = _elapsed
			_casts_step = 11
		11:
			if since < 0.4:
				return
			Input.action_release(Player.DODGE_ACTION)
			_let_go(1)
			var early: float = (_taken(_casts_near[1]) - _casts_health) / (arrow.damage * arrow.damage_scale())
			_expect(early > 1.05 and early < 1.4 and not (is_instance_valid(_player._bow) and _player._bow.is_drawn()),
					"a roll looses the arrow with what strength it has (%.2f)" % early)
			_clear_casts()
			_casts_mark = _elapsed
			_casts_step = 12
		12:
			if since < 0.8:
				return
			# Blood Bond, at less than full health.
			_casts_near = [_ice(3.0, 0.0)]
			_casts_far = [_ice(9.0, 0.0)]
			_player.health = roundf(_player.max_health * 0.6)
			_casts_health = _player.health
			_cast(2)
			_casts_step = 13
		13:
			_let_go(2)
			if since < 0.3:
				return
			_expect(bond.lasting().x > 5.0 and _player.health == _casts_health, "no blow, no blood")
			_casts_far[0].take_damage(40.0)
			_casts_mark = _elapsed
			_casts_step = 14
		14:
			if since < BloodBondFx.TRAVEL + 0.1:
				if since < BloodBondFx.TRAVEL - 0.1:
					_expect(_player.health == _casts_health, "the blood takes a moment to reach him")
				return
			_screenshot("blood_bond")
			_casts_drawn = 40.0 * bond.share * bond.power()
			_expect(is_equal_approx(_player.health - _casts_health, _casts_drawn), "a tenth of what he deals comes back to him (%.2f of 40)" % (_player.health - _casts_health))
			_casts_far[0].take_damage(1000.0)
			_casts_mark = _elapsed
			_casts_step = 15
		15:
			if since < 1.0:
				return
			_expect(is_equal_approx(_player.health - _casts_health, _casts_drawn + bond.most_per_blow), "but no more than so much of one blow")
			if since < bond.duration - 0.4:
				return
			_expect(bond.lasting().x <= 0.0, "the bond ends")
			_casts_far[0].take_damage(1000.0)
			_casts_mark = _elapsed
			_casts_step = 16
		16:
			if since < 0.5:
				return
			_expect(is_equal_approx(_player.health - _casts_health, _casts_drawn + bond.most_per_blow), "and gives nothing after that")
			# Red Harvest, at full health.
			bond.form = "a"
			bond.duration = 1.5
			_player.heal(_player.max_health)
			_cast(2)
			_casts_step = 17
		17:
			_let_go(2)
			if since < 0.3:
				return
			for i in 7:
				_casts_far[0].take_damage(1000.0)
			_casts_mark = _elapsed
			_casts_step = 18
		18:
			if since < BloodBondFx.TRAVEL + 0.1:
				return
			_expect(is_equal_approx(_player.shield, bond.shield_limit), "Red Harvest makes a shield of what's too much, up to %d (%.1f)" % [bond.shield_limit, _player.shield])
			if since < 2.0:
				return
			# Blood Debt: three blows at the one far off burst out of him at the end, over the one close by.
			bond.form = "b"
			_casts_health = _taken(_casts_far[0])
			_cast(2)
			_casts_step = 19
		19:
			_let_go(2)
			if since < 0.3:
				return
			for i in 3:
				_casts_far[0].take_damage(1000.0)
			_expect(_taken(_casts_near[0]) == 0.0, "nothing has burst yet")
			_casts_step = 20
		20:
			if since < bond.duration + 0.3:
				return
			var debt: float = 3.0 * bond.most_per_blow * bond.debt * _player.damage_multiplier()
			_expect(is_equal_approx(_taken(_casts_near[0]), debt) and is_equal_approx(_taken(_casts_far[0]) - _casts_health, 3000.0),
					"Blood Debt pays back what the bond drew to those near him (%.1f of %.1f)" % [_taken(_casts_near[0]), debt])
			_clear_casts()
			for i in 8:
				_casts_near.append(_ice(2.0 + 0.7 * i, 137.5 * i))
			_casts_far = [_ice(12.5, 45.0), _ice(12.5, 200.0)]
			_cast(3)
			_casts_step = 21
		21:
			_let_go(3)
			if since < 2.0:
				return
			_screenshot("meteor_rain")
			# A blow, a strike asked for and a power asked for: none of them brings his weapon down.
			var whole := _player.health + _player.armor
			_player.take_damage(40.0)
			_expect(_player.is_aloft() and _player.health + _player.armor == whole, "nothing hurts him while he holds his weapon up")
			_player._swing_asked = Player.SWING_BUFFER
			_expect(not _player.abilities[2].try_activate(true) and not _player.special.try_activate(true), "his other powers wait until it's down")
			_casts_step = 22
		22:
			if since < rain.duration:
				return
			_expect(_player.animator.time_in(&"Call_Up") >= StrikeMoves.CALL_ROUND.x, "his weapon stays up for as long as it rains")
			_casts_step = 220
		220:
			if since < rain.duration + MeteorRainFx.FALL_TIME + 0.3:
				return
			_expect(not _player.is_aloft() and _player.animator.time_in(&"Call_Up") < 0.0, "and comes down when it's over")
			var blow: float = rain.damage * rain.damage_scale()
			var blows := _casts_near.map(func(enemy: Enemy) -> float: return _taken(enemy) / blow)
			var sum: float = blows.reduce(func(total: float, some: float) -> float: return total + some, 0.0)
			print("Meteor Rain: %s blows" % ", ".join(blows.map(func(some: float) -> String: return "%.0f" % some)))
			_expect(sum >= rain.duration / rain.interval * 0.9 and blows.all(func(some: float) -> bool: return is_equal_approx(some, roundf(some))),
					"every meteor strikes someone (%.1f blows)" % sum)
			_expect(_casts_far.all(func(enemy: Enemy) -> bool: return _taken(enemy) == 0.0), "it rains on nobody far off")
			_clear_casts()
			_casts_start = here
			_begin_dash(0.0)
			_casts_step = 23
		23:
			if _still_dashing(since):
				return
			_check_dash_stops("straight at a wall")
			_begin_dash(35.0)
			_casts_step = 24
		24:
			if _still_dashing(since):
				return
			_check_dash_stops("at a wall that stands askew")
			_begin_dash(78.0)
			_casts_step = 25
		25:
			if _still_dashing(since):
				return
			var gone := here.distance_to(_casts_start)
			print("Dash along a wall: %.1f m" % gone)
			_expect(gone > 8.0, "a dash that only grazes a wall goes on along it (%.1f m)" % gone)
			_casts_wall.queue_free()
			_casts_wall = null
			_player.aim_point = here + north * 6.0
			_casts_mark = _elapsed
			_casts_step = 26
		26:
			if since < 1.0:
				return
			# Turning round where he stands, after the mouse.
			_casts_start = here
			_casts_mark = _elapsed
			_casts_step = 27
		27:
			var pose := _player.animator._pose
			for i in 2:
				if pose._legs[i].step >= 0.0:
					_casts_stepped[i] = true
			var turned := absf(angle_difference(Player._yaw_towards(north), _player.facing_yaw()))
			_player.aim_point = here + north.rotated(Vector3.UP, PI * minf(since / 0.6, 1.0)) * 6.0
			_player.face_mouse(0.1)
			if since < 1.6:
				return
			_expect(turned > 3.1 and _casts_stepped.size() == 2 and here.distance_to(_casts_start) < 0.01, "he turns round where he stands, stepping with both feet")
			_expect(pose._legs.all(func(leg: Object) -> bool: return leg.step < 0.0 and absf(angle_difference(leg.yaw, pose._yaw)) < 0.3),
					"and his feet end up under him")
			# Death with the bow drawn and the bond on.
			bond.duration = 6.0
			_cast(2)
			_casts_step = 28
		28:
			_let_go(2)
			if since < 0.8:
				return
			_cast(1)
			_casts_step = 29
		29:
			if since < 0.8:
				return
			_expect(_player._bow.is_drawn() and bond.lasting().x > 0.0, "the bow is drawn once more, with the bond on")
			_kill_player()
			_expect(_player.health <= 0.0 and _player.animator.held_clip() == &"Death", "a hero who dies aiming falls")
			_finish("Cast checks done")


## Presses a power's key, with the power ready.
func _cast(slot: int) -> void:
	_player.abilities[slot].cooldown_left = 0.0
	Input.action_press(Player.action_for(slot))
	_casts_mark = _elapsed


## One epic power, plain and in each of its forms.
func _run_epics() -> void:
	await _ticks(30)
	for form: String in ["", "a", "b", "c"]:
		Profile.forms[_fx_power] = form
		var power := _player._make_ability(_fx_power) as EpicPower
		_player.abilities[0] = power
		_casts_start = _player.global_position
		_player.aim_point = _casts_start + Vector3.FORWARD * 8.0
		await call("_check_" + _fx_power, power, form)
		_expect(_player.is_free() and _player._model.position == Vector3.ZERO and _player._model.visible and _player.weapons()[0].material_override == null
				and _player.modifier(Player.Modifier.SUFFERED) == 1.0, "%s %s: the hero is himself again" % [_fx_power, form])
		_clear_casts()
		await _ticks(20)
		_move_player(_casts_start)
	_finish("%s and its three forms checked" % SkillLibrary.title(_fx_power))


func _ticks(count: int) -> void:
	for i in count:
		await get_tree().physics_frame


## Presses the epic power's key; after seconds, something strikes at the hero, which mustn't hurt him.
func _cast_epic(struck_after: float) -> void:
	_cast(0)
	await _ticks(2)
	_let_go(0)
	await _ticks(int(struck_after * 60.0))
	var health := _player.health
	_player.take_damage(50.0)
	_expect(_player.health == health, "%s: nothing hurts him meanwhile" % _fx_power)


func _is_near(value: float, wanted: float) -> bool:
	return absf(value - wanted) <= wanted * 0.01


func _check_nightfall(power: EpicPower, form: String) -> void:
	var length: float = power.length
	for away: float in [3.0, 7.0, length - 1.0]:
		_casts_near.append(_ice(away, 0.0))
	_casts_far = [_ice(4.0, 90.0), _ice(5.0, 180.0), _ice(length + 4.0, 0.0)]
	if form == "b":
		_casts_near.append(_ice(6.0, 24.0))
	if form == "c":
		for enemy in _casts_near:
			enemy.health = 1.0
		_player.health -= 100.0
	var before := _player.health
	await _cast_epic(0.5)
	_expect(_player.model_height() > 3.0 and _player.is_taken(), "nightfall %s: he hangs in the air" % form)
	await _ticks(90)
	var blow: float = power.damage * power.damage_scale() * (1.0 + power.back_share if form == "a" else 1.0)
	print("Nightfall %s: %s of %.0f; he went %.1f m" % [form, _casts_near.map(_taken), blow, _player.global_position.distance_to(_casts_start)])
	if form == "c":
		_expect(_casts_near.all(func(enemy: Enemy) -> bool: return not enemy.is_alive) and is_equal_approx(_player.health, before + 9.0), "Reaping: three fall and each gives him 3 health")
	else:
		_expect(_casts_near.all(func(enemy: Enemy) -> bool: return _is_near(_taken(enemy), blow) and enemy.is_down()), "nightfall %s: everyone in the way takes %.0f and falls" % [form, blow])
	_expect(_casts_far.all(func(enemy: Enemy) -> bool: return _taken(enemy) == 0.0), "nightfall %s: nobody else is hurt" % form)
	_expect((_player.global_position.distance_to(_casts_start) < 0.7) == (form == "a"), "nightfall %s: he ends where he should" % form)


func _check_wake_the_giant(power: EpicPower, form: String) -> void:
	# Out of the sword's reach, but not of the giant's.
	_casts_near = [_ice(5.0, 0.0), _ice(5.6, 15.0)]
	_casts_far = [_ice(5.0, 180.0), _ice(15.0, 0.0)]
	_cast(0)
	await _ticks(2)
	_let_go(0)
	await _ticks(60)
	var health := _player.health
	_player.take_damage(1000.0)
	var suffered := health - _player.health
	_expect(_is_near(suffered, 1000.0 * (1.0 - _player.damage_reduction) * (0.5 if form == "c" else 1.0)), "wake_the_giant %s: he suffers what he should (%.0f)" % [form, suffered])
	_hold_attack(true)
	var fell := false
	for i in 110:
		await _ticks(1)
		fell = fell or _casts_near[0].is_down()
	_hold_attack(false)
	await _ticks(40)
	var least: float = (power.damage * 2.0 + power.finisher_damage) * power.damage_scale()
	print("Wake the Giant %s: %s, at least %.0f" % [form, _casts_near.map(_taken), least])
	_expect(_taken(_casts_near[0]) >= least * 0.99, "wake_the_giant %s: the giant strikes every strike of the chain" % form)
	_expect(fell == (form == "b"), "wake_the_giant %s: only Earthshaker's finisher knocks them down" % form)
	_expect(_casts_far.all(func(enemy: Enemy) -> bool: return _taken(enemy) == 0.0), "wake_the_giant %s: nobody else is hurt" % form)
	_expect(is_equal_approx(power.lasting().y, 12.0 if form == "a" else 8.0), "wake_the_giant %s: he stays as long as he should" % form)
	await _ticks(int(power.lasting().x * 60.0) + 40)
	_expect(power.lasting().x <= 0.0 and not power._giant.is_up(), "wake_the_giant %s: he's gone" % form)


func _check_lindworm(power: EpicPower, form: String) -> void:
	_casts_near = [_ice(8.0, 0.0), _ice(8.0, -10.0)]
	_casts_far = [_ice(8.0, 180.0), _ice(10.0, -100.0)]
	if form == "a":
		# Most of them stand elsewhere, and there it goes next.
		for degrees: float in [80.0, 90.0, 100.0]:
			_casts_far.append(_ice(9.0, degrees))
	await _cast_epic(0.4)
	await _ticks(100)
	var blow: float = power.damage * power.damage_scale() * (2.0 * power.twin_share if form == "c" else 1.0)
	print("Lindworm %s: %s of %.0f" % [form, _casts_near.map(_taken), blow])
	_expect(_casts_near.all(func(enemy: Enemy) -> bool: return _taken(enemy) >= blow * 0.99 and _taken(enemy) < blow * 1.5 and enemy.is_burning()),
			"lindworm %s: those it dives at take %.0f and burn" % [form, blow])
	_expect(_casts_far.slice(0, 2).all(func(enemy: Enemy) -> bool: return _taken(enemy) == 0.0), "lindworm %s: nobody else is hurt" % form)
	var before := _taken(_casts_near[0])
	await _ticks(300)
	var later := _taken(_casts_near[0]) - before
	if form == "a":
		_expect(_casts_far.slice(2).all(func(enemy: Enemy) -> bool: return _taken(enemy) >= blow * power.hungry_share * 0.99), "Hungry: it dives once more, where most of them stand")
	_expect((later > power.wake_dps * power.damage_scale() * 4.0) == (form == "b"), "lindworm %s: only Molten Wake leaves lava behind (%.0f)" % [form, later])


func _check_living_lightning(power: EpicPower, form: String) -> void:
	var count := 14 if form == "a" else 10
	for i in count:
		_casts_near.append(_ice([3.5, 5.5][i % 2], 360.0 * i / count))
	_casts_far = [_ice(13.0, 40.0)]
	var edge := _ice(9.4, 185.0)
	_casts_far.append(edge)
	power.reach = 7.0
	if form == "a":
		for enemy in _casts_near:
			enemy.health = 1.0
	await _cast_epic(0.6)
	var stunned := _casts_near.filter(func(enemy: Enemy) -> bool: return enemy._hold == Enemy.Hold.STUN).size()
	_expect(_player.is_taken() and _player.global_position.distance_to(_casts_start) < 0.05, "living_lightning %s: his body stays where it was" % form)
	await _ticks(170)
	var leap: float = power.damage * power.damage_scale()
	var last: float = power.final_damage * power.damage_scale()
	var leapt := _casts_near.filter(func(enemy: Enemy) -> bool: return _is_near(_taken(enemy), leap + last)).size()
	print("Living Lightning %s: %d leaps, %d of %d leapt through, %d stunned early on, the edge took %.0f" % [form, power._done, leapt, count, stunned, _taken(edge)])
	if form == "a":
		_expect(power._done == 14 and _casts_near.all(func(enemy: Enemy) -> bool: return not enemy.is_alive), "Wildfire Bolt: every one it kills adds a leap (%d)" % power._done)
	else:
		_expect(power._done == 8 and leapt == 8 and _casts_near.all(func(enemy: Enemy) -> bool: return _taken(enemy) >= last * 0.99 and enemy.is_down()),
				"living_lightning %s: eight are leapt through and all of them thrown down (%d)" % [form, leapt])
	_expect((_taken(edge) > 0.0) == (form == "b") and _taken(_casts_far[0]) == 0.0, "living_lightning %s: only Thunderclap reaches farther" % form)
	_expect((stunned > 0) == (form == "c"), "living_lightning %s: only Numbing Touch stuns" % form)


func _check_stolen_time(power: EpicPower, form: String) -> void:
	# First with nobody there to strike.
	await _cast_epic(0.35)
	_expect(Game.still != null, "stolen_time %s: time stands still" % form)
	await _ticks(int(power.lasting().x * 60.0) + 20)
	_expect(Game.still == null and Game.spawner.can_process(), "stolen_time %s: it goes on when nobody was struck" % form)
	_casts_near = [_ice(1.8, 0.0), _ice(1.9, 30.0)]
	# One that would walk up to him.
	var walker := _ice(9.0, 180.0)
	walker.thaw()
	_casts_far = [walker]
	await _cast_epic(0.35)
	var clock := Game.run_time
	var stood := walker.global_position
	_expect(Game.still != null and is_equal_approx(_player.modifier(Player.Modifier.COOLDOWN_RATE), 3.0 if form == "c" else 1.0), "stolen_time %s: time stands still" % form)
	_hold_attack(true)
	await _ticks(150)
	_hold_attack(false)
	_expect(_casts_near.all(func(enemy: Enemy) -> bool: return _taken(enemy) == 0.0), "stolen_time %s: nobody feels a blow yet" % form)
	_expect(Game.run_time == clock and walker.global_position == stood, "stolen_time %s: neither the clock nor the horde moves" % form)
	_expect(is_equal_approx(power.lasting().y, 5.5 if form == "a" else 4.0), "stolen_time %s: it lasts as long as it should" % form)
	await _ticks(30)
	var blows: StillTime.Blows = Game.still._waiting.get(_casts_near[0])
	var waiting := blows.amount * (1.0 + minf(0.05 * blows.count, 0.5) if form == "b" else 1.0)
	# He walks right through them.
	_player.aim_point = _casts_start + Vector3.FORWARD * 8.0
	Input.action_press("move_up")
	await _ticks(30)
	Input.action_release("move_up")
	_expect(_player.global_position.z < _casts_near[0].global_position.z, "stolen_time %s: he walks right through them" % form)
	await _ticks(int(power.lasting().x * 60.0) + 20)
	print("Stolen Time %s: %d blows waited, worth %.0f; it took %.0f" % [form, blows.count, waiting, _taken(_casts_near[0])])
	_expect(Game.still == null and blows.count >= 3 and _is_near(_taken(_casts_near[0]), waiting), "stolen_time %s: then all of them land at once" % form)
	await _ticks(60)
	_expect(Game.run_time > clock and walker.global_position != stood and Game.spawner.can_process() and Game.director.can_process()
			and _player.modifier(Player.Modifier.COOLDOWN_RATE) == 1.0, "stolen_time %s: and everything goes on" % form)


func _let_go(slot: int) -> void:
	Input.action_release(Player.action_for(slot))


## A tough enemy held in ice so far (m) from the hero, so many degrees to the left of north.
func _ice(away: float, degrees: float) -> Enemy:
	var enemy := _spawn_test_enemy(Game.spawner.enemy_types[0], _player.global_position + Vector3.FORWARD.rotated(Vector3.UP, deg_to_rad(degrees)) * away)
	enemy.freeze(60.0)
	return enemy


func _taken(enemy: Enemy) -> float:
	return enemy.max_health - enemy.health


func _clear_casts() -> void:
	for enemy in _casts_near + _casts_far:
		enemy.vanish(false)
	_casts_near.clear()
	_casts_far.clear()


func _kill_player() -> void:
	_player.immortal = false
	_player.take_damage(1.0e9)
	_player.take_damage(1.0e9)


## Where the hero's feet are.
func _feet() -> Array[Transform3D]:
	var skeleton := _player.skeleton()
	var feet: Array[Transform3D] = []
	for bone: String in ["foot_l", "foot_r"]:
		feet.append((skeleton.global_transform * skeleton.get_bone_global_pose(skeleton.find_bone(bone))).orthonormalized())
	return feet


func _lower_foot() -> float:
	var feet := _feet()
	return minf(feet[0].origin.y, feet[1].origin.y)


## Puts a wall in the way, turned so many degrees out of square, and dashes at it from _casts_start.
func _begin_dash(askew: float) -> void:
	_move_player(_casts_start)
	_casts_way = FX_DIRECTION.normalized()
	if _casts_wall == null:
		_casts_wall = StaticBody3D.new()
		var shape := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = Vector3(16.0, 4.0, WALL_THICKNESS)
		shape.shape = box
		_casts_wall.add_child(shape)
		_main.add_child(_casts_wall)
	_casts_wall.global_transform = Transform3D(Basis.looking_at(_casts_way).rotated(Vector3.UP, deg_to_rad(askew)), _casts_start + _casts_way * WALL_AT)
	_casts_strayed = 0.0
	_player.dash.cooldown_left = 0.0
	_player.aim_point = _casts_start + _casts_way * 8.0
	_casts_mark = _elapsed


## The dash is still to come or under way; keeps how far to a side of its way it has taken the hero (m).
func _still_dashing(since: float) -> bool:
	# (The wall needs a moment to be there.)
	if since >= 0.1 and since < 0.15:
		Input.action_press(Player.DASH_ACTION)
	elif since >= 0.15:
		Input.action_release(Player.DASH_ACTION)
	var gone := _player.global_position - _casts_start
	_casts_strayed = maxf(_casts_strayed, (gone - _casts_way * gone.dot(_casts_way)).length())
	return since < 0.6


## He came to a stand in front of the wall, on the straight line of his dash.
func _check_dash_stops(how: String) -> void:
	var out := -_casts_wall.global_basis.z.normalized()
	var gap := absf((_player.global_position - _casts_wall.global_position).dot(out)) - WALL_THICKNESS * 0.5 - Player.BODY_RADIUS
	print("Dash %s: stops %.2f m before it, %.2f m off its line" % [how, gap, _casts_strayed])
	_expect(gap > -0.02 and gap < 0.15 and _casts_strayed < 0.05 and not _player.is_dashing(), "a dash %s stops in front of it and doesn't slide off" % how)


## weapons: what can be seen at once first, then what a trait does a moment after its strike.
func _drive_weapons() -> void:
	var since := _elapsed - _arms_mark
	match _arms_step:
		0:
			if _elapsed < 0.5:
				return
			for slot in Item.SLOTS:
				Profile.wear(slot, null)
			_check_weapon_cards()
			_check_traits()
			_arms_mark = _elapsed
			_arms_step = 1
		1:
			# A wound goes on hurting, and no more than it says.
			var base: String = ["Flamberge", "Fangs"][_arms_kind]
			if _arms_enemies.is_empty():
				_arms_enemies = _strike_with(base, [2.0])
				_arms_taken = _taken(_arms_enemies[0])
				_arms_mark = _elapsed
				return
			var kind: Dictionary = WeaponLibrary.KINDS[base]
			if since < float(kind["seconds"]) + 0.6:
				return
			var bled := _taken(_arms_enemies[0]) - _arms_taken
			_expect(absf(bled - float(kind["wound"]) * float(kind["seconds"])) < float(kind["wound"]) * 0.55 and not _arms_enemies[0].is_wounded(),
					"%s: the wound goes on for %s s (it did %.1f)" % [base, kind["seconds"], bled])
			_clear_arms()
			_arms_kind += 1
			if _arms_kind == 2:
				_arms_step = 2
		2:
			# The finisher's wave goes on to those out of reach; many strikes, and some land twice; many deaths, and some
			# send a soul.
			_arms_enemies = _strike_with("Crescents", [2.0, 6.0], true)
			_arms_mark = _elapsed
			_arms_step = 3
		3:
			if since < 0.8:
				return
			_expect(_taken(_arms_enemies[1]) > 0.0, "Crescents: the wave reaches those the axes don't")
			_clear_arms()
			_arms_enemies = _strike_with("Twinbits", [2.0])
			_arms_taken = _taken(_arms_enemies[0])
			for i in 35:
				_player._land_strike()
			# (So many blows at once would throw it as far as the lava.)
			_arms_enemies[0]._knockback = Vector3.ZERO
			_arms_mark = _elapsed
			_arms_step = 4
		4:
			if since < 0.4:
				return
			var strikes := _taken(_arms_enemies[0]) / _arms_taken
			_expect(strikes > 36.5 and strikes < 36.0 + 22.0, "Twinbits: some strikes land twice (36 did the damage of %.1f)" % strikes)
			_clear_arms()
			_arms_enemies = _strike_with("Warscythe", [5.0])
			for i in 35:
				_player.rules.fallen(_arms_enemies[0], Enemy.Element.STEEL)
			_arms_mark = _elapsed
			_arms_step = 5
		5:
			if since < 1.6:
				return
			_expect(_taken(_arms_enemies[0]) > 0.0, "Warscythe: the souls of the dead strike others")
			_clear_arms()
			_expect(not _player._modifiers[Player.Modifier.ATTACK_SPEED].has(WeaponTrait.SOURCE), "nothing a trait lent the hero is left without its weapon")
			_finish("Weapon checks done")


func _clear_arms() -> void:
	for enemy in _arms_enemies:
		if enemy.is_alive:
			enemy.vanish(false)
	_arms_enemies.clear()


## Every kind handles as its card says, and the card can be shown, alone and beside another.
func _check_weapon_cards() -> void:
	var wrong: Array[String] = []
	var traits := {}
	var floor_point := INF
	for base: String in ItemGenerator.BASES["weapon"]:
		var kind: Dictionary = WeaponLibrary.KINDS.get(base, {})
		if kind.is_empty() or not WeaponLibrary.FAMILIES.has(kind["family"]) or not ResourceLoader.exists(Item.PORTRAIT_PATH % base.to_lower()):
			wrong.append(base)
			continue
		_wear_weapon(base)
		var worn: Item = Profile.equipped["weapon"]
		var figures := WeaponLibrary.figures(worn)
		var text := WeaponLibrary.trait_text(base)
		traits[WeaponLibrary.trait_title(base)] = true
		_player._attack_timer = 0.0
		_player._chain_left = 0.0
		_player.swing(Vector3.FORWARD)
		if text.contains("{") or not is_equal_approx(_player.swing_reach(), figures["reach"]) \
				or not is_equal_approx(_player._attack_timer, Player.CHAIN_TIME[0] * WeaponLibrary.INTERVAL / float(kind["speed"])) \
				or not is_equal_approx(_player.strike_damage() * (Player.CHAIN_DAMAGE[0] * 2.0 + Player.CHAIN_DAMAGE[2]) / 3.0, figures["damage"]):
			wrong.append("%s's numbers" % base)
		_player._blow_in = -1.0
		var rare := ItemGenerator.roll(Item.Rarity.RARE, "weapon", base)
		for against: Item in [null, worn]:
			var card := UiKit.item_card(rare, 72.0, 296.0, against)
			var said := card.find_children("*", "Label", true, false).map(func(line: Label) -> String: return line.text)
			if not said.has(text) or not said.has(WeaponLibrary.trait_title(base)):
				wrong.append("%s's card" % base)
			card.free()
		if kind["family"] == "Sword":
			var point := PropLook.item_mesh(base).get_aabb().end.y + HeroLook.rest_hold(base).y
			floor_point = point if floor_point == INF else floor_point
			if absf(point - floor_point) > 0.001:
				wrong.append("%s's point at rest" % base)
	_expect(wrong.is_empty(), "every kind of weapon handles as its card says (wrong: %s)" % ", ".join(wrong))
	_expect(traits.size() == WeaponLibrary.KINDS.size() and WeaponLibrary.KINDS.size() == ItemGenerator.BASES["weapon"].size(),
			"every kind of weapon has a trait of its own (%d)" % traits.size())


## Takes up that weapon and lands a strike of the chain on enemies so far (m) north of the hero, all in a line; they
## stand there still. ready: what to do with them before.
func _strike_with(base: String, spots: Array, finisher := false, ready := Callable()) -> Array[Enemy]:
	_wear_weapon(base)
	var enemies: Array[Enemy] = []
	for i in spots.size():
		enemies.append(_spawn_test_enemy(Game.spawner.enemy_types[0], _player.global_position + Vector3(0.02 * i, 0.0, -float(spots[i]))))
	if ready.is_valid():
		ready.call(enemies)
	_player._blow = StrikeMoves.ALL[StringName("%s_1" % WeaponLibrary.family(base))]
	_player._blow_direction = Vector3.FORWARD
	_player._blow_finisher = finisher
	_player._land_strike()
	return enemies


## What a strike with that weapon takes from the first of them.
func _strike_takes(base: String, spots: Array, finisher := false, ready := Callable()) -> float:
	var enemies := _strike_with(base, spots, finisher, ready)
	var taken := _taken(enemies[0]) if not ready.is_valid() else enemies[0].max_health * _arms_share - enemies[0].health
	for enemy in enemies:
		enemy.vanish(false)
	return taken


func _expect_times(what: String, more: float, less: float, times: float) -> void:
	_expect(less > 0.0 and absf(more / less - times) < 0.01, "%s: %.2f times the damage (it was %.2f)" % [what, times, more / maxf(less, 0.001)])


func _check_traits() -> void:
	var share := func(base: String) -> float: return WeaponLibrary.KINDS[base]["share"]
	var chain := Player.CHAIN_DAMAGE[2] / Player.CHAIN_DAMAGE[0]
	_wear_weapon("Broadsword")
	var slower := _player.special.cooldown_duration()
	_wear_weapon("Sword")
	_expect(is_equal_approx(slower - _player.special.cooldown_duration(), 1.5), "Sword: the special move is ready sooner")
	_expect_times("Broadsword, five hit", _strike_takes("Broadsword", [2.0, 2.1, 2.2, 2.3, 2.4]), _strike_takes("Broadsword", [2.0]), 1.25 / 1.05)
	_expect_times("Falchion, third strike", _strike_takes("Falchion", [2.0], true), _strike_takes("Falchion", [2.0]), chain * (1.0 + share.call("Falchion")))
	_expect_times("Estoc, one enemy", _strike_takes("Estoc", [2.0]), _strike_takes("Estoc", [2.0, 2.2]), 1.0 + share.call("Estoc"))
	_expect_times("Pike, far away", _strike_takes("Pike", [3.6]), _strike_takes("Pike", [2.0]), 1.0 + share.call("Pike"))
	_arms_share = 0.4
	var hurt := func(enemies: Array[Enemy]) -> void: enemies[0].health = enemies[0].max_health * 0.4
	_expect_times("Headsman, half dead", _strike_takes("Headsman", [2.0], false, hurt), _strike_takes("Headsman", [2.0]), 1.0 + share.call("Headsman"))
	_expect_times("Seaxes, unhurt", _strike_takes("Seaxes", [2.0]), _strike_takes("Seaxes", [2.0], false, hurt), 1.0 + share.call("Seaxes"))

	# One strike after another.
	for base: String in ["Kukris", "Cleavers", "Stilettos"]:
		var enemy := _strike_with(base, [2.0])[0]
		var first := _taken(enemy)
		var second := 0.0
		var hardest := 0.0
		for i in 80:
			var before := enemy.health
			_player._land_strike()
			second = before - enemy.health if i == 0 else second
			hardest = maxf(hardest, before - enemy.health)
		match base:
			"Kukris":
				_expect_times("Kukris, the next strike", second, first, 1.0 + share.call(base))
				_expect_times("Kukris, the last one", hardest, first, 1.0 + float(WeaponLibrary.KINDS[base]["most"]))
			"Cleavers":
				_expect_times("Cleavers, hacked open", second, first, 1.0 + share.call(base))
			"Stilettos":
				var least := first if first < hardest * 0.5 else first / 3.0
				_expect_times("Stilettos, between the ribs", hardest, least if hardest > first * 1.5 else first / 3.0, 3.0)
		enemy.vanish(false)

	_wear_weapon("Crowbills")
	var stalker := Game.spawner.spawn_elite(Game.spawner.elite_types[0], _player.global_position + Vector3.FORWARD * 6.0)
	_expect(is_equal_approx(_player.rules._weapon.toward(stalker), 1.0 + share.call("Crowbills")), "Crowbills: stalkers take more")
	stalker.vanish(false)

	for base: String in ["Axes", "Trident", "Halberd", "Spear", "Greatsword"]:
		var enemy := _strike_with(base, [2.0])[0]
		var before := enemy.is_held() or enemy.is_down()
		_player._blow_finisher = true
		_player._land_strike()
		match base:
			"Axes", "Trident":
				_expect(not before and enemy.is_held(), "%s: the third strike holds them" % base)
			"Halberd":
				_expect(not before and enemy.is_down(), "Halberd: the third strike knocks them down")
			"Spear":
				_expect(is_equal_approx(enemy.pace(), 1.0 - share.call(base)), "Spear: those hit walk slower")
			"Greatsword":
				_expect(_player.rules.strikes_heavy(), "Greatsword: every strike is a heavy one")
		enemy.vanish(false)

	_wear_weapon("Hatchets")
	_expect(is_equal_approx(_player.modifier(Player.Modifier.MOVE_SPEED), 1.0 + share.call("Hatchets")), "Hatchets: he walks faster")
	_wear_weapon("Daggers")
	_expect(is_equal_approx(_player.modifier(Player.Modifier.MOVE_SPEED), 1.0), "and no longer without them")
	_player.special.cooldown_left = 5.0
	_strike_takes("Daggers", [2.0])
	_expect(is_equal_approx(_player.special.cooldown_left, 4.85), "Daggers: a strike brings the special move nearer")
	_player.special.cooldown_left = 0.0

	var dead := _strike_with("Saber", [2.0])[0]
	for i in 7:
		_player.rules.fallen(dead, Enemy.Element.STEEL)
	_expect(is_equal_approx(_player.modifier(Player.Modifier.ATTACK_SPEED), 1.0 + share.call("Saber") * 5.0), "Saber: kills make him faster, five times over at most")
	_wear_weapon("Sickles")
	_player.health = _player.max_health - 10.0
	_player.rules.fallen(dead, Enemy.Element.STEEL)
	_expect(is_equal_approx(_player.health, _player.max_health - 9.0), "Sickles: a kill gives health")
	_player.health = _player.max_health
	dead.vanish(false)
	_wear_weapon("Glaive")
	_expect(is_equal_approx(_player.modifier(Player.Modifier.ATTACK_SPEED), 1.0), "a trait's speed goes with its weapon")
	_player.rules.set_off(0.3)
	_expect(is_equal_approx(_player.modifier(Player.Modifier.ATTACK_SPEED), 1.0 + share.call("Glaive")), "Glaive: he strikes faster after a roll")


func _wear_weapon(base: String) -> void:
	var weapon := ItemGenerator.roll(Item.Rarity.COMMON, "weapon", base)
	weapon.affixes.clear()
	Profile.wear("weapon", weapon)
	_player.refresh_equipment()


## The hero holds the weapon he wears, whole, one in each hand if it comes in pairs, and nothing is left of a chain.
func _expect_whole(weapon: String, when: String) -> void:
	var held := _player.weapons()
	var left := _player.find_children("*", "ChainBlade", true, false).filter(func(chain: Node) -> bool: return not chain.is_queued_for_deletion())
	_expect(held[0].visible and held[0].mesh == PropLook.item_mesh(weapon) and held[1].visible == WeaponLibrary.is_pair(weapon) and left.is_empty(),
			"%s the %s is whole in his hand" % [when, weapon])


## specials: one step at a time; each waits for the moment it checks. The mouse points north (-Z) throughout.
func _drive_specials() -> void:
	var since := _elapsed - _special_mark
	var here := _player.global_position
	var kinds: Array = SPECIALS.keys()
	_player.aim_point = here + Vector3.FORWARD * 6.0
	match _special_step:
		0:
			if _elapsed < 0.5:
				return
			_expect(kinds.size() == WeaponLibrary.FAMILIES.size() and kinds.all(func(kind: String) -> bool: return WeaponLibrary.FAMILIES.has(kind)),
					"every family of weapons has a special move")
			_begin_special(kinds[_special_weapon])
			_special_step = 1
		1:
			_click(MOUSE_BUTTON_RIGHT, false)
			if _player.is_in_move():
				_special_seen += 1
				if _special_seen == 35:
					_screenshot(kinds[_special_weapon].to_lower())
				return
			if since < 0.4:
				return
			# (The rings and waves it lets loose need a moment more.)
			_special_mark = _elapsed
			_special_step = 2
		2:
			if since < 0.5:
				return
			_check_special(kinds[_special_weapon])
			_click(MOUSE_BUTTON_RIGHT, true)
			_special_mark = _elapsed
			_special_step = 3
		3:
			_click(MOUSE_BUTTON_RIGHT, false)
			if since < 0.1:
				return
			_expect(not _player.is_in_move(), "a second click waits for the cooldown")
			_special_weapon += 1
			_special_mark = _elapsed
			_special_step = 0
			if _special_weapon >= kinds.size():
				_special_weapon = 0
				_special_step = 4
		4:
			# Each of them broken off by a roll, somewhere in the middle.
			_begin_special(kinds[_special_weapon])
			_special_step = 5
		5:
			_click(MOUSE_BUTTON_RIGHT, false)
			if since < 0.36:
				return
			_expect(_player.is_in_move(), "%s is under way" % _player.special.display_name)
			_player.dodge.cooldown_left = 0.0
			Input.action_press(Player.DODGE_ACTION)
			_special_mark = _elapsed
			_special_step = 6
		6:
			if since < 0.1:
				return
			Input.action_release(Player.DODGE_ACTION)
			_expect(_player.is_dashing() and not _player.is_in_move(), "a roll breaks %s off" % _player.special.display_name)
			_expect_unharmed(WeaponLibrary.plain(kinds[_special_weapon]), "after a roll broke its move off")
			if since < 0.7:
				_special_weapon += 1
				_special_mark = _elapsed
				_special_step = 7
		7:
			if since < 0.6:
				return
			_expect(_player.collision_layer != 0 and _player.collision_mask & Player.ENEMY_COLLISION_BIT, "enemies are solid again after it")
			_special_step = 4
			if _special_weapon >= kinds.size():
				# A power asked for meanwhile; then the axe, worn in the middle of the sword's move.
				_begin_special("Sword")
				_special_step = 8
		8:
			_click(MOUSE_BUTTON_RIGHT, false)
			if _player.is_in_move():
				if since > 0.6:
					Input.action_press(Player.action_for(0))
				_expect(_player.abilities[0].cooldown_left <= 0.0, "a power waits until the special move is over")
				return
			if since < 0.2 or (since < 1.3 and _player.abilities[0].cooldown_left <= 0.0):
				return
			Input.action_release(Player.action_for(0))
			_expect(_player.abilities[0].cooldown_left > 0.0, "a power asked for during the special move comes right after it")
			_begin_special("Sword")
			_special_step = 9
		9:
			_click(MOUSE_BUTTON_RIGHT, false)
			if since < 0.48:
				return
			var left := _player.special.cooldown_left
			_wear_weapon("Axes")
			_expect(not _player.is_in_move() and _player.special.weapon == "Axe" and is_equal_approx(_player.special.cooldown_left, left) and left > 3.0,
					"another weapon brings its own special move, no sooner ready")
			_expect(_main.hud._special.ability == _player.special and _main.hud._slots.all(func(slot: Object) -> bool: return is_instance_valid(slot.ability)),
					"the HUD's middle slot shows the move of the weapon in hand")
			_special_mark = _elapsed
			_special_step = 10
		10:
			if since < 0.2:
				return
			_expect_unharmed("Axes", "worn in the middle of the sword's move")
			# The right click walks now, and Q does the move.
			for enemy in _special_around:
				enemy.vanish(false)
			_special_around.clear()
			Settings.set_value("mouse_walk", true)
			_special_start = here
			_click(MOUSE_BUTTON_RIGHT, true)
			_special_mark = _elapsed
			_special_step = 11
		11:
			if since < 0.5:
				return
			_expect(_special_start.z - here.z > 2.0 and absf(here.x - _special_start.x) < 0.1 and not _player.is_in_move(),
					"with the right click set to walk, the hero walks to the mouse with it")
			_expect(_main.hud._special_key == "Q", "the HUD says the move is on Q then")
			_set_axis("move_right", "move_left", 1.0)
			_special_start = here
			_special_mark = _elapsed
			_special_step = 12
		12:
			if since < 0.5:
				return
			_set_axis("move_right", "move_left", 0.0)
			_click(MOUSE_BUTTON_RIGHT, false)
			_expect(here.x - _special_start.x > 1.5 and absf(here.z - _special_start.z) < 0.8, "the WASD keys come before the walk to the mouse")
			_player.special.cooldown_left = 0.0
			_press_key(KEY_Q, true)
			_special_mark = _elapsed
			_special_step = 13
		13:
			_press_key(KEY_Q, false)
			if since < 0.1:
				return
			_expect(_player.is_in_move(), "and Q does the special move")
			Settings.set_value("mouse_walk", false)
			_expect(_main.hud._special_key == "Right click", "set back, it's on the right click again")
			_special_step = 14
		14:
			if _player.is_in_move():
				return
			# The spear's move with the left button held down in the middle of it.
			_begin_special("Spear")
			_special_step = 15
		15:
			_click(MOUSE_BUTTON_RIGHT, false)
			if since > 0.4:
				_hold_attack(true)
			if not _expect_strike_after(since, "a left click held during the special move strikes as soon as its last blow has landed"):
				return
			_special_step = 16
		16:
			_hold_attack(false)
			if since < 1.2:
				return
			_begin_special("Spear")
			_special_step = 17
		17:
			# And with one click made just before it's over.
			_click(MOUSE_BUTTON_RIGHT, false)
			var over: float = _player.special.moments["over"]
			_hold_attack(since > over - 0.3 and since < over - 0.25)
			if not _expect_strike_after(since, "a left click made just before that isn't lost"):
				return
			_special_step = 18
		18:
			if since < 1.2:
				return
			_begin_special("Spear")
			_special_step = 19
		19:
			_click(MOUSE_BUTTON_RIGHT, false)
			if since < 0.5:
				return
			# Dying in the middle of it.
			_expect(_player.is_in_move(), "the spear's move is under way once more")
			_kill_player()
			_expect(_player.health <= 0.0 and not _player.is_in_move() and _player.animator.held_clip() == &"Death", "a hero who dies in it falls")
			_finish("Special move checks done")


## True once the spear strikes after its special move, which it should do within a moment of the move's last blow; or once
## it has taken too long.
func _expect_strike_after(since: float, what: String) -> bool:
	var struck := _player.animator.time_in(&"Spear_1") >= 0.0
	var over: float = _player.special.moments["over"]
	if not struck and since < over + 0.6:
		return false
	_expect(struck and since > over - 0.02 and since < over + 0.12, "%s (after %.2f s, it lands at %.2f)" % [what, since, over])
	_special_mark = _elapsed
	return true


## Wears that weapon, puts SPECIALS' enemies round the hero, held in ice, and clicks the right mouse button.
func _begin_special(kind: String) -> void:
	_wear_weapon(WeaponLibrary.plain(kind))
	for enemy in _special_around:
		enemy.vanish(false)
	_special_around.clear()
	for spot: Array in SPECIALS[kind]["around"]:
		_special_around.append(_ice(spot[0], spot[1]))
	_special_start = _player.global_position
	if _special_held.is_empty():
		_special_held.assign(_player.weapons().map(func(mesh: MeshInstance3D) -> Transform3D: return mesh.transform))
	_special_blow = _player.strike_damage()
	_special_seen = 0
	if "stun_share" in _player.special:
		# (Half of those the axes strike, by chance: here, all of them.)
		_player.special.stun_share = 1.0
	_player.special.cooldown_left = 0.0
	_click(MOUSE_BUTTON_RIGHT, true)
	_special_mark = _elapsed


## The move is over: each of those around got what SPECIALS says, and the hero is where it says.
func _check_special(kind: String) -> void:
	var expected: Dictionary = SPECIALS[kind]
	var dealt := _special_around.map(func(enemy: Enemy) -> float: return (enemy.max_health - enemy.health) / _special_blow)
	var stunned := _special_around.filter(func(enemy: Enemy) -> bool: return enemy._hold == Enemy.Hold.STUN).size()
	var gone := _special_start - _player.global_position
	print("%s: %d frames; dealt %s strikes' worth; stunned %d; the hero went %.2f m ahead" % [_player.special.display_name, _special_seen,
			", ".join(dealt.map(func(worth: float) -> String: return "%.1f" % worth)), stunned, gone.z])
	var wrong: Array[String] = []
	for i in dealt.size():
		var spot: Array = expected["around"][i]
		if dealt[i] < float(spot[2]) - 0.01 or dealt[i] > float(spot[3]) + 0.01:
			wrong.append("%.1f m away at %d°: %.1f" % [spot[0], spot[1], dealt[i]])
	_expect(wrong.is_empty(), "%s deals each of those around him what it should (not: %s)" % [_player.special.display_name, "; ".join(wrong)])
	_expect(stunned >= int(expected["stunned"]) and (stunned == 0 or int(expected["stunned"]) > 0), "%s stuns its share of them" % _player.special.display_name)
	var ahead: Vector2 = expected["ahead"]
	_expect(gone.z >= ahead.x and gone.z <= ahead.y and absf(gone.x) < 0.1, "%s takes the hero as far as it should" % _player.special.display_name)
	_expect(_special_seen > 40 and _player.special.cooldown_left > _player.special.cooldown_duration() * 0.5, "%s takes its time and then has to cool down" % _player.special.display_name)
	_expect_unharmed(WeaponLibrary.plain(kind), "after its move")


## The hero holds the weapon he wears the way he did before, and nothing is left of a move's chains and ghosts.
func _expect_unharmed(kind: String, when: String) -> void:
	_expect_whole(kind, when)
	var held := _player.weapons()
	var moved := range(2).any(func(i: int) -> bool: return not held[i].transform.is_equal_approx(_special_held[i]))
	var ghosts := PowerFx.node().get_children().filter(func(node: Node) -> bool: return node is SpiritAxesFx and not node.is_queued_for_deletion())
	_expect(not moved, "%s the %s lies in his hand as before" % [when, kind])
	_expect(ghosts.is_empty() or not _player.is_in_move(), "%s no ghost of it is left" % when)


## The HUD's bar, the run's and dev mode's: a glass in either corner at the same height, and from each the slots come down
## toward the middle in steps, one beside the other, with the middle of the screen left free.
func _check_bar() -> void:
	for every_power: bool in [false, true]:
		var kind := "dev mode's bar" if every_power else "the bar"
		var bar := HudBar.new(every_power)
		UiKit.place(bar, Vector4(0, 0, 1, 1), Vector4.ZERO)
		_main.hud.add_child(bar)
		var screen := bar.get_viewport_rect().size
		var health := bar.health.get_global_rect().get_center()
		var armor := bar.armor.get_global_rect().get_center()
		_expect(absf(health.x + armor.x - screen.x) < 1.0 and absf(health.y - armor.y) < 1.0, "%s has a glass in either corner" % kind)
		var left: Array[Rect2] = []
		var right: Array[Rect2] = []
		for i in HudBar.FIRST_POWER:
			left.append(bar.slot_rect(i))
		for i in range(bar.special_slot(), HudBar.FIRST_POWER - 1, -1):
			var mirrored := bar.slot_rect(i)
			mirrored.position.x = screen.x - mirrored.end.x
			right.append(mirrored)
		for side: Array[Rect2] in [left, right]:
			var stepped := side[0].position.x > health.x + bar.health.size.x * 0.5 and side[0].size.x > side[-1].size.x
			for i in range(1, side.size()):
				stepped = stepped and side[i].position.x >= side[i - 1].end.x and side[i].size.x <= side[i - 1].size.x \
						and absf(side[i].end.y - side[0].end.y) < 1.0
			_expect(stepped and side[-1].end.x < screen.x * (0.65 if every_power else 0.35), "%s comes down in steps on the %s" % [kind, "left" if side == left else "right"])
		_expect(left[-1].end.x + right[-1].end.x < screen.x * 0.95, "%s leaves a gap between its pieces" % kind)
		if not every_power:
			_expect(absf(left[-1].end.x - right[-1].end.x) < 4.0, "both pieces of the bar are as long")
		bar.free()
	_expect(_main.hud._bar.power_count() == Player.ABILITY_ACTIONS.size(), "the bar has a slot for every power key")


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
		if scabbard == null or scabbard.visible != WeaponLibrary.KINDS[base].has("scabbard"):
			bare.append(base)
	Profile.wear("weapon", kept_weapon)
	_player.refresh_equipment()
	_expect(bare.is_empty(), "the scabbard hangs at the hip with a sword that has one and no other weapon (wrong: %s)" % ", ".join(bare))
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
			# A soul within reach and one beyond it; gold heaps hopping out nearby. (Both souls together are short of a
			# level: gear found later may reach far enough for the second.)
			_loot_xp = _player.run_xp
			_loot_gold = Game.director.gold
			Game.pickups.spawn_xp(here + Vector3(1.5, 0.0, 0.0), 2)
			Game.pickups.spawn_xp(here + Vector3(-7.0, 0.0, 0.0), 1)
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
				_expect(_player.run_xp == _loot_xp + 2, "a soul within reach comes to the hero and gives its XP")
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
				chests.has_runes = false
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
				_expect(RunDirector.bag_size() == 12 and place != null, "the inventory shows the bag's items in its 12 places")
				if place:
					_inventory.show_tooltip(place)
					var lines := _inventory.tooltip_text_lines()
					_expect(lines.has(_loot_spare.title) and lines.has("Compared with %s" % _loot_item.title),
							"hovering an item in the bag compares it with the one worn")
					_expect(_inventory._tooltip.size.y < 660.0, "the tooltip is only as tall as what it says (%d px)" % _inventory._tooltip.size.y)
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
				_expect(_inventory.visible, "the inventory is still open")
				_press_key(KEY_ESCAPE, true)
				_loot_mark = _elapsed
				_loot_step = 121
		121:
			if since >= 0.05:
				_press_key(KEY_ESCAPE, false)
				_expect(not _inventory.visible and not _main.pause_screen.visible and not get_tree().paused, "Esc closes the inventory and pauses nothing")
				_main._on_inventory_toggle_requested()
				_loot_mark = _elapsed
				_loot_step = 122
		122:
			if since >= 0.05:
				_expect(_inventory.visible, "the inventory opens again")
				_push_click(Vector2(6.0, 6.0), true)
				_push_click(Vector2(6.0, 6.0), false)
				_expect(not _inventory.visible and not get_tree().paused, "a click outside closes it too")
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
				var gains := Game.director.items.slice(_elite_items)
				_expect(gains.filter(func(item: Item) -> bool: return not item.is_rune()).size() == 1 and gains.size() <= 2, "and its item, with a rune at times")
				_elite_items = Game.director.items.size()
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
				_expect(Game.director.gold == _elite_gold and Game.director.items.size() == _elite_items,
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
	var solids := map.get_node("Colliders").get_children()
	var ledges := solids.filter(func(body: StaticBody3D) -> bool: return body.collision_layer == GroundField.LEDGE_LAYER)
	_expect(solids.size() - ledges.size() == (data["colliders"] as Array).size(), "every collider of the layout was built")
	_expect(ledges.size() == map.ground.ledges().size() and not ledges.is_empty(), "and the sides of every terrace, stairs and bridge")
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


## camera: one after the other, on the open ground where the run begins.
func _run_camera() -> void:
	var rig := Game.camera_rig
	_player.set_physics_process(true)
	_expect(rig.view == CameraRig.View.ABOVE and not rig.is_turned(), "a run is seen from above unless dev mode says otherwise")
	for view: CameraRig.View in [CameraRig.View.BEHIND, CameraRig.View.BEHIND_STILL]:
		_player.put_at(Game.map.start)
		rig.take_view(view)
		await _ticks(20)
		var off: Vector3 = rig.camera.global_position - (_player.global_position + Vector3.UP * CameraRig.HEAD)
		_expect(off.distance_to(Vector3(0.0, CameraRig.UP, CameraRig.BACK)) < 0.1, "it stands 10 m behind him and 4 m above his head (%s)" % off)
		_expect(rig.camera.is_position_in_frustum(_player.global_position) and rig.camera.is_position_in_frustum(_player.global_position + Vector3.BACK * 3.0),
				"his feet and the ground 3 m behind him are in the picture")
	rig.take_view(CameraRig.View.BEHIND)
	rig._yaw = PI / 2.0
	await _ticks(10)
	var from := _player.global_position
	Input.action_press("move_up")
	await _ticks(30)
	Input.action_release("move_up")
	var went := _player.global_position - from
	_expect(went.x < -2.0 and absf(went.z) < 0.3, "turned to the west, W walks west (%s)" % went)
	# One ahead of him a little to the side, one nearer but beside him.
	_player.put_at(Game.map.start)
	var ahead := _spawn_test_enemy(Game.spawner.enemy_types[0], _player.global_position + Vector3(-4.0, 0.0, 0.9))
	var beside := _spawn_test_enemy(Game.spawner.enemy_types[0], _player.global_position + Vector3(0.0, 0.0, 2.5))
	for enemy: Enemy in [ahead, beside]:
		enemy.freeze(20.0)
	await _ticks(5)
	var spot := _player.global_position + Vector3.LEFT * 4.4
	_expect(rig.aim_at(spot).distance_to(ahead.global_position) < 0.01, "he aims at the enemy the camera looks at")
	ahead.vanish(false)
	await _ticks(2)
	_expect(rig.aim_at(spot) == spot, "with nobody ahead he aims where it looks, not at the one beside him")
	beside.vanish(false)
	# His back to every wall there is near the start: the camera is never on its other side.
	var nearer := 0
	var space := _player.get_world_3d().direct_space_state
	for i in 16:
		var way := Vector3.FORWARD.rotated(Vector3.UP, TAU * i / 16.0)
		var head := Game.map.start + Vector3.UP * CameraRig.HEAD
		var ray := PhysicsRayQueryParameters3D.create(head, head + way * 60.0, 1)
		var hit := space.intersect_ray(ray)
		if hit.is_empty():
			continue
		_player.put_at(Game.on_ground((hit["position"] as Vector3) - way * 1.5))
		rig._yaw = atan2(way.x, way.z)
		rig.snap_to_target()
		await _ticks(6)
		var eye := rig.camera.global_position
		var chest := _player.global_position + Vector3.UP * CameraRig.HEAD
		_expect(space.intersect_ray(PhysicsRayQueryParameters3D.create(chest, eye, 1)).is_empty(), "nothing stands between him and the camera (%d)" % i)
		nearer += int(chest.distance_to(eye) < 9.0)
	_expect(nearer > 0, "close to a wall behind him it comes nearer (%d of 16)" % nearer)
	# A power's key that stays down.
	rig.take_view(CameraRig.View.ABOVE)
	_expect(rig.camera.position.y > 15.0 and rig.camera.fov == CameraRig.ABOVE_FOV, "and from above it's as it was")
	_player.put_at(Game.map.start)
	var power := _player._make_ability("fire_wave")
	_player.abilities[0] = power
	Input.action_press(Player.action_for(0))
	await _ticks(10)
	var used := power.cooldown_left > 0.0
	power.cooldown_left = 0.0
	await _ticks(60)
	_expect(used and power.cooldown_left == 0.0, "a power's key that stays down uses it once")
	Input.action_release(Player.action_for(0))
	await _ticks(2)
	Input.action_press(Player.action_for(0))
	await _ticks(3)
	Input.action_release(Player.action_for(0))
	_expect(power.cooldown_left > 0.0, "pressed again, it's used again")
	_finish("Camera checks done")


## heights: one after the other, in the corner of the terraces (its south side is at z 41, the broad stairs lead up to it
## at x 31.8; the soldier and the rogue come after him from below its south-east side, well away from them).
func _run_heights() -> void:
	var map := Game.map
	while not map.navigation_ready():
		await get_tree().physics_frame
	_player.set_physics_process(true)
	for place: Array in [[Vector3(31.8, 0, 37), 1.2], [Vector3(41, 0, 30), 2.4], [Vector3(28, 0, 44), 0.0], [Vector3(60, 0, 34), 2.4], [Vector3(46, 0, 36.6), 1.2], [Vector3(41.15, 0, 56.6), 0.75]]:
		_expect(absf(Game.ground_height(place[0]) - float(place[1])) < 0.02, "the ground at (%.0f, %.0f) is %.2f m high (%.2f)" % [place[0].x, place[0].z, place[1], Game.ground_height(place[0])])
	for at in map.treasures:
		_expect(at.y > 1.0 and absf(at.y - Game.ground_height(at)) < 0.01 and Game.spawner.is_point_free(at), "treasure lies free on a height")
	# On foot.
	_player.put_at(Vector3(31.8, 0.0, 44.5))
	await _walk_way(Vector3.FORWARD, 1.2)
	_expect(_player.global_position.z < 40.5 and absf(_player.global_position.y - 1.2) < 0.02, "the hero walks up the broad stairs (%s)" % _player.global_position)
	_player.put_at(Vector3(27.4, 0.0, 43.4))
	await _walk_way(Vector3.FORWARD, 0.8)
	_expect(_player.global_position.z > 41.2 and _player.global_position.y == 0.0, "a terrace's side holds one who walks into it (%s)" % _player.global_position)
	await _leap_way(Player.DODGE_ACTION, Vector3.FORWARD)
	_expect(_player.global_position.z < 40.6 and absf(_player.global_position.y - 1.2) < 0.02, "a roll takes him up onto it (%s)" % _player.global_position)
	_player.put_at(Vector3(36.6, 1.2, 40.2))
	var highest := 0.0
	Input.action_press("move_down")
	for i in 40:
		await get_tree().physics_frame
		if _player.global_position.z > 41.4 and highest == 0.0:
			highest = _player.model_height() + Game.ground_height(_player.global_position)
	Input.action_release("move_down")
	_expect(highest > 0.5 and _player.global_position.y == 0.0 and _player.global_position.z > 42.0, "and over the edge he falls (he was %.2f m up beside it)" % highest)
	# Over the gap of the broken bridge, and into it.
	_player.put_at(Vector3(46.6, 1.2, 36.6))
	_player.health = _player.max_health
	var health := _player.health
	await _leap_way(Player.DODGE_ACTION, Vector3.RIGHT)
	_expect(_player.global_position.x > 51.0 and absf(_player.global_position.y - 1.2) < 0.02 and _player.health == health,
			"a roll takes him across the broken bridge, unburned (%s)" % _player.global_position)
	_player.put_at(Vector3(46.2, 1.2, 36.6))
	await _walk_way(Vector3.RIGHT, 0.9)
	_expect(_player.global_position.y < -0.3 and _player.health < health, "one who walks off it falls into the lava and burns (%s)" % _player.global_position)
	await _walk_way(Vector3.BACK + Vector3.RIGHT, 1.4)
	_expect(_player.global_position.y > -0.05, "and he can walk out of it (%s)" % _player.global_position)
	# After him.
	_player.set_physics_process(false)
	var types := Game.spawner.enemy_types
	_player.put_at(Vector3(40.6, 1.2, 37.6))
	var soldier := _spawn_test_enemy(types[0], Vector3(40.5, 0.0, 44.0))
	var rogue := _spawn_test_enemy(types[1], Vector3(42.0, 0.0, 44.0))
	var climbed := {}
	var arrived := {}
	for i in 60 * 12:
		await get_tree().physics_frame
		for enemy: Enemy in [soldier, rogue]:
			if enemy.is_climbing():
				climbed[enemy] = true
			if not arrived.has(enemy) and enemy.global_position.distance_to(_player.global_position) < 2.2 and enemy.global_position.y > 1.1:
				arrived[enemy] = i / 60.0
		if arrived.size() == 2:
			break
	_expect(arrived.has(soldier) and not climbed.has(soldier), "a soldier comes up by the stairs (%.1f s)" % arrived.get(soldier, -1.0))
	_expect(arrived.has(rogue) and climbed.has(rogue), "a rogue climbs the wall (%.1f s)" % arrived.get(rogue, -1.0))
	_expect(arrived.get(rogue, INF) < arrived.get(soldier, 0.0), "and is there first")
	soldier.vanish(false)
	rogue.vanish(false)
	# Thrown over the edge.
	_player.put_at(Vector3(36.6, 1.2, 37.8))
	var thrown := _spawn_test_enemy(types[0], Vector3(36.6, 1.2, 40.0))
	await get_tree().physics_frame
	thrown.take_damage(10.0, Vector3.BACK * 12.0, true, Color.WHITE, Enemy.Element.STEEL, true)
	health = thrown.health
	var lay := false
	for i in 70:
		await get_tree().physics_frame
		lay = lay or thrown.is_down()
	_expect(thrown.global_position.z > 41.0 and thrown.global_position.y == 0.0 and lay and health - thrown.health > thrown.max_health * 0.1,
			"a heavy blow throws one over the edge, which hurts it and leaves it lying (%s, %.0f%%)" % [thrown.global_position, (health - thrown.health) / thrown.max_health * 100.0])
	thrown.vanish(false)
	# A blade reaches one level down, not two.
	_player.set_physics_process(true)
	for level: Array in [[Vector3(39.6, 2.4, 32.2), Vector3(37.0, 1.2, 32.2), Vector3(38.0, 2.4, 32.2), true], [Vector3(43.0, 2.4, 30.5), Vector3(45.0, 0.0, 30.5), Vector3(43.4, 2.4, 30.5), false]]:
		_player.put_at(level[2])
		var below := _spawn_test_enemy(types[0], level[1])
		below.freeze(5.0)
		_player.aim_point = level[1]
		health = below.health
		for i in 50:
			_player.aim_point = level[1]
			_hold_attack(true)
			await get_tree().physics_frame
		_hold_attack(false)
		_expect((below.health < health) == bool(level[3]), "a blade %s one %.1f m below" % ["reaches" if level[3] else "doesn't reach", _player.global_position.y - below.global_position.y])
		below.vanish(false)
		await _walk_way(Vector3.ZERO, 0.5)
	# Over the river.
	var route := map.find_path(Vector3(36.0, 0.0, 50.0), Vector3(55.0, 0.0, 52.0))
	var dry := true
	var high := 0.0
	for i in route.size() - 1:
		for k in 20:
			var on := route[i].lerp(route[i + 1], k / 20.0)
			dry = dry and not map.is_lava(on)
			high = maxf(high, Game.ground_height(on))
	_expect(route.size() > 1 and route[-1].distance_to(Vector3(55.0, 0.0, 52.0)) < 1.0 and dry and high > 0.5, "the way to the far bank leads over a bridge (%d corners, %.2f m high)" % [route.size(), high])
	_finish("Heights checked")


## The hero walks a way for seconds.
func _walk_way(way: Vector3, seconds: float) -> void:
	_set_axis("move_right", "move_left", way.x)
	_set_axis("move_down", "move_up", way.z)
	for i in roundi(seconds * 60.0):
		await get_tree().physics_frame
	_set_axis("move_right", "move_left", 0.0)
	_set_axis("move_down", "move_up", 0.0)


## A roll (or a dash) that way, until it's over and he stands.
func _leap_way(action: StringName, way: Vector3) -> void:
	_player.dodge.cooldown_left = 0.0
	_set_axis("move_right", "move_left", way.x)
	_set_axis("move_down", "move_up", way.z)
	await get_tree().physics_frame
	Input.action_press(action)
	await get_tree().physics_frame
	await get_tree().physics_frame
	Input.action_release(action)
	_set_axis("move_right", "move_left", 0.0)
	_set_axis("move_down", "move_up", 0.0)
	for i in 60:
		await get_tree().physics_frame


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
				skyfall.setup(_player, "skyfall", "")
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
				_expect(_arena_guards.all(func(guard: Enemy) -> bool: return guard.global_position.distance_to(guard.post) < 0.05),
						"the guards stand right on their places")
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
	_expect(Profile.stash.size() == stash_before + 2 and Profile.shop_stock.size() == Profile.SHOP_STOCK_SIZE + Profile.SHOP_RUNES - 1, "bought items in the stash, ware left the stock")
	Profile.equip(stocked)
	_expect(Profile.equipped.get(stocked.slot) == stocked and not Profile.stash.has(stocked), "equipping")
	var kit_item: Item = Profile.stash.filter(func(item: Item) -> bool: return item.free)[0]
	var gold_with_kit := Profile.gold
	Profile.sell(kit_item)
	_expect(Profile.gold == gold_with_kit and Profile.stash.has(kit_item) and kit_item.sell_price() == 0, "free kit items can't be sold")
	var gold_before := Profile.gold
	Profile.sell(basic)
	_expect(Profile.gold == gold_before + basic.sell_price() and not Profile.stash.has(basic), "selling")
	_check_core_tree()
	_check_runes()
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
	var staff := Item.from_dict({"slot": "weapon", "base": "Staff", "title": "Wise Staff"})
	var dagger := Item.from_dict({"slot": "weapon", "title": "Bone King's Dagger"})
	var axe := Item.from_dict({"slot": "weapon", "base": "Axe", "title": "Bone King's Axe", "rarity": 3})
	_expect(staff.base == "Spear" and staff.title == "Wise Spear" and dagger.base == "Daggers" and dagger.title == "Bone King's Daggers"
			and axe.base == "Axes" and axe.title == "Bone King's Axes",
			"an older save's staff becomes a spear, its dagger and its axe a pair of them")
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
	Profile.unlocked.assign(["keen_spirit", "sturdy_body", "strong_brew", "greedy_eye"])
	Profile.stash.append(Rune.make("fire", Item.Rarity.RARE))
	Profile.stash.append(Rune.make("storm", Item.Rarity.MAGIC))
	Profile.add_char_xp(400 + 500 + 600 + 700)
	for node: String in ["wildfire", "smoldering_steel", "war_cry"]:
		_expect(Profile.open_node(node) == "", "%s opens" % node)
	Profile.set_form("fire_wave", "a")
	_hub = (load("res://scenes/hub.tscn") as PackedScene).instantiate()
	add_child(_hub)


## The roots of the core tree: each wakes for its cores once one it grows from is awake, and does what it says.
func _check_core_tree() -> void:
	_expect(not Profile.wake("giant_slayer"), "a root sleeps until one it grows from is awake")
	_expect(Profile.wake("keen_spirit") and Profile.wake("giant_slayer") and Profile.cores == 9 and Profile.is_awake("giant_slayer"), "waking roots costs cores")
	_expect(Profile.bonuses().get("damage_pct", 0.0) >= 0.06 and is_equal_approx(Profile.root_value("giant_slayer"), 0.2)
			and Profile.root_value("bone_skin") == 0.0, "a root awake counts, one asleep doesn't")
	var bad: Array[String] = []
	for id: String in AshTree.layout()["roots"]["nodes"]:
		if not CoreTree.NODES.has(id):
			bad.append("%s in the drawing" % id)
	for id: String in CoreTree.NODES:
		var root := CoreTree.root_of(id) if AshTree.layout()["roots"]["nodes"].has(id) else ""
		if root not in CoreTree.ROOTS or not ResourceLoader.exists("res://ui/emblems/%s.png" % id) or CoreTree.text(id).contains("{"):
			bad.append(id)
		for from in CoreTree.grows_from(id):
			if CoreTree.root_of(from) != root:
				bad.append("%s from %s" % [id, from])
	_expect(bad.is_empty(), "every root has its place, its emblem and its words (wrong: %s)" % ", ".join(bad))
	# Haggler moves both prices.
	var thing := ItemGenerator.roll(Item.Rarity.RARE)
	var asked := Profile.shop_price(thing)
	var paid := Profile.sell_price(thing)
	Profile.unlocked.append("haggler")
	_expect(Profile.shop_price(thing) < asked and Profile.sell_price(thing) > paid, "Haggler gets a better price for buying and for selling")
	Profile.unlocked.erase("haggler")


## Runes: bought, set into sockets, swapped, taken out, sold, and given back when what they're in is lost.
func _check_runes() -> void:
	var weapon: Item = Profile.equipped["weapon"]
	var fire := Rune.make("fire", Item.Rarity.MAGIC)
	var storm := Rune.make("storm", Item.Rarity.COMMON)
	Profile.stash.append_array([fire, storm])
	_expect(weapon.sockets() == 1 and Profile.set_rune(weapon, 0, fire) and weapon.rune_in(0) == fire and not Profile.stash.has(fire),
			"a rune goes into the weapon's socket")
	_expect(Profile.set_rune(weapon, 0, storm) and weapon.rune_in(0) == storm and Profile.stash.has(fire), "another takes its place, and the first comes back")
	_expect(SkillTree.together(Profile.loadout, weapon).get("storm", 0) == Profile.loadout.filter(func(id: String) -> bool:
			return id != "" and SkillLibrary.bough(id) == "storm").size() + 1, "a rune in the weapon counts as one more power of its bough")
	var mail := ItemGenerator.roll(Item.Rarity.LEGENDARY, "chest")
	Profile.stash.append(mail)
	var before: float = mail.totals().get("strike_damage", 0.0)
	_expect(mail.sockets() == 2 and Profile.set_rune(mail, 1, fire) and is_equal_approx(mail.totals()["strike_damage"], before + Rune.amount(fire)),
			"in clothes a rune adds to a stat, and legendary ones hold two")
	_expect(ItemGenerator.roll(Item.Rarity.MAGIC, "chest").sockets() == 0 and ItemGenerator.roll(Item.Rarity.RARE, "gloves").sockets() == 1
			and ItemGenerator.roll(Item.Rarity.LEGENDARY, "trinket").sockets() == 0, "plain clothes and charms hold none, rare clothes one")
	var again := Item.from_dict(JSON.parse_string(JSON.stringify(mail.to_dict())))
	_expect(again.rune_in(0) == null and again.rune_in(1) != null and again.rune_in(1).base == "fire" and again.rune_in(1).rarity == fire.rarity,
			"a rune stays in its socket through a save")
	var gold_before := Profile.gold
	var worth := Profile.sell_price(mail)
	Profile.sell(mail)
	_expect(Profile.gold == gold_before + worth and Profile.stash.has(fire) and not Profile.stash.has(mail), "what's sold leaves its runes in the stash")
	_expect(Profile.sell_all([fire]) == Profile.sell_price(fire) and not Profile.stash.has(fire), "a rune is sold like anything else")
	Profile.take_rune(weapon, 0)
	_expect(weapon.set_runes().is_empty() and Profile.stash.has(storm), "a rune can be taken out again")
	Profile.set_rune(weapon, 0, storm)


## Skill tree rules: points, what opens what, bridges, crowns, great powers, taking back, and loading older saves.
func _check_skill_tree() -> void:
	var bad: Array[String] = []
	for id: String in SkillTree.ids():
		if not SkillTree.has(id) or SkillTree.text(id) == "" or (SkillTree.kind(id) != SkillTree.Kind.POWER and not ResourceLoader.exists("res://ui/emblems/%s.png" % id)):
			bad.append(id)
		elif SkillTree.kind(id) == SkillTree.Kind.POWER and (not ResourceLoader.exists(UiKit.PICTURE_PATH % id)
				or (not SkillLibrary.is_dash(id) and (SkillLibrary.info(id)["forms"] as Array).size() != 3)):
			bad.append(id)
		elif SkillTree.kind(id) == SkillTree.Kind.CROWN and SkillTree.price(id) == "":
			bad.append("%s has no price" % id)
	_expect(bad.is_empty() and SkillTree.ids().size() == SkillTree.RULES.size() + SkillLibrary.SKILLS.size(),
			"every node of the tree has its place, its picture and its words (wrong: %s)" % ", ".join(bad))

	Profile.reset()
	_expect(Profile.skill_points_free() == 1 and Profile.loadout == Profile.STARTER_LOADOUT, "starter powers on keys 1–3, one point free")
	_expect(Profile.open_node(SkillLibrary.DASH_SKILL) == "" and Profile.set_loadout(3, SkillLibrary.DASH_SKILL) != ""
			and not Profile.loadout.has(SkillLibrary.DASH_SKILL), "the dash is opened with the free point but takes no slot")
	_expect(Profile.open_node("wildfire") != "", "nothing opens without a point")
	Profile.add_char_xp(400 + 500 + 600)
	_expect(Profile.char_level == 4 and Profile.skill_points_free() == 3, "XP grants levels and points")
	_expect(Profile.open_node("war_cry") != "", "a node that touches nothing open stays closed")
	_expect(Profile.open_node("wildfire") == "" and Profile.open_node("war_cry") == "" and Profile.skill_points_free() == 1, "one next to an open one opens for a point")
	_expect(Profile.open_node("scorched_earth") != "", "a bridge needs both its sides")
	_expect(Profile.set_form("war_cry", "b") == "" and Profile.form_of("war_cry") == "b" and Profile.set_form("war_cry", "c") == ""
			and Profile.form_of("war_cry") == "c" and Profile.set_form("meteor_rain", "a") != "", "an open power takes any form for free")
	Profile.gold = 1000
	_expect(Profile.take_back("wildfire") != "" and Profile.gold == 1000, "what others grow from can't be taken back")
	_expect(Profile.set_loadout(3, "war_cry") == "" and Profile.take_back("war_cry") == "" and Profile.gold == 1000 - Profile.refund_cost()
			and not Profile.loadout.has("war_cry") and Profile.form_of("war_cry") == "", "a power taken back leaves its key and costs gold")

	# Great powers, crowns and what a bough gathers.
	Profile.reset()
	Profile.gold = 100000
	Profile.add_char_xp(200000)
	for id: String in ["wildfire", "war_cry", "thermal_shock", "meteor_rain", "ash_cloak", "pyre", "ice_shards", "lightning_spear", "cold_wind", "heavens_wrath", "static"]:
		_expect(Profile.open_node(id) == "", "%s opens (%s)" % [id, Profile.why_closed(id)])
	_expect(Profile.open_node("eye_of_the_storm") != "", "only one crown at a time")
	_expect(Profile.open_node("living_lightning") != "" and Profile.why_closed("living_lightning").contains("7"), "an epic power needs seven points in its bough (%s)" % Profile.why_closed("living_lightning"))
	_expect(Profile.open_node("conductor") == "" and Profile.open_node("overcharge") == "" and Profile.open_node("living_lightning") == "",
			"and opens with them (%s)" % Profile.why_closed("living_lightning"))
	_expect(Profile.set_loadout(3, "living_lightning") == "" and Profile.set_loadout(3, "") == "", "it goes on any key")
	Profile.loadout.assign(["fire_wave", "frost_nova", "", ""])
	_expect(Profile.set_loadout(2, "meteor_rain") != "", "a great power needs two others of its bough")
	_expect(Profile.set_loadout(3, "war_cry") == "" and Profile.set_loadout(2, "meteor_rain") == "", "and is there with them")
	var counts := SkillTree.together(Profile.loadout, null)
	_expect(counts["fire"] == 3 and counts["storm"] == 1 and SkillTree.dash_bough(Profile.loadout) == "fire", "three of a bough stand together, and the dash is theirs")
	var fallen: Array[String] = []
	var watch := func(id: String) -> void: fallen.append(id)
	Profile.power_fell.connect(watch)
	_expect(Profile.set_loadout(0, "lightning_spear") == "" and Profile.loadout == (["lightning_spear", "frost_nova", "", "war_cry"] as Array[String])
			and fallen == (["meteor_rain"] as Array[String]), "it leaves its key when one that bore it goes")
	Profile.power_fell.disconnect(watch)
	var gold_left := Profile.gold - Profile.respec_cost()
	_expect(Profile.respec_all() == "" and Profile.skill_points_spent() == 0 and Profile.gold == gold_left and Profile.loadout.count("") == 4, "reset all")

	var old_save := Profile.to_dict()
	for key in ["open_nodes", "forms", "loadout", "char_level", "char_xp"]:
		old_save.erase(key)
	old_save["version"] = 1
	Profile.from_dict(old_save)
	_expect(Profile.loadout == Profile.STARTER_LOADOUT and Profile.is_open("soul_chain"), "an old save gets the starter powers")

	# The tree of older saves is gone: every point and every core spent on it is free again, and the player is told.
	Profile.reset()
	Profile.cores = 3
	Profile.char_level = 9
	var older_save := Profile.to_dict()
	older_save["version"] = 5
	for key in ["open_nodes", "forms"]:
		older_save.erase(key)
	older_save["skills"] = {"fire_wave": {"rank": 3, "enhanced": true, "choice": "b"}, "whirlwind": {"rank": 2, "enhanced": false, "choice": ""}}
	older_save["loadout"] = ["whirlwind", "fire_wave", "", ""]
	older_save["unlocked"] = ["a1", "a2", "b1"]
	Profile.from_dict(older_save)
	_expect(Profile.cores == 3 + 1 + 2 + 1 and Profile.unlocked.is_empty() and Profile.skill_points_free() == Profile.STARTING_SKILL_POINTS + 8 - Profile.STARTER_SKILLS.size()
			and Profile.loadout == Profile.STARTER_LOADOUT and Profile.news != "", "an older save's points and cores are free again (%d cores, %d points)" % [
			Profile.cores, Profile.skill_points_free()])
	Profile.news = ""

	# Saves before version 3 have Turkish item names; they must come back in English.
	Profile.reset()
	var turkish_save := Profile.to_dict()
	turkish_save["version"] = 2
	turkish_save["equipped"]["weapon"]["title"] = "Paslı Kılıç"
	(turkish_save["shop"] as Array)[0]["title"] = "Keskin Kılıç"
	Profile.from_dict(turkish_save)
	_expect(Profile.equipped["weapon"].title == "Rusty Sword" and Profile.shop_stock[0].title != "Keskin Kılıç",
			"old Turkish item names are replaced with English ones")


## Opens only these nodes, whatever the tree's rules say.
func _open_only(ids: Array) -> void:
	Profile.open_nodes.assign(ids)
	Profile.forms.clear()


## A set's powers on the keys in their forms, with every rule and bridge there is, its crown and a rune in the weapon.
func _equip_power_set(set_name: String) -> void:
	var power_set: Dictionary = POWER_SETS[set_name]
	var open := SkillTree.ids().filter(func(id: String) -> bool: return SkillTree.kind(id) != SkillTree.Kind.CROWN)
	_open_only(open + [SET_CROWNS[set_name]])
	Profile.forms.assign(power_set)
	Profile.loadout.assign(power_set.keys())
	(Profile.equipped["weapon"] as Item).put_rune(0, Rune.make(SkillLibrary.bough(Profile.loadout[0]), Item.Rarity.LEGENDARY))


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
	_expect(Profile.wake("keen_spirit") and Profile.buy(Profile.shop_stock[0]) and Profile.open_node("wildfire") == ""
			and Profile.gold == Profile.DEV_GOLD and Profile.cores == Profile.DEV_CORES
			and Profile.skill_points_free() == Profile.DEV_FREE_SKILL_POINTS, "spending in the dev save never runs out")
	Settings.set_value("dev_mode", false)
	_expect(not Profile.in_dev_save and JSON.stringify(Profile.to_dict()) == real_save,
			"turning dev mode off brings the real save back untouched")
	Settings.set_value("dev_mode", true)
	_equip_power_set("E")
	_dev_loadout.assign(Profile.loadout)
	_dev_skills = Profile.open_nodes.duplicate()


## Dev mode (temporary): every power, bough by bough, in the form the profile gave it, each on its own key. Then every key
## is held down.
func _check_dev_abilities() -> void:
	var expected := SkillLibrary.slotted_ids()
	var built: Array[String] = []
	for ability in _player.abilities:
		built.append(ability.skill_id if ability else "")
	_expect(built == expected, "dev mode builds every power, bough by bough (%s)" % ", ".join(built))
	_expect(_player.abilities.all(func(ability: Ability) -> bool: return ability != null and ability.form == Profile.form_of(ability.skill_id)),
			"every dev mode power has the profile's form")
	_expect(Profile.loadout == _dev_loadout and Profile.open_nodes == _dev_skills, "dev mode leaves the profile's loadout and tree alone")
	_expect(_player.dash != null and _player.dash.skill_id == SkillLibrary.DASH_SKILL, "dev mode has the dash on Shift")
	# Dev mode starts silent and M turns the sound on and off (the test is silenced again at once).
	Audio.silence(false)
	var silent_at_start := Audio.is_muted()
	Audio.toggle_dev_mute()
	var heard := not Audio.is_muted()
	Audio.toggle_dev_mute()
	var silent_again := Audio.is_muted()
	Audio.silence(true)
	_expect(silent_at_start and heard and silent_again, "dev mode starts silent and M turns the sound on and off")
	_expect(_main.hud._slots.size() == expected.size() + 3, "the HUD shows every dev mode power, the special move, the roll and the dash")
	_player.take_damage(_player.max_health * 10.0, true)
	_expect(not _player._is_dead and is_equal_approx(_player.health, 1.0), "a dev mode hero takes damage but can't die")
	_player.heal(_player.max_health)
	var keys: Array[String] = []
	for i in _player.abilities.size():
		var key := UiKit.key_name(Player.action_for(i))
		_expect(key != "?" and not keys.has(key), "power slot %d has its own key" % (i + 1))
		keys.append(key)
	print("Dev mode keys: %s" % " ".join(keys))


## Dev mode (temporary): every key fires its power; after a few seconds the pause screen lists the keys, then they are
## let go and the setting is restored.
func _drive_dev() -> void:
	_walk_in_circles()
	_dev_frames += 1
	# Every key is hammered until its power has fired: each gets its turn, though some of them keep the others waiting.
	for i in _player.abilities.size():
		if _dev_frames % 12 < 6 and not _dev_fired.has(i):
			Input.action_press(Player.action_for(i))
		else:
			Input.action_release(Player.action_for(i))
		if _player.abilities[i].cooldown_left > 0.0:
			_dev_fired[i] = true
	# K puts one kind of weapon after the other in his hand, until he's back to the first; L goes on to the next family.
	var kinds: int = ItemGenerator.BASES["weapon"].size()
	if _dev_frames >= 60 and _dev_frames < 60 + kinds * 4:
		var step := (_dev_frames - 60) % 4
		if step == 0:
			if _dev_weapons.is_empty():
				_own_weapon = Profile.equipped["weapon"]
			_dev_weapons.append(HeroLook.weapon_worn())
			_press_key(KEY_K, true)
		elif step == 2:
			_press_key(KEY_K, false)
	elif _dev_frames == 60 + kinds * 4:
		var each := {}
		for kind in _dev_weapons:
			each[kind] = true
		_expect(each.size() == kinds and HeroLook.weapon_worn() == _dev_weapons[0], "K goes through every kind of weapon (%s)" % ", ".join(_dev_weapons))
		var family := HeroLook.family_worn()
		_press_key(KEY_L, true)
		_press_key(KEY_L, false)
		_dev_family = family
	elif _dev_frames == 64 + kinds * 4:
		_expect(HeroLook.family_worn() != _dev_family and HeroLook.weapon_worn() == WeaponLibrary.plain(HeroLook.family_worn())
				and Game.director._dev_weapons.size() == 1, "L goes on to the next family, and only the weapon being tried is made")
	if _took_pause_shot:
		for i in _player.abilities.size():
			Input.action_release(Player.action_for(i))
		Game.director.end_run(true, "Test")
		_expect(Profile.equipped["weapon"] == _own_weapon and not Profile.stash.has(_own_weapon), "after the run he has his own weapon again")
		Settings.set_value("dev_mode", _dev_mode_before)
		_finish("Dev mode checks done")
	elif _elapsed >= DEV_SECONDS:
		_expect(_dev_fired.size() == _player.abilities.size(), "every dev mode key fired its power (%s)" % ", ".join(_dev_fired.keys()))
		_main._on_pause_toggle_requested()
		_main.pause_screen._show_page(_main.pause_screen._controls_page)
		_expect(_main.pause_screen._controls.get_child_count() == 13 + int(OS.is_debug_build()), "the pause screen lists the powers' keys and dev mode's own")
		_pause_shot_frames = 0


func _drive_hub() -> void:
	_frames += 1
	var gear := _hub._panels[1] as EquipmentPanel
	match _frames:
		3:
			# A drag beside the hero turns him, however quickly the mouse is off again.
			_hub_item = Profile.stash[0]
			_drag((_hub._panels[0] as Control).find_children("*", "TurnArea", true, false)[0], Vector2(12.0, 0.0), 5)
		6:
			_expect(absf((_hub._camp as CampView)._hero.rotation.y - CampView.YAW) > 0.4, "the hero turns with a drag")
			# The power row, as on the HUD's bar: Shadow Dash (not open yet) and the four keys with the weapon's special
			# move in their middle; clicking the dash opens Shadow Dash in the Skills tab.
			var powers := (_hub._panels[0] as PreparePanel)._power_row
			var dash_slot := powers.get_child(0) as Button
			var shown := powers.get_children().map(func(button: Button) -> Array: return button.find_children("*", "Label", true, false).map(
					func(label: Label) -> String: return label.text))
			_expect(shown.size() == Player.ABILITY_ACTIONS.size() + 2 and shown[0].has("Dash") and dash_slot.tooltip_text == "Not open yet",
					"the camp shows the dash's key (not open yet) and the four power keys")
			_expect(shown[shown.size() / 2].has(SpecialLibrary.title(HeroLook.family_worn())), "the weapon's special move is in their middle")
			dash_slot.pressed.emit()
			_expect(_hub._current_tab == 3 and (_hub._panels[3] as SkillsPanel).selected == SkillLibrary.DASH_SKILL,
					"the camp's dash slot opens Shadow Dash in the Skills tab")
			_hub.show_tab(1)
		10:
			_screenshot("equipment")
			gear._select(_hub_item)
			_double_click(gear._tiles[_hub_item])
		11:
			_expect(Profile.equipped.get(_hub_item.slot) == _hub_item and not Profile.stash.has(_hub_item) and gear._worn_tiles.has(_hub_item),
					"a double click on an item in the stash wears it")
			_double_click(gear._worn_tiles[_hub_item])
		12:
			_expect(Profile.equipped.get(_hub_item.slot) != _hub_item and Profile.stash.has(_hub_item), "and one on what he wears takes it off")
			gear._select(_hub_item)
		13:
			_screenshot("equipment_selected")
			_hub.show_tab(3)
		17:
			_screenshot("skills")
			var skills_panel := _hub._panels[3] as SkillsPanel
			skills_panel._select("fire_wave")
		19:
			_screenshot("skills_selected")
			_hub.show_tab(2)
		23:
			_screenshot("shop")
			_hub.show_tab(4)
		28:
			_screenshot("tree")
			var tree_panel := _hub._panels[4] as CoreTreePanel
			tree_panel._select("tempered_plate")
			(tree_panel._sheet.get_node("Wake") as Button).pressed.emit()
			_expect(Profile.is_awake("tempered_plate") and Profile.cores == 4, "waking a root from the core tree's screen")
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
			_hub.show_tab(3)
		_ when _frames > 76:
			_check_power_panels(_frames - 77)


## Shows every node of both trees on its sheet, first closed and then open, one every 3 frames, and with each
## the longest items there are in the shop, on the hero and picked in the stash: whatever the texts and buttons, no tab
## needs more room than there is for it, or it would lie over the Start Run button under it. (The room it needs, not
## where it is: without a window the screen has another size.)
func _check_power_panels(step: int) -> void:
	var nodes := SkillTree.ids()
	var roots := CoreTree.NODES.keys()
	var index := step / 3
	if index >= nodes.size() * 2:
		_finish("Camp")
		return
	var node: String = nodes[index % nodes.size()]
	var whole := index >= nodes.size()
	if step % 3 == 0:
		# At level 60 what a refund costs is at its longest too.
		Profile.char_level = 60 if whole else 5
		_open_only(nodes if whole else [])
		Profile.unlocked.assign(roots if whole else [])
		(_hub._panels[3] as SkillsPanel)._select(node)
		(_hub._panels[4] as CoreTreePanel)._select(roots[index % roots.size()])
		var longest: Array[Item] = [_long_weapon(index, 0), _long_weapon(index, 4)]
		for weapon in longest:
			weapon.put_rune(0, Rune.make(Rune.KINDS.keys()[index % 4], Item.Rarity.LEGENDARY))
		Profile.wear("weapon", longest[0])
		Profile.stash = [longest[1]]
		Profile.shop_stock = [longest[0], longest[1], longest[0], Rune.make("storm", 3), Rune.make("shadow", 3)]
		(_hub._panels[1] as EquipmentPanel)._select(longest[1])
		(_hub._panels[1] as EquipmentPanel).refresh()
		(_hub._panels[2] as ShopPanel).show_half(whole)
		(_hub._panels[2] as ShopPanel)._shown = longest[1]
		(_hub._panels[2] as ShopPanel)._show_details()
	elif step % 3 == 2:
		for panel: HubPanel in _hub._panels:
			var room := Vector2(ProjectSettings.get_setting("display/window/size/viewport_width") - panel.offset_left - _hub.MARGIN,
					ProjectSettings.get_setting("display/window/size/viewport_height") - _hub.TOP - _hub.FOOT)
			if panel.width > 0.0:
				room.x = panel.width
			var needs := panel.get_combined_minimum_size()
			if panel is EquipmentPanel or panel is TreePanel:
				# (Their sheets lie beside the hero or the tree, in no container.)
				for sheet in panel.get_child(0).find_children("*", "PanelContainer", false, false):
					needs = needs.max((sheet as Control).get_combined_minimum_size() + Vector2(maxf((sheet as Control).offset_left, 0.0), 0.0))
			_expect(needs.x <= room.x and needs.y <= room.y, "the camp's %s tab fits the screen with %s %s (needs %s of %s)" % [
					_hub.TABS[_hub._panels.find(panel)], node, "open" if whole else "closed", needs, room])


## A legendary weapon of one kind or another with four bonuses, from the first-th there is on.
func _long_weapon(kind: int, first: int) -> Item:
	var kinds: Array = ItemGenerator.BASES["weapon"]
	var item := ItemGenerator.roll(Item.Rarity.LEGENDARY, "weapon", kinds[kind % kinds.size()])
	item.title = "Eternal Night %s" % item.base
	item.affixes.clear()
	for stat: String in ItemGenerator.RANGES.keys().slice(first, first + 4):
		item.affixes.append({"stat": stat, "value": ItemGenerator.RANGES[stat][1] * ItemGenerator.RARITY_MULTIPLIERS[-1]})
	return item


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


## A real click (or its end) in the middle of the screen, as the window sends it.
func _click(button: MouseButton, pressed: bool) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = button
	event.pressed = pressed
	event.position = get_viewport().get_visible_rect().get_center()
	event.global_position = event.position
	Input.parse_input_event(event)


## A double click on a button, as its own events.
func _double_click(on: Control) -> void:
	for twice: bool in [false, true]:
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.pressed = true
		event.double_click = twice
		on.gui_input.emit(event)


## Drags the mouse from the middle of a control, so far in each of so many steps, and lets go.
func _drag(from: Control, step: Vector2, steps: int) -> void:
	var at := from.get_global_rect().get_center()
	_push_click(at, true)
	for i in steps:
		var motion := InputEventMouseMotion.new()
		at += step
		motion.position = at
		motion.global_position = at
		motion.relative = step
		motion.button_mask = MOUSE_BUTTON_MASK_LEFT
		get_viewport().push_input(motion, true)
	_push_click(at, false)


## The left button goes down or up somewhere on the interface.
func _push_click(at: Vector2, pressed: bool) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_LEFT
	event.pressed = pressed
	event.position = at
	event.global_position = at
	get_viewport().push_input(event, true)


func _press_key(key: Key, pressed: bool) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = key
	event.keycode = key
	event.pressed = pressed
	Input.parse_input_event(event)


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

