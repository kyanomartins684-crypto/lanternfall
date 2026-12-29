import Foundation

enum TexturePainter {
    static let outline = RGBA(hex: 0x17121F)

    /// Stable FNV-1a hash so every tile has a fixed seed on every run.
    static func seed64(_ key: String, salt: UInt64 = 0) -> UInt64 {
        var h: UInt64 = 1469598103934665603 ^ salt
        for b in key.utf8 {
            h ^= UInt64(b)
            h = h &* 1099511628211
        }
        return h
    }

    static func tone(_ c: RGBA, _ x: Int, _ y: Int, _ amount: Double = 0.12) -> RGBA {
        // Light normally comes from the top left, with a periodic brightness wave so tiles repeat.
        let light = (sin(Double(x) / 16.0 * 2 * .pi) * 0.5 + 0.5) * 0.5 + (cos(Double(y) / 16.0 * 2 * .pi) * 0.5 + 0.5) * 0.5
        if light > 0.5 { return c.lighter((light - 0.5) * amount * 1.6) }
        return c.darker((0.5 - light) * amount * 1.4)
    }

    static func paint(tile: String, variant: Int, fluid: Bool, rng: inout SplitMix64) -> TilePixels {
        if fluid { return paintFluid(base: tile, frame: variant) }

        // Crops first: their names contain stage numbers.
        if tile.hasPrefix("emberberry_bush_") { return crop(tile, kind: "emberberry") }
        if tile.hasPrefix("moonwheat_") { return crop(tile, kind: "moonwheat") }
        if tile.hasPrefix("sunroot_") { return crop(tile, kind: "sunroot") }

        if let c = ground(tile, variant: variant) { return c }
        if let c = ore(tile) { return c }
        if let c = woodPlant(tile, rng: &rng) { return c }
        if let c = building(tile) { return c }
        if let c = useful(tile) { return c }
        if let c = itemIcon(tile) { return c }
        return fallback(tile, rng: &rng)
    }

    static func noiseFill(_ base: RGBA, rng: inout SplitMix64, amount: Double = 0.08) -> TilePixels {
        var p = TilePixels()
        for y in 0..<16 { for x in 0..<16 {
            let n: Double = (Double(rng.nextFloat()) - 0.5) * 2.0 * amount
            var c = base
            c = n >= 0 ? c.lighter(n) : c.darker(-n)
            p[x, y] = c
        } }
        return p
    }

    // MARK: Ground

    static func ground(_ key: String, variant: Int) -> TilePixels? {
        var rng = SplitMix64(seed: 0x67726F756E64 &+ UInt64(bitPattern: Int64(variant)) &* 977 &+ seed64(key))
        switch key {
        case "loam":
            var p = noiseFill(RGBA(hex: 0x6B4A38), rng: &rng, amount: 0.09)
            for _ in 0..<14 {
                let cx = Int(rng.next() % 16), cy = Int(rng.next() % 16)
                let dark = RGBA(hex: 0x4D3429).lighter(Double(rng.next() % 10) * 0.015)
                p.wrapBlob(cx, cy, 1, dark)
                p.wrapSet(cx + 1, cy, dark.darker(0.08))
                if rng.next() % 2 == 0 { p.wrapSet(cx, cy + 1, dark.lighter(0.08)) }
            }
            // Pebble speckles for a dirt look.
            for _ in 0..<12 { p.wrapSet(Int(rng.next() % 16), Int(rng.next() % 16), RGBA(hex: 0xA4876A)) }
            for _ in 0..<6 { p.wrapSet(Int(rng.next() % 16), Int(rng.next() % 16), RGBA(hex: 0x3A2820)) }
            return p
        case "mossturf_top":
            var p = noiseFill(RGBA(hex: 0x4FA05A), rng: &rng, amount: 0.09)
            // Dirt patches peeking through the grass.
            for _ in 0..<6 {
                let cx = Int(rng.next() % 16), cy = Int(rng.next() % 16)
                p.wrapBlob(cx, cy, 1, RGBA(hex: 0x6B4A38).lighter(Double(rng.next() % 6) * 0.02))
            }
            // Grass blade tufts with clear colour variation.
            for _ in 0..<30 {
                let x = Int(rng.next() % 16), y = Int(rng.next() % 16)
                let len = 2 + Int(rng.next() % 3)
                let c: RGBA = rng.next() % 4 == 0 ? RGBA(hex: 0x9BE37A) : (rng.next() % 2 == 0 ? RGBA(hex: 0x5DB887) : RGBA(hex: 0x3F8F6B))
                for i in 0..<len {
                    p.wrapSet(x, y - i, c.lighter(Double(i) * 0.06))
                    if i == 0 && rng.next() % 2 == 0 { p.wrapSet(x + 1, y, c.darker(0.12)) }
                }
            }
            // Darker grass clumps for depth.
            for _ in 0..<8 { p.wrapBlob(Int(rng.next() % 16), Int(rng.next() % 16), 1, RGBA(hex: 0x2C6F56)) }
            return p
        case "goldturf_top":
            var p = noiseFill(RGBA(hex: 0xC79A3B), rng: &rng, amount: 0.1)
            for _ in 0..<24 {
                let x = Int(rng.next() % 16), y = Int(rng.next() % 16), len = 2 + Int(rng.next() % 3)
                let c = rng.next() % 3 == 0 ? RGBA(hex: 0xF0D27F) : RGBA(hex: 0xA77A2A)
                for i in 0..<len { p.wrapSet(x + i, y - i / 2, c.darker(Double(i) * 0.05)) }
            }
            return p
        case "mossturf_side":
            return turfSide(top: RGBA(hex: 0x3F8F6B), light: RGBA(hex: 0x6FC392), deep: RGBA(hex: 0x2C6F56), rng: &rng)
        case "goldturf_side":
            return turfSide(top: RGBA(hex: 0xC79A3B), light: RGBA(hex: 0xEBC96B), deep: RGBA(hex: 0x9B732A), rng: &rng)
        case "clay":
            var p = TilePixels()
            for y in 0..<16 { for x in 0..<16 {
                let band = sin((Double(y) + sin(Double(x) / 16 * 2 * .pi) * 1.4) / 16 * 4 * .pi)
                var c = RGBA(hex: 0x8792A3)
                c = band > 0.25 ? c.lighter(0.12 + band * 0.05) : (band < -0.35 ? c.darker(0.10) : c)
                let n = (rng.nextFloat() - 0.5) * 0.05
                p[x, y] = n > 0 ? c.lighter(Double(n)) : c.darker(Double(-n))
            } }
            return p
        case "pebblebed":
            var p = noiseFill(RGBA(hex: 0x38363D), rng: &rng, amount: 0.06)
            let stones: [(Int, Int, Int, UInt32)] = [(3, 3, 2, 0x8E8A8B), (10, 4, 2, 0xA39A90), (6, 9, 2, 0x7C7D85), (13, 11, 2, 0x938A82), (1, 13, 1, 0x77757B), (9, 14, 1, 0x8A8688)]
            for (sx, sy, r, hex) in stones {
                let base = RGBA(hex: hex)
                for dy in -r...r { for dx in -r...r where dx * dx + dy * dy <= r * r + 1 {
                    let lit = (dx + dy) < 0
                    p.wrapSet(sx + dx, sy + dy, lit ? base.lighter(0.18) : base.darker(Double(dx + dy) * 0.04))
                } }
            }
            return p
        case "pale_sand":
            var p = noiseFill(RGBA(hex: 0xE3D5AE), rng: &rng, amount: 0.055)
            for y in 0..<16 { for x in 0..<16 {
                let ripple = sin(Double(x) * 0.75 + Double(y) * 0.38 + Double(variant) * 1.3)
                if ripple > 0.78 { p[x, y] = p[x, y].lighter(0.12) }
                else if ripple < -0.86 { p[x, y] = p[x, y].darker(0.09) }
            } }
            for _ in 0..<12 { p.wrapSet(Int(rng.next() % 16), Int(rng.next() % 16), RGBA(hex: 0xF5EDD1)) }
            for _ in 0..<6 { p.wrapSet(Int(rng.next() % 16), Int(rng.next() % 16), RGBA(hex: 0xB8A878)) }
            return p
        case "fen_mud":
            var p = noiseFill(RGBA(hex: 0x3E3A2E), rng: &rng, amount: 0.12)
            for _ in 0..<7 {
                let cx = Int(rng.next() % 16), cy = Int(rng.next() % 16)
                p.wrapSet(cx, cy, RGBA(hex: 0x777A60)); p.wrapSet(cx + 1, cy, RGBA(hex: 0x555842))
            }
            for _ in 0..<5 { p.wrapBlob(Int(rng.next() % 16), Int(rng.next() % 16), 1, RGBA(hex: 0x2C2A22)) }
            return p
        case "snowpack":
            var p = noiseFill(RGBA(hex: 0xEDF3FA), rng: &rng, amount: 0.04)
            for _ in 0..<8 {
                let cx = Int(rng.next() % 16), cy = Int(rng.next() % 16)
                p.wrapBlob(cx, cy, 1, RGBA(hex: 0xCBDDEE).lighter(Double(rng.next() % 8) * 0.02))
                p.wrapSet(cx, cy - 1, RGBA(hex: 0xF8FBFF))
            }
            return p
        case "rime_ice":
            var p = noiseFill(RGBA(hex: 0x9FD0E8), rng: &rng, amount: 0.09)
            for _ in 0..<5 {
                var x = Int(rng.next() % 16), y = Int(rng.next() % 16)
                for i in 0..<(5 + Int(rng.next() % 5)) {
                    p.wrapSet(x, y, RGBA(hex: 0xF2FCFF, a: 235))
                    x += (i % 2 == 0) ? 1 : (rng.next() % 2 == 0 ? 1 : -1)
                    y += 1
                }
            }
            for _ in 0..<5 { p.wrapSet(Int(rng.next() % 16), Int(rng.next() % 16), RGBA(hex: 0xC5E8F7)) }
            return p
        case "slate":
            var p = noiseFill(RGBA(hex: 0x5B5F70), rng: &rng, amount: 0.07)
            for y in 0..<16 { for x in 0..<16 {
                let layer = sin((Double(x) * 0.55 + Double(y) * 0.85 + Double(variant) * 0.2) / 16 * 6 * .pi)
                if layer > 0.55 { p[x, y] = p[x, y].lighter(0.12) }
                else if layer < -0.6 { p[x, y] = p[x, y].darker(0.14) }
            } }
            // Crack lines for stone texture.
            for _ in 0..<5 {
                let x0 = Int(rng.next() % 16), y0 = Int(rng.next() % 16)
                var x = x0, y = y0
                for _ in 0..<6 {
                    p.wrapSet(x, y, RGBA(hex: 0x3A3E4C))
                    if rng.next() % 2 == 0 { x += rng.next() % 2 == 0 ? 1 : -1 } else { y += rng.next() % 2 == 0 ? 1 : -1 }
                }
            }
            for _ in 0..<4 {
                let x = Int(rng.next() % 10), y = Int(rng.next() % 10)
                for i in 0..<4 { p.wrapSet(x + i, y + i / 2, RGBA(hex: 0x777C90)) }
            }
            return p
        case "chalkstone":
            var p = noiseFill(RGBA(hex: 0xD8D2C4), rng: &rng, amount: 0.045)
            for _ in 0..<10 {
                let x = Int(rng.next() % 16), y = Int(rng.next() % 16)
                p.wrapSet(x, y, RGBA(hex: 0xB2AA98)); p.wrapSet(x + 1, y, RGBA(hex: 0xE9E4D8))
            }
            return p
        case "basalt":
            var p = noiseFill(RGBA(hex: 0x2F2D36), rng: &rng, amount: 0.08)
            for y in 0..<16 { for x in 0..<16 {
                let col = x % 4
                if col == 0 { p[x, y] = RGBA(hex: 0x211F27).lighter(Double(rng.next() % 8) * 0.015) }
                else if col == 1 { p[x, y] = p[x, y].lighter(0.13) }
                else if col == 3 { p[x, y] = p[x, y].darker(0.10) }
            } }
            return p
        case "cinder_rock":
            var p = noiseFill(RGBA(hex: 0x1D1A21), rng: &rng, amount: 0.12)
            for _ in 0..<9 {
                let x = Int(rng.next() % 16), y = Int(rng.next() % 16)
                p.wrapSet(x, y, RGBA(hex: 0xFF7A2A))
                if rng.next() % 2 == 0 { p.wrapSet(x + 1, y, RGBA(hex: 0xB84A24)) }
            }
            return p
        case "deeprock":
            var p = noiseFill(RGBA(hex: 0x171120), rng: &rng, amount: 0.08)
            for _ in 0..<7 {
                let x = Int(rng.next() % 16), y = Int(rng.next() % 16)
                let c = rng.next() % 2 == 0 ? RGBA(hex: 0x2C1C3E) : RGBA(hex: 0x3D2657)
                for i in 0..<5 { p.wrapSet(x + i, y + (i % 2), c); p.wrapSet(x + i, y + 1 + (i % 2), c.darker(0.2)) }
            }
            return p
        default:
            return nil
        }
    }

    static func turfSide(top: RGBA, light: RGBA, deep: RGBA, rng: inout SplitMix64) -> TilePixels {
        var p = noiseFill(RGBA(hex: 0x6B4A38), rng: &rng, amount: 0.08)
        for x in 0..<16 {
            let fringe = 3 + Int(rng.next() % 2)
            for y in 0..<fringe {
                var c = top
                if y == 0 { c = light }
                else if y == fringe - 1 { c = deep }
                else if Int(rng.next() % 3) == 0 { c = light }
                p[x, y] = tone(c, x, y, 0.1)
            }
            if rng.next() % 3 == 0 { p[x, fringe] = deep.darker(0.05) }
            // Grass blades poking down.
            if rng.next() % 4 == 0 { p[x, fringe] = top.lighter(0.1) }
        }
        for _ in 0..<7 { p.wrapSet(Int(rng.next() % 16), 5 + Int(rng.next() % 11), RGBA(hex: 0x9B7B60)) }
        for _ in 0..<4 { p.wrapSet(Int(rng.next() % 16), 7 + Int(rng.next() % 8), RGBA(hex: 0x4D3429)) }
        return p
    }

    // MARK: Ores

    static func ore(_ key: String) -> TilePixels? {
        let map: [String: (RGBA, RGBA, RGBA, UInt32, UInt32, Int)] = [
            "coal_ore": (RGBA(hex: 0x1D1C22), RGBA(hex: 0x45444F), RGBA(hex: 0x8B8A98), 0x5B5F70, 0xC7C9D4, 5),
            "copper_ore": (RGBA(hex: 0x2F8A82), RGBA(hex: 0xD97932), RGBA(hex: 0xF6B25C), 0x5B5F70, 0xFFD38C, 5),
            "iron_ore": (RGBA(hex: 0x7A4E36), RGBA(hex: 0xB98B63), RGBA(hex: 0xE0BE94), 0x5B5F70, 0xF3E0CA, 5),
            "silver_ore": (RGBA(hex: 0x65708A), RGBA(hex: 0xDCE5F1), RGBA(hex: 0xFFFFFF), 0x5B5F70, 0xFFFFFF, 5),
            "lumen_crystal": (RGBA(hex: 0x0E5962), RGBA(hex: 0x4BE8D4), RGBA(hex: 0xB8FFF4), 0x2B2A35, 0xFFFFFF, 6),
            "voidglass_ore": (RGBA(hex: 0x1F1040), RGBA(hex: 0x6D3BC2), RGBA(hex: 0xFF5BEA), 0x171120, 0xFFB1F4, 6),
        ]
        guard let m = map[key] else { return nil }
        var rng = SplitMix64(seed: seed64(key, salt: 0x0FE5))
        // Host stone.
        var p: TilePixels
        switch m.3 {
        case 0x2B2A35: p = noiseFill(RGBA(hex: 0x2B2A35), rng: &rng, amount: 0.1)
        case 0x171120: p = noiseFill(RGBA(hex: 0x171120), rng: &rng, amount: 0.1)
        default: p = noiseFill(RGBA(hex: 0x5B5F70), rng: &rng, amount: 0.07)
        }
        // 4-6 crystal clusters.
        var clusters: [[Int]] = []
        for _ in 0..<m.5 {
            let cx = 2 + Int(rng.next() % 12), cy = 2 + Int(rng.next() % 12)
            var cells = [cy * 16 + cx]
            let shape = rng.next() % 3
            if shape == 0 { cells.append(cy * 16 + cx + 1) }
            else if shape == 1 { cells.append((cy + 1) * 16 + cx) }
            else { cells.append(cy * 16 + cx - 1); cells.append((cy + 1) * 16 + cx) }
            clusters.append(cells)
        }
        var filled: [Int: RGBA] = [:]
        for cells in clusters {
            for c in cells { filled[c] = m.2 }
            for c in cells {
                let x = c % 16, y = c / 16
                for (dx, dy) in [(1, 0), (-1, 0), (0, 1), (0, -1)] where p[x + dx, y + dy].a == 0 { _ = dx }
                for (dx, dy) in [(1, 0), (-1, 0), (0, 1), (0, -1)] {
                    let nx = x + dx, ny = y + dy
                    if (0..<16).contains(nx), (0..<16).contains(ny), filled[ny * 16 + nx] == nil {
                        p[nx, ny] = m.0
                    }
                }
            }
        }
        for (c, _) in filled {
            let x = c % 16, y = c / 16
            p[x, y] = ((x + y) % 3 == 0) ? m.1 : m.2
        }
        // One bright glint per cluster.
        if let glint = filled.keys.min() {
            let x = glint % 16, y = glint / 16
            p[x, y] = RGBA(hex: m.4)
        }
        if key == "lumen_crystal" || key == "voidglass_ore" {
            // Soft glow around crystals.
            for c in filled.keys {
                let x = c % 16, y = c / 16
                for (dx, dy) in [(1, 0), (-1, 0), (0, 1), (0, -1)] where (0..<16).contains(x + dx) && (0..<16).contains(y + dy) {
                    if filled[(y + dy) * 16 + x + dx] == nil && p[x + dx, y + dy] == p[x, y] {
                        p[x + dx, y + dy] = p[x + dx, y + dy].mixed(with: m.1, 0.22)
                    }
                }
            }
        }
        return p
    }

    // MARK: Wood and plants

    static func woodPlant(_ key: String, rng: inout SplitMix64) -> TilePixels? {
        if key.hasSuffix("_log_side") || key.hasSuffix("_log_top") || key == "glowcap_stem" {
            return logTile(key, rng: &rng)
        }
        if key.hasSuffix("_leaves") { return leaves(key, rng: &rng) }
        if key.hasSuffix("_sapling") { return sapling(key) }
        switch key {
        case "tall_grass": return blades(colors: [RGBA(hex: 0x4C9C6B), RGBA(hex: 0x7BC48C), RGBA(hex: 0x2F7556), RGBA(hex: 0xA9C46A)], rng: &rng, baseCount: 7, top: 2)
        case "reedstalk":
            var p = TilePixels()
            drawLine(&p, 4, 15, 5, 3, RGBA(hex: 0x4E8D5A), 2); drawLine(&p, 9, 15, 8, 4, RGBA(hex: 0x3E7450), 2); drawLine(&p, 12, 15, 13, 6, RGBA(hex: 0x5C9E66), 1)
            p[5, 3] = RGBA(hex: 0x7A5631); p[5, 4] = RGBA(hex: 0x7A5631); p[8, 4] = RGBA(hex: 0x6B4A2E); p[13, 6] = RGBA(hex: 0x7A5631)
            drawLine(&p, 3, 10, 1, 8, RGBA(hex: 0x5C9E66), 1); drawLine(&p, 10, 9, 13, 8, RGBA(hex: 0x4E8D5A), 1)
            return p
        case "hanging_vines":
            var p = TilePixels()
            for x in [1, 4, 7, 8, 11, 14] {
                let len = 8 + Int(rng.next() % 8)
                for y in 0..<len {
                    let c = rng.next() % 3 == 0 ? RGBA(hex: 0x6C8B4B) : RGBA(hex: 0x3F5A3B)
                    p[x + (y > len / 2 ? Int(rng.next() % 2) : 0), y] = c
                    if rng.next() % 4 == 0 && x < 15 { p[x + 1, y] = RGBA(hex: 0x577748) }
                }
            }
            return p
        case "glowcap":
            var p = TilePixels()
            // Stem and luminous cap.
            drawLine(&p, 8, 15, 8, 8, RGBA(hex: 0xBFD7C7), 2)
            for y in 5...8 { for x in 3...12 {
                let dx = Double(x) - 8.0, dy = Double(y) - 7.5
                if dx * dx / 26 + dy * dy / 4.5 <= 1 { p[x, y] = y <= 6 ? RGBA(hex: 0x74F3E2) : RGBA(hex: 0x2B9E9B) }
            } }
            for (x, y) in [(5, 6), (7, 5), (10, 6), (12, 7), (8, 7)] { p[x, y] = RGBA(hex: 0xC8FFF7) }
            return p
        default:
            return nil
        }
    }

    static func logTile(_ key: String, rng: inout SplitMix64) -> TilePixels? {
        let wood: (RGBA, RGBA, RGBA, RGBA, RGBA)
        switch key {
        case "umbrellawood_log_side": wood = (RGBA(hex: 0xB98545), RGBA(hex: 0xD9AB66), RGBA(hex: 0x875D33), RGBA(hex: 0xE6BD7E), RGBA(hex: 0x8B6035))
        case "umbrellawood_log_top": wood = (RGBA(hex: 0xD2A25E), RGBA(hex: 0xE9C382), RGBA(hex: 0x9B6B3A), RGBA(hex: 0xF0CF92), RGBA(hex: 0x7B522D))
        case "fenwillow_log_side": wood = (RGBA(hex: 0x4E5634), RGBA(hex: 0x6B744A), RGBA(hex: 0x363D28), RGBA(hex: 0x798256), RGBA(hex: 0x2C3222))
        case "fenwillow_log_top": wood = (RGBA(hex: 0x5D6540), RGBA(hex: 0x7A8458), RGBA(hex: 0x3E452C), RGBA(hex: 0x889165), RGBA(hex: 0x303622))
        case "frostpine_log_side": wood = (RGBA(hex: 0x7A4737), RGBA(hex: 0x9D604C), RGBA(hex: 0x543126), RGBA(hex: 0xB2745C), RGBA(hex: 0x3C221B))
        case "frostpine_log_top": wood = (RGBA(hex: 0x8A5441), RGBA(hex: 0xAC725B), RGBA(hex: 0x5E392C), RGBA(hex: 0xBE876D), RGBA(hex: 0x492C22))
        case "glowcap_stem":
            var p = noiseFill(RGBA(hex: 0x7A9D94), rng: &rng, amount: 0.08)
            for x in stride(from: 1, to: 16, by: 4) { for y in 0..<16 { p[x, y] = p[x, y].lighter(0.15); p[x + 1, y] = p[x + 1, y].darker(0.08) } }
            for _ in 0..<6 { p.wrapSet(Int(rng.next() % 16), Int(rng.next() % 16), RGBA(hex: 0xA7E7D9)) }
            return p
        default: return nil
        }
        var p = TilePixels()
        if key.hasSuffix("_side") {
            if key == "frostpine_log_side" {
                // Use the same bark style as other logs.
            }
            p.fill(wood.0)
            // Fine vertical bark streaks, one tile per block face.
            for x in 0..<16 {
                for y in 0..<16 {
                    var c = wood.0
                    let streak = (x + (y / 4)) % 5
                    if streak == 0 { c = wood.2 }
                    else if streak == 1 { c = wood.1 }
                    let n = (rng.nextFloat() - 0.5) * 0.05
                    p[x, y] = n > 0 ? c.lighter(Double(n)) : c.darker(Double(-n))
                }
            }
            // A few small knots.
            for _ in 0..<4 {
                let x = Int(rng.next() % 16), y = Int(rng.next() % 16)
                p.wrapSet(x, y, wood.2)
                p.wrapSet(x + 1, y, wood.3)
            }
            return p
        }
        // End grain: off-centre growth rings.
        let cx = 6.2 + Double(rng.next() % 3) * 0.4, cy = 7.5
        p.fill(wood.0)
        for y in 0..<16 { for x in 0..<16 {
            let d = hypot(Double(x) - cx, Double(y) - cy) + sin(atan2(Double(y) - cy, Double(x) - cx) * 2) * 0.35
            let ring = Int(d.rounded()) % 3
            p[x, y] = ring == 0 ? wood.2 : (ring == 1 ? wood.0 : wood.1)
            if x == 0 || y == 0 || x == 15 || y == 15 { p[x, y] = wood.2 }
        } }
        p[Int(cx.rounded()), Int(cy)] = wood.4
        return p
    }

    static func leaves(_ key: String, rng: inout SplitMix64) -> TilePixels {
        let palettes: [String: [UInt32]] = [
            "umbrellawood_leaves": [0x3F6B3A, 0x5F8F46, 0x86B352, 0xB7D96A],
            "fenwillow_leaves": [0x2A4F40, 0x3E6F52, 0x5E8F65, 0x85B77F],
            "frostpine_leaves": [0x1A3F40, 0x2E5F57, 0x4C7F6E, 0x7FA893],
        ]
        let pal = (palettes[key] ?? palettes["umbrellawood_leaves"]!).map { RGBA(hex: $0) }
        var p = TilePixels()
        // Start fully transparent.
        for i in 0..<256 { p.p[i] = RGBA(0, 0, 0, 0) }
        // A few clear leaf clusters.
        let clusters: [(Int, Int, Int)] = [(4, 4, 3), (10, 3, 3), (13, 8, 2), (7, 10, 3), (2, 12, 2), (11, 13, 2)]
        for (cx, cy, r) in clusters {
            for dy in -r...r {
                for dx in -r...r where dx * dx + dy * dy <= r * r + 1 {
                    let x = (cx + dx + 16) % 16
                    let y = (cy + dy + 16) % 16
                    let shade = (dx + dy) < 0 ? 2 : 1
                    let c = pal[min(shade, pal.count - 1)]
                    p[x, y] = c
                }
            }
        }
        // Small highlight dots.
        for _ in 0..<6 {
            let x = Int(rng.next() % 16), y = Int(rng.next() % 16)
            if p[x, y].a > 0 { p[x, y] = pal[3] }
        }
        return p
    }

    static func sapling(_ key: String) -> TilePixels {
        var p = TilePixels()
        let leaf: RGBA
        switch key {
        case "fenwillow_sapling": leaf = RGBA(hex: 0x5E8F65)
        case "frostpine_sapling": leaf = RGBA(hex: 0x3E7D73)
        default: leaf = RGBA(hex: 0x9BAF4C)
        }
        drawLine(&p, 8, 15, 8, 7, RGBA(hex: 0x7E5633), 1)
        for (x, y) in [(8, 3), (7, 4), (9, 4), (6, 5), (10, 5), (8, 5), (7, 6), (9, 6), (5, 7), (11, 7), (8, 8)] { p[x, y] = leaf }
        for (x, y) in [(4, 9), (12, 9), (7, 10), (9, 11)] { p[x, y] = leaf.darker(0.18) }
        for (x, y) in [(7, 4), (10, 5), (8, 3)] { p[x, y] = leaf.lighter(0.25) }
        outlineMask(&p)
        return p
    }

    static func blades(colors: [RGBA], rng: inout SplitMix64, baseCount: Int, top: Int) -> TilePixels {
        var p = TilePixels()
        for i in 0..<baseCount {
            let x = 1 + i * 14 / max(1, baseCount - 1)
            let lean = Int(rng.next() % 5) - 2
            let topY = top + Int(rng.next() % 5)
            let c = colors[Int(rng.next() % UInt64(colors.count))]
            var px = x, py = 15
            while py >= topY {
                p[clamp(px, 0, 15), py] = py < topY + 3 ? c.lighter(0.22) : c
                if py % 2 == 0 && px != x + lean { px += px < x + lean ? 1 : -1 }
                py -= 1
            }
        }
        outlineMask(&p, alpha: 0)
        return p
    }

    static func crop(_ key: String, kind: String) -> TilePixels {
        // Stage is the trailing digit.
        let stage = key.last.flatMap { Int(String($0)) } ?? 0
        let s = max(0, min(3, stage))
        var rng = SplitMix64(seed: 0xC409 &+ seed64(kind))
        var p = TilePixels()
        let stem = RGBA(hex: 0x4F8951)
        let heights = [5, 8, 12, 15]
        let count = 1 + s
        for i in 0..<count {
            let bx = 8 + (i - (count - 1) / 2) * (s >= 2 ? 3 : 2)
            let h = max(3, heights[s] - Int(rng.next() % 3))
            drawLine(&p, bx, 15, bx + (i - 1), 15 - h, stem.darker(Double(i) * 0.08), 1)
            // Leaves.
            let leafY = 15 - h + 3
            p[clamp(bx - 1, 0, 15), leafY] = stem.lighter(0.18); p[clamp(bx + 1, 0, 15), leafY + 2] = stem.lighter(0.08)
            let topY = 15 - h
            switch kind {
            case "emberberry":
                if s >= 2 {
                    for (dx, dy) in [(-2, 0), (2, 1), (-1, 3), (1, 4), (0, -1)] {
                        let x = clamp(bx + dx, 0, 15), y = clamp(topY + dy, 0, 15)
                        if s == 3 || (dx + dy) % 2 == 0 { p[x, y] = RGBA(hex: 0xF06A3B); p[clamp(x - 1, 0, 15), y] = RGBA(hex: 0xB63A2E) }
                    }
                    if s == 3 { p[bx, topY] = RGBA(hex: 0xFFC06B); p[clamp(bx + 1, 0, 15), clamp(topY + 1, 0, 15)] = RGBA(hex: 0xFF8B4A) }
                } else if s == 1 { p[bx, topY] = stem.lighter(0.3) }
            case "moonwheat":
                let grain = RGBA(hex: 0xE8E2B5), glow = RGBA(hex: 0xBFEAF2)
                if s >= 1 {
                    for dy in 0..<min(4, 2 + s) {
                        let y = clamp(topY + dy, 0, 15)
                        p[clamp(bx, 0, 15), y] = grain
                        if s >= 2 { p[clamp(bx + (dy % 2 == 0 ? 1 : -1), 0, 15), y] = glow }
                    }
                    if s == 3 { p[bx, clamp(topY - 1, 0, 15)] = RGBA(hex: 0xFFFFFF); p[bx, topY] = glow.lighter(0.3) }
                }
            case "sunroot":
                if s >= 1 {
                    let leaf = RGBA(hex: 0x4E9B55), light = RGBA(hex: 0x8ACB6B)
                    p[clamp(bx - 2, 0, 15), clamp(topY + 1, 0, 15)] = leaf
                    p[clamp(bx + 2, 0, 15), clamp(topY + 2, 0, 15)] = leaf
                    p[clamp(bx - 1, 0, 15), clamp(topY, 0, 15)] = light
                    p[clamp(bx + 1, 0, 15), clamp(topY, 0, 15)] = light
                    if s >= 2 { p[bx, 14] = RGBA(hex: 0xD98C36); p[bx + 1, 14] = RGBA(hex: 0xF2B04E); p[bx, 13] = RGBA(hex: 0xF2B04E) }
                    if s == 3 { p[bx - 1, 14] = RGBA(hex: 0xB56D2C); p[bx + 1, 13] = RGBA(hex: 0xFFCE6A) }
                }
            default: break
            }
        }
        if s == 0 {
            // Seedlings still get a tiny two-leaf sprout.
            p[8, 14] = RGBA(hex: 0x6CA75D); p[7, 13] = RGBA(hex: 0x8CC474); p[9, 13] = RGBA(hex: 0x57924E)
        }
        outlineMask(&p, alpha: 0)
        return p
    }

    // MARK: Building blocks

}
