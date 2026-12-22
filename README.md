# Lanternfall

Lanternfall is an original 3D first-person voxel survival and building game for iPhone, iPad and Mac.
It uses Swift, SwiftUI, Metal, GameController and AVAudioEngine. There are no third-party libraries, no SceneKit, and no image or sound files.

## Requirements

- Xcode 16 or newer (project uses Swift 5 language mode, iOS 18.0+ and macOS 14.0+)
- iOS 18 simulator runtime for the iPhone/iPad target
- XcodeGen (only needed after adding or removing source files; the generated `Lanternfall.xcodeproj` is checked in)

## Build and run

### iPhone 16 Pro simulator with iOS 18

Install the iOS 18.5 simulator runtime once:

```bash
xcodebuild -downloadPlatform iOS -buildVersion 18.5
```

Create and boot an iPhone 16 Pro with iOS 18.5 (use the runtime identifier printed by `xcrun simctl list runtimes`):

```bash
xcrun simctl create "Lanternfall iPhone 16 Pro iOS 18" "iPhone 16 Pro" "com.apple.CoreSimulator.SimRuntime.iOS-18-5"
xcrun simctl boot "Lanternfall iPhone 16 Pro iOS 18"
open -a Simulator
xcodebuild -project Lanternfall.xcodeproj -scheme Lanternfall -configuration Debug \
  -destination 'platform=iOS Simulator,name=Lanternfall iPhone 16 Pro iOS 18' \
  -derivedDataPath build/DerivedData build
xcrun simctl install booted build/DerivedData/Build/Products/Debug-iphonesimulator/Lanternfall.app
xcrun simctl launch booted com.lanternfall.game
```

You can also open `Lanternfall.xcodeproj` in Xcode, choose the iOS 18 simulator and press Run.

### macOS

```bash
xcodebuild -project Lanternfall.xcodeproj -scheme Lanternfall -configuration Debug \
  -destination 'platform=macOS' -derivedDataPath build/DerivedDataMac \
  CODE_SIGNING_ALLOWED=NO CODE_SIGN_IDENTITY="" build
open build/DerivedDataMac/Build/Products/Debug/Lanternfall.app
```

To run from Xcode on macOS, select your signing team in the target's Signing & Capabilities tab.

### Core tests

```bash
cd Packages/LanternCore
swift test -Xswiftc -disable-batch-mode
```

`-Xswiftc -disable-batch-mode` avoids very slow whole-module builds on Intel Macs.

## Controls

| Action | Touch | Keyboard and mouse | Controller |
| --- | --- | --- | --- |
| Move | Left joystick | WASD | Left stick |
| Look | Drag the view | Mouse movement (or arrow keys) | Right stick |
| Jump / swim up | Jump | Space | A |
| Sprint | Run | Left Shift | Shoulder buttons |
| Sneak / descend | Sneak | Left or Right Control | Left trigger |
| Mine or attack | Hold Mine | Hold F | Right trigger |
| Use, place, talk, trade, start boss | Use | R or E, or right mouse button | B |
| Eat selected food | Pack > Eat (or use Q) | Q | Y |
| Quick slots | Tap the quick bar | 1–8 or mouse wheel | X / Y / D-pad |
| Pack / Craft / Journal | Bag / Craft / Map buttons | B / C / M | — |
| Pause | Pause button | P | — |
| Glide (with a glider) | Hold Glide while falling | Hold Space while falling | — |
| Debug overlay | Pause > Debug Menu | J | — |

Touch controls can be turned off in Settings or the Pause menu when you use a keyboard, mouse or controller. The same Settings sheet and Pause menu also show the full control list and two sliders for Music volume and Sound volume. Open **Remap Controls…** in the title Settings sheet or the Pause menu to change what each of the six touch buttons does, switch to a left-handed touch layout (joystick on the right), and choose which controller button performs each action. Changes save at once; buttons already in use swap with the chosen action.

## Game features

- **World**: infinite streamed seed-based voxel world, 32×32×32 chunks, height 192, six biomes (Amber Meadows, Mistfen, Glass Dunes, Frostspine, Fungal Hollows, Cinder Reach), caves, ores, ponds, trees and placed special sites (camps, ruins, Tinkerfolk stilt village, five boss arenas).
- **Blocks and building**: 114 block types including full cubes, slabs, stairs, fences, doors, ladders, cross-shaped plants, liquids, small fixtures, wires and powered-style blocks. Procedural 16×16 texture atlas generated at runtime.
- **Lighting and weather**: local sky-light and block-light flood fill; 16-minute day/night cycle with day, dusk, night and dawn; clear, rain, fog, snow and lumen storms; box clouds and sun/moon crystal.
- **Survival**: health, stamina, hunger, breath, fall damage, death with a recoverable soul lantern, damage-reducing armor sets, food with timed buffs, gliders.
- **Crafting**: hand, workbench, kiln, forge and anvil stations; 205 recipes with search, ingredients, station requirements and lock/unlock progression; tools with tiers, durability, mining speed and drop requirements.
- **Creatures and bosses**: pufframs, mosshogs, lanternflies, dune skippers, hollowlings, mirejaws, shardbacks, gloom moths, glass stalkers, rimewights and cinder oxen; night and darkness spawning; A* grid pathfinding; fear of light; torch snuffing; cinder ox block breaking. Four biome bosses and the final boss, The Unlit, with three phases, adds, AOE/ranged attacks and arena lamps. Five great beacons are relit by defeating bosses.
- **Villagers, trade and quests**: Tinkerfolk trader, smith, farmer and mapmaker; coin trades that unlock new items; journal with goals, hints, explored-chunk map and achievements.
- **Farming**: hoes till grass, loam, moss or fen mud into farm plots; emberberry, moonwheat and sunroot crops grow through stages; nearby water or rain speeds growth.
- **Saving**: multiple named worlds with seed, mode, difficulty, player, inventory, time, weather, bosses, crops, map and compressed player-modified chunks. Autosave every 60 seconds and when the app leaves the foreground.
- **Menus**: title screen with world list, new-world sheet (name, seed, mode, difficulty), settings, control remapping (touch buttons, left-handed layout, controller buttons), pause, pack, crafting, journal and debug menu.
- **Debug menu**: live FPS/chunk/draw counts, seed, position, light levels, entity count, time/weather, time-of-day buttons, heal, fly, debug kit, teleport to spawn and mode switching.
- **Audio**: all sound is synthesized with AVAudioEngine: an original slow four-chord background music loop plus one-shot menu click, footstep, break, place, hit, hurt, pickup, craft, trade, eat, bow, boss and snuff sounds. Music and sound volumes have separate sliders in Settings and the Pause menu; the menu click plays on title, settings, world, pause and sheet buttons.

## Performance

- Chunks are generated, lit and meshed on a background utility queue; the render loop only copies pending vertex buffers and draws.
- Lighting and meshing use a snapshot of the chunk and its neighbour borders. The world lock is held only for short copies, not during terrain generation or greedy meshing.
- Terrain column heights, biomes and raw samples are cached per generator. Neighbouring columns share noise samples, which removes most of the noise work per chunk.
- Only the visible surface layer is requested at first, starting with the chunk under the player, and the layer above or below is loaded only near its boundary. Vertical and diagonal neighbour chunks are no longer generated just to mesh one chunk.
- Column lookup uses lightweight `BlockTraits` instead of copying full block definitions in hot loops.
- The debug overlay (J) and Debug Menu show live FPS. Frame rate on a real iPhone has not yet been measured; see `TEST_ON_DEVICE.md`.

## Project layout

- `Packages/LanternCore/Sources/LanternCore` — engine and testable core (no SwiftUI or Metal imports):
  `Blocks.swift`, `Items.swift`, `Math.swift`, `Noise.swift`, `TerrainGenerator.swift`, `Chunk.swift`, `Mesh.swift`, `LightEngine.swift`, `Engine.swift`, `Persistence.swift`, `WorldSession.swift`, `Controls.swift`, `AudioSettings.swift`, `TextureAtlas.swift`, texture painters and JSON resources.
- `Sources/Lanternfall` — app and rendering: `LanternfallApp.swift`, `Renderer.swift`, `Shaders.metal`, `GameModel.swift`, `TitleUI.swift`, `HUDUI.swift`, `PanelsUI.swift`, `ProceduralAudio.swift`.
- `Packages/LanternCore/Tests/LanternCoreTests` — core tests `Phase1Tests`, `Phase2Tests`, `Phase3Tests` and the performance probe (also copied to `Tests/LanternCoreTests` for the Xcode test target). `Phase3Tests` covers control remapping, audio loop/volume saving, the app-level save/reopen path, inventory/crafting, health/hunger, and weapons/creatures.
- `Tests/LanternfallUITests` — UI tests: launch (`testAppLaunches`) and the end-to-end world loop (`testWorldLoopCoversCoreActions`).
- `Tools/generate_data.py` — regenerates the block, item and recipe JSON resources.
- `project.yml` — XcodeGen project definition.

## Known limitations

See `PROGRESS.md`, `DECISIONS.md` and `TEST_ON_DEVICE.md` for the honest verification status, unmet requirements and device-testing steps.
