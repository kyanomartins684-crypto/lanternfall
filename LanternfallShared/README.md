# Lanternfall shared data

One data set, two games:

- `LanternfallGodot/` reads this folder with Godot 4 for Android (lead version).
- The Swift/Metal Lanternfall Xcode project reads the same folder for iPhone, iPad and Mac.

Both versions must read these files at runtime or copy them unchanged into their bundle. Do not edit the JSON by hand; edit `tools/build_shared_data.py` and run it again.

## Files

| File | Count | Contents |
| --- | --- | --- |
| `data/blocks.json` | 198 | Every block: official name, key, use, 5 colours, texture note, hardness, best tool, stack, flags, light, drops, how to get, feedback. |
| `data/items.json` | 167 | Every item: official name, key, category, tier, use, 5 colours, texture note, stack, held note, how to get. |
| `data/recipes.json` | 260 | Every craft, smelt, cook, brew, loom and rune altar recipe. |
| `data/mobs.json` | 21 | Every mob: model parts, colours, health, speed, damage, sight, states, drops, animation, special rules. |
| `data/biomes.json` | 8 | Every biome: height, temperature, moisture, surface, trees, plants, features, structures, spawns, music, fog. Also 2 realms (Lumen Deeps, Aether Sky). |

## Keys and references

- `key` is the permanent id (snake_case). Use it in code, saves and tests. `name` is the only display name.
- A block key can be an item in an inventory (placeable things). A recipe input or output is a `key` from `blocks.json` or `items.json`.
- Mob drops and block drops refer to item keys.
- Counts are checked by the build script. If a count changes, both games must be updated.

## Building

```
/usr/bin/python3 tools/build_shared_data.py
```

The script reads the design brief attachment, applies the Lanternfall names, builds the recipes, validates counts and key references, writes the five JSON files and rewrites `CHECKLIST.md`.
