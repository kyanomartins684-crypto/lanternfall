import Foundation
import simd

public struct LFInput {
    public var move: SIMD2<Float> = .zero     // x = strafe right, y = forward
    public var jump = false
    public var sneak = false
    public var sprint = false
    public var attackHeld = false
    public var placePressed = false
    public init() {}
}

public final class LFMob {
    public let def: LFMobDef
    public var pos: SIMD3<Float>
    public var home: SIMD3<Float>
    public var yaw: Float = 0
    public var health: Float
    public var state: String = "idle"
    public var stateTimer: Float = 0
    public var wanderTarget: SIMD3<Float>
    public var windup: Float = 0
    public var attackCooldown: Float = 0
    public var fleeTimer: Float = 0
    public var hurt: Float = 0
    public var walkPhase: Float = 0
    public var moving: Bool = false
    public var job: String = ""          // Tinkerfolk job: farmer, fisher, smith
    public var bossPhase = 0
    public var bossTimer: Float = 4
    /// Ranged mobs fire a projectile during attack windup instead of only biting.
    public var ranged: Bool { LFGame.rangedKeys.contains(def.key) }
    public var isBoss: Bool { def.category == "boss" }
    public init(def: LFMobDef, pos: SIMD3<Float>) {
        self.def = def
        self.pos = pos
        self.home = pos
        self.health = Float(def.health)
        self.wanderTarget = pos
    }
    public var center: SIMD3<Float> { pos + SIMD3(0, max(0.4, def.heightPx / 32), 0) }
}

/// A shot from a ranged mob or a boss; hurts the player on contact and breaks on solid blocks.
public struct LFProjectile {
    public var pos: SIMD3<Float>
    public var vel: SIMD3<Float>
    public var dmg: Float
    public var color: LFColor
    public var life: Float
}

public struct LFDropItem {
    public var key: String
    public var count: Int
    public var pos: SIMD3<Float>
    public var vel: SIMD3<Float>
    public var age: Float = 0
}

public struct LFToast: Equatable {
    public let text: String
    public var ttl: Float
}

public struct LFChaosChange: Codable { public var x: Int; public var y: Int; public var z: Int; public var key: String }
public struct LFSaveSlot: Codable { public var key: String; public var count: Int }

public struct LFSaveFile: Codable {
    public var version = 1
    public var seed: Int64
    public var avatar: LFAvatar
    public var slots: [LFSaveSlot]
    public var hotbarIndex: Int
    public var pos: [Float]
    public var yaw: Float
    public var pitch: Float
    public var health: Float
    public var hunger: Float
    public var air: Float
    public var dayTime: Float
    public var playTime: Float
    public var changes: [LFChaosChange]
    public var effects: [String: Float]
}

/// A small block-coloured cube that flies out of a broken block and fades (shrinks) away.
public struct LFBreakParticle: Sendable {
    public var pos: SIMD3<Float>
    public var vel: SIMD3<Float>
    public var color: LFColor
    public var age: Float
    public var life: Float
}

public final class LFGame {
    public static let maxHealth: Float = 100
    public static let maxHunger: Float = 100
    public static let maxStamina: Float = 100
    public static let drownSeconds: Float = 20
    public static let effectSeconds: Float = 180
    public static let playerHalf: Float = 0.3
    public static let playerHeight: Float = 1.8
    public static let eyeHeight: Float = 1.62
    public static let reach: Float = 7.0
    public static let maxMobs = 22

    public static let food: [String: Float] = [
        "bread": 5, "baked_potato": 5, "pumpkin_pie": 8, "dewmelon_slice": 2, "amberberry": 2, "apple": 4,
        "honey": 6, "sugar": 1, "egg": 2, "milk_flask": 6, "cheese": 5, "roast_meat": 8, "roast_fowl": 6,
        "cooked_glimmerfish": 6, "glow_eel": 3, "glowcap_stew": 10, "garden_stew": 10, "cookie": 2,
        "raw_meat": 2, "raw_fowl": 2, "glimmerfish": 1, "sunroot": 2, "potato": 1, "emberbeet": 1,
        "pumpkin": 2, "moonwheat": 1
    ]
    public static let potionEffects = ["swiftness_potion", "leaping_potion", "strength_potion", "night_sight_potion", "water_breath_potion", "fireward_potion", "stoneskin_potion", "feather_potion"]

    public let data = LFData.shared
    public let world: LFWorld
    public var avatar: LFAvatar
    public let seed: Int64

    // Player
    public var pos: SIMD3<Float> = .zero
    public var vel: SIMD3<Float> = .zero
    public var yaw: Float = 0
    public var pitch: Float = 0
    public var onGround = false
    public var inWater = false
    public var headInWater = false
    public var thirdPerson = true
    public var walkPhase: Float = 0
    public var moveAmount: Float = 0
    public var swing: Float = 0
    public var fallStartY: Float = 0
    public var wasOnGround = true

    // Inventory and survival
    /// 37 slots: 0..29 satchel bag (6x5), 30..36 quick belt (7).
    public var slots: [LFStack] = Array(repeating: .empty, count: 37)
    public var hotbarIndex = 0
    public var health: Float = LFGame.maxHealth
    public var hunger: Float = LFGame.maxHunger
    public var stamina: Float = LFGame.maxStamina
    public var air: Float = LFGame.drownSeconds
    public var effects: [String: Float] = [:]
    public var dead = false
    public var dayTime: Float = 0.35
    public var day = 1
    public var playTime: Float = 0
    public var particles: [LFBreakParticle] = []
    private var regenTimer: Float = 0
    private var starveTimer: Float = 0
    private var drownTimer: Float = 0
    private var staminaIdle: Float = 0

    // Actions
    public var target: LFRayHit?
    public var focusedMob: LFMob?
    public var mineProgress: Float = 0
    public var mineKey: String = ""
    public var attackCooldown: Float = 0
    private var lastPlace = false

    // Entities
    public var mobs: [LFMob] = []
    public var projectiles: [LFProjectile] = []
    /// Sound names queued by game events ("step", "break", "place", "hurt"); the app model plays them.
    public var pendingSounds: [String] = []
    private var stepSoundTimer: Float = 0
    public static let rangedKeys: Set<String> = ["rattlebone", "cinderling", "lumenling", "rimewarden", "aether_serpent"]
    public var drops: [LFDropItem] = []
    private var spawnTimer: Float = 0
    public var toasts: [LFToast] = []
    public var biomeKey: String = ""

    /// Chunks loaded around the player; the Settings panel changes this.
    public var renderRadius: Int = LFSettings.defaultRenderDistance

    // MARK: Setup

    public init(seed: Int64, avatar: LFAvatar, fresh: Bool = true) {
        self.seed = seed
        self.avatar = LFAvatar.clamped(avatar, LFData.shared.avatarPalette)
        self.world = LFWorld(seed: seed)
        if fresh {
            let sp = world.findSpawn()
            pos = sp + SIMD3(0, 0.05, 0)
            fallStartY = pos.y
            loadArea(center: sp, radius: 1)
            // Start with a small real starter kit so the recipe book can be tried at once.
            addItem("umbrellawood_log", 6)
            addItem("stick", 4)
            addItem("torch", 6)
            addItem("bread", 3)
            toast("New world, seed \(seed)")
        }
    }

    public func loadArea(center: SIMD3<Float>, radius: Int) {
        let cx = Int(floor(center.x)) >> 4; let cz = Int(floor(center.z)) >> 4
        for dx in -radius...radius {
            for dz in -radius...radius {
                world.ensureChunk(LFChunkCoord(x: cx + dx, z: cz + dz))
            }
        }
    }

    // MARK: Clock and daylight

    public var daylight: Float {
        let s = sin((dayTime - 0.25) * 2 * Float.pi)
        return min(max(0.5 + 0.5 * s * 1.6, 0.05), 1.0)
    }

    public var clockText: String {
        let total = Int(dayTime * 24 * 60) % (24 * 60)
        return String(format: "%02d:%02d", total / 60, total % 60)
    }

    public var currentBiome: LFBiome {
        return data.biome(world.biomeAt(Int(floor(pos.x)), Int(floor(pos.z))))
    }

    // MARK: Inventory

    public var selectedStack: LFStack {
        get { slots[30 + hotbarIndex] }
        set { slots[30 + hotbarIndex] = newValue }
    }
    public var selectedKey: String { selectedStack.isEmpty ? "" : selectedStack.key }
    public var hotbarSlots: [LFStack] { Array(slots[30..<37]) }
    public var bagSlots: [LFStack] { Array(slots[0..<30]) }

    public func count(_ key: String) -> Int {
        var n = 0
        for s in slots where s.key == key { n += s.count }
        return n
    }

    @discardableResult
    public func addItem(_ key: String, _ amount: Int) -> Int {
        guard data.isKnown(key), amount > 0 else { return amount }
        var left = amount
        let cap = data.stack(key)
        // Same order as the Godot version: belt slots (30..36) first, then the 30 bag slots.
        let order = Array(30..<37) + Array(0..<30)
        for i in order where slots[i].key == key && slots[i].count < cap {
            let take = min(cap - slots[i].count, left)
            slots[i].count += take
            left -= take
            if left == 0 { return 0 }
        }
        for i in order where slots[i].isEmpty {
            let take = min(cap, left)
            slots[i] = LFStack(key: key, count: take)
            left -= take
            if left == 0 { return 0 }
        }
        return left
    }

    @discardableResult
    public func removeItem(_ key: String, _ amount: Int) -> Bool {
        if count(key) < amount { return false }
        var left = amount
        for i in (0..<37).reversed() where slots[i].key == key {
            let take = min(slots[i].count, left)
            slots[i].count -= take
            left -= take
            if slots[i].count <= 0 { slots[i] = .empty }
            if left == 0 { break }
        }
        return true
    }

    // MARK: Realms

    public var realm: String { world.realm }

    /// Display name of the current realm from the shared data ("" in the overworld).
    public var realmName: String {
        guard !realm.isEmpty else { return "" }
        for rd in data.realms where (rd["key"] as? String) == realm { return rd["name"] as? String ?? realm }
        return realm
    }

    /// Nearest living boss within 48 blocks, shown in the boss health bar.
    public var activeBoss: LFMob? {
        var best: LFMob? = nil
        var bestDist: Float = 48
        for m in mobs where m.isBoss && m.health > 0 {
            let d = simd_distance(m.pos, pos)
            if d < bestDist { bestDist = d; best = m }
        }
        return best
    }
    public var overworldReturn: SIMD3<Float> = .zero

    /// Enters a realm ("lumen_deeps", "aether_sky") or returns to the overworld with "".
    /// A return portal core is placed next to the realm spawn, as in Godot `_change_realm`.
    public func enterRealm(_ name: String) {
        if name.isEmpty {
            world.enterRealm("")
            mobs.removeAll(); projectiles.removeAll(); drops.removeAll()
            pos = overworldReturn; vel = .zero; onGround = false
            return
        }
        overworldReturn = pos
        world.enterRealm(name)
        mobs.removeAll(); projectiles.removeAll(); drops.removeAll()
        pos = world.realmSpawn()
        vel = .zero; onGround = false
        let bx = Int(floor(pos.x)) + 2, by = Int(floor(pos.y)), bz = Int(floor(pos.z))
        world.setBlock(bx, by, bz, name == "lumen_deeps" ? "lumen_portal_core" : "aether_portal_core", record: false)
    }

    // MARK: Tinkerfolk trading

    public struct LFTrade: Sendable {
        public let give: String; public let giveN: Int; public let get: String; public let getN: Int
    }
    public static let tradeJobs = ["farmer", "fisher", "smith"]
    public static let tradeJobNames = ["farmer": "Farmer  (straw cape)", "fisher": "Fisher  (net sash)", "smith": "Smith  (leather bib)"]
    /// Barter tables, same entries as Godot `GState.TRADES`.
    public static let trades: [String: [LFTrade]] = [
        "farmer": [
            LFTrade(give: "moonwheat", giveN: 4, get: "bread", getN: 1),
            LFTrade(give: "apple", giveN: 3, get: "moonwheat", getN: 4),
            LFTrade(give: "emberbeet", giveN: 1, get: "meadow_seeds", getN: 2),
            LFTrade(give: "sunroot", giveN: 2, get: "honey", getN: 1),
        ],
        "fisher": [
            LFTrade(give: "glimmerfish", giveN: 2, get: "bread", getN: 1),
            LFTrade(give: "glow_eel", giveN: 1, get: "paper", getN: 2),
            LFTrade(give: "stick", giveN: 4, get: "fishing_rod", getN: 1),
            LFTrade(give: "glimmerfish", giveN: 3, get: "cheese", getN: 1),
        ],
        "smith": [
            LFTrade(give: "coal", giveN: 2, get: "copper_ingot", getN: 1),
            LFTrade(give: "raw_copper", giveN: 3, get: "copper_ingot", getN: 1),
            LFTrade(give: "raw_iron", giveN: 2, get: "iron_ingot", getN: 1),
            LFTrade(give: "copper_ingot", giveN: 3, get: "iron_ingot", getN: 1),
        ],
    ]

    /// Give the goods of a trade and take the goods it returns; no change when the player lacks the goods or bag space.
    @discardableResult
    public func trade(_ t: LFTrade) -> Bool {
        guard t.giveN > 0, t.getN > 0, data.isKnown(t.give), data.isKnown(t.get), count(t.give) >= t.giveN else { return false }
        let backup = slots
        removeItem(t.give, t.giveN)
        if addItem(t.get, t.getN) > 0 { slots = backup; return false }
        return true
    }

    /// Swaps two slots, or stacks them when they hold the same entry.
    public func moveSlot(_ a: Int, _ b: Int) {
        guard a != b, (0..<37).contains(a), (0..<37).contains(b) else { return }
        let sa = slots[a]; let sb = slots[b]
        if sa.isEmpty { slots[a] = sb; slots[b] = sa; return }
        if !sb.isEmpty && sb.key == sa.key {
            let cap = data.stack(sa.key)
            let take = min(cap - sb.count, sa.count)
            if take > 0 {
                slots[b].count += take
                slots[a].count -= take
                if slots[a].count <= 0 { slots[a] = .empty }
                return
            }
        }
        slots[a] = sb; slots[b] = sa
    }

    // MARK: Crafting, eating and potions

    public func craftableRecipes() -> [LFRecipe] { data.craftable(from: slots) }

    @discardableResult
    public func craft(_ r: LFRecipe) -> Bool {
        for inp in r.inputs where count(inp.item) < inp.count { return false }
        // Check that the output fits before removing the inputs.
        if data.stack(r.output) > 0 {
            var free = 0
            let cap = data.stack(r.output)
            for s in slots {
                if s.isEmpty { free += cap } else if s.key == r.output { free += cap - s.count }
            }
            if free < r.count { toast("Inventory full"); return false }
        }
        for inp in r.inputs { _ = removeItem(inp.item, inp.count) }
        let left = addItem(r.output, r.count)
        if left > 0 { spawnDrop(r.output, left, at: pos + SIMD3(0, 1.2, 0)) }
        let n = data.name(r.output)
        toast("Crafted \(r.count)x \(n)")
        return true
    }

    @discardableResult
    public func eat(_ key: String) -> Bool {
        guard let gain = LFGame.food[key], count(key) > 0, hunger < LFGame.maxHunger else { return false }
        _ = removeItem(key, 1)
        hunger = min(LFGame.maxHunger, hunger + gain)
        toast("Ate \(data.name(key))")
        return true
    }

    @discardableResult
    public func drink(_ key: String) -> Bool {
        guard count(key) > 0 else { return false }
        if key == "healing_potion" {
            _ = removeItem(key, 1)
            health = min(LFGame.maxHealth, health + 6)
            toast("Healing Potion  +6 health")
            return true
        }
        if LFGame.potionEffects.contains(key) {
            _ = removeItem(key, 1)
            effects[key.replacingOccurrences(of: "_potion", with: "")] = LFGame.effectSeconds
            toast(data.name(key))
            return true
        }
        if key == "stamina_tonic" {
            _ = removeItem(key, 1)
            stamina = LFGame.maxStamina
            effects["stamina_tonic"] = 120
            toast(data.name(key))
            return true
        }
        return false
    }

    /// Uses the selected slot: food, potion or tool with a right click (Godot: "use" button).
    @discardableResult
    public func useSelected() -> Bool {
        // Looking at a lever or a portal core uses the block first (same as Godot `action_use`).
        if let hit = world.raycast(origin: eye, dir: lookDir, maxDist: LFGame.reach) {
            let hitKey = data.blockKey(hit.id)
            if hitKey == "lever" {
                let on = world.toggleLever(hit.x, hit.y, hit.z)
                toast(on ? "Lever ON: lamps light through copper wire." : "Lever OFF.")
                return true
            }
            for rd in data.realms {
                if let portal = rd["portal"] as? String, portal == hitKey {
                    return usePortalCore(realmKey: rd["key"] as? String ?? "", unlockItem: rd["unlock_item"] as? String ?? "")
                }
            }
        }
        let key = selectedKey
        if key.isEmpty { return false }
        if LFGame.food[key] != nil { return eat(key) }
        if data.category(key) == "potion" { return drink(key) }
        return false
    }

    /// Using a portal core (raycast target): with the realm's sigil it enters the realm;
    /// inside a realm any core returns the player to the overworld spot.
    @discardableResult
    public func usePortalCore(realmKey: String, unlockItem: String) -> Bool {
        if !world.realm.isEmpty {
            enterRealm("")
            toast("Back in the overworld.")
            return true
        }
        if unlockItem.isEmpty || count(unlockItem) < 1 {
            toast("The core is dark. It needs the \(data.name(unlockItem)).")
            return false
        }
        removeItem(unlockItem, 1)
        enterRealm(realmKey)
        var rname = realmKey
        for rd in data.realms where (rd["key"] as? String) == realmKey { rname = rd["name"] as? String ?? realmKey }
        toast("Entered \(rname). Use the portal core to return.")
        return true
    }

    // MARK: Player helpers

    public var eye: SIMD3<Float> { pos + SIMD3(0, LFGame.eyeHeight, 0) }

    public var lookDir: SIMD3<Float> {
        let cp = cos(pitch)
        return SIMD3(-sin(yaw) * cp, sin(pitch), -cos(yaw) * cp)
    }

    public func selectedToolFactor(_ blockKey: String) -> Float {
        let need = data.block(blockKey)?.tool ?? "any"
        let hand = selectedKey
        if data.category(hand) == "tool" {
            let suffix = "_" + need
            if need == "any" || hand.hasSuffix(suffix) || (need.contains("pickaxe") && hand.hasSuffix("_pickaxe")) {
                let tier = Float(data.item(hand).flatMap { Int($0.tier ?? "1") ?? 1 } ?? 1)
                return 1.0 / (1.0 + 0.6 * tier)
            }
        }
        return 1.8
    }

    public func breakTime(_ blockKey: String) -> Float {
        let h = max(0.2, data.block(blockKey)?.hardness ?? 1)
        return h * selectedToolFactor(blockKey) * 0.45
    }

    public func toast(_ text: String) {
        toasts.append(LFToast(text: text, ttl: 3.0))
        if toasts.count > 4 { toasts.removeFirst(toasts.count - 4) }
    }

    // MARK: Spawning drops and mobs

    public func spawnDrop(_ key: String, _ amount: Int, at p: SIMD3<Float>) {
        guard data.isKnown(key) else { return }
        let v = SIMD3<Float>(Float.random(in: -1.6...1.6), Float.random(in: 2.0...3.6), Float.random(in: -1.6...1.6))
        drops.append(LFDropItem(key: key, count: amount, pos: p, vel: v))
    }

    /// Spawns a persistent boss with its data health and sigil drop (arenas, tests).
    @discardableResult
    public func spawnBoss(_ key: String, at p: SIMD3<Float>? = nil) -> LFMob? {
        guard let def = data.mob(key) else { return nil }
        let place = p ?? (pos + SIMD3(6, 0, 0))
        let m = spawnMob(def: def, at: place)
        m.state = "chase"
        mobs.append(m)
        return m
    }

    private func spawnMob(def: LFMobDef, at p: SIMD3<Float>) -> LFMob {
        let m = LFMob(def: def, pos: p)
        m.state = def.isHostile ? "wander" : "idle"
        m.stateTimer = Float.random(in: 1...4)
        if def.category == "trader" {
            let ix = abs(Int((p.x * 3).rounded())) + abs(Int((p.z * 5).rounded()))
            m.job = LFGame.tradeJobs[ix % LFGame.tradeJobs.count]
        }
        return m
    }

    private func trySpawnMob() {
        if mobs.count >= LFGame.maxMobs { return }
        let ang = Float.random(in: 0..<(2 * Float.pi))
        let dist = Float.random(in: 10...26)
        let wx = Int((pos.x + cos(ang) * dist).rounded())
        let wz = Int((pos.z + sin(ang) * dist).rounded())
        guard world.chunk(LFChunkCoord(x: wx >> 4, z: wz >> 4)) != nil else { return }
        let bkey = world.biomeAt(wx, wz)
        let b = data.biome(bkey)
        let h = world.heightAt(wx, wz)
        let night = daylight < 0.35
        var list: [String] = night ? b.hostile : b.passive
        if bkey == "tidewake_sea" || h < LFWorld.sea {
            if !b.water.isEmpty { list = b.water } else { return }
        }
        list = list.filter { k in
            guard let def = data.mob(k) else { return false }
            if def.category == "boss" { return false }
            return !def.isHostile || night
        }
        guard !list.isEmpty else { return }
        var pick = list[Int.random(in: 0..<list.count)]
        let weights = b.spawnWeights
        if !weights.isEmpty {
            var total = 0
            for k in list { total += max(0, weights[k] ?? 0) }
            if total > 0 {
                var r = Int.random(in: 0..<total)
                for k in list {
                    r -= max(0, weights[k] ?? 0)
                    if r < 0 { pick = k; break }
                }
            }
        }
        guard let def = data.mob(pick) else { return }
        var yy = Float(h + 1)
        if def.category == "fish" || def.key == "lumen_eel" {
            if h >= LFWorld.sea { return }
            yy = Float(LFWorld.sea) - 0.6
        }
        mobs.append(spawnMob(def: def, at: SIMD3(Float(wx) + 0.5, yy, Float(wz) + 0.5)))
    }

    // MARK: Frame update

    public func update(dt dt0: Float, input: LFInput) {
        let dt = min(max(dt0, 0), 0.1)
        if dead { return }
        playTime += dt
        // Clock: one full day is 20 minutes.
        dayTime += dt / 1200.0
        if dayTime >= 1 { dayTime -= 1; day += 1 }

        // Effects
        for (k, v) in effects {
            let nv = v - dt
            if nv <= 0 { effects.removeValue(forKey: k) } else { effects[k] = nv }
        }

        // Look already applied by the model; compute movement here.
        updateLook(dt)
        updateMovement(dt, input: input)
        // Footsteps while walking on the ground, and falling out of the Aether Sky.
        if onGround && moveAmount > 0.2 {
            stepSoundTimer -= dt
            if stepSoundTimer <= 0 {
                stepSoundTimer = input.sprint ? 0.30 : 0.42
                pendingSounds.append("step")
            }
        } else if stepSoundTimer > 0.12 {
            stepSoundTimer = 0.12
        }
        if world.realm == "aether_sky" && pos.y < 30 {
            pos = world.realmSpawn()
            vel = .zero
            damage(4)
            toast("You fell out of the sky.")
        }
        updateSurvival(dt, input: input)
        updateAction(dt, input: input)

        // Entities
        updateParticles(dt)
        updateDrops(dt)
        updateMobs(dt)
        spawnTimer -= dt
        if spawnTimer <= 0 { spawnTimer = 1.6; trySpawnMob() }
        if swing > 0 { swing = max(0, swing - dt) }
        for i in (0..<toasts.count).reversed() {
            toasts[i].ttl -= dt
            if toasts[i].ttl <= 0 { toasts.remove(at: i) }
        }
        biomeKey = currentBiome.key
    }

    public var horizontalSpeed: Float {
        let base: Float = input_sprint_active ? 5.6 : (input_sneak_active ? 1.3 : 4.3)
        return effects["swiftness"] != nil ? base * 1.2 : base
    }
    private var input_sprint_active = false
    private var input_sneak_active = false

    private func updateLook(_ dt: Float) {
        pitch = min(max(pitch, -1.45), 1.45)
    }

    private func updateMovement(_ dt: Float, input: LFInput) {
        let feetKey = world.getKey(Int(floor(pos.x)), Int(floor(pos.y + 0.4)), Int(floor(pos.z)))
        let waistKey = world.getKey(Int(floor(pos.x)), Int(floor(pos.y + 1.0)), Int(floor(pos.z)))
        inWater = (data.block(feetKey)?.liquid ?? false) || (data.block(waistKey)?.liquid ?? false)
        let eyeKey = world.getKey(Int(floor(pos.x)), Int(floor(pos.y + LFGame.eyeHeight)), Int(floor(pos.z)))
        headInWater = data.block(eyeKey)?.liquid ?? false

        let wantSprint = input.sprint && input.move.y > 0.1 && stamina > 0 && !input.sneak
        input_sprint_active = wantSprint
        input_sneak_active = input.sneak

        let speed: Float = inWater ? 2.2 : (wantSprint ? 5.6 : (input.sneak ? 1.3 : 4.3))
        let mult: Float = effects["swiftness"] != nil ? 1.2 : 1.0
        let fx = -sin(yaw); let fz = -cos(yaw)
        let rx = cos(yaw); let rz = -sin(yaw)
        var wish = SIMD3<Float>(fx * input.move.y + rx * input.move.x, 0, fz * input.move.y + rz * input.move.x)
        if simd_length(wish) > 1 { wish = simd_normalize(wish) }
        let targetVX = wish.x * speed * mult
        let targetVZ = wish.z * speed * mult
        let accel: Float = onGround ? 18 : 7
        vel.x += (targetVX - vel.x) * min(1, accel * dt)
        vel.z += (targetVZ - vel.z) * min(1, accel * dt)

        // Vertical
        if inWater {
            if input.jump { vel.y = 3.2 } else { vel.y = max(vel.y - 8 * dt, -3.0) }
            onGround = false
        } else {
            if input.jump && onGround {
                let base: Float = effects["leaping"] != nil ? 9.5 : 8.6
                vel.y = base
                onGround = false
            }
            vel.y -= 30 * dt
            if vel.y < -50 { vel.y = -50 }
        }

        // Sneak near an edge stops horizontal movement (same rule as the Godot player).
        var delta = SIMD3<Float>(vel.x * dt, vel.y * dt, vel.z * dt)
        if input.sneak && onGround && !inWater {
            let feet = pos + SIMD3(delta.x, 0, delta.z)
            if !hasGroundBelow(feet) { delta.x = 0; delta.z = 0; vel.x = 0; vel.z = 0 }
        }
        let beforeY = pos.y
        moveWithCollision(delta)

        // Ground state (a small probe just under the feet).
        let groundProbe = world.isSolid(Int(floor(pos.x + LFGame.playerHalf * 0.7)), Int(floor(pos.y - 0.06)), Int(floor(pos.z + LFGame.playerHalf * 0.7)))
            || world.isSolid(Int(floor(pos.x - LFGame.playerHalf * 0.7)), Int(floor(pos.y - 0.06)), Int(floor(pos.z - LFGame.playerHalf * 0.7)))
            || world.isSolid(Int(floor(pos.x + LFGame.playerHalf * 0.7)), Int(floor(pos.y - 0.06)), Int(floor(pos.z - LFGame.playerHalf * 0.7)))
            || world.isSolid(Int(floor(pos.x - LFGame.playerHalf * 0.7)), Int(floor(pos.y - 0.06)), Int(floor(pos.z + LFGame.playerHalf * 0.7)))
        onGround = groundProbe && vel.y <= 0.01 && !inWater

        // Fall tracking and fall damage.
        if onGround && !wasOnGround {
            let fall = fallStartY - pos.y
            if fall > 3.5 && !inWater {
                let dmg = (fall - 3.0).rounded()
                if dmg > 0 { damage(dmg, ignoreArmor: true); toast("Fall  -\(Int(dmg)) health") }
            }
            fallStartY = pos.y
        }
        if onGround { fallStartY = pos.y }
        else if pos.y > fallStartY { fallStartY = pos.y }
        if !onGround && beforeY < pos.y { fallStartY = max(fallStartY, pos.y) }
        wasOnGround = onGround

        let hspeed = sqrt(vel.x * vel.x + vel.z * vel.z)
        moveAmount = min(1, hspeed / 4.3)
        if hspeed > 0.2 { walkPhase += dt * hspeed * 2.2 }
    }

    private func hasGroundBelow(_ p: SIMD3<Float>) -> Bool {
        for dx in [-LFGame.playerHalf * 0.8, LFGame.playerHalf * 0.8] {
            for dz in [-LFGame.playerHalf * 0.8, LFGame.playerHalf * 0.8] {
                if world.isSolid(Int(floor(p.x + dx)), Int(floor(p.y - 0.1)), Int(floor(p.z + dz))) { return true }
            }
        }
        return false
    }

    private func boxesOverlapSolid(_ p: SIMD3<Float>) -> Bool {
        let minX = Int(floor(p.x - LFGame.playerHalf)); let maxX = Int(floor(p.x + LFGame.playerHalf))
        let minY = Int(floor(p.y)); let maxY = Int(floor(p.y + LFGame.playerHeight - 0.001))
        let minZ = Int(floor(p.z - LFGame.playerHalf)); let maxZ = Int(floor(p.z + LFGame.playerHalf))
        for bx in minX...maxX { for by in minY...maxY { for bz in minZ...maxZ {
            if world.isSolid(bx, by, bz) { return true }
        } } }
        return false
    }

    private func moveWithCollision(_ delta: SIMD3<Float>) {
        // Axis by axis; on a hit, step to the block face.
        let old = pos
        // Y
        var test = pos; test.y += delta.y
        if boxesOverlapSolid(test) {
            if delta.y < 0 {
                test.y = floor(pos.y + delta.y) + 1.0
                if boxesOverlapSolid(test) { test.y = old.y }
            } else {
                test.y = floor(pos.y + LFGame.playerHeight + delta.y) - LFGame.playerHeight - 0.001
                if boxesOverlapSolid(test) { test.y = old.y }
            }
            vel.y = 0
        }
        pos = test
        // X
        test = pos; test.x += delta.x
        if boxesOverlapSolid(test) {
            let half = LFGame.playerHalf
            test.x = delta.x > 0 ? floor(pos.x + half + delta.x) - half - 0.001 : floor(pos.x - half + delta.x) + 1 + half + 0.001
            if boxesOverlapSolid(test) { test.x = pos.x }
            vel.x = 0
        }
        pos = test
        // Z
        test = pos; test.z += delta.z
        if boxesOverlapSolid(test) {
            let half = LFGame.playerHalf
            test.z = delta.z > 0 ? floor(pos.z + half + delta.z) - half - 0.001 : floor(pos.z - half + delta.z) + 1 + half + 0.001
            if boxesOverlapSolid(test) { test.z = pos.z }
            vel.z = 0
        }
        pos = test
        // Never let the player leave the generated world area.
        if pos.y < -20 { pos = world.findSpawn() + SIMD3(0, 0.1, 0); vel = .zero }
    }

    // MARK: Survival

    public func damage(_ amount: Float, ignoreArmor: Bool = false) {
        if dead || amount <= 0 { return }
        var dmg = amount
        if !ignoreArmor {
            if effects["stoneskin"] != nil { dmg *= 0.4 }
        }
        health = max(0, health - dmg)
        pendingSounds.append("hurt")
        if health <= 0 { die() }
    }

    private func die() {
        dead = true
        toast("You fell. Press Respawn.")
    }

    public func respawn() {
        dead = false
        health = LFGame.maxHealth
        hunger = max(hunger, 60)
        stamina = LFGame.maxStamina
        air = LFGame.drownSeconds
        effects.removeAll()
        pos = world.findSpawn() + SIMD3(0, 0.1, 0)
        vel = .zero
        loadArea(center: pos, radius: 1)
    }

    private func updateSurvival(_ dt: Float, input: LFInput) {
        // Stamina
        if input_sprint_active {
            stamina = max(0, stamina - 8 * dt)
            staminaIdle = 0
        } else {
            staminaIdle += dt
            if staminaIdle >= 1 { stamina = min(LFGame.maxStamina, stamina + 12 * dt) }
        }
        // Hunger (1 point per 40 s; sprinting drains faster)
        var drain: Float = 1.0 / 40.0
        if input_sprint_active { drain += 2.0 }
        if effects["stamina_tonic"] == nil { hunger = max(0, hunger - drain * dt) }
        // Regen and starvation
        if hunger > 16 && health < LFGame.maxHealth && health > 0 {
            regenTimer += dt
            if regenTimer >= 4 { regenTimer -= 4; health = min(LFGame.maxHealth, health + 1) }
        } else { regenTimer = 0 }
        if hunger <= 0 && health > 1 {
            starveTimer += dt
            if starveTimer >= 4 { starveTimer -= 4; health = max(1, health - 1) }
        } else { starveTimer = 0 }
        // Drowning
        if headInWater && effects["water_breath"] == nil {
            air = max(0, air - dt)
            if air <= 0.0001 {
                drownTimer += dt
                if drownTimer >= 1 { drownTimer -= 1; damage(2, ignoreArmor: true) }
            }
        } else {
            air = LFGame.drownSeconds
            drownTimer = 0
        }
    }

    // MARK: Mining, placing, attacking

    private func updateAction(_ dt: Float, input: LFInput) {
        if attackCooldown > 0 { attackCooldown -= dt }
        target = world.raycast(origin: eye, dir: lookDir, maxDist: LFGame.reach)
        // Pick the mob in front of the player, within reach.
        var best: LFMob?
        var bestDist: Float = 3.8
        for m in mobs {
            let to = m.center - eye
            let d = simd_length(to)
            if d < bestDist && simd_dot(simd_normalize(to), lookDir) > 0.55 {
                best = m; bestDist = d
            }
        }
        focusedMob = best

        let placeEdge = input.placePressed && !lastPlace
        lastPlace = input.placePressed

        if placeEdge {
            if !useSelected() { tryPlace() }
            mineProgress = 0
            return
        }

        if input.attackHeld {
            if let m = focusedMob {
                mineProgress = 0
                if attackCooldown <= 0 { attack(m) }
                return
            }
            guard let hit = target else { mineProgress = 0; mineKey = ""; return }
            let key = data.blockKey(hit.id)
            if key != mineKey { mineKey = key; mineProgress = 0 }
            let t = breakTime(key)
            mineProgress += dt / max(0.05, t)
            swing = max(swing, 0.25)
            if mineProgress >= 1 {
                mineProgress = 0
                breakBlock(hit)
                mineKey = ""
            }
        } else {
            mineProgress = 0
            mineKey = ""
        }
    }

    private func breakBlock(_ hit: LFRayHit) {
        let key = data.blockKey(hit.id)
        guard let b = data.block(key) else { return }
        world.setBlock(hit.x, hit.y, hit.z, "")
        pendingSounds.append("break")
        // Liquids next to the hole flow in as a simple top fill (one block).
        let above = world.getKey(hit.x, hit.y + 1, hit.z)
        if data.block(above)?.liquid ?? false { world.setBlock(hit.x, hit.y, hit.z, above, record: false) }
        // Block break particles in the block's own colours.
        let pal = b.palette
        let cols = [pal.main, pal.light, pal.shadow, pal.main, pal.highlight, pal.deepShadow]
        for i in 0..<10 {
            let rx = Float.random(in: -0.5...0.5)
            let ry = Float.random(in: -0.5...0.5)
            let rz = Float.random(in: -0.5...0.5)
            particles.append(LFBreakParticle(
                pos: SIMD3(Float(hit.x) + 0.5 + rx * 0.6, Float(hit.y) + 0.5 + ry * 0.6, Float(hit.z) + 0.5 + rz * 0.6),
                vel: SIMD3(rx * 5.2, Float.random(in: 1.8...3.8), rz * 5.2),
                color: cols[i % cols.count], age: 0, life: Float.random(in: 0.5...0.75)))
        }
        if particles.count > 160 { particles.removeFirst(particles.count - 160) }
        for d in b.drops {
            if d.chance >= 1 || Float.random(in: 0...1) <= d.chance {
                spawnDrop(d.item, d.count, at: SIMD3(Float(hit.x) + 0.5, Float(hit.y) + 0.5, Float(hit.z) + 0.5))
            }
        }
        swing = 0.25
    }

    private func tryPlace() {
        guard let hit = target else { return }
        let key = selectedKey
        guard !key.isEmpty, let b = data.block(key) else { return }
        let px = hit.x + hit.nx; let py = hit.y + hit.ny; let pz = hit.z + hit.nz
        if py < 1 || py >= LFWorld.height { return }
        let existing = world.getID(px, py, pz)
        if existing != 0 && !(data.block(existing)?.liquid ?? false) && !(data.block(existing)?.key.hasPrefix("tall_grass") ?? false) { return }
        // Do not place inside the player.
        let minX = pos.x - LFGame.playerHalf; let maxX = pos.x + LFGame.playerHalf
        let minZ = pos.z - LFGame.playerHalf; let maxZ = pos.z + LFGame.playerHalf
        if Float(px + 1) > minX && Float(px) < maxX && Float(pz + 1) > minZ && Float(pz) < maxZ && Float(py + 1) > pos.y && Float(py) < pos.y + LFGame.playerHeight {
            if b.solid { return }
        }
        // Plants need soil below.
        if b.category == "plant" && !world.isSolid(px, py - 1, pz) { return }
        world.setBlock(px, py, pz, key)
        pendingSounds.append("place")
        if let idx = (0..<37).first(where: { slots[$0].key == key && slots[$0].count > 0 }) {
            slots[idx].count -= 1
            if slots[idx].count <= 0 { slots[idx] = .empty }
        }
        swing = 0.25
    }

    private func attack(_ m: LFMob) {
        let key = selectedKey
        var dmg: Float = 2
        if let it = data.item(key), it.category == "tool", key.hasSuffix("_sword") || key.hasSuffix("_axe") || key.hasSuffix("_spear") {
            dmg += (Float(it.tier ?? "1") ?? 1) * 1.5
        }
        if effects["strength"] != nil { dmg += 3 }
        attackCooldown = 0.35
        swing = 0.25
        m.health -= dmg
        m.hurt = 0.3
        toast("\(m.def.name)  \(max(0, Int(m.health)))/\(m.def.health)")
        if m.health <= 0 {
            for d in m.def.drops where d.chance >= 1 || Float.random(in: 0...1) <= d.chance {
                spawnDrop(d.item, d.count, at: m.center)
            }
            toast("Defeated \(m.def.name)")
            mobs.removeAll { $0 === m }
        } else if !m.def.isHostile {
            m.fleeTimer = 4
            m.state = "flee"
        } else {
            m.state = "chase"
        }
    }

    // MARK: Drops and mobs

    private func updateParticles(_ dt: Float) {
        if particles.isEmpty { return }
        for i in (0..<particles.count).reversed() {
            particles[i].age += dt
            particles[i].vel.y -= 14 * dt
            particles[i].pos += particles[i].vel * dt
            if particles[i].age >= particles[i].life { particles.remove(at: i) }
        }
    }

    private func updateDrops(_ dt: Float) {
        var i = drops.count - 1
        while i >= 0 {
            drops[i].age += dt
            drops[i].vel.y -= 18 * dt
            var p = drops[i].pos + drops[i].vel * dt
            // Land on the first solid block below.
            let gy = groundBelow(p)
            if let g = gy, p.y < g + 1.15 {
                p.y = g + 1.15
                drops[i].vel = SIMD3(drops[i].vel.x * 0.5, 0, drops[i].vel.z * 0.5)
            }
            drops[i].pos = p
            if drops[i].age > 0.4 {
                let d = simd_distance(p, pos + SIMD3(0, 0.9, 0))
                if d < 1.4 {
                    let left = addItem(drops[i].key, drops[i].count)
                    if left == 0 {
                        drops.remove(at: i)
                        i -= 1
                        continue
                    } else {
                        drops[i].count = left
                    }
                }
            }
            if drops[i].age > 300 { drops.remove(at: i) }
            i -= 1
        }
    }

    private func groundBelow(_ p: SIMD3<Float>) -> Float? {
        let bx = Int(floor(p.x)); let bz = Int(floor(p.z))
        let start = Int(floor(p.y + 1.2))
        for y in stride(from: start, through: max(0, start - 6), by: -1) {
            if world.isSolid(bx, y, bz) { return Float(y + 1) }
        }
        return nil
    }

    private func updateMobs(_ dt: Float) {
        let playerAlive = !dead
        let playerFeet = pos
        for m in mobs {
            if m.hurt > 0 { m.hurt -= dt }
            if m.attackCooldown > 0 { m.attackCooldown -= dt }
            let toPlayer = playerFeet - m.pos
            let dist = sqrt(toPlayer.x * toPlayer.x + toPlayer.z * toPlayer.z)
            let dy = abs(toPlayer.y)
            var moveDir = SIMD3<Float>.zero
            var speed = m.def.speed
            m.moving = false

            if m.def.isHostile {
                if playerAlive && dist < m.def.sightRange && dy < 8 {
                    m.state = "chase"
                } else if m.state == "chase" {
                    m.state = "return"
                }
            }

            switch m.state {
            case "chase":
                let chaseSpeed = speed
                let isRangedMob = m.ranged
                let rangedMax: Float = 13
                if dist > 1.25 && (!isRangedMob || dist > rangedMax * 0.75) {
                    moveDir = SIMD3(toPlayer.x, 0, toPlayer.z) / max(dist, 0.001)
                    if isRangedMob { moveDir *= 0.6 }
                    m.yaw = atan2(-moveDir.x, -moveDir.z)
                    m.moving = true
                } else {
                    m.yaw = atan2(-toPlayer.x, -toPlayer.z)
                }
                if m.windup > 0 {
                    m.windup -= dt
                    m.moving = false
                    if m.windup <= 0 {
                        if isRangedMob && dist >= 1.7 && dist <= rangedMax + 2.0 {
                            // Fire a projectile at the player's eye instead of biting.
                            let origin = m.center
                            let dir = (playerFeet + SIMD3(0, 1.1, 0)) - origin
                            let l = max(sqrt(dir.x * dir.x + dir.y * dir.y + dir.z * dir.z), 0.001)
                            projectiles.append(LFProjectile(pos: origin, vel: dir / l * 16, dmg: m.def.damage, color: LFGame.projectileColour(m.def.key), life: 4))
                        } else if dist < 2.3 && playerAlive {
                            let arm: Float = effects["stoneskin"] != nil ? 0.4 : 1.0
                            damage(m.def.damage * arm)
                            m.attackCooldown = 0.9
                        }
                    }
                } else if m.attackCooldown <= 0 && m.def.damage > 0 && (dist < 1.7 || (isRangedMob && dist <= rangedMax)) {
                    m.windup = (isRangedMob && dist >= 1.7) ? 0.45 : 0.35
                    if isRangedMob && dist >= 1.7 { m.attackCooldown = 1.6 }
                }
                speed = chaseSpeed
            case "flee":
                m.fleeTimer -= dt
                let away = SIMD3(-toPlayer.x, 0, -toPlayer.z)
                let len = max(sqrt(away.x * away.x + away.z * away.z), 0.001)
                moveDir = away / len
                m.yaw = atan2(-moveDir.x, -moveDir.z)
                m.moving = true
                speed = m.def.speed * 1.4
                if m.fleeTimer <= 0 { m.state = "wander"; m.stateTimer = 0 }
            case "wander", "return":
                m.stateTimer -= dt
                let target = m.state == "return" ? m.home : m.wanderTarget
                let to = SIMD3(target.x - m.pos.x, 0, target.z - m.pos.z)
                let d = sqrt(to.x * to.x + to.z * to.z)
                if d > 0.4 {
                    moveDir = to / d
                    m.yaw = atan2(-moveDir.x, -moveDir.z)
                    m.moving = true
                    speed = m.def.speed * 0.55
                }
                if m.stateTimer <= 0 {
                    if m.state == "return" || Float.random(in: 0...1) < 0.6 {
                        let a = Float.random(in: 0..<(2 * Float.pi))
                        let r = Float.random(in: 2...7)
                        m.wanderTarget = m.home + SIMD3(cos(a) * r, 0, sin(a) * r)
                        m.state = "wander"
                    } else {
                        m.state = "idle"
                    }
                    m.stateTimer = Float.random(in: 2...5)
                }
            default: // idle
                m.stateTimer -= dt
                if m.stateTimer <= 0 {
                    let a = Float.random(in: 0..<(2 * Float.pi))
                    let r = Float.random(in: 2...6)
                    m.wanderTarget = m.home + SIMD3(cos(a) * r, 0, sin(a) * r)
                    m.state = "wander"
                    m.stateTimer = Float.random(in: 3...6)
                }
            }

            // Boss phases and specials: faster and more frequent as health falls.
            if m.isBoss && playerAlive {
                let ratio = m.health / max(1, Float(m.def.health))
                let ph = ratio > 0.66 ? 0 : (ratio > 0.33 ? 1 : 2)
                if ph != m.bossPhase { m.bossPhase = ph; speed *= 1.15; m.bossTimer = 1.5 }
                if dist < 28 {
                    m.bossTimer -= dt
                    if m.bossTimer <= 0 {
                        m.bossTimer = 6.5 - Float(m.bossPhase) * 1.3
                        let arm: Float = effects["stoneskin"] != nil ? 0.4 : 1.0
                        if m.def.key == "rootwarden" {
                            m.bossTimer = 6.5 - Float(m.bossPhase) * 1.3
                            if dist < 7 { damage(m.def.damage * arm) }
                        } else {
                            let origin = m.center
                            let base = (playerFeet + SIMD3(0, 1.1, 0)) - origin
                            let a0 = atan2(base.z, base.x)
                            let flat = max(0.001, sqrt(base.x * base.x + base.z * base.z))
                            for k in [-1, 0, 1] as [Float] {
                                let a = a0 + k * 0.22
                                let dir = SIMD3<Float>(cos(a), base.y / flat, sin(a))
                                projectiles.append(LFProjectile(pos: origin, vel: dir * 13, dmg: m.def.damage * 0.6, color: LFGame.projectileColour(m.def.key), life: 4))
                            }
                        }
                    }
                }
            }

            if m.moving && !moveDir.x.isNaN {
                let nx = m.pos.x + moveDir.x * speed * dt
                let nz = m.pos.z + moveDir.z * speed * dt
                let isWater = m.def.category == "fish" || m.def.key == "lumen_eel"
                if isWater {
                    m.pos.x = nx; m.pos.z = nz
                    m.pos.y += sin(m.walkPhase * 0.7) * 0.15 * dt
                } else {
                    // Walk only on solid ground; stop at cliffs and water.
                    let probe = SIMD3(nx, m.pos.y + 0.2, nz)
                    if let g = groundBelow(probe), abs(g - (m.pos.y + 0.0)) < 1.3 || abs(g - m.pos.y) < 1.2 {
                        m.pos.x = nx; m.pos.z = nz
                        m.pos.y += (g - m.pos.y) * min(Float(1), dt * 10)
                        if !world.isLiquid(Int(floor(nx)), Int(floor(g + 0.5)), Int(floor(nz))) {
                            // ok
                        }
                    } else if m.state == "chase" {
                        m.pos.x = nx; m.pos.z = nz
                        if let g2 = groundBelow(SIMD3(nx, m.pos.y + 1.0, nz)) { m.pos.y = g2 }
                    }
                }
                m.walkPhase += dt * speed * 2.5
            } else if m.def.category == "ambient" || m.def.category == "fish" {
                m.walkPhase += dt * 2.0
            }
            // Despawn far away mobs so the list stays small.
            if simd_distance(m.pos, pos) > 70 { m.health = -1 }
        }
        mobs.removeAll { $0.health <= 0 }
        // Hostile projectiles fly toward where they were aimed and hurt the player on contact.
        if !projectiles.isEmpty {
            let eye = playerFeet + SIMD3<Float>(0, 1.0, 0)
            for i in stride(from: projectiles.count - 1, through: 0, by: -1) {
                projectiles[i].pos += projectiles[i].vel * dt
                projectiles[i].life -= dt
                let pp = projectiles[i].pos
                if projectiles[i].life <= 0 || world.isSolid(Int(floor(pp.x)), Int(floor(pp.y)), Int(floor(pp.z))) {
                    projectiles.remove(at: i); continue
                }
                if playerAlive && simd_distance(pp, eye) < 0.8 {
                    let arm: Float = effects["stoneskin"] != nil ? 0.4 : 1.0
                    damage(projectiles[i].dmg * arm)
                    projectiles.remove(at: i)
                }
            }
        }
    }

    /// Projectile colour per ranged mob key (same colours as Godot).
    public static func projectileColour(_ key: String) -> LFColor {
        switch key {
        case "cinderling": return LFColor(r: 1.0, g: 0.45, b: 0.12)
        case "lumenling": return LFColor(r: 0.55, g: 0.85, b: 1.0)
        case "rimewarden": return LFColor(r: 0.60, g: 0.90, b: 1.0)
        case "aether_serpent": return LFColor(r: 0.85, g: 0.70, b: 1.0)
        default: return LFColor(r: 0.92, g: 0.88, b: 0.75)
        }
    }

    // MARK: Save and load

    public static var saveURL: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first ?? URL(fileURLWithPath: NSTemporaryDirectory())
        let dir = base.appendingPathComponent("Lanternfall", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir.appendingPathComponent("save_newgame.json")
    }

    public static func hasSave() -> Bool {
        FileManager.default.fileExists(atPath: saveURL.path)
    }

    @discardableResult
    public func save() -> Bool {
        let file = LFSaveFile(seed: seed, avatar: avatar, slots: slots.map { LFSaveSlot(key: $0.key, count: $0.count) }, hotbarIndex: hotbarIndex,
                              pos: [pos.x, pos.y, pos.z], yaw: yaw, pitch: pitch, health: health, hunger: hunger, air: air, dayTime: dayTime, playTime: playTime,
                              changes: world.changes.map { LFChaosChange(x: $0.key.x, y: $0.key.y, z: $0.key.z, key: $0.value) }, effects: effects)
        guard let data = try? JSONEncoder().encode(file) else { return false }
        return (try? data.write(to: LFGame.saveURL, options: .atomic)) != nil
    }

    public static func loadSaved() -> LFGame? {
        guard let raw = try? Data(contentsOf: saveURL), let f = try? JSONDecoder().decode(LFSaveFile.self, from: raw) else { return nil }
        let g = LFGame(seed: f.seed, avatar: f.avatar, fresh: false)
        g.slots = (0..<37).map { i in i < f.slots.count ? LFStack(key: f.slots[i].key, count: f.slots[i].count) : .empty }
        g.hotbarIndex = min(max(0, f.hotbarIndex), 6)
        if f.pos.count == 3 { g.pos = SIMD3(f.pos[0], f.pos[1], f.pos[2]) } else { g.pos = g.world.findSpawn() }
        g.yaw = f.yaw; g.pitch = f.pitch
        g.health = f.health; g.hunger = f.hunger; g.air = f.air; g.dayTime = f.dayTime; g.playTime = f.playTime
        g.effects = f.effects
        g.loadArea(center: g.pos, radius: 1)
        g.world.applyChanges(f.changes.map { ($0.x, $0.y, $0.z, $0.key) })
        g.fallStartY = g.pos.y
        return g
    }
}
