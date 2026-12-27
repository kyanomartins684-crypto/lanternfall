# Lanternfall design document

Version 1.1 (updated for the December 27 brief: original interface layout, satchel inventory, carved-wood main menu, building and village showcase, 15-step plan, starter file structure).

Lanternfall is an original 3D voxel sandbox survival game. This document is the single source of truth for both versions. The data files in `LanternfallShared/data/` hold the exact numbers for every block, item, recipe, mob and biome. This document holds the rules and the system numbers that the data files cannot hold.

## 1. Two versions, one data set

| Version | Folder | Platform | Role |
| --- | --- | --- | --- |
| Godot 4 (GDScript + GL Compatibility / Mobile renderer) | `LanternfallGodot/` | Android (Pixel 7 is the test phone) | Lead version. Every phase is built here first. |
| Swift + Metal | `Lanternfall.xcodeproj`, `Sources/Lanternfall/`, `Packages/LanternCore/` | iPhone, iPad, Mac | Matches the Godot version phase by phase. |

Rules:

- Both versions read the same five JSON files at runtime: `blocks.json`, `items.json`, `recipes.json`, `mobs.json`, `biomes.json`. No version keeps its own copy of these numbers.
- One official name per thing, same in both versions. Keys are permanent ids.
- Original content only. No names, art, sounds or music from any other game.
- Keep the existing Lanternfall project, art, sounds and the old Android folder. Do not delete them. Do not touch other apps or icons.
- Godot is the reference for behaviour. When the two versions differ, Godot is right until a fix lands in both.

## 2. Shared data

Folder: `LanternfallShared/data/`. Schema notes are in `LanternfallShared/README.md`. Rebuild with `/usr/bin/python3 tools/build_shared_data.py`.

| File | Count | Key fields |
| --- | --- | --- |
| `blocks.json` | 198 | `key`, `name`, `category`, `use`, `colors` (main, shadow, deep_shadow, light, highlight), `texture`, `hardness`, `tool`, `stack`, `solid`, `liquid`, `gravity`, `transparent`, `light`, `drops`, `obtain`, `feedback`, `crafted`, `prompt_name` |
| `items.json` | 167 | `key`, `name`, `category`, `tier`, `use`, `colors`, `texture`, `stack`, `obtain`, `held`, `crafted`, `prompt_name` |
| `recipes.json` | 260 | `id`, `output`, `count`, `station`, `kind`, `inputs[]`, optional `note` |
| `mobs.json` | 21 | `key`, `name`, `category`, `biomes`, `spawn_time`, `spawn_light`, `model` (description, pixels_per_block 16, height_px, parts), `colours`, `health`, `speed`, `damage`, `sight_range`, `states`, `drops`, `animation`, `special`, plus flags (tameable, mountable, boss, ranged, flies, aquatic, segments, ...) |
| `biomes.json` | 8 + 2 realms | `key`, `name`, `prompt_biome`, `height`, `temperature`, `moisture`, `season_shift`, `surface`, `trees`, `plants`, `features`, `structures`, `spawns` (passive, hostile, water, boss), `music`, `fog`; `realms[]` for Lumen Deeps and Aether Sky |

Coverage checks done by the build script:

- 198 blocks, 167 items, 260 recipes, 21 mobs, 8 biomes (+2 realms).
- Every recipe input and output is a real block or item key.
- Every item is either crafted (127) or has a real natural source (40). No item is unobtainable.
- Every block is either crafted (129) or generates in the world / is a drop (69).
- Every mob drop is a real item key. Every biome spawn is a real mob key. Every mob biome is a real biome or realm key.

Recipe stations: hand, workbench, kiln (smelt/cook), anvil, loom, stew cauldron, flask stand, rune altar.

## 3. Lanternfall names

The brief was written with working names. Lanternfall keeps its own names where they fit. The `prompt_name` field in the data keeps the link.

### 3.1 Biomes and realms

| Brief biome | Lanternfall biome | Key |
| --- | --- | --- |
| meadow | Amber Meadows | `amber_meadows` |
| forest | Umbrella Woods | `umbrella_woods` |
| desert | Glass Dunes | `glass_dunes` |
| snow | Frostspine | `frostspine` |
| swamp | Mistfen | `mistfen` |
| jungle | Goldturf Wilds | `goldturf_wilds` |
| ocean | Tidewake Sea | `tidewake_sea` |
| volcanic | Cinder Reach | `cinder_reach` |

Realms (portal dimensions, listed under `realms` in `biomes.json`): Crystal Underworld becomes **Lumen Deeps** (`lumen_deeps`), Sky Land becomes **Aether Sky** (`aether_sky`).

### 3.2 Rename families

- Terrain: Meadow Turf -> Mossturf, Greystone -> Slate, Rubble -> Pebblebed, Mossy Rubble -> Mossy Pebblebed, Bedstone -> Understone, Dune Sand -> Pale Sand, Red Sand -> Rust Sand, Gravel Bed -> Gravelbed, River Clay -> Clay, Bog Mud -> Fen Mud, Fresh Snow -> Snowpack, Pack Ice -> Rime Ice, Obsidite -> Voidglass, Ashrock -> Basalt, Ember Crust -> Cinder Rock, Cactus -> Emberthorn, Reeds -> Reedstalk, Sunpetal -> Sunbloom, Rosebell -> Emberbell, Skyflower -> Skybell, Browncap -> Russcap, Lily Pad -> Fenlily, Vine Curtain -> Hanging Vines, Cobweb -> Silkweb, Crystal Soil -> Lumen Soil, Prism Cluster -> Lumen Crystal, Cloud Block -> Cloudstone, Skyturf -> Aether Turf.
- Woods (8): Oakwild -> Umbrellawood, Birchlight -> Chalkbirch, Frostpine -> Frostpine, Junglewood -> Goldgrove, Mirewood -> Fenwillow, Dunepalm -> Glasspalm, Cindertree -> Cinderbark, Cloudwillow -> Skywillow. Parts keep their names: Log, Planks, Leaves, Sapling, Stairs, Slab, Door, Fence.
- Stone families (6): Greystone -> Slate (Cut Slate, Slate Bricks, Slate Stairs, Slate Slab, Slate Wall); Deeprock -> Deeprock family; Sandstone -> Pale Sandstone family; Marble -> Chalkstone family (Cut Chalkstone, Chalkstone Bricks, ...); Basalt -> Basalt family; Crystalrock -> Lumenrock family (Cut Lumenrock, Lumenrock Bricks, ...).
- Ores and gems: Sapphire -> Azurite (Azurite Ore, Azurite Block), Ruby -> Garnet (Garnet Ore, Garnet Block), Emberite -> Cinderite (Cinderite Ore), Aetherite Ore -> Lumen Ore; Aether Crystal -> Lumen Shard; Prism Shard -> Lumen Prism.
- 12 colours (cloth, glass, dye, dye ingredient):

| Brief colour | Lanternfall colour | Main colour |
| --- | --- | --- |
| White | White | #F2F2F2 |
| Black | Slate | #222222 |
| Red | Rose | #D9364C |
| Orange | Amber | #F28C28 |
| Yellow | Gold | #FFD23F |
| Lime | Moss | #8BD33F |
| Green | Fern | #2E7D4F |
| Cyan | Teal | #27C4C4 |
| Blue | Tide | #3563D9 |
| Purple | Violet | #8A4FCF |
| Pink | Blossom | #F48FB1 |
| Brown | Sand | #7A4E2D |

  The five shades for each cloth, glass and dye are in the JSON.
- Stations and mechanisms: Storage Chest -> Storage Crate, Cauldron Pot -> Stew Cauldron, Brewing Stand -> Flask Stand, Rune Table -> Rune Altar, Bookshelf -> Bookcase, Clear Glass -> Glass, Spark Wire -> Copper Wire, Piston Arm -> Piston, Spark Lamp -> Lumen Lamp, Sky Portal Core -> Aether Portal Core, Deep Portal Core -> Lumen Portal Core.
- Tool tiers (6): Wooden, Slate (brief: Stone), Copper, Iron, Azurite (brief: Sapphire), Lumen (brief: Aether). Tools: Pickaxe, Axe, Shovel, Hoe, Sword, Spear. Recipe shape: 3 material + 2 Sticks (pickaxe, axe), 1 + 2 (shovel, spear), 2 + 2 (hoe), 2 + 1 (sword).
- Armor tiers (6): Hide, Copper, Iron, Silver, Azurite, Lumen. Pieces: Hood (Helm), Coat (Chestguard), Leggings, Boots. Costs: 5, 8, 7, 4 of the tier material.
- Items: Wheat -> Moonwheat, Carrot -> Sunroot, Redbeet -> Emberbeet, Sweetberry -> Amberberry, Melon Slice -> Dewmelon Slice, River Fish -> Glimmerfish, Cooked Fish -> Cooked Glimmerfish, Mushroom Stew -> Glowcap Stew, Clay Lump -> Clay Ball, Boss Sigil of Roots/Frost/Stars -> Root Sigil / Frost Sigil / Star Sigil, Star Blade -> Starfall Blade.
- Mobs: Mossback Ox -> Mosshog, Pipfowl -> Sunfowl, Dashbuck -> Amberhart, Fennick -> Fenfox, Snowpaw -> Rimecat, Marsh Hopper -> Boghopper, Ripplefin -> Glimmerfin, Lantern Eel -> Lumen Eel, Villager Folk -> Tinkerfolk, Gloomling -> Hollowling, Rattlebones -> Rattlebone, Silkfang -> Webfang, Cinder Imp -> Cinderling, Shardling -> Lumenling, Galewing -> Aetherwing, Thornwarden -> Rootwarden, Rime Colossus -> Rimewarden, Astral Serpent -> Aether Serpent. Puffram keeps its name.
- Two Lanternfall native mobs are kept and added to the brief's 19 to make 21: **Lanternfly** and **Gloom Moth**.

## 4. World and features

- Endless seeded world in chunks (16 x 16 x 256). Same seed gives the same world in both versions.
- Biomes: Amber Meadows, Umbrella Woods, Glass Dunes, Frostspine, Mistfen, Goldturf Wilds, Tidewake Sea, Cinder Reach.
- Caves, ravines, rivers, ores that get rarer with depth, ruins, villages, dungeons, shipwrecks.
- Two realms reached by portals: Lumen Deeps (Lumen Portal Core, needs the Root Sigil) and Aether Sky (Aether Portal Core, needs the Frost Sigil). The Star Sigil makes the Starfall Blade.
- Day and night, weather (clear, rain, storm, snowfall), seasons, flowing water and lava.
- Modes: survival, creative, peaceful.
- Health, hunger, stamina; quick belt (7 slots) and satchel inventory.
- Crafting, smelting, cooking, brewing, enchanting (Rune Altar), recipe book, farming, fishing, taming, breeding, trading.
- Mounts, boats, rail carts, wiring machines (Copper Wire, Lever, Push Button, Pressure Plate, Piston, Lumen Lamp, Timer Box, Blast Keg), quests, achievements.
- Input: touch, keyboard, mouse and controller. Settings, save slots, autosave, local multiplayer (split screen on TV/Mac/iPad and two-player same-network world join on Android where possible).
- Target: 60 fps on Pixel 7, a recent iPhone/iPad and Apple Silicon Mac. Reduce view distance automatically if frame time is above 16.6 ms for 2 s.

## 5. Recipes

- Every craftable entry has a recipe in `recipes.json`. Tools use Sticks plus the tier material. Armor uses the tier material.
- Stations: hand (2x2, always available), workbench (3x3), kiln (smelting ore, sand, clay, pebblebed and cooking most food), stew cauldron (stews), flask stand (potions), loom (cloth), anvil (repair and combine gear, no recipe outputs except future use), rune altar (Starfall Blade and future enchanting).
- Smelting in the kiln: Raw Copper/Iron/Silver/Gold -> Ingot; Pale Sand -> Glass; Clay Ball -> Brick; Pebblebed -> Slate.
- Cooking in the kiln: Raw Meat -> Roast Meat, Raw Fowl -> Roast Fowl, Glimmerfish -> Cooked Glimmerfish, Potato -> Baked Potato, Moonwheat x3 -> Bread, Pumpkin + Sugar + Egg + Moonwheat -> Pumpkin Pie, Moonwheat x2 + Sugar + Egg -> Cookie, Milk Flask x2 -> Cheese.
- Stews: Glowcap Stew (2 Glowcap + 1 Russcap + Empty Flask), Garden Stew (Sunroot + Potato + Moonwheat + Empty Flask).
- Brewing: Empty Flask + one unique ingredient. The flask must be filled with Water first (use the Flask Stand on a Water source or with a Water Pail; filling is free and does not use up the pail). Ingredients: Healing = Amberberry, Swiftness = Sugar, Leaping = Slime Gel, Strength = Honey, Night Sight = Glow Eel, Water Breath = Glimmerfish, Fireward = Snowball, Stoneskin = Pebblebed, Feather = Feather, Poison = Venom Sac, Stamina Tonic = Emberbeet.
- Dyes: 6 primary dyes from plants and minerals (White from Bone Meal, Slate from Coal, Rose from Emberbell, Gold from Sunbloom, Fern from Hanging Vines, Tide from Skybell) and 6 mixed dyes (Amber = Rose + Gold, Moss = Gold + Fern, Teal = Tide + Fern, Violet = Rose + Tide, Blossom = Rose + White, Sand = Amber + Slate).
- Cloth: 4 coloured cloth = 1 dye + 4 Fleece at the Loom. Glass: 4 coloured glass = 1 dye + 4 Glass at the Workbench. Glass is smelted from Pale Sand.
- Wood: 1 log -> 4 planks; 6 planks -> 4 stairs / 3 doors / 3 fences (+2 sticks) ; 3 planks -> 6 slabs. Applies to all 8 wood species (any planks count where "any planks" is noted).
- Stone families: 4 base stone -> 4 cut; 4 cut -> 4 bricks; 6 cut -> 4 stairs / 6 walls; 3 cut -> 6 slabs. Slate, Deeprock and Basalt come from their natural blocks. Pale Sandstone is cut from 4 Pale Sand. Chalkstone is cut from 4 Brick + 1 Bone Meal. Lumenrock is cut from 4 Deeprock + 1 Lumen Prism.
- Storage blocks: 9 ingots/gems <-> 1 block.
- Tools, armor, equipment, mechanisms and stations: see `recipes.json`. Key gates: Workbench = 4 planks + 2 sticks; Lumen Portal Core needs Root Sigil; Aether Portal Core needs Frost Sigil; Starfall Blade needs Star Sigil at the Rune Altar.
- Raw materials that are not crafted: ores (mining), Clay Ball (Clay), Flint (Gravelbed 1 in 10), Thread (Silkweb, Webfang, Gloom Moth), Hide (Mosshog, Amberhart), Fleece (Puffram), Feather (Sunfowl), Bone (Rattlebone, chests), Slime Gel (Boghopper), Venom Sac (Webfang), Ember Core (Cinderling), Lumen Prism (Lumen Crystal, Lumenling, Lanternfly), Sky Plume (Aetherwing), sigils (bosses), seeds and crops (Meadow Seeds on Tilled Loam), forage (Amberberry, Apple, Honey, Dewmelon Slice), Egg, Milk Flask (Empty Pail on a Mosshog), Raw Meat, Raw Fowl, Glimmerfish, Glow Eel, Water Pail, Lava Pail.
- Farming: Meadow Seeds on Tilled Loam grow one of Moonwheat, Sunroot, Potato, Emberbeet or Pumpkin when reached by water within 4 blocks. Rain waters crops. Moonwheat also drops from Tall Grass.
- Crafting UI shows the recipe book with recipes that can be made now highlighted, plus what is missing.

## 6. Textures

- 16x16 pixel art made by code (texture generator script) and packed into one atlas per version. The same generator logic and the same 5 colours per entry come from the JSON.
- Each texture uses the main colour plus 2 darker (shadow, deep shadow) and 2 lighter (light, highlight) shades. Light from the top left.
- No blur: nearest filtering. Tiles repeat without seams.
- Blocks have separate top, side and bottom faces where it makes sense (logs, grass, stations, mechanisms, cloth blocks).
- Item icons are 16x16 with a 1 px dark outline.
- Missing textures fail the build check (no magenta placeholders in a release).

## 7. Player character

- The Explorer: about 1.8 blocks tall. Rounded-edge box parts: a larger head, a short hooded cloak, a belt satchel, gloves and boots.
- Default colours: teal cloak #1F8A8A, tan tunic #C9A063, brown boots #5A3B28.
- Customisation: skin tone, hair colour and style, eye colour, cloak/tunic/boot colours. Saved per player.
- Armor appears on the body (hood, coat, leggings, boots) and keeps the tier colours.
- The held item shows in the hand, with a use animation.
- Parts have pivots at the joints: neck, shoulders, elbows, hips, knees, ankles, waist.

## 8. Animation

- Models are parts with pivots at the joints. Animation is code keyframes with smooth blending (linear or ease, 0.12 s cross-fade between states unless stated).
- Player: idle breathing (chest and head, 0.05 blocks, 3.2 s cycle), blink (every 3-6 s), walk, sprint lean (forward tilt 8 degrees), jump, land squash (0.15 s), swim, climb, glide, sneak (lower body 0.15 blocks), mine (swing 0.25 s per hit), place, attack (0.3 s), bow draw (0.6 s, holds), eat (0.8 s, 3 bites), hurt (0.2 s flash and tilt), faint (falls back, 1.0 s).
- Walk: arms and legs swing opposite, 35 degrees, 0.8 s cycle. Sprint: 55 degrees, 0.5 s cycle.
- Mobs: idle, walk, attack, hurt, defeat (puff of particles in the mob's colours), plus the special motion in `mobs.json` (`animation` and `special`).
- World: doors swing (90 degrees, 0.3 s), chest lids open (70 degrees, 0.2 s), leaves sway and water moves, dropped items spin and bob (1.5 s turn, 0.1 block bob), blocks crack in 8 stages over the break time (stage = floor(progress * 8), clamped 0-7).
- Attack warnings: every hostile attack has a visible wind-up motion before the hit (see mob table).

## 9. Mob behaviour

- States: idle, wander, flee, chase, attack, return. Pathfinding over blocks (A* on the block grid, step up 1 block, fall up to 3, avoid lava and cliffs; spiders climb, flyers and floaters use direct steering with obstacle avoid).
- Each mob has a sight range, a spawn rule by biome and light, and warning motion before an attack.
- Units are model pixels: 16 px = 1 block.
- Mobs spawn between 24 and 96 blocks from the player, never in view, never on leaves/water (except aquatic), and despawn beyond 128 blocks except bosses, tamed pets, traders, and named mobs.
- Breeding: two tamed or passive adults of the same kind, both fed the `breed_item`, produce one baby after 20 s. Cooldown 5 min.
- Taming: feed the `breed_item` until hearts appear (Fenfox and Rimecat 1-3 tries; mounts 3-5 tries), then use a Saddle to ride mounts.
- Trading: Tinkerfolk have 3-5 offers per role; buying and selling uses Copper Coin-like barter (items for items) so no extra currency item is needed.

### 9.1 Mob table (from `mobs.json`)

| Mob | Where and type | Health | Drops | Special motion / rule |
| --- | --- | --- | --- | --- |
| Puffram | Meadow and open biomes, passive | 10 | Fleece, Raw Meat | Grazes; head dips, tail wiggles. Flees when hit. Shear with Shears. |
| Mosshog | Plains and woods, passive mount | 20 | Hide, Raw Meat, Milk Flask (milked) | Heavy slow sway. Tame with Moonwheat, ride with Saddle, milk with Empty Pail. |
| Sunfowl | Meadow and open biomes, passive | 5 | Feather, Raw Fowl, Egg | Head bobs, wings flap when falling. |
| Amberhart | Woods and jungle, mount | 25 | Hide | Gallop with legs in pairs. Fast mount; higher jump. |
| Fenfox | Woods and jungle, tameable pet | 14 | none | Tail wags, sits, ears twitch. Fetches items. |
| Rimecat | Snow, tameable guard | 30 | none | Crouch then pounce. Guards owner. |
| Boghopper | Swamp and jungle, passive | 6 | Slime Gel | Squash, stretch, leap 2 blocks. |
| Glimmerfin | Water biomes, passive fish | 3 | Glimmerfish | Body waves side to side. Bites fishing hooks. |
| Lumen Eel | Tidewake Sea, passive fish | 12 | Glow Eel | 5 segments follow in a wave; glowing spots; small shock. |
| Tinkerfolk | Villages and biomes by day, trader | 20 | none | Waves, nods, works at a bench; role-coloured clothes. |
| Hollowling | Night and dark places, hostile | 16 | Coal | Scurries, arm swipe (0.4 s raise warning). Burns in daylight. |
| Rattlebone | Caves, hostile archer | 20 | Bone, Arrow | Draws bow (0.6 s warning draw), rattles when hit. |
| Webfang | Caves, hostile | 18 | Thread, Venom Sac | Legs alternate in two groups; poison bite (0.4 s rear-up warning). Climbs walls. |
| Cinderling | Cinder Reach, hostile ranged | 18 | Ember Core | Bobs, spins 0.7 s before throwing fire. |
| Lumenling | Lumen Deeps, hostile | 24 | Lumen Prism | Shards orbit; spins up then bursts one shard forward. |
| Aetherwing | Aether Sky, hostile flyer | 28 | Sky Plume | Circles, spreads wings 0.6 s, then dives. |
| Rootwarden (boss) | Umbrella Woods forest ruin | 300 | Root Sigil | 4 blocks tall root giant. Ground slam, root spikes; red glow warns. 3 phases. |
| Rimewarden (boss) | Frostspine frozen arena | 450 | Frost Sigil | 5 block ice golem. Slow punches, ice throw; core opens as weak point. 3 phases. |
| Aether Serpent (boss) | Aether Sky temple | 600 | Star Sigil | 16-segment flying serpent. Coils, dives, star rain. 3 phases. |
| Lanternfly (native) | Meadows and woods, night ambient | 4 | Lumen Prism (20%) | Wings flutter, glow pulses softly. |
| Gloom Moth (native) | Night woods and caves, ambient | 6 | Thread (50%) | Wing flaps slow, antenna twitches, rises toward light. |

Boss arenas lock while the boss is alive and reopen on defeat or player defeat. Bosses reset to full health when the player leaves the arena.

## 10. Controls and camera

- Keyboard: WASD move, Space jump, Shift sneak, Control sprint, E inventory, Q drop, 1-7 quick belt, F5 change camera (first person, third person back, third person front).
- Mouse: left mine or attack, right place or use.
- Touch: joystick on the left, drag on the right to look, tap to place, hold to mine, large Jump and Sneak buttons. Players can move and resize every button in settings (drag to move, corner drag to resize). Tap a mob to attack, hold the attack button to keep hitting.
- Controller: left stick move, right stick look, A jump, B sneak, X mine/attack, Y place/use, shoulders switch belt slot, Start pause.
- Options: sensitivity, field of view (60-110 degrees, default 75), invert Y and X.
- Camera: never clips through blocks. Shrink the camera distance to the first solid block hit. First person hides the head and shows arms and held item.
- Godot touch layout must keep the existing joystick + JUMP/BREAK/PLACE controls as the base and add the full set.

## 11. Movement physics

| Value | Number |
| --- | --- |
| Walk speed | 4.3 blocks/s |
| Sprint speed | 5.6 blocks/s |
| Sneak speed | 1.3 blocks/s |
| Swim speed | 2.2 blocks/s |
| Jump height | 1.25 blocks (jump impulse = sqrt(2 * 30 * 1.25) = 8.66 blocks/s) |
| Gravity | 30 blocks/s^2 |
| Coyote time | 0.1 s after leaving a ledge |
| Jump buffer | Jump pressed up to 0.12 s before landing is remembered |
| Sneak edge stop | Sneaking stops the player at the edge of a drop of 1 or more blocks |
| Fall damage | Starts above 3 blocks fallen: 1 damage per block above 3 (2 per block above 3 on hard) |
| Step up | 0.6 blocks (auto step), 1 full block with jump only |
| Water | Swim up with jump, buoyancy to surface; sinking slow |
| Ladder | Climb 2.2 blocks/s |
| Glide | 2.0 blocks/s forward, 1.2 blocks/s down, while Glider Wings are held in the air |

Blocks: Fen Mud slows to 50%; Rime Ice and Pack Ice are slippery (0.5 friction); water and lava are liquids; Ember Crust burns (1 damage per 0.5 s); Cinder Rock and Basalt are normal ground.
Falling blocks: Pale Sand, Rust Sand and Gravelbed fall into air and liquids below.

## 12. Survival numbers

| Value | Number |
| --- | --- |
| Health | 20 (10 hearts) |
| Hunger | 20 (10 drumsticks) |
| Stamina | 100 |
| Hunger drain | Sprint 2/s, mining 0.5 per block broken, attacking 1 per hit, natural 1 per 40 s; jumping and walking 0 |
| Stamina drain | Sprint 8/s, jump 6, swim 3/s, attack 10; regenerates 12/s after 1 s without spending |
| Health regen | +1 every 4 s while hunger is 16 or more (above 16) |
| Starvation | At hunger 0 health drops by 1 every 4 s to a minimum of 1 on normal; to 0 on hard; no drop on easy/peaceful |
| Drowning | After 15 s underwater, then 2 damage every 1 s until air returns; bubbles show the 15 s |
| Fall damage | Above 3 blocks |
| Fire / lava | Lava 4 damage per 0.5 s; fire 1 per 0.5 s for 5 s; Fireward Potion blocks it 3 min |
| Defeat | Drops the whole inventory and belt at a marked spot (beacon column visible through blocks), despawns after 10 min (real time); the spot is shown on the Map. Experience is not used. |
| Respawn | At the Bedroll (or world spawn); bedroll also skips night |
| Difficulty | Peaceful: no hostile spawns, hunger never hurts, health regens to full fast. Easy: mob damage x0.5, starvation stops at 1, hunger drain x0.75. Normal: base numbers. Hard: mob damage x1.5, starvation to 0, hunger drain x1.25 |
| Effects | Potions give 3 min (Healing: +6 health instantly, Swiftness +20% speed, Leaping jump +0.5 blocks, Strength +3 damage, Night Sight, Water Breath 3 min, Fireward, Stoneskin -30% damage, Feather slow falling, Poison 1 damage/s for 8 s to the target, Stamina Tonic refills stamina and halves drain for 2 min) |

Modes: Survival uses all of the above. Creative flies, has no damage or hunger, can pick any block from the item picker, breaks blocks instantly. Peaceful is survival with peaceful difficulty.

## 13. World generation

- Chunks are 16 x 16 x 256 columns. Regions are 8 x 8 chunks for structure placement.
- Layered noise: height (base, amplitude, roughness per biome), temperature and moisture decide the biome, and biome borders blend over about 4 blocks (height, surface and tint). Biome numbers are in `biomes.json`. Season shifts temperature by up to `season_shift` (winter colder, summer warmer) without changing the biome table in the data.
- Caves: 3D noise carves caves and cheese caverns; winding tunnels (worm carvers) and ravines (long thin carvers) are added after. Lava fills below y = 10. Bedrock is Understone at y = 0 to 2 (unbreakable).
- Ores: coal near the surface, then copper, iron, silver, gold, azurite/garnet, cinderite deep, lumen ore only in Lumen Deeps and deep cave pockets. Rarer with depth means higher tiers sit deeper and get rarer.
- Rivers cut at low height noise, flow into oceans below sea level 62. Water and lava flow (water 7 blocks, lava 4 blocks, lava slower).
- Generation and meshing run on background threads. Draw only visible faces, merge matching faces into larger quads. Save only changed chunks (blocks edited by players, or containing player-placed blocks/entities), plus seed, time, weather and player state.
- Realms: portals are built as a 4 x 5 frame of Voidglass with a portal core in the bottom centre, lit by using the right sigil. Entering the portal teleports to the realm; a return portal sits at the realm spawn.
- Same seed, same world: use the same hash and noise code in both versions (documented in `PLAN.md` phase 4). Cross-check: the seed test vector in both test suites must match (height and biome at 16 fixed positions).

## 14. Lighting, sky and weather

- Sky light and block light range 0-15 and spread block by block (each step -1; sky light does not drop straight down through transparent blocks; block light drops 1 per block, -2 in water).
- Block light sources are in `blocks.json` (`light`), 0 for the rest.
- Day lasts 20 minutes (sunrise 0:50, day 7:00, sunset 0:50, night 11:20 of the 20 min cycle). Sunrise peach (#FFC49B), noon blue (#79B8F2), sunset orange and pink (#F28C5A to #E3709A), night deep navy (#0A1230) with original stars and two small moons (pale gold and pale blue) that move on different arcs.
- Fog at the view edge, colour from the biome `fog` value, blended with sky light and weather.
- Weather: clear, rain, storm, snow (snow only in Frostspine and cold seasons, snow covers ground layers; rain waters crops within 2 blocks of the surface; storms darken the sky by 40%, add lightning flashes and stronger wind on leaves and water). Weather changes every 10-30 minutes with a smooth 10 s transition. No weather in Lumen Deeps.
- Underwater: blue tint and fog, 8 s breath shown as bubbles; lava fog red.

## 15. Structures

- Villages: 5-12 houses, paths (Trail Earth), farms, a well and Tinkerfolk traders. 3 or more layouts per biome where villages spawn (at least 3 layouts: ring, crossroad, hillside).
- Forest ruin: Umbrella Woods; the Rootwarden arena. 3 layouts.
- Frozen arena: Frostspine snow peak; Rimewarden arena. 3 layouts.
- Sky temple: floating temple in Aether Sky; Aether Serpent arena. 3 layouts.
- Dungeons: connected rooms, traps (pressure plates, arrows, falling blocks), chests and spawners; under all main biomes and in Lumen Deeps. 3+ layouts (corridor, grid, cavern).
- Shipwrecks: on the Tidewake Sea floor, 3+ layouts, with Storage Crates and treasure maps.
- Ruins (small): pillars and walls above ground, 3+ layouts.
- Structure loot uses a per-structure loot table: dungeon chests (bone, iron ingot, gold ingot, paper, map, apple, dewmelon slice, arrow, thread, hide, golden carrots = sunroot), village chests (apple, bread, moonwheat, meadow seeds, iron ingot, iron pickaxe), shipwreck chests (map, paper, gold ingot, azurite, garnet, empty flask).

### 15.1 Building and village showcase

- Blocks must be good enough to build castles: towers, arched bridges, walls, banners designed at the Loom (12 cloth colours, banner recipes in `recipes.json`), fire barrels (Blast Keg + Fire Striker), scaffolding, hanging lanterns (Lumen Lamp on chains) and waterfalls (Water source blocks that fall at a drop). Stairs, slabs and walls for all stone and wood families give the shapes for arches, parapets and ledges.
- World generation adds one **Mountain Fortress** structure: a walled keep on a hill or mountain edge, with towers, an arched gate bridge, a courtyard, banners and hanging lanterns. Three or more layouts (keep-and-bailey, twin-tower gate, cliff terrace). Loot in its Storage Crates uses the village chest table plus iron and gold ingots.
- Villagers (Lanternfall **Tinkerfolk**) have normal friendly faces, round hoods and aprons. The job is shown by clothes: farmer (straw cape), fisher (net sash), smith (leather bib). Each job sells and buys its own goods in the trade screen.
- Night monsters are only the original ones in the Mobs list: Hollowling, Rattlebone, Webfang, Cinderling, Lumenling, Aetherwing (and the three bosses in their arenas). No other hostile spawns at night.

## 16. Interface

The interface uses an original layout, not a copy of any other game's screens. Lanternfall title lettering and icons are our own art.

### 16.1 HUD

- Top left: a round health ring (health 20 = full ring) with a stamina arc on its outer edge (stamina 100 = full arc), and a food meter shaped like a lantern filling up (hunger 20 = full lantern).
- Air bubbles appear only when the player is underwater or has less than full air; the armor level appears only when armor is worn or damaged.
- Bottom centre: a curved belt of 7 quick slots (items, counts, selection frame, selected item name above the belt). Keys 1-7 select a slot; tap selects on touch.
- Centre: a small dot aiming point (not a cross).
- Tips slide in from the left like paper notes, for example "Chop a tree: hold to mine". One tip at a time, 4 s, then slides out. Tips are stored in a short list and shown once per save.
- Also shown when needed: boss bar, status effect icons, subtitles strip, touch controls (left joystick, right drag to look, Jump, Sneak, Break, Place, Bag buttons that the player can move and resize).
- Colour-blind friendly icons use shape + colour. Text size (small, medium, large), reduced camera shake and subtitles on/off are in Settings.

### 16.2 Satchel inventory screen

- Styled as leather and parchment: tooltip labels from the data, item icons 16x16, slot grid from the same atlas.
- Right side: the player's own Explorer character, slowly rotating, with gear slots around it (Hood, Coat, Leggings, Boots, off-hand, held item). Armor appears on the body.
- Left/main area: a 6x5 bag grid (30 slots) with category tabs (All, Blocks, Items, Food, Tools, Armor, Materials).
- Small 2x2 craft area beside the bag (hand recipes); the Workbench screen gives a 3x3 craft area.
- Belt row (7 slots) shown with the bag so items can be moved between them.
- Support drag (move or swap), split half (right-click or long-press), quick move (shift-click or double-tap), search field, sorting not required. Storage Crate shows its own 6x5 storage grid beside the satchel.
- Recipe book: lists recipes from `recipes.json`; shows craftable-now first, greys missing inputs with counts, filters by station, searches by name; one tap fills the grid if ingredients are in the inventory (craft from inventory without a workbench for hand recipes).

### 16.3 Main menu

- The Lanternfall title (brief working name: Cubewild) in our own carved wood lettering, over a slowly turning view of a generated world (the real world renderer, not a still image).
- Vertical list on the left: Play, Multiplayer, Character, Settings, Quit. Play opens the world list; Character opens the Explorer customiser; Settings opens the settings screen.
- Screens that follow: world list (create, play, rename, duplicate, delete, seed shown), new world (name, seed, mode, difficulty), pause, settings, defeat, respawn, credits.
- Settings: sensitivity, FOV, invert axes, movement stick/button size and positions, text size (small, medium, large), colour-blind friendly icons, subtitles on/off, reduced camera shake, master/music/sound/voice sliders, render distance, language (English first, simple English).
- Text: simple English (ASD-STE100 style), short sentences.

## 17. Sound and music

- All audio is generated by code (the Godot version already has a WAV synthesizer; the Swift version reuses the same generator logic) or recorded by us. Existing Lanternfall sounds in `LanternfallGodot/assets/sounds/` are kept where they match.
- Each material has step, break and place sounds with slight pitch changes (random +/- 8%, +/- 15% for break). Materials: grass, dirt, stone, wood, sand, gravel, snow, ice, cloth, glass, metal, plant, mud, liquid, crystal.
- Each mob has idle, hurt and defeat sounds, synthesised from its size: small (high pitch), medium, large, boss (low, layered).
- Music: calm themes for day and night in each biome area, cave music, one theme per realm (Lumen Deeps, Aether Sky), and intense boss themes (roots, frost, stars). Tracks are generated loops with a seed, 60-120 s, cross-fade 2 s, mixed quiet under sound effects. Separate volume sliders for master, music, sound and ambient/voice.
- UI sounds: click, open, close, pickup, place, craft, error.

## 18. Testing

- Automated tests in both versions:
  - Crafting: every recipe can be crafted when inputs are present; every recipe output key exists; a few full chains (log -> planks -> workbench -> wooden pickaxe; ore -> ingot -> tool; fleece -> cloth -> bedroll).
  - Inventory: 7 belt + 30 bag (6x5) + gear slots (4 armor + off-hand + held) + 2x2 craft area (3x3 at the Workbench), stacking to `stack`, split, quick move, drop, category tabs, search, armor slots accept armor only, off-hand slot accepts any item.
  - Saving: save, load, chunk edits kept, player position and inventory kept, autosave every 60 s, defeated-inventory spot restored after load.
  - World seeds: same seed -> same height/biome samples; test vector of 16 sample points must match between Godot and Swift.
  - Content coverage: every block can be placed, broken and obtained; every item can be spawned, held and used (or the test reports which have no use action yet). Ticked in `CHECKLIST.md`.
- Debug screen (F3 or a debug button in Settings): fps, frame time, position, biome, chunk count (loaded and visible), memory, seed, difficulty, mob count.
- On-device checks after each phase: install the APK on the Pixel 7, run the Godot test scene and play for a few minutes; build and run the Swift version on Mac, iPhone and iPad (simulator where a device is not attached).

## 19. Choices made for this reboot

- The three stone families without a base block in the brief (Marble, Sandstone, Crystalrock) get cut blocks from listed materials instead of adding a 199th block. See section 5.
- Lumen Crystal is the Prism Cluster block; Lumen Shards come from Lumen Ore; Lumen Prisms come from Lumen Crystal and Lumenling/Lanternfly.
- Two native mobs (Lanternfly, Gloom Moth) join the 19 brief mobs to keep the count at 21 and keep earlier Lanternfall creatures.
- Potion strengths and all other non-data numbers live in this document and in each version's constants file; if a number changes, change it here first. The Rune Altar currently has one recipe (Starfall Blade) and is ready for more.
- The game keeps the Lanternfall name and original Lanternfall names (section 3); `prompt_name` in the data keeps the link to the brief names. The main menu title is "Lanternfall" in carved wood lettering.
- The quick belt has 7 slots (brief, section 16.1). The 9-slot hotbar from the earlier brief is replaced by the 7-slot belt; the satchel has a 6x5 bag grid (section 16.2).
- Villager Folk are the Lanternfall Tinkerfolk. Farmer, fisher and smith are Tinkerfolk jobs, shown by a straw cape, net sash and leather bib.

## 20. File structure

### 20.1 Starter files (exact paths from the brief)

The brief says to create the starter files below with exactly these names and paths, build and run them, fix errors, then continue with the steps. They sit at the repository root and are created in step 2.

| Path | Language | What it holds |
| --- | --- | --- |
| `godot/project.godot` | Godot 4 | Starter project settings (name, main scene, touch mouse emulation off) |
| `godot/main.tscn` | Godot 4 | Starter main scene |
| `godot/main.gd` | GDScript | Starter main loop: light, sky, world, player, HUD, mobs, autosave |
| `godot/hud.gd` | GDScript | Starter touch HUD: info line, crosshair, Jump/Mine/Place/Next/Craft buttons |
| `godot/mob.gd` | GDScript | Starter Puffram mob: body parts, box collision, wander and hop |
| `godot/world.gd` | GDScript | Starter world: blocks, chunks, visible faces, save, edits |
| `godot/player.gd` | GDScript | Starter player: camera, movement, gravity, collision, mining and placing |
| `swift/Block.swift` | Swift | Starter block enum |
| `swift/Chunk.swift` | Swift | Starter 16 x 16 x 32 chunk storage |
| `swift/Terrain.swift` | Swift | Starter chunk terrain function |

The starter files are the base of both versions. The full Lanternfall versions grow from them in the `LanternfallGodot/` and Swift folders below.

### 20.2 Lanternfall project folders

| Path | Role |
| --- | --- |
| `godot/`, `swift/` | Starter files from the brief (section 20.1) |
| `LanternfallGodot/` | Godot 4 lead version for Android: `project.godot`, `scenes/main.tscn`, `scripts/` (`main.gd`, `world.gd`, `player.gd`, `ui.gd`, `textures.gd`, `data.gd`, `mobs.gd`, `audio.gd`, ...), `assets/` (atlas, sounds, fonts), `data/` (copy of the shared JSON), `tests/`, `export_presets.cfg` |
| `LanternfallShared/data/` | Shared JSON read by both versions: `blocks.json`, `items.json`, `recipes.json`, `mobs.json`, `biomes.json` |
| `LanternfallShared/textures/` | Pixel-art atlas build output: `blocks_atlas.png` + `blocks_atlas.json` |
| `Packages/LanternCore/` | Swift package: shared data loader, engine, world, mesher, renderer, persistence, `Resources/` (atlas + JSON copy), tests |
| `Sources/Lanternfall/` | Swift app (SwiftUI + Metal): `LanternfallApp`, `GameModel`, `Renderer`, `HUDUI`, `PanelsUI`, `TitleUI`, ... |
| `Lanternfall.xcodeproj`, `project.yml` | Xcode project (generated by XcodeGen) for iPhone, iPad and Mac |
| `tools/` | `build_shared_data.py` (data builder), `make_pixel_textures.py` (atlas painter), `sync_data.sh`, `tick_checklist.py` |
| `Tests/`, `Packages/LanternCore/Tests/`, `LanternfallGodot/tests/` | Automated tests for both versions |
| `CHECKLIST.md`, `TODO.md`, `DESIGN.md`, `PLAN.md`, `DECISIONS.md` | Checklist, open work, this design document, step plan, decisions |
| `screenshots/`, `build/`, `android/`, `IconDesign/` | Proof screenshots, build output, old Android folder (kept), icon design (kept) |

## 21. Step by step workflow

The brief gives 15 steps (in `PLAN.md`). Rules:

- Do one step, show it working, and wait for Kyano's OK before the next step.
- In each step: do it in Godot first, then match it in Swift, test both and commit.
- Godot is the reference; both versions read the same JSON data.
- Keep `CHECKLIST.md` truthful: tick a box only when that entry works and was checked in both versions.
