import Foundation
import CoreGraphics
import ImageIO
import UniformTypeIdentifiers

public struct RGBA: Equatable, Hashable, Sendable {
    public var r: UInt8, g: UInt8, b: UInt8, a: UInt8
    public init(_ r: UInt8, _ g: UInt8, _ b: UInt8, _ a: UInt8 = 255) {
        self.r = r; self.g = g; self.b = b; self.a = a
    }
    public init(hex: UInt32, a: UInt8 = 255) {
        self.init(UInt8((hex >> 16) & 0xFF), UInt8((hex >> 8) & 0xFF), UInt8(hex & 0xFF), a)
    }
    public func mixed(with other: RGBA, _ t: Double) -> RGBA {
        let u = min(max(t, 0), 1)
        func m(_ x: UInt8, _ y: UInt8) -> UInt8 { UInt8(Double(x) * (1 - u) + Double(y) * u) }
        return RGBA(m(r, other.r), m(g, other.g), m(b, other.b), m(a, other.a))
    }
    public func lighter(_ amount: Double) -> RGBA {
        mixed(with: RGBA(255, 238, 196, a), amount)
    }
    public func darker(_ amount: Double) -> RGBA {
        mixed(with: RGBA(26, 18, 48, a), amount)
    }
    public func withAlpha(_ alpha: UInt8) -> RGBA { RGBA(r, g, b, alpha) }
}

struct TilePixels {
    var p: [RGBA]
    init() { p = Array(repeating: RGBA(0, 0, 0, 0), count: 256) }
    subscript(_ x: Int, _ y: Int) -> RGBA {
        get { (0..<16).contains(x) && (0..<16).contains(y) ? p[y * 16 + x] : RGBA(0, 0, 0, 0) }
        set { if (0..<16).contains(x) && (0..<16).contains(y) { p[y * 16 + x] = newValue } }
    }
    mutating func fill(_ c: RGBA) { p = Array(repeating: c, count: 256) }
    mutating func rect(_ x0: Int, _ y0: Int, _ x1: Int, _ y1: Int, _ c: RGBA) {
        guard x0 <= x1, y0 <= y1 else { return }
        for y in y0...y1 { for x in x0...x1 { self[x, y] = c } }
    }
    mutating func wrapSet(_ x: Int, _ y: Int, _ c: RGBA) {
        self[floorMod(x, 16), floorMod(y, 16)] = c
    }
    mutating func wrapBlob(_ cx: Int, _ cy: Int, _ radius: Int, _ c: RGBA) {
        for dy in -radius...radius { for dx in -radius...radius where dx * dx + dy * dy <= radius * radius + 1 {
            wrapSet(cx + dx, cy + dy, c)
        } }
    }
}

public final class TextureAtlas: @unchecked Sendable {
    public static let shared = TextureAtlas()
    public static let tileSize = 16
    public static let tilePadding = 2
    public static let tileCell = 20
    public static let columns = 32

    private struct Tile { let key: String; let base: String; let variant: Int; let fluid: Bool }

    public let tileNames: [String]
    public let width: Int
    public let height: Int
    public let rows: Int
    public let rgba: [UInt8]
    private let indexByKey: [String: Int]
    private let aliases: [String: Int]

    private init() {
        var tiles: [Tile] = []
        var alias: [String: Int] = [:]
        var seen: Set<String> = []
        // Fluids first, 16 frames each, kept contiguous for the shader's animation lookup.
        for fluid in ["water", "lava"] {
            for frame in 0..<16 {
                let key = "\(fluid)_\(frame)"
                tiles.append(Tile(key: key, base: fluid, variant: frame, fluid: true))
                seen.insert(key)
            }
        }
        // Variants for common ground blocks.
        var variantBases: [String] = []
        for b in BlockCatalog.shared.blocks where b.variants > 1 {
            for t in b.textures.values where !variantBases.contains(t) { variantBases.append(t) }
        }
        variantBases.sort()
        for base in variantBases {
            for v in 0..<3 {
                let key = "\(base)_\(v)"
                guard !seen.contains(key) else { continue }
                tiles.append(Tile(key: key, base: base, variant: v, fluid: false))
                seen.insert(key)
                if v == 0 { alias[base] = tiles.count - 1 }
            }
        }
        // Every block texture, including crops and fluids already registered.
        for b in BlockCatalog.shared.blocks where b.key != "air" {
            for raw in b.textures.values {
                if raw == "water_0" || raw == "lava_0" { continue }
                if variantBases.contains(raw) { continue }
                guard !seen.contains(raw) else { continue }
                tiles.append(Tile(key: raw, base: raw, variant: 0, fluid: false))
                seen.insert(raw)
            }
        }
        // Item icons.
        for item in ItemCatalog.shared.ordered where item.kind != .block {
            let key = item.texture
            guard !seen.contains(key) else { continue }
            tiles.append(Tile(key: key, base: key, variant: 0, fluid: false))
            seen.insert(key)
        }
        // Block item icons map onto their primary block texture.
        for item in ItemCatalog.shared.ordered where item.kind == .block {
            if let key = item.block.flatMap({ BlockCatalog.shared.byKey[$0] })?.primaryTextureKey {
                let tileKey = variantBases.contains(key) ? "\(key)_0" : key
                if let idx = tiles.firstIndex(where: { $0.key == tileKey }) { alias[item.key] = idx }
            }
        }
        guard tiles.count <= 512 else {
            fatalError("Texture atlas has \(tiles.count) tiles; the packed vertex format allows 512.")
        }
        tileNames = tiles.map { $0.key }
        var idx: [String: Int] = [:]
        for (i, t) in tiles.enumerated() { idx[t.key] = i }
        indexByKey = idx
        aliases = alias
        let r = (tiles.count + Self.columns - 1) / Self.columns
        rows = r
        width = Self.columns * Self.tileCell
        height = r * Self.tileCell

        var atlas = Array(repeating: UInt8(0), count: width * height * 4)
        for (i, tile) in tiles.enumerated() {
            var rng = SplitMix64(seed: 0x4C414E5445524E &+ UInt64(i) &* 0x9E3779B97F4A7C15)
            var pixels = TexturePainter.paint(tile: tile.base, variant: tile.variant, fluid: tile.fluid, rng: &rng)
            if tile.fluid {
                pixels = TexturePainter.paintFluid(base: tile.base, frame: tile.variant, rng: SplitMix64(seed: 0xF10 &+ UInt64(tile.variant) &* 31 &+ (tile.base == "lava" ? 99 : 0)))
            }
            let col = i % Self.columns, row = i / Self.columns
            let cx = col * Self.tileCell + Self.tilePadding
            let cy = row * Self.tileCell + Self.tilePadding
            for py in -Self.tilePadding..<(Self.tileSize + Self.tilePadding) {
                for px in -Self.tilePadding..<(Self.tileSize + Self.tilePadding) {
                    let sx = clamp(px, 0, Self.tileSize - 1)
                    let sy = clamp(py, 0, Self.tileSize - 1)
                    let c = pixels[sx, sy]
                    let ax = cx + px, ay = cy + py
                    guard ax >= 0, ay >= 0, ax < width, ay < height else { continue }
                    let o = (ay * width + ax) * 4
                    atlas[o] = c.r; atlas[o + 1] = c.g; atlas[o + 2] = c.b; atlas[o + 3] = c.a
                }
            }
        }
        rgba = atlas
    }

    public func index(_ key: String) -> Int { indexByKey[key] ?? aliases[key] ?? 0 }

    public func tileIndex(block: BlockDefinition, face: BlockFace, variant: Int = 0) -> Int {
        let key = block.textureKey(for: face)
        if block.variants > 1 {
            let v = abs(variant) % 3
            if let i = indexByKey["\(key)_\(v)"] { return i }
        }
        return index(key)
    }

    public func tileIndex(item: ItemDefinition) -> Int {
        if item.kind == .block {
            return aliases[item.key] ?? index(item.texture)
        }
        return index(item.texture)
    }

    public func tileIndex(key: String, variant: Int = 0) -> Int {
        if let i = indexByKey["\(key)_\(abs(variant) % 3)"] { return i }
        return index(key)
    }

    public var fluidBaseIndex: Int { index("water_0") }
    public var lavaBaseIndex: Int { index("lava_0") }

    /// PNG of the complete atlas.
    public func pngData(scale: Int = 2) -> Data? {
        Self.encodePNG(rgba: rgba, width: width, height: height, scale: max(1, scale))
    }

    /// A 4x4 tiled sheet for one tile, used to inspect seams.
    public func seamTestPNG(tileKey: String, tileRepeat: Int = 4) -> Data? {
        let idx = index(tileKey)
        let col = idx % Self.columns, row = idx / Self.columns
        let outSize = 16 * tileRepeat
        let scale = 4
        let sw = outSize * scale, sh = outSize * scale
        var out = Array(repeating: UInt8(0), count: sw * sh * 4)
        let ox = col * Self.tileCell + Self.tilePadding, oy = row * Self.tileCell + Self.tilePadding
        for y in 0..<sh {
            for x in 0..<sw {
                let tx = (x / scale) % 16, ty = (y / scale) % 16
                let src = ((oy + ty) * width + ox + tx) * 4
                let dst = (y * sw + x) * 4
                out[dst] = rgba[src]; out[dst + 1] = rgba[src + 1]; out[dst + 2] = rgba[src + 2]; out[dst + 3] = rgba[src + 3]
            }
        }
        return Self.encodePNG(rgba: out, width: sw, height: sh, scale: 1)
    }

    private static func encodePNG(rgba: [UInt8], width: Int, height: Int, scale: Int) -> Data? {
        let w = width * scale, h = height * scale
        var scaled: [UInt8]
        if scale == 1 {
            scaled = rgba
        } else {
            scaled = Array(repeating: 0, count: w * h * 4)
            for y in 0..<h {
                for x in 0..<w {
                    let sx = x / scale, sy = y / scale
                    let s = (sy * width + sx) * 4, d = (y * w + x) * 4
                    scaled[d] = rgba[s]; scaled[d + 1] = rgba[s + 1]; scaled[d + 2] = rgba[s + 2]; scaled[d + 3] = rgba[s + 3]
                }
            }
        }
        let colorSpace = CGColorSpaceCreateDeviceRGB()
        let bitmapInfo = CGBitmapInfo(rawValue: CGImageAlphaInfo.last.rawValue)
        guard let provider = CGDataProvider(data: Data(scaled) as CFData),
              let image = CGImage(width: w, height: h, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: w * 4,
                                  space: colorSpace, bitmapInfo: bitmapInfo, provider: provider, decode: nil,
                                  shouldInterpolate: false, intent: .defaultIntent) else { return nil }
        let data = NSMutableData()
        guard let dest = CGImageDestinationCreateWithData(data, UTType.png.identifier as CFString, 1, nil) else { return nil }
        CGImageDestinationAddImage(dest, image, nil)
        guard CGImageDestinationFinalize(dest) else { return nil }
        return data as Data
    }
}
