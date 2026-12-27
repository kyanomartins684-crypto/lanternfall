import Foundation
import simd
import CoreGraphics
import ImageIO

/// Procedural 16x16 texture atlas for the new Lanternfall game, painted only from the colours in
/// LanternfallShared/data. Layout: 32 columns x 24 rows of 16 px tiles = 512 x 384 px.
/// Tile 0 is plain white (used by coloured entity boxes). Each block gets 3 tiles (top, side, bottom);
/// each item gets 1 icon tile.
public final class LFTextures: @unchecked Sendable {
    public static let shared = LFTextures()
    public static let tileSize = 16
    public static let columns = 32
    public static let rows = 24
    public static let width = columns * tileSize   // 512
    public static let height = rows * tileSize     // 384

    public private(set) var rgba: [UInt8] = []
    public private(set) var topTile: [String: Int] = [:]
    public private(set) var sideTile: [String: Int] = [:]
    public private(set) var bottomTile: [String: Int] = [:]
    public private(set) var itemTile: [String: Int] = [:]
    public private(set) var tileCount: Int = 0

    private var buf: [UInt8] = []
    private let data = LFData.shared

    private init() {
        buf = [UInt8](repeating: 0, count: LFTextures.width * LFTextures.height * 4)
        var next = 1
        // Tile 0: white.
        paint(tile: 0, block: { _, _ in LFColor(r: 1, g: 1, b: 1) })
        for b in data.blocks {
            topTile[b.key] = next; next += 1
            sideTile[b.key] = next; next += 1
            bottomTile[b.key] = next; next += 1
        }
        for i in data.items {
            itemTile[i.key] = next; next += 1
        }
        tileCount = next
        if !blitSharedAtlas(startTile: 1) {
            for b in data.blocks {
                paintBlock(tile: topTile[b.key]!, block: b, face: 0)
                paintBlock(tile: sideTile[b.key]!, block: b, face: 1)
                paintBlock(tile: bottomTile[b.key]!, block: b, face: 2)
            }
            for i in data.items { paintItem(tile: itemTile[i.key]!, item: i) }
        }
        rgba = buf
    }

    /// Blit the shared Minecraft-style pixel-art atlas made by tools/make_pixel_textures.py, so the
    /// Apple and Godot versions show the same block textures. Godot tile = (id-1)*3 + face;
    /// here each block tile is shifted by +1 because tile 0 is the white entity tile.
    private func blitSharedAtlas(startTile: Int) -> Bool {
        guard let url = Bundle.module.url(forResource: "blocks_atlas", withExtension: "png"),
              let src = CGImageSourceCreateWithURL(url as CFURL, nil),
              let img = CGImageSourceCreateImageAtIndex(src, 0, nil) else { return false }
        let w = img.width, h = img.height
        var px = [UInt8](repeating: 0, count: w * h * 4)
        let cs = CGColorSpaceCreateDeviceRGB()
        let ok: Bool = px.withUnsafeMutableBytes { raw in
            guard let ctx = CGContext(data: raw.baseAddress, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
                                      space: cs, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return false }
            ctx.draw(img, in: CGRect(x: 0, y: 0, width: w, height: h))
            return true
        }
        guard ok else { return false }
        // The shared atlas holds the block tiles (3 per block) and then the item icon tiles.
        let tiles = data.blocks.count * 3 + data.items.count
        for ti in 0..<tiles {
            let sx = (ti % LFTextures.columns) * 16
            let sy = (ti / LFTextures.columns) * 16
            if sy + 16 > h || sx + 16 > w { return false }
            let dst = startTile + ti
            let dx0 = (dst % LFTextures.columns) * 16
            let dy0 = (dst / LFTextures.columns) * 16
            for y in 0..<16 {
                for x in 0..<16 {
                    let so = ((sy + y) * w + sx + x) * 4
                    let doff = ((dy0 + y) * LFTextures.width + dx0 + x) * 4
                    let a = Float(px[so + 3])
                    if a > 0 && a < 255 {
                        let k = 255.0 / a
                        buf[doff] = UInt8(min(255, Float(px[so]) * k))
                        buf[doff + 1] = UInt8(min(255, Float(px[so + 1]) * k))
                        buf[doff + 2] = UInt8(min(255, Float(px[so + 2]) * k))
                    } else {
                        buf[doff] = px[so]; buf[doff + 1] = px[so + 1]; buf[doff + 2] = px[so + 2]
                    }
                    buf[doff + 3] = px[so + 3]
                }
            }
        }
        return true
    }

    // MARK: UV lookups (normalised atlas coordinates, already inset by half a texel)

    public func uvForBlock(_ key: String, face: Int) -> (SIMD2<Float>, SIMD2<Float>) {
        let t: Int
        switch face {
        case 0: t = topTile[key] ?? 0
        case 2: t = bottomTile[key] ?? 0
        default: t = sideTile[key] ?? 0
        }
        return uv(tile: t)
    }

    public func uvForItem(_ key: String) -> (SIMD2<Float>, SIMD2<Float>) {
        let t = itemTile[key] ?? (data.isBlock(key) ? sideTile[key] : nil) ?? 0
        return uv(tile: t)
    }

    public func uv(tile: Int) -> (SIMD2<Float>, SIMD2<Float>) {
        let col = tile % LFTextures.columns
        let row = tile / LFTextures.columns
        let inset: Float = 0.02
        let u0 = (Float(col) + inset) / Float(LFTextures.columns)
        let u1 = (Float(col + 1) - inset) / Float(LFTextures.columns)
        let v0 = (Float(row) + inset) / Float(LFTextures.rows)
        let v1 = (Float(row + 1) - inset) / Float(LFTextures.rows)
        return (SIMD2<Float>(u0, v0), SIMD2<Float>(u1, v1))
    }

    public var whiteUV: (SIMD2<Float>, SIMD2<Float>) { uv(tile: 0) }

    // MARK: Pixel helpers

    private func setPx(tile: Int, _ x: Int, _ y: Int, _ c: LFColor) {
        guard x >= 0, x < 16, y >= 0, y < 16 else { return }
        let col = tile % LFTextures.columns
        let row = tile / LFTextures.columns
        let px = col * 16 + x
        let py = row * 16 + y
        let o = (py * LFTextures.width + px) * 4
        let a = max(0, min(1, c.a))
        // Blend over what is already there (the buffer starts transparent).
        let da = Float(buf[o + 3]) / 255
        let oa = a + da * (1 - a)
        if oa > 0.001 {
            buf[o] = UInt8(max(0, min(255, (c.r * a + Float(buf[o]) / 255 * da * (1 - a)) / oa * 255)))
            buf[o + 1] = UInt8(max(0, min(255, (c.g * a + Float(buf[o + 1]) / 255 * da * (1 - a)) / oa * 255)))
            buf[o + 2] = UInt8(max(0, min(255, (c.b * a + Float(buf[o + 2]) / 255 * da * (1 - a)) / oa * 255)))
            buf[o + 3] = UInt8(max(0, min(255, oa * 255)))
        }
    }

    private func hash(_ x: Int, _ y: Int, _ salt: Int) -> Float {
        var h = UInt32(truncatingIfNeeded: x &* 374761393 &+ y &* 668265263 &+ salt &* 1442695041)
        h = (h ^ (h >> 13)) &* 1274126177
        h = h ^ (h >> 16)
        return Float(h & 0xFFFF) / 65535
    }

    private func paint(tile: Int, block: (_ x: Int, _ y: Int) -> LFColor?) {
        for y in 0..<16 { for x in 0..<16 {
            if let c = block(x, y) { setPx(tile: tile, x, y, c) }
        } }
    }

    private func paintBlock(tile: Int, block: LFBlock, face: Int) {
        let p = block.palette
        let key = block.key
        let isTop = face == 0
        let isBottom = face == 2
        let base: LFColor = isBottom ? p.shadow : (isTop ? p.main : p.main)

        if block.liquid {
            paint(tile: tile) { x, y in
                let wave = sin(Float(x) * 0.8 + Float(y) * 0.55)
                let c = wave > 0.35 ? p.light : (wave < -0.45 ? p.shadow : p.main)
                return LFColor(r: c.r, g: c.g, b: c.b, a: key == "water" ? 0.72 : 1)
            }
            return
        }
        if key.contains("_log") {
            if face == 0 || face == 2 {
                paint(tile: tile) { x, y in
                    let d = abs(Float(x) - 7.5) + abs(Float(y) - 7.5)
                    if d > 7.2 { return p.shadow }
                    let ring = Int(d * 0.9) % 2 == 0
                    return ring ? p.light : p.main
                }
            } else {
                paint(tile: tile) { x, y in
                    let stripe = (x + Int(hash(x, y, 7) * 2)) % 4
                    return stripe == 0 ? p.shadow : (stripe == 2 ? p.light : p.main)
                }
            }
            return
        }
        if key.contains("_planks") {
            paint(tile: tile) { x, y in
                let row = y / 4
                if y % 4 == 0 { return p.deepShadow }
                if (x + row * 5) % 16 == 0 { return p.shadow }
                return hash(x, y, 3) > 0.8 ? p.light : base
            }
            return
        }
        if key.contains("_leaves") {
            paint(tile: tile) { x, y in
                let h = hash(x, y, 11)
                if h < 0.16 { return LFColor(r: p.shadow.r, g: p.shadow.g, b: p.shadow.b, a: 0) }
                return h > 0.86 ? p.highlight : (h > 0.6 ? p.light : (h < 0.32 ? p.shadow : p.main))
            }
            return
        }
        if key.contains("glassy") || key == "glass" || key.contains("window") {
            paint(tile: tile) { x, y in
                if x == 0 || y == 0 || x == 15 || y == 15 { return p.light }
                let glare = (x + y) == 5 || (x + y) == 6 || (x + y) == 7
                return LFColor(r: p.main.r, g: p.main.g, b: p.main.b, a: glare ? 0.5 : 0.18)
            }
            return
        }
        if key.contains("_ore") {
            paint(tile: tile) { x, y in
                let h = hash(x / 2, y / 2, 17)
                if h > 0.78 { return hash(x, y, 19) > 0.5 ? p.highlight : p.main }
                let n = hash(x, y, 23)
                return n > 0.72 ? p.deepShadow : (n > 0.4 ? p.shadow : p.main)
            }
            return
        }
        switch block.category {
        case "light":
            paint(tile: tile) { x, y in
                let core = abs(Float(x) - 7.5) + abs(Float(y) - 7.5) < 5
                return core ? p.highlight : (hash(x, y, 29) > 0.5 ? p.light : p.main)
            }
        case "glass", "crystal":
            paint(tile: tile) { x, y in
                let edge = x == 0 || y == 0 || x == 15 || y == 15
                let band = abs(x - y) < 2 || (x + y) % 9 == 0
                return edge ? p.highlight : (band ? p.light : p.main)
            }
        case "liquid":
            paint(tile: tile) { x, y in (x + y) % 4 == 0 ? p.light : p.main }
        default:
            let rough = block.category == "terrain" || block.category == "stone" || block.category == "rock"
            let bricks = key.contains("brick") || key.contains("tile") || key.contains("cut_")
            let clothOrWall = key.contains("cloth") || key.contains("panel") || key.contains("canvas")
            paint(tile: tile) { x, y in
                if bricks {
                    let row = y / 8
                    let off = row % 2 == 0 ? 0 : 4
                    if y % 8 == 0 || (x + off) % 8 == 0 { return p.deepShadow }
                    return hash(x / 2, row, 31) > 0.5 ? p.light : p.main
                }
                if clothOrWall {
                    if x == 0 || y == 0 || x == 15 || y == 15 { return p.shadow }
                    return hash(x, y, 37) > 0.85 ? p.light : p.main
                }
                let n = hash(x, y, 41)
                let edgeLight = y == 0 ? p.highlight : (y == 15 ? p.deepShadow : nil)
                _ = rough
                if let e = edgeLight { return e }
                if n > 0.86 { return p.highlight }
                if n > 0.62 { return p.light }
                if n < 0.14 { return p.deepShadow }
                if n < 0.34 { return p.shadow }
                return base
            }
        }
    }

    // MARK: Item icons

    private func fillRect(_ tile: Int, _ x0: Int, _ y0: Int, _ w: Int, _ h: Int, _ c: LFColor) {
        for y in y0..<(y0 + h) { for x in x0..<(x0 + w) { setPx(tile: tile, x, y, c) } }
    }

    private func diag(_ tile: Int, _ x0: Int, _ y0: Int, _ x1: Int, _ y1: Int, _ c: LFColor, thick: Int = 1) {
        let steps = max(abs(x1 - x0), abs(y1 - y0), 1)
        for i in 0...steps {
            let t = Float(i) / Float(steps)
            let x = Int(round(Float(x0) + Float(x1 - x0) * t))
            let y = Int(round(Float(y0) + Float(y1 - y0) * t))
            for dy in 0..<thick { for dx in 0..<thick { setPx(tile: tile, x + dx, y + dy, c) } }
        }
    }

    private func paintItem(tile: Int, item: LFItem) {
        let p = item.palette
        let key = item.key
        switch item.category {
        case "tool":
            let handle = p.shadow.mixed(p.deepShadow, 0.4)
            diag(tile, 3, 12, 10, 5, handle)
            diag(tile, 4, 12, 11, 5, p.main)
            if key.contains("pickaxe") {
                diag(tile, 7, 3, 12, 3, p.highlight, thick: 2)
                diag(tile, 12, 3, 13, 8, p.light, thick: 2)
                setPx(tile: tile, 8, 8, p.main); setPx(tile: tile, 9, 7, p.main)
            } else if key.contains("axe") {
                fillRect(tile, 9, 2, 4, 5, p.light)
                fillRect(tile, 11, 3, 2, 3, p.highlight)
            } else if key.contains("shovel") {
                fillRect(tile, 10, 2, 4, 4, p.light)
                fillRect(tile, 11, 3, 2, 2, p.highlight)
            } else if key.contains("hoe") {
                fillRect(tile, 10, 2, 4, 2, p.light)
                fillRect(tile, 12, 4, 2, 2, p.highlight)
            } else if key.contains("sword") {
                diag(tile, 5, 10, 13, 2, p.highlight, thick: 2)
                diag(tile, 4, 9, 7, 12, handle, thick: 2)
                fillRect(tile, 2, 12, 4, 2, p.deepShadow)
            } else if key.contains("spear") {
                diag(tile, 2, 13, 12, 3, handle, thick: 2)
                diag(tile, 10, 2, 13, 5, p.highlight, thick: 2)
            } else {
                fillRect(tile, 8, 3, 5, 5, p.light)
            }
        case "armor":
            if key.contains("hood") {
                fillRect(tile, 4, 2, 8, 4, p.light); fillRect(tile, 3, 6, 10, 6, p.main); fillRect(tile, 5, 9, 6, 3, p.deepShadow)
                fillRect(tile, 5, 3, 3, 2, p.highlight)
            } else if key.contains("coat") {
                fillRect(tile, 5, 2, 6, 3, p.light); fillRect(tile, 3, 4, 10, 9, p.main); fillRect(tile, 2, 5, 2, 5, p.shadow)
                fillRect(tile, 12, 5, 2, 5, p.shadow); fillRect(tile, 7, 5, 2, 7, p.deepShadow); fillRect(tile, 6, 3, 2, 2, p.highlight)
            } else if key.contains("leggings") {
                fillRect(tile, 4, 2, 8, 3, p.light); fillRect(tile, 4, 5, 3, 9, p.main); fillRect(tile, 9, 5, 3, 9, p.main)
                fillRect(tile, 7, 5, 2, 4, p.deepShadow)
            } else {
                fillRect(tile, 3, 9, 4, 5, p.main); fillRect(tile, 9, 9, 4, 5, p.main); fillRect(tile, 3, 9, 4, 2, p.light); fillRect(tile, 9, 9, 4, 2, p.light)
            }
        case "potion":
            fillRect(tile, 6, 2, 4, 2, p.shadow)
            fillRect(tile, 5, 4, 6, 2, p.light)
            fillRect(tile, 4, 6, 8, 8, p.main)
            fillRect(tile, 5, 7, 2, 4, p.highlight)
            fillRect(tile, 4, 13, 8, 1, p.deepShadow)
        case "food":
            fillRect(tile, 4, 6, 8, 7, p.main); fillRect(tile, 5, 5, 6, 9, p.main)
            fillRect(tile, 5, 6, 3, 2, p.highlight); fillRect(tile, 6, 12, 4, 1, p.deepShadow)
            fillRect(tile, 4, 8, 1, 3, p.shadow)
        case "dye":
            fillRect(tile, 5, 10, 6, 3, p.main); fillRect(tile, 6, 7, 4, 4, p.main); fillRect(tile, 7, 5, 2, 3, p.light)
            fillRect(tile, 9, 8, 2, 2, p.highlight); fillRect(tile, 4, 12, 8, 1, p.deepShadow)
        case "material":
            fillRect(tile, 3, 7, 10, 5, p.main); fillRect(tile, 4, 6, 8, 1, p.light); fillRect(tile, 4, 12, 8, 1, p.deepShadow)
            fillRect(tile, 5, 7, 3, 1, p.highlight)
        case "seed":
            for (x, y) in [(5, 6), (9, 5), (7, 9), (11, 9), (6, 11), (10, 12)] { fillRect(tile, x, y, 2, 2, p.main); setPx(tile: tile, x, y, p.highlight) }
        case "gear":
            fillRect(tile, 4, 4, 8, 8, p.main); fillRect(tile, 5, 5, 6, 3, p.light); fillRect(tile, 6, 6, 4, 4, p.shadow); fillRect(tile, 4, 10, 8, 2, p.deepShadow)
        default:
            fillRect(tile, 3, 4, 10, 9, p.main); fillRect(tile, 4, 4, 4, 3, p.highlight); fillRect(tile, 3, 12, 10, 1, p.deepShadow)
        }
    }
}
