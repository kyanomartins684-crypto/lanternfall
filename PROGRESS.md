# Lanternfall Progress

Last updated: December 22, 2026

## Status by phase

| Phase | Scope | Core logic | App integration | Automated check |
| --- | --- | --- | --- | --- |
| 1. World, blocks, textures, mesher | Seeded infinite terrain, biomes, caves, sites, 114 blocks, 16×16 procedural atlas, greedy chunk mesher | Done | Done (Metal chunk rendering) | Core tests pass (including mesh winding); Mac and iOS Simulator builds succeed; title screen seen earlier on the iPhone 16 Pro iOS 18.5 simulator; world-load UI test not run |
| 2. Player, input, building, saving | Walk/sprint/jump/crouch/swim/climb/glide, collisions, mine/place, soul lantern, touch/keyboard/mouse/controller input, touch and controller remapping, inventory UI, multi-world saving | Done | Done | Core tests cover craft/break/trade, save/reopen through `WorldSession` (the app-level path), control remapping save/reload, hunger/eating and death/soul lantern recovery; in-app input and the remap screen need manual check |
| 3. Light, day/night, weather, water | Local 34³ flood-fill block/sky light, 16-minute day cycle, rain/fog/snow/lumen storms, animated fluids, clouds, sun/moon crystal | Done | Done (dynamic sky/fog/lighting uniforms, weather overlay) | Lighting + day clock core tests pass |
| 4. Inventory, crafting, tools, armor, food | 40-slot pack, equipment/charm slots, set bonuses, 205 searchable recipes, five stations, tool tiers/durability, buffs, gliders | Done | Done | Tests cover stacking, removing, quick-slot moves, tool durability, hand and workbench crafting, missing materials and locked recipe search; recipe UI needs manual check |
| 5. Health, creatures, weapons, bosses | Survival stats, fall/hunger/drowning damage, 11 creature kinds, AI with A* chase, spawning rules, weapons/ammo/shields, 5 bosses with 3 phases | Done | Done (box models, boss bar, subtitles) | Tests cover armor, health regen, starvation, weapon durability, bow ammo, shield block, hostile melee damage, death and bosses. Fixed a bug where hostile chase promotion overwrote wind-up so melee creatures never hit; combat balance still needs manual playtest |
| 6. Farming, food, structures | Farm plots, three crops with growth stages and water/rain bonus, camp/ruin/village/arena structures | Done | Done (crop timers, trade UI, crates) | Farming stage test passes; village generation covered by Phase 1 terrain tests |
| 7. Villagers, quests, bosses, beacons | Four Tinkerfolk roles, coin trades unlocking recipes, journal goals/hints/map/achievements, five beacons relit, The Unlit gating and victory | Done | Done (journal/trade panels) | Trade and boss-start tests pass; full progression needs manual playtest |
| 8. Audio, menus, settings, debug | Procedural AVAudioEngine four-chord background music and one-shot sounds, menu clicks, music/SFX volume sliders, control remapping screen, title/new-world/settings/pause/pack/craft/journal/trade/debug panels, debug overlay and menu | Done | Done | Tests cover four-chord loop timing and volume slider save/reload; builds pass; title screen seen earlier on iOS 18.5 simulator; audio output, remap UI and panel flows need manual check |
| 9. Tests, docs, polish | Core tests, UI launch test, README/DECISIONS/TEST_ON_DEVICE/PROGRESS, zero-warning builds | In progress | In progress | See below |

## December 25 status

- **Mac:** Debug build succeeds (`build/DerivedDataMac/Build/Products/Debug/Lanternfall.app`, built 01:42) with the avatar editor and third-person avatar rendering.
- **iPhone/iPad:** the Swift app code could not be build-verified today: Xcode reports the iOS 26.2 platform and a matching simulator runtime are not installed (installed runtime is 18.5 / 22F77 while the SDK is 26.2), so `xcodebuild` stops at the asset catalog step. The arm64 `LanternCore` module did compile, and a standalone `swiftc -typecheck` against the iPhoneOS SDK was started but did not finish in this session. Install the iOS 26.2 platform/runtime and rebuild.
- **Android:** new debug APK built 01:45 with the held-block viewmodel in the top-right corner (clear of the notch and the bottom button cluster). Offline check still passes. Not installed or screenshotted: the Pixel 6a (`adb-34271JEGR02935-NsHsUN._adb-tls-connect._tcp`) is not connected (no USB device, no mDNS service); only a locked Pixel 7 (`2B141FDH200GLW`) was visible. The last Android screenshot attempts show only the lock screen, the home screen or another app's permission dialog.

## December 24 changes

- **Avatar editor (Mac and iPhone/iPad):** new `AvatarStyle` in `LanternCore/Engine.swift` (skin tone, hair colour, hair style, shirt colour, trouser colour, face). It is stored in `PlayerState` (saved with each world; old saves load the default look) and in app settings (`lf.avatar`). `AvatarEditorSheet` is opened from Settings and the Pause menu. `Renderer.appendPlayer` draws the chosen skin, shirt, trousers, hair style and face on the third-person avatar. Core test `testAvatarStyleSavesAndLoadsWithPlayer` passes (26 core tests, 0 failures).
- **Android render rewrite (not yet seen on the phone):** the Android port was rewritten to match the Mac look: landscape-locked immersive manifest, sky pass with sun and blocky clouds, view-space fog at the horizon colour, Mac-exact terrain generator, 32×32×192 column chunks, corrected face winding with an in-code winding/normal check, spawn camera above the ground, and a hand-laid landscape HUD. Offline numeric check passes: spawn top = y69 Grass, camera Y = 71.62, spawn chunk vertices = 5784, quads = 1446, topFaces = 1093, windingErrors = 0. The debug APK was built and installed on the Pixel 6a, but no screenshot of the new build was taken: the phone was locked or dozing when tested, then dropped off adb (`device not found`). The old broken APK is the one in the reported photo.
- **Android still lacks** Mac features: mobs, caves/ores, day/night and torches, flowing water and falling sand, health and fall damage, achievements, chests, crafting/recipes, tool tiers, multiple worlds, creative mode, autosave, settings for control size and the avatar editor.

## Verified commands and results

- `cd Packages/LanternCore && swift test -Xswiftc -disable-batch-mode`
  - 24 tests executed, 0 failures (8 Phase1 + 8 Phase2 + 7 Phase3 + 1 performance probe), on December 22, 2026 with optimized Debug core code.
  - Phase1: catalog integrity, texture atlas completeness, order-independent chunk generation, spawn resources, mesh geometry, isolated-block outward normals, triangle winding, raycast/collision.
  - Phase2: flood-fill light decay, day clock, engine craft/break/trade/boss start, farming stage growth, save/load round trip with a fresh `SaveStore`, hunger drain and eating, death and soul lantern recovery, weapon damage against a creature.
  - Phase3: touch and controller remapping (swap rules, left-handed flag, save/reload/reset, corrupt data fallback), four-chord music loop and volume slider save/reload/clamping, app-level save/reopen through `WorldSession` (new world, first save, edit + quit-with-save, fresh store/session reopen, single file on save again), inventory stacking/quick slots/tool durability, crafting stations/materials/unlocks, armor/regen/starvation, weapon durability/bow ammo/shield/hostile melee damage.
- macOS Debug build (`-destination 'platform=macOS' CODE_SIGNING_ALLOWED=NO CODE_SIGN_IDENTITY=""`): **BUILD SUCCEEDED** on December 22, 2026 after the control remapping, audio settings, WorldSession and survival changes; no compiler warnings.
- iOS Simulator Debug build (`-destination 'generic/platform=iOS Simulator'`): **BUILD SUCCEEDED** on December 22, 2026 after the same changes; no compiler warnings.
- All builds in this pass were build-only: no app, Mac app or simulator was launched..

## Performance pass (frame-rate fix)

The reported ~1 fps on iPhone came from the world lock being held through complete chunk builds. `World.buildMesh` used to lock the world for 3–5 s while it generated 27 neighbour chunks and ran lighting and greedy meshing; the main render thread blocked on that lock every frame. Initial streaming also requested extra vertical chunks around the player, so dozens of extra chunks were generated and meshed at spawn.

Fixes:
- Lighting and meshing now run from an immutable `MeshSnapshot` (34³ block margin + cached light) on a background `.utility` queue; the world lock is held only for short copies, and the main thread uploads at most two finished chunks per frame.
- Terrain height/biome/raw samples are cached per generator, and raw heights are sampled on a fixed 4-block lattice and interpolated (about 10×10 raw samples per chunk instead of 40×40).
- Meshing uses lightweight `BlockTraits` in hot loops, tight per-layer bounds and skips empty layers/custom-shape scans.
- Initial streaming requests only the surface layer nearest-first, loads the layer above/below only near its boundary, and needs only the four horizontal neighbours.
- Debug builds of the app and `LanternCore` are now compiled with `-O` (debug symbols retained), the HUD refreshes at 5 Hz, and a new world's engine is built off the main thread.

Measured with `PerfProbeTests` (process CPU time, x86_64 Mac, Debug configuration, optimized core, December 22, 2026, host under heavy load from other builds):

| Operation | Before | After |
| --- | --- | --- |
| Surface chunk generation | 46–203 ms | 14.4 ms first, 3.0 ms next |
| First chunk mesh build (neighbours + light + mesh) | 5,283 ms | 57.1 ms |
| Second chunk mesh build | 2,965 ms | 22.0 ms |
| Mesh rebuild with cached light | 499 ms | 10.1 ms |
| LightEngine flood fill (34³) | 99–160 ms | 1.5 ms |
| GameEngine init | 3,190 ms | 20.3 ms |
| engine.update while walking | 3.3 ms/frame | 0.18 ms/frame |

These are core CPU measurements, not a measured iPhone frame rate. The real-device FPS still needs to be read from the debug overlay (J) on an iPhone; no app or simulator was launched after this fix because the project owner asked the agent to stop launching them.

## iOS 18 simulator status

- The machine did not have an iOS 18 runtime at the start (only iOS 16.4 and iOS 26.3.1).
- iOS 18.5 Universal Simulator runtime was downloaded with `xcodebuild -downloadPlatform iOS -buildVersion 18.5`.
- Simulator `Lanternfall iPhone 16 Pro iOS 18` was created: iPhone 16 Pro, iOS 18.5 (22F77), UDID `EBC88844-F880-4BED-96E1-082C80E86435`.
- The Debug app was installed and launched on this simulator (`com.lanternfall.game`, PID 41886). A screenshot (`/tmp/ios18-title.png`) showed the title screen: LANTERNFALL, New World, Settings and Saved Worlds, laid out in landscape.
- The UI test bundle compiled. The `testWorldLoopCoversCoreActions` run did not start: the simulator had entered `Shutting Down` first, so `xcodebuild test-without-building` reported `Unable to find a device matching the provided destination specifier`. This was not a test assertion failure. Other Xcode builds on the host kept system load above 100 during the attempt, and the simulator was shut down again during a retry. The world/HUD/menu interaction test therefore remains unverified on the simulator.
- `testAppLaunches` and `testWorldLoopCoversCoreActions` are in `Tests/LanternfallUITests/LanternfallUITests.swift` and must be run when the host is quiet:
  `xcodebuild test -project Lanternfall.xcodeproj -scheme Lanternfall -destination 'platform=iOS Simulator,name=Lanternfall iPhone 16 Pro iOS 18' -derivedDataPath build/DerivedDataUITest`
- **After the frame-rate fix the project owner instructed the agent to stop opening the app and stop booting or launching any simulator.** No new screenshots, simulator runs, UI test runs or on-device FPS readings were taken after the performance, audio and streaming changes. Only builds and non-UI core tests were run. The earlier title-screen screenshot remains the only visual verification of the app itself.

## Feature notes and known limitations

- The world is infinite and streamed, not a finite box. Chunk generation is deterministic for a seed and independent of generation order.
- The visible surface layer is loaded around the player; lower layers stream in when the player descends. Chunks are generated, lit and meshed one at a time on a background utility queue (nearest chunk first), and the main thread uploads at most two finished chunks per frame. The debug overlay will still show slow FPS on a heavily loaded host; the core timings above are the reliable comparison.
- Mac left-click does not mine because it would conflict with HUD buttons; hold F mines/attacks and right-click uses/places. This is documented in `README.md`.
- Controller input and hardware keyboard input are implemented through GameController and have not been tested with a physical controller or keyboard in this environment.
- Audio is generated procedurally (original four-chord background loop in `MusicLoop`, short effects, menu clicks) with separate Music and Sound sliders in Settings and Pause; volume saving and loop timing are unit-tested, but the audio has not been listened to by the build agent, so sound quality and mix are unverified.
- Touch and controller remapping live in `Controls.swift`; the app's controller path and HUD touch buttons read the saved `ControlSettings`. The remap settings screen (`ControlRemapSheet`) has not been opened or clicked in a running app, and no physical controller or touch screen has been tested.
- The real iPhone frame rate has not been measured yet. Core CPU timings improved a lot on the Mac, but GPU, thermal and real-device behaviour are still unverified.
- No physical-device test was done. See `TEST_ON_DEVICE.md`.
- UI tests cover app launch and an end-to-end world loop (new world, touch controls, mine/use, quick slot, craft/inventory/journal panels, pause, save and quit, load), but the world-loop test has only been compiled, not run to completion on the simulator. The manual checklist is the reliable end-to-end verification method until it passes.
