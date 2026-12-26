import Foundation
import simd

// The new Lanternfall game (same content as LanternfallGodot) reads the shared data
// set in LanternfallShared/data through SharedData and exposes compact typed records.

public struct LFColor: Equatable, Sendable {
    public var r: Float
    public var g: Float
    public var b: Float
    public var a: Float

    public init(r: Float, g: Float, b: Float, a: Float = 1) {
        self.r = r; self.g = g; self.b = b; self.a = a
    }

    public init?(hexString: String) {
        var s = hexString.trimmingCharacters(in: .whitespacesAndNewlines)
        if s.hasPrefix("#") { s.removeFirst() }
        guard s.count == 6 || s.count == 8, let v = UInt32(s, radix: 16) else { return nil }
        if s.count == 6 {
            r = Float((v >> 16) & 0xFF) / 255
            g = Float((v >> 8) & 0xFF) / 255
            b = Float(v & 0xFF) / 255
            a = 1
        } else {
            r = Float((v >> 24) & 0xFF) / 255
            g = Float((v >> 16) & 0xFF) / 255
            b = Float((v >> 8) & 0xFF) / 255
            a = Float(v & 0xFF) / 255
        }
    }

    public var simd: SIMD4<Float> { SIMD4(r, g, b, a) }

    public func scaled(_ f: Float) -> LFColor {
        return LFColor(r: r * f, g: g * f, b: b * f, a: a)
    }

    public func mixed(_ o: LFColor, _ t: Float) -> LFColor {
        return LFColor(r: r + (o.r - r) * t, g: g + (o.g - g) * t, b: b + (o.b - b) * t, a: a + (o.a - a) * t)
    }
}

public struct LFPalette: Equatable, Sendable {
    public var main: LFColor
    public var shadow: LFColor
    public var deepShadow: LFColor
    public var light: LFColor
    public var highlight: LFColor
    public var rawMain: String = ""
}

public struct LFDrop: Equatable, Sendable {
    public let item: String
    public let count: Int
    public let chance: Float
}

public final class LFBlock: @unchecked Sendable {
    public let id: UInt8
    public let key: String
    public let name: String
    public let category: String
    public let use: String
    public let textureNote: String
    public let palette: LFPalette
    public let hardness: Float
    public let tool: String
    public let stack: Int
    public let solid: Bool
    public let liquid: Bool
    public let gravity: Bool
    public let transparent: Bool
    public let light: Int
    public let drops: [LFDrop]
    public let hot: Bool
    public init(id: UInt8, key: String, name: String, category: String, use: String, textureNote: String, palette: LFPalette,
                hardness: Float, tool: String, stack: Int, solid: Bool, liquid: Bool, gravity: Bool, transparent: Bool, light: Int, drops: [LFDrop], hot: Bool) {
        self.id = id; self.key = key; self.name = name; self.category = category; self.use = use; self.textureNote = textureNote
        self.palette = palette; self.hardness = hardness; self.tool = tool; self.stack = stack; self.solid = solid
        self.liquid = liquid; self.gravity = gravity; self.transparent = transparent; self.light = light; self.drops = drops; self.hot = hot
    }
    public var selectable: Bool { solid || !liquid }
}

public final class LFItem: @unchecked Sendable {
    public let key: String
    public let name: String
    public let category: String
    public let tier: String?
    public let use: String
    public let palette: LFPalette
    public let stack: Int
    public let held: String
    public let obtain: String
    public init(key: String, name: String, category: String, tier: String?, use: String, palette: LFPalette, stack: Int, held: String, obtain: String) {
        self.key = key; self.name = name; self.category = category; self.tier = tier; self.use = use
        self.palette = palette; self.stack = stack; self.held = held; self.obtain = obtain
    }
}

public struct LFIngredient: Equatable, Sendable {
    public let item: String
    public let count: Int
}

public struct LFRecipe: Equatable, Sendable {
    public let id: Int
    public let output: String
    public let count: Int
    public let station: String
    public let kind: String
    public let inputs: [LFIngredient]
    public var stationTitle: String { station.replacingOccurrences(of: "_", with: " ").capitalized }
}

public struct LFMobPart: Equatable, Sendable {
    public let name: String
    public let sizePx: SIMD3<Float>
    public var size: SIMD3<Float> { sizePx / 16 }
}

public final class LFMobDef: @unchecked Sendable {
    public let index: Int
    public let key: String
    public let name: String
    public let category: String
    public let biomes: [String]
    public let spawnTime: String
    public let health: Int
    public let speed: Float
    public let damage: Float
    public let sightRange: Float
    public let parts: [LFMobPart]
    public let heightPx: Float
    public let palette: LFPalette
    public let secondary: LFColor
    public let drops: [LFDrop]
    public let states: [String]
    public let special: String
    public let animation: String
    public let description: String
    public init(index: Int, key: String, name: String, category: String, biomes: [String], spawnTime: String, health: Int, speed: Float, damage: Float,
                sightRange: Float, parts: [LFMobPart], heightPx: Float, palette: LFPalette, secondary: LFColor, drops: [LFDrop], states: [String],
                special: String, animation: String, description: String) {
        self.index = index; self.key = key; self.name = name; self.category = category; self.biomes = biomes; self.spawnTime = spawnTime
        self.health = health; self.speed = speed; self.damage = damage; self.sightRange = sightRange; self.parts = parts
        self.heightPx = heightPx; self.palette = palette; self.secondary = secondary; self.drops = drops; self.states = states
        self.special = special; self.animation = animation; self.description = description
    }
    public var isHostile: Bool { category == "hostile" || category == "boss" }
    public var hasLegs: Bool { parts.contains { $0.name == "leg" } }
    public var faceColor: LFColor {
        // Lumenling and similar glow mobs use the light colour as the glowing part.
        return palette.main
    }
}

public final class LFBiome: @unchecked Sendable {
    public let key: String
    public let name: String
    public let colour: LFColor
    public let description: String
    public let base: Float
    public let amplitude: Float
    public let roughness: Float
    public let top: String
    public let filler: String
    public let stone: String
    public let deep: String
    public let trees: [String]
    public let plants: [String]
    public let passive: [String]
    public let hostile: [String]
    public let water: [String]
    public let boss: [String]
    public let spawnWeights: [String: Int]
    public let treeDensity: Float
    public let fogDay: LFColor
    public let fogNight: LFColor
    public let musicDay: String
    public let musicNight: String
    public let musicCave: String
    public init(key: String, name: String, colour: LFColor, description: String, base: Float, amplitude: Float, roughness: Float, top: String, filler: String,
                stone: String, deep: String, trees: [String], plants: [String], passive: [String], hostile: [String], water: [String], boss: [String],
                spawnWeights: [String: Int], treeDensity: Float, fogDay: LFColor, fogNight: LFColor, musicDay: String, musicNight: String, musicCave: String) {
        self.key = key; self.name = name; self.colour = colour; self.description = description; self.base = base; self.amplitude = amplitude
        self.roughness = roughness; self.top = top; self.filler = filler; self.stone = stone; self.deep = deep; self.trees = trees; self.plants = plants
        self.passive = passive; self.hostile = hostile; self.water = water; self.boss = boss; self.spawnWeights = spawnWeights
        self.treeDensity = treeDensity; self.fogDay = fogDay; self.fogNight = fogNight; self.musicDay = musicDay; self.musicNight = musicNight; self.musicCave = musicCave
    }
}

/// Colour choices for the avatar editor. Every colour comes from a real entry in the shared JSON
/// (the 12 dye items and 6 skin-tone entries listed in `sources`).
public struct LFAvatarPalette: Sendable {
    public struct Swatch: Sendable, Equatable {
        public let key: String
        public let name: String
        public let color: LFColor
    }
    public let hair: [Swatch]
    public let skin: [Swatch]
    public let shirt: [Swatch]
    public let trouser: [Swatch]
}

public final class LFData: @unchecked Sendable {
    public static let shared = LFData()

    public let blocks: [LFBlock]
    public let items: [LFItem]
    public let recipes: [LFRecipe]
    public let mobs: [LFMobDef]
    public let biomes: [LFBiome]
    public let realms: [[String: Any]]
    private let blockByKeyMap: [String: LFBlock]
    private let itemByKeyMap: [String: LFItem]
    private let mobByKeyMap: [String: LFMobDef]
    private let biomeByKeyMap: [String: LFBiome]
    private let recipesByOutputMap: [String: [LFRecipe]]
    public let avatarPalette: LFAvatarPalette

    public static let seaLevel = 62

    private init() {
        let raw = SharedData.shared
        var bl: [LFBlock] = []
        for (i, d) in raw.blocks.enumerated() {
            let key = d["key"] as? String ?? "block_\(i)"
            bl.append(LFBlock(id: UInt8(i + 1), key: key, name: d["name"] as? String ?? key, category: d["category"] as? String ?? "",
                              use: d["use"] as? String ?? "", textureNote: d["texture"] as? String ?? "", palette: LFData.palette(d["colors"]),
                              hardness: LFData.float(d["hardness"], 1), tool: d["tool"] as? String ?? "any", stack: LFData.int(d["stack"], 64),
                              solid: d["solid"] as? Bool ?? true, liquid: d["liquid"] as? Bool ?? false, gravity: d["gravity"] as? Bool ?? false,
                              transparent: d["transparent"] as? Bool ?? false, light: LFData.int(d["light"], 0), drops: LFData.drops(d["drops"]),
                              hot: key == "lava"))
        }
        var it: [LFItem] = []
        for (i, d) in raw.items.enumerated() {
            let key = d["key"] as? String ?? "item_\(i)"
            it.append(LFItem(key: key, name: d["name"] as? String ?? key, category: d["category"] as? String ?? "", tier: d["tier"] as? String,
                             use: d["use"] as? String ?? "", palette: LFData.palette(d["colors"]), stack: LFData.int(d["stack"], 64),
                             held: d["held"] as? String ?? "", obtain: d["obtain"] as? String ?? ""))
        }
        var rc: [LFRecipe] = []
        for (i, d) in raw.recipes.enumerated() {
            let inputs = (d["inputs"] as? [[String: Any]] ?? []).map { LFIngredient(item: $0["item"] as? String ?? "", count: LFData.int($0["count"], 1)) }
            rc.append(LFRecipe(id: LFData.int(d["id"], i + 1), output: d["output"] as? String ?? "", count: LFData.int(d["count"], 1),
                               station: d["station"] as? String ?? "hand", kind: d["kind"] as? String ?? "craft", inputs: inputs))
        }
        var bi: [LFBiome] = []
        for d in raw.biomes {
            let key = d["key"] as? String ?? ""
            let h = d["height"] as? [String: Any] ?? [:]
            let s = d["surface"] as? [String: Any] ?? [:]
            let sp = d["spawns"] as? [String: [String]] ?? [:]
            let fog = d["fog"] as? [String: Any] ?? [:]
            let music = d["music"] as? [String: Any] ?? [:]
            let colour = LFColor(hexString: d["colour"] as? String ?? "") ?? LFColor(r: 0.4, g: 0.6, b: 0.4)
            let topKey = s["top"] as? String ?? "mossturf"
            let bottomKey = s["deep"] as? String ?? "deeprock"
            var weights: [String: Int] = [:]
            if let w = d["spawn_weights"] as? [String: Int] { weights = w }
            else if let w = d["spawn_weights"] as? [String: NSNumber] { for (k, v) in w { weights[k] = v.intValue } }
            bi.append(LFBiome(key: key, name: d["name"] as? String ?? key, colour: colour, description: d["description"] as? String ?? "",
                              base: LFData.float(h["base"], 64), amplitude: LFData.float(h["amplitude"], 10), roughness: LFData.float(h["roughness"], 0.5),
                              top: topKey, filler: s["filler"] as? String ?? "loam", stone: s["stone"] as? String ?? "slate", deep: bottomKey,
                              trees: d["trees"] as? [String] ?? [], plants: d["plants"] as? [String] ?? [],
                              passive: sp["passive"] ?? [], hostile: sp["hostile"] ?? [], water: sp["water"] ?? [], boss: sp["boss"] ?? [],
                              spawnWeights: weights,
                              treeDensity: LFData.treeDensity[key] ?? 0.01,
                              fogDay: LFColor(hexString: fog["day"] as? String ?? "") ?? LFColor(r: 0.7, g: 0.85, b: 0.95),
                              fogNight: LFColor(hexString: fog["night"] as? String ?? "") ?? LFColor(r: 0.05, g: 0.07, b: 0.12),
                              musicDay: music["day"] as? String ?? "", musicNight: music["night"] as? String ?? "", musicCave: music["cave"] as? String ?? ""))
        }
        var mobList: [LFMobDef] = []
        for (i, d) in raw.mobs.enumerated() {
            let key = d["key"] as? String ?? "mob_\(i)"
            let model = d["model"] as? [String: Any] ?? [:]
            let partsRaw = model["parts"] as? [[String: Any]] ?? []
            var parts: [LFMobPart] = []
            for p in partsRaw {
                let szN = p["size_px"] as? [NSNumber]
                let szI = p["size_px"] as? [Int]
                let vals: [Float] = szN.map { $0.map { Float($0.doubleValue) } } ?? szI.map { $0.map { Float($0) } } ?? []
                let v = vals.count == 3 ? SIMD3<Float>(vals[0], vals[1], vals[2]) : SIMD3<Float>(8, 8, 8)
                parts.append(LFMobPart(name: p["name"] as? String ?? "body", sizePx: v))
            }
            if parts.isEmpty { parts = [LFMobPart(name: "body", sizePx: SIMD3(10, 10, 14)), LFMobPart(name: "head", sizePx: SIMD3(6, 6, 6)), LFMobPart(name: "leg", sizePx: SIMD3(3, 5, 3))] }
            let colourText = d["colours"] as? String ?? ""
            let hexes = LFData.hexCodes(in: colourText)
            let biomeKeys = d["biomes"] as? [String] ?? []
            var main = LFColor(r: 0.55, g: 0.5, b: 0.45)
            var second = LFColor(r: 0.9, g: 0.85, b: 0.75)
            if let h0 = hexes.first, let c = LFColor(hexString: h0) { main = c }
            if hexes.count > 1, let c = LFColor(hexString: hexes[1]) { second = c }
            else if hexes.count == 1 { second = LFData.lighten(main, 0.45) }
            // Mobs described only with words (for example "role coloured clothes") take their colours
            // from the real biome colour where they live and the highlight of that biome's top block.
            if hexes.isEmpty, let b = bi.first(where: { $0.key == biomeKeys.first }) {
                main = b.colour
                if let topBlock = bl.first(where: { $0.key == b.top }) { second = topBlock.palette.highlight }
            }
            var pal = LFPalette(main: main, shadow: LFData.darken(main, 0.25), deepShadow: LFData.darken(main, 0.45),
                                light: LFData.lighten(main, 0.25), highlight: LFData.lighten(main, 0.45))
            pal.rawMain = hexes.first ?? ""
            mobList.append(LFMobDef(index: i, key: key, name: d["name"] as? String ?? key, category: d["category"] as? String ?? "passive",
                                    biomes: biomeKeys, spawnTime: d["spawn_time"] as? String ?? "any", health: LFData.int(d["health"], 10),
                                    speed: LFData.float(d["speed"], 2), damage: LFData.float(d["damage"], 0), sightRange: LFData.float(d["sight_range"], 8),
                                    parts: parts, heightPx: LFData.float(model["height_px"], 24), palette: pal, secondary: second,
                                    drops: LFData.drops(d["drops"]), states: d["states"] as? [String] ?? [],
                                    special: d["special"] as? String ?? "", animation: d["animation"] as? String ?? "",
                                    description: model["description"] as? String ?? ""))
        }

        blocks = bl; items = it; recipes = rc; biomes = bi; mobs = mobList; realms = raw.realms
        blockByKeyMap = Dictionary(uniqueKeysWithValues: bl.map { ($0.key, $0) })
        itemByKeyMap = Dictionary(uniqueKeysWithValues: it.map { ($0.key, $0) })
        mobByKeyMap = Dictionary(uniqueKeysWithValues: mobList.map { ($0.key, $0) })
        biomeByKeyMap = Dictionary(uniqueKeysWithValues: bi.map { ($0.key, $0) })
        recipesByOutputMap = Dictionary(grouping: rc, by: { $0.output })

        // Avatar palette: dyes for hair, shirt and trousers; skin tones from real material and food entries.
        var entryPalette: [String: LFPalette] = [:]
        for b in bl { entryPalette[b.key] = b.palette }
        for i in it { entryPalette[i.key] = i.palette }
        var dyeSwatches: [LFAvatarPalette.Swatch] = []
        var skinSwatches: [LFAvatarPalette.Swatch] = []
        for i in it where i.category == "dye" {
            dyeSwatches.append(.init(key: i.key, name: i.name, color: i.palette.main))
        }
        for key in ["fleece", "hide", "raw_meat", "bread", "sand_dye", "amber_dye"] {
            if let p = entryPalette[key] {
                let n = itemByKeyMap[key]?.name ?? blockByKeyMap[key]?.name ?? key
                skinSwatches.append(.init(key: key, name: n, color: p.main))
            }
        }
        if skinSwatches.isEmpty { skinSwatches = dyeSwatches }
        if dyeSwatches.isEmpty {
            let fallback = bi.first?.colour ?? LFColor(r: 0.5, g: 0.5, b: 0.5)
            dyeSwatches = [.init(key: bi.first?.key ?? "none", name: "Biome", color: fallback)]
        }
        avatarPalette = LFAvatarPalette(hair: dyeSwatches, skin: skinSwatches, shirt: dyeSwatches, trouser: dyeSwatches)
    }

    // MARK: Lookups

    public func block(_ key: String) -> LFBlock? { blockByKeyMap[key] }
    public func item(_ key: String) -> LFItem? { itemByKeyMap[key] }
    public func mob(_ key: String) -> LFMobDef? { mobByKeyMap[key] }
    public func biome(_ key: String) -> LFBiome { biomeByKeyMap[key] ?? biomes[0] }
    public func blockID(_ key: String) -> UInt8 { blockByKeyMap[key]?.id ?? 0 }
    public func blockKey(_ id: UInt8) -> String { id == 0 ? "" : (Int(id) <= blocks.count ? blocks[Int(id) - 1].key : "") }
    public func block(_ id: UInt8) -> LFBlock? { id == 0 || Int(id) > blocks.count ? nil : blocks[Int(id) - 1] }
    public func recipes(output: String) -> [LFRecipe] { recipesByOutputMap[output] ?? [] }
    public func isKnown(_ key: String) -> Bool { blockByKeyMap[key] != nil || itemByKeyMap[key] != nil }
    public func isBlock(_ key: String) -> Bool { blockByKeyMap[key] != nil }
    public func name(_ key: String) -> String { itemByKeyMap[key]?.name ?? blockByKeyMap[key]?.name ?? key }
    public func stack(_ key: String) -> Int { itemByKeyMap[key]?.stack ?? blockByKeyMap[key]?.stack ?? 64 }
    public func category(_ key: String) -> String { itemByKeyMap[key]?.category ?? blockByKeyMap[key]?.category ?? "" }
    public func palette(_ key: String) -> LFPalette? { itemByKeyMap[key]?.palette ?? blockByKeyMap[key]?.palette }

    /// Recipes that can be made right now (station blocks are not required, same as LanternfallGodot).
    public func craftable(from inventory: [LFStack]) -> [LFRecipe] {
        var have: [String: Int] = [:]
        for s in inventory where s.count > 0 { have[s.key, default: 0] += s.count }
        return recipes.filter { r in r.inputs.allSatisfy { (have[$0.item] ?? 0) >= $0.count } }
    }

    // MARK: Parsing helpers

    static func int(_ v: Any?, _ fallback: Int) -> Int {
        if let n = v as? NSNumber { return n.intValue }
        if let n = v as? Int { return n }
        if let s = v as? String, let n = Int(s) { return n }
        return fallback
    }
    static func float(_ v: Any?, _ fallback: Float) -> Float {
        if let n = v as? NSNumber { return n.floatValue }
        if let n = v as? Float { return n }
        if let s = v as? String, let n = Float(s) { return n }
        return fallback
    }
    static func drops(_ v: Any?) -> [LFDrop] {
        guard let arr = v as? [[String: Any]] else { return [] }
        return arr.map { LFDrop(item: $0["item"] as? String ?? "", count: int($0["count"], 1), chance: float($0["chance"], 1)) }
    }
    static func palette(_ v: Any?) -> LFPalette {
        let d = v as? [String: Any] ?? [:]
        let mainHex = d["main"] as? String ?? "#888888"
        let main = LFColor(hexString: mainHex) ?? LFColor(r: 0.5, g: 0.5, b: 0.5)
        var p = LFPalette(main: main,
                          shadow: LFColor(hexString: d["shadow"] as? String ?? "") ?? darken(main, 0.25),
                          deepShadow: LFColor(hexString: d["deep_shadow"] as? String ?? "") ?? darken(main, 0.45),
                          light: LFColor(hexString: d["light"] as? String ?? "") ?? lighten(main, 0.25),
                          highlight: LFColor(hexString: d["highlight"] as? String ?? "") ?? lighten(main, 0.45))
        p.rawMain = mainHex
        return p
    }
    static func lighten(_ c: LFColor, _ t: Float) -> LFColor { c.mixed(LFColor(r: 1, g: 1, b: 1), t) }
    static func darken(_ c: LFColor, _ t: Float) -> LFColor { c.mixed(LFColor(r: 0, g: 0, b: 0), t) }
    static func hexCodes(in text: String) -> [String] {
        guard let re = try? NSRegularExpression(pattern: "#[0-9A-Fa-f]{6}") else { return [] }
        let ns = text as NSString
        return re.matches(in: text, range: NSRange(location: 0, length: ns.length)).map { ns.substring(with: $0.range) }
    }
    static let treeDensity: [String: Float] = ["amber_meadows": 0.005, "umbrella_woods": 0.035, "glass_dunes": 0.007, "frostspine": 0.022,
                                                "mistfen": 0.014, "goldturf_wilds": 0.026, "tidewake_sea": 0.0, "cinder_reach": 0.012]
}

public struct LFStack: Equatable, Sendable {
    public var key: String
    public var count: Int
    public static let empty = LFStack(key: "", count: 0)
    public init(key: String, count: Int) { self.key = key; self.count = count }
    public var isEmpty: Bool { count <= 0 || key.isEmpty }
}
