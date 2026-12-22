import Foundation
import simd

public final class Chunk {
    public let coord: ChunkCoordinate
    public var blocks: [BlockID]
    public var isModified = false
    public var light: [UInt8]? = nil

    public init(coord: ChunkCoordinate, fill: BlockID = B.air) {
        self.coord = coord
        self.blocks = Array(repeating: fill, count: 32 * 32 * 32)
    }

    @inline(__always)
    public func getLocal(_ x: Int, _ y: Int, _ z: Int) -> BlockID {
        blocks[(y * 32 + z) * 32 + x]
    }

    @inline(__always)
    public func setLocal(_ x: Int, _ y: Int, _ z: Int, _ id: BlockID) {
        blocks[(y * 32 + z) * 32 + x] = id
    }

    public var origin: SIMD3<Int> { SIMD3(coord.x * 32, coord.y * 32, coord.z * 32) }
}

public struct RaycastHit: Equatable, Sendable {
    public let block: Position
    public let normal: SIMD3<Int>
    public let blockID: BlockID
    public let distance: Float
}

public final class World: @unchecked Sendable {
    public let generator: TerrainGenerator
    public let lock = NSRecursiveLock()
    public private(set) var chunks: [ChunkCoordinate: Chunk] = [:]
    public private(set) var modifiedChunks: Set<ChunkCoordinate> = []
    public private(set) var dirtyMeshChunks: Set<ChunkCoordinate> = []
    public var openedCrates: Set<Position> = []
    public var usedLootSites: Set<String> = []
    public var blockTicks: [String: BlockID] = [:]

    public init(seed: Int64) {
        generator = TerrainGenerator(seed: seed)
    }

    public var seed: Int64 { generator.seed }
    public var spawnPoint: SIMD3<Float> { generator.spawnPoint }
    public var spawnHeight: Int { generator.spawnHeight }
    public var sites: [SpecialSite] { generator.sites }
    public func arenaSite(index: Int) -> SpecialSite? { generator.arenaSite(index: index) }

    // MARK: Chunk access

    public func ensureChunk(_ coord: ChunkCoordinate) {
        lock.lock(); defer { lock.unlock() }
        ensureChunkLocked(coord)
    }

    private func ensureChunkLocked(_ coord: ChunkCoordinate) {
        guard coord.y >= 0, coord.y < TerrainGenerator.verticalChunks else { return }
        if chunks[coord] == nil {
            chunks[coord] = generator.generateChunk(coord)
        }
    }

    public func ensureChunk(at position: Position) {
        ensureChunk(position.chunkCoordinate())
    }

    public func chunk(_ coord: ChunkCoordinate) -> Chunk? {
        lock.lock(); defer { lock.unlock() }
        ensureChunkLocked(coord)
        return chunks[coord]
    }

    public func loadedChunkCoordinates() -> [ChunkCoordinate] {
        lock.lock(); defer { lock.unlock() }
        return Array(chunks.keys)
    }

    public func loadedChunkCount() -> Int {
        lock.lock(); defer { lock.unlock() }
        return chunks.count
    }

    public func block(_ x: Int, _ y: Int, _ z: Int) -> BlockID {
        if y < 0 { return B.deeprock }
        if y >= TerrainGenerator.worldHeight { return B.air }
        lock.lock(); defer { lock.unlock() }
        return blockLocked(x, y, z)
    }

    private func blockLocked(_ x: Int, _ y: Int, _ z: Int) -> BlockID {
        if y < 0 { return B.deeprock }
        if y >= TerrainGenerator.worldHeight { return B.air }
        let c = ChunkCoordinate(x: floorDiv(x, 32), y: floorDiv(y, 32), z: floorDiv(z, 32))
        ensureChunkLocked(c)
        return chunks[c]!.getLocal(floorMod(x, 32), floorMod(y, 32), floorMod(z, 32))
    }

    public func block(at p: Position) -> BlockID { block(p.x, p.y, p.z) }

    public func definition(at p: Position) -> BlockDefinition {
        BlockCatalog.shared[block(at: p)]
    }

    public func isSolid(_ x: Int, _ y: Int, _ z: Int) -> Bool {
        let id = block(x, y, z)
        let d = BlockCatalog.shared[id]
        return d.solid && !d.liquid
    }

    public func isOpaqueFullCube(_ id: BlockID) -> Bool {
        let d = BlockCatalog.shared[id]
        return d.shape == .cube && d.solid && !d.transparent && d.layer == .opaque
    }

    public func isOpaqueFullCube(_ x: Int, _ y: Int, _ z: Int) -> Bool {
        isOpaqueFullCube(block(x, y, z))
    }

    /// Temporary lighting interface. The full flood-fill engine replaces this in the lighting phase.
    public func light(_ x: Int, _ y: Int, _ z: Int) -> (block: UInt8, sky: UInt8) {
        let coord = ChunkCoordinate(x: floorDiv(x, 32), y: floorDiv(y, 32), z: floorDiv(z, 32))
        if let chunk = chunks[coord], let light = chunk.light {
            let lx = floorMod(x, 32), ly = floorMod(y, 32), lz = floorMod(z, 32)
            let packed = light[(ly * 32 + lz) * 32 + lx]
            return (packed >> 4, packed & 0x0F)
        }
        let id = block(x, y, z)
        let def = BlockCatalog.shared[id]
        if def.solid && !def.transparent && def.layer == .opaque { return (def.light, 0) }
        return (def.light, 15)
    }

    @discardableResult
    public func setBlock(_ x: Int, _ y: Int, _ z: Int, _ id: BlockID, markModified: Bool = true, markDirty: Bool = true) -> Bool {
        guard y >= 0, y < TerrainGenerator.worldHeight else { return false }
        lock.lock(); defer { lock.unlock() }
        let coord = ChunkCoordinate(x: floorDiv(x, 32), y: floorDiv(y, 32), z: floorDiv(z, 32))
        ensureChunkLocked(coord)
        let chunk = chunks[coord]!
        let lx = floorMod(x, 32), ly = floorMod(y, 32), lz = floorMod(z, 32)
        guard chunk.getLocal(lx, ly, lz) != id else { return false }
        chunk.setLocal(lx, ly, lz, id)
        chunk.isModified = true
        if markModified { modifiedChunks.insert(coord) }
        if markDirty {
            // Invalidate cached light around the edit so the next mesh rebuild relights it.
            for dx in -1...1 { for dy in -1...1 { for dz in -1...1 {
                let n = ChunkCoordinate(x: coord.x + dx, y: coord.y + dy, z: coord.z + dz)
                chunks[n]?.light = nil
            } } }
            dirtyMeshChunks.insert(coord)
            if lx == 0 { dirtyMeshChunks.insert(ChunkCoordinate(x: coord.x - 1, y: coord.y, z: coord.z)) }
            if lx == 31 { dirtyMeshChunks.insert(ChunkCoordinate(x: coord.x + 1, y: coord.y, z: coord.z)) }
            if ly == 0 { dirtyMeshChunks.insert(ChunkCoordinate(x: coord.x, y: coord.y - 1, z: coord.z)) }
            if ly == 31 { dirtyMeshChunks.insert(ChunkCoordinate(x: coord.x, y: coord.y + 1, z: coord.z)) }
            if lz == 0 { dirtyMeshChunks.insert(ChunkCoordinate(x: coord.x, y: coord.y, z: coord.z - 1)) }
            if lz == 31 { dirtyMeshChunks.insert(ChunkCoordinate(x: coord.x, y: coord.y, z: coord.z + 1)) }
        }
        return true
    }

    public func takeDirtyMeshChunks() -> [ChunkCoordinate] {
        lock.lock(); defer { lock.unlock() }
        let result = Array(dirtyMeshChunks)
        dirtyMeshChunks.removeAll()
        return result
    }

    public func markAllMeshesDirty() {
        lock.lock(); defer { lock.unlock() }
        dirtyMeshChunks = Set(chunks.keys)
    }

    public func markChunkDirtyForLighting(_ coord: ChunkCoordinate) {
        lock.lock(); defer { lock.unlock() }
        for dx in -1...1 { for dz in -1...1 where abs(dx) + abs(dz) <= 1 {
            dirtyMeshChunks.insert(ChunkCoordinate(x: coord.x + dx, y: coord.y, z: coord.z + dz))
        } }
        dirtyMeshChunks.insert(coord)
    }

    // MARK: Meshing

    public func buildMesh(_ coord: ChunkCoordinate) -> ChunkMeshData {
        lock.lock(); defer { lock.unlock() }
        guard coord.y >= 0, coord.y < TerrainGenerator.verticalChunks else { return ChunkMeshData() }
        // Meshing needs all 26 neighbours for face culling and AO.
        for dx in -1...1 {
            for dy in -1...1 {
                for dz in -1...1 {
                    let n = ChunkCoordinate(x: coord.x + dx, y: coord.y + dy, z: coord.z + dz)
                    if n.y >= 0 && n.y < TerrainGenerator.verticalChunks { ensureChunkLocked(n) }
                }
            }
        }
        let center = chunks[coord]!
        if center.light == nil {
            center.light = LightEngine.computeLight(coord: coord, world: self)
        }
        return ChunkMesher.build(coord: coord, chunk: center, world: self)
    }

    /// Restores a saved chunk and marks it as player-modified.
    public func restoreChunk(coord: ChunkCoordinate, blocks: [BlockID]) {
        guard coord.y >= 0, coord.y < TerrainGenerator.verticalChunks, blocks.count == 32 * 32 * 32 else { return }
        lock.lock(); defer { lock.unlock() }
        let c = Chunk(coord: coord)
        c.blocks = blocks
        c.isModified = true
        c.light = nil
        chunks[coord] = c
        modifiedChunks.insert(coord)
    }

    /// World-space lookup used by the mesher. Callers hold the world lock.
    public func meshBlock(_ x: Int, _ y: Int, _ z: Int) -> BlockID {
        blockLocked(x, y, z)
    }

    public func meshDefinition(_ x: Int, _ y: Int, _ z: Int) -> BlockDefinition {
        BlockCatalog.shared[blockLocked(x, y, z)]
    }

    // MARK: Ray casting and collision

    public func raycast(origin: SIMD3<Float>, direction: SIMD3<Float>, maxDistance: Float, hitLiquids: Bool = false) -> RaycastHit? {
        let d = simd_normalize(direction)
        var cell = Position(Int(floor(origin.x)), Int(floor(origin.y)), Int(floor(origin.z)))
        let step = SIMD3<Int>(d.x >= 0 ? 1 : -1, d.y >= 0 ? 1 : -1, d.z >= 0 ? 1 : -1)
        func delta(_ v: Float) -> Float { abs(v) < 1e-6 ? Float.greatestFiniteMagnitude : abs(1 / v) }
        let tDelta = SIMD3<Float>(delta(d.x), delta(d.y), delta(d.z))
        func firstT(_ o: Float, _ c: Int, _ s: Int, _ dv: Float) -> Float {
            if abs(dv) < 1e-6 { return Float.greatestFiniteMagnitude }
            let boundary = Float(c + (s > 0 ? 1 : 0))
            return (boundary - o) / dv
        }
        var tMax = SIMD3<Float>(firstT(origin.x, cell.x, step.x, d.x), firstT(origin.y, cell.y, step.y, d.y), firstT(origin.z, cell.z, step.z, d.z))
        var normal = SIMD3<Int>(0, 0, 0)
        var t: Float = 0
        for _ in 0..<512 {
            let id = block(cell.x, cell.y, cell.z)
            let def = BlockCatalog.shared[id]
            let hittable = hitLiquids ? (def.liquid || def.solid) : (id != B.air && !def.liquid)
            if hittable {
                if hitLiquids {
                    if def.solid || def.liquid { return RaycastHit(block: cell, normal: normal, blockID: id, distance: t) }
                } else {
                    // Cross-shaped plants, torches and other non-cube blocks can still be targeted and broken.
                    return RaycastHit(block: cell, normal: normal, blockID: id, distance: t)
                }
            }
            if tMax.x < tMax.y && tMax.x < tMax.z {
                t = tMax.x; tMax.x += tDelta.x; cell.x += step.x; normal = SIMD3(-step.x, 0, 0)
            } else if tMax.y < tMax.z {
                t = tMax.y; tMax.y += tDelta.y; cell.y += step.y; normal = SIMD3(0, -step.y, 0)
            } else {
                t = tMax.z; tMax.z += tDelta.z; cell.z += step.z; normal = SIMD3(0, 0, -step.z)
            }
            if t > maxDistance { return nil }
        }
        return nil
    }

    public func collides(_ box: AABB) -> Bool {
        let minX = Int(floor(box.min.x + 0.0001)), maxX = Int(floor(box.max.x - 0.0001))
        let minY = Int(floor(box.min.y + 0.0001)), maxY = Int(floor(box.max.y - 0.0001))
        let minZ = Int(floor(box.min.z + 0.0001)), maxZ = Int(floor(box.max.z - 0.0001))
        if minX > maxX || minY > maxY || minZ > maxZ { return false }
        for y in minY...maxY {
            for z in minZ...maxZ {
                for x in minX...maxX where isSolid(x, y, z) { return true }
            }
        }
        return false
    }

    public func highestSolidY(x: Int, z: Int) -> Int {
        var y = TerrainGenerator.worldHeight - 1
        while y > 0 {
            let def = BlockCatalog.shared[block(x, y, z)]
            if def.solid || def.liquid { return y + 1 }
            y -= 1
        }
        return 1
    }

    /// Returns a copy of every player-modified chunk for saving.
    public func modifiedChunkSnapshots() -> [(ChunkCoordinate, [BlockID])] {
        lock.lock(); defer { lock.unlock() }
        var result: [(ChunkCoordinate, [BlockID])] = []
        for coord in modifiedChunks {
            if let c = chunks[coord] { result.append((coord, c.blocks)) }
        }
        return result
    }

    public func unloadAll() {
        lock.lock(); defer { lock.unlock() }
        chunks.removeAll()
        dirtyMeshChunks.removeAll()
    }
}
