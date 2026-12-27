# Run 7 (December 27, step-by-step brief: steps 1-10 done/checked, 11-15 partly)

- Done this turn: DESIGN.md v1.1 + PLAN.md 15-step plan (step 1); 10 starter files at the exact brief paths in `godot/` and `swift/` (step 2); `tools/make_pixel_textures.py` paints 167 item icons with a 1 px dark outline into the shared 512x384 atlas, used by Godot and Swift (step 3); visible-face test in both engines and the 0.88 water top with wave (step 4); movement numbers re-checked (step 5); 8-stage crack overlay in Godot and Swift (step 6); cave and ore checks added (step 7); explorer model and animations checked (step 8); 7-slot curved quick belt + 6x5 satchel bag (37 slots) in both engines, satchel screen with category tabs, 2x2 craft area and gear slots in Godot (step 9); top-left health ring + stamina arc + lantern food meter in Godot (step 10).
- Checks: Godot `core_test.gd` OK, `full_test.gd` 102 checks OK, `ui_smoke.gd` OK; Swift `swift test` 40 tests OK; debug APK exported (`LanternfallGodot/build/android/Lanternfall.apk`, 29.4 MB).
- Proof files: `screenshots/step2_godot_starter.png`, `step3_item_icons.png`, `step3_godot_ui.png`, `step9_godot_belt.png`, `step10_godot_vitals.png`.
- Still open from the new brief: 3x3 Workbench grid in the satchel, rotating character in the satchel panel, drag-and-drop and search; Swift HUD ring/lantern layout; paper-note tips; sunrise/sunset sky colours, stars, two moons, seasons, snow cover; villagers with job clothes and trading; ranged mobs and the three bosses; structures (villages, ruins, arenas, temple, dungeons, shipwrecks, mountain fortress), realms and portals, wiring machines, Loom banners, scaffolding, hanging lanterns; carved-wood title over a turning world, Multiplayer, subtitles, full sound and music; phone install and on-device play; full content sweep and CHECKLIST ticks; background-thread meshing and greedy face merging.

# Lanternfall TODO (what is not finished)

State: December 27, 2026 (fifth run). Both versions run the new shared-data game: `LanternfallGodot/` (GDScript, Android) and the Swift/Metal app (`Packages/LanternCore/Sources/LanternCore/NewGame/`, iPhone, iPad, Mac). The old Swift files are still in the project but the app entry (`Sources/Lanternfall/LanternfallApp.swift`) opens `LFGameRootView`; old `GameModel`/`Renderer`/old UI are unused.

## Done in run 5 (Minecraft look: green leaves, pixel-art textures, sun, clouds, particles, trees)

- Leaf colours: `tools/build_shared_data.py` has a `LEAF_PALETTE` override for the 8 `*_leaves` blocks (green ramp per leaf block). Rebuilt `LanternfallShared/data/blocks.json` and synced to `LanternfallGodot/data/` and `Packages/LanternCore/Sources/LanternCore/Resources/shared_blocks.json`; only colours changed, ids and names kept. The old green ramp hack in Godot `textures.gd` is now only a fallback.
- Pixel-art textures: new `tools/make_pixel_textures.py` reads `blocks.json`, paints deterministic 16x16 tiles for top, side and bottom of all 198 blocks (594 tiles) with the block's five colours, clumped pixel dithering, darker bottom/right edges, and per-type painters (grass top/side, dirt, stone, cobble, sand, log side/rings, leaves with clumps and dark gaps, water, planks, bricks, ores, cloth, glass, plants incl. saplings, lamps, metal, panels). Output: `LanternfallShared/textures/blocks_atlas.png` (512x304) and `.json`, copied to `LanternfallGodot/assets/` and `LanternCore/.../Resources/`. Godot `GTextures._shared_block_atlas()` blits it (raw PNG packed through `export_presets.cfg` include filter; falls back to painted tiles if missing); Swift `LFTextures.blitSharedAtlas` blits it at tile offset +1. Godot bug fixed: mesher face order (+X, -X, +Y, -Y, +Z, -Z) now maps to top/side/bottom tiles; before this, grass tops showed the bottom dirt tile and trunks showed rings on their sides.
- Sun, clouds, sky: Godot `main.gd` `_build_sky/_tick_sky` and Swift `LFRenderer.buildEntities` draw a square pale-yellow unlit sun on the daytime arc (hidden at night), 24 flat white cloud boxes drifting slowly around the player, and a bluer daytime sky in Godot. Existing day/night light is kept.
- Block break particles: Godot `_spawn_break_particles` + `_tick_sky` and Swift `LFBreakParticle` + `updateParticles` + renderer: 10 small cubes in the block's colours, random velocity, gravity, shrink and fade over 0.5..0.75 s.
- Trees: trunk 4..6 blocks, crown = two 5x5 leaf layers with cut corners, two 3x3 plus layers and a plus-shaped cap in `world.gd::_place_tree` and `LFWorld.placeTree`. New worlds regenerate trees.
- Checks: Godot `core_test.gd`, `full_test.gd` (100/100), `ui_smoke.gd`, `spawn_check.gd` OK; Swift `swift test` 39/39; `xcodebuild` macOS and iOS Simulator succeeded. Seen on Mac (`screenshots/godot_newgame_mac.png`: pixel-art grass, bark, green leaves, flat cloud, HUD) and on the phone at 22:52 (sun, clouds, green trees and grass, hotbar, buttons).
- Open after run 5: the phone's Digital Wellbeing suspended Lanternfall again at 22:55, so the final `screenshots/phone_world.png` is the 22:48 capture (close-up of a block); a clean wide phone shot is still needed. Swift build was compiled and unit tested but the new Swift look (atlas, sun, clouds, particles, trees) was not rendered to a screenshot this run. Break particles were not seen by eye.

## Done in run 4 (Android / Godot spawn and Minecraft-style look)

- Spawn (`world.gd` `find_spawn`): walks outward in rings and picks dry grass land (Amber Meadows, Umbrella Woods, Goldturf Wilds first, then snow/fen/dunes, then any flat dry land) with a tree 7..14 blocks away, never water or Tidewake Sea; `tests/spawn_check.gd` checks seeds 1337, 4242, 7, 99, 123456. Seed 1337 spawns at (-47.5, 74, -207.5) in Umbrella Woods, facing the tree. The player looks slightly up (pitch 0.2) so the canopy is in view.
- Save fix: `save_game` now writes `"game": "lanternfall-godot"` and `SAVE_VERSION 2`; `load_game` ignores saves from other builds (the old Kotlin-port save on the phone had no `pos`, so Godot loaded `(0.5, 80, 0.5)`, which was open sea — that was the "blank world"), and moves a saved position that stands in water or over open water to `find_spawn`.
- Starter kit on a new world: planks 16, slate 16, log 8, stick 8, torch 8, slate pickaxe, workbench, bread 4 — they fill the hotbar first.
- Minecraft-style HUD (`ui.gd`): Press Start 2P pixel font, hearts (full/half/empty), hunger drumsticks, air bubbles, stamina bar above the hotbar, 9 dark hotbar slots with item textures, counts and a white selection frame; pixel crosshair; small translucent top-right menu buttons (BAG, CRAFT, MENU, DBG); touch controls are a translucent left thumbstick and six small round translucent buttons (break pickaxe, place planks, use bread, sprint, sneak, jump).
- Godot leaf textures use a green canopy ramp because the shared data gives `umbrellawood_leaves` the same wood-brown colours as the log (texture-only change in `textures.gd`).
- New tests: `tests/spawn_check.gd` (headless spawn check) and `tests/ui_shot.gd` (renders the real scene to a PNG: `--path LanternfallGodot --resolution 1280x720 --script res://tests/ui_shot.gd`). `core_test.gd` OK, `full_test.gd` 100 checks OK, `ui_smoke.gd` OK.
- APK exported (`LanternfallGodot/build/android/Lanternfall.apk`, 29 MB, 21:45) and installed on the Pixel 7; it ran with `LANTERNFALL spawn seed=1337 pos=(-47.5, 74.0, -207.5) biome=umbrella_woods tree=(-52.5, 73.0, -200.5)`. Real phone screenshot: `screenshots/phone_world.png` (grass, trees, tall grass, flowers, sky, hearts, drumsticks, hotbar items, round buttons, thumbstick; Kyano's YouTube picture-in-picture window is over the left side). Mac render of the same code: `screenshots/godot_newgame_mac.png`.

## Done in run 3 (visible-run proof and fixes)

- Mac renderer colour fix: atlas texture is `rgba8Unorm_srgb`; entity, fog, tint and clear colours are linearized, so the frame is no longer washed out.
- Mac proof screenshots no longer depend on a visible window: `LFRenderer.renderOffscreen` draws the world to an off-screen texture + PNG, and `LFShotComposer` (`LFViews.swift`) draws the SwiftUI HUD or the avatar editor over it with `ImageRenderer` (`-lfshot <png>` also writes `<name>_avatar.png`). Works while the Mac display is asleep or locked.
- Game start moved from the view's `onAppear` into `LFAppModel.init`, because `onAppear` did not fire while the display slept.
- Avatar editor panel split into `LFAvatarEditor` (ScrollView, on screen) and `LFAvatarEditorContent` (no scroll view, used for screenshots); colour swatches use a grid so they render off-screen.
- `LFGame.addItem` fills hotbar slots (27..35) first, then the 27 bag slots, same as Godot `slot_order()`; starter items now show on the hotbar.
- Demo mobs for `-lfshot` runs: Puffram, Sunfowl, Amberhart in front of the player; `-lfavatar hairStyle,hair,skin,shirt,trouser` sets the look.
- Seen by eye in `screenshots/swift_mac_newgame.png`: sky, terrain, blocks (logs, leaves, grass, fruit blocks), HUD bars (Health 100, Hunger, Stamina), Day/clock/biome, Bag/Craft/Avatar/Pause, crosshair, toast, hotbar with portrait and items, player with Long rose hair, hide skin, amber shirt, tide trousers, and three mobs with head, body, legs. In `screenshots/swift_mac_newgame_avatar.png`: Avatar Editor panel with hair-style chips and the four colour rows (Rose Dye / Hide / Amber Dye / Tide Dye selected).
- Tests: `swift test --package-path Packages/LanternCore` -> 39 tests, 0 failures (9 `LFNewGameTests`, 4 `SharedDataTests`, old suites). `xcodebuild` macOS build and iOS Simulator build both succeed.

## 1. Swift/Metal version — still open

- [ ] Old Swift files (`GameModel.swift`, `Renderer.swift`, `HUDUI.swift`, `PanelsUI.swift`, `TitleUI.swift`, `ProceduralAudio.swift`, old LanternCore engine files and the old `blocks.json`/`items.json`/`recipes.json` resources) are unused by the new game. Remove them in a cleanup commit.
- [ ] Swift: structures (villages, ruins, dungeons, boss arenas, shipwrecks), realms/portals, flowing liquids, seasons, sky sun/moons/stars, weather particles, sleeping/bedroll, farming, fishing, taming/breeding/trading/mounts, enchanting, chest storage, doors open/close.
- [ ] Swift: only melee mob AI; no projectile attacks, boss phases, weak points or special attacks. Bosses never spawn naturally (same as Godot). Water mobs are placed on water; they do not swim after the player.
- [ ] Swift: stations are not required to craft (same as Godot). No creative mode/flying. No sound or music.
- [ ] Swift: UI strings are English only; text scale, colour-blind palettes, subtitles not built. Avatar has 6 hair styles and dye/skin swatch colours; hair shapes are simple box styles.
- [ ] Swift: place button/right click is a single edge trigger; no hold-to-place repeat. Hotbar stacks and drops do not merge with very distant stacks.
- [ ] Swift: the Mac window itself was not seen on the physical display in run 3 (the Mac was at the lock screen, `screencapture` showed only the lock screen). The game runs and draws; proof is from the in-app off-screen frame + HUD composite. Check the real window and live mouse/keyboard play by hand after unlocking.
- [ ] Swift: `LFAvatarEditor` was seen only as an off-screen composite; tapping the controls on screen (macOS mouse, iOS touch joystick/Mine/Place/Jump/Sprint/Sneak) was not tried by hand.
- [ ] Swift: live HUD text showed `0 fps` in the off-screen shot (the off-screen path does not count frames) — harmless for screenshots, but the first seconds in the real window should be checked for frame rate.
- [ ] Swift: the umbrella-forest shot shows floating dark leaf blocks and pale fog bands; check tree canopy shape, leaf alpha and fog distance in other biomes by hand.

## 2. Godot version (`LanternfallGodot/`) — unchanged gaps from the first run

- [x] Android "blank blue-grey world" on the Pixel 7: cause found — the player was spawned at (0.5, 80, 0.5) over Tidewake Sea, so only water, fog and sky filled the screen. Fixed in run 4 (see above). The 3D world renders on the phone (`screenshots/phone_world.png`).
- [ ] Android look is Minecraft-style but not identical: block textures are still code-drawn noise from the shared colours (no real pixel-art atlas), hotbar/panels use flat styleboxes, no block-break particles or crack overlay, no sky sun/clouds, trees are box trunks with a flat leaf blob. Port real 16x16 textures and MC-like shapes next.
- [ ] Shared data: `umbrellawood_leaves`, `fenwillow_leaves`, `frostpine_leaves` reuse the log wood-brown colours; give leaves their own green palette in `LanternfallShared/data/blocks.json` so both the Swift and Godot versions show green canopy.
- [ ] Android: block/item names appear only in the toast/target line; the hotbar has no selected-item name popup like the pocket edition; panels (Bag, Craft, Menu) are restyled with the pixel font but not re-laid out like Minecraft screens.
- [ ] Chunk generation and meshing run on the main thread; no greedy meshing or ambient occlusion.
- [ ] No structures, realms, portals, flowing liquids, seasons, snow cover, weather particles, sky sun/moons/stars, break crack overlay.
- [ ] Doors/chests/gates are plain blocks. Creative flight not built.
- [ ] Inventory has no search/sort/shift-move; touch buttons cannot be moved or resized; text scale is a no-op.
- [ ] Bedroll cannot skip the night; poison flask cannot be thrown; skills not built; farming, fishing, taming, breeding, trading, mounts not built.
- [ ] Mobs: melee only; no ranged attacks, boss phases, weak points, special attacks; simplified spawn rules. No sound or music; quests, achievements, multiplayer, subtitles, colour-blind palettes not built.
- [ ] Old `blocks.gd`, `assets/atlas.json` etc. unused; old `tests/ui_smoke.gd` rewritten for the new panels.

## 3. Testing and delivery gaps

- [ ] Pixel 7 run (run 4): adb wireless connected, final APK (21:45) installed, old save removed, launched on the home screen; screenshot `screenshots/phone_world.png` viewed (land, trees, HUD). Touch controls were not pressed by hand on the phone (no movement/mining test on the device); Kyano was using the phone (YouTube) during the run.
- [ ] Phone app limit: Android suspends `com.lanternfall.game` with "App paused — Lanternfall is paused for the rest of the day" from **Digital Wellbeing** (`suspendingPackage=com.google.android.apps.wellbeing`). `adb shell cmd package unsuspend --user 0 com.lanternfall.game` and `dumpsys deviceidle` cannot lift it. Kyano must change it on the phone: Settings -> Digital Wellbeing & parental controls -> App timers (or Parental controls) -> Lanternfall -> No timer; or wait until the next day.
- [ ] iOS Simulator (run 3): first boot stalled again at `Waiting on BackBoard` (load spiked to 370+), Simulator processes were killed; no Simulator screenshot. Retry when the Mac load is low.
- [ ] Godot iOS export preset exists but was not exported; Godot macOS zip is in `LanternfallGodot/build/macos/Lanternfall.zip` and was not opened.
- [ ] Real iPhone/iPad device builds were not tried (needs a signing team); real touch play on iPhone/iPad was not tried by hand. Only the iOS Simulator build was verified.
- [ ] `CHECKLIST.md` boxes are ticked only for entries tested by the head-less / unit tests; see the status header there (46 ticked, 355 open). No new boxes were ticked in run 3.
- [ ] On-device performance was not measured on the Pixel 7, iPhone, iPad or Mac (real window).
- [ ] `PROGRESS.md` still has uncommitted text from December 24/25; merge or drop it before a release.
