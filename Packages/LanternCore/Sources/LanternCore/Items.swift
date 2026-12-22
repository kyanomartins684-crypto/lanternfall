import Foundation

public enum ItemKind: String, Codable, Sendable {
    case block, tool, weapon, armor, food, material, ammo, throwable, charm
}

public struct ItemDefinition: Codable, Hashable, Sendable {
    public let key: String
    public let name: String
    public let kind: ItemKind
    public var stack: Int
    public let texture: String
    public let toolKind: String?
    public let tier: Int?
    public let tierKey: String?
    public let durability: Int?
    public let speed: Double?
    public let damage: Double?
    public let attackSpeed: Double?
    public let weaponKind: String?
    public let armorSlot: String?
    public let armor: Double?
    public let setKey: String?
    public let hunger: Int?
    public let heal: Int?
    public let buff: String?
    public let buffText: String?
    public let block: String?

    enum CodingKeys: String, CodingKey {
        case key, name, kind, stack, texture, toolKind, tier, tierKey, durability, speed, damage
        case attackSpeed, weaponKind, armorSlot, armor, setKey, hunger, heal, buff, buffText, block
    }
}

private struct ItemFile: Decodable { let version: Int; let items: [ItemDefinition] }

public final class ItemCatalog: @unchecked Sendable {
    public static let shared = ItemCatalog()
    public let items: [String: ItemDefinition]
    public let ordered: [ItemDefinition]

    private init() {
        let url = Bundle.module.url(forResource: "items", withExtension: "json")!
        let data = try! Data(contentsOf: url)
        let file = try! JSONDecoder().decode(ItemFile.self, from: data)
        var all: [String: ItemDefinition] = [:]
        var list: [ItemDefinition] = []
        for item in file.items {
            all[item.key] = item
            list.append(item)
        }
        for block in BlockCatalog.shared.blocks where block.item {
            let key = "block:\(block.key)"
            let def = ItemDefinition(key: key, name: block.name, kind: .block, stack: 64,
                                     texture: block.primaryTextureKey, toolKind: nil, tier: nil,
                                     tierKey: nil, durability: nil, speed: nil, damage: nil,
                                     attackSpeed: nil, weaponKind: nil, armorSlot: nil, armor: nil,
                                     setKey: nil, hunger: nil, heal: nil, buff: nil, buffText: nil,
                                     block: block.key)
            all[key] = def
            list.append(def)
        }
        items = all
        ordered = list
    }

    public subscript(_ key: String) -> ItemDefinition? { items[key] }
    public func name(_ key: String) -> String { items[key]?.name ?? key }
}

public struct ItemStack: Codable, Hashable, Sendable {
    public let item: String
    public var count: Int
    public var durability: Int?

    public init(item: String, count: Int = 1, durability: Int? = nil) {
        self.item = item
        self.count = count
        self.durability = durability
    }

    public var definition: ItemDefinition? { ItemCatalog.shared[item] }
    public var maxStack: Int { definition?.stack ?? 64 }
    public var maxDurability: Int? { definition?.durability }
    public var displayName: String { definition?.name ?? item }

    public var isEmpty: Bool { count <= 0 || item.isEmpty }
    public static let empty = ItemStack(item: "", count: 0)
}

public enum ArmorSlot: String, Codable, CaseIterable, Sendable {
    case head, chest, legs, feet, charm
}

/// 8 quick slots followed by 32 backpack slots, plus four armor slots and one charm.
public struct Inventory: Codable, Equatable, Sendable {
    public var slots: [ItemStack]
    public var armor: [ItemStack]
    public var selected: Int

    public init() {
        slots = Array(repeating: .empty, count: 40)
        armor = Array(repeating: .empty, count: 5)
        selected = 0
    }

    public static let quickCount = 8
    public static let backpackCount = 32
    public static let totalSlots = 40

    public func count(of item: String) -> Int {
        slots.filter { $0.item == item }.reduce(0) { $0 + $1.count }
    }

    public var totalItemCount: Int {
        slots.filter { !$0.isEmpty }.count
    }

    @discardableResult
    public mutating func add(_ item: String, count: Int = 1, durability: Int? = nil) -> Int {
        guard count > 0, let def = ItemCatalog.shared[item] else { return count }
        var left = count
        let stackLimit = max(1, def.stack)
        if stackLimit > 1 {
            for i in slots.indices where slots[i].item == item && slots[i].count < stackLimit && !slots[i].isEmpty {
                let room = stackLimit - slots[i].count
                let put = min(room, left)
                slots[i].count += put
                left -= put
                if left == 0 { return 0 }
            }
        }
        for i in slots.indices where slots[i].isEmpty {
            let put = min(stackLimit, left)
            let dur = stackLimit == 1 ? (durability ?? def.durability) : nil
            slots[i] = ItemStack(item: item, count: put, durability: dur)
            left -= put
            if left == 0 { return 0 }
        }
        return left
    }

    public func canRemove(_ item: String, count: Int = 1) -> Bool {
        self.count(of: item) >= count
    }

    @discardableResult
    public mutating func remove(_ item: String, count: Int = 1) -> Bool {
        guard count > 0 else { return true }
        guard canRemove(item, count: count) else { return false }
        var left = count
        // Remove from backpack first so the quick bar stays stable.
        for i in slots.indices.reversed() where slots[i].item == item {
            let take = min(slots[i].count, left)
            slots[i].count -= take
            left -= take
            if slots[i].count <= 0 { slots[i] = .empty }
            if left == 0 { break }
        }
        return true
    }

    public mutating func consume(_ item: String, count: Int = 1) -> Bool {
        remove(item, count: count)
    }

    public mutating func damageSelectedTool(_ amount: Int = 1) -> Bool {
        let i = selected
        guard slots.indices.contains(i), !slots[i].isEmpty, slots[i].maxDurability != nil else { return false }
        let current = slots[i].durability ?? slots[i].maxDurability ?? 1
        let next = current - amount
        if next <= 0 {
            slots[i] = .empty
            return true // broke
        }
        slots[i].durability = next
        return false
    }

    public var selectedStack: ItemStack {
        slots[min(max(selected, 0), slots.count - 1)]
    }

    public var armorValue: Double {
        let pieces = armor.prefix(4).compactMap { $0.definition?.armor }
        return pieces.reduce(0, +)
    }

    public func hasFullSet(_ setKey: String) -> Bool {
        for i in 0..<4 {
            let stack = armor[i]
            guard !stack.isEmpty, stack.definition?.setKey == setKey, stack.definition?.armorSlot != nil else { return false }
        }
        return true
    }

    public var activeSetBonus: String? {
        for set in ["voidglass", "silver", "iron", "copper", "hide", "woven"] where hasFullSet(set) {
            return set
        }
        return nil
    }

    public func quickSnapshot() -> [ItemStack] { Array(slots.prefix(Inventory.quickCount)) }
}

public enum Station: String, Codable, CaseIterable, Sendable {
    case hand, workbench, kiln, forge, anvil
    public var title: String { rawValue.capitalized }
}

public struct Ingredient: Codable, Hashable, Sendable {
    public let item: String
    public let count: Int
}

public struct RecipeOutput: Codable, Hashable, Sendable {
    public let item: String
    public let count: Int
}

public struct RecipeDefinition: Codable, Hashable, Identifiable, Sendable {
    public let id: String
    public let station: Station
    public let inputs: [Ingredient]
    public let output: RecipeOutput
    public let unlock: String?
}

private struct RecipeFile: Decodable { let version: Int; let recipes: [RecipeDefinition] }

public final class RecipeCatalog: @unchecked Sendable {
    public static let shared = RecipeCatalog()
    public let recipes: [RecipeDefinition]

    private init() {
        let url = Bundle.module.url(forResource: "recipes", withExtension: "json")!
        let data = try! Data(contentsOf: url)
        recipes = (try! JSONDecoder().decode(RecipeFile.self, from: data)).recipes
    }

    public func search(_ query: String, unlocked: Set<String>) -> [RecipeDefinition] {
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return recipes.filter { recipe in
            guard isUnlocked(recipe, unlocked: unlocked) else { return false }
            if q.isEmpty { return true }
            return recipe.output.item.lowercased().contains(q)
                || ItemCatalog.shared.name(recipe.output.item).lowercased().contains(q)
                || recipe.station.rawValue.contains(q)
        }
    }

    public func isUnlocked(_ recipe: RecipeDefinition, unlocked: Set<String>) -> Bool {
        guard let unlock = recipe.unlock, !unlock.isEmpty else { return true }
        return unlocked.contains(unlock)
    }

    public func canCraft(_ recipe: RecipeDefinition, inventory: Inventory) -> Bool {
        recipe.inputs.allSatisfy { inventory.count(of: $0.item) >= $0.count }
    }

    /// Returns nil on success, or the leftover output count when the inventory is full.
    @discardableResult
    public func craft(_ recipe: RecipeDefinition, inventory: inout Inventory, unlocked: inout Set<String>) -> Int? {
        guard canCraft(recipe, inventory: inventory) else { return recipe.output.count }
        for input in recipe.inputs { inventory.remove(input.item, count: input.count) }
        let left = inventory.add(recipe.output.item, count: recipe.output.count)
        unlocked.insert(recipe.output.item)
        return left > 0 ? left : nil
    }
}
