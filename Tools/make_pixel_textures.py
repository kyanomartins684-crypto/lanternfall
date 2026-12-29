#!/usr/bin/env python3
"""Minecraft-style pixel-art textures, drawn from code (no photos, no noise gradients).

Reads LanternfallShared/data/blocks.json and items.json and paints:
- 16x16 tiles for the top, side and bottom face of every block, and
- 16x16 item icons with a 1 px dark outline.
Every tile uses the entry's five shared colours (main, 2 darker, 2 lighter), light from top left.
Writes:
  LanternfallShared/textures/blocks_atlas.png   32 columns x 24 rows of 16 px tiles (512 x 384)
  LanternfallShared/textures/blocks_atlas.json  {"tile": 16, "cols": 32, "rows": 24, "tiles": {block: [top, side, bottom]}, "items": {item: tile}}
and copies both to LanternfallGodot/assets/ and Packages/LanternCore/Sources/LanternCore/Resources/.
Block tile index = (id - 1) * 3 + face (0 top, 1 side, 2 bottom). Item icon tile = 198 * 3 + (item id - 1).
Same indices in both games.

Run: python3 tools/make_pixel_textures.py [--preview]
"""
import json
import math
import shutil
import struct
import zlib
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
T = 16
COLS = 32
BLOCKS_JSON = ROOT / "LanternfallShared" / "data" / "blocks.json"
OUT_DIR = ROOT / "LanternfallShared" / "textures"
PREVIEW = "--preview" in __import__("sys").argv

blocks = json.loads(BLOCKS_JSON.read_text())["blocks"]
BY = {b["key"]: b for b in blocks}
ITEMS_JSON = ROOT / "LanternfallShared" / "data" / "items.json"
items = json.loads(ITEMS_JSON.read_text())["items"]
OUTLINE = (26, 20, 18, 255)


def rgb(h):
    h = h.lstrip("#")
    return (int(h[0:2], 16), int(h[2:4], 16), int(h[4:6], 16))


def palette(b):
    c = b["colors"]
    return [rgb(c["deep_shadow"]), rgb(c["shadow"]), rgb(c["main"]), rgb(c["light"]), rgb(c["highlight"])]


def seed_of(key, face=0, salt=0):
    s = 2166136261
    for ch in (key + "|%d|%d" % (face, salt)):
        s = ((s ^ ord(ch)) * 16777619) & 0x7FFFFFFF
    return s


def rnd(seed, x, y, salt=0):
    n = (x * 374761393 + y * 668265263 + salt * 1442695041 + seed * 2654435761) & 0x7FFFFFFF
    n = ((n ^ (n >> 13)) * 1274126177) & 0x7FFFFFFF
    n = n ^ (n >> 16)
    return (n & 0xFFFF) / 65535.0


def mix(a, b, t):
    t = max(0.0, min(1.0, t))
    return (int(a[0] + (b[0] - a[0]) * t), int(a[1] + (b[1] - a[1]) * t), int(a[2] + (b[2] - a[2]) * t))


def darken(c, t):
    return mix(c, (0, 0, 0), t)


def lighten(c, t):
    return mix(c, (255, 255, 255), t)


def rgba(c, a=255):
    return (c[0], c[1], c[2], a)


LOAM = palette(BY["loam"]) if "loam" in BY else [(75, 49, 29), (103, 67, 39), (138, 90, 53), (158, 103, 60), (179, 117, 68)]
SLATE = palette(BY["slate"]) if "slate" in BY else [(52, 53, 58), (79, 81, 87), (110, 113, 120), (140, 144, 152), (170, 174, 182)]
WOOD = [(86, 60, 36), (106, 74, 44), (131, 92, 55), (157, 111, 67), (181, 130, 80)]

PLANTS = {"emberthorn", "reedstalk", "tall_grass", "sunbloom", "emberbell", "skybell", "glowcap", "russcap", "fenlily",
          "hanging_vines", "silkweb", "lumen_crystal"}
LAMPS = {"torch", "lantern", "lumen_lamp"}
METALS = {"cut_slate", "cut_deeprock", "cut_pale_sandstone", "cut_chalkstone", "cut_basalt", "cut_lumenrock", "copper_block",
          "iron_block", "silver_block", "gold_block", "azurite_block", "garnet_block", "aether_portal_core", "lumen_portal_core"}
PANELS = {"bedroll", "hay_bale", "blast_keg", "ladder", "rail", "booster_rail", "copper_wire", "lever", "push_button",
          "pressure_plate", "piston", "timer_box", "flask_stand", "rune_altar", "anvil", "kiln", "stew_cauldron"}
STONES = {"slate", "deeprock", "basalt", "pebblebed", "mossy_pebblebed", "understone", "starstone", "lumenrock", "cloudstone",
          "pale_sandstone", "chalkstone"}
GROUND = {"pale_sand", "rust_sand", "gravelbed", "clay", "fen_mud", "snowpack", "rime_ice", "loam", "tilled_loam", "trail_earth",
          "mossturf", "aether_turf", "cinder_rock", "lumen_soil", "goldturf"}
GRASS = {"mossturf", "aether_turf", "goldturf"}


def mode_of(b):
    k = b["key"]
    txt = str(b.get("texture", "")).lower()
    use = str(b.get("use", "")).lower()
    if k in ("water", "lava"):
        return "liquid"
    if k.endswith("_log"):
        return "log"
    if k.endswith("_leaves"):
        return "leaves"
    if k.endswith("_planks") or k.endswith("_stairs") or k.endswith("_slab") or k.endswith("_door") or k.endswith("_fence") \
            or k in ("workbench", "bookcase", "storage_crate", "loom", "sign"):
        return "planks"
    if k.endswith("_bricks") or k.endswith("_wall"):
        return "bricks"
    if k.endswith("_ore"):
        return "ore"
    if k.endswith("_cloth"):
        return "cloth"
    if k == "glass" or k.endswith("_glass"):
        return "glass"
    if k.endswith("_sapling") or k in PLANTS:
        return "plant"
    if k in LAMPS:
        return "lamp"
    if k in METALS:
        return "metal"
    if k in PANELS:
        return "panel"
    if k in ("pebblebed", "mossy_pebblebed"):
        return "cobble"
    if k in GRASS:
        return "grass"
    if k in STONES or "rock" in txt or "rock" in use:
        return "rock"
    if k in GROUND:
        return "ground"
    return "noise"


class Tile:
    def __init__(self):
        self.px = [None] * (T * T)

    def put(self, x, y, c, a=255):
        if c is not None and 0 <= x < T and 0 <= y < T:
            self.px[y * T + x] = rgba(c, a)

    def get(self, x, y):
        if 0 <= x < T and 0 <= y < T:
            return self.px[y * T + x]
        return None


def pick(pal, v):
    """Pick from the 5 colour ramp with a bias value 0..1."""
    v = max(0.0, min(0.999, v))
    if len(pal) < 5:
        return pal[min(len(pal) - 1, int(v * len(pal)))]
    if v < 0.20:
        return pal[0]
    if v < 0.40:
        return pal[1]
    if v < 0.70:
        return pal[2]
    if v < 0.88:
        return pal[3]
    return pal[4]


def clump_fill(t, pal, seed, bias=0.5, spread=0.36, salt=0):
    """2x2 clumped pixel dithering: the Minecraft-style noise without smooth gradients."""
    for cy in range(8):
        for cx in range(8):
            cv = rnd(seed, cx, cy, salt + 7)
            for dy in range(2):
                for dx in range(2):
                    v = bias + (cv - 0.5) * spread * 1.6 + (rnd(seed, cx * 2 + dx, cy * 2 + dy, salt + 13) - 0.5) * 0.30
                    t.put(cx * 2 + dx, cy * 2 + dy, pick(pal, v))


def edge_shade(t, strength=0.20):
    """Darker bottom and right edge, slightly lighter top and left edge (light from top-left)."""
    for i in range(T):
        for (x, y, f) in ((i, T - 1, 1.0), (T - 1, i, 0.75), (i, 0, -0.35), (0, i, -0.25)):
            c = t.get(x, y)
            if c is None:
                continue
            if f > 0:
                t.put(x, y, darken(c, strength * f))
            else:
                t.put(x, y, lighten(c, strength * 0.5 * (-f)))


def speckle(t, pal, seed, n=18, salt=0):
    for i in range(n):
        x = int(rnd(seed, i, 1, salt) * T)
        y = int(rnd(seed, i, 2, salt) * T)
        c = t.get(x, y)
        if c is None:
            continue
        t.put(x, y, pal[0] if rnd(seed, i, 3, salt) < 0.5 else pal[4])


# --- painters -------------------------------------------------------------

def paint_log(t, pal, key, face, seed):
    if face == 0 or face == 2:
        # rings on the cut top: squarish concentric rings from the centre
        for y in range(T):
            for x in range(T):
                dx = abs(x - 7.5) / 8.0
                dy = abs(y - 7.5) / 8.0
                d = (max(dx, dy) * 0.72 + math.hypot(dx, dy) * 0.28) * 4.2
                if max(dx, dy) > 0.86:
                    c = pick([pal[0], pal[1], pal[1], pal[2]], rnd(seed, x, y))
                else:
                    ring = int(d + 0.5 + (rnd(seed, x, y, 3) - 0.5) * 0.35) % 3
                    c = [pal[1], pal[3], pal[2]][ring] if rnd(seed, x, y, 5) > 0.18 else pal[1]
                t.put(x, y, c)
        edge_shade(t, 0.22)
        return
    for x in range(T):
        tone = 0.42 + (rnd(seed, x, 0, 1) - 0.5) * 0.34
        for y in range(T):
            v = tone + (rnd(seed, x, y, 2) - 0.5) * 0.22
            if x % 4 == 1 and rnd(seed, x, y // 3, 4) < 0.72:
                v -= 0.28   # dark bark groove
            elif x % 4 == 3 and rnd(seed, x, y // 4, 6) < 0.45:
                v += 0.22   # lit ridge
            t.put(x, y, pick(pal, v))
    for k in range(2):
        kx = 3 + int(rnd(seed, k, 9, 8) * 10)
        ky = 3 + int(rnd(seed, k, 10, 8) * 10)
        for (dx, dy) in ((0, 0), (1, 0), (0, 1), (1, 1), (1, -1)):
            t.put(kx + dx, ky + dy, pal[0] if dx == 1 else pal[1])
    edge_shade(t, 0.20)


def paint_leaves(t, pal, key, face, seed):
    # clumped leaf pixels with small gaps: a 2x2 leaf clump per cell, some cells cut open
    for cy in range(8):
        for cx in range(8):
            c0 = rnd(seed, cx, cy, 1)
            gap = c0 < 0.16
            tone = 0.50 + (rnd(seed, cx, cy, 2) - 0.5) * 0.46
            if cx >= 6:
                tone -= 0.14
            if cy >= 6:
                tone -= 0.12
            for dy in range(2):
                for dx in range(2):
                    v = tone + (rnd(seed, cx * 2 + dx, cy * 2 + dy, 4) - 0.5) * 0.30
                    c = pick(pal, v)
                    if gap and rnd(seed, cx * 2 + dx, cy * 2 + dy, 3) < 0.72:
                        t.put(cx * 2 + dx, cy * 2 + dy, pal[0])   # small gap: deep-shadow leaf pixel
                        continue
                    if dx == 0 and dy == 0 and rnd(seed, cx, cy, 5) < 0.40:
                        c = pal[4]
                    elif dx == 1 and dy == 1 and rnd(seed, cx, cy, 6) < 0.30:
                        c = pal[0]
                    t.put(cx * 2 + dx, cy * 2 + dy, c)


def paint_grass(t, pal, key, face, seed):
    if face == 2:
        clump_fill(t, LOAM, seed, bias=0.5)
        speckle(t, LOAM, seed, 14)
        edge_shade(t, 0.2)
        return
    clump_fill(t, pal, seed, bias=0.52, spread=0.30)
    if face == 1:
        # dirt band below a ragged grass fringe
        for x in range(T):
            depth = 3 + int(rnd(seed, x, 1, 21) * 3)
            if rnd(seed, x, 2, 23) < 0.3:
                depth += 1
            for y in range(depth, T):
                v = 0.50 + (rnd(seed, x // 2, y // 2, 25) - 0.5) * 0.34 + (rnd(seed, x, y, 27) - 0.5) * 0.26
                t.put(x, y, pick(LOAM, v))
            for y in range(depth - 1, depth + 1):
                t.put(x, y, pick([pal[1], pal[1], pal[2]], rnd(seed, x, y, 29)))
        speckle(t, LOAM, seed, 16)
    # green blades and a lighter rim on the top row
    for i in range(26):
        bx = int(rnd(seed, i, 31, 3) * T)
        by = int(rnd(seed, i, 32, 3) * 9)
        hgt = 2 + int(rnd(seed, i, 33, 3) * 3)
        for k in range(hgt):
            c = pal[4] if rnd(seed, i, k, 35) < 0.45 else pal[3]
            t.put(bx, by + k, c)
    for x in range(T):
        if rnd(seed, x, 0, 37) < 0.75:
            t.put(x, 0, lighten(pal[3], 0.10))
        if rnd(seed, x, 1, 39) < 0.35:
            t.put(x, 1, pal[3])
    for y in range(T):
        if rnd(seed, 0, y, 41) < 0.55:
            t.put(0, y, lighten(pal[2], 0.10))
    if face == 0:
        edge_shade(t, 0.16)


def paint_ground(t, pal, key, face, seed):
    if key in ("pale_sand", "rust_sand"):
        clump_fill(t, pal, seed, bias=0.55, spread=0.26)
        speckle(t, pal, seed, 26)
    elif key in ("snowpack", "rime_ice"):
        clump_fill(t, pal, seed, bias=0.62, spread=0.24)
        speckle(t, pal, seed, 14)
    elif key in ("tilled_loam", "trail_earth", "fen_mud", "clay", "lumen_soil", "cinder_rock", "gravelbed"):
        clump_fill(t, pal, seed, bias=0.5, spread=0.32)
        speckle(t, pal, seed, 18)
        if key == "tilled_loam":
            for x in range(T):
                t.put(x, 3, pal[0])
                t.put(x, 4, pal[3])
                t.put(x, 9, pal[0])
                t.put(x, 10, pal[3])
                t.put(x, 13, pal[0])
        if key == "trail_earth" or key == "gravelbed":
            for i in range(5):
                x = int(rnd(seed, i, 51) * 14)
                y = int(rnd(seed, i, 52) * 14)
                for (dx, dy) in ((0, 0), (1, 0), (0, 1)):
                    t.put(x + dx, y + dy, pal[3] if i % 2 == 0 else pal[0])
    else:
        clump_fill(t, pal, seed, bias=0.5, spread=0.32)
        speckle(t, pal, seed, 18)
    edge_shade(t, 0.20)


def paint_rock(t, pal, key, face, seed):
    clump_fill(t, pal, seed, bias=0.50, spread=0.30)
    if key in ("chalkstone", "pale_sandstone", "cloudstone"):
        clump_fill(t, pal, seed, bias=0.55, spread=0.24)
    # a few crack pixels: short broken dark lines
    for k in range(3):
        x = 2 + int(rnd(seed, k, 61) * 11)
        y = 2 + int(rnd(seed, k, 62) * 11)
        for s in range(4 + int(rnd(seed, k, 63) * 3)):
            t.put(x, y, pal[0])
            if rnd(seed, k, s, 64) < 0.5:
                x += 1
            else:
                y += 1
    speckle(t, pal, seed, 6)
    edge_shade(t, 0.22)


def paint_cobble(t, pal, key, face, seed):
    # mortar background, then separate rounded stones with their own light/dark sides
    for y in range(T):
        for x in range(T):
            t.put(x, y, mix(pal[0], pal[1], 0.35))
    rows = [(0, 4), (4, 5), (9, 3), (12, 4)]
    for ri, (y0, h) in enumerate(rows):
        x = -int(rnd(seed, ri, 71) * 3)
        ci = 0
        while x < T:
            w = 4 + int(rnd(seed, ri, ci, 72) * 3)
            tone = 0.48 + (rnd(seed, ri, ci, 73) - 0.5) * 0.26
            for yy in range(y0, min(T, y0 + h)):
                for xx in range(max(0, x), min(T, x + w)):
                    ex = xx - x
                    ey = yy - y0
                    if (ex == 0 or ex == w - 1) and (ey == 0 or ey == h - 1):
                        continue   # rounded corners
                    v = tone + (rnd(seed, xx, yy, 74) - 0.5) * 0.24
                    if ey == 0 and ex < w - 1:
                        c = pal[3]
                    elif ey == h - 1 or ex == w - 1:
                        c = pal[1]
                    else:
                        c = pick(pal, v)
                    t.put(xx, yy, c)
            x += w
            ci += 1
    if key == "mossy_pebblebed":
        green = palette(BY["mossturf"]) if "mossturf" in BY else pal
        for i in range(18):
            x = int(rnd(seed, i, 81) * T)
            y = int(rnd(seed, i, 82) * T)
            t.put(x, y, green[3] if i % 2 == 0 else green[2])
    edge_shade(t, 0.18)


def paint_planks(t, pal, seed):
    board = 4
    joint = [int(rnd(seed, b, 91) * 14) + 1 for b in range(5)]
    for y in range(T):
        b = y // board
        for x in range(T):
            yy = y % board
            v = 0.52 + (b % 2) * 0.06 + (rnd(seed, x // 2, y, 93) - 0.5) * 0.22
            if yy == 0:
                c = mix(pal[0], pal[1], 0.45)
            elif yy == 1:
                c = pal[3] if rnd(seed, x, y, 95) > 0.35 else pal[2]
            elif yy == board - 1:
                c = pal[1]
            else:
                c = pick(pal, v)
            if x == joint[b % 5] and yy > 0:
                c = pal[0]
            if yy == 2 and rnd(seed, x // 3, y, 97) < 0.25:
                c = pal[1]
            t.put(x, y, c)
    edge_shade(t, 0.18)


def paint_bricks(t, pal, seed):
    for y in range(T):
        row = y // 4
        off = 4 if row % 2 else 0
        for x in range(T):
            bx = (x + off) % 8
            by = y % 4
            if by == 0 or bx == 0:
                c = mix(pal[0], pal[1], 0.40)
            elif by == 1:
                c = pal[3]
            elif by == 3:
                c = pal[1]
            else:
                c = pick(pal, 0.52 + (rnd(seed, x // 2, y, 101) - 0.5) * 0.24)
            t.put(x, y, c)
    edge_shade(t, 0.18)


def paint_ore(t, pal, seed):
    clump_fill(t, SLATE, seed, bias=0.48, spread=0.28)
    for k in range(5):
        cx = 2 + int(rnd(seed, k, 111) * 11)
        cy = 2 + int(rnd(seed, k, 112) * 11)
        for (dx, dy, v) in ((0, 0, 4), (1, 0, 3), (0, 1, 3), (1, 1, 2), (0, -1, 2)):
            if rnd(seed, k, dx + dy, 113) < 0.85:
                t.put(cx + dx, cy + dy, pal[v])
    edge_shade(t, 0.22)


def paint_cloth(t, pal, seed):
    for y in range(T):
        for x in range(T):
            weave = (x // 2 + y // 2) % 2
            v = 0.50 + (0.12 if weave else -0.08) + (rnd(seed, x, y, 121) - 0.5) * 0.14
            c = pick(pal, v)
            if x % 4 == 0 and y % 2 == 0:
                c = pal[1]
            t.put(x, y, c)
    edge_shade(t, 0.16)


def paint_glass(t, pal, seed):
    for y in range(T):
        for x in range(T):
            edge = x == 0 or y == 0 or x == 15 or y == 15
            if edge:
                c = pal[3] if (x + y) < 15 else pal[1]
                t.put(x, y, c, 235)
            elif x - y in (3, 4, -5):
                t.put(x, y, pal[4], 130)
            elif x - y in (5, -7):
                t.put(x, y, pal[3], 80)
            else:
                t.put(x, y, pal[2], 34)


def paint_liquid(t, pal, key, face, seed):
    # Still water top: light blue tint with small clumped ripples and short dashes (no long stripes).
    # Side / falling water: lighter blue with vertical streaks. 16x16 like every other block.
    water = key == "water"
    a = 205 if water else 240
    tint = (126, 200, 240) if water else (255, 186, 96)

    def tc(c, amt):
        return mix(c, tint, amt)

    if face == 1:
        for x in range(T):
            col_v = 0.58 + (rnd(seed, x, 0, 1) - 0.5) * 0.14
            for y in range(T):
                t.put(x, y, tc(pick(pal, col_v + (rnd(seed, x, y, 2) - 0.5) * 0.10), 0.40), a)
        for i in range(9):
            sx = int(rnd(seed, i, 3) * T)
            sy = int(rnd(seed, i, 4) * T)
            ln = 3 + int(rnd(seed, i, 5) * 6)
            wd = 1 if rnd(seed, i, 6) < 0.6 else 2
            for k in range(ln):
                for dx in range(wd):
                    t.put((sx + dx) % T, (sy + k) % T, tc(pal[4], 0.45), a)
        for i in range(4):
            sx = int(rnd(seed, i, 7) * T)
            sy = int(rnd(seed, i, 8) * T)
            for k in range(2 + int(rnd(seed, i, 9) * 3)):
                t.put(sx % T, (sy + k) % T, tc(pal[1], 0.25), a)
        return
    for y in range(T):
        for x in range(T):
            v = 0.56 + (rnd(seed, x // 2, y // 2, 11) - 0.5) * 0.26 + (rnd(seed, x, y, 12) - 0.5) * 0.14
            t.put(x, y, tc(pick(pal, v), 0.38), a)
    for i in range(10):
        x = int(rnd(seed, i, 13) * T)
        y = int(rnd(seed, i, 14) * T)
        for k in range(2 + (1 if rnd(seed, i, 15) < 0.4 else 0)):
            t.put((x + k) % T, y, tc(pal[4], 0.42), a)
    for i in range(5):
        x = int(rnd(seed, i, 16) * T)
        y = int(rnd(seed, i, 17) * T)
        t.put(x, y, tc(pal[1], 0.20), a)
        t.put((x + 1) % T, y, tc(pal[1], 0.20), a)


def paint_plant(t, pal, key, face, seed):
    if key in ("tall_grass", "reedstalk"):
        for i in range(9):
            bx = 1 + i * 1.7
            h = 6 + int(rnd(seed, i, 141) * 8)
            for y in range(h):
                if rnd(seed, i, y, 143) < 0.14 and y > 2:
                    continue
                px = max(0, min(15, int(bx + math.sin(y * 0.5 + i) * 1.2)))
                t.put(px, 15 - y, pal[3] if y > h - 4 else (pal[2] if rnd(seed, i, y, 145) < 0.7 else pal[1]))
        return
    if key in ("hanging_vines", "silkweb"):
        for i in range(5):
            bx = 2 + i * 3
            for y in range(8 + int(rnd(seed, i, 147) * 8)):
                t.put(bx + (1 if y % 4 == 2 else 0), y, pal[3] if y < 5 else pal[2])
            t.put(bx, 0, pal[4])
        if key == "silkweb":
            for i in range(3):
                t.put(4 + i * 4, 3 + i, pal[4])
                t.put(10 - i * 3, 6 + i, pal[3])
        return
    if key == "lumen_crystal":
        for i in range(4):
            cx = 3 + i * 3
            h = 6 + int(rnd(seed, i, 151) * 6)
            for y in range(h):
                w = 1 if y > int(h * 0.6) else 0
                for dx in range(-w, w + 1):
                    t.put(cx + dx, 15 - y, pal[3] if dx < 0 else pal[2])
            t.put(cx, 15 - h, pal[4])
            t.put(cx - 1, 14, pal[4])
        return
    if key == "emberthorn":
        for y in range(4, 16):
            t.put(7, y, pal[2])
            t.put(8, y, pal[1])
            if y % 3 == 0:
                t.put(5, y, pal[3])
                t.put(10, y - 1, pal[3])
                t.put(4, y, pal[1])
                t.put(11, y - 1, pal[1])
        t.put(7, 2, pal[4])
        return
    if key in ("glowcap", "russcap"):
        for x in range(4, 12):
            t.put(x, 6, pal[4] if x < 8 else pal[3])
            t.put(x, 7, pal[2])
            t.put(x, 5, pal[2] if x in (5, 6, 9, 10) else None)
        for y in range(7, 14):
            t.put(7, y, pal[1])
            t.put(8, y, pal[1])
        t.put(5, 7, pal[3])
        t.put(10, 7, pal[1])
        return
    if key == "fenlily":
        for a in range(16):
            ang = a * math.tau / 16.0
            for r in range(2, 7):
                t.put(7 + int(round(math.cos(ang) * r)), 8 + int(round(math.sin(ang) * r * 0.7)), pal[3] if r < 5 else pal[1])
        t.put(7, 8, pal[4])
        return
    # flowers (sunbloom, emberbell, skybell) and saplings
    if key.endswith("_sapling"):
        leafkey = key[: -len("_sapling")] + "_leaves"
        lp = palette(BY[leafkey]) if leafkey in BY else pal
        stem = WOOD[2]
        for y in range(9, 16):
            t.put(7, y, stem)
            t.put(8, y, WOOD[1])
        for cy in range(3):
            for cx in range(3):
                for dy in range(2):
                    for dx in range(2):
                        if rnd(seed, cx, cy, 161) < 0.16:
                            continue
                        t.put(5 + cx * 2 + dx, 4 + cy * 2 + dy, pick(lp, 0.5 + (rnd(seed, cx * 2 + dx, cy * 2 + dy, 163) - 0.5) * 0.5))
        return
    for y in range(7, 16):
        t.put(7, y, pal[1])
        t.put(8, y, pal[2])
        t.put(6, y, pal[1]) if y > 10 else None
    t.put(5, 11, pal[2])
    t.put(10, 12, pal[2])
    for dy in range(-2, 3):
        for dx in range(-2, 3):
            if abs(dx) + abs(dy) <= 3:
                t.put(7 + dx, 5 + dy, pal[4] if (dx + dy) < 0 else (pal[3] if abs(dx) + abs(dy) < 3 else pal[2]))
    t.put(7, 5, pal[0])


def paint_lamp(t, pal, key, seed):
    if key == "torch":
        for y in range(8, 16):
            t.put(7, y, WOOD[2])
            t.put(8, y, WOOD[1])
        for y in range(3, 8):
            for x in range(6, 10):
                if abs(x - 7.5) + abs(y - 5.5) * 0.7 < 3.2:
                    t.put(x, y, pal[4] if (x + y) < 12 else (pal[3] if y < 6 else pal[2]))
        t.put(7, 2, pal[3])
        t.put(8, 2, pal[2])
        return
    if key == "lumen_lamp":
        clump_fill(t, pal, seed, bias=0.62, spread=0.22)
        for i in range(T):
            t.put(i, 0, pal[1])
            t.put(0, i, pal[1])
            t.put(i, 15, pal[0])
            t.put(15, i, pal[0])
        t.put(2, 2, pal[4])
        t.put(2, 3, pal[4])
        t.put(3, 2, pal[4])
        return
    # lantern: dark frame with a glowing centre
    frame = (60, 52, 46)
    for y in range(4, 13):
        for x in range(5, 11):
            t.put(x, y, frame)
    for y in range(6, 11):
        for x in range(6, 10):
            t.put(x, y, pal[4] if 6 <= x <= 7 and 6 <= y <= 8 else (pal[3] if y < 9 else pal[2]))
    t.put(7, 2, frame)
    t.put(8, 2, frame)
    t.put(7, 3, frame)
    t.put(8, 3, frame)


def paint_metal(t, pal, key, seed):
    clump_fill(t, pal, seed, bias=0.5, spread=0.26)
    for i in range(T):
        t.put(i, 0, pal[4])
        t.put(0, i, pal[3])
        t.put(i, 15, pal[0])
        t.put(15, i, pal[1])
        if i == 1 or i == 14:
            t.put(i, 1, pal[3] if i == 1 else pal[1])
    for (x, y) in ((2, 2), (13, 2), (2, 13), (13, 13)):
        t.put(x, y, pal[4] if x < 8 else pal[1])
        t.put(x + (1 if x < 8 else -1), y, pal[0])
    if "portal" in key:
        for y in range(3, 13):
            for x in range(3, 13):
                d = math.hypot(x - 7.5, y - 7.5)
                if d < 5.0:
                    t.put(x, y, pal[4] if d < 2.2 else (pal[3] if int(d * 2.0) % 2 == 0 else pal[0]))


def paint_panel(t, pal, key, face, seed):
    clump_fill(t, pal, seed, bias=0.5, spread=0.28)
    for i in range(T):
        t.put(i, 0, pal[3])
        t.put(0, i, pal[3])
        t.put(i, 15, pal[0])
        t.put(15, i, pal[0])
    if face == 0 or face == 2:
        return
    sym = pal[4]
    if key in ("kiln", "stew_cauldron", "flask_stand", "anvil", "piston"):
        for y in range(5, 12):
            for x in range(4, 12):
                if abs(x - 7.5) + abs(y - 8.0) < 3.6:
                    t.put(x, y, sym if y < 8 else pal[1])
    elif key in ("bedroll", "hay_bale", "blast_keg"):
        for y in range(5, 11):
            t.put(4, y, sym)
            t.put(11, y, sym)
            t.put(7, y, pal[1])
            t.put(8, y, pal[1])
    elif key in ("rail", "booster_rail", "ladder"):
        for y in range(2, 14):
            t.put(3, y, pal[1])
            t.put(12, y, pal[1])
            if y % 3 == 0:
                for x in range(3, 13):
                    t.put(x, y, pal[3])
    else:
        for y in range(4, 12):
            for x in range(4, 12):
                if y == 4 or y == 11 or x == 4 or x == 11:
                    t.put(x, y, pal[1])
        t.put(10, 8, sym)


def paint_noise(t, pal, seed):
    clump_fill(t, pal, seed, bias=0.5, spread=0.34)
    speckle(t, pal, seed, 10)
    edge_shade(t, 0.20)


def paint_block(b, face):
    key = b["key"]
    pal = palette(b)
    mode = mode_of(b)
    t = Tile()
    seed = seed_of(key, face)
    if mode == "liquid":
        paint_liquid(t, pal, key, face, seed)
    elif mode == "log":
        paint_log(t, pal, key, face, seed)
    elif mode == "leaves":
        paint_leaves(t, pal, key, face, seed)
    elif mode == "grass":
        paint_grass(t, pal, key, face, seed)
    elif mode == "ground":
        paint_ground(t, pal, key, face, seed)
    elif mode == "rock":
        paint_rock(t, pal, key, face, seed)
    elif mode == "cobble":
        paint_cobble(t, pal, key, face, seed)
    elif mode == "planks":
        paint_planks(t, pal, seed)
        edge_shade(t, 0.0)
    elif mode == "bricks":
        paint_bricks(t, pal, seed)
        edge_shade(t, 0.18)
    elif mode == "ore":
        paint_ore(t, pal, seed)
    elif mode == "cloth":
        paint_cloth(t, pal, seed)
    elif mode == "glass":
        paint_glass(t, pal, seed)
    elif mode == "plant":
        paint_plant(t, pal, key, face, seed)
    elif mode == "lamp":
        paint_lamp(t, pal, key, seed)
    elif mode == "metal":
        paint_metal(t, pal, key, seed)
    elif mode == "panel":
        paint_panel(t, pal, key, face, seed)
    else:
        paint_noise(t, pal, seed)
    return t


# --- item icons (16x16, 1 px dark outline, light from top left) -----------

HANDLE = [(74, 51, 31), (110, 76, 45), (140, 97, 56), (168, 121, 72), (190, 142, 88)]


class Icon(Tile):
    def put(self, x, y, c, a=255):
        if c is not None and 0 <= x < T and 0 <= y < T:
            self.px[y * T + x] = rgba(c, a)

    def rect(self, x0, y0, w, h, c):
        for y in range(y0, y0 + h):
            for x in range(x0, x0 + w):
                self.put(x, y, c)

    def line(self, x0, y0, x1, y1, c, thick=1):
        steps = max(abs(x1 - x0), abs(y1 - y0), 1)
        for i in range(steps + 1):
            f = i / steps
            x = int(round(x0 + (x1 - x0) * f))
            y = int(round(y0 + (y1 - y0) * f))
            for dy in range(thick):
                for dx in range(thick):
                    self.put(x + dx, y + dy, c)

    def ball(self, cx, cy, rx, ry, fn):
        for y in range(T):
            for x in range(T):
                if ((x - cx) / rx) ** 2 + ((y - cy) / ry) ** 2 <= 1.0:
                    self.put(x, y, fn(x, y))

    def outline(self):
        """Add the 1 px dark outline around every filled pixel shape."""
        filled = [self.px[i] is not None for i in range(T * T)]
        for y in range(T):
            for x in range(T):
                if self.px[y * T + x] is None:
                    for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1)):
                        nx, ny = x + dx, y + dy
                        if 0 <= nx < T and 0 <= ny < T and filled[ny * T + nx]:
                            self.put(x, y, OUTLINE)
                            break


def ramp_xy(p, x, y, seed, salt=0, spread=0.14):
    """Light from the top left plus a little fixed pixel dither."""
    v = 0.80 + ((7.5 - x) + (7.5 - y)) * 0.038 + (rnd(seed, x, y, salt) - 0.5) * spread
    return pick(p, v)


def item_pile(t, p, seed, cx=7.5, top=6, base=13, half=4.8):
    for y in range(top, base + 1):
        w = half * (y - top + 1) / (base - top + 1)
        for x in range(T):
            if abs(x - cx) <= w:
                t.put(x, y, pick(p, 0.78 - (x - cx) * 0.05 - (y - top) * 0.025 + (rnd(seed, x, y, 5) - 0.5) * 0.30))


def item_gem(t, p, seed):
    for y in range(T):
        for x in range(T):
            if abs(x - 7.5) / 5.0 + abs(y - 7.5) / 5.5 <= 1.0:
                t.put(x, y, ramp_xy(p, x, y, seed, 9, 0.12))
    t.line(7, 4, 7, 11, p[3], 1)


def item_tool(t, p, kind):
    t.line(3, 12, 10, 5, HANDLE[2], 2)
    t.line(3, 12, 4, 11, HANDLE[1], 1)
    if kind == "pickaxe":
        for i, (x, y) in enumerate([(5, 4), (6, 3), (7, 3), (8, 2), (9, 2), (10, 2), (11, 3), (12, 4), (13, 5)]):
            t.rect(x, y, 2, 2, p[4] if i < 4 else (p[3] if i < 7 else p[2]))
        for (x, y) in [(5, 6), (6, 5), (7, 5), (8, 4), (9, 4), (10, 4), (11, 5), (12, 6), (13, 7)]:
            t.put(x, y, p[1])
    elif kind == "axe":
        t.rect(8, 2, 4, 5, p[3])
        t.rect(9, 3, 2, 3, p[4])
        t.rect(12, 3, 1, 5, p[1])
        t.rect(8, 6, 4, 1, p[2])
    elif kind == "shovel":
        t.ball(10.0, 4.0, 2.6, 2.6, lambda x, y: p[4] if x + y < 13 else p[2])
    elif kind == "hoe":
        t.rect(6, 3, 7, 2, p[3])
        t.rect(7, 2, 4, 1, p[4])
        t.rect(11, 5, 2, 2, p[1])
    elif kind == "sword":
        t.line(6, 10, 12, 4, p[3], 2)
        t.line(7, 9, 12, 4, p[4], 1)
        t.line(4, 8, 8, 12, HANDLE[4], 2)
        t.rect(2, 12, 3, 2, HANDLE[1])
    else:  # spear
        t.line(2, 13, 11, 4, HANDLE[2], 2)
        for y in range(1, 7):
            for x in range(9, 15):
                if abs(x - 11.5) + abs(y - 3.5) <= 2.6:
                    t.put(x, y, p[4] if x + y < 15 else p[2])


def item_armor(t, p, kind):
    if kind == "hood":
        for y in range(2, 10):
            w = 2 + (y - 2) * 0.9
            for x in range(T):
                if abs(x - 7.5) <= w:
                    t.put(x, y, pick(p, 0.80 - (x - 5) * 0.04 - (y - 2) * 0.05))
        t.rect(4, 9, 8, 3, p[2])
        t.rect(5, 10, 6, 2, p[0])
        t.rect(5, 3, 3, 2, p[4])
    elif kind == "coat":
        t.rect(5, 2, 6, 2, p[3])
        t.rect(3, 4, 10, 9, p[2])
        t.rect(2, 5, 2, 5, p[1])
        t.rect(12, 5, 2, 5, p[1])
        t.rect(4, 4, 3, 2, p[4])
        t.rect(7, 4, 2, 8, p[0])
        t.rect(9, 4, 2, 2, p[3])
    elif kind == "leggings":
        t.rect(4, 2, 8, 3, p[3])
        t.rect(4, 5, 3, 9, p[2])
        t.rect(9, 5, 3, 9, p[2])
        t.rect(4, 5, 1, 8, p[3])
        t.rect(7, 5, 2, 4, p[0])
        t.rect(4, 6, 3, 1, p[1])
        t.rect(9, 6, 3, 1, p[1])
    else:  # boots
        t.rect(3, 5, 4, 8, p[2])
        t.rect(9, 5, 4, 8, p[2])
        t.rect(3, 11, 5, 2, p[1])
        t.rect(8, 11, 5, 2, p[1])
        t.rect(3, 5, 4, 2, p[3])
        t.rect(9, 5, 4, 2, p[3])
        t.rect(3, 13, 5, 1, p[0])
        t.rect(8, 13, 5, 1, p[0])


def item_bottle(t, p, empty=False):
    t.rect(7, 1, 2, 1, HANDLE[1])
    t.rect(7, 2, 2, 4, p[3])
    for y in range(5, 14):
        for x in range(4, 12):
            if y == 5 and (x < 6 or x > 9):
                continue
            if y == 13 and (x == 4 or x == 11):
                continue
            if empty:
                c = p[3] if x < 8 else p[1]
            else:
                c = pick(p, 0.85 - (x - 4) * 0.05 - (y - 5) * 0.015)
            t.put(x, y, c)
    if not empty:
        t.rect(5, 7, 2, 4, p[4])
        t.rect(5, 12, 6, 1, p[0])
    else:
        t.rect(5, 8, 1, 3, p[4])


def item_seeds(t, p):
    for i, (x, y) in enumerate([(5, 6), (9, 5), (7, 9), (11, 9), (6, 11), (10, 12)]):
        t.rect(x, y, 2, 2, p[2] if i % 2 == 0 else p[3])
        t.put(x, y, p[4])
        t.put(x + 1, y + 1, p[1])


def item_food(t, p, key, desc, seed):
    if "powder" in desc or "pile" in desc:
        item_pile(t, p, seed)
    elif "bundle" in desc:  # moonwheat
        for i in range(4):
            t.line(4 + i * 2, 13, 8 + i * 2, 3, p[2 + (i % 2)], 2)
        t.rect(6, 7, 6, 2, p[1])
        t.put(11, 3, p[4])
    elif "loaf" in desc:  # bread
        t.ball(7.5, 8.5, 6.0, 3.2, lambda x, y: pick(p, 0.80 - (y - 5) * 0.10 + (rnd(seed, x, y, 2) - 0.5) * 0.15))
        for x in (5, 8, 11):
            t.line(x, 5, x + 2, 7, p[1], 1)
        t.rect(4, 6, 3, 1, p[4])
    elif "orange root" in desc:  # sunroot
        for y in range(4, 14):
            w = 4.5 - (y - 4) * 0.38
            for x in range(T):
                if w > 0 and abs(x - (7.5 - (y - 4) * 0.25)) <= w:
                    t.put(x, y, pick(p, 0.85 - (y - 4) * 0.05))
        t.line(9, 3, 12, 2, (78, 148, 60), 2)
        t.put(10, 3, (110, 190, 80))
    elif desc == "oval tuber" or desc == "oval":  # potato, egg
        rx, ry = (4.8, 5.5) if "oval" == desc else (4.0, 5.0)
        t.ball(7.5, 7.8, rx, ry, lambda x, y: pick(p, 0.78 - (x + y - 15) * 0.035 + (rnd(seed, x, y, 4) - 0.5) * 0.12))
        if "baked" in key or "split" in desc:
            t.rect(6, 7, 5, 2, (250, 226, 130))
            t.put(8, 7, (255, 246, 180))
    elif "round root" in desc:  # emberbeet
        t.ball(7.5, 9.2, 4.6, 4.2, lambda x, y: pick(p, 0.80 - (x + y - 16) * 0.05 + (rnd(seed, x, y, 6) - 0.5) * 0.12))
        t.rect(7, 3, 2, 2, (78, 148, 60))
        t.put(6, 3, (110, 190, 80))
        t.put(9, 3, (110, 190, 80))
    elif "gourd" in desc:  # pumpkin
        t.ball(7.5, 9.0, 5.4, 4.4, lambda x, y: p[1] if x in (4, 7, 10) else (p[4] if x in (3, 6) and y < 8 else p[2]))
        t.rect(7, 2, 2, 2, (78, 110, 45))
        t.put(9, 2, (100, 140, 60))
    elif "pie" in desc:
        t.ball(7.5, 8.0, 5.8, 4.0, lambda x, y: p[3] if ((x - 7.5) / 5.8) ** 2 + ((y - 8.0) / 4.0) ** 2 > 0.72 else p[2])
        t.rect(4, 4, 3, 1, p[4])
        for (x, y) in [(6, 7), (8, 6), (10, 8), (7, 9), (9, 10)]:
            t.put(x, y, p[1])
    elif "red wedge" in desc:  # dewmelon slice
        for y in range(4, 13):
            half = (y - 3) * 0.55
            for x in range(T):
                if abs(x - 7.5) <= half:
                    t.put(x, y, p[2] if y < 11 else (60, 150, 60))
        t.rect(6, 6, 2, 1, (240, 240, 200))
        t.put(9, 8, (240, 240, 200))
        t.rect(5, 12, 6, 1, (50, 120, 50))
    elif "berry pair" in desc:
        for (cx, cy) in ((5.5, 8.0), (10.0, 9.0)):
            t.ball(cx, cy, 3.0, 3.0, lambda x, y: ramp_xy(p, x, y, seed, 4, 0.12))
        t.put(4, 6, p[4])
        t.put(9, 7, p[4])
        t.rect(7, 4, 1, 2, (60, 110, 45))
    elif "round fruit" in desc:  # apple
        t.ball(7.5, 9.0, 4.6, 4.4, lambda x, y: ramp_xy(p, x, y, seed, 7, 0.10))
        t.rect(7, 2, 1, 2, HANDLE[1])
        t.put(8, 2, (70, 130, 50))
        t.put(9, 2, (90, 160, 60))
    elif "jar" in desc:  # honey
        t.rect(4, 5, 8, 8, p[2])
        t.rect(5, 4, 6, 1, p[3])
        t.rect(5, 3, 6, 1, HANDLE[2])
        t.rect(5, 6, 2, 4, p[4])
        t.rect(4, 12, 8, 1, p[0])
    elif "bottle" in desc:
        item_bottle(t, p, False)
    elif "wedge" in desc:  # cheese
        for y in range(5, 13):
            w = 5 - (y - 5) * 0.5 if y < 10 else 2.5
            for x in range(T):
                if abs(x - 7.5) <= w:
                    t.put(x, y, p[3] if y < 7 else p[2])
        for (x, y) in [(6, 9), (9, 8), (8, 10), (5, 11)]:
            t.put(x, y, p[1])
    elif "cut" in desc:  # raw and roast meat
        t.ball(7.0, 8.5, 5.2, 3.8, lambda x, y: ramp_xy(p, x, y, seed, 8, 0.14))
        t.rect(3, 11, 2, 2, (240, 232, 210))
        t.rect(4, 11, 1, 1, (210, 200, 180))
    elif "drumstick" in desc:
        t.ball(6.5, 6.8, 4.6, 3.8, lambda x, y: ramp_xy(p, x, y, seed, 9, 0.14))
        t.line(9, 9, 13, 13, (235, 225, 200), 2)
        t.put(6, 5, p[4])
    elif "fish" in desc:
        for y in range(5, 11):
            half = 4.0 * math.sqrt(max(0.0, 1 - ((y - 7.5) / 3.0) ** 2))
            for x in range(2, 12):
                if abs(x - 6.0) <= half:
                    t.put(x, y, p[3] if y < 7 else p[2])
        for y in range(4, 12):
            w = 2.5 - abs(y - 7.5) * 0.4
            if w > 0:
                for x in range(11, 11 + int(w) + 1):
                    t.put(x, y, p[1])
        t.put(4, 7, (30, 30, 35))
        if "grilled" in desc:
            for x in (5, 7, 9):
                t.put(x, 6, p[0])
                t.put(x, 8, p[0])
    elif "eel" in desc:
        pts = [(3, 11), (4, 9), (5, 7), (7, 6), (9, 6), (11, 7), (12, 9), (12, 11), (11, 12)]
        for i, (x, y) in enumerate(pts):
            t.rect(x, y, 2, 2, p[3] if i < 4 else p[2])
        t.put(5, 7, p[4])
        t.put(11, 8, p[4])
        t.put(3, 11, p[1])
    elif "bowl" in desc:
        for y in range(8, 14):
            w = 5.5 - (y - 8) * 0.65
            for x in range(T):
                if abs(x - 7.5) <= w:
                    t.put(x, y, p[3] if x < 7 else p[2])
        t.rect(2, 7, 12, 2, p[2])
        t.rect(3, 7, 10, 1, p[4])
        if "vegetables" in desc:
            for (x, y, c) in [(5, 6, (240, 140, 40)), (7, 5, (90, 170, 60)), (9, 6, (210, 70, 60)), (8, 7, (250, 220, 100))]:
                t.rect(x, y, 2, 2, c)
        else:
            for (x, y) in [(5, 6), (8, 5), (10, 6)]:
                t.rect(x, y, 2, 2, p[4])
    else:  # cookie
        t.ball(7.5, 7.5, 4.8, 4.8, lambda x, y: pick(p, 0.80 - (x + y - 15) * 0.04))
        for (x, y) in [(5, 6), (9, 5), (7, 9), (10, 10), (5, 10)]:
            t.rect(x, y, 2, 2, HANDLE[0])


def item_material(t, p, key, desc, seed):
    if "ingot" in key or "small bar" in desc or key == "brick":
        for y in range(5, 9):
            for x in range(3 + (y - 5), 12 + (y - 5)):
                t.put(x, y, pick(p, 0.92 - (y - 5) * 0.07 + (rnd(seed, x, y, 3) - 0.5) * 0.12))
        for y in range(9, 13):
            for x in range(5, 14):
                t.put(x, y, pick(p, 0.44 - (y - 9) * 0.04 + (rnd(seed, x, y, 4) - 0.5) * 0.12))
    elif "powder" in desc:
        item_pile(t, p, seed)
    elif "thin crystal" in desc:
        for y in range(3, 13):
            w = max(0.0, 2.2 - abs(y - 7.5) * 0.35)
            for x in range(T):
                if abs(x - 7.5) <= w:
                    t.put(x, y, p[4] if x < 7.5 else p[3])
            t.put(7, y, p[4])
        t.rect(6, 5, 1, 2, (255, 255, 255))
    elif "rod" in desc:  # stick, bone
        if "knobbed" in desc:
            t.line(4, 11, 11, 4, p[3], 2)
            for (x, y) in [(3, 10), (4, 12), (11, 3), (13, 5)]:
                t.rect(x, y, 2, 2, p[4] if x < 8 else p[3])
        else:
            t.line(3, 12, 12, 3, p[2], 2)
            t.put(12, 3, p[4])
            t.put(13, 2, p[4])
    elif "chip" in desc:  # flint
        for y in range(4, 13):
            w = (y - 4) * 0.55 + 0.8
            for x in range(T):
                if abs(x - 9.0) <= w and (T - 1 - x) > (y - 4) * 0.5:
                    t.put(x, y, pick(p, 0.85 - (x + y - 14) * 0.05))
        t.put(7, 6, p[4])
    elif key in ("clay_ball", "snowball", "slime_gel"):
        ry = 4.2 if key == "slime_gel" else 4.8
        t.ball(7.5, 8.0, 4.8, ry, lambda x, y: ramp_xy(p, x, y, seed, 5, 0.10))
        t.rect(5, 5, 2, 2, p[4])
    elif "coil" in desc or "rope" in key:
        for y in range(4, 13):
            for x in range(3, 13):
                d = math.hypot(x - 7.5, (y - 8.5) * 1.15)
                if 2.2 <= d <= 4.6:
                    t.put(x, y, pick(p, 0.80 - (x + y - 14) * 0.045 + ((x + y) % 2) * 0.12))
        t.put(6, 5, p[4])
    elif "stretched skin" in desc:  # hide
        t.ball(7.5, 8.0, 5.5, 4.5, lambda x, y: ramp_xy(p, x, y, seed, 6, 0.14))
        for (x, y) in [(3, 4), (12, 4), (3, 11), (12, 11)]:
            t.put(x, y, p[1])
    elif "fluffy" in desc:  # fleece
        for (cx, cy, r) in [(6, 7, 3.0), (9.5, 6.5, 3.2), (8, 9.5, 3.4), (5, 10, 2.4), (11, 9.5, 2.4)]:
            t.ball(cx, cy, r, r, lambda x, y: ramp_xy(p, x, y, seed, 7, 0.10))
    elif "quill" in desc or "feather" in desc or "plume" in desc:
        t.line(3, 13, 11, 4, p[3], 1)
        for i, (x, y) in enumerate([(4, 10), (5, 9), (6, 8), (7, 7), (8, 6), (9, 5)]):
            t.rect(x - 1, y + 1, 2, 1, p[2])
            t.rect(x + 1, y - 1, 2, 1, p[4] if i % 2 else p[3])
        t.put(12, 3, p[4])
    elif "pouch" in desc:
        t.ball(7.5, 9.5, 3.8, 3.8, lambda x, y: ramp_xy(p, x, y, seed, 8, 0.14))
        t.rect(6, 3, 4, 2, p[1])
        t.rect(5, 4, 6, 1, p[3])
    elif "emblem" in desc:  # root, frost and star sigils
        t.ball(7.5, 7.5, 5.4, 5.4, lambda x, y: p[3] if math.hypot(x - 7.5, y - 7.5) > 4.2 else p[2])
        if key == "root_sigil":
            for y in range(5, 11):
                for x in range(4, 12):
                    if abs(x - 7.5) <= (y - 4) * 0.55:
                        t.put(x, y, p[4])
            t.put(7, 6, p[1])
            t.put(8, 7, p[1])
        elif key == "frost_sigil":
            t.line(8, 3, 8, 11, p[4], 1)
            t.line(4, 6, 12, 9, p[4], 1)
            t.line(12, 6, 4, 9, p[4], 1)
            for (x, y) in [(7, 6), (9, 6), (7, 9), (9, 9)]:
                t.put(x, y, p[1])
        else:
            for y in range(T):
                for x in range(T):
                    dx, dy = abs(x - 7.5), abs(y - 7.5)
                    if dx + dy < 4.2 and (dx < 1.2 or dy < 1.2 or dx + dy < 2.0):
                        t.put(x, y, p[4])
    elif "orb" in desc:  # ember core
        item_gem(t, p, seed)
        t.rect(5, 5, 2, 2, p[4])
    elif "faceted" in desc:
        item_gem(t, p, seed)
    elif "sheet" in desc:  # paper
        for y in range(3, 13):
            for x in range(4, 12):
                t.put(x, y, p[3] if x < 6 else p[2])
        for y in range(6, 11, 2):
            for x in range(5, 11):
                t.put(x, y, p[1])
        t.put(11, 3, p[0])
    elif "bound cover" in desc:  # book
        t.rect(3, 2, 10, 12, p[2])
        t.rect(3, 2, 2, 12, p[1])
        t.rect(5, 3, 7, 2, p[3])
        t.rect(8, 8, 3, 3, p[4])
        t.put(9, 9, p[1])
        t.rect(5, 12, 8, 2, (240, 234, 214))
    else:  # generic lump
        t.ball(7.5, 8.5, 4.6, 4.4, lambda x, y: ramp_xy(p, x, y, seed, 10, 0.14))
        t.put(5, 6, p[4])


def item_gear(t, p, key, seed):
    if key == "bow":
        for i in range(-72, 73, 8):
            a = math.radians(i)
            x = int(round(5.0 + math.cos(a) * 6.8))
            y = int(round(7.5 + math.sin(a) * 6.2))
            t.rect(x, y, 2, 1, p[2] if i < 20 else p[1])
            if i < -20:
                t.put(x, y, p[4])
        t.rect(5, 2, 1, 12, p[3])
        t.put(5, 1, p[4])
        t.put(5, 13, p[4])
    elif key in ("arrow", "fire_arrow"):
        t.line(3, 12, 11, 4, HANDLE[2], 1)
        t.line(4, 12, 12, 4, HANDLE[3], 1)
        t.rect(11, 2, 3, 3, p[4] if key == "arrow" else p[3])
        t.put(13, 2, p[4] if key == "fire_arrow" else p[2])
        for (x, y, c) in [(2, 11, p[4]), (3, 13, p[3]), (4, 10, p[3]), (2, 13, p[1])]:
            t.put(x, y, c)
        if key == "fire_arrow":
            for (x, y, c) in [(12, 1, p[4]), (14, 3, p[4]), (13, 4, p[3]), (10, 1, p[3])]:
                t.put(x, y, c)
    elif key == "shield":
        for y in range(T):
            for x in range(T):
                d = math.hypot(x - 7.5, y - 7.5)
                if d <= 5.8:
                    t.put(x, y, p[4] if d > 4.6 and x + y < 15 else (p[1] if d > 4.6 else p[2]))
        t.rect(7, 7, 2, 2, p[3])
        t.put(7, 7, p[4])
    elif key == "fishing_rod":
        t.line(3, 13, 12, 2, p[2], 2)
        t.put(12, 2, p[4])
        t.put(11, 3, p[3])
        for y in range(3, 11):
            t.put(13, y, p[4])
        t.rect(12, 11, 2, 2, p[1])
        t.put(11, 12, p[0])
    elif key in ("water_pail", "lava_pail", "empty_pail"):
        for y in range(5, 13):
            half = 4.5 - (y - 5) * 0.25
            for x in range(T):
                if abs(x - 7.5) <= half:
                    t.put(x, y, p[3] if x < 7 else (p[1] if x > 9 else p[2]))
        t.rect(3, 5, 10, 1, p[4])
        if key != "empty_pail":
            t.rect(4, 4, 8, 1, p[2])
            t.put(5, 4, p[4])
        for (x, y) in [(5, 3), (6, 2), (9, 2), (10, 3)]:
            t.put(x, y, p[3] if x < 8 else p[1])
    elif key == "fire_striker":
        for y in range(4, 12):
            for x in range(3, 11):
                d = math.hypot(x - 7.0, y - 8.0)
                if 2.6 <= d <= 4.2 and x < 10:
                    t.put(x, y, p[3] if x + y < 13 else p[2])
        for y in range(5, 11):
            for x in range(9, 14):
                if abs(x - 11.5) + abs(y - 8) <= 2.6:
                    t.put(x, y, p[4] if x + y < 17 else p[2])
    elif key == "shears":
        t.line(3, 12, 11, 3, p[3], 1)
        t.line(5, 13, 12, 4, p[2], 1)
        for y in range(8, 13):
            for x in range(2, 7):
                d = math.hypot(x - 4.0, y - 10.0)
                if 1.4 <= d <= 2.6:
                    t.put(x, y, p[1])
        t.rect(6, 6, 2, 2, p[4])
    elif key == "compass":
        t.ball(7.5, 7.5, 5.8, 5.8, lambda x, y: p[1] if math.hypot(x - 7.5, y - 7.5) > 4.8 else (p[3] if x + y < 15 else p[2]))
        t.line(5, 10, 10, 5, p[4], 1)
        t.put(10, 5, p[0])
        t.put(7, 8, p[4])
    elif key == "clock":
        def face(x, y):
            d = math.hypot(x - 7.5, y - 7.5)
            if d > 4.6:
                return p[1]
            return (60, 70, 120) if (y <= 7 and x >= 7) else p[3]
        t.ball(7.5, 7.5, 5.8, 5.8, face)
        t.rect(7, 4, 2, 2, (250, 220, 90))
        t.put(6, 9, (230, 230, 240))
        t.put(8, 9, (230, 230, 240))
    elif key == "map":
        for y in range(3, 13):
            for x in range(2, 14):
                fold = (x - 2) // 4
                t.put(x, y, p[3] if y < 6 else (p[2] if fold % 2 == 0 else (p[1] if y > 9 else p[2])))
        for x in (3, 7, 10):
            t.rect(x, 3, 1, 10, p[1])
        t.rect(5, 6, 2, 2, (70, 140, 60))
        t.put(9, 9, (200, 60, 50))
        t.put(12, 6, (200, 60, 50))
    elif key == "spyglass":
        t.line(2, 12, 11, 3, p[2], 3)
        t.line(2, 12, 4, 10, p[1], 3)
        t.rect(11, 2, 3, 3, p[4])
        t.put(9, 5, p[1])
        t.put(7, 7, p[1])
    elif key == "saddle":
        for y in range(4, 13):
            for x in range(2, 14):
                if abs(x - 7.5) <= 4.5 and y >= 5 + int(abs(x - 7.5) * 0.5):
                    t.put(x, y, p[3] if y < 7 else p[2])
        t.rect(3, 8, 2, 3, p[1])
        t.rect(11, 8, 2, 3, p[1])
        t.rect(7, 3, 2, 2, p[4])
        t.rect(7, 12, 2, 2, p[1])
    elif key == "lead_rope":
        for y in range(4, 13):
            for x in range(3, 13):
                d = math.hypot(x - 7.5, (y - 8.5) * 1.15)
                if 2.2 <= d <= 4.6:
                    t.put(x, y, pick(p, 0.80 - (x + y - 14) * 0.045 + ((x + y) % 2) * 0.12))
        t.put(6, 5, p[4])
    elif key == "name_tag":
        t.rect(5, 5, 8, 6, p[2])
        t.rect(5, 5, 8, 2, p[3])
        t.put(6, 7, p[0])
        t.put(6, 6, p[0])
        t.line(4, 4, 2, 2, p[1], 1)
        t.put(7, 8, p[4])
    elif key == "boat":
        for y in range(7, 13):
            w = 5.5 - (y - 7) * 0.55
            for x in range(T):
                if abs(x - 7.5) <= w:
                    t.put(x, y, p[3] if y == 7 else (p[2] if 4 < x < 11 else p[1]))
        t.rect(4, 5, 2, 2, p[1])
        t.rect(10, 5, 2, 2, p[1])
    elif key == "rail_cart":
        t.rect(4, 5, 8, 6, p[2])
        t.rect(4, 5, 8, 2, p[3])
        t.rect(5, 7, 6, 3, p[1])
        t.rect(3, 11, 2, 2, p[0])
        t.rect(11, 11, 2, 2, p[0])
        t.put(4, 12, p[3])
        t.put(12, 12, p[3])
    elif key == "glider_wings":
        for y in range(4, 12):
            w = (11 - y) * 0.55 + 2
            for x in range(T):
                if 7.5 - w <= x <= 7.5 + w:
                    t.put(x, y, p[3] if (x < 7.5) == (y < 7) else p[2])
        t.rect(7, 4, 2, 9, p[1])
    elif key == "grapple_hook":
        t.line(7, 13, 7, 5, p[2], 2)
        t.line(4, 5, 10, 5, p[3], 1)
        t.rect(3, 3, 2, 3, p[4])
        t.rect(10, 3, 2, 3, p[4])
        t.rect(6, 2, 3, 2, p[4])
        t.put(7, 13, p[0])
    else:  # starfall blade
        t.line(4, 12, 11, 3, p[2], 2)
        t.line(5, 11, 11, 3, p[4], 1)
        t.line(3, 9, 7, 13, HANDLE[4], 2)
        t.rect(2, 12, 3, 2, HANDLE[1])
        for (x, y) in [(9, 2), (12, 5), (7, 5), (11, 8)]:
            t.put(x, y, p[4])
            t.put(x - 1, y, p[3])
            t.put(x + 1, y, p[3])
            t.put(x, y - 1, p[3])
            t.put(x, y + 1, p[3])


def paint_item(it):
    t = Icon()
    p = palette(it)
    key = it["key"]
    cat = it["category"]
    desc = str(it.get("texture", "")).split(";")[0].lower()
    seed = seed_of(key, 7, 3)
    if cat == "dye":
        item_pile(t, p, seed)
    elif cat == "tool":
        item_tool(t, p, key.rsplit("_", 1)[-1])
    elif cat == "armor":
        item_armor(t, p, key.rsplit("_", 1)[-1])
    elif cat == "potion" or key in ("empty_flask", "milk_flask"):
        item_bottle(t, p, key == "empty_flask")
    elif cat == "seed":
        item_seeds(t, p)
    elif cat == "food":
        item_food(t, p, key, desc, seed)
    elif cat == "gear":
        item_gear(t, p, key, seed)
    else:
        item_material(t, p, key, desc, seed)
    t.outline()
    return t


def write_png(path, width, height, pixels):
    raw = bytearray()
    for y in range(height):
        raw.append(0)
        for x in range(width):
            raw.extend(pixels[y * width + x])
    def chunk(tag, data):
        c = struct.pack(">I", len(data)) + tag + data
        return c + struct.pack(">I", zlib.crc32(tag + data) & 0xFFFFFFFF)
    png = b"\x89PNG\r\n\x1a\n"
    png += chunk(b"IHDR", struct.pack(">IIBBBBB", width, height, 8, 6, 0, 0, 0))
    png += chunk(b"IDAT", zlib.compress(bytes(raw), 9))
    png += chunk(b"IEND", b"")
    Path(path).write_bytes(png)


def main():
    block_tile_count = len(blocks) * 3
    total_tiles = block_tile_count + len(items)
    rows = (total_tiles + COLS - 1) // COLS
    w = COLS * T
    h = rows * T
    px = [(0, 0, 0, 0)] * (w * h)
    tiles = {}
    item_tiles = {}
    for i, b in enumerate(blocks):
        base = i * 3
        for face in range(3):
            ti = base + face
            ox = (ti % COLS) * T
            oy = (ti // COLS) * T
            t = paint_block(b, face)
            for y in range(T):
                for x in range(T):
                    c = t.px[y * T + x]
                    px[(oy + y) * w + ox + x] = c if c is not None else (0, 0, 0, 0)
        tiles[b["key"]] = [base, base + 1, base + 2]
    for j, it in enumerate(items):
        ti = block_tile_count + j
        ox = (ti % COLS) * T
        oy = (ti // COLS) * T
        t = paint_item(it)
        for y in range(T):
            for x in range(T):
                c = t.px[y * T + x]
                px[(oy + y) * w + ox + x] = c if c is not None else (0, 0, 0, 0)
        item_tiles[it["key"]] = ti
    OUT_DIR.mkdir(parents=True, exist_ok=True)
    atlas = OUT_DIR / "blocks_atlas.png"
    write_png(atlas, w, h, px)
    meta = {"tile": T, "cols": COLS, "rows": rows, "tiles": tiles, "items": item_tiles}
    (OUT_DIR / "blocks_atlas.json").write_text(json.dumps(meta, indent=1) + "\n")
    for dst in (ROOT / "LanternfallGodot" / "assets", ROOT / "Packages" / "LanternCore" / "Sources" / "LanternCore" / "Resources"):
        dst.mkdir(parents=True, exist_ok=True)
        shutil.copyfile(atlas, dst / "blocks_atlas.png")
        shutil.copyfile(OUT_DIR / "blocks_atlas.json", dst / "blocks_atlas.json")
    print("pixel atlas: %dx%d, %d blocks (%d tiles), %d item icons, %d tiles -> %s" % (w, h, len(blocks), block_tile_count, len(items), total_tiles, atlas))
    if PREVIEW:
        # enlarged 8x preview of the block atlas for a quick look
        s = 6
        pw, ph = w * s, h * s
        ppx = [(0, 0, 0, 0)] * (pw * ph)
        for y in range(h):
            for x in range(w):
                c = px[y * w + x]
                for dy in range(s):
                    for dx in range(s):
                        ppx[(y * s + dy) * pw + x * s + dx] = c
        write_png("/tmp/lf_atlas_preview.png", pw, ph, ppx)
        print("preview -> /tmp/lf_atlas_preview.png")


if __name__ == "__main__":
    main()
