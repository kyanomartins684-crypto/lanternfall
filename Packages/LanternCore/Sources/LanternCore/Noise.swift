import Foundation
import simd

/// Seeded improved Perlin noise, deterministic across processes and platforms.
public final class PerlinNoise: @unchecked Sendable {
    private let perm: [Int]

    public init(seed: UInt64) {
        var rng = SplitMix64(seed: seed)
        var p = Array(0..<256)
        for i in stride(from: 255, through: 1, by: -1) {
            let j = Int(rng.next() % UInt64(i + 1))
            p.swapAt(i, j)
        }
        perm = p + p
    }

    private static func fade(_ t: Double) -> Double { t * t * t * (t * (t * 6 - 15) + 10) }
    private static func grad(_ hash: Int, _ x: Double, _ y: Double) -> Double {
        switch hash & 7 {
        case 0: return x + y
        case 1: return -x + y
        case 2: return x - y
        case 3: return -x - y
        case 4: return x
        case 5: return -x
        case 6: return y
        default: return -y
        }
    }
    private static func grad3(_ hash: Int, _ x: Double, _ y: Double, _ z: Double) -> Double {
        let h = hash & 15
        let u = h < 8 ? x : y
        let v = h < 4 ? y : (h == 12 || h == 14 ? x : z)
        return ((h & 1) == 0 ? u : -u) + ((h & 2) == 0 ? v : -v)
    }

    /// Two-dimensional noise in roughly [-1, 1].
    public func noise2(_ x: Double, _ y: Double) -> Double {
        let xi = Int(floor(x)) & 255, yi = Int(floor(y)) & 255
        let xf = x - floor(x), yf = y - floor(y)
        let u = Self.fade(xf), v = Self.fade(yf)
        let aa = perm[perm[xi] + yi], ab = perm[perm[xi] + yi + 1]
        let ba = perm[perm[xi + 1] + yi], bb = perm[perm[xi + 1] + yi + 1]
        let x1 = lerpD(Self.grad(aa, xf, yf), Self.grad(ba, xf - 1, yf), u)
        let x2 = lerpD(Self.grad(ab, xf, yf - 1), Self.grad(bb, xf - 1, yf - 1), u)
        return lerpD(x1, x2, v)
    }

    /// Three-dimensional noise in roughly [-1, 1].
    public func noise3(_ x: Double, _ y: Double, _ z: Double) -> Double {
        let xi = Int(floor(x)) & 255, yi = Int(floor(y)) & 255, zi = Int(floor(z)) & 255
        let xf = x - floor(x), yf = y - floor(y), zf = z - floor(z)
        let u = Self.fade(xf), v = Self.fade(yf), w = Self.fade(zf)
        let a = perm[xi] + yi, aa = perm[a] + zi, ab = perm[a + 1] + zi
        let b = perm[xi + 1] + yi, ba = perm[b] + zi, bb = perm[b + 1] + zi
        let x1 = lerpD(Self.grad3(perm[aa], xf, yf, zf), Self.grad3(perm[ba], xf - 1, yf, zf), u)
        let x2 = lerpD(Self.grad3(perm[ab], xf, yf - 1, zf), Self.grad3(perm[bb], xf - 1, yf - 1, zf), u)
        let y1 = lerpD(x1, x2, v)
        let x3 = lerpD(Self.grad3(perm[aa + 1], xf, yf, zf - 1), Self.grad3(perm[ba + 1], xf - 1, yf, zf - 1), u)
        let x4 = lerpD(Self.grad3(perm[ab + 1], xf, yf - 1, zf - 1), Self.grad3(perm[bb + 1], xf - 1, yf - 1, zf - 1), u)
        let y2 = lerpD(x3, x4, v)
        return lerpD(y1, y2, w)
    }

    public func fbm2(_ x: Double, _ y: Double, octaves: Int = 4, lacunarity: Double = 2.0, gain: Double = 0.5) -> Double {
        var amp = 1.0, freq = 1.0, sum = 0.0, norm = 0.0
        for _ in 0..<octaves {
            sum += noise2(x * freq, y * freq) * amp
            norm += amp
            amp *= gain
            freq *= lacunarity
        }
        return sum / norm
    }

    public func fbm3(_ x: Double, _ y: Double, _ z: Double, octaves: Int = 3) -> Double {
        var amp = 1.0, freq = 1.0, sum = 0.0, norm = 0.0
        for _ in 0..<octaves {
            sum += noise3(x * freq, y * freq, z * freq) * amp
            norm += amp
            amp *= 0.5
            freq *= 2.0
        }
        return sum / norm
    }

    public func ridged2(_ x: Double, _ y: Double, octaves: Int = 3) -> Double {
        var amp = 1.0, freq = 1.0, sum = 0.0, norm = 0.0
        for _ in 0..<octaves {
            let n = 1.0 - abs(noise2(x * freq, y * freq))
            sum += n * n * amp
            norm += amp
            amp *= 0.5
            freq *= 2.0
        }
        return sum / norm
    }
}

private func lerpD(_ a: Double, _ b: Double, _ t: Double) -> Double { a + (b - a) * t }
