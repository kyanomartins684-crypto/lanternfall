import Foundation
import simd

public enum GameMode: String, Codable, CaseIterable, Identifiable, Sendable {
    case survival, creative, peaceful
    public var id: String { rawValue }
    public var title: String { rawValue.capitalized }
}

public enum GameDifficulty: String, Codable, CaseIterable, Identifiable, Sendable {
    case easy, normal, hard
    public var id: String { rawValue }
    public var title: String { rawValue.capitalized }
    public var damageMultiplier: Float { self == .easy ? 0.65 : (self == .normal ? 1.0 : 1.35) }
}

public enum Weather: String, Codable, CaseIterable, Sendable {
    case clear, rain, fog, snow, lumenStorm
    public var title: String {
        switch self {
        case .clear: return "Clear"
        case .rain: return "Rain"
        case .fog: return "Fog"
        case .snow: return "Snow"
        case .lumenStorm: return "Lumen Storm"
        }
    }
}

public enum EntityKind: String, Codable, CaseIterable, Sendable {
    case puffram, mosshog, lanternfly, duneSkipper, glimmerfish
    case hollowling, mirejaw, shardback, gloomMoth, glassStalker, rimewight, cinderOx
    case trader, smith, farmer, mapmaker
    case fenMother, glassColossus, frostChoir, hollowKing, theUnlit
    case soulLantern

    public var title: String {
        switch self {
        case .puffram: return "Puffram"
        case .mosshog: return "Mosshog"
        case .lanternfly: return "Lanternfly"
        case .duneSkipper: return "Dune Skipper"
        case .glimmerfish: return "Glimmerfish"
        case .hollowling: return "Hollowling"
        case .mirejaw: return "Mirejaw"
        case .shardback: return "Shardback"
        case .gloomMoth: return "Gloom Moth"
        case .glassStalker: return "Glass Stalker"
        case .rimewight: return "Rimewight"
        case .cinderOx: return "Cinder Ox"
        case .trader, .smith, .farmer, .mapmaker: return "Tinkerfolk \(rawValue.capitalized)"
        case .fenMother: return "The Fen Mother"
        case .glassColossus: return "The Glass Colossus"
        case .frostChoir: return "The Frost Choir"
        case .hollowKing: return "The Hollow King"
        case .theUnlit: return "The Unlit"
        case .soulLantern: return "Soul Lantern"
        }
    }

    public var maxHealth: Float {
        switch self {
        case .puffram: return 30
        case .mosshog: return 24
        case .lanternfly: return 6
        case .duneSkipper: return 35
        case .glimmerfish: return 8
        case .hollowling: return 30
        case .mirejaw: return 70
        case .shardback: return 90
        case .gloomMoth: return 35
        case .glassStalker: return 60
        case .rimewight: return 80
        case .cinderOx: return 160
        case .trader, .smith, .farmer, .mapmaker: return 60
        case .fenMother: return 240
        case .glassColossus: return 300
        case .frostChoir: return 340
        case .hollowKing: return 360
        case .theUnlit: return 520
        case .soulLantern: return 1
        }
    }

    public var isHostile: Bool {
        switch self {
        case .hollowling, .mirejaw, .shardback, .gloomMoth, .glassStalker, .rimewight, .cinderOx,
             .fenMother, .glassColossus, .frostChoir, .hollowKing, .theUnlit:
            return true
        default: return false
        }
    }

    public var isBoss: Bool {
        switch self {
        case .fenMother, .glassColossus, .frostChoir, .hollowKing, .theUnlit: return true
        default: return false
        }
    }

    public var isVillager: Bool {
        switch self {
        case .trader, .smith, .farmer, .mapmaker: return true
        default: return false
        }
    }

    public var halfWidth: Float {
        switch self {
        case .puffram, .mosshog, .duneSkipper: return 0.7
        case .cinderOx, .glassColossus, .fenMother: return 1.3
        case .hollowKing, .theUnlit, .frostChoir, .rimewight: return 0.8
        case .lanternfly, .glimmerfish: return 0.25
        case .soulLantern: return 0.3
        default: return 0.45
        }
    }

    public var height: Float {
        switch self {
        case .puffram: return 1.1
        case .mosshog: return 0.9
        case .duneSkipper: return 1.6
        case .cinderOx: return 2.4
        case .fenMother, .glassColossus: return 2.8
        case .frostChoir, .hollowKing, .theUnlit, .rimewight: return 2.2
        case .lanternfly, .glimmerfish: return 0.4
        case .gloomMoth: return 0.6
        case .trader, .smith, .farmer, .mapmaker, .glassStalker: return 1.9
        case .soulLantern: return 0.6
        default: return 1.5
        }
    }

    public var hostileDamage: Float {
        switch self {
        case .hollowling: return 5
        case .mirejaw: return 11
        case .shardback: return 12
        case .gloomMoth: return 6
        case .glassStalker: return 10
        case .rimewight: return 9
        case .cinderOx: return 18
        case .fenMother: return 18
        case .glassColossus: return 22
        case .frostChoir: return 15
        case .hollowKing: return 20
        case .theUnlit: return 24
        default: return 0
        }
    }

    public var bossSiteIndex: Int? {
        switch self {
        case .fenMother: return 2
        case .glassColossus: return 3
        case .frostChoir: return 4
        case .hollowKing: return 5
        case .theUnlit: return 6
        default: return nil
        }
    }
}

public enum AIState: String, Codable, Sendable { case idle, wander, notice, chase, attack, flee, windup }

public struct GameEntity: Codable, Identifiable, Sendable {
    public var id = UUID()
    public var kind: EntityKind
    public var position: SIMD3<Float>
    public var velocity: SIMD3<Float> = .zero
    public var yaw: Float = 0
    public var health: Float
    public var state: AIState = .idle
    public var stateTimer: Float = 0
    public var attackTimer: Float = 0
    public var hurtFlash: Float = 0
    public var home: SIMD3<Float>? = nil
    public var target: Position? = nil
    public var path: [SIMD3<Float>] = []
    public var pathTimer: Float = 0
    public var bossPhase: Int = 1
    public var vulnerable: Bool = true
    public var loot: [ItemStack]? = nil
    public var variant: Int = 0
    public var cooldown: Float = 0
    public var isDead = false

    public var maxHealth: Float { kind.maxHealth }
}

public enum CameraMode: String, Codable, Sendable {
    case firstPerson
    case thirdPerson
}

/// Look of the player avatar: skin tone, hair, shirt, trousers and face.
/// Saved with the player state and in app settings; drawn in third-person view.
public struct AvatarStyle: Codable, Equatable, Sendable {
    public var skinTone: Int
    public var hairColor: Int
    public var hairStyle: Int
    public var shirtColor: Int
    public var trouserColor: Int
    public var face: Int

    public init(skinTone: Int = 2, hairColor: Int = 1, hairStyle: Int = 1, shirtColor: Int = 0, trouserColor: Int = 0, face: Int = 0) {
        self.skinTone = skinTone
        self.hairColor = hairColor
        self.hairStyle = hairStyle
        self.shirtColor = shirtColor
        self.trouserColor = trouserColor
        self.face = face
    }

    public static let skinNames = ["Porcelain", "Light", "Tan", "Olive", "Brown", "Deep"]
    public static let skinTones: [SIMD3<Float>] = [
        SIMD3(0.96, 0.83, 0.74), SIMD3(0.92, 0.76, 0.62), SIMD3(0.86, 0.68, 0.52),
        SIMD3(0.74, 0.56, 0.40), SIMD3(0.58, 0.40, 0.28), SIMD3(0.40, 0.27, 0.19)
    ]
    public static let hairNames = ["Black", "Chestnut", "Auburn", "Blond", "Copper", "Silver"]
    public static let hairColors: [SIMD3<Float>] = [
        SIMD3(0.12, 0.10, 0.09), SIMD3(0.30, 0.20, 0.12), SIMD3(0.52, 0.26, 0.14),
        SIMD3(0.86, 0.70, 0.36), SIMD3(0.74, 0.34, 0.16), SIMD3(0.88, 0.88, 0.86)
    ]
    public static let hairStyleNames = ["Bald", "Short", "Long", "Bun", "Mohawk", "Fringe"]
    public static let shirtNames = ["Blue", "Green", "Red", "Gold", "Purple", "Teal", "Grey", "Orange"]
    public static let shirtColors: [SIMD3<Float>] = [
        SIMD3(0.32, 0.52, 0.78), SIMD3(0.30, 0.60, 0.38), SIMD3(0.78, 0.30, 0.28), SIMD3(0.86, 0.68, 0.28),
        SIMD3(0.52, 0.36, 0.74), SIMD3(0.24, 0.62, 0.64), SIMD3(0.55, 0.57, 0.60), SIMD3(0.88, 0.50, 0.24)
    ]
    public static let trouserNames = ["Charcoal", "Brown", "Navy", "Olive", "Denim", "Tan", "Maroon", "Black"]
    public static let trouserColors: [SIMD3<Float>] = [
        SIMD3(0.28, 0.30, 0.36), SIMD3(0.42, 0.30, 0.20), SIMD3(0.20, 0.26, 0.44), SIMD3(0.38, 0.42, 0.24),
        SIMD3(0.30, 0.42, 0.58), SIMD3(0.66, 0.54, 0.38), SIMD3(0.46, 0.22, 0.26), SIMD3(0.14, 0.14, 0.16)
    ]
    public static let faceNames = ["Calm", "Smile", "Grin", "Wink"]

    public var skin: SIMD3<Float> { Self.pick(Self.skinTones, skinTone) }
    public var hair: SIMD3<Float> { Self.pick(Self.hairColors, hairColor) }
    public var shirt: SIMD3<Float> { Self.pick(Self.shirtColors, shirtColor) }
    public var trouser: SIMD3<Float> { Self.pick(Self.trouserColors, trouserColor) }

    private static func pick(_ list: [SIMD3<Float>], _ index: Int) -> SIMD3<Float> {
        list[max(0, min(list.count - 1, index))]
    }

    public static func random() -> AvatarStyle {
        AvatarStyle(skinTone: Int.random(in: 0..<skinTones.count), hairColor: Int.random(in: 0..<hairColors.count),
                    hairStyle: Int.random(in: 0..<hairStyleNames.count), shirtColor: Int.random(in: 0..<shirtColors.count),
                    trouserColor: Int.random(in: 0..<trouserColors.count), face: Int.random(in: 0..<faceNames.count))
    }
}

public struct PlayerState: Codable, Sendable {
    public var position: SIMD3<Float>
    public var velocity: SIMD3<Float> = .zero
    public var yaw: Float = 0
    public var pitch: Float = 0
    public var health: Float = 100
    public var stamina: Float = 100
    public var hunger: Float = 100
    public var breath: Float = 100
    public var onGround = false
    public var flying = false
    public var crouching = false
    public var inWater = false
    public var riding = false
    public var bodyColor = 0
    public var hairStyle = 0
    public var outfitColor = 0
    public var fallStartY: Float
    public var slowTimer: Float = 0
    public var buff: String? = nil
    public var buffTimer: Float = 0
    public var shieldBlockTimer: Float = 0
    public var lanternLight: Bool = true
    public var cameraMode: CameraMode = .firstPerson
    public var avatar: AvatarStyle = AvatarStyle()

    private enum CodingKeys: String, CodingKey {
        case position, velocity, yaw, pitch, health, stamina, hunger, breath, onGround, flying, crouching, inWater, riding, bodyColor, hairStyle, outfitColor, fallStartY, slowTimer, buff, buffTimer, shieldBlockTimer, lanternLight, cameraMode, avatar
    }

    public init(position: SIMD3<Float>, velocity: SIMD3<Float> = .zero, yaw: Float = 0, pitch: Float = 0, health: Float = 100, stamina: Float = 100, hunger: Float = 100, breath: Float = 100, onGround: Bool = false, flying: Bool = false, crouching: Bool = false, inWater: Bool = false, riding: Bool = false, bodyColor: Int = 0, hairStyle: Int = 0, outfitColor: Int = 0, fallStartY: Float, slowTimer: Float = 0, buff: String? = nil, buffTimer: Float = 0, shieldBlockTimer: Float = 0, lanternLight: Bool = true, cameraMode: CameraMode = .firstPerson, avatar: AvatarStyle = AvatarStyle()) {
        self.position = position
        self.velocity = velocity
        self.yaw = yaw
        self.pitch = pitch
        self.health = health
        self.stamina = stamina
        self.hunger = hunger
        self.breath = breath
        self.onGround = onGround
        self.flying = flying
        self.crouching = crouching
        self.inWater = inWater
        self.riding = riding
        self.bodyColor = bodyColor
        self.hairStyle = hairStyle
        self.outfitColor = outfitColor
        self.fallStartY = fallStartY
        self.slowTimer = slowTimer
        self.buff = buff
        self.buffTimer = buffTimer
        self.shieldBlockTimer = shieldBlockTimer
        self.lanternLight = lanternLight
        self.cameraMode = cameraMode
        self.avatar = avatar
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let decodedPosition = try c.decode(SIMD3<Float>.self, forKey: .position)
        position = decodedPosition
        velocity = try c.decodeIfPresent(SIMD3<Float>.self, forKey: .velocity) ?? .zero
        yaw = try c.decodeIfPresent(Float.self, forKey: .yaw) ?? 0
        pitch = try c.decodeIfPresent(Float.self, forKey: .pitch) ?? 0
        health = try c.decodeIfPresent(Float.self, forKey: .health) ?? 100
        stamina = try c.decodeIfPresent(Float.self, forKey: .stamina) ?? 100
        hunger = try c.decodeIfPresent(Float.self, forKey: .hunger) ?? 100
        breath = try c.decodeIfPresent(Float.self, forKey: .breath) ?? 100
        onGround = try c.decodeIfPresent(Bool.self, forKey: .onGround) ?? false
        flying = try c.decodeIfPresent(Bool.self, forKey: .flying) ?? false
        crouching = try c.decodeIfPresent(Bool.self, forKey: .crouching) ?? false
        inWater = try c.decodeIfPresent(Bool.self, forKey: .inWater) ?? false
        riding = try c.decodeIfPresent(Bool.self, forKey: .riding) ?? false
        bodyColor = try c.decodeIfPresent(Int.self, forKey: .bodyColor) ?? 0
        hairStyle = try c.decodeIfPresent(Int.self, forKey: .hairStyle) ?? 0
        outfitColor = try c.decodeIfPresent(Int.self, forKey: .outfitColor) ?? 0
        fallStartY = try c.decodeIfPresent(Float.self, forKey: .fallStartY) ?? decodedPosition.y
        slowTimer = try c.decodeIfPresent(Float.self, forKey: .slowTimer) ?? 0
        buff = try c.decodeIfPresent(String.self, forKey: .buff)
        buffTimer = try c.decodeIfPresent(Float.self, forKey: .buffTimer) ?? 0
        shieldBlockTimer = try c.decodeIfPresent(Float.self, forKey: .shieldBlockTimer) ?? 0
        lanternLight = try c.decodeIfPresent(Bool.self, forKey: .lanternLight) ?? true
        cameraMode = try c.decodeIfPresent(CameraMode.self, forKey: .cameraMode) ?? .firstPerson
        avatar = try c.decodeIfPresent(AvatarStyle.self, forKey: .avatar) ?? AvatarStyle()
    }
}

public struct PlayerInput: Sendable {
    public var move: SIMD2<Float> = .zero
    public var look: SIMD2<Float> = .zero
    public var jump = false
    public var crouch = false
    public var sprint = false
    public var glide = false
    public init() {}
}

public struct TradeOffer: Identifiable, Hashable, Sendable {
    public let id: String
    public let give: String
    public let giveCount: Int
    public let receive: String
    public let receiveCount: Int
    public let role: EntityKind
}

public struct QuestStep: Identifiable, Sendable {
    public let id: Int
    public let title: String
    public let detail: String
    public let done: Bool
}

public enum DayPhase: String, Sendable {
    case day = "Day", dusk = "Dusk", night = "Night", dawn = "Dawn"
}

public struct DayClock: Sendable {
    public static let dayLength: Double = 16 * 60

    /// Returns the phase and a daylight factor (0 night .. 1 full day).
    public static func state(time: Double) -> (phase: DayPhase, daylight: Float) {
        let t = time - floor(time) // 0..<1, 0 is sunrise
        let dayEnd = 9.0 / 16.0, duskEnd = 10.0 / 16.0, nightEnd = 15.0 / 16.0
        if t < dayEnd { return (.day, 1.0) }
        if t < duskEnd { return (.dusk, Float(1.0 - (t - dayEnd) / (duskEnd - dayEnd))) }
        if t < nightEnd { return (.night, 0.0) }
        let dawn = Float((t - nightEnd) / (1.0 - nightEnd))
        return (.dawn, dawn)
    }
}

/// The complete simulation: player, inventory, crafting, creatures, bosses, farming and weather.
public final class GameEngine {
    public let world: World
    public var name: String
    public var mode: GameMode
    public var difficulty: GameDifficulty
    public var inventory: Inventory
    public var unlockedRecipes: Set<String>
    public var player: PlayerState
    public var entities: [GameEntity] = []
    public var time: Double = 0.08 // start in the morning
    public var weather: Weather = .clear
    public var weatherTimer: Float = 180
    public var bossStates: [Int: Bool] = [:]
    public var activeBossID: UUID? = nil
    public var farming: [Position: Double] = [:]
    public var exploredChunks: Set<String> = []
    public var achievements: Set<String> = []
    public var harvestedWood = 0
    public var craftedTools = 0
    public var visitedVillage = false
    public var completedTrades = 0
    public var toasts: [String] = []
    public var subtitles: [String] = []
    public var primaryHeld = false
    public var miningTarget: Position? = nil
    public var miningProgress: Float = 0
    public var lastAttackTime: Float = -10
    public var elapsed: Float = 0
    public var paused = false
    public var exploredMap: [String: Biome] = [:]
    public var bossLampPositions: [Position] = []
    public var onSave: (() -> Void)? = nil
    public var autosaveTimer: Float = 0
    private var spawnTimer: Float = 0
    private var tradeCooldowns: [UUID: Float] = [:]
    private var stormDropTimer: Float = 0
    private var eventLog: [String] = []

    public init(seed: Int64, name: String = "New Lanternfall", mode: GameMode = .survival, difficulty: GameDifficulty = .normal) {
        self.world = World(seed: seed)
        self.name = name
        self.mode = mode
        self.difficulty = difficulty
        self.inventory = Inventory()
        self.unlockedRecipes = []
        self.player = PlayerState(position: world.spawnPoint, fallStartY: world.spawnPoint.y)
        if mode == .creative { player.flying = true }
        setupStarterState()
    }

    private func setupStarterState() {
        // Starter supplies are deliberately small. The first goal is to gather wood.
        if mode != .creative {
            inventory.add("block:torch", count: 2)
            inventory.add("emberberry", count: 3)
            inventory.add("copper_coin", count: 8)
        } else {
            for key in ["block:loam", "block:planks", "block:glass", "block:torch", "block:lumen_lamp", "block:umbrella_log", "block:stone_bricks"] {
                _ = key
            }
            inventory.add("block:umbrellawood_planks", count: 64)
            inventory.add("block:umbrellawood_log", count: 64)
            inventory.add("block:cut_slate", count: 64)
            inventory.add("block:glass", count: 64)
            inventory.add("block:torch", count: 64)
            inventory.add("block:lumen_lamp", count: 64)
            inventory.add("torch", count: 0)
        }
        if mode == .survival {
            inventory.add("pick_wood", count: 1, durability: 60)
            inventory.add("axe_wood", count: 1, durability: 60)
        }
        spawnInitialCreatures()
    }

    public func restoredState(player: PlayerState, inventory: Inventory, unlocked: Set<String>, time: Double,
                              weather: Weather, weatherTimer: Float, bossStates: [Int: Bool], farming: [Position: Double],
                              explored: Set<String>, achievements: Set<String>, exploredMap: [String: Biome],
                              harvestedWood: Int, craftedTools: Int, visitedVillage: Bool, completedTrades: Int) {
        self.player = player
        self.inventory = inventory
        self.unlockedRecipes = unlocked
        self.time = time
        self.weather = weather
        self.weatherTimer = weatherTimer
        self.bossStates = bossStates
        self.farming = farming
        self.exploredChunks = explored
        self.achievements = achievements
        self.exploredMap = exploredMap
        self.harvestedWood = harvestedWood
        self.craftedTools = craftedTools
        self.visitedVillage = visitedVillage
        self.completedTrades = completedTrades
        self.entities = []
        spawnInitialCreatures()
    }

    // MARK: Notifications

    public func toast(_ text: String) {
        toasts.append(text)
        if toasts.count > 6 { toasts.removeFirst() }
        subtitle(text)
    }

    public func subtitle(_ text: String) {
        subtitles.append(text)
        if subtitles.count > 5 { subtitles.removeFirst() }
    }

    public var events: [String] { eventLog }
    public func pushEvent(_ event: String) {
        eventLog.append(event)
        if eventLog.count > 32 { eventLog.removeFirst() }
    }
    public func drainEvents() -> [String] {
        let e = eventLog
        eventLog.removeAll()
        return e
    }

    // MARK: Time and weather

    public var dayState: (phase: DayPhase, daylight: Float) { DayClock.state(time: time) }
    public var isNight: Bool { dayState.daylight < 0.35 }
    public var lightLimit: Int { mode == .peaceful ? 0 : (ProcessInfo.processInfo.isOperatingSystemAtLeast(OperatingSystemVersion(majorVersion: 26, minorVersion: 0, patchVersion: 0)) ? 40 : 80) }

    private func updateEnvironment(dt: Float) {
        time += Double(dt) / DayClock.dayLength
        if time >= 1 { time -= 1 }
        weatherTimer -= dt
        if weatherTimer <= 0 {
            chooseWeather()
        }
        let biome = world.generator.biome(at: Int(player.position.x), z: Int(player.position.z))
        if weather == .snow || weather == .rain {
            // Precipitation fits the local climate.
            if biome == .frostspine && weather == .rain { weather = .snow }
            if biome != .frostspine && weather == .snow && biome != .glassDunes { weather = .clear }
        }
        if weather == .lumenStorm {
            stormDropTimer -= dt
            if stormDropTimer <= 0 {
                stormDropTimer = 9
                if inventory.add("lumen_shard", count: 1) == 0 {
                    toast("A lumen shard falls from the storm.")
                    subtitle("Crystal chimes overhead.")
                    achievements.insert("storm")
                }
            }
        }
    }

    private func chooseWeather() {
        let biome = world.generator.biome(at: Int(player.position.x), z: Int(player.position.z))
        weatherTimer = Float.random(in: 150...330)
        let roll = Float.random(in: 0..<1)
        switch biome {
        case .frostspine: weather = roll < 0.55 ? .snow : (roll < 0.7 ? .fog : .clear)
        case .mistfen: weather = roll < 0.4 ? .fog : (roll < 0.7 ? .rain : .clear)
        case .glassDunes: weather = roll < 0.15 ? .fog : .clear
        case .cinderReach: weather = roll < 0.12 ? .lumenStorm : .clear
        default: weather = roll < 0.28 ? .rain : (roll < 0.36 ? .lumenStorm : (roll < 0.46 ? .fog : .clear))
        }
        if mode == .peaceful && weather == .lumenStorm { weather = .clear }
        toast("Weather: \(weather.title)")
    }

    // MARK: Player update

    public func update(_ input: PlayerInput, dt: Float) {
        guard !paused else { return }
        let dt = min(max(dt, 0.0001), 0.05)
        elapsed += dt
        updateEnvironment(dt: dt)
        updateExploration()
        updatePlayer(input: input, dt: dt)
        updateMining(dt: dt)
        updateEntities(dt: dt)
        updateFarming(dt: dt)
        updateProgression()
        tradeCooldowns = tradeCooldowns.mapValues { $0 - dt }
        autosaveTimer += dt
        if autosaveTimer >= 60 {
            autosaveTimer = 0
            onSave?()
        }
    }

    private func updateExploration() {
        let cx = floorDiv(Int(floor(player.position.x)), 32), cz = floorDiv(Int(floor(player.position.z)), 32)
        let key = "\(cx),\(cz)"
        if !exploredChunks.contains(key) {
            exploredChunks.insert(key)
            exploredMap[key] = world.generator.biome(at: cx * 32 + 16, z: cz * 32 + 16)
        }
    }

    private func updatePlayer(input: PlayerInput, dt: Float) {
        player.yaw -= input.look.x
        player.pitch = clamp(player.pitch - input.look.y, -1.45, 1.45)
        let forward = SIMD3<Float>(sin(player.yaw), 0, -cos(player.yaw))
        let right = SIMD3<Float>(cos(player.yaw), 0, sin(player.yaw))
        var wish = forward * input.move.y + right * input.move.x
        if simd_length(wish) > 1 { wish = simd_normalize(wish) }

        let feetBlock = world.block(Int(floor(player.position.x)), Int(floor(player.position.y + 0.4)), Int(floor(player.position.z)))
        let bodyBlock = world.block(Int(floor(player.position.x)), Int(floor(player.position.y + 1.0)), Int(floor(player.position.z)))
        let headDef = BlockCatalog.shared[world.block(Int(floor(player.position.x)), Int(floor(player.position.y + 1.6)), Int(floor(player.position.z)))]
        player.inWater = world.definition(at: Position(Int(floor(player.position.x)), Int(floor(player.position.y + 0.4)), Int(floor(player.position.z)))).liquid && feetBlock == B.water
        let climbing = BlockCatalog.shared[feetBlock].climbable || BlockCatalog.shared[bodyBlock].climbable
        player.crouching = input.crouch && !player.flying
        let setBonus = inventory.activeSetBonus
        var speed: Float = player.crouching ? 2.2 : 4.3
        if input.sprint && input.move.y > 0.2 && player.stamina > 1 && !player.crouching { speed = 6.3 }
        if setBonus == "silver" { speed *= 1.12 }
        if player.buff == "swift" { speed *= 1.15 }
        if player.slowTimer > 0 { speed *= 0.55; player.slowTimer -= dt }
        if player.inWater && !player.riding { speed *= 0.6 }

        var velocity = player.velocity
        if player.flying {
            speed = input.sprint ? 15 : 9
            velocity.x = wish.x * speed
            velocity.z = wish.z * speed
            velocity.y = (input.jump ? 1 : 0) * speed - (input.crouch ? 1 : 0) * speed
        } else {
            let accel: Float = player.onGround ? 18 : 8
            velocity.x += (wish.x * speed - velocity.x) * min(1, accel * dt)
            velocity.z += (wish.z * speed - velocity.z) * min(1, accel * dt)
            if player.inWater {
                velocity.y -= 5.0 * dt
                velocity.y = max(velocity.y, -2.5)
                if input.jump { velocity.y = 4.2 }
                player.breath -= dt * 6
                if player.breath <= 0 { player.breath = 0; damagePlayer(4.5 * dt, source: "drowning", ignoreArmor: true) }
            } else {
                if climbing {
                    velocity.y = input.jump ? 3.2 : (input.crouch ? -3.6 : (input.move.y != 0 ? 2.4 : 0))
                    player.fallStartY = player.position.y
                } else {
                    velocity.y -= 23 * dt
                    if input.jump && player.onGround { velocity.y = 8.2; player.onGround = false; playFootstep() }
                }
                if player.breath < 100 { player.breath = min(100, player.breath + dt * 18) }
            }
            if input.glide && !player.onGround && velocity.y < -1.5 && inventory.count(of: "glider_wood") + inventory.count(of: "glider_copper") + inventory.count(of: "glider_iron") + inventory.count(of: "glider_sliver") > 0 {
                velocity.y = max(velocity.y, -2.0)
            }
        }
        _ = headDef

        // Movement with collision, step-up and crouch edge protection.
        var pos = player.position
        let wasOnGround = player.onGround
        if player.riding { speed *= 1.5 }
        pos = moveWithCollision(position: pos, velocity: &velocity, dt: dt, crouching: player.crouching && !player.flying && wasOnGround)
        if player.flying && pos.y < 2 { pos.y = 2; velocity.y = 0 }
        player.position = pos
        player.velocity = velocity
        player.onGround = world.collides(AABB(center: pos + SIMD3(0, -0.06, 0), size: SIMD3(0.52, 0.1, 0.52)))
        if player.flying && !input.jump && !input.crouch && wasOnGround { player.flying = mode == .creative }

        // Fall damage.
        if !player.flying && !player.inWater {
            if player.onGround {
                if !wasOnGround {
                    let fall = player.fallStartY - pos.y
                    if fall > 4 { damagePlayer((fall - 4) * 5.5, source: "fall") }
                }
                player.fallStartY = pos.y
            } else if velocity.y > 0.5 || wasOnGround {
                player.fallStartY = min(player.fallStartY, pos.y)
            } else {
                player.fallStartY = max(player.fallStartY, pos.y)
            }
        } else {
            player.fallStartY = pos.y
        }

        // Hunger, stamina, regen.
        if mode != .creative {
            player.hunger = max(0, player.hunger - dt * 0.11 * (input.sprint ? 1.6 : 1.0))
            if player.hunger <= 0 { damagePlayer(1.4 * dt, source: "hunger", ignoreArmor: true) }
            if input.sprint && input.move.y > 0.2 && player.stamina > 0 {
                player.stamina = max(0, player.stamina - dt * 14)
            } else {
                let regen: Float = setBonus == "woven" ? 20 : 13
                player.stamina = min(100, player.stamina + dt * regen * (player.hunger > 20 ? 1 : 0.4))
            }
            if player.hunger > 35 && player.health < 100 && player.health > 0 {
                let boost: Float = player.buff == "sturdy" ? 110 : 100
                player.health = min(boost, player.health + dt * 0.55)
            }
        } else {
            player.stamina = 100; player.hunger = 100; player.breath = 100
        }
        if player.buffTimer > 0 {
            player.buffTimer -= dt
            if player.buffTimer <= 0 { player.buff = nil; toast("A meal's warmth fades.") }
        }
        if player.health <= 0 { handlePlayerDeath() }
    }

    private func moveWithCollision(position: SIMD3<Float>, velocity: inout SIMD3<Float>, dt: Float, crouching: Bool) -> SIMD3<Float> {
        var pos = position
        let boxSize = SIMD3<Float>(0.6, 1.8, 0.6)
        func box(at p: SIMD3<Float>) -> AABB { AABB(center: p + SIMD3(0, 0.9, 0), size: boxSize) }
        let dx = velocity.x * dt, dz = velocity.z * dt
        // Horizontal X with step-up.
        var next = pos; next.x += dx
        if world.collides(box(at: next)) {
            var stepped = pos; stepped.y += 0.56; stepped.x += dx
            if world.collides(box(at: stepped)) || world.collides(box(at: SIMD3(stepped.x, pos.y + 0.56, stepped.z))) {
                velocity.x = 0
            } else if !world.collides(box(at: SIMD3(stepped.x, pos.y, stepped.z))) {
                pos = stepped; velocity.y = max(velocity.y, 0)
            } else { velocity.x = 0 }
        } else if crouching && !supported(x: next.x, z: next.z, y: pos.y) {
            velocity.x = 0
        } else {
            pos.x = next.x
        }
        // Horizontal Z with step-up.
        next = pos; next.z += dz
        if world.collides(box(at: next)) {
            var stepped = pos; stepped.y += 0.56; stepped.z += dz
            if world.collides(box(at: stepped)) {
                velocity.z = 0
            } else if !world.collides(box(at: SIMD3(pos.x, pos.y, stepped.z))) {
                pos = stepped; velocity.y = max(velocity.y, 0)
            } else { velocity.z = 0 }
        } else if crouching && !supported(x: pos.x, z: next.z, y: pos.y) {
            velocity.z = 0
        } else {
            pos.z = next.z
        }
        // Vertical.
        let dy = velocity.y * dt
        next = pos; next.y += dy
        if world.collides(box(at: next)) {
            if dy < 0 {
                // Snap to the top of the block below.
                let targetY = Float(Int(floor(next.y)) + 1)
                let snapped = SIMD3(pos.x, max(pos.y, targetY), pos.z)
                if !world.collides(box(at: snapped)) { pos.y = snapped.y }
            }
            velocity.y = 0
        } else {
            pos.y = next.y
        }
        return pos
    }

    private func supported(x: Float, z: Float, y: Float) -> Bool {
        let probe = AABB(min: SIMD3(x - 0.3, y - 0.12, z - 0.3), max: SIMD3(x + 0.3, y - 0.01, z + 0.3))
        return world.collides(probe)
    }

    private func playFootstep() {
        pushEvent("footstep")
    }

    public func damagePlayer(_ amount: Float, source: String, ignoreArmor: Bool = false) {
        guard mode != .creative, player.health > 0 else { return }
        var dmg = amount * difficulty.damageMultiplier
        if !ignoreArmor {
            let armor = Float(inventory.armorValue)
            dmg *= max(0.15, 1.0 - armor * 0.032)
            if inventory.activeSetBonus == "iron" { dmg *= 0.92 }
            if player.buff == "warm" { dmg *= 0.9 }
            if inventory.selectedStack.definition?.weaponKind == "shield" && player.shieldBlockTimer > 0 {
                dmg *= 0.3
                player.shieldBlockTimer = 0
                subtitle("Blocked!")
                stunNearbyCreatures()
            }
        }
        player.health -= dmg
        pushEvent("hurt")
        subtitle("Ouch! (\(source))")
        if player.health <= 0 { handlePlayerDeath() }
    }

    private func stunNearbyCreatures() {
        for i in entities.indices where entities[i].kind.isHostile && simd_distance(entities[i].position, player.position) < 4 {
            entities[i].stateTimer = 1.5
            entities[i].state = .idle
        }
    }

    private func handlePlayerDeath() {
        guard player.health <= 0 else { return }
        let pos = player.position
        var loot: [ItemStack] = []
        for stack in inventory.slots where !stack.isEmpty { loot.append(stack) }
        for stack in inventory.armor where !stack.isEmpty { loot.append(stack) }
        inventory = Inventory()
        if mode == .creative {
            inventory.add("block:umbrellawood_planks", count: 64)
        }
        var lantern = GameEntity(kind: .soulLantern, position: pos, health: 1)
        lantern.loot = loot
        entities.append(lantern)
        player.position = world.spawnPoint
        player.velocity = .zero
        player.health = mode == .creative ? 100 : 55
        player.hunger = max(player.hunger, 50)
        player.breath = 100
        player.fallStartY = player.position.y
        activeBossID = nil
        toast("Your items wait in a soul lantern where you fell.")
        subtitle("The lantern burns for you.")
        achievements.insert("firstDeath")
    }

    /// Picks up a soul lantern near the player. Returns true if one was found.
    public func collectSoulLantern() -> Bool {
        for i in entities.indices where entities[i].kind == .soulLantern {
            if simd_distance(entities[i].position, player.position) < 3.0 {
                if let loot = entities[i].loot {
                    for stack in loot {
                        let left = inventory.add(stack.item, count: stack.count, durability: stack.durability)
                        if left > 0 { toast("Inventory full: left \(left) \(stack.displayName)") }
                    }
                }
                entities.remove(at: i)
                toast("You recovered your soul lantern.")
                achievements.insert("soulRecovered")
                return true
            }
        }
        return false
    }

    // MARK: Ray targets and block interaction

    public var eyePosition: SIMD3<Float> { player.position + SIMD3(0, player.crouching ? 1.45 : 1.62, 0) }
    public var lookDirection: SIMD3<Float> { MathUtil.yawDirection(yaw: player.yaw, pitch: player.pitch) }
    public var reach: Float { inventory.activeSetBonus == "copper" ? 5.5 : 5.0 }

    public func blockTarget() -> RaycastHit? {
        world.raycast(origin: eyePosition, direction: lookDirection, maxDistance: reach)
    }

    public func entityTarget(maxDistance: Float? = nil) -> GameEntity? {
        let origin = eyePosition
        let dir = lookDirection
        let limit = maxDistance ?? (inventory.selectedStack.definition?.weaponKind == "spear" ? 7.0 : reach)
        var best: (GameEntity, Float)? = nil
        for e in entities where e.kind != .soulLantern {
            let center = e.position + SIMD3(0, e.kind.height * 0.5, 0)
            let to = center - origin
            let t = simd_dot(to, dir)
            if t < 0 || t > limit { continue }
            let closest = origin + dir * t
            let radius = max(0.55, max(e.kind.halfWidth, e.kind.height * 0.35))
            if simd_distance(closest, center) <= radius {
                if best == nil || t < best!.1 { best = (e, t) }
            }
        }
        return best?.0
    }

    public func primaryDown() {
        primaryHeld = true
        if let target = entityTarget() {
            attack(targetID: target.id)
            return
        }
        if let hit = blockTarget(), mode == .creative {
            let def = BlockCatalog.shared[hit.blockID]
            if def.isBreakable { breakBlock(at: hit.block) }
        }
    }

    public func primaryUp() {
        primaryHeld = false
        miningTarget = nil
        miningProgress = 0
    }

    private func updateMining(dt: Float) {
        guard primaryHeld, mode != .creative else { return }
        guard let hit = blockTarget() else { miningTarget = nil; miningProgress = 0; return }
        let def = BlockCatalog.shared[hit.blockID]
        guard def.isBreakable else { miningTarget = nil; return }
        if miningTarget != hit.block { miningTarget = hit.block; miningProgress = 0 }
        let stack = inventory.selectedStack
        let tool = stack.definition
        var speed: Float = 1.0
        let correctTool = tool?.kind == .tool && tool?.toolKind == def.tool
        if correctTool, let toolSpeed = tool?.speed {
            speed = Float(toolSpeed)
            if player.buff == "focus" { speed *= 1.1 }
        } else if def.tool != "none" && def.minTier > 0 {
            speed = 0.35
        }
        let hardness = Float(max(0.05, def.hardness))
        miningProgress += dt * speed / hardness
        if miningProgress >= 1.0 {
            breakBlock(at: hit.block)
            miningTarget = nil
            miningProgress = 0
        }
    }

    public func canHarvest(_ def: BlockDefinition) -> Bool {
        if mode == .creative { return true }
        if def.minTier <= 0 { return true }
        let tool = inventory.selectedStack.definition
        return tool?.kind == .tool && tool?.tier ?? 0 >= def.minTier && tool?.toolKind == def.tool
    }

    @discardableResult
    public func breakBlock(at position: Position) -> Bool {
        let id = world.block(at: position)
        let def = BlockCatalog.shared[id]
        guard id != B.air, def.isBreakable else { return false }
        let harvest = canHarvest(def)
        world.setBlock(position.x, position.y, position.z, B.air)
        pushEvent("break:\(id):\(position.x):\(position.y):\(position.z)")
        miningTarget = nil
        miningProgress = 0
        if mode != .creative, inventory.selectedStack.maxDurability != nil {
            let broke = inventory.damageSelectedTool()
            if broke { toast("Your \(inventory.selectedStack.displayName) broke.") }
        }
        if harvest {
            if !def.drop.isEmpty { giveDrop(def.drop, position: position) }
            // Leaves occasionally drop a sapling for their tree.
            if def.key.hasSuffix("_leaves"), Int.random(in: 0..<5) == 0 {
                let tree = def.key.replacingOccurrences(of: "_leaves", with: "_sapling")
                inventory.add("block:\(tree)", count: 1)
            }
        }
        // Crops need support; breaking the soil removes the plant above.
        let above = Position(position.x, position.y + 1, position.z)
        let aboveDef = BlockCatalog.shared[world.block(at: above)]
        if aboveDef.cropStage != nil || aboveDef.shape == .cross {
            breakBlock(at: above)
        }
        // Trees: logs break leaves quickly (decay handled by a short timed sweep below).
        if def.key.hasSuffix("_log") { decayLeavesAround(position) }
        return true
    }

    private func decayLeavesAround(_ p: Position) {
        // Simple leaf decay: after a trunk log is removed, isolated leaves within 4 blocks vanish.
        let leavesKeys = ["umbrellawood_leaves", "fenwillow_leaves", "frostpine_leaves"]
        var removed: [Position] = []
        for dx in -4...4 { for dy in -1...5 { for dz in -4...4 {
            let q = Position(p.x + dx, p.y + dy, p.z + dz)
            let def = BlockCatalog.shared[world.block(at: q)]
            guard leavesKeys.contains(def.key) else { continue }
            // Check for a nearby log in the same tree column.
            var hasTrunk = false
            for ty in max(1, q.y - 9)...min(191, q.y + 4) {
                let d = BlockCatalog.shared[world.block(q.x, ty, q.z)]
                if d.key.hasSuffix("_log") { hasTrunk = true; break }
            }
            if !hasTrunk { removed.append(q) }
        } } }
        for q in removed.prefix(28) { world.setBlock(q.x, q.y, q.z, B.air, markModified: true) }
    }

    private func giveDrop(_ drop: String, position: Position) {
        let finalKey: String
        if drop.hasPrefix("block:") || drop.hasPrefix("item:") {
            finalKey = drop
        } else if ItemCatalog.shared[drop] != nil {
            finalKey = drop
        } else if BlockCatalog.shared.byKey[drop] != nil {
            finalKey = "block:\(drop)"
        } else {
            finalKey = "item:\(drop)"
        }
        let left = inventory.add(finalKey, count: 1)
        if left > 0 { toast("Inventory full.") }
        else {
            if finalKey.hasSuffix("_log") { harvestedWood += 1 }
            pushEvent("pickup:\(finalKey)")
            _ = position
        }
    }

    /// Secondary action: interact, trade, start a boss, farm, or place the selected block.
    public func useAction() {
        if collectSoulLantern() { return }
        if let target = entityTarget(maxDistance: 4.5) {
            interact(entityID: target.id)
            return
        }
        if let hit = blockTarget() {
            let def = BlockCatalog.shared[hit.blockID]
            let pos = hit.block
            if def.key == "storage_crate" { openCrate(at: pos); return }
            if def.key == "beacon" { useBeacon(at: pos); return }
            if def.key == "rain_barrel" {
                if weather == .rain || weather == .lumenStorm { toast("The rain barrel is full of fresh water."); player.breath = 100 }
                else { toast("The rain barrel is dry.") }
                return
            }
            if def.liquid && hit.blockID == B.water { player.breath = 100; toast("You drink cool water."); return }
            // Use a hoe on soil to make a farm plot.
            if let tool = inventory.selectedStack.definition, tool.toolKind == "hoe", hit.blockID == B.loam || hit.blockID == B.mossturf || hit.blockID == B.goldturf || hit.blockID == B.fenMud {
                let place = Position(pos.x, pos.y + 1, pos.z)
                if world.block(at: place) == B.air {
                    world.setBlock(place.x, place.y, place.z, B.farmPlot)
                    if inventory.damageSelectedTool() { toast("Your hoe broke.") }
                    return
                }
            }
            // Plant seeds on tilled soil.
            if hit.blockID == B.farmPlot, let plant = plantForSelectedItem() {
                let place = Position(pos.x, pos.y + 1, pos.z)
                if world.block(at: place) == B.air {
                    world.setBlock(place.x, place.y, place.z, plant)
                    _ = inventory.remove(inventory.selectedStack.item, count: 1)
                    farming[place] = 0
                    return
                }
            }
            // Relight a Hollow King arena lamp with a lantern or torch.
            if def.key == "torch" || def.key == "lantern" {
                // Using a lantern-shaped block simply tries to relight arena lamps.
                if tryRelightBossLamps() { return }
            }
        }
        placeSelectedBlock()
    }

    private func plantForSelectedItem() -> BlockID? {
        switch inventory.selectedStack.item {
        case "block:emberberry_bush_0", "emberberry": return B.emberberryBush0
        case "moonwheat_grain": return B.moonwheat0
        case "sunroot": return B.sunroot0
        default: return nil
        }
    }

    public func placeSelectedBlock() {
        guard let stack = inventory.selectedStack.definition, stack.kind == .block, let blockKey = stack.block else { return }
        guard let hit = blockTarget() else { return }
        let def = BlockCatalog.shared[hit.blockID]
        let placePos = def.replaceable && !def.liquid ? hit.block : Position(hit.block.x + hit.normal.x, hit.block.y + hit.normal.y, hit.block.z + hit.normal.z)
        guard placePos.y >= 1, placePos.y < TerrainGenerator.worldHeight else { return }
        let existing = BlockCatalog.shared[world.block(at: placePos)]
        guard existing.replaceable || existing.liquid else { return }
        let newDef = BlockCatalog.shared.id(blockKey)
        guard newDef != B.air else { return }
        // Never place a solid block inside the player.
        let blockBox = AABB(min: SIMD3(Float(placePos.x), Float(placePos.y), Float(placePos.z)), max: SIMD3(Float(placePos.x) + 1, Float(placePos.y) + 1, Float(placePos.z) + 1))
        let playerBox = AABB(center: player.position + SIMD3(0, 0.9, 0), size: SIMD3(0.6, 1.8, 0.6))
        if BlockCatalog.shared[newDef].solid && blockBox.intersects(playerBox) { return }
        // Crops and plants need soil beneath and air above.
        let newShape = BlockCatalog.shared[newDef].shape
        if newShape == .cross || newShape == .slab && newDef == B.farmPlot {
            let below = BlockCatalog.shared[world.block(placePos.x, placePos.y - 1, placePos.z)]
            if !below.solid { toast("That needs solid ground beneath it."); return }
        }
        world.setBlock(placePos.x, placePos.y, placePos.z, newDef)
        pushEvent("place:\(newDef):\(placePos.x):\(placePos.y):\(placePos.z)")
        if mode != .creative { _ = inventory.consume(inventory.selectedStack.item, count: 1) }
        if newDef == B.workbench { achievements.insert("workbench") }
    }

    private func openCrate(at pos: Position) {
        let key = "\(pos.x),\(pos.y),\(pos.z)"
        if world.openedCrates.contains(pos) { toast("The crate is empty."); return }
        world.openedCrates.insert(pos)
        let arenaBoss = world.sites.first { $0.kind == .arena && abs($0.x - pos.x) < 25 && abs($0.z - pos.z) < 25 }
        if arenaBoss != nil {
            let loot: [(String, Int)] = [("lumen_shard", 2), ("iron_ingot", 2), ("glowcap_stew", 1), ("copper_coin", 6)]
            for (item, count) in loot { _ = inventory.add(item, count: count) }
            toast("Arena cache: lumen shards, iron ingots, stew and coins.")
        } else {
            let h = Int(MathUtil.hash(pos.x, pos.y, pos.z, seed: Int(truncatingIfNeeded: world.seed) &+ 911) % 4)
            switch h {
            case 0: _ = inventory.add("coal", count: 3); _ = inventory.add("emberberry", count: 2); toast("Camp cache: coal and emberberries.")
            case 1: _ = inventory.add("cut_slate", count: 4); _ = inventory.add("copper_coin", count: 4); toast("Ruin cache: cut slate and coins.")
            case 2: _ = inventory.add("flint", count: 4); _ = inventory.add("stick", count: 3); toast("Camp cache: flint and sticks.")
            default: _ = inventory.add("moonwheat_grain", count: 3); _ = inventory.add("cloth", count: 1); toast("Ruin cache: moonwheat and cloth.")
            }
        }
        _ = key
        pushEvent("unlock:crate")
    }

    // MARK: Villagers, trading and quests

    private func tradeOffers(role: EntityKind) -> [TradeOffer] {
        var offers: [TradeOffer] = []
        func offer(_ id: String, _ giveCount: Int, _ receive: String, _ receiveCount: Int) {
            offers.append(TradeOffer(id: id, give: "copper_coin", giveCount: giveCount, receive: receive, receiveCount: receiveCount, role: role))
        }
        switch role {
        case .trader:
            offer("trader_planks", 2, "block:umbrellawood_planks", 16)
            offer("trader_torch", 1, "block:torch", 6)
            offer("trader_cloth", 2, "cloth", 2)
            offer("trader_crate", 4, "block:storage_crate", 1)
        case .smith:
            offer("smith_iron", 5, "iron_ingot", 2)
            offer("smith_pick", 6, "pick_iron", 1)
            offer("smith_anvil", 8, "block:anvil", 1)
            offer("smith_lantern", 4, "block:lantern", 1)
        case .farmer:
            offer("farmer_grain", 2, "moonwheat_grain", 6)
            offer("farmer_berry", 2, "emberberry", 6)
            offer("farmer_stew", 5, "glowcap_stew", 2)
            offer("farmer_sunroot", 3, "sunroot", 4)
        case .mapmaker:
            offer("map_compass", 6, "pick_iron", 1)
            offer("map_boots", 4, "hide_feet", 1)
            offer("map_bow", 5, "shortbow_iron", 1)
            offer("map_flask", 3, "fire_flask", 3)
        default: break
        }
        return offers
    }

    public func offers(for role: EntityKind) -> [TradeOffer] { tradeOffers(role: role) }

    @discardableResult
    public func trade(_ offer: TradeOffer) -> Bool {
        guard inventory.count(of: offer.give) >= offer.giveCount else { toast("Not enough copper coins."); return false }
        guard inventory.count(of: offer.give) - offer.giveCount + 0 <= Inventory.totalSlots else { return false }
        _ = inventory.remove(offer.give, count: offer.giveCount)
        let left = inventory.add(offer.receive, count: offer.receiveCount)
        if left > 0 { _ = inventory.add(offer.give, count: offer.giveCount); toast("Inventory full."); return false }
        completedTrades += 1
        unlockedRecipes.insert(offer.receive)
        unlockedRecipes.insert(offer.give)
        toast("Traded \(offer.giveCount) coins for \(offer.receiveCount) \(ItemCatalog.shared.name(offer.receive)).")
        pushEvent("trade")
        return true
    }

    public func interact(entityID: UUID) {
        guard let index = entities.firstIndex(where: { $0.id == entityID }) else { return }
        let entity = entities[index]
        let def = entity.kind
        if def.isVillager {
            visitedVillage = true
            pushEvent("openTrade:\(def.rawValue)")
            achievements.insert("village")
            return
        }
        switch def {
        case .puffram:
            if (tradeCooldowns[entity.id] ?? 0) <= 0 {
                _ = inventory.add("cloth", count: 1); unlockedRecipes.insert("cloth")
                tradeCooldowns[entity.id] = 45
                toast("The puffram lets you comb out some cloth.")
            } else { toast("The puffram is resting.") }
        case .mosshog:
            if (tradeCooldowns[entity.id] ?? 0) <= 0 {
                _ = inventory.add("glowcap", count: 1); unlockedRecipes.insert("glowcap")
                tradeCooldowns[entity.id] = 45
                toast("The mosshog digs up a glowcap.")
            } else { toast("The mosshog is sniffing around.") }
        case .duneSkipper:
            player.riding.toggle()
            toast(player.riding ? "You climb onto the dune skipper. It runs faster." : "You slide off the dune skipper.")
        case .soulLantern:
            _ = collectSoulLantern()
        default:
            break
        }
    }

    // MARK: Crafting, stations and inventory

    public func availableStations() -> Set<Station> {
        var stations: Set<Station> = [.hand]
        let bx = Int(floor(player.position.x)), by = Int(floor(player.position.y)), bz = Int(floor(player.position.z))
        let wanted: [BlockID: Station] = [B.workbench: .workbench, B.kiln: .kiln, B.forge: .forge, B.anvil: .anvil]
        for dx in -5...5 { for dy in -3...4 { for dz in -5...5 {
            let id = world.block(bx + dx, by + dy, bz + dz)
            if let s = wanted[id] { stations.insert(s) }
        } } }
        return stations
    }

    @discardableResult
    public func craft(recipeID: String) -> Bool {
        guard let recipe = RecipeCatalog.shared.recipes.first(where: { $0.id == recipeID }) else { return false }
        guard availableStations().contains(recipe.station) else { toast("You need a \(recipe.station.title) nearby."); return false }
        var unlocked = unlockedRecipes
        let result = RecipeCatalog.shared.craft(recipe, inventory: &inventory, unlocked: &unlocked)
        guard result == nil else { toast("Inventory full or missing materials."); return false }
        unlockedRecipes = unlocked
        let def = ItemCatalog.shared[recipe.output.item]
        if def?.kind == .tool { craftedTools += 1 }
        toast("Crafted \(recipe.output.count) × \(ItemCatalog.shared.name(recipe.output.item)).")
        pushEvent("craft")
        if recipe.output.item == "block:workbench" { achievements.insert("workbench") }
        if recipe.output.item.hasPrefix("pick_") || recipe.output.item.hasPrefix("axe_") || recipe.output.item.hasPrefix("spade_") { achievements.insert("firstTool") }
        return true
    }

    public func selectQuick(_ index: Int) {
        inventory.selected = clamp(index, 0, Inventory.quickCount - 1)
    }

    public func scrollSelection(_ delta: Int) {
        inventory.selected = floorMod(inventory.selected + delta, Inventory.quickCount)
    }

    @discardableResult
    public func eatSelected() -> Bool {
        guard let def = inventory.selectedStack.definition, def.kind == .food else { return false }
        _ = inventory.consume(inventory.selectedStack.item, count: 1)
        player.hunger = min(100, player.hunger + Float(def.hunger ?? 8))
        player.health = min(100, player.health + Float(def.heal ?? 0))
        if let buff = def.buff {
            player.buff = buff
            player.buffTimer = 90
            if buff == "glow" { player.lanternLight = true }
        }
        toast("Ate \(def.name). \(def.buffText ?? "")")
        pushEvent("eat")
        return true
    }

    /// Equips an armor/charm item from a backpack slot, swapping any existing piece back.
    @discardableResult
    public func equip(slotIndex: Int) -> Bool {
        guard inventory.slots.indices.contains(slotIndex) else { return false }
        let stack = inventory.slots[slotIndex]
        guard let def = stack.definition, def.kind == .armor || def.kind == .charm else { return false }
        let armorIndex: Int
        if def.kind == .charm { armorIndex = 4 }
        else {
            switch def.armorSlot {
            case "head": armorIndex = 0
            case "chest": armorIndex = 1
            case "legs": armorIndex = 2
            case "feet": armorIndex = 3
            default: return false
            }
        }
        let previous = inventory.armor[armorIndex]
        inventory.armor[armorIndex] = stack
        inventory.slots[slotIndex] = previous
        toast("Equipped \(def.name).")
        if let set = def.setKey, def.kind == .armor, inventory.hasFullSet(set) { toast("Set bonus active: \(set)") }
        return true
    }

    public func unequip(armorIndex: Int) {
        guard inventory.armor.indices.contains(armorIndex), !inventory.armor[armorIndex].isEmpty else { return }
        for i in 0..<Inventory.totalSlots where inventory.slots[i].isEmpty {
            inventory.slots[i] = inventory.armor[armorIndex]
            inventory.armor[armorIndex] = .empty
            return
        }
        toast("No room in your pack.")
    }

    public func moveSlotToQuick(_ slotIndex: Int, quickIndex: Int) {
        guard inventory.slots.indices.contains(slotIndex), quickIndex >= 0, quickIndex < Inventory.quickCount else { return }
        if slotIndex == quickIndex { inventory.selected = quickIndex; return }
        if slotIndex >= Inventory.quickCount {
            inventory.slots.swapAt(slotIndex, quickIndex)
            inventory.selected = quickIndex
        } else {
            inventory.slots.swapAt(slotIndex, quickIndex)
            inventory.selected = quickIndex
        }
    }

    // MARK: Combat

    public func attack(targetID: UUID? = nil) {
        guard let index = entities.firstIndex(where: { $0.id == (targetID ?? entityTarget()?.id) }) else { return }
        var target = entities[index]
        guard target.kind != .soulLantern, target.kind != .duneSkipper else { return }
        if target.kind.isVillager { toast("The Tinkerfolk do not want a fight."); return }
        if target.kind.isBoss && target.kind == .hollowKing && !target.vulnerable {
            toast("The Hollow King is shielded. Relight the arena lamps with your lantern or torch!")
            return
        }
        let stack = inventory.selectedStack
        let weapon = stack.definition
        let attacksPerSecond: Float = max(0.4, Float(weapon?.attackSpeed ?? 1.8))
        let cooldown = 1.0 / attacksPerSecond
        guard elapsed - lastAttackTime >= cooldown else { return }
        lastAttackTime = elapsed
        var damage: Float = weapon?.kind == .weapon ? Float(weapon?.damage ?? 4) : 4
        if weapon?.kind == .weapon && weapon?.damage == 0 { damage = 4 }
        if inventory.activeSetBonus == "voidglass" { damage *= 1.25 }
        // Weapon properties.
        if weapon?.weaponKind == "daggers" {
            let forward = lookDirection
            let toTarget = simd_normalize(target.position - player.position)
            if simd_dot(forward, toTarget) > 0.35 { damage *= 2; subtitle("Backstab!") }
        }
        if weapon?.weaponKind == "staff" {
            if player.stamina < 12 { toast("Not enough stamina for the lumen bolt."); return }
            player.stamina -= 12
            pushEvent("bolt")
        }
        // Ammo for ranged weapons.
        var ammoKey: String? = nil
        switch weapon?.weaponKind {
        case "bow": ammoKey = inventory.count(of: "flare_arrow") > 0 ? "flare_arrow" : (inventory.count(of: "iron_arrow") > 0 ? "iron_arrow" : (inventory.count(of: "flint_arrow") > 0 ? "flint_arrow" : nil))
        case "crossbow": ammoKey = inventory.count(of: "bolt") > 0 ? "bolt" : nil
        case "sling": ammoKey = inventory.count(of: "pebble") > 0 ? "pebble" : nil
        default: break
        }
        if ["bow", "crossbow", "sling"].contains(weapon?.weaponKind ?? "") {
            guard let ammo = ammoKey else { toast("No ammunition."); return }
            _ = inventory.consume(ammo, count: 1)
            if ammo == "flare_arrow" { pushEvent("flare:\(target.position.x):\(target.position.y):\(target.position.z)") }
            pushEvent("shoot")
        }
        // Boss ranged attacks should still be in reach; use a slightly longer range for bows.
        if target.kind.isBoss, simd_distance(target.position, player.position) > 24 { return }
        target.health -= damage
        target.hurtFlash = 0.22
        pushEvent("hit")
        subtitle("Hit \(target.kind.title) for \(Int(damage)).")
        // Knockback.
        let knock: Float = weapon?.weaponKind == "maul" ? 5.5 : 2.2
        let dir = simd_normalize(SIMD3(target.position.x - player.position.x, 0, target.position.z - player.position.z) + SIMD3(0.001, 0, 0))
        target.velocity += dir * knock
        if weapon?.weaponKind == "maul" {
            for j in entities.indices where j != index && entities[j].kind.isHostile && simd_distance(entities[j].position, target.position) < 3.5 {
                entities[j].velocity += dir * 3.5
                entities[j].health -= damage * 0.4
                entities[j].hurtFlash = 0.2
            }
        }
        if weapon?.kind == .weapon && target.kind.isHostile {
            if let dur = stack.maxDurability {
                _ = inventory.damageSelectedTool(2)
                _ = dur
            }
        }
        if target.health <= 0 {
            killEntity(at: index)
        } else {
            entities[index] = target
            if target.kind.isHostile && !target.kind.isBoss { target.state = .chase; target.stateTimer = 0 }
            entities[index] = target
        }
    }

    private func killEntity(at index: Int) {
        var e = entities[index]
        e.health = 0
        e.isDead = true
        pushEvent("death:\(e.kind.rawValue)")
        if e.kind.isBoss {
            if let arena = e.kind.bossSiteIndex {
                bossStates[arena] = true
                litBeacons(arena)
                _ = inventory.add("lumen_shard", count: 4)
                _ = inventory.add("copper_coin", count: 10)
                toast("\(e.kind.title) is defeated. Its beacon blazes with lumen!")
                subtitle("A great beacon roars alight.")
                if e.kind == .theUnlit {
                    achievements.insert("victory")
                    toast("The Unlit is banished. The Lampwright's vow is kept!")
                } else {
                    achievements.insert("boss_\(arena)")
                }
            }
            activeBossID = nil
            entities.remove(at: index)
            return
        }
        // Loot and drops.
        var drops: [(String, Int)] = []
        switch e.kind {
        case .hollowling: drops = [("coal", 1)]
        case .mirejaw: drops = [("glowcap", 1), ("copper_coin", 1)]
        case .shardback: drops = [("slate_shard", 2), ("raw_iron", 1)]
        case .gloomMoth: drops = [("fiber", 2)]
        case .glassStalker: drops = [("glass_shard", 2)]
        case .rimewight: drops = [("block:rime_ice", 2)]
        case .cinderOx: drops = [("coal", 3), ("iron_ingot", 1)]
        case .puffram: drops = [("cloth", 2), ("leather", 1)]
        case .mosshog: drops = [("leather", 1)]
        default: break
        }
        for (item, count) in drops {
            let left = inventory.add(item, count: count)
            if left > 0 { toast("Inventory full; some loot was lost.") }
        }
        entities.remove(at: index)
    }

    // MARK: Creatures and bosses

    private func spawnInitialCreatures() {
        let sp = world.spawnPoint
        let friendly: [(EntityKind, SIMD3<Float>)] = [
            (.puffram, SIMD3(sp.x + 7, 0, sp.z + 5)), (.puffram, SIMD3(sp.x + 10, 0, sp.z + 3)),
            (.mosshog, SIMD3(sp.x - 6, 0, sp.z + 6)), (.mosshog, SIMD3(sp.x - 8, 0, sp.z + 4)),
            (.lanternfly, SIMD3(sp.x + 3, 0, sp.z - 4)), (.lanternfly, SIMD3(sp.x - 4, 0, sp.z - 5)),
        ]
        for (kind, p) in friendly {
            let y = Float(world.highestSolidY(x: Int(p.x), z: Int(p.z)))
            var e = GameEntity(kind: kind, position: SIMD3(p.x, y + 0.1, p.z), health: kind.maxHealth)
            e.home = SIMD3(p.x, y + 0.1, p.z)
            entities.append(e)
        }
        // Tinkerfolk in the nearest village.
        if let village = world.sites.first(where: { $0.kind == .village }) {
            let roles: [EntityKind] = [.trader, .smith, .farmer, .mapmaker]
            let offsets: [(Float, Float)] = [(1.5, 1.5), (-1.5, 1.5), (1.5, -1.5), (-1.5, -1.5)]
            for (i, role) in roles.enumerated() {
                let x = Float(village.x) + offsets[i].0, z = Float(village.z) + offsets[i].1
                let y = Float(world.highestSolidY(x: Int(x), z: Int(z)))
                var e = GameEntity(kind: role, position: SIMD3(x, y + 0.1, z), health: role.maxHealth)
                e.home = e.position
                entities.append(e)
            }
        }
    }

    private func surfaceY(x: Float, z: Float) -> Float {
        Float(world.highestSolidY(x: Int(floor(x)), z: Int(floor(z))))
    }

    private func spawnNearbyCreatures(dt: Float) {
        guard mode != .peaceful else { return }
        spawnTimer -= dt
        guard spawnTimer <= 0 else { return }
        spawnTimer = 2.5
        let hostiles = entities.filter { $0.kind.isHostile && !$0.kind.isBoss }.count
        if hostiles >= lightLimit { return }
        let spawnAllowed = isNight || weather == .fog || weather == .lumenStorm
        guard spawnAllowed || world.light(Int(player.position.x), Int(player.position.y + 1), Int(player.position.z)).block > 0 else { return }
        if activeBossID != nil { return }
        let biome = world.generator.biome(at: Int(player.position.x), z: Int(player.position.z))
        var kinds: [EntityKind] = [.hollowling, .hollowling]
        switch biome {
        case .mistfen: kinds += [.mirejaw, .hollowling]
        case .glassDunes: kinds += [.glassStalker]
        case .frostspine: kinds += [.rimewight]
        case .cinderReach: kinds += [.cinderOx]
        default: break
        }
        if Int(player.position.y) < 50 { kinds += [.shardback, .shardback, .hollowling] }
        let kind = kinds.randomElement()!
        if kind == .gloomMoth { return }
        let angle = Float.random(in: 0..<(2 * .pi))
        let dist = Float.random(in: 24...38)
        let x = player.position.x + cos(angle) * dist, z = player.position.z + sin(angle) * dist
        guard exploredChunks.contains("\(floorDiv(Int(x), 32)),\(floorDiv(Int(z), 32))") else { return }
        let y = surfaceY(x: x, z: z)
        if y <= Float(TerrainGenerator.seaLevel) + 0.2 && kind != .mirejaw { return }
        let light = world.light(Int(x), Int(y) + 1, Int(z))
        if light.block > 4 && light.sky > 6 { return }
        var e = GameEntity(kind: kind, position: SIMD3(x, y + 0.1, z), health: kind.maxHealth)
        e.state = .wander
        e.home = e.position
        entities.append(e)
    }

    private func updateEntities(dt: Float) {
        spawnNearbyCreatures(dt: dt)
        let playerPos = player.position
        let maxEntities = lightLimit + 14
        if entities.count > maxEntities {
            // Remove far normal creatures first.
            entities.sort { simd_distance($0.position, playerPos) < simd_distance($1.position, playerPos) }
            entities.removeLast(entities.count - maxEntities)
        }
        var spawned: [GameEntity] = []
        for i in entities.indices {
            var e = entities[i]
            if e.hurtFlash > 0 { e.hurtFlash = max(0, e.hurtFlash - dt) }
            let toPlayer = playerPos - e.position
            let dist = simd_distance(toPlayer, SIMD3(0, 0, 0))
            switch e.kind {
            case .soulLantern:
                continue
            case .trader, .smith, .farmer, .mapmaker:
                // Villagers stay near their home and turn toward a nearby player.
                if dist < 5 { e.yaw = atan2(toPlayer.x, -toPlayer.z) }
                wander(&e, dt: dt, range: 1.5, speed: 0.6)
            case .lanternfly:
                // Lanternflies circle the player at night and give a little light.
                if dist > 6 || dist < 1.2 {
                    let dir = simd_normalize(SIMD3(toPlayer.x, 0, toPlayer.z) + SIMD3(0.01, 0, 0))
                    e.velocity.x += dir.x * 2.5 * dt
                    e.velocity.z += dir.z * 2.5 * dt
                } else {
                    e.velocity.x *= 0.96; e.velocity.z *= 0.96
                }
                e.velocity.y = sin(elapsed * 2 + Float(e.variant)) * 0.4
                let next = e.position + e.velocity * dt
                let ground = surfaceY(x: next.x, z: next.z)
                if next.y > ground + 1.5 || next.y < ground + 0.8 { e.velocity.y = abs(e.velocity.y) }
                e.position = SIMD3(next.x, clamp(next.y, ground + 0.8, ground + 3.2), next.z)
                e.yaw = elapsed * 1.5
            case .puffram, .mosshog, .duneSkipper, .glimmerfish:
                wander(&e, dt: dt, range: 5, speed: 1.2)
            default:
                if e.kind.isBoss {
                    if e.id == activeBossID { updateBoss(&e, dt: dt, playerPos: playerPos, dist: dist); }
                    else { e.state = .idle }
                    entities[i] = e
                    continue
                }
                let hostile = e.kind.isHostile && mode != .peaceful
                if hostile {
                    updateHostile(&e, dt: dt, playerPos: playerPos, dist: dist, spawned: &spawned)
                } else {
                    wander(&e, dt: dt, range: 6, speed: 1.0)
                }
            }
            // Keep grounded normal creatures from sinking through the world. Flying lanternflies
            // were already clamped above; skip the extra ground scan for them.
            if e.kind != .lanternfly && (!e.kind.isHostile || !e.kind.isBoss) {
                let ground = surfaceY(x: e.position.x, z: e.position.z)
                if e.position.y < ground { e.position.y = ground; e.velocity.y = 0 }
            }
            entities[i] = e
        }
        entities.removeAll { $0.isDead }
        entities.append(contentsOf: spawned)
        // Lingering weather: gloom moths attack torches near the player at night.
        if isNight && mode != .peaceful && Int(elapsed) % 14 == 0 && entities.filter({ $0.kind == .gloomMoth }).count < 2 {
            let x = player.position.x + Float.random(in: -18...18), z = player.position.z + Float.random(in: -18...18)
            var moth = GameEntity(kind: .gloomMoth, position: SIMD3(x, surfaceY(x: x, z: z) + 5, z), health: EntityKind.gloomMoth.maxHealth)
            moth.state = .chase
            entities.append(moth)
        }
    }

    private func gridPath(from: SIMD3<Float>, to: SIMD3<Float>, maxNodes: Int = 220) -> [SIMD3<Float>] {
        let start = Position(Int(floor(from.x)), Int(floor(from.y + 0.5)), Int(floor(from.z)))
        let goal = Position(Int(floor(to.x)), Int(floor(to.y + 0.5)), Int(floor(to.z)))
        func walkable(_ x: Int, _ y: Int, _ z: Int) -> Bool {
            if !world.isSolid(x, y - 1, z) { return false }
            if world.isSolid(x, y, z) || world.isSolid(x, y + 1, z) { return false }
            return true
        }
        struct Node { let p: Position; let g: Int; let f: Int }
        var open: [Node] = [Node(p: start, g: 0, f: abs(start.x - goal.x) + abs(start.y - goal.y) + abs(start.z - goal.z))]
        var came: [Position: Position] = [:]
        var cost: [Position: Int] = [start: 0]
        var count = 0
        while !open.isEmpty && count < maxNodes {
            count += 1
            var bi = 0
            for j in 1..<open.count where open[j].f < open[bi].f { bi = j }
            let cur = open.remove(at: bi)
            if abs(cur.p.x - goal.x) + abs(cur.p.z - goal.z) <= 1 { 
                // Reconstruct.
                var pts: [Position] = [cur.p]
                var c = cur.p
                while let prev = came[c] { pts.append(prev); c = prev }
                pts.reverse()
                return pts.dropFirst().map { SIMD3(Float($0.x) + 0.5, Float($0.y), Float($0.z) + 0.5) }
            }
            for (dx, dz) in [(1, 0), (-1, 0), (0, 1), (0, -1)] {
                let nx = cur.p.x + dx, nz = cur.p.z + dz
                var ny = cur.p.y
                if !walkable(nx, ny, nz) {
                    if walkable(nx, ny + 1, nz) { ny += 1 }
                    else if walkable(nx, ny - 1, nz) { ny -= 1 }
                    else { continue }
                }
                let np = Position(nx, ny, nz)
                let ng = cur.g + 1 + abs(ny - cur.p.y)
                if let old = cost[np], old <= ng { continue }
                cost[np] = ng
                came[np] = cur.p
                let h = abs(nx - goal.x) + abs(ny - goal.y) + abs(nz - goal.z)
                open.append(Node(p: np, g: ng, f: ng + h))
            }
        }
        return []
    }

    private func updateHostile(_ e: inout GameEntity, dt: Float, playerPos: SIMD3<Float>, dist: Float, spawned: inout [GameEntity]) {
        e.attackTimer -= dt
        e.stateTimer -= dt
        e.pathTimer -= dt
        let def = e.kind
        // Hollowlings fear torches and lantern light.
        let playerLight = world.light(Int(playerPos.x), Int(playerPos.y + 1), Int(playerPos.z))
        let scared = def == .hollowling && ((playerLight.block >= 8 && dist < 9) || (player.inventoryLightLevel(inventory) >= 10 && dist < 5))
        if scared && def != .mirejaw {
            e.state = .flee
            let away = simd_normalize(SIMD3(e.position.x - playerPos.x, 0, e.position.z - playerPos.z) + SIMD3(0.01, 0, 0))
            e.position.x += away.x * 4.2 * dt
            e.position.z += away.z * 4.2 * dt
            e.yaw = atan2(away.x, -away.z)
            return
        }
        if dist > 36 { e.state = .idle; return }
        // Only promote calm states. Forcing chase here also overwrote windup/attack every
        // frame, so melee creatures reset their wind-up and never landed a hit.
        if dist < 22 && (e.state == .idle || e.state == .wander || e.state == .flee || e.state == .notice) {
            e.state = .chase
        }
        switch e.state {
        case .idle, .wander:
            wander(&e, dt: dt, range: 6, speed: 1.1)
            if dist < 16 { e.state = .chase; e.stateTimer = 0 }
        case .notice:
            e.yaw = atan2(playerPos.x - e.position.x, -(playerPos.z - e.position.z))
            if e.stateTimer <= 0 { e.state = .chase }
        case .chase:
            let speed: Float = def == .glassStalker ? 4.0 : (def == .mirejaw ? 3.2 : (def == .hollowling ? 3.5 : (def == .cinderOx ? 3.0 : 2.6)))
            if e.pathTimer <= 0 {
                e.pathTimer = 0.9
                e.path = gridPath(from: e.position, to: playerPos)
                if e.path.isEmpty { e.path = [playerPos] }
            }
            if let waypoint = e.path.first {
                let delta = waypoint - e.position
                let flat = SIMD3(delta.x, 0, delta.z)
                if simd_length(flat) < 0.35 { e.path.removeFirst() }
                else {
                    let dir = simd_normalize(flat)
                    let step = dir * speed * dt
                    let nx = e.position.x + step.x, nz = e.position.z + step.z
                    let ny = surfaceY(x: nx, z: nz)
                    if abs(ny - e.position.y) <= 1.2 {
                        e.position.x = nx; e.position.z = nz
                        e.position.y += (ny - e.position.y) * min(1, dt * 10)
                    } else { e.pathTimer = 0 }
                    e.yaw = atan2(dir.x, -dir.z)
                }
            }
            // Attack when close enough.
            let reach: Float = def == .cinderOx ? 3.0 : 2.2
            if dist <= reach && e.attackTimer <= 0 {
                e.state = .windup
                e.stateTimer = def == .cinderOx ? 0.8 : 0.35
                subtitle("\(def.title) winds up!")
            }
            // Gloom moths snuff torches near the player.
            if def == .gloomMoth, e.attackTimer <= 1.0 {
                snuffNearbyTorch(around: e.position)
                e.attackTimer = 4
            }
        case .windup:
            e.yaw = atan2(playerPos.x - e.position.x, -(playerPos.z - e.position.z))
            if e.stateTimer <= 0 {
                e.state = .attack
                if dist <= (def == .cinderOx ? 3.8 : 3.0) || def == .rimewight || def == .gloomMoth {
                    if def == .rimewight && dist > 3 {
                        damagePlayer(def.hostileDamage, source: "rime bolt")
                        player.slowTimer = 3
                    } else if dist <= 3.8 || def != .rimewight {
                        damagePlayer(def.hostileDamage, source: def.title.lowercased())
                    }
                }
                if def == .cinderOx && dist < 3.5 {
                    let bx = Int(playerPos.x), by = Int(playerPos.y), bz = Int(playerPos.z)
                    for (dx, dy, dz) in [(1,0,0),(-1,0,0),(0,0,1),(0,0,-1)] {
                        let d = BlockCatalog.shared[world.block(bx + dx, by + dy, bz + dz)]
                        if d.hardness >= 0 && d.hardness <= 0.8 && d.shape == .cube { world.setBlock(bx + dx, by + dy, bz + dz, B.air) }
                    }
                }
                e.attackTimer = def == .cinderOx ? 2.6 : 1.5
            }
        case .attack:
            if e.stateTimer <= 0 { e.state = .chase }
        case .flee:
            if dist > 14 { e.state = .wander }
        }
        if def == .gloomMoth {
            // Fly toward the player at a fixed height.
            let target = playerPos + SIMD3(0, 3.0, 0)
            let dir = simd_normalize(target - e.position + SIMD3(0.01, 0, 0))
            e.position += dir * 2.8 * dt
            e.yaw = atan2(dir.x, -dir.z)
        }
        // Mirejaws that die split off a pair of small ones in the Fen Mother fight.
        _ = spawned
    }

    private func snuffNearbyTorch(around p: SIMD3<Float>) {
        let bx = Int(p.x), by = Int(p.y), bz = Int(p.z)
        for dx in -7...7 { for dy in -4...4 { for dz in -7...7 {
            let wx = bx + dx, wy = by + dy, wz = bz + dz
            if world.block(wx, wy, wz) == B.torch {
                world.setBlock(wx, wy, wz, B.air)
                pushEvent("snuff:\(wx):\(wy):\(wz)")
                subtitle("A Gloom Moth snuffed a torch.")
                return
            }
        } } }
    }

    private func wander(_ e: inout GameEntity, dt: Float, range: Float, speed: Float) {
        e.stateTimer -= dt
        if e.stateTimer <= 0 {
            e.stateTimer = Float.random(in: 2...5)
            let home = e.home ?? e.position
            e.target = Position(Int(home.x + Float.random(in: -range...range)), Int(home.y), Int(home.z + Float.random(in: -range...range)))
        }
        if let t = e.target {
            let target = SIMD3(Float(t.x) + 0.5, e.position.y, Float(t.z) + 0.5)
            let delta = target - e.position
            let flat = SIMD3(delta.x, 0, delta.z)
            if simd_length(flat) > 0.4 {
                let dir = simd_normalize(flat)
                let nx = e.position.x + dir.x * speed * dt, nz = e.position.z + dir.z * speed * dt
                let ny = surfaceY(x: nx, z: nz)
                if abs(ny - e.position.y) <= 1.05 {
                    e.position.x = nx; e.position.z = nz
                    e.position.y += (ny - e.position.y) * min(1, dt * 8)
                } else { e.target = nil }
                e.yaw = atan2(dir.x, -dir.z)
            }
        }
    }

    // MARK: Bosses

    public func arenaSite(for blockPos: Position) -> SpecialSite? {
        world.sites.first { $0.kind == .arena && abs($0.x - blockPos.x) <= 20 && abs($0.z - blockPos.z) <= 20 && abs($0.y - blockPos.y) <= 12 }
    }

    private func useBeacon(at pos: Position) {
        guard let site = arenaSite(for: pos) else {
            toast("This beacon is not on a boss arena.")
            return
        }
        if bossStates[site.index] == true { toast("This beacon already burns brightly."); return }
        if activeBossID != nil { toast("A boss already stalks this arena."); return }
        if site.index == 6 {
            let others = [2, 3, 4, 5]
            guard others.allSatisfy({ bossStates[$0] == true }) else {
                toast("The Unlit cannot wake until the four great beacons burn. (\(others.filter { bossStates[$0] == true }.count)/4)")
                return
            }
        }
        startBoss(siteIndex: site.index)
    }

    public func startBoss(siteIndex: Int) {
        guard let site = world.arenaSite(index: siteIndex), bossStates[siteIndex] != true else { return }
        let kinds: [Int: EntityKind] = [2: .fenMother, 3: .glassColossus, 4: .frostChoir, 5: .hollowKing, 6: .theUnlit]
        guard let kind = kinds[siteIndex] else { return }
        // Remove any leftover boss and clear lamps for the Hollow King.
        entities.removeAll { $0.kind.isBoss }
        var boss = GameEntity(kind: kind, position: SIMD3(Float(site.x) + 0.5, Float(site.y) + 1.1, Float(site.z) + 0.5), health: kind.maxHealth)
        boss.state = .notice
        boss.stateTimer = 1.2
        if kind == .hollowKing {
            boss.vulnerable = false
            extinguishArenaLamps(site)
            toast("The Hollow King snuffs the lamps! Relight them with a torch or lantern.")
        }
        entities.append(boss)
        activeBossID = boss.id
        toast("\(kind.title) awakens!")
        subtitle("A low rumble shakes the arena.")
        pushEvent("bossStart:\(siteIndex)")
        achievements.insert("firstBossEngaged")
    }

    private func extinguishArenaLamps(_ site: SpecialSite) {
        bossLampPositions.removeAll()
        let r = site.radius
        for angleStep in 0..<12 {
            let a = Double(angleStep) / 12.0 * 2 * .pi
            let x = site.x + Int((cos(a) * Double(r - 1)).rounded())
            let z = site.z + Int((sin(a) * Double(r - 1)).rounded())
            if world.block(x, site.y + 6, z) == B.lumenLamp {
                world.setBlock(x, site.y + 6, z, B.air)
                bossLampPositions.append(Position(x, site.y + 6, z))
            }
        }
    }

    /// Player uses a torch/lantern near the arena to relight the Hollow King's lamps.
    public func tryRelightBossLamps() -> Bool {
        guard let site = arenaSite(for: Position(Int(player.position.x), Int(player.position.y), Int(player.position.z))), site.index == 5, bossStates[5] != true else { return false }
        let remaining = bossLampPositions.filter { world.block(at: $0) == B.air }
        guard !remaining.isEmpty else { return false }
        guard inventory.count(of: "block:torch") > 0 || inventory.count(of: "block:lantern") > 0 else {
            toast("You need a torch or lantern item to relight the lamps.")
            return false
        }
        if inventory.count(of: "block:torch") > 0 { _ = inventory.consume("block:torch", count: 1) } else { _ = inventory.consume("block:lantern", count: 1) }
        for p in remaining.prefix(3) { world.setBlock(p.x, p.y, p.z, B.lumenLamp) }
        let stillOut = bossLampPositions.filter { world.block(at: $0) == B.air }.count
        if stillOut == 0 {
            if let i = entities.firstIndex(where: { $0.id == activeBossID }) {
                entities[i].vulnerable = true
                entities[i].state = .chase
                toast("The lamps blaze again. The Hollow King is vulnerable!")
            }
        } else { toast("Lamps relit. \(stillOut) still dark.") }
        return true
    }

    private func updateBoss(_ e: inout GameEntity, dt: Float, playerPos: SIMD3<Float>, dist: Float) {
        guard let site = activeBossID == e.id ? e.kind.bossSiteIndex.flatMap({ world.arenaSite(index: $0) }) : nil else { return }
        let arenaCenter = SIMD3(Float(site.x) + 0.5, Float(site.y) + 1.0, Float(site.z) + 0.5)
        let expectedPhase = e.health > e.maxHealth * 0.66 ? 1 : (e.health > e.maxHealth * 0.33 ? 2 : 3)
        if expectedPhase != e.bossPhase {
            e.bossPhase = expectedPhase
            e.stateTimer = 1.0
            let extra = e.kind == .theUnlit && e.bossPhase == 3
            toast("\(e.kind.title): phase \(e.bossPhase)\(extra ? " — darkness falls. Your lantern is your only light!" : "")")
            subtitle("The boss changes its attack.")
            if e.kind == .fenMother { floodArena(site) }
            if e.kind == .theUnlit && e.bossPhase == 3 {
                // Relight boss lamps again as an extra vulnerability mechanic? Keep simple: final phase is a damage race.
            }
        }
        // Leash reset if the player leaves.
        if dist > 32 {
            toast("You left the arena. \(e.kind.title) returns to slumber.")
            e.isDead = true
            e.health = 0
            activeBossID = nil
            return
        }
        if e.state == .notice {
            e.yaw = atan2(playerPos.x - e.position.x, -(playerPos.z - e.position.z))
            e.stateTimer -= dt
            if e.stateTimer <= 0 { e.state = .chase }
            return
        }
        e.attackTimer -= dt
        e.stateTimer -= dt
        e.yaw = atan2(playerPos.x - e.position.x, -(playerPos.z - e.position.z))
        // Float smoothly toward a good distance while chasing, except Fen Mother who lunges.
        if dist > 4 {
            let dir = simd_normalize(SIMD3(playerPos.x - e.position.x, 0, playerPos.z - e.position.z) + SIMD3(0.01, 0, 0))
            let speed: Float = e.kind == .fenMother ? 2.6 : (e.kind == .glassStalker ? 2.4 : 2.2)
            e.position += dir * speed * dt
        }
        e.position.y = min(e.position.y + (arenaCenter.y + 0.7 - e.position.y) * min(1, dt * 4), arenaCenter.y + 2.0)
        if e.attackTimer <= 0 {
            e.state = .windup
            e.attackTimer = Float.random(in: 2.1...3.2) - Float(e.bossPhase) * 0.25
            e.stateTimer = 0.9
            subtitle("\(e.kind.title) prepares an attack!")
        } else if e.state == .windup && e.stateTimer <= 0 {
            e.state = .attack
            performBossAttack(e, site: site, dist: dist, playerPos: playerPos)
        } else if e.state == .attack && e.stateTimer <= -0.3 {
            e.state = .chase
        }
    }

    private func performBossAttack(_ e: GameEntity, site: SpecialSite, dist: Float, playerPos: SIMD3<Float>) {
        let phases = e.bossPhase
        let f = e.kind
        func hit(_ base: Float, range: Float) {
            if dist <= range { damagePlayer(base * Float(phases), source: f.title.lowercased()) }
            else if dist <= range + 4 { pushEvent("bossRanged") }
        }
        switch f {
        case .fenMother:
            if phases == 1 || dist < 6 { hit(f.hostileDamage, range: 6.5) }
            if phases >= 2 { spawnAdds(.mirejaw, count: phases, around: e.position) }
        case .glassColossus:
            if phases == 1 { hit(f.hostileDamage, range: 6.5) }
            else { hit(f.hostileDamage * 0.7, range: 6.0); pushEvent("bossShards") }
        case .frostChoir:
            hit(f.hostileDamage, range: 8.0)
            player.slowTimer = 3
            if phases == 3 { spawnAdds(.rimewight, count: 1, around: e.position) }
        case .hollowKing:
            if phases == 1 { hit(f.hostileDamage, range: 6.5) }
            else if phases == 2 { hit(f.hostileDamage * 0.8, range: 6.0); extinguishArenaLamps(site); if let i = entities.firstIndex(where: { $0.id == e.id }) { entities[i].vulnerable = false } }
            else { hit(f.hostileDamage, range: 7.0); spawnAdds(.hollowling, count: 2, around: e.position) }
        case .theUnlit:
            if phases == 1 { hit(f.hostileDamage * 0.8, range: 7.0); spawnAdds(.mirejaw, count: 1, around: e.position) }
            else if phases == 2 { hit(f.hostileDamage * 0.8, range: 7.0); pushEvent("bossShards"); player.slowTimer = 2 }
            else { hit(f.hostileDamage, range: 8.0); extinguishArenaLamps(site); if let i = entities.firstIndex(where: { $0.id == e.id }) { entities[i].vulnerable = false }; toast("The Unlit devours the light. Relight the lamps!") }
        default: break
        }
        pushEvent("bossAttack")
        achievements.insert("bossAttacked")
    }

    private func spawnAdds(_ kind: EntityKind, count: Int, around p: SIMD3<Float>) {
        let cap = lightLimit
        let current = entities.filter { $0.kind.isHostile && !$0.kind.isBoss }.count
        guard current < cap else { return }
        for i in 0..<min(count, cap - current) {
            let a = Float(i) * 2.1 + Float.random(in: 0..<1)
            let pos = p + SIMD3(cos(a) * 3.0, 0, sin(a) * 3.0)
            let y = surfaceY(x: pos.x, z: pos.z)
            var add = GameEntity(kind: kind, position: SIMD3(pos.x, y + 0.1, pos.z), health: kind.maxHealth)
            add.state = .chase
            entities.append(add)
        }
    }

    private func floodArena(_ site: SpecialSite) {
        for dx in -site.radius...site.radius { for dz in -site.radius...site.radius {
            let d = hypot(Double(dx), Double(dz))
            if d > Double(site.radius) - 2 { continue }
            let pos = Position(site.x + dx, site.y + 1, site.z + dz)
            if world.block(at: pos) == B.air && Int.random(in: 0..<3) == 0 { world.setBlock(pos.x, pos.y, pos.z, B.water) }
        } }
    }

    private func litBeacons(_ index: Int) {
        // Visual change: replace the arena beacon's top with a lumen lamp and record completion.
        guard let site = world.arenaSite(index: index) else { return }
        for y in (site.y + 1)...(site.y + 2) {
            let p = Position(site.x, y, site.z)
            if world.block(at: p) == B.beacon { world.setBlock(p.x, p.y, p.z, B.lumenLamp) }
        }
    }

    // MARK: Farming

    private func updateFarming(dt: Float) {
        guard !farming.isEmpty else { return }
        var grown: [Position] = []
        for (pos, progress) in farming {
            let def = BlockCatalog.shared[world.block(at: pos)]
            guard let growTo = def.growTo, !growTo.isEmpty else {
                grown.append(pos); continue
            }
            // Water or rain speeds growth.
            let wet = weather == .rain || weather == .lumenStorm || world.block(pos.x + 1, pos.y - 1, pos.z) == B.water || world.block(pos.x - 1, pos.y - 1, pos.z) == B.water || world.block(pos.x, pos.y - 1, pos.z + 1) == B.water || world.block(pos.x, pos.y - 1, pos.z - 1) == B.water
            let next = progress + Double(dt) * (wet ? 1.6 : 1.0)
            if next >= 22.0 {
                world.setBlock(pos.x, pos.y, pos.z, BlockCatalog.shared.id(growTo))
                // Move the timer to the new stage position.
                grown.append(pos)
                if let nextDef = BlockCatalog.shared.byKey[growTo], nextDef.growTo?.isEmpty == false { farming[pos] = 0 } else { farming[pos] = nil }
            } else {
                farming[pos] = next
            }
        }
        for p in grown where BlockCatalog.shared[world.block(at: p)].growTo?.isEmpty != false { farming[p] = nil }
    }

    // MARK: Progression

    public var litBeaconCount: Int { (2...6).filter { bossStates[$0] == true }.count }

    public var questSteps: [QuestStep] {
        let logs = inventory.count(of: "block:umbrellawood_log") + inventory.count(of: "block:fenwillow_log") + inventory.count(of: "block:frostpine_log") + harvestedWood
        let hasTools = craftedTools >= 1 || inventory.count(of: "pick_slate") + inventory.count(of: "pick_copper") + inventory.count(of: "pick_iron") > 0
        let beacons13 = [2, 3, 4].filter { bossStates[$0] == true }.count
        return [
            QuestStep(id: 0, title: "Gather wood and build a shelter", detail: "Break logs. Place planks to make a roof for the night.", done: logs >= 6 && craftedTools >= 1),
            QuestStep(id: 1, title: "Craft slate and copper tools; survive the night", detail: "Mine slate and copper ore, smelt ingots at a forge, and craft better tools at a workbench.", done: hasTools && (achievements.contains("survivedNight") || mode == .creative)),
            QuestStep(id: 2, title: "Find a Tinkerfolk village", detail: "Look for stilt houses with lanterns. Trade and take quests.", done: visitedVillage),
            QuestStep(id: 3, title: "Mine iron and lumen; light beacons 1–3", detail: "Defeat the Fen Mother, Glass Colossus and Frost Choir at their arenas. Interact with each central beacon.", done: beacons13 >= 3),
            QuestStep(id: 4, title: "Reach Cinder Reach, craft voidglass, defeat The Unlit", detail: "Mine voidglass below y=16, smelt voidglass ingots, and defeat the Hollow King and The Unlit.", done: bossStates[6] == true),
        ]
    }

    public var hints: [String] {
        if !exploredChunks.isEmpty && inventory.totalItemCount <= 8 {
            return ["Break a tree log with your axe, then craft planks in the Crafting screen (hammer button).",
                    "Place a Workbench and a Torch before dusk. Hollowlings fear light.",
                    "The pond 24 blocks from spawn is a landmark. Coal lies in an outcrop nearby.",
                    "Open the Journal (map button) to see explored chunks and your next goal."]
        }
        if inventory.count(of: "copper_coin") > 0 {
            return ["Tinkerfolk trade for copper coins. Their village is on the trail from spawn.",
                    "Smelt ore at a Forge, not at a Kiln. Kilns bake glass, bricks, charcoal and meals.",
                    "A Soul Lantern holds your items where you fall. Return to it to recover them."]
        }
        return ["Light level 4 or lower lets hostile creatures spawn at night.",
                "Daggers deal double damage from behind. Shields block 70% during a timed guard.",
                "Lumen storms drop crystal shards. They are rare, so keep some shards for enchanting.",
                "The Unlit wakes only after the other four arenas are cleared."]
    }

    public var progressSummary: String {
        let done = questSteps.filter { $0.done }.count
        return "\(done)/\(questSteps.count) goals · \(litBeaconCount)/5 beacons"
    }

    private func updateProgression() {
        if isNight && achievements.contains("workbench") { achievements.insert("survivedNight") }
        if exploredChunks.count >= 9 { achievements.insert("explorer") }
        if inventory.totalItemCount > 0 && !achievements.contains("firstItem") { achievements.insert("firstItem") }
        if inventory.count(of: "copper_ingot") > 0 { achievements.insert("copper") }
        if inventory.count(of: "iron_ingot") > 0 { achievements.insert("iron") }
        if inventory.count(of: "voidglass_ingot") > 0 { achievements.insert("voidglass") }
    }
}

private extension PlayerState {
    func inventoryLightLevel(_ inventory: Inventory) -> Int {
        // Belt lantern gives 10; lumen staff or lantern items add their own glow when selected.
        let selected = inventory.selectedStack.definition
        if selected?.itemKey.hasPrefix("lumen_staff") == true { return 12 }
        if selected?.itemKey == "block:lantern" || selected?.itemKey == "block:torch" { return 13 }
        return lanternLight ? 10 : 0
    }
}

private extension ItemDefinition {
    var itemKey: String { key }
}

