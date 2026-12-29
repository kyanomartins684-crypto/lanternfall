#!/usr/bin/env python3
"""Builds Android GameData.kt from the Mac LanternCore JSON resources (real data, no copies by hand)."""
import json, os, re, sys

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
SRC = os.path.join(ROOT, "Packages", "LanternCore", "Sources", "LanternCore", "Resources")
OUT = os.path.join(ROOT, "android", "app", "src", "main", "java", "com", "lanternfall", "game", "GameData.kt")

blocks = json.load(open(os.path.join(SRC, "blocks.json")))["blocks"]
items = json.load(open(os.path.join(SRC, "items.json")))["items"]
recipes = json.load(open(os.path.join(SRC, "recipes.json")))["recipes"]
B = {b["key"]: b for b in blocks}
I = {i["key"]: i for i in items}

# Ported block keys -> texture tiles in the Android atlas (8 x 5 tiles, tile ids below).
TILE = {
    "mossturf": (0, 1, 2), "goldturf": (12, 35, 2), "loam": (2, 2, 2), "clay": (2, 2, 2),
    "pebblebed": (9, 9, 9), "pale_sand": (4, 4, 4), "fen_mud": (11, 11, 11), "snowpack": (10, 10, 10),
    "rime_ice": (20, 20, 20), "slate": (3, 3, 3), "chalkstone": (21, 21, 21), "basalt": (22, 22, 22),
    "cinder_rock": (23, 23, 23), "deeprock": (24, 24, 24),
    "umbrellawood_log": (6, 5, 6), "fenwillow_log": (6, 5, 6), "frostpine_log": (6, 5, 6),
    "umbrellawood_leaves": (7, 7, 7), "fenwillow_leaves": (7, 7, 7), "frostpine_leaves": (7, 7, 7),
    "coal_ore": (14, 14, 14), "copper_ore": (15, 15, 15), "iron_ore": (16, 16, 16),
    "silver_ore": (17, 17, 17), "lumen_crystal": (18, 18, 18), "voidglass_ore": (19, 19, 19),
    "water": (13, 13, 13), "lava": (36, 36, 36), "umbrellawood_planks": (8, 8, 8),
    "cut_slate": (33, 33, 33), "slate_brick": (34, 34, 34), "glass": (31, 31, 31),
    "workbench": (27, 27, 27), "kiln": (28, 28, 28), "forge": (29, 29, 29), "anvil": (32, 32, 32),
    "storage_crate": (30, 30, 30), "torch": (25, 25, 25), "lantern": (26, 26, 26),
    "lumen_lamp": (31, 31, 31), "beacon": (31, 31, 31), "copper_block": (37, 37, 37),
    "iron_block": (38, 38, 38), "silver_block": (38, 38, 38), "voidglass_block": (39, 39, 39),
}
# Blocks rendered as leaves (not opaque so neighbouring faces still draw).
LEAF_KEYS = {"umbrellawood_leaves", "fenwillow_leaves", "frostpine_leaves"}
# Blocks that are not full opaque cubes for collision/rendering.
NON_SOLID = {"water", "lava", "torch", "lantern", "ladder", "umbrellawood_leaves", "fenwillow_leaves", "frostpine_leaves"}

ported_blocks = []
for b in blocks:
    if b["key"] in TILE:
        top, side, bottom = TILE[b["key"]]
        ported_blocks.append({
            "id": b["id"], "key": b["key"], "name": b["name"], "hardness": b["hardness"],
            "tool": b["tool"], "minTier": b["minTier"], "drop": b["drop"], "light": b["light"],
            "solid": b["key"] not in NON_SOLID, "gravity": b["gravity"], "liquid": b["liquid"],
            "opaque": b["key"] not in LEAF_KEYS and b["key"] not in {"water", "lava", "torch", "lantern"},
            "top": top, "side": side, "bottom": bottom,
        })
ported_ids = {b["id"] for b in ported_blocks}
block_keys = {b["key"] for b in ported_blocks}

# Tools: pick, axe, spade only (mines, chops, digs).
tool_keys = [i["key"] for i in items if i.get("kind") == "tool" and i.get("toolKind") in ("pick", "axe", "spade")
             and i["key"] == f'{i["toolKind"]}_{i["tierKey"]}']
base_items = ["stick", "fiber", "coal", "charcoal", "raw_copper", "raw_iron", "raw_silver", "lumen_shard",
              "voidglass_shard", "slate_shard", "copper_ingot", "iron_ingot", "silver_ingot"]
known = set("block:" + k for k in block_keys if B[k]["item"]) | set(tool_keys) | set(base_items)

kept_recipes = []
changed = True
while changed:
    changed = False
    for r in recipes:
        rid = r["id"]
        if any(k["id"] == rid for k in kept_recipes):
            continue
        ins = [x["item"] for x in r["inputs"]]
        out = r["output"]["item"]
        # Only blocks, mining tools (pick/axe/spade) and materials are part of the Android port.
        if not out.startswith("block:"):
            spec = I.get(out)
            if spec is None:
                continue
            if spec.get("kind") in ("weapon", "armor", "charm", "ammo", "throwable"):
                continue
            if spec.get("kind") == "tool" and spec.get("toolKind") not in ("pick", "axe", "spade"):
                continue
            if spec.get("kind") == "food" and out not in ("emberberry", "glowcap"):
                continue
        if all(x in known for x in ins) and (out.startswith("block:") or out in known or True):
            # Only keep recipes whose outputs are blocks we ported or real items in the item catalog.
            if out.startswith("block:") and out[len("block:"):] not in block_keys:
                continue
            if not out.startswith("block:") and out not in I:
                continue
            kept_recipes.append(r)
            if out not in known:
                known.add(out)
                changed = True

# Items referenced by kept recipes.
item_keys = []
for k in sorted(known):
    if k.startswith("block:"):
        if k[6:] in block_keys:
            item_keys.append(k)
        continue
    if k in I:
        item_keys.append(k)
    else:
        print("warn: unknown item key", k, file=sys.stderr)

def esc(s):
    return s.replace("\\", "\\\\").replace('"', '\\"').replace("$", "\\$")

lines = []
lines.append("package com.lanternfall.game")
lines.append("")
lines.append("// Generated by android/tools/gen_gamedata.py from the Mac LanternCore resources.")
lines.append("// Do not edit by hand; rerun the script after the Mac data changes.")
lines.append("object GameData {")
lines.append("    const val COLS = 8")
lines.append("    const val ROWS = 5")
lines.append("    const val TILE = 16")
lines.append("    const val ATLAS_W = COLS * TILE")
lines.append("    const val ATLAS_H = ROWS * TILE")
lines.append("")
lines.append("    data class BlockSpec(val id: Int, val key: String, val name: String, val hardness: Double, val tool: String, val minTier: Int, val drop: String, val light: Int, val solid: Boolean, val gravity: Boolean, val liquid: Boolean, val opaque: Boolean, val top: Int, val side: Int, val bottom: Int)")
lines.append("    data class ItemSpec(val key: String, val name: String, val kind: String, val stack: Int, val toolKind: String, val tier: Int, val durability: Int, val speed: Float, val blockId: Int)")
lines.append("    data class RecipeSpec(val id: String, val station: String, val inputs: Array<Pair<String, Int>>, val output: String, val count: Int)")
lines.append("")
lines.append("    val BLOCKS = arrayOf(")
for b in ported_blocks:
    lines.append('        BlockSpec(%d, "%s", "%s", %s, "%s", %d, "%s", %d, %s, %s, %s, %s, %d, %d, %d),' % (
        b["id"], esc(b["key"]), esc(b["name"]), repr(float(b["hardness"])), esc(b["tool"]), b["minTier"],
        esc(b["drop"]), b["light"], str(b["solid"]).lower(), str(b["gravity"]).lower(), str(b["liquid"]).lower(),
        str(b["opaque"]).lower(), b["top"], b["side"], b["bottom"]))
lines.append("    )")
lines.append("")
lines.append("    val ITEMS = arrayOf(")
for key in item_keys:
    if key.startswith("block:"):
        blk = B[key[6:]]
        lines.append('        ItemSpec("%s", "%s", "block", 64, "", 0, 0, 0f, %d),' % (
            esc(key), esc(blk["name"]), blk["id"]))
    else:
        it = I[key]
        lines.append('        ItemSpec("%s", "%s", "%s", %d, "%s", %d, %d, %sf, -1),' % (
            esc(key), esc(it["name"]), esc(it.get("kind", "material")), it.get("stack", 64),
            esc(it.get("toolKind", "") or ""), it.get("tier", 0) or 0, it.get("durability", 0) or 0,
            repr(float(it.get("speed", 0) or 0))))
lines.append("    )")
lines.append("")
lines.append("    val RECIPES = arrayOf(")
for r in kept_recipes:
    ins = ", ".join('"%s" to %d' % (esc(x["item"]), x["count"]) for x in r["inputs"])
    lines.append('        RecipeSpec("%s", "%s", arrayOf(%s), "%s", %d),' % (
        esc(r["id"]), esc(r["station"]), ins, esc(r["output"]["item"]), r["output"]["count"]))
lines.append("    )")
lines.append("}")
open(OUT, "w").write("\n".join(lines) + "\n")
print("blocks=%d items=%d recipes=%d tools=%d" % (len(ported_blocks), len(item_keys), len(kept_recipes), len(tool_keys)))
print("stations:", {s: sum(1 for r in kept_recipes if r["station"] == s) for s in sorted({r["station"] for r in kept_recipes})})
for r in kept_recipes[:14]:
    print(" recipe", r["id"], r["station"], [(x["item"], x["count"]) for x in r["inputs"]], "->", r["output"])
