package com.lanternfall.game

import kotlin.math.abs
import kotlin.math.hypot
import kotlin.math.roundToInt

/**
 * Port of the Mac LanternCore TerrainGenerator rules: same Perlin seeds, same biome thresholds,
 * same height formula (lattice-blended raw heights and gentle spawn meadow), same layer rules
 * (surface block, sub-layers, slate/chalk/basalt/deeprock), same sea level, same pond, cave noise
 * and ore veins, and same tree placement (grove near spawn plus 7-block tree cells).
 */
class TerrainGenerator(val seed: Long) {
    companion object {
        const val CHUNK = 32
        const val WORLD_HEIGHT = 192
        const val SEA_LEVEL = 64
        const val POND_X = -23
        const val POND_Z = 17
        const val POND_FLOOR = 62
        const val CAMP_X = 10
        const val CAMP_Z = 9
        val GROVE: Array<IntArray> = arrayOf(
            intArrayOf(-8, 6), intArrayOf(9, -6), intArrayOf(15, 11),
            intArrayOf(-16, -12), intArrayOf(-3, -15), intArrayOf(21, 2)
        )
    }

    enum class Biome { AMBER, MIST, DUNES, FROST, FUNGAL, CINDER }
    data class TreeSpec(val height: Int, val biome: Biome)

    private val s = seed.toULong()
    private val continent = PerlinNoise((s + 11uL).toLong())
    private val erosion = PerlinNoise((s + 23uL).toLong())
    private val ridge = PerlinNoise((s + 37uL).toLong())
    private val temp = PerlinNoise((s + 41uL).toLong())
    private val moisture = PerlinNoise((s + 53uL).toLong())
    private val cave = PerlinNoise((s + 67uL).toLong())
    private val tunnel = PerlinNoise((s + 71uL).toLong())
    private val detail = PerlinNoise((s + 97uL).toLong())

    // Pure column caches (single-threaded use under World's lock).
    private val rawCache = HashMap<Long, Double>()
    private val biomeCache = HashMap<Long, Biome>()
    private val heightCache = HashMap<Long, Int>()

    private fun columnKey(x: Int, z: Int): Long =
        (x.toLong() shl 32) xor (z.toLong() and 0xFFFFFFFFL)

    /** MathUtil.hash from LanternCore/Math.swift. */
    fun hash(x: Int, y: Int, z: Int, seed: Int): ULong {
        var h = seed.toLong().toULong() + 0x9E3779B97F4A7C15uL
        h = h xor (x.toLong().toULong() * 0xBF58476D1CE4E5B9uL)
        h = (h xor (h shr 30)) * 0x94D049BB133111EBuL
        h = h xor (y.toLong().toULong() * 0x94D049BB133111EBuL)
        h = (h xor (h shr 27)) * 0xBF58476D1CE4E5B9uL
        h = h xor (z.toLong().toULong() * 0xD6E8FEB86659FD93uL)
        h = (h xor (h shr 31)) * 0x94D049BB133111EBuL
        return h xor (h shr 32)
    }

    /** MathUtil.randInt: inclusive range. */
    fun randInt(x: Int, y: Int, z: Int, seed: Int, range: IntRange): Int {
        val span = (range.last - range.first + 1).toULong()
        return range.first + (hash(x, y, z, seed) % span).toInt()
    }

    /** 0..1 hash for a block position, used by layers, caves and ore fallback rules. */
    fun hash01(x: Int, y: Int, z: Int, salt: Int): Double =
        (hash(x, y, z, seed.toInt() + salt) and 0xFFFFuL).toDouble() / 65535.0

    /** Small SplitMix64 used for ore vein walks (same as the Mac SplitMix64). */
    private class SplitMix64(seed: ULong) {
        private var value = seed
        fun next(): ULong {
            value += 0x9E3779B97F4A7C15uL
            var z = value
            z = (z xor (z shr 30)) * 0xBF58476D1CE4E5B9uL
            z = (z xor (z shr 27)) * 0x94D049BB133111EBuL
            return z xor (z shr 31)
        }
        fun range(r: IntRange): Int = r.first + (next() % (r.last - r.first + 1).toULong()).toInt()
    }

    // MARK: Climate and biomes

    fun temperature(x: Int, z: Int): Double {
        val xd = x.toDouble(); val zd = z.toDouble()
        return 0.68 * temp.noise2(xd / 430.0, zd / 430.0) + 0.32 * temp.noise2(xd / 95.0 + 31, zd / 95.0 - 17)
    }

    fun moisture(x: Int, z: Int): Double {
        val xd = x.toDouble(); val zd = z.toDouble()
        return 0.66 * moisture.noise2(xd / 360.0 + 71, zd / 360.0 + 19) + 0.34 * moisture.noise2(xd / 110.0 - 5, zd / 110.0 + 43)
    }

    fun biome(x: Int, z: Int): Biome {
        val key = columnKey(x, z)
        biomeCache[key]?.let { return it }
        val value = computeBiome(x, z)
        biomeCache[key] = value
        return value
    }

    private fun computeBiome(x: Int, z: Int): Biome {
        val r = hypot(x.toDouble(), z.toDouble())
        if (r < 46) return Biome.AMBER
        val t = temperature(x, z)
        val m = moisture(x, z)
        val heat = t + 0.22 * temp.noise2(x / 240.0 + 7, z / 240.0 - 3)
        if (heat > 0.43 && m < -0.02) return Biome.CINDER
        if (t < -0.2) return Biome.FROST
        if (t > 0.2 && m < 0.13) return Biome.DUNES
        if (m > 0.17) return Biome.MIST
        return Biome.AMBER
    }

    // MARK: Heights

    private fun rawHeight(x: Int, z: Int, b: Biome): Double {
        val xd = x.toDouble(); val zd = z.toDouble()
        val cont = continent.fbm2(xd / 520.0, zd / 520.0, 3)
        val eros = erosion.fbm2(xd / 190.0, zd / 190.0, 3)
        val ridgev = ridge.ridged2(xd / 150.0, zd / 150.0, 4)
        val det = detail.noise2(xd / 34.0, zd / 34.0)
        return when (b) {
            Biome.AMBER -> 68 + cont * 8 + eros * 5 + det * 1.8
            Biome.MIST -> 63.5 + cont * 4 + eros * 2.2 + det * 1.0
            Biome.DUNES -> 67 + cont * 7 + abs(eros) * 9 + det * 2.2
            Biome.FROST -> 68 + cont * 12 + ridgev * 30 + det * 2.5
            Biome.FUNGAL -> 66 + cont * 8 + det * 1.5
            Biome.CINDER -> 65 + cont * 8 + abs(eros) * 8 + det * 2.0
        }
    }

    private fun rawHeightCached(x: Int, z: Int): Double {
        val key = columnKey(x, z)
        rawCache[key]?.let { return it }
        val v = rawHeight(x, z, biome(x, z))
        rawCache[key] = v
        return v
    }

    private fun floorDiv(a: Int, b: Int): Int = (a - (if (a < 0) b - 1 else 0)) / b

    private fun blendedRawHeight(x: Int, z: Int): Double {
        val gx0 = floorDiv(x, 4) * 4
        val gz0 = floorDiv(z, 4) * 4
        val fx = (x - gx0) * 0.25
        val fz = (z - gz0) * 0.25
        val h00 = rawHeightCached(gx0, gz0)
        val h10 = rawHeightCached(gx0 + 4, gz0)
        val h01 = rawHeightCached(gx0, gz0 + 4)
        val h11 = rawHeightCached(gx0 + 4, gz0 + 4)
        val a = h00 + (h10 - h00) * fx
        val b = h01 + (h11 - h01) * fx
        return a + (b - a) * fz
    }

    fun height(x: Int, z: Int): Int {
        val key = columnKey(x, z)
        heightCache[key]?.let { return it }
        val value = computeHeight(x, z)
        heightCache[key] = value
        return value
    }

    private fun computeHeight(x: Int, z: Int): Int {
        val r = hypot(x.toDouble(), z.toDouble())
        if (r < 46) {
            val gentle = 68.5 + detail.noise2(x / 28.0, z / 28.0) * 1.1
            if (r < 32) return gentle.roundToInt()
            val blend = smoothstep((r - 32) / 14)
            val outside = blendedRawHeight(x, z)
            return (gentle * (1 - blend) + outside * blend).roundToInt()
        }
        return blendedRawHeight(x, z).roundToInt()
    }

    private fun smoothstep(t: Double): Double {
        val c = t.coerceIn(0.0, 1.0)
        return c * c * (3 - 2 * c)
    }

    val spawnHeight: Int get() = height(0, 0)

    // MARK: Caves and cave noise

    fun caveNoiseAt(wx: Int, wy: Int, wz: Int): Double =
        cave.noise3(wx / 42.0, wy / 25.0 + 13, wz / 42.0)

    fun tunnelNoiseAt(wx: Int, wy: Int, wz: Int): Double =
        tunnel.noise3(wx / 56.0 + 31, wy / 30.0 + 7, wz / 56.0 - 19)

    // MARK: Layers (same depth rules as LanternCore baseStone)

    /** Stone/pocket base noise for slate, chalkstone and basalt layers. */
    fun chalkBase(x: Int, z: Int): Double = detail.noise2(x / 26.0, z / 26.0)

    fun baseStone(wx: Int, wy: Int, wz: Int, top: Int, biome: Biome, chalkBase: Double = 0.0): Int {
        if (wy == 0) return Blocks.DEEP
        if (top <= SEA_LEVEL + 1 && biome == Biome.MIST) return Blocks.FEN_MUD
        val depth = top - wy
        if (depth == 0) {
            return when (biome) {
                Biome.AMBER -> {
                    val n = detail.noise2(wx / 55.0 + 8, wz / 55.0 - 2)
                    if (n > 0.12) Blocks.GOLDTURF else Blocks.MOSSTURF
                }
                Biome.MIST -> Blocks.FEN_MUD
                Biome.DUNES -> Blocks.SAND
                Biome.FROST -> Blocks.SNOW
                Biome.FUNGAL -> Blocks.LOAM
                Biome.CINDER -> Blocks.CINDER
            }
        }
        if (depth <= 3) {
            return when (biome) {
                Biome.AMBER -> if (depth == 3 && hash01(wx, wy, wz, 3) < 0.4) Blocks.PEBBLE else Blocks.LOAM
                Biome.MIST -> if (depth <= 1) Blocks.FEN_MUD else Blocks.CLAY
                Biome.DUNES -> Blocks.SAND
                Biome.FROST -> if (depth <= 1) Blocks.SNOW else Blocks.RIME_ICE
                Biome.FUNGAL -> Blocks.LOAM
                Biome.CINDER -> Blocks.CINDER
            }
        }
        if (biome == Biome.CINDER && depth < 14) return Blocks.CINDER
        val wobble = ((hash(wx, wy, wz, 9127) and 0xFFuL).toDouble() / 255.0) * 0.5 - 0.25
        val chalk = chalkBase + wobble
        if (wy > 52) return if (chalk > 0.28) Blocks.CHALK else Blocks.SLATE
        if (wy > 22) return if (chalk < -0.25) Blocks.SLATE else Blocks.BASALT
        return Blocks.BASALT
    }

    // MARK: Pond and trees (same positions as Mac)

    fun pondInfo(wx: Int, wz: Int): Boolean {
        val d = hypot((wx - POND_X).toDouble(), (wz - POND_Z).toDouble())
        return d < 6.5
    }

    /** Noisy pond edge used when carving the pond (same rule as the Mac generator). */
    fun pondEdge(wx: Int, wz: Int): Boolean {
        val d = hypot((wx - POND_X).toDouble(), (wz - POND_Z).toDouble()) + detail.noise2(wx / 5.0, wz / 5.0) * 0.6
        return d < 6.5
    }

    fun logFor(b: Biome): Int = when (b) {
        Biome.MIST -> Blocks.FEN_LOG
        Biome.FROST -> Blocks.FROST_LOG
        else -> Blocks.WOOD
    }

    fun leafFor(b: Biome): Int = when (b) {
        Biome.MIST -> Blocks.FEN_LEAVES
        Biome.FROST -> Blocks.FROST_LEAVES
        else -> Blocks.LEAVES
    }

    fun treeSpec(wx: Int, wz: Int): TreeSpec? {
        for (g in GROVE) {
            if (g[0] == wx && g[1] == wz) {
                return TreeSpec(6 + randInt(wx, 0, wz, 12, 0..2), Biome.AMBER)
            }
        }
        if (hypot(wx.toDouble(), wz.toDouble()) < 46) return null
        val cell = 7
        val gx = floorDiv(wx, cell)
        val gz = floorDiv(wz, cell)
        val h = hash(gx, gz, 29, seed.toInt() + 1291)
        val tx = gx * cell + ((h shr 5) % cell.toULong()).toInt()
        val tz = gz * cell + ((h shr 13) % cell.toULong()).toInt()
        if (tx != wx || tz != wz) return null
        val b = biome(wx, wz)
        val chance = ((h shr 21) and 0xFFFFuL).toDouble() / 65535.0
        val threshold = when (b) {
            Biome.AMBER -> 0.42
            Biome.MIST -> 0.55
            Biome.FROST -> 0.62
            Biome.DUNES -> 0.93
            Biome.CINDER -> 0.97
            Biome.FUNGAL -> 0.80
        }
        if (chance >= threshold) return null
        if (height(wx, wz) <= SEA_LEVEL + 1) return null
        return TreeSpec(4 + ((h shr 37) % 4uL).toInt(), b)
    }

    /** Ore kind for a vein cell, same rules as the Mac applyOres. */
    fun oreFor(centerY: Int, roll: Double): Int {
        return when {
            centerY < 16 && roll < 0.30 -> Blocks.VOIDGLASS_ORE
            centerY < 32 && roll < 0.42 -> Blocks.LUMEN
            centerY < 45 && roll < 0.52 -> Blocks.SILVER_ORE
            centerY < 70 && roll < 0.64 -> Blocks.IRON_ORE
            centerY < 100 && roll < 0.76 -> Blocks.COPPER_ORE
            centerY < 140 && roll < 0.84 -> Blocks.COAL_ORE
            else -> Blocks.AIR
        }
    }

    /** Deterministic ore vein start for a 6-block cell. Returns null when the cell has no vein. */
    fun oreCell(cx: Int, cy: Int, cz: Int): OreVein? {
        val cell = 6
        val h = hash(cx, cy, cz, seed.toInt() + 401)
        val centerY = cy * cell + ((h shr 8) % 6uL).toInt()
        if (centerY < 4 || centerY > 145) return null
        val roll = ((h shr 16) and 0xFFFFuL).toDouble() / 65535.0
        val ore = oreFor(centerY, roll)
        if (ore == Blocks.AIR) return null
        val bx = cx * cell + ((h shr 24) % 6uL).toInt()
        val bz = cz * cell + ((h shr 32) % 6uL).toInt()
        return OreVein(ore, bx, centerY, bz, h)
    }

    data class OreVein(val ore: Int, val bx: Int, val by: Int, val bz: Int, val seed: ULong)

    /** Walks a vein from its start, calling put for each step inside the chunk. */
    fun walkVein(v: OreVein, put: (Int, Int, Int, Int) -> Unit) {
        val rng = SplitMix64(v.seed)
        val count = rng.range(3..7)
        var px = v.bx; var py = v.by; var pz = v.bz
        for (i in 0 until count) {
            put(px, py, pz, v.ore)
            px += rng.range(-1..1); py += rng.range(-1..1); pz += rng.range(-1..1)
            if (py > v.by + 2) py = v.by + 2
            if (py < v.by - 2) py = v.by - 2
        }
    }
}
