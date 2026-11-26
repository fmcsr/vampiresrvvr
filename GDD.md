# Game Design Document (GDD) — Working Title: *vampiresrvvr*

> Version 0.11 · 18 November 2026 · Status: prototype v0.4 playable; v0.5 in progress (sound and game feel done; the hero, horde and bosses with human proportions, the dark fantasy interface, boss rings and the Ash Fortress blockout in)

## 1. Concept

A single-player action-survivors game played from a Diablo 4 camera angle: you fight wave after wave of hordes with active skills, and after cutting down the bosses you have to **get out alive** with your loot.

**Hooks:**
- Survivors-genre horde chaos + Diablo-style active-skill combat
- Extraction tension: "Do I get out now, or risk it for more?"
- Entry gear can be lost, so every run carries real risk

## 2. Key Decisions

| Topic | Decision |
|---|---|
| Engine | Godot 4, 3D |
| Camera | Diablo 4 style: tilted 55° from above, 20 m from the character, fixed-angle perspective that follows the character (a 2 m character is about 7% of the screen's height) |
| Mode | Single-player |
| Combat | Melee: automatic Sword Swing (quarter circle) + 4 active powers (1 / 2 / 3 / 4) + a dodge (Space) |
| Powers | 11 powers in a Diablo-style skill tree; 4 go into the loadout (at most 1 ultimate); Shadow Dash takes no slot and replaces the dodge |
| Skill points | From character level; XP is kept only if you escape; 1 point per level |
| Skill refunds | Gold per point; "Reset all" for a full redistribution |
| Cores | Used both for permanent stat upgrades and for unlocking new characters and powers |
| Loss rule | If you don't make it out, you lose the run loot **and your entry gear** (Tarkov style) |
| Map | Handcrafted fixed maps; gate and chest positions are random each run, and elites come hunting the player |
| Visuals | Hand-painted and exaggerated (the feel of Hades and World of Warcraft), made in Blender by script ([style guide](docs/art/style-guide.md)). The hero, the horde and the bosses are built on Quaternius' CC0 rig and animation library; the powers and the Ash Fortress are realistic, like Diablo (chosen on 2026-11-18 over a painted, Hades-like look): photo-scanned CC0 surfaces and props from Poly Haven, a cold, foggy night lit by fire |
| Audio | CC0 sound packs from OpenGameArt plus a few synthesized sounds; CC0 music for the camp, the run and boss fights / the final escape |
| Game feel | Damage numbers on every hit (can be turned off), particle bursts, hit-stop on big impacts, red screen edges and a heartbeat at low health |
| Theme | Dark fantasy: cursed lands, skeletons, demons |
| Run length | 15 min to the final boss (~17 min including the exit) |
| Bosses | Mini-bosses at minutes 5 and 10, final boss at minute 15; each is a duel inside a ring the horde forms around the player |
| Final exit timer | 90 s countdown after the final boss dies |
| Camp | Menu screen with Equipment, Skills, Shop, Core Tree and Settings tabs |
| Items | Shop + run loot; Diablo-style rarity and random affixes |
| Core Tree | Branching tree: Might, Resilience, Fortune |
| Core sources | Mini-boss: 1 (run loot, at risk); final boss: 3 (safe immediately) |

## 3. Run Flow (Core Loop)

1. **Preparation (Camp):** Pick a character and equip gear (everything you equip is at risk).
2. **Entry:** The player enters the map and the waves begin.
3. **Survive and power up:** Collect XP, pick 1 of 3 boons on each level-up, and grab loot from chests.
4. **Mini-bosses:** At minutes 5 and 10 the horde gathers into a ring around the player and a mini-boss rises inside it (see the boss ring in Section 7). Each time one dies, the ring crumbles and the **early exit gate** opens at a new spot on the map.
5. **Greed decision:** The player can head to the gate and leave with the current loot, or keep going until the final boss.
6. **Final boss (minute 15):** The Bone King rises in the last ring. Killing it secures the **cores**. The final exit gate opens somewhere **completely different**, the horde thickens and a **90 s** countdown starts.
7. **Outcome:** (see Section 5)

## 4. Exit Gate System

- Each mini-boss death **relocates** the gate; the previous gate closes. The early gate opens at least 22 m from the player.
- The final gate opens at least 40 m from the player and at least 25 m from the previous gate. Once the final boss is down, the early gate never opens again.
- **Gate signal:** A compass arrow circling the character points to only one of 8 directions (a rough heading). The gate's pillar of light, reaching into the sky, is visible from afar. The player has to find the exact spot.
- **Exiting:** Stand inside the ring for 3 s. Taking damage resets the progress; stepping out of the ring rewinds it fast. To exit in a crowd, you have to clear space with Frost Nova.
- **Final escape:** When the final boss dies, the enemy spawn rate increases 2.5×. If you don't get out within 90 s, the gate closes; the result is the same as dying.

## 5. Reward and Loss Rules

| Layer | Example | Early exit | Exit after final boss | Death / timeout |
|---|---|---|---|---|
| In-run progression | Level, boons | Reset | Reset | Reset |
| Run loot | Gold, materials, items | **Banked** | **Banked** | Lost |
| XP | XP collected during the run | **Added to character level** | **Added** | Lost |
| Entry gear | Equipped weapon/armor | Kept | Kept | **Lost** |
| Core (mini-boss) | 1 core / boss | **Banked** | **Banked** | Lost |
| Core (final boss) | 3 cores | — | **Banked** | **Kept** (if the boss was killed) |

> Note: If the player dies after the final boss is killed, they keep the final boss's cores and lose everything else.
> If the game is closed mid-run, the run counts as failed on the next launch (equipped gear is lost). "Withdraw from Run" on the pause screen has the same result.
> The free basic kit is entry gear too, but it costs nothing to take again, so a failed run only really costs the gear you paid for or found.

**Run loot:**
- **Gold:** The map starts with 8 chests; a new one is added every 45 s (up to 10). A chest gives 15 + (minute × 4) gold. Bosses drop 100 / 200 / 300 gold.
- **Items:** 25% chance from a chest (mostly Magic), 1 from a mini-boss (mostly Rare), 2 from the final boss (Rare or Legendary).
- Found items stay in the "Bag" and can't be used during that run; they move to the stash when you escape.

## 6. Meta Progression

**Camp:** The menu screen between runs, with Equipment, Skills, Shop and Core Tree tabs and a "Start Run" button. When a run ends, the results screen takes you back to Camp.

**Character level and skill points:** XP collected during a run is added to your character level only if you escape. Going from level n to n+1 takes 400 + 100 × (n − 1) XP; the max level is 40. Level 1 gives 4 points (3 for the starting powers, 1 to spend) and every level after that gives 1: 43 points at level 40, while the full tree costs 77. So not every power can be maxed; you have to choose.

**Skill tree (Diablo style):**
- 11 powers in 4 tiers: **Basic** (unlocked), **Defensive** (2 points in lower tiers), **Power** (5 points), **Ultimate** (8 points).
- Each power takes 1–5 ranks (+12% power per rank). After the first rank, the **Enhanced** upgrade (1 point) unlocks, and after that a choice of one of two **options** (1 point).
- The loadout has 4 slots (keys 1–4), with at most 1 ultimate power. Putting an already-slotted power into another slot swaps the two.
- Shadow Dash takes no slot: once learned, it is the dash on Space instead of the dodge.
- **Refunds:** Each point costs 10 + 3 × (level − 1) gold. Switching options costs no points, only this fee. "Reset all" refunds every point (fee × points spent). While a higher tier has points in it, you can't make a refund that would break a lower tier's gate.
- Starting setup: Fire Wave, Frost Nova and Whirlwind at rank 1 on keys 1–3, and one free point (enough for Shadow Dash or a fourth power). Old saves without skills get this setup; a slotted Shadow Dash leaves the loadout and stays learned.

**Equipment:**
- Three slots: Weapon, Armor, Charm. Equipped items go into the run and are lost if it fails.
- Rarity: Common (gray), Magic (blue), Rare (yellow), Legendary (orange). Each item has a base stat determined by its slot (weapon → damage, armor → health or damage reduction, charm → speed / cooldown / pickup / gold). Rarity raises the values and adds 1–3 random extra affixes.
- Stats: damage, max health, move speed, cooldown (capped at −50%), attack speed, power area, pickup radius, health regen, damage reduction (capped at 60%), gold find, item find.
- A new profile starts with the free basic kit equipped and 50 gold.

**Shop:**
- **Free basic kit:** one basic item per slot (Rusty Sword, Tattered Robe, Bone Charm), free in the Shop or straight from an empty slot in the Equipment tab. Kit items can't be sold and you can hold one per slot, so a player who loses everything is never left empty-handed and there is nothing to farm. (Until v0.5 basic items cost 60 gold, more than the 50 starting gold.)
- "Today's wares": 3 random items, refreshed after every run. Prices: Magic 180, Rare 420, Legendary 900.
- Items in the stash sell for a quarter of their price.

**Core Tree:** Three branches grow from the central "Essence": **Might** (damage, attack speed, power area → Doom Master: cooldown −10%), **Resilience** (health, damage reduction, health regen → Undying: damage reduction 8%), **Fortune** (gold, speed, pickup radius, cooldown → Lucky Star: item find +30%). Each branch has 6 nodes costing 1-2-2-3-3-4; the full tree costs 45 cores. A node can be unlocked once any node it connects to is unlocked.

**Saving:** `user://profile.json` (on macOS: `~/Library/Application Support/Godot/app_userdata/vampiresrvvr/`). The game saves automatically after every change. Settings (volumes, damage numbers, screen shake) are kept in `user://settings.cfg`.

**Later:** Unlocking new characters with cores; character-specific power pools.

## 7. Combat

- **Movement:** WASD; like a Diablo hero the character faces where it runs, and a swing or an aimed power turns its upper body to the target (the whole body when it stands still).
- **Dodge (Space):** a short roll (3.5 m in 0.15 s) in the move direction, or toward the aim point when standing still. It slips through enemies without pushing or hurting them, nothing hurts the hero while it lasts, and it has a 1.5 s cooldown. Learning Shadow Dash replaces it.
- **Sword Swing (automatic, melee):** Sweeps a quarter circle (90°) toward the nearest enemy within reach (3 m); everyone in the arc is hit and pushed back slightly. 14 damage every 0.55 s. There are no projectiles.
- **Active powers:** 4 of the 11 powers in the skill tree are slotted.
- **The horde (Diablo-like, since 2026-11-26):** fewer, tougher skeletons, so every power counts. At most 100 alive at once (siege waves and summons may add 20 more); they come at 0.3 a second, plus 0.22 for every minute of the run; a siege wave brings 6 + 2 per minute. Health: Soldier 54, Rogue 33, Bone Giant 330, all +10% per minute. XP per kill stayed the same, so a run reaches fewer levels and each boon counts more.
- **Enemy attacks:** an enemy in reach starts a swing and holds still; the hit lands after a short windup (0.3 s for the Skeleton Rogue, 0.35 s for the Soldier, 0.5 s for the Bone Giant) and only if you are still in reach, so stepping away avoids it.

| Tier | Power | Cooldown | Enhanced | Option A | Option B |
|---|---|---|---|---|---|
| Basic | Fire Wave — cone of fire, knockback | 3.2 s | Range +25% | Embers: 3 s burn | Firestorm: half circle, cooldown +1 s |
| Basic | Whirlwind — spins for 2.5 s, hitting repeatedly | 7 s | +1 s | Relentless Spin: no slowdown | Blood Storm: health per hit |
| Basic | Soul Chain — pulls enemies to you | 8 s | Range +30% | Shackles: 1.5 s freeze | Soul Harvest: health per enemy pulled |
| Defensive | Frost Nova — freezes everything around you | 8 s | Freeze +1 s | Shatter: +25% damage to frozen enemies | Frost Burst: area +40% |
| Defensive | Shadow Dash — invulnerable dash on Space instead of the dodge (no slot): longer, and hits enemies in its path | 5 s | Cooldown −1 s | Shadow Trail: +30% damage for 2 s afterward | Shadow Burst: area damage at the end |
| Defensive | Bone Shield — 6 s damage-absorbing shield | 11 s | Thorns damage to attackers | Bone Burst: explodes when it ends | Hardened Bone: +4 s, +15% speed |
| Power | Earthquake Leap — leap to the aim point, stun on landing | 7 s | Stun +0.6 s | Aftershock: landing spot deals damage for 3 s | Winged Leap: cooldown −3 s |
| Power | War Cry — +25% damage and attack speed for 6 s | 14 s | +2 s | Terror: double knockback, freeze | Battle Fury: cooldown recharges 25% faster |
| Ultimate | Heaven's Wrath — huge blast at the aim point | 36 s | Area +20% | Triple Strike: 3 blasts | Apocalypse: cooldown −15 s |
| Ultimate | Sword Rain — swords fall from the sky for 4 s | 40 s | +2 s | Blade Storm: twice as dense | Razor Rain: each sword deals area damage |
| Ultimate | Skyfall — leaps up to 12 m onto the aim point and crashes down with a chop: 180 damage in 5.5 m, knockback, 0.8 s stun; no damage taken from the crouch to the landing | 32 s | Area +25% | Molten Crater: the crater burns for 4 s | Second Impact: a smaller second shockwave 0.6 s later |

- **Key bindings:** Powers are on keys 1-2-3-4 and the dash on Space, pressed with the same hand as WASD; the mouse only aims. Holding a power's key casts it automatically whenever it's ready. Boon cards can only be picked with the mouse, because keys 1-3 are powers. Keys can be rebound in Project Settings → Input Map.
- **Boons (Hades style, in-run):** General boons (damage, health, speed, cooldown, pickup, regeneration), sword boons (Swift Blade, Wide Swing, Long Blade) and a "<Power> Mastery" for each power in the loadout (+25% power, up to 3 times). Boons for unslotted powers don't show up.
- **Held enemies:** a frozen, stunned or feared enemy stops where it is and shows what holds it: ice (Frost Nova), a daze (Earthquake Leap, Skyfall), spectral chains (Soul Chain's Shackles) or fear (War Cry's Terror). Burning enemies give off flames.
- **Bosses:** Every special attack is telegraphed on the ground first: a red circle for a ground slam, an orange strip for a charge, a purple circle for a summon, green circles for an arrow volley. Bosses can't be knocked back; Frost Nova freezes them for 25% of the normal duration. After a special attack a boss stands still for a moment while the strike plays out. Bosses are giants on the hero's rig gone bad (`art/blender/bosses.py`): tinted darker, a faint glow and a light in their color, glowing eyes and rising wisps.

| Boss | Minute | Model | Health | Attacks | Reward |
|---|---|---|---|---|---|
| Grave Warden | 5 | Hooded archer with a crossbow, green | 1200 | Arrow volleys (5 circles, the first on the player; two specials in three), charge | 100 gold, 1 core, 1 item, early gate |
| Blood Butcher | 10 | Bald brute with a cleaver-like axe, blood red | 2600 | More frequent slams, longer and faster charges | 200 gold, 1 core, 1 item, gate relocates |
| Bone King | 15 | Crowned skeleton with a skull staff, purple | 5200 | Ground slam, charge, summons 4 skeletons every 3rd attack | 300 gold, 3 safe cores, 2 items, final gate |

- **Boss ring:** When a boss is due, the horde stops hunting and gathers into a ring (10 m radius) around the player over 2.8 s; the ring follows the player until it closes. Skeletons nearest the ring's line take a place first; when it closes, latecomers are pulled into place in a puff of smoke, empty places fill with Soldiers climbing out of the ground, and those without a place vanish in smoke (no XP). The ring's skeletons stand still, can't be hurt or frozen and powers don't find them; they swing at the player who comes within reach of the ring. An unseen wall just inside them stops the player (dashes and leaps too), the boss and its summons. The boss climbs out of the ground in smoke (1.4 s, can't be hurt), roars, and the duel begins: no spawns or siege waves during the fight, and the next siege wave comes at least 20 s after it. When the boss dies, the ring crumbles around from where it fell and each skeleton drops its XP. One fight at a time: a boss due during another fight waits for it to end. During the fight the camera pulls back and leans towards the ring's center.

- **Elites:** From 2:30 an elite comes hunting the player now and then: one at a time, the next one 100 s after the last one came if it's dead by then, none after 14:30 or during a boss fight (one that is hunting slips away into the shadows, without loot, when a boss ring gathers; the next waits 30 s after the fight). It comes from out of sight, announced on screen, and its health shows where a boss's would. Elites look gone bad like the bosses (darkened, glowing eyes, a light in their color), take only 6% of their health a second from lava and are held for half as long.

| Elite | From | Model | Health | Attacks | Reward |
|---|---|---|---|---|---|
| Hooded Stalker | 2:30 | A hooded assassin in black with a long dagger in each hand, red eyes, 2.3 m | 800 (grows like the horde's) | Dagger swings (12); every 6.5 s a Shadow Step when the player is 3.5–18 m away: it sinks into a pool of shadow, a crimson warning (2.4 m) fills in 1 s where the player is heading (or just behind a player who stands still), and it rises there and strikes for 24. It can't be hurt while hidden; holding it as it rises breaks the strike | 40 gold + 6 per minute, 1 item (Magic 45%, Rare 45%, Legendary 10%), 20 XP |

- **Juice:** Hit-flash, screen shake, short hit-stop, particles, damage numbers.

## 8. Idea List (Beyond the Prototype)

- **Heavy load:** Carrying too much loot slows the player down.
- More elite enemies (the Hooded Stalker is the first); elite packs or affixes like Diablo's
- Gear insurance / safe slot
- Procedural map generation
- Co-op

## 9. Prototype Scope

### v0.1 — Playable core ✅ (31 October 2026)
- [x] Godot 4 project skeleton, folder structure
- [x] Diablo-angle follow camera
- [x] WASD movement, facing the mouse
- [x] Automatic basic attack
- [x] 4 fixed powers + cooldown UI
- [x] 3 enemy types, wave spawning, object pooling
- [x] XP, level-up, boon screen with 3 choices (15 boons)
- [x] Single greybox map
- [x] Extra: pause screen, death screen and restart, automated smoke test

### v0.2 — Extraction loop ✅ (1 November 2026)
- [x] Mini-boss + relocating early exit gate
- [x] Final boss + final gate at a new location + countdown
- [x] Gate signal (compass / light beam)
- [x] Run loot and results screen (gained / lost)
- [x] Extra: gold chests, 3 bosses with telegraphed attacks, powers moved to keys 1-4, Shift+T test shortcut, scenario-based automated tests

### v0.3 — Meta and equipment ✅ (1 November 2026)
- [x] Camp screen, simple equipment slots (weapon + armor + 1 accessory)
- [x] Equipment loss rule
- [x] Permanent stat tree bought with cores (branching, 19 nodes)
- [x] Save system
- [x] Extra: random items with rarities, shop, item and core drops during runs, abandoned-run rule, "Withdraw from Run", automated test for Camp

### v0.4 — Skill tree and melee ✅ (1 November 2026)
- [x] Automatic Sword Swing (quarter circle) instead of projectiles
- [x] Diablo-style skill tree with 10 powers: 4 tiers, 5 ranks, Enhanced upgrade, A/B options
- [x] 4-slot power loadout (at most 1 ultimate)
- [x] Refunds for gold and "Reset all"
- [x] Character level (XP is kept only on escape) and skill points
- [x] Extra: HUD shield indicator for Bone Shield, per-power Mastery boons, old save migration, automated test that tries every power option across 6 loadouts

### v0.5 — Visual pass (in progress)
**Step 1, sound and game feel ✅ (2 November 2026)**
- [x] Sound effects from six CC0 packs plus synthesized XP, level-up, core, gate hum, heartbeat and fire sounds (`audio/CREDITS.md`)
- [x] Music: camp, run, and boss fights / final escape, with crossfades
- [x] Damage numbers on every hit: sized by hit strength, tinted by power, quick hits on one enemy add up
- [x] Particle bursts: hit sparks, bone shards, gore, dust, embers, ice shards, soul wisps, glints
- [x] Hit-stop on big impacts, slow motion when a boss dies, enemies squash when hit
- [x] Red screen edges on hits; heartbeat and pulse at low health; a gate hum that rises while extracting; a ticking clock in the last 10 seconds
- [x] Settings: master, music and effects volume, damage numbers, screen shake (pause screen and camp)

**Step 2, art (in progress)**
- [x] Benchmark: 300 animated KayKit skeletons cost about 1.5 ms when each is merged into one mesh and casts no shadow (10 ms as nine shadowed parts); `tests/perf_test.tscn`
- [x] The Knight as the hero: blended running and strafing while facing the mouse, upper-body sword swings that turn to the enemy hit, an animation for every power, a flinch on big hits, a death fall (replaced on 2026-11-18, below)
- [x] A hero with human proportions (2026-11-18): a 2 m hooded swordsman assembled by `art/blender/hero.py` from Quaternius' CC0 packs (the superhero head, the ranger outfit in its brown colors, the Universal Animation Library rig and clips) with a scripted sword; the clips are exported under the game's own names (Idle, Run, Swing_A/B/C, Hit, Death, Roll, Leap, Cast_Shoot, Cast_Raise, Throw, Block, Roar). Like a Diablo hero it faces where it runs (the free clips have no strafing); a swing or an aimed power turns its upper body to the target by up to 100 degrees while it runs (`UpperBodyTwist`, a skeleton modifier), and the whole body when it stands still. Whirlwind holds a swing frozen mid-sweep while the model spins
- [x] The skeleton horde and the bosses with human proportions (2026-11-18), on the hero's rig so they share its animation library. `art/blender/skeleton.py` builds the skeletons from chunky shapes, each bound whole to one bone, painted and baked like the kit (soldier: sword and round shield; rogue: two daggers, older bones; Bone Giant: horned bronze helm, pauldron, great axe); the finger bones are dropped, so 25 bones animate. Clips: Walk (the jog, soldiers and rogues), Shamble (the zombie walk, giants), Slash, Cut, Heavy, Guard, Death and Rise (getting up from the ground). `art/blender/bosses.py` builds the Grave Warden (ranger outfit, crossbow), the Blood Butcher (peasant outfit, cleaver-like axe) and the Bone King (a crowned skeleton with a skull staff); their GlowEyes take the boss's eye color in the game
- [x] Skeleton horde: the Skeleton Minion as the Soldier (sword and small shield), the Skeleton Rogue as the fast enemy replacing the Ghoul (two blades), the Skeleton Warrior enlarged 1.6× as the Bone Giant (axe and large shield, the only one with a real shadow). Each skeleton and its weapons are merged into one mesh with glowing eyes and a blob shadow; off-screen skeletons don't animate, and above 100 enemies each animates every other frame
- [x] Enemy swings land after a windup and can be stepped out of; siege waves and boss summons climb out of the ground (1.2 s, hittable, can't attack); the dead collapse into bone piles that sink away after 1.3 s
- [x] Dark fantasy interface: iron plates with gold trim drawn in code (`IronFrame`), Cinzel for titles and Alegreya Sans for text, game-icons.net icons for every power, item, stat and menu. The camp opens on a Prepare screen (the hero on a stone disc, the gear and powers you take in, total bonuses, what you'd lose) with the other tabs in a side menu with badges; gear is shown as an icon grid and compared with what you wear; good items and withdrawing ask before they happen; Core Tree nodes show their stat's icon (names in tooltips and the side panel); the pause screen is a menu with Resume; level-up cards show an icon, rank pips and the total before and after
- [x] Power effects glow: the ground shapes add light (an energy shader with a bright rim and drifting texture) instead of flat paint (replaced on 2026-11-18, below)
- [x] Adventurer bosses, enlarged: the Rogue (minute 5, with a new telegraphed arrow volley), the Barbarian (minute 10), the Mage as the necromancer Bone King (minute 15), each with its own animations for walking, swings, specials, rising and dying
- [x] A "corrupted" look for the bosses: tinted darker with a faint glow and a light in their color, glowing eyes, rising wisps; the Bone King wears a crown instead of the wizard hat
- [x] Boss ring: the horde gathers into a ring around the player, the boss rises from the ground in smoke, a duel with no spawns inside an unseen wall, the ring crumbles into XP when the boss dies (Section 7)
- [x] Skyfall, the 11th power (Ultimate): a leap onto the aim point that ends in a chop and a shockwave
- [x] Dev mode, a temporary test tool: a Settings check box that switches the camp and runs to a dev save (`user://profile_dev.json`, a fresh copy of the real save each time it's turned on, with unlimited gold, cores and skill points) and starts runs with every power at max rank and Enhanced on keys 1–9 and 0, and Shadow Dash on Space; the hero still takes damage but its health stops at 1, so it can't die. Turning it off brings the real save back untouched; switched during a run, it waits until the run is over. To be removed once testing is done; every piece is marked "Dev mode (temporary)" in the code
- [x] ~~Toon shader and outline~~: dropped (2026-11-26), since the powers and the map went realistic, like Diablo
- [x] Environment (first version, replaced by the Ash Fortress and removed on 2026-11-26 with its sand, prop and grass shaders and the KayKit Dungeon and Halloween pieces; they are in the git history, commit c33e3b6): a dungeon swallowed by the desert, built from layout tables with a fixed seed: dusky sand, the old KayKit stone floor showing through, 22 solid ruins, half-buried KayKit walls at the edges, about 1,200 dry grass tufts that sway and six flickering lights
- [x] New art direction chosen (2026-11-17): hand-painted and exaggerated, replacing the KayKit look step by step, the map first. Art pipeline: Blender scripts build each piece, paint it procedurally (color blobs, painted chips with darker grout, a warm top and a cool foot, violet crevice shadows, worn light edges), bake the paint into its own texture on the GPU and export glTF (`art/`, `docs/art/style-guide.md`)
- [x] First desert crypt kit: 19 pieces (columns intact and broken, a fallen drum, walls, an arch, rubble, rocks, urns, a brazier with glowing coals, a sarcophagus, a broken obelisk, 2 m floor tiles) and a painted sand shader for the ground; reviewed in `tests/kit_gallery.tscn`
- [x] Scale standard (2026-11-18): characters keep their world size (the hero 2 m with human proportions, skeletons 1.9 m, the Bone Giant 3.2 m, bosses about 4.5 m) and the camera moved in from 24 m to 20 m so they read bigger; architecture is measured against the hero (gates at least 5 m wide, walls 4 to 6 m, courtyards at least 24 m). The table is in `docs/art/style-guide.md`
- [x] The Ash Fortress, a hand-designed map, playable as a blockout (2026-11-18): a ruined fortress on a volcanic plateau above a lava sea, about 125 m across inside its walls. A breached outer wall (the exit gates open in its five breaches), a courtyard with five forges and a landmark in each corner (a fallen colossus with its hammer, a prison yard with cages and a gallows, a broken siege engine, slag heaps), three lava cracks crossed by bridges, an inner wall with six gates, and the ruined keep inside a ring of lava with four bridges. The south walls stand low so the camera sees over them. `art/blender/ash_fortress.py` builds it from layout tables and exports the model (`models/blockout/`) and the layout (`resources/maps/ash_fortress.json`: colliders, lava, bridges, exits, start, lights); `scripts/world/game_map.gd` builds the colliders, lava and lights from it and the start, the playable size and the exit sites go to the player, spawner and director
- [x] Lava burns everyone standing in it: the player loses 10% of max health a second (not while leaping or dashing over it), skeletons 35% and bosses 2%, and skeletons keep burning for a second after they step out; bridges are safe, and nothing spawns in lava
- [x] Enemies find their way around walls: a navigation mesh is baked from the map's colliders when a run starts, and an enemy more than 4 m from its goal walks toward the next corner of the way there, looked up again every half second (bosses and skeletons marching into a boss ring too)
- [x] A dodge on Space for every hero (2026-11-18): a short roll through the horde that neither pushes nor hurts anyone, untouchable while it lasts, 1.5 s cooldown. Shadow Dash left the loadout: once learned in the skill tree, it is the dash on Space instead (the HUD and the camp's Prepare screen show it after the four power slots). New heroes start with three powers and one free point
- [x] Weapons held by the grip (2026-11-18): the hero's sword and the skeletons' and bosses' weapons were held by their middle; each weapon's origin is now its grip
- [x] Power effects redone in a realistic, Diablo-like style (2026-11-18). Fire Wave was first built in two looks, painted like Hades and realistic like Diablo, and the user chose the realistic one. `PowerFx` (`scripts/fx/power_fx.gd`) is the run's effect node: shared GPU particle systems fed one particle at a time (fire, fireballs, soot, dust, mist, shadow smoke, embers, sparks, wisps, ice shards, motes, solid debris lit by the scene, flashes) and helpers for ground marks (scorch, cracks, frost, heat haze, shockwaves that bend the air), beams and lights; each power's look is one script in `scripts/fx/powers/`, the shaders are in `shaders/fx/`. Fire Wave: a wall of fire rolling out, soot, embers, charred ground cooling for seconds. Whirlwind: steel trails at blade height, dust and wind whipped round. Soul Chain: spectral chains hauling enemies in over a vortex of souls. Frost Nova: frost racing over the ground behind a shockwave, ice shards and mist. Shadow Dash: a trail of shadow smoke and violet wisps (Shadow Burst: an explosion that stains the ground). Bone Shield: a whirling guard of bone shards inside a barrier that flashes when hit, scattering when it ends. Earthquake Leap: a cracked crater, a dust ring and flying rock (Aftershock: glowing cracks). War Cry: shockwaves and red fury rising off the hero. Heaven's Wrath: a golden sigil charging, then a column of light, cracks glowing gold. Sword Rain: spectral swords plunging with light trails. Skyfall: a meteor's fall onto a closing ring of fire, a fireball, shockwaves and a molten crater. The plain dodge kicks up dust. Enemies show what holds them (ice, a daze, spectral chains, fear) and burning ones give off flames
- [x] The Ash Fortress made realistic, like Diablo (2026-11-19, the user's choice after the effects): the blockout's materials are mapped on import to photo-scanned CC0 surfaces from Poly Haven (`materials/fortress/`): dark block walls over a darker course of ruined stone, volcanic paving in the keep and its yard, cliffs and lava banks of dark rock, studded wood, rusty iron. The ground mixes gravelly dirt, burned patches and remnants of paving (`shaders/terrain_ground.gdshader`, laid from above, with its tiling broken up); lava is a dark crust drifting over molten rock that glows through the cracks (`shaders/lava.gdshader`). The walls have battlements where they still stand and broken stones where they've fallen; `art/blender/ash_fortress.py` also scatters scanned rocks (made lighter by `art/blender/scan_props.py`) at the walls' feet, banked along the lava, as pebbles over the courtyard and as solid boulders, and places crates, barrels, fire pits, an iron gate and fallen trunks, and 30 torches along the walls; the game draws the rocks as MultiMeshes in 24 m squares and burns the torches near the hero. Night: AgX tone mapping, a cold moon with shadows, SSAO, volumetric fog, a brighter torch on the hero. About 100 enemies with every power firing still run at 120 fps
- [x] Details on the fortress's own pieces (2026-11-26): the corner towers have a darker plinth, a cornice band, arrow slits and fallen stones; the north gatehouse has plinths, merlons and a stone arch over the gateway; the keep's piers have plinths and broken tops, its north wall windows and two red banners, and inside lie burnt roof beams, rubble and an iron brazier on the altar; the colossus keeps its broken legs on the plinth, with its torso, an arm and a fist fallen in front; the prison cages have more bars and floors, the gallows a platform and a rope, and the yard's iron gate stands between posts and stretches of wall; the siege engine has an A-frame, its throwing arm, a counterweight and a second wheel
- [x] The rest of the game's effects in the same realistic style (2026-11-26): the automatic Sword Swing leaves a steel arc that sweeps across its quarter circle and runs on past it, forehand and backhand by turns, with sparks and bone chips where it hits (`SwordSwingFx`); the bosses' warnings glow on the ground and fill until the blow lands (`shaders/fx/warning.gdshader`), the slam cracks the ground under a shockwave, the charge tears it up, the arrows strike in poisoned mist, the summon draws a sigil and a boss dies in a blast of dust and souls (`BossFx`); the exit gate is a sigil that charges while you stand in it and a column of light; the boss ring's line is a thin violet seam that sends out a shockwave as it closes; chests open in a golden flash; the small bursts (`Fx.burst`: sparks, bones, dust, ...) go through `PowerFx` too, and the old particle pool is gone
- [x] The camp's hero preview in the same style (2026-11-26): the hero on a flagstone platform edged with scanned rocks beside a stone fire pit whose flames, embers and flickering light fall on it, under a cold moon
- [x] The fortress's architecture (2026-11-26): buttresses along the inside of the outer walls, four flights of stairs (12 steps, 9 m) climbing the walls' inner faces to their tops, a raised dais with a step under the keep's altar and an arched doorway in its north wall; all of it solid (`build_architecture()` in `art/blender/ash_fortress.py`); the tour got a stop at the stairs
- [ ] Later: towers and a keep with real interiors, walkable wall walks, chains, more banners
- [x] Balance toward Diablo (2026-11-26, the user's choices): a third of the swarm, three times as tough (at most 100 alive instead of 300, spawns and siege waves cut to a third, every skeleton's health tripled); every power's damage ×1.5 and cooldown ×0.8 (rounded: Fire Wave 3.2 s, Whirlwind 7, Soul Chain 8, Frost Nova 8, Shadow Dash 5, Bone Shield 11, Earthquake Leap 7, War Cry 14, Heaven's Wrath 36, Sword Rain 40, Skyfall 32); the sword swing and XP per kill unchanged, so a run reaches fewer levels. Along with it: the Bone King summons 4 skeletons instead of 10 and the Hooded Stalker has 800 health instead of 450; the bosses' health is unchanged. In the 4-minute test run: 170 kills and level 7 (537 and level 13 before), at most 44 enemies at once
- [x] The first elite enemy, the Hooded Stalker (2026-11-26): a hooded assassin built by `art/blender/bosses.py` on the hero's rig (the ranger outfit turned charcoal, a long dagger in each hand, glowing eyes), dressed in-game like a boss (`CorruptedLook`) with a faint crimson light. It hunts the player from 2:30, one at a time, and steps through the shadows to strike where they're heading (see Elites in Section 7); killed, it drops gold, an item and XP. `scripts/enemies/elite.gd`, `elite_type.gd`, its look in `scripts/fx/combat/elite_fx.gd`, tuning in `resources/enemies/hooded_stalker.tres` and the `EnemySpawner` node's Elites group; new smoke scenario `elite`

## 10. Open Questions

- The game's name

## 11. Prototype Notes (v0.5)

**Running:** Godot 4.7 → Import → `project.godot` in this folder → F5. The game opens in Camp; press "Start Run" to begin a run. To reset the profile, just delete the save file (see Section 6).

**Controls:** WASD to move (the character faces where it runs) · the sword swings automatically · 1-2-3-4 for loadout powers (chosen in the Skills tab) · Space to dodge (Shadow Dash once learned) · Esc to pause (settings are there too) · pick boons with the mouse · to exit through a gate, stand in the ring for 3 s without taking damage · with dev mode on (Settings), every power is on 1–9 and 0, and Shadow Dash on Space.

**Test shortcut:** Shift+T fast-forwards time by 1 minute (only in editor/debug runs). Press it 4–5 times to try out the bosses and gates.

**Enemies:** Skeleton Soldier (from the start), Skeleton Rogue (minute 1, fast), Bone Giant (minute 2.5, tank), the Hooded Stalker elite (from 2:30, one at a time). Every minute, a siege wave ("Surrounded!") climbs out of the ground around the player.

**Where to tune balance:**
- Enemy types: `resources/enemies/*.tres` (edited in the Inspector), including swing windup, model, weapons, animations and pool size
- Rising, corpse and sink times, blob shadow size, when animations start skipping frames: constants at the top of `scripts/enemies/enemy.gd`
- Bosses: `resources/bosses/*.tres` (health, speed, attack values, arrow volley, gold reward; model, props, tint, eye and aura colors, crown, animations)
- Elites: `resources/enemies/hooded_stalker.tres` (health, speed, swings, the Shadow Step's timing, reach and damage, look, gold and items); when they come: the Elites group of the `EnemySpawner` node; their item odds: `ItemGenerator.DROP_WEIGHTS`
- Boss ring (radius, spacing, gather time, the boss's rise, crumble time, camera framing): constants at the top of `scripts/run/boss_arena.gd`; how far ring skeletons reach and how fast they march: constants at the top of `scripts/enemies/enemy.gd`; boss light and recovery after a special: constants at the top of `scripts/enemies/boss.gd`; how brightly bosses' and elites' eyes and bodies glow: `scripts/enemies/corrupted_look.gd`; the Shadow Step's sink, rise and recovery times: constants at the top of `scripts/enemies/elite.gd`
- Boss timings, countdown, gate distances, intensity during the escape: `RunDirector` node in the Main scene
- Time to stand in the gate: `scripts/run/exit_portal.gd` → `channel_time`
- Chest count and gold amount: `Chests` node
- Spawn rate, waves, health scaling, enemy cap: `EnemySpawner` node
- Player values and Sword Swing (damage, speed, reach, angle): `Player` node
- Power values (damage, cooldown, area, option effects): `@export` values and `_configure()` in `scripts/abilities/*.gd`
- Power names, tiers, descriptions, per-rank scaling and tier gates: `scripts/skills/skill_library.gd`
- Character level curve, starting points, refund cost, starting loadout: `scripts/autoload/profile.gd`
- Boons: `scripts/progression/boon_library.gd` (card text and effect come from the same value)
- Camera angle and distance: `CameraRig` node (`scripts/camera_rig.gd`); spawn distances follow it (`EnemySpawner` node)
- Level curve: `Player.xp_required()`
- Item value ranges, rarity multipliers and drop chances: `scripts/meta/item_generator.gd`
- Prices: `scripts/meta/item.gd` → `RARITY_PRICES`
- Core Tree nodes, costs and effects: `scripts/meta/core_tree.gd`
- Stat names and caps: `scripts/meta/stats.gd`
- Starting gold and number of shop wares: `scripts/autoload/profile.gd`
- Chance of an item from a chest: `Chests` node → `item_chance`
- Map layout (walls, breaches and exits, gates, lava cracks and bridges, forges, landmarks, the start): tables at the top of `art/blender/ash_fortress.py`, then rebuild with `--export`; lava damage and fire lights: constants at the top of `scripts/world/game_map.gd`; how often enemies look up their way and when they walk straight: `ROUTE_*` constants in `scripts/enemies/enemy.gd`
- Interface colors, fonts and plate styles: `scripts/ui/ui_theme.gd`; icons: `ui/icons/` (named in `SkillLibrary`, `Stats`, `BoonLibrary` and `Item.SLOT_ICONS`)
- Sound mix (volume, pitch variation, how many at once, minimum gap) and music tracks: `scripts/autoload/audio.gd` → `SOUNDS` and `MUSIC`
- Which pack file becomes which sound: `tools/import_sfx.py`; synthesized sounds: `tools/synth_sfx.py`
- Effects: the particle kinds (look, motion, how many at once) in `scripts/fx/power_fx.gd` → `KINDS`; each power's look in `scripts/fx/powers/`, the sword swing's, the bosses' and the elites' in `scripts/fx/combat/`, the small bursts (sparks, bones, dust, ...) in `Fx.burst()`
- Damage numbers (lifetime, size, merging): `scripts/fx/damage_numbers.gd`
- Enemy death sound and particles: Feedback group in `resources/enemies/*.tres`
- Hit-stop: `Game.hit_stop()` calls in `boss.gd`, `elite.gd`, `earthquake_leap.gd`, `heavens_wrath.gd` and `skyfall.gd`
- Hero model and scale, swing animations, how long and how far it turns to the enemy it hits: constants at the top of `scripts/player/player.gd`; which library clip plays each of the hero's moves and how the sword sits in the hand: `art/blender/hero.py` (then rebuild with `--export`)
- Casting animation per power: `cast` in `scripts/skills/skill_library.gd`; blending, layers and run-cycle speed: `scripts/player/character_animator.gd`

**Automated tests** (from the project folder, using the binary inside the Godot app; `--no-save` protects the real save):
- `Godot --headless --path . --fixed-fps 60 res://tests/smoke_test.tscn -- --no-save --scenario=<name>`
- Scenarios: `systems` (4 min of gameplay, plus checks for sounds, music, damage numbers and particles), `death` (death, equipment loss, return to Camp), `early_exit` (early escape, XP goes to character level), `final_exit` (final escape), `timeout` (gate closing, XP loss), `boss_view` (one boss fight in its ring, `--boss=0..2`), `boss_arena` (the ring forming and closing, guards that can't be hurt and strike when touched, the wall stopping a dash and a Skyfall leap, no spawns, the arrow volley, the ring crumbling into XP), `hub` (shop, equipment, Core Tree, skill tree rules, saving, old save migration), `powers --set=A..F` (six loadouts that together run all 22 options of the 11 powers in a live run), `map` (the Ash Fortress as built from its layout: start, exits, colliders and lava; lava burning the character and a skeleton but not on a bridge; spawns kept out of walls and lava; a skeleton behind the inner wall finding its way through a gate), `tour` (the camera visits the fortress's spots with no HUD, for screenshots), `dodge` (the dodge on Space: a short roll through a skeleton without pushing or hurting it, no damage taken during it, its cooldown), `fx` (one power's look, `--power=<skill id>`, at a group of skeletons: it hits and cleans up after itself; `--frames=` saves every frame for an animation), `dev` (dev mode: the dev save with unlimited gold, cores and skill points and the real save coming back untouched, every power on its own key and Shadow Dash on Space)
- A failing scenario exits with code 1; remove `--headless` and add `--screenshots=/absolute/folder` to take screenshots (add `--real-health` for a normal health bar).

**Known limitations:**
- Balance hasn't been playtested by hand yet; in particular boss health, how hard it is to stand still for 3 s without taking damage inside the horde at minute 15, the item/core economy, how the powers compare to each other, and the level curve need tuning through play.
- Ultimate powers unlock after 8 points (around level 5); a new character has no ultimate.
- Items can't be compared (no tooltip showing the difference from the equipped item); the stash is unlimited.
- Enemies walk in straight lines (no navigation); they slide around pillars.
- Dev mode runs count for the dev save only (XP, gold, losing gear); the real save isn't touched.
- Sounds and music were picked from file names, descriptions and loudness measurements, not by ear; the mix needs a listening pass.
