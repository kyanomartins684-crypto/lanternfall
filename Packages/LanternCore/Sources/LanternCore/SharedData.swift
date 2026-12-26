import Foundation

/// Loader for the Lanternfall shared data set (LanternfallShared/data).
/// The same five files are copied into the bundle as shared_*.json by tools/sync_data.sh,
/// and are also read by the Godot version from LanternfallGodot/data.
public final class SharedData {
    public static let shared = SharedData()

    public let blocks: [[String: Any]]
    public let items: [[String: Any]]
    public let recipes: [[String: Any]]
    public let mobs: [[String: Any]]
    public let biomes: [[String: Any]]
    public let realms: [[String: Any]]

    public private(set) var blockByKey: [String: [String: Any]] = [:]
    public private(set) var itemByKey: [String: [String: Any]] = [:]
    public private(set) var entryByKey: [String: [String: Any]] = [:]
    public private(set) var recipesByOutput: [String: [[String: Any]]] = [:]
    public private(set) var mobByKey: [String: [String: Any]] = [:]
    public private(set) var biomeByKey: [String: [String: Any]] = [:]
    public private(set) var loadSource = "none"

    public init() {
        let b = SharedData.load("shared_blocks")
        let i = SharedData.load("shared_items")
        let r = SharedData.load("shared_recipes")
        let m = SharedData.load("shared_mobs")
        let c = SharedData.load("shared_biomes")
        blocks = b["blocks"] as? [[String: Any]] ?? []
        items = i["items"] as? [[String: Any]] ?? []
        recipes = r["recipes"] as? [[String: Any]] ?? []
        mobs = m["mobs"] as? [[String: Any]] ?? []
        biomes = c["biomes"] as? [[String: Any]] ?? []
        realms = c["realms"] as? [[String: Any]] ?? []
        for d in blocks {
            if let k = d["key"] as? String {
                blockByKey[k] = d
                entryByKey[k] = d
            }
        }
        for d in items {
            if let k = d["key"] as? String {
                itemByKey[k] = d
                entryByKey[k] = d
            }
        }
        for d in recipes {
            if let k = d["output"] as? String {
                recipesByOutput[k, default: []].append(d)
            }
        }
        for d in mobs {
            if let k = d["key"] as? String { mobByKey[k] = d }
        }
        for d in biomes {
            if let k = d["key"] as? String { biomeByKey[k] = d }
        }
    }

    private static func load(_ name: String) -> [String: Any] {
        var url: URL?
        #if SWIFT_PACKAGE
        url = Bundle.module.url(forResource: name, withExtension: "json")
        #endif
        if url == nil {
            url = Bundle.main.url(forResource: name, withExtension: "json")
        }
        if url == nil {
            // Development fallback: read the shared folder straight from the repository.
            let thisFile = URL(fileURLWithPath: #filePath)
            let repo = thisFile.deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            let shared = repo.appendingPathComponent("LanternfallShared/data").appendingPathComponent(name.replacingOccurrences(of: "shared_", with: "") + ".json")
            if FileManager.default.fileExists(atPath: shared.path) { url = shared }
        }
        guard let file = url, let data = try? Data(contentsOf: file),
              let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            return [:]
        }
        return obj
    }

    // MARK: - Lookups shared with the Godot GDScript helpers

    public func isKnown(_ key: String) -> Bool { entryByKey[key] != nil }

    public func name(of key: String) -> String {
        (entryByKey[key]?["name"] as? String) ?? key
    }

    public func stack(of key: String) -> Int {
        (entryByKey[key]?["stack"] as? Int) ?? (entryByKey[key]?["stack"] as? NSNumber)?.intValue ?? 64
    }

    public func mainColorHex(of key: String) -> String? {
        let colors = entryByKey[key]?["colors"] as? [String: Any]
        return colors?["main"] as? String
    }

    public func recipesUsing(output: String, input: String) -> [String: Any]? {
        for r in recipesByOutput[output] ?? [] {
            let inputs = r["inputs"] as? [[String: Any]] ?? []
            if inputs.contains(where: { ($0["item"] as? String) == input }) { return r }
        }
        return nil
    }

    public func recipeInputs(_ recipe: [String: Any]) -> [(key: String, count: Int)] {
        let inputs = recipe["inputs"] as? [[String: Any]] ?? []
        return inputs.map { (($0["item"] as? String) ?? "", (($0["count"] as? NSNumber)?.intValue) ?? 0) }
    }
}
