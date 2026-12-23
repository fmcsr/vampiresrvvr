# Art sources

The hand-painted art is generated: Blender scripts build each piece, paint it, bake the paint into a texture and export it for Godot. The look and its rules are in the [style guide](../docs/art/style-guide.md). Godot ignores this folder (`.gdignore`); the results go to `models/painted/`.

Needs [Blender](https://www.blender.org/download/) 5.2 (on macOS at `/Applications/Blender.app`). Baking uses Cycles on the GPU; the whole desert crypt kit takes about 20 seconds.

## Rebuilding a kit

From the project folder, rebuild every piece of the desert crypt kit, or only the ones you name:

```bash
/Applications/Blender.app/Contents/MacOS/Blender --background --factory-startup --python art/blender/desert_crypt_kit.py -- column arch
```

Then let Godot import the changes (open the editor, or run `godot --headless --path . --import`) and look at them in `tests/kit_gallery.tscn` (open it and press F6). For screenshots:

```bash
godot --path . --resolution 1600x900 res://tests/kit_gallery.tscn -- --no-save --screenshots=/absolute/folder --lighting=painted
```

`--check` (headless) only checks that every piece loads with its painted texture.

Every piece has its own fixed random seed, so a rebuild gives the same piece unless its script changed.

## Rebuilding the Ash Fortress

The map's layout lives in the tables at the top of `blender/ash_fortress.py` (metres; x east, y north). After changing them, rebuild and export what the game loads, and optionally render previews (a top view and views from the game camera):

```bash
/Applications/Blender.app/Contents/MacOS/Blender --background --factory-startup --python art/blender/ash_fortress.py -- --export --render /absolute/folder
```

`--export` writes the model (`models/blockout/ash_fortress.gltf`: the ground, the paving, the cliffs, the lava and the volcanoes on the horizon) and the layout (`resources/maps/ash_fortress.json`): where every piece that stands on the ground goes (walls, towers, ruins, tents, graves, props, scattered rocks), the colliders, lava cracks and rings, bridges, exit sites, the start, the fire lights, the torches' flames, chimney smoke and glowing embers, in Godot's coordinates. The game builds the map from those (`scripts/world/game_map.gd`), so let Godot import the model and run the `map` smoke test afterwards. It takes a few seconds.

The model's materials are named (`ground`, `flagstone`, `cliff`, `lava`, `lava_sea`); its import settings map each to a material in `materials/fortress/`, built on photo-scanned CC0 surfaces from Poly Haven (`textures/polyhaven/`), so a rebuild keeps the realistic look. The breakables, the scatter and the zones draw their own random numbers, so changing one leaves the others where they are.

## Rebuilding the fortress's pieces

Three scripts build what stands on the map, one `.gltf` per piece, each set on the ground around its origin; the camp's and the ruins' pieces face -Y, the walls' outer side +X:

- `blender/camp_kit.py` → `models/camp/`: tents, a pavilion, wagons, racks, sacks, bedrolls and banners, the weapons and the dead lying about. Canvas is a real sheet, pegged and pinned where a tent is and left to fall in a cloth simulation; every board takes one plank of a scanned planking texture; the dead are the scanned skeleton of `bones.py`, posed.
- `blender/ruins_kit.py` → `models/ruins/`: graves, railings and dead trees, smithies, chimneys, forges, anvils and ore carts, the prison yard, the trebuchet, trenches, stakes and craters, bridges, the keep's walls, altar, doorway, windows and banners, and rubble. Walls are laid stone by stone, each block hewn on its own, and break off where they've fallen.
- `blender/fort_kit.py` → `models/fort/`: walls, posts, a tower, stairs and a gate, taken out of Poly Haven's Modular Fort 01.

```bash
/Applications/Blender.app/Contents/MacOS/Blender --background --factory-startup --python art/blender/camp_kit.py -- --export tent wagon
/Applications/Blender.app/Contents/MacOS/Blender --background --factory-startup --python art/blender/ruins_kit.py -- --export house_a forge
/Applications/Blender.app/Contents/MacOS/Blender --background --factory-startup --python art/blender/fort_kit.py
```

Name the pieces to rebuild only those. The camp's and the ruins' pieces carry no textures: each part names its surface (`canvas`, `planks`, `timber`, `iron`, `rope`, `leather`, `sack`, `bone`, `stone`, `earth`, `soil`, `coals`, `flame`), which the game swaps for `materials/camp/<surface>.tres` (`GameMap.KIT_SURFACES`), and their vertex colors hold everything of their own: occlusion, mud climbing from the ground, soot, stains and dyes (on `coals`, red is the heat). `earth` is the ground's own shader laid from above, so heaps and grave mounds run into the ground they stand on. A piece's collider is part of the map's layout, in `ash_fortress.py`.

### When a rebuilt piece looks unchanged in the game

Godot imports a model again only when the text of its `.gltf` changes, and a rebuild that changes only colors or positions changes just the `.bin` beside it. So every export writes a fingerprint of the `.bin` into the `.gltf` (`blender/stamp.py`). After exporting by other means, run `python3 art/blender/stamp.py models/<folder>` and import again.

## Lighter copies of the scanned props

`blender/scan_props.py` makes the copies the fortress scatters: each Poly Haven scan in `models/polyhaven/` (the rocks and the dead tree trunk) is decimated to a few thousand triangles (its normal map keeps the scanned detail), set on its lowest point and, for the rocks, scaled to 1 m across; `rock_09_pebble` is a 140-triangle pebble. They are written next to the originals as `*_scatter.gltf`, sharing their textures. The keep's door is lightened the same way, and the gothic statue is broken at the waist into two pieces, the moss bleached out of its stone. Scans that aren't in `models/polyhaven/` yet are taken from `art/sources/polyhaven/<name>/` (a glTF download at 1K, not in the repo), and only their textures stay in the game. Name scans to rebuild only those:

```bash
/Applications/Blender.app/Contents/MacOS/Blender --background --factory-startup --python art/blender/scan_props.py
/Applications/Blender.app/Contents/MacOS/Blender --background --factory-startup --python art/blender/scan_props.py -- gothic_statue
```

## Rebuilding the interface kit

The menus' frames, slots and buttons are modelled and lit in Blender by `blender/ui_kit.py`: a frame is its cross-section (a molding with beads and a groove) swept around a rectangle, with corner pieces (a diamond boss holding a garnet, thorns running off it), dressed in blackened iron worn silver at the edges, and rendered from straight above at twice the size the game draws it. `--kit` writes every piece (or the ones named) into `ui/kit/` and `ui/kit/kit.json`, their sizes and nine-patch margins, which `KitFrame` (`scripts/ui/kit_frame.gd`) reads to draw them; `--mockup <folder>` renders a sample of each style in `STYLES` (iron, gold, stone), from which the user picked iron.

```bash
/Applications/Blender.app/Contents/MacOS/Blender --background --factory-startup --python art/blender/ui_kit.py -- --kit
/Applications/Blender.app/Contents/MacOS/Blender --background --factory-startup --python art/blender/ui_kit.py -- --kit panel_frame slot_frame
/Applications/Blender.app/Contents/MacOS/Blender --background --factory-startup --python art/blender/hud_bar.py -- hud_bar hud_bar_dev
```

The pieces: `panel_frame` (big panels), `card_frame` (cards, rows, tooltips), `slot_frame`, buttons (`button_<primary|secondary>_<normal|hover|pressed|disabled>`, their end studs a piece of their own, `stud`, so they keep their shape at any height), `banner` (a title's plate), `divider` and `divider_line`, `bar_frame` and `backing` (a seamless tile of dark leather; its noise runs around a torus in 4D so it tiles).

`blender/hud_bar.py` builds the HUD's bottom bar in the same iron as one piece: the orbs' rings held in the bar's claws, the settings for the powers in the middle and two smaller ones on each side, the scanned skull of `bones.py` cast over them. Every layout in `LAYOUTS` (four powers, or dev mode's eleven in a row) is one picture; where the orbs' holes and the slots are goes into the same manifest, from which `HudBar` (`scripts/ui/hud_bar.gd`) lays them out.

## Rebuilding the items

Every kind of item (`ItemGenerator.BASES`: four weapons, helmets, chest armors, boots and charms) comes from `blender/items.py`. The weapons are forged in `blender/weapons.py`. Armor is the hero's own, taken off him by `blender/worn_items.py`, so what lies on the ground and shows in the icon is what he'll have on: it needs the hero as his last whole export left him (`art/build/hero/dressed.blend`, written by `hero.py -- --export`) and shares his textures. The charms are built here from turned profiles (`lathe`), tubes swept along a path (`sweep`) and plain solids, each part painted with a material named for what it's made of (gold, leather, bone, stone, gems), which the game swaps for its own (`PropLook`). `--export` writes `models/items/<base>.gltf`; `--icons` renders `ui/items/<base>.png` (256 px, transparent) in Cycles, lit warm from the upper left with a cold rim light, the hero's dark cloth brightened and the charms in richer materials. A weapon is built the way the hero holds it, the middle of its grip at the origin and its blade up +Z with its flat sides to -Y and +Y, so the game can put any weapon in the hand.

```bash
/Applications/Blender.app/Contents/MacOS/Blender --background --factory-startup --python art/blender/items.py -- --export --icons
/Applications/Blender.app/Contents/MacOS/Blender --background --factory-startup --python art/blender/items.py -- --icons Sword Circlet
```

## Rebuilding the fire flipbooks

Every fire in the game plays flipbooks of real fire (`shaders/fx/fire.gdshader`): `blender/fire_flipbook.py` simulates small fires with Mantaflow, renders them from the side in Cycles as glowing gas on black and packs the frames into atlases in `textures/fx/`. The flame (`fire_flipbook.png`, 40 frames of 256×352 px) is fuel from a burner that catches, licks upward in tongues and burns out; the burst (`fire_burst.png`, 28 frames of 256×256 px), for the fireballs, is fuel flung out in every direction that blooms into a ragged fireball and burns away. An atlas holds its fire's heat as seen from the front (red) and from the side (green); the shader colors it. Rebuild both, or the ones you name:

```bash
/Applications/Blender.app/Contents/MacOS/Blender --background --factory-startup --python art/blender/fire_flipbook.py -- flame burst
```

The first run bakes the simulations into `build/fire_flipbook/` (a couple of minutes each); later runs only render and pack again, unless `--rebake` asks for a new bake after the simulation settings (the `FLIPBOOKS` table) change. `--pack` only packs the frames already rendered. Godot imports the atlases VRAM-compressed with Optimized channel packing, which keeps their two channels apart (BC5). Then look at the fires in the game: the `fx` smoke test with `--frames` for Fire Wave and Skyfall, the `tour` for the torches and fire pits, and the camp.

## Rebuilding the hero

`blender/hero.py` puts the hero together from Quaternius' CC0 packs, which are not in the repo. Download the free [Standard] versions from quaternius.itch.io and lay out what the script uses like this (the folder is ignored by git):

```
art/sources/quaternius/
  base_characters/glTF/          Universal Base Characters: "Base Characters/Godot - UE"
  base_characters/Hairstyles/    Universal Base Characters: "Hairstyles/Origin at 0/glTF (Godot)"
  outfits_fantasy/glTF/          Modular Character Outfits - Fantasy: "Exports/glTF (Godot-Unreal)"
  outfits_fantasy/Textures/      Modular Character Outfits - Fantasy: "Textures"
  animation_library/             UAL1_Standard.glb and UAL2_Standard.glb (from "Unreal-Godot")
```

The hero's moves are our own: `blender/hero_moves.py` holds them as tables of keys (where the hips, chest, hands, blade and feet are, moment by moment) and `blender/posing.py` solves those into the rig's bones: the guard, the run in eight directions, each weapon's chain of three strikes, the Whirlwind, the bow shot, the casts and the leaps. Only the roll and the death still come from the animation library. The export also writes `scripts/player/strike_moves.gd`: when each strike lands and the path its blade takes, which the game draws the trail from. `blender/bow.py` makes the bow and arrow of Piercing Arrow.

Export the model with its clips, or render contact sheets (a few moments of each, seen from the game's angle):

```bash
/Applications/Blender.app/Contents/MacOS/Blender --background --factory-startup --python art/blender/hero.py -- --export
/Applications/Blender.app/Contents/MacOS/Blender --background --factory-startup --python art/blender/hero.py -- --sheet /absolute/folder Sword_3 Bow Roll
/Applications/Blender.app/Contents/MacOS/Blender --background --factory-startup --python art/blender/hero.py -- --gear /absolute/folder
```

The hero's clothes and gear are made on its rig. `blender/hero_coat.py` makes the lean body and what the hero is drawn in: the navy tunic, its panels below the sash, the sash and its ends, bracers, trousers, boots and the scabbard. The other `hero_*.py` files make what goes over, under or in place of them, one function for each piece: `hero_armor.py` the shirt, the robe, the brigandine, the mail, the navy cloak with its pelt, the first helmets, wraps, greaves, treads and sabatons; `hero_helmets.py`, `hero_chests.py`, `hero_gloves.py` (and the fur boots) and `hero_cloaks.py` the rest. Garments are cut from the body's own shape, a little outside it and with more cloth than it needs, and fall over it in a cloth simulation in a pose it is often in; belts, buckles, plates and boots are built from shapes; all of it is baked from the fine meshes into a color, a normal and an occlusion-roughness-metal texture for a light one. The hair, the beard (`hero_hair.py`) and the fur (`hero_fur.py`) aren't baked: they are narrow cards that wear small textures of strands made there.

To add a piece of gear: write its function, returning a `Piece`, and list it in its file's `PIECES`; name the meshes it shows in `LOOKS` in `hero_gear.py` and in `HeroLook.WORN`, what the item is made of in `worn_items.py`, and the kind in `items.py` and `ItemGenerator.BASES`; then export the hero, all the armor items (they wear the hero's textures, which a new export lays out anew) and the item's icon. The `controls` test finds what's missing.

What hangs free (the panels, the sash's ends, the cloak, the scabbard) hangs on chains of bones, `CHAINS` in `hero_coat.py`, named `cloth_<chain>_<joint>`; the game swings them (`scripts/player/hero_cloth.gd`). The game shows the pieces of what's worn and hides the rest (`HeroLook.dress()`, from `HeroLook.WORN` and `COVERS`, which follow `LOOKS` and `COVERS` in `hero_gear.py`). `--gear` renders every look standing and running, from the front and the back, to check the fit.

`blender/weapons.py` builds the sword, axe, dagger and staff twice, fine and light, and bakes one into the other; `blender/items.py` exports them with the other items and renders their icons.

## Motion-captured walks

The horde's and the bosses' walks come from [The 100STYLE Dataset](https://zenodo.org/records/8127870) by Ian Mason (CC BY 4.0: credit it wherever the game is shipped): about 20 hours of one actor walking and running in 100 styles, as BVH files. It isn't in the repo; download `100STYLE.zip` (1.5 GB) from the record and unzip it into `art/sources/100style/`, so the styles' folders are in `art/sources/100style/100STYLE/`.

`blender/mocap.py` cuts a seamless in-place loop out of a file and retargets it onto the animation library's rig (both rest in a T-pose, so each bone takes the world-space turn its mocap joint makes; the hips' sway and bob scale with leg length). The model scripts call it: `MOCAP` in `skeleton.py` and `WALKS` in `bosses.py` name the style, the move (`FW` walking, `FR` running; `BW`, `BR`, `SW`, `SR`, `ID` too) and which cycle (`fastest`, `fast`, `typical`), and the export prints `WALK_CYCLE_SPEED`, the ground speed at which the feet don't slide: put it in the type's `walk_cycle_speed`. To look for a style or a cycle:

```bash
/Applications/Blender.app/Contents/MacOS/Blender --background --factory-startup --python art/blender/mocap.py -- --survey FR
/Applications/Blender.app/Contents/MacOS/Blender --background --factory-startup --python art/blender/mocap.py -- --analyze Heavyset FW FR
```

`--survey` lists every style's fastest clean (straight, well-looping) cycle of a move; `--analyze` the straight stretches and gait cycles of one style's files. The dataset's runs are slow (about 1.9 m/s at best; the actor ran in a small room), so fast movers keep the library's jog.

## Rebuilding the skeletons, bosses and elites

They use the same packs (see above), and the bosses and the horde's walks need the 100STYLE dataset (see above). `blender/bones.py` lays a real human skeleton onto the animation library's rig, bone by bone: download `isa_BP3D_4.0_obj_99.zip` (143 MB, CC BY 4.0: credit it wherever the game is shipped) and `isa_parts_list_e.txt` from [BodyParts3D](https://dbarchive.biosciencedbc.jp/en/bodyparts3d/download.html) into `art/sources/bodyparts3d/`; the zip stays zipped. `blender/skeleton.py` dresses it as the three horde types and bakes their surfaces, made of scanned rust, leather, cloth and wood (Brown Leather, Hessian 230, Rust Coarse 01, Weathered Planks and Kite Shield from Poly Haven, in `art/sources/polyhaven/`); `blender/bosses.py` builds the three bosses and the Hooded Stalker elite (`--only <name>` exports just one) out of the kit in `blender/boss_gear.py`: mail, plate, hides, wool, fur, chains, weapons, and cloaks and hoods that fall over the posed body in a cloth simulation and are then carried back to the rest pose with weights from the body under them. The Bone King is a skeleton from `skeleton.py`; the others stand on parts of the outfits. Each is one mesh with a 1024² set of textures (the king's armor a second one, sharing them). `--render <folder>` draws them beside the hero:

```bash
/Applications/Blender.app/Contents/MacOS/Blender --background --factory-startup --python art/blender/skeleton.py -- --export --render /absolute/folder
/Applications/Blender.app/Contents/MacOS/Blender --background --factory-startup --python art/blender/bosses.py -- --export --render /absolute/folder
```

## Files

| Path | What it holds |
|---|---|
| `blender/painted.py` | The pipeline: shapes (block, lathe, drum, rock), palettes, the painted material, baking and glTF export |
| `blender/desert_crypt_kit.py` | The desert crypt pieces, with each piece's palette and texture size |
| `blender/ash_fortress.py` | The Ash Fortress map: its layout tables, the ground and the lava, where every piece, prop and rock stands, the colliders, and the export of its model and layout |
| `blender/camp_kit.py` | The army's camp and the battlefield's dead, and the tools the ruins share: boards, poles, ropes, hung cloth, vertex-color occlusion, mud and stains |
| `blender/ruins_kit.py` | The ruins: masonry laid stone by stone, graves, smithies, forges, the prison yard, the trebuchet, trenches, bridges and the keep |
| `blender/fort_kit.py` | The fortress's walls, towers, gate and stairs, taken out of a scanned castle kit |
| `blender/scan_props.py` | Lighter copies of the Poly Haven scans the fortress uses, and the statue broken in two |
| `blender/stamp.py` | The fingerprint that makes Godot import a rebuilt model again |
| `blender/ui_kit.py` | The interface kit: frames, slots, buttons, the orb ring and the leather backing, modelled and rendered into `ui/kit/` with their nine-patch margins |
| `blender/fire_flipbook.py` | The fire flipbooks: a flame and a burst simulated with Mantaflow, rendered in Cycles and packed into atlases for the fire shader |
| `blender/hud_bar.py` | The HUD's bar in one piece of iron, for the run and for Dev mode: its claws, skull and slots, rendered into `ui/kit/` with the places of everything in it |
| `blender/fx_kit.py` | What the powers throw about: slabs, rocks, ice crystals, ribs, a skull, bone splinters, a greatsword, a hook, an arrow, and the Whirlwind's dart, chain links and hilt, in one model (`models/fx/kit.gltf`) |
| `blender/hero.py` | The hero: body, clothes, gear and sword on the animation library's rig, the clip table, contact sheets and the export |
| `blender/hero_coat.py` | The hero's body and clothes, the cloth's chains of bones, their surfaces and the bake |
| `blender/hero_armor.py` | The first gear that changes the hero's look: shirt, robe, brigandine, mail, the navy cloak, helmets, and what goes on its legs |
| `blender/hero_helmets.py` | Cap, war hat, barbute, great helm, horned helm, wolf's head |
| `blender/hero_chests.py` | Gambeson, furs, scales, lamellar, cuirass, plate |
| `blender/hero_gloves.py` | Gloves, fur cuffs, vambraces, gauntlets, and the fur boots |
| `blender/hero_cloaks.py` | Mantle, drape, shroud, bearskin |
| `blender/hero_hair.py` | The hero's hair and beard, laid lock by lock, and their strands |
| `blender/hero_fur.py` | Fur made of cards: a wolf's, a bear's and a goat's |
| `blender/hero_gear.py` | Which meshes show each thing worn (`LOOKS`), and the scanned surfaces and shapes the bosses' gear shares |
| `blender/posing.py` | Solves keys (where the hips, chest, hands, blade and feet are) into the rig's bones |
| `blender/hero_moves.py` | The hero's moves as those keys: the guard, the runs, the strikes, the casts and the leaps |
| `blender/weapons.py` | The sword, axe, dagger and staff, fine and light, and their steel, leather and enamel |
| `blender/bow.py` | Piercing Arrow's bow, which bends as it's drawn, and its arrow |
| `blender/bones.py` | A real human skeleton (BodyParts3D) on the game's rig: the bones picked out of the scan, simplified and laid onto the rest pose |
| `blender/skeleton.py` | The skeleton horde: the bones bound to the rig, the three types' gear, the baked textures, the clip table and the export |
| `blender/bosses.py` | The three bosses and the elites: who wears what, the clip tables, the bake and the export |
| `blender/boss_gear.py` | What the bosses and the elites are made of: their surfaces (scans aged with rust, mud, blood and ash), a skull and hands of real bones, plate, mail, belts, chains and weapons, and cloth that falls over a posed body and follows it |
| `blender/mocap.py` | Motion capture onto the rig: BVH reading, gait cycles, retargeting into seamless loops (100STYLE) |
| `blender/props.py` | The chest (its lid on a hinge, gold inside), three clay urns, and the healing potion; their parts only name their material, which the game swaps for its own (`--export`, `--render <folder>`) |
| `blender/items.py` | The forty-three kinds of item: models for the game (`--export`) and icons rendered from them (`--icons`) |
| `blender/worn_items.py` | The armor among them: the hero's own clothes and plate taken off him |
| `blender/horde_gear.py` | The skeletons' sword, dagger, axe, helm and hood, which `skeleton.py` rusts and tears |
| `sources/` | Downloaded source packs the scripts build from (not committed) |
| `build/` | Baked textures before export (not committed) |

To add a piece, write a function that returns its objects (the first one gets painted; extra ones keep their own material, like the brazier's glowing coals) and list it in `PIECES` with a palette and a texture size.
