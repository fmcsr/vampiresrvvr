# Art style guide

**Direction:** chosen on 2026-11-17 as hand-painted and exaggerated (Hades, World of Warcraft), then changed on 2026-11-18 for the powers and the map to **realistic, like Diablo**: photo-scanned surfaces and props (CC0, Poly Haven), dark stone and ash, lava and fire as the main light, a cold, foggy night. On 2026-12-22 the rest followed: the map's pieces are modelled one by one and wear scanned surfaces, the horde is a real human skeleton (BodyParts3D, CC BY 4.0), and the characters' gear is baked from scanned rust, leather, cloth and wood. The hero and the bosses keep Quaternius' CC0 bodies and rig. The painted pipeline below still builds the desert crypt kit, now only in the kit gallery and the benchmark.

Everything is made in Blender by script (see [art/README.md](../../art/README.md)), so any piece can be rebuilt, tweaked and rebuilt again.

## Scale

Characters keep their size in the world; the camera decides how big they look. The game camera sits 20 m from the hero, looking 55° down with a 45° field of view, so a 2 m figure is about 7% of the screen's height (75 px at 1080p) and the view is about 29 m wide around the hero. Everything else is measured against the hero:

| What | Size |
|---|---|
| Hero | 2 m tall with human proportions: the head about a seventh of the height, the hips at half of it |
| Skeleton | 1.9 m, thin |
| Bone Giant | 3.2 m |
| Bosses | about 4.5 m |
| Running | 6.5 m/s (World of Warcraft's run speed for characters this size); a run cycle covers 6.5 m a second so the feet don't slide |
| Gates and breaches | at least 5 m wide and 4.6 m tall |
| Walls | 4 to 6 m tall; walls between the camera and the hero (the south side) stand lower |
| Courtyards | at least 24 m across |
| Lava cracks | 2 to 3 m wide; bridges at least 3 m wide |
| Columns | about 1.2 m thick |
| A map | about 125 m across inside its walls: about 4 screens wide, a 20-second run from wall to wall |

When a layout grows or shrinks, only the plan grows (positions, distances, openings); heights and the size of each piece stay, since they are measured against the hero.

## The realistic look

- **Real things, worn.** Every surface comes from a scan (Poly Haven, CC0) or is baked from one; then it gets its own history: mud climbing from the ground, soot by the fires, rust in the hollows, edges rubbed bright, cloth torn and faded. Nothing is clean or new.
- **Built the way it's built.** A wall is stones, a table is boards, a tent is cloth pegged down; the geometry shows it, so it still reads from 20 m where a texture alone would not.
- **Dark base colors.** The game's exposure is high and the hero carries a torch: steel is about 0.1 to 0.2 (linear), dyed wool under 0.15, stone 0.2 to 0.35. Paler than that turns to plaster. Metal is 0.6 to 0.85 metallic, with a normal and a roughness map; a flat metal looks like plastic.
- **Things run into the ground.** Heaps, mounds and trenches wear the ground's own shader; stones and posts get mud at the foot and shade under them.
- **Fire makes the picture.** Warm light pools around fires, forges and lava against a cold moon; saturated color is kept for fire, the army's red, the powers and the loot.

## Shapes (the painted kit)

- **Chunky and heavy.** Thick columns on big plinths under wide capitals, oversized stones, generous bevels on every edge; no razor-sharp corners.
- **Nothing perfectly straight or round.** Corners are pushed a few centimetres off, columns taper and bulge, round pieces have 8 to 12 sides, and pieces lean a little when they're placed.
- **Shapes that read from the game camera** (20 m away, looking 55° down). Silhouettes and big masses matter; detail under about 10 cm doesn't show.
- **Ruins break in big, readable chunks:** jagged column tops, wall courses that step down, fallen blocks at the foot.

## Color and paint

The color lives in the texture; lighting only adds to it. Each piece is painted procedurally and baked into its own texture by `art/blender/painted.py`:

- soft blobs of color, like broad brush work
- on stone, painted chips of slightly different shades with darker grout between them and a few dark cracks
- lighter, warmer tops and darker, cooler feet
- a painted top light on faces that look up
- colored shadows in the crevices, tinted toward violet
- worn edges that catch the light, tinted toward cream

**Palettes** (in `painted.py`): warm sandstone from ochre to honey, cool grey-violet flagstones, terracotta, bronze, rock and sand. Stone and sand are warm and shadows are cool; fire is the most saturated color in the scene.

## Technical rules

| What | Rule |
|---|---|
| Units and pivot | Metres; the pivot is on the ground at the piece's center |
| Walls | 4 m long along X, ending flush at x = −2 and 2 m so they line up |
| Faces | 25 to 500 per piece (props under 400) |
| Texture | One per piece: 256 px for small rocks, 512 px for props and tiles, 1024 px for columns, walls and arches (about 128 px per metre) |
| Export | glTF (`.gltf`, `.bin` and one PNG) into `models/painted/<kit>/`; Godot imports them as they are |
| Material in Godot | Lambert-wrap diffuse and no specular, so the paint isn't fought by shine; glowing parts (coals) use emission |
| Collision | Added by the arena code, not part of the models |
| Crevice shadows | Baked from the piece alone, so a piece looks right wherever it stands |

## Lighting

The run's current blue night pulls the paint toward lilac. The coming lighting pass is meant to keep the paint's colors: a darker, neutral-warm ambient light, a pale moon and warm fires. `tests/kit_gallery.tscn --lighting=painted` previews it; `--lighting=game` shows the current night.

## Kits

**desert_crypt** (first batch, 19 pieces) in `models/painted/desert_crypt/`:

- columns: `column`, `column_broken_tall`, `column_broken_short`, `column_drum`
- walls: `wall`, `wall_broken`
- `arch`, `rubble_pile`, rocks: `rock_large`, `rock_medium`, `rock_small`
- props: `urn`, `urn_broken`, `brazier`, `sarcophagus`, `obelisk_broken`
- floor: `floor_tile`, `floor_tile_cracked`, `floor_tile_broken` (2 m tiles)

The sand ground is not a piece: `shaders/painted_sand.gdshader` paints it in world space, so 200 m of sand never shows a repeating tile.
