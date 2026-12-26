# Lanternfall phase plan

How the build runs after Kyano says OK.

## Working agreement

- One phase at a time, in the order below. Do all steps of a phase in one run without pausing to ask.
- Godot first (Android, lead version), then match in Swift/Metal for iPhone, iPad and Mac.
- After each phase: both versions build and run, the Android APK is exported and installed on the Pixel 7 and tested, the shared data still loads in both, `CHECKLIST.md` is ticked, and a git commit is made.
- After each phase, tell Kyano how to try it and give a fix and suggestion list for iPhone, iPad, Mac and Android.
- Never quit Freebuff. Keep the Mac awake with `caffeinate` while working.
- Do not delete the old Android folder, the existing Lanternfall Xcode project, or any existing art, sounds or icons.
- Read one shared data set only: `LanternfallShared/data/{blocks,items,recipes,mobs,biomes}.json`.
- If the brief and the data disagree, the data wins until the data is fixed through `tools/build_shared_data.py`.

## Commands used each phase

Godot (run from the project root):

```
~/Applications/Godot4.8/Godot.app/Contents/MacOS/Godot --headless --path LanternfallGodot --import
~/Applications/Godot4.8/Godot.app/Contents/MacOS/Godot --headless --path LanternfallGodot --script res://tests/<phase>_test.gd
~/Applications/Godot4.8/Godot.app/Contents/MacOS/Godot --headless --path LanternfallGodot --export-debug "Android" build/android/Lanternfall-debug.apk
~/Applications/Godot4.8/Godot.app/Contents/MacOS/Godot --headless --path LanternfallGodot --export-debug "macOS" build/macos/Lanternfall.zip
~/Applications/Godot4.8/Godot.app/Contents/MacOS/Godot --headless --path LanternfallGodot --export-debug "iOS" build/ios/Lanternfall.xcodeproj
```

Pixel 7 install and launch:

```
ADB=~/Library/Android/sdk/platform-tools/adb
$ADB -s adb-2B141FDH200GLW-s6AeXg._adb-tls-connect._tcp install -r LanternfallGodot/build/android/Lanternfall-debug.apk
$ADB -s adb-2B141FDH200GLW-s6AeXg._adb-tls-connect._tcp shell monkey -p com.lanternfall.game -c android.intent.category.LAUNCHER 1
```

Swift/Metal:

```
xcodebuild -project Lanternfall.xcodeproj -scheme Lanternfall -destination 'platform=macOS' build
xcodebuild -project Lanternfall.xcodeproj -scheme Lanternfall -destination 'generic/platform=iOS Simulator' build
xcodebuild -project Lanternfall.xcodeproj -scheme Lanternfall -destination 'generic/platform=iOS' -allowProvisioningUpdates build   # only when a device and team are set
```

Commit style (after each phase, when Kyano asks for commits or the phase rules say so):

```
git add <changed files>
git commit -m "Phase N: <what was added in Godot and Swift>"
```

## Shared data (done before phase 1)

`LanternfallShared/data/` holds 198 blocks, 167 items, 260 recipes, 21 mobs, 8 biomes and 2 realms. `CHECKLIST.md` lists every block, item and mob with a tick box. `DESIGN.md` holds the rules. Rebuild the data with `tools/build_shared_data.py`.

Both projects load the JSON at startup:
- Godot: a `Data` autoload reads `res://../LanternfallShared/data/` in the editor, and the same folder is copied to `res://data/` by an import step so it works in the exported APK and macOS build. A test checks the copied files are byte-identical to the shared folder.
- Swift: `LanternCore` adds `LanternfallShared/data` as a folder reference / bundle resource and decodes the same JSON with `Codable`. A test checks a sample of 20 keys against expected names.

---

## Phase 1: Textures and rendering

**Adds**
- Atlas generator in Godot (code-drawn 16x16 textures from each entry's 5 colours and texture note, packed into one atlas; top/side/bottom faces; item icons with 1 px dark outline).
- Chunk mesh renderer: blocks read from `blocks.json`, opaque and transparent passes, greedy face merging, nearest filtering, mipmaps off, fog, sky gradient with 20-minute day cycle, two moons and stars, basic sun/moon light by sky light.
- Debug overlay (fps, position, biome, chunk count) and a small test scene that places one of every block in rows and spawns every item icon.
- Touch HUD stays as it is (joystick, JUMP, BREAK, PLACE), plus a temporary button to open the block preview.
- Swift/Metal: same generator logic and atlas layout, `MTKView` renderer with the same chunk mesher and sky, debug overlay, a preview scene with all blocks and icons.

**Test**
- Godot: `tests/phase1_test.gd` checks 198 block textures exist in the atlas, every colour matches the data, no placeholder, and renders 3 frames headless.
- Mac: run the app, look at the preview scene. Pixel 7: install the APK, open the preview, check 60 fps in the open field (or record the fps from the debug overlay).
- iPhone/iPad: Simulator build and run; on-device when a device is attached.
- Tick audio-free checklist items for blocks that are visually present (not playable yet; full tick comes in phase 3).

**Commit**: `Phase 1: shared-data textures, atlas and chunk rendering in Godot and Swift/Metal`.

## Phase 2: Character and movement

**Adds**
- Player model from code (Explorer with hooded cloak, satchel, gloves, boots), customisation data, armor on body, held item in hand.
- Animation system (code keyframes, blending) with idle, blink, walk, sprint lean, jump, land squash, swim, climb, glide, sneak, mine, place, attack, bow draw, eat, hurt, faint.
- Controls: keyboard, mouse, touch (joystick + look + moveable/resizable buttons + Jump/Sneak/Break/Place), controller mapping.
- Movement physics numbers from DESIGN.md section 11: walk 4.3, sprint 5.6, sneak 1.3, swim 2.2, jump 1.25 blocks, gravity 30, coyote 0.1 s, jump buffer 0.12 s, sneak edge stop, fall damage above 3 blocks. Three camera modes with no clipping. Settings for sensitivity, FOV and invert.
- Swift/Metal: the same player model, animation state machine, input and movement constants.

**Test**
- Godot: `tests/phase2_test.gd` simulates input frames and asserts walk/sprint/sneak/swim speeds, jump apex 1.25 blocks (+/-0.05), coyote window, buffered jump, no fall from sneak edge, fall damage at 4 blocks.
- Pixel 7: play on a flat test ground with touch buttons; record fps and that buttons drag/resize.
- Mac: keyboard and mouse run. iPhone/iPad Simulator: touch run.

**Commit**: `Phase 2: explorer character, animation and movement in Godot and Swift/Metal`.

## Phase 3: Breaking and placing

**Adds**
- Raycast block targeting, 8-stage crack overlay, break time from hardness and tool tier, drops from `blocks.json`, correct tool for tool tiers.
- Place blocks against faces, collision shapes, block outline, break/place/step sounds with pitch change, particles in the block colours.
- World lighting: sky light and block light 0-15 spreading block by block, light updates on break/place; Torch, Lantern and Lumen Lamp light.
- Basic interaction: doors open, chests open, signs, ladders, bedroll, workbench opens a temporary creative picker.
- Swift/Metal: same targeting, break/place rules, light propagation and sounds.

**Test**
- Godot: `tests/phase3_test.gd` asserts break times for a stone block with each tool tier, drops for all ore/stone/sand blocks, light values after placing and breaking a torch, and that every one of the 198 blocks can be placed then broken and gives its data drop.
- Pixel 7: build a small hut by hand, check sound and light. Mac and Simulator: same.

**Commit**: `Phase 3: block breaking, placing, drops and lighting in Godot and Swift/Metal`.

## Phase 4: World generation

**Adds**
- Seeded chunk generator (16x16x256): layered noise height/temperature/moisture, 8 biomes with border blending, caves (3D noise, worms, ravines), rivers, sea level 62, ores by depth table, trees and plants per biome, snow and sand layers. Bedrock Understone.
- Background threads for generation and meshing; chunk load/unload by view distance; only visible faces drawn.
- Save system: seed, time, weather, player, inventory, changed chunks only; save slots, autosave every 60 s, world list and new world screens.
- Portals and the two realms (Lumen Deeps, Aether Sky) with portal frame, core, sigil unlock and return portal.
- Structures: villages (>=3 layouts), forest ruin, frozen arena, sky temple, dungeons (3+ layouts), shipwrecks (3+ layouts), small ruins, loot chests, Tinkerfolk spawns.
- Swift/Metal: identical generator, hash and noise, threads, save format (same JSON save schema where possible), worlds screen.

**Test**
- Godot: `tests/phase4_test.gd` runs the seed vector (16 fixed positions: height and biome keys; the same values must be copied into the Swift test), checks all 8 biomes appear within 2000 blocks, caves exist, ores present at expected depths, save/load round-trip keeps edits, only changed chunks are in the save.
- Swift: `WorldSeedTests` uses the same 16 values and must match exactly.
- Pixel 7: new world, walk 500 blocks across two biomes, enter a cave, find a village, sleep in a bedroll. Mac/Simulator: same seed gives same spawn and biome map.

**Commit**: `Phase 4: world generation, biomes, structures, realms and saves in Godot and Swift/Metal`.

## Phase 5: Inventory and crafting

**Adds**
- Inventory screens: 27 + 9 hotbar + 4 armor + 1 off-hand, drag, split, quick move, search, Storage Crate view, item tooltips from data, stack limits, armor equip, off-hand, item drop as spinning/bobbing entity.
- Hotbar selection (keys 1-9 and touch tap), item icons and counts.
- Recipe book from `recipes.json`: recipe list, craftable-now filter, missing ingredient counts, station filter, search, craft button. Stations: hand, workbench (3x3), kiln, stew cauldron, flask stand (with water fill), loom, anvil repair, rune altar.
- Tool and armor stats, tools work at their tiers, held items show on the Explorer.
- Swift/Metal: same inventory, recipe book and station screens driven by the same data.

**Test**
- Godot: `tests/phase5_test.gd` checks every one of the 260 recipes against a simulated inventory (can craft when inputs are present, cannot when missing), split/quick-move/stack rules, armor/off-hand slot rules, and a chain: log -> planks -> workbench -> wooden pickaxe; copper ore -> raw copper -> ingot -> copper pickaxe; fleece -> white cloth -> bedroll.
- Pixel 7 and Mac/Simulator: craft a workbench, a pickaxe and a set of hide armor through the UI.

**Commit**: `Phase 5: inventory, recipe book and stations in Godot and Swift/Metal`.

## Phase 6: Survival

**Adds**
- Health 20, hunger 20, stamina 100, HUD bars, breath bubbles, status icons; hunger drain, stamina rules, regen above 16 hunger, starvation floors, drowning after 15 s, fall/fire/lava damage.
- Food eating (raw vs cooked values), potions (all 11 effects), Milk Flask, Water/Lava Pails, Fire Striker on Blast Keg.
- Defeat and respawn, inventory drop at a marked spot for 10 min with beacon column, Map marker; Bedroll respawn and skip night.
- Modes (survival, creative, peaceful) and difficulties (peaceful, easy, normal, hard) with the multipliers in DESIGN.md section 12.
- Farming (Tilled Loam, Meadow Seeds, crop growth, rain watering, harvest), fishing (Fishing Rod, bite timing, loot Glimmerfish and junk), taming/breeding base rules.
- Weather cycle (clear, rain, storm, snow), seasons, crop/ground effects, sky darkening; day/night already from phase 1 is tied to time.
- Swift/Metal: same survival loop and numbers.

**Test**
- Godot: `tests/phase6_test.gd` ticks time for starvation at 0 hunger on each difficulty, regen above 16, drowning at 15 s, fall damage table, potion durations, defeat drop with 600 s timer, crop growth with and without water.
- Pixel 7: let hunger drop, eat, take fall damage, drown in a pool, die and recover the dropped items before 10 min. Mac/Simulator: same.

**Commit**: `Phase 6: survival, food, potions, damage, farming, fishing and weather in Godot and Swift/Metal`.

## Phase 7: Mobs

**Adds**
- Mob factory from `mobs.json`: model parts at 16 px = 1 block, colours, health, hit boxes, drops, sounds.
- Animation: idle, walk, attack, hurt, defeat puff, plus each mob's special motion; attack warning motions.
- Behaviour: states idle, wander, flee, chase, attack, return; block pathfinding (A*), sight, spawn rules by biome/time/light (respecting biome `spawns`), despawn rules, daylight burning for Hollowling, projectile attacks (Rattlebone arrows, Cinderling fireballs, Lumenling shards, Rimewarden ice, Aether Serpent star rain).
- Bosses: Rootwarden (Umbrella Woods ruin), Rimewarden (Frostspine arena, core opens as weak point), Aether Serpent (Aether Sky temple); arena lock, boss bar, phases, reset on leaving, sigil drops.
- Taming, breeding, mounts (Mosshog, Amberhart), pets (Fenfox, Rimecat guard), Tinkerfolk trading UI and roles.
- Swift/Metal: same mob data, models, AI states and boss scripts.

**Test**
- Godot: `tests/phase7_test.gd` checks all 21 mob keys from data spawn in their listed biomes, health and drops match, each mob reaches each state in a scripted tick, bosses drop the right sigils, taming and breeding succeed.
- Pixel 7: meet a Puffram, a Tinkerfolk, a Hollowling at night, fight a boss in creative, ride a tamed Mosshog. Mac/Simulator: same.
- Tick all mob boxes in `CHECKLIST.md`.

**Commit**: `Phase 7: all 21 mobs, bosses, taming, breeding and trading in Godot and Swift/Metal`.

## Phase 8: Everything else

**Adds**
- Remaining world interaction: boats, rail carts and rails/booster rails, wiring machines (Copper Wire, Lever, Push Button, Pressure Plate, Piston, Lumen Lamp, Timer Box, Blast Keg with Fire Striker), Glider Wings, Grapple Hook, Shears, Spyglass, Compass, Clock, Map, Lead Rope, Name Tag, Shield, Bow/arrows, Starfall Blade.
- Enchanting at the Rune Altar, quests (short tutorial and villager quests), achievements, local multiplayer, controller polish.
- Full sound and music: all material step/break/place sounds, mob idle/hurt/defeat sounds, menu sounds, calm biome day/night/cave music, realm music, boss themes, four volume sliders.
- Full interface: pause, settings (text size, colour-blind icons, subtitles, reduced camera shake, button layout, sensitivity, FOV, invert, audio), world list, new world, defeat screens, credits.
- Accessibility polish, performance pass to hold 60 fps on Pixel 7, final debug screen.
- Swift/Metal: everything above matched, plus iPhone/iPad/Mac specific polish (touch layout, keyboard on iPad, window sizes on Mac).

**Test**
- Godot: `tests/phase8_test.gd` runs the full content sweep: every block placed, broken, obtained; every item used with its use action; every recipe; every mob; every music track and sound exists and is non-silent.
- Swift: matching `ContentCoverageTests`.
- Pixel 7: full play session (new world, craft, build, farm, fight a boss, travel to both realms, save and reload, settings toggles). Mac, iPhone, iPad: same session as far as devices allow.
- Tick every remaining box in `CHECKLIST.md`.
- Final fix and suggestion list for iPhone, iPad, Mac and Android.

**Commit**: `Phase 8: machines, vehicles, audio, quests, settings and content coverage in Godot and Swift/Metal`.

---

## Phase exit checklist (use for every phase)

1. Godot implementation done and headless test passes (`tools` and tests under `LanternfallGodot/tests/`).
2. Swift/Metal implementation matches and its tests pass.
3. Shared data still loads in both; `tools/build_shared_data.py` validates.
4. Android debug APK exported, installed and launched on the Pixel 7; result recorded.
5. macOS build runs; iOS Simulator build compiles and runs (device build when available).
6. `CHECKLIST.md` updated; `DESIGN.md` updated if a number changed.
7. Git commit made; how-to-try notes and the fix/suggestion list for iPhone, iPad, Mac and Android written for Kyano.
