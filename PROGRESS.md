# Lanternfall Progress

Last updated: December 22, 2026

## Status by phase

| Phase | Scope | Core logic | App integration | Automated check |
| --- | --- | --- | --- | --- |
| 1. World, blocks, textures, mesher | Seeded infinite terrain, biomes, caves, sites, 114 blocks, 16×16 procedural atlas, greedy chunk mesher | Done | Done (Metal chunk rendering) | Core tests pass; Mac and iOS Simulator builds succeed; simulator run pending iOS 18 runtime install |
| 2. Player, input, building, saving | Walk/sprint/jump/crouch/swim/climb/glide, collisions, mine/place, soul lantern, touch/keyboard/mouse/controller input, inventory UI, multi-world saving | Done | Done | Core tests cover craft/break/trade/save round-trip; in-app input needs manual/simulator check |
| 3. Light, day/night, weather, water | Local 34³ flood-fill block/sky light, 16-minute day cycle, rain/fog/snow/lumen storms, animated fluids, clouds, sun/moon crystal | Done | Done (dynamic sky/fog/lighting uniforms, weather overlay) | Lighting + day clock core tests pass |
| 4. Inventory, crafting, tools, armor, food | 40-slot pack, equipment/charm slots, set bonuses, 205 searchable recipes, five stations, tool tiers/durability, buffs, gliders | Done | Done | Craft test passes; recipe UI needs manual check |
| 5. Health, creatures, weapons, bosses | Survival stats, fall/hunger/drowning damage, 11 creature kinds, AI with A* chase, spawning rules, weapons/ammo/shields, 5 bosses with 3 phases | Done | Done (box models, boss bar, subtitles) | Boss spawn test passes; combat balance needs manual playtest |
| 6. Farming, food, structures | Farm plots, three crops with growth stages and water/rain bonus, camp/ruin/village/arena structures | Done | Done (crop timers, trade UI, crates) | Farming stage test passes; village generation covered by Phase 1 terrain tests |
| 7. Villagers, quests, bosses, beacons | Four Tinkerfolk roles, coin trades unlocking recipes, journal goals/hints/map/achievements, five beacons relit, The Unlit gating and victory | Done | Done (journal/trade panels) | Trade and boss-start tests pass; full progression needs manual playtest |
| 8. Audio, menus, settings, debug | Procedural AVAudioEngine pad and one-shot sounds, title/new-world/settings/pause/pack/craft/journal/trade/debug panels, debug overlay and menu | Done | Done | Builds pass; audio output and UI flows need manual/simulator check |
| 9. Tests, docs, polish | Core tests, UI launch test, README/DECISIONS/TEST_ON_DEVICE/PROGRESS, zero-warning builds | In progress | In progress | See below |

## Verified commands and results

- `cd Packages/LanternCore && swift test -Xswiftc -disable-batch-mode`
  - 11 tests executed, 0 failures (6 Phase1 + 5 Phase2), about 70 seconds.
  - Includes catalog integrity, texture atlas completeness, order-independent chunk generation, spawn resources, mesh geometry, raycast/collision, flood-fill light decay, day clock, engine craft/break/trade/boss start, farming stage growth and save/load round trip.
- macOS Debug build (`-destination 'platform=macOS' CODE_SIGNING_ALLOWED=NO CODE_SIGN_IDENTITY=""`): **BUILD SUCCEEDED**, no compiler warnings.
- iOS Simulator Debug build (`-destination 'generic/platform=iOS Simulator'`): **BUILD SUCCEEDED**, no compiler warnings.

## iOS 18 simulator status

- The machine did not have an iOS 18 runtime at the start (only iOS 16.4 and iOS 26.3.1).
- iOS 18.5 Universal Simulator runtime was downloaded with `xcodebuild -downloadPlatform iOS -buildVersion 18.5`.
- iPhone 16 Pro with iOS 18.5: runtime install, app launch, screenshot inspection and interaction test results are recorded in the latest verification notes below.

## Feature notes and known limitations

- The world is infinite and streamed, not a finite box. Chunk generation is deterministic for a seed and independent of generation order.
- The visible surface layer is loaded around the player; lower layers stream in when the player descends. Initial chunk meshing runs serially in the background and can take several seconds on the Intel simulator.
- Mac left-click does not mine because it would conflict with HUD buttons; hold F mines/attacks and right-click uses/places. This is documented in `README.md`.
- Controller input and hardware keyboard input are implemented through GameController and have not been tested with a physical controller or keyboard in this environment.
- Audio is generated procedurally; it has been compiled but not listened to by the build agent, so audio quality and mix are unverified.
- No physical-device test was done. See `TEST_ON_DEVICE.md`.
- UI tests currently only cover app launch; the manual checklist is the reliable end-to-end verification method.
