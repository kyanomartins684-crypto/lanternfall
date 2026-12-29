#!/usr/bin/env python3
"""Build the Lanternfall shared data files from the design brief.

Reads the brief text (blocks, items, mobs tables) and writes:
  LanternfallShared/data/blocks.json
  LanternfallShared/data/items.json
  LanternfallShared/data/recipes.json
  LanternfallShared/data/mobs.json
  LanternfallShared/data/biomes.json
  CHECKLIST.md
Every prompt entry is kept and renamed to its one official Lanternfall name.
"""
import json
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
SRC = Path(sys.argv[1]) if len(sys.argv) > 1 else ROOT / ".cloud-attachments" / "fdecbbe67f1af4135482e4828f62f995957693eb823f19b157b7abcd80f05d98.txt"
OUT = ROOT / "LanternfallShared" / "data"
DATA_VERSION = 1


def slug(name):
    s = name.lower().replace("&", " and ")
    s = re.sub(r"[^a-z0-9]+", "_", s).strip("_")
    return s


# ---------------------------------------------------------------------------
# 1. Rename maps: prompt name -> official Lanternfall name
# ---------------------------------------------------------------------------
WOOD = {
    "Oakwild": "Umbrellawood",
    "Birchlight": "Chalkbirch",
    "Frostpine": "Frostpine",
    "Junglewood": "Goldgrove",
    "Mirewood": "Fenwillow",
    "Dunepalm": "Glasspalm",
    "Cindertree": "Cinderbark",
    "Cloudwillow": "Skywillow",
}
WOOD_PARTS = ["Log", "Planks", "Leaves", "Sapling", "Stairs", "Slab", "Door", "Fence"]

CLOTH = {
    "White": "White", "Black": "Slate", "Red": "Rose", "Orange": "Amber",
    "Yellow": "Gold", "Lime": "Moss", "Green": "Fern", "Cyan": "Teal",
    "Blue": "Tide", "Purple": "Violet", "Pink": "Blossom", "Brown": "Sand",
}

FAMILIES = {
    "Greystone": {"Polished": "Cut Slate", "Bricks": "Slate Bricks", "Stairs": "Slate Stairs", "Slab": "Slate Slab", "Wall": "Slate Wall"},
    "Deeprock": {"Polished": "Cut Deeprock", "Bricks": "Deeprock Bricks", "Stairs": "Deeprock Stairs", "Slab": "Deeprock Slab", "Wall": "Deeprock Wall"},
    "Sandstone": {"Polished": "Cut Pale Sandstone", "Bricks": "Pale Sandstone Bricks", "Stairs": "Pale Sandstone Stairs", "Slab": "Pale Sandstone Slab", "Wall": "Pale Sandstone Wall"},
    "Marble": {"Polished": "Cut Chalkstone", "Bricks": "Chalkstone Bricks", "Stairs": "Chalkstone Stairs", "Slab": "Chalkstone Slab", "Wall": "Chalkstone Wall"},
    "Basalt": {"Polished": "Cut Basalt", "Bricks": "Basalt Bricks", "Stairs": "Basalt Stairs", "Slab": "Basalt Slab", "Wall": "Basalt Wall"},
    "Crystalrock": {"Polished": "Cut Lumenrock", "Bricks": "Lumenrock Bricks", "Stairs": "Lumenrock Stairs", "Slab": "Lumenrock Slab", "Wall": "Lumenrock Wall"},
}

BLOCK_BASE = {
    "Meadow Turf": "Mossturf",
    "Loam": "Loam",
    "Tilled Loam": "Tilled Loam",
    "Trail Earth": "Trail Earth",
    "Greystone": "Slate",
    "Rubble": "Pebblebed",
    "Mossy Rubble": "Mossy Pebblebed",
    "Deeprock": "Deeprock",
    "Bedstone": "Understone",
    "Dune Sand": "Pale Sand",
    "Red Sand": "Rust Sand",
    "Gravel Bed": "Gravelbed",
    "River Clay": "Clay",
    "Bog Mud": "Fen Mud",
    "Fresh Snow": "Snowpack",
    "Pack Ice": "Rime Ice",
    "Water": "Water",
    "Lava": "Lava",
    "Obsidite": "Voidglass",
    "Ashrock": "Basalt",
    "Ember Crust": "Cinder Rock",
    "Cactus": "Emberthorn",
    "Reeds": "Reedstalk",
    "Tall Grass": "Tall Grass",
    "Sunpetal": "Sunbloom",
    "Rosebell": "Emberbell",
    "Skyflower": "Skybell",
    "Glowcap": "Glowcap",
    "Browncap": "Russcap",
    "Lily Pad": "Fenlily",
    "Vine Curtain": "Hanging Vines",
    "Cobweb": "Silkweb",
    "Crystal Soil": "Lumen Soil",
    "Prism Cluster": "Lumen Crystal",
    "Cloud Block": "Cloudstone",
    "Skyturf": "Aether Turf",
    "Starstone": "Starstone",
    "Sandstone": "Pale Sandstone",
    "Crystalrock": "Lumenrock",
    # ores
    "Coal Ore": "Coal Ore",
    "Copper Ore": "Copper Ore",
    "Iron Ore": "Iron Ore",
    "Silver Ore": "Silver Ore",
    "Gold Ore": "Gold Ore",
    "Sapphire Ore": "Azurite Ore",
    "Ruby Ore": "Garnet Ore",
    "Emberite Ore": "Cinderite Ore",
    "Aetherite Ore": "Lumen Ore",
    # storage blocks
    "Copper Block": "Copper Block",
    "Iron Block": "Iron Block",
    "Silver Block": "Silver Block",
    "Gold Block": "Gold Block",
    "Sapphire Block": "Azurite Block",
    "Ruby Block": "Garnet Block",
    # stations and utility
    "Workbench": "Workbench",
    "Kiln": "Kiln",
    "Anvil": "Anvil",
    "Storage Chest": "Storage Crate",
    "Bedroll": "Bedroll",
    "Cauldron Pot": "Stew Cauldron",
    "Brewing Stand": "Flask Stand",
    "Rune Table": "Rune Altar",
    "Loom": "Loom",
    "Torch": "Torch",
    "Lantern": "Lantern",
    "Ladder": "Ladder",
    "Sign": "Sign",
    "Bookshelf": "Bookcase",
    "Clear Glass": "Glass",
    "Hay Bale": "Hay Bale",
    "Blast Keg": "Blast Keg",
    "Rail": "Rail",
    "Booster Rail": "Booster Rail",
    "Spark Wire": "Copper Wire",
    "Lever": "Lever",
    "Push Button": "Push Button",
    "Pressure Plate": "Pressure Plate",
    "Piston Arm": "Piston",
    "Spark Lamp": "Lumen Lamp",
    "Timer Box": "Timer Box",
    "Sky Portal Core": "Aether Portal Core",
    "Deep Portal Core": "Lumen Portal Core",
}

TOOL_TIER = {"Wooden": "Wooden", "Stone": "Slate", "Copper": "Copper", "Iron": "Iron", "Sapphire": "Azurite", "Aether": "Lumen"}
ARMOR_TIER = {"Hide": "Hide", "Copper": "Copper", "Iron": "Iron", "Silver": "Silver", "Sapphire": "Azurite", "Aether": "Lumen"}
ARMOR_PIECE = {"Helm": "Hood", "Chestguard": "Coat", "Leggings": "Leggings", "Boots": "Boots"}
TOOL_KINDS = ["Pickaxe", "Axe", "Shovel", "Hoe", "Sword", "Spear"]

ITEM_BASE = {
    "Copper Ingot": "Copper Ingot", "Iron Ingot": "Iron Ingot", "Silver Ingot": "Silver Ingot", "Gold Ingot": "Gold Ingot",
    "Coal": "Coal", "Raw Copper": "Raw Copper", "Raw Iron": "Raw Iron", "Raw Silver": "Raw Silver", "Raw Gold": "Raw Gold",
    "Sapphire": "Azurite", "Ruby": "Garnet", "Emberite": "Cinderite", "Aether Crystal": "Lumen Shard",
    "Stick": "Stick", "Flint": "Flint", "Clay Lump": "Clay Ball", "Brick": "Brick", "Thread": "Thread",
    "Hide": "Hide", "Fleece": "Fleece", "Feather": "Feather", "Bone": "Bone", "Bone Meal": "Bone Meal",
    "Slime Gel": "Slime Gel", "Venom Sac": "Venom Sac", "Ember Core": "Ember Core", "Prism Shard": "Lumen Prism",
    "Sky Plume": "Sky Plume",
    "Boss Sigil of Roots": "Root Sigil", "Boss Sigil of Frost": "Frost Sigil", "Boss Sigil of Stars": "Star Sigil",
    "Meadow Seeds": "Meadow Seeds", "Wheat": "Moonwheat", "Bread": "Bread", "Carrot": "Sunroot", "Potato": "Potato",
    "Baked Potato": "Baked Potato", "Redbeet": "Emberbeet", "Pumpkin": "Pumpkin", "Pumpkin Pie": "Pumpkin Pie",
    "Melon Slice": "Dewmelon Slice", "Sweetberry": "Amberberry", "Apple": "Apple", "Honey": "Honey", "Sugar": "Sugar",
    "Egg": "Egg", "Milk Flask": "Milk Flask", "Cheese": "Cheese",
    "Raw Meat": "Raw Meat", "Roast Meat": "Roast Meat", "Raw Fowl": "Raw Fowl", "Roast Fowl": "Roast Fowl",
    "River Fish": "Glimmerfish", "Cooked Fish": "Cooked Glimmerfish", "Glow Eel": "Glow Eel",
    "Mushroom Stew": "Glowcap Stew", "Garden Stew": "Garden Stew", "Cookie": "Cookie", "Empty Flask": "Empty Flask",
    "Healing Potion": "Healing Potion", "Swiftness Potion": "Swiftness Potion", "Leaping Potion": "Leaping Potion",
    "Strength Potion": "Strength Potion", "Night Sight Potion": "Night Sight Potion",
    "Water Breath Potion": "Water Breath Potion", "Fireward Potion": "Fireward Potion",
    "Stoneskin Potion": "Stoneskin Potion", "Feather Potion": "Feather Potion", "Poison Flask": "Poison Flask",
    "Stamina Tonic": "Stamina Tonic",
    "Bow": "Bow", "Arrow": "Arrow", "Fire Arrow": "Fire Arrow", "Shield": "Shield", "Fishing Rod": "Fishing Rod",
    "Water Pail": "Water Pail", "Lava Pail": "Lava Pail", "Empty Pail": "Empty Pail", "Fire Striker": "Fire Striker",
    "Shears": "Shears", "Compass": "Compass", "Clock": "Clock", "Map": "Map", "Spyglass": "Spyglass",
    "Paper": "Paper", "Book": "Book", "Saddle": "Saddle", "Lead Rope": "Lead Rope", "Name Tag": "Name Tag",
    "Boat": "Boat", "Rail Cart": "Rail Cart", "Glider Wings": "Glider Wings", "Grapple Hook": "Grapple Hook",
    "Snowball": "Snowball", "Star Blade": "Starfall Blade",
}


def rename_block(n):
    if n in BLOCK_BASE:
        return BLOCK_BASE[n]
    for pre, lf in WOOD.items():
        if n.startswith(pre + " "):
            part = n[len(pre) + 1:]
            if part in WOOD_PARTS:
                return lf + " " + part
    for pre, table in FAMILIES.items():
        if n.startswith(pre + " "):
            part = n[len(pre) + 1:]
            if part in table:
                return table[part]
    m = re.match(r"^(White|Black|Red|Orange|Yellow|Lime|Green|Cyan|Blue|Purple|Pink|Brown) (Cloth|Glass)$", n)
    if m:
        return CLOTH[m.group(1)] + " " + m.group(2)
    raise KeyError("no block rename for: " + n)


def rename_item(n):
    m = re.match(r"^(White|Black|Red|Orange|Yellow|Lime|Green|Cyan|Blue|Purple|Pink|Brown) Dye$", n)
    if m:
        return CLOTH[m.group(1)] + " Dye"
    for tier, lf in TOOL_TIER.items():
        for kind in TOOL_KINDS:
            if n == tier + " " + kind:
                return lf + " " + kind
    for tier, lf in ARMOR_TIER.items():
        for piece, lpiece in ARMOR_PIECE.items():
            if n == tier + " " + piece:
                return lf + " " + lpiece
    if n in ITEM_BASE:
        return ITEM_BASE[n]
    raise KeyError("no item rename for: " + n)


# ---------------------------------------------------------------------------
# 2. Parse the brief
# ---------------------------------------------------------------------------
def entries(section_text):
    return re.split(r"^### ", section_text, flags=re.M)[1:]


def parse_entry(chunk):
    lines = chunk.strip().splitlines()
    d = {"prompt_name": lines[0].strip()}
    for line in lines[1:]:
        if line.startswith("- ") and ": " in line:
            k, v = line[2:].split(": ", 1)
            d[k.strip().lower()] = v.strip()
    return d


def parse_colours(text):
    out = {}
    for k, v in re.findall(r"(main|shadow|deep shadow|light|highlight) (#[0-9A-Fa-f]{6})", text):
        out[k.replace(" ", "_")] = v.upper()
    for k in ("main", "shadow", "deep_shadow", "light", "highlight"):
        if k not in out:
            raise ValueError("missing colour " + k + " in " + text)
    return out


MAX_STACK = 64


def load_brief():
    text = SRC.read_text()
    b = text[text.index("## Blocks (198)"):text.index("## Items (167)")]
    i = text[text.index("## Items (167)"):text.index("## Mobs")]
    m = text[text.index("## Mobs"):text.index("## How to work")]
    blocks = [parse_entry(e) for e in entries(b)]
    items = [parse_entry(e) for e in entries(i)]
    mob_lines = []
    for line in m.splitlines():
        if "|" in line and not line.startswith("Format:"):
            cols = [c.strip() for c in line.split("|")]
            if len(cols) >= 7:
                mob_lines.append(cols)
    return blocks, items, mob_lines


# ---------------------------------------------------------------------------
# 3. Blocks
# ---------------------------------------------------------------------------
LIQUID = {"water", "lava"}
GRAVITY = {"pale_sand", "rust_sand", "gravelbed"}
NON_SOLID = {"water", "lava", "reedstalk", "tall_grass", "sunbloom", "emberbell", "skybell", "glowcap", "russcap",
             "fenlily", "hanging_vines", "silkweb", "torch", "ladder", "sign", "lever", "push_button",
             "pressure_plate", "copper_wire", "rail", "booster_rail"}
LIGHT = {"torch": 14, "lantern": 15, "lumen_lamp": 15, "glowcap": 6, "lumen_crystal": 10, "lumen_ore": 5,
         "lumen_soil": 3, "starstone": 8, "lava": 15, "cinder_rock": 2, "ember_crust": 4, "cinderbark_log": 2,
         "cinderbark_planks": 1, "aether_portal_core": 11, "lumen_portal_core": 11, "cut_lumenrock": 2,
         "lumenrock": 2, "lumenrock_bricks": 2, "lumenrock_stairs": 2, "lumenrock_slab": 2, "lumenrock_wall": 2}

TOOL_WORD = {"Shovel": "shovel", "Pickaxe": "pickaxe", "Axe": "axe", "Any": "any", "None": "none"}

ORE_DROPS = {
    "coal_ore": ("coal", 1), "copper_ore": ("raw_copper", 1), "iron_ore": ("raw_iron", 1),
    "silver_ore": ("raw_silver", 1), "gold_ore": ("raw_gold", 1), "azurite_ore": ("azurite", 1),
    "garnet_ore": ("garnet", 1), "cinderite_ore": ("cinderite", 1), "lumen_ore": ("lumen_shard", 1),
}
LEAF_EXTRA = {"umbrellawood_leaves": ("apple", 0.05), "goldgrove_leaves": ("amberberry", 0.05)}

# Leaves get their own green palettes (real foliage shades, not the wood-brown of the logs).
# Keys and names stay the same; only the five colours change.
LEAF_PALETTE = {
    "umbrellawood_leaves": {"main": "#3E8F2E", "shadow": "#2A6B20", "deep_shadow": "#1F4A18", "light": "#57B33C", "highlight": "#7AD150"},
    "chalkbirch_leaves": {"main": "#6FA83C", "shadow": "#57852E", "deep_shadow": "#3F6422", "light": "#8CC44E", "highlight": "#AEDB6B"},
    "frostpine_leaves": {"main": "#2F5D3A", "shadow": "#23492E", "deep_shadow": "#183322", "light": "#3F744B", "highlight": "#5A9263"},
    "goldgrove_leaves": {"main": "#2E8B2A", "shadow": "#236F21", "deep_shadow": "#194F18", "light": "#44A93C", "highlight": "#63C455"},
    "fenwillow_leaves": {"main": "#5B7A37", "shadow": "#48622C", "deep_shadow": "#344920", "light": "#6F9046", "highlight": "#88A95A"},
    "glasspalm_leaves": {"main": "#7FA43F", "shadow": "#648432", "deep_shadow": "#4A6325", "light": "#9BC257", "highlight": "#B8DA73"},
    "cinderbark_leaves": {"main": "#4F5F35", "shadow": "#3E4B2A", "deep_shadow": "#2D3720", "light": "#617442", "highlight": "#748A50"},
    "skywillow_leaves": {"main": "#7FA68F", "shadow": "#678A76", "deep_shadow": "#4E6C5C", "light": "#98C0A8", "highlight": "#B4D9C2"},
}


def block_category(key, name):
    if key in ("water", "lava"):
        return "liquid"
    if key.endswith("_log"):
        return "wood"
    if key.endswith("_planks"):
        return "wood"
    for suff in ("_stairs", "_slab", "_door", "_fence"):
        if key.endswith(suff) and (key.split("_")[0] in [w.lower() for w in WOOD.values()]):
            return "wood"
    if key.endswith("_leaves") or key.endswith("_sapling"):
        return "plant"
    if key in ("emberthorn", "reedstalk", "tall_grass", "sunbloom", "emberbell", "skybell", "glowcap", "russcap",
               "fenlily", "hanging_vines", "silkweb"):
        return "plant"
    if key.endswith("_ore"):
        return "ore"
    if re.search(r"_(polished|cut_.*)$", key) or any(key.endswith(s) for s in ("_bricks", "_stairs", "_slab", "_wall")) and not key.startswith(tuple(w.lower() for w in WOOD.values())):
        return "stone"
    if key in ("slate", "pebblebed", "mossy_pebblebed", "deeprock", "understone", "basalt", "chalkstone", "pale_sandstone", "lumenrock", "cut_slate"):
        return "stone"
    if key in ("copper_block", "iron_block", "silver_block", "gold_block", "azurite_block", "garnet_block"):
        return "metal_block"
    if key in ("workbench", "kiln", "anvil", "storage_crate", "bedroll", "stew_cauldron", "flask_stand", "rune_altar", "loom", "bookcase", "hay_bale", "blast_keg"):
        return "station"
    if key in ("torch", "lantern", "lumen_lamp", "lumen_crystal"):
        return "light"
    if key in ("ladder", "sign", "rail", "booster_rail", "copper_wire", "lever", "push_button", "pressure_plate", "piston", "timer_box"):
        return "mechanism"
    if key in ("aether_portal_core", "lumen_portal_core"):
        return "portal"
    if key.endswith("_cloth"):
        return "cloth"
    if key == "glass" or key.endswith("_glass"):
        return "glass"
    return "terrain"


def block_flags(key):
    solid = key not in NON_SOLID and not key.endswith("_sapling")
    transparent = (not solid) or key == "glass" or key.endswith("_glass") or key.endswith("_leaves") or key in ("lumen_crystal", "rime_ice")
    return solid, transparent


def block_drops(key):
    drops = []
    if key in LIQUID or key == "understone":
        return drops
    if key in ORE_DROPS:
        item, n = ORE_DROPS[key]
        drops.append({"item": item, "count": n, "chance": 1.0})
        return drops
    if key == "clay":
        return [{"item": "clay_ball", "count": 4, "chance": 1.0}]
    if key == "gravelbed":
        return [{"item": "gravelbed", "count": 1, "chance": 1.0}, {"item": "flint", "count": 1, "chance": 0.1}]
    if key == "snowpack":
        return [{"item": "snowball", "count": 4, "chance": 1.0}]
    if key == "lumen_crystal":
        return [{"item": "lumen_prism", "count": 1, "chance": 1.0}]
    if key == "silkweb":
        return [{"item": "thread", "count": 1, "chance": 1.0}]
    if key.endswith("_leaves"):
        pre = key[:-len("_leaves")]
        drops.append({"item": pre + "_sapling", "count": 1, "chance": 0.05})
        if key in LEAF_EXTRA:
            item, ch = LEAF_EXTRA[key]
            drops.append({"item": item, "count": 1, "chance": ch})
        return drops
    if key.endswith("_sapling"):
        return drops
    if key in ("tall_grass", "sunbloom", "emberbell", "skybell", "hanging_vines"):
        return [{"item": key, "count": 1, "chance": 1.0}, {"item": "meadow_seeds", "count": 1, "chance": 1.0}]
    if key in NON_SOLID and key != "ladder":
        return [{"item": key, "count": 1, "chance": 1.0}]
    return [{"item": key, "count": 1, "chance": 1.0}]


# ---------------------------------------------------------------------------
# 4. Recipes
# ---------------------------------------------------------------------------
RECIPES = []
STATION_LABEL = {"hand": "Hand", "workbench": "Workbench", "kiln": "Kiln", "anvil": "Anvil", "loom": "Loom",
                 "stew_cauldron": "Stew Cauldron", "flask_stand": "Flask Stand", "rune_altar": "Rune Altar"}
KIND_BY_STATION = {"hand": "craft", "workbench": "craft", "anvil": "craft", "loom": "loom",
                   "flask_stand": "brew", "rune_altar": "enchant"}


def add(out, count, station, inputs, kind=None, note=None):
    if kind is None:
        kind = KIND_BY_STATION.get(station, "craft")
    r = {"output": out, "count": count, "station": station, "kind": kind,
         "inputs": [{"item": k, "count": n} for k, n in inputs]}
    if note:
        r["note"] = note
    RECIPES.append(r)


BK = lambda prompt_name: slug(rename_block(prompt_name))
IK = lambda prompt_name: slug(rename_item(prompt_name))


def build_recipes():
    R = RECIPES
    # --- wood families (8) ---
    for lf in WOOD.values():
        p = slug(lf)
        add(p + "_planks", 4, "hand", [(p + "_log", 1)])
        add(p + "_stairs", 4, "workbench", [(p + "_planks", 6)])
        add(p + "_slab", 6, "workbench", [(p + "_planks", 3)])
        add(p + "_door", 3, "workbench", [(p + "_planks", 6)])
        add(p + "_fence", 3, "workbench", [(p + "_planks", 4), ("stick", 2)])

    # --- stone families (6) ---
    def stone_set(prompt_pre, cut_inputs, note=None):
        pol = BK(prompt_pre + " Polished")
        br = BK(prompt_pre + " Bricks")
        st = BK(prompt_pre + " Stairs")
        sl = BK(prompt_pre + " Slab")
        wa = BK(prompt_pre + " Wall")
        add(pol, 4, "workbench", cut_inputs, note=note)
        add(br, 4, "workbench", [(pol, 4)])
        add(st, 4, "workbench", [(pol, 6)])
        add(sl, 6, "workbench", [(pol, 3)])
        add(wa, 6, "workbench", [(pol, 6)])

    # Greystone, Deeprock and Basalt have natural base blocks in the brief.
    # Marble, Sandstone and Crystalrock do not, so their cut blocks are made from listed materials.
    stone_set("Greystone", [("slate", 4)])
    stone_set("Deeprock", [("deeprock", 4)])
    stone_set("Sandstone", [("pale_sand", 4)], note="Pressed and cut from Pale Sand.")
    stone_set("Marble", [("brick", 4), ("bone_meal", 1)], note="Cut from Brick and Bone Meal lime.")
    stone_set("Basalt", [("basalt", 4)])
    stone_set("Crystalrock", [("deeprock", 4), ("lumen_prism", 1)], note="Cut from Deeprock with a Lumen Prism.")

    # --- metal and gem storage blocks ---
    for block_key, mat, n in [("copper_block", "copper_ingot", 9), ("iron_block", "iron_ingot", 9),
                              ("silver_block", "silver_ingot", 9), ("gold_block", "gold_ingot", 9),
                              ("azurite_block", "azurite", 9), ("garnet_block", "garnet", 9)]:
        add(block_key, 1, "workbench", [(mat, n)])
        add(mat, n, "workbench", [(block_key, 1)], note="Break the storage block back into materials.")

    # --- basic items ---
    add("stick", 4, "hand", [("umbrellawood_planks", 2)], note="Any planks work.")
    add("torch", 4, "hand", [("stick", 1), ("coal", 1)])
    add("bone_meal", 3, "workbench", [("bone", 1)])
    add("paper", 3, "workbench", [("reedstalk", 3)])
    add("book", 1, "workbench", [("paper", 3), ("hide", 1)])
    add("empty_flask", 2, "workbench", [("glass", 3)])
    add("snowball", 4, "workbench", [("snowpack", 1)])

    # --- stations and utility blocks ---
    add("workbench", 1, "hand", [("umbrellawood_planks", 4), ("stick", 2)], note="Any planks work.")
    add("kiln", 1, "workbench", [("slate", 8), ("coal", 1)])
    add("anvil", 1, "workbench", [("iron_ingot", 7)])
    add("storage_crate", 1, "workbench", [("umbrellawood_planks", 8), ("stick", 1)])
    add("bedroll", 1, "workbench", [("white_cloth", 3), ("stick", 2)])
    add("stew_cauldron", 1, "workbench", [("copper_ingot", 5), ("stick", 1)])
    add("flask_stand", 1, "workbench", [("copper_ingot", 3), ("glass", 1), ("stick", 1)])
    add("rune_altar", 1, "workbench", [("cut_slate", 4), ("azurite", 2), ("book", 1)])
    add("loom", 1, "workbench", [("umbrellawood_planks", 4), ("stick", 2), ("thread", 1)])
    add("lantern", 1, "workbench", [("torch", 1), ("copper_ingot", 4), ("glass", 2)])
    add("ladder", 3, "workbench", [("stick", 7)])
    add("sign", 3, "workbench", [("umbrellawood_planks", 6), ("stick", 1)])
    add("bookcase", 1, "workbench", [("umbrellawood_planks", 6), ("book", 3)])
    add("hay_bale", 1, "workbench", [("moonwheat", 9)])
    add("blast_keg", 1, "workbench", [("flint", 4), ("coal", 4)])
    add("rail", 16, "workbench", [("iron_ingot", 6), ("stick", 2)])
    add("booster_rail", 6, "workbench", [("rail", 6), ("copper_ingot", 2)])
    add("copper_wire", 8, "workbench", [("copper_ingot", 3)])
    add("lever", 1, "workbench", [("stick", 1), ("pebblebed", 1)])
    add("push_button", 1, "workbench", [("umbrellawood_planks", 1), ("pebblebed", 1)])
    add("pressure_plate", 1, "workbench", [("umbrellawood_planks", 2), ("copper_ingot", 1)])
    add("piston", 1, "workbench", [("umbrellawood_planks", 3), ("pebblebed", 4), ("copper_ingot", 1), ("iron_ingot", 1)])
    add("lumen_lamp", 1, "workbench", [("torch", 1), ("glass", 2), ("copper_ingot", 1)])
    add("timer_box", 1, "workbench", [("umbrellawood_planks", 2), ("copper_ingot", 2), ("copper_wire", 1)])
    add("lumen_portal_core", 1, "workbench", [("voidglass", 4), ("azurite", 2), ("root_sigil", 1)],
        note="Needs the Root Sigil from the Rootwarden.")
    add("aether_portal_core", 1, "workbench", [("voidglass", 4), ("lumen_shard", 2), ("frost_sigil", 1)],
        note="Needs the Frost Sigil from the Rimewarden.")
    add("starfall_blade", 1, "rune_altar", [("star_sigil", 1), ("lumen_shard", 2), ("stick", 1), ("garnet", 1)],
        note="Needs the Star Sigil from the Aether Serpent.")

    # --- dyes (12) ---
    add("white_dye", 2, "workbench", [("bone_meal", 1)])
    add("slate_dye", 2, "workbench", [("coal", 1)])
    add("rose_dye", 2, "workbench", [("emberbell", 1)])
    add("gold_dye", 2, "workbench", [("sunbloom", 1)])
    add("fern_dye", 2, "workbench", [("hanging_vines", 1)])
    add("tide_dye", 2, "workbench", [("skybell", 1)])
    add("amber_dye", 2, "workbench", [("rose_dye", 1), ("gold_dye", 1)])
    add("moss_dye", 2, "workbench", [("gold_dye", 1), ("fern_dye", 1)])
    add("teal_dye", 2, "workbench", [("tide_dye", 1), ("fern_dye", 1)])
    add("violet_dye", 2, "workbench", [("rose_dye", 1), ("tide_dye", 1)])
    add("blossom_dye", 2, "workbench", [("rose_dye", 1), ("white_dye", 1)])
    add("sand_dye", 2, "workbench", [("amber_dye", 1), ("slate_dye", 1)])

    # --- cloth and glass (12 colours) ---
    for colour in CLOTH.values():
        c = colour.lower()
        add(c + "_dye", 1, "workbench", [(c + "_dye", 1)], kind="__skip__") if False else None
        add(c + "_cloth", 4, "loom", [(c + "_dye", 1), ("fleece", 4)])
        add(c + "_glass", 4, "workbench", [(c + "_dye", 1), ("glass", 4)])

    # --- tools (6 tiers x 6) ---
    tier_mats = [("Wooden", "umbrellawood_planks", "any planks"), ("Slate", "pebblebed", None), ("Copper", "copper_ingot", None),
                 ("Iron", "iron_ingot", None), ("Azurite", "azurite", None), ("Lumen", "lumen_shard", None)]
    tool_need = {"Pickaxe": ((3, 2), "pickaxe"), "Axe": ((3, 2), "axe"), "Shovel": ((1, 2), "shovel"),
                 "Hoe": ((2, 2), "hoe"), "Sword": ((2, 1), "sword"), "Spear": ((1, 2), "spear")}
    for tier, mat, note in tier_mats:
        for kind, ((mat_n, stick_n), _) in tool_need.items():
            add(slug(tier + " " + kind), 1, "workbench", [(mat, mat_n), ("stick", stick_n)],
                note="Any planks work." if note else None)

    # --- armor (6 tiers x 4) ---
    armor_mats = [("Hide", "hide"), ("Copper", "copper_ingot"), ("Iron", "iron_ingot"),
                  ("Silver", "silver_ingot"), ("Azurite", "azurite"), ("Lumen", "lumen_shard")]
    armor_need = {"Hood": 5, "Coat": 8, "Leggings": 7, "Boots": 4}
    for tier, mat in armor_mats:
        for piece, n in armor_need.items():
            add(slug(tier + " " + piece), 1, "workbench", [(mat, n)])

    # --- equipment and tools ---
    add("bow", 1, "workbench", [("stick", 3), ("thread", 3)])
    add("arrow", 4, "workbench", [("flint", 1), ("stick", 1), ("feather", 1)])
    add("fire_arrow", 4, "workbench", [("arrow", 4), ("coal", 1)])
    add("shield", 1, "workbench", [("umbrellawood_planks", 6), ("iron_ingot", 2)])
    add("fishing_rod", 1, "workbench", [("stick", 3), ("thread", 2)])
    add("empty_pail", 1, "workbench", [("copper_ingot", 3)])
    add("fire_striker", 1, "workbench", [("iron_ingot", 1), ("flint", 1)])
    add("shears", 1, "workbench", [("iron_ingot", 2)])
    add("compass", 1, "workbench", [("iron_ingot", 4), ("copper_ingot", 1)])
    add("clock", 1, "workbench", [("gold_ingot", 4), ("copper_wire", 1)])
    add("map", 1, "workbench", [("paper", 4), ("compass", 1)])
    add("spyglass", 1, "workbench", [("copper_ingot", 2), ("glass", 2)])
    add("saddle", 1, "workbench", [("hide", 3), ("iron_ingot", 2)])
    add("lead_rope", 1, "workbench", [("thread", 4), ("slime_gel", 1)])
    add("name_tag", 1, "workbench", [("paper", 1), ("iron_ingot", 1), ("thread", 1)])
    add("boat", 1, "workbench", [("umbrellawood_planks", 5)])
    add("rail_cart", 1, "workbench", [("iron_ingot", 5)])
    add("glider_wings", 1, "workbench", [("fleece", 4), ("stick", 6), ("thread", 4)])
    add("grapple_hook", 1, "workbench", [("iron_ingot", 3), ("copper_ingot", 2), ("thread", 2)])

    # --- smelting (Kiln) ---
    for raw, ing in [("raw_copper", "copper_ingot"), ("raw_iron", "iron_ingot"),
                     ("raw_silver", "silver_ingot"), ("raw_gold", "gold_ingot")]:
        add(ing, 1, "kiln", [(raw, 1)], kind="smelt")
    add("glass", 1, "kiln", [("pale_sand", 1)], kind="smelt")
    add("brick", 1, "kiln", [("clay_ball", 1)], kind="smelt")
    add("slate", 1, "kiln", [("pebblebed", 1)], kind="smelt")

    # --- cooking (Kiln / Stew Cauldron) ---
    add("roast_meat", 1, "kiln", [("raw_meat", 1)], kind="cook")
    add("roast_fowl", 1, "kiln", [("raw_fowl", 1)], kind="cook")
    add("cooked_glimmerfish", 1, "kiln", [("glimmerfish", 1)], kind="cook")
    add("baked_potato", 1, "kiln", [("potato", 1)], kind="cook")
    add("bread", 1, "kiln", [("moonwheat", 3)], kind="cook")
    add("pumpkin_pie", 1, "kiln", [("pumpkin", 1), ("sugar", 1), ("egg", 1), ("moonwheat", 1)], kind="cook")
    add("cookie", 1, "kiln", [("moonwheat", 2), ("sugar", 1), ("egg", 1)], kind="cook")
    add("cheese", 1, "kiln", [("milk_flask", 2)], kind="cook")
    add("sugar", 1, "workbench", [("moonwheat", 1)])
    add("glowcap_stew", 1, "stew_cauldron", [("glowcap", 2), ("russcap", 1), ("empty_flask", 1)], kind="cook")
    add("garden_stew", 1, "stew_cauldron", [("sunroot", 1), ("potato", 1), ("moonwheat", 1), ("empty_flask", 1)], kind="cook")

    # --- brewing (Flask Stand): Empty Flask + Water + one unique ingredient ---
    brews = [("healing_potion", "amberberry"), ("swiftness_potion", "sugar"), ("leaping_potion", "slime_gel"),
             ("strength_potion", "honey"), ("night_sight_potion", "glow_eel"), ("water_breath_potion", "glimmerfish"),
             ("fireward_potion", "snowball"), ("stoneskin_potion", "pebblebed"), ("feather_potion", "feather"),
             ("poison_flask", "venom_sac"), ("stamina_tonic", "emberbeet")]
    for potion, ing in brews:
        add(potion, 1, "flask_stand", [("empty_flask", 1), (ing, 1)], kind="brew",
            note="Fill the Empty Flask with Water at the Flask Stand first.")


# ---------------------------------------------------------------------------
# 5. Natural sources for items that are not crafted
# ---------------------------------------------------------------------------
NATURAL_ITEM = {
    "coal": "Mine Coal Ore, or defeat a Hollowling.",
    "raw_copper": "Mine Copper Ore.",
    "raw_iron": "Mine Iron Ore.",
    "raw_silver": "Mine Silver Ore.",
    "raw_gold": "Mine Gold Ore.",
    "azurite": "Mine Azurite Ore.",
    "garnet": "Mine Garnet Ore.",
    "cinderite": "Mine Cinderite Ore.",
    "lumen_shard": "Mine Lumen Ore.",
    "lumen_prism": "Break a Lumen Crystal, or defeat a Lumenling or a Lanternfly.",
    "sky_plume": "Defeat an Aetherwing.",
    "root_sigil": "Defeat the Rootwarden in the Umbrella Woods ruin.",
    "frost_sigil": "Defeat the Rimewarden on the Frostspine peak.",
    "star_sigil": "Defeat the Aether Serpent in the Aether Sky temple.",
    "clay_ball": "Break Clay.",
    "flint": "Break Gravelbed; drops 1 in 10.",
    "thread": "Break Silkweb, or defeat a Webfang or a Gloom Moth.",
    "hide": "Defeat a Mosshog or an Amberhart.",
    "fleece": "Shear a Puffram with Shears, or defeat one.",
    "feather": "Defeat a Sunfowl.",
    "bone": "Defeat a Rattlebone, or open dungeon chests.",
    "slime_gel": "Defeat a Boghopper.",
    "venom_sac": "Defeat a Webfang.",
    "ember_core": "Defeat a Cinderling.",
    "meadow_seeds": "Break Tall Grass, Sunbloom, Emberbell, Skybell or Hanging Vines.",
    "moonwheat": "Grow from Meadow Seeds on Tilled Loam, or break Tall Grass.",
    "sunroot": "Grow from Meadow Seeds on Tilled Loam.",
    "potato": "Grow from Meadow Seeds on Tilled Loam.",
    "emberbeet": "Grow from Meadow Seeds on Tilled Loam.",
    "pumpkin": "Grow from Meadow Seeds on Tilled Loam.",
    "amberberry": "Pick from wild bushes in Umbrella Woods and Goldturf Wilds, or break Goldgrove Leaves.",
    "apple": "Pick from Umbrellawood and Goldgrove Leaves, or open village chests.",
    "honey": "Find wild hives on Umbrellawood trees.",
    "dewmelon_slice": "Find Dewmelons in Goldturf Wilds and dungeon chests.",
    "egg": "Collect from a Sunfowl nest, or defeat a Sunfowl.",
    "milk_flask": "Use an Empty Pail on a Mosshog.",
    "raw_meat": "Defeat a Puffram, Mosshog or Amberhart.",
    "raw_fowl": "Defeat a Sunfowl.",
    "glimmerfish": "Catch with a Fishing Rod in the Tidewake Sea or rivers, or defeat a Glimmerfin.",
    "glow_eel": "Defeat a Lumen Eel in the Tidewake Sea.",
    "water_pail": "Use an Empty Pail on Water.",
    "lava_pail": "Use an Empty Pail on Lava.",
}

# ---------------------------------------------------------------------------
# 6. Mobs (19 from the brief + 2 Lanternfall natives = 21)
# ---------------------------------------------------------------------------
MOB_RENAME = {
    "Puffram": "Puffram", "Mossback Ox": "Mosshog", "Pipfowl": "Sunfowl", "Dashbuck": "Amberhart",
    "Fennick": "Fenfox", "Snowpaw": "Rimecat", "Marsh Hopper": "Boghopper", "Ripplefin": "Glimmerfin",
    "Lantern Eel": "Lumen Eel", "Villager Folk": "Tinkerfolk", "Gloomling": "Hollowling", "Rattlebones": "Rattlebone",
    "Silkfang": "Webfang", "Cinder Imp": "Cinderling", "Shardling": "Lumenling", "Galewing": "Aetherwing",
    "Thornwarden": "Rootwarden", "Rime Colossus": "Rimewarden", "Astral Serpent": "Aether Serpent",
}

# key -> extra data. Biomes use the 8 data biome keys plus the two realms.
MOB_EXTRA = {
    "puffram": dict(biomes=["amber_meadows", "umbrella_woods", "glass_dunes", "frostspine", "goldturf_wilds"], time="any", light="day or night (sky 7+)", category="passive",
                    speed=2.0, damage=0, sight=8, tameable=True, mountable=False, breed_item="moonwheat",
                    parts=[("body", (12, 10, 14)), ("head", (6, 6, 7)), ("leg", (3, 5, 3)), ("horn", (2, 3, 2))],
                    special="Grazes grass; flees for 4 s when hit. Shear for Fleece."),
    "mosshog": dict(biomes=["amber_meadows", "umbrella_woods", "mistfen"], time="any", light="day (sky 9+)", category="mount",
                    speed=2.4, damage=0, sight=8, tameable=True, mountable=True, breed_item="moonwheat", ride_speed=5.2,
                    parts=[("body", (14, 12, 20)), ("head", (8, 8, 8)), ("leg", (4, 6, 4)), ("moss_patch", (14, 2, 16)), ("horn", (2, 3, 2))],
                    special="Tame with Moonwheat and a Saddle to ride. Use an Empty Pail to milk a female."),
    "sunfowl": dict(biomes=["amber_meadows", "umbrella_woods", "glass_dunes", "goldturf_wilds", "tidewake_sea"], time="day", light="day (sky 9+)", category="passive",
                    speed=2.2, damage=0, sight=8, tameable=False, mountable=False, breed_item="meadow_seeds", can_glide=True,
                    parts=[("body", (6, 6, 8)), ("head", (4, 4, 4)), ("tail", (5, 6, 3)), ("wing", (2, 4, 6)), ("beak", (2, 2, 2))],
                    special="Head bobs and wings flap when falling. Lays Eggs in a nest."),
    "amberhart": dict(biomes=["umbrella_woods", "goldturf_wilds"], time="any", light="day (sky 7+)", category="mount",
                      speed=2.6, damage=0, sight=10, tameable=True, mountable=True, breed_item="amberberry", ride_speed=5.6, jump_boost=0.25,
                      parts=[("body", (10, 10, 18)), ("neck", (4, 8, 4)), ("head", (5, 5, 7)), ("leg", (2, 9, 2)), ("antler", (8, 8, 2))],
                      special="Gallops with legs in pairs. Tame with Amberberry and a Saddle to ride fast and jump higher."),
    "fenfox": dict(biomes=["umbrella_woods", "goldturf_wilds"], time="any", light="day (sky 7+)", category="pet",
                   speed=3.4, damage=0, sight=10, tameable=True, mountable=False, breed_item="amberberry", pet_slots=0,
                   parts=[("body", (7, 6, 11)), ("head", (6, 5, 6)), ("ear", (2, 4, 2)), ("tail", (3, 3, 7)), ("leg", (2, 4, 2))],
                   special="Tail wags, sits and twitches ears. Tame with Amberberry; follows and fetches dropped items."),
    "rimecat": dict(biomes=["frostspine"], time="any", light="day (sky 7+)", category="guard",
                    speed=3.2, damage=4, sight=12, tameable=True, mountable=False, breed_item="glimmerfish", attack_cooldown=1.2,
                    parts=[("body", (10, 8, 16)), ("head", (7, 7, 7)), ("leg", (3, 5, 5)), ("tail", (2, 2, 10))],
                    special="Crouches, then pounces. Guards its owner against hostile mobs."),
    "boghopper": dict(biomes=["mistfen", "goldturf_wilds"], time="any", light="any", category="passive", swims=True,
                      speed=1.6, damage=0, sight=6, tameable=False, mountable=False, jump_height=2.2,
                      parts=[("body", (8, 5, 8)), ("head", (6, 4, 6)), ("leg", (2, 4, 2))],
                      special="Squashes, stretches and leaps 2 blocks."),
    "glimmerfin": dict(biomes=["tidewake_sea", "amber_meadows", "mistfen", "goldturf_wilds"], time="any", light="any", category="fish", aquatic=True,
                       speed=2.2, damage=0, sight=6, tameable=False, mountable=False,
                       parts=[("body", (3, 6, 8)), ("tail", (1, 6, 4))],
                       special="Body waves side to side. Bites a Fishing Rod in the water."),
    "lumen_eel": dict(biomes=["tidewake_sea"], time="any", light="any", category="fish", aquatic=True,
                      speed=2.6, damage=2, sight=8, tameable=False, mountable=False, attack_cooldown=1.5, segments=5,
                      parts=[("segment", (4, 4, 6))],
                      special="Five segments follow the head in a wave. Glowing spots light the water. Shocks on contact."),
    "tinkerfolk": dict(biomes=["amber_meadows", "umbrella_woods", "glass_dunes", "frostspine", "mistfen", "goldturf_wilds", "cinder_reach"], time="day", light="any", category="trader",
                       speed=1.8, damage=0, sight=10, tameable=False, mountable=False, despawn=False,
                       parts=[("leg", (4, 12, 4)), ("torso", (8, 10, 5)), ("head", (8, 8, 8)), ("hood", (9, 5, 9)), ("apron", (7, 8, 1)), ("arm", (3, 9, 3))],
                       special="Waves, nods and works at a bench. Trades goods; each role has its own clothes colour."),
    "hollowling": dict(biomes=["amber_meadows", "umbrella_woods", "glass_dunes", "frostspine", "mistfen", "goldturf_wilds", "tidewake_sea", "cinder_reach"], time="night", light="sky 7 or less, or block light 7 or less",
                       category="hostile", speed=2.9, damage=3, sight=16, attack_cooldown=1.0, ranged=False,
                       parts=[("body", (7, 9, 5)), ("head", (6, 6, 6)), ("arm", (6, 3, 3)), ("eye", (2, 2, 1))],
                       special="Scuttles low and swipes with long arms. Burns in daylight."),
    "rattlebone": dict(biomes=["umbrella_woods", "frostspine", "glass_dunes", "mistfen", "goldturf_wilds", "cinder_reach"], time="any", light="block light 7 or less", category="hostile", cave=True,
                       speed=2.2, damage=4, sight=16, attack_cooldown=1.8, ranged=True, arrow_damage=4,
                       parts=[("leg", (3, 11, 3)), ("ribs", (7, 8, 4)), ("head", (6, 6, 6)), ("helmet", (7, 4, 7)), ("arm", (3, 9, 3))],
                       special="Draws a bow after a 0.6 s warning draw; rattles when hit."),
    "webfang": dict(biomes=["umbrella_woods", "frostspine", "mistfen", "goldturf_wilds", "cinder_reach"], time="any", light="block light 7 or less", category="hostile", cave=True,
                    speed=3.0, damage=4, sight=14, attack_cooldown=1.2, poison=True,
                    parts=[("body", (10, 6, 8)), ("head", (6, 5, 5)), ("leg", (1, 7, 1))],
                    special="Legs alternate in two groups. Bites poison for 4 s. Climbs walls."),
    "cinderling": dict(biomes=["cinder_reach"], time="any", light="any", category="hostile", ranged=True, fireproof=True, floats=True,
                       speed=2.5, damage=4, sight=16, attack_cooldown=2.2, projectile="fireball", projectile_damage=5,
                       parts=[("body", (8, 8, 8)), ("crest", (4, 6, 4)), ("arm", (3, 5, 3))],
                       special="Bobs and spins for 0.7 s before throwing a fireball. Set on fire by water; immune to lava and fire."),
    "lumenling": dict(biomes=["lumen_deeps"], time="any", light="any", category="hostile", floats=True,
                      speed=2.4, damage=5, sight=14, attack_cooldown=1.6, projectile="shard", projectile_damage=5,
                      parts=[("core", (7, 7, 7)), ("shard", (3, 8, 3))],
                      special="Six crystal shards orbit the core. Spins up, then bursts one shard forward."),
    "aetherwing": dict(biomes=["aether_sky"], time="any", light="any", category="hostile", flies=True,
                       speed=4.0, damage=5, sight=20, attack_cooldown=2.0,
                       parts=[("body", (9, 7, 14)), ("head", (6, 6, 6)), ("wing", (14, 2, 8)), ("tail", (3, 3, 9))],
                       special="Circles overhead, then dives after a 0.6 s wing-spread warning."),
    "rootwarden": dict(biomes=["umbrella_woods"], time="any", light="any", category="boss", boss=True, arena="forest_ruin",
                       speed=2.2, damage=8, sight=24, attack_cooldown=2.4, height_blocks=4, immune_knockback=True,
                       parts=[("leg", (8, 20, 8)), ("torso", (18, 20, 12)), ("head", (10, 9, 10)), ("arm", (7, 24, 7)), ("root_spike", (4, 12, 4))],
                       special="Phases 1-3. Ground slam (warning: raises both arms, red glow 0.8 s); root spikes in a line after a stomp. Enraged below 25% health. Immune to knockback."),
    "rimewarden": dict(biomes=["frostspine"], time="any", light="any", category="boss", boss=True, arena="frozen_arena",
                       speed=1.9, damage=10, sight=26, attack_cooldown=2.8, height_blocks=5, immune_knockback=True,
                       parts=[("leg", (9, 24, 9)), ("torso", (22, 24, 14)), ("head", (11, 10, 11)), ("arm", (8, 28, 8)), ("core", (6, 6, 6))],
                       special="Phases 1-3. Slow punches with a 1.0 s wind-up; throws ice chunks. The blue core opens for 4 s as the weak point after the ice throw; double damage while open."),
    "aether_serpent": dict(biomes=["aether_sky"], time="any", light="any", category="boss", boss=True, arena="sky_temple", swims_in_air=True,
                           speed=3.4, damage=9, sight=32, attack_cooldown=2.0, segments=16, immune_knockback=True,
                           parts=[("segment", (8, 8, 10))],
                           special="Phases 1-3. Coils around the temple, dives across the platform after a 0.8 s head glow, and calls star rain in phase 3. 16 segments follow the head."),
    # Lanternfall natives, kept from the earlier game
    "lanternfly": dict(biomes=["amber_meadows", "umbrella_woods", "mistfen", "goldturf_wilds"], time="night", light="sky 7 or less", category="ambient", flies=True, native=True,
                       speed=1.8, damage=0, sight=6, tameable=False, mountable=False,
                       parts=[("body", (4, 4, 6)), ("glow_sac", (5, 5, 5)), ("wing", (7, 1, 4))],
                       special="Drifts in small swarms and lights the grass around it. Catches Lanternfly in a Glass Flask using a net-like swing; drops Lumen Prism 20%."),
    "gloom_moth": dict(biomes=["umbrella_woods", "mistfen", "goldturf_wilds"], time="night", light="block light 7 or less", category="ambient", flies=True, native=True,
                        speed=2.2, damage=0, sight=6, tameable=False, mountable=False,
                        parts=[("body", (5, 5, 7)), ("wing", (12, 1, 8)), ("antenna", (6, 1, 1))],
                        special="Flies to block light at night. Drops Thread 50%."),
}
NATIVE_MOBS = [
    ["Lanternfly", "meadows and woods, night, ambient", "small glowing body 4x4x6, glow sac, two wing pairs",
     "amber #FFE47A, body #5A4636", "4", "Lumen Prism (20%, with Shears)", "wings flutter, glow pulses softly"],
    ["Gloom Moth", "night woods and caves, ambient", "dusty moth, wide wings 12x8, feathery antennae",
     "violet #6E5A8C, wings #C9B8E8", "6", "Thread (50%, with Shears)", "wing flaps slow, antenna twitch, rises toward light"],
]

# key -> item key for the drop column text
DROP_ITEM_NAMES = {
    "Fleece": "fleece", "Raw Meat": "raw_meat", "Hide": "hide", "Milk Flask": "milk_flask", "Milk Flask when milked": "milk_flask",
    "Feather": "feather", "Raw Fowl": "raw_fowl", "Egg": "egg", "Slime Gel": "slime_gel", "River Fish": "glimmerfish",
    "Glow Eel": "glow_eel", "Coal": "coal", "Bone": "bone", "Arrow": "arrow", "Thread": "thread",
    "Venom Sac": "venom_sac", "Ember Core": "ember_core", "Prism Shard": "lumen_prism", "Sky Plume": "sky_plume",
    "Boss Sigil of Roots": "root_sigil", "Boss Sigil of Frost": "frost_sigil", "Boss Sigil of Stars": "star_sigil",
    "Lumen Prism": "lumen_prism", "Thread": "thread",
}


def parse_drops(text):
    drops = []
    if text.strip().lower() == "none":
        return drops
    for part in re.split(r",\s*(?![^()]*\))", text):
        part = part.strip()
        if not part:
            continue
        chance = 1.0
        note = None
        m = re.match(r"^(.*?)\s*\((\d+)%[^)]*\)\s*(.*)$", part)
        if m:
            base = m.group(1).strip()
            chance = float(m.group(2)) / 100.0
            rest = m.group(3)
        else:
            base, rest = part, ""
        if "when milked" in part:
            base = base.replace("when milked", "").strip()
            note = "Milk a Mosshog with an Empty Pail."
        if base not in DROP_ITEM_NAMES:
            raise KeyError("unknown drop: " + base + " in " + text)
        d = {"item": DROP_ITEM_NAMES[base], "count": 1, "chance": chance}
        if note:
            d["note"] = note
        drops.append(d)
    return drops


def build_mobs(raw_lines):
    rows = list(raw_lines) + NATIVE_MOBS
    mobs = []
    for cols in rows:
        prompt_name, where, model, colours, health, drops, anim = cols[:7]
        name = MOB_RENAME.get(prompt_name, prompt_name)
        key = slug(name)
        extra = MOB_EXTRA.get(key)
        if extra is None:
            raise KeyError("no mob extra for " + prompt_name + " -> " + name)
        m = {
            "id": len(mobs) + 1,
            "key": key,
            "name": name,
            "category": extra["category"],
            "biomes": extra["biomes"],
            "spawn_time": extra["time"],
            "spawn_light": extra["light"],
            "model": {"description": model, "pixels_per_block": 16, "height_px": extra.get("height_px", 24), "parts": [{"name": p, "size_px": list(s)} for p, s in extra["parts"]]},
            "colours": colours,
            "health": int(health),
            "speed": extra["speed"],
            "damage": extra["damage"],
            "sight_range": extra["sight"],
            "states": ["idle", "wander", "flee", "chase", "attack", "return"] if extra["category"] in ("hostile", "boss") else (["idle", "wander", "flee", "return"] if extra["category"] in ("passive", "mount", "pet", "guard") else ["idle", "wander", "return"]),
            "drops": parse_drops(drops),
            "animation": anim,
            "special": extra["special"],
        }
        for k in ("tameable", "mountable", "breed_item", "ride_speed", "jump_boost", "attack_cooldown", "ranged", "projectile",
                  "projectile_damage", "arrow_damage", "poison", "fireproof", "floats", "flies", "aquatic", "swims", "swims_in_air",
                  "segments", "boss", "arena", "cave", "immune_knockback", "height_blocks", "pet_slots", "jump_height", "despawn", "native"):
            if k in extra:
                m[k] = extra[k]
        if "height_blocks" in extra:
            m["model"]["height_px"] = int(extra["height_blocks"] * 16)
        mobs.append(m)
    return mobs


# ---------------------------------------------------------------------------
# 7. Biomes (8 from the brief, mapped to Lanternfall names) + 2 realms
# ---------------------------------------------------------------------------
BIOMES = [
    {
        "key": "amber_meadows", "name": "Amber Meadows", "prompt_biome": "meadow", "colour": "#6DC847",
        "description": "Open sunlit grassland with flowers, small ponds and the first villages.",
        "height": {"base": 64, "amplitude": 10, "roughness": 0.45},
        "temperature": 0.65, "moisture": 0.45, "season_shift": 0.12,
        "surface": {"top": "mossturf", "filler": "loam", "stone": "slate", "deep": "deeprock"},
        "trees": ["umbrellawood", "chalkbirch"],
        "plants": ["tall_grass", "sunbloom", "emberbell", "amberberry_bush"],
        "features": ["ponds", "wild_beehives", "flower_patches", "trail_earth"],
        "structures": ["village", "forest_ruin"],
        "spawns": {"passive": ["puffram", "sunfowl", "lanternfly"], "hostile": ["hollowling"], "water": ["glimmerfin"], "boss": []},
        "music": {"day": "meadow_day", "night": "meadow_night", "cave": "cave_calm"},
        "fog": {"day": "#CFE8F5", "night": "#101A33"},
    },
    {
        "key": "umbrella_woods", "name": "Umbrella Woods", "prompt_biome": "forest", "colour": "#3E8E4A",
        "description": "Dense broadleaf forest of Umbrellawood and Chalkbirch, with berries, foxes and old ruins.",
        "height": {"base": 70, "amplitude": 14, "roughness": 0.55},
        "temperature": 0.55, "moisture": 0.60, "season_shift": 0.18,
        "surface": {"top": "mossturf", "filler": "loam", "stone": "slate", "deep": "deeprock"},
        "trees": ["umbrellawood", "chalkbirch", "fenwillow"],
        "plants": ["tall_grass", "emberbell", "glowcap", "amberberry_bush", "hanging_vines"],
        "features": ["mossy_pebblebed_boulders", "wild_beehives", "amberberry_bushes", "forest_floor_loam"],
        "structures": ["forest_ruin", "dungeon", "village"],
        "spawns": {"passive": ["amberhart", "fenfox", "sunfowl", "puffram", "lanternfly", "gloom_moth"], "hostile": ["hollowling", "webfang", "rattlebone"], "water": ["glimmerfin"], "boss": ["rootwarden"]},
        "music": {"day": "forest_day", "night": "forest_night", "cave": "cave_calm"},
        "fog": {"day": "#C8E6D2", "night": "#0C1B16"},
    },
    {
        "key": "glass_dunes", "name": "Glass Dunes", "prompt_biome": "desert", "colour": "#E7D39A",
        "description": "Warm dunes of Pale Sand and Rust Sand, glass palms, Emberthorn and buried ruins.",
        "height": {"base": 68, "amplitude": 16, "roughness": 0.40},
        "temperature": 0.95, "moisture": 0.10, "season_shift": 0.08,
        "surface": {"top": "pale_sand", "filler": "pale_sand", "stone": "pale_sandstone", "deep": "slate"},
        "trees": ["glasspalm"],
        "plants": ["emberthorn", "reedstalk"],
        "features": ["oases", "pale_sandstone_outcrops", "buried_ruins", "glass_palm_groves"],
        "structures": ["dungeon", "shipwreck", "ruin"],
        "spawns": {"passive": ["puffram", "sunfowl", "lanternfly"], "hostile": ["hollowling", "rattlebone"], "water": ["glimmerfin"], "boss": []},
        "music": {"day": "desert_day", "night": "desert_night", "cave": "cave_calm"},
        "fog": {"day": "#F3E6C0", "night": "#1B1A2E"},
    },
    {
        "key": "frostspine", "name": "Frostspine", "prompt_biome": "snow", "colour": "#DDEFF7",
        "description": "Steep snowy peaks of Snowpack and Rime Ice, Frostpine woods and the frozen arena of the Rimewarden.",
        "height": {"base": 78, "amplitude": 28, "roughness": 0.70},
        "temperature": 0.05, "moisture": 0.50, "season_shift": 0.25,
        "surface": {"top": "snowpack", "filler": "snowpack", "stone": "slate", "deep": "deeprock"},
        "trees": ["frostpine"],
        "plants": ["tall_grass"],
        "features": ["ice_caves", "frozen_ponds", "rime_ice_patches", "snowfall"],
        "structures": ["frozen_arena", "village", "dungeon"],
        "spawns": {"passive": ["puffram", "rimecat"], "hostile": ["rattlebone", "webfang", "hollowling"], "water": ["glimmerfin"], "boss": ["rimewarden"]},
        "music": {"day": "snow_day", "night": "snow_night", "boss": "boss_frost", "cave": "cave_calm"},
        "fog": {"day": "#E8F4FA", "night": "#101B2E"},
    },
    {
        "key": "mistfen", "name": "Mistfen", "prompt_biome": "swamp", "colour": "#6B7F4A",
        "description": "Misty wetland of Fen Mud and shallow water, Fenwillow trees, glowing fungi and stilt houses.",
        "height": {"base": 61, "amplitude": 5, "roughness": 0.35},
        "temperature": 0.70, "moisture": 0.95, "season_shift": 0.10,
        "surface": {"top": "fen_mud", "filler": "clay", "stone": "slate", "deep": "deeprock"},
        "trees": ["fenwillow"],
        "plants": ["reedstalk", "glowcap", "russcap", "fenlily", "hanging_vines", "tall_grass"],
        "features": ["shallow_water", "fungal_patches", "fog_banks", "mossy_pebblebed"],
        "structures": ["village", "dungeon"],
        "spawns": {"passive": ["boghopper", "puffram", "lanternfly", "gloom_moth"], "hostile": ["hollowling", "webfang", "rattlebone"], "water": ["glimmerfin", "lumen_eel"], "boss": []},
        "music": {"day": "swamp_day", "night": "swamp_night", "cave": "cave_calm"},
        "fog": {"day": "#BFD3BE", "night": "#0E1A14"},
    },
    {
        "key": "goldturf_wilds", "name": "Goldturf Wilds", "prompt_biome": "jungle", "colour": "#4FA52E",
        "description": "Hot, wet jungle of tall Goldgrove trees, hanging vines, Dewmelons and overgrown dungeons.",
        "height": {"base": 74, "amplitude": 18, "roughness": 0.65},
        "temperature": 0.85, "moisture": 0.85, "season_shift": 0.06,
        "surface": {"top": "mossturf", "filler": "loam", "stone": "slate", "deep": "deeprock"},
        "trees": ["goldgrove", "umbrellawood"],
        "plants": ["tall_grass", "hanging_vines", "fern", "amberberry_bush", "reedstalk"],
        "features": ["tall_goldgrove_trees", "dewmelons", "amberberry_bushes", "small_waterfalls"],
        "structures": ["dungeon", "ruin", "village"],
        "spawns": {"passive": ["amberhart", "fenfox", "sunfowl", "boghopper", "lanternfly", "gloom_moth"], "hostile": ["webfang", "hollowling", "rattlebone"], "water": ["glimmerfin", "lumen_eel"], "boss": []},
        "music": {"day": "jungle_day", "night": "jungle_night", "cave": "cave_calm"},
        "fog": {"day": "#CDEBC4", "night": "#0B1C13"},
    },
    {
        "key": "tidewake_sea", "name": "Tidewake Sea", "prompt_biome": "ocean", "colour": "#2D7FD1",
        "description": "Open ocean with sandy shallows, kelp, shipwrecks on the sea floor and small islands.",
        "height": {"base": 44, "amplitude": 8, "roughness": 0.50},
        "temperature": 0.60, "moisture": 1.00, "season_shift": 0.05,
        "surface": {"top": "pale_sand", "filler": "gravelbed", "stone": "slate", "deep": "basalt"},
        "trees": ["glasspalm"],
        "plants": ["reedstalk"],
        "features": ["coral_dots", "kelp_forests", "underwater_caves", "small_islands"],
        "structures": ["shipwreck", "ruin"],
        "spawns": {"passive": ["sunfowl", "puffram"], "hostile": ["hollowling"], "water": ["glimmerfin", "lumen_eel"], "boss": []},
        "music": {"day": "ocean_day", "night": "ocean_night", "cave": "cave_calm"},
        "fog": {"day": "#BFE0F2", "night": "#081428"},
    },
    {
        "key": "cinder_reach", "name": "Cinder Reach", "prompt_biome": "volcanic", "colour": "#5A4A44",
        "description": "Ash plains of Basalt and Cinder Rock with lava pools, Cinderbark trees and fiery foes.",
        "height": {"base": 68, "amplitude": 22, "roughness": 0.75},
        "temperature": 1.00, "moisture": 0.00, "season_shift": 0.04,
        "surface": {"top": "basalt", "filler": "cinder_rock", "stone": "basalt", "deep": "deeprock"},
        "trees": ["cinderbark"],
        "plants": [],
        "features": ["lava_pools", "lava_falls", "ember_crust_patches", "voidglass_veins", "rust_sand_shores"],
        "structures": ["dungeon", "ruin", "village"],
        "spawns": {"passive": [], "hostile": ["cinderling", "hollowling", "rattlebone"], "water": [], "boss": []},
        "music": {"day": "volcano_day", "night": "volcano_night", "cave": "cave_calm"},
        "fog": {"day": "#D9B6A6", "night": "#1E0F0C"},
    },
]

REALMS = [
    {
        "key": "lumen_deeps", "name": "Lumen Deeps", "prompt_name": "Crystal Underworld", "portal": "lumen_portal_core",
        "unlock_item": "root_sigil", "colour": "#5B3F78",
        "description": "A vast crystal cavern under the world, lit by Lumen Crystals and Lumen Soil. Always dim, no weather, no day cycle.",
        "height": {"floor": 24, "ceiling": 120, "cavern_scale": 0.035},
        "temperature": 0.45, "moisture": 0.30, "ambient_light": 5, "has_sky": False, "has_weather": False,
        "surface": {"top": "lumen_soil", "filler": "lumenrock", "stone": "deeprock", "deep": "understone"},
        "features": ["lumen_crystal_clusters", "lumenrock_pillars", "glowing_rivers", "cave_dungeons"],
        "structures": ["dungeon", "ruin"],
        "spawns": {"passive": [], "hostile": ["lumenling", "rattlebone", "webfang"], "water": ["glimmerfin"], "boss": []},
        "music": {"ambient": "realm_lumen", "cave": "realm_lumen"},
        "fog": {"ambient": "#22143A"},
    },
    {
        "key": "aether_sky", "name": "Aether Sky", "prompt_name": "Sky Land", "portal": "aether_portal_core",
        "unlock_item": "frost_sigil", "colour": "#8FD3F0",
        "description": "Floating sky islands of Aether Turf and Cloudstone above the clouds, with Starstone and the Astral temple.",
        "height": {"base": 120, "amplitude": 18, "roughness": 0.55, "void_below": 40},
        "temperature": 0.50, "moisture": 0.40, "ambient_light": 0, "has_sky": True, "has_weather": True,
        "surface": {"top": "aether_turf", "filler": "cloudstone", "stone": "starstone", "deep": "cloudstone"},
        "trees": ["skywillow", "cloudwillow"],
        "trees_keys": ["skywillow"],
        "features": ["floating_islands", "cloudstone_bridges", "starstone_spires", "sky_waterfalls"],
        "structures": ["sky_temple", "ruin"],
        "spawns": {"passive": [], "hostile": ["aetherwing", "lumenling"], "water": [], "boss": ["aether_serpent"]},
        "music": {"day": "realm_aether", "night": "realm_aether", "boss": "boss_stars"},
        "fog": {"day": "#D8F0FF", "night": "#141E44"},
    },
]


# ---------------------------------------------------------------------------
# 8. Build everything
# ---------------------------------------------------------------------------
def main():
    raw_blocks, raw_items, raw_mobs = load_brief()
    build_recipes()
    rindex = {}
    for r in RECIPES:
        rindex.setdefault(r["output"], []).append(r)

    all_names = {}
    errors = []

    blocks = []
    for i, d in enumerate(raw_blocks):
        name = rename_block(d["prompt_name"])
        key = slug(name)
        if key in all_names:
            errors.append("duplicate key " + key)
        all_names[key] = ("block", name)
        colour = parse_colours(d["colours"])
        if key in LEAF_PALETTE:
            colour = {**colour, **LEAF_PALETTE[key]}
        m = re.match(r"hardness ([^;]+); best tool ([^.]+)\. Stack (\d+)\.", d["mining"])
        if not m:
            errors.append("bad mining line for " + name + ": " + d["mining"])
            continue
        h, tool, stack = m.group(1).strip(), m.group(2).strip(), int(m.group(3))
        if h in ("unbreakable", "fluid"):
            hardness = h
        else:
            hardness = float(h)
            if hardness == int(hardness):
                hardness = int(hardness)
        solid, transparent = block_flags(key)
        blocks.append({
            "id": i + 1, "key": key, "name": name,
            "category": block_category(key, name),
            "use": d["use"], "colors": colour, "texture": d["texture"],
            "hardness": hardness, "tool": TOOL_WORD.get(tool, tool.lower()), "stack": stack,
            "solid": solid, "liquid": key in LIQUID, "gravity": key in GRAVITY, "transparent": transparent,
            "light": LIGHT.get(key, 0),
            "drops": block_drops(key),
            "obtain": d["how to get"],
            "feedback": d["feedback"],
            "prompt_name": d["prompt_name"],
        })

    block_by_key = {b["key"]: b for b in blocks}
    items = []
    for i, d in enumerate(raw_items):
        name = rename_item(d["prompt_name"])
        key = slug(name)
        if key in all_names:
            errors.append("duplicate key " + key)
        all_names[key] = ("item", name)
        colour = parse_colours(d["colours"])
        stack = int(d["stack"].split(".")[0]) if not d["stack"].split(".")[0].strip().isdigit() else int(d["stack"].split(".")[0])
        items.append({
            "id": i + 1, "key": key, "name": name, "category": "item", "tier": None,
            "use": d["use"], "colors": colour, "texture": d["texture"], "stack": stack,
            "held": d["held"], "obtain": d["how to get"], "prompt_name": d["prompt_name"],
        })

    # categories and tiers for items
    tier_by_name = {"wooden": 1, "hide": 1, "slate": 2, "copper": 3, "iron": 4, "azurite": 5, "silver": 5, "lumen": 6}
    for it in items:
        key = it["key"]
        if key.endswith("_dye"):
            it["category"] = "dye"
        elif re.match(r"^(wooden|slate|copper|iron|azurite|lumen)_(pickaxe|axe|shovel|hoe|sword|spear)$", key):
            it["category"] = "tool"
            it["tier"] = tier_by_name[key.split("_")[0]]
        elif re.match(r"^(hide|copper|iron|silver|azurite|lumen)_(hood|coat|leggings|boots)$", key):
            it["category"] = "armor"
            it["tier"] = tier_by_name[key.split("_")[0]]
        elif key.endswith("_potion") or key in ("poison_flask", "stamina_tonic"):
            it["category"] = "potion"
        elif key in ("bow", "arrow", "fire_arrow", "shield", "fishing_rod", "shears", "compass", "clock", "map", "spyglass",
                     "empty_pail", "water_pail", "lava_pail", "fire_striker", "saddle", "lead_rope", "name_tag", "boat",
                     "rail_cart", "glider_wings", "grapple_hook", "starfall_blade"):
            it["category"] = "gear"
        elif key in ("bread", "baked_potato", "pumpkin_pie", "dewmelon_slice", "amberberry", "apple", "honey", "sugar", "egg",
                     "milk_flask", "cheese", "roast_meat", "roast_fowl", "cooked_glimmerfish", "glow_eel", "glowcap_stew",
                     "garden_stew", "cookie", "raw_meat", "raw_fowl", "glimmerfish", "sunroot", "potato", "emberbeet", "pumpkin",
                     "moonwheat"):
            it["category"] = "food"
        elif key in ("copper_ingot", "iron_ingot", "silver_ingot", "gold_ingot", "raw_copper", "raw_iron", "raw_silver", "raw_gold",
                     "coal", "azurite", "garnet", "cinderite", "lumen_shard", "stick", "flint", "clay_ball", "brick", "thread",
                     "hide", "fleece", "feather", "bone", "bone_meal", "slime_gel", "venom_sac", "ember_core", "lumen_prism",
                     "sky_plume", "root_sigil", "frost_sigil", "star_sigil", "empty_flask", "paper", "book", "snowball"):
            it["category"] = "material"
        else:
            it["category"] = "seed" if key == "meadow_seeds" else "item"

    # recipe text helpers
    def key_name(k):
        if k in block_by_key:
            return block_by_key[k]["name"]
        for it in items:
            if it["key"] == k:
                return it["name"]
        return k

    def recipe_text(r):
        ins = ", ".join(f"{x['count']}x {key_name(x['item'])}" for x in r["inputs"])
        t = f"{STATION_LABEL[r['station']]}: {ins} -> {r['count']}x {key_name(r['output'])}"
        if r.get("note"):
            t += ". " + r["note"]
        return t

    # validate recipe keys
    valid_keys = set(block_by_key) | {it["key"] for it in items}
    for r in RECIPES:
        for k in [r["output"]] + [x["item"] for x in r["inputs"]]:
            if k not in valid_keys:
                errors.append("recipe references unknown key: " + k + " (in recipe for " + r["output"] + ")")

    # attach obtain text to blocks and items
    for b in blocks:
        rs = rindex.get(b["key"])
        if rs:
            b["obtain"] = " / ".join(recipe_text(r) for r in rs)
            b["crafted"] = True
        else:
            b["crafted"] = False
            if b["obtain"].startswith("Generates naturally"):
                if b["key"] in ("lumen_soil", "lumen_crystal", "lumenrock", "cut_lumenrock", "lumenrock_bricks", "lumenrock_stairs", "lumenrock_slab", "lumenrock_wall"):
                    b["obtain"] = "Generates naturally in the Lumen Deeps, in Lumenrock layers."
                elif b["key"] in ("cloudstone", "aether_turf", "starstone", "skywillow_log", "skywillow_planks", "skywillow_leaves", "skywillow_sapling"):
                    b["obtain"] = "Generates naturally in the Aether Sky."
                else:
                    b["obtain"] = "Generates naturally in the world, in the biome or rock layer that suits it."
            if b["key"].endswith("_leaves"):
                b["obtain"] = f"Grows on {b['name'].split(' ')[0]} trees. Break with Shears to keep the leaves."
            if b["key"].endswith("_sapling"):
                b["obtain"] = f"Drops from {b['name'].split(' ')[0]} Leaves (1 in 20); plant on Loam or Mossturf to grow a tree."
    for it in items:
        key = it["key"]
        rs = rindex.get(key)
        if rs:
            it["obtain"] = " / ".join(recipe_text(r) for r in rs)
            it["crafted"] = True
        else:
            it["crafted"] = False
            if key in NATURAL_ITEM:
                it["obtain"] = NATURAL_ITEM[key]
            else:
                errors.append("item has no recipe and no natural source: " + key)
                it["obtain"] = "(missing source)"

    # verify every block has an obtain text and is either crafted or generated/dropped
    for b in blocks:
        if not b["obtain"] or "(missing" in b["obtain"]:
            errors.append("block without obtain text: " + b["key"])
    for it in items:
        if "(missing" in it["obtain"]:
            errors.append("item without obtain text: " + it["key"])

    # add numeric ids to recipes
    for i, r in enumerate(RECIPES):
        r["id"] = i + 1
    # canonical field order
    ordered = []
    for r in RECIPES:
        o = {"id": r["id"], "output": r["output"], "count": r["count"], "station": r["station"], "kind": r["kind"], "inputs": r["inputs"]}
        if r.get("note"):
            o["note"] = r["note"]
        ordered.append(o)

    mobs = build_mobs(raw_mobs)
    for m in mobs:
        for d in m["drops"]:
            if d["item"] not in valid_keys:
                errors.append("mob drop unknown item: " + d["item"] + " in " + m["key"])
    mob_keys = {m["key"] for m in mobs}
    biome_keys = [b["key"] for b in BIOMES]
    for m in mobs:
        for bk in m["biomes"]:
            if bk not in biome_keys + [r["key"] for r in REALMS]:
                errors.append("mob " + m["key"] + " has unknown biome " + bk)
    for b in BIOMES:
        for group in b["spawns"].values():
            for mk in group:
                if mk not in mob_keys:
                    errors.append("biome " + b["key"] + " spawns unknown mob " + mk)

    # counts check
    if len(blocks) != 198:
        errors.append(f"expected 198 blocks, got {len(blocks)}")
    if len(items) != 167:
        errors.append(f"expected 167 items, got {len(items)}")
    if len(mobs) != 21:
        errors.append(f"expected 21 mobs, got {len(mobs)}")
    if len(BIOMES) != 8:
        errors.append(f"expected 8 biomes, got {len(BIOMES)}")

    if errors:
        print("ERRORS:")
        for e in errors:
            print(" -", e)
        sys.exit(1)

    OUT.mkdir(parents=True, exist_ok=True)
    header = {"version": DATA_VERSION, "game": "Lanternfall", "shared_by": ["LanternfallGodot", "Lanternfall (Swift/Metal)"], "count": len(blocks)}
    write_json(OUT / "blocks.json", {**header, "blocks": blocks})
    write_json(OUT / "items.json", {**header, "count": len(items), "items": items})
    write_json(OUT / "recipes.json", {"version": DATA_VERSION, "game": "Lanternfall", "count": len(ordered),
                                      "stations": list(STATION_LABEL.values()), "recipes": ordered})
    write_json(OUT / "mobs.json", {**header, "count": len(mobs), "mobs": mobs})
    write_json(OUT / "biomes.json", {**header, "count": len(BIOMES), "biomes": BIOMES, "realms": REALMS})
    write_checklist(blocks, items, ordered, mobs, BIOMES, key_name, recipe_text)

    print(f"blocks={len(blocks)} items={len(items)} recipes={len(ordered)} mobs={len(mobs)} biomes={len(BIOMES)} realms={len(REALMS)}")
    crafted_items = sum(1 for it in items if it["crafted"])
    print(f"crafted items={crafted_items} natural/mob items={len(items)-crafted_items}")
    print(f"crafted blocks={sum(1 for b in blocks if b['crafted'])} natural blocks={sum(1 for b in blocks if not b['crafted'])}")
    print("mob keys:", ", ".join(m["key"] for m in mobs))


def write_json(path, obj):
    path.write_text(json.dumps(obj, indent=1, ensure_ascii=True) + "\n")


def write_checklist(blocks, items, recipes, mobs, biomes, key_name, recipe_text):
    lines = []
    lines.append("# Lanternfall checklist")
    lines.append("")
    lines.append("Tick a box only when the entry works in the game and is checked on the Pixel 7 (Godot) and on iPhone, iPad or Mac (Swift/Metal).")
    lines.append("Data source: `LanternfallShared/data/` (blocks, items, recipes, mobs, biomes). Built by `tools/build_shared_data.py`.")
    lines.append("")
    lines.append(f"## Summary: blocks {len(blocks)} | items {len(items)} | mobs {len(mobs)} | biomes {len(biomes)} | recipes {len(recipes)}")
    lines.append("")
    # blocks grouped by category
    cats = {}
    for b in blocks:
        cats.setdefault(b["category"], []).append(b)
    lines.append(f"## Blocks ({len(blocks)})")
    lines.append("")
    lines.append("A block is done when it can be placed, broken with the right tool tier, and obtained as its data says.")
    lines.append("")
    for cat in ["terrain", "liquid", "plant", "wood", "stone", "ore", "metal_block", "station", "light", "mechanism", "portal", "cloth", "glass"]:
        if cat not in cats:
            continue
        lines.append(f"### {cat.replace('_', ' ').title()} ({len(cats[cat])})")
        for b in cats[cat]:
            lines.append(f"- [ ] {b['name']} (`{b['key']}`)")
        lines.append("")
    lines.append(f"## Items ({len(items)})")
    lines.append("")
    lines.append("An item is done when it can be obtained and used as its data says.")
    lines.append("")
    icats = {}
    for it in items:
        icats.setdefault(it["category"], []).append(it)
    for cat in ["tool", "armor", "dye", "potion", "food", "seed", "material", "gear", "item"]:
        if cat not in icats:
            continue
        lines.append(f"### {cat.replace('_', ' ').title()} ({len(icats[cat])})")
        for it in icats[cat]:
            extra = f", tier {it['tier']}" if it.get("tier") else ""
            lines.append(f"- [ ] {it['name']} (`{it['key']}`{extra})")
        lines.append("")
    lines.append(f"## Mobs ({len(mobs)})")
    lines.append("")
    lines.append("A mob is done when its model, colours, health, drops and animation work, and its states follow the brief.")
    lines.append("")
    for m in mobs:
        lines.append(f"- [ ] {m['name']} (`{m['key']}`), {m['category']}, health {m['health']}")
    lines.append("")
    lines.append("## Crafting stations and recipe groups")
    lines.append("")
    groups = {}
    for r in recipes:
        groups.setdefault(r["station"], []).append(r)
    for st in ["hand", "workbench", "kiln", "anvil", "loom", "stew_cauldron", "flask_stand", "rune_altar"]:
        if st in groups:
            lines.append(f"- [ ] {st.replace('_', ' ').title()} recipes work ({len(groups[st])} recipes)")
    lines.append("")
    lines.append("## Systems, by phase")
    lines.append("")
    for t in ["Textures and rendering", "Character and movement", "Breaking and placing", "World generation",
              "Inventory and crafting", "Survival", "Mobs", "Everything else"]:
        lines.append(f"- [ ] Phase complete: {t}")
    lines.append("")
    (ROOT / "CHECKLIST.md").write_text("\n".join(lines) + "\n")


if __name__ == "__main__":
    main()
