import Foundation

extension TexturePainter {
    static func woodColor(_ prefix: String) -> (RGBA, RGBA, RGBA) {
        if prefix.contains("fenwillow") { return (RGBA(hex: 0x596044), RGBA(hex: 0x767E5A), RGBA(hex: 0x3B402D)) }
        if prefix.contains("frostpine") { return (RGBA(hex: 0x86513F), RGBA(hex: 0xA86B54), RGBA(hex: 0x5C362A)) }
        return (RGBA(hex: 0xB98548), RGBA(hex: 0xDBAB68), RGBA(hex: 0x855D33))
    }

    static func planksTile(_ prefix: String, rng: inout SplitMix64) -> TilePixels {
        let (base, light, dark) = woodColor(prefix)
        var p = TilePixels()
        for board in 0..<4 {
            let y0 = board * 4
            let joint = (board % 2 == 0) ? 5 + Int(rng.next() % 3) : 10 + Int(rng.next() % 3)
            let boardTone = board % 2 == 0 ? 0.04 : -0.03
            for y in y0..<(y0 + 4) { for x in 0..<16 {
                var c = base.lighter(max(0, boardTone + Double(Int(rng.next() % 7) - 3) * 0.012))
                if y == y0 { c = light } else if y == y0 + 3 { c = dark } else if y == y0 + 2 { c = base.darker(0.06) }
                if x == joint { c = dark.darker(0.2) }
                p[x, y] = c
            } }
            // Grain streaks.
            for _ in 0..<3 {
                let gy = y0 + 1 + Int(rng.next() % 2), gx = Int(rng.next() % 11)
                for i in 0..<3 { p.wrapSet(gx + i, gy, dark.lighter(Double(i) * 0.04)) }
            }
            // Two nail pixels.
            let nx = (joint + 2) % 16
            p[nx, y0 + 1] = RGBA(hex: 0x4A4650); p[nx, y0 + 2] = RGBA(hex: 0x7C7A86)
        }
        return p
    }

    static func brickTile(_ base: RGBA, _ light: RGBA, _ dark: RGBA, _ mortar: RGBA, rowHeight: Int, brickWidth: Int, rng: inout SplitMix64) -> TilePixels {
        var p = TilePixels()
        let rowsCount = 16 / rowHeight
        for y in 0..<16 { for x in 0..<16 {
            let row = y / rowHeight
            let offset = (row % 2) * (brickWidth / 2)
            let bx = (x + offset) % brickWidth
            let by = y % rowHeight
            var c = base.lighter(Double(Int(rng.next() % 9) - 4) * 0.015)
            if by == rowHeight - 1 || bx == brickWidth - 1 { c = mortar }
            else if by == 0 || bx == 0 { c = light }
            else if by == rowHeight - 2 { c = base.darker(0.08) }
            if row >= rowsCount { c = mortar }
            p[x, y] = c
        } }
        return p
    }

    static func building(_ key: String) -> TilePixels? {
        if key.hasSuffix("_planks") {
            var rng = SplitMix64(seed: 0x504C414E4B53 &+ UInt64(key.count))
            return planksTile(key, rng: &rng)
        }
        var rng = SplitMix64(seed: seed64(key, salt: 0xB017D))
        switch key {
        case "cut_slate":
            var p = noiseFill(RGBA(hex: 0x62687C), rng: &rng, amount: 0.05)
            for i in 0..<16 {
                p[i, 0] = RGBA(hex: 0x7D849B); p[0, i] = RGBA(hex: 0x7D849B)
                p[i, 15] = RGBA(hex: 0x3A3E4C); p[15, i] = RGBA(hex: 0x3A3E4C)
            }
            for i in 2..<14 { p[i, 2] = RGBA(hex: 0x737A91).mixed(with: p[i, 2], 0.6) }
            return p
        case "slate_brick":
            return brickTile(RGBA(hex: 0x5A6074), RGBA(hex: 0x7A8298), RGBA(hex: 0x474C5C), RGBA(hex: 0x2E323E), rowHeight: 4, brickWidth: 8, rng: &rng)
        case "chalk_brick":
            return brickTile(RGBA(hex: 0xD2CCBD), RGBA(hex: 0xEEEAE0), RGBA(hex: 0xB8B1A0), RGBA(hex: 0x928C7E), rowHeight: 4, brickWidth: 8, rng: &rng)
        case "clay_brick":
            return brickTile(RGBA(hex: 0xA9624B), RGBA(hex: 0xC98267), RGBA(hex: 0x874838), RGBA(hex: 0x5F3A32), rowHeight: 4, brickWidth: 8, rng: &rng)
        case "glass":
            var p = TilePixels()
            p.fill(RGBA(hex: 0xBFE8E5, a: 38))
            for i in 0..<16 {
                p[i, 0] = RGBA(hex: 0xE6FAF8, a: 190); p[i, 15] = RGBA(hex: 0x80BFC2, a: 160)
                p[0, i] = RGBA(hex: 0xD5F2F0, a: 170); p[15, i] = RGBA(hex: 0x8FCDD0, a: 160)
            }
            for (x, y) in [(3, 10), (4, 9), (5, 8), (6, 7), (7, 6), (11, 5), (12, 4)] { p[x, y] = RGBA(hex: 0xFFFFFF, a: 125) }
            return p
        case "tinted_glass":
            var p = TilePixels()
            p.fill(RGBA(hex: 0x3B2C55, a: 110))
            for i in 0..<16 {
                p[i, 0] = RGBA(hex: 0x8066A6, a: 190); p[i, 15] = RGBA(hex: 0x261B3B, a: 190)
                p[0, i] = RGBA(hex: 0x725891, a: 185); p[15, i] = RGBA(hex: 0x2A1D40, a: 185)
            }
            for (x, y) in [(4, 11), (5, 10), (6, 9), (12, 5), (13, 4)] { p[x, y] = RGBA(hex: 0xD5B9FF, a: 130) }
            return p
        case "thatch":
            var p = noiseFill(RGBA(hex: 0xC2913F), rng: &rng, amount: 0.1)
            for _ in 0..<28 {
                let x = Int(rng.next() % 16), y = Int(rng.next() % 16), len = 3 + Int(rng.next() % 4)
                let c = rng.next() % 2 == 0 ? RGBA(hex: 0xE2B45B) : RGBA(hex: 0x8E612D)
                for i in 0..<len { p.wrapSet(x + i / 2, y + i, c) }
            }
            for y in stride(from: 3, to: 16, by: 4) { for x in 0..<16 { p[x, y] = p[x, y].darker(0.15) } }
            return p
        case "ladder":
            var p = TilePixels()
            for y in 0..<16 {
                p[2, y] = RGBA(hex: 0x7D5631); p[3, y] = RGBA(hex: 0xB1834D)
                p[12, y] = RGBA(hex: 0x7D5631); p[13, y] = RGBA(hex: 0xB1834D)
            }
            for y in stride(from: 2, to: 16, by: 4) {
                for x in 2...13 { p[x, y] = RGBA(hex: 0xA67943); if y + 1 < 16 { p[x, y + 1] = RGBA(hex: 0x6B492B) } }
            }
            outlineMask(&p, alpha: 0)
            return p
        default:
            break
        }
        if key.hasPrefix("woven_") {
            let colorHex: [String: UInt32] = ["white": 0xE8E1D2, "teal": 0x2F8F86, "amber": 0xD29336, "violet": 0x7752B5,
                                              "moss": 0x5B7A45, "rose": 0xB85C77, "slate": 0x586174, "sand": 0xC8AE7D]
            let name = String(key.dropFirst("woven_".count))
            let base = RGBA(hex: colorHex[name] ?? 0xB0A89A)
            var p = TilePixels()
            for y in 0..<16 { for x in 0..<16 {
                let over = ((x / 2) + (y / 2)) % 2 == 0
                var c = over ? base.lighter(0.13) : base.darker(0.10)
                if x % 2 == 0 && over { c = c.lighter(0.06) }
                if y % 4 == 3 { c = base.darker(0.16) }
                p[x, y] = c
            } }
            for i in 0..<16 { p[i, 0] = base.lighter(0.2); p[0, i] = base.lighter(0.12); p[i, 15] = base.darker(0.24); p[15, i] = base.darker(0.18) }
            return p
        }
        switch key {
        case "copper_block":
            var p = noiseFill(RGBA(hex: 0xC46F33), rng: &rng, amount: 0.07)
            metalFrame(&p, light: RGBA(hex: 0xF0A45A), dark: RGBA(hex: 0x7A3F24), accent: RGBA(hex: 0x2B8F89))
            for (x, y) in [(3, 3), (12, 3), (3, 12), (12, 12)] { p[x, y] = RGBA(hex: 0x8DE0D2) }
            return p
        case "iron_block":
            var p = noiseFill(RGBA(hex: 0x9AA3AE), rng: &rng, amount: 0.05)
            metalFrame(&p, light: RGBA(hex: 0xDDE4EC), dark: RGBA(hex: 0x515967), accent: RGBA(hex: 0xDDE4EC))
            for i in 4..<12 { p[i, 4] = RGBA(hex: 0xC8D0D9); p[11, i] = RGBA(hex: 0x77818D) }
            return p
        case "silver_block":
            var p = noiseFill(RGBA(hex: 0xDDE6F1), rng: &rng, amount: 0.04)
            metalFrame(&p, light: RGBA(hex: 0xFFFFFF), dark: RGBA(hex: 0x8996AA), accent: RGBA(hex: 0xB5DBEA))
            for (x, y) in [(3, 3), (12, 3), (3, 12), (12, 12)] { p[x, y] = RGBA(hex: 0x91A4BC) }
            for i in 5..<10 { p[i, 16 - i] = RGBA(hex: 0xFFFFFF) }
            return p
        case "voidglass_block":
            var p = noiseFill(RGBA(hex: 0x2A1647), rng: &rng, amount: 0.08)
            metalFrame(&p, light: RGBA(hex: 0x8B55D9), dark: RGBA(hex: 0x120A22), accent: RGBA(hex: 0xFF5BEA))
            for (x, y) in [(7, 6), (8, 7), (8, 6), (7, 7), (6, 8), (9, 8)] { p[x, y] = RGBA(hex: 0xC28CFF); p[x + 1, y] = RGBA(hex: 0x6D3BC2) }
            p[8, 6] = RGBA(hex: 0xFFC4F6)
            return p
        default:
            return nil
        }
    }

    static func metalFrame(_ p: inout TilePixels, light: RGBA, dark: RGBA, accent: RGBA) {
        for i in 0..<16 {
            p[i, 0] = light; p[0, i] = light
            p[i, 15] = dark; p[15, i] = dark
        }
        for i in 2..<14 { p[i, 2] = p[i, 2].mixed(with: accent, 0.28); p[2, i] = p[2, i].mixed(with: accent, 0.2) }
        for i in 0..<16 { p[i, 1] = p[i, 1].lighter(0.06) }
    }

    // MARK: Useful blocks and mechanisms

    static func useful(_ key: String) -> TilePixels? {
        var rng = SplitMix64(seed: seed64(key, salt: 0x05EF01))
        switch key {
        case "workbench_top":
            var p = planksTile("umbrellawood", rng: &rng)
            for i in 0..<16 { p[i, 4] = RGBA(hex: 0x6F4A2B); p[i, 11] = RGBA(hex: 0x6F4A2B); p[4, i] = RGBA(hex: 0x6F4A2B); p[11, i] = RGBA(hex: 0x6F4A2B) }
            for (x, y) in [(1, 1), (13, 1), (14, 1), (13, 2), (2, 12), (1, 13), (14, 14), (12, 13)] { p[x, y] = RGBA(hex: 0x7C8492) }
            p[7, 7] = RGBA(hex: 0xD9AB66); p[8, 8] = RGBA(hex: 0xD9AB66)
            return p
        case "workbench_side":
            var p = planksTile("umbrellawood", rng: &rng)
            for x in 1...14 { p[x, 11] = RGBA(hex: 0x5E3F27); p[x, 12] = RGBA(hex: 0x7B5432) }
            for y in 2...10 { p[2, y] = RGBA(hex: 0x5E3F27); p[13, y] = RGBA(hex: 0x5E3F27) }
            p[7, 6] = RGBA(hex: 0xB8C0CA); p[8, 6] = RGBA(hex: 0x8A919C)
            return p
        case "kiln_side", "kiln_front", "kiln_top", "kiln_bottom":
            if key == "kiln_top" {
                var p = brickTile(RGBA(hex: 0x7D756B), RGBA(hex: 0xA69D90), RGBA(hex: 0x5D564F), RGBA(hex: 0x423D38), rowHeight: 8, brickWidth: 8, rng: &rng)
                for y in 5...10 { for x in 5...10 { p[x, y] = RGBA(hex: 0x2A2422) } }
                for (x, y) in [(6, 7), (8, 6), (9, 8), (7, 9)] { p[x, y] = RGBA(hex: 0xF08A38) }
                return p
            }
            if key == "kiln_bottom" { return brickTile(RGBA(hex: 0x6B645C), RGBA(hex: 0x8E877C), RGBA(hex: 0x4D4741), RGBA(hex: 0x393531), rowHeight: 8, brickWidth: 8, rng: &rng) }
            var p = brickTile(RGBA(hex: 0x7D756B), RGBA(hex: 0xA69D90), RGBA(hex: 0x5D564F), RGBA(hex: 0x423D38), rowHeight: 4, brickWidth: 8, rng: &rng)
            // Arched mouth.
            for y in 6...15 { for x in 4...11 {
                let top = y == 6 && (x == 4 || x == 11)
                if !top { p[x, y] = y > 10 ? RGBA(hex: 0x1C1718) : RGBA(hex: 0x2E2222) }
            } }
            for x in 5...10 { p[x, 5] = RGBA(hex: 0xA69D90) }
            for (x, y) in [(5, 12), (7, 13), (9, 12), (6, 14), (10, 14)] { p[x, y] = RGBA(hex: 0xF27B30) }
            for (x, y) in [(6, 13), (8, 14)] { p[x, y] = RGBA(hex: 0xFFD06A) }
            if key == "kiln_front" { for x in 5...10 { p[x, 4] = RGBA(hex: 0x3C3633) } }
            return p
        case "forge_side", "forge_front", "forge_top":
            if key == "forge_top" {
                var p = noiseFill(RGBA(hex: 0x3B3638), rng: &rng, amount: 0.12)
                for _ in 0..<12 { let x = Int(rng.next() % 12) + 2, y = Int(rng.next() % 12) + 2; p[x, y] = RGBA(hex: rng.next() % 2 == 0 ? 0xF07A30 : 0xFFB24A) }
                for i in 0..<16 { p[i, 0] = RGBA(hex: 0x6A625F); p[0, i] = RGBA(hex: 0x6A625F); p[i, 15] = RGBA(hex: 0x242124); p[15, i] = RGBA(hex: 0x242124) }
                return p
            }
            var p = brickTile(RGBA(hex: 0x4A4448), RGBA(hex: 0x6C6468), RGBA(hex: 0x322E32), RGBA(hex: 0x211E22), rowHeight: 4, brickWidth: 8, rng: &rng)
            if key == "forge_front" {
                for x in 3...12 { p[x, 8] = RGBA(hex: 0x1A1518); p[x, 9] = RGBA(hex: 0x1A1518); p[x, 10] = RGBA(hex: 0xFF8A32) }
                for x in 4...11 { p[x, 7] = RGBA(hex: 0x6A625F) }
                for (x, y) in [(4, 9), (6, 8), (8, 9), (10, 8), (11, 9)] { p[x, y] = RGBA(hex: 0xFFD06A) }
                for y in 11...15 { p[5, y] = RGBA(hex: 0x262226); p[10, y] = RGBA(hex: 0x262226) }
            }
            return p
        case "anvil_top":
            var p = noiseFill(RGBA(hex: 0x3F444D), rng: &rng, amount: 0.07)
            for i in 0..<16 { p[i, 0] = RGBA(hex: 0x8B95A3); p[0, i] = RGBA(hex: 0x77818E); p[i, 15] = RGBA(hex: 0x1C1F25); p[15, i] = RGBA(hex: 0x22262D) }
            for (x, y) in [(3, 3), (12, 3), (12, 12), (3, 12)] { p[x, y] = RGBA(hex: 0x9BA5B2) }
            p[7, 7] = RGBA(hex: 0x5D6573); p[8, 8] = RGBA(hex: 0x5D6573)
            return p
        case "anvil_side":
            var p = noiseFill(RGBA(hex: 0x363B43), rng: &rng, amount: 0.07)
            for x in 0..<16 { p[x, 0] = RGBA(hex: 0x8993A0); p[x, 1] = RGBA(hex: 0x666F7C); p[x, 2] = RGBA(hex: 0x262A31) }
            for x in 4...11 { for y in 3...7 { p[x, y] = RGBA(hex: 0x454B56) } }
            for x in 2...13 { for y in 8...15 { p[x, y] = RGBA(hex: 0x2B2F37) } }
            for x in 2...13 { p[x, 8] = RGBA(hex: 0x555C68) }
            for y in 3...7 { p[4, y] = RGBA(hex: 0x5F6774); p[11, y] = RGBA(hex: 0x242830) }
            return p
        case "crate_top":
            var p = planksTile("umbrellawood", rng: &rng)
            for i in 0..<16 { p[i, 0] = RGBA(hex: 0x5A3C25); p[i, 15] = RGBA(hex: 0x5A3C25); p[0, i] = RGBA(hex: 0x5A3C25); p[15, i] = RGBA(hex: 0x5A3C25) }
            for (x, y) in [(2, 2), (13, 2), (2, 13), (13, 13)] { p[x, y] = RGBA(hex: 0xC7CBD3) }
            for i in 4...11 { p[i, 7] = RGBA(hex: 0x6D4A2E); p[i, 8] = RGBA(hex: 0x8A623C) }
            return p
        case "crate_side":
            var p = planksTile("umbrellawood", rng: &rng)
            for i in 0..<16 { p[i, 0] = RGBA(hex: 0x5E3F27); p[i, 15] = RGBA(hex: 0x5E3F27); p[0, i] = RGBA(hex: 0x5E3F27); p[15, i] = RGBA(hex: 0x5E3F27) }
            for i in 2..<14 { p[i, i] = RGBA(hex: 0x6B482B); p[i, 15 - i] = RGBA(hex: 0x93683F) }
            for (x, y) in [(4, 4), (5, 5), (6, 6), (7, 7), (8, 8), (9, 9), (10, 10), (11, 11), (11, 4), (10, 5), (9, 6), (8, 7), (7, 8), (6, 9), (5, 10), (4, 11)] { p[x, y] = RGBA(hex: 0x777B86) }
            return p
        case "bedroll_top":
            var p = noiseFill(RGBA(hex: 0xB6595D), rng: &rng, amount: 0.06)
            for x in 0..<16 { for y in 0..<16 {
                if x < 2 || x > 13 { p[x, y] = RGBA(hex: 0xE0B88D) }
                else if (x + y) % 5 == 0 { p[x, y] = p[x, y].lighter(0.16) }
                else if x == 5 { p[x, y] = RGBA(hex: 0x7D3D48) }
            } }
            for x in 3...12 { for y in 2...5 { p[x, y] = RGBA(hex: 0xE7E0D2) } }
            return p
        case "torch":
            var p = TilePixels()
            for y in 8...15 { p[7, y] = RGBA(hex: 0x8A6238); p[8, y] = RGBA(hex: 0x5F4227) }
            for y in 4...7 { for x in 6...9 {
                let hot = y <= 5 || x == 7 || x == 8
                if !(x == 6 && y == 4) && !(x == 9 && y == 4) { p[x, y] = hot ? RGBA(hex: 0xFFD46A) : RGBA(hex: 0xF07B2E) }
            } }
            p[7, 3] = RGBA(hex: 0xFFF2B0); p[8, 3] = RGBA(hex: 0xFFD46A); p[6, 5] = RGBA(hex: 0xFFB24A)
            outlineMask(&p, alpha: 0, color: RGBA(hex: 0x4A2E1C))
            return p
        case "lantern":
            var p = TilePixels()
            for y in 2...13 { for x in 4...11 {
                let frame = x == 4 || x == 11 || y == 2 || y == 13 || y == 8
                if frame { p[x, y] = RGBA(hex: 0xC18A3E) }
                else { p[x, y] = (x + y) % 3 == 0 ? RGBA(hex: 0xA7FFF0) : RGBA(hex: 0x55D8CE) }
            } }
            for x in 6...9 { p[x, 1] = RGBA(hex: 0x8D652F) }
            p[7, 5] = RGBA(hex: 0xE8FFF9); p[7, 6] = RGBA(hex: 0xE8FFF9); p[8, 9] = RGBA(hex: 0xE8FFF9)
            for x in 5...10 { p[x, 14] = RGBA(hex: 0x8D652F) }
            outlineMask(&p, alpha: 0, color: RGBA(hex: 0x3A2A1A))
            return p
        case "lumen_lamp_side", "lumen_lamp_top":
            var p = noiseFill(RGBA(hex: 0x23444A), rng: &rng, amount: 0.08)
            metalFrame(&p, light: RGBA(hex: 0x8CB9B8), dark: RGBA(hex: 0x122226), accent: RGBA(hex: 0x7BF6E7))
            if key == "lumen_lamp_top" {
                for y in 4...11 { for x in 4...11 {
                    let d = abs(Double(x) - 7.5) + abs(Double(y) - 7.5)
                    let c: RGBA = d < 2.5 ? RGBA(hex: 0xEAFFFA) : (d < 4.5 ? RGBA(hex: 0x70EFE2) : RGBA(hex: 0x2D9D9A))
                    p[x, y] = c
                } }
            } else {
                for y in 4...11 { for x in 4...11 {
                    let core = abs(Double(x) - 7.5) < 2.2 && abs(Double(y) - 7.5) < 3.6
                    if core {
                        p[x, y] = (x + y) % 3 == 0 ? RGBA(hex: 0xD9FFFA) : RGBA(hex: 0x63ECE0)
                    } else {
                        p[x, y] = RGBA(hex: 0x2B8F92)
                    }
                } }
                for y in 4...11 { p[4, y] = RGBA(hex: 0x8BC7C6); p[11, y] = RGBA(hex: 0x16373C) }
            }
            return p
        case "farm_plot_top":
            var p = noiseFill(RGBA(hex: 0x5B3D2B), rng: &rng, amount: 0.1)
            for y in stride(from: 2, to: 16, by: 4) { for x in 0..<16 { p[x, y] = RGBA(hex: 0x40291E); p[x, y + 1] = RGBA(hex: 0x745038) } }
            for (x, y) in [(2, 4), (9, 8), (5, 12), (13, 13), (11, 5)] { p[x, y] = RGBA(hex: 0x8A6A4D) }
            return p
        case "farm_plot_side":
            var p = noiseFill(RGBA(hex: 0x6B4A38), rng: &rng, amount: 0.09)
            for x in 0..<16 { p[x, 0] = RGBA(hex: 0x4E3526); p[x, 1] = RGBA(hex: 0x4A3123); p[x, 2] = RGBA(hex: 0x77543D) }
            for _ in 0..<7 { p.wrapSet(Int(rng.next() % 16), 5 + Int(rng.next() % 10), RGBA(hex: 0x9A7A5D)) }
            return p
        case "rain_barrel_side":
            var p = TilePixels()
            for y in 0..<16 { for x in 0..<16 {
                let stave = x % 4
                var c = stave == 0 ? RGBA(hex: 0x7E5734) : (stave == 1 ? RGBA(hex: 0xB68651) : RGBA(hex: 0x987041))
                if y == 2 || y == 3 || y == 12 || y == 13 { c = y % 2 == 0 ? RGBA(hex: 0x7E8794) : RGBA(hex: 0x4D5560) }
                p[x, y] = c
            } }
            for x in 0..<16 { p[x, 0] = RGBA(hex: 0x5C3D25); p[x, 15] = RGBA(hex: 0x4C311E) }
            return p
        case "rain_barrel_top":
            var p = noiseFill(RGBA(hex: 0x7E5734), rng: &rng, amount: 0.08)
            for i in 0..<16 { p[i, 0] = RGBA(hex: 0xB68651); p[0, i] = RGBA(hex: 0xA67846); p[i, 15] = RGBA(hex: 0x52361F); p[15, i] = RGBA(hex: 0x5C3D25) }
            for y in 3...12 { for x in 3...12 {
                let dx = Double(x) - 7.5, dy = Double(y) - 7.5
                let d = dx * dx + dy * dy
                if d < 22.0 { p[x, y] = (x + y) % 4 == 0 ? RGBA(hex: 0x87D5DA) : RGBA(hex: 0x3F8F9D) }
            } }
            return p
        case "sign":
            var p = TilePixels()
            for y in 2...9 { for x in 2...13 {
                let c: RGBA
                if x == 2 || x == 13 || y == 2 || y == 9 {
                    c = RGBA(hex: 0x6B492B)
                } else {
                    c = RGBA(hex: 0xB68651).lighter(Double((x + y) % 3) * 0.03)
                }
                p[x, y] = c
            } }
            for y in 10...15 { p[7, y] = RGBA(hex: 0x7C5633); p[8, y] = RGBA(hex: 0x5C3D25) }
            for (x, y) in [(4, 4), (5, 4), (6, 4), (8, 4), (9, 4), (10, 4), (4, 6), (5, 6), (7, 6), (8, 6), (10, 6), (11, 6)] { p[x, y] = RGBA(hex: 0x5A3F2A) }
            outlineMask(&p, alpha: 0, color: RGBA(hex: 0x3A2A1C))
            return p
        case "beacon_top":
            var p = noiseFill(RGBA(hex: 0x3B3F55), rng: &rng, amount: 0.07)
            metalFrame(&p, light: RGBA(hex: 0xC7D7E2), dark: RGBA(hex: 0x1B1D2C), accent: RGBA(hex: 0x7BF6E7))
            for y in 4...11 { for x in 4...11 {
                let d = abs(Double(x) - 7.5) + abs(Double(y) - 7.5)
                if d < 4.6 {
                    let c: RGBA = d < 2.0 ? RGBA(hex: 0xF0FFFC) : (d < 3.2 ? RGBA(hex: 0x78F4E5) : RGBA(hex: 0x2D9EA3))
                    p[x, y] = c
                }
            } }
            return p
        case "beacon_side":
            var p = noiseFill(RGBA(hex: 0x4A4E62), rng: &rng, amount: 0.08)
            for i in stride(from: 0, to: 16, by: 4) { for y in 0..<16 { p[i, y] = RGBA(hex: 0x2C2F42); p[i + 1, y] = RGBA(hex: 0x6B7189) } }
            // Tall crystal window.
            for y in 3...12 { for x in 6...9 {
                let d = abs(Double(x) - 7.5) / 2.0 + abs(Double(y) - 7.5) / 5.0
                if d <= 1.0 {
                    let c: RGBA = d < 0.45 ? RGBA(hex: 0xE8FFFA) : (d < 0.75 ? RGBA(hex: 0x6BECE1) : RGBA(hex: 0x2D8E95))
                    p[x, y] = c
                }
            } }
            for x in 0..<16 { p[x, 0] = RGBA(hex: 0xB7C5D0); p[x, 15] = RGBA(hex: 0x202332) }
            return p
        case "lever":
            var p = TilePixels()
            for y in 11...15 { for x in 5...10 { p[x, y] = x == 5 || x == 10 ? RGBA(hex: 0x3E4650) : RGBA(hex: 0x8B96A5) } }
            drawLine(&p, 8, 11, 11, 3, RGBA(hex: 0x9E6B3E), 2)
            p[11, 2] = RGBA(hex: 0xE85B5B); p[12, 2] = RGBA(hex: 0xF58C7A); p[11, 3] = RGBA(hex: 0xB63A3F); p[12, 3] = RGBA(hex: 0xD4524F)
            outlineMask(&p, alpha: 0)
            return p
        case "pressure_plate":
            var p = noiseFill(RGBA(hex: 0x69737F), rng: &rng, amount: 0.07)
            for i in 0..<16 { p[i, 0] = RGBA(hex: 0xB7C2CE); p[0, i] = RGBA(hex: 0x9BA6B4); p[i, 15] = RGBA(hex: 0x343B45); p[15, i] = RGBA(hex: 0x3C444F) }
            for (x, y) in [(3, 3), (12, 3), (3, 12), (12, 12)] { p[x, y] = RGBA(hex: 0xC6D0DA) }
            for x in 5...10 { for y in 7...8 { p[x, y] = RGBA(hex: 0x4F8F8C) } }
            return p
        case "copper_wire":
            var p = TilePixels()
            for x in 0..<16 {
                let y = 8 + Int((sin(Double(x) / 16 * 2 * .pi * 2) * 1.5).rounded())
                p[x, y] = RGBA(hex: 0xE5934B); p[x, min(15, y + 1)] = RGBA(hex: 0x2C8F88)
            }
            for (x, y) in [(0, 8), (8, 6)] { p[x, y] = RGBA(hex: 0xF7C07A) }
            return p
        case "powered_door":
            var p = noiseFill(RGBA(hex: 0x59616F), rng: &rng, amount: 0.06)
            for y in 0..<16 { for x in 0..<16 {
                if x == 0 || x == 15 || y == 0 || y == 15 { p[x, y] = RGBA(hex: 0x2B303B) }
                if x == 2 || y == 2 { p[x, y] = RGBA(hex: 0x8D98A8) }
                if x == 13 || y == 13 { p[x, y] = RGBA(hex: 0x3B4250) }
            } }
            for y in 1...14 { p[8, y] = RGBA(hex: 0x2D333F) }
            for y in 5...10 { for x in 6...9 { if (x == 6 || x == 9 || y == 5 || y == 10) { p[x, y] = RGBA(hex: 0x8B5CD6) } } }
            for y in 6...9 { p[7, y] = RGBA(hex: 0x6BE9DC); p[8, y] = RGBA(hex: 0x6BE9DC) }
            p[4, 8] = RGBA(hex: 0xE5934B); p[11, 8] = RGBA(hex: 0xE5934B)
            return p
        case "piston_side":
            var p = noiseFill(RGBA(hex: 0x6D757F), rng: &rng, amount: 0.07)
            for x in stride(from: 2, to: 16, by: 4) { for y in 0..<16 { p[x, y] = RGBA(hex: 0x3E444E); p[x - 1, y] = RGBA(hex: 0x9DA7B3) } }
            for x in 0..<16 { p[x, 0] = RGBA(hex: 0xB7C2CC); p[x, 15] = RGBA(hex: 0x2D333D) }
            for y in 5...10 { for x in 6...9 { p[x, y] = RGBA(hex: 0xB26A3C); if x == 6 || y == 5 { p[x, y] = RGBA(hex: 0xE3A262) } } }
            return p
        case "piston_top":
            var p = noiseFill(RGBA(hex: 0x6D757F), rng: &rng, amount: 0.06)
            metalFrame(&p, light: RGBA(hex: 0xC3CED8), dark: RGBA(hex: 0x2A3039), accent: RGBA(hex: 0xB26A3C))
            for y in 5...10 { for x in 5...10 { p[x, y] = (x == 5 || x == 10 || y == 5 || y == 10) ? RGBA(hex: 0x8D98A8) : RGBA(hex: 0xB77A4B) } }
            for i in 6...9 { p[i, 7] = RGBA(hex: 0xE9B77C); p[i, 8] = RGBA(hex: 0xC18A57) }
            return p
        case "lumen_sensor":
            var p = TilePixels()
            for y in 2...13 { for x in 2...13 {
                let edge = x == 2 || x == 13 || y == 2 || y == 13
                if edge { p[x, y] = (x + y) % 2 == 0 ? RGBA(hex: 0xB7C2CE) : RGBA(hex: 0x586371) }
                else { p[x, y] = RGBA(hex: 0x243138) }
            } }
            for y in 5...10 { for x in 5...10 {
                let d = abs(Double(x) - 7.5) + abs(Double(y) - 7.5)
                let c: RGBA = d < 2.2 ? RGBA(hex: 0xE2FFF9) : RGBA(hex: 0x62E8DC)
                p[x, y] = c
            } }
            outlineMask(&p, alpha: 0)
            return p
        default:
            return nil
        }
    }

    // MARK: Items

}
