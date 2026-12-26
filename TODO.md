# Lanternfall TODO (what is not finished)

State: December 26, 2026. The Godot version (`LanternfallGodot/`) runs the core of all 8 phases from `PLAN.md` with the shared data in `LanternfallShared/data/`. The Swift/Metal version (`Sources/Lanternfall/`, `Packages/LanternCore/`) is still the older game; in this run it only got a loader for the shared data (`SharedData.swift`) and tests for it. Every item below is **not done** unless it says otherwise.

## 1. Swift/Metal version (iPhone, iPad, Mac) — largest gap
- [ ] Port the new game to Swift/Metal: world (256-high chunks, seed, 8 biomes, caves, ores, trees), meshing, textures from the shared colours (`TexturePainterBlocks.swift` still paints the old block list), lighting, raycast, chunk edits.
- [ ] Port the player (walk / sprint / sneak edge stop / swim / jump / 3 camera modes), breaking, placing, stations, drops and graves.
- [ ] Port inventory (36 slots, armor, offhand), the 260 recipes, survival (health, hunger, air, fall damage, 11 potions, foods, bedroll), and the 21 mobs with the new stats and drops.
- [ ] Port the HUD, touch controls, inventory / crafting panels, settings, save file and debug overlay to the new content.
- [ ] Remove or keep clearly separated the old LanternCore engine parts that use the old `blocks.json` / `items.json` / `recipes.json` in `Packages/LanternCore/Sources/LanternCore/Resources/` (old game data, left untouched on purpose).
- Swift: macOS build and iOS Simulator build of the app pass with the new `SharedData.swift`; `swift test --filter SharedDataTests` passes (4 tests). A real iOS device build was not tried (needs a signing team). The app still runs the old game content.

## 2. Godot version (`LanternfallGodot/`) — gaps inside the 8 phases
### World and rendering
- [ ] Chunk generation and meshing run on the main thread (1–2 chunks per frame). Move to worker threads if the frame hitches on a phone.
- [ ] No greedy face merging (only hidden-face culling), no ambient occlusion.
- [ ] No structures: villages, ruins, camps, shipwrecks, dungeons, boss arenas, sky-temple pieces, lantern shrines.
- [ ] No realms or portals (Emberdeep / Skyreach): the 2 realm names are data only; realm travel is not built.
- [ ] Liquids do not flow; water and lava are static blocks (swimming and slow lava work).
- [ ] Seasons and snow cover are not implemented. Weather has a tint and a state name only, no particles or lightning.
- [ ] Sky: no sun, moons or stars. Only the day/night colour tint.
- [ ] Block break crack stages and break particles are not drawn. Placed torches are full cubes, not slim meshes.
- [ ] Doors, trapdoors, chests and gates are plain blocks (no open/close state, chests have no storage UI).

### Player, building, inventory
- [ ] Stations (workbench, kiln, anvil, loom, cauldron, flask stand, rune altar) are not needed to be near: every recipe can be crafted from the recipe book anywhere. Station blocks exist and recipes carry the station name.
- [ ] Creative flight (F key) is not built.
- [ ] Chest storage, item dropping by the player, shields, glider, grapple, fire striker, boats, minecarts, rails and wiring are not built or not functional.
- [ ] Inventory has no search, sort, drag-split or shift-move; touch buttons do not move or resize (settings panel opens but text scale is a no-op).
- [ ] Enchanting, the anvil repair, and rune altar special effects are not built.

### Survival
- [ ] Bedroll is an item only: no sleeping to skip the night, no respawn point setting.
- [ ] Some food and potion side effects are simplified (poison flask cannot be thrown; effects are applied directly).
- [ ] Skills / experience are not built.
- [ ] Farming (crops growing), fishing, taming, breeding, trading and mounts are not built.

### Mobs
- [ ] Only melee AI is built (idle, wander, flee, chase, attack with wind-up, return). No ranged/projectile attacks, no boss phases, no weak points, no special attacks, no boss arenas.
- [ ] Spawn rules are simplified: hostile mobs spawn only at night around the player on solid ground; cave-only, height and light rules are not exact.
- [ ] Mob defeat has no particle burst. No mob trading or taming.
- [ ] Mobs do not despawn by day or by distance except the simple cap.

### Audio and polish
- [ ] No sound and no music in the Godot version (old WAV files in the project are from the old game and are unused).
- [ ] Quests, achievements, multiplayer, subtitles, colour-blind palettes are not built.
- [ ] World is one save slot; autosave every 60 s to `user://lanternfall_save.json`.
- [ ] Old files `blocks.gd`, old `assets/atlas.json` etc. are unused and can be removed later.

## 3. Testing and delivery gaps
- [ ] Pixel 7 was not connected to adb in this run (`adb devices` empty, `adb mdns services` empty, serial `adb-2B141FDH200GLW-s6AeXg._adb-tls-connect._tcp` not reachable). APK exported to `LanternfallGodot/build/android/Lanternfall.apk` (29 MB) but **not installed, not launched, no screenshot from the phone**. Turn on Wireless debugging on the phone (same Wi-Fi) or plug it in by USB, then: `adb connect adb-2B141FDH200GLW-s6AeXg._adb-tls-connect._tcp`, `adb install -r LanternfallGodot/build/android/Lanternfall.apk`.
- [ ] No on-device performance measurement. Head-less numbers only (chunk gen ~341 ms first time; mesh build after the height-map fix was not re-measured for the report).
- [ ] The Godot iOS export preset exists (`export_project_only=true`, team id `0000000000`) but an iOS export was not run. The Godot macOS export zip is in `LanternfallGodot/build/macos/Lanternfall.zip` and was not opened.
- [ ] Visual check of the new HUD/panels was done head-less only; no screenshot of the new game exists yet.
- [ ] `CHECKLIST.md` boxes are ticked only for what the Godot head-less tests exercise (see the status header there); 358 boxes stay open.
- [ ] `tools/tick_checklist.py` and `tools/build_shared_data.py` are the only regeneration scripts; `tools/sync_data.sh` copies shared JSON to Godot and LanternCore.
