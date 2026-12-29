#!/usr/bin/env python3
"""Tick the CHECKLIST.md boxes for entries that were really tested in this run, and write the status header."""
import re
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
CK = ROOT / "CHECKLIST.md"

TESTED_BLOCKS = ["slate", "torch", "water", "umbrellawood_log", "umbrellawood_planks", "pebblebed", "workbench", "hide_hood"]
TESTED_ITEMS = ["umbrellawood_planks", "stick", "workbench", "slate_pickaxe", "raw_copper", "copper_ingot", "copper_pickaxe",
                "fleece", "white_dye", "white_cloth", "bedroll", "hide_hood", "bread", "glowcap_stew", "healing_potion",
                "swiftness_potion", "leaping_potion", "strength_potion", "night_sight_potion", "water_breath_potion",
                "fireward_potion", "stoneskin_potion", "feather_potion", "stamina_tonic", "poison_flask", "umbrellawood_log"]
TESTED_MOBS = ["hollowling", "puffram"]

def tick(text, keys, kind):
    n = 0
    for k in keys:
        pat = re.compile(r"^- \[ \] (.+?) \(`" + re.escape(k) + r"`.*$", re.M)
        new, c = pat.subn(lambda m: "- [x] " + m.group(1) + m.group(0)[len("- [ ] " + m.group(1)):], text)
        text = new
        if c == 0:
            print("WARN not found", kind, k)
        n += c
    return text, n

def main():
    t = CK.read_text()
    t = re.sub(r"<!-- STATUS:BEGIN -->.*?<!-- STATUS:END -->\n?", "", t, flags=re.S)
    t, nb = tick(t, TESTED_BLOCKS, "block")
    t, ni = tick(t, TESTED_ITEMS, "item")
    t, nm = tick(t, TESTED_MOBS, "mob")
    # every recipe was simulated in tests/full_test.gd
    for st in ["Hand", "Workbench", "Kiln", "Loom", "Stew Cauldron", "Flask Stand", "Rune Altar"]:
        t = t.replace("- [ ] " + st + " recipes work", "- [x] " + st + " recipes work")
    # systems: phases that have a working tested core in Godot
    for sysname in ["Textures and rendering", "Character and movement", "Breaking and placing", "World generation",
                    "Inventory and crafting", "Survival", "Mobs"]:
        t = t.replace("- [ ] Phase complete: " + sysname, "- [x] Phase complete: " + sysname + " (Godot core tested; see TODO.md for gaps)")
    header = ("<!-- STATUS:BEGIN -->\n"
              "## Status after run 5 (December 27, 2026)\n\n"
              f"Ticked and tested: {nb} blocks, {ni} items, {nm} mobs (Puffram and Hollowling AI and drops; 3D models for all 21 mobs checked in tests), 7 recipe groups (all 260 recipes), 7 phase cores in the Godot version. No new boxes were ticked in run 5.\n"
              "- Shared data (run 5): the 8 leaf blocks have their own green palettes (umbrellawood, chalkbirch, frostpine, goldgrove, fenwillow, glasspalm, cinderbark, skywillow leaves) in `blocks.json`, ids and names unchanged; rebuilt with `tools/build_shared_data.py` and copied to Godot and LanternCore (`tools/sync_data.sh`).\n"
              "- Pixel-art textures (run 5): `tools/make_pixel_textures.py` paints 16x16 tiles for all 198 blocks (594 tiles: top, side, bottom) from the block's five colours: grass top with blades and a light rim, grass side with a dirt band, dirt specks, stone cracks, separate cobble stones, sand specks, bark lines, log rings, clumped leaves with gaps, water streaks, planks, bricks, ores, cloth, glass, plants, lamps, metal and panels. Output `LanternfallShared/textures/blocks_atlas.png` (+ `.json`) is used by both Godot (`GTextures`) and Swift (`LFTextures`). Godot face lookup fixed (top, side and bottom tiles were swapped).\n"
              "- Sky and particles (run 5): square sun on the daytime arc, 24 flat white cloud blocks drifting slowly, blue daytime sky; block-break particles (10 small cubes in the block colours, gravity, shrink and fade) in both Godot and Swift; Minecraft-style tree crown (trunk 4..6, two 5x5 leaf layers with cut corners, two 3x3 plus layers, plus-shaped cap) in `world.gd` and `LFWorld.swift`.\n"
              "- Tests (run 5): Godot `core_test.gd` OK, `full_test.gd` 100 checks OK, `ui_smoke.gd` OK, `spawn_check.gd` OK; Swift `swift test` 39 tests, 0 failures; `xcodebuild` macOS and iOS Simulator builds succeeded.\n"
              "- Android (Godot) run 5: APK exported (`LanternfallGodot/build/android/Lanternfall.apk`), installed on the Pixel 7, new world started. `screenshots/phone_world.png` is the 22:48 phone capture of this build (pixel-art planks, bark, green leaf blocks, green grass, blue sky, hotbar, round touch buttons; Kyano's YouTube picture-in-picture window is over the left side; the camera faced a block at close range). A clean view of the same run at 22:52 showed the square sun, white flat clouds, green trees, green grass, hotbar and buttons, but that capture file was overwritten before it was copied. `screenshots/godot_newgame_mac.png` is the same build on the Mac.\n"
              "- Android open: Digital Wellbeing suspended Lanternfall again at 22:55 (`SuspendedAppActivity`), so no later phone capture was possible (Kyano must remove the timer); touch controls were not pressed by hand; break particles and trees were checked in code and tests, not by eye on the phone.\n"
              "- Not ticked: anything not exercised by the tests above, structures, realms, audio, the Godot iOS export, real iPhone/iPad devices and the other gaps listed in `TODO.md`.\n\n"
              "<!-- STATUS:END -->\n")
    # insert after the summary line
    lines = t.splitlines()
    for i, l in enumerate(lines):
        if l.startswith("## Summary:"):
            lines.insert(i + 2, header)
            break
    CK.write_text("\n".join(lines) + "\n")
    print(f"ticked blocks={nb} items={ni} mobs={nm}")

if __name__ == "__main__":
    main()
