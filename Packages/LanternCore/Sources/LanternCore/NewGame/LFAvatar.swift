import Foundation
import simd

/// Player avatar choice: hair style index plus palette indices into LFAvatarPalette
/// (every colour is a real colour from the shared JSON, see LFData.avatarPalette).
public struct LFAvatar: Codable, Equatable, Sendable {
    public var hairStyle: Int
    public var hair: Int
    public var skin: Int
    public var shirt: Int
    public var trouser: Int

    public init(hairStyle: Int = 0, hair: Int = 1, skin: Int = 0, shirt: Int = 3, trouser: Int = 1) {
        self.hairStyle = hairStyle; self.hair = hair; self.skin = skin; self.shirt = shirt; self.trouser = trouser
    }

    public static let hairStyleNames = ["Short", "Long", "Bun", "Spikes", "Cap", "Bald"]
    public static let hairStyleCount = 6

    public static func clamped(_ a: LFAvatar, _ p: LFAvatarPalette) -> LFAvatar {
        func c(_ v: Int, _ n: Int) -> Int { max(0, min(n - 1, v)) }
        return LFAvatar(hairStyle: c(a.hairStyle, hairStyleCount), hair: c(a.hair, p.hair.count), skin: c(a.skin, p.skin.count),
                        shirt: c(a.shirt, p.shirt.count), trouser: c(a.trouser, p.trouser.count))
    }
}

public struct LFResolvedAvatar {
    public let hairStyle: Int
    public let hair: LFColor
    public let skin: LFColor
    public let shirt: LFColor
    public let trouser: LFColor
}

extension LFAvatar {
    public func resolve(_ p: LFAvatarPalette = LFData.shared.avatarPalette) -> LFResolvedAvatar {
        let a = LFAvatar.clamped(self, p)
        return LFResolvedAvatar(hairStyle: a.hairStyle, hair: p.hair[a.hair].color, skin: p.skin[a.skin].color, shirt: p.shirt[a.shirt].color, trouser: p.trouser[a.trouser].color)
    }

    /// Storage in UserDefaults under "lf2.avatar".
    private static let defaultsKey = "lf2.avatar"
    public static func load() -> LFAvatar {
        if let d = UserDefaults.standard.data(forKey: defaultsKey), let a = try? JSONDecoder().decode(LFAvatar.self, from: d) {
            return LFAvatar.clamped(a, LFData.shared.avatarPalette)
        }
        return LFAvatar()
    }
    public func save() {
        if let d = try? JSONEncoder().encode(self) { UserDefaults.standard.set(d, forKey: LFAvatar.defaultsKey) }
    }
}
