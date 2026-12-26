import XCTest
@testable import LanternCore

/// Checks that the Swift version reads the same shared data set as the Godot version.
final class SharedDataTests: XCTestCase {
    func testCountsMatchTheSharedDataSet() {
        let d = SharedData.shared
        XCTAssertEqual(d.blocks.count, 198, "blocks")
        XCTAssertEqual(d.items.count, 167, "items")
        XCTAssertEqual(d.recipes.count, 260, "recipes")
        XCTAssertEqual(d.mobs.count, 21, "mobs")
        XCTAssertEqual(d.biomes.count, 8, "biomes")
        XCTAssertEqual(d.realms.count, 2, "realms")
    }

    func testKeysAreUniqueAndOfficialNamesExist() {
        let d = SharedData.shared
        XCTAssertEqual(Set(d.blockByKey.keys).count, d.blocks.count)
        XCTAssertEqual(Set(d.itemByKey.keys).count, d.items.count)
        for b in d.blocks {
            let key = b["key"] as? String ?? ""
            let name = b["name"] as? String ?? ""
            XCTAssertFalse(key.isEmpty)
            XCTAssertFalse(name.isEmpty)
            XCTAssertNotNil((b["colors"] as? [String: Any])?["main"], "5 colours for \(key)")
            XCTAssertNotNil((b["colors"] as? [String: Any])?["highlight"], "highlight for \(key)")
        }
        XCTAssertEqual(d.name(of: "mossturf"), "Mossturf")
        XCTAssertEqual(d.name(of: "lumen_shard"), "Lumen Shard")
        XCTAssertEqual(d.stack(of: "torch"), 64)
        XCTAssertEqual(d.stack(of: "azurite_pickaxe"), 1)
    }

    func testEveryRecipeReferencesRealEntries() {
        let d = SharedData.shared
        for r in d.recipes {
            let out = r["output"] as? String ?? ""
            XCTAssertTrue(d.isKnown(out), "recipe output \(out)")
            let inputs = d.recipeInputs(r)
            XCTAssertFalse(inputs.isEmpty, "recipe \(out) has inputs")
            for inp in inputs {
                XCTAssertTrue(d.isKnown(inp.key), "recipe input \(inp.key) for \(out)")
            }
        }
        XCTAssertNotNil(d.recipesUsing(output: "copper_ingot", input: "raw_copper"), "smelt recipe present")
        XCTAssertNotNil(d.recipesUsing(output: "umbrellawood_planks", input: "umbrellawood_log"), "planks recipe present")
    }

    func testMobsAndBiomesReferenceKnownKeys() {
        let d = SharedData.shared
        let biomeKeys = Set(d.biomes.compactMap { $0["key"] as? String } + d.realms.compactMap { $0["key"] as? String })
        let mobKeys = Set(d.mobs.compactMap { $0["key"] as? String })
        for m in d.mobs {
            let key = m["key"] as? String ?? ""
            for b in (m["biomes"] as? [String] ?? []) {
                XCTAssertTrue(biomeKeys.contains(b), "mob \(key) biome \(b)")
            }
            for drop in (m["drops"] as? [[String: Any]] ?? []) {
                let item = drop["item"] as? String ?? ""
                XCTAssertTrue(d.isKnown(item), "mob \(key) drop \(item)")
            }
        }
        for b in d.biomes {
            let spawns = b["spawns"] as? [String: [String]] ?? [:]
            for (_, list) in spawns {
                for mk in list { XCTAssertTrue(mobKeys.contains(mk), "biome \(b["key"] ?? "") spawn \(mk)") }
            }
        }
    }
}
