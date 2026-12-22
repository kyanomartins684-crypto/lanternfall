import Foundation
import simd

/// Local flood-fill lighting. The chunk interior is meshed from this 32x32x32 result.
/// A one-block margin lets light enter from neighbouring chunks without depending on their cache.
public enum LightEngine {
    public struct Sample: Equatable, Sendable {
        public let block: UInt8
        public let sky: UInt8
    }

    private static let n = 34
    private static let total = 34 * 34 * 34
    private static let dx: [Int] = [1, -1, 0, 0, 0, 0]
    private static let dy: [Int] = [0, 0, 1, -1, 0, 0]
    private static let dz: [Int] = [0, 0, 0, 0, 1, -1]

    public static func pack(block: UInt8, sky: UInt8) -> UInt8 {
        ((block & 0x0F) << 4) | (sky & 0x0F)
    }

    /// Computes block light and sky light for one chunk with a one-block border.
    public static func computeLight(coord: ChunkCoordinate, world: World) -> [UInt8] {
        computeLight(coord: coord, blocks: world.copyBlockMargin(coord: coord))
    }

    /// Pure snapshot version: no world lock is held while the flood fills run.
    static func computeLight(coord: ChunkCoordinate, blocks: [BlockID]) -> [UInt8] {
        let n = LightEngine.n
        let hotTraits = BlockCatalog.shared.traits
        var blockLight = [UInt8](repeating: 0, count: total)
        var skyLight = [UInt8](repeating: 0, count: total)
        var solid = [Bool](repeating: false, count: total)
        var blockQueue = [Int32]()
        blockQueue.reserveCapacity(512)

        blocks.withUnsafeBufferPointer { bp in
            solid.withUnsafeMutableBufferPointer { sp in
                blockLight.withUnsafeMutableBufferPointer { blp in
                    skyLight.withUnsafeMutableBufferPointer { slp in
                        var i = 0
                        for _ in 0..<n {
                            for _ in 0..<n {
                                for _ in 0..<n {
                                    let t = hotTraits[Int(bp[i])]
                                    let opaque = t.opaqueCube
                                    sp[i] = opaque
                                    if t.light > 0 && !opaque {
                                        blp[i] = t.light
                                        if t.light > 1 { blockQueue.append(Int32(i)) }
                                    }
                                    i += 1
                                }
                            }
                        }

                        // Sky columns: full strength until the first opaque block.
                        let layer = n * n
                        for lz in 0..<n {
                            for lx in 0..<n {
                                var cur = (n - 1) * layer + lz * n + lx
                                while cur >= 0 {
                                    if sp[cur] { break }
                                    slp[cur] = 15
                                    cur -= layer
                                }
                            }
                        }

                        // Block-light flood fill. Level is stored in the cell itself.
                        var head = 0
                        while head < blockQueue.count {
                            let ci = Int(blockQueue[head]); head += 1
                            let level = blp[ci]
                            if level <= 1 { continue }
                            let lx = ci % n, lz = (ci / n) % n, ly = ci / layer
                            let next = level - 1
                            for d in 0..<6 {
                                let nx = lx + dx[d], ny = ly + dy[d], nz = lz + dz[d]
                                guard nx >= 0, nx < n, ny >= 0, ny < n, nz >= 0, nz < n else { continue }
                                let j = ny * layer + nz * n + nx
                                if sp[j] || blp[j] >= next { continue }
                                blp[j] = next
                                blockQueue.append(Int32(j))
                            }
                        }

                        // Sky-light flood fill. Seed only sunlit cells that touch shade, so the
                        // queue holds the shadow boundary instead of every open-sky cell.
                        var skyQueue = [Int32]()
                        skyQueue.reserveCapacity(1024)
                        for ly in 0..<n {
                            for lz in 0..<n {
                                for lx in 0..<n {
                                    let i = ly * layer + lz * n + lx
                                    if slp[i] != 15 { continue }
                                    var boundary = false
                                    if lx > 0 && slp[i - 1] < 15 && !sp[i - 1] { boundary = true }
                                    else if lx < n - 1 && slp[i + 1] < 15 && !sp[i + 1] { boundary = true }
                                    else if lz > 0 && slp[i - n] < 15 && !sp[i - n] { boundary = true }
                                    else if lz < n - 1 && slp[i + n] < 15 && !sp[i + n] { boundary = true }
                                    else if ly > 0 && !sp[i - layer] && slp[i - layer] < 15 { boundary = true }
                                    if boundary { skyQueue.append(Int32(i)) }
                                }
                            }
                        }
                        var shead = 0
                        while shead < skyQueue.count {
                            let ci = Int(skyQueue[shead]); shead += 1
                            let level = slp[ci]
                            if level <= 1 { continue }
                            let lx = ci % n, lz = (ci / n) % n, ly = ci / layer
                            for d in 0..<6 {
                                let nx = lx + dx[d], ny = ly + dy[d], nz = lz + dz[d]
                                guard nx >= 0, nx < n, ny >= 0, ny < n, nz >= 0, nz < n else { continue }
                                let j = ny * layer + nz * n + nx
                                if sp[j] { continue }
                                // Direct sun straight down keeps its strength.
                                let next = (d == 3) ? level : level - 1
                                if slp[j] >= next { continue }
                                slp[j] = next
                                skyQueue.append(Int32(j))
                            }
                        }
                    }
                }
            }
        }

        var result = [UInt8](repeating: 0, count: 32 * 32 * 32)
        result.withUnsafeMutableBufferPointer { rp in
            blockLight.withUnsafeBufferPointer { blp in
                skyLight.withUnsafeBufferPointer { slp in
                    for y in 0..<32 {
                        for z in 0..<32 {
                            let src = ((y + 1) * n + (z + 1)) * n + 1
                            let dst = (y * 32 + z) * 32
                            for x in 0..<32 {
                                rp[dst + x] = ((blp[src + x] & 0x0F) << 4) | (slp[src + x] & 0x0F)
                            }
                        }
                    }
                }
            }
        }
        return result
    }
}
