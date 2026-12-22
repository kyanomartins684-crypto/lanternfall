# Lanternfall Decisions

## Engine and rendering

- **No SceneKit.** The original brief forbids SceneKit and third-party libraries, so the app uses Metal directly through MetalKit. The earlier Swift Playgrounds prototype used SceneKit; it was kept only as a reference for a small crafting/first-night loop and was not copied into the project.
- **Infinite world, streamed chunks.** The world is not a finite box. Chunks are 32×32×32 columns, height 192 (six vertical chunks). Chunks are generated deterministically from the seed on demand and streamed in a radius around the player. Generation is order-independent.
- **Pure Swift package for core logic.** `LanternCore` holds world generation, chunk meshing, lighting, engine simulation, inventory, crafting, saves and texture painting. It imports only Foundation and simd, so it is unit-testable without a simulator.
- **Greedy mesher with custom shapes.** The mesher emits packed 20-byte vertices, per-vertex AO, sky/block light and animated fluid frames. Custom shapes (cross plants, slabs, stairs, fences, doors, traps, ladders, small fixtures, wires, liquids) use dedicated geometry.
- **Runtime texture atlas.** 16×16 pixel art tiles are painted procedurally into a single RGBA atlas (512 tiles maximum, 32 columns, 2-pixel padding, PNG export for tests). There are no image files in the project.
- **Box-based creature and item visuals.** Creatures, villagers, bosses, clouds and the sun/moon crystal are drawn with coloured boxes in a second Metal pipeline. This keeps the game asset-free and readable at voxel scale.
- **Flood-fill lighting.** `LightEngine` runs a 34³ local flood fill with a one-block border: sky columns scan down to the first opaque block, then block-light and sky-light BFS spread with attenuation. `World.setBlock` invalidates neighbouring chunk light caches and queues affected chunks for remeshing.
- **Off-lock snapshots for lighting and meshing (frame-rate fix).** The original 1 fps stall came from `World.buildMesh` holding the global world lock for the whole 3–5 s mesh build (27 neighbour chunk generations, light flood fill and greedy meshing), so the main render thread blocked on the lock every frame. `World.buildMesh` now copies a 34³ block margin and the cached light map under a short lock, computes light and mesh from an immutable `MeshSnapshot` without the lock, and runs on a background utility queue. The main thread only copies finished buffers to Metal (at most two chunks per frame).
- **Cheaper terrain generation.** Height, biome and raw height are cached per generator in thread-safe column dictionaries (capped at about 180k entries). Raw heights are sampled on a fixed 4-block lattice and interpolated bilinearly, so a 32×32 surface chunk needs roughly 10×10 raw samples instead of 40×40. Terrain shape stays deterministic for a seed.
- **Cheaper meshing and block lookups.** `BlockCatalog` exposes a contiguous array of lightweight `BlockTraits` for hot loops; only visible faces build a full `BlockDefinition` and atlas tile. The mesher scans 32³ once to find tight per-layer bounds and skips empty layers and non-cube loops when no custom shapes exist.
- **Optimized Debug builds.** Debug app builds use `SWIFT_OPTIMIZATION_LEVEL = -O` (with debug symbols) and the `LanternCore` package passes `-O` in Debug configuration too. The game's hot nested loops were unoptimized `-Onone` in the default Debug configuration used by Xcode Run.
- **Streaming budget.** At spawn only the visible surface chunk layer is requested, nearest chunk first. The layer above loads only when the player is within 6 blocks of its ceiling and the layer below only when within 3 blocks of its floor; only the four horizontal same-layer neighbours are generated for border culling instead of 27 neighbours. The HUD refresh was reduced from 12.5 Hz to 5 Hz, and a new world's engine is built on a background queue so the title screen does not freeze.

## Input

- **Touch**: on-screen joystick, drag-to-look area and hold/tap buttons (Jump, Sneak, Use, Glide, Mine, Run). Touch controls can be disabled.
- **Keyboard**: `GCKeyboard` covers hardware keyboards on iPad and Mac. Mac also gets a local `NSEvent` monitor for mouse-look, right-click use and scroll-wheel quick slots. Mouse capture is deliberately avoided so HUD buttons remain clickable.
- **Controller**: `GCController` extended gamepad support with wireless discovery started on launch.
- **No touch/mouse pointer lock**: on Mac the left mouse button is not used for mining because it would conflict with HUD clicks; hold F mines/attacks instead.

## Gameplay and data

- **Data-driven blocks, items and recipes.** `Tools/generate_data.py` writes `blocks.json`, `items.json` and `recipes.json` into the package resources. Block items are built into `ItemCatalog` at startup.
- **Crafting stations are proximity based.** `GameEngine.availableStations()` scans blocks within five blocks horizontally and a few blocks vertically for Workbench, Kiln, Forge and Anvil. Hand recipes need no station.
- **Creature pathfinding** uses a bounded grid A* search (max 220 nodes) with step-up/step-down and 0.9 s replan interval. Creatures stay on the surface height for simple movement and use the path waypoints for chasing.
- **Bosses** are single entities with three health-threshold phases, telegraphed wind-up (0.9 s), melee/ranged/AOE attacks, adds, and arena mechanics. The Hollow King and final phase of The Unlit extinguish arena lamps and become invulnerable until the player relights them with a torch or lantern using the Use action. The Unlit can only be awakened after beacons 2–5 are lit.
- **Farming** is tracked in `GameEngine.farming` as a per-crop timer rather than random block ticks, which makes growth deterministic per step and easy to save.
- **Saves** are versioned snapshots (`WorldSnapshot`, version 1) stored under Application Support/Lanternfall/Worlds as `.lfw` files. Only player-modified chunks are stored; each chunk's 16-bit block array is zlib-compressed. Player, inventory, unlocked recipes, time, weather, bosses, crops, explored map and achievements are stored as JSON.
- **Audio** is generated at runtime with an `AVAudioSourceNode`: an original slow four-chord background pad loop plus short additive/noise voices triggered from engine events (including a soft menu click). The chord loop (`MusicLoop` in `AudioSettings.swift`) changes chord every 8 seconds and wraps every 32 seconds. Music and sound effects have separate 0–1 volume sliders in the title Settings sheet and Pause menu, saved through `AudioSettingsStore` in UserDefaults (`lf.musicVolume`, `lf.sfxVolume`). The audio engine starts on the title screen and the background music keeps playing after returning to the title. No audio assets exist.
- **Remappable controls** live in `LanternCore` (`Controls.swift`): six touch button slots (`TouchSlot`) each hold a `TouchAction`; nine controller actions (`ControllerAction`) each hold a `ControllerButton`; a left-handed flag mirrors the touch layout. Assignment swaps two slots/actions so every function stays reachable. `ControlSettingsStore` saves JSON under `lf.controlSettings`. The app's HUD touch buttons and controller polling read this saved model; the `ControlRemapSheet` screen edits it from title Settings or the Pause menu.
- **App-level world lifecycle** lives in `WorldSession` (`WorldSession.swift`): the app creates, saves, quits to title, lists, deletes and reopens worlds through it. `GameModel` delegates its save/reopen path to `WorldSession`, so a core test can quit and reopen the exact same path on a temporary `SaveStore` directory without launching the app or Metal.

## Build and environment decisions

- **XcodeGen** keeps the Xcode project reproducible; the generated `Lanternfall.xcodeproj` is checked in.
- **Swift 5 language mode** avoids strict-concurrency friction with Metal/AVAudio callbacks and matches the deployment targets (iOS 18, macOS 14).
- **`-Xswiftc -disable-batch-mode`** is required for SwiftPM builds on this Intel Mac; default batch mode stalled for minutes.
- **Performance probe test.** `Tests/LanternCoreTests/PerfProbeTests.swift` is a non-UI diagnostic that prints chunk generation, light, mesh, engine init and per-frame CPU times. It runs with the normal core tests and is used to catch regressions without launching the app.
- **Simulator fallback during development**: the machine originally had only iOS 16.4 and iOS 26.3.1 runtimes. The iOS 18.5 simulator runtime was downloaded with `xcodebuild -downloadPlatform iOS -buildVersion 18.5` so the required iPhone 16 Pro / iOS 18 target can be used.
- **Mac build from CLI** passes `CODE_SIGNING_ALLOWED=NO CODE_SIGN_IDENTITY=""`; Xcode Run needs a selected development team.
