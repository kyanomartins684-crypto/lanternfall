# Lanternfall TODO (what is not finished)

State: December 26, 2026 (second run). Both versions now run the new shared-data game: `LanternfallGodot/` (GDScript, Android) and the Swift/Metal app (`Packages/LanternCore/Sources/LanternCore/NewGame/`, iPhone, iPad, Mac). The old Swift files are still in the project but the app entry (`Sources/Lanternfall/LanternfallApp.swift`) now opens `LFGameRootView`, and `GameModel`/`Renderer`/old UI are unused.

## Done in this run (Swift/Metal side)

- Shared data loader and typed records (`LFData.swift`): 198 blocks, 167 items, 260 recipes, 21 mobs, 8 biomes, 2 realms; avatar palette built only from real shared colours (12 dye items + 6 skin-tone entries).
- Procedural 16x16 atlas (`LFTextures.swift`): 762 tiles (white + 3 per block + 1 per item), 512x384.
- World (`LFWorld.swift`): same hash/noise/biome/cave/ore/tree/plant rules as Godot; test proves the seed-4242 biome:height vector matches the Godot test exactly.
- Metal renderer (`LFRenderer.swift` + `lfVertex`/`lfFragment` in `Shaders.metal`): textured chunks on the Metal renderer with face shading, sky/block light and fog, plus 3D box models for the player, all 21 mobs and dropped items; target block outline.
- Game (`LFGame.swift`): player movement (walk 4.3, sprint 5.6, sneak 1.3 with edge stop, swim 2.2, jump, gravity, fall damage, 3rd/1st person), breaking with tool factor, placing, 36-slot inventory, all 260 recipes, eating, 11 potions/tonic, health/hunger/stamina/air, drops, mob spawning per biome spawn lists (day passive, night hostile, water mobs on water), mob states (idle, wander, flee, chase, attack with wind-up, return), drops on defeat, save/load.
- Avatar editor (`LFAvatarEditor`): hair style, hair colour, skin colour, shirt colour, trouser colour; saved in UserDefaults and used on the 3D player, the title screen and the hotbar portrait.
- HUD and controls (`LFViews.swift`, `LFAppModel.swift`): health/hunger/stamina/air bars, day/clock/biome, effects, toasts, hotbar with portrait, Bag, Craft, Avatar, Pause panels, death overlay; touch joystick + Mine/Place/Jump/Sprint/Sneak buttons on iOS; WASD + Space/Shift/Ctrl + mouse drag/left/right click + 1-9, E, Tab, B, F5, Esc on Mac.
- Tests (`LFNewGameTests.swift`): 9 tests pass (counts, palette, atlas, world parity + biomes + caves + edits + raycast, inventory + all 260 recipes, survival + save round trip, 21 mob models with swinging legs and own colours, mob attack/drops, avatar geometry + persistence).

## 1. Swift/Metal version — still open

- [ ] Old Swift files (`GameModel.swift`, `Renderer.swift`, `HUDUI.swift`, `PanelsUI.swift`, `TitleUI.swift`, `ProceduralAudio.swift`, old LanternCore engine files and the old `blocks.json`/`items.json`/`recipes.json` resources) are unused by the new game. Remove them in a cleanup commit.
- [ ] Swift: structures (villages, ruins, dungeons, boss arenas, shipwrecks), realms/portals, flowing liquids, seasons, sky sun/moons/stars, weather particles, sleeping/bedroll, farming, fishing, taming/breeding/trading/mounts, enchanting, chest storage, doors open/close.
- [ ] Swift: only melee mob AI; no projectile attacks, boss phases, weak points or special attacks. Bosses never spawn naturally (same as Godot). Water mobs are placed on water; they do not swim after the player.
- [ ] Swift: stations are not required to craft (same as Godot). No creative mode/flying. No sound or music (old ProceduralAudio is not wired to the new game).
- [ ] Swift: UI strings are English only; text scale, colour-blind palettes, subtitles not built. Avatar has 6 hair styles and dye/skin swatch colours; hair shapes are simple box styles.
- [ ] Swift: `LFAvatarEditor` was tested by unit tests and geometry only; the editor screen was not opened by hand in the Simulator.
- [ ] Swift: place button/right click is a single edge trigger; there is no hold-to-place repeat. Hotbar stacks and drops do not merge with very distant stacks.
- [ ] Swift: macOS window was not opened by hand; it builds and the shared core tests pass. iOS Simulator run result: see the run notes below.

## 2. Godot version (`LanternfallGodot/`) — unchanged gaps from the first run

- [ ] Chunk generation and meshing run on the main thread; no greedy meshing or ambient occlusion.
- [ ] No structures, realms, portals, flowing liquids, seasons, snow cover, weather particles, sky sun/moons/stars, break crack overlay.
- [ ] Doors/chests/gates are plain blocks. Creative flight not built.
- [ ] Inventory has no search/sort/shift-move; touch buttons cannot be moved or resized; text scale is a no-op.
- [ ] Bedroll cannot skip the night; poison flask cannot be thrown; skills not built; farming, fishing, taming, breeding, trading, mounts not built.
- [ ] Mobs: melee only; no ranged attacks, boss phases, weak points, special attacks; simplified spawn rules.
- [ ] No sound or music; quests, achievements, multiplayer, subtitles, colour-blind palettes not built.
- [ ] Old `blocks.gd`, `assets/atlas.json` etc. unused; old `tests/ui_smoke.gd` rewritten for the new panels.

## 3. Testing and delivery gaps

- [ ] Pixel 7 on adb: `adb devices` and `adb mdns services` were empty again in this run. `LanternfallGodot/build/android/Lanternfall.apk` (29 MB) is exported but still **not installed, not launched, no phone screenshot**. Turn on Wireless debugging (same Wi-Fi) and run `adb connect adb-2B141FDH200GLW-s6AeXg._adb-tls-connect._tcp`, then `adb install -r LanternfallGodot/build/android/Lanternfall.apk`.
- [ ] Godot iOS export preset exists but was not exported; Godot macOS zip is in `LanternfallGodot/build/macos/Lanternfall.zip` and was not opened.
- [ ] iOS device (real iPhone/iPad) builds were not tried: only the iOS Simulator and macOS builds were made (a real device needs a signing team).
- [ ] Real iPhone/iPad touch play was not tried by hand: only the Simulator screenshot run.
- [ ] `CHECKLIST.md` boxes are ticked only for entries tested by the head-less / unit tests; see the status header there.
- [ ] On-device performance was not measured on the Pixel 7, iPhone or iPad.
