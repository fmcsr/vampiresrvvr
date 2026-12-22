# vampiresrvvr

A survivors-like with a Diablo-style camera and an extraction twist: fight through swarms with a sword and four active powers, kill the bosses, then make it out alive with your loot — or lose it.

> **Status:** early prototype (v0.5 in progress: sound, game feel, a hero, skeleton horde and bosses with human proportions, a dark fantasy interface, boss rings with adventurer bosses and the Skyfall power done; the powers and the new map, the Ash Fortress, have a realistic, Diablo-like look) · built with **Godot 4.7** · art in progress · working title

![v0.5: a siege wave closes in on the Knight in the desert crypt, with Frost Nova, a sword swing and the new HUD](docs/screenshots/v0.5-themed/gameplay.jpg)

## Development progress

Screenshots from each version, newest first, so you can see how the game grows.

**v0.5, latest: boss rings, adventurer bosses and Skyfall**

| | |
|---|---|
| ![Minute five: the horde stops hunting and gathers into a ring around the Knight](docs/screenshots/v0.5-bosses/ring-gather.jpg) | ![The Grave Warden aims an arrow volley: five warning circles, one under the Knight](docs/screenshots/v0.5-bosses/warden-volley.jpg) |
| ![The crowned Bone King inside the ring, its slam warning around it](docs/screenshots/v0.5-bosses/bone-king.jpg) | ![Skyfall: the Knight in mid-leap over a crowd, the landing ring closing in](docs/screenshots/v0.5-bosses/skyfall.jpg) |

**v0.5: dark fantasy interface and the desert crypt**

| | |
|---|---|
| ![The camp's Prepare screen: the Knight, the gear and powers you take in, total bonuses and what you'd lose](docs/screenshots/v0.5-themed/camp.jpg) | ![The skill tree with power icons, ranks and the selected power's upgrades](docs/screenshots/v0.5-themed/skills.jpg) |
| ![Gear: the stash as an icon grid and the selected item compared with what you wear](docs/screenshots/v0.5-themed/gear.jpg) | ![The Core Tree: nodes show their stat's icon and glow in their branch's color](docs/screenshots/v0.5-themed/core-tree.jpg) |
| ![Level-up boon cards with icons and rank pips](docs/screenshots/v0.5-themed/level-up.jpg) | ![Minute three: the horde with Bone Giants among the ruins](docs/screenshots/v0.5-themed/crowd.jpg) |

**v0.5, first art step: KayKit models, sound and game feel**

![v0.5: the KayKit Knight against the skeleton horde, with Frost Nova and damage numbers](docs/screenshots/v0.5/horde.png)

![v0.5: the Knight's sword swing cutting through skeletons](docs/screenshots/v0.5/sword-swing.png)

**v0.4: playable prototype with placeholder shapes**

![v0.4: escaping after the final boss, the gate is closing and the compass points to the exit](docs/screenshots/gameplay.png)

![v0.4: the Diablo-style skill tree in the camp](docs/screenshots/skill-tree.png)

## The game in one run

1. **Prepare in the camp.** Equip gear, pick four powers from the skill tree, spend cores on permanent upgrades.
2. **Survive the swarm.** Hold the left mouse button and your sword swings where the mouse points; you aim and fire four powers and roll out of the way on Space. Level up mid-run and pick a boon each time.
3. **Take the greed decision.** At minute 5 and 10 the horde forms a ring around you and a mini-boss rises inside it. Killing it opens an early exit gate in one of the breaches in the fortress wall. Leave now with what you have, or push on?
4. **Kill the final boss and run.** At minute 15 the Bone King rises in the last ring. Killing it secures your cores and opens the final gate far away; you have 90 seconds while the swarm doubles.
5. **Escape or lose it.** Stand in the gate for 3 seconds without taking damage. Escape and you keep your gold, items, cores and XP. Die (or let the gate close) and you lose all of that **and the gear you brought in**.

## Features

- **Diablo-style camera** over a 3D map and a Diablo-like horde: fewer, tougher skeletons (up to 100 at once, pooled) so every power counts, siege waves every minute
- **Melee combat:** a quarter-circle sword swing toward the mouse on the left button (hold it to keep swinging), four active powers on keys 1–4, and a roll on Space the way you move: ahead or to a side the hero turns into it and tumbles, away from the mouse (or standing still) it tumbles backward still facing it. It slips through the horde without pushing or hurting anyone, untouchable while it lasts
- **Skill tree (Diablo-style):** 11 powers across four tiers (Basic, Defensive, Power, Ultimate), 5 ranks each, an Enhanced upgrade and a choice between two options; refund points for gold or reset everything; at most one ultimate in your loadout. Shadow Dash needs no slot: once learned, it's on Shift: a long dash toward the mouse that hits enemies in its path. The newest, Skyfall, leaps onto the aim point and crashes down with a chop: a shockwave, knockback and a short stun
- **Extraction loop:** three bosses with telegraphed attacks, moving exit gates, a rough compass, a final countdown, risky vs. secured loot
- **Boss rings:** when a boss is due, the horde stops hunting and gathers into a ring around you; latecomers are pulled into place in smoke, empty places fill with skeletons climbing out of the ground, and the rest vanish. The ring's skeletons can't be hurt, stand still and strike when you touch the ring, and an unseen wall keeps everyone inside, dashes and leaps included. The boss rises from the ground in a cloud of smoke and you duel it with no new spawns (the Bone King still summons). When it dies, the ring crumbles and drops its XP
- **Bosses:** giants gone bad, darkened, with glowing eyes and a light in their color: the Grave Warden (a hooded archer whose arrow volleys rain on warning circles), the Blood Butcher (a bald brute with a cleaver of an axe) and the Bone King (a crowned skeleton king with a skull staff who summons skeletons)
- **Elites:** from 2:30 a Hooded Stalker comes hunting now and then, one at a time: a shadow assassin in black with two long daggers and burning red eyes. Every few seconds it sinks into a pool of shadow, a crimson warning fills on the ground where you're heading, and it rises there and strikes; leave the warning in time, or freeze it as it rises to break the strike. It drops gold, an item and plenty of XP, and slips away when a boss ring gathers
- **Armor and potions:** a blue armor bar over your health is what's left of your helmet, chest armor and boots; hits wear them down evenly and the weakest breaks first, and only then does your health suffer. Damaged armor is repaired in the camp for gold. Three healing potions on H heal 30% each after a short drink (you slow down, stop swinging and can still be hit); bosses leave three, and the odd skeleton, crate or urn leaves one
- **Inventory (Tab), laid out like Diablo's:** your hero in 3D (drag to turn it) between the slots of what it wears, helmet, chest armor and boots on one side and weapon and charm on the other, a 12-slot bag for what you find, your gold and potions; hovering an item shows it in full beside it, compared with what you wear; a click (left or right) wears an item or puts it in the bag, and items can be dragged onto a slot, or out of the window to drop them on the ground, where they wait until you walk off and come back. Items found on the ground lie under a beam in their rarity's color and are worn at once in an empty slot or in place of broken armor. Level-ups don't stop the fight: the boon waits in the inventory until you pick it
- **Gear:** every item is one of twenty kinds, each a model of its own built in Blender (`art/blender/items.py`): a sword, an axe, a dagger and a staff that handle differently (the axe slow and heavy, the dagger quick with a short reach, the staff long and sweeping wide), a hood, a helm, a mail coif and a sallet, a robe, a hauberk, a jerkin and a cloak, boots, greaves, light treads and sabatons, a bone charm, a ring, an amulet and a talisman. Their icons are rendered from the same models in rich materials (worn steel, ringed mail, grained leather, woven wool, stones lit from within). What you wear shows on your hero, in the run, the inventory and the camp, like in Diablo: the weapon in its hand, and each kind of helmet, chest armor and boots its own look (a hood or bare hair and a beard, a mail coif, a nasal helm, a sallet; the jerkin, a plain shirt, a red robe, a mail hauberk, a grey cloak; leather boots, foot wraps, steel greaves, steel boots), all of it moving with the body. Items on the ground lie as themselves, turned to show the camera what they are
- **Loot on the ground:** the dead leave their XP as souls, grey-violet wisps that rise out of the body, flicker and stream to you; gold drops in heaps of coins, and blood-red health globes wait until you're hurt. 66 crates, barrels and clay urns stand around the fortress to be smashed by your sword or powers, and chests swing their lids open with gold heaped inside
- **Meta progression:** character level (XP is kept only when you escape), randomly rolled gear with rarities and affixes, a free basic kit so a wipe never leaves you empty-handed, a shop, a branching core tree, and a save file
- **Hades-style boons** on every level-up, including a mastery boon for each power in your loadout
- **Animated hero:** a hooded swordsman with human proportions, 2 m tall (Quaternius' CC0 base character, ranger outfit and animation library, put together in Blender by `art/blender/hero.py`). It always faces the mouse: running sideways its hips turn the way it goes while its chest stays on the mouse, running away from it it backpedals, and every power has an animation
- **Diablo-style interface:** frames, item slots and buttons of blackened iron, modelled and lit in Blender (`art/blender/ui_kit.py`) and drawn over dark leather, garnets set in the corners; on the HUD a blood-red health orb and a steel-blue armor orb whose liquid ripples and swirls, on either side of the powers on an iron plate; Cinzel titles and icons for every power, item and stat; a camp Prepare screen with your hero by a campfire, the gear and powers you take in and what you'd lose; gear compared with what you wear; confirmations before selling good items or withdrawing from a run
- **Power effects in a realistic, Diablo-like style:** fire that rolls out and cools into soot (every flame and fireball is a flipbook of a real fire simulated in Blender: `art/blender/fire_flipbook.py`), drifting embers, frost spreading over the ground, shadow smoke, spectral chains and swords, a holy sigil and a column of light, shockwaves that bend the air, ground left cracked, scorched or frosted, and firelight that flickers out. Enemies show what holds them (ice, a daze, chains, fear) and burning ones give off flames. The sword leaves a steel arc, bosses mark their attacks with warnings that glow and fill on the ground until the blow lands, and the exit gate is a charging sigil under a column of light. Built from GPU particles and shaders, so every power firing at once still runs at the display's rate
- **The Ash Fortress:** a ruined fortress on a volcanic plateau above a lava sea, about 125 m across inside its walls, in a realistic, Diablo-like look: photo-scanned CC0 surfaces (Poly Haven) on its walls, paving and gravelly, ash-strewn ground, lava whose dark crust drifts over glowing molten rock, battlements and broken wall tops, buttresses and stairs up the walls, scanned rocks heaped at the walls' feet and banked along the lava, crates, barrels, fire pits and an iron gate, an arched gatehouse, banners, a dais and a brazier in the ruined keep, torches along the walls, and a cold, foggy night lit by fire. A breached outer wall where the exit gates open, a courtyard with forges and a landmark in each corner (a fallen colossus, a prison yard, a broken siege engine, slag heaps), lava cracks crossed by bridges, an inner wall with six gates and the ruined keep at the center inside a ring of lava. Lava flows along its channels, rafts of black crust drifting on it and molten rock glowing through the cracks and running bright down the middle, embers and smoke rising off it; it burns everyone who stands in it, you, the horde and the bosses alike, but not on a bridge. The courtyard is filled in four ways: the camp of a fallen army around the start, a graveyard to the west, a quarter of ruined smithies to the east and a battlefield's wreckage to the north, with bones and broken weapons everywhere and grey ash drifting down. Built in Blender from layout tables, which also write the colliders, lava, exits and lights the game loads
- **A horde that finds its way:** skeletons walk around walls and through gates (a navigation mesh baked when the run starts) instead of piling up behind them
- **Skeleton horde:** skeletons with human proportions, built and painted in Blender by `art/blender/skeleton.py` on the hero's rig so they share its animation library: soldiers with sword and round shield, fast rogues with two daggers and Bone Giants with a horned helm and a great axe. Their swings land after a short windup, so you can step out of them; siege waves and boss summons get up from the ground, and the dead fall and sink away. Each skeleton is drawn as one mesh with a blob shadow, and off-screen ones don't animate, so hundreds stay cheap They walk with motion capture: the soldiers jog and the Bone Giants stomp along like tensed-up strongmen (the [100STYLE](https://zenodo.org/records/8127870) dataset retargeted onto the rig by `art/blender/mocap.py`), and the bosses stride the same way, the Warden and the King holding crossbow and staff steady
- **Sound and game feel:** CC0 sound effects and music (camp, run, boss), damage numbers on every hit, particle bursts, hit-stop on big impacts, red screen edges and a heartbeat at low health; volumes, damage numbers and screen shake can be changed in Settings
- **Dev mode (temporary test tool):** a Settings check box that switches the camp to a dev save, a copy of your save with unlimited gold, cores and skill points, and starts runs with every power at max rank and Enhanced: ten on keys 1–9 and 0, and Shadow Dash on Shift; the hero still takes damage but can't die. Turning it off brings your real save back untouched; it will be removed once testing is done

## Controls

| Input | Action |
|---|---|
| WASD | Move; your character always faces the mouse, stepping sideways or back |
| Mouse | Aim the sword and powers |
| Left click | Sword Swing toward the mouse (hold to keep swinging) |
| 1 · 2 · 3 · 4 | Use the powers in your loadout (hold to cast whenever ready) |
| Space | Roll the way you move (backward when standing still); nothing hurts you mid-roll |
| Shift | Shadow Dash toward the mouse, once you learn it in the skill tree |
| H | Drink a healing potion (you carry up to three) |
| Tab | Inventory: wear what you found, pick waiting boons (the game pauses) |
| 5–9 · 0 | Dev mode only: the other powers |
| Esc | Pause, controls, settings, withdraw from the run |
| Mouse click | Choose a boon on level-up |
| Shift+T | Debug builds only: skip ahead one minute (to reach the bosses quickly) |

The test runs aim and swing for the hero by themselves (see `AUTOFIGHT` in `tests/smoke_test.gd`).

## Getting started

1. Install [Godot 4.7](https://godotengine.org/download) (standard version; no C# needed).
2. Clone this repository and open `project.godot` from the Godot project manager.
3. Press **F5**. The game starts in the camp; press **Start Run**.

The save file lives in Godot's user data folder (`user://profile.json`; on macOS `~/Library/Application Support/Godot/app_userdata/vampiresrvvr/`). Delete it to start over. Settings are kept next to it in `settings.cfg`.

## Automated tests

Every system is covered by a scripted smoke test that plays the game at fixed frame rate (minutes of game time in seconds) and checks the outcome. `--no-save` keeps it away from your real save file, and the test is never heard (its sounds play into a muted bus).

```bash
godot --headless --path . --fixed-fps 60 res://tests/smoke_test.tscn -- --no-save --scenario=systems
```

| Scenario | What it checks |
|---|---|
| `systems` | 4 minutes of play with every power and boon pick (the boon cards open over the inventory they're picked from); every sound file, the music, damage numbers and particles |
| `death` | dying loses the equipped gear, the free basic kit can be taken again, then the camp loads |
| `early_exit` | escape through the early gate: gold, a core, an item and XP are kept |
| `final_exit` | kill all bosses and escape through the final gate |
| `timeout` | the final gate closes: only the secured cores survive |
| `boss_view` | one boss fight in its ring without killing the boss (`--boss=0`, `1` or `2`) |
| `boss_arena` | the boss ring: the horde gathers, the ring closes, its skeletons can't be hurt and strike when touched, the wall stops a dash and a Skyfall leap, nothing spawns, the arrow volley hits, the ring crumbles into XP |
| `hub` | shop, gear and its comparison, the free basic kit, repairing armor, core tree, skill tree rules, saving, migrating older saves (old armor becomes chest armor, the old free robe the free jerkin), every camp tab, Shadow Dash's key on the Prepare screen |
| `powers --set=A`…`F` | six loadouts that together run all 22 options of the 11 powers |
| `horde` | skeleton models and pools, stepping out of a swing, the hit landing after its windup, rising from the ground, corpses returning to the pool |
| `controls` | the keys and the mouse: the hero faces the mouse while walking sideways (its hips turned the way it goes) and backpedals away from it, Shift does nothing before Shadow Dash is learned, a roll to the side turns the hero into it and slips through a skeleton without pushing or hurting it, no damage lands mid-roll, the cooldown holds the next one, standing still it rolls back still facing the mouse, a held left click keeps swinging at what's in front and misses what's behind; a dagger swings faster than the sword and reaches less far, and the hero holds the weapon it wears; every kind of helmet, chest armor and boots shows its own pieces on the hero and hides the rest |
| `loot` | what lies around to pick up: souls give their XP, gold heaps hop out and are picked up, a health globe waits until you're hurt, nothing beyond the pickup radius comes to you; a swing smashes an urn, a blast smashes a crate, a chest's lid swings open as coins hop out; the armor (helmet, chest, boots) takes hits before health, shared out evenly; a found helmet replaces a broken one, a weapon goes into the bag and is worn from it; a potion heals after the drink, one found refills the flasks and a second one that flew in with no room left lies down again; a boss leaves three potions (checked in `early_exit`); in the inventory, hovering an item compares it with the worn one, a right click wears it, and one dragged out lands by the hero, lying flat under a beam standing straight up, and waits there until the hero walks off and comes back |
| `elite` | the Hooded Stalker: it comes on time from out of sight, can't be hurt or found while it steps through the shadows, strikes a hero who stays in its warning and misses one who leaves, a hold breaks the strike, it drops gold, an item and XP, and it withdraws without loot when a boss ring gathers |
| `fx` | one power's look (`--power=<skill id>`, `--choice=a\|b`, `--enhanced`) used at a group of skeletons: it hits, and its effect cleans up after itself; windowed with `--frames=/absolute/folder` (and `--fixed-fps 30`) it saves every frame of it, for an animation |
| `tour` | the camera visits the Ash Fortress's spots (the start, a forge, a lava crack, a channel bridge, a gate, the keep, the corner landmarks, a breach, a corner tower, the wall stairs, and the four zones: camp, graveyard, smithies, battlefield) with no HUD, for screenshots |
| `map` | the Ash Fortress as the game builds it: the start, exit sites, colliders and lava; lava burning you and a skeleton but not on a bridge; spawns kept out of walls and lava; a skeleton behind the inner wall finding its way through a gate |
| `dev` | dev mode: the dev save (unlimited gold, cores and skill points; the real save comes back untouched), every power on its own key at max rank and Shadow Dash on Shift, every key fires, the sound is off and M turns it on and off |

`tests/kit_gallery.tscn` shows the new hand-painted kit pieces under the game's camera, as a small ruin and as a labelled lineup (run it with F6; `--check` only verifies that every piece loads with its painted texture; see [art/README.md](art/README.md)).

`tests/perf_test.tscn` is a separate benchmark: it shows hundreds of animated skeletons (bare models, or the game's own enemies with `--enemies`) under the game's camera and lighting and prints frame and render times (run it windowed; see the script for options).

A failing scenario exits with code 1. Drop `--headless` and add `--screenshots=/absolute/path` to save screenshots (add `--real-health` for a normal health bar).

## Project layout

```
scenes/       main (run), hub (camp), player, enemies, world
scripts/
  abilities/  the eleven powers (one script each) and their base class
  skills/     skill tree definitions
  player/     movement, sword swing, health, shield, loadout
  enemies/    enemies, elites, bosses, spawner, their types, and the corrupted look elites and bosses share
  run/        run director (bosses, gates, countdown, loot), the boss ring and the exit gate
  pickups/    souls (XP), gold heaps and health globes, moved and picked up in one loop
  loot/       chests and the breakable crates, barrels and urns
  meta/       items, item generator, stats, core tree
  hub/        camp screen and its tabs
  ui/         theme (iron frames, fonts, colors), HUD, level-up, pause, settings and result screens
  fx/         the effects node PowerFx, one look per power in powers/, the sword swing, boss and elite looks in combat/, damage numbers
  world/      the map: colliders, lava, exits, lights and navigation from its layout file
  autoload/   Game (run-wide references), Profile (save data), Settings, Audio
resources/    enemy, elite and boss tuning (.tres, editable in the Inspector); maps/ holds each map's layout, written by its Blender script
audio/        sound effects, music and their credits
models/       hero/, skeletons/, bosses/, elites/, props/ (the chest, urns and potion) and items/ (the twenty kinds of item), built by the scripts in art/blender/; polyhaven/ the scanned rocks and props (CC0) and their lighter copies; blockout/ the Ash Fortress's model; painted/ the hand-painted kits; kaykit/ the earlier KayKit models (CC0), now only in the benchmark
textures/     polyhaven/ the photo-scanned surfaces (CC0)
materials/    fortress/ the Ash Fortress's materials (the model's materials are mapped to these on import); props/ the props' and items' (swapped in by PropLook)
art/          Blender scripts that build, paint and export the hand-painted art (see art/README.md)
shaders/      the fortress's ground and lava, the painted sand of the kit gallery; fx/ the effects: fire, smoke, embers and sparks, debris, scorch, cracks, frost, shockwaves, the sigil, chains, light, steel trails, warnings, souls and health globes, enemy status overlays
ui/           interface fonts and icons with their licenses; kit/ the iron frames and buttons and items/ the item icons, both rendered in Blender
tools/        Python scripts that build the sound files (need ffmpeg)
tests/        the smoke test, the kit gallery and the benchmark
docs/         screenshots and the art style guide (docs/art/style-guide.md)
GDD.md        the game design document
```

Balance values live in the Inspector (`EnemySpawner`, `RunDirector`, `Chests`, `Player`) and in a few data scripts; the [design document](GDD.md#11-prototype-notes-v05) lists where each one is, including the sound mix.

## Roadmap

- **v0.5:** ~~sound and game feel~~, ~~animated models~~, ~~interface and arena~~, ~~boss rings and adventurer bosses~~ (done)
- **Leaving the prototype:** a realistic, Diablo-like look for the powers, the sword, the bosses' attacks and the gates (done), the Ash Fortress (photo-scanned surfaces, lava, scanned rocks and props, torches, a foggy firelit night, details on its towers, keep and landmarks, buttresses and stairs: done), the camp's hero by a campfire (done) and the first elite, the Hooded Stalker (done) and a Diablo-like balance, fewer and tougher enemies (done); next, playtesting that balance and the rest of the camp
- Balance pass from playtesting
- New characters and power pools unlocked with cores

See [GDD.md](GDD.md) for the full design.

## Credits

The hero: [Universal Base Characters](https://quaternius.itch.io/universal-base-characters), [Modular Character Outfits - Fantasy](https://quaternius.itch.io/modular-character-outfits-fantasy) and [Universal Animation Library](https://quaternius.itch.io/universal-animation-library) 1 and [2](https://quaternius.itch.io/universal-animation-library-2) by Quaternius, CC0.

The skeletons and bosses use the same rig and animations; the bosses also wear the base characters' head and the ranger and peasant outfits.

Enemy and boss walks: motion capture from [The 100STYLE Dataset](https://zenodo.org/records/8127870) by Ian Mason, [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/); cut into loops and retargeted onto the Universal Animation Library rig by `art/blender/mocap.py` (the dataset itself isn't in the repo).

The earlier models (now only in the benchmark): [KayKit Character Pack: Adventurers](https://kaylousberg.itch.io/kaykit-adventurers) and [Skeletons](https://kaylousberg.itch.io/kaykit-skeletons) by Kay Lousberg, CC0 (the 1.0 releases from [github.com/KayKit-Game-Assets](https://github.com/KayKit-Game-Assets)).

The first arena (removed, seen in the older screenshots): [KayKit Dungeon Remastered](https://github.com/KayKit-Game-Assets/KayKit-Dungeon-Remastered-1.0) and [KayKit Halloween Bits](https://github.com/KayKit-Game-Assets/KayKit-Halloween-Bits-1.0) by Kay Lousberg, CC0.

The Ash Fortress's surfaces, rocks and props: [Poly Haven](https://polyhaven.com) (Rob Tuytel, Charlotte Baglioni, Amal Kumar, Jenelle van Heerden, Rico Cilliers, Sebastian Platen, Josh Dean, James Ray Cock), CC0; see [models/polyhaven/CREDITS.md](models/polyhaven/CREDITS.md).

Interface icons: [game-icons.net](https://game-icons.net) by Lorc, Delapouite, Skoll, Zeromancer and Guard13007, CC BY 3.0 (background removed); see [ui/icons/CREDITS.md](ui/icons/CREDITS.md). Fonts: [Cinzel](https://fonts.google.com/specimen/Cinzel) by Natanael Gama and [Alegreya Sans](https://fonts.google.com/specimen/Alegreya+Sans) by Huerta Tipográfica, SIL Open Font License (license files in `ui/fonts/`).

Sound effects and music are CC0 releases from OpenGameArt (Kenney, artisticdude, rubberduck, qubodup, yd, Juhani Junkala); a few sounds are synthesized by `tools/synth_sfx.py`. See [audio/CREDITS.md](audio/CREDITS.md) for every file and its source.
