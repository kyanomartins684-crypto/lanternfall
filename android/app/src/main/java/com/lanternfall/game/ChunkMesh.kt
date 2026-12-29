package com.lanternfall.game

class FloatList(initial: Int = 4096) {
    var data = FloatArray(initial)
        private set
    var size = 0
        private set
    fun add(v: Float) {
        if (size == data.size) data = data.copyOf(size * 2)
        data[size++] = v
    }
    fun toArray(): FloatArray = data.copyOf(size)
}

class IntList(initial: Int = 2048) {
    var data = IntArray(initial)
        private set
    var size = 0
        private set
    fun add(v: Int) {
        if (size == data.size) data = data.copyOf(size * 2)
        data[size++] = v
    }
    fun toArray(): IntArray = data.copyOf(size)
}

data class MeshData(
    val vertices: FloatArray,
    val indices: IntArray,
    val vertexCount: Int,
    val quadCount: Int,
    val topFaces: Int,
    val windingErrors: Int,
    val minX: Float, val minY: Float, val minZ: Float,
    val maxX: Float, val maxY: Float, val maxZ: Float
)

/**
 * Builds a chunk mesh (x,y,z,u,v,r,g,b per vertex) with outward-facing counter-clockwise
 * triangles. Pure Kotlin: used by the GL renderer and by the offline check.
 */
object ChunkMesher {
    const val STRIDE = 8
    private const val CH = 32

    // Face order: +X, -X, +Y, -Y, +Z, -Z. Each corner list is CCW seen from outside.
    private val CORNERS = arrayOf(
        arrayOf(floatArrayOf(1f, 0f, 0f), floatArrayOf(1f, 1f, 0f), floatArrayOf(1f, 1f, 1f), floatArrayOf(1f, 0f, 1f)),
        arrayOf(floatArrayOf(0f, 0f, 1f), floatArrayOf(0f, 1f, 1f), floatArrayOf(0f, 1f, 0f), floatArrayOf(0f, 0f, 0f)),
        arrayOf(floatArrayOf(0f, 1f, 1f), floatArrayOf(1f, 1f, 1f), floatArrayOf(1f, 1f, 0f), floatArrayOf(0f, 1f, 0f)),
        arrayOf(floatArrayOf(0f, 0f, 0f), floatArrayOf(1f, 0f, 0f), floatArrayOf(1f, 0f, 1f), floatArrayOf(0f, 0f, 1f)),
        arrayOf(floatArrayOf(1f, 0f, 1f), floatArrayOf(1f, 1f, 1f), floatArrayOf(0f, 1f, 1f), floatArrayOf(0f, 0f, 1f)),
        arrayOf(floatArrayOf(0f, 0f, 0f), floatArrayOf(0f, 1f, 0f), floatArrayOf(1f, 1f, 0f), floatArrayOf(1f, 0f, 0f))
    )

    /** Corner i of face f in unit-cube space; shared with the held-item cube. */
    fun boxCorners(f: Int, i: Int): FloatArray = CORNERS[f][i]
    val SHADE = floatArrayOf(0.80f, 0.80f, 1.0f, 0.52f, 0.68f, 0.68f)
    val UV_CORNERS = arrayOf(
        intArrayOf(3, 0, 1, 2), intArrayOf(3, 0, 1, 2), intArrayOf(3, 2, 1, 0),
        intArrayOf(0, 2, 3, 1), intArrayOf(3, 0, 1, 2), intArrayOf(3, 0, 1, 2)
    )

    private val NORMALS = arrayOf(
        intArrayOf(1, 0, 0), intArrayOf(-1, 0, 0), intArrayOf(0, 1, 0),
        intArrayOf(0, -1, 0), intArrayOf(0, 0, 1), intArrayOf(0, 0, -1)
    )

    fun build(world: World, cx: Int, cz: Int): MeshData {
        val verts = FloatList(16384)
        val idx = IntList(8192)
        var topFaces = 0
        var quads = 0
        var windingErrors = 0
        var minX = Float.MAX_VALUE; var minY = Float.MAX_VALUE; var minZ = Float.MAX_VALUE
        var maxX = -Float.MAX_VALUE; var maxY = -Float.MAX_VALUE; var maxZ = -Float.MAX_VALUE

        val ox = cx * CH
        val oz = cz * CH
        val chunk = world.chunkData(cx, cz)
        val tileSizeU = Blocks.TILE.toFloat() / Blocks.ATLAS_W
        val tileSizeV = Blocks.TILE.toFloat() / Blocks.ATLAS_H

        for (lx in 0 until CH) {
            for (lz in 0 until CH) {
                val wx = ox + lx
                val wz = oz + lz
                for (wy in 0 until world.worldHeight) {
                    val id = chunk[(wy * CH + lz) * CH + lx].toInt() and 0xFF
                    if (id == Blocks.AIR) continue
                    val def = Blocks.defs[id]
                    for (f in 0 until 6) {
                        val nx = NORMALS[f][0]; val ny = NORMALS[f][1]; val nz = NORMALS[f][2]
                        val nid = world.blockAt(wx + nx, wy + ny, wz + nz)
                        if (Blocks.isOpaque(nid)) continue
                        if (id == Blocks.WATER && nid == Blocks.WATER) continue

                        val tile = when (f) {
                            2 -> def.top
                            3 -> def.bottom
                            else -> def.side
                        }
                        val u0 = ((tile % Blocks.COLS) * Blocks.TILE).toFloat() / Blocks.ATLAS_W
                        val v0 = ((tile / Blocks.COLS) * Blocks.TILE).toFloat() / Blocks.ATLAS_H
                        val du = tileSizeU * 0.02f
                        val dv = tileSizeV * 0.02f
                        val uu0 = u0 + du; val vv0 = v0 + dv
                        val uu1 = u0 + tileSizeU - du; val vv1 = v0 + tileSizeV - dv
                        val uvs = floatArrayOf(uu0, vv0, uu1, vv0, uu1, vv1, uu0, vv1)

                        val base = verts.size / STRIDE
                        val corners = CORNERS[f]
                        val uvIdx = UV_CORNERS[f]
                        val c = SHADE[f] * (if (id == Blocks.WATER) 1.05f else 1f)
                        val px = FloatArray(4); val py = FloatArray(4); val pz = FloatArray(4)
                        for (i in 0 until 4) {
                            val p = corners[i]
                            val x = wx + p[0]; val y = wy + p[1]; val z = wz + p[2]
                            px[i] = x; py[i] = y; pz[i] = z
                            verts.add(x); verts.add(y); verts.add(z)
                            verts.add(uvs[uvIdx[i] * 2]); verts.add(uvs[uvIdx[i] * 2 + 1])
                            verts.add(c); verts.add(c); verts.add(c)
                            if (x < minX) minX = x; if (x > maxX) maxX = x
                            if (y < minY) minY = y; if (y > maxY) maxY = y
                            if (z < minZ) minZ = z; if (z > maxZ) maxZ = z
                        }
                        // Winding check: cross(p1-p0, p2-p0) must point along the outward normal.
                        val e1x = px[1] - px[0]; val e1y = py[1] - py[0]; val e1z = pz[1] - pz[0]
                        val e2x = px[2] - px[0]; val e2y = py[2] - py[0]; val e2z = pz[2] - pz[0]
                        val crx = e1y * e2z - e1z * e2y
                        val cry = e1z * e2x - e1x * e2z
                        val crz = e1x * e2y - e1y * e2x
                        if (crx * nx + cry * ny + crz * nz <= 0f) windingErrors++

                        idx.add(base); idx.add(base + 1); idx.add(base + 2)
                        idx.add(base); idx.add(base + 2); idx.add(base + 3)
                        quads++
                        if (f == 2) topFaces++
                    }
                }
            }
        }
        val vArr = verts.toArray()
        if (quads == 0) {
            minX = 0f; minY = 0f; minZ = 0f; maxX = 0f; maxY = 0f; maxZ = 0f
        }
        return MeshData(
            vertices = vArr, indices = idx.toArray(),
            vertexCount = vArr.size / STRIDE, quadCount = quads,
            topFaces = topFaces, windingErrors = windingErrors,
            minX = minX, minY = minY, minZ = minZ, maxX = maxX, maxY = maxY, maxZ = maxZ
        )
    }
}
