import Foundation
import simd

public enum Biome: String, CaseIterable, Codable, Sendable {
    case amberMeadows, mistfen, glassDunes, frostspine, fungalHollows, cinderReach

    public var title: String {
        switch self {
        case .amberMeadows: return "Amber Meadows"
        case .mistfen: return "Mistfen"
        case .glassDunes: return "Glass Dunes"
        case .frostspine: return "Frostspine"
        case .fungalHollows: return "Fungal Hollows"
        case .cinderReach: return "Cinder Reach"
        }
    }

    public var surfaceBlockKey: String {
        switch self {
        case .amberMeadows: return "mossturf"
        case .mistfen: return "fen_mud"
        case .glassDunes: return "pale_sand"
        case .frostspine: return "snowpack"
        case .fungalHollows: return "loam"
        case .cinderReach: return "cinder_rock"
        }
    }
}

public enum StructureKind: String, Codable, Sendable {
    case camp, ruin, village, arena
}

public struct SpecialSite: Codable, Hashable, Sendable {
    public let kind: StructureKind
    public let index: Int
    public let name: String
    public let x: Int
    public let z: Int
    public let y: Int
    public let radius: Int
    public let biome: Biome
}

public struct WorldGenInfo: Sendable {
    public let seed: Int64
    public let spawn: SIMD3<Float>
    public let spawnBiome: Biome
    public let sites: [SpecialSite]
}

/// Procedural terrain. Every method is a pure function of seed and coordinates, so
/// chunk generation order can never change the result.
public final class TerrainGenerator: @unchecked Sendable {
    public static let chunkSize = 32
    public static let worldHeight = 192
    public static let seaLevel = 64
    public static let verticalChunks = 6

    public let seed: Int64
    private let continentNoise, erosionNoise, ridgeNoise, tempNoise, moistureNoise, caveNoise, tunnelNoise, detailNoise: PerlinNoise
    public let sites: [SpecialSite]

    public init(seed: Int64) {
        self.seed = seed
        let s = UInt64(bitPattern: seed)
        continentNoise = PerlinNoise(seed: s &+ 11)
        erosionNoise = PerlinNoise(seed: s &+ 23)
        ridgeNoise = PerlinNoise(seed: s &+ 37)
        tempNoise = PerlinNoise(seed: s &+ 41)
        moistureNoise = PerlinNoise(seed: s &+ 53)
        caveNoise = PerlinNoise(seed: s &+ 67)
        tunnelNoise = PerlinNoise(seed: s &+ 79)
        detailNoise = PerlinNoise(seed: s &+ 97)
        sites = TerrainGenerator.findSpecialSites(seed: seed)
    }

    // MARK: Climate and biomes

    public func temperature(at x: Int, z: Int) -> Double {
        let xd = Double(x), zd = Double(z)
        return 0.68 * tempNoise.noise2(xd / 430.0, zd / 430.0) + 0.32 * tempNoise.noise2(xd / 95.0 + 31, zd / 95.0 - 17)
    }

    public func moisture(at x: Int, z: Int) -> Double {
        let xd = Double(x), zd = Double(z)
        return 0.66 * moistureNoise.noise2(xd / 360.0 + 71, zd / 360.0 + 19) + 0.34 * moistureNoise.noise2(xd / 110.0 - 5, zd / 110.0 + 43)
    }

    public func biome(at x: Int, z: Int, y: Int? = nil) -> Biome {
        if y != nil && y! < 34 { return .fungalHollows }
        return biomeCached(x, z)
    }

    private func computeBiome(x: Int, z: Int) -> Biome {
        let r = hypot(Double(x), Double(z))
        if r < 46 { return .amberMeadows }
        let t = temperature(at: x, z: z)
        let m = moisture(at: x, z: z)
        let heat = t + 0.22 * tempNoise.noise2(Double(x) / 240.0 + 7, Double(z) / 240.0 - 3)
        if heat > 0.43 && m < -0.02 { return .cinderReach }
        if t < -0.2 { return .frostspine }
        if t > 0.2 && m < 0.13 { return .glassDunes }
        if m > 0.17 { return .mistfen }
        return .amberMeadows
    }

    // MARK: Pure column cache

    // Height, biome and raw height are pure functions of seed and column, but each one costs
    // dozens of Perlin samples. Generating a surface chunk 1024 columns used to evaluate
    // roughly 85,000 noise samples. Caching raw samples and biomes per column makes the blended
    // height of nearby columns share samples: the same terrain, about five times cheaper.
    private let columnLock = NSLock()
    private var rawCache: [Int64: Double] = [:]
    private var biomeCache: [Int64: Biome] = [:]
    private var heightCache: [Int64: Int] = [:]

    private func columnKey(_ x: Int, _ z: Int) -> Int64 {
        (Int64(Int32(truncatingIfNeeded: x)) << 32) | Int64(UInt32(bitPattern: Int32(truncatingIfNeeded: z)))
    }

    private func biomeCached(_ x: Int, _ z: Int) -> Biome {
        let key = columnKey(x, z)
        columnLock.lock()
        let cached = biomeCache[key]
        columnLock.unlock()
        if let cached { return cached }
        let value = computeBiome(x: x, z: z)
        columnLock.lock()
        trimColumnCachesLocked()
        biomeCache[key] = value
        columnLock.unlock()
        return value
    }

    private func rawHeightCached(_ x: Int, _ z: Int) -> Double {
        let key = columnKey(x, z)
        columnLock.lock()
        let cached = rawCache[key]
        columnLock.unlock()
        if let cached { return cached }
        let value = rawHeight(x: x, z: z, biome: biomeCached(x, z))
        columnLock.lock()
        trimColumnCachesLocked()
        rawCache[key] = value
        columnLock.unlock()
        return value
    }

    private func trimColumnCachesLocked() {
        if rawCache.count > 180_000 || biomeCache.count > 180_000 || heightCache.count > 180_000 {
            rawCache.removeAll(keepingCapacity: true)
            biomeCache.removeAll(keepingCapacity: true)
            heightCache.removeAll(keepingCapacity: true)
        }
    }

    private func rawHeight(x: Int, z: Int, biome: Biome) -> Double {
        let xd = Double(x), zd = Double(z)
        let cont = continentNoise.fbm2(xd / 520.0, zd / 520.0, octaves: 3)
        let eros = erosionNoise.fbm2(xd / 190.0, zd / 190.0, octaves: 3)
        let ridge = ridgeNoise.ridged2(xd / 150.0, zd / 150.0, octaves: 4)
        let detail = detailNoise.noise2(xd / 34.0, zd / 34.0)
        switch biome {
        case .amberMeadows:
            return 68 + cont * 8 + eros * 5 + detail * 1.8
        case .mistfen:
            return 63.5 + cont * 4 + eros * 2.2 + detail * 1.0
        case .glassDunes:
            return 67 + cont * 7 + abs(eros) * 9 + detail * 2.2
        case .frostspine:
            return 68 + cont * 12 + ridge * 30 + detail * 2.5
        case .fungalHollows:
            return 66 + cont * 8 + detail * 1.5
        case .cinderReach:
            return 65 + cont * 8 + abs(eros) * 8 + detail * 2.0
        }
    }

    /// Heights blend across an 8-block transition around each sample.
    public func height(at x: Int, z: Int) -> Int {
        let key = columnKey(x, z)
        columnLock.lock()
        let cached = heightCache[key]
        columnLock.unlock()
        if let cached { return cached }
        let value = computeHeight(x: x, z: z)
        columnLock.lock()
        trimColumnCachesLocked()
        heightCache[key] = value
        columnLock.unlock()
        return value
    }

    private func computeHeight(x: Int, z: Int) -> Int {
        let r = hypot(Double(x), Double(z))
        if r < 46 {
            let gentle = 68.5 + detailNoise.noise2(Double(x) / 28.0, Double(z) / 28.0) * 1.1
            if r < 32 { return Int(gentle.rounded()) }
            let blend = smoothstepD((r - 32) / 14)
            let outside = blendedRawHeight(at: x, z: z)
            return Int((gentle * (1 - blend) + outside * blend).rounded())
        }
        return Int(blendedRawHeight(at: x, z: z).rounded())
    }

    private func blendedRawHeight(at x: Int, z: Int) -> Double {
        // Sample raw heights on a fixed global 4-block lattice and interpolate bilinearly.
        // The old version evaluated raw noise at x-4, x+4 and x for every single column, so a
        // 32x32 chunk needed 40x40 raw height samples (tens of thousands of noise calls).
        // Anchoring to the lattice means a chunk only needs about 10x10 raw samples.
        let gx0 = floorDiv(x, 4) * 4
        let gz0 = floorDiv(z, 4) * 4
        let fx = Double(x - gx0) * 0.25
        let fz = Double(z - gz0) * 0.25
        let h00 = rawHeightCached(gx0, gz0)
        let h10 = rawHeightCached(gx0 + 4, gz0)
        let h01 = rawHeightCached(gx0, gz0 + 4)
        let h11 = rawHeightCached(gx0 + 4, gz0 + 4)
        let a = h00 + (h10 - h00) * fx
        let b = h01 + (h11 - h01) * fx
        return a + (b - a) * fz
    }

    public var spawnHeight: Int { height(at: 0, z: 0) }
    public var spawnPoint: SIMD3<Float> { SIMD3(0.5, Float(spawnHeight) + 1.01, 0.5) }
    public var spawnBiome: Biome { biome(at: 0, z: 0) }
    public var info: WorldGenInfo { WorldGenInfo(seed: seed, spawn: spawnPoint, spawnBiome: spawnBiome, sites: sites) }

    // MARK: Special sites

    private static func findSpecialSites(seed: Int64) -> [SpecialSite] {
        let gen = TerrainGenerator(seed: seed, sites: [])
        let plans: [(String, Biome, Int, StructureKind, Int, Int)] = [
            ("Tinkerfolk Stilt Village", .amberMeadows, 96, .village, 20, 1),
            ("Fen Mother's Hollow", .mistfen, 180, .arena, 15, 2),
            ("Glass Colossus Court", .glassDunes, 250, .arena, 15, 3),
            ("Frost Choir Terrace", .frostspine, 330, .arena, 15, 4),
            ("Hollow King's Crypt", .fungalHollows, 420, .arena, 15, 5),
            ("The Unlit's Scar", .cinderReach, 520, .arena, 17, 6),
        ]
        var result: [SpecialSite] = []
        var used: [SIMD2<Int>] = []
        for (i, plan) in plans.enumerated() {
            let startAngle = Double(i) * 1.17 + 0.4
            var found: (Int, Int)? = nil
            // A widening deterministic search for the target biome.
            for ring in 0..<44 {
                let radius = plan.2 + ring * 32
                let candidates = 20
                for k in 0..<candidates {
                    let a = startAngle + Double(k) * (2 * .pi / Double(candidates)) + Double(ring % 3) * 0.21
                    let x = Int((cos(a) * Double(radius)).rounded())
                    let z = Int((sin(a) * Double(radius)).rounded())
                    var b = gen.biome(at: x, z: z)
                    let th = gen.height(at: x, z: z)
                    if plan.1 == .fungalHollows {
                        if th > 58 { b = .fungalHollows }
                    }
                    guard b == plan.1 else { continue }
                    if gen.height(at: x, z: z) <= TerrainGenerator.seaLevel + 2 && plan.1 != .mistfen { continue }
                    if used.contains(where: { hypot(Double($0.x - x), Double($0.y - z)) < 72 }) { continue }
                    found = (x, z)
                    break
                }
                if found != nil { break }
            }
            let pos = found ?? (Int(cos(startAngle) * Double(plan.2)), Int(sin(startAngle) * Double(plan.2)))
            let y = plan.1 == .fungalHollows ? max(6, gen.height(at: pos.0, z: pos.1) - 24) : max(TerrainGenerator.seaLevel + 1, gen.height(at: pos.0, z: pos.1))
            used.append(SIMD2(pos.0, pos.1))
            result.append(SpecialSite(kind: plan.3, index: plan.5, name: plan.0, x: pos.0, z: pos.1, y: y, radius: plan.4, biome: plan.1))
        }
        return result
    }

    /// Private memberwise-style initializer used while searching for sites.
    private init(seed: Int64, sites: [SpecialSite], raw: Bool = true) {
        self.seed = seed
        let s = UInt64(bitPattern: seed)
        continentNoise = PerlinNoise(seed: s &+ 11)
        erosionNoise = PerlinNoise(seed: s &+ 23)
        ridgeNoise = PerlinNoise(seed: s &+ 37)
        tempNoise = PerlinNoise(seed: s &+ 41)
        moistureNoise = PerlinNoise(seed: s &+ 53)
        caveNoise = PerlinNoise(seed: s &+ 67)
        tunnelNoise = PerlinNoise(seed: s &+ 79)
        detailNoise = PerlinNoise(seed: s &+ 97)
        self.sites = sites
    }

    public func sites(ofKind kind: StructureKind) -> [SpecialSite] { sites.filter { $0.kind == kind } }
    public func arenaSite(index: Int) -> SpecialSite? { sites.first { $0.kind == .arena && $0.index == index } }

    // MARK: Chunk generation

    public func generateChunk(_ coord: ChunkCoordinate) -> Chunk {
        let chunk = Chunk(coord: coord)
        let ox = coord.x * 32, oy = coord.y * 32, oz = coord.z * 32
        // One column sample per x/z: terrain height, biome and pond are reused by the block
        // fill, cave carving and ground cover instead of evaluating noise three or four times.
        var tops = [Int](repeating: 0, count: 1024)
        var biomes = [Biome](repeating: .amberMeadows, count: 1024)
        var ponds = [Bool](repeating: false, count: 1024)
        var chalks = [Double](repeating: 0, count: 1024)
        for lx in 0..<32 {
            for lz in 0..<32 {
                let wx = ox + lx, wz = oz + lz
                let ci = lz * 32 + lx
                // height(at:) itself is cached; biome and pond are pure column functions too.
                tops[ci] = height(at: wx, z: wz)
                biomes[ci] = biome(at: wx, z: wz)
                ponds[ci] = pondInfo(wx: wx, wz: wz) > 0
                if tops[ci] > 52 { chalks[ci] = detailNoise.noise2(Double(wx) / 26.0, Double(wz) / 26.0) }
            }
        }
        for lx in 0..<32 {
            for lz in 0..<32 {
                let ci = lz * 32 + lx
                let wx = ox + lx, wz = oz + lz
                let top = tops[ci]
                let b = biomes[ci]
                let pond = ponds[ci]
                let waterTop = (b == .mistfen || b == .amberMeadows || pond) ? TerrainGenerator.seaLevel : Int.min
                let lyHi = min(31, max(top, max(waterTop, 1)) - oy)
                if lyHi < 0 { continue }
                for ly in 0...lyHi {
                    let wy = oy + ly
                    var block: BlockID = B.air
                    if wy == 0 || (wy == 1 && (lx + lz + coord.x + coord.z) % 3 != 0) {
                        block = B.deeprock
                    } else if wy <= top {
                        block = baseStone(wx: wx, wy: wy, wz: wz, top: top, biome: b, surfaceOnly: false, chalkBase: chalks[ci])
                    } else if wy <= TerrainGenerator.seaLevel && waterTop != Int.min {
                        block = B.water
                    }
                    if block != B.air { chunk.setLocal(lx, ly, lz, block) }
                }
            }
        }
        applyPonds(chunk: chunk)
        applyCaves(chunk: chunk, tops: tops, biomes: biomes, ponds: ponds)
        applyOres(chunk: chunk)
        applySpecialSites(chunk: chunk)
        applyFeatures(chunk: chunk, tops: tops, biomes: biomes, ponds: ponds)
        return chunk
    }

    private func blockAt(wx: Int, wy: Int, wz: Int, top: Int, biome: Biome) -> BlockID {
        if wy <= top { return baseStone(wx: wx, wy: wy, wz: wz, top: top, biome: biome, surfaceOnly: true) }
        return B.air
    }

    private func baseStone(wx: Int, wy: Int, wz: Int, top: Int, biome: Biome, surfaceOnly: Bool, chalkBase: Double = 0) -> BlockID {
        if wy == 0 { return B.deeprock }
        if top <= TerrainGenerator.seaLevel + 1 && biome == .mistfen { return B.fenMud }
        let depth = top - wy
        if depth == 0 {
            switch biome {
            case .amberMeadows:
                let n = detailNoise.noise2(Double(wx) / 55.0 + 8, Double(wz) / 55.0 - 2)
                return n > 0.12 ? B.goldturf : B.mossturf
            case .mistfen: return B.fenMud
            case .glassDunes: return B.paleSand
            case .frostspine: return B.snowpack
            case .fungalHollows: return B.loam
            case .cinderReach: return B.cinderRock
            }
        }
        if depth <= 3 {
            switch biome {
            case .amberMeadows: return depth == 3 && hash01(wx, wy, wz, 3) < 0.4 ? B.pebblebed : B.loam
            case .mistfen: return depth <= 1 ? B.fenMud : B.clay
            case .glassDunes: return B.paleSand
            case .frostspine: return depth <= 1 ? B.snowpack : B.rimeIce
            case .fungalHollows: return B.loam
            case .cinderReach: return B.cinderRock
            }
        }
        if biome == .cinderReach && depth < 14 { return B.cinderRock }
        // Layered stone with chalk pockets. Cheap hash wobble replaces a 3D noise call per block.
        let y = wy
        let wobble = Double(MathUtil.hash(wx, y, wz, seed: 9127) & 0xFF) / 255.0 * 0.5 - 0.25
        let chalk = chalkBase + wobble
        if y > 52 {
            if chalk > 0.28 { return B.chalkstone }
            return B.slate
        }
        if y > 22 { return chalk < -0.25 ? B.slate : B.basalt }
        return B.basalt
    }

    private func hash01(_ x: Int, _ y: Int, _ z: Int, _ salt: Int) -> Float {
        MathUtil.rand(x, y, z, seed: Int(truncatingIfNeeded: seed) &+ salt &* 7919)
    }

    // MARK: Caves and liquids

    private func applyCaves(chunk: Chunk, tops: [Int], biomes: [Biome], ponds: [Bool]) {
        let ox = chunk.coord.x * 32, oy = chunk.coord.y * 32, oz = chunk.coord.z * 32
        let minY = max(2, oy), maxY = min(190, oy + 31)
        // Caves only exist at least six blocks below the highest column in this chunk. Surface
        // chunks therefore skip most of their vertical range.
        var maxTop = 0
        for t in tops where t > maxTop { maxTop = t }
        let caveMaxY = min(maxY, maxTop - 6)
        guard minY <= caveMaxY else { return }
        // Sample cave noise on a 4-block grid in X/Z, then interpolate. This is 12x cheaper
        // than evaluating 3D noise for every block and keeps cave walls smooth.
        let step = 4, gridN = 9
        var cavern = [Double](repeating: 0, count: gridN * gridN)
        var tunnel = [Double](repeating: 0, count: gridN * gridN)
        let spawnDist = (0..<32).map { lx in (0..<32).map { lz in hypot(Double(ox + lx), Double(oz + lz)) } }
        for wy in minY...caveMaxY {
            let ly = wy - oy
            for gz in 0..<gridN {
                for gx in 0..<gridN {
                    let wx = Double(ox + gx * step), wz = Double(oz + gz * step), yd = Double(wy)
                    cavern[gz * gridN + gx] = caveNoise.noise3(wx / 42.0, yd / 25.0 + 13, wz / 42.0)
                    tunnel[gz * gridN + gx] = tunnelNoise.noise3(wx / 56.0 + 31, yd / 30.0 + 7, wz / 56.0 - 19)
                }
            }
            for lx in 0..<32 {
                let gx = lx / step, fx = Double(lx % step) / Double(step)
                for lz in 0..<32 {
                    let ci = lz * 32 + lx
                    let top = tops[ci]
                    if wy > top - 6 { continue }
                    if spawnDist[lx][lz] < 26 && wy > top - 20 { continue }
                    if ponds[ci] { continue }
                    let current = chunk.getLocal(lx, ly, lz)
                    if current == B.air || current == B.water || current == B.deeprock { continue }
                    let gz = lz / step, fz = Double(lz % step) / Double(step)
                    let a00 = cavern[gz * gridN + gx], a10 = cavern[gz * gridN + gx + 1]
                    let a01 = cavern[(gz + 1) * gridN + gx], a11 = cavern[(gz + 1) * gridN + gx + 1]
                    let ca = (a00 * (1 - fx) + a10 * fx) * (1 - fz) + (a01 * (1 - fx) + a11 * fx) * fz
                    let t00 = tunnel[gz * gridN + gx], t10 = tunnel[gz * gridN + gx + 1]
                    let t01 = tunnel[(gz + 1) * gridN + gx], t11 = tunnel[(gz + 1) * gridN + gx + 1]
                    let tu = (t00 * (1 - fx) + t10 * fx) * (1 - fz) + (t01 * (1 - fx) + t11 * fx) * fz
                    let largeCavern = ca > 0.44 && wy < top - 9
                    let winding = abs(tu) < 0.055 && wy < top - 7
                    if largeCavern || winding {
                        let b = biomes[ci]
                        let lavaLine = b == .cinderReach ? 18 : 7
                        if wy <= lavaLine {
                            chunk.setLocal(lx, ly, lz, B.lava)
                        } else {
                            chunk.setLocal(lx, ly, lz, B.air)
                            if b == .frostspine && ly > 0 && chunk.getLocal(lx, ly - 1, lz) == B.air && hash01(ox + lx, wy - 1, oz + lz, 5) < 0.5 {
                                chunk.setLocal(lx, ly - 1, lz, B.rimeIce)
                            }
                        }
                    }
                }
            }
        }
    }

    private func applyOres(chunk: Chunk) {
        let ox = chunk.coord.x * 32, oy = chunk.coord.y * 32, oz = chunk.coord.z * 32
        // Vein cells are 6 blocks wide. Loop over every cell that could touch this chunk.
        let cell = 6
        let cx0 = floorDiv(ox - 4, cell), cx1 = floorDiv(ox + 35, cell)
        let cy0 = floorDiv(oy - 4, cell), cy1 = floorDiv(oy + 35, cell)
        let cz0 = floorDiv(oz - 4, cell), cz1 = floorDiv(oz + 35, cell)
        let sd = Int(truncatingIfNeeded: seed)
        for cx in cx0...cx1 {
            for cy in cy0...cy1 {
                for cz in cz0...cz1 {
                    let h = MathUtil.hash(cx, cy, cz, seed: sd &+ 401)
                    let centerY = cy * cell + Int((h >> 8) % 6)
                    guard centerY >= 4 && centerY <= 145 else { continue }
                    let roll = Double((h >> 16) & 0xFFFF) / 65535.0
                    var ore: BlockID = B.air
                    if centerY < 16 && roll < 0.30 { ore = B.voidglassOre }
                    else if centerY < 32 && roll < 0.42 { ore = B.lumenCrystal }
                    else if centerY < 45 && roll < 0.52 { ore = B.silverOre }
                    else if centerY < 70 && roll < 0.64 { ore = B.ironOre }
                    else if centerY < 100 && roll < 0.76 { ore = B.copperOre }
                    else if centerY < 140 && roll < 0.84 { ore = B.coalOre }
                    guard ore != B.air else { continue }
                    let bx = cx * cell + Int((h >> 24) % 6)
                    let bz = cz * cell + Int((h >> 32) % 6)
                    var rng = SplitMix64(seed: h)
                    let count = rng.range(3...7)
                    var px = bx, py = centerY, pz = bz
                    for _ in 0..<count {
                        if px >= ox && px < ox + 32 && py >= oy && py < oy + 32 && pz >= oz && pz < oz + 32 {
                            let lx = px - ox, ly = py - oy, lz = pz - oz
                            let existing = chunk.getLocal(lx, ly, lz)
                            if existing == B.slate || existing == B.basalt || existing == B.chalkstone || existing == B.cinderRock || existing == B.loam {
                                chunk.setLocal(lx, ly, lz, ore)
                            }
                        }
                        px += rng.range(-1...1); py += rng.range(-1...1); pz += rng.range(-1...1)
                        if py > centerY + 2 { py = centerY + 2 }
                        if py < centerY - 2 { py = centerY - 2 }
                    }
                }
            }
        }
        // Guaranteed exposed coal near spawn (within 80 blocks).
        placeOreOutcrop(chunk: chunk, x: 19, z: -13, block: B.coalOre, size: 3)
        // Lumen crystal clusters in the fungal depths, visible from caves.
        for site in sites where site.kind == .arena && site.biome == .cinderReach {
            if chunk.coord == ChunkCoordinate(x: floorDiv(site.x, 32), y: floorDiv(site.y, 32), z: floorDiv(site.z, 32)) {
                for i in 0..<7 {
                    let p = Position(site.x + (i * 5) % 19 - 9, site.y + 5 + i % 3, site.z + (i * 7) % 19 - 9)
                    if p.chunkCoordinate() == chunk.coord { placeIfAirOrStone(chunk, p, B.lumenCrystal) }
                }
            }
        }
    }

    private func placeOreOutcrop(chunk: Chunk, x: Int, z: Int, block: BlockID, size: Int) {
        let top = height(at: x, z: z)
        for dy in 0...size {
            for dx in -size...size {
                for dz in -size...size {
                    let wx = x + dx, wy = top + dy, wz = z + dz
                    guard wx / 32 == chunk.coord.x || floorDiv(wx, 32) == chunk.coord.x else { continue }
                    guard floorDiv(wy, 32) == chunk.coord.y, floorDiv(wz, 32) == chunk.coord.z else { continue }
                    let d = dx * dx + dz * dz + dy * dy
                    if d <= size * size {
                        let lx = floorMod(wx, 32), ly = floorMod(wy, 32), lz = floorMod(wz, 32)
                        let existing = chunk.getLocal(lx, ly, lz)
                        if existing == B.air || existing == B.mossturf || existing == B.loam {
                            chunk.setLocal(lx, ly, lz, block)
                        }
                    }
                }
            }
        }
    }

    private func placeIfAirOrStone(_ chunk: Chunk, _ p: Position, _ block: BlockID) {
        guard p.chunkCoordinate() == chunk.coord else { return }
        let lx = floorMod(p.x, 32), ly = floorMod(p.y, 32), lz = floorMod(p.z, 32)
        let existing = chunk.getLocal(lx, ly, lz)
        if existing == B.air || existing == B.slate || existing == B.basalt {
            chunk.setLocal(lx, ly, lz, block)
        }
    }

    private func applyPonds(chunk: Chunk) {
        // A small pond 24 blocks from spawn guarantees water close by.
        let ox = chunk.coord.x * 32, oz = chunk.coord.z * 32
        let pondX = -23, pondZ = 17
        if ox > pondX + 9 || ox + 31 < pondX - 9 || oz > pondZ + 9 || oz + 31 < pondZ - 9 { return }
        for wx in (pondX - 8)...(pondX + 8) {
            for wz in (pondZ - 8)...(pondZ + 8) {
                let d = (hypot(Double(wx - pondX), Double(wz - pondZ)) + detailNoise.noise2(Double(wx) / 5.0, Double(wz) / 5.0) * 0.6)
                guard d < 6.5 else { continue }
                let lx = floorMod(wx, 32), lz = floorMod(wz, 32)
                guard floorDiv(wx, 32) == chunk.coord.x, floorDiv(wz, 32) == chunk.coord.z else { continue }
                let floorY = 62
                for wy in 0..<32 {
                    let worldY = chunk.coord.y * 32 + wy
                    if worldY < floorY { continue }
                    if worldY <= 64 {
                        chunk.setLocal(lx, wy, lz, worldY == floorY ? B.fenMud : B.water)
                    } else if worldY <= 70 {
                        chunk.setLocal(lx, wy, lz, B.air)
                    }
                }
                // Rim.
                for wy in max(1, floorY - 1)...floorY where wy / 32 == chunk.coord.y {
                    chunk.setLocal(lx, wy - chunk.coord.y * 32, lz, B.pebblebed)
                }
            }
        }
    }

    private func pondInfo(wx: Int, wz: Int) -> Int {
        let d = hypot(Double(wx + 23), Double(wz - 17))
        return d < 6.5 ? 1 : 0
    }

    // MARK: Structures

    private func applySpecialSites(chunk: Chunk) {
        let ox = chunk.coord.x * 32, oy = chunk.coord.y * 32, oz = chunk.coord.z * 32
        for site in sites {
            let r = site.radius + 2
            guard ox < site.x + r && ox + 31 > site.x - r, oz < site.z + r && oz + 31 > site.z - r,
                  oy < site.y + 18 && oy + 31 > site.y - 8 else { continue }
            switch site.kind {
            case .village: buildVillage(chunk: chunk, site: site, ox: ox, oy: oy, oz: oz)
            case .arena: buildArena(chunk: chunk, site: site, ox: ox, oy: oy, oz: oz)
            case .camp, .ruin: break
            }
        }
        applyRegionFeatures(chunk: chunk)
    }

    private func setWorld(_ chunk: Chunk, _ wx: Int, _ wy: Int, _ wz: Int, _ block: BlockID, force: Bool = false) {
        guard floorDiv(wx, 32) == chunk.coord.x, floorDiv(wy, 32) == chunk.coord.y, floorDiv(wz, 32) == chunk.coord.z else { return }
        let lx = floorMod(wx, 32), ly = floorMod(wy, 32), lz = floorMod(wz, 32)
        if force || chunk.getLocal(lx, ly, lz) == B.air || chunk.getLocal(lx, ly, lz) == B.water {
            chunk.setLocal(lx, ly, lz, block)
        }
    }

    private func buildArena(chunk: Chunk, site: SpecialSite, ox: Int, oy: Int, oz: Int) {
        let floor = site.y
        let r = site.radius
        let bossTheme: BlockID
        switch site.index {
        case 2: bossTheme = B.fenMud
        case 3: bossTheme = B.paleSand
        case 4: bossTheme = B.rimeIce
        case 5: bossTheme = B.basalt
        default: bossTheme = B.cinderRock
        }
        let pillarBlock = site.index == 3 ? B.glass : (site.index == 4 ? B.rimeIce : B.slateBrick)
        for dx in -r...r {
            for dz in -r...r {
                let d = hypot(Double(dx), Double(dz))
                guard d <= Double(r) + 0.5 else { continue }
                let wx = site.x + dx, wz = site.z + dz
                // Clear the arena volume and build a gently ringed floor.
                for wy in (floor - 2)...(floor + 16) {
                    let block: BlockID = wy < floor ? bossTheme : (wy == floor ? (d > Double(r) - 2 ? B.slateBrick : B.cutSlate) : B.air)
                    setWorld(chunk, wx, wy, wz, block, force: true)
                }
                // Border ring pillars and lamps.
                if dx * dx + dz * dz <= r * r && dx * dx + dz * dz >= (r - 1) * (r - 1) {
                    let angle = atan2(Double(dz), Double(dx))
                    let sector = Int(((angle + .pi) / (2 * .pi) * 12).rounded())
                    if (sector % 3 == 0) {
                        for wy in (floor + 1)...(floor + 5) { setWorld(chunk, wx, wy, wz, pillarBlock, force: true) }
                        setWorld(chunk, wx, floor + 6, wz, B.lumenLamp, force: true)
                    }
                }
            }
        }
        // Central beacon, a boss altar. Players light it to start the encounter.
        for wy in (floor + 1)...(floor + 2) { setWorld(chunk, site.x, wy, site.z, B.beacon, force: true) }
        for (dx, dz) in [(-2, 0), (2, 0), (0, -2), (0, 2)] {
            setWorld(chunk, site.x + dx, floor + 1, site.z + dz, B.torch, force: true)
        }
        // A little loot for reaching the arena.
        setWorld(chunk, site.x - 3, floor + 1, site.z - 3, B.storageCrate, force: true)
    }

    private func buildVillage(chunk: Chunk, site: SpecialSite, ox: Int, oy: Int, oz: Int) {
        let base = site.y + 1
        let r = site.radius
        for dx in -r...r {
            for dz in -r...r {
                let wx = site.x + dx, wz = site.z + dz
                let d = hypot(Double(dx), Double(dz))
                guard d <= Double(r) + 0.5 else { continue }
                let top = height(at: wx, z: wz)
                let platformY = max(base, top + 2)
                if abs(dx) < 3 || abs(dz) < 3 || d > Double(r) - 4 || (dx + dz) % 6 == 0 {
                    // Stilts go down to the ground; deck covers the walkways.
                    for wy in min(top, platformY)...platformY { setWorld(chunk, wx, wy, wz, B.umbrellaLog, force: true) }
                    if abs(dx) >= 3 && abs(dz) >= 3 {
                        setWorld(chunk, wx, platformY, wz, d > Double(r) - 4 ? B.umbrellaLog : B.planks, force: true)
                    }
                }
                // Huts in four quadrants.
                let inHutA = dx >= 7 && dx <= 12 && dz >= -8 && dz <= -3
                let inHutB = dx <= -7 && dx >= -12 && dz >= 3 && dz <= 8
                if inHutA || inHutB {
                    for wy in (platformY + 1)...(platformY + 5) { setWorld(chunk, wx, wy, wz, B.air, force: true) }
                    for wy in (platformY + 1)...(platformY + 3) {
                        let doorA = (dx == 12 && dz >= -6 && dz <= -5) || (dx >= 9 && dx <= 10 && dz == -8)
                        let doorB = (dx == -12 && dz >= 5 && dz <= 6) || (dx >= -10 && dx <= -9 && dz == 8)
                        let wallA = dx >= 6 && dx <= 13 && dz >= -9 && dz <= -2 && (dx == 7 || dx == 12 || dz == -8 || dz == -3)
                        let wallB = dx <= -6 && dx >= -13 && dz >= 2 && dz <= 9 && (dx == -7 || dx == -12 || dz == 3 || dz == 8)
                        if (wallA || wallB) && !doorA && !doorB {
                            let window = (wy == platformY + 2) && (abs(dx) == 9 && (dz == -8 || dz == -3) || abs(dx) == 10 && (dz == -8 || dz == -3))
                            setWorld(chunk, wx, wy, wz, window ? B.glass : B.fenwillowPlanks, force: true)
                        }
                    }
                    // Roof.
                    let roofY = platformY + 4
                    if dx >= 6 && dx <= 13 && dz >= -9 && dz <= -2 || dx <= -6 && dx >= -13 && dz >= 2 && dz <= 9 {
                        setWorld(chunk, wx, roofY, wz, B.thatch, force: true)
                    }
                }
                // Lanterns along the main walkways.
                if (dx == 0 && dz % 9 == 0) || (dz == 0 && dx % 9 == 0) {
                    if d < Double(r) - 5 {
                        let y = platformY
                        if !(abs(dx) < 3 && abs(dz) < 3) {
                            setWorld(chunk, wx, y + 1, wz, B.fencePost, force: true)
                            setWorld(chunk, wx, y + 2, wz, B.lantern, force: true)
                        }
                    }
                }
            }
        }
        // A workbench and crate for the player.
        let benchX = site.x + 5, benchZ = site.z - 2
        let benchY = max(base, height(at: benchX, z: benchZ) + 2) + 1
        setWorld(chunk, benchX, benchY, benchZ, B.workbench, force: true)
        setWorld(chunk, benchX + 1, benchY, benchZ, B.storageCrate, force: true)
        setWorld(chunk, benchX + 2, benchY, benchZ, B.forge, force: true)
        _ = (ox, oy, oz)
    }

    private func applyRegionFeatures(chunk: Chunk) {
        let ox = chunk.coord.x * 32, oz = chunk.coord.z * 32
        let region = 128
        let minRx = floorDiv(ox - 14, region), maxRx = floorDiv(ox + 32 + 14, region)
        let minRz = floorDiv(oz - 14, region), maxRz = floorDiv(oz + 32 + 14, region)
        let sd = Int(truncatingIfNeeded: seed)
        for rx in minRx...maxRx {
            for rz in minRz...maxRz {
                // Keep the sanctuary clear for the guaranteed starter grove.
                if rx == 0 && rz == 0 { continue }
                let h = MathUtil.hash(rx, rz, 17, seed: sd &+ 811)
                let roll = Int(h % 100)
                let kind: StructureKind? = roll < 34 ? .camp : (roll < 68 ? .ruin : nil)
                guard let kind else { continue }
                let centerX = rx * region + 24 + Int((h >> 8) % 80)
                let centerZ = rz * region + 24 + Int((h >> 16) % 80)
                // Do not overlap the hand placed special sites or the spawn area.
                if sites.contains(where: { hypot(Double($0.x - centerX), Double($0.z - centerZ)) < Double($0.radius + 18) }) { continue }
                if hypot(Double(centerX), Double(centerZ)) < 80 { continue }
                if centerX + 12 < ox || centerX - 12 > ox + 31 || centerZ + 12 < oz || centerZ - 12 > oz + 31 { continue }
                let base = height(at: centerX, z: centerZ)
                let seed2 = Int(h >> 24)
                if kind == .camp { buildCamp(chunk: chunk, x: centerX, z: centerZ, y: base, seed: seed2) }
                else { buildRuin(chunk: chunk, x: centerX, z: centerZ, y: base, seed: seed2) }
            }
        }
    }

    private func buildCamp(chunk: Chunk, x: Int, z: Int, y: Int, seed: Int) {
        // Clear a small pad.
        for dx in -4...4 {
            for dz in -4...4 where dx * dx + dz * dz <= 17 {
                let top = height(at: x + dx, z: z + dz)
                for wy in (top + 1)...(top + 5) { setWorld(chunk, x + dx, wy, z + dz, B.air, force: true) }
                setWorld(chunk, x + dx, top, z + dz, B.mossturf, force: true)
            }
        }
        // Tent made of cloth and planks.
        for dx in -2...2 {
            for dz in -2...2 {
                for wy in 1...3 {
                    let wall = abs(dx) == 2 || abs(dz) == 2
                    let roof = wy == 3 - abs(dx) / 2
                    if wall && wy <= 2 || roof {
                        let block: BlockID = (wy == 3 && abs(dx) < 2) ? B.wovenAmber : B.wovenSand
                        if !(dx == 0 && dz == 2 && wy < 3) {
                            setWorld(chunk, x + dx, y + wy, z + dz, block, force: true)
                        }
                    }
                }
            }
        }
        setWorld(chunk, x, y + 1, z, B.bedroll, force: true)
        setWorld(chunk, x + 3, y + 1, z, B.rainBarrel, force: true)
        setWorld(chunk, x - 3, y + 1, z - 2, B.torch, force: true)
        setWorld(chunk, x + 3, y + 1, z - 2, B.storageCrate, force: true)
        _ = seed
    }

    private func buildRuin(chunk: Chunk, x: Int, z: Int, y: Int, seed: Int) {
        let material: BlockID = seed % 2 == 0 ? B.slateBrick : B.chalkBrick
        let wallHeight = 3 + abs(seed) % 3
        for dx in -5...5 {
            for dz in -5...5 {
                let edge = abs(dx) == 5 || abs(dz) == 5
                let corner = abs(dx) == 5 && abs(dz) == 5
                let gate = (dx == 0 || dx == 1) && dz == 5 || (dz == 0 || dz == 1) && dx == 5
                let groundY = height(at: x + dx, z: z + dz)
                for wy in (groundY + 1)...(groundY + 7) { setWorld(chunk, x + dx, wy, z + dz, B.air, force: true) }
                if edge && !gate {
                    let pillar = corner || (abs(dx) + abs(dz)) % 3 == 0
                    let wallH = pillar ? wallHeight : max(1, wallHeight - 2)
                    for wy in 1...wallH where (dx + dz + wy + seed) % 5 != 0 {
                        setWorld(chunk, x + dx, y + wy, z + dz, material, force: true)
                    }
                } else if corner == false && (abs(dx) <= 4 && abs(dz) <= 4) {
                    setWorld(chunk, x + dx, y, z + dz, B.cutSlate, force: true)
                }
            }
        }
        for wy in 1...2 { setWorld(chunk, x, y + wy, z, B.umbrellaLog, force: true) }
        setWorld(chunk, x + 1, y + 3, z, B.umbrellaLeaves, force: true)
        setWorld(chunk, x, y + 3, z + 1, B.umbrellaLeaves, force: true)
        setWorld(chunk, x, y + 1, z - 3, B.storageCrate, force: true)
        setWorld(chunk, x - 2, y + 1, z + 2, B.torch, force: true)
    }

    // MARK: Trees and small features

    public func treeSpec(at wx: Int, wz: Int) -> (height: Int, biome: Biome)? {
        // Guaranteed grove near spawn.
        let grove: [(Int, Int, Biome)] = [(-8, 6, .amberMeadows), (9, -6, .amberMeadows), (15, 11, .amberMeadows), (-16, -12, .amberMeadows), (-3, -15, .amberMeadows), (21, 2, .amberMeadows)]
        if let g = grove.first(where: { $0.0 == wx && $0.1 == wz }) {
            return (6 + abs(MathUtil.randInt(wx, 0, wz, seed: 12, 0...2)), g.2)
        }
        if hypot(Double(wx), Double(wz)) < 46 { return nil }
        let cell = 7
        let gx = floorDiv(wx, cell), gz = floorDiv(wz, cell)
        let h = MathUtil.hash(gx, gz, 29, seed: Int(truncatingIfNeeded: seed) &+ 1291)
        let tx = gx * cell + Int((h >> 5) % UInt64(cell))
        let tz = gz * cell + Int((h >> 13) % UInt64(cell))
        guard tx == wx, tz == wz else { return nil }
        let b = biome(at: wx, z: wz)
        let chance = Double((h >> 21) & 0xFFFF) / 65535.0
        let threshold: Double
        switch b {
        case .amberMeadows: threshold = 0.42
        case .mistfen: threshold = 0.55
        case .frostspine: threshold = 0.62
        case .glassDunes: threshold = 0.93
        case .cinderReach: threshold = 0.97
        case .fungalHollows: threshold = 0.8
        }
        guard chance < threshold else { return nil }
        let top = height(at: wx, z: wz)
        guard top > TerrainGenerator.seaLevel + 1 else { return nil }
        if sites.contains(where: { hypot(Double($0.x - wx), Double($0.z - wz)) < Double($0.radius + 5) }) { return nil }
        return (4 + Int((h >> 37) % 4), b)
    }

    private func applyFeatures(chunk: Chunk, tops: [Int], biomes: [Biome], ponds: [Bool]) {
        let ox = chunk.coord.x * 32, oz = chunk.coord.z * 32
        // Trees: look a few cells around the chunk because canopies cross borders.
        let cell = 7
        let gx0 = floorDiv(ox - 5, cell), gx1 = floorDiv(ox + 36, cell)
        let gz0 = floorDiv(oz - 5, cell), gz1 = floorDiv(oz + 36, cell)
        for gx in gx0...gx1 {
            for gz in gz0...gz1 {
                let h = MathUtil.hash(gx, gz, 29, seed: Int(truncatingIfNeeded: seed) &+ 1291)
                let tx = gx * cell + Int((h >> 5) % UInt64(cell))
                let tz = gz * cell + Int((h >> 13) % UInt64(cell))
                guard let spec = treeSpec(at: tx, wz: tz) else { continue }
                writeTree(chunk: chunk, x: tx, z: tz, spec: spec)
            }
        }
        for (tx, tz, _) in [(-8, 6, 0), (9, -6, 0), (15, 11, 0), (-16, -12, 0), (-3, -15, 0), (21, 2, 0)] {
            if let spec = treeSpec(at: tx, wz: tz) { writeTree(chunk: chunk, x: tx, z: tz, spec: spec) }
        }

        // Ground cover and crops, per column.
        for lx in 0..<32 {
            for lz in 0..<32 {
                let ci = lz * 32 + lx
                let wx = ox + lx, wz = oz + lz
                let top = tops[ci]
                let b = biomes[ci]
                if ponds[ci] { continue }
                let under = blockAt(wx: wx, wy: top, wz: wz, top: top, biome: b)
                let r = hash01(wx, 0, wz, 71)
                // Put plants in the chunk that owns the air cell above the surface.
                guard floorDiv(top + 1, 32) == chunk.coord.y else { continue }
                let ly = top + 1 - chunk.coord.y * 32
                if chunk.getLocal(lx, ly, lz) != B.air { continue }
                let above = chunk.getLocal(lx, min(31, ly + 1), lz)
                if above != B.air { continue }
                let basePlant: BlockID?
                switch b {
                case .amberMeadows:
                    basePlant = r < 0.10 ? B.tallGrass : (r < 0.112 ? B.saplingFor(.amberMeadows) : (r < 0.118 ? B.emberberryBush0 : (r < 0.123 ? B.sunroot0 : nil)))
                case .mistfen:
                    basePlant = (under == B.water || under == B.fenMud) ? (r < 0.11 ? B.reedstalk : (r < 0.13 ? B.glowcap : nil)) : (r < 0.05 ? B.tallGrass : nil)
                case .glassDunes:
                    basePlant = r < 0.025 ? B.tallGrass : nil
                case .frostspine:
                    basePlant = r < 0.025 ? B.tallGrass : nil
                case .cinderReach:
                    basePlant = nil
                case .fungalHollows:
                    basePlant = nil
                }
                if let p = basePlant, top > TerrainGenerator.seaLevel + 1 {
                    chunk.setLocal(lx, ly, lz, p)
                } else if top <= TerrainGenerator.seaLevel {
                    // Water plants live in the water cell.
                    if b == .mistfen && r < 0.12 && chunk.getLocal(lx, ly, lz) == B.water {
                        chunk.setLocal(lx, ly, lz, B.reedstalk)
                    }
                }
                // Hanging vines under fenwillow canopies are added by tree writer.
                // Giant glowing mushrooms in deep caves.
                if b == .fungalHollows && chunk.coord.y <= 1 {
                    for ly2 in 0..<32 {
                        let wy = chunk.coord.y * 32 + ly2
                        if chunk.getLocal(lx, ly2, lz) == B.air && chunk.getLocal(lx, max(0, ly2 - 1), lz) != B.air {
                            let h2 = hash01(wx, wy, wz, 313)
                            if h2 < 0.012 { writeGiantMushroom(chunk: chunk, x: wx, y: wy, z: wz, seed: Int(h2 * 100000)) }
                        }
                    }
                }
            }
        }
    }

    private func writeTree(chunk: Chunk, x: Int, z: Int, spec: (height: Int, biome: Biome)) {
        let top = height(at: x, z: z)
        let trunkKey: String
        switch spec.biome {
        case .amberMeadows: trunkKey = "umbrellawood_log"
        case .mistfen: trunkKey = "fenwillow_log"
        default: trunkKey = "frostpine_log"
        }
        let trunk = BlockCatalog.shared.id(trunkKey)
        let leaves = BlockCatalog.shared.id(trunkKey.replacingOccurrences(of: "_log", with: "_leaves"))
        let trunkY = top + 1
        // Fill only into this chunk.
        for i in 0..<spec.height {
            let wy = trunkY + i
            if floorDiv(wy, 32) == chunk.coord.y && floorDiv(x, 32) == chunk.coord.x && floorDiv(z, 32) == chunk.coord.z {
                let lx = floorMod(x, 32), ly = floorMod(wy, 32), lz = floorMod(z, 32)
                if chunk.getLocal(lx, ly, lz) == B.air || chunk.getLocal(lx, ly, lz) == B.tallGrass {
                    chunk.setLocal(lx, ly, lz, trunk)
                }
            }
        }
        let crownY = trunkY + spec.height
        switch spec.biome {
        case .amberMeadows:
            // Flat umbrella canopy.
            for dy in -1...1 {
                let radius = dy == 1 ? 2 : 3
                for dx in -radius...radius {
                    for dz in -radius...radius {
                        if dx * dx + dz * dz <= radius * radius + 1 && !(dx == 0 && dz == 0 && dy < 1) {
                            let wx = x + dx, wy = crownY + dy, wz = z + dz
                            if floorDiv(wx, 32) == chunk.coord.x && floorDiv(wy, 32) == chunk.coord.y && floorDiv(wz, 32) == chunk.coord.z {
                                let lx = floorMod(wx, 32), ly = floorMod(wy, 32), lz = floorMod(wz, 32)
                                if chunk.getLocal(lx, ly, lz) == B.air { chunk.setLocal(lx, ly, lz, leaves) }
                            }
                        }
                    }
                }
            }
            if floorDiv(crownY, 32) == chunk.coord.y && floorDiv(x, 32) == chunk.coord.x && floorDiv(z, 32) == chunk.coord.z {
                chunk.setLocal(floorMod(x, 32), floorMod(crownY, 32), floorMod(z, 32), leaves)
            }
        case .mistfen:
            // Drooping fenwillow canopy with hanging vines.
            for dy in -2...1 {
                let radius = dy >= 0 ? 3 : 2
                for dx in -radius...radius {
                    for dz in -radius...radius {
                        if dx * dx + dz * dz <= radius * radius + 1 {
                            let wx = x + dx, wy = crownY + dy, wz = z + dz
                            if floorDiv(wx, 32) == chunk.coord.x && floorDiv(wy, 32) == chunk.coord.y && floorDiv(wz, 32) == chunk.coord.z {
                                let lx = floorMod(wx, 32), ly = floorMod(wy, 32), lz = floorMod(wz, 32)
                                if chunk.getLocal(lx, ly, lz) == B.air { chunk.setLocal(lx, ly, lz, leaves) }
                            }
                            if dy == -2 && (abs(dx) == 2 || abs(dz) == 2) && (dx + dz) % 2 == 0 {
                                for drop in 0..<3 {
                                    let vy = crownY - 3 - drop, vx = wx, vz = wz
                                    if floorDiv(vx, 32) == chunk.coord.x && floorDiv(vy, 32) == chunk.coord.y && floorDiv(vz, 32) == chunk.coord.z {
                                        let lx = floorMod(vx, 32), ly = floorMod(vy, 32), lz = floorMod(vz, 32)
                                        if chunk.getLocal(lx, ly, lz) == B.air { chunk.setLocal(lx, ly, lz, B.hangingVines) }
                                    }
                                }
                            }
                        }
                    }
                }
            }
        default:
            // Layered conical frostpine.
            for dy in -1...3 {
                let radius = max(0, 3 - abs(dy - 1) / 1 - (dy == 3 ? 2 : 0))
                for dx in -radius...radius {
                    for dz in -radius...radius {
                        if dx * dx + dz * dz <= radius * radius + (dy == 1 ? 1 : 0) {
                            let wx = x + dx, wy = crownY - 1 + dy, wz = z + dz
                            if floorDiv(wx, 32) == chunk.coord.x && floorDiv(wy, 32) == chunk.coord.y && floorDiv(wz, 32) == chunk.coord.z {
                                let lx = floorMod(wx, 32), ly = floorMod(wy, 32), lz = floorMod(wz, 32)
                                if chunk.getLocal(lx, ly, lz) == B.air { chunk.setLocal(lx, ly, lz, leaves) }
                            }
                        }
                    }
                }
            }
        }
    }

    private func writeGiantMushroom(chunk: Chunk, x: Int, y: Int, z: Int, seed: Int) {
        let h = 5 + abs(seed) % 5
        for i in 0..<h {
            let wy = y + i
            if floorDiv(x, 32) == chunk.coord.x && floorDiv(wy, 32) == chunk.coord.y && floorDiv(z, 32) == chunk.coord.z {
                let lx = floorMod(x, 32), ly = floorMod(wy, 32), lz = floorMod(z, 32)
                if chunk.getLocal(lx, ly, lz) == B.air { chunk.setLocal(lx, ly, lz, B.glowcapStem) }
            }
        }
        let capY = y + h
        for dy in 0...2 {
            let r = dy == 0 ? 3 : (dy == 1 ? 2 : 1)
            for dx in -r...r {
                for dz in -r...r {
                    if dx * dx + dz * dz <= r * r + 1 {
                        let wx = x + dx, wy = capY + dy, wz = z + dz
                        if floorDiv(wx, 32) == chunk.coord.x && floorDiv(wy, 32) == chunk.coord.y && floorDiv(wz, 32) == chunk.coord.z {
                            let lx = floorMod(wx, 32), ly = floorMod(wy, 32), lz = floorMod(wz, 32)
                            if chunk.getLocal(lx, ly, lz) == B.air { chunk.setLocal(lx, ly, lz, B.glowcap) }
                        }
                    }
                }
            }
        }
    }
}

private func smoothstepD(_ t: Double) -> Double {
    let c = min(max(t, 0.0), 1.0)
    return c * c * (3 - 2 * c)
}
