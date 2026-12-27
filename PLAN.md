# Lanternfall step plan

How the build runs after Kyano says OK. Follows the December 27 brief (`cubewild_prompt.md`): 15 steps, one at a time.

## Working agreement

- Do one step, show it working, and wait for Kyano's OK before the next step.
- In each step: do it in Godot first, then match it in Swift/Metal (iPhone, iPad, Mac), test both and commit.
- All steps in one run, without pausing to ask, once Kyano gives the OK for that step.
- Both versions read the same five JSON files in `LanternfallShared/data/`: `blocks.json`, `items.json`, `recipes.json`, `mobs.json`, `biomes.json`.
- Keep the Lanternfall name, existing art, sounds and the old `android/` folder. Use Lanternfall names for brief names (see `DESIGN.md` section 3). Original content only.
- If the brief and the data disagree, the data wins until it is fixed through `tools/build_shared_data.py`.
- Keep the Mac awake with `caffeinate` while working. Never quit Freebuff. Leave Kyano's other apps, icons and settings alone.
- Tick `CHECKLIST.md` only for entries that work and were checked in both versions.

## Design and file structure

Step 1 output: `DESIGN.md` (version 1.1) and this plan. The file structure is in `DESIGN.md` section 20: the starter files `godot/project.godot`, `godot/main.tscn`, `godot/main.gd`, `godot/hud.gd`, `godot/mob.gd`, `godot/world.gd`, `godot/player.gd`, `swift/Block.swift`, `swift/Chunk.swift`, `swift/Terrain.swift`, plus the full Lanternfall project folders (`LanternfallGodot/`, `Packages/LanternCore/`, `Sources/Lanternfall/`, `LanternfallShared/`, `tools/`, tests, docs).

## Commands used each step

Godot (from the project root):

```
~/Applications/Godot4.8/Godot.app/Contents/MacOS/Godot --headless --path LanternfallGodot --import
~/Applications/Godot4.8/Godot.app/Contents/MacOS/Godot --headless --path LanternfallGodot --script res://tests/<test>.gd
~/Applications/Godot4.8/Godot.app/Contents/MacOS/Godot --headless --path LanternfallGodot --export-debug "Android" build/android/Lanternfall.apk
```

Pixel 7 install and launch:

```
ADB=~/Library/Android/sdk/platform-tools/adb
$ADB -s adb-2B141FDH200GLW-s6AeXg._adb-tls-connect._tcp install -r LanternfallGodot/build/android/Lanternfall.apk
$ADB -s adb-2B141FDH200GLW-s6AeXg._adb-tls-connect._tcp shell monkey -p com.lanternfall.game -c android.intent.category.LAUNCHER 1
```

Swift/Metal:

```
swift test --package-path Packages/LanternCore
xcodebuild -project Lanternfall.xcodeproj -scheme Lanternfall -destination 'platform=macOS' -derivedDataPath /tmp/lf_dd_mac build
xcodebuild -project Lanternfall.xcodeproj -scheme Lanternfall -destination 'generic/platform=iOS Simulator' -derivedDataPath /tmp/lf_dd_ios build
```

Commit style after each step: `Step N: <what was added in Godot and Swift>` with the Freebuff footer.

---

## The 15 steps

Status notes show where the existing Lanternfall build already stands. Each step is still done and shown in the brief's order.

### Step 1: Design document and file structure
- Write `DESIGN.md` with every system, number and rule from the brief, plus the file structure (`DESIGN.md` section 20) and this 15-step plan.
- Show it and wait for OK.
- Status: done in this turn (DESIGN.md 1.1, PLAN.md 15 steps).

### Step 2: Both projects and the shared JSON folder
- Create the 10 starter files with the exact paths from the brief (section 20.1) and build and run them in Godot and Swift.
- Shared JSON folder `LanternfallShared/data/` with all 198 blocks, 167 items, 260 recipes, 21 mobs and 8 biomes (+ 2 realms); both versions load it at runtime.
- Test: data build script passes its coverage checks; both versions load the data; starter scenes run.
- Status: done in this turn. The 10 starter files are at their exact paths. Godot runs headless and rendered 45 frames (`screenshots/step2_godot_starter.png`). Swift compiles with `swiftc` and `Terrain.makeChunk(0, 0)` fills 4253 blocks in a 16x16x32 chunk. One fix in `swift/Chunk.swift`: the subscript now has external labels (`subscript(x x: Int, y y: Int, z z: Int)`) so `Terrain.swift` can call `chunk[x: x, y: y, z: z]`. The shared JSON folder and the full projects already exist from earlier runs.

### Step 3: Pixel textures with a script
- `tools/make_pixel_textures.py` paints 16x16 tiles for all 198 blocks (top, side, bottom) from the five colours and the texture note in `blocks.json`; item icons 16x16 with a 1 px dark outline; packed into one atlas per version.
- Light from top left, nearest filtering, seamless tiles.
- Test: atlas has a tile for every block and item, no placeholders; both versions use the same atlas PNG + JSON.
- Status: done in this turn. `tools/make_pixel_textures.py` now paints 198 blocks (594 tiles) and 167 item icons (16x16, 1 px dark outline `#1A1412`, light from top left) into one 512x384 atlas (32 x 24 tiles, 761 tiles). JSON fields: `tiles` (block -> [top, side, bottom]) and `items` (item -> tile). Item tile = 594 + (item id - 1), same in both versions. Godot `GTextures` and Swift `LFTextures` load the shared item icons from the atlas (fallback code painters stay for a missing atlas). Checks: Godot `core_test.gd` OK (item icons painted, dark outline present, PNG equals the shared PNG, 761 tiles), `ui_smoke.gd` OK, UI shot `screenshots/step3_godot_ui.png` (hotbar shows the outlined item icons); Swift `swift test` 39 tests, 0 failures (new outline check proves the shared atlas item icons are loaded). Icon sheet: `screenshots/step3_item_icons.png`.

### Step 4: Draw one chunk, showing only visible faces
- Chunk 16x16x256 mesh, only visible faces, merge matching faces, atlas UVs per face, opaque and transparent passes.
- Test: face count check on a test chunk (hidden faces absent); a rendered frame in both versions.
- Status: done in this turn. Both meshers draw only faces next to air or a transparent block; water top sits at 0.88 with a shared wave function. New check in both: two touching blocks draw 10 quads, not 12 (Godot `core_test.gd`, Swift `LFNewGameTests.testOnlyVisibleFacesAreMeshed`). Greedy face merging is still open.

### Step 5: Camera, movement, gravity and collision
- First/third person camera that never clips, keyboard/mouse/touch/controller input, movement numbers from `DESIGN.md` section 11 (walk 4.3, sprint 5.6, sneak 1.3, swim 2.2, jump 1.25 blocks, gravity 30, coyote 0.1 s, jump buffer, sneak edge stop, fall damage above 3 blocks).
- Test: simulated input checks each number in both versions.
- Status: checked in this turn. Godot `full_test.gd` passes (100 checks): walk 4.3, sprint 5.6, sneak 1.3, swim 2.2 blocks/s, jump 1.25 blocks, coyote 0.1 s, jump buffer 0.12 s, sneak edge stop, fall damage above 3 blocks, camera modes. Swift `LFGame` uses the same speeds (4.3 / 5.6 / 1.3 / 2.2).

### Step 6: Mining and placing with crack stages
- Raycast target, 8 crack stages drawn over the block, break time from hardness and tool tier, drops from the data, place with the right stack count and collision checks, break particles.
- Test: every block can be placed, broken and obtained in a scripted check.
- Status: done in this turn. Mining and placing were in place. New: an 8-stage dark crack overlay grows over all 6 faces of the mined block in Godot (`main.gd` `_set_crack_overlay`) and Swift (`LFRenderer.buildEntities`); it hides when mining stops or the target changes. Godot `full_test.gd` 102 checks OK (stage 1: 24 verts, stage 8: 192 verts, hides when idle); Swift `swift test` 40 tests, 0 failures.

### Step 7: Endless terrain, biomes, caves and ores
- Layered noise height, temperature, moisture; 8 biomes with blended borders; caves, tunnels, ravines; ores rarer with depth; rivers; background threads; save only changed chunks; same seed = same world in both versions.
- Test: 16-point seed vector matches in Godot and Swift; all 8 biomes appear; caves and ores present.
- Status: checked in this turn. Both versions generate the same seeded endless terrain (16x16x256 chunk streaming), 8 blended biomes, 3D-noise caves and depth-gated ores; Godot `core_test.gd` now checks caves and ore blocks in a chunk, Swift `LFNewGameTests` checks all 8 biomes and caves. Seed vector matches in both (16 points). Background-thread meshing and ravines/rivers are still open.

### Step 8: Character model and animations
- Explorer about 1.8 blocks tall: larger head, short hooded cloak, belt satchel, gloves, boots; default colours teal #1F8A8A, tan #C9A063, brown #5A3B28; skin tone, hair, eyes and clothing colours; armor on the body; held item in hand.
- Part pivots at joints; code keyframes with smooth blending: idle breathing, blink, walk (arms/legs 35 degrees, 0.8 s), sprint lean (55 degrees, 0.5 s), jump, land squash, swim, climb, glide, sneak, mine, place, attack, bow draw, eat, hurt, faint.
- Test: pose and timing checks in both versions.
- Status: checked in this turn. Explorer model exists in both: about 1.8 blocks tall, larger head, hooded cloak, belt satchel, gloves, boots, default teal #1F8A8A / tan #C9A063 / brown #5A3B28, armour recolours on the body and the held item shows in the right hand. Godot `player.gd` animates idle breathing, walk 35 deg at 0.8 s, sprint 55 deg at 0.5 s, jump, land squash, sneak, swim, swing, eat, bow, hurt and faint; Swift `LFAvatarGeometry` draws the same avatar with walk and swing states. Climb and glide poses and a blink are still open.

### Step 9: Belt, satchel, crafting and Kiln
- HUD belt of 7 quick slots (curved). Satchel screen: leather and parchment style, rotating character on the right, gear slots around it, 6x5 bag grid with category tabs, 2x2 craft area (Workbench 3x3), drag, split, quick move, search, recipe book.
- Kiln (smelting and cooking), plus the other stations from the data: anvil, loom, stew cauldron, flask stand (brewing), rune altar (enchanting).
- Test: all 260 recipes craftable with inputs in both versions; inventory slot, tab, split, quick-move and search checks.
- Status: done for the main layout in this turn. Slots are now 7 quick belt (indices 30..36) + 6x5 satchel bag (0..29) = 37 slots in both Godot (`GState`) and Swift (`LFGame`), stack order belt first. HUD belt is a curved row of 7 slots (end slots 10 px lower) in Godot and Swift; keys 1-7 and mouse wheel select it. Godot satchel screen: leather-brown frame, category tabs (All, Blocks, Items, Food, Tools, Armor, Materials), 6x5 bag grid, 2x2 craft area (tap a bag item then a cell; hand recipes craft), Explorer art with gear slots (hood, coat, leggings, boots, off hand), 7-slot belt row, action buttons. Swift satchel panel: 6x5 bag grid + 7-slot belt row. Tests: Godot `full_test.gd` 102 checks OK, `ui_smoke.gd` OK; Swift 40 tests OK. Proof: `screenshots/step9_godot_belt.png`. Still open: rotating 3D character in the panel, 3x3 Workbench grid (the recipe book still lists all recipes), drag-and-drop, search field, Kiln cooking UI beyond recipes.

### Step 10: Health, food, stamina and day/night
- Health 20, hunger 20, stamina 100; round health ring with stamina arc; lantern food meter; air bubbles and armor only when needed; hunger drain, regen above 16 hunger, starvation, drowning after 15 s, defeat drop for 10 min, difficulty settings.
- Day 20 minutes with sunrise peach, noon blue, sunset orange/pink, night navy with stars and two moons; fog; weather (rain, storm, snow) and seasons.
- Test: survival numbers table checked in both versions.
- Status: partly done in this turn. Health 20, hunger 20, stamina 100, regen above 16 hunger, starvation, drowning after 15 s, fall damage, defeat drop for 10 min, difficulty multipliers, 20-minute day clock and weather were already in the cores and tested (Godot `full_test.gd`, Swift `LFGame`). New: Godot top-left `VitalDial` (round health ring, outer stamina arc, lantern-shaped food meter that fills from the bottom; air bubbles sit beside it and show only when needed) replaces the old bottom bars. Swift HUD still shows the older bar style. Still open: carved paper-note tips, sunrise/sunset sky colours, stars and two moons, seasons, snow cover, weather particles.

### Step 11: Passive mobs and villagers
- Puffram, Mosshog, Sunfowl, Amberhart, Fenfox, Rimecat, Boghopper, Glimmerfin, Lumen Eel and the two native mobs: models at 16 px = 1 block, idle/walk/hurt/defeat, special motions, states idle/wander/flee/chase/attack/return, spawn rules by biome and light.
- Tinkerfolk villagers with friendly faces, hoods and aprons; farmer (straw cape), fisher (net sash), smith (leather bib); trading UI.
- Test: all 21 mob keys spawn in their biomes, health and drops match; trades work.
- Status: partly existing, not extended in this turn. All 21 mobs build from `mobs.json` with their data health; Puffram (passive flee) and Hollowling (chase, warning attack, coal drop) AI are checked in Godot `full_test.gd`; Godot `mob.gd` has mob models for every mob and Swift `LFMobGeometry` draws them. Villagers with job clothes (straw cape, net sash, leather bib), the trading screen, taming and breeding are still open.

### Step 12: Night monsters, combat and bosses
- Hollowling, Rattlebone, Webfang, Cinderling, Lumenling, Aetherwing with warning motions, ranged attacks and sight; melee/ranged combat, armor, tools, shields and bows.
- Bosses: Rootwarden (Umbrella Woods ruin), Rimewarden (Frostspine arena, core weak point), Aether Serpent (Aether Sky temple), with arena lock, phases and sigil drops.
- Test: boss phases, sigils, mob combat checks in both versions.
- Status: partly existing, not extended in this turn. Melee attack, hostile chase, warning motion, hit damage and drops are checked in Godot `full_test.gd`; ranged mobs and the three bosses (Rootwarden, Rimewarden, Aether Serpent) with arenas, phases and sigils are still open.

### Step 13: Structures, both realms and wiring machines
- Villages (5-12 houses, paths, farms, well, traders), forest ruin, frozen arena, floating temple, dungeons, shipwrecks, ruins, and one mountain fortress (keep with towers, arched gate bridge, banners, hanging lanterns); 3+ layouts each.
- Lumen Deeps and Aether Sky through portals; wiring machines (Copper Wire, Lever, Push Button, Pressure Plate, Piston, Lumen Lamp, Timer Box, Blast Keg, rails, booster rails); flowing water and lava; waterfalls; castle building set (stairs, slabs, walls, banners at the Loom, fire barrels, scaffolding, hanging lanterns).
- Test: structures place with 3+ layouts; portals enter and return; machines tick correctly.
- Status: not built in this turn. The Minecraft-style water surface (top at 0.88, wave, falling sides) is in both versions; structures (villages, ruins, arenas, temple, dungeons, shipwrecks, mountain fortress), realms and portals, wiring machines, Loom banners, scaffolding and hanging lanterns are still open.

### Step 14: Menus, sound, saving and multiplayer
- Main menu: Lanternfall title in carved wood lettering over a slowly turning view of a generated world; vertical list on the left: Play, Multiplayer, Character, Settings, Quit. World list, new world, pause, settings (text size, colour-blind icons, subtitles, reduced camera shake, button layout, sensitivity, FOV, invert, audio), defeat, respawn, credits.
- Sound: code-made material step/break/place sounds with pitch changes; mob idle/hurt/defeat sounds; calm music for day, night, caves, each realm and intense boss themes; separate sliders.
- Saving: save slots, autosave, load; local multiplayer.
- Test: save/load round-trip, all sounds non-silent, menu flow in both versions.
- Status: partly existing, not extended in this turn. Saving and loading of the world, player, inventory and time works in Godot (`save_game`/`load_game`, checked in `full_test.gd`) and Swift (`LFGame.save`/`loadSaved`); pause, settings, bag and recipe book panels open in Godot; Swift has the old title, pause, settings and avatar panels plus a code-made audio pad/music loop in the core. The carved-wood title over a turning generated world, the Play / Multiplayer / Character / Settings / Quit list, local multiplayer, subtitles and the full sound and music set are still open.

### Step 15: Test everything, fix bugs, export the APK
- Run the full content sweep: every block placed, broken and obtained; every item used; every recipe; every mob; every sound and music track; tests for crafting, inventory, saving and world seeds; debug screen (fps, position, biome, chunk count).
- Fix bugs, tick every working box in `CHECKLIST.md`, export the Android APK, install and test on the Pixel 7, build and run on Mac, iPhone and iPad.
- Give Kyano the fix and suggestion list for iPhone, iPad, Mac and Android.
- Status in this turn: Godot `core_test.gd`, `full_test.gd` (102 checks) and `ui_smoke.gd` pass; Swift `swift test` 40 tests pass; debug APK exported to `LanternfallGodot/build/android/Lanternfall.apk` (29.4 MB, includes the shared atlas and data). Phone install, on-device play and the full content sweep are still open; `CHECKLIST.md` boxes stay as they were until each entry is checked on both versions.

---

## Running the existing Lanternfall build

The existing build already has work from earlier runs (see `TODO.md`). Those pieces stay and are re-checked in the step where they belong. Nothing is deleted.

## Run 8 status (December 27, steps 11-15 follow-up)

- Step 11: done in Godot and Swift (villager jobs, job clothes, 3x4 trades, trade panel; Swift vital dial). Tests: full_test 118 -> 144 total, Swift 43 tests.
- Step 12: done in Godot and Swift (5 ranged mobs, projectiles, 3 bosses with 600/450/300 health, 3 phases, specials, sigils).
- Step 13: Godot complete (villages, ruins, one mountain fortress, Lumen Deeps / Aether Sky with return cores, lever + copper wire + lumen lamp); Swift has structures and realms; Swift wiring, portal-core use and realm rendering/UI are still open.
- Step 14: Godot has the carved-wood title over the turning world (Play/Multiplayer/Character/Settings/Quit), code-made WAV sounds and an 8 s music loop; the Multiplayer screen says only single-player is ready (online/split-screen co-op not built). Swift carved-wood menu and audio hookup are still open.
- Step 15: Godot full_test 144/144, ui_smoke, core_test, spawn_check OK; Swift 43/43; debug APK exported (29.4 MB). Phone not connected (adb shows no device), so no device install/play. CHECKLIST ticks unchanged (46 ticked / 355 open): only tick entries truly checked on both versions.

