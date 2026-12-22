#!/usr/bin/env python3
"""Generates Lanternfall's data-driven block, item and recipe files."""
import json, os

ROOT = os.path.join(os.path.dirname(__file__), "..")
RES = os.path.join(ROOT, "Packages/LanternCore/Sources/LanternCore/Resources")
os.makedirs(RES, exist_ok=True)

blocks = []
def block(key, name, **kw):
    d = dict(key=key, name=name, hardness=1.0, tool="none", minTier=0, drop="block:"+key,
             light=0, solid=True, transparent=False, liquid=False, sound="stone", shape="cube",
             layer="opaque", gravity=False, climbable=False, replaceable=False, item=True,
             variants=0, textures={"all": key})
    d.update(kw)
    blocks.append(d)

# --- Ground ---------------------------------------------------------------
block("air", "Air", hardness=-1, solid=False, transparent=True, replaceable=True, item=False, shape="none", layer="none", textures={})
block("loam", "Loam", hardness=0.65, tool="spade", sound="dirt", variants=3)
block("mossturf", "Mossturf", hardness=0.7, tool="spade", sound="grass", variants=3,
      textures={"top":"mossturf_top", "side":"mossturf_side", "bottom":"loam"})
block("goldturf", "Goldturf", hardness=0.7, tool="spade", sound="grass", variants=3,
      textures={"top":"goldturf_top", "side":"goldturf_side", "bottom":"loam"})
block("clay", "Clay", hardness=0.8, tool="spade", sound="dirt", variants=3)
block("pebblebed", "Pebblebed", hardness=1.0, tool="spade", sound="gravel", variants=3)
block("pale_sand", "Pale Sand", hardness=0.55, tool="spade", sound="sand", gravity=True, variants=3)
block("fen_mud", "Fen Mud", hardness=0.6, tool="spade", sound="mud", variants=3)
block("snowpack", "Snowpack", hardness=0.4, tool="spade", sound="snow", variants=3)
block("rime_ice", "Rime Ice", hardness=1.1, tool="pick", sound="glass", variants=3)
block("slate", "Slate", hardness=1.4, tool="pick", minTier=1, sound="stone", variants=3, drop="item:slate_shard")
block("chalkstone", "Chalkstone", hardness=1.2, tool="pick", minTier=1, sound="stone", variants=3)
block("basalt", "Basalt", hardness=1.8, tool="pick", minTier=1, sound="stone", variants=3)
block("cinder_rock", "Cinder Rock", hardness=2.2, tool="pick", minTier=2, sound="stone")
block("deeprock", "Deeprock", hardness=-1, tool="pick", minTier=99, sound="stone", item=False)

# --- Plants ---------------------------------------------------------------
for key, name in [("umbrellawood", "Umbrellawood"), ("fenwillow", "Fenwillow"), ("frostpine", "Frostpine")]:
    block(key+"_log", name+" Log", hardness=2.0, tool="axe", sound="wood",
          textures={"top":key+"_log_top", "side":key+"_log_side", "bottom":key+"_log_top"})
block("glowcap_stem", "Glowcap Stem", hardness=0.6, tool="axe", sound="plant", light=4)
for key, name in [("umbrellawood", "Umbrellawood"), ("fenwillow", "Fenwillow"), ("frostpine", "Frostpine")]:
    block(key+"_leaves", name+" Leaves", hardness=0.3, tool="shears", sound="leaves", transparent=True,
          shape="cube", layer="cutout", drop="", textures={"all":key+"_leaves"})
    block(key+"_sapling", name+" Sapling", hardness=0.2, tool="axe", sound="plant", transparent=True,
          shape="cross", layer="cutout", replaceable=True, light=0,
          textures={"all":key+"_sapling"})
block("tall_grass", "Tall Grass", hardness=0.1, tool="shears", sound="leaves", solid=False, transparent=True,
      shape="cross", layer="cutout", replaceable=True, drop="item:fiber")
block("reedstalk", "Reedstalk", hardness=0.15, tool="shears", sound="leaves", solid=False, transparent=True,
      shape="cross", layer="cutout", replaceable=True, drop="item:fiber")
block("hanging_vines", "Hanging Vines", hardness=0.15, tool="shears", sound="leaves", solid=False,
      transparent=True, shape="cube", layer="cutout", replaceable=True, drop="item:fiber")
block("glowcap", "Glowcap", hardness=0.15, sound="plant", light=8, solid=False, transparent=True,
      shape="cross", layer="cutout", drop="item:glowcap")
for crop, stages, drop in [("emberberry_bush", 4, "item:emberberry"), ("moonwheat", 4, "item:moonwheat_grain"), ("sunroot", 4, "item:sunroot")]:
    for i in range(stages):
        block(f"{crop}_{i}", f"{crop.replace('_',' ').title()} Stage {i+1}", hardness=0.15, sound="plant",
              solid=False, transparent=True, shape="cross", layer="cutout", replaceable=True,
              textures={"all":f"{crop}_{i}"}, item=(i==0), drop=(drop if i==stages-1 else ""),
              cropStage=i, growTo=(f"{crop}_{i+1}" if i < stages-1 else ""))

# --- Ores -----------------------------------------------------------------
for key, name, hard, tier, drop, light in [
    ("coal_ore", "Coal Seam", 1.5, 1, "item:coal", 0),
    ("copper_ore", "Copper Ore", 2.0, 2, "item:raw_copper", 0),
    ("iron_ore", "Iron Ore", 2.8, 3, "item:raw_iron", 0),
    ("silver_ore", "Silver Ore", 3.3, 4, "item:raw_silver", 0),
    ("lumen_crystal", "Lumen Crystal", 3.0, 4, "item:lumen_shard", 11),
    ("voidglass_ore", "Voidglass", 4.2, 5, "item:voidglass_shard", 6),
]:
    block(key, name, hardness=hard, tool="pick", minTier=tier, drop=drop, light=light, sound="stone")

# --- Liquids --------------------------------------------------------------
block("water", "Water", hardness=-1, solid=False, transparent=True, liquid=True, replaceable=True, item=False,
      shape="liquid", layer="translucent", sound="water", textures={"all":"water_0"})
block("lava", "Lava", hardness=-1, solid=False, transparent=True, liquid=True, replaceable=True, item=False,
      shape="liquid", layer="translucent", light=15, sound="lava", textures={"all":"lava_0"})

# --- Building -------------------------------------------------------------
for wood, wn in [("umbrellawood", "Umbrellawood"), ("fenwillow", "Fenwillow"), ("frostpine", "Frostpine")]:
    block(wood+"_planks", wn+" Planks", hardness=1.8, tool="axe", sound="wood")
    block(wood+"_stairs", wn+" Stairs", hardness=1.8, tool="axe", sound="wood", shape="stairs", transparent=True)
    block(wood+"_slab", wn+" Slab", hardness=1.8, tool="axe", sound="wood", shape="slab", transparent=True)
    block(wood+"_fence", wn+" Fence", hardness=1.8, tool="axe", sound="wood", shape="fence", transparent=True, solid=True)
    block(wood+"_door", wn+" Door", hardness=1.6, tool="axe", sound="wood", shape="door", transparent=True)
    block(wood+"_trapdoor", wn+" Trapdoor", hardness=1.6, tool="axe", sound="wood", shape="trapdoor", transparent=True)
block("ladder", "Ladder", hardness=1.2, tool="axe", sound="wood", shape="ladder", transparent=True,
      climbable=True, solid=False, textures={"all":"ladder"})
for key, name, tier, snd in [("cut_slate", "Cut Slate", 1, "stone"), ("slate_brick", "Slate Brick", 1, "stone"),
                              ("chalk_brick", "Chalk Brick", 1, "stone"), ("clay_brick", "Clay Brick", 1, "brick")]:
    block(key, name, hardness=1.7, tool="pick", minTier=tier, sound=snd)
    block(key+"_stairs", name+" Stairs", hardness=1.7, tool="pick", minTier=tier, sound=snd, shape="stairs", transparent=True)
    block(key+"_slab", name+" Slab", hardness=1.7, tool="pick", minTier=tier, sound=snd, shape="slab", transparent=True)
for key, name, layer in [("glass","Glass","translucent"), ("tinted_glass","Tinted Glass","translucent")]:
    block(key, name, hardness=0.5, sound="glass", transparent=True, layer=layer)
block("thatch", "Thatch", hardness=0.5, sound="leaves")
for color in ["white","teal","amber","violet","moss","rose","slate","sand"]:
    block(f"woven_{color}", f"Woven Cloth ({color.title()})", hardness=0.5, sound="cloth")
for key, name, tier in [("copper_block","Copper Block",2),("iron_block","Iron Block",3),
                        ("silver_block","Silver Block",4),("voidglass_block","Voidglass Block",5)]:
    block(key, name, hardness=3.0, tool="pick", minTier=tier, sound="metal")

# --- Useful ---------------------------------------------------------------
block("workbench", "Workbench", hardness=2.0, tool="axe", sound="wood",
      textures={"top":"workbench_top", "side":"workbench_side", "bottom":"umbrellawood_planks"})
block("kiln", "Kiln", hardness=2.4, tool="pick", minTier=1, sound="stone",
      textures={"top":"kiln_top", "side":"kiln_side", "bottom":"kiln_bottom", "front":"kiln_front"})
block("forge", "Forge", hardness=2.8, tool="pick", minTier=1, sound="stone", light=7,
      textures={"top":"forge_top", "side":"forge_side", "bottom":"kiln_bottom", "front":"forge_front"})
block("anvil", "Anvil", hardness=3.0, tool="pick", minTier=1, sound="metal",
      textures={"top":"anvil_top", "side":"anvil_side", "bottom":"anvil_top"})
block("storage_crate", "Storage Crate", hardness=1.8, tool="axe", sound="wood",
      textures={"top":"crate_top", "side":"crate_side", "bottom":"crate_top"})
block("bedroll", "Bedroll", hardness=0.4, sound="cloth", shape="slab", transparent=True,
      textures={"all":"bedroll_top"})
block("torch", "Torch", hardness=0.1, sound="wood", solid=False, transparent=True, shape="small",
      light=14, layer="cutout", textures={"all":"torch"})
block("lantern", "Lantern", hardness=0.3, sound="metal", solid=False, transparent=True, shape="small",
      light=13, layer="cutout", textures={"all":"lantern"})
block("lumen_lamp", "Lumen Lamp", hardness=0.4, sound="glass", light=15, layer="cutout",
      textures={"top":"lumen_lamp_top", "side":"lumen_lamp_side", "bottom":"lumen_lamp_top"})
block("farm_plot", "Farm Plot", hardness=0.5, tool="spade", sound="dirt", shape="slab", transparent=True,
      textures={"top":"farm_plot_top", "side":"farm_plot_side", "bottom":"loam"})
block("rain_barrel", "Rain Barrel", hardness=1.2, tool="axe", sound="wood",
      textures={"top":"rain_barrel_top", "side":"rain_barrel_side", "bottom":"umbrellawood_planks"})
block("sign", "Sign", hardness=0.6, tool="axe", sound="wood", solid=False, transparent=True, shape="small",
      layer="cutout", textures={"all":"sign"})
block("beacon", "Great Beacon", hardness=4.0, tool="pick", minTier=2, sound="crystal", light=15,
      textures={"top":"beacon_top", "side":"beacon_side", "bottom":"beacon_top"})

# --- Mechanisms -----------------------------------------------------------
block("lever", "Lever", hardness=0.6, tool="pick", sound="metal", solid=False, transparent=True, shape="small",
      layer="cutout", textures={"all":"lever"})
block("pressure_plate", "Pressure Plate", hardness=0.5, tool="pick", sound="metal", shape="slab", transparent=True,
      textures={"all":"pressure_plate"})
block("copper_wire", "Copper Wire", hardness=0.2, tool="pick", sound="metal", solid=False, transparent=True,
      shape="wire", layer="cutout", textures={"all":"copper_wire"})
block("powered_door", "Powered Door", hardness=2.8, tool="pick", minTier=2, sound="metal", shape="door",
      transparent=True, textures={"all":"powered_door"})
block("piston", "Piston", hardness=2.8, tool="pick", minTier=2, sound="metal",
      textures={"top":"piston_top", "side":"piston_side", "bottom":"iron_block"})
block("lumen_sensor", "Lumen Sensor", hardness=0.8, tool="pick", sound="crystal", shape="slab", transparent=True,
      layer="cutout", textures={"all":"lumen_sensor"})

for i, b in enumerate(blocks):
    b["id"] = i

# --- Items ----------------------------------------------------------------
items = []
def item(key, name, kind, **kw):
    d = dict(key=key, name=name, kind=kind, stack=64, texture=key)
    d.update(kw)
    items.append(d)

TIERS = [("wood","Wood",1,2,60,0.5), ("slate","Slate",2,4,130,0.65), ("copper","Copper",3,5,200,0.8),
         ("iron","Iron",4,7,400,1.0), ("silver","Silver",5,9,550,1.2), ("voidglass","Voidglass",6,12,1400,1.6)]
for tkey, tname, tier, speed, dur, mult in TIERS:
    for tk, tn, kind in [("pick","Pick","pick"),("axe","Axe","axe"),("spade","Spade","spade"),("hoe","Hoe","hoe"),
                         ("shears","Shears","shears"),("fishing_rod","Fishing Rod","fishing_rod"),
                         ("grapple_hook","Grapple Hook","grapple_hook"),("glider","Glider","glider")]:
        item(f"{tk}_{tkey}", f"{tname} {tn}", "tool", stack=1, toolKind=kind, tier=tier, tierKey=tkey,
             durability=dur, speed=speed, texture=f"{tk}_{tkey}")
    for wk, wn, dmg, spd, wk2, mount in [
        ("blade","Blade",18,1.6,"melee",False),("spear","Spear",16,1.2,"spear",False),
        ("maul","Maul",34,0.7,"maul",False),("daggers","Daggers",10,2.8,"daggers",False),
        ("shortbow","Shortbow",14,1.2,"bow",False),("crossbow","Crossbow",30,0.5,"crossbow",False),
        ("sling","Sling",8,1.5,"sling",False),("lumen_staff","Lumen Staff",22,1.0,"staff",False),
    ]:
        item(f"{wk}_{tkey}", f"{tname} {wn}", "weapon", stack=1, weaponKind=wk2, tier=tier, tierKey=tkey,
             damage=round(dmg*mult,1), attackSpeed=spd, durability=dur, texture=f"{wk}_{tkey}")
    item(f"shield_{tkey}", f"{tname} Shield", "weapon", stack=1, weaponKind="shield", tier=tier, tierKey=tkey,
         damage=0, attackSpeed=1.0, durability=dur, texture=f"shield_{tkey}")
for key, name in [("flint_arrow","Flint Arrow"),("iron_arrow","Iron Arrow"),("flare_arrow","Flare Arrow"),
                  ("bolt","Crossbow Bolt"),("pebble","Sling Pebble")]:
    item(key, name, "ammo", texture=key)
for key, name in [("fire_flask","Fire Flask"),("frost_flask","Frost Flask"),("flash_seed","Flash Seed")]:
    item(key, name, "throwable", stack=16, texture=key)
ARMOR = [("woven","Woven",1.0,"Woven set: +10% stamina recovery"),("hide","Hide",1.4,"Hide set: +15% cold resistance"),
         ("copper","Copper",1.9,"Copper set: +10% reach"),("iron","Iron",2.6,"Iron set: +1 armor toughness"),
         ("silver","Silver",3.3,"Silver set: +12% movement speed"),("voidglass","Voidglass",4.2,"Voidglass set: +25% damage")]
for skey, sname, factor, bonus in ARMOR:
    for slot, sn, base in [("head","Hood",1.5),("chest","Coat",4.0),("legs","Leggings",3.0),("feet","Boots",1.5)]:
        item(f"{skey}_{slot}", f"{sname} {sn}", "armor", stack=1, armorSlot=slot, armor=round(base*factor,1),
             setKey=skey, tierKey=skey, texture=f"armor_{skey}_{slot}")
for key, name in [("shard_bright","Bright Shard"),("shard_keen","Keen Shard"),("shard_sturdy","Sturdy Shard"),
                  ("shard_swift","Swift Shard"),("shard_frostbite","Frostbite Shard"),("shard_ember","Ember Shard")]:
    item(key, name, "charm", stack=16, texture=key)
for key, name in [("stick","Stick"),("fiber","Plant Fiber"),("string","String"),("leather","Hide"),
                  ("cloth","Woven Cloth"),("slate_shard","Slate Shard"),("charcoal","Charcoal"),("coal","Coal"),
                  ("raw_copper","Raw Copper"),("raw_iron","Raw Iron"),("raw_silver","Raw Silver"),
                  ("copper_ingot","Copper Ingot"),("iron_ingot","Iron Ingot"),("silver_ingot","Silver Ingot"),
                  ("lumen_shard","Lumen Shard"),("voidglass_shard","Voidglass Shard"),("voidglass_ingot","Voidglass Ingot"),
                  ("flint","Flint"),("glass_shard","Glass Shard"),("clay_ball","Clay Ball"),
                  ("moonwheat_grain","Moonwheat Grain"),("glimmerfish","Glimmerfish"),("copper_coin","Copper Coin"),
                  ("flour","Moonflour"),("sunroot","Sunroot"),("glowcap","Glowcap")]:
    item(key, name, "material", texture=key)
for key, name, hunger, heal, buff, desc in [
    ("emberberry","Emberberry",8,2,"warm","Warmth: +10% cold resistance for 45 s"),
    ("moonbread","Moonbread",18,5,"focus","Focus: +10% tool speed for 60 s"),
    ("roast_sunroot","Roast Sunroot",26,8,"sturdy","Sturdy: +10 max health for 90 s"),
    ("glowcap_stew","Glowcap Stew",40,14,"glow","Glow: see clearly at night for 120 s"),
    ("grilled_glimmerfish","Grilled Glimmerfish",32,10,"swift","Swift: +15% speed for 60 s"),
]:
    item(key, name, "food", hunger=hunger, heal=heal, buff=buff, buffText=desc, texture=key)
# placeholders are filled by ItemCatalog for block items; item texture names are generated by TextureAtlas.

# --- Recipes --------------------------------------------------------------
recipes = []
def recipe(rid, station, inputs, output, count=1, unlock=None):
    recipes.append(dict(id=rid, station=station, inputs=[dict(item=k, count=v) for k,v in inputs],
                        output=dict(item=output, count=count), unlock=unlock))

for wood, wn in [("umbrellawood","Umbrellawood"),("fenwillow","Fenwillow"),("frostpine","Frostpine")]:
    recipe(f"planks_{wood}", "hand", [(f"block:{wood}_log",1)], f"block:{wood}_planks", 4)
    recipe(f"sticks_{wood}", "hand", [(f"block:{wood}_planks",2)], "stick", 4)
    recipe(f"workbench_{wood}", "hand", [(f"block:{wood}_planks",4)], "block:workbench", 1)
    for shape, nm, cost in [("stairs",4,6),("slab",6,3),("fence",4,4),("door",3,6),("trapdoor",6,2)]:
        recipe(f"{wood}_{shape}", "workbench", [(f"block:{wood}_planks", cost)], f"block:{wood}_{shape}", 6 if shape in ("stairs","slab","trapdoor") else 3, f"block:{wood}_planks")
recipe("torches", "hand", [("stick",1),("coal",1)], "block:torch", 4, "coal")
recipe("ladder", "workbench", [("stick",7)], "block:ladder", 3)
recipe("cloth", "hand", [("fiber",4)], "cloth", 1, "fiber")
for color in ["white","teal","amber","violet","moss","rose","slate","sand"]:
    recipe(f"woven_{color}", "workbench", [("cloth",2)], f"block:woven_{color}", 2, "cloth")

def tool_mat(tkey):
    return {"wood":"block:umbrellawood_planks","slate":"block:cut_slate","copper":"copper_ingot",
            "iron":"iron_ingot","silver":"silver_ingot","voidglass":"voidglass_ingot"}[tkey]
for tkey, tname, tier, speed, dur, mult in TIERS:
    mat = tool_mat(tkey)
    cost = max(1, tier-1)
    for tk in ["pick","axe","spade","hoe","shears","fishing_rod","grapple_hook","glider"]:
        extra = [("fiber",3)] if tk in ("fishing_rod","glider") else []
        recipe(f"{tk}_{tkey}", "workbench", [(mat, 3 if tk not in ("shears","glider") else 2), ("stick", 2)] + extra, f"{tk}_{tkey}", 1, mat)
    for wk in ["blade","spear","maul","daggers","shortbow","crossbow","sling","lumen_staff","shield"]:
        if wk in ("shortbow","crossbow","sling"): matcost = [(mat,2),("stick",3)]
        elif wk == "shield": matcost = [(mat,4),("stick",1)]
        elif wk == "lumen_staff": matcost = [(mat,2),("lumen_shard",2),("stick",4)]
        else: matcost = [(mat,3),("stick",2)]
        recipe(f"{wk}_{tkey}", "workbench", matcost, f"{wk}_{tkey}", 1, mat)
    # per-tier armor (sets exist for copper, iron, silver and voidglass)
    if tkey in ("copper", "iron", "silver", "voidglass"):
        for slot, matcount in [("head",4),("chest",7),("legs",5),("feet",3)]:
            recipe(f"{tkey}_{slot}", "workbench", [(mat, matcount)], f"{tkey}_{slot}", 1, mat)
for slot, matcount in [("head",4),("chest",7),("legs",5),("feet",3)]:
    recipe(f"hide_{slot}", "workbench", [("leather", matcount)], f"hide_{slot}", 1, "leather")
for ammo, mats in [("flint_arrow",[("stick",1),("flint",1)]),("iron_arrow",[("stick",1),("iron_ingot",1)]),
                   ("flare_arrow",[("stick",1),("lumen_shard",1),("coal",1)]),("bolt",[("stick",1),("iron_ingot",1)])]:
    recipe(ammo, "workbench", mats, ammo, 8, mats[-1][0])
for flask, mats in [("fire_flask",[("glass_shard",3),("coal",2)]),("frost_flask",[("glass_shard",3),("block:rime_ice",2)]),
                    ("flash_seed",[("lumen_shard",2),("fiber",2)])]:
    recipe(flask, "workbench", mats, flask, 2, mats[0][0])
# kiln
recipe("charcoal", "kiln", [("block:umbrellawood_log",1)], "charcoal", 2)
recipe("glass", "kiln", [("block:pale_sand",2),("charcoal",1)], "block:glass", 2, "block:pale_sand")
recipe("tinted_glass", "kiln", [("block:glass",2),("coal",1)], "block:tinted_glass", 2, "coal")
recipe("clay_brick", "kiln", [("clay_ball",2),("charcoal",1)], "block:clay_brick", 2, "clay_ball")
recipe("cut_slate", "kiln", [("block:slate",2),("charcoal",1)], "block:cut_slate", 2, "block:slate")
for key, host in [("slate_brick","block:cut_slate"),("chalk_brick","block:chalkstone")]:
    recipe(key, "kiln", [(host,2),("charcoal",1)], f"block:{key}", 2, "charcoal")
recipe("slate_bricks", "workbench", [("block:slate_brick",2)], "block:slate_brick_slab", 2, "block:slate_brick")
recipe("slate_brick_steps", "workbench", [("block:slate_brick",3)], "block:slate_brick_stairs", 3, "block:slate_brick")
recipe("chalk_bricks", "workbench", [("block:chalk_brick",2)], "block:chalk_brick_slab", 2, "block:chalk_brick")
recipe("chalk_brick_steps", "workbench", [("block:chalk_brick",3)], "block:chalk_brick_stairs", 3, "block:chalk_brick")
recipe("clay_bricks", "workbench", [("block:clay_brick",2)], "block:clay_brick_slab", 2, "block:clay_brick")
recipe("clay_brick_steps", "workbench", [("block:clay_brick",3)], "block:clay_brick_stairs", 3, "block:clay_brick")
recipe("moonbread", "kiln", [("moonwheat_grain",2)], "moonbread", 1, "moonwheat_grain")
recipe("roast_sunroot", "kiln", [("sunroot",1)], "roast_sunroot", 1, "sunroot")
recipe("glowcap_stew", "kiln", [("glowcap",2),("sunroot",1)], "glowcap_stew", 1, "glowcap")
recipe("grilled_glimmerfish", "kiln", [("glimmerfish",1),("emberberry",1)], "grilled_glimmerfish", 1, "glimmerfish")
# forge
for metal, raw in [("copper","raw_copper"),("iron","raw_iron"),("silver","raw_silver")]:
    recipe(f"{metal}_ingot", "forge", [(f"block:{metal}_ore",1),("coal",1)], f"{metal}_ingot", 1, raw)
recipe("voidglass_ingot", "forge", [("voidglass_shard",2),("charcoal",2)], "voidglass_ingot", 1, "voidglass_shard")
for metal in ["copper","iron","silver"]:
    recipe(f"{metal}_block", "workbench", [(f"{metal}_ingot",4)], f"block:{metal}_block", 1, f"{metal}_ingot")
recipe("copper_block_uncraft", "hand", [("block:copper_block",1)], "copper_ingot", 4, "block:copper_block")
# useful
recipe("kiln", "workbench", [("block:pebblebed",8)], "block:kiln", 1, "block:pebblebed")
recipe("forge", "workbench", [("block:slate",8),("coal",2)], "block:forge", 1, "block:slate")
recipe("anvil", "workbench", [("iron_ingot",3),("block:slate",4)], "block:anvil", 1, "iron_ingot")
recipe("storage_crate", "workbench", [("block:umbrellawood_planks",8)], "block:storage_crate", 1, "block:umbrellawood_planks")
recipe("bedroll", "workbench", [("cloth",3),("fiber",2)], "block:bedroll", 1, "cloth")
recipe("lantern", "workbench", [("iron_ingot",2),("lumen_shard",1)], "block:lantern", 1, "iron_ingot")
recipe("lumen_lamp", "workbench", [("block:glass",2),("lumen_shard",2),("iron_ingot",1)], "block:lumen_lamp", 1, "lumen_shard")
recipe("rain_barrel", "workbench", [("block:umbrellawood_planks",6),("iron_ingot",1)], "block:rain_barrel", 1, "iron_ingot")
recipe("sign", "workbench", [("block:umbrellawood_planks",2),("stick",2)], "block:sign", 1, "block:umbrellawood_planks")
recipe("beacon", "forge", [("block:silver_block",1),("lumen_shard",4),("block:cut_slate",4)], "block:beacon", 1, "lumen_shard")
recipe("lever", "workbench", [("stick",2),("copper_ingot",1)], "block:lever", 1, "copper_ingot")
recipe("pressure_plate", "workbench", [("copper_ingot",2)], "block:pressure_plate", 2, "copper_ingot")
recipe("copper_wire", "workbench", [("copper_ingot",1)], "block:copper_wire", 4, "copper_ingot")
recipe("powered_door", "workbench", [("iron_ingot",3),("block:copper_wire",1)], "block:powered_door", 1, "iron_ingot")
recipe("piston", "workbench", [("iron_ingot",2),("block:umbrellawood_planks",3),("copper_ingot",1)], "block:piston", 1, "iron_ingot")
recipe("lumen_sensor", "workbench", [("lumen_shard",1),("block:glass",1),("block:copper_wire",1)], "block:lumen_sensor", 1, "lumen_shard")

# remove zero-count inputs
for r in recipes:
    r["inputs"] = [i for i in r["inputs"] if i["count"] > 0]

def dump(name, obj):
    with open(os.path.join(RES, name), "w") as f:
        json.dump(obj, f, indent=1, sort_keys=False)

dump("blocks.json", {"version": 1, "blocks": blocks})
dump("items.json", {"version": 1, "items": items})
dump("recipes.json", {"version": 1, "recipes": recipes})
print(f"{len(blocks)} blocks, {len(items)} non-block items, {len(recipes)} recipes")
