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
| Combat | Melee: Sword Swing toward the mouse (quarter circle, left click held) + 4 active powers (1 / 2 / 3 / 4) + a roll (Space) + Shadow Dash (Shift, once learned) |
| Powers | 11 powers in a Diablo-style skill tree; 4 go into the loadout (at most 1 ultimate); Shadow Dash takes no slot and has its own key (Shift) |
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
| Entry gear | Worn weapon, helmet, chest armor, boots, charm (swaps in the run count) | Kept (damaged armor stays damaged) | Kept | **Lost** |
| Core (mini-boss) | 1 core / boss | **Banked** | **Banked** | Lost |
| Core (final boss) | 3 cores | — | **Banked** | **Kept** (if the boss was killed) |

> Note: If the player dies after the final boss is killed, they keep the final boss's cores and lose everything else.
> If the game is closed mid-run, the run counts as failed on the next launch (equipped gear is lost). "Withdraw from Run" on the pause screen has the same result.
> The free basic kit is entry gear too, but it costs nothing to take again, so a failed run only really costs the gear you paid for or found.

**Run loot:**
- **Gold:** The map starts with 8 chests; a new one is added every 45 s (up to 10). A chest opens when you step up to it: its lid swings up, gold light spills out and 15 + (minute × 4) gold hops out in five heaps, which come to you like souls do; an opened chest stays 15 s, then sinks away. Skeletons sometimes drop a heap of gold (Soldier 10%: 2–4, Rogue 12%: 2–5, Bone Giant 50%: 6–12, each +10% per minute of the run), the Hooded Stalker bursts into 40 + 6 per minute, and so do the breakables (below). Bosses drop 100 / 200 / 300 gold.
- **Souls:** every dead enemy leaves its XP as a soul: a pale grey-violet wisp that rises out of the body and hovers there, flickering, bigger for more XP; within the pickup radius it streams to you. A level-up still comes from the XP total (see the open balance notes in Section 11).
- **Health globes:** blood-red orbs that heal 15% of max health; they stay on the ground while you are unhurt and come to you once you're hurt. Dropped by Soldiers and Rogues (3%), Bone Giants (20%), always by the Hooded Stalker, and by breakables.
- **Breakables:** 66 crates, barrels and clay urns stand in the fortress (by the forges, under the torches along the walls, in the keep, at the landmarks, outside the narrow inner gates and near the start). A sword swing or a damaging power smashes them; with no enemy in reach the hero swings at one by itself. Each may leave gold (urns 45%: 2–6, crates 55%: 4–9, barrels 65%: 6–12), a soul (25–30%) and a health globe (10–15%). They don't come back during a run.
- **Items:** 25% chance from a chest (mostly Magic), plus a piece of armor 35% of the time; 1 from the Hooded Stalker, 1 from a mini-boss (mostly Rare), 2 from the final boss (Rare or Legendary). They drop on the ground.
- Found items go into the bag (8) and can be worn during the run from the inventory (Tab); what's in the bag moves to the stash when you escape.

## 6. Meta Progression

**Camp:** The menu screen between runs, with Equipment, Skills, Shop and Core Tree tabs and a "Start Run" button. When a run ends, the results screen takes you back to Camp.

**Character level and skill points:** XP collected during a run is added to your character level only if you escape. Going from level n to n+1 takes 400 + 100 × (n − 1) XP; the max level is 40. Level 1 gives 4 points (3 for the starting powers, 1 to spend) and every level after that gives 1: 43 points at level 40, while the full tree costs 77. So not every power can be maxed; you have to choose.

**Skill tree (Diablo style):**
- 11 powers in 4 tiers: **Basic** (unlocked), **Defensive** (2 points in lower tiers), **Power** (5 points), **Ultimate** (8 points).
- Each power takes 1–5 ranks (+12% power per rank). After the first rank, the **Enhanced** upgrade (1 point) unlocks, and after that a choice of one of two **options** (1 point).
- The loadout has 4 slots (keys 1–4), with at most 1 ultimate power. Putting an already-slotted power into another slot swaps the two.
- Shadow Dash takes no slot: once learned, it has its own key (Shift).
- **Refunds:** Each point costs 10 + 3 × (level − 1) gold. Switching options costs no points, only this fee. "Reset all" refunds every point (fee × points spent). While a higher tier has points in it, you can't make a refund that would break a lower tier's gate.
- Starting setup: Fire Wave, Frost Nova and Whirlwind at rank 1 on keys 1–3, and one free point (enough for Shadow Dash or a fourth power). Old saves without skills get this setup; a slotted Shadow Dash leaves the loadout and stays learned.

**Equipment:**
- Five slots: weapon, helmet, chest armor, boots and charm. Equipped items go into the run and are lost if it fails.
- Rarity: Common (gray), Magic (blue), Rare (yellow), Legendary (orange). Each item has a base stat determined by its slot (weapon → damage, armor → health or damage reduction, charm → speed / cooldown / pickup / gold). Rarity raises the values and adds 1–3 random extra affixes.
- Bases (since 2026-11-28): every item is one of four kinds for its slot, each with its own model and icon: weapons Sword, Axe, Dagger, Staff; helmets Hood, Helm, Coif, Sallet; chest armor Robe, Hauberk, Cloak, Jerkin; boots Boots, Greaves, Treads, Sabatons; charms Charm, Ring, Amulet, Talisman. The base names the item ("Swift Hauberk") and is kept in the save (older saves get it from the title). Weapons handle a little differently, as multiples of the Sword Swing (`Item.WEAPON_HANDLING`), shown on the item's card:

| Weapon | Attack speed | Damage | Reach | Arc | |
|---|---|---|---|---|---|
| Sword | ×1 | ×1 | ×1 | ×1 | balanced |
| Axe | ×0.8 | ×1.3 | ×1 | ×0.85 | slow, heavy blows |
| Dagger | ×1.35 | ×0.75 | ×0.8 | ×0.85 | quick, light, short reach |
| Staff | ×0.85 | ×1 | ×1.25 | ×1.25 | long, wide sweeps, a little slow |

- What's worn shows on the hero (in a run, in the inventory and in the camp), like in Diablo: the weapon in its hand (a sword with none worn), and each kind of helmet, chest armor and boots its own pieces (`Player.WORN_LOOKS`; built by `art/blender/hero_gear.py`): no helmet = swept-back hair and a beard, Hood = the ranger's hood (with the beard), Coif = a mail coif, Helm = a nasal helm over the coif, Sallet = a sallet with a visor and a bevor; no chest armor = a plain linen shirt, Jerkin = the ranger's leather jerkin, belts and pauldron, Robe = a long dark red robe with wide sleeves and a belt, Hauberk = a mail shirt to the thighs in two flaps, Cloak = a grey cloak over the jerkin; no boots = foot wraps, Boots = the ranger's boots, Greaves = steel plates and knee cops over them, Treads = darker wraps, Sabatons = banded steel boots. The free kit is the hooded ranger the hero was drawn as (Leather Hood, Patched Jerkin, Worn Boots); older saves' free robe becomes the jerkin. Broken armor still shows. Items on the ground lie as their models, turned so the camera sees what they are (a weapon flat, a helmet tipped back, boots side on, armor and charms on their backs), 1.5 times their size but between 0.6 and 1.6 m long, so a ring can be seen and a staff isn't huge.
- Stats: damage, max health, move speed, cooldown (capped at −50%), attack speed, power area, pickup radius, health regen, damage reduction (capped at 60%), gold find, item find.
- A new profile starts with the free basic kit equipped and 50 gold.

**Shop:**
- **Free basic kit:** one basic item per slot (Rusty Sword, Leather Hood, Patched Jerkin, Worn Boots, Bone Charm; the hooded ranger the hero is drawn as), free in the Shop or straight from an empty slot in the Equipment tab. Kit items can't be sold and you can hold one per slot, so a player who loses everything is never left empty-handed and there is nothing to farm. (Until v0.5 basic items cost 60 gold, more than the 50 starting gold.)
- "Today's wares": 3 random items, refreshed after every run. Prices: Magic 180, Rare 420, Legendary 900.
- Items in the stash sell for a quarter of their price.

**Core Tree:** Three branches grow from the central "Essence": **Might** (damage, attack speed, power area → Doom Master: cooldown −10%), **Resilience** (health, damage reduction, health regen → Undying: damage reduction 8%), **Fortune** (gold, speed, pickup radius, cooldown → Lucky Star: item find +30%). Each branch has 6 nodes costing 1-2-2-3-3-4; the full tree costs 45 cores. A node can be unlocked once any node it connects to is unlocked.

**Saving:** `user://profile.json` (on macOS: `~/Library/Application Support/Godot/app_userdata/vampiresrvvr/`). The game saves automatically after every change. Settings (volumes, damage numbers, screen shake) are kept in `user://settings.cfg`.

**Later:** Unlocking new characters with cores; character-specific power pools.

## 7. Combat

- **Movement:** WASD; the character always faces the mouse. Running ahead or to a side, the run plays forward with its hips turned the way it goes and the spine turned back by as much, so the chest stays on the mouse (`LegTurn`, a skeleton modifier); running away from the mouse (more than 105° off, back under 75°), the run plays backward: a backpedal. The hips swing straight during a roll, a leap or the Whirlwind spin.
- **Armor (since 2026-11-26, the user's design):** a thin blue bar over health: what's left of the helmet, chest armor and boots worn. Every hit (after a Bone Shield) is shared out evenly among the pieces still whole, so a weak piece breaks first; only when all of it is broken does health go down; lava wears it too. Each piece has its own stats and durability (Common: helmet 25, chest 40, boots 20; ×1.25 Magic, ×1.5 Rare, ×2 Legendary, give or take 15%). Damage stays after an escape and is repaired in the camp's Gear tab for gold (0.4 gold a point on Common, up to 1.4 on Legendary). Chests hold a piece of armor 35% of the time.
- **Inventory (Tab, pauses the game):** the five worn slots laid out like a body (helmet, weapon, chest armor, charm, boots; armor with its durability), the bag of found items (12, in two rows of 6), the gold, potions and cores carried. Clicking a bag item wears it (what was worn goes into the bag), clicking a worn one puts it in the bag. Items drop on the ground under a beam in their rarity's color (Magic and better) and come to the hero if it can take them: worn at once in an empty slot or in place of broken armor, else into the bag while it has room. A level-up no longer stops the fight: "Boon ready · Tab" pulses under the level, and the boon is picked from the inventory (the same three cards), whenever the player likes.
- **Healing potions (H):** the hero carries up to 3 and starts each run with 3. Drinking takes 0.9 s: the swing pauses, the hero slows to 75% and can still be hit, and 30% of max health comes back 0.6 s in. Found as red flasks: skeletons drop one now and then (Soldiers and Rogues 1.5%, Bone Giants 5%), crates 8%, barrels 10%, urns 6%, the Hooded Stalker always, and every boss leaves 3. A flask on the ground waits until the hero has room for it.
- **Roll (Space):** a tumble of 4 m in 0.35 s the way the hero moves, or backward (away from the mouse) when it stands still; it starts fast and slows to a stop. Up to 120° off the mouse the hero turns into the roll and tumbles forward, like an action hero; further back it keeps facing the mouse and tumbles backward (the roll played in reverse, `Roll_Back`). It slips through enemies without pushing or hurting them, nothing hurts the hero while it rolls, no swing until it's back up (0.12 s later), and it has a 1.2 s cooldown; a press up to 0.2 s before it's ready still counts. Every hero has it.
- **Sword Swing (left click, melee):** Sweeps a quarter circle (90°) toward the mouse, out to 3 m; everyone in the arc is hit and pushed back slightly, and crates, barrels and urns in it break. 14 damage every 0.55 s while the button is held; a click the interface takes doesn't swing, and nothing swings while the hero rolls, dashes or spins. There are no projectiles.
- **Active powers:** 4 of the 11 powers in the skill tree are slotted.
- **The horde (Diablo-like, since 2026-11-26):** fewer, tougher skeletons, so every power counts. At most 100 alive at once (siege waves and summons may add 20 more); they come at 0.3 a second, plus 0.22 for every minute of the run; a siege wave brings 6 + 2 per minute. Health: Soldier 54, Rogue 33, Bone Giant 330, all +10% per minute. XP per kill stayed the same, so a run reaches fewer levels and each boon counts more.
- **Enemy attacks:** an enemy in reach starts a swing and holds still; the hit lands after a short windup (0.3 s for the Skeleton Rogue, 0.35 s for the Soldier, 0.5 s for the Bone Giant) and only if you are still in reach, so stepping away avoids it.

| Tier | Power | Cooldown | Enhanced | Option A | Option B |
|---|---|---|---|---|---|
| Basic | Fire Wave — cone of fire, knockback | 3.2 s | Range +25% | Embers: 3 s burn | Firestorm: half circle, cooldown +1 s |
| Basic | Whirlwind — spins for 2.5 s, hitting repeatedly | 7 s | +1 s | Relentless Spin: no slowdown | Blood Storm: health per hit |
| Basic | Soul Chain — pulls enemies to you | 8 s | Range +30% | Shackles: 1.5 s freeze | Soul Harvest: health per enemy pulled |
| Defensive | Frost Nova — freezes everything around you | 8 s | Freeze +1 s | Shatter: +25% damage to frozen enemies | Frost Burst: area +40% |
| Defensive | Shadow Dash — invulnerable dash toward the mouse on Shift (no slot), hitting enemies in its path | 5 s | Cooldown −1 s | Shadow Trail: +30% damage for 2 s afterward | Shadow Burst: area damage at the end |
| Defensive | Bone Shield — 6 s damage-absorbing shield | 11 s | Thorns damage to attackers | Bone Burst: explodes when it ends | Hardened Bone: +4 s, +15% speed |
| Power | Earthquake Leap — leap to the aim point, stun on landing | 7 s | Stun +0.6 s | Aftershock: landing spot deals damage for 3 s | Winged Leap: cooldown −3 s |
| Power | War Cry — +25% damage and attack speed for 6 s | 14 s | +2 s | Terror: double knockback, freeze | Battle Fury: cooldown recharges 25% faster |
| Ultimate | Heaven's Wrath — huge blast at the aim point | 36 s | Area +20% | Triple Strike: 3 blasts | Apocalypse: cooldown −15 s |
| Ultimate | Sword Rain — swords fall from the sky for 4 s | 40 s | +2 s | Blade Storm: twice as dense | Razor Rain: each sword deals area damage |
| Ultimate | Skyfall — leaps up to 12 m onto the aim point and crashes down with a chop: 180 damage in 5.5 m, knockback, 0.8 s stun; no damage taken from the crouch to the landing | 32 s | Area +25% | Molten Crater: the crater burns for 4 s | Second Impact: a smaller second shockwave 0.6 s later |

- **Key bindings:** Powers are on keys 1-2-3-4, the roll on Space and Shadow Dash on Shift, pressed with the same hand as WASD; the mouse aims, and its left button swings the sword. Holding a power's key casts it automatically whenever it's ready. Boon cards can only be picked with the mouse, because keys 1-3 are powers. Keys can be rebound in Project Settings → Input Map.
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
- [x] Dark fantasy interface (replaced on 2026-11-28 by the interface kit, see below): iron plates with gold trim drawn in code (`IronFrame`), Cinzel for titles and Alegreya Sans for text, game-icons.net icons for every power, item, stat and menu. The camp opens on a Prepare screen (the hero on a stone disc, the gear and powers you take in, total bonuses, what you'd lose) with the other tabs in a side menu with badges; gear is shown as an icon grid and compared with what you wear; good items and withdrawing ask before they happen; Core Tree nodes show their stat's icon (names in tooltips and the side panel); the pause screen is a menu with Resume; level-up cards show an icon, rank pips and the total before and after
- [x] Power effects glow: the ground shapes add light (an energy shader with a bright rim and drifting texture) instead of flat paint (replaced on 2026-11-18, below)
- [x] Adventurer bosses, enlarged: the Rogue (minute 5, with a new telegraphed arrow volley), the Barbarian (minute 10), the Mage as the necromancer Bone King (minute 15), each with its own animations for walking, swings, specials, rising and dying
- [x] A "corrupted" look for the bosses: tinted darker with a faint glow and a light in their color, glowing eyes, rising wisps; the Bone King wears a crown instead of the wizard hat
- [x] Boss ring: the horde gathers into a ring around the player, the boss rises from the ground in smoke, a duel with no spawns inside an unseen wall, the ring crumbles into XP when the boss dies (Section 7)
- [x] Skyfall, the 11th power (Ultimate): a leap onto the aim point that ends in a chop and a shockwave
- [x] Dev mode, a temporary test tool: a Settings check box that switches the camp and runs to a dev save (`user://profile_dev.json`, a fresh copy of the real save each time it's turned on, with unlimited gold, cores and skill points) and starts runs with every power at max rank and Enhanced on keys 1–9 and 0, and Shadow Dash on Shift; the hero still takes damage but its health stops at 1, so it can't die. Turning it off brings the real save back untouched; switched during a run, it waits until the run is over. To be removed once testing is done; every piece is marked "Dev mode (temporary)" in the code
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
- [x] Loot to pick up (2026-11-26, the user's choices after playing: "more to collect around, and what the dead drop should look like souls, grey to violet and moving; collecting stones looks bad"): the XP gems became souls (`shaders/fx/soul.gdshader`: a flickering grey-violet wisp with a pale core that rises out of the body, hovers and sends up threads of smoke, streaming to the hero in a trail); gold heaps of coins and health globes join them (`scripts/pickups/pickup_manager.gd`, the globe in `shaders/fx/health_globe.gdshader`; drop chances in the Drops group of `resources/enemies/*.tres`); 66 breakable crates, barrels and clay urns placed by `art/blender/ash_fortress.py` and smashed by swings and powers (`scripts/loot/breakable_manager.gd`); and a real chest whose lid swings open with gold heaped inside (`art/blender/props.py` builds the chest and three urns, `scripts/world/prop_look.gd` dresses them in the fortress's scanned wood and iron and in clay, `materials/props/`). New smoke scenario `loot`
- [x] Armor and healing potions (2026-11-26, the user's design after "we die too much"): a blue armor bar over health that takes hits first (Worn Leather 50 at the start, leather, mail and plate helms of random durability from chests, put on only if better), 3 potions on H that heal 30% after a 0.9 s drink (the hero's `Drink` clip, the library's Consume), found on skeletons, breakables and the Stalker and 3 from every boss. `art/blender/props.py` builds the flask and the helm; the HUD shows the armor bar and a potion slot
- [x] An inventory (2026-11-26, the user's design: "a light bag and slots; weapon, armor, charm, gold and the boon picks in it; it can look like Diablo's"): five slots (weapon, helmet, chest armor, boots, charm; older saves' armor becomes chest armor), armor durability summed into the armor bar and repaired in the camp, an 8-slot bag for what's found, items dropping on the ground with rarity beams (`art/blender/props.py` models a breastplate, boots, a sword and an amulet), and the boon picks moved into it so a level-up no longer pauses the fight (`scripts/ui/inventory_screen.gd`, Tab)
- [x] Lava redone (2026-11-26, the user: "I didn't like the flames and lava"): the channels and cracks carry UVs along their flow, so `shaders/lava.gdshader` makes the lava run along them: rafts of black crust crowd the banks with molten rock glowing through the cracks, and down the middle it runs open and streaked, fastest at the center, under a cooling skin, with hot spots welling up; the sea far below drifts mostly crusted over. Embers and smoke rise off the lava near the hero
- [x] The courtyard filled in (2026-11-26, the user: "the map is big but feels empty"; four sketches, all four chosen): `build_zones()` in `art/blender/ash_fortress.py` puts the camp of a fallen army around the start (tents standing and fallen in, wagons, stake walls, banners, campfires, stores, weapon racks), a graveyard to the west (three fenced blocks of chunky graves and crosses, open graves, crypts, dead trees, candles, bones), a quarter of ruined smithies to the east (houses with broken walls and flagstone floors, chimneys sending up smoke, anvils, scaffolds, ore carts on a rail line), and a battlefield's wreckage to the north (trenches between earth banks, stake rows, craters with glowing embers, a fallen giant's bones, spears, wrecked war machines, smoke columns), with bones and broken weapons all over the courtyard; big pieces are solid. Grey ash drifts down around the hero. The tour has a stop in each zone
- [x] Balance toward Diablo (2026-11-26, the user's choices): a third of the swarm, three times as tough (at most 100 alive instead of 300, spawns and siege waves cut to a third, every skeleton's health tripled); every power's damage ×1.5 and cooldown ×0.8 (rounded: Fire Wave 3.2 s, Whirlwind 7, Soul Chain 8, Frost Nova 8, Shadow Dash 5, Bone Shield 11, Earthquake Leap 7, War Cry 14, Heaven's Wrath 36, Sword Rain 40, Skyfall 32); the sword swing and XP per kill unchanged, so a run reaches fewer levels. Along with it: the Bone King summons 4 skeletons instead of 10 and the Hooded Stalker has 800 health instead of 450; the bosses' health is unchanged. In the 4-minute test run: 170 kills and level 7 (537 and level 13 before), at most 44 enemies at once
- [x] The first elite enemy, the Hooded Stalker (2026-11-26): a hooded assassin built by `art/blender/bosses.py` on the hero's rig (the ranger outfit turned charcoal, a long dagger in each hand, glowing eyes), dressed in-game like a boss (`CorruptedLook`) with a faint crimson light. It hunts the player from 2:30, one at a time, and steps through the shadows to strike where they're heading (see Elites in Section 7); killed, it drops gold, an item and XP. `scripts/enemies/elite.gd`, `elite_type.gd`, its look in `scripts/fx/combat/elite_fx.gd`, tuning in `resources/enemies/hooded_stalker.tres` and the `EnemySpawner` node's Elites group; new smoke scenario `elite`
- [x] New controls (2026-11-26, the user: "Space becomes a dodge: moving right and pressing Space rolls right like Kratos, left rolls left, and back as well; take the automatic swing off and put it on the left click; the character looks at the mouse, so make the walking fit that"; Shadow Dash on Shift, toward the mouse): the hero always faces the mouse; the Sword Swing fires toward it while the left button is held (`Player.ATTACK_ACTION`, heard in `_unhandled_input` so a click the interface takes doesn't swing); Space is the roll every hero has, the way the hero moves, turning into it ahead or to a side and tumbling backward (`Roll_Back`, the roll reversed by `art/blender/hero.py`) away from the mouse or when standing still, easing from fast to a stop; Shift is Shadow Dash once learned. Running sideways the hips turn the way the hero goes while the spine turns back (`LegTurn`); running away from the mouse the run plays backward. The upper-body twist toward a swing target is gone. The tests aim and swing for the hero themselves (`AUTOFIGHT`), and the `dodge` scenario became `controls`
- [x] Motion-captured walks for the horde and the bosses (2026-11-26, the user: "the walks feel too simple; more grounded, more realistic movement"; a new animation library chosen, nothing taken without a license): `art/blender/mocap.py` reads the 100STYLE dataset (Ian Mason, CC BY 4.0; 100 walking styles, 60 fps BVH), finds the straight stretches and the gait cycles in a file, picks the cleanest one (straight, looping well, as fast as asked), and retargets it onto the Universal Animation Library rig: each bone takes the world-space turn its mocap joint makes from the T-pose both share, the pelvis the hips' sway and bob scaled by leg length; the cycle is straightened, the drift ahead taken out (the game moves the body) and what's left of the mismatch between its ends spread over the loop. Skeleton soldiers jog (Neutral), Bone Giants stomp (Heavyset), the Grave Warden and the Bone King stride (Proud) with their crossbow and staff held as in their stance, the Blood Butcher stomps (Heavyset). The dataset's runs top out around 1.9 m/s, so the hero keeps the library's long-striding jog for its 6.5 m/s, and the soldiers' jog plays 1.76× faster at 3.2 m/s (2.5 m/s would look most natural: for the balance pass); the rogues and the Stalker keep the jog too
- [x] Fire from a real simulation (2026-11-26, the user: "I didn't like the flames"; their pick: a real fire simulation in Blender): `art/blender/fire_flipbook.py` (built by a subagent) simulates a small fire with Mantaflow (fuel pouring from a burner in pulses, swaying in turbulence: it catches, licks upward in tongues and burns out) and a burst (fuel flung outward that blooms into a ragged fireball), renders each from the front and the side in Cycles and packs them into atlases (`textures/fx/fire_flipbook.png`, 40 frames; `fire_burst.png`, 28 frames; heat in the red and green channels, BC5 in VRAM). `shaders/fx/fire.gdshader` plays them: each particle runs the flipbook over its life as one of four fires (either side, mirrored or not) and colors the heat on a black-body ramp; `PowerFx` sets the atlases as the shader's defaults. Fire Wave, Skyfall, the torches and fire pits use it; the camp's fire is ten long-lived flames (many at once blurred into a glowing ball)
- [ ] Roadmap agreed 2026-11-28 (the user: "review textures, animations, the character, the gear, menus in a realistic Diablo theme and the inventory; put them in order and start"), in this order:
  1. A Diablo-style interface kit: textured, ornate metal frames, panels, slots, buttons and item cards rendered in Blender; on the HUD a red health orb and a blue armor orb with the skill bar between them
  2. The inventory: the hero in 3D among its slots, a bigger bag, Diablo-style item tooltips with comparison, right click to wear, drag and drop; armor breaks no longer stacking their messages on one spot
  3. Gear: realistic item models with icons rendered from them, weapon types beyond the sword (the weapon in hand follows the item)
  4. Worn gear shown on the hero (helmet, chest armor, boots, weapon)
  5. Animations: enemies staggering and dying in more ways, the hero's attack combos
  6. The map: modelled tents, wagons, graves and buildings instead of primitive shapes, variety on the ground (decals, wear), lighting and readability
  7. Balance and the rest: XP pace, the soldiers' speed (2.5 m/s looks most natural), an in-game credits page, removing dev mode
- [x] Roadmap 1, the interface kit (2026-11-28; of three styles rendered as samples, blackened iron, gold and carved stone, the user picked blackened iron): `art/blender/ui_kit.py` models the pieces from swept profiles and corner pieces, lights them and renders them from above at twice their drawn size into `ui/kit/` with a manifest of their nine-patch margins; `KitFrame` (`scripts/ui/kit_frame.gd`) draws a piece as a nine-patch at half size over dark leather tiled under it, darkening toward the frame, with an inner glow and a thin line in a color for hover, selection and rarity, and studs on a red button's ends. `UiTheme.plate()`, `slot()`, `button_styles()` and the new `card_styles()` hand them out, so every screen took the new look at once (`IronFrame` is gone); bars get the slim iron frame over their fill. The HUD's health and armor bars became Diablo-style orbs (`Orb`, `shaders/ui/orb.gdshader`: liquid filled to the value's share that ripples and swirls, a bright surface line, the shield as pale light rising around the rim, a glass highlight) on either side of the powers on an iron plate. Fixed on the way: the camp ran past 1600 px (five power slots of 132 px, five free-kit cards of 330 px), and the boon cards opened under the inventory (layer 10 under 12), so a boon picked from the inventory couldn't be seen or clicked; they're on layer 13 now, and the test checks it
- [x] Roadmap 2, the inventory (2026-11-28; the user's picks: a 12-slot bag, 6 by 2, and dropping items on the ground to make room): laid out like Diablo's, the hero in 3D (`HeroDoll`: idle in a pool of warm light on black, cold rim light, drag to turn; it keeps moving while the game is paused) between the worn slots (helmet, chest armor and boots on its left with their durability, weapon and charm on its right), the bag beside it. Hovering an item opens a tooltip beside it in the kit's card frame lit in its rarity color: the item in full and, for one in the bag, how it compares with the one worn (`UiKit.comparison()`, shared with the camp's gear tab). A left click (on release, so it doesn't fight a drag) or a right click wears an item from the bag or puts a worn one in it; items drag onto a worn slot of their kind, onto the bag, or out of the window, which drops them on the ground by the hero (`RunDirector.drop()`): a dropped item isn't pulled back until the hero has been out of its reach once (`Pickup.held_off`). Also: floating texts close together in place and time stack upward instead of overlapping (`Fx.floating_text`), armor broken by one hit is told in one line ("Leather Cap and Worn Boots broke"), and the HUD's cooldown sweep no longer tries to draw slivers too thin to triangulate (an error windowed runs printed)
- [x] Roadmap 3, gear (2026-11-28; the user's pick: light differences between weapons): items have a base, four per slot (see Equipment), saved with them. `art/blender/items.py` builds the twenty in Blender from turned profiles, swept tubes, cut plates and simple solids: a longsword with a ridged blade and a gold wheel pommel, a bearded axe, a ridged dagger, a gnarled staff with a red stone in iron prongs, a wool hood, a nasal helm with a mail aventail, a mail coif, a sallet with an eye slit, a red robe, a belted hauberk, a laced leather jerkin, a grey cloak with a brooch, tall boots, steel greaves, light treads, banded sabatons, a bone fang on a cord, a gold ring with a red stone, an amulet and a rune talisman. Each is exported for the game (`models/items/`, its parts named only by what they're made of, dressed in the game's materials by `PropLook`: steel, iron, mail, gold, leather, wool, wood, bone, stone, glowing stones) and rendered as its icon (`ui/items/`) in richer materials, worn steel bright at the edges, ringed mail, grained leather, woven wool, lit warm from the upper left with a cold rim. Icons keep their own colors in every slot (the rarity shows in the frame); weapons are built the way the hand holds them, so the hero's sword (`Player.hold_weapon()`) takes the shape of the one worn, in the run, the inventory's doll and the camp. Items on the ground lie as their models, turned to the camera and sized to be seen; their beams no longer tip over with a weapon lying flat. Also: the HUD's cooldown sweep is drawn as a fan of triangles, since a polygon failed to triangulate when nearly full
- [x] Roadmap 4, worn gear on the hero (2026-11-29; the user: "things put on and taken off should change on the character like the weapon does, the Diablo way, whichever is simpler"; their pick for a bare head: swept-back hair and a beard; the free chest armor became the jerkin, which the hero already wore): `art/blender/hero_gear.py` builds every look onto the hero's rig and `hero.py` exports them with it; the game shows the worn pieces and hides the rest (`Player.dress()`, also on the inventory's doll, the camp's hero and the kit gallery). Some pieces are the Quaternius packs' own (the ranger's hood, jerkin and boots; the peasant's shirt and foot wraps in its two color sets; the base characters' hair and beard on the head bone, the grey hair texture tinted brown, which also fixed the hero's icy eyebrows), some are made from them (the coif is the hood pulled in onto the head; the robe and hauberk are the shirt swelled out, the robe's sleeves the ranger's widened toward the wrists; greaves are plates shaped on the boots' fronts and smoothed over their straps; sabatons are the boots in banded steel), and some are built around the body from rays cast at it and its convex outline (helmet shells, skirts, the cloak with its hood, cords and brooch). Built pieces get weights from where they sit: helmets on the head bone; skirts from the hips toward the thighs, each side its own thigh and the middle both evenly; the hauberk's two flaps each to one thigh; the cloak down the spine with a little thigh at its hem; belts and brooch from the garment under them. Under the robe only the legs below its hem show (`Robe_Legs`), so the thighs can't push through its skirt. Every built or reshaped piece is painted procedurally (wool with weave and folds, mail rings, steel worn bright at the edges and stained, banded lames, grained leather, gold) and baked into a texture of its own; steel and mail keep some shine (metallic 0.3). `hero.py -- --gear <folder>` renders every look standing and running, front and back. Also: the jerkin's inner collar strip at the nape is cut (the hood hid it; with bare hair it showed), the outfit textures that reached the color through a tint node are now scaled down to 1024 like the rest, and the boss lineup render shows the hero in the kit. Dev mode (temporary) starts silent and M turns the sound on and off (the user: "let's test without sounds, we'll change them anyway"); the smoke tests are never heard

## 10. Open Questions

- The game's name

## 11. Prototype Notes (v0.5)

**Running:** Godot 4.7 → Import → `project.godot` in this folder → F5. The game opens in Camp; press "Start Run" to begin a run. To reset the profile, just delete the save file (see Section 6).

**Controls:** WASD to move (the character always faces the mouse) · left click (held) to swing the sword toward the mouse · 1-2-3-4 for loadout powers (chosen in the Skills tab) · Space to roll · Shift for Shadow Dash once learned · H to drink a healing potion · Tab for the inventory and waiting boons · Esc to pause (settings are there too) · pick boons with the mouse · to exit through a gate, stand in the ring for 3 s without taking damage · with dev mode on (Settings), every power is on 1–9 and 0, and Shadow Dash on Space.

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
- Armor and potions: armor's durability by slot (`DURABILITY` in `scripts/meta/item_generator.gd`) and repair costs (`REPAIR_COSTS` in `scripts/meta/item.gd`); the potion count, heal and drink timing at the top of `scripts/player/player.gd`; how often a chest holds armor (`armor_chance` on the `Chests` node); potions bosses leave (`BOSS_POTIONS`) and the bag's size (`BAG_SIZE`) in `scripts/run/run_director.gd`
- Lava's look: `materials/fortress/lava.tres` (channels) and `lava_sea.tres` (crust size and speed, melt speed, how much is crusted over in the middle and at the banks, brightness); embers and smoke off it, chimney smoke, crater embers and falling ash: constants at the top of `scripts/world/game_map.gd`
- The zones' set dressing: `build_zones()` in `art/blender/ash_fortress.py` (then `--export`)
- Loot on the ground: what each enemy drops (gold chance and amount, health globe chance, potion chance) in the Drops group of `resources/enemies/*.tres`; soul size, hover height, how far globes heal and the pull toward the hero: constants at the top of `scripts/pickups/pickup_manager.gd`, the soul's look in `shaders/fx/soul.gdshader`; breakables (what they leave and how big they are to hit): `KINDS` in `scripts/loot/breakable_manager.gd`, where they stand: `breakable_clusters()` in `art/blender/ash_fortress.py`; chests: the `Chests` node and the constants at the top of `scripts/loot/chest_manager.gd`
- Hit-stop: `Game.hit_stop()` calls in `boss.gd`, `elite.gd`, `earthquake_leap.gd`, `heavens_wrath.gd` and `skyfall.gd`
- Hero model and scale, swing animations, how long and how far it turns to the enemy it hits: constants at the top of `scripts/player/player.gd`; which library clip plays each of the hero's moves and how the sword sits in the hand: `art/blender/hero.py` (then rebuild with `--export`)
- Casting animation per power: `cast` in `scripts/skills/skill_library.gd`; blending, layers and run-cycle speed: `scripts/player/character_animator.gd`

**Automated tests** (from the project folder, using the binary inside the Godot app; `--no-save` protects the real save):
- `Godot --headless --path . --fixed-fps 60 res://tests/smoke_test.tscn -- --no-save --scenario=<name>`
- Scenarios: `systems` (4 min of gameplay, plus checks for sounds, music, damage numbers and particles), `death` (death, equipment loss, return to Camp), `early_exit` (early escape, XP goes to character level), `final_exit` (final escape), `timeout` (gate closing, XP loss), `boss_view` (one boss fight in its ring, `--boss=0..2`), `boss_arena` (the ring forming and closing, guards that can't be hurt and strike when touched, the wall stopping a dash and a Skyfall leap, no spawns, the arrow volley, the ring crumbling into XP), `hub` (shop, equipment, Core Tree, skill tree rules, saving, old save migration), `powers --set=A..F` (six loadouts that together run all 22 options of the 11 powers in a live run), `map` (the Ash Fortress as built from its layout: start, exits, colliders and lava; lava burning the character and a skeleton but not on a bridge; spawns kept out of walls and lava; a skeleton behind the inner wall finding its way through a gate), `tour` (the camera visits the fortress's spots with no HUD, for screenshots), `controls` (the keys and the mouse: facing the mouse while walking sideways or backpedaling, the side roll through a skeleton, no damage mid-roll, its cooldown, the back roll, the held left click swinging at what's in front), `elite` (the Hooded Stalker: on time, unhurt while hidden, its strike hits or misses, a hold breaks it, its loot, its withdrawal), `loot` (souls, gold heaps, health globes, smashing an urn and a crate, a chest opening), `fx` (one power's look, `--power=<skill id>`, at a group of skeletons: it hits and cleans up after itself; `--frames=` saves every frame for an animation), `dev` (dev mode: the dev save with unlimited gold, cores and skill points and the real save coming back untouched, every power on its own key and Shadow Dash on Shift)
- A failing scenario exits with code 1; remove `--headless` and add `--screenshots=/absolute/folder` to take screenshots (add `--real-health` for a normal health bar).

**Known limitations:**
- Level-ups came too fast and kept stopping the fight (the user, 2026-11-26): boons now wait in the inventory instead of pausing the game; how fast the XP bar fills is still for the long balance pass, together with the rest below.
- Balance hasn't been playtested by hand yet; in particular boss health, how hard it is to stand still for 3 s without taking damage inside the horde at minute 15, the item/core economy, how the powers compare to each other, and the level curve need tuning through play.
- Ultimate powers unlock after 8 points (around level 5); a new character has no ultimate.
- Items can't be compared (no tooltip showing the difference from the equipped item); the stash is unlimited.
- Enemies walk in straight lines (no navigation); they slide around pillars.
- Dev mode runs count for the dev save only (XP, gold, losing gear); the real save isn't touched.
- Sounds and music were picked from file names, descriptions and loudness measurements, not by ear; the mix needs a listening pass.
