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

`--export` writes the model (`models/blockout/ash_fortress.gltf`) and the layout (`resources/maps/ash_fortress.json`): the colliders, lava cracks and rings, bridges, exit sites, the start, the fire lights, the torches' flames, the scattered rocks and the props, in Godot's coordinates. The game builds the map from those (`scripts/world/game_map.gd`), so let Godot import the model and run the `map` smoke test afterwards. It takes a few seconds.

The model's materials are named (`stone`, `stone_dark`, `ground`, `flagstone`, `cliff`, `lava`, `coals`, `lava_sea`, `iron`, `wood`, `bone`); its import settings map each to a material in `materials/fortress/`, built on photo-scanned CC0 surfaces from Poly Haven (`textures/polyhaven/`), so a rebuild keeps the realistic look. Battlements, broken wall tops and the scatter draw their own random numbers, so changing them leaves the pieces with colliders where they are.

## Lighter copies of the scanned props

`blender/scan_props.py` makes the copies the fortress scatters: each Poly Haven scan in `models/polyhaven/` (the rocks and the dead tree trunk) is decimated to a few thousand triangles (its normal map keeps the scanned detail), set on its lowest point and, for the rocks, scaled to 1 m across; `rock_09_pebble` is a 140-triangle pebble. They are written next to the originals as `*_scatter.gltf`, sharing their textures:

```bash
/Applications/Blender.app/Contents/MacOS/Blender --background --factory-startup --python art/blender/scan_props.py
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

Then export the model with the clips the game plays (`CLIPS` in the script, plus `JOINED` clips made of two and `REVERSED` ones played backward, like the back roll), or render contact sheets to pick clips (a few moments of each, seen from the game's angle):

```bash
/Applications/Blender.app/Contents/MacOS/Blender --background --factory-startup --python art/blender/hero.py -- --export
/Applications/Blender.app/Contents/MacOS/Blender --background --factory-startup --python art/blender/hero.py -- --sheet /absolute/folder Sword_Regular_A Roll
```

## Motion-captured walks

The horde's and the bosses' walks come from [The 100STYLE Dataset](https://zenodo.org/records/8127870) by Ian Mason (CC BY 4.0: credit it wherever the game is shipped): about 20 hours of one actor walking and running in 100 styles, as BVH files. It isn't in the repo; download `100STYLE.zip` (1.5 GB) from the record and unzip it into `art/sources/100style/`, so the styles' folders are in `art/sources/100style/100STYLE/`.

`blender/mocap.py` cuts a seamless in-place loop out of a file and retargets it onto the animation library's rig (both rest in a T-pose, so each bone takes the world-space turn its mocap joint makes; the hips' sway and bob scale with leg length). The model scripts call it: `MOCAP` in `skeleton.py` and `WALKS` in `bosses.py` name the style, the move (`FW` walking, `FR` running; `BW`, `BR`, `SW`, `SR`, `ID` too) and which cycle (`fastest`, `fast`, `typical`), and the export prints `WALK_CYCLE_SPEED`, the ground speed at which the feet don't slide: put it in the type's `walk_cycle_speed`. To look for a style or a cycle:

```bash
/Applications/Blender.app/Contents/MacOS/Blender --background --factory-startup --python art/blender/mocap.py -- --survey FR
/Applications/Blender.app/Contents/MacOS/Blender --background --factory-startup --python art/blender/mocap.py -- --analyze Heavyset FW FR
```

`--survey` lists every style's fastest clean (straight, well-looping) cycle of a move; `--analyze` the straight stretches and gait cycles of one style's files. The dataset's runs are slow (about 1.9 m/s at best; the actor ran in a small room), so fast movers keep the library's jog.

## Rebuilding the skeletons, bosses and elites

They use the same packs (see above), and the bosses and the horde's walks need the 100STYLE dataset (see above). `blender/skeleton.py` builds the three horde types from chunky shapes on the animation library's rig, paints and bakes them; `blender/bosses.py` builds the three bosses (two from the outfits, the Bone King from a skeleton) and the Hooded Stalker elite (the ranger outfit turned charcoal, two daggers; `--only hooded_stalker` exports just that one). `--render <folder>` draws them beside the hero:

```bash
/Applications/Blender.app/Contents/MacOS/Blender --background --factory-startup --python art/blender/skeleton.py -- --export --render /absolute/folder
/Applications/Blender.app/Contents/MacOS/Blender --background --factory-startup --python art/blender/bosses.py -- --export --render /absolute/folder
```

## Files

| Path | What it holds |
|---|---|
| `blender/painted.py` | The pipeline: shapes (block, lathe, drum, rock), palettes, the painted material, baking and glTF export |
| `blender/desert_crypt_kit.py` | The desert crypt pieces, with each piece's palette and texture size |
| `blender/ash_fortress.py` | The Ash Fortress map: its layout tables, the model (walls with battlements and broken tops, torches), the scattered rocks and props, and the export of its model and layout |
| `blender/scan_props.py` | Lighter copies of the Poly Haven scans the fortress scatters |
| `blender/fire_flipbook.py` | The fire flipbooks: a flame and a burst simulated with Mantaflow, rendered in Cycles and packed into atlases for the fire shader |
| `blender/hero.py` | The hero: outfit, head and sword on the animation library's rig, the clip table, contact sheets and the export |
| `blender/skeleton.py` | The skeleton horde: the parts bound to the rig, the three types' gear, the clip table and the export |
| `blender/bosses.py` | The three bosses and the elites: outfits or a skeleton, weapons, glowing eyes, the clip tables and the export |
| `blender/mocap.py` | Motion capture onto the rig: BVH reading, gait cycles, retargeting into seamless loops (100STYLE) |
| `blender/props.py` | The chest (its lid on a hinge, gold inside), three clay urns, the healing potion and the armor helm; their parts only name their material, which the game swaps for its own (`--export`, `--render <folder>`) |
| `sources/` | Downloaded source packs the scripts build from (not committed) |
| `build/` | Baked textures before export (not committed) |

To add a piece, write a function that returns its objects (the first one gets painted; extra ones keep their own material, like the brazier's glowing coals) and list it in `PIECES` with a palette and a texture size.
