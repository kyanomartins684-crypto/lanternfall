import Foundation

public struct SavedWorldInfo: Identifiable, Codable, Sendable {
    public let id: UUID
    public let name: String
    public let seed: Int64
    public let mode: GameMode
    public let difficulty: GameDifficulty
    public let modifiedAt: Date
    public let playSeconds: Double
    public let beaconCount: Int
    public let exploredCount: Int
}

private struct SavedChunk: Codable {
    let x: Int
    let y: Int
    let z: Int
    let data: Data
}

private struct WorldSnapshot: Codable {
    let version: Int
    let id: UUID
    let name: String
    let seed: Int64
    let mode: GameMode
    let difficulty: GameDifficulty
    let player: PlayerState
    let inventory: Inventory
    let unlockedRecipes: Set<String>
    let time: Double
    let weather: Weather
    let weatherTimer: Float
    let bossStates: [Int: Bool]
    let farming: [Position: Double]
    let exploredChunks: Set<String>
    let achievements: Set<String>
    let exploredMap: [String: Biome]
    let harvestedWood: Int
    let craftedTools: Int
    let visitedVillage: Bool
    let completedTrades: Int
    let elapsed: Float
    let modifiedChunks: [SavedChunk]
}

/// Saves versioned worlds as compressed chunk data plus player, inventory and world state.
public final class SaveStore: @unchecked Sendable {
    public static let shared = SaveStore()
    public let directory: URL
    private let lock = NSLock()

    public init(directory: URL? = nil) {
        if let directory = directory {
            self.directory = directory
        } else {
            let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
                ?? FileManager.default.temporaryDirectory
            self.directory = base.appendingPathComponent("Lanternfall/Worlds", isDirectory: true)
        }
        try? FileManager.default.createDirectory(at: self.directory, withIntermediateDirectories: true)
    }

    private func url(for id: UUID) -> URL {
        directory.appendingPathComponent("\(id.uuidString).lfw")
    }

    public func list() -> [SavedWorldInfo] {
        lock.lock(); defer { lock.unlock() }
        let files = (try? FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: [.contentModificationDateKey])) ?? []
        var result: [SavedWorldInfo] = []
        for file in files where file.pathExtension == "lfw" {
            guard let data = try? Data(contentsOf: file), let snapshot = try? JSONDecoder().decode(WorldSnapshot.self, from: data) else { continue }
            let attrs = try? file.resourceValues(forKeys: [.contentModificationDateKey])
            result.append(SavedWorldInfo(id: snapshot.id, name: snapshot.name, seed: snapshot.seed, mode: snapshot.mode,
                                         difficulty: snapshot.difficulty, modifiedAt: attrs?.contentModificationDate ?? Date(),
                                         playSeconds: Double(snapshot.elapsed), beaconCount: (2...6).filter { snapshot.bossStates[$0] == true }.count,
                                         exploredCount: snapshot.exploredChunks.count))
        }
        return result.sorted { $0.modifiedAt > $1.modifiedAt }
    }

    @discardableResult
    public func save(engine: GameEngine, id: UUID = UUID()) -> UUID? {
        let chunks = engine.world.modifiedChunkSnapshots()
        var saved: [SavedChunk] = []
        for (coord, blocks) in chunks {
            var raw = Data(capacity: blocks.count * 2)
            for b in blocks {
                raw.append(UInt8(truncatingIfNeeded: b))
                raw.append(UInt8(truncatingIfNeeded: b >> 8))
            }
            let compressed: Data
            if let c = try? (raw as NSData).compressed(using: .zlib) as Data { compressed = c } else { compressed = raw }
            saved.append(SavedChunk(x: coord.x, y: coord.y, z: coord.z, data: compressed))
        }
        let snapshot = WorldSnapshot(
            version: 1, id: id, name: engine.name, seed: engine.world.seed, mode: engine.mode, difficulty: engine.difficulty,
            player: engine.player, inventory: engine.inventory, unlockedRecipes: engine.unlockedRecipes,
            time: engine.time, weather: engine.weather, weatherTimer: engine.weatherTimer, bossStates: engine.bossStates,
            farming: engine.farming, exploredChunks: engine.exploredChunks, achievements: engine.achievements,
            exploredMap: engine.exploredMap, harvestedWood: engine.harvestedWood, craftedTools: engine.craftedTools,
            visitedVillage: engine.visitedVillage, completedTrades: engine.completedTrades, elapsed: engine.elapsed,
            modifiedChunks: saved)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        guard let data = try? encoder.encode(snapshot) else { return nil }
        lock.lock(); defer { lock.unlock() }
        do {
            try data.write(to: url(for: id), options: .atomic)
            return id
        } catch { return nil }
    }

    public func load(id: UUID) -> GameEngine? {
        lock.lock()
        let fileData = try? Data(contentsOf: url(for: id))
        lock.unlock()
        guard let data = fileData, let snapshot = try? JSONDecoder().decode(WorldSnapshot.self, from: data) else { return nil }
        let engine = GameEngine(seed: snapshot.seed, name: snapshot.name, mode: snapshot.mode, difficulty: snapshot.difficulty)
        for chunk in snapshot.modifiedChunks {
            guard let raw = try? (chunk.data as NSData).decompressed(using: .zlib) as Data, raw.count == 32 * 32 * 32 * 2 else { continue }
            var blocks = [BlockID](repeating: 0, count: 32 * 32 * 32)
            raw.withUnsafeBytes { bytes in
                let p = bytes.bindMemory(to: UInt8.self)
                for i in 0..<blocks.count {
                    blocks[i] = BlockID(p[i * 2]) | (BlockID(p[i * 2 + 1]) << 8)
                }
            }
            engine.world.restoreChunk(coord: ChunkCoordinate(x: chunk.x, y: chunk.y, z: chunk.z), blocks: blocks)
        }
        engine.restoredState(player: snapshot.player, inventory: snapshot.inventory, unlocked: snapshot.unlockedRecipes,
                             time: snapshot.time, weather: snapshot.weather, weatherTimer: snapshot.weatherTimer,
                             bossStates: snapshot.bossStates, farming: snapshot.farming, explored: snapshot.exploredChunks,
                             achievements: snapshot.achievements, exploredMap: snapshot.exploredMap,
                             harvestedWood: snapshot.harvestedWood, craftedTools: snapshot.craftedTools,
                             visitedVillage: snapshot.visitedVillage, completedTrades: snapshot.completedTrades)
        engine.elapsed = snapshot.elapsed
        return engine
    }

    public func delete(id: UUID) {
        lock.lock(); defer { lock.unlock() }
        try? FileManager.default.removeItem(at: url(for: id))
    }
}
