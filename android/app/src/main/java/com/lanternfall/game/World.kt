package com.lanternfall.game

import kotlin.math.abs
import kotlin.math.hypot
import kotlin.math.max
import kotlin.math.min

/**
 * World of 32 x 32 x 192 columns, stored as one full-height column array per (cx, cz) chunk.
 * Terrain, water, caves, ore veins and trees follow the Mac LanternCore generator.
 */
class World(val seed: Long) {
    val gen = TerrainGenerator(seed)
    val chunkSize = TerrainGenerator.CHUNK
    val worldHeight = TerrainGenerator.WORLD_HEIGHT
    private val chunks = HashMap<Long, ByteArray>()
    /** Chunk keys changed by setBlock since the renderer last rebuilt them. */
    val changedChunks = ArrayList<Long>()

    private fun key(cx: Int, cz: Int): Long =
        (cx.toLong() and 0xFFFFFFFFL) or ((cz.toLong() and 0xFFFFFFFFL) shl 32)

    private fun floorDiv(a: Int, b: Int): Int = (a - (if (a < 0) b - 1 else 0)) / b
    private fun floorMod(a: Int, b: Int): Int = a - floorDiv(a, b) * b

    @Synchronized
    fun blockAt(x: Int, y: Int, z: Int): Int {
        if (y < 0) return Blocks.DEEP
        if (y >= worldHeight) return Blocks.AIR
        val cx = floorDiv(x, chunkSize); val cz = floorDiv(z, chunkSize)
        val chunk = chunkData(cx, cz)
        return chunk[(y * chunkSize + (z - cz * chunkSize)) * chunkSize + (x - cx * chunkSize)].toInt() and 0xFF
    }

    @Synchronized
    fun setBlock(x: Int, y: Int, z: Int, id: Int) {
        if (y < 0 || y >= worldHeight) return
        val cx = floorDiv(x, chunkSize); val cz = floorDiv(z, chunkSize)
        val chunk = chunkData(cx, cz)
        chunk[(y * chunkSize + (z - cz * chunkSize)) * chunkSize + (x - cx * chunkSize)] = id.toByte()
        changedChunks.add(key(cx, cz))
    }

    /** Top-most solid (non-water, non-leaf) block y in this column. */
    @Synchronized
    fun topSolidY(x: Int, z: Int): Int {
        for (y in worldHeight - 1 downTo 0) {
            val id = blockAt(x, y, z)
            if (id != Blocks.AIR && Blocks.isSolidBlock(id) && id != Blocks.LEAVES && id != Blocks.FEN_LEAVES && id != Blocks.FROST_LEAVES) return y
        }
        return 0
    }

    /** Top-most non-air block y (includes leaves, torch and water). */
    @Synchronized
    fun topY(x: Int, z: Int): Int {
        for (y in worldHeight - 1 downTo 0) {
            if (blockAt(x, y, z) != Blocks.AIR) return y
        }
        return 0
    }

    @Synchronized
    fun chunkData(cx: Int, cz: Int): ByteArray {
        val k = key(cx, cz)
        chunks[k]?.let { return it }
        val generated = generateChunk(cx, cz)
        chunks[k] = generated
        return generated
    }

    private fun generateChunk(cx: Int, cz: Int): ByteArray {
        val arr = ByteArray(chunkSize * chunkSize * worldHeight)
        val ox = cx * chunkSize
        val oz = cz * chunkSize
        val tops = IntArray(1024)
        val biomes = arrayOfNulls<TerrainGenerator.Biome>(1024)
        val ponds = BooleanArray(1024)
        val chalks = DoubleArray(1024)
        for (lx in 0 until chunkSize) {
            for (lz in 0 until chunkSize) {
                val wx = ox + lx; val wz = oz + lz
                val ci = lz * chunkSize + lx
                tops[ci] = gen.height(wx, wz)
                biomes[ci] = gen.biome(wx, wz)
                ponds[ci] = gen.pondInfo(wx, wz)
                if (tops[ci] > 52) chalks[ci] = gen.chalkBase(wx, wz)
            }
        }
        for (lx in 0 until chunkSize) {
            for (lz in 0 until chunkSize) {
                val ci = lz * chunkSize + lx
                val wx = ox + lx; val wz = oz + lz
                val top = tops[ci]
                val b = biomes[ci]!!
                val pond = ponds[ci]
                val hasWater = b == TerrainGenerator.Biome.MIST || b == TerrainGenerator.Biome.AMBER || pond
                val lyHi = min(worldHeight - 1, max(top, if (hasWater) TerrainGenerator.SEA_LEVEL else 1))
                for (wy in 0..lyHi) {
                    val block = when {
                        wy == 0 || (wy == 1 && (lx + lz + cx + cz) % 3 != 0) -> Blocks.DEEP
                        wy <= top -> gen.baseStone(wx, wy, wz, top, b, chalks[ci])
                        hasWater && wy <= TerrainGenerator.SEA_LEVEL -> Blocks.WATER
                        else -> Blocks.AIR
                    }
                    if (block != Blocks.AIR) {
                        arr[(wy * chunkSize + lz) * chunkSize + lx] = block.toByte()
                    }
                }
            }
        }
        applyPond(arr, ox, oz)
        applyCaves(arr, tops, biomes, ponds, ox, oz)
        applyOres(arr, ox, oz)
        applyCamp(arr, ox, oz)
        applyTrees(arr, ox, oz)
        return arr
    }

    private fun get(arr: ByteArray, lx: Int, y: Int, lz: Int): Int {
        if (lx !in 0..31 || lz !in 0..31 || y !in 0 until worldHeight) return Blocks.AIR
        return arr[(y * chunkSize + lz) * chunkSize + lx].toInt() and 0xFF
    }

    private fun put(arr: ByteArray, lx: Int, y: Int, lz: Int, id: Int) {
        if (lx in 0..31 && lz in 0..31 && y in 0 until worldHeight) {
            arr[(y * chunkSize + lz) * chunkSize + lx] = id.toByte()
        }
    }

    /** Same small pond 24 blocks from spawn that the Mac generator carves. */
    private fun applyPond(arr: ByteArray, ox: Int, oz: Int) {
        val px = TerrainGenerator.POND_X
        val pz = TerrainGenerator.POND_Z
        if (ox > px + 10 || ox + 31 < px - 10 || oz > pz + 10 || oz + 31 < pz - 10) return
        for (lx in 0 until 32) {
            for (lz in 0 until 32) {
                val wx = ox + lx; val wz = oz + lz
                if (!gen.pondEdge(wx, wz)) continue
                val floorY = TerrainGenerator.POND_FLOOR
                for (wy in floorY..70) {
                    when {
                        wy <= TerrainGenerator.SEA_LEVEL -> put(arr, lx, wy, lz, if (wy == floorY) Blocks.FEN_MUD else Blocks.WATER)
                        else -> put(arr, lx, wy, lz, Blocks.AIR)
                    }
                }
                for (wy in (floorY - 1)..floorY) put(arr, lx, wy, lz, Blocks.PEBBLE)
            }
        }
    }

    /** Caves: 4-block noise lattice, large caverns and winding tunnels, lava in the deepest layers. */
    private fun applyCaves(arr: ByteArray, tops: IntArray, biomes: Array<TerrainGenerator.Biome?>, ponds: BooleanArray, ox: Int, oz: Int) {
        var maxTop = 0
        for (t in tops) if (t > maxTop) maxTop = t
        val minY = 2
        val maxY = min(190, maxTop - 6)
        if (minY > maxY) return
        val step = 4
        val gridN = 9
        val cavern = DoubleArray(gridN * gridN)
        val tunnel = DoubleArray(gridN * gridN)
        val spawnDist = Array(32) { lx -> DoubleArray(32) { lz -> hypot((ox + lx).toDouble(), (oz + lz).toDouble()) } }
        for (wy in minY..maxY) {
            for (gz in 0 until gridN) for (gx in 0 until gridN) {
                val wx = ox + gx * step; val wz = oz + gz * step
                cavern[gz * gridN + gx] = gen.caveNoiseAt(wx, wy, wz)
                tunnel[gz * gridN + gx] = gen.tunnelNoiseAt(wx, wy, wz)
            }
            for (lx in 0 until 32) {
                val gx = lx / step; val fx = (lx % step).toDouble() / step
                for (lz in 0 until 32) {
                    val ci = lz * 32 + lx
                    val top = tops[ci]
                    if (wy > top - 6) continue
                    if (spawnDist[lx][lz] < 26 && wy > top - 20) continue
                    if (ponds[ci]) continue
                    val current = get(arr, lx, wy, lz)
                    if (current == Blocks.AIR || current == Blocks.WATER || current == Blocks.DEEP) continue
                    val gz = lz / step; val fz = (lz % step).toDouble() / step
                    val a00 = cavern[gz * gridN + gx]; val a10 = cavern[gz * gridN + gx + 1]
                    val a01 = cavern[(gz + 1) * gridN + gx]; val a11 = cavern[(gz + 1) * gridN + gx + 1]
                    val ca = (a00 * (1 - fx) + a10 * fx) * (1 - fz) + (a01 * (1 - fx) + a11 * fx) * fz
                    val t00 = tunnel[gz * gridN + gx]; val t10 = tunnel[gz * gridN + gx + 1]
                    val t01 = tunnel[(gz + 1) * gridN + gx]; val t11 = tunnel[(gz + 1) * gridN + gx + 1]
                    val tu = (t00 * (1 - fx) + t10 * fx) * (1 - fz) + (t01 * (1 - fx) + t11 * fx) * fz
                    val largeCavern = ca > 0.44 && wy < top - 9
                    val winding = abs(tu) < 0.055 && wy < top - 7
                    if (largeCavern || winding) {
                        val b = biomes[ci] ?: TerrainGenerator.Biome.AMBER
                        val lavaLine = if (b == TerrainGenerator.Biome.CINDER) 18 else 7
                        put(arr, lx, wy, lz, if (wy <= lavaLine) Blocks.LAVA else Blocks.AIR)
                    }
                }
            }
        }
    }

    /** Ore veins in 6-block cells, same rules as the Mac applyOres, plus the coal outcrop near spawn. */
    private fun applyOres(arr: ByteArray, ox: Int, oz: Int) {
        val cell = 6
        val cx0 = floorDiv(ox - 4, cell); val cx1 = floorDiv(ox + 35, cell)
        val cy0 = floorDiv(0 - 4, cell); val cy1 = floorDiv(145 + 4, cell)
        val cz0 = floorDiv(oz - 4, cell); val cz1 = floorDiv(oz + 35, cell)
        for (cx in cx0..cx1) for (cy in cy0..cy1) for (cz in cz0..cz1) {
            val vein = gen.oreCell(cx, cy, cz) ?: continue
            gen.walkVein(vein) { wx, wy, wz, ore ->
                val lx = wx - ox; val lz = wz - oz
                if (lx in 0..31 && lz in 0..31 && wy in 0 until worldHeight) {
                    val cur = get(arr, lx, wy, lz)
                    if (cur == Blocks.SLATE || cur == Blocks.BASALT || cur == Blocks.CHALK || cur == Blocks.CINDER || cur == Blocks.LOAM) {
                        put(arr, lx, wy, lz, ore)
                    }
                }
            }
        }
        // Guaranteed exposed coal near spawn (same spot as Mac: x 19, z -13, radius 3).
        val sx = 19; val sz = -13
        if (sx + 3 >= ox && sx - 3 <= ox + 31 && sz + 3 >= oz && sz - 3 <= oz + 31) {
            val top = gen.height(sx, sz)
            for (dy in 0..3) for (dx in -3..3) for (dz in -3..3) {
                val d = dx * dx + dz * dz + dy * dy
                if (d <= 9) {
                    val wx = sx + dx; val wy = top + dy; val wz = sz + dz
                    val lx = wx - ox; val lz = wz - oz
                    if (lx in 0..31 && lz in 0..31 && wy in 0 until worldHeight) {
                        val cur = get(arr, lx, wy, lz)
                        if (cur == Blocks.AIR || cur == Blocks.MOSSTURF || cur == Blocks.LOAM) put(arr, lx, wy, lz, Blocks.COAL_ORE)
                    }
                }
            }
        }
    }

    /** Small starter camp near spawn: a workbench, a storage crate and a torch (Mac camp pieces). */
    private fun applyCamp(arr: ByteArray, ox: Int, oz: Int) {
        val cx = TerrainGenerator.CAMP_X; val cz = TerrainGenerator.CAMP_Z
        if (cx + 4 < ox || cx - 4 > ox + 31 || cz + 4 < oz || cz - 4 > oz + 31) return
        fun place(wx: Int, wz: Int, id: Int, onlyAir: Boolean) {
            val lx = wx - ox; val lz = wz - oz
            if (lx !in 0..31 || lz !in 0..31) return
            val top = gen.height(wx, wz)
            if (top > TerrainGenerator.SEA_LEVEL + 1) {
                val cur = get(arr, lx, top + 1, lz)
                if (!onlyAir || cur == Blocks.AIR) put(arr, lx, top + 1, lz, id)
            }
        }
        place(cx, cz, Blocks.WORKBENCH, false)
        place(cx + 2, cz, Blocks.CRATE, false)
        place(cx - 2, cz, Blocks.TORCH, true)
        place(cx, cz + 2, Blocks.TORCH, true)
    }

    private fun applyTrees(arr: ByteArray, ox: Int, oz: Int) {
        val cell = 7
        val gx0 = floorDiv(ox - 5, cell)
        val gx1 = floorDiv(ox + 36, cell)
        val gz0 = floorDiv(oz - 5, cell)
        val gz1 = floorDiv(oz + 36, cell)
        for (gx in gx0..gx1) {
            for (gz in gz0..gz1) {
                val h = gen.hash(gx, gz, 29, seed.toInt() + 1291)
                val tx = gx * cell + ((h shr 5) % cell.toULong()).toInt()
                val tz = gz * cell + ((h shr 13) % cell.toULong()).toInt()
                val spec = gen.treeSpec(tx, tz) ?: continue
                writeTree(arr, ox, oz, tx, tz, spec)
            }
        }
        for (g in TerrainGenerator.GROVE) {
            val spec = gen.treeSpec(g[0], g[1]) ?: continue
            writeTree(arr, ox, oz, g[0], g[1], spec)
        }
    }

    private fun writeTree(arr: ByteArray, ox: Int, oz: Int, x: Int, z: Int, spec: TerrainGenerator.TreeSpec) {
        fun putTree(wx: Int, wy: Int, wz: Int, id: Int, onlyAir: Boolean) {
            if (wy < 0 || wy >= worldHeight) return
            val lx = wx - ox; val lz = wz - oz
            if (lx !in 0..31 || lz !in 0..31) return
            val i = (wy * chunkSize + lz) * chunkSize + lx
            val cur = arr[i].toInt() and 0xFF
            if (onlyAir && cur != Blocks.AIR) return
            arr[i] = id.toByte()
        }
        val top = gen.height(x, z)
        val trunkY = top + 1
        val log = gen.logFor(spec.biome)
        val leaf = gen.leafFor(spec.biome)
        for (i in 0 until spec.height) putTree(x, trunkY + i, z, log, onlyAir = true)
        val crownY = trunkY + spec.height
        when (spec.biome) {
            TerrainGenerator.Biome.AMBER -> {
                // Flat umbrella canopy.
                for (dy in -1..1) {
                    val radius = if (dy == 1) 2 else 3
                    for (dx in -radius..radius) for (dz in -radius..radius) {
                        if (dx * dx + dz * dz <= radius * radius + 1 && !(dx == 0 && dz == 0 && dy < 1)) {
                            putTree(x + dx, crownY + dy, z + dz, leaf, onlyAir = true)
                        }
                    }
                }
                putTree(x, crownY, z, leaf, onlyAir = true)
            }
            TerrainGenerator.Biome.MIST -> {
                // Drooping fenwillow canopy.
                for (dy in -2..1) {
                    val radius = if (dy >= 0) 3 else 2
                    for (dx in -radius..radius) for (dz in -radius..radius) {
                        if (dx * dx + dz * dz <= radius * radius + 1) {
                            putTree(x + dx, crownY + dy, z + dz, leaf, onlyAir = true)
                        }
                    }
                }
            }
            else -> {
                // Layered conical frostpine.
                for (dy in -1..3) {
                    val radius = max(0, 3 - abs(dy - 1) - (if (dy == 3) 2 else 0))
                    for (dx in -radius..radius) for (dz in -radius..radius) {
                        if (dx * dx + dz * dz <= radius * radius + (if (dy == 1) 1 else 0)) {
                            putTree(x + dx, crownY - 1 + dy, z + dz, leaf, onlyAir = true)
                        }
                    }
                }
            }
        }
    }
}
