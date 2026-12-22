import Foundation

extension TexturePainter {
    static func itemIcon(_ key: String) -> TilePixels? {
        // Tools and weapons: <kind>_<tier>.
        let parts = key.split(separator: "_")
        if key.hasPrefix("armor_") { return armorIcon(key) }
        if let last = parts.last, let tier = tierInfo(String(last)) {
            let kind = parts.dropLast().joined(separator: "_")
            if ["pick", "axe", "spade", "hoe", "shears", "fishing_rod", "grapple_hook", "glider"].contains(kind) {
                return toolIcon(kind: kind, tier: tier)
            }
            if ["blade", "spear", "maul", "daggers", "shortbow", "crossbow", "sling", "lumen_staff", "shield"].contains(kind) {
                return weaponIcon(kind: kind, tier: tier)
            }
        }
        if ["flint_arrow", "iron_arrow", "flare_arrow", "bolt", "pebble"].contains(key) { return ammoIcon(key) }
        if ["fire_flask", "frost_flask", "flash_seed"].contains(key) { return throwableIcon(key) }
        if key.hasPrefix("shard_") { return charmIcon(key) }
        if ["emberberry", "moonbread", "roast_sunroot", "glowcap_stew", "grilled_glimmerfish"].contains(key) { return foodIcon(key) }
        return materialIcon(key)
    }

    struct TierInfo { let head: RGBA; let light: RGBA; let dark: RGBA }
    static func tierInfo(_ key: String) -> TierInfo? {
        switch key {
        case "wood": return TierInfo(head: RGBA(hex: 0xB9854C), light: RGBA(hex: 0xE0B275), dark: RGBA(hex: 0x7B5230))
        case "slate": return TierInfo(head: RGBA(hex: 0x747B8F), light: RGBA(hex: 0xA6AEC2), dark: RGBA(hex: 0x454A5A))
        case "copper": return TierInfo(head: RGBA(hex: 0xD37A36), light: RGBA(hex: 0xF5B36B), dark: RGBA(hex: 0x8E4A21))
        case "iron": return TierInfo(head: RGBA(hex: 0xB8C2CE), light: RGBA(hex: 0xEBF1F7), dark: RGBA(hex: 0x6A7482))
        case "silver": return TierInfo(head: RGBA(hex: 0xE3EDF7), light: RGBA(hex: 0xFFFFFF), dark: RGBA(hex: 0x8B9AB0))
        case "voidglass": return TierInfo(head: RGBA(hex: 0x7440CC), light: RGBA(hex: 0xE36CFF), dark: RGBA(hex: 0x3A1C70))
        case "woven": return TierInfo(head: RGBA(hex: 0xD8C9A7), light: RGBA(hex: 0xF2E8CF), dark: RGBA(hex: 0x8F805F))
        case "hide": return TierInfo(head: RGBA(hex: 0x936848), light: RGBA(hex: 0xC2946E), dark: RGBA(hex: 0x5E3E2B))
        default: return nil
        }
    }

    static func toolIcon(kind: String, tier: TierInfo) -> TilePixels {
        var p = TilePixels()
        let h = RGBA(hex: 0x8A5A32), hl = RGBA(hex: 0xC08B55)
        switch kind {
        case "fishing_rod":
            drawLine(&p, 2, 14, 12, 3, h, 2); drawLine(&p, 3, 13, 12, 4, hl, 1)
            for y in 4...12 { p[12, y] = RGBA(hex: 0xDDE8E8) }
            p[11, 12] = RGBA(hex: 0xDDE8E8); p[10, 11] = RGBA(hex: 0xB8C6C7)
            p[9, 3] = tier.head; p[10, 3] = tier.light
        case "glider":
            drawLine(&p, 3, 4, 12, 3, tier.head, 3); drawLine(&p, 4, 4, 8, 8, tier.dark, 1)
            drawLine(&p, 11, 3, 8, 8, tier.dark, 1); drawLine(&p, 5, 4, 6, 6, tier.light, 1)
            drawLine(&p, 8, 8, 8, 12, h, 2); p[8, 8] = tier.light; p[7, 9] = tier.head; p[9, 9] = tier.head
        case "grapple_hook":
            drawLine(&p, 2, 14, 8, 8, RGBA(hex: 0xC8B58F), 1)
            drawLine(&p, 8, 8, 10, 6, tier.head, 2)
            drawLine(&p, 10, 5, 12, 2, tier.light, 1); drawLine(&p, 11, 6, 14, 6, tier.head, 1)
            drawLine(&p, 9, 5, 8, 2, tier.head, 1); p[13, 4] = tier.light
        case "shears":
            drawLine(&p, 3, 13, 11, 4, tier.head, 2); drawLine(&p, 4, 4, 11, 12, RGBA(hex: 0x8A919C), 2)
            p[3, 3] = tier.light; p[2, 4] = tier.light; p[11, 3] = tier.light
            drawLine(&p, 6, 12, 8, 14, RGBA(hex: 0x6B4630), 1); drawLine(&p, 9, 11, 11, 14, RGBA(hex: 0x6B4630), 1)
        case "pick":
            drawLine(&p, 3, 13, 8, 8, h, 2); drawLine(&p, 4, 12, 8, 8, hl, 1)
            maskBlade(&p, [UInt32(0x0018242C), 0x18242C, 0x243640], tier)
            drawLine(&p, 5, 6, 7, 4, tier.head, 2); drawLine(&p, 7, 4, 10, 3, tier.head, 2)
            drawLine(&p, 10, 3, 13, 4, tier.head, 2); drawLine(&p, 13, 4, 14, 6, tier.dark, 1)
            p[8, 5] = tier.light; p[9, 4] = tier.light
        case "axe":
            drawLine(&p, 3, 13, 9, 7, h, 2); drawLine(&p, 4, 12, 9, 7, hl, 1)
            maskBlade(&p, [0x08101408, 0x101408, 0x141808], tier)
            let cells: [(Int, Int, Bool)] = [(8, 3, false), (9, 3, true), (10, 3, true), (11, 4, true), (12, 5, false), (8, 4, false), (9, 4, false), (10, 4, true), (11, 5, true), (8, 5, false), (9, 5, false), (10, 5, true), (11, 6, true), (9, 6, false), (10, 6, false), (9, 7, false)]
            for (x, y, l) in cells { p[x, y] = l ? tier.light : tier.head }
            p[12, 5] = tier.light
        case "spade":
            drawLine(&p, 3, 13, 8, 8, h, 2); drawLine(&p, 4, 12, 8, 8, hl, 1)
            maskBlade(&p, [0x00101408, 0x101408, 0x141808], tier)
            for y in 2...6 { for x in 8...13 {
                if (x >= 9 && x <= 12 && y >= 3 && y <= 5) || (x == 9 || x == 12) && (y == 2 || y == 6) {
                    p[x, y] = (x == 9 || y == 3) ? tier.light : (x == 12 || y == 5 ? tier.dark : tier.head)
                }
            } }
        case "hoe":
            drawLine(&p, 3, 13, 8, 8, h, 2); drawLine(&p, 4, 12, 8, 8, hl, 1)
            maskBlade(&p, [0x00101408, 0x101408, 0x141808], tier)
            for x in 8...13 { p[x, 3] = x == 8 ? tier.head : tier.light; p[x, 4] = tier.head }
            p[13, 5] = tier.head; p[13, 6] = tier.dark; p[12, 5] = tier.dark
        default: break
        }
        outlineMask(&p, alpha: 0, color: RGBA(hex: 0x1A1422))
        return p
    }

    static func maskBlade(_ p: inout TilePixels, _ _: [UInt32], _ tier: TierInfo) { _ = tier }

    static func weaponIcon(kind: String, tier: TierInfo) -> TilePixels {
        var p = TilePixels()
        let h = RGBA(hex: 0x7B5230), hl = RGBA(hex: 0xB18250), guardC = RGBA(hex: 0xC09A54)
        switch kind {
        case "blade":
            drawLine(&p, 2, 14, 5, 11, h, 2); p[2, 14] = guardC; p[3, 13] = hl
            drawLine(&p, 4, 10, 7, 10, guardC, 2); drawLine(&p, 6, 11, 6, 8, guardC, 1)
            for i in 0..<7 { let x = 8 + i, y = 8 - i; p[x, y] = tier.head; if x + 1 < 16 { p[x + 1, y] = tier.light }; if y + 1 < 16 { p[x, y + 1] = tier.dark }; p[x, y] = i > 3 ? tier.light : tier.head }
            p[14, 1] = tier.light; p[15, 1] = tier.light; p[14, 2] = tier.head; p[13, 2] = tier.light
        case "spear":
            drawLine(&p, 2, 14, 10, 6, h, 2); drawLine(&p, 3, 13, 10, 6, hl, 1)
            for i in 0..<5 { let x = 10 + i, y = 6 - i; p[x, y] = tier.head; p[min(15, x + 1), y] = i < 3 ? tier.light : tier.head; if x - 1 >= 0 && y + 1 < 16 { p[x - 1, y + 1] = tier.dark } }
            p[13, 3] = tier.light; p[14, 2] = tier.light; p[12, 2] = tier.head; p[13, 2] = tier.head; p[12, 3] = tier.head
        case "maul":
            drawLine(&p, 2, 14, 9, 7, h, 2); drawLine(&p, 3, 13, 9, 7, hl, 1)
            for y in 1...6 { for x in 8...14 {
                let head = x >= 9 && x <= 13 && y >= 2 && y <= 5
                if head { p[x, y] = (x == 9 || y == 2) ? tier.light : (x == 13 || y == 5 ? tier.dark : tier.head) }
            } }
            p[10, 3] = tier.light; p[12, 4] = tier.dark; p[11, 3] = tier.light
        case "daggers":
            drawLine(&p, 2, 14, 5, 11, h, 1); drawLine(&p, 4, 10, 7, 10, guardC, 1)
            drawLine(&p, 6, 9, 11, 3, tier.head, 2); drawLine(&p, 7, 8, 11, 3, tier.light, 1); p[11, 2] = tier.light
            drawLine(&p, 2, 11, 4, 9, h, 1); drawLine(&p, 5, 7, 9, 4, tier.dark, 1); p[6, 8] = tier.head; p[7, 7] = tier.head; p[8, 6] = tier.head; p[9, 4] = tier.light
        case "shortbow":
            drawLine(&p, 4, 13, 3, 9, RGBA(hex: 0x8A5A32), 2); drawLine(&p, 3, 9, 3, 6, RGBA(hex: 0x8A5A32), 2); drawLine(&p, 3, 6, 4, 3, RGBA(hex: 0x8A5A32), 2); drawLine(&p, 4, 3, 6, 2, RGBA(hex: 0x8A5A32), 2)
            for y in 3...13 { p[5, y] = RGBA(hex: 0xD9E2E2) }
            drawLine(&p, 6, 8, 13, 8, tier.head, 2); p[13, 8] = tier.light; p[12, 7] = tier.light; p[12, 8] = tier.light; p[12, 9] = tier.light; p[11, 8] = tier.light
            p[5, 4] = tier.light; p[5, 12] = tier.dark
        case "crossbow":
            drawLine(&p, 3, 13, 11, 5, h, 2); drawLine(&p, 10, 5, 12, 3, tier.head, 2); p[13, 2] = tier.light
            drawLine(&p, 4, 6, 11, 6, tier.head, 2); drawLine(&p, 4, 6, 3, 9, tier.dark, 1); drawLine(&p, 12, 6, 13, 3, tier.dark, 1)
            for y in 4...9 { p[8, y] = RGBA(hex: 0xE0E8E8) }
            drawLine(&p, 6, 11, 3, 13, guardC, 1)
        case "sling":
            drawLine(&p, 4, 14, 7, 9, RGBA(hex: 0xB58B5A), 2); drawLine(&p, 12, 14, 9, 9, RGBA(hex: 0xB58B5A), 2)
            for y in 7...9 { for x in 7...9 { p[x, y] = RGBA(hex: 0x8B6848) } }
            p[8, 5] = RGBA(hex: 0x8D939C); p[7, 6] = tier.head; p[8, 6] = tier.head; p[9, 6] = tier.head; p[8, 7] = tier.dark
            p[4, 13] = RGBA(hex: 0xE0B88D); p[12, 13] = RGBA(hex: 0xE0B88D)
        case "lumen_staff":
            drawLine(&p, 2, 14, 9, 7, RGBA(hex: 0x8A6B4C), 2); drawLine(&p, 3, 13, 9, 7, RGBA(hex: 0xB59672), 1)
            for y in 2...7 { for x in 9...14 {
                let fx = Double(x) - 11.5, fy = Double(y) - 4.5
                let d = abs(fx) / 2.6 + abs(fy) / 2.9
                if d <= 1 {
                    let c: RGBA = d < 0.4 ? RGBA(hex: 0xF4FFFD) : (d < 0.75 ? RGBA(hex: 0x72F2E6) : tier.head)
                    p[x, y] = c
                }
            } }
            drawLine(&p, 7, 7, 10, 6, tier.head, 1); drawLine(&p, 10, 5, 8, 3, tier.dark, 1)
            p[11, 3] = RGBA(hex: 0xFFFFFF)
        case "shield":
            for y in 2...14 { for x in 3...12 {
                let w = y < 9 ? 5 : max(0, 5 - (y - 8))
                let dx = abs(Double(x) - 7.5)
                if dx <= Double(w) {
                    let edge = abs(dx - Double(w)) < 0.7 || y == 2 || y == 14
                    p[x, y] = edge ? tier.dark : (y < 7 && x < 8 ? tier.light : tier.head)
                }
            } }
            for (x, y) in [(7, 5), (8, 5), (7, 6), (8, 6), (7, 7), (8, 7), (7, 8), (8, 8), (7, 9), (8, 9), (7, 10), (8, 10), (7, 11), (8, 11)] { p[x, y] = RGBA(hex: 0xE7DBC0) }
            p[6, 3] = RGBA(hex: 0xFFFFFF).withAlpha(180)
        default: break
        }
        outlineMask(&p, alpha: 0, color: RGBA(hex: 0x1A1422))
        return p
    }

    static func armorIcon(_ key: String) -> TilePixels {
        let parts = key.split(separator: "_")
        guard parts.count >= 3, let tier = tierInfo(String(parts[1])) else { return TilePixels() }
        let slot = String(parts[2])
        var p = TilePixels()
        switch slot {
        case "head":
            for y in 3...12 { for x in 4...11 {
                let edge = x == 4 || x == 11 || y == 3 || y == 12
                let face = x >= 6 && x <= 9 && y >= 7 && y <= 10
                if !face { p[x, y] = edge ? tier.dark : ((x + y) % 3 == 0 ? tier.light : tier.head) }
            } }
            for x in 5...10 { p[x, 2] = tier.head; p[x, 13] = tier.dark }
            p[5, 4] = tier.light; p[10, 4] = tier.dark; p[6, 6] = tier.light
        case "chest":
            for y in 2...14 { for x in 2...13 {
                let inside = y >= 3 && y <= 13 && x >= 4 && x <= 11 && y < 14
                let shoulders = y >= 2 && y <= 5 && (x >= 2 && x <= 13)
                if inside || shoulders { p[x, y] = (x <= 5 && y <= 6) ? tier.light : ((x >= 10 || y >= 11) ? tier.dark : tier.head) }
            } }
            for y in 3...12 { p[7, y] = tier.dark; p[8, y] = tier.light }
            p[4, 4] = tier.light; p[11, 5] = tier.dark
        case "legs":
            for y in 2...14 { for x in 4...11 {
                let split = y >= 8 && (x == 7 || x == 8)
                if !split { p[x, y] = y == 2 ? tier.light : (x <= 5 ? tier.light : (x >= 10 ? tier.dark : tier.head)) }
            } }
            for x in 4...11 { p[x, 2] = tier.light; p[x, 14] = tier.dark }
            p[6, 4] = tier.light; p[10, 8] = tier.dark
        default: // feet
            for y in 8...13 { for x in 3...12 {
                let topBoot = (x >= 6 && x <= 9 && y >= 5 && y <= 9)
                if (y >= 10 && x >= 3 && x <= 6) || (y >= 10 && x >= 9 && x <= 12) || topBoot {
                    p[x, y] = y <= 6 || (y == 10 && x % 2 == 0) ? tier.light : tier.head
                }
            } }
            for x in 3...6 { p[x, 13] = tier.dark }; for x in 9...12 { p[x, 13] = tier.dark }
            p[4, 11] = tier.light; p[10, 11] = tier.light
        }
        outlineMask(&p, alpha: 0, color: RGBA(hex: 0x1A1422))
        return p
    }

    static func ammoIcon(_ key: String) -> TilePixels {
        var p = TilePixels()
        switch key {
        case "pebble":
            p.wrapBlob(8, 9, 4, RGBA(hex: 0x8D8B92))
            for (x, y) in [(6, 6), (7, 6), (6, 7), (7, 7), (8, 8), (9, 8)] { p[x, y] = RGBA(hex: 0xC4C1C4) }
            for (x, y) in [(10, 11), (11, 11), (9, 12), (10, 12)] { p[x, y] = RGBA(hex: 0x59575F) }
            p[8, 12] = RGBA(hex: 0x4A4850); p[8, 13] = RGBA(hex: 0x4A4850)
        case "bolt":
            drawLine(&p, 3, 14, 12, 4, RGBA(hex: 0x9A6B3F), 2); drawLine(&p, 4, 13, 12, 4, RGBA(hex: 0xC99B65), 1)
            for (x, y) in [(11, 2), (12, 2), (13, 2), (12, 3), (13, 3), (14, 3)] { p[x, y] = RGBA(hex: 0xAEB8C3) }
            p[4, 12] = RGBA(hex: 0x6BE9DC); p[3, 13] = RGBA(hex: 0x2D8F8F)
        case "flint_arrow":
            drawLine(&p, 3, 14, 11, 4, RGBA(hex: 0x93653C), 1); drawLine(&p, 4, 14, 12, 5, RGBA(hex: 0x93653C), 1)
            p[12, 3] = RGBA(hex: 0x686D75); p[13, 2] = RGBA(hex: 0x9EA3AA); p[11, 3] = RGBA(hex: 0x4C5158); p[12, 4] = RGBA(hex: 0x4C5158)
            p[2, 13] = RGBA(hex: 0xE7E0D2); p[3, 12] = RGBA(hex: 0xB85C77); p[4, 15] = RGBA(hex: 0xE7E0D2)
        case "iron_arrow":
            drawLine(&p, 3, 14, 11, 4, RGBA(hex: 0x93653C), 1); drawLine(&p, 4, 14, 12, 5, RGBA(hex: 0xBA8C56), 1)
            for (x, y) in [(12, 2), (13, 2), (12, 3), (13, 1), (11, 3), (14, 2)] { p[x, y] = RGBA(hex: 0xD3DCE6) }
            p[13, 2] = RGBA(hex: 0xFFFFFF); p[2, 13] = RGBA(hex: 0xE7E0D2); p[3, 12] = RGBA(hex: 0x9AA3AE)
        case "flare_arrow":
            drawLine(&p, 3, 14, 10, 4, RGBA(hex: 0x8A5A32), 1); drawLine(&p, 4, 14, 11, 5, RGBA(hex: 0xBA8C56), 1)
            for y in 1...5 { for x in 10...14 {
                let d = abs(Double(x) - 12.5) + abs(Double(y) - 3.0)
                if d <= 3.0 {
                    let c: RGBA = d <= 1.0 ? RGBA(hex: 0xFFFFE0) : (d <= 2.0 ? RGBA(hex: 0xFFC857) : RGBA(hex: 0xF27B30))
                    p[x, y] = c
                }
            } }
            p[2, 13] = RGBA(hex: 0x6BE9DC); p[3, 12] = RGBA(hex: 0x2D8F8F)
        default: break
        }
        outlineMask(&p, alpha: 0)
        return p
    }

    static func throwableIcon(_ key: String) -> TilePixels {
        var p = TilePixels()
        let liquid: RGBA
        switch key {
        case "fire_flask": liquid = RGBA(hex: 0xF27B30)
        case "frost_flask": liquid = RGBA(hex: 0x8FDDEB)
        case "flash_seed": liquid = RGBA(hex: 0x9B8CFF)
        default: liquid = RGBA(hex: 0x888888)
        }
        if key == "flash_seed" {
            p.wrapBlob(8, 9, 4, RGBA(hex: 0x5A4A7E))
            for (x, y) in [(6, 7), (7, 6), (8, 6), (9, 8), (7, 9), (10, 10), (6, 11)] { p[x, y] = liquid }
            drawLine(&p, 8, 5, 9, 2, RGBA(hex: 0x6FA766), 1)
            p[8, 7] = RGBA(hex: 0xF0EEFF)
        } else {
            for y in 3...13 { for x in 5...10 {
                if y >= 6 && y <= 13 && x >= 5 && x <= 10 { p[x, y] = (x <= 6 || y <= 8) ? liquid.lighter(0.3) : liquid }
                if y == 5 && (x == 5 || x == 6 || x == 9 || x == 10) { p[x, y] = RGBA(hex: 0xCFE5E5, a: 210) }
            } }
            for x in 6...9 { p[x, 2] = RGBA(hex: 0x9A7044); p[x, 3] = RGBA(hex: 0x7A5532); p[x, 4] = RGBA(hex: 0xCFE5E5) }
            p[7, 8] = RGBA(hex: 0xFFFFFF).withAlpha(190); p[7, 9] = RGBA(hex: 0xFFFFFF).withAlpha(150)
            if key == "fire_flask" { p[9, 11] = RGBA(hex: 0xFFD46A); p[6, 11] = RGBA(hex: 0xB83E2A) }
        }
        outlineMask(&p, alpha: 0)
        return p
    }

    static func charmIcon(_ key: String) -> TilePixels {
        var p = TilePixels()
        let color: RGBA
        switch key {
        case "shard_bright": color = RGBA(hex: 0xFFE27A)
        case "shard_keen": color = RGBA(hex: 0xE7EEF7)
        case "shard_sturdy": color = RGBA(hex: 0xB88B5D)
        case "shard_swift": color = RGBA(hex: 0x7BF0DF)
        case "shard_frostbite": color = RGBA(hex: 0x86CFFF)
        default: color = RGBA(hex: 0xFF8A4A)
        }
        // Teardrop crystal with dangling cord.
        let cells: [(Int, Int)] = [(8, 3), (7, 4), (8, 4), (9, 4), (6, 5), (7, 5), (8, 5), (9, 5), (10, 5), (6, 6), (7, 6), (8, 6), (9, 6), (10, 6), (6, 7), (7, 7), (8, 7), (9, 7), (10, 7), (6, 8), (7, 8), (8, 8), (9, 8), (10, 8), (7, 9), (8, 9), (9, 9), (7, 10), (8, 10), (9, 10), (8, 11), (8, 12)]
        for (x, y) in cells { p[x, y] = (x <= 7 && y <= 7) ? color.lighter(0.35) : ((x >= 9 || y >= 9) ? color.darker(0.22) : color) }
        p[8, 5] = RGBA(hex: 0xFFFFFF).withAlpha(230)
        drawLine(&p, 8, 1, 8, 3, RGBA(hex: 0x6B5A45), 1)
        outlineMask(&p, alpha: 0)
        return p
    }

    static func foodIcon(_ key: String) -> TilePixels {
        var p = TilePixels()
        switch key {
        case "emberberry":
            for (cx, cy, r) in [(6, 8, 3), (10, 10, 3), (8, 6, 2)] {
                for dy in -r...r { for dx in -r...r where dx * dx + dy * dy <= r * r + 1 {
                    p[clamp(cx + dx, 0, 15), clamp(cy + dy, 0, 15)] = (dx + dy < 0) ? RGBA(hex: 0xFF8A4A) : ((dx + dy > 1) ? RGBA(hex: 0xB63A2E) : RGBA(hex: 0xE85B36))
                } }
            }
            p[5, 6] = RGBA(hex: 0xFFD0A0); p[10, 9] = RGBA(hex: 0xFFC06B); p[8, 5] = RGBA(hex: 0xFFB24A)
            drawLine(&p, 8, 4, 9, 2, RGBA(hex: 0x5D8C4B), 1); p[10, 3] = RGBA(hex: 0x7FB665)
        case "moonbread":
            for y in 5...11 { for x in 2...13 {
                let dx = (Double(x) - 7.5) / 6.0, dy = (Double(y) - 8.0) / 3.2
                if dx * dx + dy * dy <= 1 { p[x, y] = y <= 6 ? RGBA(hex: 0xF2E2B7) : (y >= 10 ? RGBA(hex: 0xA77A46) : RGBA(hex: 0xD5AC6C)) }
            } }
            for (x, y) in [(5, 7), (8, 6), (10, 8), (6, 9)] { p[x, y] = RGBA(hex: 0x8A6038) }
            p[4, 7] = RGBA(hex: 0xF9EDCF); p[11, 9] = RGBA(hex: 0x8A6038)
        case "roast_sunroot":
            for y in 6...12 { for x in 3...12 {
                let dx = (Double(x) - 7.5) / 5.0, dy = (Double(y) - 9.0) / 3.4
                if dx * dx + dy * dy <= 1 { p[x, y] = y <= 7 ? RGBA(hex: 0xF2B04E) : (y >= 11 ? RGBA(hex: 0x9B5A2A) : RGBA(hex: 0xCC7E35)) }
            } }
            for (x, y) in [(2, 7), (13, 8), (8, 4), (7, 5), (9, 5), (6, 6), (10, 6)] { p[x, y] = RGBA(hex: 0x5B944F) }
            p[7, 4] = RGBA(hex: 0x8ACB6B)
            for (x, y) in [(6, 9), (8, 10), (10, 9)] { p[x, y] = RGBA(hex: 0x7E4424) }
        case "glowcap_stew":
            for y in 9...13 { for x in 2...13 {
                let dx = (Double(x) - 7.5) / 6.0, dy = (Double(y) - 9.0) / 4.5
                if dy >= -0.1 && dx * dx + dy * dy <= 1.05 { p[x, y] = y == 9 ? RGBA(hex: 0xE7E0D2) : (y >= 12 ? RGBA(hex: 0x8B5A3C) : RGBA(hex: 0xA97450)) }
            } }
            for y in 7...9 { for x in 3...12 { if (x >= 4 && x <= 11) { p[x, y] = y == 7 ? RGBA(hex: 0x7BE9DA) : RGBA(hex: 0x3E9C9A) } } }
            for (x, y) in [(5, 8), (7, 7), (9, 8), (10, 7), (6, 9)] { p[x, y] = RGBA(hex: 0xC8FFF7) }
            for (x, y) in [(6, 3), (8, 4), (10, 3)] { p[x, y] = RGBA(hex: 0xDDFBF4, a: 140) }
        case "grilled_glimmerfish":
            for y in 5...11 { for x in 2...13 {
                let dx = (Double(x) - 7.5) / 5.5, dy = (Double(y) - 8.0) / 3.0
                if dx * dx + dy * dy <= 1 {
                    let stripe = (x + y) % 4 == 0
                    p[x, y] = stripe ? RGBA(hex: 0x8A5A32) : ((y <= 6) ? RGBA(hex: 0xD9B27A) : RGBA(hex: 0xA77A4C))
                }
            } }
            p[12, 6] = RGBA(hex: 0x5C8C93); p[13, 5] = RGBA(hex: 0x5C8C93); p[13, 7] = RGBA(hex: 0x5C8C93); p[14, 4] = RGBA(hex: 0x7BC4C8); p[14, 8] = RGBA(hex: 0x7BC4C8)
            p[4, 7] = RGBA(hex: 0x202830); p[5, 7] = RGBA(hex: 0x8FDDEB); p[5, 8] = RGBA(hex: 0x8FDDEB)
            for (x, y) in [(6, 9), (8, 9), (10, 8)] { p[x, y] = RGBA(hex: 0x6B492B) }
        default: break
        }
        outlineMask(&p, alpha: 0, color: RGBA(hex: 0x2A1D24))
        return p
    }

    static func materialIcon(_ key: String) -> TilePixels {
        var p = TilePixels()
        var rng = SplitMix64(seed: 0xA11CE5EED)
        switch key {
        case "stick":
            drawLine(&p, 3, 13, 12, 3, RGBA(hex: 0x8A5A32), 2); drawLine(&p, 4, 12, 12, 3, RGBA(hex: 0xC08B55), 1); p[7, 8] = RGBA(hex: 0x6B4327)
        case "fiber":
            for i in 0..<5 { drawLine(&p, 3 + i, 14, 6 + i, 2 + (i % 2), [RGBA(hex: 0x6FA766), RGBA(hex: 0x9ACB83), RGBA(hex: 0x4F7F4C), RGBA(hex: 0xC5D98D), RGBA(hex: 0x5C8C52)][i], 1) }
            p[5, 8] = RGBA(hex: 0xD5C79B); p[9, 8] = RGBA(hex: 0xD5C79B)
        case "string":
            for i in 0..<12 { let x = 4 + i, y = 4 + Int((sin(Double(i) / 11 * .pi * 2) * 3 + 3).rounded()); p[clamp(x, 0, 15), clamp(y, 0, 15)] = RGBA(hex: 0xE7E0D2); p[clamp(x, 0, 15), clamp(y + 1, 0, 15)] = RGBA(hex: 0xA8A08E) }
            p[2, 13] = RGBA(hex: 0x8D8576); p[3, 14] = RGBA(hex: 0xC9C0AC); p[13, 4] = RGBA(hex: 0xC9C0AC)
        case "leather":
            for y in 4...12 { for x in 3...12 {
                let cut = (x == 3 && (y == 5 || y == 11)) || (x == 12 && (y == 6 || y == 10)) || (y == 4 && x == 8) || (y == 12 && x == 7)
                if !cut { p[x, y] = (x + y) % 5 == 0 ? RGBA(hex: 0xB8835B) : (y <= 6 ? RGBA(hex: 0xB07A52) : RGBA(hex: 0x8B5D3E)) }
            } }
            p[6, 6] = RGBA(hex: 0xD3A27B); p[10, 10] = RGBA(hex: 0x6B452F)
        case "cloth":
            for y in 4...12 { for x in 3...12 { p[x, y] = ((x / 2 + y / 2) % 2 == 0) ? RGBA(hex: 0xE8E1D2) : RGBA(hex: 0xBDB5A2) } }
            for x in 3...12 { p[x, 4] = RGBA(hex: 0xF5F0E5); p[x, 12] = RGBA(hex: 0x918A7B) }
        case "slate_shard":
            for (x, y) in [(6, 11), (7, 10), (8, 9), (9, 8), (10, 7), (11, 6), (7, 11), (8, 10), (9, 9), (10, 8), (8, 11), (9, 10), (10, 9), (11, 8), (9, 7), (10, 6), (11, 5), (12, 6)] { p[x, y] = (x + y) % 3 == 0 ? RGBA(hex: 0x8B92A8) : (y < 8 ? RGBA(hex: 0x6E758A) : RGBA(hex: 0x555B70)) }
            p[10, 6] = RGBA(hex: 0xC5CCDD)
        case "charcoal", "coal":
            p.wrapBlob(8, 8, 4, RGBA(hex: 0x27262D))
            for (x, y) in [(6, 6), (7, 5), (9, 6), (6, 9), (8, 10), (10, 8), (11, 10)] { p[x, y] = key == "coal" ? RGBA(hex: 0x4B4A55) : RGBA(hex: 0x3B3A42) }
            p[7, 6] = RGBA(hex: 0x7D7C89); p[10, 11] = RGBA(hex: 0x18171C)
            if key == "coal" { p[6, 10] = RGBA(hex: 0x5F5E6B) }
        case "raw_copper", "raw_iron", "raw_silver":
            let base: RGBA = key == "raw_copper" ? RGBA(hex: 0xD97932) : (key == "raw_iron" ? RGBA(hex: 0xB98B63) : RGBA(hex: 0xDCE5F1))
            p.wrapBlob(8, 8, 4, base.darker(0.15))
            for (x, y) in [(6, 7), (7, 6), (8, 6), (9, 7), (7, 8), (8, 8), (9, 9), (10, 10), (5, 10), (6, 11)] { p[x, y] = (x + y) % 3 == 0 ? base.lighter(0.35) : base }
            if key == "raw_copper" { p[5, 10] = RGBA(hex: 0x2F9A8F); p[6, 11] = RGBA(hex: 0x2F9A8F) }
            p[7, 6] = RGBA(hex: 0xFFFFFF).withAlpha(190)
        case "copper_ingot", "iron_ingot", "silver_ingot", "voidglass_ingot":
            let base: RGBA = key.hasPrefix("copper") ? RGBA(hex: 0xD97932) : (key.hasPrefix("iron") ? RGBA(hex: 0xB8C2CE) : (key.hasPrefix("silver") ? RGBA(hex: 0xE3EDF7) : RGBA(hex: 0x7440CC)))
            for y in 5...11 { for x in 2...13 {
                let inset = (y - 5) / 2
                if x >= 2 + inset && x <= 13 - inset { p[x, y] = y == 5 + inset ? base.lighter(0.4) : (y == 11 - inset ? base.darker(0.3) : base) }
            } }
            p[5, 6] = RGBA(hex: 0xFFFFFF).withAlpha(180); p[10, 9] = base.darker(0.18)
        case "lumen_shard", "glass_shard":
            let base: RGBA = key == "lumen_shard" ? RGBA(hex: 0x4BE8D4) : RGBA(hex: 0xBFE8E5)
            for (x, y) in [(8, 3), (7, 4), (8, 4), (9, 5), (8, 5), (7, 5), (6, 6), (7, 6), (8, 6), (9, 6), (10, 6), (6, 7), (7, 7), (8, 7), (9, 7), (10, 7), (7, 8), (8, 8), (9, 8), (10, 8), (7, 9), (8, 9), (9, 9), (8, 10), (8, 11), (8, 12)] { p[x, y] = (x <= 7 && y <= 7) ? base.lighter(0.45) : ((x >= 9 || y >= 9) ? base.darker(0.25) : base) }
            p[8, 6] = RGBA(hex: 0xFFFFFF); p[11, 5] = base.lighter(0.6).withAlpha(150); p[5, 9] = base.lighter(0.4).withAlpha(130)
        case "voidglass_shard":
            for (x, y) in [(9, 2), (8, 3), (9, 3), (7, 4), (8, 4), (9, 4), (10, 5), (9, 5), (8, 5), (7, 5), (6, 6), (7, 6), (8, 6), (9, 6), (10, 6), (11, 6), (6, 7), (7, 7), (8, 7), (9, 7), (10, 7), (7, 8), (8, 8), (9, 8), (10, 8), (8, 9), (9, 9), (8, 10), (8, 11)] { p[x, y] = (x + y) % 4 == 0 ? RGBA(hex: 0xFF5BEA) : ((x <= 8) ? RGBA(hex: 0x8B55D9) : RGBA(hex: 0x4B2587)) }
            p[9, 3] = RGBA(hex: 0xFFD0F8)
        case "flint":
            for (x, y) in [(7, 5), (8, 5), (6, 6), (7, 6), (8, 6), (9, 7), (7, 7), (8, 7), (9, 8), (10, 8), (6, 9), (7, 9), (8, 9), (9, 9), (10, 9), (7, 10), (8, 10), (9, 10), (9, 11)] { p[x, y] = (x + y) % 4 == 0 ? RGBA(hex: 0x9BA2AD) : ((x < 8 && y < 8) ? RGBA(hex: 0x6E747E) : RGBA(hex: 0x4A4E57)) }
            p[7, 6] = RGBA(hex: 0xD3D8DF)
        case "clay_ball":
            p.wrapBlob(8, 8, 4, RGBA(hex: 0x8E98AA)); p.wrapBlob(7, 7, 2, RGBA(hex: 0xAAB4C5)); p[10, 11] = RGBA(hex: 0x697488); p[7, 6] = RGBA(hex: 0xD0D7E2)
        case "moonwheat_grain":
            for (x, y) in [(5, 10), (6, 11), (7, 9), (8, 10), (9, 8), (10, 9), (11, 7), (6, 8), (8, 7), (10, 6), (7, 6)] { p[x, y] = (x + y) % 3 == 0 ? RGBA(hex: 0xBFEAF2) : RGBA(hex: 0xE8E2B5); if y < 15 { p[x, y + 1] = RGBA(hex: 0xA8996B) } }
        case "glimmerfish":
            for y in 4...11 { for x in 2...12 { let dx = (Double(x) - 7.0) / 5.0, dy = (Double(y) - 7.5) / 2.8; if dx * dx + dy * dy <= 1 { p[x, y] = y <= 6 ? RGBA(hex: 0x8FDDEB) : RGBA(hex: 0x3C8190) } } }
            p[12, 7] = RGBA(hex: 0x8FDDEB); p[13, 6] = RGBA(hex: 0x6CC4D0); p[13, 8] = RGBA(hex: 0x6CC4D0); p[14, 5] = RGBA(hex: 0x9FE8EE); p[14, 9] = RGBA(hex: 0x9FE8EE)
            p[4, 7] = RGBA(hex: 0x142229); p[5, 7] = RGBA(hex: 0xE9FFFF); p[7, 5] = RGBA(hex: 0xE9FFFF)
        case "copper_coin":
            for y in 3...12 { for x in 3...12 {
                let dx = Double(x) - 7.5, dy = Double(y) - 7.5
                let d = dx * dx + dy * dy
                if d <= 20.0 {
                    let c: RGBA = d >= 14.0 ? RGBA(hex: 0x8D4A21) : ((x + y) % 3 == 0 ? RGBA(hex: 0xF5B36B) : RGBA(hex: 0xD37A36))
                    p[x, y] = c
                }
            } }
            for y in 6...9 { p[7, y] = RGBA(hex: 0x8D4A21); if y > 6 && y < 9 { p[8, y] = RGBA(hex: 0xF5B36B) } }
            p[5, 5] = RGBA(hex: 0xFFD79E)
        case "flour":
            for y in 7...12 { for x in 3...12 { let dx = (Double(x) - 7.5) / 5.2, dy = (Double(y) - 9.5) / 3.2; if dx * dx + dy * dy <= 1 { p[x, y] = y <= 8 ? RGBA(hex: 0xF4F0E3) : RGBA(hex: 0xD9D1BC) } } }
            p[7, 6] = RGBA(hex: 0xFAF8F0); p[6, 5] = RGBA(hex: 0xE8E2D4)
        case "sunroot":
            for y in 8...13 { for x in 5...10 { p[x, y] = (x < 7) ? RGBA(hex: 0xF2B04E) : RGBA(hex: 0xC98237) } }
            drawLine(&p, 8, 8, 8, 15, RGBA(hex: 0xF2B04E), 1)
            for (x, y) in [(7, 5), (8, 4), (6, 6), (5, 7), (9, 5), (10, 6), (11, 7)] { p[x, y] = RGBA(hex: 0x5FA45A) }
            p[8, 4] = RGBA(hex: 0x9ED47A)
        case "glowcap":
            for y in 7...14 { p[8, y] = RGBA(hex: 0xC7DED2); p[7, y] = RGBA(hex: 0x8FB0A2) }
            for y in 3...7 { for x in 3...12 {
                let dx = Double(x) - 7.5, dy = Double(y) - 6.5
                if dx * dx / 25.0 + dy * dy / 6.0 <= 1.0 {
                    p[x, y] = y <= 5 ? RGBA(hex: 0x7BF0E0) : RGBA(hex: 0x2C9E9A)
                }
            } }
            for (x, y) in [(5, 5), (7, 4), (10, 5), (12, 6), (8, 6)] { p[x, y] = RGBA(hex: 0xD0FFF8) }
        default:
            // Block shape variants (stairs, slabs, fences, doors) use the host material.
            return noiseFill(RGBA(hex: 0x8C7FA3), rng: &rng, amount: 0.12)
        }
        outlineMask(&p, alpha: 0, color: RGBA(hex: 0x1D1622))
        return p
    }

    static func fallback(_ key: String, rng: inout SplitMix64) -> TilePixels {
        var p = noiseFill(RGBA(hex: 0x7A6A8A), rng: &rng, amount: 0.12)
        for y in stride(from: 0, to: 16, by: 4) { for x in 0..<16 { p[x, y] = p[x, y].darker(0.12) } }
        return p
    }

    // MARK: Fluids

    static func paintFluid(base: String, frame: Int, rng: SplitMix64? = nil) -> TilePixels {
        var p = TilePixels()
        let phase = Double(frame) / 16.0 * 2 * .pi
        if base == "water" {
            for y in 0..<16 { for x in 0..<16 {
                let w1 = sin(Double(x) / 16 * 2 * .pi + phase + sin(Double(y) / 16 * 2 * .pi) * 1.2)
                let w2 = sin(Double(y) / 16 * 2 * .pi * 2 - phase * 2 + Double(x) * 0.45)
                let v = w1 * 0.55 + w2 * 0.45
                var c = RGBA(hex: 0x2A8E99, a: 166)
                if v > 0.55 { c = RGBA(hex: 0x61D6D0, a: 184) }
                else if v > 0.2 { c = RGBA(hex: 0x3CA9AE, a: 170) }
                else if v < -0.6 { c = RGBA(hex: 0x1C6678, a: 172) }
                if (w1 > 0.9 && w2 > 0.3) { c = RGBA(hex: 0xA2EEE6, a: 206) }
                p[x, y] = c
            } }
        } else {
            for y in 0..<16 { for x in 0..<16 {
                let n1 = sin(Double(x) / 16 * 2 * .pi * 2 + phase + sin(Double(y) / 16 * 2 * .pi) * 1.1)
                let n2 = sin(Double(y) / 16 * 2 * .pi * 2 - phase + Double(x) * 0.6)
                let v = n1 * 0.6 + n2 * 0.4
                var c = RGBA(hex: 0xE85A20)
                if v > 0.55 { c = RGBA(hex: 0xFFB23E) }
                else if v > 0.2 { c = RGBA(hex: 0xF27B2C) }
                else if v < -0.25 { c = RGBA(hex: 0x7C1E16) }
                if v < -0.62 { c = RGBA(hex: 0x3E1012) }
                p[x, y] = c
            } }
            // Bright crust cracks that drift with the lava frame.
            let bx = (frame * 1 + 3) % 16, by = (frame / 2 + 5) % 16
            for i in 0..<5 { p[floorMod(bx + i, 16), floorMod(by + i, 16)] = RGBA(hex: 0xFFD46A) }
        }
        return p
    }

    // MARK: Drawing helpers

    static func drawLine(_ p: inout TilePixels, _ x0: Int, _ y0: Int, _ x1: Int, _ y1: Int, _ c: RGBA, _ thickness: Int, wrap: Bool = false) {
        let dx = abs(x1 - x0), dy = -abs(y1 - y0)
        let sx = x0 < x1 ? 1 : -1, sy = y0 < y1 ? 1 : -1
        var err = dx + dy
        var x = x0, y = y0
        var guardCount = 0
        while guardCount < 64 {
            guardCount += 1
            for ty in 0..<thickness { for tx in 0..<thickness {
                if wrap { p.wrapSet(x + tx, y + ty, c) }
                else if (0..<16).contains(x + tx) && (0..<16).contains(y + ty) { p[x + tx, y + ty] = c }
            } }
            if x == x1 && y == y1 { break }
            let e2 = 2 * err
            if e2 >= dy { err += dy; x += sx }
            if e2 <= dx { err += dx; y += sy }
        }
    }

    /// Add a dark outline around every opaque pixel, only into empty pixels.
    static func outlineMask(_ p: inout TilePixels, alpha: UInt8 = 255, color: RGBA = RGBA(hex: 0x17121F)) {
        let original = p.p
        for y in 0..<16 { for x in 0..<16 where original[y * 16 + x].a == 0 {
            var near = false
            for (dx, dy) in [(1, 0), (-1, 0), (0, 1), (0, -1)] {
                let nx = x + dx, ny = y + dy
                if (0..<16).contains(nx), (0..<16).contains(ny), original[ny * 16 + nx].a > 128 { near = true; break }
            }
            if near { p[x, y] = color }
        } }
    }
}

