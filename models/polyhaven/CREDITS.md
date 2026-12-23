# Poly Haven assets

The Ash Fortress's photo-scanned surfaces and props come from [Poly Haven](https://polyhaven.com), released under
[CC0](https://creativecommons.org/publicdomain/zero/1.0/) (public domain; no attribution required, listed here as thanks).
Each was downloaded at 1K: textures as color, OpenGL normal and ARM (occlusion, roughness, metal) JPGs, models as glTF
with their textures (Modular Fort 01 at 2K). `*_scatter.gltf`, `*_light.gltf`, `rock_09_pebble.gltf` and the statue's two halves
are lighter copies made by `art/blender/scan_props.py`.

## Textures (`textures/polyhaven/`)

| Asset | Folder | Author |
|---|---|---|
| [Burned Ground 01](https://polyhaven.com/a/burned_ground_01) | `burned_ground_01` | Rob Tuytel |
| [Volcanic Rock Tiles](https://polyhaven.com/a/volcanic_rock_tiles) | `volcanic_rock_tiles` | Charlotte Baglioni |
| [Dark Rock](https://polyhaven.com/a/dark_rock) | `dark_rock` | Amal Kumar |
| [Medieval Wood](https://polyhaven.com/a/medieval_wood) | `medieval_wood` | Rob Tuytel |
| [Rusty Metal 04](https://polyhaven.com/a/rusty_metal_04) | `rusty_metal_04` | Amal Kumar |
| [Brown Mud 03](https://polyhaven.com/a/brown_mud_03) | `brown_mud_03` | Rob Tuytel |
| [Brown Mud Dry](https://polyhaven.com/a/brown_mud_dry) | `brown_mud_dry` | Rob Tuytel |
| [Hessian 230](https://polyhaven.com/a/hessian_230) | `hessian_230` | colormass, Rico Cilliers |
| [Weathered Planks](https://polyhaven.com/a/weathered_planks) | `weathered_planks` | Dario Barresi, Dimitrios Savva |
| [Old Planks 02](https://polyhaven.com/a/old_planks_02) | `old_planks_02` | Rob Tuytel |
| [Rust Coarse 01](https://polyhaven.com/a/rust_coarse_01) | `rust_coarse_01` | Dimitrios Savva, Rico Cilliers |
| [Brown Leather](https://polyhaven.com/a/brown_leather) | `brown_leather` | Rob Tuytel |

Hessian 230, Weathered Planks, Rust Coarse 01 and Brown Leather are also baked into the textures of the skeletons, the
bosses and the elite (`art/blender/skeleton.py`, `boss_gear.py`).

## Models (`models/polyhaven/`)

| Asset | Folder | Author |
|---|---|---|
| [Rock 07](https://polyhaven.com/a/rock_07) | `rock_07` | Jenelle van Heerden |
| [Rock 09](https://polyhaven.com/a/rock_09) | `rock_09` | Jenelle van Heerden |
| [Boulder 01](https://polyhaven.com/a/boulder_01) | `boulder_01` | Rico Cilliers |
| [Stone Fire Pit](https://polyhaven.com/a/stone_fire_pit) | `stone_fire_pit` | Sebastian Platen |
| [Large Iron Gate](https://polyhaven.com/a/large_iron_gate) | `large_iron_gate` | Josh Dean |
| [Wooden Barrels 01](https://polyhaven.com/a/wooden_barrels_01) | `wooden_barrels_01` | James Ray Cock |
| [Wooden Crate 01](https://polyhaven.com/a/wooden_crate_01) | `wooden_crate_01` | James Ray Cock |
| [Dead Tree Trunk](https://polyhaven.com/a/dead_tree_trunk) | `dead_tree_trunk` | Rob Tuytel |
| [Modular Fort 01](https://polyhaven.com/a/modular_fort_01) | `modular_fort_01` (cut into pieces in `models/fort/` by `art/blender/fort_kit.py`) | Rico Cilliers |
| [Wooden Crate 02](https://polyhaven.com/a/wooden_crate_02) | `wooden_crate_02` | James Ray Cock, Jurita Burger |
| [Wine Barrel 01](https://polyhaven.com/a/wine_barrel_01) | `wine_barrel_01` | James Ray Cock |
| [Wooden Bucket 01](https://polyhaven.com/a/wooden_bucket_01) | `wooden_bucket_01` | James Ray Cock |
| [Gothic Statue](https://polyhaven.com/a/gothic_statue) | `gothic_statue` (broken in two) | Benny Weimer |
| [Large Castle Door](https://polyhaven.com/a/large_castle_door) | `large_castle_door` | Tina |
| [Kite Shield](https://polyhaven.com/a/kite_shield) | on the skeleton soldiers (`models/skeletons/`) | Ulan Cabanilla |
