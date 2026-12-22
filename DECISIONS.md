# Lanternfall Decisions

## Engine and rendering

- **No SceneKit.** The original brief forbids SceneKit and third-party libraries, so the app uses Metal directly through MetalKit. The earlier Swift Playgrounds prototype used SceneKit; it was kept only as a reference for a small crafting/first-night loop and was not copied into the project.
- **Infinite world, streamed chunks.** The world is not a finite box. Chunks are 32×32×32 columns, height 192 (six vertical chunks). Chunks are generated deterministically from the seed on demand and streamed in a radius around the player. Generation is order-independent.
- **Pure Swift package for core logic.** `LanternCore` holds world generation, chunk meshing, lighting, engine simulation, inventory, crafting, saves and texture painting. It imports only Foundation and simd, so it is unit-testable without a simulator.
- **Greedy mesher with custom shapes.** The mesher emits packed 20-byte vertices, per-vertex AO, sky/block light and animated fluid frames. Custom shapes (cross plants, slabs, stairs, fences, doors, traps, ladders, small fixtures, wires, liquids) use dedicated geometry.
- **Runtime texture atlas.** 16×16 pixel art tiles are painted procedurally into a single RGBA atlas (512 tiles maximum, 32 columns, 2-pixel padding, PNG export for tests). There are no image files in the project.
- **Box-based creature and item visuals.** Creatures, villagers, bosses, clouds and the sun/moon crystal are drawn with coloured boxes in a second Metal pipeline. This keeps the game asset-free and readable at voxel scale.
- **Flood-fill lighting.** `LightEngine` runs a 34³ local flood fill with a one-block border: sky columns scan down to the first opaque block, then block-light and sky-light BFS spread with attenuation. `World.setBlock` invalidates neighbouring chunk light caches and queues affected chunks for remeshing.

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
- **Audio** is generated at runtime with an `AVAudioSourceNode`: a quiet evolving pad plus short additive/noise voices triggered from engine events. No audio assets exist.

## Build and environment decisions

- **XcodeGen** keeps the Xcode project reproducible; the generated `Lanternfall.xcodeproj` is checked in.
- **Swift 5 language mode** avoids strict-concurrency friction with Metal/AVAudio callbacks and matches the deployment targets (iOS 18, macOS 14).
- **`-Xswiftc -disable-batch-mode`** is required for SwiftPM builds on this Intel Mac; default batch mode stalled for minutes.
- **Simulator fallback during development**: the machine originally had only iOS 16.4 and iOS 26.3.1 runtimes. The iOS 18.5 simulator runtime was downloaded with `xcodebuild -downloadPlatform iOS -buildVersion 18.5` so the required iPhone 16 Pro / iOS 18 target can be used.
- **Mac build from CLI** passes `CODE_SIGNING_ALLOWED=NO CODE_SIGN_IDENTITY=""`; Xcode Run needs a selected development team.
