package com.lanternfall.game

import android.graphics.Bitmap
import android.graphics.Color
import kotlin.math.abs

/** Code-made 8 x 5 tile atlas (16 x 16 tiles), same palette family as the Mac texture painter. */
object TextureAtlas {
    const val TILE = Blocks.TILE
    const val COLS = Blocks.COLS
    const val ROWS = Blocks.ROWS
    const val W = Blocks.ATLAS_W
    const val H = Blocks.ATLAS_H

    fun make(): Bitmap {
        val bmp = Bitmap.createBitmap(W, H, Bitmap.Config.ARGB_8888)
        fillTile(bmp, Blocks.T_MOSS_TOP) { x, y -> vary(0x5AA34A, x, y, 18) }
        fillTile(bmp, Blocks.T_MOSS_SIDE) { x, y ->
            if (y < 4) vary(0x5AA34A, x, y, 14)
            else if (y == 4) vary(0x4E8A3E, x, y, 10)
            else vary(0x7A5333, x, y, 16)
        }
        fillTile(bmp, Blocks.T_LOAM) { x, y -> vary(0x7A5333, x, y, 18) }
        fillTile(bmp, Blocks.T_SLATE) { x, y ->
            val band = if (((x / 5 + y / 3) % 2) == 0) 0x7C7E82 else 0x6E7074
            vary(band, x, y, 10)
        }
        fillTile(bmp, Blocks.T_SAND) { x, y -> vary(0xDCCB8A, x, y, 10) }
        fillTile(bmp, Blocks.T_LOG_SIDE) { x, y ->
            val stripe = if (x % 4 == 0) -18 else 0
            vary(0x7A5A3A, x, y, 10, stripe)
        }
        fillTile(bmp, Blocks.T_LOG_TOP) { x, y ->
            val ring = abs((x - 8) * (x - 8) + (y - 8) * (y - 8)) % 20 < 6
            vary(if (ring) 0xB08A5A else 0x9A7448, x, y, 8)
        }
        fillTile(bmp, Blocks.T_LEAVES) { x, y ->
            val hole = ((x * 7 + y * 13) % 11) == 0
            vary(if (hole) 0x2C6A2A else 0x3E8A3A, x, y, 20)
        }
        fillTile(bmp, Blocks.T_PLANKS) { x, y ->
            val line = if (y % 4 == 0) -20 else if ((x + y / 4 * 5) % 16 == 0) -12 else 0
            vary(0xB98B5A, x, y, 8, line)
        }
        fillTile(bmp, Blocks.T_PEBBLE) { x, y ->
            val stone = ((x / 3) + (y / 3)) % 2 == 0
            val dot = ((x % 3) == 1 && (y % 3) == 1)
            vary(if (dot) 0x9A9890 else if (stone) 0x8C8A84 else 0x7C7A74, x, y, 9)
        }
        fillTile(bmp, Blocks.T_SNOW) { x, y -> vary(0xEEF3F6, x, y, 6) }
        fillTile(bmp, Blocks.T_FEN_MUD) { x, y -> vary(0x4E5A44, x, y, 14, if ((x + y) % 7 == 0) -10 else 0) }
        fillTile(bmp, Blocks.T_GOLD_TOP) { x, y -> vary(0xBAA84E, x, y, 16) }
        fillTile(bmp, Blocks.T_GOLD_SIDE) { x, y ->
            if (y < 4) vary(0xBAA84E, x, y, 14) else vary(0x7A5333, x, y, 16)
        }
        fillTile(bmp, Blocks.T_WATER) { x, y ->
            val wave = if ((y + x / 4) % 5 == 0) 14 else 0
            vary(0x3F7FD0, x, y, 10, wave)
        }
        oreTile(bmp, Blocks.T_COAL_ORE, 0x2A2A2C)
        oreTile(bmp, Blocks.T_COPPER_ORE, 0xC8703A)
        oreTile(bmp, Blocks.T_IRON_ORE, 0xD2B48C)
        oreTile(bmp, Blocks.T_SILVER_ORE, 0xE2E8F0)
        oreTile(bmp, Blocks.T_VOID_ORE, 0x8A50D8)
        fillTile(bmp, Blocks.T_LUMEN) { x, y ->
            val glow = if ((x + y) % 6 < 2) 22 else 0
            vary(0x58E0E8, x, y, 12, glow)
        }
        fillTile(bmp, Blocks.T_RIME_ICE) { x, y -> vary(0x9CC8E0, x, y, 12, if ((x - y) % 8 == 0) 18 else 0) }
        fillTile(bmp, Blocks.T_CHALK) { x, y -> vary(0xD8D2C2, x, y, 9) }
        fillTile(bmp, Blocks.T_BASALT) { x, y -> vary(0x55565C, x, y, 10, if (y % 5 == 0) -10 else 0) }
        fillTile(bmp, Blocks.T_CINDER) { x, y ->
            val ember = ((x * 5 + y * 11) % 23) == 0
            vary(if (ember) 0xC05A22 else 0x4A3834, x, y, 12)
        }
        fillTile(bmp, Blocks.T_DEEP) { x, y -> vary(0x2E3038, x, y, 9) }
        fillTile(bmp, Blocks.T_TORCH) { x, y ->
            when {
                y < 3 -> vary(0xFFD65A, x, y, 12)
                y < 5 -> vary(0xFF9A2E, x, y, 10)
                x in 6..9 -> vary(0x7A5A3A, x, y, 10)
                else -> vary(0x3A3028, x, y, 6)
            }
        }
        fillTile(bmp, Blocks.T_LANTERN) { x, y ->
            when {
                x < 3 || x > 12 || y < 2 || y > 13 -> vary(0x2C2C30, x, y, 6)
                x in 6..9 && y in 6..9 -> vary(0xFFF0B0, x, y, 8)
                else -> vary(0xFFC24A, x, y, 14)
            }
        }
        fillTile(bmp, Blocks.T_WORKBENCH) { x, y ->
            val edge = x < 2 || x > 13 || y < 2 || y > 13
            val grid = x % 5 == 0 || y % 5 == 0
            vary(if (edge) 0x6E4E2E else if (grid) 0x8A6840 else 0xB98B5A, x, y, 8)
        }
        fillTile(bmp, Blocks.T_KILN) { x, y ->
            val mouth = x in 4..11 && y in 6..13
            vary(if (mouth) 0x221A16 else 0x8A8880, x, y, 10, if (mouth && y > 10) 30 else 0)
        }
        fillTile(bmp, Blocks.T_FORGE) { x, y ->
            val glow = x in 4..11 && y in 7..12
            vary(if (glow) 0xE8641E else 0x3E3A38, x, y, 12, if (glow && (x + y) % 3 == 0) 30 else 0)
        }
        fillTile(bmp, Blocks.T_CRATE) { x, y ->
            val band = x < 2 || x > 13 || y < 2 || y > 13 || abs(x - y) <= 1 || abs(x + y - 15) <= 1
            vary(if (band) 0x5E4024 else 0xA87848, x, y, 8)
        }
        fillTile(bmp, Blocks.T_LAMP) { x, y ->
            val core = abs(x - 8) + abs(y - 8)
            vary(if (core < 4) 0xFFF6C8 else 0xFFD97A, x, y, 8)
        }
        fillTile(bmp, Blocks.T_ANVIL) { x, y -> vary(if (y < 5) 0x50545C else 0x3A3D44, x, y, 8) }
        fillTile(bmp, Blocks.T_CUT_SLATE) { x, y ->
            val seam = x % 8 == 0 || y % 8 == 0
            vary(if (seam) 0x606268 else 0x75777C, x, y, 6)
        }
        fillTile(bmp, Blocks.T_SLATE_BRICK) { x, y ->
            val brick = (y % 4 == 0) || ((x + (y / 4) * 4) % 8 == 0)
            vary(if (brick) 0x56585E else 0x6E7076, x, y, 8)
        }
        fillTile(bmp, Blocks.T_LAVA) { x, y ->
            val crack = ((x * 3 + y * 5) % 11) < 3
            vary(if (crack) 0xFF9A2E else 0xD24E16, x, y, 12)
        }
        fillTile(bmp, Blocks.T_COPPER_BLOCK) { x, y -> vary(if ((x + y) % 9 == 0) 0xD88A52 else 0xC06A38, x, y, 8) }
        fillTile(bmp, Blocks.T_IRON_BLOCK) { x, y -> vary(if (x == 1 || y == 1) 0xE2E6EC else 0xC8CCD2, x, y, 6) }
        fillTile(bmp, Blocks.T_VOID_BLOCK) { x, y ->
            val streak = ((x * 2 + y) % 13) < 2
            vary(if (streak) 0x6A48A0 else 0x3A2458, x, y, 10)
        }
        return bmp
    }

    private fun oreTile(bmp: Bitmap, tileId: Int, oreColor: Int) {
        fillTile(bmp, tileId) { x, y ->
            val blob = (((x * 7 + y * 3) % 13) in 3..5) && (((x + y * 5) % 7) != 0)
            if (blob) vary(oreColor, x, y, 14, 10) else vary(0x77797E, x, y, 9)
        }
    }

    private fun fillTile(bmp: Bitmap, tileId: Int, color: (Int, Int) -> Int) {
        val ox = (tileId % COLS) * TILE
        val oy = (tileId / COLS) * TILE
        for (y in 0 until TILE) for (x in 0 until TILE) {
            bmp.setPixel(ox + x, oy + y, color(x, y))
        }
    }

    private fun vary(base: Int, x: Int, y: Int, amount: Int, extra: Int = 0): Int {
        val h = hash(x, y)
        val d = (h % (amount * 2 + 1)) - amount + extra
        val r = (Color.red(base) + d).coerceIn(0, 255)
        val g = (Color.green(base) + d).coerceIn(0, 255)
        val b = (Color.blue(base) + d).coerceIn(0, 255)
        return Color.rgb(r, g, b)
    }

    private fun hash(x: Int, y: Int): Int {
        var n = x * 374761393 + y * 668265263
        n = (n xor (n shr 13)) * 1274126177
        return abs(n xor (n shr 16))
    }
}
