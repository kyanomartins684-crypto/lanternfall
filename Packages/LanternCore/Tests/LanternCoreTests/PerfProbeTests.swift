import XCTest
@testable import LanternCore
import simd

final class PerfProbeTests: XCTestCase {
    private func cpuMs() -> Double {
        var ts = timespec()
        clock_gettime(CLOCK_PROCESS_CPUTIME_ID, &ts)
        return Double(ts.tv_sec) * 1000 + Double(ts.tv_nsec) / 1_000_000
    }

    @discardableResult
    private func timed<T>(_ label: String, _ body: () -> T) -> T {
        let start = cpuMs()
        let value = body()
        let ms = cpuMs() - start
        print(String(format: "PERF %@: %.1f ms CPU", label, ms))
        return value
    }

    func testProbeChunkAndFrameCost() {
        let gen = TerrainGenerator(seed: 12345)
        _ = timed("generateChunk surface (0,2,0)") { gen.generateChunk(ChunkCoordinate(x: 0, y: 2, z: 0)) }
        _ = timed("generateChunk surface (1,2,0)") { gen.generateChunk(ChunkCoordinate(x: 1, y: 2, z: 0)) }

        let world = World(seed: 12345)
        timed("buildMesh first (0,2,0) [neighbours + light + mesh]") { world.buildMesh(ChunkCoordinate(x: 0, y: 2, z: 0)) }
        timed("buildMesh (1,2,0)") { world.buildMesh(ChunkCoordinate(x: 1, y: 2, z: 0)) }
        timed("buildMesh rebuild (0,2,0) with light cached") { world.buildMesh(ChunkCoordinate(x: 0, y: 2, z: 0)) }
        print("PERF loaded chunks: \(world.loadedChunkCount())")

        let coord = ChunkCoordinate(x: 0, y: 2, z: 0)
        _ = timed("LightEngine.computeLight (0,2,0)") { LightEngine.computeLight(coord: coord, world: world) }

        let engine = timed("GameEngine init") { GameEngine(seed: 12345, mode: .survival) }
        for _ in 0..<3 {
            engine.paused = false
            timed("engine.update x1 (idle on ground)") { engine.update(PlayerInput(), dt: 1.0 / 60.0) }
        }
        engine.paused = false
        var input = PlayerInput()
        input.move = SIMD2<Float>(0, 1)
        let start = cpuMs()
        for _ in 0..<120 { engine.update(input, dt: 1.0 / 60.0) }
        let ms = (cpuMs() - start) / 120
        print(String(format: "PERF engine.update avg walking: %.2f ms/frame", ms))
    }
}
