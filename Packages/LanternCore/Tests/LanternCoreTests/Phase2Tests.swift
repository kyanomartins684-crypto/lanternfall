import XCTest
@testable import LanternCore
import simd

final class Phase2Tests: XCTestCase {
    func testFloodFillBlockLightDecays() {
        let world = World(seed: 12345)
        let y = world.spawnHeight + 1
        world.setBlock(2, y, 0, B.torch)
        let coord = ChunkCoordinate(x: 0, y: floorDiv(y, 32), z: 0)
        let light = LightEngine.computeLight(coord: coord, world: world)
        let ly = floorMod(y, 32)
        func blockLight(_ x: Int, _ z: Int) -> Int {
            let packed = light[(ly * 32 + floorMod(z, 32)) * 32 + floorMod(x, 32)]
            return Int(packed >> 4)
        }
        XCTAssertEqual(blockLight(2, 0), 14, "Torch cell holds its own light level")
        XCTAssertEqual(blockLight(3, 0), 13, "Light drops by one per block")
        XCTAssertGreaterThan(blockLight(5, 0), 0, "Light reaches five blocks away")
        XCTAssertLessThan(blockLight(5, 0), blockLight(3, 0), "Light is weaker farther from the torch")
        // Solid opaque blocks must hold no light.
        let groundY = max(1, world.spawnHeight - 1)
        let gcoord = ChunkCoordinate(x: 0, y: floorDiv(groundY, 32), z: 0)
        let glight = LightEngine.computeLight(coord: gcoord, world: world)
        let gly = floorMod(groundY, 32)
        let packed = glight[(gly * 32) * 32]
        XCTAssertEqual(packed, 0, "Deep underground solid rock is dark")
    }

    func testDayClockPhases() {
        XCTAssertEqual(DayClock.state(time: 0.1).phase, .day)
        XCTAssertEqual(DayClock.state(time: 0.1).daylight, 1.0)
        XCTAssertEqual(DayClock.state(time: 0.6).phase, .dusk)
        XCTAssertEqual(DayClock.state(time: 0.72).phase, .night)
        XCTAssertEqual(DayClock.state(time: 0.72).daylight, 0.0)
        XCTAssertEqual(DayClock.state(time: 0.98).phase, .dawn)
    }

    func testEngineCraftBreakTradeAndBoss() {
        let engine = GameEngine(seed: 12345, mode: .survival)
        engine.paused = true // stop simulation while checking deterministic actions
        XCTAssertEqual(engine.inventory.count(of: "copper_coin"), 8)
        XCTAssertEqual(engine.inventory.count(of: "block:torch"), 2)

        // Craft planks from a log at hand station.
        XCTAssertEqual(engine.inventory.add("block:umbrellawood_log", count: 1), 0)
        XCTAssertTrue(engine.craft(recipeID: "planks_umbrellawood"))
        XCTAssertGreaterThanOrEqual(engine.inventory.count(of: "block:umbrellawood_planks"), 4)

        // Break the top block near spawn with the starter pick selected.
        if let pickIndex = engine.inventory.slots.firstIndex(where: { $0.item == "pick_wood" }) {
            engine.selectQuick(pickIndex)
        }
        let topY = engine.world.highestSolidY(x: 3, z: 0) - 1
        let before = engine.world.block(3, topY, 0)
        XCTAssertNotEqual(before, B.air)
        XCTAssertTrue(engine.breakBlock(at: Position(3, topY, 0)))
        XCTAssertEqual(engine.world.block(3, topY, 0), B.air)

        // Trade with the Tinkerfolk trader.
        engine.visitedVillage = true
        let offers = engine.offers(for: .trader)
        XCTAssertFalse(offers.isEmpty)
        if let offer = offers.first {
            let coinsBefore = engine.inventory.count(of: "copper_coin")
            XCTAssertTrue(engine.trade(offer))
            XCTAssertLessThan(engine.inventory.count(of: "copper_coin"), coinsBefore)
        }

        // Bosses spawn at their arena and record an active ID.
        engine.startBoss(siteIndex: 2)
        XCTAssertEqual(engine.entities.last?.kind, .fenMother)
        XCTAssertNotNil(engine.activeBossID)
        XCTAssertNotEqual(engine.bossStates[2], true)
        engine.activeBossID = nil
    }

    func testFarmingAdvancesGrowthStage() {
        let engine = GameEngine(seed: 12345, mode: .survival)
        engine.paused = true
        let base = Position(5, engine.world.spawnHeight + 6, 5)
        engine.world.setBlock(base.x, base.y, base.z, B.farmPlot)
        let cropPos = Position(base.x, base.y + 1, base.z)
        engine.world.setBlock(cropPos.x, cropPos.y, cropPos.z, B.moonwheat0)
        engine.farming[cropPos] = 21.99
        let nextKey = BlockCatalog.shared[B.moonwheat0].growTo ?? ""
        let nextID = BlockCatalog.shared.id(nextKey)
        XCTAssertNotEqual(nextID, B.air, "Moonwheat has a next growth stage")
        // Drive the farming timer directly by calling update while paused is bypassed for farming? update returns when paused,
        // so temporarily unpause for a tiny step with no movement.
        engine.paused = false
        engine.player.flying = true
        engine.update(PlayerInput(), dt: 0.05)
        engine.paused = true
        XCTAssertEqual(engine.world.block(at: cropPos), nextID)
    }

    func testSaveLoadRoundTrip() {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("lantern-save-test-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        let store = SaveStore(directory: dir)
        let engine = GameEngine(seed: 777, name: "Round Trip", mode: .creative, difficulty: .hard)
        engine.paused = true
        let y = engine.world.spawnHeight + 1
        engine.world.setBlock(1, y, 1, B.torch)
        XCTAssertEqual(engine.inventory.add("iron_ingot", count: 2), 0)
        engine.time = 0.42
        let id = UUID()
        XCTAssertNotNil(store.save(engine: engine, id: id))
        let list = store.list()
        XCTAssertEqual(list.count, 1)
        XCTAssertEqual(list.first?.name, "Round Trip")
        XCTAssertEqual(list.first?.mode, .creative)
        guard let loaded = store.load(id: id) else {
            XCTFail("Saved world could not load")
            return
        }
        XCTAssertEqual(loaded.world.seed, 777)
        XCTAssertEqual(loaded.world.block(1, y, 1), B.torch)
        XCTAssertEqual(loaded.inventory.count(of: "iron_ingot"), 2)
        XCTAssertEqual(loaded.time, 0.42, accuracy: 0.0001)
        XCTAssertEqual(loaded.difficulty, .hard)
        store.delete(id: id)
        XCTAssertTrue(store.list().isEmpty)
    }
}
