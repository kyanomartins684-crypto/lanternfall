# Lanternfall

Lanternfall is an original 3D first-person voxel survival and building game for iPhone, iPad, Mac and Android. Dig, build, craft, trade with Tinkerfolk villagers, light lanterns, wire up lamps and portals, and fight your way through three bosses in a world that never ends.

There are two versions that read the same shared data set:

- **Swift/Metal app** (`Lanternfall.xcodeproj`, `Packages/LanternCore`, `Sources/Lanternfall`): the main version for iPhone, iPad and Mac. Written in Swift with SwiftUI, Metal and AVFoundation. No third-party libraries, no SceneKit, no image or sound files.
- **Godot version** (`LanternfallGodot/`): the Android version, written in GDScript for Godot 4.8. It uses the same pixel-art atlas, block and item data, textures, font and sounds.

## Features

- **Endless seeded world**: streamed 16×16×256 chunks, 8 biomes (Amber Meadows, Umbrella Woods, Glass Dunes, Frostspine, Mistfen, Goldturf Wilds, Tidewake Sea, Cinder Reach) with blended borders, caves and depth-gated ores. The same seed gives the same world in both versions.
- **198 blocks and 167 items**: every block has top, side and bottom pixel art in one shared 16×16 atlas made by a script. The HUD shows block and item names exactly as they appear in the shared data.
- **260 recipes**: hand, Workbench, Kiln, Loom, Stew Cauldron, Flask Stand and Rune Altar recipes. The Craft panel lists what you can make now or all recipes.
- **Satchel and quick belt**: curved 7-slot belt, 6×5 bag grid, avatar portrait, item details, use/eat/drink, and drag-free two-tap slot moves.
- **Survival**: health (100), hunger (100), stamina (100), air and drowning, fall damage, food, potions and timed effects. A round health ring, outer stamina arc, lantern-shaped food meter and air bubbles sit in the top-left corner.
- **21 mobs and 3 bosses**: passive, hostile, ranged and ambient mobs with 3D box models built from shared data colours. Rootwarden (300), Rimewarden (450) and Aether Serpent (600) have three health phases, special attacks and sigil drops. A boss health bar shows the nearest boss.
- **Villages, ruins and the mountain fortress**: plank houses with lanterns, a well and a trail path; brick ruin pillars; a fortress with walls, four towers, a gate and a keep, placed in the world from seeded regions.
- **Realms and portals**: use a Portal Core with a Root Sigil, Frost Sigil or Star Sigil to enter Lumen Deeps or Aether Sky. A return core brings you back to the overworld spot. The HUD shows the realm name.
- **Wiring**: Levers, Copper Wire (up to 64 blocks), Lumen Lamps and Portal Cores work by looking at them and using them.
- **Tinkerfolk trading**: farmer, fisher and smith villagers, each with four barter trades. Open the trade panel near a villager or with the Trade button or T.
- **Carved-wood title**: plank board with carved LANTERNFALL letters over the slowly turning world, with Play, Multiplayer (single-player notice), Character, Settings and Quit.
- **Pixel font and Minecraft-style UI**: the same pixel font (Press Start 2P) in both versions, heart/stamina/food HUD, 7-slot belt with item icons and stack counts, pixel crosshair, dark panels and buttons.
- **Settings**: look sensitivity, field of view, render distance, text size, invert Y, music on/off and music volume (Godot also has reduced camera shake). Saved on the device.
- **Avatar editor**: hair style, hair colour, skin tone, shirt and trouser colours, all taken from real dye and skin-tone entries in the shared data.
- **Sound made in code**: step, break, place, hurt and menu click, plus an 8 second music loop. No audio files.
- **Saving**: world, player, inventory, time and block changes save to disk; autosave runs in game.
- **Controls**: touch joystick and buttons on iPhone/iPad, keyboard and mouse on Mac, and a controller on both.

## Requirements

- **macOS**: macOS 14 (Sonoma) or newer. Tested on macOS 26.7.5 on a MacBook Pro 11,1 (Intel).
- **Xcode**: Xcode 16 or newer with the iOS 18 SDK (tested with Xcode 26.3). The app targets iOS 18.0+ and macOS 14.0+. XcodeGen is optional and only needed after adding or removing source files; the generated `Lanternfall.xcodeproj` is checked in.
- **Godot**: Godot 4.8 stable for the Android version. The Android export also needs the Android SDK, a JDK and the Android export templates configured in Godot.
- **Python 3**: only for the tools in `Tools/` (shared data build, pixel texture atlas, checklist ticker). The game does not need Python to run.

## Download

There are no pre-built downloads in the repository (builds, export outputs and screenshots are left out by `.gitignore`).

- **Android**: build the debug APK with the Godot export command below. The APK is about 29 MB, so it is not attached to the release.
- **Mac, iPhone and iPad**: build with `xcodebuild` (below) or open `Lanternfall.xcodeproj` in Xcode. Installing on a real iPhone or iPad needs your signing team in Xcode.

Release notes: see the [Releases](../../releases) page (tag `1.0.0`).

## Build

### Mac app

```bash
xcodebuild -project Lanternfall.xcodeproj -scheme Lanternfall -configuration Debug \
  -destination 'platform=macOS' -derivedDataPath build/DerivedDataMac \
  CODE_SIGNING_ALLOWED=NO CODE_SIGN_IDENTITY="" build
open build/DerivedDataMac/Build/Products/Debug/Lanternfall.app
```

### iPhone and iPad app

Build to check the code for a real device (no signing):

```bash
xcodebuild -project Lanternfall.xcodeproj -scheme Lanternfall -configuration Debug \
  -destination 'generic/platform=iOS' -derivedDataPath build/DerivedDataIOS \
  CODE_SIGNING_ALLOWED=NO CODE_SIGN_IDENTITY="" build
```

To install on an iPhone or iPad, open `Lanternfall.xcodeproj` in Xcode, choose your team under Signing & Capabilities, connect the device and press Run.

### iOS Simulator build

```bash
xcodebuild -project Lanternfall.xcodeproj -scheme Lanternfall -configuration Debug \
  -destination 'generic/platform=iOS Simulator' -derivedDataPath build/DerivedDataSim \
  CODE_SIGNING_ALLOWED=NO CODE_SIGN_IDENTITY="" build
xcrun simctl install booted build/DerivedDataSim/Build/Products/Debug-iphonesimulator/Lanternfall.app
xcrun simctl launch booted com.lanternfall.game
```

### Swift core tests

```bash
swift test --package-path Packages/LanternCore
```

On an Intel Mac add `-Xswiftc -disable-batch-mode` if the first build seems to stall.

### Android APK (Godot)

```bash
~/Applications/Godot4.8/Godot.app/Contents/MacOS/Godot --headless --path LanternfallGodot --import
cd LanternfallGodot
~/Applications/Godot4.8/Godot.app/Contents/MacOS/Godot --headless --path . --export-debug "Android" build/android/Lanternfall.apk
```

Install on a phone with `adb install -r build/android/Lanternfall.apk`.

### Godot tests

```bash
G=~/Applications/Godot4.8/Godot.app/Contents/MacOS/Godot
$G --headless --path LanternfallGodot --script res://tests/core_test.gd
$G --headless --path LanternfallGodot --script res://tests/full_test.gd
$G --headless --path LanternfallGodot --script res://tests/ui_smoke.gd
$G --headless --path LanternfallGodot --script res://tests/spawn_check.gd
```

### Shared data and pixel atlas

```bash
/usr/bin/python3 tools/build_shared_data.py
/usr/bin/python3 tools/make_pixel_textures.py
```

Do not edit the JSON in `LanternfallShared/data/` by hand; change the build script and run it again.

## Troubleshooting

- **The iOS Simulator crashes or stays black on an old Intel Mac with macOS 26.** The simulator's `backboardd` aborts in CoreAnimation with `fragment function Xgc uses too many samplers (4)` when the host uses the OpenCore Legacy Patcher Metal stack. It fails on every runtime (16.4, 18.5, 26.3) and with every graphics setting. Use a supported Mac, or an updated OCLP Metal patch set, then try again.
- **"No signing team" when building for a device.** Command line builds pass `CODE_SIGNING_ALLOWED=NO CODE_SIGN_IDENTITY=""` to compile without a team. Installing on a real iPhone or iPad needs a team in Xcode.
- **The iPhone or iPad build is slow on an Intel Mac.** Close other Xcode builds and let the first build finish; later builds are incremental.
- **Godot export fails with "Android SDK path" errors.** Set the Android SDK path and JDK in Godot Editor Settings and install the Android export templates for Godot 4.8.
- **The Android app is paused for the rest of the day on the phone.** Digital Wellbeing app timers can suspend `com.lanternfall.game`. Remove the timer in Settings → Digital Wellbeing & parental controls → App timers.
- **`swift test` appears to hang on the first build.** Use `swift test --package-path Packages/LanternCore -Xswiftc -disable-batch-mode`.
- **A saved world does not load after an update.** Saves are versioned JSON under Application Support (`save_newgame.json`). Delete the app's save folder to start fresh.

## Repository layout

| Path | Contents |
| --- | --- |
| `Packages/LanternCore/` | Swift package: shared data loader, world generation, meshing, game logic, Metal renderer, SwiftUI views, audio, pixel font. |
| `Sources/Lanternfall/` | App entry point and Info.plist resources. |
| `Lanternfall.xcodeproj/` | Generated Xcode project (Mac, iPhone, iPad). |
| `LanternfallGodot/` | Godot 4.8 project for Android: scripts, tests, assets, export presets. |
| `LanternfallShared/` | Shared JSON data (blocks, items, recipes, mobs, biomes) and the pixel atlas. |
| `Tools/` | Python scripts for shared data and pixel textures. |
| `godot/`, `swift/` | Small starter files from step 1 of the design plan. |
| `android/` | Old Kotlin prototype for Android, kept for reference. |
| `DESIGN.md`, `PLAN.md`, `TODO.md`, `CHECKLIST.md` | Design notes, step plan, open items and the feature checklist. |

## Credits

- **Game design, code, art data, sounds and music**: original Lanternfall content made for this project. No assets were copied from Minecraft or any other game.
- **Pixel font**: [Press Start 2P](https://fonts.google.com/specimen/Press+Start+2P) by CodeMan38, used under the SIL Open Font License 1.1.
- **Engine and tools**: Apple Swift, SwiftUI, Metal and Xcode; [Godot Engine](https://godotengine.org) 4.8 (MIT licence).
- **Shared data and texture scripts**: Python standard library only.

## Changelog

### 1.0.0 (December 29, 2026)

First public release.

- Swift/Metal version for iPhone, iPad and Mac, and Godot 4.8 version for Android, both reading the same shared data (198 blocks, 167 items, 260 recipes, 21 mobs, 8 biomes, 2 realms).
- Endless seeded world with caves, ores, trees, villages, ruins and the mountain fortress.
- Survival HUD (health ring, stamina arc, lantern food meter, air bubbles), satchel, curved 7-slot belt, crafting, trading, realms and portal cores, wiring (lever, copper wire, lumen lamp), bosses with phases and a boss health bar.
- Carved-wood title over the turning world, pixel font in both versions, avatar editor, settings panel (look, field of view, render distance, text size, invert Y, music), code-made sounds and music loop.
- Swift and Godot test suites: 46 Swift tests and the Godot core, full, UI smoke and spawn checks.
- Known limits: single-player only, no creative flight in Swift, Swift UI is English only, the iOS Simulator does not run on this Mac's legacy Metal stack, and the Android APK is not attached to the release (about 29 MB).
