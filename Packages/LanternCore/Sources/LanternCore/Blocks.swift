import Foundation

public typealias BlockID = UInt16

public enum RenderLayer: String, Codable, Sendable {
    case none, opaque, cutout, translucent
}

public enum BlockShape: String, Codable, Sendable {
    case cube, cross, slab, stairs, fence, door, trapdoor, ladder, small, liquid, wire, none
}

public struct BlockDefinition: Codable, Hashable, Sendable {
    public let id: BlockID
    public let key: String
    public let name: String
    public let hardness: Double
    public let tool: String
    public let minTier: Int
    public let drop: String
    public let light: UInt8
    public let solid: Bool
    public let transparent: Bool
    public let liquid: Bool
    public let sound: String
    public let shape: BlockShape
    public let layer: RenderLayer
    public let gravity: Bool
    public let climbable: Bool
    public let replaceable: Bool
    public let item: Bool
    public let variants: Int
    public let textures: [String: String]
    public let cropStage: Int?
    public let growTo: String?

    enum CodingKeys: String, CodingKey {
        case id, key, name, hardness, tool, minTier, drop, light, solid, transparent, liquid, sound
        case shape, layer, gravity, climbable, replaceable, item, variants, textures, cropStage, growTo
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(BlockID.self, forKey: .id)
        key = try c.decode(String.self, forKey: .key)
        name = try c.decode(String.self, forKey: .name)
        hardness = try c.decode(Double.self, forKey: .hardness)
        tool = try c.decode(String.self, forKey: .tool)
        minTier = try c.decode(Int.self, forKey: .minTier)
        drop = try c.decode(String.self, forKey: .drop)
        light = try c.decode(UInt8.self, forKey: .light)
        solid = try c.decode(Bool.self, forKey: .solid)
        transparent = try c.decode(Bool.self, forKey: .transparent)
        liquid = try c.decode(Bool.self, forKey: .liquid)
        sound = try c.decode(String.self, forKey: .sound)
        let rawShape = try c.decode(String.self, forKey: .shape)
        shape = BlockShape(rawValue: rawShape) ?? .cube
        let rawLayer = try c.decode(String.self, forKey: .layer)
        layer = RenderLayer(rawValue: rawLayer) ?? (transparent ? .cutout : .opaque)
        gravity = try c.decode(Bool.self, forKey: .gravity)
        climbable = try c.decode(Bool.self, forKey: .climbable)
        replaceable = try c.decode(Bool.self, forKey: .replaceable)
        item = try c.decode(Bool.self, forKey: .item)
        variants = try c.decode(Int.self, forKey: .variants)
        textures = try c.decode([String: String].self, forKey: .textures)
        cropStage = try c.decodeIfPresent(Int.self, forKey: .cropStage)
        growTo = try c.decodeIfPresent(String.self, forKey: .growTo)
    }

    public func textureKey(for face: BlockFace) -> String {
        switch face {
        case .posY: return textures["top"] ?? textures["all"] ?? key
        case .negY: return textures["bottom"] ?? textures["all"] ?? key
        case .negZ: return textures["front"] ?? textures["side"] ?? textures["all"] ?? key
        case .posZ: return textures["back"] ?? textures["side"] ?? textures["all"] ?? key
        case .posX, .negX: return textures["side"] ?? textures["all"] ?? key
        }
    }

    public var primaryTextureKey: String {
        textures["all"] ?? textures["front"] ?? textures["side"] ?? textures["top"] ?? key
    }

    public var isFullCube: Bool { shape == .cube && !liquid }
    public var isBreakable: Bool { hardness >= 0 && id != B.air }
}

/// Small, reference-free copy of the block flags used in lighting, meshing and collision loops.
/// Reading this avoids copying the full BlockDefinition (which owns Strings and a Dictionary) millions of times.
public struct BlockTraits: Sendable {
    public let shape: BlockShape
    public let layer: RenderLayer
    public let light: UInt8
    public let solid: Bool
    public let transparent: Bool
    public let liquid: Bool
    public let opaqueCube: Bool
    public let hardness: Double

    public static let fallback = BlockTraits(shape: .none, layer: .none, light: 0, solid: false, transparent: true, liquid: false, opaqueCube: false, hardness: 0)
}

private struct BlockFile: Decodable { let version: Int; let blocks: [BlockDefinition] }

public final class BlockCatalog: @unchecked Sendable {
    public static let shared = BlockCatalog()
    public let blocks: [BlockDefinition]
    public let byKey: [String: BlockDefinition]
    private let byID: [BlockID: BlockDefinition]
    private let byIDArray: [BlockDefinition?]
    public let traits: [BlockTraits]

    private init() {
        let url = Bundle.module.url(forResource: "blocks", withExtension: "json")!
        let data = try! Data(contentsOf: url)
        let file = try! JSONDecoder().decode(BlockFile.self, from: data)
        blocks = file.blocks
        var keys: [String: BlockDefinition] = [:]
        var ids: [BlockID: BlockDefinition] = [:]
        let maxID = Int(file.blocks.map { $0.id }.max() ?? 0)
        var array = [BlockDefinition?](repeating: nil, count: maxID + 1)
        var hot = [BlockTraits](repeating: .fallback, count: maxID + 1)
        for b in file.blocks {
            keys[b.key] = b
            ids[b.id] = b
            array[Int(b.id)] = b
            hot[Int(b.id)] = BlockTraits(
                shape: b.shape, layer: b.layer, light: b.light, solid: b.solid, transparent: b.transparent,
                liquid: b.liquid,
                opaqueCube: b.shape == .cube && b.solid && !b.transparent && b.layer == .opaque,
                hardness: b.hardness)
        }
        byKey = keys
        byID = ids
        byIDArray = array
        traits = hot
    }

    public subscript(id: BlockID) -> BlockDefinition {
        if Int(id) < byIDArray.count, let def = byIDArray[Int(id)] { return def }
        return byID[id] ?? byID[B.air]!
    }

    @inline(__always)
    public func trait(_ id: BlockID) -> BlockTraits {
        let i = Int(id)
        return i < traits.count ? traits[i] : .fallback
    }

    public func id(_ key: String) -> BlockID {
        byKey[key]?.id ?? B.air
    }
}

/// Short names for block IDs. The IDs come from blocks.json.
public enum B {
    private static let c = BlockCatalog.shared
    public static let air = c.id("air")
    public static let loam = c.id("loam")
    public static let mossturf = c.id("mossturf")
    public static let goldturf = c.id("goldturf")
    public static let clay = c.id("clay")
    public static let pebblebed = c.id("pebblebed")
    public static let paleSand = c.id("pale_sand")
    public static let fenMud = c.id("fen_mud")
    public static let snowpack = c.id("snowpack")
    public static let rimeIce = c.id("rime_ice")
    public static let slate = c.id("slate")
    public static let chalkstone = c.id("chalkstone")
    public static let basalt = c.id("basalt")
    public static let cinderRock = c.id("cinder_rock")
    public static let deeprock = c.id("deeprock")
    public static let water = c.id("water")
    public static let lava = c.id("lava")
    public static let coalOre = c.id("coal_ore")
    public static let copperOre = c.id("copper_ore")
    public static let ironOre = c.id("iron_ore")
    public static let silverOre = c.id("silver_ore")
    public static let lumenCrystal = c.id("lumen_crystal")
    public static let voidglassOre = c.id("voidglass_ore")
    public static let glowcap = c.id("glowcap")
    public static let glowcapStem = c.id("glowcap_stem")
    public static let tallGrass = c.id("tall_grass")
    public static let reedstalk = c.id("reedstalk")
    public static let hangingVines = c.id("hanging_vines")
    public static let umbrellaLog = c.id("umbrellawood_log")
    public static let fenwillowLog = c.id("fenwillow_log")
    public static let frostpineLog = c.id("frostpine_log")
    public static let umbrellaLeaves = c.id("umbrellawood_leaves")
    public static let fenwillowLeaves = c.id("fenwillow_leaves")
    public static let frostpineLeaves = c.id("frostpine_leaves")
    public static let umbrellaSapling = c.id("umbrellawood_sapling")
    public static let fenwillowSapling = c.id("fenwillow_sapling")
    public static let frostpineSapling = c.id("frostpine_sapling")
    public static let torch = c.id("torch")
    public static let lantern = c.id("lantern")
    public static let lumenLamp = c.id("lumen_lamp")
    public static let workbench = c.id("workbench")
    public static let kiln = c.id("kiln")
    public static let forge = c.id("forge")
    public static let anvil = c.id("anvil")
    public static let storageCrate = c.id("storage_crate")
    public static let bedroll = c.id("bedroll")
    public static let farmPlot = c.id("farm_plot")
    public static let rainBarrel = c.id("rain_barrel")
    public static let sign = c.id("sign")
    public static let beacon = c.id("beacon")
    public static let lever = c.id("lever")
    public static let pressurePlate = c.id("pressure_plate")
    public static let copperWire = c.id("copper_wire")
    public static let poweredDoor = c.id("powered_door")
    public static let piston = c.id("piston")
    public static let lumenSensor = c.id("lumen_sensor")
    public static let ladder = c.id("ladder")
    public static let glass = c.id("glass")
    public static let tintedGlass = c.id("tinted_glass")
    public static let thatch = c.id("thatch")
    public static let wovenAmber = c.id("woven_amber")
    public static let wovenSand = c.id("woven_sand")
    public static let cutSlate = c.id("cut_slate")
    public static let slateBrick = c.id("slate_brick")
    public static let chalkBrick = c.id("chalk_brick")
    public static let clayBrick = c.id("clay_brick")
    public static let copperBlock = c.id("copper_block")
    public static let ironBlock = c.id("iron_block")
    public static let silverBlock = c.id("silver_block")
    public static let voidglassBlock = c.id("voidglass_block")
    public static let planks = c.id("umbrellawood_planks")
    public static let umbrellawoodPlanks = c.id("umbrellawood_planks")
    public static let fenwillowPlanks = c.id("fenwillow_planks")
    public static let frostpinePlanks = c.id("frostpine_planks")
    public static let fencePost = c.id("umbrellawood_fence")
    public static let emberberryBush0 = c.id("emberberry_bush_0")
    public static let moonwheat0 = c.id("moonwheat_0")
    public static let sunroot0 = c.id("sunroot_0")

    public static func saplingFor(_ biome: Biome) -> BlockID {
        switch biome {
        case .mistfen: return fenwillowSapling
        case .frostspine: return frostpineSapling
        default: return umbrellaSapling
        }
    }
}
