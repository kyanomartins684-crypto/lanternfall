import Foundation
import simd

// Voxel world for the new Swift game: same algorithms and constants as LanternfallGodot/scripts/world.gd
// (deterministic integer hash, seed-pinned noise, 8 biomes, caves, ores, trees, plants, 16x16x256 chunks).

public struct LFVertex: Sendable {
    public var x: Float, y: Float, z: Float
    public var u: Float, v: Float
    public var r: Float, g: Float, b: Float, a: Float
    public var sky: Float, block: Float
    public init(_ px: Float, _ py: Float, _ pz: Float, _ pu: Float, _ pv: Float, _ pr: Float, _ pg: Float, _ pb: Float, _ pa: Float, _ ps: Float, _ pbl: Float) {
        x = px; y = py; z = pz; u = pu; v = pv; r = pr; g = pg; b = pb; a = pa; sky = ps; block = pbl
    }
}

public struct LFMeshData: Sendable {
    public var opaque: [LFVertex] = []
    public var opaqueIndices: [UInt32] = []
    public var blend: [LFVertex] = []
    public var blendIndices: [UInt32] = []
    public var isEmpty: Bool { opaqueIndices.isEmpty && blendIndices.isEmpty }
}

public struct LFChunkCoord: Hashable, Sendable { public let x: Int; public let z: Int }

public struct LFPosKey: Hashable, Sendable { public let x: Int; public let y: Int; public let z: Int }

public struct LFRayHit: Sendable {
    public let x: Int, y: Int, z: Int
    public let nx: Int, ny: Int, nz: Int
    public let id: UInt8
    public let dist: Float
}

public final class LFChunk {
    public let coord: LFChunkCoord
    public var blocks: [UInt8]
    public var hmap: [Int16]
    public var tops: Int
    public init(coord: LFChunkCoord) {
        self.coord = coord
        blocks = [UInt8](repeating: 0, count: 16 * 16 * 256)
        hmap = [Int16](repeating: 0, count: 256)
        tops = 0
    }
}

private struct LFLight { let x: Int; let y: Int; let z: Int; let level: Int }

public final class LFWorld: @unchecked Sendable {
    public static let chunkSize = 16
    public static let height = 256
    public static let sea = 62

    public let data = LFData.shared
    public let seed: Int64
    public private(set) var chunks: [LFChunkCoord: LFChunk] = [:]
    public private(set) var dirty: Set<LFChunkCoord> = []
    public private(set) var changes: [LFPosKey: String] = [:]
    private var lights: [LFChunkCoord: [LFLight]] = [:]
    private var biomeCache: [Int64: String] = [:]
    /// "" overworld, "lumen_deeps", "aether_sky". Same structures and realm layout as Godot `world.gd`.
    public var realm = ""
    private var structCache: [Int: (kind: String, base: Int)] = [:]
    private var fortressRegion: LFChunkCoord?
    private var fortressScanned = false
    /// Levers that are on. Copper wire carries their power to lumen lamps (same rules as Godot).
    public var powerSources: Set<LFPosKey> = []

    public let airID: UInt8 = 0
    public let understoneID: UInt8
    public let waterID: UInt8
    public let lavaID: UInt8
    private let blockKeys: [String]

    public init(seed: Int64) {
        self.seed = seed
        understoneID = data.blockID("understone")
        waterID = data.blockID("water")
        lavaID = data.blockID("lava")
        blockKeys = data.blocks.map { $0.key }
    }

    // MARK: Noise (same hash as world.gd)

    @inline(__always) static func h2(_ s: Int64, _ x: Int64, _ z: Int64) -> Float {
        var h: Int64 = (x &* 374761393 &+ z &* 668265263 &+ s &* 1442695041) & 0x7fffffff
        h = ((h ^ (h >> 13)) &* 1274126177) & 0x7fffffff
        h = h ^ (h >> 16)
        return Float(h & 0xffffff) / 16777215.0
    }

    @inline(__always) static func h3(_ s: Int64, _ x: Int64, _ y: Int64, _ z: Int64) -> Float {
        var h: Int64 = (x &* 374761393 &+ y &* 1274126177 &+ z &* 668265263 &+ s &* 1442695041) & 0x7fffffff
        h = ((h ^ (h >> 13)) &* 1274126177) & 0x7fffffff
        h = h ^ (h >> 16)
        return Float(h & 0xffffff) / 16777215.0
    }

    static func n2(_ s: Int64, _ x: Float, _ z: Float) -> Float {
        let xi = Int64(floor(Double(x))); let zi = Int64(floor(Double(z)))
        let fx = x - Float(xi); let fz = z - Float(zi)
        let u = fx * fx * (3 - 2 * fx); let v = fz * fz * (3 - 2 * fz)
        let a = h2(s, xi, zi); let b = h2(s, xi + 1, zi); let c = h2(s, xi, zi + 1); let d = h2(s, xi + 1, zi + 1)
        let ab = a + (b - a) * u; let cd = c + (d - c) * u
        return (ab + (cd - ab) * v) * 2 - 1
    }

    static func fbm2(_ s: Int64, _ x: Float, _ z: Float, _ oct: Int) -> Float {
        var total: Float = 0; var amp: Float = 1; var norm: Float = 0
        var fx = x; var fz = z
        for i in 0..<oct {
            total += n2(s + Int64(i * 17), fx, fz) * amp
            norm += amp; amp *= 0.5; fx *= 2; fz *= 2
        }
        return total / norm
    }

    static func n3(_ s: Int64, _ x: Float, _ y: Float, _ z: Float) -> Float {
        let xi = Int64(floor(Double(x))); let yi = Int64(floor(Double(y))); let zi = Int64(floor(Double(z)))
        let fx = x - Float(xi); let fy = y - Float(yi); let fz = z - Float(zi)
        let u = fx * fx * (3 - 2 * fx); let v = fy * fy * (3 - 2 * fy); let w = fz * fz * (3 - 2 * fz)
        let c000 = h3(s, xi, yi, zi), c100 = h3(s, xi + 1, yi, zi), c010 = h3(s, xi, yi + 1, zi), c110 = h3(s, xi + 1, yi + 1, zi)
        let c001 = h3(s, xi, yi, zi + 1), c101 = h3(s, xi + 1, yi, zi + 1), c011 = h3(s, xi, yi + 1, zi + 1), c111 = h3(s, xi + 1, yi + 1, zi + 1)
        let x00 = c000 + (c100 - c000) * u, x10 = c010 + (c110 - c010) * u
        let x01 = c001 + (c101 - c001) * u, x11 = c011 + (c111 - c011) * u
        let y0 = x00 + (x10 - x00) * v, y1 = x01 + (x11 - x01) * v
        return (y0 + (y1 - y0) * w) * 2 - 1
    }

    // MARK: Biomes and terrain

    static func pickBiome(temp: Float, moist: Float, cont: Float, volc: Float) -> String {
        if cont < -0.24 { return "tidewake_sea" }
        if temp > 0.30 && volc > 0.40 { return "cinder_reach" }
        if temp < -0.26 { return "frostspine" }
        if temp > 0.26 && moist < -0.04 { return "glass_dunes" }
        if temp > 0.14 && moist > 0.28 { return "goldturf_wilds" }
        if moist > 0.30 { return "mistfen" }
        if moist > 0.02 { return "umbrella_woods" }
        return "amber_meadows"
    }

    public func biomeAt(_ wx: Int, _ wz: Int) -> String {
        let cx = wx >> 3; let cz = wz >> 3
        let key = (Int64(cx) &* 0x100000000) | (Int64(cz) & 0xffffffff)
        if let b = biomeCache[key] { return b }
        let fx = Float(cx * 8 + 4); let fz = Float(cz * 8 + 4)
        let s = seed
        let temp = LFWorld.fbm2(s + 11, fx * 0.0030, fz * 0.0030, 2)
        let moist = LFWorld.fbm2(s + 23, fx * 0.0035, fz * 0.0035, 2)
        let cont = LFWorld.fbm2(s + 37, fx * 0.0018, fz * 0.0018, 2)
        let volc = LFWorld.n2(s + 51, fx * 0.005, fz * 0.005)
        let b = LFWorld.pickBiome(temp: temp, moist: moist, cont: cont, volc: volc)
        biomeCache[key] = b
        return b
    }

    private func rawHeight(_ wx: Int, _ wz: Int, _ bkey: String) -> Float {
        let b = data.biome(bkey)
        let n = LFWorld.fbm2(seed + 71, Float(wx) * 0.0075, Float(wz) * 0.0075, 3)
        let d = LFWorld.n2(seed + 83, Float(wx) * 0.035, Float(wz) * 0.035)
        var h = b.base + b.amplitude * n + b.amplitude * 0.28 * b.roughness * d
        if bkey == "tidewake_sea" { h = min(h, Float(LFWorld.sea - 5) + n * 3.0) }
        return min(max(h, 4.0), 170.0)
    }

    public func heightAt(_ wx: Int, _ wz: Int) -> Int {
        let center = biomeAt(wx, wz)
        var acc = rawHeight(wx, wz, center) * 2.0
        var weight: Float = 2.0
        for off in [(8, 0), (-8, 0), (0, 8), (0, -8)] {
            let b = biomeAt(wx + off.0, wz + off.1)
            acc += rawHeight(wx + off.0, wz + off.1, b)
            weight += 1.0
        }
        return min(max(Int((acc / weight).rounded()), 4), LFWorld.height - 40)
    }

    public func findSpawn() -> SIMD3<Float> {
        for r in 0..<60 {
            for dx in -r...r {
                for dz in -r...r {
                    if abs(dx) != r && abs(dz) != r { continue }
                    let b = biomeAt(dx, dz)
                    if b == "tidewake_sea" || b == "cinder_reach" { continue }
                    let h = heightAt(dx, dz)
                    if h > LFWorld.sea + 2 { return SIMD3(Float(dx) + 0.5, Float(h + 1), Float(dz) + 0.5) }
                }
            }
        }
        return SIMD3(0.5, Float(heightAt(0, 0) + 1), 0.5)
    }

    // MARK: Chunk data

    @inline(__always) private func idx(_ lx: Int, _ y: Int, _ lz: Int) -> Int { (y * 16 + lz) * 16 + lx }

    public func ensureChunk(_ c: LFChunkCoord) {
        if chunks[c] != nil { return }
        let chunk = generateChunk(c)
        chunks[c] = chunk
        dirty.insert(c)
        for n in [LFChunkCoord(x: c.x + 1, z: c.z), LFChunkCoord(x: c.x - 1, z: c.z), LFChunkCoord(x: c.x, z: c.z + 1), LFChunkCoord(x: c.x, z: c.z - 1)] {
            if chunks[n] != nil { dirty.insert(n) }
        }
    }

    public func chunk(_ c: LFChunkCoord) -> LFChunk? { chunks[c] }

    public func clearDirty(_ c: LFChunkCoord) { dirty.remove(c) }
    public func dirtyList() -> [LFChunkCoord] { Array(dirty) }

    public func getID(_ wx: Int, _ wy: Int, _ wz: Int) -> UInt8 {
        if wy < 0 { return understoneID }
        if wy >= LFWorld.height { return 0 }
        guard let c = chunks[LFChunkCoord(x: wx >> 4, z: wz >> 4)] else { return 0 }
        return c.blocks[idx(wx & 15, wy, wz & 15)]
    }

    public func getKey(_ wx: Int, _ wy: Int, _ wz: Int) -> String {
        let id = getID(wx, wy, wz)
        return id == 0 ? "" : blockKeys[Int(id) - 1]
    }

    public func setBlock(_ wx: Int, _ wy: Int, _ wz: Int, _ key: String, record: Bool = true) {
        guard wy >= 0, wy < LFWorld.height else { return }
        let c = LFChunkCoord(x: wx >> 4, z: wz >> 4)
        ensureChunk(c)
        guard let chunk = chunks[c] else { return }
        let id = data.blockID(key)
        chunk.blocks[idx(wx & 15, wy, wz & 15)] = id
        if wy + 1 > chunk.tops { chunk.tops = wy + 1 }
        if record { changes[LFPosKey(x: wx, y: wy, z: wz)] = key }
        updateLightList(c, wx, wy, wz, key)
        markDirty(c, wx, wy, wz)
    }

    private func updateLightList(_ c: LFChunkCoord, _ wx: Int, _ wy: Int, _ wz: Int, _ key: String) {
        var lvl = data.block(key)?.light ?? 0
        if key == "lumen_lamp" && !isPowered(wx, wy, wz) { lvl = 0 }
        var arr = lights[c] ?? []
        arr.removeAll { $0.x == wx && $0.y == wy && $0.z == wz }
        if lvl > 0 { arr.append(LFLight(x: wx, y: wy, z: wz, level: lvl)) }
        lights[c] = arr
    }

    // MARK: Wiring: lever + copper wire -> lumen lamp

    private static let wireDirs: [(Int, Int, Int)] = [(1, 0, 0), (-1, 0, 0), (0, 1, 0), (0, -1, 0), (0, 0, 1), (0, 0, -1)]

    /// A lamp is powered when copper wire links it (up to 64 wire blocks) to a lever that is on.
    public func isPowered(_ wx: Int, _ wy: Int, _ wz: Int) -> Bool {
        if powerSources.isEmpty { return false }
        for (dx, dy, dz) in LFWorld.wireDirs {
            if powerSources.contains(LFPosKey(x: wx + dx, y: wy + dy, z: wz + dz)) { return true }
        }
        var seen: Set<LFPosKey> = [LFPosKey(x: wx, y: wy, z: wz)]
        var queue: [(Int, Int, Int)] = []
        for (dx, dy, dz) in LFWorld.wireDirs {
            let nx = wx + dx, ny = wy + dy, nz = wz + dz
            let k = LFPosKey(x: nx, y: ny, z: nz)
            if !seen.contains(k) && getKey(nx, ny, nz) == "copper_wire" {
                seen.insert(k); queue.append((nx, ny, nz))
            }
        }
        var steps = 0
        var head = 0
        while head < queue.count && steps < 64 {
            steps += 1
            let cell = queue[head]; head += 1
            for (dx, dy, dz) in LFWorld.wireDirs {
                let nx = cell.0 + dx, ny = cell.1 + dy, nz = cell.2 + dz
                if powerSources.contains(LFPosKey(x: nx, y: ny, z: nz)) { return true }
                let k = LFPosKey(x: nx, y: ny, z: nz)
                if !seen.contains(k) && getKey(nx, ny, nz) == "copper_wire" {
                    seen.insert(k); queue.append((nx, ny, nz))
                }
            }
        }
        return false
    }

    /// Flips a lever and refreshes lamps near it. Returns the new lever state.
    @discardableResult
    public func toggleLever(_ x: Int, _ y: Int, _ z: Int) -> Bool {
        let pos = LFPosKey(x: x, y: y, z: z)
        let on: Bool
        if powerSources.contains(pos) { powerSources.remove(pos); on = false }
        else { powerSources.insert(pos); on = true }
        for lx in (x - 14)...(x + 14) {
            for ly in max(0, y - 6)...min(LFWorld.height - 1, y + 6) {
                for lz in (z - 14)...(z + 14) where getKey(lx, ly, lz) == "lumen_lamp" {
                    let c = LFChunkCoord(x: lx >> 4, z: lz >> 4)
                    ensureChunk(c)
                    updateLightList(c, lx, ly, lz, "lumen_lamp")
                    markDirty(c, lx, ly, lz)
                }
            }
        }
        return on
    }

    private func markDirty(_ c: LFChunkCoord, _ wx: Int, _ wy: Int, _ wz: Int) {
        dirty.insert(c)
        let lx = wx & 15; let lz = wz & 15
        if lx == 0 { dirty.insert(LFChunkCoord(x: c.x - 1, z: c.z)) }
        if lx == 15 { dirty.insert(LFChunkCoord(x: c.x + 1, z: c.z)) }
        if lz == 0 { dirty.insert(LFChunkCoord(x: c.x, z: c.z - 1)) }
        if lz == 15 { dirty.insert(LFChunkCoord(x: c.x, z: c.z + 1)) }
    }

    private static let ores: [(String, Int, Int, Float)] = [
        ("coal_ore", 3, 200, 0.010), ("copper_ore", 8, 160, 0.007), ("iron_ore", 12, 120, 0.006),
        ("silver_ore", 20, 64, 0.004), ("gold_ore", 8, 40, 0.003), ("azurite_ore", 4, 28, 0.0025),
        ("garnet_ore", 4, 22, 0.002), ("cinderite_ore", 4, 34, 0.0025)
    ]

    private func oreAt(_ wx: Int, _ wy: Int, _ wz: Int, _ bkey: String) -> String {
        let r = LFWorld.h3(seed + 131, Int64(wx), Int64(wy), Int64(wz))
        let depthBonus = 1.0 + max(0.0, 70.0 - Float(wy)) * 0.012
        var acc: Float = 0
        for o in LFWorld.ores {
            if wy < o.1 || wy > o.2 { continue }
            var p = o.3
            if o.0 == "cinderite_ore" { p *= bkey == "cinder_reach" ? 4.0 : 0.5 }
            else if o.0 == "azurite_ore" || o.0 == "garnet_ore" || o.0 == "silver_ore" { p *= depthBonus }
            acc += p
            if r < acc { return o.0 }
        }
        return ""
    }

    public func generateChunk(_ c: LFChunkCoord) -> LFChunk {
        let chunk = LFChunk(coord: c)
        if !realm.isEmpty {
            generateRealmChunk(chunk)
            return chunk
        }
        let ox = c.x * 16; let oz = c.z * 16
        var bcol = [String](repeating: "", count: 256)
        var topY = 0
        var ids = [UInt8](repeating: 0, count: LFData.shared.blocks.count + 1)
        for (i, k) in blockKeys.enumerated() { ids[i + 1] = data.blockID(k) }
        let idMossturf = data.blockID("mossturf"), idLoam = data.blockID("loam"), idSlate = data.blockID("slate"), idDeeprock = data.blockID("deeprock")
        let idPaleSand = data.blockID("pale_sand"), idClay = data.blockID("clay"), idLava = lavaID, idWater = waterID, idUnder = understoneID

        for lz in 0..<16 {
            for lx in 0..<16 {
                let wx = ox + lx; let wz = oz + lz
                let bkey = biomeAt(wx, wz)
                let h = heightAt(wx, wz)
                chunk.hmap[lz * 16 + lx] = Int16(h)
                bcol[lz * 16 + lx] = bkey
                let b = data.biome(bkey)
                var topID = data.blockID(b.top)
                if h < LFWorld.sea { topID = bkey == "mistfen" ? idClay : idPaleSand }
                let fillID = data.blockID(b.filler)
                let stoneID = data.blockID(b.stone)
                let deepID = data.blockID(b.deep)
                let top = topID > 0 ? topID : idMossturf
                let fill = fillID > 0 ? fillID : idLoam
                let stone = stoneID > 0 ? stoneID : idSlate
                let deep = deepID > 0 ? deepID : idDeeprock
                let fillDepth = bkey == "frostspine" ? 2 : 3
                let caveTop = min(h - 6, 180)
                for y in 0...h {
                    var id = stone
                    if y == 0 || (y <= 2 && LFWorld.h3(seed + 7, Int64(wx), Int64(y), Int64(wz)) < 0.7) {
                        id = idUnder
                    } else if y == h {
                        id = top
                    } else if y >= h - fillDepth {
                        id = fill
                    } else if y < h - fillDepth - 14 {
                        id = deep
                    }
                    if y > 1 && y < caveTop && id != idUnder {
                        let cn = LFWorld.n3(seed + 101, Float(wx) * 0.055, Float(y) * 0.085, Float(wz) * 0.055)
                        if abs(cn) < 0.075 {
                            id = 0
                        } else if y < 120 && y > 8 {
                            let w1 = LFWorld.n3(seed + 113, Float(wx) * 0.045, Float(y) * 0.06, Float(wz) * 0.045)
                            let w2 = LFWorld.n3(seed + 127, Float(wx) * 0.045, Float(y) * 0.06, Float(wz) * 0.045)
                            if abs(w1) < 0.030 && abs(w2) < 0.030 { id = 0 }
                        }
                    }
                    if id == stone || id == deep {
                        let ore = oreAt(wx, y, wz, bkey)
                        if !ore.isEmpty { id = data.blockID(ore) }
                    }
                    if y <= 9 && id == 0 && bkey == "cinder_reach" { id = idLava }
                    if id != 0 {
                        chunk.blocks[idx(lx, y, lz)] = id
                        if y > topY { topY = y }
                    }
                }
                if h < LFWorld.sea {
                    for y in (h + 1)...LFWorld.sea {
                        chunk.blocks[idx(lx, y, lz)] = idWater
                        if y > topY { topY = y }
                    }
                }
            }
        }
        // Trees and plants, kept 2 blocks inside the chunk so chunks stay independent.
        for lz in 2..<14 {
            for lx in 2..<14 {
                let wx = ox + lx; let wz = oz + lz
                let h = Int(chunk.hmap[lz * 16 + lx])
                if h <= LFWorld.sea + 1 || h >= LFWorld.height - 30 { continue }
                let b = data.biome(bcol[lz * 16 + lx])
                let r = LFWorld.h2(seed + 201, Int64(wx), Int64(wz))
                if r < b.treeDensity {
                    if !b.trees.isEmpty {
                        let pick = Int(LFWorld.h2(seed + 211, Int64(wx), Int64(wz)) * 0.999 * Float(b.trees.count)) % b.trees.count
                        let species = b.trees[pick]
                        if data.isBlock(species + "_log") {
                            placeTree(chunk, lx, h, lz, species, wx, wz)
                            if topY < h + 8 { topY = h + 8 }
                            continue
                        }
                    }
                }
                if !b.plants.isEmpty && LFWorld.h2(seed + 223, Int64(wx), Int64(wz)) < 0.07 {
                    let pi = (Int(LFWorld.h2(seed + 229, Int64(wx), Int64(wz)) * 99.0)) % b.plants.count
                    var pk = b.plants[pi]
                    if pk == "amberberry_bush" || pk == "fern" { pk = "tall_grass" }
                    if data.isBlock(pk) {
                        let i = idx(lx, h + 1, lz)
                        if chunk.blocks[i] == 0 {
                            chunk.blocks[i] = data.blockID(pk)
                            if h + 1 > topY { topY = h + 1 }
                        }
                    }
                }
            }
        }
        stampStructures(chunk)
        chunk.tops = min(topY + 1, LFWorld.height)
        lights[c] = []
        return chunk
    }

    // MARK: Structures (villages, ruins and one mountain fortress)

    static let houses: [(x0: Int, z0: Int, w: Int, d: Int, doorX: Int, doorZ: Int, plank: String, log: String)] = [
        (-13, -12, 7, 6, -10, -7, "umbrellawood_planks", "umbrellawood_log"),
        (4, -12, 6, 6, 6, -7, "chalkbirch_planks", "chalkbirch_log"),
        (-12, 4, 6, 6, -10, 4, "goldgrove_planks", "goldgrove_log"),
    ]
    static let ruinPillars: [(Int, Int)] = [(5, 0), (4, 4), (0, 5), (-4, 4), (-5, 0), (-4, -4), (0, -5), (4, -4)]

    private func put(_ chunk: LFChunk, _ lx: Int, _ y: Int, _ lz: Int, _ key: String) {
        guard y >= 0 && y < LFWorld.height, lx >= 0, lx < 16, lz >= 0, lz < 16 else { return }
        chunk.blocks[idx(lx, y, lz)] = key == "air" ? 0 : data.blockID(key)
    }

    /// The single mountain fortress sits on the nearest high frostspine hill to spawn.
    private func findFortressCell() -> LFChunkCoord? {
        if fortressScanned { return fortressRegion }
        fortressScanned = true
        for ring in 0..<9 {
            for rx in -ring...ring {
                for rz in -ring...ring where max(abs(rx), abs(rz)) == ring {
                    let cx = rx * 96 + 48, cz = rz * 96 + 48
                    if biomeAt(cx, cz) == "frostspine" && heightAt(cx, cz) >= 74 {
                        fortressRegion = LFChunkCoord(x: rx, z: rz)
                        return fortressRegion
                    }
                }
            }
        }
        return nil
    }

    func regionKind(_ rx: Int, _ rz: Int) -> (kind: String, base: Int) {
        let key = rx &* 100003 &+ rz
        if let v = structCache[key] { return v }
        let cx = rx * 96 + 48, cz = rz * 96 + 48
        var out = (kind: "", base: 0)
        let bkey = biomeAt(cx, cz)
        let hc = heightAt(cx, cz)
        if bkey != "tidewake_sea" && bkey != "cinder_reach" && hc >= LFWorld.sea + 2 && hc < LFWorld.height - 30 {
            if let fc = findFortressCell(), fc.x == rx, fc.z == rz {
                out.kind = "fortress"
            } else {
                let h = LFWorld.h2(seed + 501, Int64(rx), Int64(rz))
                if h < 0.42 { out.kind = "village" } else if h < 0.58 { out.kind = "ruin" }
            }
            out.base = hc
        }
        structCache[key] = out
        return out
    }

    private func stampStructures(_ chunk: LFChunk) {
        let ox = chunk.coord.x * 16, oz = chunk.coord.z * 16
        for lz in 0..<16 { for lx in 0..<16 {
            let wx = ox + lx, wz = oz + lz
            let rx = Int(floor(Float(wx) / 96.0)), rz = Int(floor(Float(wz) / 96.0))
            let info = regionKind(rx, rz)
            if info.kind.isEmpty { continue }
            let dx = wx - (rx * 96 + 48), dz = wz - (rz * 96 + 48)
            if abs(dx) > 19 || abs(dz) > 19 { continue }
            let base = info.base
            let h = heightAt(wx, wz)
            if info.kind == "village" { villageColumn(chunk, lx, lz, dx, dz, h, base) }
            else if info.kind == "ruin" { ruinColumn(chunk, lx, lz, dx, dz, h, base) }
            else { fortressColumn(chunk, lx, lz, dx, dz, h, base) }
        } }
    }

    private func villageColumn(_ chunk: LFChunk, _ lx: Int, _ lz: Int, _ dx: Int, _ dz: Int, _ h: Int, _ base: Int) {
        let inWell = dx >= 7 && dx <= 11 && dz >= -3 && dz <= 1
        if ((abs(dz) <= 1 && abs(dx) <= 16) || (abs(dx) <= 1 && abs(dz) <= 16)) && !inWell {
            if abs(h - base) <= 2 {
                put(chunk, lx, h, lz, "trail_earth")
                for y in (h + 1)..<min(h + 5, LFWorld.height) { put(chunk, lx, y, lz, "air") }
            }
            return
        }
        if inWell {
            let wx0 = dx - 7, wz0 = dz + 3
            if h < base { for y in (h + 1)...base { put(chunk, lx, y, lz, "loam") } }
            else if h > base + 1 { for y in (base + 2)..<min(h + 1, LFWorld.height) { put(chunk, lx, y, lz, "air") } }
            for y in (base + 1)..<(base + 4) { put(chunk, lx, y, lz, "air") }
            put(chunk, lx, base + 1, lz, "slate_bricks")
            if wx0 == 2 && wz0 == 2 { put(chunk, lx, base + 1, lz, "water") }
            if (wx0 == 0 || wx0 == 4) && (wz0 == 0 || wz0 == 4) {
                put(chunk, lx, base + 2, lz, "umbrellawood_log")
                put(chunk, lx, base + 3, lz, "umbrellawood_log")
            }
            put(chunk, lx, base + 4, lz, "umbrellawood_planks")
            return
        }
        if dx >= -17 && dx <= -14 && dz >= 4 && dz <= 11 {
            if abs(h - base) <= 2 {
                for y in (h + 1)..<min(h + 4, LFWorld.height) { put(chunk, lx, y, lz, "air") }
                put(chunk, lx, h, lz, "loam")
            }
            return
        }
        for hd in LFWorld.houses {
            if houseColumn(chunk, lx, lz, dx, dz, h, base, hd) { return }
        }
    }

    private func houseColumn(_ chunk: LFChunk, _ lx: Int, _ lz: Int, _ dx: Int, _ dz: Int, _ h: Int, _ base: Int,
                             _ hd: (x0: Int, z0: Int, w: Int, d: Int, doorX: Int, doorZ: Int, plank: String, log: String)) -> Bool {
        let x0 = hd.x0, z0 = hd.z0, x1 = hd.x0 + hd.w - 1, z1 = hd.z0 + hd.d - 1
        if dx < x0 - 1 || dx > x1 + 1 || dz < z0 - 1 || dz > z1 + 1 { return false }
        if h > base + 1 { for y in (base + 2)..<min(h + 1, LFWorld.height) { put(chunk, lx, y, lz, "air") } }
        else if h < base { for y in (h + 1)..<base { put(chunk, lx, y, lz, "loam") } }
        let inside = dx >= x0 && dx <= x1 && dz >= z0 && dz <= z1
        if inside {
            for y in (base + 2)..<(base + 6) { put(chunk, lx, y, lz, "air") }
            put(chunk, lx, base + 1, lz, hd.plank)
            let edgeX = dx == x0 || dx == x1, edgeZ = dz == z0 || dz == z1
            if edgeX || edgeZ {
                let corner = edgeX && edgeZ
                if dx == hd.doorX && dz == hd.doorZ {
                    put(chunk, lx, base + 4, lz, hd.plank)
                    put(chunk, lx, base + 5, lz, hd.log)
                } else {
                    for y in (base + 2)..<(base + 6) {
                        var wk = corner ? hd.log : hd.plank
                        if !corner && y == base + 5 { wk = hd.log }
                        else if !corner && y == base + 4 && ((edgeX && dz == (z0 + z1) / 2) || (edgeZ && dx == (x0 + x1) / 2)) { wk = "glass" }
                        put(chunk, lx, y, lz, wk)
                    }
                }
            }
            if dx == (x0 + x1) / 2 && dz == (z0 + z1) / 2 { put(chunk, lx, base + 5, lz, "lantern") }
        }
        put(chunk, lx, base + 6, lz, (abs(dx) + abs(dz)) % 2 == 0 ? hd.plank : hd.log)
        return true
    }

    private func ruinColumn(_ chunk: LFChunk, _ lx: Int, _ lz: Int, _ dx: Int, _ dz: Int, _ h: Int, _ base: Int) {
        if abs(dx) > 6 || abs(dz) > 6 { return }
        if h > base + 1 { for y in (base + 2)..<min(h + 1, LFWorld.height) { put(chunk, lx, y, lz, "air") } }
        else if h < base { for y in (h + 1)..<base { put(chunk, lx, y, lz, "loam") } }
        if abs(dx) <= 3 && abs(dz) <= 3 {
            for y in (base + 2)..<(base + 4) { put(chunk, lx, y, lz, "air") }
            put(chunk, lx, base + 1, lz, (dx + dz) % 2 == 0 ? "deeprock_bricks" : "slate_bricks")
        }
        for p in LFWorld.ruinPillars where p.0 == dx && p.1 == dz {
            let tall = 3 + Int(LFWorld.h2(seed + 521, Int64(dx), Int64(dz)) * 2.99)
            for y in (base + 2)..<(base + 2 + tall) { put(chunk, lx, y, lz, y % 2 == 0 ? "slate_bricks" : "deeprock_bricks") }
        }
    }

    private func fortressColumn(_ chunk: LFChunk, _ lx: Int, _ lz: Int, _ dx: Int, _ dz: Int, _ h: Int, _ base: Int) {
        let adx = abs(dx), adz = abs(dz)
        if adx > 15 || adz > 15 { return }
        if h > base + 1 { for y in (base + 2)..<min(h + 1, LFWorld.height) { put(chunk, lx, y, lz, "air") } }
        else if h < base + 1 { for y in (h + 1)..<(base + 2) { put(chunk, lx, y, lz, "slate_bricks") } }
        let brick = (dx + dz) % 2 == 0 ? "slate_bricks" : "deeprock_bricks"
        put(chunk, lx, base + 1, lz, brick)
        if adx == 15 || adz == 15 {
            let gate = dz == 15 && adx <= 1
            for y in (base + 2)..<(base + 8) {
                if gate && y <= base + 4 { put(chunk, lx, y, lz, "air") } else { put(chunk, lx, y, lz, brick) }
            }
            if !gate && (dx + dz) % 2 == 0 { put(chunk, lx, base + 8, lz, "deeprock_bricks") }
            if dz == 15 && adx == 2 { put(chunk, lx, base + 5, lz, "lumen_lamp") }
        }
        if adx >= 11 && adz >= 11 {
            let edge = adx == 11 || adx == 15 || adz == 11 || adz == 15
            for y in (base + 2)..<(base + 13) { put(chunk, lx, y, lz, edge ? brick : "air") }
            put(chunk, lx, base + 13, lz, "deeprock_bricks")
            if edge && (dx + dz) % 2 == 0 { put(chunk, lx, base + 14, lz, "slate_bricks") }
            if dx == (dx > 0 ? 13 : -13) && dz == (dz > 0 ? 13 : -13) { put(chunk, lx, base + 11, lz, "lantern") }
        }
        if adx <= 5 && adz <= 5 {
            for y in (base + 2)..<(base + 9) { put(chunk, lx, y, lz, "air") }
            put(chunk, lx, base + 2, lz, "slate_bricks")
            if adx == 5 || adz == 5 {
                let kdoor = dz == 5 && adx <= 1
                for y in (base + 3)..<(base + 9) {
                    if kdoor && y <= base + 4 { put(chunk, lx, y, lz, "air") } else { put(chunk, lx, y, lz, brick) }
                }
            }
        }
        if adx <= 6 && adz <= 6 { put(chunk, lx, base + 9, lz, brick) }
        if dx == 0 && dz == 0 { put(chunk, lx, base + 7, lz, "lantern") }
    }

    // MARK: Realms (Lumen Deeps and Aether Sky)

    public func enterRealm(_ newRealm: String) {
        chunks.removeAll()
        dirty.removeAll()
        lights.removeAll()
        structCache.removeAll()
        powerSources.removeAll()
        realm = newRealm
    }

    private func generateRealmChunk(_ chunk: LFChunk) {
        let c = chunk.coord
        let ox = c.x * 16, oz = c.z * 16
        var topY = 0
        for lz in 0..<16 { for lx in 0..<16 {
            let wx = ox + lx, wz = oz + lz
            var ground = 0
            if realm == "lumen_deeps" {
                ground = 26 + Int((LFWorld.n2(seed + 601, Float(wx) * 0.035, Float(wz) * 0.035) * 0.5 + 0.5) * 10.0)
                let ceilY = 92 + Int((LFWorld.n2(seed + 603, Float(wx) * 0.05, Float(wz) * 0.05) * 0.5 + 0.5) * 16.0)
                for y in 0...ground { put(chunk, lx, y, lz, y == ground ? "lumen_soil" : (y >= ground - 3 ? "lumenrock" : "deeprock")) }
                for y in ceilY..<LFWorld.height { put(chunk, lx, y, lz, "deeprock") }
                let px = Int(floor(Float(wx) / 3.0)) * 3, pz = Int(floor(Float(wz) / 3.0)) * 3
                if ceilY - 1 > ground + 1 && LFWorld.n2(seed + 613, Float(px) * 0.07, Float(pz) * 0.07) > 0.52 {
                    for y in (ground + 1)..<ceilY { put(chunk, lx, y, lz, "lumenrock") }
                }
                if LFWorld.h2(seed + 619, Int64(wx), Int64(wz)) < 0.012 && chunk.blocks[idx(lx, ground + 1, lz)] == 0 { put(chunk, lx, ground + 1, lz, "lumen_crystal") }
                if ceilY - 1 > ground + 2 && LFWorld.h2(seed + 621, Int64(wx), Int64(wz)) < 0.02 { put(chunk, lx, ceilY - 1, lz, "lumen_crystal") }
            } else {
                let d0 = sqrt(Float(wx * wx + wz * wz))
                let n = LFWorld.n2(seed + 631, Float(wx) * 0.03, Float(wz) * 0.03)
                if n > 0.18 || d0 < 10 {
                    ground = 100 + Int((LFWorld.n2(seed + 633, Float(wx) * 0.05, Float(wz) * 0.05) * 0.5 + 0.5) * 5.0)
                    var thick = 5 + Int((LFWorld.n2(seed + 637, Float(wx) * 0.08, Float(wz) * 0.08) * 0.5 + 0.5) * 6.0)
                    if d0 < 10 { thick = max(thick, 8) }
                    for y in max(0, ground - thick)...ground { put(chunk, lx, y, lz, "cloudstone") }
                    put(chunk, lx, ground, lz, "aether_turf")
                    if LFWorld.h2(seed + 641, Int64(wx), Int64(wz)) < 0.01 && d0 > 6 { put(chunk, lx, ground + 1, lz, "lumen_crystal") }
                }
            }
            chunk.hmap[lz * 16 + lx] = Int16(ground)
            if ground > topY { topY = ground }
        } }
        chunk.tops = min(topY + 1, LFWorld.height)
        lights[c] = []
    }

    /// Safe standing spot in the current realm (loads the chunk around the origin first).
    public func realmSpawn() -> SIMD3<Float> {
        let start = realm == "lumen_deeps" ? 70 : 120
        for r in 0..<9 {
            for dx in -r...r { for dz in -r...r {
                let c = LFChunkCoord(x: dx >> 4, z: dz >> 4)
                if chunks[c] == nil { chunks[c] = generateChunk(c); dirty.insert(c) }
                guard let ch = chunks[c] else { continue }
                let lx = dx & 15, lz = dz & 15
                for y in stride(from: start, through: 1, by: -1) {
                    let id = ch.blocks[idx(lx, y, lz)]
                    if id != 0 && !(data.block(id)?.liquid ?? false) {
                        return SIMD3(Float(dx) + 0.5, Float(y + 1), Float(dz) + 0.5)
                    }
                }
            } }
        }
        return SIMD3(0.5, realm == "aether_sky" ? 110 : 40, 0.5)
    }

    private func placeTree(_ chunk: LFChunk, _ lx: Int, _ h: Int, _ lz: Int, _ species: String, _ wx: Int, _ wz: Int) {
        let th = 4 + Int(LFWorld.h2(seed + 233, Int64(wx), Int64(wz)) * 3.99)
        if h + th + 3 >= LFWorld.height { return }
        let logID = data.blockID(species + "_log")
        let leafID = data.blockID(species + "_leaves")
        if logID == 0 || leafID == 0 { return }
        for ty in 1...th { chunk.blocks[idx(lx, h + ty, lz)] = logID }
        let top = h + th
        for dy in -2...2 {
            // Minecraft-style oak crown: two wide leafy layers, two 3x3 plus layers, one plus-shaped cap.
            let rad = dy <= -1 ? 2 : 1
            for dx in -rad...rad {
                for dz in -rad...rad {
                    if rad == 2 && abs(dx) == 2 && abs(dz) == 2 { continue }
                    if rad == 1 && abs(dx) == 1 && abs(dz) == 1 { continue }
                    let tx = lx + dx; let tz = lz + dz; let yy = top + dy
                    if tx < 0 || tx >= 16 || tz < 0 || tz >= 16 || yy < 0 || yy >= LFWorld.height { continue }
                    let i = idx(tx, yy, tz)
                    if chunk.blocks[i] == 0 { chunk.blocks[i] = leafID }
                }
            }
        }
    }

    public func applyChanges(_ list: [(Int, Int, Int, String)]) {
        for (x, y, z, key) in list {
            setBlock(x, y, z, key, record: false)
            changes[LFPosKey(x: x, y: y, z: z)] = key
        }
    }

    // MARK: Lighting and meshing

    public func lightAt(_ wx: Int, _ wy: Int, _ wz: Int) -> (sky: Float, block: Float) {
        let c = LFChunkCoord(x: wx >> 4, z: wz >> 4)
        var h: Int
        if let ch = chunks[c] {
            h = Int(ch.hmap[(wz & 15) * 16 + (wx & 15)])
        } else {
            h = heightAt(wx, wz)
        }
        var sky = 15
        if wy < h { sky = max(2, 15 - (h - wy) * 4) }
        if realm == "lumen_deeps" { sky = 4 }
        var best = 0
        for dx in -1...1 {
            for dz in -1...1 {
                guard let arr = lights[LFChunkCoord(x: c.x + dx, z: c.z + dz)] else { continue }
                for l in arr {
                    let d = abs(l.x - wx) + abs(l.y - wy) + abs(l.z - wz)
                    let lv = l.level - d
                    if lv > best { best = lv }
                }
            }
        }
        if wy < 12 { best = max(best, 9) }
        return (Float(min(max(sky, 0), 15)) / 15, Float(min(max(best, 0), 15)) / 15)
    }

    private static let faceN: [SIMD3<Int>] = [SIMD3(1, 0, 0), SIMD3(-1, 0, 0), SIMD3(0, 1, 0), SIMD3(0, -1, 0), SIMD3(0, 0, 1), SIMD3(0, 0, -1)]
    private static let faceC: [[SIMD3<Float>]] = [
        [SIMD3(1, 0, 0), SIMD3(1, 0, 1), SIMD3(1, 1, 1), SIMD3(1, 1, 0)],
        [SIMD3(0, 0, 1), SIMD3(0, 0, 0), SIMD3(0, 1, 0), SIMD3(0, 1, 1)],
        [SIMD3(0, 1, 0), SIMD3(1, 1, 0), SIMD3(1, 1, 1), SIMD3(0, 1, 1)],
        [SIMD3(0, 0, 0), SIMD3(1, 0, 0), SIMD3(1, 0, 1), SIMD3(0, 0, 1)],
        [SIMD3(0, 0, 1), SIMD3(1, 0, 1), SIMD3(1, 1, 1), SIMD3(0, 1, 1)],
        [SIMD3(1, 0, 0), SIMD3(0, 0, 0), SIMD3(0, 1, 0), SIMD3(1, 1, 0)]
    ]
    private static let faceShade: [Float] = [0.82, 0.82, 1.0, 0.55, 0.72, 0.72]
    private static let faceUV: [SIMD2<Float>] = [SIMD2(0, 0), SIMD2(1, 0), SIMD2(1, 1), SIMD2(0, 1)]
    private static let glowKeys: Set<String> = ["lumen_crystal", "lumen_soil", "glowcap", "starstone", "ember_crust", "torch"]

    /// Builds the render mesh of one chunk. Neighbour chunks that are not loaded count as air;
    /// they are marked dirty when they load, so the seam closes then.
    public func buildMesh(_ coord: LFChunkCoord) -> LFMeshData {
        var mesh = LFMeshData()
        guard let chunk = chunks[coord] else { return mesh }
        let tex = LFTextures.shared
        let ox = coord.x * 16; let oz = coord.z * 16
        let idLoaded = data.blocks.map { $0.id }
        var transparent = [Bool](repeating: false, count: idLoaded.count + 1)
        var liquid = [Bool](repeating: false, count: idLoaded.count + 1)
        var glow = [Bool](repeating: false, count: idLoaded.count + 1)
        var solid = [Bool](repeating: false, count: idLoaded.count + 1)
        for b in data.blocks {
            transparent[Int(b.id)] = b.transparent
            liquid[Int(b.id)] = b.liquid
            glow[Int(b.id)] = LFWorld.glowKeys.contains(b.key)
            solid[Int(b.id)] = b.solid
        }
        let top = min(chunk.tops, LFWorld.height - 1)
        for lx in 0..<16 {
            let wx = ox + lx
            for lz in 0..<16 {
                let wz = oz + lz
                for y in 0...top {
                    let id = chunk.blocks[(y * 16 + lz) * 16 + lx]
                    if id == 0 { continue }
                    let idInt = Int(id)
                    let isTrans = transparent[idInt]
                    let isLiq = liquid[idInt]
                    let key = blockKeys[idInt - 1]
                    // Water top sits a little below a full block (like Minecraft) when open to the air.
                    var waterTop: Float = 1.0
                    if isLiq {
                        let aboveId: UInt8 = y + 1 < LFWorld.height ? chunk.blocks[((y + 1) * 16 + lz) * 16 + lx] : 0
                        if aboveId != id { waterTop = 0.88 }
                    }
                    let shadeBoost: Float = glow[idInt] ? 1.6 : 1.0
                    for f in 0..<6 {
                        let n = LFWorld.faceN[f]
                        let nx = wx + n.x; let ny = y + n.y; let nz = wz + n.z
                        var nb: UInt8 = 0
                        if ny >= 0 && ny < LFWorld.height {
                            if (nx >> 4) == coord.x && (nz >> 4) == coord.z {
                                nb = chunk.blocks[(ny * 16 + (nz & 15)) * 16 + (nx & 15)]
                            } else {
                                nb = getID(nx, ny, nz)
                            }
                        }
                        let nbInt = Int(nb)
                        let nbTrans = transparent[nbInt]
                        let nbLiq = liquid[nbInt]
                        var show = false
                        if isLiq {
                            show = nb == 0 || (nbTrans && !nbLiq && nb != id)
                        } else if isTrans {
                            show = nb == 0 || (nbTrans && nb != id)
                        } else {
                            show = nb == 0 || nbTrans
                        }
                        if !show { continue }
                        let uv = tex.uvForBlock(key, face: f == 2 ? 0 : (f == 3 ? 2 : 1))
                        let light = lightAt(nx, ny, nz)
                        let shade = LFWorld.faceShade[f] * shadeBoost
                        let target = isTrans ? true : false
                        var v: [LFVertex] = []
                        v.reserveCapacity(4)
                        for ci in 0..<4 {
                            let c = LFWorld.faceC[f][ci]
                            let t = LFWorld.faceUV[ci]
                            let u = uv.0.x + (uv.1.x - uv.0.x) * t.x
                            let uy = uv.0.y + (uv.1.y - uv.0.y) * t.y
                            var py = Float(y) + c.y
                            if isLiq && c.y > 0.5 {
                                // same continuous wave as Godot world.gd::_water_wave, so rims stay closed
                                let px = Float(wx) + c.x, pz = Float(wz) + c.z
                                py = Float(y) + waterTop + 0.03 * sin(px * 0.95) + 0.02 * cos(pz * 1.15)
                            }
                            v.append(LFVertex(Float(wx) + c.x, py, Float(wz) + c.z, u, uy, shade, shade, shade, 1, light.sky, light.block))
                        }
                        if target {
                            let base = UInt32(mesh.blend.count)
                            mesh.blend.append(contentsOf: v)
                            mesh.blendIndices.append(contentsOf: [base, base + 1, base + 2, base, base + 2, base + 3])
                        } else {
                            let base = UInt32(mesh.opaque.count)
                            mesh.opaque.append(contentsOf: v)
                            mesh.opaqueIndices.append(contentsOf: [base, base + 1, base + 2, base, base + 2, base + 3])
                        }
                    }
                }
            }
        }
        return mesh
    }

    // MARK: Physics helpers and raycast

    public func isSolid(_ wx: Int, _ wy: Int, _ wz: Int) -> Bool {
        let id = getID(wx, wy, wz)
        if id == 0 { return false }
        return data.block(id)?.solid ?? true
    }

    public func isLiquid(_ wx: Int, _ wy: Int, _ wz: Int) -> Bool {
        let id = getID(wx, wy, wz)
        return id != 0 && (data.block(id)?.liquid ?? false)
    }

    /// Marches along the view ray in small steps and returns the first non-air, non-liquid block.
    public func raycast(origin: SIMD3<Float>, dir: SIMD3<Float>, maxDist: Float = 6.0) -> LFRayHit? {
        let d = simd_normalize(dir)
        let step: Float = 0.04
        var t: Float = 0
        var last = (Int(floor(origin.x)), Int(floor(origin.y)), Int(floor(origin.z)))
        while t <= maxDist {
            let p = origin + d * t
            let bx = Int(floor(p.x)); let by = Int(floor(p.y)); let bz = Int(floor(p.z))
            if (bx, by, bz) != last {
                let id = getID(bx, by, bz)
                if id != 0 && !(data.block(id)?.liquid ?? false) {
                    return LFRayHit(x: bx, y: by, z: bz, nx: last.0 - bx, ny: last.1 - by, nz: last.2 - bz, id: id, dist: t)
                }
                last = (bx, by, bz)
            }
            t += step
        }
        return nil
    }
}
