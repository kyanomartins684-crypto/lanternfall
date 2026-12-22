import Foundation
import simd

/// Local flood-fill lighting. The chunk interior is meshed from this 32x32x32 result.
/// A one-block margin lets light enter from neighbouring chunks without depending on their cache.
public enum LightEngine {
    public struct Sample: Equatable, Sendable {
        public let block: UInt8
        public let sky: UInt8
    }

    public static func pack(block: UInt8, sky: UInt8) -> UInt8 {
        ((block & 0x0F) << 4) | (sky & 0x0F)
    }

    /// Computes block light and sky light for one chunk with a one-block border.
    public static func computeLight(coord: ChunkCoordinate, world: World) -> [UInt8] {
        let n = 34
        let ox = coord.x * 32 - 1, oy = coord.y * 32 - 1, oz = coord.z * 32 - 1
        let total = n * n * n
        var blockLight = [UInt8](repeating: 0, count: total)
        var skyLight = [UInt8](repeating: 0, count: total)
        var solid = [Bool](repeating: false, count: total)
        var emitters: [(Int, UInt8)] = []
        var skyQueue: [Int] = []

        func idx(_ x: Int, _ y: Int, _ z: Int) -> Int { (y * n + z) * n + x }

        for ly in 0..<n {
            let wy = oy + ly
            for lz in 0..<n {
                let wz = oz + lz
                for lx in 0..<n {
                    let wx = ox + lx
                    let id = world.meshBlock(wx, wy, wz)
                    let def = BlockCatalog.shared[id]
                    let opaque = def.shape == .cube && def.solid && !def.transparent && def.layer == .opaque
                    let i = idx(lx, ly, lz)
                    solid[i] = opaque
                    if def.light > 0 && !opaque {
                        blockLight[i] = def.light
                        emitters.append((i, def.light))
                    }
                }
            }
        }

        // Sky columns: full strength until the first opaque block.
        for lz in 0..<n {
            for lx in 0..<n {
                var open = true
                for ly in stride(from: n - 1, through: 0, by: -1) {
                    let i = idx(lx, ly, lz)
                    if solid[i] {
                        open = false
                        break
                    }
                    if open {
                        skyLight[i] = 15
                        skyQueue.append(i)
                    }
                }
            }
        }

        // Block-light flood fill.
        var q = emitters
        var head = 0
        while head < q.count {
            let (i, level) = q[head]; head += 1
            if level <= 1 { continue }
            let lx = i % n, lz = (i / n) % n, ly = i / (n * n)
            let next = level - 1
            for (dx, dy, dz) in [(1,0,0),(-1,0,0),(0,1,0),(0,-1,0),(0,0,1),(0,0,-1)] {
                let nx = lx + dx, ny = ly + dy, nz = lz + dz
                guard nx >= 0, nx < n, ny >= 0, ny < n, nz >= 0, nz < n else { continue }
                let j = idx(nx, ny, nz)
                if solid[j] || blockLight[j] >= next { continue }
                blockLight[j] = next
                q.append((j, next))
            }
        }

        // Sky-light flood fill (every step costs one level after entering shade).
        var sq = skyQueue
        var shead = 0
        while shead < sq.count {
            let i = sq[shead]; shead += 1
            let level = skyLight[i]
            if level <= 1 { continue }
            let lx = i % n, lz = (i / n) % n, ly = i / (n * n)
            for (dx, dy, dz) in [(1,0,0),(-1,0,0),(0,1,0),(0,-1,0),(0,0,1),(0,0,-1)] {
                let nx = lx + dx, ny = ly + dy, nz = lz + dz
                guard nx >= 0, nx < n, ny >= 0, ny < n, nz >= 0, nz < n else { continue }
                let j = idx(nx, ny, nz)
                if solid[j] { continue }
                // Direct sun straight down keeps its strength.
                let next = (dx == 0 && dz == 0 && dy == -1) ? level : level - 1
                if skyLight[j] >= next { continue }
                skyLight[j] = next
                sq.append(j)
            }
        }

        var result = [UInt8](repeating: 0, count: 32 * 32 * 32)
        for y in 0..<32 {
            for z in 0..<32 {
                for x in 0..<32 {
                    let i = idx(x + 1, y + 1, z + 1)
                    result[(y * 32 + z) * 32 + x] = pack(block: blockLight[i], sky: skyLight[i])
                }
            }
        }
        return result
    }
}
