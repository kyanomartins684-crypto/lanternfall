# Lanternfall TODO (what is not finished)

State: December 26, 2026 (third run). Both versions run the new shared-data game: `LanternfallGodot/` (GDScript, Android) and the Swift/Metal app (`Packages/LanternCore/Sources/LanternCore/NewGame/`, iPhone, iPad, Mac). The old Swift files are still in the project but the app entry (`Sources/Lanternfall/LanternfallApp.swift`) opens `LFGameRootView`; old `GameModel`/`Renderer`/old UI are unused.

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

- [ ] Android world frame is blank blue-grey on the Pixel 7 (HUD and touch buttons draw; the 3D view shows only a pale gradient). Needs a look at the renderer/camera on that device (previous run's notes mention a rewrote Android render; the installed APK in `LanternfallGodot/build/android/Lanternfall.apk`, 29 MB, 17:27, shows no terrain).
- [ ] Chunk generation and meshing run on the main thread; no greedy meshing or ambient occlusion.
- [ ] No structures, realms, portals, flowing liquids, seasons, snow cover, weather particles, sky sun/moons/stars, break crack overlay.
- [ ] Doors/chests/gates are plain blocks. Creative flight not built.
- [ ] Inventory has no search/sort/shift-move; touch buttons cannot be moved or resized; text scale is a no-op.
- [ ] Bedroll cannot skip the night; poison flask cannot be thrown; skills not built; farming, fishing, taming, breeding, trading, mounts not built.
- [ ] Mobs: melee only; no ranged attacks, boss phases, weak points, special attacks; simplified spawn rules. No sound or music; quests, achievements, multiplayer, subtitles, colour-blind palettes not built.
- [ ] Old `blocks.gd`, `assets/atlas.json` etc. unused; old `tests/ui_smoke.gd` rewritten for the new panels.

## 3. Testing and delivery gaps

- [ ] Pixel 7 run (run 3): adb wireless connected (`adb-2B141FDH200GLW-s6AeXg._adb-tls-connect._tcp`), `Lanternfall.apk` installed (`Success`), `monkey` launched `com.lanternfall.game`, first frame showed the HUD and touch buttons but the world frame was blank blue-grey; then Android showed "App paused — Lanternfall is paused for the rest of the day" (device app limit) and closed the game. No phone screenshot of a working world; `screenshots/phone_app_paused.png` records the pause dialog. The phone is also in use by Kyano (Freebuff chat open) — retry with the app limit lifted/at a later time.
- [ ] iOS Simulator (run 3): first boot stalled again at `Waiting on BackBoard` (load spiked to 370+), Simulator processes were killed; no Simulator screenshot. Retry when the Mac load is low.
- [ ] Godot iOS export preset exists but was not exported; Godot macOS zip is in `LanternfallGodot/build/macos/Lanternfall.zip` and was not opened.
- [ ] Real iPhone/iPad device builds were not tried (needs a signing team); real touch play on iPhone/iPad was not tried by hand. Only the iOS Simulator build was verified.
- [ ] `CHECKLIST.md` boxes are ticked only for entries tested by the head-less / unit tests; see the status header there (46 ticked, 355 open). No new boxes were ticked in run 3.
- [ ] On-device performance was not measured on the Pixel 7, iPhone, iPad or Mac (real window).
- [ ] `PROGRESS.md` still has uncommitted text from December 24/25; merge or drop it before a release.
