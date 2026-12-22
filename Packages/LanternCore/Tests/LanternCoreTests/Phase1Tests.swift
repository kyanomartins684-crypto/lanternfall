import XCTest
@testable import LanternCore
import simd

final class Phase1Tests: XCTestCase {
    func testCatalogsLoad() {
        XCTAssertEqual(BlockCatalog.shared.byKey["loam"]?.hardness ?? 0, 0.65, accuracy: 0.0001)
        XCTAssertEqual(BlockCatalog.shared.byKey["lumen_crystal"]?.light, 11)
        XCTAssertNotNil(ItemCatalog.shared["block:loam"])
        XCTAssertNotNil(ItemCatalog.shared["pick_iron"])
        XCTAssertGreaterThan(RecipeCatalog.shared.recipes.count, 100)
    }

    func testTextureAtlasIsCompleteAndDeterministic() {
        let atlas = TextureAtlas.shared
        XCTAssertLessThanOrEqual(atlas.tileNames.count, 512)
        XCTAssertEqual(atlas.width, 640)
        XCTAssertEqual(atlas.width % TextureAtlas.tileCell, 0)
        XCTAssertEqual(atlas.height % TextureAtlas.tileCell, 0)
        // Every block face texture resolves to a real tile.
        for block in BlockCatalog.shared.blocks where block.key != "air" {
            for face in BlockFace.allCases {
                let idx = atlas.tileIndex(block: block, face: face, variant: 0)
                XCTAssertTrue(atlas.tileNames.indices.contains(idx), "Missing tile for \(block.key)")
            }
        }
        XCTAssertNotNil(atlas.pngData(scale: 1))
        XCTAssertTrue(atlas.tileNames.contains("water_15"))
        XCTAssertEqual(atlas.index("lava_0") + 15, atlas.index("lava_15"))
    }

    func testWorldGenerationIsOrderIndependent() {
        let a = TerrainGenerator(seed: 99)
        let b = TerrainGenerator(seed: 99)
        let ca = ChunkCoordinate(x: 2, y: 2, z: -1)
        let cb = ChunkCoordinate(x: -3, y: 2, z: 4)
        _ = b.generateChunk(cb)
        let first = a.generateChunk(ca)
        let second = b.generateChunk(ca)
        XCTAssertEqual(first.blocks, second.blocks)
        XCTAssertNotEqual(TerrainGenerator(seed: 100).generateChunk(ca).blocks, first.blocks)
    }

    func testSpawnIsSafeAndHasWoodWaterCoalNearby() {
        let gen = TerrainGenerator(seed: 12345)
        XCTAssertEqual(gen.spawnBiome, .amberMeadows)
        XCTAssertGreaterThan(gen.spawnHeight, TerrainGenerator.seaLevel)
        let world = World(seed: 12345)
        // Tree logs within 80 blocks.
        var logs = 0, water = 0, coal = 0
        for x in -40...40 {
            for z in -40...40 {
                let top = gen.height(at: x, z: z)
                for y in max(1, top - 8)...min(191, top + 8) {
                    let b = world.block(x, y, z)
                    if b == B.umbrellaLog || b == B.fenwillowLog || b == B.frostpineLog { logs += 1 }
                    if b == B.water { water += 1 }
                    if b == B.coalOre { coal += 1 }
                }
            }
        }
        XCTAssertGreaterThan(logs, 10)
        XCTAssertGreaterThan(water, 20)
        XCTAssertGreaterThan(coal, 3)
    }

    func testChunkMeshHasGeometry() {
        let world = World(seed: 12345)
        let mesh = world.buildMesh(ChunkCoordinate(x: 0, y: 2, z: 0))
        XCTAssertFalse(mesh.isEmpty)
        XCTAssertGreaterThan(mesh.triangleCount, 100)
        XCTAssertGreaterThan(mesh.opaque.vertices.count, 100)
        // All vertices are inside or on the 32-block chunk bounds.
        for v in mesh.opaque.vertices.prefix(2000) {
            XCTAssertGreaterThanOrEqual(v.x, 0)
            XCTAssertLessThanOrEqual(v.x, 32)
            XCTAssertGreaterThanOrEqual(v.y, 0)
            XCTAssertLessThanOrEqual(v.y, 32)
            XCTAssertGreaterThanOrEqual(v.z, 0)
            XCTAssertLessThanOrEqual(v.z, 32)
        }
    }

    func testMeshTriangleWindingMatchesFaceNormals() {
        // The Metal renderer treats clockwise triangles as front-facing (standard right-handed
        // view with Metal's top-left viewport flip). Geometry triangles must therefore wind
        // counter-clockwise around their outward face normal.
        let world = World(seed: 12345)
        let mesh = world.buildMesh(ChunkCoordinate(x: 0, y: 2, z: 0))
        let v = mesh.opaque.vertices
        let idx = mesh.opaque.indices
        var checked = 0
        for t in stride(from: 0, to: idx.count, by: 3) {
            let a = v[Int(idx[t])], b = v[Int(idx[t + 1])], c = v[Int(idx[t + 2])]
            guard let face = BlockFace(rawValue: a.face) else { XCTFail("Bad face index"); return }
            let pa = SIMD3<Float>(a.x, a.y, a.z)
            let pb = SIMD3<Float>(b.x, b.y, b.z)
            let pc = SIMD3<Float>(c.x, c.y, c.z)
            let cross = simd_cross(pb - pa, pc - pa)
            XCTAssertGreaterThan(simd_dot(cross, face.normal), 0, "Triangle winds inward on \(face)")
            checked += 1
            if checked >= 500 { break }
        }
        XCTAssertGreaterThan(checked, 50, "Chunk should have opaque triangles")
    }

    func testRaycastAndCollision() {
        let world = World(seed: 12345)
        let top = world.highestSolidY(x: 5, z: 5)
        let hit = world.raycast(origin: SIMD3(5.5, Float(top) + 3, 5.5), direction: SIMD3(0, -1, 0), maxDistance: 10)
        XCTAssertNotNil(hit)
        XCTAssertEqual(hit?.normal, SIMD3(0, 1, 0))
        XCTAssertTrue(world.collides(AABB(center: SIMD3(5.5, Float(top) - 0.4, 5.5), size: SIMD3(0.6, 1.8, 0.6))))
        XCTAssertFalse(world.collides(AABB(center: SIMD3(5.5, Float(top) + 2.0, 5.5), size: SIMD3(0.6, 1.8, 0.6))))
    }
}
