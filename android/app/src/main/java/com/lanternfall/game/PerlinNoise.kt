package com.lanternfall.game

/** Seeded improved Perlin noise. Matches the Mac LanternCore PerlinNoise (SplitMix64 shuffle). */
class PerlinNoise(seed: Long) {
    private val perm: IntArray
    init {
        // SplitMix64 init adds the golden-ratio constant once; next() adds it again.
        var rngState = seed.toULong() + 0x9E3779B97F4A7C15uL
        fun next(): ULong {
            rngState += 0x9E3779B97F4A7C15uL
            var z = rngState
            z = (z xor (z shr 30)) * 0xBF58476D1CE4E5B9uL
            z = (z xor (z shr 27)) * 0x94D049BB133111EBuL
            return z xor (z shr 31)
        }
        val p = IntArray(256) { it }
        for (i in 255 downTo 1) {
            val j = (next() % (i + 1).toULong()).toInt()
            val t = p[i]; p[i] = p[j]; p[j] = t
        }
        perm = IntArray(512) { p[it % 256] }
    }

    private fun fade(t: Double): Double = t * t * t * (t * (t * 6 - 15) + 10)
    private fun grad(hash: Int, x: Double, y: Double): Double {
        return when (hash and 7) {
            0 -> x + y
            1 -> -x + y
            2 -> x - y
            3 -> -x - y
            4 -> x
            5 -> -x
            6 -> y
            else -> -y
        }
    }
    private fun grad3(hash: Int, x: Double, y: Double, z: Double): Double {
        val h = hash and 15
        val u = if (h < 8) x else y
        val v = if (h < 4) y else if (h == 12 || h == 14) x else z
        return (if ((h and 1) == 0) u else -u) + (if ((h and 2) == 0) v else -v)
    }

    fun noise2(x: Double, y: Double): Double {
        val xi = kotlin.math.floor(x).toInt() and 255
        val yi = kotlin.math.floor(y).toInt() and 255
        val xf = x - kotlin.math.floor(x)
        val yf = y - kotlin.math.floor(y)
        val u = fade(xf); val v = fade(yf)
        val aa = perm[perm[xi] + yi]
        val ab = perm[perm[xi] + yi + 1]
        val ba = perm[perm[xi + 1] + yi]
        val bb = perm[perm[xi + 1] + yi + 1]
        val x1 = lerp(grad(aa, xf, yf), grad(ba, xf - 1, yf), u)
        val x2 = lerp(grad(ab, xf, yf - 1), grad(bb, xf - 1, yf - 1), u)
        return lerp(x1, x2, v)
    }

    fun noise3(x: Double, y: Double, z: Double): Double {
        val xi = kotlin.math.floor(x).toInt() and 255
        val yi = kotlin.math.floor(y).toInt() and 255
        val zi = kotlin.math.floor(z).toInt() and 255
        val xf = x - kotlin.math.floor(x)
        val yf = y - kotlin.math.floor(y)
        val zf = z - kotlin.math.floor(z)
        val u = fade(xf); val v = fade(yf); val w = fade(zf)
        val a = perm[xi] + yi
        val aa = perm[a] + zi; val ab = perm[a + 1] + zi
        val b = perm[xi + 1] + yi
        val ba = perm[b] + zi; val bb = perm[b + 1] + zi
        val x1 = lerp(grad3(perm[aa], xf, yf, zf), grad3(perm[ba], xf - 1, yf, zf), u)
        val x2 = lerp(grad3(perm[ab], xf, yf - 1, zf), grad3(perm[bb], xf - 1, yf - 1, zf), u)
        val y1 = lerp(x1, x2, v)
        val x3 = lerp(grad3(perm[aa + 1], xf, yf, zf - 1), grad3(perm[ba + 1], xf - 1, yf, zf - 1), u)
        val x4 = lerp(grad3(perm[ab + 1], xf, yf - 1, zf - 1), grad3(perm[bb + 1], xf - 1, yf - 1, zf - 1), u)
        val y2 = lerp(x3, x4, v)
        return lerp(y1, y2, w)
    }

    fun fbm2(x: Double, y: Double, octaves: Int = 4, lacunarity: Double = 2.0, gain: Double = 0.5): Double {
        var amp = 1.0; var freq = 1.0; var sum = 0.0; var norm = 0.0
        repeat (octaves) {
            sum += noise2(x * freq, y * freq) * amp
            norm += amp
            amp *= gain
            freq *= lacunarity
        }
        return sum / norm
    }

    fun ridged2(x: Double, y: Double, octaves: Int = 3): Double {
        var amp = 1.0; var freq = 1.0; var sum = 0.0; var norm = 0.0
        repeat (octaves) {
            val n = 1.0 - kotlin.math.abs(noise2(x * freq, y * freq))
            sum += n * n * amp
            norm += amp
            amp *= 0.5
            freq *= 2.0
        }
        return sum / norm
    }

    private fun lerp(a: Double, b: Double, t: Double): Double = a + (b - a) * t
}
